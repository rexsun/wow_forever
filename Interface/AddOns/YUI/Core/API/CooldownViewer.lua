local _, addonTable = ...
local YUI = _G.YUI or addonTable
if not YUI then return end

YUI.API = YUI.API or {}
if YUI.API.CooldownViewer
    and type(YUI.API.CooldownViewer.ReadEntries) == "function" then
    return
end

local CooldownViewer = YUI.API.CooldownViewer or {}
YUI.API.CooldownViewer = CooldownViewer

local function SupportsClient()
    return YUI.IsRetail ~= false or YUI.IsForever == true
end

local CATEGORY_DEFINITIONS = {
    {
        key = "essential",
        enumKey = "Essential",
        required = true,
        display = true,
    },
    {
        key = "utility",
        enumKey = "Utility",
        required = true,
        display = true,
    },
    {
        key = "trackedBuff",
        enumKey = "TrackedBuff",
        required = true,
        display = true,
    },
    {
        key = "trackedBar",
        enumKey = "TrackedBar",
        required = true,
        display = true,
    },
    {
        key = "equipSlotEssential",
        enumKey = "EquipSlotEssential",
    },
    {
        key = "equipSlotTracked",
        enumKey = "EquipSlotTracked",
    },
    {
        key = "specAgnosticEssential",
        enumKey = "SpecAgnosticEssential",
    },
    {
        key = "specAgnosticTracked",
        enumKey = "SpecAgnosticTracked",
    },
    { key = "hiddenSpell", enumKey = "HiddenSpell", rawOnly = true },
    { key = "hiddenAura", enumKey = "HiddenAura", rawOnly = true },
    { key = "groupBuff", enumKey = "GroupBuff", rawOnly = true },
}

local SPELL_CATEGORY_PRESENTATION = {
    [4] = {
        kind = "combatPotion",
        icon = "Interface/ICONS/INV_POTION_114",
    },
    [30] = {
        kind = "healthPotion",
        icon = "Interface/ICONS/INV_POTION_54",
    },
    [1711] = {
        kind = "healthstone",
        icon = "Interface/ICONS/Warlock_ Healthstone",
    },
    [2566] = {
        kind = "healthstone",
        icon = "Interface/ICONS/Warlock_ Bloodstone",
    },
}

local RUNTIME_VIEWERS = {
    essential = "EssentialCooldownViewer",
    utility = "UtilityCooldownViewer",
    trackedBuff = "BuffIconCooldownViewer",
    trackedBar = "BuffBarCooldownViewer",
}

local MAX_SUPPORTED_LAYOUT_DATA_VERSION = 5

CooldownViewer.AURA_REFRESH_EVENT =
    CooldownViewer.AURA_REFRESH_EVENT or "YUI_COOLDOWN_VIEWER_AURA_REFRESH"
CooldownViewer.AURA_ACTIVE_STATE_EVENT = CooldownViewer.AURA_ACTIVE_STATE_EVENT
    or "YUI_COOLDOWN_VIEWER_AURA_ACTIVE_STATE"
CooldownViewer.auraRefreshFrames = CooldownViewer.auraRefreshFrames
    or setmetatable({}, { __mode = "k" })
CooldownViewer.auraRefreshNotificationsEnabled =
    CooldownViewer.auraRefreshNotificationsEnabled == true
CooldownViewer.auraRefreshObservedFrames =
    CooldownViewer.auraRefreshObservedFrames
    or setmetatable({}, { __mode = "k" })
CooldownViewer.auraActiveStateObservedFrames =
    CooldownViewer.auraActiveStateObservedFrames
    or setmetatable({}, { __mode = "k" })
CooldownViewer.auraObservedViewers = CooldownViewer.auraObservedViewers
    or setmetatable({}, { __mode = "k" })
CooldownViewer.auraRefreshPendingFrames =
    CooldownViewer.auraRefreshPendingFrames
    or setmetatable({}, { __mode = "k" })
CooldownViewer.auraRefreshPendingIdentities =
    CooldownViewer.auraRefreshPendingIdentities or {}
CooldownViewer.totemSelectionFrames = CooldownViewer.totemSelectionFrames
    or setmetatable({}, { __mode = "k" })
CooldownViewer.auraRemovedInstances =
    CooldownViewer.auraRemovedInstances or {}
CooldownViewer.auraFullReconciles =
    CooldownViewer.auraFullReconciles or {}
CooldownViewer.auraIdentityByUnit = CooldownViewer.auraIdentityByUnit or {
    player = {},
    target = {},
}
CooldownViewer.auraRefreshViewerHooks =
    CooldownViewer.auraRefreshViewerHooks
    or setmetatable({}, { __mode = "k" })
CooldownViewer.auraViewerVisibility = CooldownViewer.auraViewerVisibility
    or setmetatable({}, { __mode = "k" })
CooldownViewer.auraRefreshStats = CooldownViewer.auraRefreshStats or {
    frameSignals = 0,
    frameSignalsCoalesced = 0,
    frameRefreshes = 0,
    durationUnavailable = 0,
    removalSignals = 0,
    fullUpdates = 0,
    authoritativeClears = 0,
    transientPreserves = 0,
    activeStateSignals = 0,
}

CooldownViewer.runtimeFrames = CooldownViewer.runtimeFrames or {}
CooldownViewer.auraStackSources = CooldownViewer.auraStackSources or {}
CooldownViewer.exactPlayerAuraSources = CooldownViewer.exactPlayerAuraSources or {}
CooldownViewer.auraStackSourceSpecTag =
    CooldownViewer.auraStackSourceSpecTag or nil
CooldownViewer.auraStackSourcesReady =
    CooldownViewer.auraStackSourcesReady == true
for category in pairs(RUNTIME_VIEWERS) do
    CooldownViewer.runtimeFrames[category] =
        CooldownViewer.runtimeFrames[category]
        or setmetatable({}, { __mode = "v" })
end

local function GetSecurity()
    return YUI.API and YUI.API.Security
end

local function IsSecretValue(value)
    local security = GetSecurity()
    if security and security.IsSecretValue then
        return security.IsSecretValue(value) == true
    end
    local checker = _G.issecretvalue
    if not checker then return false end
    local ok, result = pcall(checker, value)
    return ok and result == true
end

local function SafeNumber(value)
    local security = GetSecurity()
    if security and security.SafeNumber then
        return security.SafeNumber(value)
    end
    if value == nil or IsSecretValue(value) then return nil end
    local ok, result = pcall(tonumber, value)
    if ok and not IsSecretValue(result) then return result end
    return nil
end

local function SafeBoolean(value)
    local security = GetSecurity()
    if security and security.SafeBoolean then
        return security.SafeBoolean(value)
    end
    if value == nil or IsSecretValue(value) then return nil end
    if type(value) == "boolean" then return value end
    return nil
end

local function SafeString(value)
    local security = GetSecurity()
    if security and security.SafeString then
        return security.SafeString(value)
    end
    if value == nil or IsSecretValue(value) then return nil end
    if type(value) == "string" then return value end
    return nil
end

local function SafeTable(value)
    if value == nil or IsSecretValue(value) then return nil end
    if type(value) == "table" then return value end
    return nil
end

local function SafeInteger(value)
    value = SafeNumber(value)
    if value and value == math.floor(value) then return value end
    return nil
end

local function SafePositiveInteger(value)
    value = SafeInteger(value)
    if value and value > 0 then return value end
    return nil
end

local function CopyNumberArray(value, positiveOnly)
    value = SafeTable(value)
    if not value then return {} end
    local copy = {}
    local seen = {}
    for index = 1, #value do
        local numberValue
        if positiveOnly then
            numberValue = SafePositiveInteger(value[index])
        else
            numberValue = SafeInteger(value[index])
        end
        if numberValue and not seen[numberValue] then
            seen[numberValue] = true
            copy[#copy + 1] = numberValue
        end
    end
    return copy
end

local function ResolveCategories(rawCatalog)
    local enum = _G.Enum
        and _G.Enum.CooldownViewerCategory
    if type(enum) ~= "table" then return nil end

    local ordered = {}
    local sourceById = {}
    local displayById = {}
    for index = 1, #CATEGORY_DEFINITIONS do
        local definition = CATEGORY_DEFINITIONS[index]
        local categoryId = not (definition.rawOnly and not rawCatalog) and SafeInteger(enum[definition.enumKey]) or nil
        if categoryId == nil then
            if definition.required then return nil end
        else
            local resolved = {
                key = definition.key,
                id = categoryId,
                required = definition.required == true,
                display = definition.display == true,
            }
            ordered[#ordered + 1] = resolved
            sourceById[categoryId] = definition.key
            if definition.display then
                displayById[categoryId] = definition.key
            end
        end
    end
    return ordered, sourceById, displayById
end

local function IsFlagSet(flags, flag)
    flags = SafeInteger(flags)
    flag = SafeInteger(flag)
    if flags == nil or flag == nil or flag < 1 then return false end

    local flagsUtil = _G.FlagsUtil
    if type(flagsUtil) == "table"
        and type(flagsUtil.IsSet) == "function" then
        local ok, result = pcall(flagsUtil.IsSet, flags, flag)
        result = ok and SafeBoolean(result) or nil
        if result ~= nil then return result end
    end

    return math.floor(flags / flag) % 2 == 1
end

local function CopyLinkedSpellIDs(value)
    return CopyNumberArray(value, true)
end

local function GetLayoutKey(value)
    local numberValue = SafeInteger(value)
    if numberValue ~= nil then return numberValue end
    return SafeString(value)
end

local function ReadMember(object, key)
    return object[key]
end

local function SafeMethod(object, methodName, ...)
    if object == nil then return false end
    local methodOK, method = pcall(ReadMember, object, methodName)
    if not methodOK or type(method) ~= "function" then return false end
    return pcall(method, object, ...)
end

local function GetFrameCooldownID(frame)
    local ok, cooldownID = SafeMethod(frame, "GetCooldownID")
    cooldownID = ok and SafePositiveInteger(cooldownID) or nil
    if cooldownID then return cooldownID end

    local fieldOK, fieldValue = pcall(ReadMember, frame, "cooldownID")
    return fieldOK and SafePositiveInteger(fieldValue) or nil
end

local AURA_REFRESH_VIEWERS = {
    {
        key = "trackedBuff",
        globalName = "BuffIconCooldownViewer",
    },
    {
        key = "trackedBar",
        globalName = "BuffBarCooldownViewer",
    },
}

local function AddAuraRefreshStat(field, amount)
    local stats = CooldownViewer.auraRefreshStats
    stats[field] = (tonumber(stats[field]) or 0) + (amount or 1)
end

local function GetAuraIdentity(category, cooldownID)
    cooldownID = SafePositiveInteger(cooldownID)
    if (category ~= "trackedBuff" and category ~= "trackedBar")
        or not cooldownID then
        return nil
    end
    return "aura:cdm:" .. tostring(cooldownID)
end

local function HasBoundAuraState(state)
    return type(state) == "table"
        and state.durationMode == "aura"
        and state.cooldownActive == true
        and state.available == true
end

local FlushAuraFrameRefreshesCallback

function CooldownViewer:UntrackAuraState(state, identity)
    local unit = state and state.viewerAuraUnit
    local instanceID = state and state.viewerAuraInstanceID
    local unitMap = unit and self.auraIdentityByUnit[unit]
    if unitMap and instanceID and unitMap[instanceID] == identity then
        unitMap[instanceID] = nil
    end
end

function CooldownViewer:TrackAuraState(state, identity, unit, instanceID)
    self:UntrackAuraState(state, identity)
    local unitMap = unit and self.auraIdentityByUnit[unit]
    instanceID = SafePositiveInteger(instanceID)
    if unitMap and instanceID then unitMap[instanceID] = identity end
end

function CooldownViewer:QueryAuraInstance(unit, auraInstanceID)
    unit = SafeString(unit)
    auraInstanceID = SafePositiveInteger(auraInstanceID)
    local auraAPI = _G.C_UnitAuras
    if (unit ~= "player" and unit ~= "target") or not auraInstanceID
        or type(auraAPI) ~= "table"
        or type(auraAPI.GetAuraDataByAuraInstanceID) ~= "function" then
        return nil
    end
    local ok, aura = pcall(
        auraAPI.GetAuraDataByAuraInstanceID,
        unit,
        auraInstanceID
    )
    if not ok or IsSecretValue(aura) then return nil end
    return aura ~= nil
end

function CooldownViewer:GetAuraLifecycleEvidence(identity, state)
    if not identity then return nil end
    local removedInstanceID = self.auraRemovedInstances[identity]
    local fullUnit = self.auraFullReconciles[identity]
    self.auraRemovedInstances[identity] = nil
    self.auraFullReconciles[identity] = nil

    if removedInstanceID
        and state.viewerAuraUnit ~= nil
        and state.viewerAuraInstanceID == removedInstanceID then
        return false, "removed-instance"
    end
    if fullUnit and state.viewerAuraUnit == fullUnit
        and state.viewerAuraInstanceID ~= nil then
        local exists = self:QueryAuraInstance(
            fullUnit,
            state.viewerAuraInstanceID
        )
        if exists ~= nil then
            return exists, exists and "full-update-present"
                or "full-update-removed"
        end
    end
    return nil
end

function CooldownViewer:QueueAuraIdentityRefresh(identity)
    if self.auraRefreshNotificationsEnabled ~= true or not identity then
        return false
    end
    self.auraRefreshPendingIdentities[identity] = true
    if self.auraRefreshTimer then return true end
    if _G.C_Timer and type(_G.C_Timer.NewTimer) == "function" then
        self.auraRefreshTimer = _G.C_Timer.NewTimer(
            0,
            FlushAuraFrameRefreshesCallback
        )
        return true
    end
    return self:FlushAuraFrameRefreshes()
end

local function QueueFullAuraUnitRefresh(self, unitMap, unit)
    AddAuraRefreshStat("fullUpdates")
    for _, identity in pairs(unitMap) do
        self.auraFullReconciles[identity] = unit
        self:QueueAuraIdentityRefresh(identity)
    end
end

function CooldownViewer:OnUnitAura(_, unit, updateInfo)
    local unitMap = self.auraIdentityByUnit[unit]
    if not unitMap then return end
    if IsSecretValue(updateInfo) then
        QueueFullAuraUnitRefresh(self, unitMap, unit)
        return
    end
    updateInfo = SafeTable(updateInfo)
    if not updateInfo then return end

    local fullOK, fullValue = pcall(ReadMember, updateInfo, "isFullUpdate")
    if not fullOK or IsSecretValue(fullValue) then
        QueueFullAuraUnitRefresh(self, unitMap, unit)
        return
    end
    if SafeBoolean(fullValue) == true then
        QueueFullAuraUnitRefresh(self, unitMap, unit)
        return
    end

    local removedOK, removedValue = pcall(
        ReadMember,
        updateInfo,
        "removedAuraInstanceIDs"
    )
    if not removedOK or IsSecretValue(removedValue) then
        QueueFullAuraUnitRefresh(self, unitMap, unit)
        return
    end
    local removed = SafeTable(removedValue)
    if not removed then
        return
    end
    for index = 1, #removed do
        local instanceID = SafePositiveInteger(removed[index])
        local identity = instanceID and unitMap[instanceID]
        if identity then
            AddAuraRefreshStat("removalSignals")
            self.auraRemovedInstances[identity] = instanceID
            self:QueueAuraIdentityRefresh(identity)
        end
    end
end

function CooldownViewer:GetAuraRefreshRevision(frame)
    local state = frame and self.auraRefreshFrames[frame]
    return state and state.revision or nil
end

function CooldownViewer:OnAuraFrameRefreshed(category, frame)
    if self.auraRefreshNotificationsEnabled ~= true or not frame then return end
    local cooldownID = GetFrameCooldownID(frame)
    local identity = GetAuraIdentity(category, cooldownID)
    local refresh = self.auraRefreshFrames[frame]
    if not refresh then
        refresh = { revision = 0 }
        self.auraRefreshFrames[frame] = refresh
    end
    local previousIdentity = refresh.identity
    local previousCooldownID = refresh.cooldownID
    refresh.revision = refresh.revision + 1
    refresh.identity = identity
    refresh.cooldownID = cooldownID
    local cache = self.runtimeFrames[category]
    if cache then
        if previousCooldownID and previousCooldownID ~= cooldownID
            and cache[previousCooldownID] == frame then
            cache[previousCooldownID] = nil
        end
        if cooldownID then cache[cooldownID] = frame end
    end
    if YUI.Event and YUI.Event.Emit then
        if identity then self.auraRefreshPendingIdentities[identity] = nil end
        if previousIdentity then
            self.auraRefreshPendingIdentities[previousIdentity] = nil
        end
        YUI.Event:Emit(
            self.AURA_REFRESH_EVENT,
            identity,
            previousIdentity ~= identity and previousIdentity or nil,
            frame,
            category,
            cooldownID
        )
    end
end

function CooldownViewer:FlushAuraFrameRefreshes()
    self.auraRefreshTimer = nil
    if self.auraRefreshNotificationsEnabled ~= true then
        for frame in pairs(self.auraRefreshPendingFrames) do
            self.auraRefreshPendingFrames[frame] = nil
        end
        for identity in pairs(self.auraRefreshPendingIdentities) do
            self.auraRefreshPendingIdentities[identity] = nil
        end
        return false
    end
    local refreshed = false
    for frame in pairs(self.auraRefreshPendingFrames) do
        self.auraRefreshPendingFrames[frame] = nil
        local category = self.auraRefreshObservedFrames[frame]
        if category then
            AddAuraRefreshStat("frameRefreshes")
            self:OnAuraFrameRefreshed(category, frame)
            refreshed = true
        end
    end
    if YUI.Event and YUI.Event.Emit then
        for identity in pairs(self.auraRefreshPendingIdentities) do
            self.auraRefreshPendingIdentities[identity] = nil
            YUI.Event:Emit(self.AURA_REFRESH_EVENT, identity)
            refreshed = true
        end
    end
    return refreshed
end

FlushAuraFrameRefreshesCallback = function()
    CooldownViewer:FlushAuraFrameRefreshes()
end

function CooldownViewer:QueueAuraFrameRefresh(frame)
    if self.auraRefreshNotificationsEnabled ~= true or not frame then
        return false
    end
    AddAuraRefreshStat("frameSignals")
    if self.auraRefreshPendingFrames[frame] then
        AddAuraRefreshStat("frameSignalsCoalesced")
    else
        self.auraRefreshPendingFrames[frame] = true
    end
    if self.auraRefreshTimer then return true end
    if _G.C_Timer and type(_G.C_Timer.NewTimer) == "function" then
        self.auraRefreshTimer = _G.C_Timer.NewTimer(
            0,
            FlushAuraFrameRefreshesCallback
        )
        return true
    end
    return self:FlushAuraFrameRefreshes()
end

local function OnObservedAuraFrameRefresh(frame)
    CooldownViewer:QueueAuraFrameRefresh(frame)
end

function CooldownViewer:OnAuraFrameActiveStateChanged(frame)
    if self.auraRefreshNotificationsEnabled ~= true or not frame then
        return false
    end
    local category = self.auraActiveStateObservedFrames[frame]
    if category ~= "trackedBuff" then return false end
    local viewer = self.auraObservedViewers[frame]
    if not viewer or viewer ~= _G[RUNTIME_VIEWERS[category]] then
        return false
    end
    local cooldownID = GetFrameCooldownID(frame)
    local identity = GetAuraIdentity(category, cooldownID)
    if not identity then return false end
    local selection = self.totemSelectionFrames[frame]
    local service = YUI.API and YUI.API.Totem
    if selection and service then
        local ok, active = SafeMethod(frame, "IsActive")
        if ok and SafeBoolean(active) == false then
            service.Reset(selection, "inactive")
        end
    end
    AddAuraRefreshStat("activeStateSignals")
    if YUI.Event and YUI.Event.Emit then
        YUI.Event:Emit(
            self.AURA_ACTIVE_STATE_EVENT,
            identity,
            frame,
            category,
            cooldownID,
            viewer
        )
    end
    self:QueueAuraFrameRefresh(frame)
    return true
end

local function OnObservedAuraFrameActiveStateChanged(frame)
    CooldownViewer:OnAuraFrameActiveStateChanged(frame)
end

-- A native TotemData table can itself be secret, so even GetTotemSlot may
-- throw. Observe the native selection transaction instead of reading that
-- table. Opaque slots only feed the supported API; public slots may be retried
-- at the settled boundary. RefreshTotemData atomically publishes selection.
local function GetTotemService()
    return YUI.API and YUI.API.Totem
end

function CooldownViewer:SupportsTotemDuration()
    local service = GetTotemService()
    return service and service.SupportsDuration() == true or false
end

local function GetTotemSelection(frame)
    if not SupportsClient() or not GetTotemService()
        or CooldownViewer.auraRefreshNotificationsEnabled ~= true then return nil end
    local selection = CooldownViewer.totemSelectionFrames[frame]
    return selection and selection.ready and selection or nil
end

local function OnNativeTotemCleared(frame)
    local selection = GetTotemSelection(frame)
    if not selection then return end
    GetTotemService().MarkCleared(selection)
    CooldownViewer:QueueAuraFrameRefresh(frame)
end

local function OnNativeTotemPreferred(frame)
    local selection = GetTotemSelection(frame)
    if not selection then return end
    -- If the native preferred branch fails, NeedsTotemUpdate replaces this
    -- candidate before SetTotemData. The hint alone never authorizes a clock.
    local ok, slot = pcall(ReadMember, frame, "preferredTotemUpdateSlot")
    GetTotemService().BeginSelection(selection, GetFrameCooldownID(frame), ok and slot or nil)
end

local function OnNativeTotemCandidate(frame, _, slot)
    local selection = GetTotemSelection(frame)
    if selection and selection.selectionID then
        GetTotemService().StageCandidate(selection, slot, "native-candidate")
    end
end

local function OnNativeTotemSelected(frame, data)
    local selection = GetTotemSelection(frame)
    if not selection then return end
    if selection.selectionID then
        -- Prefer the actual selected public table over a remembered hint. A
        -- secret table is never indexed; its observed selection stays opaque.
        local secretTable = IsSecretValue(data)
            or (_G.issecrettable and _G.issecrettable(data))
        if not secretTable and type(data) == "table" then
            local ok, slot = pcall(ReadMember, data, "slot")
            if ok and slot ~= nil then
                GetTotemService().StageCandidate(selection, slot, "selected-data")
            end
        end
        GetTotemService().CommitSelection(selection, GetFrameCooldownID(frame))
    end
end

local function OnNativeTotemSelectionFinished(frame)
    local selection = GetTotemSelection(frame)
    if not selection then return end
    GetTotemService().FinishSelection(selection)
end

local TOTEM_SELECTION_HOOKS = {
    { "ClearTotemData", OnNativeTotemCleared },
    { "GetPreferredTotemSlotInfo", OnNativeTotemPreferred },
    { "NeedsTotemUpdate", OnNativeTotemCandidate },
    { "SetTotemData", OnNativeTotemSelected },
    { "RefreshTotemData", OnNativeTotemSelectionFinished },
}

local function ObserveTotemSelection(self, frame)
    if not self:SupportsTotemDuration() or self.auraRefreshNotificationsEnabled ~= true
        or type(_G.hooksecurefunc) ~= "function" then return nil end
    local selection = self.totemSelectionFrames[frame]
    if selection and selection.installed then
        return selection.ready and selection or nil
    end
    if not selection then
        selection = {}
        self.totemSelectionFrames[frame] = selection
    end
    local ready = true
    for _, definition in ipairs(TOTEM_SELECTION_HOOKS) do
        local methodName = definition[1]
        if not selection[methodName] then
            local ok, method = pcall(ReadMember, frame, methodName)
            if ok and type(method) == "function" then
                selection[methodName] = pcall(
                    _G.hooksecurefunc, frame, methodName, definition[2]
                ) == true
            end
        end
        ready = selection[methodName] == true and ready
    end
    selection.ready = ready
    selection.installed = true
    return ready and selection or nil
end

function CooldownViewer:ObserveAuraFrame(category, frame, viewer)
    if self.auraRefreshNotificationsEnabled ~= true
        or (category ~= "trackedBuff" and category ~= "trackedBar")
        or not frame then
        return false
    end
    local hook = _G.hooksecurefunc
    if type(hook) ~= "function" then return false end
    if viewer then self.auraObservedViewers[frame] = viewer end

    local refreshObserved = self.auraRefreshObservedFrames[frame] == category
    if not refreshObserved then
        local methodOK, method = pcall(ReadMember, frame, "RefreshData")
        if methodOK and type(method) == "function" then
            local ok = pcall(
                hook,
                frame,
                "RefreshData",
                OnObservedAuraFrameRefresh
            )
            if ok then
                self.auraRefreshObservedFrames[frame] = category
                refreshObserved = true
            end
        end
    end

    local activeStateObserved = category ~= "trackedBuff"
        or self.auraActiveStateObservedFrames[frame] == category
    if category == "trackedBuff" and not activeStateObserved then
        local methodOK, method = pcall(
            ReadMember,
            frame,
            "OnActiveStateChanged"
        )
        if methodOK and type(method) == "function" then
            local ok = pcall(
                hook,
                frame,
                "OnActiveStateChanged",
                OnObservedAuraFrameActiveStateChanged
            )
            if ok then
                self.auraActiveStateObservedFrames[frame] = category
                activeStateObserved = true
            end
        end
    end
    return refreshObserved and activeStateObserved
end

local function OnTrackedBuffFrameAcquired(viewer, frame)
    CooldownViewer:ObserveAuraFrame("trackedBuff", frame, viewer)
end

local function OnTrackedBarFrameAcquired(viewer, frame)
    CooldownViewer:ObserveAuraFrame("trackedBar", frame, viewer)
end

local AURA_ACQUIRE_CALLBACKS = {
    trackedBuff = OnTrackedBuffFrameAcquired,
    trackedBar = OnTrackedBarFrameAcquired,
}

local function OnAuraViewerVisibilityUpdated(viewer)
    if not CooldownViewer.auraRefreshNotificationsEnabled then return end
    local ok, value = SafeMethod(viewer, "IsShown")
    local shown = ok and SafeBoolean(value) == true
    if CooldownViewer.auraViewerVisibility[viewer] == shown then return end
    CooldownViewer.auraViewerVisibility[viewer] = shown
    if YUI.Event and YUI.Event.Emit then
        YUI.Event:Emit(CooldownViewer.AURA_REFRESH_EVENT)
    end
end

function CooldownViewer:ObserveAuraViewer(category, viewer)
    if not viewer then return false end
    local observed = false
    local pool = viewer.itemFramePool
    if pool and type(pool.EnumerateActive) == "function" then
        local ok = pcall(function()
            for frame in pool:EnumerateActive() do
                observed = self:ObserveAuraFrame(category, frame, viewer)
                    or observed
                local cooldownID = GetFrameCooldownID(frame)
                if cooldownID then
                    self.runtimeFrames[category][cooldownID] = frame
                    if not self.auraRefreshFrames[frame] then
                        self.auraRefreshFrames[frame] = {
                            cooldownID = cooldownID,
                            identity = GetAuraIdentity(category, cooldownID),
                            revision = 0,
                        }
                    end
                end
            end
        end)
        if not ok then observed = false end
    end

    if self.auraViewerVisibility[viewer] == nil then
        local hook = _G.hooksecurefunc
        local methodOK, method = pcall(ReadMember, viewer, "UpdateShownState")
        if type(hook) == "function" and methodOK and type(method) == "function"
            and pcall(hook, viewer, "UpdateShownState", OnAuraViewerVisibilityUpdated) then
            local ok, value = SafeMethod(viewer, "IsShown")
            self.auraViewerVisibility[viewer] = ok and SafeBoolean(value) == true
        end
    end

    if self.auraRefreshViewerHooks[viewer] ~= category then
        local hook = _G.hooksecurefunc
        local callback = AURA_ACQUIRE_CALLBACKS[category]
        local methodOK, method = pcall(ReadMember, viewer, "OnAcquireItemFrame")
        if type(hook) == "function" and callback
            and methodOK and type(method) == "function" then
            local ok = pcall(
                hook,
                viewer,
                "OnAcquireItemFrame",
                callback
            )
            if ok then self.auraRefreshViewerHooks[viewer] = category end
        end
    end
    return observed or self.auraRefreshViewerHooks[viewer] == category
end

function CooldownViewer:CancelAuraRefreshLoadListener()
    if self.auraRefreshLoadListener and YUI.Event and YUI.Event.Off then
        YUI.Event:Off(self.auraRefreshLoadListener)
    end
    self.auraRefreshLoadListener = nil
end

function CooldownViewer:CancelAuraUnitListener()
    if self.auraUnitListener and YUI.Event and YUI.Event.Off then
        YUI.Event:Off(self.auraUnitListener)
    end
    self.auraUnitListener = nil
end

function CooldownViewer:InstallAuraRefreshHooks()
    if not SupportsClient() then return false, "unsupported-client" end
    local installedAll = true
    for index = 1, #AURA_REFRESH_VIEWERS do
        local definition = AURA_REFRESH_VIEWERS[index]
        local viewer = _G[definition.globalName]
        if not self:ObserveAuraViewer(definition.key, viewer) then
            installedAll = false
        end
    end
    if installedAll then
        self:CancelAuraRefreshLoadListener()
        return true
    end
    return false, "viewer-unavailable"
end

function CooldownViewer:OnAuraRefreshAddonLoaded(_, addonName)
    if addonName ~= "Blizzard_CooldownViewer" then return end
    self:InstallAuraRefreshHooks()
    if self.auraRefreshNotificationsEnabled == true
        and YUI.Event and YUI.Event.Emit then
        YUI.Event:Emit(self.AURA_REFRESH_EVENT)
    end
end

function CooldownViewer:SetAuraRefreshNotificationsEnabled(enabled)
    local wasEnabled = self.auraRefreshNotificationsEnabled
    self.auraRefreshNotificationsEnabled = enabled == true
    if not self.auraRefreshNotificationsEnabled then
        if self.auraRefreshTimer and self.auraRefreshTimer.Cancel then
            self.auraRefreshTimer:Cancel()
        end
        self.auraRefreshTimer = nil
        for frame in pairs(self.auraRefreshPendingFrames) do
            self.auraRefreshPendingFrames[frame] = nil
        end
        for identity in pairs(self.auraRefreshPendingIdentities) do
            self.auraRefreshPendingIdentities[identity] = nil
        end
        for identity in pairs(self.auraRemovedInstances) do
            self.auraRemovedInstances[identity] = nil
        end
        for identity in pairs(self.auraFullReconciles) do
            self.auraFullReconciles[identity] = nil
        end
        for _, selection in pairs(self.totemSelectionFrames) do
            local service = GetTotemService()
            if service then service.Reset(selection, "disabled") end
        end
        for _, unitMap in pairs(self.auraIdentityByUnit) do
            for instanceID in pairs(unitMap) do unitMap[instanceID] = nil end
        end
        self:CancelAuraUnitListener()
        self:CancelAuraRefreshLoadListener()
        return true
    end
    if not self.auraUnitListener and YUI.Event and YUI.Event.On then
        self.auraUnitListener = YUI.Event:On(
            "UNIT_AURA",
            "OnUnitAura",
            self,
            {
                units = { "player", "target" },
                moduleId = "YUI.API.CooldownViewer",
            }
        )
    end
    local installed, code = self:InstallAuraRefreshHooks()
    if not wasEnabled and YUI.Event and YUI.Event.Emit then
        YUI.Event:Emit(self.AURA_REFRESH_EVENT)
    end
    if installed then return true end
    if not self.auraRefreshLoadListener and YUI.Event and YUI.Event.On then
        self.auraRefreshLoadListener = YUI.Event:On(
            "ADDON_LOADED",
            "OnAuraRefreshAddonLoaded",
            self,
            { moduleId = "YUI.API.CooldownViewer" }
        )
    end
    return false, code
end

local function FindFrameInArray(frames, cooldownID)
    if type(frames) ~= "table" then return nil end
    for index = 1, #frames do
        local frame = frames[index]
        if GetFrameCooldownID(frame) == cooldownID then return frame end
    end
    return nil
end

local function FindRuntimeFrame(viewer, cooldownID)
    if not viewer then return nil end
    local pool = viewer.itemFramePool
    if pool and type(pool.EnumerateActive) == "function" then
        for frame in pool:EnumerateActive() do
            if GetFrameCooldownID(frame) == cooldownID then return frame end
        end
    end

    local ok, container = SafeMethod(viewer, "GetItemContainerFrame")
    if ok and container then
        local layoutOK, frames = SafeMethod(container, "GetLayoutChildren")
        if layoutOK then
            local frame = FindFrameInArray(frames, cooldownID)
            if frame then return frame end
        end
    end

    local layoutOK, frames = SafeMethod(viewer, "GetLayoutChildren")
    if layoutOK then return FindFrameInArray(frames, cooldownID) end
    return nil
end

local function GetCachedRuntimeFrame(self, category, cooldownID)
    local globalName = RUNTIME_VIEWERS[category]
    cooldownID = SafePositiveInteger(cooldownID)
    if not globalName or not cooldownID then return nil end

    local cache = self.runtimeFrames[category]
    local cached = cache and cache[cooldownID]
    if cached then
        local cachedID = GetFrameCooldownID(cached)
        if cachedID == cooldownID then
            self:ObserveAuraFrame(category, cached)
            return cached
        end
        local combatOK, inCombat = pcall(_G.InCombatLockdown or function()
            return false
        end)
        inCombat = combatOK and SafeBoolean(inCombat) or false
        if cachedID == nil and inCombat == true then
            self:ObserveAuraFrame(category, cached)
            return cached
        end
        cache[cooldownID] = nil
    end
    return nil
end

function CooldownViewer:GetRuntimeFrame(category, cooldownID)
    local globalName = RUNTIME_VIEWERS[category]
    cooldownID = SafePositiveInteger(cooldownID)
    if not globalName or not cooldownID then return nil end

    local cached = GetCachedRuntimeFrame(self, category, cooldownID)
    if cached then return cached end

    local frame = FindRuntimeFrame(_G[globalName], cooldownID)
    local cache = self.runtimeFrames[category]
    if frame and cache then cache[cooldownID] = frame end
    if frame then self:ObserveAuraFrame(category, frame) end
    return frame
end

local function TracksAuraSpell(info, spellID)
    if SafePositiveInteger(info.spellID) == spellID
        or SafePositiveInteger(info.overrideSpellID) == spellID
        or SafePositiveInteger(info.overrideTooltipSpellID) == spellID then return true end
    local linked = SafeTable(info.linkedSpellIDs)
    for index = 1, linked and #linked or 0 do
        if SafePositiveInteger(linked[index]) == spellID then return true end
    end
    return false
end

-- Only a live, identified Blizzard slot can confirm absence. The client
-- permits comparison with nil for an opaque instance identifier.
function CooldownViewer:ReadTrackedPlayerAuraPresence(category, cooldownID, exactSpellID)
    cooldownID = SafePositiveInteger(cooldownID)
    if self.auraRefreshNotificationsEnabled ~= true
        or not cooldownID
        or (category ~= "trackedBuff" and category ~= "trackedBar") then return nil end
    local viewer = _G[RUNTIME_VIEWERS[category]]
    local frame = self.runtimeFrames[category][cooldownID]
    if not viewer or not frame or self.auraObservedViewers[frame] ~= viewer
        or GetFrameCooldownID(frame) ~= cooldownID then return nil end
    local shownOK, shown = SafeMethod(viewer, "IsShown")
    if not shownOK or SafeBoolean(shown) ~= true then return nil end

    if exactSpellID then
        local infoOK, info = SafeMethod(frame, "GetCooldownInfo")
        if not infoOK or not SafeTable(info) then return nil end
        local matchesOK, matches = pcall(TracksAuraSpell, info, exactSpellID)
        if not matchesOK or not matches then return nil end
    end
    local instanceOK, instance = SafeMethod(frame, "GetAuraSpellInstanceID")
    if not instanceOK then return nil end
    if instance == nil then
        local totemOK, totem = SafeMethod(frame, "GetTotemData")
        if totemOK and totem ~= nil then return nil end
        return false
    end
    local unitOK, unit = SafeMethod(frame, "GetAuraDataUnit")
    if not unitOK or SafeString(unit) ~= "player" then return nil end
    if not exactSpellID then return true end
    local spellOK, auraSpellID = SafeMethod(frame, "GetAuraSpellID")
    if spellOK and SafePositiveInteger(auraSpellID) == exactSpellID then return true end
end

local function PreserveOrHideAuraState(
    adapter,
    state,
    identity,
    lifecycleExists,
    code
)
    if lifecycleExists == false and HasBoundAuraState(state) then
        adapter:UntrackAuraState(state, identity)
        AddAuraRefreshStat("authoritativeClears")
        local changed = state.cooldownActive ~= false
            or state.durationMode ~= "none"
            or state.available ~= false
            or state.secret ~= false
            or state.durationObject ~= nil
            or state.viewerAuraInstanceID ~= nil
        state.sourceKind = "aura"
        state.cooldownActive = false
        state.chargeActive = false
        state.durationMode = "none"
        state.durationObject = nil
        state.viewerAuraInstanceID = nil
        state.startTime = 0
        state.duration = 0
        state.modRate = 1
        state.displayCount = nil
        state.available = false
        state.isEnabled = true
        state.secret = false
        state.opaqueRevision = (tonumber(state.opaqueRevision) or 0) + 1
        return state, changed, code
    end
    if HasBoundAuraState(state) then
        AddAuraRefreshStat("transientPreserves")
        return state, false, code
    end
    return nil, false, code
end

-- Public activation only. No duration/stack reads and no retained pool membership:
-- a released or repurposed item must never masquerade as an aura loss.
function CooldownViewer:ReadAuraActivation(spellID, previousFrame, previousID)
    if not SupportsClient() then return nil end
    local inactiveFrame,inactiveID,unknown
    local count=0
    for index=1,2 do
        local viewer=_G[index==1 and 'BuffIconCooldownViewer' or 'BuffBarCooldownViewer']
        local pool=viewer and viewer.itemFramePool
        if pool and type(pool.EnumerateActive)=='function' then
            for frame in pool:EnumerateActive() do
                count=count+1
                if count>512 then return nil end
                local idOK,id=SafeMethod(frame,'GetCooldownID')
                id=idOK and SafePositiveInteger(id) or nil
                local ok,spell=SafeMethod(frame,'GetSpellID')
                local matches=ok and SafePositiveInteger(spell)==spellID
                if not matches then
                    local infoOK,info=SafeMethod(frame,'GetCooldownInfo')
                    if infoOK and type(info)=='table' and not IsSecretValue(info) and not (issecrettable and issecrettable(info)) then
                        matches=SafePositiveInteger(info.spellID)==spellID
                            or SafePositiveInteger(info.overrideSpellID)==spellID
                            or SafePositiveInteger(info.overrideTooltipSpellID)==spellID
                    end
                end
                if matches and id then
                    local activeOK,value=SafeMethod(frame,'IsActive')
                    local active
                    if activeOK then active=SafeBoolean(value) end
                    if active==true then return true,frame,id end
                    if active==nil then unknown=true
                    elseif not previousFrame or (frame==previousFrame and id==previousID) then
                        inactiveFrame,inactiveID=frame,id
                    end
                end
            end
        end
    end
    if inactiveFrame and not unknown then return false,inactiveFrame,inactiveID end
end

-- Keep the original Aura reader independent. Both the readable-slot path and
-- the native selection transaction produce an opaque clock without secret
-- table reads, secret slot retention, spell matching or guessed durations.
function CooldownViewer:ReadTotemDisplay(category, cooldownID, state)
    state = type(state) == "table" and state or {}
    cooldownID = SafePositiveInteger(cooldownID)
    local frame
    if self:SupportsTotemDuration() and GetAuraIdentity(category, cooldownID) then
        frame = self:GetRuntimeFrame(category, cooldownID)
        -- Aura readers may preserve an ambiguous pooled frame during combat.
        -- A new totem takeover requires its exact public CDM identity instead.
        if frame and GetFrameCooldownID(frame) ~= cooldownID then frame = nil end
    end
    local code = frame and "slot-unavailable" or "frame-unavailable"
    local active = false
    local durationObject
    local timerRevision
    if frame then
        ObserveTotemSelection(self, frame)
        local selection = self.totemSelectionFrames[frame]
        if not selection then
            selection = {}
            self.totemSelectionFrames[frame] = selection
        end
        local slotOK, slot = SafeMethod(frame, "GetTotemSlot")
        local activeOK, value = SafeMethod(frame, "IsActive")
        local publicActive
        if activeOK then publicActive = SafeBoolean(value) end
        if slotOK or selection.ready then
            durationObject, code = GetTotemService().Read(
                selection, cooldownID, publicActive, slotOK, slot,
                self:GetAuraRefreshRevision(frame)
            )
            active = durationObject ~= nil
            timerRevision = selection.revision
            if active then code = "totem" end
        else
            code = "slot-unreadable"
        end
    end
    local mode = active and "totem" or "none"
    local frameRevision = active and timerRevision or nil
    local revision = tonumber(state.opaqueRevision) or 0
    if state.durationMode ~= mode or state.cooldownActive ~= active
        or state.viewerTotemFrame ~= (active and frame or nil)
        or state.viewerAuraRefreshRevision ~= frameRevision then
        revision = revision + 1
    end
    local changed = state.sourceKind ~= "aura"
        or state.durationMode ~= mode
        or state.opaqueRevision ~= revision
        or state.cooldownActive ~= active
        or state.chargeActive ~= false
        or state.available ~= active
        or state.isEnabled ~= true
        or state.secret ~= (durationObject ~= nil)
        or state.viewerAuraInstanceID ~= nil
        or state.viewerAuraUnit ~= nil
        or state.startTime ~= 0 or state.duration ~= 0
        or state.modRate ~= 1 or state.displayCount ~= nil
    state.sourceKind = "aura"
    state.durationMode = mode
    state.durationObject = durationObject
    state.opaqueRevision = revision
    state.cooldownActive = active
    state.chargeActive = false
    state.available = active
    state.isEnabled = true
    state.secret = durationObject ~= nil
    state.viewerAuraInstanceID = nil
    state.viewerAuraUnit = nil
    state.viewerAuraRefreshRevision = frameRevision
    state.viewerTotemFrame = active and frame or nil
    state.startTime = 0
    state.duration = 0
    state.modRate = 1
    state.displayCount = nil
    return state, changed, code
end

function CooldownViewer:GetTotemTimerDiagnostics(category, cooldownID, result)
    cooldownID = SafePositiveInteger(cooldownID)
    local frame = cooldownID and self.runtimeFrames[category]
        and self.runtimeFrames[category][cooldownID]
    local selection = frame and self.totemSelectionFrames[frame]
    local service = GetTotemService()
    if not service or not selection then return nil end
    return service.ReadDiagnostics(selection, result)
end

function CooldownViewer:ReadAuraDisplay(category, cooldownID, state)
    state = type(state) == "table" and state or {}
    if not SupportsClient() then return nil, false, "unsupported-client" end

    local identity = GetAuraIdentity(category, cooldownID)
    local lifecycleExists, lifecycleCode =
        self:GetAuraLifecycleEvidence(identity, state)

    local frame = self:GetRuntimeFrame(category, cooldownID)
    if not frame then
        return PreserveOrHideAuraState(
            self,
            state,
            identity,
            lifecycleExists,
            lifecycleCode or "frame-unavailable"
        )
    end

    local unitOK, unitValue = SafeMethod(frame, "GetAuraDataUnit")
    local viewerAuraUnit = unitOK and SafeString(unitValue) or nil
    if viewerAuraUnit ~= "player" and viewerAuraUnit ~= "target" then
        return PreserveOrHideAuraState(
            self,
            state,
            identity,
            lifecycleExists,
            lifecycleCode or "unit-unavailable"
        )
    end

    local activeOK, activeValue = SafeMethod(frame, "IsActive")
    local active
    if activeOK then active = SafeBoolean(activeValue) end
    if active == nil then
        return PreserveOrHideAuraState(
            self,
            state,
            identity,
            lifecycleExists,
            lifecycleCode or "active-unavailable"
        )
    end

    local durationObject
    local auraInstanceID
    local safeAuraInstanceID
    local detailCode
    if active then
        local instanceOK, instanceValue =
            SafeMethod(frame, "GetAuraSpellInstanceID")
        if instanceOK and instanceValue ~= nil then
            auraInstanceID = instanceValue
            safeAuraInstanceID = SafePositiveInteger(instanceValue)
            local auraAPI = _G.C_UnitAuras
            if type(auraAPI) ~= "table"
                or type(auraAPI.GetAuraDuration) ~= "function" then
                detailCode = "duration-api-unavailable"
            else
                local durationOK, value = pcall(
                    auraAPI.GetAuraDuration,
                    viewerAuraUnit,
                    auraInstanceID
                )
                if durationOK and value ~= nil then
                    durationObject = value
                else
                    detailCode = "duration-unavailable"
                end
            end
        else
            detailCode = "instance-unavailable"
        end
    end

    if active and durationObject == nil then
        AddAuraRefreshStat("durationUnavailable")
        if lifecycleExists == false or HasBoundAuraState(state) then
            return PreserveOrHideAuraState(
                self,
                state,
                identity,
                lifecycleExists,
                lifecycleCode or detailCode or "duration-unavailable"
            )
        end
    end

    if not active and HasBoundAuraState(state) then
        return PreserveOrHideAuraState(
            self,
            state,
            identity,
            lifecycleExists,
            lifecycleCode or "inactive-unconfirmed"
        )
    end

    local previousViewerAuraUnit = state.viewerAuraUnit
    local previousActive = state.cooldownActive == true
    local instanceChanged = safeAuraInstanceID ~= nil
        and safeAuraInstanceID ~= state.viewerAuraInstanceID
    local unitChanged = previousViewerAuraUnit ~= viewerAuraUnit
    local frameRevision = self:GetAuraRefreshRevision(frame)
    local refreshChanged = frameRevision ~= nil
        and frameRevision ~= state.viewerAuraRefreshRevision
    local opaqueRevision = tonumber(state.opaqueRevision) or 0
    if previousActive ~= active or instanceChanged or unitChanged
        or refreshChanged then
        opaqueRevision = opaqueRevision + 1
    end
    local durationMode = durationObject ~= nil and "aura" or "none"
    local changed = state.sourceKind ~= "aura"
        or state.cooldownActive ~= active
        or state.chargeActive ~= false
        or state.durationMode ~= durationMode
        or state.opaqueRevision ~= opaqueRevision
        or state.viewerAuraInstanceID ~= safeAuraInstanceID
        or state.viewerAuraRefreshRevision ~= frameRevision
        or unitChanged
        or state.startTime ~= 0
        or state.duration ~= 0
        or state.modRate ~= 1
        or state.displayCount ~= nil
        or state.available ~= active
        or state.isEnabled ~= true
        or state.secret ~= (durationObject ~= nil)

    self:TrackAuraState(
        state,
        identity,
        viewerAuraUnit,
        safeAuraInstanceID
    )
    state.sourceKind = "aura"
    state.cooldownActive = active
    state.chargeActive = false
    state.durationMode = durationMode
    state.durationObject = durationObject
    state.opaqueRevision = opaqueRevision
    state.viewerAuraInstanceID = safeAuraInstanceID
    state.viewerAuraRefreshRevision = frameRevision
    state.viewerAuraUnit = viewerAuraUnit
    state.startTime = 0
    state.duration = 0
    state.modRate = 1
    state.displayCount = nil
    state.available = active
    state.isEnabled = true
    state.secret = durationObject ~= nil
    return state, changed, detailCode
end

function CooldownViewer:GetAuraRefreshStats(target)
    target = target or {}
    for field, value in pairs(self.auraRefreshStats) do
        target[field] = tonumber(value) or 0
    end
    local pending = 0
    for _ in pairs(self.auraRefreshPendingFrames) do pending = pending + 1 end
    target.pendingFrames = pending
    local pendingIdentities = 0
    for _ in pairs(self.auraRefreshPendingIdentities) do
        pendingIdentities = pendingIdentities + 1
    end
    target.pendingIdentities = pendingIdentities
    return target
end

function CooldownViewer:ResetAuraRefreshStats()
    for field in pairs(self.auraRefreshStats) do
        self.auraRefreshStats[field] = 0
    end
end

function CooldownViewer:IsAvailable()
    if not SupportsClient() then
        return false, "unsupported-client"
    end

    local api = _G.C_CooldownViewer
    if type(api) ~= "table"
        or type(api.GetCooldownViewerCategorySet) ~= "function"
        or type(api.GetCooldownViewerCooldownInfo) ~= "function"
        or type(api.GetLayoutData) ~= "function" then
        return false, "api-unavailable"
    end

    if type(api.IsCooldownViewerAvailable) ~= "function" then
        return true
    end

    local ok, available, failureReason =
        pcall(api.IsCooldownViewerAvailable)
    if ok then
        available = SafeBoolean(available)
    else
        available = nil
    end
    if available == true then return true end
    if not ok then return false, "availability-call-failed" end
    if available == nil then return false, "availability-secret" end
    return false, SafeString(failureReason) or "unavailable"
end

function CooldownViewer:GetCurrentSpecTag()
    local unitClass = _G.UnitClass
    local specializationAPI = _G.C_SpecializationInfo
    if type(unitClass) ~= "function"
        or type(specializationAPI) ~= "table"
        or type(specializationAPI.GetSpecialization) ~= "function" then
        return nil
    end

    local classOK, _, _, classID = pcall(unitClass, "player")
    local specOK, specIndex =
        pcall(specializationAPI.GetSpecialization)
    classID = classOK and SafePositiveInteger(classID) or nil
    specIndex = specOK and SafePositiveInteger(specIndex) or nil
    if not classID or not specIndex then return nil end
    return classID * 10 + specIndex
end

function CooldownViewer:GetLayoutSignature()
    local available, reason = self:IsAvailable()
    if not available then return nil, reason end

    local api = _G.C_CooldownViewer
    local ok, serializedLayout = pcall(api.GetLayoutData)
    serializedLayout = ok and SafeString(serializedLayout) or nil
    if not serializedLayout then return nil, "layout-read-failed" end
    return serializedLayout
end

-- Standard owner callbacks only: never join the native settings registrant/save chain.
function CooldownViewer:WatchLayoutChanges(owner, callback)
    if not SupportsClient() then return nil, "unsupported-client" end
    local registry = _G.EventRegistry
    if not owner or type(callback) ~= "function" or type(registry) ~= "table"
        or type(registry.RegisterCallback) ~= "function"
        or type(registry.UnregisterCallback) ~= "function" then
        return nil, "callback-unavailable"
    end
    local handle = { registry = registry, owner = owner }
    for _, event in ipairs({ "CooldownViewerSettings.OnDataChanged", "CooldownViewerSettings.OnHide" }) do
        local ok = pcall(registry.RegisterCallback, registry, event, callback, owner)
        if not ok then
            self:StopWatchingLayoutChanges(handle)
            return nil, "callback-registration-failed"
        end
    end
    return handle
end

function CooldownViewer:StopWatchingLayoutChanges(handle)
    if not handle or not handle.registry then return end
    local registry, owner = handle.registry, handle.owner
    for _, event in ipairs({ "CooldownViewerSettings.OnDataChanged", "CooldownViewerSettings.OnHide" }) do
        pcall(registry.UnregisterCallback, registry, event, owner)
    end
    handle.registry, handle.owner = nil, nil
end

-- Opens the native editor without changing its layout or selected category.
function CooldownViewer:OpenSettings()
    if not SupportsClient() then return nil, "unsupported-entry-client" end
    local combat=YUI.API and YUI.API.Combat
    if combat and combat.InCombatLockdown and combat.InCombatLockdown() then return nil,"combat" end
    local settings=_G.CooldownViewerSettings
    if not settings then
        local system=YUI.API and YUI.API.System
        if not system or not system.LoadAddOn then return nil,"unavailable" end
        local ok=pcall(system.LoadAddOn,"Blizzard_CooldownViewer")
        if not ok then return nil,"unavailable" end
        settings=_G.CooldownViewerSettings
    end
    local security=GetSecurity()
    if not settings or type(settings.ShowUIPanel)~="function" or not security or not security.SecureCallMethod then return nil,"unavailable" end
    local ok=pcall(security.SecureCallMethod,settings,"ShowUIPanel")
    if not ok then return nil,"unavailable" end
    return true
end

local function LoadCooldownViewerSettings()
    local settings = _G.CooldownViewerSettings
    if type(settings) ~= "table" then
        local system = YUI.API and YUI.API.System
        if not (system and type(system.LoadAddOn) == "function") then
            return nil, "settings-loader-unavailable"
        end
        local ok, loaded, reason = pcall(
            system.LoadAddOn,
            "Blizzard_CooldownViewer"
        )
        if not ok or loaded == false then
            return nil, SafeString(reason) or "settings-load-failed"
        end
        settings = _G.CooldownViewerSettings
    end
    if type(settings) ~= "table"
        or type(settings.GetDataProvider) ~= "function"
        or type(settings.SaveCurrentLayout) ~= "function" then
        return nil, "settings-writer-unavailable"
    end
    local security = GetSecurity()
    if not (security
        and type(security.SecureCallMethod) == "function") then
        return nil, "secure-call-unavailable"
    end
    local ok, provider = pcall(
        security.SecureCallMethod,
        settings,
        "GetDataProvider"
    )
    if not ok or type(provider) ~= "table"
        or type(provider.GetCooldownInfoForID) ~= "function"
        or type(provider.SetCooldownToCategory) ~= "function" then
        return nil, "settings-provider-unavailable"
    end
    local managerOK, layoutManager = pcall(
        security.SecureCallMethod,
        settings,
        "GetLayoutManager"
    )
    if not managerOK or type(layoutManager) ~= "table"
        or type(layoutManager.LockNotifications) ~= "function" then
        return nil, "settings-layout-manager-unavailable"
    end
    return settings, provider, layoutManager, security
end

local function SecureCategoryMethod(security, object, method, ...)
    if not (security and type(security.SecureCallMethod) == "function") then
        return false, "secure-call-unavailable"
    end
    return pcall(security.SecureCallMethod, object, method, ...)
end

local function GetCategoryWriteContract()
    local categoryEnum = _G.Enum and _G.Enum.CooldownViewerCategory
    local statusEnum = _G.Enum and _G.Enum.CooldownLayoutStatus
    local successStatus = statusEnum and SafeInteger(statusEnum.Success)
    local categoryIDs = categoryEnum and {
        trackedBuff = SafeInteger(categoryEnum.TrackedBuff),
        trackedBar = SafeInteger(categoryEnum.TrackedBar),
    } or nil
    if not categoryIDs or categoryIDs.trackedBuff == nil
        or categoryIDs.trackedBar == nil or successStatus == nil then
        return nil, "category-write-enum-unavailable"
    end
    return {
        categoryIDs = categoryIDs,
        successStatus = successStatus,
    }
end

local function IsInCombatLockdown()
    local combat = YUI.API and YUI.API.Combat
    local callback = combat and combat.InCombatLockdown
        or _G.InCombatLockdown
    if type(callback) ~= "function" then return false end
    local ok, value = pcall(callback)
    return ok and value == true
end

local function ReadProviderCategory(security, provider, cooldownID)
    local ok, info = SecureCategoryMethod(
        security,
        provider,
        "GetCooldownInfoForID",
        cooldownID
    )
    local categoryID = ok and type(info) == "table"
        and SafeInteger(info.category) or nil
    return categoryID
end

function CooldownViewer:PlanCategoryAssignments(assignments)
    if not SupportsClient() then return nil, "unsupported-client" end
    if type(assignments) ~= "table" then
        return nil, "invalid-category-assignments"
    end
    local contract, code = GetCategoryWriteContract()
    if not contract then return nil, code end
    local categoryIDs = contract.categoryIDs

    local requested = {}
    local ordered = {}
    for index = 1, #assignments do
        local assignment = assignments[index]
        local cooldownID = type(assignment) == "table"
            and SafePositiveInteger(assignment.cooldownID) or nil
        local targetKey = type(assignment) == "table"
            and SafeString(assignment.targetCategory) or nil
        local targetID = targetKey and categoryIDs[targetKey] or nil
        local originalKey = type(assignment) == "table"
            and SafeString(
                assignment.currentCategory or assignment.originalCategory
            ) or nil
        local originalID = originalKey and categoryIDs[originalKey] or nil
        if not cooldownID or targetID == nil or originalID == nil then
            return nil, "invalid-category-assignment"
        end
        local previous = requested[cooldownID]
        if previous and (previous.targetID ~= targetID
            or previous.originalID ~= originalID) then
            return nil, "conflicting-category-assignment"
        end
        if not previous then
            requested[cooldownID] = {
                cooldownID = cooldownID,
                targetKey = targetKey,
                targetID = targetID,
                originalKey = originalKey,
                originalID = originalID,
            }
            ordered[#ordered + 1] = requested[cooldownID]
        end
    end
    table.sort(ordered, function(left, right)
        return left.cooldownID < right.cooldownID
    end)

    local report = {
        requestedCount = #ordered,
        changedCount = 0,
        unchangedCount = 0,
        writeBackCalls = 0,
        rollbackCalls = 0,
        notificationLockCalls = 0,
        notificationUnlockCalls = 0,
        originalCategories = {},
        requiresReload = false,
        activationMode = "none",
    }
    if #ordered == 0 then
        return {
            kind = "cooldown-category-reload",
            requests = {},
        }, report
    end

    local changed = {}
    for index = 1, #ordered do
        local request = ordered[index]
        if request.originalKey == request.targetKey then
            report.unchangedCount = report.unchangedCount + 1
        else
            changed[#changed + 1] = request
        end
    end
    report.changedCount = #changed
    report.requiresReload = #changed > 0
    report.activationMode = #changed > 0 and "reload-locked" or "none"
    if #changed == 0 then
        return {
            kind = "cooldown-category-reload",
            requests = {},
        }, report
    end
    for index = 1, #changed do
        local request = changed[index]
        report.originalCategories[request.cooldownID] = {
            key = request.originalKey,
            id = request.originalID,
        }
    end

    return {
        kind = "cooldown-category-reload",
        requests = changed,
    }, report
end

local function RestoreCategoryRequests(
    settings,
    provider,
    security,
    successStatus,
    requests,
    report
)
    report.rollbackCalls = report.rollbackCalls + 1
    local restored = true
    for index = 1, #requests do
        local request = requests[index]
        local ok, status = SecureCategoryMethod(
            security,
            provider,
            "SetCooldownToCategory",
            request.cooldownID,
            request.originalID
        )
        restored = ok and SafeInteger(status) == successStatus and restored
    end
    for index = 1, #requests do
        local request = requests[index]
        restored = ReadProviderCategory(
            security,
            provider,
            request.cooldownID
        ) == request.originalID and restored
    end
    local saveOK = SecureCategoryMethod(
        security,
        settings,
        "SaveCurrentLayout"
    )
    report.writeBackCalls = report.writeBackCalls + 1
    return restored and saveOK == true
end

function CooldownViewer:ApplyCategoryAssignmentPlanForReload(plan)
    if not SupportsClient() then return nil, "unsupported-client" end
    if type(plan) ~= "table"
        or plan.kind ~= "cooldown-category-reload"
        or type(plan.requests) ~= "table" then
        return nil, "invalid-category-assignment-plan"
    end
    if IsInCombatLockdown() then return nil, "combat-lockdown" end
    local contract, code = GetCategoryWriteContract()
    if not contract then return nil, code end
    local settings, provider, layoutManager, security =
        LoadCooldownViewerSettings()
    if not settings then return nil, provider end

    local report = {
        requestedCount = #plan.requests,
        changedCount = 0,
        writeBackCalls = 0,
        rollbackCalls = 0,
        notificationLockCalls = 0,
        notificationUnlockCalls = 0,
        requiresReload = false,
        activationMode = #plan.requests > 0 and "reload-locked" or "none",
        lockHeld = false,
    }
    if #plan.requests == 0 then return report end

    for index = 1, #plan.requests do
        local request = plan.requests[index]
        if type(request) ~= "table"
            or not SafePositiveInteger(request.cooldownID)
            or SafeInteger(request.targetID) == nil
            or SafeInteger(request.originalID) == nil then
            return nil, "invalid-category-assignment-plan"
        end
        local currentID = ReadProviderCategory(
            security,
            provider,
            request.cooldownID
        )
        if currentID ~= request.originalID then
            return nil, "stale-category-assignment-plan"
        end
    end

    local lockOK = SecureCategoryMethod(
        security,
        layoutManager,
        "LockNotifications"
    )
    if not lockOK then return nil, "category-notification-lock-failed" end
    report.notificationLockCalls = 1
    report.requiresReload = true
    report.lockHeld = true

    local failureCode
    for index = 1, #plan.requests do
        local request = plan.requests[index]
        local ok, status = SecureCategoryMethod(
            security,
            provider,
            "SetCooldownToCategory",
            request.cooldownID,
            request.targetID
        )
        if not ok or SafeInteger(status) ~= contract.successStatus then
            failureCode = "category-write-failed"
            break
        end
    end
    if not failureCode then
        for index = 1, #plan.requests do
            local request = plan.requests[index]
            if ReadProviderCategory(
                security,
                provider,
                request.cooldownID
            ) ~= request.targetID then
                failureCode = "category-verification-failed"
                break
            end
        end
    end
    if not failureCode then
        local saveOK = SecureCategoryMethod(
            security,
            settings,
            "SaveCurrentLayout"
        )
        report.writeBackCalls = 1
        if not saveOK then failureCode = "category-save-failed" end
    end
    if failureCode then
        local restored = RestoreCategoryRequests(
            settings,
            provider,
            security,
            contract.successStatus,
            plan.requests,
            report
        )
        return nil,
            restored and failureCode or "category-rollback-failed",
            report
    end

    report.changedCount = #plan.requests
    return report
end

function CooldownViewer:RestoreCategoryAssignmentPlanForReload(plan)
    if not SupportsClient() then return nil, "unsupported-client" end
    if type(plan) ~= "table"
        or plan.kind ~= "cooldown-category-reload"
        or type(plan.requests) ~= "table" then
        return nil, "invalid-category-assignment-plan"
    end
    if #plan.requests == 0 then
        return {
            restoredCount = 0,
            writeBackCalls = 0,
            rollbackCalls = 0,
            notificationLockCalls = 0,
            notificationUnlockCalls = 0,
            requiresReload = false,
            lockHeld = false,
        }
    end
    local contract, code = GetCategoryWriteContract()
    if not contract then return nil, code end
    local settings, provider, _, security = LoadCooldownViewerSettings()
    if not settings then return nil, provider end
    local report = {
        restoredCount = 0,
        writeBackCalls = 0,
        rollbackCalls = 0,
        notificationLockCalls = 0,
        notificationUnlockCalls = 0,
        requiresReload = true,
        lockHeld = true,
    }
    for index = 1, #plan.requests do
        local request = plan.requests[index]
        if type(request) ~= "table"
            or not SafePositiveInteger(request.cooldownID)
            or SafeInteger(request.originalID) == nil then
            return nil, "invalid-category-assignment-plan", report
        end
    end
    local restored = RestoreCategoryRequests(
        settings,
        provider,
        security,
        contract.successStatus,
        plan.requests,
        report
    )
    if not restored then return nil, "category-rollback-failed", report end
    report.restoredCount = #plan.requests
    return report
end

function CooldownViewer:DecodeLayoutData(serializedData, specTag)
    serializedData = SafeString(serializedData)
    if not serializedData or serializedData == "" then
        return {
            hasCustomLayout = false,
            specTag = SafePositiveInteger(specTag),
            orderedCooldownIDs = {},
            categoryByCooldownID = {},
        }
    end

    local delimiterIndex = string.find(serializedData, "|", 1, true)
    if not delimiterIndex then return nil, "layout-version-missing" end

    local encodingVersion = SafePositiveInteger(
        string.sub(serializedData, 1, delimiterIndex - 1)
    )
    if encodingVersion ~= 1 then
        return nil, "layout-encoding-unsupported"
    end

    local encoding = _G.C_EncodingUtil
    local compression = _G.Enum and _G.Enum.CompressionMethod
    local deflate = compression
        and SafeInteger(compression.Deflate)
    if type(encoding) ~= "table"
        or type(encoding.DecodeBase64) ~= "function"
        or type(encoding.DecompressString) ~= "function"
        or type(encoding.DeserializeCBOR) ~= "function"
        or deflate == nil then
        return nil, "layout-decoder-unavailable"
    end

    local payload = string.sub(serializedData, delimiterIndex + 1)
    local ok, decoded = pcall(encoding.DecodeBase64, payload)
    decoded = ok and SafeString(decoded) or nil
    if not decoded then return nil, "layout-base64-invalid" end

    ok, decoded = pcall(
        encoding.DecompressString,
        decoded,
        deflate
    )
    decoded = ok and SafeString(decoded) or nil
    if not decoded then return nil, "layout-compression-invalid" end

    local data
    ok, data = pcall(encoding.DeserializeCBOR, decoded)
    data = ok and SafeTable(data) or nil
    if not data then return nil, "layout-payload-invalid" end

    local dataVersion = SafePositiveInteger(data[1])
    if not dataVersion
        or dataVersion > MAX_SUPPORTED_LAYOUT_DATA_VERSION then
        return nil, "layout-data-unsupported"
    end

    specTag = SafePositiveInteger(specTag)
    local result = {
        encodingVersion = encodingVersion,
        dataVersion = dataVersion,
        hasCustomLayout = false,
        specTag = specTag,
        orderedCooldownIDs = {},
        categoryByCooldownID = {},
    }
    if not specTag or dataVersion == 1 then return result end

    local activeLayouts = SafeTable(data[2])
    local layouts = SafeTable(data[3])
    if not activeLayouts or not layouts then return result end

    local layoutKey = GetLayoutKey(activeLayouts[specTag])
    if layoutKey == nil then return result end
    local specLayouts = SafeTable(layouts[specTag])
    local layout = specLayouts and SafeTable(specLayouts[layoutKey])
    if not layout then
        result.activeLayoutId = layoutKey
        result.activeLayoutStored = false
        return result
    end

    result.hasCustomLayout = true
    result.activeLayoutId = layoutKey
    result.activeLayoutStored = true
    result.orderedCooldownIDs = CopyNumberArray(layout[1], true)

    local categoryOverrides = SafeTable(layout[2])
    if categoryOverrides then
        for rawCategoryId, rawCooldownIDs in pairs(categoryOverrides) do
            local categoryId = SafeInteger(rawCategoryId)
            if categoryId ~= nil then
                local cooldownIDs =
                    CopyNumberArray(rawCooldownIDs, true)
                for index = 1, #cooldownIDs do
                    result.categoryByCooldownID[cooldownIDs[index]] =
                        categoryId
                end
            end
        end
    end
    return result
end

local function ReadCooldownInfo(api, cooldownID, defaultCategoryId, sourceCategories, sourceCategoryById)
    local ok, info = pcall(
        api.GetCooldownViewerCooldownInfo,
        cooldownID
    )
    info = ok and SafeTable(info) or nil
    if not info then return nil end
    local sourceCategoryId = SafeInteger(info.category) or defaultCategoryId
    if sourceCategories
        and sourceCategories[sourceCategoryById[sourceCategoryId]] ~= true then
        return false
    end
    local spellCategoryID = SafePositiveInteger(info.spellCategoryID)
    local presentation = SPELL_CATEGORY_PRESENTATION[spellCategoryID]

    return {
        cooldownID = SafePositiveInteger(info.cooldownID)
            or cooldownID,
        spellID = SafePositiveInteger(info.spellID),
        spellCategoryID = spellCategoryID,
        overrideSpellID =
            SafePositiveInteger(info.overrideSpellID),
        overrideTooltipSpellID =
            SafePositiveInteger(info.overrideTooltipSpellID),
        equipSlot = SafePositiveInteger(info.equipSlot),
        buffSlot = SafePositiveInteger(info.buffSlot),
        linkedSpellIDs = CopyLinkedSpellIDs(info.linkedSpellIDs),
        selfAura = SafeBoolean(info.selfAura),
        hasAura = SafeBoolean(info.hasAura),
        charges = SafeBoolean(info.charges),
        isKnown = SafeBoolean(info.isKnown),
        isInvisible = SafeBoolean(info.isInvisible),
        flags = SafeInteger(info.flags),
        sourceCategoryId = sourceCategoryId,
        presentationKind = presentation and presentation.kind or nil,
        presentationIcon = presentation and presentation.icon or nil,
    }
end

-- Optional sourceCategories is a public category-key set. It filters by the
-- authoritative source, before copying unrelated metadata, and retains order
-- within that scope. detail.filteredOut counts successful excluded entries;
-- failed reads still count as skipped. rawCatalog always ignores the filter.
function CooldownViewer:ReadEntries(options)
    options = type(options) == "table" and options or {}
    local available, reason = self:IsAvailable()
    if not available then return nil, reason end

    local rawCatalog = options.rawCatalog == true
    local sourceCategories = not rawCatalog
        and type(options.sourceCategories) == "table" and options.sourceCategories
    local categories, sourceCategoryById, displayCategoryById =
        ResolveCategories(rawCatalog)
    if not categories then return nil, "category-enum-unavailable" end

    local api = _G.C_CooldownViewer
    local allowUnlearned = rawCatalog or options.allowUnlearned ~= false
    local includeHidden = rawCatalog or options.includeHidden == true
    local infoById = {}
    local defaultOrder = {}
    local skipped = 0
    local skippedSources = 0
    local filteredOut = 0

    local hideFlag = _G.Enum
        and _G.Enum.CooldownSetSpellFlags
        and _G.Enum.CooldownSetSpellFlags.HideByDefault
    local hideAuraFlag = _G.Enum
        and _G.Enum.CooldownSetSpellFlags
        and _G.Enum.CooldownSetSpellFlags.HideAura

    for categoryIndex = 1, #categories do
        local category = categories[categoryIndex]
        local ok, cooldownIDs = pcall(
            api.GetCooldownViewerCategorySet,
            category.id,
            allowUnlearned
        )
        cooldownIDs = ok and SafeTable(cooldownIDs) or nil
        if not cooldownIDs then
            if category.required then
                return nil, "category-read-failed:" .. category.key
            end
            skippedSources = skippedSources + 1
        else
            for index = 1, #cooldownIDs do
                local cooldownID =
                    SafePositiveInteger(cooldownIDs[index])
                if cooldownID and infoById[cooldownID] == nil then
                    local info = ReadCooldownInfo(
                        api,
                        cooldownID,
                        category.id,
                        sourceCategories,
                        sourceCategoryById
                    )
                    if info then
                        info.hiddenByDefault =
                            IsFlagSet(info.flags, hideFlag)
                        info.canUseAuraForCooldown = true
                        if hideAuraFlag ~= nil and info.flags ~= nil then
                            info.canUseAuraForCooldown =
                                not IsFlagSet(info.flags, hideAuraFlag)
                        end
                        infoById[cooldownID] = info
                        defaultOrder[#defaultOrder + 1] = cooldownID
                    elseif info == false then
                        -- Preserve first-category ownership even when this
                        -- successfully read entry is outside the requested scope.
                        infoById[cooldownID] = false
                        filteredOut = filteredOut + 1
                    else
                        skipped = skipped + 1
                    end
                elseif not cooldownID then
                    skipped = skipped + 1
                end
            end
        end
    end

    local specTag = self:GetCurrentSpecTag()
    local ok, serializedLayout = pcall(api.GetLayoutData)
    serializedLayout = ok and SafeString(serializedLayout) or nil
    if (not ok or serializedLayout == nil) and not rawCatalog then
        return nil, "layout-read-failed"
    end

    local layout, layoutCode =
        self:DecodeLayoutData(serializedLayout, specTag)
    if not layout and not rawCatalog then
        return nil, "layout-decode-failed:" .. tostring(layoutCode)
    end
    local layoutUnavailable = not layout
    layout = layout or { orderedCooldownIDs = {}, categoryByCooldownID = {} }

    local effectiveOrder = {}
    local ordered = {}
    if layout.hasCustomLayout then
        for index = 1, #layout.orderedCooldownIDs do
            local cooldownID = layout.orderedCooldownIDs[index]
            if infoById[cooldownID] and not ordered[cooldownID] then
                ordered[cooldownID] = true
                effectiveOrder[#effectiveOrder + 1] = cooldownID
            end
        end
    end
    for index = 1, #defaultOrder do
        local cooldownID = defaultOrder[index]
        if not ordered[cooldownID] then
            ordered[cooldownID] = true
            effectiveOrder[#effectiveOrder + 1] = cooldownID
        end
    end

    local entries = {}
    local categoryCounts = {}
    local sourceCategoryCounts = {}
    local categoryOrder = {}
    local hidden = 0
    local metadataOnly = 0
    for index = 1, #effectiveOrder do
        local cooldownID = effectiveOrder[index]
        local info = infoById[cooldownID]
        local overrideCategory =
            layout.categoryByCooldownID[cooldownID]
        local sourceCategoryId = info.sourceCategoryId
        local sourceCategory = sourceCategoryById[sourceCategoryId]
        local effectiveCategoryId = overrideCategory
            or sourceCategoryId
        local displayCategory = displayCategoryById[effectiveCategoryId]
        local sourceIsDisplay =
            displayCategoryById[sourceCategoryId] ~= nil
        local isMetadataOnly = displayCategory == nil
            and sourceCategory ~= nil
            and not sourceIsDisplay
        local isHidden = sourceCategory == nil
            or (displayCategory == nil and not isMetadataOnly)
            or (displayCategory ~= nil
                and not includeHidden
                and overrideCategory == nil
                and info.hiddenByDefault)
            or (not allowUnlearned and info.isKnown == false)

        if isHidden then
            hidden = hidden + 1
        end
        if rawCatalog or not isHidden then
            local sourceKey = sourceCategory or "unknown"
            sourceCategoryCounts[sourceKey] =
                (sourceCategoryCounts[sourceKey] or 0) + 1
            local displayOrder
            if displayCategory then
                categoryOrder[displayCategory] =
                    (categoryOrder[displayCategory] or 0) + 1
                displayOrder = categoryOrder[displayCategory]
                categoryCounts[displayCategory] =
                    (categoryCounts[displayCategory] or 0) + 1
            else
                metadataOnly = metadataOnly + 1
            end
            entries[#entries + 1] = {
                category = displayCategory,
                categoryID = displayCategory and effectiveCategoryId or nil,
                sourceCategory = sourceCategory,
                sourceCategoryID = sourceCategoryId,
                displayCategory = displayCategory,
                displayCategoryID = displayCategory
                    and effectiveCategoryId or nil,
                metadataOnly = isMetadataOnly,
                cooldownID = cooldownID,
                catalogMode = rawCatalog and "raw" or nil,
                displayExclusion = rawCatalog and (layoutUnavailable and "layout-unavailable"
                    or sourceCategory == nil and "unknown-source-category"
                    or (sourceCategory == "hiddenSpell" or sourceCategory == "hiddenAura") and "hidden-source-category"
                    or isHidden and "no-display-category" or "") or nil,
                layoutCategoryID = rawCatalog and overrideCategory or nil,
                spellID = info.spellID,
                spellCategoryID = info.spellCategoryID,
                presentationKind = info.presentationKind,
                presentationIcon = info.presentationIcon,
                overrideSpellID = info.overrideSpellID,
                overrideTooltipSpellID =
                    info.overrideTooltipSpellID,
                equipSlot = info.equipSlot,
                buffSlot = info.buffSlot,
                linkedSpellIDs = info.linkedSpellIDs,
                selfAura = info.selfAura,
                hasAura = info.hasAura,
                canUseAuraForCooldown = info.canUseAuraForCooldown,
                charges = info.charges,
                isKnown = info.isKnown,
                isInvisible = info.isInvisible,
                flags = info.flags,
                hiddenByDefault = info.hiddenByDefault == true,
                placedByLayout = overrideCategory ~= nil,
                nativeVisible = displayCategory ~= nil
                    and (overrideCategory ~= nil
                        or info.hiddenByDefault ~= true),
                order = displayOrder,
                globalOrder = index,
            }
        end
    end

    return entries, {
        rawCatalog = rawCatalog,
        layoutUnavailable = rawCatalog and layoutUnavailable or nil,
        allowUnlearned = allowUnlearned,
        specTag = specTag,
        hasCustomLayout = layout.hasCustomLayout == true,
        layoutDataVersion = layout.dataVersion,
        total = #defaultOrder,
        visible = #entries - metadataOnly - (rawCatalog and hidden or 0),
        returned = #entries,
        metadataOnly = metadataOnly,
        hidden = hidden,
        skipped = skipped,
        skippedSources = skippedSources,
        filteredOut = sourceCategories and filteredOut or nil,
        categoryCounts = categoryCounts,
        sourceCategoryCounts = sourceCategoryCounts,
        writeBackCalls = 0,
    }
end

local function IndexAuraSpell(target, spellID, source)
    spellID = SafePositiveInteger(spellID)
    if spellID and target[spellID] == nil then target[spellID] = source end
end

local function IndexPlayerAuraPresence(target, spellID, source)
    spellID = SafePositiveInteger(spellID)
    if not spellID then return end
    local previous = target[spellID]
    if previous == nil then
        target[spellID] = source
    elseif previous and previous.cooldownID ~= source.cooldownID then
        target[spellID] = false
    end
end

function CooldownViewer:InvalidateAuraStackSources()
    for spellID in pairs(self.auraStackSources) do
        self.auraStackSources[spellID] = nil
    end
    for spellID in pairs(self.exactPlayerAuraSources) do
        self.exactPlayerAuraSources[spellID] = nil
    end
    self.auraStackSourceSpecTag = nil
    self.auraStackSourcesReady = false
end

function CooldownViewer:PrimeAuraStackSources(entries, specTag)
    if type(entries) ~= "table" then return false, "invalid-entries" end
    self:InvalidateAuraStackSources()
    for index = 1, #entries do
        local entry = entries[index]
        if entry.canUseAuraForCooldown == true
            and entry.displayCategory ~= nil then
            local source = {
                category = entry.category,
                cooldownID = entry.cooldownID,
            }
            IndexAuraSpell(self.auraStackSources, entry.spellID, source)
            IndexAuraSpell(
                self.auraStackSources,
                entry.overrideSpellID,
                source
            )
            IndexAuraSpell(
                self.auraStackSources,
                entry.overrideTooltipSpellID,
                source
            )
            local linked = entry.linkedSpellIDs
            for linkedIndex = 1, type(linked) == "table" and #linked or 0 do
                IndexAuraSpell(
                    self.auraStackSources,
                    linked[linkedIndex],
                    source
                )
            end
            if entry.selfAura == true and entry.hasAura == true
                and entry.isKnown ~= false and entry.nativeVisible ~= false
                and entry.equipSlot == nil
                and (entry.category == "trackedBuff" or entry.category == "trackedBar") then
                local target = self.exactPlayerAuraSources
                IndexPlayerAuraPresence(target, entry.spellID, source)
                IndexPlayerAuraPresence(target, entry.overrideSpellID, source)
                IndexPlayerAuraPresence(target, entry.overrideTooltipSpellID, source)
                for linkedIndex = 1, type(linked) == "table" and #linked or 0 do
                    IndexPlayerAuraPresence(target, linked[linkedIndex], source)
                end
            end
        end
    end
    self.auraStackSourceSpecTag = specTag or self:GetCurrentSpecTag()
    self.auraStackSourcesReady = true
    return true
end

function CooldownViewer:ResolveAuraStackSource(spellID)
    spellID = SafePositiveInteger(spellID)
    if not spellID then return nil, "invalid-spell" end
    local specTag = self:GetCurrentSpecTag()
    if self.auraStackSourcesReady ~= true
        or self.auraStackSourceSpecTag ~= specTag then
        self:InvalidateAuraStackSources()
        local entries, code = self:ReadEntries({
            allowUnlearned = true,
            includeHidden = true,
        })
        if not entries then return nil, code end
        self:PrimeAuraStackSources(entries, specTag)
    end
    local source = self.auraStackSources[spellID]
    if not source then return nil, "aura-source-unmapped" end
    return source
end

function CooldownViewer:ResolveExactTrackedPlayerAuraSource(spellID)
    spellID = SafePositiveInteger(spellID)
    if not spellID then return nil end
    self:ResolveAuraStackSource(spellID)
    return self.exactPlayerAuraSources[spellID] or nil
end

local function ReadFrameAuraInstanceID(frame)
    local ok, value = pcall(ReadMember, frame, "auraInstanceID")
    if ok and not IsSecretValue(value) and type(value) == "table" then
        local nestedOK, nested = pcall(ReadMember, value, "auraInstanceID")
        value = nestedOK and nested or nil
    end
    if ok and value ~= nil then return value end
    local methodOK, methodValue = SafeMethod(frame, "GetAuraSpellInstanceID")
    if methodOK then return methodValue end
    return nil
end

local function ReadFrameAuraUnit(frame)
    local ok, value = pcall(ReadMember, frame, "auraDataUnit")
    value = ok and SafeString(value) or nil
    if value then return value end
    local methodOK, methodValue = SafeMethod(frame, "GetAuraDataUnit")
    return methodOK and SafeString(methodValue) or nil
end

local function ReadAuraApplications(aura, applicationsOnly)
    if not aura then return nil, false, false end
    local ok, applications = pcall(ReadMember, aura, "applications")
    if not ok then return nil, false, false end
    if IsSecretValue(applications) then return applications, true, true end
    if applicationsOnly then
        if type(applications) ~= "number" or applications ~= applications
            or applications < 0 or applications == math.huge then return nil, false, false end
        return applications, false, true
    end
    if type(applications) ~= "number" then
        ok, applications = pcall(ReadMember, aura, "charges")
        if not ok then return nil, false, false end
    end
    if IsSecretValue(applications) then return applications, true, true end
    if type(applications) ~= "number" then applications = 1 end
    return applications, false, true
end

local function ReadAuraByInstance(unit, auraInstanceID)
    local auraAPI = _G.C_UnitAuras
    if not (auraAPI and auraAPI.GetAuraDataByAuraInstanceID) then return nil end
    return auraAPI.GetAuraDataByAuraInstanceID(unit, auraInstanceID)
end

local function ReadFrameCachedAura(frame)
    local methodOK, aura = SafeMethod(frame, "GetAuraDataCached")
    if methodOK and aura then return aura end
    local fieldOK, fieldAura = pcall(ReadMember, frame, "auraDataCached")
    return fieldOK and fieldAura or nil
end

-- Exact native-frame sample, consumed immediately by an opaque StatusBar sink.
-- Never retain a secret value or infer a threshold result in Lua.
function CooldownViewer:FeedAuraApplicationGate(frame, gate)
    if not (frame and gate and gate.driver) then return false end
    local instanceOK, instanceID = pcall(ReadFrameAuraInstanceID, frame)
    local instanceSecret = instanceOK and IsSecretValue(instanceID)
    local value, secret, present
    if instanceOK and (instanceSecret or SafePositiveInteger(instanceID) ~= nil) then
        value, secret, present = ReadAuraApplications(ReadFrameCachedAura(frame), true)
        if not present and not instanceSecret then
            local unit = ReadFrameAuraUnit(frame)
            if unit then
                local ok, aura = pcall(ReadAuraByInstance, unit, instanceID)
                if ok then value, secret, present = ReadAuraApplications(aura, true) end
            end
        end
    end
    if not present then
        gate.driver:SetValue(0)
        local drivers = gate.additionalDrivers
        for index = 1, drivers and #drivers or 0 do
            local driver = drivers[index]
            if driver ~= gate.driver then driver:SetValue(0) end
        end
        gate.lastPublicValue = nil
        return false
    end
    if secret or gate.lastPublicValue ~= value then
        gate.driver:SetValue(value)
        local drivers = gate.additionalDrivers
        for index = 1, drivers and #drivers or 0 do
            local driver = drivers[index]
            if driver ~= gate.driver then driver:SetValue(value) end
        end
        gate.lastPublicValue = not secret and value or nil
    end
    return true
end

local function SetAuraStackUnavailable(state, status)
    local changed = state.sourceKind ~= "resource"
        or state.providerKind ~= "unit-aura-stacks"
        or state.available ~= false
        or state.secret ~= false
        or state.value ~= nil
        or state.backendStatus ~= status
    state.sourceKind = "resource"
    state.providerKind = "unit-aura-stacks"
    state.available = false
    state.secret = false
    state.value = nil
    state.valueRaw = nil
    state.rawValuesAvailable = false
    state.backendStatus = status
    return state, changed, status
end

function CooldownViewer:ReadAuraStackDisplay(
    category,
    cooldownID,
    state,
    cachedOnly,
    allowTransientSecret
)
    state = type(state) == "table" and state or {}
    if not SupportsClient() then
        return state, false, "unsupported-client"
    end
    local frame
    if cachedOnly == true then
        frame = GetCachedRuntimeFrame(self, category, cooldownID)
    else
        frame = self:GetRuntimeFrame(category, cooldownID)
    end
    if not frame then
        return SetAuraStackUnavailable(state, "bridge-frame-unavailable")
    end

    local instanceOK, auraInstanceID = pcall(ReadFrameAuraInstanceID, frame)
    local instanceSecret = instanceOK and IsSecretValue(auraInstanceID)
    local instancePresent = instanceOK
        and not instanceSecret and auraInstanceID ~= nil
    local active = instancePresent and true or nil
    if active == nil then
        local activeOK, activeValue = SafeMethod(frame, "IsActive")
        if activeOK then active = SafeBoolean(activeValue) end
    end
    if active == nil then
        return SetAuraStackUnavailable(state, "bridge-active-unavailable")
    end

    local valueRaw, valueSecret, valuePresent
    local code = active and "bridge" or "bridge-inactive"
    if active then
        if instancePresent then
            local unit = ReadFrameAuraUnit(frame) or "player"
            local auraOK, aura = pcall(
                ReadAuraByInstance,
                unit,
                auraInstanceID
            )
            if auraOK and aura then
                valueRaw, valueSecret, valuePresent =
                    ReadAuraApplications(aura)
            end
        end
        if not valueSecret and valueRaw == nil then
            valueRaw, valueSecret, valuePresent =
                ReadAuraApplications(ReadFrameCachedAura(frame))
        end
        if instanceSecret then
            valueSecret = true
            code = "bridge"
        end
        if not valueSecret and valueRaw == nil then
            code = instanceSecret and code or "bridge-value-unavailable"
        end
    else
        valueRaw = 0
        valueSecret = false
        valuePresent = true
    end

    local value = not valueSecret and type(valueRaw) == "number"
        and valueRaw or nil
    local available = code == "bridge" or code == "bridge-inactive"
    local changed = state.sourceKind ~= "resource"
        or state.providerKind ~= "unit-aura-stacks"
        or state.available ~= available
        or state.secret ~= (valueSecret == true)
        or state.value ~= value
        or state.backendStatus ~= code
    state.sourceKind = "resource"
    state.providerKind = "unit-aura-stacks"
    state.available = available
    state.secret = valueSecret == true
    state.value = value
    state.valueRaw = nil
    state.rawValuesAvailable = false
    if available and valuePresent
        and (not valueSecret or allowTransientSecret == true) then
        state.valueRaw = valueRaw
        state.rawValuesAvailable = true
    end
    state.backendStatus = code
    if valueSecret then
        state.opaqueRevision = (state.opaqueRevision or 0) + 1
        changed = true
    end
    if available then return state, changed, nil end
    return state, changed, code
end
