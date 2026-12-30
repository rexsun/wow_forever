local YUI = _G.YUI
local YHUD = YUI and YUI.YHUD
if not YHUD then return end

local LayoutBridge = YHUD.LayoutBridge or {}
YHUD.LayoutBridge = LayoutBridge

local GROUP_LAYOUT_PREFIX = "yui.product.yhud.group."
local PROJECTION_LAYOUT_PREFIX = "yui.product.yhud.projection."
local RAID_LAYOUT_PREFIX = "yui.product.yhud.raid."
local BG_LAYOUT_PREFIX = "yui.product.yhud.battleground."

LayoutBridge.registeredGroups = LayoutBridge.registeredGroups or {}
LayoutBridge.designProjectionGroups = LayoutBridge.designProjectionGroups or {}
LayoutBridge.editGroups = LayoutBridge.editGroups or {}
LayoutBridge.anchorProviders = LayoutBridge.anchorProviders or {}
LayoutBridge.appliedPlacements = nil

local DEFAULT_TITLES = {
    [YHUD.GROUP_IDS and YHUD.GROUP_IDS.IMPORTANT] = "YHUD 重要技能",
    [YHUD.GROUP_IDS and YHUD.GROUP_IDS.UTILITY] = "YHUD 效能技能",
    [YHUD.GROUP_IDS and YHUD.GROUP_IDS.BUFF] = "YHUD 增益效果",
    [YHUD.GROUP_IDS and YHUD.GROUP_IDS.BAR] = "YHUD 状态栏",
    [YHUD.GROUP_IDS and YHUD.GROUP_IDS.RESOURCES] = "YHUD 资源条",
    [YHUD.GROUP_IDS and YHUD.GROUP_IDS.TRINKETS] = "YHUD 饰品",
}

local SUPPORTED_LAYOUTS = {
    icons = true,
    bars = true,
    rings = true,
    resource = true,
}

local function ValuesEqual(left, right)
    if type(left) ~= type(right) then return false end
    if type(left) ~= "table" then return left == right end
    for key, value in pairs(left) do
        if not ValuesEqual(value, right[key]) then return false end
    end
    for key in pairs(right) do
        if left[key] == nil then return false end
    end
    return true
end

local function GetLayoutId(groupId)
    if YHUD.GROUP_IDS
        and groupId == YHUD.GROUP_IDS.TRINKETS
        and YHUD.LAYOUT_TRINKETS_ID then
        return YHUD.LAYOUT_TRINKETS_ID
    end
    return GROUP_LAYOUT_PREFIX .. tostring(groupId)
end

local function IsYHUDLayoutId(id)
    return id == YHUD.LAYOUT_TRINKETS_ID
        or (type(id) == "string" and id:sub(1, #GROUP_LAYOUT_PREFIX) == GROUP_LAYOUT_PREFIX)
        or (type(id) == "string" and id:sub(1, #RAID_LAYOUT_PREFIX) == RAID_LAYOUT_PREFIX)
        or (type(id) == "string" and id:sub(1, #BG_LAYOUT_PREFIX) == BG_LAYOUT_PREFIX)
        or (type(id) == "string" and id:sub(1, #PROJECTION_LAYOUT_PREFIX) == PROJECTION_LAYOUT_PREFIX)
end

local function BuildDefaultPlacement(group)
    local order = type(group) == "table" and tonumber(group.order) or 6
    if type(group) == "table" and group.kind == "user" then
        return {
            version = 2,
            anchor = {
                point = "CENTER",
                relative = "UIParent",
                relativePoint = "CENTER",
            },
            offset = {
                x = 0,
                y = 0,
            },
        }
    end
    return {
        version = 2,
        anchor = {
            point = "BOTTOM",
            relative = "UIParent",
            relativePoint = "BOTTOM",
        },
        offset = {
            x = 0,
            y = 220 + (6 - (order or 6)) * 54,
        },
    }
end

local function GetGroupTitle(groupId, group)
    local fallback = DEFAULT_TITLES[groupId]
        or (type(group) == "table" and group.name)
        or ("YHUD " .. tostring(groupId))
    if type(group) == "table" and type(group.name) == "string" and group.name ~= "" then
        return group.name
    end
    if type(group) == "table" and type(group.nameKey) == "string" then
        return YHUD:T(group.nameKey, fallback)
    end
    return fallback
end

local function GetGroupFrameName(groupId)
    if YHUD.GROUP_IDS and groupId == YHUD.GROUP_IDS.TRINKETS then
        return "YUI_YHUD_TrinketGroup"
    end
    return "YUI_YHUD_Group_" .. tostring(groupId):gsub("[^%w_]", "_")
end

local function GetLayoutProfileOwner(profile)
    if profile and profile == YHUD._initialResourceProfile then
        return YHUD._initialResourceProfileCanonical or profile
    end
    if profile and profile == YHUD._runtimeProfile then
        return YHUD._runtimeProfileCanonical or profile
    end
    return (YHUD.GetCanonicalProfile and YHUD:GetCanonicalProfile(profile))
        or profile
end

-- Declare absent runtime groups before placing their dependents. Core Layout
-- owns guarded history and fallback; a design preview is never real geometry.
function LayoutBridge:SyncAnchorProviders(profile)
    local Layout = YUI.Layout
    if not (Layout and Layout.RegisterAnchorProvider) then return end
    local canonical = GetLayoutProfileOwner(profile)
    local groups = canonical and canonical.groups and canonical.groups.items or {}
    local runtimeGroups = profile and profile.groups and profile.groups.items or {}
    local profileChanged = self.anchorProfile ~= profile
    self.anchorProfile = profile
    for groupId, group in pairs(groups) do
        local state = self.anchorProviders[groupId]
        local runtimeGroup = runtimeGroups[groupId]
        local enabled = runtimeGroup ~= nil and runtimeGroup.enabled == true
            and SUPPORTED_LAYOUTS[runtimeGroup.layout] == true
        if not state then
            state = { name = GetGroupFrameName(groupId), enabled = enabled }
            self.anchorProviders[groupId] = state
            Layout:RegisterAnchorProvider(GetLayoutId(groupId), {
                name = state.name,
                getState = function() return state.enabled and "enabled" or "disabled" end,
            })
        elseif state.enabled ~= enabled or profileChanged then
            state.enabled = enabled
            Layout:InvalidateAnchorProvider(GetLayoutId(groupId))
        end
        state.title = GetGroupTitle(groupId, group)
    end
    for groupId, state in pairs(self.anchorProviders) do
        if not groups[groupId] then
            if state.enabled ~= false then
                state.enabled = false
                Layout:InvalidateAnchorProvider(GetLayoutId(groupId))
            end
            if profile and Layout.UnregisterAnchorProvider
                and Layout:UnregisterAnchorProvider(GetLayoutId(groupId)) then
                self.anchorProviders[groupId] = nil
            end
        end
    end
end

local function CreateProjectionStorage(placement)
    local storage = { value = placement }
    function storage:get() return self.value end
    function storage:set(_, value) self.value = value; return true end
    function storage:clear() self.value = nil; return true end
    function storage:identity() return self end
    return storage
end

local function BuildAnchorTargets(includeGroups)
    local Layout = YUI.Layout
    local targets = {}
    if includeGroups ~= false then
        for _, state in pairs(LayoutBridge.anchorProviders) do
            targets[#targets + 1] = { name = state.name, label = state.title }
        end
    end
    for id, entry in pairs(Layout and Layout.frames or {}) do
        if not IsYHUDLayoutId(id) and type(entry) == "table" then
            local spec = entry.spec
            local frame = entry.frame or (type(spec) == "table" and spec.frame)
            if frame then
                local title = type(spec) == "table" and spec.title
                targets[#targets + 1] = {
                    frame = frame,
                    label = type(title) == "string" and title or id,
                }
            end
        end
    end
    table.sort(targets, function(left, right)
        return tostring(left.label) < tostring(right.label)
    end)
    return targets
end

local function SetNativeBridgeLayoutPreview(enabled)
    local NativeBridge = YHUD.NativeBridge
    if not (NativeBridge and NativeBridge.active) then
        return false
    end
    local method = enabled and NativeBridge.EnterLayoutPreview
        or NativeBridge.ExitLayoutPreview
    if method then return method(NativeBridge) end
    if NativeBridge.Sync then
        local View = YHUD.View
        return NativeBridge:Sync(
            View and View.profile or nil,
            enabled and "layout-edit-enter" or "layout-edit-exit"
        )
    end
    return false
end

local function GetDisplayedProfile()
    local View = YHUD.View
    if View and type(View.profile) == "table" then
        return View.profile
    end
    if YHUD.GetActiveProfile then
        local profile = YHUD:GetActiveProfile(false)
        if type(profile) == "table" then return profile end
    end
    return YHUD.GetConfigProfile and YHUD:GetConfigProfile() or nil
end

local function BuildEffectiveProfilePlacements(profile)
    local groups = profile and profile.groups and profile.groups.items or {}
    local stored = profile and profile.layout and profile.layout.placements or {}
    stored = YHUD:NormalizeGroupPlacements(stored, groups)
    local effective = {}
    for groupId, group in pairs(groups) do
        effective[groupId] = stored[groupId] or BuildDefaultPlacement(group)
    end
    return effective, groups
end

local function TranslateProjectionPlacement(placement, names)
    local copy = YHUD:CopyValue(placement)
    local current = copy
    while type(current) == "table" do
        local anchor = current.anchor
        if anchor and names and names[anchor.relative] then
            anchor.relative = names[anchor.relative]
        end
        current = current.fallback
    end
    return copy
end

local function RefreshProjectionPlacement(self, groupId, placement)
    local projection = self.designProjectionGroups[groupId]
    local Layout = YUI.Layout
    if not (projection and Layout and Layout.SetPlacement) then return false end
    placement = TranslateProjectionPlacement(placement, projection.anchorNames)
    if Layout.GetPlacement
        and ValuesEqual(Layout:GetPlacement(projection.layoutId), placement) then
        return false
    end
    return Layout:SetPlacement(projection.layoutId, placement, true)
end

function LayoutBridge:CaptureProfilePlacements(profile)
    local Layout = YUI.Layout
    if not Layout then return nil, "layout-unavailable" end
    profile = profile or GetDisplayedProfile()
    if type(profile) ~= "table" then return nil, "profile-unavailable" end
    local groups = profile.groups and profile.groups.items or {}
    local storedPlacements = profile.layout and profile.layout.placements
    local placements = {}
    local readable = {}
    local private = Layout._private
    for groupId, group in pairs(groups) do
        local current = self.registeredGroups[groupId]
        local layoutId = current and current.layoutId or GetLayoutId(groupId)
        local placement
        if current and Layout.GetPlacement then
            placement = Layout:GetPlacement(layoutId)
            if type(placement) == "table" then readable[groupId] = true end
        end
        if type(placement) ~= "table"
            and private and private.GetSavedPlacement then
            placement = private.GetSavedPlacement(layoutId)
            if type(placement) == "table" then readable[groupId] = true end
        end
        if type(placement) ~= "table"
            and type(storedPlacements) == "table" then
            placement = storedPlacements[groupId]
        end
        if type(placement) ~= "table" then
            placement = BuildDefaultPlacement(group)
        end
        placements[groupId] = placement
    end
    return YHUD:NormalizeGroupPlacements(placements, groups), readable
end

function LayoutBridge:ApplyProfilePlacements(profile, force)
    local Layout = YUI.Layout
    if not Layout then return false end
    local effective, groups = BuildEffectiveProfilePlacements(profile)
    local owner = GetLayoutProfileOwner(GetDisplayedProfile() or profile)
    local sameOwner = self.appliedPlacementOwner == owner
    if sameOwner and Layout.GetPlacementState and Layout.GetPlacement then
        for groupId, current in pairs(self.registeredGroups) do
            local requested = effective[groupId]
            if requested and Layout:GetPlacementState(current.layoutId) == "fallback" then
                local live = Layout:GetPlacement(current.layoutId)
                -- Keep updated screen history only for the same request and
                -- runtime owner. A new scheme or draft placement must win.
                if type(live) == "table" and ValuesEqual(live.anchor, requested.anchor)
                    and ValuesEqual(live.offset, requested.offset) then
                    effective[groupId] = live
                end
            end
        end
    end
    if force ~= true and sameOwner and self.appliedPlacements
        and ValuesEqual(self.appliedPlacements, effective) then
        return false
    end

    local private = Layout._private
    if private and private.SavePlacement then
        for groupId, current in pairs(self.registeredGroups) do
            if groups[groupId] == nil and not current.designProjection then
                private.SavePlacement(current.layoutId, nil)
            end
        end
    end
    for groupId, placement in pairs(effective) do
        local current = self.registeredGroups[groupId]
        local layoutId = current and current.layoutId or GetLayoutId(groupId)
        if current and current.designProjection and Layout.SetPlacement then
            Layout:SetPlacement(layoutId, placement, true)
        elseif private and private.SavePlacement then
            private.SavePlacement(layoutId, placement)
        end
        if current and not current.designProjection then
            local entry = Layout.frames and Layout.frames[layoutId]
            if private and private.ApplyPlacement and entry then
                private.ApplyPlacement(entry, placement, true, { replaceRequest = not sameOwner })
            elseif Layout.SetPlacement then
                Layout:SetPlacement(layoutId, placement, true)
            end
        end
        if not (YHUD.View and YHUD.View.designMode) then
            RefreshProjectionPlacement(self, groupId, placement)
        end
    end
    self.appliedPlacements = YHUD:CopyValue(effective)
    self.appliedPlacementOwner = owner
    return true
end

local function RecordPlacementCommitFailure(groupId, code, detail)
    local Diagnostics = YHUD.Diagnostics
    if Diagnostics and Diagnostics.Record then
        Diagnostics:Record(
            "layout-placement-commit",
            tostring(groupId) .. ":" .. tostring(detail or code)
        )
    end
end

function LayoutBridge:OnGroupPlacementCommitted(groupId, placement, reason)
    if self.raidLayout then return false, "raid-layout-active" end
    if self.battlegroundLayout then return false, "battleground-layout-active" end
    if type(groupId) ~= "string" or type(placement) ~= "table" then
        return false, "invalid-placement"
    end

    local Designer = YHUD.Designer
    local stored, changed, detail
    local editingDraft = Designer
        and Designer.IsOpen
        and Designer:IsOpen() == true
    if editingDraft then
        local profile = Designer:GetProfile()
        local current = profile and profile.layout
            and profile.layout.placements or {}
        local placements = YHUD:CopyValue(current)
        placements[groupId] = placement
        stored, changed = Designer:SetGroupPlacements(placements)
    else
        local ConfigSets = YHUD.ConfigSets
        if not (ConfigSets and ConfigSets.PatchActiveGroupPlacement) then
            RecordPlacementCommitFailure(
                groupId,
                "config-sets-service-unavailable"
            )
            return false, "config-sets-service-unavailable"
        end
        stored, changed, detail = ConfigSets:PatchActiveGroupPlacement(
            groupId,
            placement,
            "layout-placement-" .. tostring(reason or "commit"),
            YHUD
        )
    end

    if type(stored) ~= "table" then
        RecordPlacementCommitFailure(groupId, changed, detail)
        return false, changed, detail
    end
    local committed = editingDraft and stored[groupId] or stored
    if type(committed) ~= "table" then
        RecordPlacementCommitFailure(groupId, "invalid-placement-result")
        return false, "invalid-placement-result"
    end
    RefreshProjectionPlacement(self, groupId, committed)
    if not editingDraft and self.appliedPlacements and type(committed) == "table" then
        self.appliedPlacements[groupId] = YHUD:CopyValue(committed)
    end
    return true, changed
end

-- Dynamic groups retain a scene, not a guessed cold size. Validate its owner
-- without activating the product, migrating DB data, or creating monitors.
local function CaptureGroupAnchorGuard(groupId, designProjection)
    if designProjection then return function() return false end end
    local profile = YUI.DB and YUI.DB.GetProfile and YUI.DB:GetProfile()
    local db = profile and profile[YHUD.STORAGE_KEY or "YHUD"]
    local canonical = db and db.profile
    local groups = canonical and canonical.groups and canonical.groups.items
    local group = groups and groups[groupId]
    if not group or not YHUD.CopyValue then return function() return false end end
    local snapshot = YHUD:CopyValue(group)
    snapshot.enabled = nil
    local layout = YHUD:CopyValue(canonical.layout)
    local spec = YHUD.GetCurrentSpecKey and YHUD:GetCurrentSpecKey()
    return function()
        local currentProfile = YUI.DB and YUI.DB.GetProfile and YUI.DB:GetProfile()
        local currentDB = currentProfile and currentProfile[YHUD.STORAGE_KEY or "YHUD"]
        if not currentDB or currentDB.profile ~= canonical then return false end
        if YHUD.GetCurrentSpecKey and YHUD:GetCurrentSpecKey() ~= spec then return false end
        local current = canonical.groups and canonical.groups.items and canonical.groups.items[groupId]
        if not current or not ValuesEqual(canonical.layout, layout) then return false end
        for key, value in pairs(current) do
            if key ~= "enabled" and not ValuesEqual(value, snapshot[key]) then return false end
        end
        for key, value in pairs(snapshot) do
            if not ValuesEqual(value, current[key]) then return false end
        end
        return true
    end
end

function LayoutBridge:RegisterGroup(groupId, group, frame, designProjection)
    local Layout = YUI.Layout
    if not (Layout and Layout.RegisterFrame and frame) then return false end
    designProjection = designProjection == true
    local layoutId = designProjection and (PROJECTION_LAYOUT_PREFIX .. tostring(groupId))
        or GetLayoutId(groupId)
    local current = self.registeredGroups[groupId]
    local title = GetGroupTitle(groupId, group)
    if current and current.frame == frame and current.layoutId == layoutId
        and (current.designProjection == true) == designProjection then
        if current.title == title and current.exactMoverBounds == true then
            local enabled = group.enabled == true
            if current.enabled ~= enabled
                and Layout.SetAnchorTargetAvailable then
                local transitioned = Layout:SetAnchorTargetAvailable(
                    layoutId,
                    enabled
                )
                if not transitioned then return false end
            end
            current.enabled = enabled
            return true
        end
    elseif current then
        self:UnregisterGroup(groupId)
    end

    local storage = designProjection and CreateProjectionStorage(BuildDefaultPlacement(group)) or nil
    local entry = Layout:RegisterFrame(layoutId, {
        frame = frame,
        captureAnchorSnapshotGuard = function()
            return CaptureGroupAnchorGuard(groupId, designProjection)
        end,
        title = title,
        category = "product",
        editModeFilterGroup = "monitor.cooldown",
        defaultPlacement = BuildDefaultPlacement(group),
        placementStorage = storage,
        movable = true,
        snap = true,
        pixelAlignOrigin = true,
        anchorTargets = BuildAnchorTargets,
        combatProtected = false,
        minWidth = 42,
        minHeight = 42,
        exactMoverBounds = true,
        getMoverBounds = function()
            if YHUD.View and YHUD.View.GetGroupMoverBounds then
                return YHUD.View:GetGroupMoverBounds(groupId)
            end
            return nil
        end,
        isEditModeEnabled = function()
            return LayoutBridge.designLayoutProjection == nil and LayoutBridge.raidLayout == nil
                and LayoutBridge.battlegroundLayout == nil
        end,
        isEnabled = function()
            if not YHUD:IsEnabled() then return false end
            local Designer = YHUD.Designer
            local profile = designProjection
                and Designer and Designer.GetProfile
                and Designer:GetProfile() or GetDisplayedProfile()
            local currentGroup = profile
                and profile.groups
                and profile.groups.items
                and profile.groups.items[groupId]
            return currentGroup ~= nil
                and currentGroup.enabled == true
                and SUPPORTED_LAYOUTS[currentGroup.layout] == true
        end,
        openPluginSettings = function()
            return YHUD:OpenSettings()
        end,
        onPlacementCommitted = function(_, placement, _, _, reason)
            return LayoutBridge:OnGroupPlacementCommitted(
                groupId,
                placement,
                reason
            )
        end,
        onEnterEditMode = function()
            if LayoutBridge.editGroups[groupId] then return end
            LayoutBridge.editGroups[groupId] = true
            local View = YHUD.View
            if View then
                local wasLayoutEditing = View.layoutEditMode == true
                if not wasLayoutEditing then
                    local changed = false
                    if View.SetLayoutEditMode then
                        changed = View:SetLayoutEditMode(true, true) == true
                            or changed
                    end
                    changed = View:SetPreview(true, true) == true or changed
                    SetNativeBridgeLayoutPreview(true)
                    if View.RefreshLayoutPreview then
                        View:RefreshLayoutPreview(true)
                    elseif changed and View.RefreshAll then
                        View:RefreshAll()
                    end
                end
            end
        end,
        onExitEditMode = function()
            LayoutBridge.editGroups[groupId] = nil
            if next(LayoutBridge.editGroups) then return end
            local View = YHUD.View
            if View then
                local wasLayoutEditing = View.layoutEditMode == true
                local changed = View:SetPreview(false, true) == true
                if not wasLayoutEditing then return end
                if View.SetLayoutEditMode then
                    changed = View:SetLayoutEditMode(false, true) == true or changed
                end
                SetNativeBridgeLayoutPreview(false)
                if View.RefreshLayoutPreview then
                    View:RefreshLayoutPreview(false)
                elseif changed and View.RefreshAll then
                    View:RefreshAll()
                end
                local Sources = YHUD.Sources
                if Sources and Sources.active and Sources.Refresh then
                    Sources:Refresh("layout-edit-exit", true)
                end
            end
        end,
    })
    if not entry then return false end
    self.registeredGroups[groupId] = {
        layoutId = layoutId,
        frame = frame,
        title = title,
        exactMoverBounds = true,
        enabled = group.enabled == true,
        designProjection = designProjection,
        storage = storage,
    }
    self.registered = true
    return true
end

function LayoutBridge:RegisterDesignProjectionGroup(
    groupId,
    group,
    frame,
    placement,
    projection
)
    local Layout = YUI.Layout
    if not (Layout and Layout.RegisterFrame and frame) then return false end
    local previous = self.designProjectionGroups[groupId]
    if previous and previous.frame ~= frame then
        self:UnregisterDesignProjectionGroup(groupId, previous.frame)
        previous = nil
    end
    local current = self.registeredGroups[groupId]
    placement = placement
        or (current and Layout.GetPlacement and Layout:GetPlacement(current.layoutId))
        or BuildDefaultPlacement(group)
    local title = GetGroupTitle(groupId, group)
    local state = previous or {
        -- A pooled frame keeps its identity when it represents another group.
        -- Layout's retained anchor definitions must follow that same identity.
        layoutId = PROJECTION_LAYOUT_PREFIX .. tostring(frame.GetName and frame:GetName() or groupId),
        frame = frame,
        storage = CreateProjectionStorage(),
    }
    state.projection = projection
    state.anchorNames = projection and projection.anchorNames
    local value = TranslateProjectionPlacement(placement, state.anchorNames)
    if previous and state.title == title and state.enabled == group.enabled then
        return Layout:SetPlacement(state.layoutId, value, true)
    end
    state.storage.value = value
    state.title, state.enabled = title, group.enabled
    local entry = Layout:RegisterFrame(state.layoutId, {
        frame = frame,
        title = title,
        category = "product",
        editModeFilterGroup = "monitor.cooldown",
        captureAnchorSnapshotGuard = function() return function() return false end end,
        defaultPlacement = TranslateProjectionPlacement(BuildDefaultPlacement(group), state.anchorNames),
        placementStorage = state.storage,
        anchorTargets = function()
            local targets = BuildAnchorTargets(false)
            local names = state.anchorNames or {}
            local groups = state.projection and state.projection.profile.groups.items or {}
            for id, item in pairs(groups) do
                targets[#targets + 1] = {
                    name = names[GetGroupFrameName(id)],
                    label = GetGroupTitle(id, item),
                }
            end
            return targets
        end,
        pixelAlignOrigin = true,
        combatProtected = false,
        movable = function() return state.projection ~= nil
            and YHUD.View and YHUD.View.designMode == true
            and YHUD.View.designProjection == state.projection end,
        isEditModeEnabled = function() return state.projection ~= nil
            and LayoutBridge.designLayoutProjection == state.projection end,
        exactMoverBounds = true,
        getMoverBounds = function()
            return YHUD.View:GetGroupMoverBounds(groupId, true)
        end,
        isEnabled = group.enabled == true,
        onPlacementCommitted = function(_, value, _, _, reason)
            return LayoutBridge:OnGroupPlacementCommitted(groupId,
                TranslateProjectionPlacement(value, state.projection and state.projection.logicalAnchorNames), reason)
        end,
    })
    if not entry then return false end
    self.designProjectionGroups[groupId] = state
    return true
end

function LayoutBridge:BeginGroupDrag(groupId, frame)
    local state = self.designProjectionGroups[groupId]
    local Layout = YUI.Layout
    if not (state and state.frame == frame and state.projection
        and YHUD.View and YHUD.View.designProjection == state.projection
        and Layout and Layout.BeginDirectDrag and Layout.EndDirectDrag)
        or self.dragGroupId then return false end
    if not Layout:BeginDirectDrag(state.layoutId, { snap = false }) then return false end
    self.dragGroupId, self.dragGroupFrame = groupId, frame
    return true
end

function LayoutBridge:EndGroupDrag(groupId, frame, cancel)
    if self.dragGroupId ~= groupId or self.dragGroupFrame ~= frame then return false end
    self.dragGroupId, self.dragGroupFrame = nil, nil
    local Layout = YUI.Layout
    return Layout and Layout.EndDirectDrag and Layout:EndDirectDrag(cancel == true) or false
end

function LayoutBridge:SyncDesignProjection(projection)
    local Layout = YUI.Layout
    if not (projection and Layout and Layout.SetPlacement) then return false end
    local groups = projection.profile.groups.items
    local names, logicalNames = {}, {}
    for groupId in pairs(groups) do
        local runtime = projection.groups[groupId]
        local name = runtime and runtime.frame:GetName()
            or ("YUI_YHUD_DesignPending_" .. tostring(groupId):gsub("[^%w_]", "_"))
        local logicalName = GetGroupFrameName(groupId)
        names[logicalName], logicalNames[name] = name, logicalName
    end
    projection.anchorNames, projection.logicalAnchorNames = names, logicalNames
    local placements = projection.profile.layout and projection.profile.layout.placements or {}
    local byName, resolved, visiting = {}, {}, {}
    for groupId in pairs(groups) do byName[GetGroupFrameName(groupId)] = groupId end
    local function Apply(groupId)
        if resolved[groupId] then return true end
        if visiting[groupId] then return false end
        local runtime = projection.groups[groupId]
        if not runtime then return true end
        visiting[groupId] = true
        local placement = placements[groupId]
        local target = placement and placement.anchor and byName[placement.anchor.relative]
        if target and not Apply(target) then return false end
        -- Resolve targets first: screen clamping must use their final geometry.
        if not self:RegisterDesignProjectionGroup(groupId, runtime.group, runtime.frame, placement, projection) then
            return false
        end
        visiting[groupId], resolved[groupId] = nil, true
        return true
    end
    for groupId in pairs(projection.groups) do
        if not Apply(groupId) then return false end
    end
    return true
end

-- 副本画布以屏幕百分比保存中心，Layout 在 UIParent 坐标系内编辑。
-- 只移动不缩放的外框。预览、实战及原生减益各自保留内容缩放和输入策略。
local RAID_KINDS = { "alert", "aura", "ring", "cast", "timeline" }
local RAID_NAME = "YUI_YHUD_Raid_"
local RAID_PREVIEW_NAME = "YUI_YHUD_RaidPreview_"
local contentFrames = {}

local function RaidScreenPlacement(row)
    return {
        version = 2,
        anchor = { point = "CENTER", relative = "UIParent", relativePoint = "CENTER" },
        offset = {
            x = (row.x - 50) * UIParent:GetWidth() / 100,
            y = (50 - row.y) * UIParent:GetHeight() / 100,
        },
    }
end

local function SetAnchorSize(group, width, height)
    if width > 0 and height > 0 and (width ~= group.width or height ~= group.height) then
        group.width, group.height = width, height
        group.frame:SetSize(width, height)
    end
end

local function SizeContentAnchor(group, content)
    local scale = content:GetEffectiveScale() / UIParent:GetEffectiveScale()
    -- 战场候场区只向上延伸。外框和跟随者始终以主轴为准，内容偏移仍用组件自身单位。
    local extra = group.kind == "timers" and content.queueHeight or 0
    SetAnchorSize(group, content:GetWidth() * scale, (content:GetHeight() - extra) * scale)
    return extra / 2
end

-- Place 和 PositionNative 只取已经准备好的外框。未绑定、待解析时仍使用原百分比。
function LayoutBridge:GetRaidAnchor(kind, cfg, frame)
    local preview = frame and frame.raidKind
    local scene = preview and self.raidLayout or self.raidRuntime
    local group = scene and scene.groups[kind]
    if not group then return end
    if preview and not self.raidLayout then
        -- 实战内容可能尚未生成，或与当前条形/轴向预览尺寸不同。
        -- 两边对齐同一个锚点，预览不改实战外框的尺寸和位置。
        if not cfg.placement or not ValuesEqual(cfg.placement, group.row.placement) then return end
        local state = YUI.Layout:GetPlacementState(group.layoutId)
        if state == "pending" then return end
        local placement = state == "fallback" and (cfg.placement.fallback or group.default) or cfg.placement
        return group.frame, placement.anchor.point
    elseif frame then
        SizeContentAnchor(group, frame)
    end
    if YUI.Layout:GetPlacementState(group.layoutId) ~= "pending" then return group.frame end
end

local function ContentAnchorTargets(scene)
    if scene.targets then return scene.targets end
    local targets = BuildAnchorTargets()
    for _, kind in ipairs(scene.content.kinds) do
        local group = scene.groups[kind]
        if group and not group.dependency then
            targets[#targets + 1] = { name = group.name, label = group.title }
        end
    end
    scene.targets = targets
    return targets
end

local function CanWriteContentLayout(scene)
    local session = scene.session
    local ui = YHUD.DesignerUI
    local combat = YUI.API and YUI.API.Combat
    if scene.profile then
        return LayoutBridge.globalLayouts and LayoutBridge.globalLayouts[scene.content.key] == scene
            and YHUD:GetConfigProfile() == scene.profile and scene.profile[scene.content.field] == scene.saved
            and not (ui and ui.active) and YHUD:IsEnabled()
            and not (combat and combat.InCombatLockdown and combat.InCombatLockdown())
    end
    return ui and ui.active and not ui.saving and not ui.busyKind and not session.saving
        and not (combat and combat.InCombatLockdown and combat.InCombatLockdown())
        and session.draft == scene.draft and YHUD.Designer:GetSession() == session
end

local function CommitContentPosition(scene, group, patch)
    if not scene.profile then
        if scene.content.key == "raid" then return YHUD.RaidSettings:PatchLayout(group.kind, patch) end
        return YHUD.BattlegroundSettings:Patch(group.kind, patch)
    end
    local sets, field = YHUD.ConfigSets, scene.content.field
    if not (sets and sets.PatchActiveContentPlacement) then return false, "config-sets-service-unavailable" end
    local ok, code = sets:PatchActiveContentPlacement(scene.profile, field, group.kind, patch)
    if ok then
        scene.saved, scene.changed = scene.profile[field], true
        group.committed = group.storage.value
    end
    return ok, code
end

local function CommitRaidPlacement(scene, group, placement)
    local cx, cy = group.frame:GetCenter()
    local w, h = UIParent:GetWidth(), UIParent:GetHeight()
    if not cx or not cy or w <= 0 or h <= 0 then return false end
    local anchor = placement.anchor
    local screen = anchor.relative == "UIParent" and anchor.point == "CENTER" and anchor.relativePoint == "CENTER"
    local ok, code = CommitContentPosition(scene, group, {
        x = (cx - UIParent:GetLeft()) * 100 / w,
        y = (UIParent:GetTop() - cy) * 100 / h,
        placement = not screen and TranslateProjectionPlacement(placement, scene.logicalNames) or nil,
    })
    if ok then group.cx, group.cy = cx, cy end
    return ok == true, code
end

-- 目标也可能是最后移动的框体。只更新跟随它移动的组，供普通画布按原坐标回显。
local function SyncContentScreenPositions(scene)
    local Layout = YUI.Layout
    for _, group in pairs(scene.groups) do
        local cx, cy = group.frame:GetCenter()
        if group.cx and (cx ~= group.cx or cy ~= group.cy) and Layout:GetPlacementState(group.layoutId) == "ready" then
            -- 关闭时未松手的拖动只有临时坐标。先从 Layout 已提交的位置恢复。
            Layout:RefreshFrame(group.layoutId)
        end
    end
    for _, group in pairs(scene.groups) do
        local placement = group.storage.value
        if placement.anchor.relative ~= "UIParent" and group.cx and Layout:GetPlacementState(group.layoutId) == "ready" then
            local cx, cy = group.frame:GetCenter()
            if (cx ~= group.cx or cy ~= group.cy) and CanWriteContentLayout(scene) then
                scene.content.commit(scene, group, placement)
            end
        end
    end
end

local function ReleaseContentLayout(scene)
    if not scene then return end
    local Layout = YUI.Layout
    -- 先释放依赖者，避免目标注销时把仍登记的子项放进 Layout 的待解析队列。
    local function Unregister(group)
        if not group.registered then return end
        group.registered = nil
        for _, other in pairs(scene.groups) do
            local placement = other.storage and other.storage.value
            if placement and placement.anchor.relative == group.name then Unregister(other) end
        end
        if Layout:GetPlacementState(group.layoutId) ~= "ready" then
            Layout:SetPlacement(group.layoutId, group.default, true)
        end
        Layout:UnregisterFrame(group.layoutId)
    end
    for _, group in pairs(scene.groups) do
        Unregister(group)
        if group.sample then
            group.sample:Hide()
            group.sample:ClearAllPoints()
            group.sample = nil
        end
        group.frame:Hide()
        group.frame:ClearAllPoints()
    end
end

local function RegisterContentGroup(scene, group, editing)
    local editable = editing and not group.dependency
    local entry = YUI.Layout:RegisterFrame(group.layoutId, {
        frame = group.frame,
        title = group.title,
        category = "product",
        editModeFilterGroup = "monitor." .. scene.content.key,
        editAnchorScope = editing and scene or nil,
        isEditModeEnabled = editable,
        showOnlyInEditMode = editing,
        movable = editable,
        exactMoverBounds = true,
        placementStorage = group.storage,
        defaultPlacement = editing and (group.resetPlacement or group.default) or group.storage.value,
        fallbackPlacement = group.default,
        anchorTargets = editable and function() return ContentAnchorTargets(scene) end or nil,
        captureAnchorSnapshotGuard = function() return function() return false end end,
        onEditModeFilterChanged = scene.session and function(_, visible)
            if group.sample then group.sample:SetShown(visible) end
        end or nil,
        onPlacementCommitted = editable and function(_, placement)
            if (scene.session and LayoutBridge[scene.content.slot] ~= scene) or not YUI.Layout:IsEditing()
                or not CanWriteContentLayout(scene) then return false end
            local ok, code = scene.content.commit(scene, group, placement)
            if not ok and scene.profile then
                group.storage.value = group.committed
                YUI.Layout:RefreshFrame(group.layoutId)
                RecordPlacementCommitFailure(group.layoutId, code)
            end
            return ok, code
        end or nil,
    })
    group.registered = not not entry
    if editing and entry then
        if YUI.Layout:GetPlacementState(group.layoutId) == "pending" then
            -- 未加载的目标会被 Layout 跳过。仅让本次投影回到屏幕位置，原锚点留在草稿。
            if not YUI.Layout:SetPlacement(group.layoutId, scene.content.screen(group.row, group.kind), true) then
                return false
            end
        end
        if scene.profile then group.committed = group.storage.value end
        group.cx, group.cy = group.frame:GetCenter()
    end
    return group.registered
end

local raidContent = {
    key = "raid", field = "raidMonitor", title = "raid.view.", slot = "raidLayout", kinds = RAID_KINDS, prefix = RAID_LAYOUT_PREFIX,
    name = RAID_NAME, previewName = RAID_PREVIEW_NAME, screen = RaidScreenPlacement, commit = CommitRaidPlacement,
}

local function PrepareContentLayout(scene, rows, needed, defaults, view)
    local content = scene.content
    local prefix = content.name or YHUD.BattlegroundSettings.framePrefix
    local editing = scene.session ~= nil or scene.profile ~= nil
    local names, byName = {}, {}
    for _, kind in ipairs(content.kinds) do
        if scene.session or needed[kind] then
            local name = (editing and content.previewName or prefix) .. kind
            local frame = contentFrames[name]
            if not frame then
                frame = YUI.GUI2:CreateFrame(UIParent, {
                    name = name, mouse = false, hidden = true, width = 1, height = 1,
                })
                if not frame then return false end
                contentFrames[name] = frame
            end
            local group = {
                kind = kind, row = rows[kind], frame = frame, name = name,
                dependency = scene.profile and needed[kind] == "dependency",
                layoutId = (editing and PROJECTION_LAYOUT_PREFIX .. content.key .. "." or content.prefix) .. kind,
                title = YHUD:T(content.title .. kind),
                resetPlacement = editing and defaults[kind].placement or nil,
                default = content.screen(editing and defaults[kind] or rows[kind], kind),
            }
            scene.groups[kind], byName[name] = group, group
            if editing then
                names[prefix .. kind], scene.logicalNames[name] = name, prefix .. kind
                local sample = view and view:GetDesignerFrame(kind)
                if sample and sample:IsShown() then
                    local offset = SizeContentAnchor(group, sample)
                    group.sample = sample
                    local point = group.default.anchor.point
                    sample:ClearAllPoints()
                    sample:SetPoint(point, frame, point, 0, offset)
                end
            end
            if not group.width then
                if scene.profile and content == raidContent then
                    local w, h = YHUD.RaidView:GetLayoutPreviewSize(kind, group.row)
                    SetAnchorSize(group, w, h)
                elseif content.placeholder then
                    content.placeholder(group, rows)
                elseif editing then
                    -- 副本样例尚未生成时仍提供可拖动的标题区域。
                    frame:SetSize(160, 42)
                end
            end
        end
    end
    -- 先布置目标，再布置依赖者。损坏的循环配置不能把物理框体互相挂接。
    local function Register(group)
        if group.registered then return true end
        if group.storage then return false end
        local row = group.row
        local placement = row.placement and TranslateProjectionPlacement(row.placement, names)
            or content.screen(row, group.kind)
        group.storage = CreateProjectionStorage(placement)
        local target = byName[placement.anchor.relative]
        if target and not Register(target) then return false end
        return RegisterContentGroup(scene, group, editing)
    end
    for _, kind in ipairs(content.kinds) do
        local group = scene.groups[kind]
        if group and not Register(group) then return false end
    end
    return true
end

function LayoutBridge:BeginRaidLayout(session)
    local Layout, view = YUI.Layout, YHUD.RaidView
    if not (session and session.draft and view and view.GetDesignerFrame and YHUD.RaidSettings
        and Layout and Layout.RegisterFrame and Layout.UnregisterFrame and Layout.GetPlacementState
        and Layout.SetPlacement and Layout.RefreshFrame and Layout.IsEditing
        and YUI.GUI2 and YUI.GUI2.CreateFrame) or Layout:IsEditing() or self.raidLayout or self.battlegroundLayout then return false end
    local scene = { session = session, draft = session.draft, groups = {}, logicalNames = {}, content = raidContent }
    self.raidLayout = scene
    YHUD.DesignerUI:BlockRaidEditor(true)
    if not PrepareContentLayout(scene, YHUD.RaidSettings:Read(true).layout, nil, YHUD:NormalizeRaidMonitorSettings().layout, view) then
        self:EndDesignLayout()
        return false
    end
    return true
end

-- 只有已保存的相对锚点需要运行时外框。按配置边界准备，不在战斗刷新时注册。
function LayoutBridge:SyncRaidAnchors(profile)
    local rows = profile and profile.raidMonitor and profile.raidMonitor.layout
    if not YHUD.RaidSettings or (self.raidRuntime and self.raidRuntime.rows == rows) then return end
    ReleaseContentLayout(self.raidRuntime)
    self.raidRuntime = nil
    if not rows then return end
    local needed
    for kind, row in pairs(rows) do
        if row.placement then
            needed = needed or {}
            needed[kind] = true
            local target = row.placement.anchor.relative:match("^YUI_YHUD_Raid_(%a+)$")
            if target then needed[target] = true end
        end
    end
    if not needed then return end
    local scene = { rows = rows, groups = {}, content = raidContent }
    if PrepareContentLayout(scene, rows, needed) then
        self.raidRuntime = scene
    else
        ReleaseContentLayout(scene)
    end
end

-- 战场沿用 UIParent 单位。信息组的 y 是上边缘偏移，计时组的 y 是中心偏移。
local function BattlegroundScreenPlacement(row, key)
    local point = key == "info" and "TOP" or "CENTER"
    return {
        version = 2, anchor = { point = point, relative = "UIParent", relativePoint = point },
        offset = { x = row.x, y = row.y },
    }
end

local function CommitBattlegroundPlacement(scene, group, placement)
    local ui = YHUD.DesignerUI
    if not scene.profile and (not ui.battlegroundLayoutActive or ui.designerMode ~= "battleground") then return false end
    local cx, cy = group.frame:GetCenter()
    local sx, sy = UIParent:GetCenter()
    if not cx or not cy or not sx or not sy then return false end
    local a, point = placement.anchor, group.default.anchor.point
    local screen = a.relative == "UIParent" and a.point == point and a.relativePoint == point
    local ok, code = CommitContentPosition(scene, group, {
        x = cx - sx, y = point == "TOP" and group.frame:GetTop() - UIParent:GetTop() or cy - sy,
        placement = not screen and TranslateProjectionPlacement(placement, scene.logicalNames) or nil,
    })
    if ok then group.cx, group.cy = cx, cy end
    return ok == true, code
end

-- 实战可能先显示依赖者。按当前方案的空态尺寸建立目标，不沿用上一方案的内容或候场高度。
local function SizeBattlegroundPlaceholder(group, rows)
    local scale = group.row.scale or 1
    local width, height = YHUD.BattlegroundSettings:GetFrameSize(group.kind, rows)
    SetAnchorSize(group, width * scale, height * scale)
end

local battlegroundContent = {
    key = "battleground", field = "battleground", title = "bg.view.", slot = "battlegroundLayout", kinds = { "info", "timers" },
    prefix = BG_LAYOUT_PREFIX, previewName = "YUI_YHUD_BattlegroundPreview_", placeholder = SizeBattlegroundPlaceholder,
    screen = BattlegroundScreenPlacement, commit = CommitBattlegroundPlacement,
}

local function CanRegisterBattleground()
    local layout = YUI.Layout
    return YHUD.BattlegroundSettings and layout and layout.RegisterFrame and layout.UnregisterFrame
        and layout.GetPlacementState and layout.SetPlacement and YUI.GUI2 and YUI.GUI2.CreateFrame
end

function LayoutBridge:BeginBattlegroundLayout(session)
    local layout, view, ui = YUI.Layout, YHUD.BattlegroundView, YHUD.DesignerUI
    if self.battlegroundLayout or self.raidLayout or self.designLayoutProjection
        or not (CanRegisterBattleground() and layout.RefreshFrame and layout.IsEditing and layout.OpenEditMode
            and view and view.GetDesignerFrame and ui and ui.battlegroundLayoutActive
            and ui.designerMode == "battleground" and not ui.designOperation and session and session.draft
            and YHUD.Designer and YHUD.Designer.GetSession)
        or layout:IsEditing() or session.closed or session.draft.closed then return false end
    local scene = { session = session, draft = session.draft, groups = {}, logicalNames = {}, content = battlegroundContent }
    if not CanWriteContentLayout(scene) then return false end
    self.battlegroundLayout = scene
    local settings = YHUD.BattlegroundSettings
    if not PrepareContentLayout(scene, settings:Get(), nil, settings:Normalize(), view) then
        self:EndDesignLayout(false, false)
        return false
    end
    return true
end

-- 无锚点的旧方案沿用 View 的直接定位。仅为相对定位和被引用的同页目标建立外框。
function LayoutBridge:SyncBattlegroundAnchors(profile)
    local rows = profile and (profile.battleground or profile.info and profile)
    local previous = self.battlegroundRuntime
    if previous and previous.rows == rows then return end
    if previous and rows and ValuesEqual(previous.rows, rows) then
        previous.rows = rows
        for key, group in pairs(previous.groups) do group.row = rows[key] end
        return
    end
    ReleaseContentLayout(previous)
    self.battlegroundRuntime = nil
    if not (rows and rows.info and rows.timers and CanRegisterBattleground()) then return end
    local info, timers = rows.info.placement, rows.timers.placement
    if not info and not timers then return end
    local prefix = YHUD.BattlegroundSettings.framePrefix
    local needed = {
        info = info or timers.anchor.relative == prefix .. "info",
        timers = timers or info.anchor.relative == prefix .. "timers",
    }
    local scene = { rows = rows, groups = {}, content = battlegroundContent }
    if PrepareContentLayout(scene, rows, needed) then
        self.battlegroundRuntime = scene
    else
        ReleaseContentLayout(scene)
    end
end

function LayoutBridge:GetBattlegroundAnchor(key, cfg, frame, screenY)
    local scene = self.battlegroundLayout or self.battlegroundRuntime
    local group = scene and scene.groups[key]
    if not group then return end
    if not scene.session and cfg ~= group.row and (not cfg or cfg.x ~= group.row.x
        or cfg.y ~= group.row.y or not ValuesEqual(cfg.placement, group.row.placement)) then return end
    if frame then SizeContentAnchor(group, frame) end
    -- 只有计时跟随信息时，普通屏幕定位才会有外框。避让原生比分时连同跟随者一起移动。
    -- 这里的屏幕偏移属于外框的临时存储，既不改草稿也不改已保存的方案。
    if key == "info" and not scene.session and not group.row.placement and screenY
        and (group.screenY or group.row.y) ~= screenY then
        group.screenY = screenY
        group.storage.value.offset.y = screenY
        YUI.Layout:RefreshFrame(group.layoutId)
    end
    local state = YUI.Layout:GetPlacementState(group.layoutId)
    if state == "pending" then return end
    -- YMove 选定的任意锚点已作用在外框上，内容的 CENTER 始终比轴心高半个候场区。
    if key == "timers" then return group.frame, "CENTER" end
    local placement = group.storage.value
    if state == "fallback" then placement = placement.fallback or group.default end
    return group.frame, placement.anchor.point
end

-- 全局编辑仅投影已开启的组件。关闭的同页锚定目标可以参与定位，但没有把手。
local function AddGlobalLayout(layouts, content, profile, rows, defaults)
    local needed = {}
    local prefix = content.name or YHUD.BattlegroundSettings.framePrefix
    for _, kind in ipairs(content.kinds) do
        local row = rows[kind]
        if row and row.show ~= false and row.enabled ~= false then
            needed[kind] = true
            while row.placement do
                local name = row.placement.anchor.relative
                if name:sub(1, #prefix) ~= prefix then break end
                local target = name:sub(#prefix + 1)
                if needed[target] or not rows[target] then break end
                needed[target], row = "dependency", rows[target]
            end
        end
    end
    if not next(needed) then return end
    local scene = { profile = profile, saved = profile[content.field], content = content,
        groups = {}, logicalNames = {} }
    layouts[content.key] = scene
    if not PrepareContentLayout(scene, rows, needed, defaults) then
        ReleaseContentLayout(scene)
        layouts[content.key] = nil
    end
end

function LayoutBridge:BeginGlobalLayout()
    if self.globalLayouts or self.raidLayout or self.battlegroundLayout or self.designLayoutProjection
        or (YHUD.DesignerUI and YHUD.DesignerUI.active) or not YHUD:IsEnabled()
        or not (YUI.Layout and YUI.Layout:IsEditing()) then return end
    local profile = YHUD:GetConfigProfile()
    if not profile then return end
    local layouts = {}
    self.globalLayouts = layouts
    local raid, bg = YHUD.RaidSettings, YHUD.BattlegroundSettings
    if raid and raid:IsEnabled() and YHUD.RaidView and YHUD.RaidView.GetLayoutPreviewSize then
        AddGlobalLayout(layouts, raidContent, profile, raid:Read(false).layout,
            YHUD:NormalizeRaidMonitorSettings().layout)
    end
    if bg and YHUD:IsBattlegroundEnabled() then
        AddGlobalLayout(layouts, battlegroundContent, profile, bg:Get(false), bg:Normalize())
    end
end

function LayoutBridge:EndGlobalLayout()
    local layouts = self.globalLayouts
    if not layouts then return end
    self.globalLayouts = nil
    local raid, bg = layouts.raid, layouts.battleground
    ReleaseContentLayout(raid)
    ReleaseContentLayout(bg)
    return raid and raid.changed, bg and bg.changed
end

function LayoutBridge:BeginDesignLayout(projection)
    local Layout = YUI.Layout
    if self.battlegroundLayout or not (projection and Layout and not Layout:IsEditing()) then return false end
    self.designLayoutProjection = projection
    if not self:SyncDesignProjection(projection) then
        self.designLayoutProjection = nil
        return false
    end
    YHUD.View:SetDesignLayoutMode(true)
    return true
end

function LayoutBridge:EndDesignLayout(closeEditor, commit)
    if not self.designLayoutProjection and not self.raidLayout and not self.battlegroundLayout then return false end
    if closeEditor and YUI.Layout and YUI.Layout:IsEditing() then
        YUI.Layout:CloseEditMode()
        if not self.designLayoutProjection and not self.raidLayout and not self.battlegroundLayout then return true end
    end
    local scene = self.raidLayout or self.battlegroundLayout
    if scene then
        if commit then SyncContentScreenPositions(scene) end
        ReleaseContentLayout(scene)
        self[scene.content.slot] = nil
        return true
    end
    self.designLayoutProjection = nil
    if YHUD.View then YHUD.View:SetDesignLayoutMode(false) end
    return true
end

function LayoutBridge:UnregisterDesignProjectionGroup(groupId, frame)
    local projection = self.designProjectionGroups[groupId]
    if projection and (not frame or projection.frame == frame) then
        self:EndGroupDrag(groupId, projection.frame, true)
        local Layout = YUI.Layout
        if Layout and Layout.UnregisterFrame then
            Layout:UnregisterFrame(projection.layoutId)
        end
        projection.projection = nil
        projection.anchorNames = nil
        self.designProjectionGroups[groupId] = nil
        return true
    end
    local current = self.registeredGroups[groupId]
    if not (current and current.designProjection == true) then return false end
    if frame and current.frame ~= frame then return false end
    return self:UnregisterGroup(groupId)
end

function LayoutBridge:PrepareProfileTransition(profile)
    self:SyncAnchorProviders(profile)
    local Layout = YUI.Layout
    if not (Layout and Layout.SetAnchorTargetAvailable) then return true end
    local groups = profile and profile.groups and profile.groups.items or {}
    for groupId, current in pairs(self.registeredGroups) do
        local nextGroup = groups[groupId]
        local nextEnabled = nextGroup
            and nextGroup.enabled == true
            and SUPPORTED_LAYOUTS[nextGroup.layout] == true
        if current.enabled == true and not nextEnabled then
            local transitioned, code = Layout:SetAnchorTargetAvailable(
                current.layoutId,
                false
            )
            if not transitioned then return false, code end
            current.enabled = false
        end
    end
    return true
end

function LayoutBridge:FinalizeProfileTransition(profile)
    return self:Sync(profile)
end

function LayoutBridge:RefreshPixelAlignedPlacements(groupId)
    local Layout = YUI.Layout
    local current = groupId and self.registeredGroups[groupId]
    if current and Layout and Layout.RefreshPixelAlignedFrame then
        return Layout:RefreshPixelAlignedFrame(current.layoutId) > 0
    end
    if not (Layout and Layout.RefreshPixelAlignedFrames) then return false end
    return Layout:RefreshPixelAlignedFrames() > 0
end

function LayoutBridge:RefreshPixelAlignedPlacementsIfNeeded(groupId)
    local Layout = YUI.Layout
    local current = groupId and self.registeredGroups[groupId]
    if current and Layout and Layout.RefreshPixelAlignedFrameIfNeeded then
        local visited, applied, unavailable =
            Layout:RefreshPixelAlignedFrameIfNeeded(current.layoutId)
        return tonumber(visited) or 0,
            tonumber(applied) or 0,
            tonumber(unavailable) or 0,
            false
    end

    if current and Layout and Layout.RefreshPixelAlignedFrame then
        local refreshed = tonumber(
            Layout:RefreshPixelAlignedFrame(current.layoutId)
        ) or 0
        return refreshed, refreshed, refreshed, false
    end
    if not (Layout and Layout.RefreshPixelAlignedFrames) then
        return 0, 0, 1, true
    end
    local refreshed = tonumber(Layout:RefreshPixelAlignedFrames()) or 0
    return refreshed, refreshed, refreshed, true
end

function LayoutBridge:UnregisterGroup(groupId, keepProjection)
    local projection = self.designProjectionGroups[groupId]
    if projection and not keepProjection then
        self:UnregisterDesignProjectionGroup(groupId, projection.frame)
    end
    local current = self.registeredGroups[groupId]
    if not current then return false end
    if YUI.Layout and YUI.Layout.UnregisterFrame then
        YUI.Layout:UnregisterFrame(current.layoutId)
    end
    self.registeredGroups[groupId] = nil
    self.registered = next(self.registeredGroups) ~= nil
    return true
end

function LayoutBridge:Sync(profile)
    -- 设计器切方案也会调用 Sync。停用后保留的实战框体不能再次注册或写入位置。
    if YHUD.IsClassMonitorEnabled and YHUD:IsClassMonitorEnabled() == false then return false end
    local Layout = YUI.Layout
    local View = YHUD.View
    if not (Layout and Layout.RegisterFrame and View and View.GetGroupFrames) then
        return false
    end
    profile = profile or (YHUD.GetConfigProfile and YHUD:GetConfigProfile())
    if type(profile) ~= "table" then return false end

    -- Sync can receive the Designer's viewed specialization when opening the
    -- position editor. Only the actual View owns runtime target availability.
    self:SyncAnchorProviders(type(View.profile) == "table" and View.profile or profile)
    self:ApplyProfilePlacements(profile)

    local frames = View:GetGroupFrames({}, true)
    local groups = profile.groups and profile.groups.items or {}
    local desired = {}
    for groupId, frame in pairs(frames) do
        local group = groups[groupId]
        if group
            and group.enabled ~= true
            and SUPPORTED_LAYOUTS[group.layout] == true then
            desired[groupId] = true
            self:RegisterGroup(groupId, group, frame)
        end
    end
    for groupId, frame in pairs(frames) do
        local group = groups[groupId]
        if group
            and group.enabled == true
            and SUPPORTED_LAYOUTS[group.layout] == true then
            desired[groupId] = true
            self:RegisterGroup(groupId, group, frame)
        end
    end

    local stale = {}
    for groupId in pairs(self.registeredGroups) do
        if not desired[groupId] then
            stale[#stale + 1] = groupId
        end
    end
    for index = 1, #stale do
        self:UnregisterGroup(stale[index])
    end
    self.registered = next(self.registeredGroups) ~= nil
    if YHUD.RaidSettings and View.profile == profile then
        self:SyncRaidAnchors(GetLayoutProfileOwner(profile))
    end
    return self.registered
end

function LayoutBridge:Register()
    return self:Sync()
end

function LayoutBridge:Open(source)
    local Layout = YUI.Layout
    if not (Layout and Layout.OpenEditMode) then return false end
    local opened = Layout:OpenEditMode(source or "yhud-settings")
    local group = self.raidLayout and self.raidLayout.groups[YHUD.DesignerUI.raidKind]
    if self.battlegroundLayout then
        if not opened then self:EndDesignLayout(false, false); return false end
        group = self.battlegroundLayout.groups.info
    end
    if opened and group and Layout.SelectFrame then Layout:SelectFrame(group.layoutId, false) end
    return opened
end

function LayoutBridge:CommitGroupPosition(groupId, sourceFrame)
    local Layout = YUI.Layout
    local projection = self.designProjectionGroups[groupId]
    local current = projection and projection.frame == sourceFrame and projection
        or self.registeredGroups[groupId]
    if not (current and Layout and Layout.CommitFramePosition) then
        return false
    end
    local committed = Layout:CommitFramePosition(
        current.layoutId,
        sourceFrame or current.frame,
        "frame-drag"
    )
    if committed and projection and projection.frame == sourceFrame
        and Layout.GetPlacement then
        local placement = Layout:GetPlacement(current.layoutId)
        if placement then
            RefreshProjectionPlacement(self, groupId, placement)
        end
    end
    return committed
end

function LayoutBridge:ResetGroupPosition(groupId, group)
    local Layout = YUI.Layout
    local current = self.registeredGroups[groupId]
    if not current then
        local View = YHUD.View
        local frame = View and View.GetGroupFrame
            and View:GetGroupFrame(groupId)
        if not group then
            local profile = View and View.profile
            group = profile and profile.groups
                and profile.groups.items[groupId]
        end
        if frame and group then
            self:RegisterGroup(groupId, group, frame)
            current = self.registeredGroups[groupId]
        end
    end
    if not (current and Layout and Layout.ResetFrame) then
        return false
    end
    return Layout:ResetFrame(current.layoutId, "reset")
end

function LayoutBridge:CapturePlacements(profile)
    local Layout = YUI.Layout
    if not (Layout and Layout.GetPlacement) then return {} end
    local snapshot = {}
    profile = profile or (YHUD.GetConfigProfile and YHUD:GetConfigProfile())
    local groups = profile and profile.groups and profile.groups.items or {}
    for groupId, group in pairs(groups) do
        local current = self.registeredGroups[groupId]
        local layoutId = current and current.layoutId or GetLayoutId(groupId)
        local savedPlacement = current and current.storage and current.storage.value
            or (Layout._private
            and Layout._private.GetSavedPlacement
            and Layout._private.GetSavedPlacement(layoutId))
        local placement = current
            and Layout:GetPlacement(layoutId)
            or savedPlacement
            or (profile.layout and profile.layout.placements and profile.layout.placements[groupId])
            or BuildDefaultPlacement(group)
        snapshot[groupId] = {
            layoutId = layoutId,
            hasSavedPlacement = savedPlacement ~= nil,
            placement = placement,
        }
    end
    return snapshot
end

function LayoutBridge:HasPlacementChanges(snapshot)
    local Layout = YUI.Layout
    if type(snapshot) ~= "table"
        or not (Layout and Layout.GetPlacement) then
        return false
    end
    for groupId, saved in pairs(snapshot) do
        local current = self.registeredGroups[groupId]
        if current and current.layoutId == saved.layoutId then
            local placement = Layout:GetPlacement(current.layoutId)
            if not ValuesEqual(placement, saved.placement) then return true end
        end
    end
    return false
end

function LayoutBridge:RestorePlacements(snapshot, profile)
    local Layout = YUI.Layout
    if type(snapshot) ~= "table"
        or not (Layout and Layout.SetPlacement) then
        return false
    end
    local restored = false
    local restoredPlacements = {}
    for groupId, saved in pairs(snapshot) do
        local current = self.registeredGroups[groupId]
        local private = Layout._private
        local temporary = type(saved.layoutId) == "string"
            and saved.layoutId:sub(1, #PROJECTION_LAYOUT_PREFIX) == PROJECTION_LAYOUT_PREFIX
        if type(saved.placement) == "table" then
            restoredPlacements[groupId] = saved.placement
            if current and current.storage and current.layoutId == saved.layoutId then
                restored = Layout:SetPlacement(current.layoutId, saved.placement, true) == true or restored
            elseif not temporary and private and private.SavePlacement then
                private.SavePlacement(
                    saved.layoutId,
                    saved.hasSavedPlacement and saved.placement or nil
                )
                restored = true
            end
            if current and not current.storage and current.layoutId == saved.layoutId then
                local entry = Layout.frames and Layout.frames[current.layoutId]
                if private and private.ApplyPlacement and entry then
                    private.ApplyPlacement(entry, saved.placement, true, { replaceRequest = true })
                    restored = true
                else
                    local applied = Layout:SetPlacement(
                        current.layoutId,
                        saved.placement,
                        true
                    )
                    if applied and not saved.hasSavedPlacement
                        and private and private.SavePlacement then
                        private.SavePlacement(current.layoutId, nil)
                    end
                    restored = applied == true or restored
                end
            end
        end
    end
    local private = Layout._private
    if private and private.SavePlacement then
        for groupId, current in pairs(self.registeredGroups) do
            if not snapshot[groupId] and not current.storage then
                private.SavePlacement(current.layoutId, nil)
                restored = true
            end
        end
    end
    self.appliedPlacements = YHUD:CopyValue(restoredPlacements)
    self.appliedPlacementOwner = GetLayoutProfileOwner(profile or GetDisplayedProfile())
    return restored
end

function LayoutBridge:Unregister(classOnly)
    if not classOnly then
        self:EndGlobalLayout()
        self:EndDesignLayout(true)
        ReleaseContentLayout(self.raidRuntime)
        self.raidRuntime = nil
        self:SyncBattlegroundAnchors(nil)
        local projectionIds = {}
        for groupId in pairs(self.designProjectionGroups) do projectionIds[#projectionIds + 1] = groupId end
        for _, groupId in ipairs(projectionIds) do self:UnregisterDesignProjectionGroup(groupId) end
    end
    self:SyncAnchorProviders(nil)
    local groupIds = {}
    for groupId in pairs(self.registeredGroups) do
        groupIds[#groupIds + 1] = groupId
    end
    for index = 1, #groupIds do
        self:UnregisterGroup(groupIds[index], classOnly)
    end
    self.registered = false
    self.appliedPlacements = nil
    self.appliedPlacementOwner = nil
end
