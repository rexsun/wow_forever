local ADDON_NAME, addonTable = ...
local YUI = _G.YUI or addonTable
if not YUI or not (YUI.IsForever or YUI.IsRetail) or not YUI.Components or not YUI.GUI2 then return end
local Components, GUI2, Model = YUI.Components, YUI.GUI2, YUI.ExperienceBarModel
local Styles, Buffs = YUI.ExperienceBarStyles, YUI.ExperienceBarBuffs
local L = YUI.Locale:Get("ExperienceBar")
local PRODUCT = YUI:GetAddonProductId(ADDON_NAME, "suite") or "suite"
local KEY, LAYOUT, MODULE = "ExperienceBar", "yui.component.experiencebar", "component.experiencebar"
local LSM = LibStub and LibStub("LibSharedMedia-3.0", true)
local Native = YUI.API and YUI.API.BlizzardUI
local System = YUI.API and YUI.API.System
local RESTED_NOTICE_INTERVAL = 600
local defaults = {
    barStyle = "original", textLayout = "classic", styleHeight = 4,
    buffPosition = "bl", buffSize = 30,
    layout = "left", ring = "fineSilver", width = 400, diameter = 48, height = 20,
    font = "默认", outline = "OUTLINE", shadow = true,
    textStyle = "outlineShadow", detailFont = "默认", detailTextStyle = "none",
    levelSize = 20, barSize = 14, detailSize = 14, barTextOffsetY = 16,
    detailBackgroundAlpha = 0.9, showDetailHints = true, showDetailLevel = true,
    levelFormat = "auto", showLevel = true, showNextLevel = true, showRestedPercent = true,
    showBuffCount = true, showBuffTime = true, showBuffMissing = true,
    levelTextOffsetX = 0, levelTextOffsetY = 0, barTextOffsetX = 0, etaTextOffsetX = 0,
    textOffsets = {},
    levelColor = { 1, 0.85, 0.52, 1 }, barColor = { 1, 1, 1, 1 }, detailColor = { 239/255, 239/255, 239/255, 1 },
    texture = " |cFFFF00FFY|r|cFFFF6666U|r|cFFFF9900I|r |CFFBA55D3Solid|r", gradient = false, vertical = false,
    startColor = { 167/255, 76/255, 235/255, 1 }, endColor = { 167/255, 76/255, 235/255, 1 },
    backgroundColor = { 0.055, 0.047, 0.067, 1 },
    borderColor = { 0.32, 0.34, 0.38, 1 },
    hideMax = true, hideNative = true, showPercent = true, showETA = true, showKills = true,
    hoverEnabled = true, pinEnabled = true, showCompleted = true,
    showRested = true, notifyRestedDepleted = true,
    restedColor = { 44/255, 146/255, 235/255, 1 }, questColor = { 244/255, 139/255, 52/255, 1 },
    restedGradient = false, restedVertical = false, restedEndColor = { 44/255, 146/255, 235/255, 1 },
    questGradient = false, questVertical = false, questEndColor = { 244/255, 139/255, 52/255, 1 },
    details = { xp = true, remaining = true, rate = true, rested = true, kills = true,
        completed = true, incomplete = true, projected = true,
        levelTime = true, sessionTime = true, gained = true },
}
-- Client-native regions: FDID, UV bounds, aspect ratio and interior radius.
local rings = {
    thin = { 4417031, 1440/2048, 1723/2048, 0/2048, 283/2048, 283/283, 0.46 },
    services = { 1146909, 259/1024, 333/1024, 868.5/1024, 942.5/1024, 74/74.0, 0.43 },
    portrait = { 1729779, 5/256, 183/256, 5.5/256, 183.5/256, 178/178.0, 0.45 },
    faceted = { 4417031, 271/2048, 398/2048, 529/2048, 658/2048, 127/129, 0.35 },
    medal = { 1114519, 623/1024, 740/1024, 574/1024, 686/1024, 117/112, 0.4 },
    stable = { 5551744, 1468/2048, 1604/2048, 24/2048, 160/2048, 136/136, 0.43 },
    journeys = { 7486942, 54/2048, 167/2048, 216/2048, 329/2048, 113/113, 0.4 },
    fineSilver = { 4417031, 405/2048, 475/2048, 528/2048, 601/2048, 70/73, 0.45 },
    islandRing = { 2053904, 130/2048, 188/2048, 393/512, 455/512, 58/62, 0.4 },
    challengeRing = { 1061072, 0/1024, 64/1024, 434/512, 500/512, 64/66, 0.44 },
    braid = { 1114519, 265/1024, 344/1024, 885/1024, 964/1024, 79/79, 0.36 },
    laurel = { 1114519, 0/1024, 95/1024, 812/1024, 909/1024, 95/97, 0.29 },
    runic = { 1114519, 508/1024, 622/1024, 320/1024, 435/1024, 114/115, 0.29 },
    arcane = { 1114519, 248/1024, 371/1024, 75/1024, 195/1024, 123/120, 0.28 },
    gear = { 1114519, 745/1024, 864/1024, 691/1024, 807/1024, 119/116, 0.28 },
    cross = { 1114519, 0/1024, 122/1024, 687/1024, 812/1024, 122/125, 0.29 },
    frost = { 1114519, 0/1024, 121/1024, 572/1024, 691/1024, 121/119, 0.27 },
}
local ringOrder = { "thin", "services", "portrait", "faceted", "medal", "stable", "journeys", "fineSilver", "islandRing", "challengeRing", "braid", "laurel", "runic", "arcane", "gear", "cross", "frost" }

local layouts = { left = true, right = true, center = true, plain = true }
local buffPositions = { left = true, right = true, bl = true, br = true, tl = true, tr = true }
local buffOptions = { showBuffs = true }
local body, hasBuffs, buffMode, modern
local cornerBits = { left = 10, right = 5, center = 5, plain = 15 }
local detailKeys = { "xp", "remaining", "rate", "rested", "completed", "incomplete", "projected", "levelTime", "sessionTime", "gained", "kills" }
local owner, state = {}, {}
local active, preview, pinned, hovering = false, false, false, false
local frame, track, fill, badge, ring, levelText, percentText, panel, hint
local originalText = {}
local panelDragging, panelDragged = false, false
local prediction
local secondFill, secondPrediction
local restedOverlay, secondRestedOverlay
local questMarker, secondQuestMarker
local colorPreview = false
local previewStats = { xp = 210000, maximum = 600000, gained = 36000, started = 0, levelSeconds = 2400, levelTimeAt = 720 }
local function PreviewSeconds() return modern and 2280 or 7800 end
local dragging, suppressClick = false, false
local well, backing, secondTrack, secondWell
local rows = {}
local summary = {}
local detailGroups = { { "xp", "remaining", "rested", "kills" }, { "completed", "incomplete", "projected" }, { "rate", "gained", "sessionTime", "levelTime" } }
local separators = {}
local joins = {}
local trackPixel
local db, pending, leaveTimer, timeTimer
local timeDue, bonusExpiry
local restedNoticeEnabled, restedCheckPending, hadRestedXP = false, false, nil
local enteredWorld = false
local etaRefreshNeeded = false
local questsDirty, completed, incomplete = true, nil, nil
local refreshCount, eventCount, listeners = 0, 0, 0
local Render, ApplyAppearance, SyncTimeRefresh
local levelFormats = { auto = true, lv = true, suffix = true, number = true }

local function Now() return GetTime() end
local function TextOffset(value, fallback)
    return math.max(-40, math.min(40, tonumber(value) or fallback or 0))
end

local function Config()
    local config = Components:EnsureConfig("ExperienceBar_Config", defaults, PRODUCT)
    if not Styles or not Styles.ValidStyle(config.barStyle) then config.barStyle = defaults.barStyle end
    if not Styles or not Styles.ValidLayout(config.textLayout) then config.textLayout = defaults.textLayout end
    config.styleHeight = math.max(4, math.min(64, tonumber(config.styleHeight) or defaults.styleHeight))
    config.buffPosition = buffPositions[config.buffPosition] and config.buffPosition or defaults.buffPosition
    config.buffSize = math.max(20, math.min(64, tonumber(config.buffSize) or defaults.buffSize))
    if type(config.showBuffs) ~= "boolean" then config.showBuffs = nil end
    config.layout = layouts[config.layout] and config.layout or defaults.layout
    config.ring = rings[config.ring] and config.ring or defaults.ring
    config.levelSize = math.max(12, math.min(36, tonumber(config.levelSize) or defaults.levelSize))
    if not levelFormats[config.levelFormat] then config.levelFormat = "auto" end
    config.levelTextOffsetX = TextOffset(config.levelTextOffsetX)
    config.levelTextOffsetY = TextOffset(config.levelTextOffsetY)
    config.barSize = math.max(9, math.min(22, tonumber(config.barSize) or defaults.barSize))
    config.barTextOffsetX = TextOffset(config.barTextOffsetX)
    config.barTextOffsetY = math.max(-20, math.min(20, tonumber(config.barTextOffsetY) or defaults.barTextOffsetY))
    config.etaTextOffsetX = TextOffset(config.etaTextOffsetX)
    -- 旧配置的两段文字共用一个 Y。首次读取后分别调节，保留原有位置。
    config.etaTextOffsetY = TextOffset(config.etaTextOffsetY, config.barTextOffsetY)
    if type(config.textOffsets) ~= "table" then config.textOffsets = {} end
    if type(config.textOffsets[config.textLayout]) ~= "table" then config.textOffsets[config.textLayout] = nil end
    config.detailSize = math.max(9, math.min(20, tonumber(config.detailSize) or defaults.detailSize))
    config.detailBackgroundAlpha = math.max(0, math.min(1, tonumber(config.detailBackgroundAlpha) or defaults.detailBackgroundAlpha))
    if config.outline ~= "" and config.outline ~= "OUTLINE" and config.outline ~= "THICKOUTLINE" then config.outline = "OUTLINE" end
    config.width = math.max(300, math.min(700, tonumber(config.width) or defaults.width))
    config.diameter = math.max(36, math.min(80, tonumber(config.diameter) or defaults.diameter))
    config.height = math.max(4, math.min(64, tonumber(config.height) or defaults.height))
    for _, key in ipairs({ "startColor", "endColor", "backgroundColor", "borderColor", "levelColor", "barColor", "detailColor", "restedColor", "questColor", "restedEndColor", "questEndColor" }) do
        if type(config[key]) ~= "table" then config[key] = {} end
        for i = 1, 4 do config[key][i] = math.max(0, math.min(1, tonumber(config[key][i]) or defaults[key][i])) end
    end
    if not config.textStyle then
        config.textStyle = config.outline == "THICKOUTLINE" and "thick"
            or config.outline == "OUTLINE" and (config.shadow and "outlineShadow" or "outline")
            or (config.shadow and "shadow" or "none")
    end
    config.detailFont = config.detailFont or config.font
    config.detailTextStyle = config.detailTextStyle or config.textStyle
    if type(config.details) ~= "table" then config.details = {} end
    return config
end

-- Until explicitly selected, the original profile keeps its exact footprint.
local function WantsBuffs(config)
    if config.showBuffs ~= nil then return config.showBuffs end
    return config.barStyle ~= "original"
end

local function StopBuffs()
    if buffMode then Buffs:Stop(); buffMode = nil end
    bonusExpiry = nil
end

local function Flush()
    pending = nil
    if active then Render() end
end

local function QueueRefresh()
    if not active or pending then return end
    pending = C_Timer.NewTimer(0.05, Flush)
end

local function SyncBuffs(force)
    if not Buffs or not Buffs.supported or not frame:IsVisible() then return end
    local sample = preview or colorPreview
    local needsKills = db.showKills or (db.details.kills and (pinned or (hovering and db.hoverEnabled)))
    local mode = hasBuffs and (sample and "preview" or "live")
        or (not sample and needsKills and "bonus")
    if not mode then return StopBuffs() end
    if force or buffMode ~= mode then
        Buffs:Apply(hasBuffs and body or frame, buffOptions, sample, QueueRefresh)
        buffMode = mode
    end
end

local function BadgeLayout()
    return db.showLevel and db.layout or "plain"
end

local function CancelTimers()
    if pending then pending:Cancel(); pending = nil end
    if leaveTimer then leaveTimer:Cancel(); leaveTimer = nil end
    if timeTimer then timeTimer:Cancel(); timeTimer = nil end
    timeDue = nil
end

local function Text(region, value)
    if region:GetText() ~= value then region:SetText(value) end
end

local function Number(value)
    if not value then return "—" end
    local text = string.format("%.0f", math.floor(value + 0.5))
    return (text:reverse():gsub("(%d%d%d)", "%1,"):reverse():gsub("^,", ""))
end

local function Tint(text, color, brightness)
    brightness = brightness or 1
    return string.format("|cff%02x%02x%02x%s|r", math.floor(color[1] * brightness * 255 + 0.5),
        math.floor(color[2] * brightness * 255 + 0.5), math.floor(color[3] * brightness * 255 + 0.5), text)
end

local function Percent(value, plus, maximum)
    maximum = maximum or state.maximum
    if not value or not maximum or maximum <= 0 then return "" end
    return string.format(plus and "+%.1f%%" or "%.1f%%", value / maximum * 100)
end

local function WithPercent(value, plus, maximum, color, prefix)
    local percent = Percent(value, plus, maximum)
    return (prefix or Number(value)) .. (percent ~= "" and Tint("（" .. percent .. "）", color or db.detailColor) or "")
end

local function Duration(seconds, roundUp)
    if not seconds then return "—" end
    local minutes = math.max(0, roundUp and math.ceil(seconds / 60) or math.floor(seconds / 60))
    if minutes < 60 then return string.format(L["time.minutes"], minutes) end
    return string.format(L["time.hoursMinutes"], math.floor(minutes / 60), minutes % 60)
end

local function ScanQuests()
    questsDirty = false
    completed, incomplete = nil, nil
    if not C_QuestLog or not C_QuestLog.GetNumQuestLogEntries or not C_QuestLog.GetInfo
        or not C_QuestLog.IsComplete or not GetQuestLogRewardXP then return end
    local count = Model.ReadNumber(C_QuestLog.GetNumQuestLogEntries)
    if not count then return end
    local done, todo = 0, 0
    for index = 1, math.min(count, 200) do
        local info = C_QuestLog.GetInfo(index)
        if info and not info.isHeader and info.questID then
            local reward = Model.ReadNumber(GetQuestLogRewardXP, info.questID)
            if not reward then return end
            local isComplete = C_QuestLog.IsComplete(info.questID)
            if issecretvalue and issecretvalue(isComplete) then return end
            if isComplete then done = done + reward else todo = todo + reward end
        end
    end
    completed, incomplete = done, todo
end

local function SetDetails(show)
    if panel then panel:SetShown((show or colorPreview) and frame:IsShown()) end
    if not show and buffMode == "bonus" and not db.showKills then StopBuffs() end
    if SyncTimeRefresh then SyncTimeRefresh() end
end

local function OnTimeRefresh()
    timeTimer, timeDue = nil, nil
    if active then Render() end
end

SyncTimeRefresh = function()
    local visible = active and frame and frame:IsShown() and not preview and not colorPreview
    local details = visible and panel and panel:IsShown()
    local clock = visible and ((db.showETA and etaRefreshNeeded)
        or (details and (db.details.rate or db.details.levelTime or db.details.sessionTime)))
    local expires = visible and (db.showKills or (details and db.details.kills)) and bonusExpiry
    -- 时间信息与加成到期共用一个唤醒点。普通经验更新不能把已有的分钟刷新推迟。
    if not clock and not expires then
        if timeTimer then timeTimer:Cancel(); timeTimer, timeDue = nil, nil end
        return
    end
    local now = Now()
    local due = clock and now + 60 or expires
    if expires and expires < due then due = expires end
    if timeTimer then
        if timeDue == due or (clock and timeDue < due) then return end
        timeTimer:Cancel()
    end
    timeDue = due
    timeTimer = C_Timer.NewTimer(math.max(0.05, due - now), OnTimeRefresh)
end

local function SessionStore()
    local database = YUI.DB and YUI.DB:GetAceDB(PRODUCT)
    return database and database.char
end

local function ResetRestedNotice(enabled)
    if restedNoticeEnabled and YUI.InfoOutput then YUI.InfoOutput:ClearOwner(owner) end
    restedNoticeEnabled, restedCheckPending, hadRestedXP = enabled, enabled, nil
end

local function ObserveRestedXP(amount)
    local depleted = hadRestedXP and amount == 0
    hadRestedXP = amount > 0
    if not depleted then return end

    local output, store = YUI.InfoOutput, SessionStore()
    if not output or not store then return end
    local now = System and System.GetServerTime() or time()
    local last = Model.Number(store.experienceBarRestedNoticeAt)
    if last and now - last < RESTED_NOTICE_INTERVAL then return end

    local color = db.restedColor
    if output:Push(owner, L["notice.restedDepleted"], { color = { color[1], color[2], color[3], 1 } }) then
        store.experienceBarRestedNoticeAt = now
    end
end

local function FinishLeave()
    leaveTimer = nil
    if not hovering and not pinned and not panelDragging then SetDetails(false) end
end

local function Enter()
    hovering = true
    if leaveTimer then leaveTimer:Cancel(); leaveTimer = nil end
    if (active or preview) and (db.hoverEnabled or pinned) then Render(); SetDetails(true) end
end

local function Leave()
    hovering = false
    if leaveTimer then leaveTimer:Cancel() end
    leaveTimer = C_Timer.NewTimer(0.2, FinishLeave)
end

local function OpenSettings()
    if YUI.Settings and YUI.Settings.OpenComponentFeature then YUI.Settings:OpenComponentFeature(KEY) end
end

local function Click(self, button)
    if self == panel and panelDragged and button ~= "RightButton" then panelDragged = false; return end
    if suppressClick then suppressClick = false; return end
    if button == "RightButton" then OpenSettings(); return end
    if not db.pinEnabled and not pinned then return end
    pinned = not pinned
    Render()
    SetDetails(pinned or (hovering and db.hoverEnabled))
end

local function RefreshPanel()
    if not active and not preview and not colorPreview then
        if panel.SetCornerRadius then panel:SetCornerRadius(0) end
        return
    end
    local r, g, b = GUI2:GetColor("color.surface.popup")
    panel.background:SetColorTexture(r, g, b, db.detailBackgroundAlpha)
    panel.pinned = pinned and not colorPreview
    if panel.pinned then
        GUI2:SetBorderColor(panel, 1, .78, .32, .96)
    else
        GUI2:SetBorderColor(panel, "color.border.default")
    end
    if panel.SetCornerRadius then
        local mode = db.detailCornerMode
        panel:SetCornerRadius(mode == "square" and 0 or mode == "rounded" and 6 or nil)
    end
end

-- 保存相对屏幕左上角的位置。面板内容和界面缩放都可能变化，重排时再次限位。
local function PositionPanel(save)
    if panelDragging then return end
    local position = db.detailPosition
    local scale = panel:GetEffectiveScale() / UIParent:GetEffectiveScale()
    local width, height = UIParent:GetWidth() / scale, UIParent:GetHeight() / scale
    local x, y
    if save then
        local top = panel:GetTop()
        x, y = panel:GetLeft(), top and height - top
    elseif type(position) == "table" then
        x, y = Model.Number(position.x), Model.Number(position.y)
    end
    panel:ClearAllPoints()
    if x and y then
        x = math.max(0, math.min(x, width - panel:GetWidth()))
        y = math.max(0, math.min(y, height - panel:GetHeight()))
        panel:SetPoint("TOPLEFT", UIParent, "TOPLEFT", x, -y)
        if save then db.detailPosition = { x = x, y = y } end
        return
    end
    local below = not frame:GetBottom() or frame:GetBottom() > panel:GetHeight() + 12
    local anchor = modern and "LEFT" or db.layout == "right" and "RIGHT" or db.layout == "center" and "" or "LEFT"
    panel:SetPoint((below and "TOP" or "BOTTOM") .. anchor, frame, (below and "BOTTOM" or "TOP") .. anchor, 0, below and -4 or 4)
end

local function StartPanelDrag()
    if panelDragging or not panel:IsVisible() then return end
    if leaveTimer then leaveTimer:Cancel(); leaveTimer = nil end
    panelDragging, panelDragged = true, true
    panel:StartMoving()
end

local function StopPanelDrag(cancel)
    if not panelDragging then return end
    panelDragging = false
    panel:StopMovingOrSizing()
    panel:SetUserPlaced(false)
    if cancel then panelDragged = false; return end
    PositionPanel(true)
    if active and db.pinEnabled and not colorPreview then pinned = true end
    Render()
    if not hovering and not pinned then SetDetails(false) end
end

local function StopPreviewDrag(cancel)
    if not dragging then return end
    dragging = false
    if YUI.Layout then YUI.Layout:EndDirectDrag(cancel) end
end

local function StartPreviewDrag()
    local layout = YUI.Layout
    if not colorPreview or not layout or not layout.BeginDirectDrag
        or not layout:IsPlacementReady(LAYOUT) then return end
    dragging = layout:BeginDirectDrag(LAYOUT, { snap = false }) == true
    if dragging then suppressClick = true end
end

local function DefaultPlacement()
    return { version = 1, anchor = { point = "TOPLEFT", relative = "UIParent", relativePoint = "TOPLEFT" }, offset = { x = 2, y = -40 } }
end

local function FitCornerRadius(region, requested)
    if requested < 1 then return 0 end
    local short = math.min(region:GetWidth(), region:GetHeight())
    -- GUI2 also caps the stroke at the pixel-rounded size. Use the smaller
    -- limit before deriving the opening, especially for odd heights.
    local snapped = math.floor(short / trackPixel + 0.5) * trackPixel
    return math.max(0, math.floor(math.min(requested, (math.min(short, snapped) - 1) / 2)))
end

local LayoutForecast

local function RefreshTrack(surface)
    local second = surface == secondTrack
    local bar, background = second and secondFill or fill, second and secondWell or well
    local border = db.borderColor
    GUI2:SetBorderColor(surface, border[1], border[2], border[3], border[4])
    if not (GUI2.InitTextureCorners and GUI2.AddCornerLayer and GUI2.GetThemeCornerRadius) then return end

    local radius = 0
    if not modern and (active or preview or colorPreview) and (not second or BadgeLayout() == "center") and db.cornerMode ~= "square" then
        radius = FitCornerRadius(surface, db.cornerMode == "rounded" and 4 or GUI2:GetThemeCornerRadius("bar"))
    end
    local join = joins[second and 2 or 1]
    if radius > 0 and not join.outer then
        -- The original well stays inset by one pixel and anchors the progress
        -- and badge joins. Only the rounded background extends under the stroke.
        join.outer = GUI2:CreateTexture(surface, { layer = "BACKGROUND" })
        GUI2:ApplyTexturePixelPolicy(join.outer)
        join.outer:SetAllPoints(surface)
        join.outer:Hide()
        GUI2:InitTextureCorners(surface, join.outer, { radius = 0, ignoreTheme = true }, "bar")
        -- A moving StatusBar texture cannot define the mask bounds. Use a
        -- stationary reference owned by the same bar as all seven materials.
        local bounds = GUI2:CreateTexture(bar, { layer = "BACKGROUND" })
        bounds:SetAllPoints(background)
        bounds:Hide()
        GUI2:InitTextureCorners(bar, bounds, { radius = 0, border = false, ignoreTheme = true }, "bar")
        GUI2:AddCornerLayer(bar, bar:GetStatusBarTexture())
        GUI2:AddCornerLayer(bar, second and secondPrediction or prediction)
        GUI2:AddCornerLayer(bar, second and secondRestedOverlay or restedOverlay)
        GUI2:AddCornerLayer(bar, second and secondQuestMarker or questMarker)
        for _, texture in ipairs(join) do GUI2:AddCornerLayer(bar, texture) end
    end
    if not (join.outer and surface.SetCornerRadius and bar.SetCornerRadius) then return end
    local bits = second and 10 or cornerBits[BadgeLayout()]
    local rounded = surface:SetCornerRadius(radius, bits)
    local inner = rounded and FitCornerRadius(background, radius - trackPixel) or 0
    local clipped = bar:SetCornerRadius(inner, bits)
    if radius > 0 and (not rounded or (inner > 0 and not clipped)) then
        -- A later pixel refresh must not retry just one half of a failed pair.
        surface:SetCornerRadius(0)
        bar:SetCornerRadius(0)
        rounded = false
    end
    local endRadius = rounded and clipped and inner or 0
    local xp = bar:GetStatusBarTexture()
    local quest = second and secondPrediction or prediction
    local reserve = second and secondRestedOverlay or restedOverlay
    local previous = xp.endRadius
    Styles.ForecastCorners(xp, nil, endRadius)
    Styles.ForecastCorners(quest, nil, endRadius)
    Styles.ForecastCorners(reserve, nil, endRadius)
    -- 主题与边角开关可单独刷新，不能等到下次经验变化再补齐接缝。
    if previous ~= xp.endRadius and not modern and bar:IsVisible() then
        local split, width = BadgeLayout() == "center", bar:GetWidth()
        if quest:IsShown() then LayoutForecast(bar, xp, width, quest, split) end
        if reserve:IsShown() then LayoutForecast(bar, xp, width, reserve, split) end
    end
    if rounded then
        local bg = db.backgroundColor
        join.outer:SetColorTexture(bg[1], bg[2], bg[3], bg[4])
    end
    join.outer:SetShown(rounded)
    background:SetShown(not rounded)
end

local function HideBar()
    StopPanelDrag(true)
    StopBuffs()
    if Styles then Styles.Hide() end
    frame:Hide()
    panel:Hide()
    RefreshPanel()
    if joins[1].outer then RefreshTrack(track) end
    if joins[2].outer then RefreshTrack(secondTrack) end
end

local function EnsureFrame()
    if frame then return end
    if not state.started then Model.Reset(state, Now()) end
    frame = GUI2:CreateFrame(UIParent, { type = "Button", name = "YUIExperienceBar", strata = "MEDIUM" })
    frame:SetPoint("TOPLEFT", UIParent, "TOPLEFT", 2, -40)
    frame:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    frame:RegisterForDrag("LeftButton")
    frame:SetScript("OnDragStart", StartPreviewDrag)
    frame:SetScript("OnDragStop", function() StopPreviewDrag(false) end)
    frame:SetScript("OnHide", function() StopPreviewDrag(true); StopBuffs() end)
    frame:SetScript("OnShow", function()
        if active or preview or colorPreview then SyncBuffs() end
    end)
    frame:SetScript("OnEnter", Enter)
    frame:SetScript("OnLeave", Leave)
    frame:SetScript("OnClick", Click)
    track = GUI2:CreateFrame(frame, { template = "BackdropTemplate" })
    GUI2:CreateBorder(track, "color.border.default")
    track.gui2Borders.widthPixels = 1
    track:UpdateGUI2PixelScale()
    well = GUI2:CreateTexture(track, { layer = "BACKGROUND" })
    well:SetPoint("CENTER", track, "CENTER")
    secondTrack = GUI2:CreateFrame(frame, { template = "BackdropTemplate" })
    GUI2:CreateBorder(secondTrack, "color.border.default")
    secondTrack.gui2Borders.widthPixels = 1
    secondTrack:UpdateGUI2PixelScale()
    secondWell = GUI2:CreateTexture(secondTrack, { layer = "BACKGROUND" })
    secondWell:SetPoint("CENTER", secondTrack, "CENTER")
    fill = CreateFrame("StatusBar", nil, track)
    fill:SetMinMaxValues(0, 1)
    restedOverlay = GUI2:CreateTexture(fill, { layer = "BORDER", subLevel = 1 })
    restedOverlay:Hide()
    prediction = GUI2:CreateTexture(fill, { layer = "BORDER" })
    prediction:SetColorTexture(0.92, 0.72, 0.30, 0.40)
    prediction:Hide()
    secondFill = CreateFrame("StatusBar", nil, secondTrack)
    secondFill:SetMinMaxValues(0, 1)
    secondRestedOverlay = GUI2:CreateTexture(secondFill, { layer = "BORDER", subLevel = 1 })
    secondRestedOverlay:Hide()
    secondPrediction = GUI2:CreateTexture(secondFill, { layer = "BORDER" })
    secondPrediction:SetColorTexture(0.92, 0.72, 0.30, 0.40)
    secondPrediction:Hide()
    questMarker = GUI2:CreateTexture(fill, { layer = "OVERLAY", subLevel = 2 })
    questMarker:Hide()
    secondQuestMarker = GUI2:CreateTexture(secondFill, { layer = "OVERLAY", subLevel = 2 })
    secondQuestMarker:Hide()
    for index, bar in ipairs({ fill, secondFill }) do
        local join = {}
        joins[index] = join
        for layer = 1, 3 do
            join[layer] = GUI2:CreateTexture(bar, { layer = "ARTWORK", subLevel = layer - 1 })
            GUI2:ApplyTexturePixelPolicy(join[layer])
        end
    end
    -- CreateBorder already registers both tracks with GUI2. Keep profile
    -- colours on theme changes and update both mask owners together.
    track.RefreshTheme, secondTrack.RefreshTheme = RefreshTrack, RefreshTrack
    track.UpdateGUI2PixelLayout = function()
        if trackPixel and (active or preview or colorPreview) and trackPixel ~= GUI2:GetPixelSize(track, 1, 1) then
            ApplyAppearance()
            Render()
        end
    end
    badge = GUI2:CreateFrame(frame, { level = fill:GetFrameLevel() + 2 })
    backing = GUI2:CreateTexture(badge, { layer = "BACKGROUND" })
    backing:SetColorTexture(0.055, 0.047, 0.067, 1)
    -- Only the interior is backed; ornamental silhouettes retain their alpha.
    backing:SetPoint("CENTER", badge, "CENTER")
    local mask = badge:CreateMaskTexture()
    mask:SetTexture("Interface\\CharacterFrame\\TempPortraitAlphaMask", "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
    mask:SetAllPoints(backing)
    backing:AddMaskTexture(mask)
    ring = GUI2:CreateTexture(badge, { layer = "ARTWORK" })
    ring:SetPoint("CENTER", badge, "CENTER")
    levelText = GUI2:CreateText(badge, "", 22)
    levelText:SetPoint("CENTER")
    levelText:SetTextColor(1, 0.85, 0.52)
    percentText = GUI2:CreateText(fill, "", 12)
    originalText.percent = percentText
    originalText.eta = GUI2:CreateText(fill, "", 12)
    panel = GUI2:CreateFrame(frame, { type = "Button", strata = "TOOLTIP" })
    panel:SetSize(300, 120)
    panel.background = GUI2:CreateTexture(panel, { layer = "BACKGROUND", subLevel = -6 })
    panel.background:SetAllPoints(panel)
    GUI2:CreateBorder(panel, "color.border.default")
    if GUI2.InitTextureCorners then
        GUI2:InitTextureCorners(panel, panel.background, { radius = 0, ignoreTheme = true }, "panel")
    end
    panel.RefreshTheme = RefreshPanel
    panel:SetMovable(true)
    panel:SetClampedToScreen(true)
    panel:RegisterForDrag("LeftButton")
    panel:SetScript("OnMouseDown", function() panelDragged = false end)
    panel:SetScript("OnDragStart", StartPanelDrag)
    panel:SetScript("OnDragStop", function() StopPanelDrag(false) end)
    panel:SetScript("OnHide", function() StopPanelDrag(true) end)
    panel:EnableMouse(true)
    panel:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    panel:SetScript("OnEnter", Enter)
    panel:SetScript("OnLeave", Leave)
    panel:SetScript("OnClick", Click)
    for _, key in ipairs(detailKeys) do
        local label = GUI2:CreateText(panel, L["detail." .. key], 12)
        local value = GUI2:CreateText(panel, "", 12)
        rows[key] = { label = label, value = value }
    end
    for index = 1, 2 do
        separators[index] = GUI2:CreateTexture(panel, { layer = "ARTWORK" })
    end
    local help = GUI2:CreateFrame(panel, {})
    help:SetPoint("TOPLEFT", rows.levelTime.label, "TOPLEFT")
    help:SetPoint("BOTTOMRIGHT", rows.levelTime.label, "BOTTOMRIGHT")
    help:EnableMouse(true)
    help:SetScript("OnEnter", function()
        Enter()
        if GameTooltip then
            GameTooltip:SetOwner(help, "ANCHOR_RIGHT")
            GameTooltip:SetText(L["detail.levelTime.help"], 1, 1, 1, 1, true)
            GameTooltip:Show()
        end
    end)
    help:SetScript("OnLeave", function()
        if GameTooltip and GameTooltip:IsOwned(help) then YUI.HideGameTooltip() end
        Leave()
    end)
    help:SetScript("OnHide", function()
        if GameTooltip and GameTooltip:IsOwned(help) then YUI.HideGameTooltip() end
    end)
    rows.levelTime.help = help
    summary.level = GUI2:CreateText(panel, "", 16, "LEFT")
    summary.level:SetPoint("TOPLEFT", panel, "TOPLEFT", 14, -12)
    summary.time = GUI2:CreateText(panel, "", 14, "RIGHT")
    summary.track = GUI2:CreateTexture(panel, { layer = "BORDER", subLevel = 0 })
    summary.track:SetColorTexture(.21, .21, .29, 1)
    summary.xp = GUI2:CreateTexture(panel, { layer = "BORDER", subLevel = 1 })
    summary.xp:SetPoint("LEFT", summary.track, "LEFT")
    summary.quest = GUI2:CreateTexture(panel, { layer = "BORDER", subLevel = 2 })
    GUI2:ApplyTexturePixelPolicy(summary.xp)
    GUI2:ApplyTexturePixelPolicy(summary.quest)
    hint = GUI2:CreateText(panel, "", 11)
    hint:SetPoint("BOTTOM", 0, 10)
    summary.killNote = GUI2:CreateText(panel, "", 12, "LEFT")
    originalText.badgeLevel = levelText
    originalText.plainLevel = GUI2:CreateText(fill, "", 12)
    Styles.CreateForecast(originalText, fill)
    panel:Hide()
    if YUI.Layout then
        YUI.Layout:RegisterFrame(LAYOUT, {
            frame = frame, title = L["name"], category = "component",
            defaultPlacement = DefaultPlacement, movable = true, snap = true, anchorTargets = { "UIParent" },
            isEnabled = function() return active or preview or colorPreview end,
            onEnterEditMode = function() preview = true; Render() end,
            onExitEditMode = function() preview = false; Render() end,
            openPluginSettings = OpenSettings,
        })
    end
end

local forecastColors = {}

local function PaintTexture(texture, a, b, first, last, vertical)
    texture:SetVertexColor(1, 1, 1, 1)
    if texture.SetGradient and CreateColor then
        if vertical then first, last = 0, 1 end
        texture:SetGradient(vertical and "VERTICAL" or "HORIZONTAL",
            CreateColor(a[1]+(b[1]-a[1])*first, a[2]+(b[2]-a[2])*first, a[3]+(b[3]-a[3])*first, a[4]+(b[4]-a[4])*first),
            CreateColor(a[1]+(b[1]-a[1])*last, a[2]+(b[2]-a[2])*last, a[3]+(b[3]-a[3])*last, a[4]+(b[4]-a[4])*last))
    else
        texture:SetVertexColor(a[1], a[2], a[3], a[4])
    end
end

local function PaintFill(bar, first, last)
    PaintTexture(bar:GetStatusBarTexture(), db.startColor, db.gradient and db.endColor or db.startColor, first, last, db.vertical)
end

local function StyleText(region, size, color, detail)
    local fallback = GUI2.GetFont and GUI2:GetFont("font.family.body") or STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF"
    local fontKey = detail and db.detailFont or db.font
    local font = fontKey ~= "default" and LSM and LSM:Fetch("font", fontKey, true) or fallback
    if type(fontKey)=="string" and (fontKey:find("\\",1,true) or fontKey:find("/",1,true)) then font=fontKey end
    if fontKey == "chat" then font = ChatFontNormal and select(1, ChatFontNormal:GetFont()) or fallback end
    if fontKey == "damage" then font = DAMAGE_TEXT_FONT or fallback end
    local style = detail and db.detailTextStyle or db.textStyle
    local flags = (style == "thick" or style == "thickShadow") and "THICKOUTLINE" or (style == "outline" or style == "outlineShadow") and "OUTLINE" or ""
    local shadow = style == "shadow" or style == "outlineShadow" or style == "thickShadow"
    if (detail and db.detailMonochrome or not detail and db.monochrome) then flags=flags~="" and flags..",MONOCHROME" or "MONOCHROME" end
    local applied
    if GUI2.FontStyle and GUI2.FontStyle.TryFont then applied=GUI2.FontStyle.TryFont(region,font,size,flags)
    else applied=region:SetFont(font,size,flags)~=false end
    if not applied then region:SetFont(fallback,size,flags) end
    -- This component owns configured colors; theme refresh must not overwrite them.
    region.gui2ColorKey = nil
    region:SetTextColor(color[1], color[2], color[3], color[4])
    region:SetShadowColor(0, 0, 0, shadow and 1 or 0)
    region:SetShadowOffset(shadow and 1 or 0, shadow and -1 or 0)
end

local function ApplyOriginal(container)
    if Styles then Styles.Hide() end
    track:Show()
    local layout = BadgeLayout()
    local plain = layout == "plain"
    local asset = rings[db.ring]
    local pixel = GUI2:GetPixelSize(track, 1, 1)
    trackPixel = pixel
    local diameter, center, start, width, secondStart = Model.JoinGeometry(layout, db.width, db.diameter, db.height, asset[7], pixel)
    local split = layout == "center"
    track:ClearAllPoints()
    track:SetPoint("LEFT", container, "LEFT", start, 0)
    track:SetSize(width, db.height)
    well:SetSize(width - 2 * pixel, db.height - 2 * pixel)
    secondTrack:ClearAllPoints()
    secondTrack:SetPoint("LEFT", container, "LEFT", secondStart, 0)
    secondTrack:SetSize(width, db.height)
    secondTrack:SetShown(split)
    secondWell:SetSize(width - 2 * pixel, db.height - 2 * pixel)
    local bg = db.backgroundColor
    well:SetColorTexture(bg[1], bg[2], bg[3], bg[4])
    secondWell:SetColorTexture(bg[1], bg[2], bg[3], bg[4])
    badge:ClearAllPoints()
    badge:SetPoint("CENTER", container, "LEFT", center, 0)
    badge:SetSize(diameter, diameter)
    badge:SetShown(not plain)
    local ratio = asset[6]
    ring:SetSize(diameter * math.min(1, ratio), diameter / math.max(1, ratio))
    backing:SetSize(diameter * asset[7] * 2, diameter * asset[7] * 2)
    ring:SetTexture(asset[1])
    ring:SetTexCoord(asset[2], asset[3], asset[4], asset[5])
    local path = LSM and LSM:Fetch("statusbar", db.texture, true)
    path = path or "Interface\\TargetingFrame\\UI-StatusBar"
    for index, bar in ipairs({ fill, secondFill }) do
        -- Keep the native region registered with the shared mask on material changes.
        local texture = joins[index].outer and bar:GetStatusBarTexture()
        if texture then texture:SetTexture(path) else bar:SetStatusBarTexture(path) end
        texture = bar:GetStatusBarTexture()
        -- 任务、双倍、当前经验、任务刻线依次叠放。
        texture:SetDrawLayer("ARTWORK", 0)
        GUI2:ApplyTexturePixelPolicy(texture)
    end
    for _, overlay in ipairs({ prediction, secondPrediction, restedOverlay, secondRestedOverlay }) do
        overlay:SetTexture(path)
        GUI2:ApplyTexturePixelPolicy(overlay)
    end
    local questColor = db.questColor
    for _, marker in ipairs({ questMarker, secondQuestMarker }) do
        marker:SetWidth(2 * pixel)
        marker:SetColorTexture(questColor[1], questColor[2], questColor[3], questColor[4])
    end
    fill:ClearAllPoints()
    secondFill:ClearAllPoints()
    -- The background overlaps the badge, but progress uses only unobscured pixels.
    local extent = diameter * math.min(1, ratio) / 2 + pixel
    local leftInset = layout == "left" and math.max(0, center + extent - start - pixel) or 0
    local rightInset = (layout == "right" or split) and math.max(0, start + width - pixel - center + extent) or 0
    local secondInset = split and math.max(0, center + extent - secondStart - pixel) or 0
    fill:SetPoint("TOPLEFT", well, "TOPLEFT", leftInset, 0)
    fill:SetPoint("BOTTOMRIGHT", well, "BOTTOMRIGHT", -rightInset, 0)
    secondFill:SetPoint("TOPLEFT", secondWell, "TOPLEFT", secondInset, 0)
    secondFill:SetPoint("BOTTOMRIGHT", secondWell, "BOTTOMRIGHT", 0, 0)
    secondFill:SetShown(split)
    -- Extend the edge sample under the badge without counting occluded pixels as XP.
    for index, join in ipairs(joins) do
        local bar, background = index == 1 and fill or secondFill, index == 1 and well or secondWell
        local atLeft = index == 2 or layout == "left"
        join.enabled = not plain and (index == 1 or split)
        join.atLeft = atLeft
        join.edge = atLeft and (index == 2 and 0.5 or 0) or (split and 0.5 or 1)
        for layer, texture in ipairs(join) do
            texture:ClearAllPoints()
            texture:SetPoint("TOPLEFT", atLeft and background or bar, atLeft and "TOPLEFT" or "TOPRIGHT")
            texture:SetPoint("BOTTOMRIGHT", atLeft and bar or background, atLeft and "BOTTOMLEFT" or "BOTTOMRIGHT")
            texture:SetTexture(path)
            local u = atLeft and 0 or 1
            texture:SetTexCoord(u, u, 0, 1)
            if layer == 1 then
                PaintFill({ GetStatusBarTexture = function() return texture end }, join.edge, join.edge)
            else
                local colors = layer == 2 and forecastColors.quest or forecastColors.rested
                PaintTexture(texture, colors[1], colors[2], join.edge, join.edge, colors[3])
            end
        end
    end
    RefreshTrack(track)
    RefreshTrack(secondTrack)
    percentText:ClearAllPoints()
    local radius = diameter / 2
    originalText.pixel, originalText.centered = pixel, split
    originalText.showLevel, originalText.levelFormat = db.showLevel, db.levelFormat
    originalText.layout, originalText.badgeWidth = layout, math.max(1, diameter * asset[7] * 2 - 2)
    originalText.percentX, originalText.percentY = 8 + db.barTextOffsetX, db.barTextOffsetY
    originalText.anchor, originalText.y = split and container or fill, db.etaTextOffsetY
    if split then
        percentText:SetPoint("CENTER", container, "LEFT", (db.width / 2 - radius) / 2 + db.barTextOffsetX, db.barTextOffsetY)
        originalText.available = math.max(1, db.width / 2 - radius - 8)
        originalText.x = -(db.width / 2 - radius) / 2 + db.etaTextOffsetX
    else
        percentText:SetPoint("LEFT", fill, "LEFT", 8 + db.barTextOffsetX, db.barTextOffsetY)
        originalText.available = math.max(1, width - 2 * pixel - leftInset - rightInset - 22)
        originalText.x = -8 + db.etaTextOffsetX
    end
    StyleText(levelText, db.levelSize, db.levelColor)
    StyleText(originalText.plainLevel, db.levelSize, db.levelColor)
    originalText.plainLevel:ClearAllPoints()
    originalText.plainLevel:SetPoint("LEFT", fill, "LEFT", 8 + db.levelTextOffsetX, db.barTextOffsetY + db.levelTextOffsetY)
    levelText:ClearAllPoints()
    levelText:SetPoint("CENTER", badge, "CENTER", db.levelTextOffsetX, db.levelTextOffsetY)
    StyleText(percentText, db.barSize, db.barColor)
    Styles.ConfigureForecast(originalText, db.barSize, StyleText, db.barColor)
    PaintFill(fill, 0, split and 0.5 or 1)
    PaintFill(secondFill, 0.5, 1)
    return plain and db.height or math.max(db.height, diameter)
end

-- The mover and the details panel follow the combined footprint. The saved
-- width always measures the XP widget, irrespective of icon size or position.
local function SizeBar(container, height)
    if container == frame then frame:SetSize(db.width, height); return end
    -- On the plain original track the percentage can sit entirely outside
    -- the artwork. Leave it clear of icons placed above or below the bar.
    if not modern and hasBuffs and (db.showPercent or db.showETA or db.showKills or db.layout == "plain" or colorPreview) then
        local offset = math.max(math.abs(db.barTextOffsetY), (db.showETA or db.showKills or colorPreview) and math.abs(db.etaTextOffsetY) or 0)
        height = math.max(height, 2 * offset + db.barSize + 2)
    end
    local w, h, x, y = db.width, height, 0, 0
    if hasBuffs then
        local pos, size = db.buffPosition, db.buffSize
        local groupWidth, groupHeight = Buffs:Dimensions(container, size, not db.showBuffMissing and not db.showBuffTime)
        if pos == "left" or pos == "right" then
            local extra = groupWidth + 14
            w, h = w + extra, math.max(h, groupHeight)
            x, y = pos == "left" and extra or 0, (h - height) / 2
        else
            h = h + groupHeight + 9
            if pos == "tl" or pos == "tr" then y = groupHeight + 9 end
        end
    end
    frame:SetSize(w, h)
    container:SetSize(db.width, height)
    container:ClearAllPoints()
    container:SetPoint("TOPLEFT", frame, "TOPLEFT", x, -y)
end

ApplyAppearance = function()
    db = Config()
    forecastColors.rested = { db.restedColor, db.restedGradient and db.restedEndColor or db.restedColor, db.restedVertical }
    forecastColors.quest = { db.questColor, db.questGradient and db.questEndColor or db.questColor, db.questVertical }
    EnsureFrame()
    RefreshPanel()
    modern = db.barStyle ~= "original"
    local enabled = Buffs and Buffs.supported and WantsBuffs(db)
    hasBuffs = enabled
    buffOptions.showBuffs = enabled
    buffOptions.buffPosition, buffOptions.buffSize = db.buffPosition, db.buffSize
    buffOptions.showBuffMissing, buffOptions.showBuffTime, buffOptions.showBuffCount = db.showBuffMissing, db.showBuffTime, db.showBuffCount
    if (modern or hasBuffs) and not body then body = GUI2:CreateFrame(frame, { mouse = false }) end
    if body then body:SetShown(modern or hasBuffs or false) end
    if modern then
        if track:IsShown() and joins[1].outer then RefreshTrack(track) end
        if secondTrack:IsShown() and joins[2].outer then RefreshTrack(secondTrack) end
        track:Hide()
        secondTrack:Hide()
        badge:Hide()
        trackPixel = GUI2:GetPixelSize(track, 1, 1)
        SizeBar(body, Styles.Apply(body, db, StyleText, PaintTexture, TextOffset))
    else
        local container = hasBuffs and body or frame
        SizeBar(container, ApplyOriginal(container))
    end
    if buffMode then SyncBuffs(true) end
    for _, row in pairs(rows) do
        StyleText(row.label, db.detailSize, db.detailColor, true)
        StyleText(row.value, db.detailSize, db.detailColor, true)
    end
    summary.color = modern and Styles.ProgressColor(db.barStyle) or db.startColor
    StyleText(summary.level, db.detailSize + 2, db.levelColor, true)
    StyleText(summary.time, db.detailSize, db.detailColor, true)
    summary.time:ClearAllPoints()
    summary.time:SetPoint("TOPRIGHT", panel, "TOPRIGHT", -14, -13)
    summary.header = nil
    summary.xp:SetColorTexture(unpack(summary.color))
    summary.quest:SetColorTexture(unpack(db.questColor))
    StyleText(summary.killNote, math.max(11, db.detailSize - 1), db.detailColor, true)
    StyleText(hint, math.max(12, db.detailSize - 1), db.detailColor, true)
    hint:SetTextColor(1, 1, 1, 1)
    hint:SetShadowColor(0, 0, 0, 1)
    hint:SetShadowOffset(1, -1)
    if YUI.Layout then YUI.Layout:RefreshFrame(LAYOUT) end
end

local function ProjectedXP(sample, reward, canLevel)
    if not canLevel or not sample.xp or not reward or reward <= 0 then return "—" end
    local projected = sample.xp + reward
    if projected >= sample.maximum then
        local extra = projected - sample.maximum
        return Tint(extra > 0 and string.format(L["detail.overflow"], Number(extra)) or L["detail.levelUp"], db.questColor)
    end
    return Percent(sample.xp, false, sample.maximum) .. " → " .. Tint(Percent(projected, false, sample.maximum), db.questColor)
end

-- 双倍是储备，不能与已完成任务相加。摘要仅绘制实际经验和可交任务能填满的部分。
local function SummaryMeter(sample, reward, width, visible)
    summary.track:SetShown(visible)
    if not visible then summary.xp:Hide(); summary.quest:Hide(); return end
    local height = 3
    local at = width * sample.xp / sample.maximum
    local gain = math.min(width - at, width * (reward or 0) / sample.maximum)
    summary.track:SetSize(width, height)
    summary.xp:SetShown(at > 0)
    if at > 0 then summary.xp:SetSize(at, height) end
    summary.quest:SetShown(gain > 0)
    if gain > 0 then
        summary.quest:ClearAllPoints()
        summary.quest:SetPoint("LEFT", summary.track, "LEFT", at, 0)
        summary.quest:SetSize(gain, height)
    end
end

local function FillDetails(now, rate, eta, rested, level, atMax, locked, kills, perKill, bonus, food, stacks)
    local state = colorPreview and previewStats or state
    local wantsQuests = db.details.completed or db.details.incomplete or db.details.projected
    if wantsQuests and questsDirty and not colorPreview then ScanQuests() end
    local completed, incomplete = completed, incomplete
    if colorPreview then
        now, rested, completed, incomplete = 720, 120000, 240000, 90000
        level, atMax, locked = (not atMax and level) or 24, false, false
        eta = PreviewSeconds()
        rate = (state.maximum - state.xp) * 3600 / eta
        state.gained = rate * now / 3600
    end
    local canLevel = not atMax and not locked
    local title = level and string.format(L["level.short"], level) or L["name"]
    if level and canLevel then title = title .. "  →  " .. string.format(L["level.short"], level + 1) end
    local status = atMax and L["maxLevel"] or locked and L["locked"] or ""
    if canLevel and db.showETA then
        status = eta and string.format(L["detail.eta"], Duration(eta, true)) or L["sampling"]
    end
    if panel.pinned ~= (pinned and not colorPreview) then RefreshPanel() end
    Text(summary.level, db.showDetailLevel and title or "")
    Text(summary.time, status)
    local contentWidth = math.max(272, summary.level:GetStringWidth() + summary.time:GetStringWidth() + 20)
    local meter = db.details.xp and state.xp ~= nil and not atMax
    local header = db.showDetailLevel or status ~= ""
    local y = (header and -db.detailSize - 12 or 0) - (meter and 24 or 14)
    if summary.header ~= header then
        summary.header = header
        summary.track:ClearAllPoints()
        summary.track:SetPoint("TOPLEFT", panel, "TOPLEFT", 14, header and -db.detailSize - 22 or -10)
    end
    summary.killNote:SetShown(db.details.kills and kills ~= nil)
    local groupsShown = 0
    for _, separator in ipairs(separators) do separator:Hide() end
    for _, group in ipairs(detailGroups) do
        local groupShown = false
        for _, key in ipairs(group) do
            local row = rows[key]
            local show = db.details[key] == true and (key ~= "kills" or kills ~= nil)
            row.label:SetShown(show); row.value:SetShown(show)
            if row.help then row.help:SetShown(show) end
            if show then
                if not groupShown then
                    if groupsShown > 0 then
                        local separator = separators[groupsShown]
                        separator:ClearAllPoints()
                        separator:SetPoint("TOPLEFT", panel, "TOPLEFT", 14, y - 2)
                        separator:SetPoint("TOPRIGHT", panel, "TOPRIGHT", -14, y - 2)
                        separator:SetHeight(GUI2:GetPixelSize(panel, 1, 1))
                        separator:SetColorTexture(db.detailColor[1], db.detailColor[2], db.detailColor[3], 0.16)
                        separator:Show()
                        y = y - 12
                    end
                    groupsShown, groupShown = groupsShown + 1, true
                end
                local value
                if key == "xp" then value = WithPercent(state.xp, false, state.maximum, summary.color,
                    Number(state.xp) .. " / " .. Number(state.maximum))
                elseif key == "remaining" then value = WithPercent(state.xp and state.maximum - state.xp, false, state.maximum)
                elseif key == "rate" then
                    value = rate and string.format(L["perHour"], Number(rate)) or L["sampling"]
                    if rate and now - state.started < 300 then value = value .. Tint(" · " .. L["sampling"], db.detailColor) end
                elseif key == "rested" then value = WithPercent(rested, false, state.maximum, db.restedColor)
                elseif key == "kills" then value = string.format(L["detail.killCount"], Number(kills))
                elseif key == "completed" then value = WithPercent(completed, true, state.maximum, db.questColor)
                elseif key == "incomplete" then value = WithPercent(incomplete, true, state.maximum)
                elseif key == "projected" then value = ProjectedXP(state, completed, canLevel)
                elseif key == "levelTime" then value = state.levelSeconds and Duration(state.levelSeconds + now - state.levelTimeAt) or L["detail.unavailable"]
                elseif key == "sessionTime" then value = Duration(now - state.started)
                elseif key == "gained" then value = Number(state.gained) end
                local color = db.detailColor
                row.value:SetTextColor(color[1], color[2], color[3], 1)
                row.label:ClearAllPoints(); row.value:ClearAllPoints()
                row.label:SetPoint("TOPLEFT", panel, "TOPLEFT", 14, y)
                row.value:SetPoint("TOPRIGHT", panel, "TOPRIGHT", -14, y)
                Text(row.value, value)
                contentWidth = math.max(contentWidth, row.label:GetStringWidth() + row.value:GetStringWidth() + 24)
                y = y - db.detailSize - 8
                if key == "kills" then
                    local note = string.format(L["detail.perKill"], Number(perKill))
                    if food then note = note .. " · " .. L["detail.foodBonus"] end
                    if stacks > 0 then note = note .. " · " .. string.format(L["detail.bagBonus"], stacks, stacks) end
                    if bonus > 0 then note = note .. " · " .. string.format(L["detail.restBonus"], Number(bonus)) end
                    Text(summary.killNote, note)
                    summary.killNote:ClearAllPoints()
                    summary.killNote:SetPoint("TOPLEFT", panel, "TOPLEFT", 14, y)
                    contentWidth = math.max(contentWidth, summary.killNote:GetStringWidth())
                    y = y - math.max(11, db.detailSize - 1) - 8
                end
            end
        end
    end
    hint:SetShown(db.showDetailHints)
    if db.showDetailHints then
        local action = colorPreview and L["preview.short"] or pinned and ("|cffffcf60" .. L["pinned"] .. "|r  " .. L["unpin"]) or db.pinEnabled and L["pin"]
        Text(hint, (action and action .. "   ·   " or "") .. L["drag"] .. "   ·   " .. L["rightClick"])
        contentWidth = math.max(contentWidth, hint:GetStringWidth())
    end
    local showReward = canLevel and (db.details.completed or db.details.projected)
    SummaryMeter(state, showReward and completed, contentWidth, meter)
    panel:SetSize(contentWidth + 28, -y + (db.showDetailHints and 17 + math.max(12, db.detailSize - 1) or 6))
    PositionPanel()
end

LayoutForecast = function(bar, xp, width, overlay, split)
    local first, last = overlay.first, overlay.last
    if width <= 0 then return end
    -- 预测段只向左延伸到当前经验圆弧的起点。右端、渐变和纹理坐标仍按真实进度定位。
    local pad = xp.endRadius and xp.endSpan >= 1 and math.min(xp.endRadius, xp.endSpan) or 0
    local edge = first > 0 and xp or bar
    overlay:ClearAllPoints()
    overlay:SetPoint("TOPLEFT", edge, first > 0 and "TOPRIGHT" or "TOPLEFT", -pad, 0)
    overlay:SetPoint("BOTTOMLEFT", edge, first > 0 and "BOTTOMRIGHT" or "BOTTOMLEFT", -pad, 0)
    local span = width * (last - first)
    overlay:SetWidth(span + pad)
    Styles.ForecastEnd(overlay, span, last >= 1)
    first = math.max(0, first - pad / width)
    overlay:SetTexCoord(first, last, 0, 1)
    local colors = (overlay == restedOverlay or overlay == secondRestedOverlay) and forecastColors.rested or forecastColors.quest
    local offset, scale = bar == secondFill and 0.5 or 0, split and 0.5 or 1
    PaintTexture(overlay, colors[1], colors[2], offset + first * scale, offset + last * scale, colors[3])
end

local function ShowForecast(bar, xp, width, overlay, split, value, last)
    local visible = last > value and width > 0
    overlay:SetShown(visible)
    if visible then
        overlay.first, overlay.last = value, last
        LayoutForecast(bar, xp, width, overlay, split)
    end
end

local function ShowSegment(bar, fraction, predicted, restedFraction, index, split)
    local _, value = Model.SegmentRange(0, fraction, index, split)
    local width = bar:GetWidth()
    -- Keep tiny nonzero XP visible without changing its reported numeric value.
    if value > 0 and width > 0 then value = math.min(1, math.max(value, GUI2:GetPixelSize(bar, 1, 1) / width)) end
    if bar:GetValue() ~= value then bar:SetValue(value) end
    -- A zero-valued bar may retain a full texture after material/layout changes.
    -- Hide only the actual fill, keeping independent forecast regions available.
    local texture = bar:GetStatusBarTexture()
    texture:SetTexCoord(0, value, 0, 1)
    if texture:IsShown() ~= (value > 0) then texture:SetShown(value > 0) end
    Styles.ForecastEnd(texture, width * value, value >= 1)
    local _, restedEnd = Model.SegmentRange(fraction, math.min(1, fraction + restedFraction), index, split)
    local _, questEnd = Model.SegmentRange(fraction, math.min(1, fraction + predicted), index, split)
    ShowForecast(bar, texture, width, index == 2 and secondRestedOverlay or restedOverlay, split, value, restedEnd)
    ShowForecast(bar, texture, width, index == 2 and secondPrediction or prediction, split, value, questEnd)
end

local function ShowQuestMarker(bar, marker, show, position)
    local width = show and bar:GetWidth() or 0
    local shown = width > 0
    if shown then
        local markerWidth = marker:GetWidth()
        local offset = math.max(0, math.min(width - markerWidth, width * position - markerWidth / 2))
        if marker.questEndOffset ~= offset then
            marker:ClearAllPoints()
            marker:SetPoint("TOPLEFT", bar, "TOPLEFT", offset, 0)
            marker:SetPoint("BOTTOMLEFT", bar, "BOTTOMLEFT", offset, 0)
            marker.questEndOffset = offset
        end
    end
    if marker:IsShown() ~= shown then marker:SetShown(shown) end
end

local function ShowOriginal(fraction, predicted, restedFraction, showQuestMarker, questEnd)
    for _, join in ipairs(joins) do
        local edge = join.edge
        local normal = fraction > 0 and (fraction > edge or not join.atLeft and fraction == edge)
        join[1]:SetShown(join.enabled and normal)
        join[2]:SetShown(join.enabled and not normal and predicted > 0 and fraction <= edge
            and (fraction + predicted > edge or not join.atLeft and fraction + predicted == edge))
        join[3]:SetShown(join.enabled and not normal and restedFraction > 0 and fraction <= edge
            and (fraction + restedFraction > edge or not join.atLeft and fraction + restedFraction == edge))
    end
    local split = BadgeLayout() == "center"
    ShowSegment(fill, fraction, predicted, restedFraction, 1, split)
    if split then
        ShowSegment(secondFill, fraction, predicted, restedFraction, 2, true)
    end
    local endsOnSecondBar = split and questEnd > 0.5
    ShowQuestMarker(fill, questMarker, showQuestMarker and not endsOnSecondBar, split and questEnd * 2 or questEnd)
    ShowQuestMarker(secondFill, secondQuestMarker, showQuestMarker and endsOnSecondBar, questEnd * 2 - 1)
end

Render = function()
    if not frame then return end
    if not active and not preview and not colorPreview then HideBar(); return end
    local now = Now()
    local level = Model.ReadNumber(UnitLevel, "player")
    local xp = Model.ReadNumber(UnitXP, "player")
    local maximum = Model.ReadNumber(UnitXPMax, "player")
    local valid = Model.Sample(state, now, level, xp, maximum)
    local maxLevel = Model.ReadNumber(GameRulesUtil and GameRulesUtil.GetEffectiveMaxLevelForPlayer) or Model.ReadNumber(GetMaxPlayerLevel)
    local atMax = level and maxLevel and level >= maxLevel
    local locked = IsXPUserDisabled and IsXPUserDisabled()
    local lockRestricted = issecretvalue and issecretvalue(locked)
    if lockRestricted then locked = false end
    etaRefreshNeeded = valid and not locked and not atMax
    local shown = preview or colorPreview or not (db.hideMax and atMax)
    frame:SetShown(shown)
    local canObserveRested = valid and not atMax and not locked and not lockRestricted
    local checkRested = restedCheckPending and canObserveRested
    restedCheckPending = false
    if not canObserveRested then hadRestedXP = nil end
    if not shown then
        StopBuffs()
        if modern then Styles.Hide() end
        panel:Hide(); pinned = false; hovering = false; SyncTimeRefresh(); return
    end
    SyncBuffs()
    local rate, eta = Model.Estimate(state, now, locked)
    local fraction = valid and state.xp / state.maximum or 0
    if preview and (not valid or atMax) then fraction = 0.482 end
    if colorPreview then fraction = 0.35 end
    local rested = Model.ReadRestedXP()
    if rested == nil then
        hadRestedXP = nil
    elseif checkRested then
        ObserveRestedXP(rested)
    end
    local detailRested = rested
    rested = rested or 0
    local percent = (colorPreview or valid or preview) and string.format("%.1f%%", fraction * 100) or "—"
    if db.showRestedPercent and (colorPreview or (db.showRested and valid and rested > 0)) then
        local r = db.restedColor
        percent = percent .. string.format(" |cff%02x%02x%02x(+%.1f%%)|r",
            math.floor(r[1] * 255 + 0.5), math.floor(r[2] * 255 + 0.5), math.floor(r[3] * 255 + 0.5),
            colorPreview and 20 or rested / maximum * 100)
    end
    if not db.showPercent then percent = "" end
    local shownLevel = colorPreview and (atMax or not level) and 24 or level
    local estimate, kills, perKill, bonus = "", nil, nil, nil
    local food, stacks = false, 0
    local detailsVisible = colorPreview or pinned or (hovering and db.hoverEnabled)
    if buffMode then food, stacks, bonusExpiry = Buffs:GetBonuses(now) end
    if colorPreview then
        if db.showETA then estimate = Model.CompactTime(PreviewSeconds()) end
        kills, perKill, bonus = Model.KillsToLevel(shownLevel, previewStats.maximum - previewStats.xp, 120000, food, stacks)
    elseif canObserveRested then
        if db.showETA then estimate = Model.CompactTime(eta) end
        if db.showKills or (detailsVisible and db.details.kills) then
            kills, perKill, bonus = Model.KillsToLevel(level, state.maximum - state.xp, detailRested, food, stacks)
        end
    end
    if not kills then bonusExpiry = nil end
    local killText = db.showKills and kills and tostring(kills) or ""
    if db.showCompleted and questsDirty then ScanQuests() end
    local questXP = db.showCompleted and valid and completed or 0
    local predicted, questEnd = 0, fraction
    local showQuestMarker = false
    local restedFraction = db.showRested and valid and math.min(1 - fraction, rested / maximum) or 0
    if colorPreview then
        predicted, restedFraction = 0.40, 0.20
        questEnd = fraction + predicted
    elseif questXP > 0 then
        local displayXP = preview and atMax and fraction * maximum or state.xp
        local projectedXP = displayXP + questXP
        if projectedXP > maximum then
            predicted = 1 - fraction
            questEnd = (projectedXP % maximum) / maximum
            showQuestMarker = true
        else
            predicted = questXP / maximum
            questEnd = projectedXP / maximum
            -- 直接比较经验值，避免条尾截断或像素取整误判完全覆盖。
            showQuestMarker = db.showRested and rested >= questXP
        end
    end
    if modern then
        Styles.Render(shownLevel, atMax and not colorPreview, percent, estimate,
            fraction, predicted, restedFraction, showQuestMarker, questEnd, colorPreview or preview, killText)
    else
        Styles.RenderOriginalText(originalText, percent, estimate, killText, shownLevel)
        ShowOriginal(fraction, predicted, restedFraction, showQuestMarker, questEnd)
    end
    if detailsVisible then
        FillDetails(now, rate, eta, detailRested, level, atMax, locked, kills, perKill, bonus, food, stacks)
        SetDetails(true)
    end
    refreshCount = refreshCount + 1
    SyncTimeRefresh()
end

local function OnEvent(event, arg1, arg2)
    eventCount = eventCount + 1
    if event == "PLAYER_LOGOUT" then
        local store = SessionStore()
        if store then store.experienceBarSession = Model.Save(state, Now()) end
        return
    end
    if event == "PLAYER_ENTERING_WORLD" and not enteredWorld then
        enteredWorld = true
        local store = SessionStore()
        if arg2 == true and store then Model.Restore(state, store.experienceBarSession, Now()) end
        if store then store.experienceBarSession = nil end
    end
    if restedNoticeEnabled then
        if event == "PLAYER_ENTERING_WORLD" or event == "ENABLE_XP_GAIN" or event == "DISABLE_XP_GAIN" then
            hadRestedXP = nil
            restedCheckPending = true
        elseif event == "UPDATE_EXHAUSTION" or event == "PLAYER_XP_UPDATE" or event == "PLAYER_LEVEL_UP" then
            restedCheckPending = true
        end
    end
    if event == "TIME_PLAYED_MSG" then
        local seconds = Model.Number(arg2)
        if seconds then state.levelSeconds, state.levelTimeAt = seconds, Now() end
    end
    if event == "QUEST_LOG_UPDATE" or event == "PLAYER_LEVEL_UP" or event == "PLAYER_ENTERING_WORLD" then questsDirty = true end
    if Native and db.hideNative and (event == "PLAYER_ENTERING_WORLD" or event == "ADDON_LOADED") then Native:Refresh() end
    QueueRefresh()
end

local events = { "PLAYER_ENTERING_WORLD", "PLAYER_XP_UPDATE", "PLAYER_LEVEL_UP", "UPDATE_EXHAUSTION", "QUEST_LOG_UPDATE", "TIME_PLAYED_MSG", "ENABLE_XP_GAIN", "DISABLE_XP_GAIN", "ADDON_LOADED", "PLAYER_LOGOUT" }

local function ApplyNative()
    if not Native then return end
    if active and db.hideNative then Native:Acquire(owner, "experienceBar") else Native:ReleaseOwner(owner) end
end

local function Toggle(enabled)
    StopPanelDrag(true)
    StopPreviewDrag(true)
    StopBuffs()
    YUI.Event:OffOwner(owner)
    CancelTimers()
    listeners = 0
    local wasActive = active
    active, preview, pinned, hovering = enabled == true, false, false, false
    if panel then panel:Hide() end
    colorPreview = false
    db = Config()
    ResetRestedNotice(active and db.notifyRestedDepleted == true)
    if active then
        if not wasActive then Model.Reset(state, Now()) end
        questsDirty = true
        ApplyAppearance()
        for _, event in ipairs(events) do YUI.Event:On(event, OnEvent, owner); listeners = listeners + 1 end
        Render()
    else
        local store = SessionStore()
        if store then store.experienceBarSession = nil end
        if frame then HideBar() end
    end
    ApplyNative()
end

local function Change()
    StopPanelDrag(true)
    StopPreviewDrag(true)
    CancelTimers()
    local notify = active and db.notifyRestedDepleted == true
    if notify ~= restedNoticeEnabled then ResetRestedNotice(notify) end
    ApplyAppearance()
    ApplyNative()
    Render()
    SetDetails(pinned or (hovering and db.hoverEnabled))
end

local Feature = {
    id = KEY, name = L["name"], description = L["description"], default = true,
    settingsMode = "inline", product = PRODUCT, storageKey = KEY, toolboxManaged = true, usesInfoOutput = true,
    sourceRoot = "Components\\ExperienceBar", versions = { "forever", "mainline" },
    assetFolders = { "Components\\ExperienceBar\\Media" },
    modSwitchImage = "modswitch\\experiencebar-bg.png", modSwitchImageCrop = false,
    callback = function(enabled)
        if enabled then YUI.Module:Enable(MODULE) else YUI.Module:Disable(MODULE) end
    end,
}

function Feature:GetSettingsTitleAction()
    return {
        getText = function() return L[colorPreview and "preview.stop" or "preview.start"] end,
        onClick = function()
            StopPreviewDrag(true)
            colorPreview = not colorPreview
            Change()
        end,
    }
end

function Feature:GetOptions()
    db = Config()
    local function Field(kind, key, extra)
        local field = extra or {}
        field.type, field.label, field.fontStyleSource = kind, L["setting." .. key], key
        field.get = function() return Config()[key] end
        if key == "cornerMode" or key == "detailCornerMode" then
            field.get = function()
                local mode = Config()[key]
                return (mode == "square" or mode == "rounded") and mode or "theme"
            end
            field.set = function(value)
                db = Config()
                db[key] = (value == "square" or value == "rounded") and value or nil
                if frame and (active or preview or colorPreview) then
                    if key == "detailCornerMode" then RefreshPanel(); return end
                    RefreshTrack(track)
                    RefreshTrack(secondTrack)
                end
            end
        elseif key == "showBuffs" then
            field.get = function() return WantsBuffs(Config()) end
            field.set = function(value) Config().showBuffs = value == true; Change() end
        elseif key == "notifyRestedDepleted" then
            field.set = function(value)
                Config()[key] = value
                local notify = active and value == true
                if notify == restedNoticeEnabled then return end
                ResetRestedNotice(notify)
                if notify then Render() end
            end
        else
            field.set = function(value) Config()[key] = value; Change() end
        end
        if key == "layout" or key == "gradient" or key == "restedGradient" or key == "questGradient"
            or key == "barStyle" or key == "showBuffs" or key == "textLayout" then
            field.onChange = function() if Feature.RefreshCurrentModule then Feature.RefreshCurrentModule() end end
        end
        return field
    end
    local function Choices(prefix, keys)
        local result = {}
        for _, key in ipairs(keys) do result[#result + 1] = { text = L[prefix .. key], value = key } end
        return result
    end
    local function Row(left, right)
        local children = { left }
        if right then children[2] = right end
        for _, field in ipairs(children) do
            field.width = 320
            if field.type == "slider" then field.inline, field.inputWidth = true, 48 end
            if field.type ~= "checkbox" and field.type ~= "button" then
                field.inlineLabel, field.labelWidth, field.controlWidth, field.gap = true, 140, 180, 0
                field.labelJustifyH = "LEFT"
            end
        end
        return { type = "row", gap = 18, children = children }
    end
    local function Section(key)
        return { type = "divider", label = L["section." .. key], alignLeft = true, width = 658 }
    end
    local function Font(key)
        return Field("font", key, { prependOptions = {
            { text = L["font.chat"], value = "chat", fontPath = ChatFontNormal and select(1, ChatFontNormal:GetFont()) },
            { text = L["font.damage"], value = "damage", fontPath = DAMAGE_TEXT_FONT },
        } })
    end
    local original = db.barStyle == "original"
    local function OffsetSlider(key)
        local limit = original and key == "barTextOffsetY" and 20 or 40
        local field = Field("slider", key, { min = -limit, max = limit, step = 1 })
        if original then return field end
        field.get = function()
            local config = Config()
            local offsets = config.textOffsets[config.textLayout]
            return TextOffset(offsets and offsets[key])
        end
        field.set = function(value)
            local config = Config()
            local layouts, mode = config.textOffsets, config.textLayout
            layouts[mode] = layouts[mode] or {}
            layouts[mode][key] = TextOffset(value)
            Change()
        end
        return field
    end
    local function Offsets(prefix)
        return Row(OffsetSlider(prefix .. "TextOffsetX"), OffsetSlider(prefix .. "TextOffsetY"))
    end
    local options = {
        Section("layout"),
        Row(Field("dropdown", "barStyle", { options = Choices("style.", { "original", "wind", "line", "orbit", "ribbon" }) }),
            Field("dropdown", "textLayout", { options = Choices("textLayout.", { "classic", "equal", "level", "sym", "straight" }), disabled = original })),
        Row(Field("slider", "width", { min = 300, max = 700, step = 1 }),
            Field("slider", original and "height" or "styleHeight", { min = 4, max = 64, step = 1 })),
    }
    local function Add(item) options[#options + 1] = item end
    if original then
        Add(Row(Field("dropdown", "layout", { options = Choices("layout.", { "left", "right", "center", "plain" }) }),
            Field("dropdown", "ring", { options = Choices("ring.", ringOrder), disabled = db.layout == "plain" })))
        Add(Row(Field("slider", "diameter", { min = 36, max = 80, step = 1, tooltip = L["setting.diameter.tooltip"], disabled = db.layout == "plain" })))
        Add(Section("track"))
        Add(Row(Field("dropdown", "cornerMode", { options = Choices("corner.", { "theme", "square", "rounded" }) })))
        Add(Row(Field("color", "backgroundColor", { hasAlpha = true }), Field("color", "borderColor", { hasAlpha = true })))
        Add(Section("fill"))
        Add(Row(Field("texture", "texture")))
        Add(Row(Field("checkbox", "gradient"), Field("checkbox", "vertical", { disabled = not db.gradient })))
        Add(Row(Field("color", "startColor", { hasAlpha = true }), Field("color", "endColor", { hasAlpha = true, disabled = not db.gradient })))
    end
    if Buffs and Buffs.supported then
        local disabled = not WantsBuffs(db)
        Add(Section("buffs"))
        Add(Row(Field("checkbox", "showBuffs", { tooltip = L["setting.showBuffs.tooltip"] }), Field("dropdown", "buffPosition", {
            options = Choices("buffPosition.", { "right", "left", "bl", "br", "tl", "tr" }), disabled = disabled })))
        Add(Row(Field("slider", "buffSize", { min = 20, max = 64, step = 1, disabled = disabled }),
            Field("checkbox", "showBuffMissing", { disabled = disabled })))
        Add(Row(Field("checkbox", "showBuffCount", { disabled = disabled }), Field("checkbox", "showBuffTime", { disabled = disabled })))
    end
    local shared = {
        Section("restedFill"),
        Row(Field("checkbox", "showRested"),
            Field("checkbox", "notifyRestedDepleted", { tooltip = L["setting.notifyRestedDepleted.tooltip"] })),
        Row(Field("checkbox", "restedGradient"), Field("checkbox", "restedVertical", { disabled = not db.restedGradient })),
        Row(Field("color", "restedColor", { hasAlpha = true }), Field("color", "restedEndColor", { hasAlpha = true, disabled = not db.restedGradient })),
        Section("questFill"),
        Row(Field("checkbox", "showCompleted")),
        Row(Field("checkbox", "questGradient"), Field("checkbox", "questVertical", { disabled = not db.questGradient })),
        Row(Field("color", "questColor", { hasAlpha = true }), Field("color", "questEndColor", { hasAlpha = true, disabled = not db.questGradient })),
        Section("barText"),
        Row(Field("checkbox", "showLevel"), Field("dropdown", "levelFormat", { options = Choices("levelFormat.", { "auto", "lv", "suffix", "number" }) })),
        not original and db.textLayout == "sym" and Row(Field("checkbox", "showNextLevel")),
        Row(Font("font"), Field("dropdown", "textStyle", { options = GUI2.Form:BuildFontOutlineOptions() })),
        Row(Field("slider", "levelSize", { min = 12, max = 36, step = 1 }), Field("color", "levelColor", { hasAlpha = true })),
        Offsets("level"),
        Row(Field("slider", "barSize", { min = 9, max = 22, step = 1 }), Field("color", "barColor", { hasAlpha = true })),
        Offsets("bar"),
        Offsets("eta"),
        Row(Field("checkbox", "showPercent"), Field("checkbox", "showRestedPercent")),
        Row(Field("checkbox", "showKills", { tooltip = L["setting.showKills.tooltip"] }), Field("checkbox", "showETA")),
        Section("detailText"),
        Row(Field("slider", "detailBackgroundAlpha", { min = 0, max = 1, step = 0.01, precision = 2, tooltip = L["setting.detailBackgroundAlpha.tooltip"] }),
            Field("dropdown", "detailCornerMode", { options = Choices("corner.", { "theme", "square", "rounded" }) })),
        Row({ type = "button", label = L["setting.resetDetailPosition"], onClick = function()
            Config().detailPosition = nil
            Change()
        end }),
        Row(Font("detailFont"), Field("dropdown", "detailTextStyle", { options = GUI2.Form:BuildFontOutlineOptions() })),
        Row(Field("slider", "detailSize", { min = 9, max = 20, step = 1 }), Field("color", "detailColor", { hasAlpha = true })),
        Section("details"),
        Row(Field("checkbox", "showDetailLevel"), Field("checkbox", "showDetailHints")),
    }
    for _, item in ipairs(shared) do if item then Add(item) end end
    local function DetailField(key)
        return { type = "checkbox", label = L["detail." .. key],
            get = function() return Config().details[key] == true end,
            set = function(value) Config().details[key] = value == true; Change() end }
    end
    for index = 1, #detailKeys, 2 do
        options[#options + 1] = Row(DetailField(detailKeys[index]), detailKeys[index + 1] and DetailField(detailKeys[index + 1]))
    end
    options[#options + 1] = Section("behavior")
    options[#options + 1] = Row(Field("checkbox", "hoverEnabled"), Field("checkbox", "pinEnabled"))
    options[#options + 1] = Row(Field("checkbox", "hideMax"), Field("checkbox", "hideNative"))
    options[#options + 1] = { type = "button", label = L["setting.reset"], onClick = function()
        local config = Config()
        config.cornerMode, config.showBuffs, config.etaTextOffsetY = nil, nil, nil
        config.detailCornerMode, config.detailPosition = nil, nil
        for key, value in pairs(defaults) do
            if type(value) == "table" then
                config[key] = {}
                for k, v in pairs(value) do config[key][k] = v end
            else config[key] = value end
        end
        Change()
        if Feature.RefreshCurrentModule then Feature.RefreshCurrentModule() end
    end }
    if GUI2.FontStyle and GUI2.FontStyle.MergeOptions then
        GUI2.FontStyle:MergeOptions(options, {
            {key="experience:level",label=L["setting.levelText"],sources={"levelSize","font","textStyle","levelColor"}},
            {key="experience:bar",label=L["setting.barText"],sources={"barSize","barColor"}},
            {key="experience:detail",label=L["setting.text"],sources={"detailSize","detailFont","detailTextStyle","detailColor"}},
        })
    end
    return options
end

function Feature:OnSettingsLeave()
    StopPanelDrag(true)
    StopPreviewDrag(true)
    if leaveTimer then leaveTimer:Cancel(); leaveTimer = nil end
    hovering = false
    if colorPreview then colorPreview = false; Render() end
    if not pinned then SetDetails(false) end
end

function Feature:GetStats()
    local buffListeners, buffTimers = 0, 0
    if buffMode then buffListeners, buffTimers = Buffs:Stats() end
    return { active = active, listeners = listeners + buffListeners, pending = pending ~= nil,
        timers = (pending and 1 or 0) + (leaveTimer and 1 or 0) + (timeTimer and 1 or 0) + buffTimers, events = eventCount,
        buffListeners = buffListeners, buffTimers = buffTimers,
        timeRefresh = timeTimer ~= nil,
        refreshes = refreshCount, rows = #detailKeys, idleTickers = 0 }
end

YUI.Module:Register({
    id = MODULE, owner = owner, product = PRODUCT,
    dependencies = { "core.db", "core.event", "core.locale", "core.api" },
    getEnabled = function() return Components:IsEnabled(KEY) end,
    OnEnable = function() Toggle(true) end,
    OnDisable = function() Toggle(false) end,
    OnProfileChanged = function()
        Model.Reset(state, Now())
        Toggle(Components:IsEnabled(KEY))
    end,
})
Components:RegisterFeature(KEY, Feature)

if GUI2.FontStyle and GUI2.FontStyle.RegisterConfig then
    local style = GUI2.FontStyle
    local function FontPath(value)
        if value=="chat" then return ChatFontNormal and select(1,ChatFontNormal:GetFont()) or STANDARD_TEXT_FONT end
        if value=="damage" then return DAMAGE_TEXT_FONT or STANDARD_TEXT_FONT end
        return style.FontPath(value,GUI2:GetFont("font.family.body"))
    end
    local function FontOptions()
        return {
            {text=L["font.chat"],value="chat",fontPath=FontPath("chat")},
            {text=L["font.damage"],value="damage",fontPath=FontPath("damage")},
        }
    end
    style:RegisterConfig("experience", {
        label=function() return L["name"] end,
        get=function() return style.ComponentConfig(PRODUCT,KEY.."_Config") end,
        refresh=function() if active or frame and frame:IsShown() then Change() end end,
        targets={
            {id="level",label=function() return L["setting.levelText"] end,fields={font="font",size="levelSize",color="levelColor",monochrome="monochrome"},effect="textStyle",format="camel",defaults=defaults,minSize=12,maxSize=36,fontPath=FontPath,fontOptions=FontOptions},
            {id="bar",label=function() return L["setting.barText"] end,fields={font="font",size="barSize",color="barColor",monochrome="monochrome"},effect="textStyle",format="camel",defaults=defaults,minSize=9,maxSize=22,fontPath=FontPath,fontOptions=FontOptions},
            {id="detail",label=function() return L["section.detailText"] end,fields={font="detailFont",size="detailSize",color="detailColor",monochrome="detailMonochrome"},effect="detailTextStyle",format="camel",defaults=defaults,minSize=9,maxSize=20,fontPath=FontPath,fontOptions=FontOptions},
        },
    })
end
