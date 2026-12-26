local ADDON_NAME, addon = ...
local YUI = _G.YUI or addon
local Glow = YUI and YUI.InteractionGlow
local bootstrap = _G.YUI_CORE_EMBED_STATE and _G.YUI_CORE_EMBED_STATE[ADDON_NAME]
if not Glow or (bootstrap and bootstrap.productEnabled == false) then return end

local Adapter = Glow.Adapter
local ClientOptions = Glow.ClientOptions
local Components, Event = YUI.Components, YUI.Event
local L = YUI.Locale:Get("InteractionGlow")
local KEY, MODULE = "InteractionGlow", "component.interactionglow"
local RANGE_INTERVAL = 0.15
local MAX_UNKNOWN_RANGE_READS = 4
local MAX_PLATE_RETRIES = 5
local OPTION_RECHECK_DELAY = 1
local WORLD_OPTION_FOLLOWUP_DELAY = 3
-- The native object plate is above the model. Offset the effect only in the world.
local WORLD_CENTER_OFFSET_Y = -48
local BOBBER_CENTER_OFFSET_Y = -35

local owner, restoreOwner = {}, {}
local eventOptions = { moduleId = MODULE }
local following, paused, categories, visual, protectCharacter
local targetPlate, targetToken, readUnit, identity, currentKind, currentKey
local lastPublicGUID, pendingDisplayState
local waitingForPlate, waitingGUID, plateRetryTimer, plateRetries, checkedLatePlates
local displayedName
local range, blocked, displayState, displayedKind, displayedStyle, requestedStyle, anonymousEpoch
local unknownRangeReads = 0
local collected
local red, green, blue
local sourceIcons, sourceName, sourceNameAlpha, unlabeled = {}, nil, nil, nil
local refreshTimer, rangeTicker, optionRecheckTimer
local worldOptionsPending, worldOptionFollowup
local invalidateCategory, identityChanged, cursorChanged
local reviewClientOptions, provisionClientOptions
local plateUnitsByGUID, plateGUIDsByUnit = {}, {}
local classifications, rangeReads, visualUpdates, plateRechecks = 0, 0, 0, 0
local lootGUID, lootID, lootLostAt, readyChecked
local chestStore, learnedChests, chestEnabled
local LOOT_GRACE = 2

local function ClearLootCandidate()
    lootGUID, lootID, lootLostAt, readyChecked = nil, nil, nil, nil
end

local function BindChestStore()
    ClearLootCandidate()
    chestStore = YUI.DB and YUI.DB:GetGlobal(Glow.product)
    local saved = chestStore and chestStore.InteractionGlowChests
    learnedChests = type(saved) == "table" and saved or nil
    Adapter.SetLearnedChests(learnedChests)
end

local function EndRangeProbe()
    cursorChanged = nil
    if rangeTicker then
        rangeTicker:Cancel()
        rangeTicker = nil
    end
end

local function RestoreNativeLabel()
    for region, alpha in pairs(sourceIcons) do
        Adapter.RestoreLabelRegion(region, alpha)
        sourceIcons[region] = nil
    end
    Adapter.RestoreLabelRegion(sourceName, sourceNameAlpha)
    sourceName, sourceNameAlpha, unlabeled = nil, nil, nil
end

local function HideOverlay()
    EndRangeProbe()
    if displayState then
        visual:Stop()
        RestoreNativeLabel()
        displayState, displayedKind, displayedStyle, requestedStyle = nil, nil, nil, nil
        displayedName, pendingDisplayState = nil, nil
        visualUpdates = visualUpdates + 1
    end
end

local function DetachVisual()
    local frame = visual.frame
    pcall(frame.ClearAllPoints, frame)
    pcall(frame.SetParent, frame, nil)
end

local function Unbind()
    HideOverlay()
    if unlabeled then RestoreNativeLabel() end
    if targetPlate and visual then DetachVisual() end
    targetPlate, targetToken, readUnit = nil, nil, nil
end

local function ClearPlateWait()
    if plateRetryTimer then plateRetryTimer:Cancel() end
    waitingForPlate, waitingGUID, plateRetryTimer, plateRetries, checkedLatePlates = nil, nil, nil, 0, nil
end

local function ForgetTarget()
    -- 自动拾取可能先撤下软目标，保留短暂的来源核对窗口，不启动计时器。
    if lootID and not lootLostAt then lootLostAt = GetTime() end
    Unbind()
    ClearPlateWait()
    identity, lastPublicGUID, currentKey, currentKind = nil, nil, nil, nil
    range, blocked, collected = nil, nil, nil
    unknownRangeReads = 0
end

local function CancelRefresh()
    if refreshTimer then
        refreshTimer:Cancel()
        refreshTimer = nil
    end
    invalidateCategory, identityChanged = nil, nil
    reviewClientOptions, provisionClientOptions = nil, nil
end

local function CancelOptionRecheck()
    if optionRecheckTimer then
        optionRecheckTimer:Cancel()
        optionRecheckTimer = nil
    end
    worldOptionFollowup = nil
end

local function EnsureVisual()
    if not visual then
        visual = Glow.CreateVisual(nil, "world")
        visual.frame:SetIgnoreParentAlpha(true)
    end
    return visual
end

local function ReadRange()
    rangeReads = rangeReads + 1
    return Adapter.ReadRange(readUnit)
end

local function ReadCategory()
    classifications = classifications + 1
    local candidate
    currentKind, blocked, collected, candidate = Adapter.Classify(identity, readUnit, categories.quest.enabled)
    if candidate and chestStore and categories.chest.enabled then
        lootGUID, lootID, lootLostAt = identity, candidate, nil
    else
        ClearLootCandidate()
    end
end

local function OnLoot(event, _, fromItem)
    if not lootID then return end
    if event == "LOOT_CLOSED" then
        readyChecked = nil
        return
    end
    if paused or Adapter.InCombat() or not categories.chest.enabled
        or (lootLostAt and GetTime() - lootLostAt > LOOT_GRACE) then
        ClearLootCandidate()
        return
    end
    -- 旁边怪物的掉落不应消耗当前候选。同一次拾取只在 READY 尚无槽位时再读。
    if event == "LOOT_OPENED" and (readyChecked or YUI.API.Security.SafeBoolean(fromItem) ~= false) then return end
    local matched = Adapter.CheckChestLoot(lootGUID, lootID)
    readyChecked = event == "LOOT_READY" and matched ~= nil
    if not matched then return end
    if not learnedChests then
        learnedChests = {}
        chestStore.InteractionGlowChests = learnedChests
        Adapter.SetLearnedChests(learnedChests)
    end
    learnedChests[lootID] = true
    ClearLootCandidate()
end

local function HideNativeIcons()
    for region, previousAlpha in pairs(sourceIcons) do
        if previousAlpha == false then
            local alpha = Adapter.HideLabelRegion(region)
            if alpha and alpha > 0 then sourceIcons[region] = alpha end
        end
    end
end

local function RefreshNativeLabel(hideName)
    local nameRegion = Adapter.ReadNativeLabel(targetPlate, sourceIcons)
    HideNativeIcons()
    if sourceName ~= nameRegion then
        Adapter.RestoreLabelRegion(sourceName, sourceNameAlpha)
        sourceName, sourceNameAlpha = nameRegion, nil
    end
    if hideName then
        if sourceNameAlpha == nil then
            local alpha = Adapter.HideLabelRegion(sourceName)
            if alpha and alpha > 0 then sourceNameAlpha = alpha end
        end
    elseif sourceNameAlpha then
        Adapter.RestoreLabelRegion(sourceName, sourceNameAlpha)
        sourceNameAlpha = nil
    end
end

local FlushRefresh
local function QueueRefresh(recategorize, changed)
    if not following or paused then return end
    invalidateCategory = invalidateCategory or recategorize
    identityChanged = identityChanged or changed
    if refreshTimer then return end
    if C_Timer and C_Timer.NewTimer then
        refreshTimer = C_Timer.NewTimer(0, FlushRefresh)
    else
        FlushRefresh()
    end
end

local ProbeRange
local function Present(refreshLabel, confirmState, refreshName)
    local category = currentKind and categories[currentKind]
    if collected or not (targetPlate and category and category.enabled) then
        HideOverlay()
        -- Keep the player's original preference for world objects without a YUI label.
        local hideLabel = targetPlate and ClientOptions.OwnsHiddenObjectIcons()
        if hideLabel and (not unlabeled or refreshLabel) then
            RefreshNativeLabel(true)
            unlabeled = true
        elseif not hideLabel and unlabeled then
            RestoreNativeLabel()
        end
        return
    end

    local state = "unknown"
    if range == true then
        state = blocked and "blocked" or "ready"
    elseif range == false then
        state = "far"
    end
    if displayState and displayState ~= state and (not confirmState or pendingDisplayState ~= state) then
        pendingDisplayState, state = state, displayState
    else
        pendingDisplayState = nil
    end
    local style = displayedStyle
    if requestedStyle ~= category.style or not style then
        requestedStyle = category.style
        style = Glow:ResolveStyle(requestedStyle, currentKey)
    end

    local view = EnsureVisual()
    local frame = view.frame
    local isBobber = currentKind == "bobber"
    if not displayState then
        if unlabeled then RestoreNativeLabel() end
        -- Keep the renderer and its only anchor in the native nameplate hierarchy.
        if not pcall(frame.SetParent, frame, targetPlate) then return end
    end
    if not displayState or isBobber ~= (displayedKind == "bobber") then
        local offsetY = isBobber and BOBBER_CENTER_OFFSET_Y or WORLD_CENTER_OFFSET_Y
        if not pcall(frame.SetPoint, frame, "CENTER", targetPlate, "CENTER", 0, offsetY) then
            HideOverlay()
            DetachVisual()
            return
        end
        view.anchorWrites = (view.anchorWrites or 0) + 1
    end
    local kindChanged = displayedKind ~= currentKind
    local name = displayedName
    if kindChanged then
        name = Adapter.ReadName(readUnit)
    elseif refreshLabel and (refreshName or not name) then
        name = Adapter.ReadName(readUnit) or name
    end
    local labelChanged = kindChanged or displayedName ~= name
    if labelChanged then
        displayedName = name
        view:SetWorldLabel(displayedName, currentKind)
    end
    if not displayState or refreshLabel then RefreshNativeLabel(displayedName ~= nil) end
    local color = category.color
    local styleChanged = displayedStyle ~= style
    local colorChanged = red ~= color.r or green ~= color.g or blue ~= color.b
    if styleChanged or colorChanged then
        view:SetStyle(style, color.r, color.g, color.b)
        red, green, blue = color.r, color.g, color.b
    end
    if displayState ~= state then
        local alpha = state == "ready" and 1 or (state == "far" and 0.58 or 0.38)
        view:SetAlpha(alpha, displayState ~= nil)
    end
    view:SetProtectCharacter(protectCharacter)
    if not displayState or styleChanged or (displayState == "blocked" and state ~= "blocked") then
        view:Play()
    end
    if state == "blocked" and (displayState ~= state or styleChanged) then view:Pause() end
    if displayState ~= state or labelChanged or styleChanged or colorChanged then
        visualUpdates = visualUpdates + 1
    end
    displayState, displayedKind, displayedStyle = state, currentKind, style

    if not rangeTicker and unknownRangeReads < MAX_UNKNOWN_RANGE_READS and C_Timer and C_Timer.NewTicker then
        rangeTicker = C_Timer.NewTicker(RANGE_INTERVAL, ProbeRange)
    end
end

ProbeRange = function()
    if not following or paused or Adapter.InCombat() then
        ForgetTarget()
        return
    end
    -- The soft token may already refer to the next object while a rebind is queued.
    if identityChanged then return end
    if readUnit then
        local exists, guid = Adapter.ReadTarget(readUnit)
        if not exists or guid ~= identity then
            QueueRefresh(true)
            return
        end
    end
    local refreshCursor = cursorChanged
    cursorChanged = nil
    local current = ReadRange()
    if current == nil then
        unknownRangeReads = unknownRangeReads + 1
        if unknownRangeReads >= MAX_UNKNOWN_RANGE_READS then EndRangeProbe() end
    else
        unknownRangeReads = 0
    end
    local kind, wasBlocked, wasCollected = currentKind, blocked, collected
    if (refreshCursor and kind ~= "book") or (current == true and range ~= true) then ReadCategory() end
    local changed = current ~= range or kind ~= currentKind or wasBlocked ~= blocked or wasCollected ~= collected
    if not changed and not pendingDisplayState and not (refreshCursor and not displayedName) then return end
    range = current
    Present(not displayedName, true)
end

local function RetryPlate()
    plateRetryTimer = nil
    plateRetries = plateRetries + 1
    plateRechecks = plateRechecks + 1
    QueueRefresh()
end

FlushRefresh = function()
    refreshTimer = nil
    local recategorize, changed = invalidateCategory, identityChanged
    invalidateCategory, identityChanged = nil, nil
    if not following or paused or Adapter.InCombat() then return end
    if reviewClientOptions then
        local provision = provisionClientOptions
        reviewClientOptions, provisionClientOptions = nil, nil
        ClientOptions.Sync(provision, optionRecheckTimer ~= nil)
    end

    local exists, guid = Adapter.ReadTarget()
    if exists == false then
        ForgetTarget()
        return
    end
    local plate, token = Adapter.ReadPlate(guid, plateUnitsByGUID[guid] or targetToken)
    local sameWait = waitingForPlate and waitingGUID == guid
    if not plate and guid and (not sameWait or (plateRetries == MAX_PLATE_RETRIES and not checkedLatePlates)) then
        if sameWait then checkedLatePlates = true end
        plate, token = Adapter.FindExistingPlate(guid)
        if plate then plateUnitsByGUID[guid], plateGUIDsByUnit[token] = token, guid end
    end
    local sourceUnit
    if not exists and token then
        local tokenExists, tokenGUID = Adapter.ReadTarget(token)
        if tokenExists and (not guid or guid == tokenGUID) then
            exists, guid, sourceUnit = true, guid or tokenGUID, token
        end
    end
    if not exists then
        ForgetTarget()
        return
    end
    if lootID and guid and guid ~= lootGUID then ClearLootCandidate() end
    if not plate then
        if not sameWait then
            ForgetTarget()
            waitingForPlate, waitingGUID = true, guid
        end
        if not plateRetryTimer and plateRetries < MAX_PLATE_RETRIES and C_Timer and C_Timer.NewTimer then
            plateRetryTimer = C_Timer.NewTimer(RANGE_INTERVAL, RetryPlate)
        end
        return
    end
    local newTarget = not currentKey or targetPlate ~= plate or (lastPublicGUID and guid and lastPublicGUID ~= guid)
    local sourceChanged = sourceUnit ~= readUnit
    local refreshIdentity = guid ~= identity or (changed and not guid)
    if newTarget then
        Unbind()
        targetPlate, lastPublicGUID = plate, nil
        if guid then
            currentKey = guid
        else
            anonymousEpoch = (anonymousEpoch or 0) + 1
            currentKey = "current:" .. anonymousEpoch
        end
    end
    targetToken, readUnit, identity = token or targetToken, sourceUnit, guid
    lastPublicGUID = guid or lastPublicGUID
    ClearPlateWait()
    if newTarget or recategorize or sourceChanged or refreshIdentity or not currentKind then
        cursorChanged = nil
        ReadCategory()
        range = nil
        unknownRangeReads = 0
        if currentKind and not collected then range = ReadRange() end
    elseif range == nil and unknownRangeReads >= MAX_UNKNOWN_RANGE_READS then
        unknownRangeReads = 0
        range = ReadRange()
    end
    Present(true, false, sourceChanged or refreshIdentity)
end

local function RecheckClientOptions()
    optionRecheckTimer = nil
    if not following or paused or Adapter.InCombat() then return end
    if worldOptionFollowup then
        worldOptionFollowup = nil
        optionRecheckTimer = C_Timer.NewTimer(WORLD_OPTION_FOLLOWUP_DELAY, RecheckClientOptions)
    else
        worldOptionsPending = nil
    end
    ClientOptions.Sync(true, true)
    QueueRefresh()
end

local function QueueClientOptions(recheck)
    reviewClientOptions, provisionClientOptions = true, true
    if recheck and not optionRecheckTimer and C_Timer and C_Timer.NewTimer then
        ClientOptions.BeginSettling()
        optionRecheckTimer = C_Timer.NewTimer(OPTION_RECHECK_DELAY, RecheckClientOptions)
    end
end

local function OnSoftTargetChanged()
    QueueRefresh(false, true)
end

local function ForgetPlateUnit(unit)
    local guid = plateGUIDsByUnit[unit]
    if not guid then return end
    if plateUnitsByGUID[guid] == unit then plateUnitsByGUID[guid] = nil end
    plateGUIDsByUnit[unit] = nil
end

local function OnNamePlateAdded(_, unit)
    if not Adapter.IsUnitToken(unit) then return end
    ForgetPlateUnit(unit)
    local guid = Adapter.ReadNameplateGUID(unit)
    if guid then
        plateGUIDsByUnit[unit], plateUnitsByGUID[guid] = guid, unit
    end
    if waitingForPlate or unit == targetToken or (guid and (not currentKey or guid == identity)) then QueueRefresh() end
end

local function OnNamePlateRemoved(_, unit)
    if not Adapter.IsUnitToken(unit) then return end
    ForgetPlateUnit(unit)
    if targetPlate and (unit == targetToken or (not targetToken and Adapter.ReadPlate() ~= targetPlate)) then
        ForgetTarget()
        QueueRefresh()
    end
end

local function OnClassificationChanged()
    if currentKey or waitingForPlate then QueueRefresh(true) end
end

local function OnQuestChanged()
    Adapter.ResetQuestEvidence()
    OnClassificationChanged()
end

local function OnBagsChanged()
    if currentKind == "book" then QueueRefresh(true) end
end

local function OnCursorChanged()
    if waitingForPlate then
        if not plateRetryTimer then QueueRefresh() end
        return
    end
    if not currentKey then return end
    if not currentKind then
        QueueRefresh(true)
    elseif displayState and (currentKind ~= "book" or not displayedName) then
        if rangeTicker then cursorChanged = true else QueueRefresh(currentKind ~= "book") end
    end
end

local function SuspendFollowing(event)
    paused = true
    ClearLootCandidate()
    if event == "PLAYER_LEAVING_WORLD" then
        plateUnitsByGUID, plateGUIDsByUnit, worldOptionsPending = {}, {}, nil
    end
    CancelRefresh()
    CancelOptionRecheck()
    ForgetTarget()
end

local function OnWorldReady(event)
    if event == "PLAYER_ENTERING_WORLD" then worldOptionsPending = true end
    paused = Adapter.InCombat()
    if not paused then
        if worldOptionsPending and (event == "PLAYER_ENTERING_WORLD" or not optionRecheckTimer) then
            worldOptionFollowup = true
        end
        QueueClientOptions(event ~= "PLAYER_REGEN_ENABLED" or worldOptionFollowup)
        QueueRefresh(true)
    end
end

local function OnOptionChanged(_, name)
    local mask = visual and visual.playerMask
    if mask and mask.style then
        local cvar = YUI.API.Security.SafeString(name)
        if cvar and cvar:lower() == "camerafov" then mask:ReadFieldOfView() end
    end
    if ClientOptions.HandlesEvent(name) then
        reviewClientOptions = true
        QueueRefresh()
    end
end

local function OnInputChanged()
    ClientOptions.NoteInputTransition()
    QueueClientOptions(not paused)
    QueueRefresh()
end

local function RetryClientRestore()
    if ClientOptions.Release() then Event:OffOwner(restoreOwner) end
end

local function OnLogout()
    paused = true
    ClearLootCandidate()
    CancelRefresh()
    CancelOptionRecheck()
    ForgetTarget()
    Adapter.ResetQuestEvidence()
    ClientOptions.Release()
end

local listeners = {
    LOOT_READY = OnLoot,
    LOOT_OPENED = OnLoot,
    LOOT_CLOSED = OnLoot,
    VARIABLES_LOADED = OnWorldReady,
    PLAYER_ENTERING_WORLD = OnWorldReady,
    PLAYER_LEAVING_WORLD = SuspendFollowing,
    PLAYER_REGEN_DISABLED = SuspendFollowing,
    PLAYER_REGEN_ENABLED = OnWorldReady,
    PLAYER_SOFT_INTERACT_CHANGED = OnSoftTargetChanged,
    NAME_PLATE_UNIT_ADDED = OnNamePlateAdded,
    NAME_PLATE_UNIT_REMOVED = OnNamePlateRemoved,
    QUEST_ACCEPTED = OnQuestChanged,
    QUEST_LOG_UPDATE = OnQuestChanged,
    QUEST_REMOVED = OnQuestChanged,
    QUEST_TURNED_IN = OnQuestChanged,
    BAG_UPDATE_DELAYED = OnBagsChanged,
    SKILL_LINES_CHANGED = OnClassificationChanged,
    WORLD_CURSOR_TOOLTIP_UPDATE = OnCursorChanged,
    CVAR_UPDATE = OnOptionChanged,
    INPUT_DEVICE_INTERFACE_TRANSITION = OnInputChanged,
    PLAYER_LOGOUT = OnLogout,
}
local playerEvents = { "UNIT_SPELLCAST_CHANNEL_START", "UNIT_SPELLCAST_CHANNEL_STOP" }
local playerOptions = { moduleId = MODULE, unit = "player" }

local function ReadSettings()
    local settings = Glow:GetSettings()
    categories, protectCharacter = settings.categories, settings.protectCharacter
    chestEnabled = categories.chest.enabled
    BindChestStore()
end

local function Start()
    if following then return end
    Event:OffOwner(restoreOwner)
    ClientOptions.Begin()
    following = true
    ReadSettings()
    for event, handler in pairs(listeners) do Event:On(event, handler, owner, eventOptions) end
    for _, event in ipairs(playerEvents) do Event:On(event, OnClassificationChanged, owner, playerOptions) end
    if not IsLoggedIn or IsLoggedIn() then OnWorldReady() end
end

local function Stop()
    following, paused = nil, nil
    ClearLootCandidate()
    chestStore, learnedChests = nil, nil
    Adapter.SetLearnedChests(nil)
    plateUnitsByGUID, plateGUIDsByUnit, worldOptionsPending = {}, {}, nil
    Event:OffOwner(owner)
    CancelRefresh()
    CancelOptionRecheck()
    ForgetTarget()
    Adapter.ResetQuestEvidence()
    categories = nil
    if not ClientOptions.Release() then
        Event:On("PLAYER_REGEN_ENABLED", RetryClientRestore, restoreOwner)
        Event:On("INPUT_DEVICE_INTERFACE_TRANSITION", RetryClientRestore, restoreOwner)
        Event:On("PLAYER_LOGOUT", RetryClientRestore, restoreOwner)
    end
end

function Glow:RefreshDisplay(kind)
    if not following then return end
    if kind == "chest" and chestEnabled ~= categories.chest.enabled then
        chestEnabled = categories.chest.enabled
        if not chestEnabled then
            ClearLootCandidate()
        elseif currentKey and (not currentKind or currentKind == "chest") then
            QueueRefresh(true)
            return
        end
    end
    if kind == "quest" and (currentKind == "quest" or currentKind == "chest") then
        QueueRefresh(true)
        return
    end
    if kind and kind ~= currentKind then return end
    Present()
end

function Glow:RefreshCharacterMask(enabled)
    protectCharacter = enabled
    if displayState then visual:SetProtectCharacter(enabled) end
end

local Feature = {
    id = KEY, name = L.name, description = L.description,
    default = false, order = 309, tags = { "实用功能" },
    product = Glow.product, storageKey = KEY, sourceRoot = "Components\\InteractionGlow",
    versions = { "forever" }, assetFolders = { "Components\\InteractionGlow\\Media" },
    toolboxManaged = true, settingsMode = "inline",
    modSwitchImage = "modswitch\\interactionglow-bg.png", modSwitchImageCrop = false,
    callback = function(enabled)
        if enabled then YUI.Module:Enable(MODULE) else YUI.Module:Disable(MODULE) end
    end,
}

function Feature:GetOptions()
    return Glow:GetOptions()
end

function Feature:GetStats()
    local mask = visual and visual.playerMask
    return {
        active = following == true, visible = displayState ~= nil,
        timers = (refreshTimer and 1 or 0) + (rangeTicker and 1 or 0)
            + (plateRetryTimer and 1 or 0) + (optionRecheckTimer and 1 or 0),
        classifications = classifications, rangeReads = rangeReads, visualUpdates = visualUpdates,
        plateRechecks = plateRechecks,
        maskActive = (mask and mask.style ~= nil) == true, maskWrites = mask and mask.writes or 0,
        maskApplied = (mask and mask.applied ~= nil) == true,
    }
end

YUI.Module:Register({
    id = MODULE, owner = owner, product = Glow.product,
    dependencies = { "core.db", "core.event", "core.api" },
    getEnabled = function() return Components:IsEnabled(KEY) end,
    OnEnable = Start, OnDisable = Stop,
    OnProfileChanged = function()
        if following then
            CancelRefresh()
            ForgetTarget()
            ReadSettings()
            QueueRefresh(true)
        end
    end,
})
Components:RegisterFeature(KEY, Feature)
