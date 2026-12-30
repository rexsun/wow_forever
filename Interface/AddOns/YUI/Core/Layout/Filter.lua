-------------------------------------------------------------------------------
-- YUI | Layout edit mode - mover visibility filter
-------------------------------------------------------------------------------
local _, YUI = ...
if not YUI or not YUI.Layout or not YUI.Layout._private then return end

local Layout = YUI.Layout
local P = Layout._private
local GUI2 = P.GUI2
local UIParent = P.UIParent
local L = P.L
local ResolveSpecValue = P.ResolveSpecValue
local ResolveEntryFrame = P.ResolveEntryFrame
local SafeCall = P.SafeCall
local ipairs = P.ipairs
local pairs = P.pairs
local type = P.type
local tostring = P.tostring
local FILTER_PANEL_WIDTH = 324

local CATEGORY_ORDER = {
    "actionbar",
    "monitor",
    "combat",
    "communication",
    "map",
    "information",
    "other",
}

local CATEGORY_LABEL_KEYS = {
    actionbar = "layout.filter.category.actionbar",
    monitor = "layout.filter.category.monitor",
    combat = "layout.filter.category.combat",
    communication = "layout.filter.category.communication",
    map = "layout.filter.category.map",
    information = "layout.filter.category.information",
    other = "layout.filter.category.other",
}

local FILTER_GROUP_ORDER = {
    "actionbar",
    "monitor.cooldown",
    "monitor.raid",
    "monitor.battleground",
    "monitor.skyriding",
    "combat",
    "communication",
    "map",
    "information",
    "other",
}

local FILTER_GROUP_CATEGORY = {
    actionbar = "actionbar",
    ["monitor.cooldown"] = "monitor",
    ["monitor.raid"] = "monitor",
    ["monitor.battleground"] = "monitor",
    ["monitor.skyriding"] = "monitor",
    combat = "combat",
    communication = "communication",
    map = "map",
    information = "information",
    other = "other",
}

local FILTER_GROUP_LABEL_KEYS = {
    actionbar = "layout.filter.group.actionbar",
    ["monitor.cooldown"] = "layout.filter.group.cooldown",
    ["monitor.raid"] = "layout.filter.group.raid",
    ["monitor.battleground"] = "layout.filter.group.battleground",
    ["monitor.skyriding"] = "layout.filter.group.skyriding",
    combat = "layout.filter.group.combat",
    communication = "layout.filter.group.communication",
    map = "layout.filter.group.map",
    information = "layout.filter.group.information",
    other = "layout.filter.group.other",
}

-- 普通状态用暗底和同色细边。副本、战场的高框标题靠上，避开常驻监控的中心。
local GROUP_STYLES = {
    actionbar = { border = { .39, .63, .90, 1 }, fill = { .045, .13, .25, .64 } },
    ["monitor.cooldown"] = { border = { .31, .77, .78, 1 }, fill = { .025, .18, .20, .65 } },
    ["monitor.raid"] = { border = { .88, .63, .34, 1 }, fill = { .24, .15, .06, .66 }, header = true },
    ["monitor.battleground"] = { border = { .70, .57, .87, 1 }, fill = { .16, .10, .24, .66 }, header = true },
    combat = { border = { .42, .73, .56, 1 }, fill = { .055, .17, .115, .64 } },
    other = { border = { .49, .60, .71, 1 }, fill = { .075, .105, .15, .64 } },
}

function P.GetMoverGroupStyle(key)
    return GROUP_STYLES[key] or GROUP_STYLES.other
end

local function StartsWith(value, prefix)
    return type(value) == "string" and value:sub(1, #prefix) == prefix
end

local function AppendMenuGroup(menu, group, labelKey)
    if not group then return end
    menu[#menu + 1] = { text = L(labelKey), groupHeader = true, disabled = true }
    for _, option in ipairs(group) do menu[#menu + 1] = option end
end

local function AppendMenuCategories(menu, groups)
    for _, category in ipairs(CATEGORY_ORDER) do
        AppendMenuGroup(menu, groups[category], CATEGORY_LABEL_KEYS[category])
    end
    return menu
end

function Layout:ResolveEditMoverCategory(entry)
    if type(entry) == "string" then entry = self.frames[entry] end
    if not entry then return "other" end
    local explicit = ResolveSpecValue(entry, "editModeCategory", nil)
    if CATEGORY_LABEL_KEYS[explicit] then return explicit end
    local group = ResolveSpecValue(entry, "editModeFilterGroup", nil)
    if FILTER_GROUP_CATEGORY[group] then return FILTER_GROUP_CATEGORY[group] end

    local id = tostring(entry.id or "")
    if StartsWith(id, "yactionbar.") then return "actionbar" end
    if StartsWith(id, "yhud.") then return "monitor" end
    if StartsWith(id, "yui.component.class_extra_monitor.")
        or StartsWith(id, "yui.component.focusHelper.")
        or StartsWith(id, "yui.component.mythicPlusTools.")
        or StartsWith(id, "yui.component.combat_enhancement.") then
        return "combat"
    end
    if StartsWith(id, "ychat.")
        or StartsWith(id, "yui.component.chatbar") then
        return "communication"
    end
    if StartsWith(id, "yui.product.ymap.") then return "map" end
    if StartsWith(id, "ybar.") then return "information" end
    return "other"
end

function Layout:GetEditMoverTitle(entry)
    if type(entry) == "string" then entry = self.frames[entry] end
    if not entry then return "" end
    local title = ResolveSpecValue(entry, "title", nil)
    return type(title) == "string" and title ~= "" and title
        or tostring(entry.id)
end

-- Only the expanded menu needs the registry. Keep registration, label lookup,
-- dragging and the public flat list of declared targets independent of it.
function P.BuildAnchorTargetMenu(source, options)
    if not source or ResolveSpecValue(source, "strictAnchorTargets", false) == true then return options end
    local seen = P.GetBlockedAnchorNames(source)
    local declared, groups = {}, {}
    for _, option in ipairs(options) do declared[option.value] = option end

    local function Add(category, name, entry)
        if seen[name] then return end
        seen[name] = true
        local option = declared[name]
        if not option then
            local title = entry and Layout:GetEditMoverTitle(entry) or P.AnchorTargetDisplayText(name)
            option = { text = title, value = name }
        end
        option.searchKeywords = entry and (name .. " " .. entry.id) or name
        local group = groups[category] or {}
        groups[category] = group
        group[#group + 1] = option
    end

    Add("common", "UIParent")
    Add("common", "ChatFrame1")
    for _, name in ipairs(P.GetBuiltinAnchorTargetValues()) do Add("common", name) end
    -- Keep registration order within each category (e.g. action bars 1..12).
    for _, id in ipairs(Layout.order) do
        local entry = Layout.frames[id]
        local name = entry and entry.nameIndexName
        if name and entry.spec and entry.spec.editAnchorScope
            and entry.spec.editAnchorScope ~= source.spec.editAnchorScope then seen[name] = true end
        if name and not seen[name] and entry ~= source and entry.frame ~= source.frame
            and (declared[name] or (P.IsAnchorTargetAvailable(entry) and P.CanListAnchorFrame(entry.frame, name))) then
            Add(Layout:ResolveEditMoverCategory(entry), name, entry)
        end
    end
    -- Explicit, late and saved names can still be valid without a live mover.
    for _, option in ipairs(options) do
        local name = option.value
        if not seen[name] then Add("other", name) end
    end

    local menu = {}
    AppendMenuGroup(menu, groups.common, "layout.anchor_target.common")
    return AppendMenuCategories(menu, groups)
end

function Layout:ResolveEditMoverFilterGroup(entry)
    if type(entry) == "string" then entry = self.frames[entry] end
    if not entry then return "other" end
    local explicit = ResolveSpecValue(entry, "editModeFilterGroup", nil)
    if FILTER_GROUP_CATEGORY[explicit] then return explicit end
    local category = self:ResolveEditMoverCategory(entry)
    if category == "monitor" then
        return tostring(entry.id) == "yhud.skyriding"
            and "monitor.skyriding" or "monitor.cooldown"
    end
    return FILTER_GROUP_CATEGORY[category] and category or "other"
end

function Layout:GetEditMoverFilterGroupTitle(groupKey)
    return L(FILTER_GROUP_LABEL_KEYS[groupKey]
        or FILTER_GROUP_LABEL_KEYS.other)
end

-- 按注册 ID 识别主框，避免连带展开聊天提示、地图抽屉等附件。
local CORE_MOVERS = {
    ["yactionbar.main"] = true, ["yactionbar.pet"] = true,
    ["ychat.main"] = true, ["yui.product.ymap.minimap"] = true,
    ["yui.native.playerAuras.buffs"] = true, ["yui.native.playerAuras.debuffs"] = true,
}

-- 定位入口还要显示本次要编辑的对象。只匹配所属框体，不展开整个筛选分类。
local TARGET_SOURCE = {
    ["yactionbar.questItems"] = "quest-items",
    ["yui.component.focusHelper.interruptBar"] = "FocusHelper",
    ["yui.component.combat_enhancement.cast_sequence"] = "CombatEnhancement",
    ["yui.component.combat_enhancement.combat_timer"] = "CombatEnhancement",
}

function Layout:GetEditMoverDefaultVisible(entry)
    if type(entry) == "string" then entry = self.frames[entry] end
    if not entry then return false end
    if self.moverScope == "all" then return true end
    local explicit = ResolveSpecValue(entry, "editModeDefaultVisible", nil)
    if explicit ~= nil or self.moverScope ~= "core" then return explicit ~= false end
    local id = entry.id
    local source = self.editSource
    if source and (TARGET_SOURCE[id] == source
        or (source == "yhud-content" and StartsWith(id, "yui.product.yhud.projection."))
        or (source == "ybar" and StartsWith(id, "ybar."))) then return true end
    return CORE_MOVERS[id] == true or id:match("^yactionbar%.bar%d+$") ~= nil
        or StartsWith(id, "yunitframes.") or self:ResolveEditMoverFilterGroup(entry) == "monitor.cooldown"
end

-- 搜索可以临时打开未勾选项，分类「只看」也能直接访问核心范围之外的整组。
function Layout:IsMoverInView(entry)
    if self.soloMoverId and self.soloMoverId ~= entry.id then return false end
    if self.revealedMover == entry then return true end
    if self.hiddenMoverOverlayIds and self.hiddenMoverOverlayIds[entry.id] then return false end
    if self.quickMoverMatches then return self.quickMoverMatches[entry.id] == entry end
    return self:IsEditMoverVisible(entry)
end

function Layout:ResetEditMoverFilter()
    self.quickMoverFilter, self.quickMoverMatches, self.moverFilterChanged = nil, nil, nil
    self.moverOnlyGroup, self.moverGroupChoices = nil, nil
    local values = self.editMoverVisibility or {}
    for _, id in ipairs(self.order or {}) do
        local entry = self.frames[id]
        if entry then values[id] = self:GetEditMoverDefaultVisible(entry) end
    end
    self.editMoverVisibility = values
    return values
end

function Layout:IsEditMoverVisible(entry)
    if type(entry) == "string" then entry = self.frames[entry] end
    if not entry then return false end
    local values = self.editMoverVisibility
    if type(values) == "table" and values[entry.id] ~= nil then
        return values[entry.id] == true
    end
    return self:GetEditMoverDefaultVisible(entry)
end

-- 只看当前保留原来的勾选范围与手动隐藏记录。
function Layout:SetMoverSolo(id)
    if self.soloMoverId == id then return end
    self.soloMoverId = id
    if self.focusMovers then self:RefreshControlPanel() end
    local button = self.moverPanelWidgets and self.moverPanelWidgets.solo
    if button then button:SetText(L(id and "layout.find.restore" or "layout.find.solo")) end
    if not self.editing or P.InCombat() then return end
    if id and not self.focusMovers then
        for _, entry in ipairs(self.editSessionEntries) do
            if entry.id ~= id and entry.overlay and entry.overlay:IsShown() then entry.overlay:Hide() end
        end
    else
        self:RefreshOverlays()
    end
    self:RefreshAnchorLine()
end

local function SetPreviewVisible(entry, visible)
    if Layout.focusMovers then Layout:UpdateOverlay(entry); return end
    local spec = entry.spec
    if Layout.hiddenMoverOverlayIds and Layout.hiddenMoverOverlayIds[entry.id]
        and spec.onHideEditModePreview then
        local callback = spec.onHideEditModePreview
        if visible then callback = spec.onEnterEditMode end
        if type(callback) == "function" then
            SafeCall("Layout:preview:" .. entry.id, callback, entry.frame, entry, Layout)
        end
    end
    if not Layout:IsEditMoverVisible(entry) and type(spec.onEditModeFilterChanged) == "function" then
        SafeCall("Layout:reveal:" .. entry.id, spec.onEditModeFilterChanged, entry.frame, visible, entry, Layout)
    end
    Layout:UpdateOverlay(entry)
end

function Layout:EndMoverReveal()
    local entry = self.revealedMover
    self.revealedMover = nil
    if entry and self.editing and self.editSessionEntrySet[entry.id] == entry and not P.InCombat() then
        SetPreviewVisible(entry, false)
    end
end

function Layout:RestoreHiddenMovers()
    local hidden = self.hiddenMoverOverlayIds
    if not self.editing or not hidden or P.InCombat() then return end
    if self.soloMoverId then self:SetMoverSolo(nil) end
    if self.revealedMover then self:HideMoverPanel() end
    self.hiddenMoverOverlayIds = nil
    for id in pairs(hidden) do
        local entry = self.editSessionEntrySet[id]
        if entry then
            local spec = entry.spec
            if not self.focusMovers and spec.onHideEditModePreview and type(spec.onEnterEditMode) == "function" then
                SafeCall("Layout:restore:" .. id, spec.onEnterEditMode, entry.frame, entry, self)
            end
            self:UpdateOverlay(entry)
        end
    end
    if self.moverFilterPanel then self.moverFilterPanel.restoreHidden:Hide() end
    self:RefreshOverlayVisuals()
    if self.quickMoverFilter then
        self:SetQuickMoverFilter(self.quickMoverFilter)
    elseif self.moverFilterPanel and self.moverFilterPanel:IsShown() then
        self:RefreshMoverFilterPanel()
    end
    self:RefreshControlPanel()
end

local function IsHidden(entry)
    if Layout.focusMovers then return not Layout:IsMoverInView(entry) end
    return (Layout.hiddenMoverOverlayIds and Layout.hiddenMoverOverlayIds[entry.id])
        or (Layout.quickMoverMatches and Layout.quickMoverMatches[entry.id] ~= entry)
        or not Layout:IsEditMoverVisible(entry)
end

local function ChooseMover(id, option)
    local entry = Layout.editSessionEntrySet and Layout.editSessionEntrySet[id]
    if not Layout.editing or not entry or entry.nameIndexOrder ~= option.serial
        or Layout.anchorPickerEntryId or Layout.pendingAnchorSourceId or P.InCombat() then return end
    if (Layout.revealedMover or Layout.soloMoverId) and Layout.moverPanelEntryId ~= id then
        Layout:HideMoverPanel()
    end
    if IsHidden(entry) and Layout.revealedMover ~= entry then
        Layout.revealedMover = entry
        SetPreviewVisible(entry, true)
    end
    if not entry.overlay or not entry.overlay:IsShown() then
        Layout:EndMoverReveal()
        return
    end
    Layout:SelectFrame(id, true)
end

local function ClearLocator()
    Layout:LocateMover(nil)
end

local function FinderOption(entry, hidden)
    local id = entry.id
    local text = Layout:GetEditMoverTitle(entry)
    if hidden then text = text .. "  ·  " .. L("layout.find.hidden") end
    return {
        text = text, value = id, serial = entry.nameIndexOrder,
        searchKeywords = id .. " " .. (entry.nameIndexName or "") .. " "
            .. Layout:GetEditMoverFilterGroupTitle(Layout:ResolveEditMoverFilterGroup(entry)),
        onEnter = function() Layout:LocateMover(id) end,
        onLeave = ClearLocator,
    }
end

function Layout:CloseMoverFinder()
    local dropdown = GUI2 and GUI2.DropdownFrame
    local owner = dropdown and dropdown.anchor
    if owner and (owner.yuiLayoutOverlay or (self.controlPanel and owner == self.controlPanel.findButton)) then
        GUI2:CloseDropdown(false)
    end
    if self.locatedMoverId then ClearLocator() end
end

-- Hit-test once on Shift+click, never on cursor movement or during dragging.
function Layout:ShowMoverFinder(owner, underMouse)
    if not self.editing or P.InCombat() or self.anchorPickerEntryId or self.pendingAnchorSourceId then return false end
    self:HideMoverFilterPanel()
    local groups, rows = {}, {}
    for _, entry in ipairs(self.editSessionEntries) do
        if self.editSessionEntrySet[entry.id] == entry then
            local overlay = entry.overlay
            local shown = overlay and overlay:IsShown()
            if underMouse then
                if shown and (overlay == owner or overlay:IsMouseOver()) then
                    rows[#rows + 1] = FinderOption(entry, false)
                end
            else
                local hidden = IsHidden(entry)
                if shown or hidden or self.soloMoverId then
                    local category = self:ResolveEditMoverCategory(entry)
                    local compact = overlay and P.IsCompactMover(overlay.yuiLayoutWidth, overlay.yuiLayoutHeight)
                    local key = compact and "compact" or category
                    local group = groups[key] or {}
                    groups[key] = group
                    local option = FinderOption(entry, hidden and not shown)
                    if compact then
                        option.searchKeywords = option.searchKeywords .. " " .. L(CATEGORY_LABEL_KEYS[category])
                    end
                    group[#group + 1] = option
                end
            end
        end
    end
    local search
    if underMouse then
        if #rows < 2 then return false end
    else
        AppendMenuGroup(rows, groups.compact, "layout.find.compact")
        AppendMenuCategories(rows, groups)
        if #rows == 0 then rows[1] = { text = L("layout.find.empty"), disabled = true } end
        search = { searchPlaceholder = L("layout.find.search"), emptyText = L("layout.find.empty") }
    end
    GUI2:OpenDropdown(owner, rows, ChooseMover, self.selectedId, 288, search)
    return true
end

local function ApplyEntryVisibility(entry, visible)
    if not entry then return false end
    local id = entry.id
    visible = visible == true
    Layout.editMoverVisibility = Layout.editMoverVisibility or {}
    if Layout:IsEditMoverVisible(entry) == visible then return false end
    if Layout.revealedMover == entry then Layout:HideMoverPanel(id) end
    Layout.editMoverVisibility[id] = visible

    if not visible and Layout.selectedId == id then
        Layout.selectedId = nil
        Layout:HideMoverPanel(id)
    end
    if not Layout.focusMovers and type(entry.spec.onEditModeFilterChanged) == "function" then
        SafeCall(
            "Layout:onEditModeFilterChanged:" .. tostring(id),
            entry.spec.onEditModeFilterChanged,
            ResolveEntryFrame(entry),
            visible,
            entry,
            Layout
        )
    end
    -- 退出快筛时统一按最终范围刷新，避免短暂打开旧选择的预览。
    if not Layout.quickMoverMatches then Layout:UpdateOverlay(entry) end
    return true
end

local function RefreshFilterProjection()
    if Layout.moverFilterPanel and Layout.moverFilterPanel:IsShown() then
        Layout:RefreshMoverFilterPanel()
    elseif Layout.moverFilterChanged then
        Layout.moverFilterChanged = false
        for _, entry in ipairs(Layout.editSessionEntries) do
            if Layout.editSessionEntrySet[entry.id] == entry
                and Layout:IsEditMoverVisible(entry) ~= Layout:GetEditMoverDefaultVisible(entry) then
                Layout.moverFilterChanged = true
                break
            end
        end
    end
    Layout:RefreshOverlayVisuals()
    Layout:RefreshControlPanel()
    Layout:RefreshSettingsPanel()
    Layout:RefreshAnchorLine()
end

function Layout:SetEditMoverVisible(id, visible)
    local entry = id and self.frames[id]
    if not (self.editing and entry) then return false end
    if not ApplyEntryVisibility(entry, visible) then return false end
    self.moverFilterChanged = true
    if self.quickMoverMatches then self:SetQuickMoverFilter(nil); return true end
    RefreshFilterProjection()
    return true
end

function Layout:IsEditMoverGroupVisible(groupKey)
    if self.moverOnlyGroup and self.moverOnlyGroup ~= groupKey then return false end
    local found = false
    for _, entry in ipairs(self.editSessionEntries or {}) do
        if self.editSessionEntrySet
            and self.editSessionEntrySet[entry.id] == entry
            and self:ResolveEditMoverFilterGroup(entry) == groupKey then
            found = true
            if self.moverOnlyGroup and self.focusMovers then return true end
            if not self:IsEditMoverVisible(entry) then return false end
        end
    end
    return found
end

-- nil 表示整列。只看期间左侧展示当前范围，继续勾选就以它为起点。
local function SetGroupSelection(groupKey, visible)
    local self = Layout
    if not self.editing or P.InCombat() or self.anchorPickerEntryId or self.pendingAnchorSourceId then return false end
    if not groupKey and visible and self.focusMovers and not self.hiddenMoverOverlayIds then
        self:SetMoverScope("all")
        return true
    end
    local only = self.moverOnlyGroup
    local choices = self.moverGroupChoices or {}
    if not groupKey or only then
        for _, key in ipairs(FILTER_GROUP_ORDER) do
            if not groupKey then choices[key] = visible
            elseif self.focusMovers or key ~= only then choices[key] = key == only end
        end
    end
    if groupKey then choices[groupKey] = visible end
    self.moverGroupChoices = choices
    local changed = false
    for _, entry in ipairs(self.editSessionEntries or {}) do
        if self.editSessionEntrySet[entry.id] == entry then
            local key = self:ResolveEditMoverFilterGroup(entry)
            if (not groupKey or key == groupKey or only) and choices[key] ~= nil then
                changed = ApplyEntryVisibility(entry, choices[key]) or changed
            end
        end
    end
    if not changed and not self.quickMoverMatches then return false end
    self.moverFilterChanged = true
    if self.quickMoverMatches then self:SetQuickMoverFilter(nil); return true end
    RefreshFilterProjection()
    return true
end

function Layout:SetEditMoverGroupVisible(groupKey, visible)
    if not FILTER_GROUP_CATEGORY[groupKey] then return false end
    return SetGroupSelection(groupKey, visible == true)
end

-- 编辑期间才可用的框体跟随分类选择。尺寸和重叠保持点击时的快照。
function P.ApplyMoverGroupChoice(entry)
    local key = Layout:ResolveEditMoverFilterGroup(entry)
    local choices = Layout.moverGroupChoices
    if choices and choices[key] ~= nil then Layout.editMoverVisibility[entry.id] = choices[key] end
    if Layout.moverOnlyGroup and not Layout.quickMoverFilter then
        local match = key == Layout.moverOnlyGroup and (Layout.focusMovers or Layout:IsEditMoverVisible(entry))
        Layout.quickMoverMatches[entry.id] = match and entry or nil
    end
end

function P.MoverFilterMembershipChanged(removed)
    local only = Layout.moverOnlyGroup
    if removed and only and Layout:ResolveEditMoverFilterGroup(removed) == only then
        -- 只看的最后一项离开时，即使菜单已经收起也要退回原选择。
        local found = false
        for _, entry in pairs(Layout.editSessionEntrySet) do
            if Layout:ResolveEditMoverFilterGroup(entry) == only then found = true; break end
        end
        if not found then Layout:SetQuickMoverFilter(nil); return end
    end
    if Layout.moverFilterPanel and Layout.moverFilterPanel:IsShown() then
        Layout:RefreshMoverFilterPanel()
        Layout:RefreshControlPanel()
    end
end

function Layout:CollectEditMoverGroups()
    local byCategory = {}
    for index = 1, #CATEGORY_ORDER do
        byCategory[CATEGORY_ORDER[index]] = {}
    end
    local descriptors = {}
    for index = 1, #FILTER_GROUP_ORDER do
        local groupKey = FILTER_GROUP_ORDER[index]
        local category = FILTER_GROUP_CATEGORY[groupKey]
        local descriptor = {
            key = groupKey,
            category = category,
            entries = {},
        }
        descriptors[groupKey] = descriptor
        byCategory[category][#byCategory[category] + 1] = descriptor
    end
    for _, entry in ipairs(self.editSessionEntries or {}) do
        if self.editSessionEntrySet
            and self.editSessionEntrySet[entry.id] == entry then
            local groupKey = self:ResolveEditMoverFilterGroup(entry)
            local descriptor = descriptors[groupKey] or descriptors.other
            descriptor.entries[#descriptor.entries + 1] = entry
        end
    end
    for category, groups in pairs(byCategory) do
        for index = #groups, 1, -1 do
            if #groups[index].entries == 0 then
                table.remove(groups, index)
            end
        end
    end
    return byCategory
end

-- 重叠按点击时可见的框体取样，移动中保留结果，避免刚拖开就失去把手。
local function QuickMatches(mode)
    local matches, rects = {}, {}
    if FILTER_GROUP_CATEGORY[mode] then
        for _, entry in ipairs(Layout.editSessionEntries) do
            if Layout.editSessionEntrySet[entry.id] == entry and Layout:ResolveEditMoverFilterGroup(entry) == mode
                and (Layout.focusMovers or Layout:IsEditMoverVisible(entry)) then
                matches[entry.id] = entry
            end
        end
        return matches
    end
    for _, entry in ipairs(Layout.editSessionEntries or {}) do
        local overlay = entry.overlay
        if Layout.editSessionEntrySet[entry.id] == entry and overlay and overlay:IsShown() then
            if mode == "overlap" then
                local left, top = overlay:GetLeft(), overlay:GetTop()
                if left and top then
                    rects[#rects+1] = { left = left, right = overlay:GetRight(),
                        top = top, bottom = overlay:GetBottom(), entry = entry }
                end
            elseif mode == "small" then
                if P.IsCompactMover(overlay.yuiLayoutWidth, overlay.yuiLayoutHeight) then matches[entry.id] = entry end
            end
        end
    end
    if mode == "overlap" then
        table.sort(rects, function(a,b) return a.left < b.left end)
        for i, a in ipairs(rects) do
            for j = i+1, #rects do
                local b = rects[j]
                if b.left >= a.right then break end
                if a.bottom < b.top and b.bottom < a.top then
                    matches[a.entry.id], matches[b.entry.id] = a.entry, b.entry
                end
            end
        end
    end
    return matches
end

function Layout:SetQuickMoverFilter(mode)
    if not self.editing or P.InCombat() or self.anchorPickerEntryId or self.pendingAnchorSourceId then return false end
    if mode and mode ~= "overlap" and mode ~= "small" and not FILTER_GROUP_CATEGORY[mode] then return false end
    if self.soloMoverId then self:SetMoverSolo(nil) end
    if self.revealedMover and mode then self:HideMoverPanel() end
    if not mode or FILTER_GROUP_CATEGORY[mode] then
        -- 只看 A → 只看 B → 还原，始终保留最初的多选范围。
        self.moverOnlyGroup = mode ~= self.moverOnlyGroup and mode or nil
        self.quickMoverFilter = nil
        self.quickMoverMatches = self.moverOnlyGroup and QuickMatches(self.moverOnlyGroup) or nil
    else
        -- 类型只在眼前的分类范围内取样，换类型时先撤销上一次的取样。
        if self.quickMoverFilter then
            self.quickMoverMatches = self.moverOnlyGroup and QuickMatches(self.moverOnlyGroup) or nil
            if self.quickMoverFilter == mode then mode = nil else self:RefreshOverlays() end
        end
        self.quickMoverFilter = mode
        if mode then self.quickMoverMatches = QuickMatches(mode) end
    end
    self:RefreshOverlays()
    RefreshFilterProjection()
    return true
end

function Layout:SetMoverScope(scope)
    if not self.editing or P.InCombat() or self.anchorPickerEntryId or self.pendingAnchorSourceId then return end
    if scope ~= "core" and scope ~= "all" and scope ~= nil then return end
    if scope and not self.focusMovers then return end
    if self.revealedMover or self.soloMoverId then self:HideMoverPanel() end
    if self.focusMovers then
        if scope then self.hiddenMoverOverlayIds = nil end
        self.moverScope = scope or "core"
        self:ResetEditMoverFilter()
        if self.selectedId and not self:IsEditMoverVisible(self.selectedId) then
            self:HideMoverPanel(self.selectedId)
            self.selectedId = nil
        end
    else
        self.quickMoverFilter, self.quickMoverMatches, self.moverFilterChanged = nil, nil, nil
        self.moverOnlyGroup, self.moverGroupChoices = nil, nil
        for _, entry in ipairs(self.editSessionEntries or {}) do
            if self.editSessionEntrySet[entry.id] == entry then
                ApplyEntryVisibility(entry, self:GetEditMoverDefaultVisible(entry))
            end
        end
    end
    self:RefreshOverlays()
    RefreshFilterProjection()
end

local function ResetFilters()
    Layout:SetMoverScope(nil)
end

local function EnsureFilterPanel()
    if Layout.moverFilterPanel then return Layout.moverFilterPanel end
    local panel = GUI2:CreatePanel(UIParent, {
        name = "YUI_LayoutMoverFilterPanel", width = FILTER_PANEL_WIDTH, height = 360,
        surface = "color.surface.popup", border = "color.border.default", shadow = true,
    })
    panel.yuiLayoutInternal = true
    panel:SetFrameStrata(P.MOVER_PANEL_STRATA)
    panel:SetFrameLevel(P.MOVER_PANEL_LEVELS.filter)
    panel:SetToplevel(false)
    panel:SetClampedToScreen(true)
    panel:EnableMouse(true)
    panel:Hide()

    panel.title = GUI2:CreateText(panel, L("layout.filter.title"), "font.size.md", "color.text.heading")
    panel.title:SetPoint("TOPLEFT", panel, "TOPLEFT", 12, -13)
    panel.count = GUI2:CreateText(panel, "", "font.size.md", "color.text.secondary")
    panel.count:SetPoint("LEFT", panel.title, "RIGHT", 10, 0)
    local close = GUI2.Form:CreateIconButton(panel, {
        icon = GUI2:GetSettingsIcon("x"), size = 24, onClick = function() Layout:HideMoverFilterPanel() end,
    })
    close:SetPoint("TOPRIGHT", panel, "TOPRIGHT", -8, -7)
    panel.toggleAll = GUI2.Form:CreateButton(panel, {
        width = 84, height = 24, tone = "default",
        onClick = function() SetGroupSelection(nil, panel.noneSelected) end,
    })
    panel.toggleAll:SetPoint("TOPRIGHT", panel, "TOPRIGHT", -38, -7)
    local function QuickButton(key, mode, x)
        local button = GUI2.Form:CreateButton(panel, {
            text = L(key), width = 96, height = 26, tone = "default",
            onClick = function()
                if mode or Layout.quickMoverFilter then Layout:SetQuickMoverFilter(mode or Layout.quickMoverFilter) end
            end,
        })
        button:SetPoint("TOPLEFT", panel, "TOPLEFT", x, -38)
        return button
    end
    panel.all = QuickButton("layout.filter.any", nil, 12)
    panel.small = QuickButton("layout.filter.small", "small", 114)
    panel.overlap = QuickButton("layout.filter.overlap", "overlap", 216)
    local line = GUI2:CreateTexture(panel, "color.border.subtle", FILTER_PANEL_WIDTH-24, 1)
    line:SetPoint("TOPLEFT", panel, "TOPLEFT", 12, -73)
    panel.restoreHidden = GUI2.Form:CreateButton(panel, {
        text = L("layout.find.unhide"), width = 188, height = 26, tone = "default",
        onClick = function() Layout:RestoreHiddenMovers() end,
    })
    panel.restoreHidden:SetPoint("BOTTOMLEFT", panel, "BOTTOMLEFT", 12, 10)
    panel.empty = GUI2:CreateText(panel, L("layout.find.empty"), "font.size.md", "color.text.secondary", "LEFT")
    panel.empty:SetPoint("BOTTOMLEFT", panel, "BOTTOMLEFT", 12, 16)
    panel.reset = GUI2.Form:CreateButton(panel, {
        text = L("layout.filter.reset"), width = 106, height = 26, tone = "default", onClick = ResetFilters,
    })
    panel.reset:SetPoint("BOTTOMRIGHT", panel, "BOTTOMRIGHT", -12, 10)
    panel.rows = {}
    Layout.moverFilterPanel = panel
    return panel
end

local function GroupRow(panel, key)
    if panel.rows[key] then return panel.rows[key] end
    local row = GUI2:CreateFrame(panel, { width = FILTER_PANEL_WIDTH-24, height = 28, mouse = false })
    row.check = GUI2.Form:CreateCheckbox(row, {
        label = Layout:GetEditMoverFilterGroupTitle(key), width = 180, height = 26,
        set = function(value) Layout:SetEditMoverGroupVisible(key, value) end,
    })
    local edge = P.GetMoverGroupStyle(key).border
    row.swatch = GUI2:CreateTexture(row, nil, 10, 7, "ARTWORK")
    row.swatch:SetPoint("LEFT", row, "LEFT", 0, 0)
    row.swatch:SetColorTexture(edge[1], edge[2], edge[3], 1)
    row.check:SetPoint("LEFT", row, "LEFT", 16, 0)
    row.partial = GUI2:CreateTexture(row.check.box, "color.interaction.primary", 10, 3, "OVERLAY")
    row.partial:SetPoint("CENTER")
    row.count = GUI2:CreateText(row, "", "font.size.md", "color.text.secondary", "RIGHT")
    row.count:SetPoint("RIGHT", row, "RIGHT", -78, 0)
    row.only = GUI2.Form:CreateButton(row, {
        text = L("layout.filter.only"), tone = "default", width = 66, height = 24,
        onClick = function() Layout:SetQuickMoverFilter(key) end,
    })
    row.only:SetPoint("RIGHT", row, "RIGHT", 0, 0)
    panel.rows[key] = row
    return row
end

function Layout:RefreshMoverFilterPanel()
    local panel = self.moverFilterPanel
    if not panel then return end
    local groups, mode = self:CollectEditMoverGroups(), self.quickMoverFilter
    local only = self.moverOnlyGroup
    local offset, total, shown, selected, changed = 78, 0, 0, 0, false
    for _, row in pairs(panel.rows) do row:Hide() end
    for _, category in ipairs(CATEGORY_ORDER) do
        for _, group in ipairs(groups[category]) do
            local row = GroupRow(panel, group.key)
            local checked, visible, count = 0, 0, #group.entries
            for _, entry in ipairs(group.entries) do
                local enabled = self:IsEditMoverVisible(entry)
                if enabled then checked = checked+1 end
                if entry.overlay and entry.overlay:IsShown() then visible = visible+1 end
                if enabled ~= self:GetEditMoverDefaultVisible(entry) then changed = true end
            end
            row:ClearAllPoints()
            row:SetPoint("TOPLEFT", panel, "TOPLEFT", 12, -offset)
            row.only:SetDisabled(not self.focusMovers and checked == 0 and only ~= group.key)
            if only and only ~= group.key then checked = 0
            elseif only and self.focusMovers then checked = count end
            selected = selected + checked
            row.check:SetValue(checked == count, true)
            if checked > 0 and checked < count then row.partial:Show() else row.partial:Hide() end
            row.count:SetText(visible .. "/" .. count)
            row.only:SetText(L(only == group.key and "layout.filter.restore" or "layout.filter.only"))
            row.only:SetSelected(only == group.key)
            row:Show()
            offset, total, shown = offset+30, total+count, shown+visible
        end
    end
    self.moverFilterChanged = changed
    panel.count:SetText(shown .. " / " .. total)
    panel.noneSelected = selected == 0
    panel.toggleAll:SetText(L(panel.noneSelected and "layout.filter.select_all" or "layout.filter.clear_all"))
    panel.toggleAll:SetDisabled(total == 0)
    panel.all:SetSelected(not mode)
    panel.small:SetDisabled(panel.noneSelected and mode ~= "small")
    panel.overlap:SetDisabled(panel.noneSelected and mode ~= "overlap")
    panel.small:SetSelected(mode == "small")
    panel.overlap:SetSelected(mode == "overlap")
    panel.reset:SetDisabled(not only and not mode and not changed and self.moverScope == (self.focusMovers and "core" or nil))
    local emptySelection = panel.noneSelected and total > 0
    if self.hiddenMoverOverlayIds and not emptySelection then panel.restoreHidden:Show() else panel.restoreHidden:Hide() end
    if shown == 0 and not panel.restoreHidden:IsShown() then
        panel.empty:SetText(L(emptySelection and "layout.filter.none" or "layout.find.empty"))
        panel.empty:Show()
    else
        panel.empty:Hide()
    end
    panel:SetHeight(offset+44)
    panel:ClearAllPoints()
    local owner = self.controlPanel
    if owner and owner:IsShown() then
        local below = owner:GetBottom()
        local above = UIParent:GetHeight() - owner:GetTop()
        local flip = below < panel:GetHeight()+8 and above > below
        local x = owner.filterButton:GetLeft()
        local offsetX = x and x + owner.filterButton:GetWidth()/2 - owner:GetLeft() or owner:GetWidth()/2
        panel:SetPoint(flip and "BOTTOM" or "TOP", owner, flip and "TOPLEFT" or "BOTTOMLEFT", offsetX, flip and 6 or -6)
    else
        panel:SetPoint("TOP", UIParent, "TOP", 0, -64)
    end
end

function Layout:ShowMoverFilterPanel()
    if not self.editing or P.InCombat() or self.anchorPickerEntryId or self.pendingAnchorSourceId then return false end
    self:CloseMoverFinder()
    if self.soloMoverId then self:SetMoverSolo(nil) end
    if self.revealedMover then self:HideMoverPanel() end
    local panel = EnsureFilterPanel()
    self:RefreshMoverFilterPanel()
    panel:Show()
    self:RefreshMoverBlankClickLayer()
    self:RefreshControlPanel()
    return true
end

function Layout:HideMoverFilterPanel()
    local panel = self.moverFilterPanel
    if panel and panel:IsShown() then
        panel:Hide()
        self:RefreshMoverBlankClickLayer()
        self:RefreshControlPanel()
    end
    return true
end

function Layout:ToggleMoverFilterPanel()
    if self.moverFilterPanel and self.moverFilterPanel:IsShown() then return self:HideMoverFilterPanel() end
    return self:ShowMoverFilterPanel()
end
