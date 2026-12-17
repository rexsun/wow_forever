local _, namespace = ...
local YUI = type(namespace) == "table" and namespace or _G.YUI
if not (YUI and YUI.IsForever and YUI.API and YUI.API.Security) then return end

local Security = YUI.API.Security
local GetCharacterName = YUI.API.Unit and YUI.API.Unit.GetCharacterName
local PlayerTooltip = YUI._MouseEnhancementPlayerTooltip
local Locale = YUI.Locale and YUI.Locale:Get("MouseEnhancement") or {}
local Controller = {}
YUI._MouseEnhancementUnitTooltip = Controller

local HOVER_DELAY, CROWDED_HOVER_DELAY, CROWDED_HANDOFF_DELAY, HOVER_WINDOW = 0.12, 0.35, 0.50, 1
local INSPECT_INTERVAL, INSPECT_TIMEOUT = 1, 2.5
local INSPECT_RETRY_DELAY = 0.4
local ELIGIBILITY_RETRY_DELAYS = { 0.4, 0.8, 1.6, 3.2 }
local CACHE_TTL, UNAVAILABLE_TTL, CACHE_LIMIT = 45, 8, 256
local COMPACT_LINE_LIMIT = 12
local ITEM_LEVEL_BASELINE = 60
local LABEL = "MouseEnhancement:unit-tooltip"
local GOLD = "|cffffd43d"
local WHITE = "|cfffff2e5"
local RACE_COLOR = "|cffdce3ee"
local TALENT_ICON_GAP = " " -- Some custom fonts render U+200A as a box.
local TALENT_RIGHT_PADDING = "\194\160\194\160" -- Non-breaking spaces reserve room after the closing parenthesis.
local SECRET_TEXT_ASPECT = _G.Enum and _G.Enum.SecretAspect and _G.Enum.SecretAspect.Text
local stats = { inspectRequests = 0, inspectCompletions = 0, inspectTimeouts = 0,
    talentReads = 0, targetWrites = 0, cacheSize = 0 }
local view = {}
local compactStates = setmetatable({}, { __mode = "k" })
local selfSpecEvents = {
    PLAYER_TALENT_UPDATE = true,
    CHARACTER_POINTS_CHANGED = true,
    ACTIVE_TALENT_GROUP_CHANGED = true,
    ACTIVE_COMBAT_CONFIG_CHANGED = true,
    TRAIT_CONFIG_UPDATED = true,
}
local watchFrame
local cache, cacheOrder, cacheSlot = {}, {}, 1
local showSpec, showItemLevel, showTargetName, showTargetHealth, compactPlayer, colorPlayer
local timer, timerAt, request, inspectListener, sendingInspect, inspectObserved
local hoverGUID, hoverAt, crowdedHover, attempted, selfEntry
local nextEligibilityAt, eligibilityChecks = 0, 0
local recentHoverGUIDs, recentHoverTimes = {}, {}
local nextInspectAt, externalInspectUntil, crowdedHandoffUntil = 0, 0, 0
local closedHandoffUntil = 0
local hiddenInspectFrame, hiddenInspectUntil, nativeInspectHook, waitingNativeFrame
local tooltipHooks, compactHooks, fadeHook

local function T(key, fallback)
    return Locale[key] or fallback
end

-- Keep each locale's number placement while allowing inline color markup.
local itemLevelFormat = T("tooltip.player_item_level", "Item Level: %.1f"):gsub("%%%.1f", "%%s", 1)

local function Call(fn, ...)
    if type(fn) ~= "function" then return end
    local ok, a, b, c = pcall(fn, ...)
    if ok then return a, b, c end
end

local function Method(object, key, ...)
    if not Security.IsSecretValue(object) and object then return Call(object[key], object, ...) end
end

local function Public(value, kind)
    if not Security.IsSecretValue(value) and type(value) == kind then return value end
end

local function Text(value)
    value = Public(value, "string")
    return value ~= "" and value or nil
end

local function Number(value)
    value = Public(value, "number")
    if value and value == value and value > -math.huge and value < math.huge then return value end
end

local function Field(object, key)
    if Public(object, "table") then return rawget(object, key) end
end

local function GUID(unit)
    return Text(Call(_G.UnitGUID, unit))
end

local function IsAllowed(tooltip)
    return not Security.IsSecretValue(tooltip) and tooltip ~= nil and tooltip == _G.GameTooltip
        and Public(Method(tooltip, "IsForbidden"), "boolean") == false
        and Public(Method(tooltip, "IsProtected"), "boolean") == false
end

local function GetVisibleTooltip()
    local tooltip = _G.GameTooltip
    if IsAllowed(tooltip) and Public(Method(tooltip, "IsShown"), "boolean") == true then return tooltip end
end

local function RGB(r, g, b)
    return ("|cff%02x%02x%02x"):format(math.floor(r + 0.5), math.floor(g + 0.5), math.floor(b + 0.5))
end

local function ColorPrefix(color, fallback)
    local r, g, b = Number(Field(color, "r")), Number(Field(color, "g")), Number(Field(color, "b"))
    if r and g and b then return RGB(r * 255, g * 255, b * 255) end
    return fallback or WHITE
end

local function ClassColor(classFile)
    local colors = _G.RAID_CLASS_COLORS
    return ColorPrefix(colors and classFile and colors[classFile])
end

local function LevelDifficultyColor(level)
    local playerLevel = Number(Call(_G.UnitEffectiveLevel, "player")) or Number(Call(_G.UnitLevel, "player"))
    if not playerLevel or playerLevel <= 0 then return WHITE end
    -- Match the native Forever nameplate difficulty bands.
    local difference = level - playerLevel
    if difference >= 5 then return ColorPrefix(_G.IMPOSSIBLE_DIFFICULTY_COLOR) end
    if difference >= 3 then return ColorPrefix(_G.DIFFICULT_DIFFICULTY_COLOR) end
    if difference >= -2 then return ColorPrefix(_G.FAIR_DIFFICULTY_COLOR) end
    local trivialRange = Number(Call(_G.C_QuestLog and _G.C_QuestLog.GetTrivialRange))
    if not trivialRange then return WHITE end
    if difference < -trivialRange then return ColorPrefix(_G.TRIVIAL_DIFFICULTY_COLOR) end
    return ColorPrefix(_G.EASY_DIFFICULTY_COLOR)
end

local function HealthColor(percent)
    if percent <= 50 then
        local t = percent / 50
        return RGB(255, 100 + 113 * t, 100 - 9 * t)
    end
    local t = (percent - 50) / 50
    return RGB(255 - 138 * t, 213 + 19 * t, 91 + 46 * t)
end

local function ReadTargetPercent(unit)
    local maximumRaw = Call(_G.UnitHealthMax, unit)
    local healthRaw = Call(_G.UnitHealth, unit, false)
    local maximum, health = Number(maximumRaw), Number(healthRaw)
    if maximum and health then
        if maximum > 0 and health >= 0 and health <= maximum then
            return math.floor(health / maximum * 100 + 0.5)
        end
        return
    end
    if not Security.IsSecretValue(maximumRaw) and not Security.IsSecretValue(healthRaw) then return end
    local curve = _G.CurveConstants and _G.CurveConstants.ScaleTo100
    if not curve then return end
    local nativePercent = Call(_G.UnitHealthPercent, unit, false, curve)
    if Security.IsSecretValue(nativePercent) then return nil, nativePercent end
    local percent = Number(nativePercent)
    if percent and percent >= 0 and percent <= 100 then return math.floor(percent + 0.5) end
end

local function ReadTarget(unit)
    local target = unit == "player" and "target" or unit .. "target"
    local guid = GUID(target)
    if not guid then return end
    local name = showTargetName and GetCharacterName and GetCharacterName(target) or nil
    local colorKey
    if name then
        local isPlayer = Public(Call(_G.UnitIsPlayer, target), "boolean")
        if isPlayer == true then
            local _, token = Call(_G.UnitClass, target)
            colorKey = Text(token)
        elseif isPlayer == false and (guid:find("^Creature%-") or guid:find("^Vehicle%-")) then
            colorKey = "NPC"
        end
    end
    if showTargetHealth then return target, name, colorKey, ReadTargetPercent(target) end
    return target, name, colorKey
end

local function FormatTarget(name, colorKey, percent, showSecret)
    if name then
        local color = colorKey == "NPC" and ColorPrefix(_G.FACTION_GREEN_COLOR, "|cff00ff00") or ClassColor(colorKey)
        local suffix = percent and (" " .. HealthColor(percent) .. ("(%d%%)|r"):format(percent)) or ""
        local text = "|cffff7471" .. T("tooltip.unit_target", "Target: %s"):format(color .. name .. "|r" .. suffix)
        return text, showSecret and "%s |cffe5edf7(%.0f%%)|r" or nil
    end
    if not percent and not showSecret then return end
    local label = "|cffff7471" .. T("tooltip.unit_target_health", "Target health: %s")
    if percent then return label:format("|r" .. HealthColor(percent) .. ("%d%%|r"):format(percent)) end
    return "", "%s" .. label:format("|r|cffe5edf7%.0f%%|r")
end

local function ShowSecretTargetPercent(format, text, nativePercent)
    if not view.font then return false end
    local shown = Security.SafeMethod(LABEL, view.font, "SetFormattedText", format, text, nativePercent)
    if not shown then view.secretPercentUnavailable = true end
    return shown
end

local function OwnsTargetLine(tooltip)
    if not view.text or not view.font then return false end
    if not view.secretPercentShown then return Public(Method(view.font, "GetText"), "string") == view.text end
    -- A native-formatted secret line cannot be read back for ownership checks.
    local count = Number(Method(tooltip, "NumLines"))
    if not count or count < view.fontIndex or _G[view.fontKey] ~= view.font then return false end
    if SECRET_TEXT_ASPECT == nil then return true end
    return Public(Method(view.font, "HasSecretAspect", SECRET_TEXT_ASPECT), "boolean") ~= false
end

local function VisibleView()
    local tooltip = view.data and GetVisibleTooltip()
    if tooltip and Public(Method(tooltip, "GetPrimaryTooltipData"), "table") == view.data then return tooltip end
end

local function CurrentView()
    local tooltip = VisibleView()
    if tooltip and GUID(view.unit) == view.guid then return tooltip end
end

local function RequestRefresh(tooltip)
    if not view.refreshQueued then
        view.refreshQueued = Security.SafeMethod(LABEL, tooltip, "RefreshDataNextUpdate")
    end
end

local RefreshTarget, StopHover, InspectEligibilityChanged

local function OnWatchEvent(_, event, _, inDistance)
    if event == "PLAYER_REGEN_ENABLED" or event == "UNIT_DISTANCE_CHECK_UPDATE" then
        InspectEligibilityChanged(event, inDistance)
    elseif event == "PLAYER_EQUIPMENT_CHANGED" or selfSpecEvents[event] then
        local tooltip = CurrentView()
        if tooltip and selfEntry then
            selfEntry = nil
            RequestRefresh(tooltip)
        end
    else
        RefreshTarget()
    end
end

local function GetWatchFrame()
    if not watchFrame then
        local created, frame = Security.SafeCall(LABEL, _G.CreateFrame, "Frame")
        if created then
            watchFrame = frame
            Security.SafeMethod(LABEL, frame, "SetScript", "OnEvent", OnWatchEvent)
        end
    end
    return watchFrame
end

local function WatchInspectEligibility(event, unit)
    if event == view.inspectEvent and unit == view.inspectEventUnit then return end
    if event and not GetWatchFrame() then return end
    if view.inspectEvent then Security.SafeMethod(LABEL, watchFrame, "UnregisterEvent", view.inspectEvent) end
    if event then
        local ok
        if unit then
            ok = Security.SafeMethod(LABEL, watchFrame, "RegisterUnitEvent", event, unit)
        else
            ok = Security.SafeMethod(LABEL, watchFrame, "RegisterEvent", event)
        end
        if not ok then event, unit = nil, nil end
    end
    view.inspectEvent, view.inspectEventUnit = event, unit
end

local function SetUnitEvent(event, unit, previous)
    if previous then Security.SafeMethod(LABEL, watchFrame, "UnregisterEvent", event) end
    if unit then Security.SafeMethod(LABEL, watchFrame, "RegisterUnitEvent", event, unit) end
end

local function WatchTarget(unit, target)
    if (unit or target) and not GetWatchFrame() then return end
    if view.watchedSource ~= unit then
        local identityEvent
        if unit == "player" or unit == "target" then
            identityEvent = "PLAYER_TARGET_CHANGED"
        elseif unit == "focus" then
            identityEvent = "PLAYER_FOCUS_CHANGED"
        end
        if view.identityEvent ~= identityEvent then
            if view.identityEvent then Security.SafeMethod(LABEL, watchFrame, "UnregisterEvent", view.identityEvent) end
            if identityEvent then Security.SafeMethod(LABEL, watchFrame, "RegisterEvent", identityEvent) end
            view.identityEvent = identityEvent
        end
        SetUnitEvent("UNIT_TARGET", unit, view.watchedSource)
        view.watchedSource = unit
    end
    if view.watchedTarget ~= target then
        if showTargetName then SetUnitEvent("UNIT_NAME_UPDATE", target, view.watchedTarget) end
        if showTargetHealth then
            SetUnitEvent("UNIT_HEALTH", target, view.watchedTarget)
            SetUnitEvent("UNIT_MAXHEALTH", target, view.watchedTarget)
        end
        view.watchedTarget = target
    end
end

local function WatchSelf(active)
    if view.watchedSelf == active or (active and not GetWatchFrame()) then return end
    if view.watchedSelf or active then
        local method = active and "RegisterEvent" or "UnregisterEvent"
        if showItemLevel then Security.SafeMethod(LABEL, watchFrame, method, "PLAYER_EQUIPMENT_CHANGED") end
        if showSpec then
            for event in pairs(selfSpecEvents) do Security.SafeMethod(LABEL, watchFrame, method, event) end
        end
    end
    view.watchedSelf = active
end

local function ResetCompact()
    local compact = compactStates[_G.GameTooltip]
    if compact then compact.remaining = 0 end
end

local function ResetView()
    view.data, view.guid, view.unit = nil, nil, nil
    view.name, view.colorKey, view.percent, view.font, view.text = nil, nil, nil, nil, nil
    view.fontIndex, view.fontKey, view.secretPercentShown, view.secretPercentUnavailable = nil, nil, nil, nil
    view.specShown, view.itemLevelShown = nil, nil
    view.refreshQueued = nil
    ResetCompact()
end

local function ClearView()
    WatchTarget(nil, nil)
    WatchSelf(false)
    ResetView()
end

RefreshTarget = function()
    local tooltip = VisibleView()
    if not tooltip then
        StopHover()
        return
    end
    if GUID(view.unit) ~= view.guid then
        RequestRefresh(tooltip)
        StopHover()
        return
    end
    local token, name, colorKey, percent, nativePercent = ReadTarget(view.unit)
    WatchTarget(view.unit, token)
    local showSecret = not view.secretPercentUnavailable and Security.IsSecretValue(nativePercent)
    local wasSecret = view.secretPercentShown == true
    if not showSecret and not wasSecret and name == view.name and colorKey == view.colorKey and percent == view.percent then return end
    if not OwnsTargetLine(tooltip) then
        RequestRefresh(tooltip)
        return
    end
    local text, secretFormat = FormatTarget(name, colorKey, percent, showSecret)
    if not text then
        Security.SafeMethod(LABEL, view.font, "SetText", "")
        RequestRefresh(tooltip)
        return
    end
    local secretShown = secretFormat ~= nil and ShowSecretTargetPercent(secretFormat, text, nativePercent)
    if not secretShown and not Security.SafeMethod(LABEL, view.font, "SetText", text) then return end
    local sizeChanged = name ~= view.name or #text ~= #view.text or wasSecret ~= secretShown
    view.name, view.colorKey, view.percent, view.text = name, colorKey, percent, text
    view.secretPercentShown = secretShown
    stats.targetWrites = stats.targetWrites + 1
    if wasSecret and not secretShown then RequestRefresh(tooltip)
    elseif sizeChanged then Security.SafeMethod(LABEL, tooltip, "Show") end
end

local function FormatTalentBranch(icon, points, maximum)
    local color
    if points == 0 then
        color = "|cff8290a4"
    elseif points == maximum then
        color = "|cffffcb68"
    else
        local ratio = points / maximum
        color = RGB(163 + 64 * ratio, 175 + 59 * ratio, 192 + 51 * ratio)
    end
    return ("%s|T%d:12:12:0:0:64:64:5:59:5:59|t%s%s%d|r"):format(TALENT_ICON_GAP, icon, TALENT_ICON_GAP, color, points)
end

local function ReadSpec(isSelf, unit)
    local talent = YUI.API.Talent
    if not (showSpec and talent) then return end
    local getter = isSelf and talent.GetCurrentConfigurationSpecializationInfo or talent.GetInspectConfigurationSpecializationInfo
    stats.talentReads = stats.talentReads + 1
    local info = Call(getter, unit)
    local name = Text(Field(info, "name"))
    if not name then return end
    local classFile = Text(Field(info, "classFile"))
    local catalog = classFile and talent.ConfigurationCatalog and talent.ConfigurationCatalog[classFile]
    if not catalog then return end
    local a, b, c = Number(Field(info, "points1")), Number(Field(info, "points2")), Number(Field(info, "points3"))
    if not (a and b and c) or math.min(a, b, c) < 0 or a % 1 ~= 0 or b % 1 ~= 0 or c % 1 ~= 0 then return end

    local maximum = math.max(a, b, c)
    local title = maximum == 0 and ("|cffa3afc0" .. T("tooltip.player_spec_unspent", "No points spent"))
        or (ClassColor(classFile) .. name)
    local trees = catalog.trees
    local distribution = "|cff8a96a8(" .. FormatTalentBranch(trees[1].icon, a, maximum)
        .. "|cff8a96a8/" .. FormatTalentBranch(trees[2].icon, b, maximum)
        .. "|cff8a96a8/" .. FormatTalentBranch(trees[3].icon, c, maximum) .. "|cff8a96a8" .. TALENT_ICON_GAP .. ")|r"
    return (T("tooltip.player_spec", "Spec: %s")):format(title .. "|r " .. distribution) .. TALENT_RIGHT_PADDING
end

local function ItemLevelColor(level)
    if level >= ITEM_LEVEL_BASELINE + 3 then return "|cffffad61" end
    if level >= ITEM_LEVEL_BASELINE then return "|cffc49aff" end
    if level >= ITEM_LEVEL_BASELINE - 5 then return "|cff6db6fa" end
    if level >= ITEM_LEVEL_BASELINE - 10 then return "|cff78d99a" end
    if level >= ITEM_LEVEL_BASELINE - 15 then return "|cffe9eef5" end
    return "|cffa8b2c0"
end

local function ReadItemLevelText(unit)
    local paperDoll = YUI.API.PaperDoll
    if not (showItemLevel and paperDoll) then return end
    local info = Call(paperDoll.ReadAverageItemLevel, unit)
    local level = Number(Field(info, "equipped"))
    if not level or level <= 0 then return end
    local displayed = ("%.1f"):format(level)
    -- Values rounded to the same displayed level share a color.
    local color = ItemLevelColor(tonumber(displayed) or level)
    return itemLevelFormat:format(color .. displayed .. "|r")
end

local function ReadPlayer(unit, isSelf)
    return { spec = ReadSpec(isSelf, unit), itemLevelText = ReadItemLevelText(isSelf and "player" or unit) }
end

local function Store(guid, entry, now, retried)
    local previous = cache[guid]
    if previous and previous.expires > now then
        entry.spec = entry.spec or previous.spec
        entry.itemLevelText = entry.itemLevelText or previous.itemLevelText
    end
    if not previous then
        local old = cacheOrder[cacheSlot]
        if old then cache[old] = nil else stats.cacheSize = stats.cacheSize + 1 end
        cacheOrder[cacheSlot] = guid
        cacheSlot = cacheSlot % CACHE_LIMIT + 1
    end
    local complete = (not showSpec or entry.spec) and (not showItemLevel or entry.itemLevelText)
    entry.expires = now + (complete and CACHE_TTL or UNAVAILABLE_TTL)
    if not complete and not retried then entry.retryAt = now + INSPECT_RETRY_DELAY end
    cache[guid] = entry
end

local function CancelTimer()
    if timer then timer:Cancel(); timer, timerAt = nil, nil end
end

local Wake
local function Queue(deadline, now)
    if timer and timerAt <= deadline then return end
    if _G.C_Timer and _G.C_Timer.NewTimer then
        CancelTimer()
        timer = _G.C_Timer.NewTimer(math.max(0, deadline - now), Wake)
        timerAt = deadline
    end
end

local function FinishRequest()
    request = nil
    if inspectListener then YUI.Event:Off(inspectListener); inspectListener = nil end
end

local function AbandonRequest()
    if request then
        nextInspectAt = math.max(nextInspectAt, request.expires)
        FinishRequest()
    end
end

local function EndInspectHover()
    hoverGUID, hoverAt, crowdedHover, attempted, selfEntry = nil, nil, nil, nil, nil
    nextEligibilityAt, eligibilityChecks, waitingNativeFrame = 0, 0, nil
    WatchInspectEligibility()
    if request then
        if timerAt ~= request.expires then
            CancelTimer()
            Queue(request.expires, _G.GetTime())
        end
    else
        CancelTimer()
    end
end

StopHover = function()
    ClearView()
    if request then request.viewClosed = true end
    EndInspectHover()
end

local function StartInspectHover(guid, now)
    local previous = recentHoverTimes[1]
    local index = 1
    while index < 3 and recentHoverGUIDs[index] and recentHoverGUIDs[index] ~= guid do
        index = index + 1
    end
    for slot = index, 2, -1 do
        recentHoverGUIDs[slot] = recentHoverGUIDs[slot - 1]
        recentHoverTimes[slot] = recentHoverTimes[slot - 1]
    end
    recentHoverGUIDs[1], recentHoverTimes[1] = guid, now

    local oldest = recentHoverTimes[3]
    crowdedHover = oldest ~= nil and now - oldest < HOVER_WINDOW
    local delay = crowdedHover and CROWDED_HOVER_DELAY or HOVER_DELAY
    if not previous or now - previous >= HOVER_WINDOW then delay = 0 end
    hoverAt = now + delay
end

local function EligibleInspectAt()
    local handoffUntil = crowdedHover and math.max(crowdedHandoffUntil, closedHandoffUntil) or closedHandoffUntil
    local settledAt = recentHoverTimes[1] + CROWDED_HANDOFF_DELAY
    return math.max(hoverAt, nextInspectAt, math.min(settledAt, handoffUntil))
end

local function NativeInspectBusy(now)
    local frame = _G.InspectFrame
    if not frame then hiddenInspectFrame, hiddenInspectUntil = nil, nil; return false end
    if Public(Method(frame, "IsShown"), "boolean") ~= false then return true end
    local unit = frame.unit
    if Security.IsSecretValue(unit) then return true end
    if unit == nil then hiddenInspectFrame, hiddenInspectUntil = nil, nil; return false end
    if hiddenInspectFrame ~= frame then hiddenInspectFrame, hiddenInspectUntil = frame, now + INSPECT_TIMEOUT end
    return now < hiddenInspectUntil, hiddenInspectUntil
end

local function HoverInspectDeadline(now)
    if not hoverAt or view.guid ~= hoverGUID or attempted then return end
    local entry = cache[view.guid]
    local retryAt = entry and entry.retryAt
    if entry and entry.expires > now and not retryAt then return end
    return math.max(EligibleInspectAt(), externalInspectUntil, nextEligibilityAt, retryAt or 0)
end

local function QueueHoverInspect(now)
    local deadline = HoverInspectDeadline(now)
    if deadline and deadline < math.huge then Queue(deadline, now) end
end

local function DeferEligibility(now)
    eligibilityChecks = eligibilityChecks + 1
    local delay = ELIGIBILITY_RETRY_DELAYS[eligibilityChecks]
    nextEligibilityAt = delay and now + delay or math.huge
    QueueHoverInspect(now)
end

local function OnNativeInspectHidden(frame)
    if waitingNativeFrame ~= frame then return end
    waitingNativeFrame, nextEligibilityAt = nil, 0
    QueueHoverInspect(_G.GetTime())
end

InspectEligibilityChanged = function(event, inDistance)
    if event ~= view.inspectEvent then return end
    if event == "UNIT_DISTANCE_CHECK_UPDATE" and Public(inDistance, "boolean") ~= true then return end
    nextEligibilityAt = 0
    QueueHoverInspect(_G.GetTime())
end

local function CompleteAttempt(tooltip, pending, entry, now)
    Store(pending.guid, entry, now, pending.retried)
    attempted = entry.retryAt == nil
    if entry.spec ~= view.specShown or entry.itemLevelText ~= view.itemLevelShown then RequestRefresh(tooltip) end
    if entry.retryAt then QueueHoverInspect(now) end
end

local function OnTooltipCleared(tooltip)
    if not view.data then return end
    -- A native replacement drops its primary info before ClearLines and renders the next data synchronously.
    if Public(Method(tooltip, "GetPrimaryTooltipData"), "table") == view.data then
        StopHover()
        return
    end
    ResetView()
    if timer or view.watchedSource or view.watchedSelf or hoverGUID then
        local now = _G.GetTime()
        Queue(now, now)
    end
end

local function InspectReady(_, returnedGUID)
    local pending = request
    if not pending or Text(returnedGUID) ~= pending.guid then return end
    local tooltip = CurrentView()
    FinishRequest()
    CancelTimer()
    local now = _G.GetTime()
    if not tooltip or view.guid ~= pending.guid then
        -- A matching reply frees the slot. Require a steadier hover during a sweep.
        if pending.viewClosed or not tooltip then
            closedHandoffUntil = math.max(closedHandoffUntil, pending.expires)
        elseif crowdedHover then
            crowdedHandoffUntil = math.max(crowdedHandoffUntil, pending.expires)
        end
        if not tooltip then StopHover() else QueueHoverInspect(now) end
        return
    end
    if now < pending.expires and not NativeInspectBusy(now)
        and Public(Call(_G.InCombatLockdown), "boolean") == false then
        local entry = ReadPlayer(view.unit, false)
        stats.inspectCompletions = stats.inspectCompletions + 1
        CompleteAttempt(tooltip, pending, entry, now)
    else
        CompleteAttempt(tooltip, pending, {}, now)
    end
end

local function ObserveInspect()
    if sendingInspect or not (showSpec or showItemLevel) then return end
    local now = _G.GetTime()
    externalInspectUntil = now + INSPECT_TIMEOUT
    hiddenInspectFrame, hiddenInspectUntil = _G.InspectFrame, externalInspectUntil
    local pending = request
    if not pending then return end
    FinishRequest()
    CancelTimer()
    local tooltip = CurrentView()
    if not tooltip then StopHover(); return end
    if pending.guid == view.guid then
        CompleteAttempt(tooltip, pending, {}, now)
    else
        QueueHoverInspect(now)
    end
end

Wake = function()
    timer, timerAt = nil, nil
    local now = _G.GetTime()
    local tooltip = CurrentView()
    if request and now >= request.expires then
        local pending = request
        FinishRequest()
        stats.inspectTimeouts = stats.inspectTimeouts + 1
        if tooltip and pending.guid == view.guid then CompleteAttempt(tooltip, pending, {}, now) end
    end
    if not tooltip then StopHover(); return end
    if request then Queue(request.expires, now); return end
    local deadline = HoverInspectDeadline(now)
    if not deadline or deadline == math.huge then return end
    if now < deadline then Queue(deadline, now); return end
    local busy, busyUntil = NativeInspectBusy(now)
    if busy then
        WatchInspectEligibility()
        if busyUntil then
            nextEligibilityAt = busyUntil
            QueueHoverInspect(now)
        else
            local frame = _G.InspectFrame
            if nativeInspectHook ~= frame and Security.SafeMethod(LABEL, frame, "HookScript", "OnHide", OnNativeInspectHidden) then
                nativeInspectHook = frame
            end
            if nativeInspectHook == frame then
                waitingNativeFrame, nextEligibilityAt = frame, math.huge
            else
                DeferEligibility(now)
            end
        end
        return
    end
    if Public(Call(_G.InCombatLockdown), "boolean") ~= false then
        WatchInspectEligibility("PLAYER_REGEN_ENABLED")
        if view.inspectEvent then nextEligibilityAt = math.huge else DeferEligibility(now) end
        return
    end
    local unit = view.unit
    if Public(Call(_G.UnitCanAttack, "player", unit), "boolean") ~= false
        or type(_G.NotifyInspect) ~= "function" or not YUI.Event then
        WatchInspectEligibility()
        attempted = true
        return
    end
    if Public(Call(_G.UnitIsVisible, unit), "boolean") ~= true or Public(Call(_G.CanInspect, unit), "boolean") ~= true then
        WatchInspectEligibility("UNIT_DISTANCE_CHECK_UPDATE", unit)
        DeferEligibility(now)
        return
    end
    WatchInspectEligibility()
    nextEligibilityAt, eligibilityChecks, waitingNativeFrame = 0, 0, nil
    attempted = true
    local entry = cache[view.guid]
    local retried = entry and entry.retryAt ~= nil
    inspectListener = YUI.Event:On("INSPECT_READY", InspectReady, Controller)
    if not inspectListener then return end
    if retried then entry.retryAt = nil end
    local pending = { guid = view.guid, expires = now + INSPECT_TIMEOUT, retried = retried }
    request = pending
    nextInspectAt = now + INSPECT_INTERVAL
    sendingInspect = true
    local ok = Security.SafeCall(LABEL, _G.NotifyInspect, unit)
    sendingInspect = false
    if not ok then
        FinishRequest()
        CompleteAttempt(tooltip, pending, {}, now)
        return
    end
    stats.inspectRequests = stats.inspectRequests + 1
    if request then Queue(request.expires, now) end
end

local function CleanLine(text)
    return text:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|cn[%w_]+:", ""):gsub("|r", ""):match("^%s*(.-)%s*$")
end

local function FactionAtlasMarkup(atlas)
    local getAtlasInfo = _G.C_Texture and _G.C_Texture.GetAtlasInfo
    local info = Call(getAtlasInfo, atlas)
    local width, height = Number(Field(info, "width")), Number(Field(info, "height"))
    if not (width and height and width > 0 and height > 0) then return end

    local displayHeight = 13
    local displayWidth = math.max(1, math.floor(displayHeight * width / height + 0.5))
    return ("|A:%s:%d:%d|a"):format(atlas, displayHeight, displayWidth)
end

local factionIcons = {
    Alliance = FactionAtlasMarkup("UI-HUD-UnitFrame-SmallCircle-Alliance") or FactionAtlasMarkup("MountJournalIcons-Alliance"),
    Horde = FactionAtlasMarkup("UI-HUD-UnitFrame-SmallCircle-Horde") or FactionAtlasMarkup("MountJournalIcons-Horde"),
}

local function PublicFaction(unit)
    local tag, name = Call(_G.UnitFactionGroup, unit)
    tag, name = Text(tag), Text(name)
    local color = WHITE
    if tag == "Alliance" then
        name, color = name or Text(_G.FACTION_ALLIANCE) or Text(_G.ALLIANCE), "|cff599eff"
    elseif tag == "Horde" then
        name, color = name or Text(_G.FACTION_HORDE) or Text(_G.HORDE), "|cffff6464"
    end
    return name, factionIcons[tag] or (name and color .. name .. "|r")
end

local MatchesPlainLevel
local function CountPlainDetails(compact, lines, types)
    local levelSeen, classCount, factionCount = false, 0, 0
    for index = 1, COMPACT_LINE_LIMIT do
        local line = rawget(lines, index)
        if not Security.IsSecretValue(line) and line == nil then break end
        local kind = Field(line, "type")
        if not Security.IsSecretValue(kind) then
            if kind == types.UnitLevel then
                levelSeen = true
            elseif kind == nil or kind == types.None then
                local left, right = Text(Field(line, "leftText")), Field(line, "rightText")
                if left and not Security.IsSecretValue(right) and (right == nil or right == "") then
                    local plain = CleanLine(left)
                    if levelSeen then
                        if plain == compact.class then classCount = classCount + 1 end
                        if plain == compact.faction then factionCount = factionCount + 1 end
                    elseif index > 1 and compact.plainLevel and MatchesPlainLevel(compact, plain) then
                        levelSeen = true
                    end
                end
            end
        end
    end
    return classCount, factionCount
end

local function PrepareCompact(tooltip, data)
    if not compactPlayer or not PlayerTooltip or not PlayerTooltip.IsPrimaryForeverUnit(tooltip, data) then return end
    ResetCompact()
    local _, unit = PlayerTooltip.ResolveUnit(tooltip, data)
    if not unit or Public(Call(_G.UnitIsPlayer, unit), "boolean") ~= true then return end

    local class, classFile = Call(_G.UnitClass, unit)
    class, classFile = Text(class), Text(classFile)
    local faction, factionText = PublicFaction(unit)
    local race = Text(Call(_G.UnitRace, unit))
    local level = Number(Call(_G.UnitEffectiveLevel, unit)) or Number(Call(_G.UnitLevel, unit))
    if not (class and race and level and level > 0) then return end

    local lines = Public(Field(data, "lines"), "table")
    if not lines then return end
    local types = _G.Enum.TooltipDataLineType
    local hasName, hasLevel, canMatchText = false, false, true
    -- Line pre-calls run in order, so check for structured rows before accepting a text match.
    for index = 1, COMPACT_LINE_LIMIT do
        local line = rawget(lines, index)
        if Security.IsSecretValue(line) then
            canMatchText = false
        elseif line == nil then
            break
        else
            local kind = Field(line, "type")
            if Security.IsSecretValue(kind) then
                canMatchText = false
            elseif kind ~= nil then
                hasName = hasName or kind == types.UnitName
                hasLevel = hasLevel or kind == types.UnitLevel
                if hasName and hasLevel then break end
            end
        end
    end

    local compact = compactStates[tooltip]
    if not compact then
        compact = {}
        compactStates[tooltip] = compact
    end
    compact.remaining = COMPACT_LINE_LIMIT
    compact.class, compact.race, compact.level, compact.faction = class, race, level, faction
    compact.classText = (colorPlayer and ClassColor(classFile) or WHITE) .. class .. "|r"
    compact.factionText = factionText
    compact.plainName = canMatchText and not hasName and factionText and Text(Call(_G.UnitName, unit)) or nil
    compact.plainLevel = canMatchText and not hasLevel
    if compact.plainLevel then
        local template = Text(_G.UNIT_LEVEL_TEMPLATE)
        compact.levelPrefix = template and Text(Call(string.format, template, level))
        compact.levelLabel = Text(_G.LEVEL) or "Level"
        compact.playerLabel = Text(_G.PLAYER)
    end
    compact.classMatches, compact.factionMatches = CountPlainDetails(compact, lines, types)
    if compact.factionMatches > 1 then compact.factionText = nil end
    compact.nameWritten, compact.levelSeen, compact.levelWritten = nil, nil, nil
    compact.classConsumed, compact.factionConsumed = nil, nil
end

MatchesPlainLevel = function(compact, text)
    local prefix = compact.levelPrefix
    local detail
    if prefix and text:sub(1, #prefix) == prefix then
        detail = text:sub(#prefix + 1):match("^%s+(.+)$")
    end
    if not detail then
        local label = compact.levelLabel
        if text:sub(1, #label) ~= label then return false end
        local level
        level, detail = text:sub(#label + 1):match("^%s*(%d+)%s+(.+)$")
        if tonumber(level) ~= compact.level then return false end
    end
    if detail == compact.race then return true end
    local race, player = detail:match("^(.-)%s*%(([^()]*)%)$")
    if not race then race, player = detail:match("^(.-)%s*（(.-)）$") end
    return race == compact.race and player == compact.playerLabel
end

local function CompactLine(tooltip, line)
    local compact = tooltip == _G.GameTooltip and compactStates[tooltip]
    if not compact or compact.remaining <= 0 then return end
    local first = compact.remaining == COMPACT_LINE_LIMIT
    compact.remaining = compact.remaining - 1
    local kind = Field(line, "type")
    if Security.IsSecretValue(kind) then return end
    local types = _G.Enum.TooltipDataLineType
    local typedName = kind ~= nil and kind == types.UnitName
    local typedLevel = kind ~= nil and kind == types.UnitLevel
    local plain = kind == nil or kind == types.None
    if not (typedName or typedLevel or plain) then return end
    if typedLevel then compact.levelSeen = true end
    local right = Field(line, "rightText")
    if Security.IsSecretValue(right) or (right ~= nil and right ~= "") then return end
    local left = Text(Field(line, "leftText"))
    if not left then return end
    local plainText = plain and CleanLine(left)

    if compact.factionText and not compact.nameWritten and (typedName or (first and plainText == compact.plainName)) then
        local color = Field(line, "leftColor")
        if Security.IsSecretValue(color) then return end
        local r, g, b = 1, 1, 1
        if color then
            r, g, b = Number(Field(color, "r")), Number(Field(color, "g")), Number(Field(color, "b"))
        end
        if r and g and b then
            compact.nameWritten = Security.SafeMethod(LABEL, tooltip, "AddDoubleLine", left, compact.factionText, r, g, b, 1, 1, 1)
            return compact.nameWritten
        end
    elseif not compact.levelWritten and (typedLevel or (plainText and not first
        and compact.plainLevel and MatchesPlainLevel(compact, plainText))) then
        compact.levelSeen = true
        if compact.classMatches > 1 then return end
        local prefix, race = "", compact.race
        if colorPlayer then
            prefix = LevelDifficultyColor(compact.level)
            race = "|r" .. RACE_COLOR .. race .. "|r"
        end
        local text = prefix .. (T("tooltip.compact_level", "%d · %s · %s")):format(compact.level, race, compact.classText)
        compact.levelWritten = Security.SafeMethod(LABEL, tooltip, "AddLine", text, 1, 1, 1)
        return compact.levelWritten
    elseif compact.levelWritten and compact.classMatches == 1 and not compact.classConsumed and plainText == compact.class then
        compact.classConsumed = true
        return true
    elseif compact.nameWritten and compact.levelSeen and compact.factionMatches == 1
        and not compact.factionConsumed and plainText == compact.faction then
        compact.factionConsumed = true
        return true
    end
end

function Controller.IsActive()
    return showSpec or showItemLevel or showTargetName or showTargetHealth or compactPlayer
end

function Controller.Process(tooltip, data, guid, unit, isPlayer)
    if not Controller.IsActive() or not PlayerTooltip or not PlayerTooltip.IsPrimaryForeverUnit(tooltip, data) then return end
    ResetCompact()
    if not (guid and unit) then StopHover(); return end
    if view.data ~= data then ResetView() end
    local showPlayer = isPlayer and (showSpec or showItemLevel)
    local isSelf = showPlayer and guid == GUID("player") or false
    local now = showPlayer and _G.GetTime()
    local entry = showPlayer and cache[guid]
    local needsInspect = showPlayer and not isSelf and (not entry or entry.expires <= now or entry.retryAt)
    if not showPlayer or (hoverGUID and hoverGUID ~= guid) then EndInspectHover() end
    view.data, view.guid, view.unit = data, guid, unit
    if view.inspectEventUnit and view.inspectEventUnit ~= unit then
        WatchInspectEligibility(view.inspectEvent, unit)
    end
    WatchSelf(isSelf)
    if showPlayer then
        hoverGUID = guid
        if isSelf then
            selfEntry = selfEntry or ReadPlayer("player", true)
            entry = selfEntry
        elseif needsInspect then
            if entry and entry.expires <= now then entry = nil end
            if not hoverAt then StartInspectHover(guid, now) end
        end
        if request then
            Queue(request.expires, now)
        elseif needsInspect then
            QueueHoverInspect(now)
        end
        if entry then
            view.specShown, view.itemLevelShown = entry.spec, entry.itemLevelText
            if entry.spec then Security.SafeMethod(LABEL, tooltip, "AddLine", GOLD .. entry.spec .. "|r", 1, 1, 1) end
            if entry.itemLevelText then
                Security.SafeMethod(LABEL, tooltip, "AddLine", entry.itemLevelText, 1, 212 / 255, 61 / 255)
            end
        end
    end
    if showTargetName or showTargetHealth then
        local token, name, colorKey, percent, nativePercent = ReadTarget(unit)
        WatchTarget(unit, token)
        local showSecret = not view.secretPercentUnavailable and Security.IsSecretValue(nativePercent)
        local text, secretFormat = FormatTarget(name, colorKey, percent, showSecret)
        if text then
            local initialText = text ~= "" and text or " "
            if Security.SafeMethod(LABEL, tooltip, "AddLine", initialText, 1, 1, 1, true) then
                local index = Number(Method(tooltip, "NumLines"))
                view.fontIndex = index
                view.fontKey = index and "GameTooltipTextLeft" .. index
                view.font = view.fontKey and _G[view.fontKey]
                view.secretPercentShown = secretFormat ~= nil and ShowSecretTargetPercent(secretFormat, text, nativePercent)
                view.name, view.colorKey, view.percent, view.text = name, colorKey, percent, initialText
                stats.targetWrites = stats.targetWrites + 1
            end
        end
    end
end

local function EndOnReplacement(tooltip, data)
    if not (view.watchedSource or hoverGUID or request) or Security.IsSecretValue(tooltip) or tooltip ~= _G.GameTooltip then return end
    local primary = Public(Method(tooltip, "GetPrimaryTooltipData"), "table")
    if primary and not Security.IsSecretValue(data) and primary ~= data then return end
    if view.data and primary == view.data and IsAllowed(tooltip) then return end
    StopHover()
end

function Controller.Configure(config, enabled)
    local spec = enabled and config.tooltipPlayerSpec == true or false
    local itemLevel = enabled and config.tooltipPlayerItemLevel == true or false
    local targetName = enabled and config.tooltipUnitTarget == true or false
    local targetHealth = enabled and config.tooltipUnitTargetHealth == true or false
    local compactEnabled = enabled and config.tooltipCompactPlayer == true or false
    local color = config.playerTooltipColorEnabled ~= false
    if spec == showSpec and itemLevel == showItemLevel and targetName == showTargetName and targetHealth == showTargetHealth
        and compactEnabled == compactPlayer and color == colorPlayer then return end
    local tooltip = CurrentView()
    AbandonRequest()
    StopHover()
    if spec ~= showSpec or itemLevel ~= showItemLevel then
        cache, cacheOrder, cacheSlot, stats.cacheSize = {}, {}, 1, 0
        recentHoverGUIDs, recentHoverTimes = {}, {}
        crowdedHandoffUntil, closedHandoffUntil = 0, 0
    end
    showSpec, showItemLevel, compactPlayer, colorPlayer = spec, itemLevel, compactEnabled, color
    showTargetName, showTargetHealth = targetName, targetHealth
    if Controller.IsActive() and not tooltipHooks then
        local frame = _G.GameTooltip
        local processor = _G.TooltipDataProcessor
        if frame and frame.HookScript and processor and processor.AllTypes then
            Security.SafeMethod(LABEL, frame, "HookScript", "OnHide", StopHover)
            Security.SafeMethod(LABEL, frame, "HookScript", "OnTooltipCleared", OnTooltipCleared)
            processor.AddTooltipPostCall(processor.AllTypes, EndOnReplacement)
            tooltipHooks = true
        end
    end
    if Controller.IsActive() and not fadeHook then
        fadeHook = Security.SafeHook(LABEL, _G.GameTooltip, "FadeOut", StopHover)
    end
    if (spec or itemLevel) and not inspectObserved then
        inspectObserved = Security.SafeHook(LABEL, _G, "NotifyInspect", ObserveInspect)
    end
    if compactEnabled and not compactHooks then
        local processor, enum = _G.TooltipDataProcessor, _G.Enum
        local types, lineTypes = enum and enum.TooltipDataType, enum and enum.TooltipDataLineType
        if processor and processor.AddTooltipPreCall and processor.AddLinePreCall and processor.AllTypes and types and lineTypes then
            processor.AddTooltipPreCall(types.Unit, PrepareCompact)
            processor.AddLinePreCall(processor.AllTypes, CompactLine)
            compactHooks = true
        end
    end
    if tooltip then RequestRefresh(tooltip) end
end

function Controller.GetDiagnostics()
    return { inspectRequests = stats.inspectRequests, inspectCompletions = stats.inspectCompletions,
        inspectTimeouts = stats.inspectTimeouts, talentReads = stats.talentReads, targetWrites = stats.targetWrites,
        cacheSize = stats.cacheSize, timerActive = timer ~= nil, inspectPending = request ~= nil,
        targetWatched = view.watchedSource ~= nil }
end
