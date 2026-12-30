-------------------------------------------------------------------------------
-- YUI | Layout edit mode - panel
-------------------------------------------------------------------------------
local _, YUI = ...
if not YUI or not YUI.Layout or not YUI.Layout._private then return end

local Layout = YUI.Layout
local P = Layout._private
local GUI2 = P.GUI2
local CreateFrame = P.CreateFrame
local UIParent = P.UIParent
local IsShiftKeyDown = P.IsShiftKeyDown
local IsMouseButtonDown = P.IsMouseButtonDown
local GetMouseFocus = P.GetMouseFocus
local GetMouseFoci = P.GetMouseFoci
local GetTime = P.GetTime
local pairs = P.pairs
local ipairs = P.ipairs
local type = P.type
local tostring = P.tostring
local tonumber = P.tonumber
local math_abs = P.math_abs
local math_floor = P.math_floor
local math_max = P.math_max
local math_min = P.math_min
local string_gsub = P.string_gsub
local L = P.L
local Round = P.Round
local SafeCall = P.SafeCall
local ResolveEntryFrame = P.ResolveEntryFrame
local BuildAnchorTargetOptions = P.BuildAnchorTargetOptions
local ResolveBuiltinAnchorTarget = P.ResolveBuiltinAnchorTarget
local GetBuiltinAnchorPlaceholder = P.GetBuiltinAnchorPlaceholder
local IsBuiltinAnchorTarget = P.IsBuiltinAnchorTarget
local AnchorTargetDisplayText = P.AnchorTargetDisplayText
local NormalizeAnchorTargetAlias = P.NormalizeAnchorTargetAlias
local EvaluateAnchorTargetCandidate = P.EvaluateAnchorTargetCandidate
local ANCHOR_POINTS = P.ANCHOR_POINTS
local AnchorPointDisplayText = P.AnchorPointDisplayText
local CapturePlacement = P.CapturePlacement
local CaptureMoverPlacement = P.CaptureMoverPlacement or CapturePlacement
local WouldCreateAnchorCycle = P.WouldCreateAnchorCycle
local IsAnchorTargetDeclared = P.IsAnchorTargetDeclared
local GetOptions = P.GetOptions
local NormalizeGridDensity = P.NormalizeGridDensity
local SuppressNextOverlayClick = P.SuppressNextOverlayClick
local RefreshDragCoordinateInfo = P.RefreshDragCoordinateInfo
local HideDragCoordinateInfo = P.HideDragCoordinateInfo
local SetArrowDirection = P.SetArrowDirection
local MOVER_PANEL_STRATA = P.MOVER_PANEL_STRATA
local MOVER_PANEL_LEVELS = P.MOVER_PANEL_LEVELS
local MOVER_REFRESH_INTERVAL = P.MOVER_REFRESH_INTERVAL
local OFFSET_MIN = P.OFFSET_MIN
local OFFSET_MAX = P.OFFSET_MAX
local PLACEMENT_PENDING = P.PLACEMENT_PENDING
local PLACEMENT_FALLBACK = P.PLACEMENT_FALLBACK
local PLACEMENT_SIMULATED = P.PLACEMENT_SIMULATED
local SELECTED_BORDER = P.SELECTED_BORDER
local ARROW_TEXTURE = P.ARROW_TEXTURE
local DEFAULT_GRID_DENSITY = P.DEFAULT_GRID_DENSITY or "medium"
local GameTooltip = _G.GameTooltip
local function LayoutPanelTitleText()
    local title = string_gsub(L("layout.panel.title"), "%s*YUI%s*", "")
    return title
end

local function GetGridDensity()
    local options = GetOptions()
    local density = options.gridDensity
    density = NormalizeGridDensity and NormalizeGridDensity(density) or DEFAULT_GRID_DENSITY
    options.gridDensity = density
    return density
end

local function SetGridDensity(value)
    local options = GetOptions()
    options.gridDensity = NormalizeGridDensity and NormalizeGridDensity(value) or DEFAULT_GRID_DENSITY
    Layout:UpdateGrid()
end

local function GetGridDensityOptions()
    local selected = GetGridDensity()
    local rows = {
        { text = L("layout.option.grid_density.axes"), selectionText = L("layout.option.grid_density.axes_short"), value = "axes" },
    }
    local function Add(id, key)
        local spacing = tostring(P.GRID_DENSITY_SPACING[id])
        rows[#rows+1] = { text = spacing .. "  ·  " .. L(key), selectionText = spacing, value = id }
    end
    Add("veryLow", "layout.option.grid_density.very_low")
    if selected == "low" then Add("low", "layout.option.grid_density.legacy") end
    Add("medium", "layout.option.grid_density.medium")
    if selected == "high" then Add("high", "layout.option.grid_density.legacy") end
    Add("veryHigh", "layout.option.grid_density.very_high")
    Add("fine", "layout.option.grid_density.fine")
    Add("micro", "layout.option.grid_density.micro")
    return rows
end

function Layout:OpenFrameOptions(id)
    local entry = self.frames[id]
    if not entry then return false end
    self:SelectFrame(id)
    self:ShowMoverPanel(entry)
    if type(entry.spec.openOptions) == "function" then
        local ok = SafeCall("Layout:openOptions:" .. tostring(id), entry.spec.openOptions, ResolveEntryFrame(entry), entry, self)
        return ok
    end
    return true
end

function Layout:OpenPluginSettings(id)
    local entry = self.frames[id]
    if not entry then return false end
    if type(entry.spec.openPluginSettings) == "function" then
        local ok = SafeCall("Layout:openPluginSettings:" .. tostring(id), entry.spec.openPluginSettings, ResolveEntryFrame(entry), entry, self)
        return ok
    end
    return self:OpenFrameOptions(id)
end

local function SizeControlPanel(panel)
    local function Width(text, padding, minimum)
        panel.layoutMeasure:SetText(text)
        return math_max(minimum or 0, math.ceil(panel.layoutMeasure:GetStringWidth()) + padding)
    end
    local densityWidth = 76
    for _, option in ipairs(GetGridDensityOptions()) do
        densityWidth = math_max(densityWidth, Width(option.selectionText, 42))
    end
    -- 两翼等宽，语言和网格密度都不会把中间的编辑标志挤偏。
    local left = {
        { panel.coreButton, Width(L("layout.toolbar.core"), 22, 80) },
        { panel.allButton, Width(L("layout.toolbar.all"), 22, 80) },
        { panel.findButton, Width(L("layout.find.action"), 46, 100), panel.firstDivider },
        { panel.filterButton, Width(L("layout.toolbar.filter"), 46, 76) },
        { panel.helpButton, 32 },
    }
    local right = {
        { panel.dockButton, math_max(Width(L("layout.toolbar.clear_top"), 46, 102),
            Width(L("layout.toolbar.return_top"), 46)) },
        { panel.snapButton, Width(L("layout.option.snap"), 36, 68) },
        { panel.gridButton, Width(L("layout.option.grid"), 36, 68) },
        { panel.gridDensity, densityWidth },
        { panel.doneButton, Width(L("layout.action.done"), 48, 96), panel.secondDivider },
    }
    local function GroupWidth(items)
        local w = -8
        for _, item in ipairs(items) do w = w + item[2] + (item[3] and 18 or 8) end
        return w
    end
    local lw, rw = GroupWidth(left), GroupWidth(right)
    local limit = math_max(320, UIParent:GetWidth() - 24) - 28
    local wing = math_max(lw, rw)
    local badge = math_min(limit, Width(LayoutPanelTitleText(), 44, 116))
    local wide = wing*2 + badge + 32 <= limit
    local side = not wide and wing + badge + 16 <= limit
    local width = wide and (wing*2 + badge + 32) or (side and wing + badge + 16 or math_min(math_max(wing, badge), limit))
    local function Place(items, x, y)
        local start = x
        for i, item in ipairs(items) do
            local button, w, divider = item[1], item[2], item[3]
            local gap = divider and 18 or 8
            local needed = w
            if button == panel.gridButton then needed = w + 8 + densityWidth end
            if i > 1 and x + gap + needed > width then x, y = start, y+38 end
            if divider then
                divider:ClearAllPoints()
                if x == start then
                    divider:Hide()
                else
                    divider:SetPoint("TOPLEFT", panel.controlsRow, "TOPLEFT", x+8, -y-5)
                    divider:Show()
                end
            end
            if x > start then x = x + gap end
            button:ClearAllPoints()
            button:SetPoint("TOPLEFT", panel.controlsRow, "TOPLEFT", x, -y)
            button:SetSize(w, 32)
            if button == panel.snapButton or button == panel.gridButton then button.text:SetWidth(w-26) end
            x = x+w
        end
        return y+32
    end
    local start = side and badge+16 or 0
    local leftEnd = Place(left, start, (wide or side) and 0 or 64)
    local rowHeight = Place(right, wide and (width-rw) or start, wide and 0 or leftEnd+6)
    local badgeX = side and 0 or (width-badge)/2
    panel.brand:ClearAllPoints()
    panel.brand:SetPoint("TOPLEFT", panel.controlsRow, "TOPLEFT", badgeX, side and -3 or 8)
    panel.brand:SetSize(badge, 64)
    panel.controlsRow:SetSize(width, rowHeight)
    panel.hints:SetWidth(width)
    local height = math_max(64, rowHeight+16)
    panel.hints:ClearAllPoints()
    panel.hints:SetPoint("TOP", panel, "TOP", 0, -height-4)
    if panel.helpOpen then height = height + panel.hints:GetStringHeight() + 16 end
    local bodyHeight = wide and not panel.helpOpen and 48 or height
    panel.body:SetSize(width+28, bodyHeight)
    panel.leftLine:SetWidth(width/2+10)
    panel.rightLine:SetWidth(width/2+10)
    panel:SetSize(width+28, height)
    return wide
end

local PositionControlPanel

local function GetLayoutAccount()
    return YUI.DB and YUI.DB.GetGlobal and YUI.DB:GetGlobal(P.PRODUCT_ID)
end

local function HideAllHint(panel)
    local hint = panel.allHint
    if not hint or not hint:IsShown() then return end
    YUI.Animation:StopOwner(hint)
    hint:Hide()
end

local function CreateAllHint(panel)
    -- 只让外框呼吸，按钮文字、选中状态和点击区域保持不动。
    local button = panel.allButton
    local hint = GUI2:CreateFrame(button, { allPoints = true, mouse = false })
    local ring = GUI2:CreateFrame(hint, { mouse = false })
    ring:SetPoint("TOPLEFT", button, "TOPLEFT", -2, 2)
    ring:SetPoint("BOTTOMRIGHT", button, "BOTTOMRIGHT", 2, -2)
    GUI2:CreateBorder(ring, "color.state.warning")
    local tint = GUI2:CreateTexture(ring, "color.state.warning")
    tint:SetAllPoints(ring)
    tint:SetAlpha(0.14)

    local tip = GUI2:CreatePanel(hint, {
        surface = "color.surface.popup", border = "color.state.warning", shadow = true,
    })
    tip:EnableMouse(false)
    tip:SetClampedToScreen(true)
    local label = GUI2:CreateText(tip, L("layout.toolbar.all_hint"), "font.size.md", "color.text.primary", "CENTER")
    label:SetPoint("CENTER")
    local arrow = GUI2:CreateGlyph(hint, { icon = ARROW_TEXTURE, size = 16, colorKey = "color.state.warning" })
    arrow:SetPoint("TOP", button, "BOTTOM", 0, -8)
    hint.ring, hint.tip, hint.label, hint.arrow = ring, tip, label, arrow

    local pulses = {}
    for i = 1, 3 do
        pulses[#pulses+1] = { type = "alpha", order = i*2-1, from = 1, to = 0.15 }
        pulses[#pulses+1] = { type = "alpha", order = i*2, from = 0.15, to = 1 }
    end
    hint.pulseSpec = { owner = hint, easing = "inOut", duration = 0.55, effects = pulses }
    hint.fadeSpec = {
        owner = hint, effects = { { type = "alpha", from = 1, to = 0, delay = 5.65, duration = 0.35 } },
        onFinished = function(_, _, finished) if finished then HideAllHint(panel) end end,
    }
    panel.allHint = hint
    return hint
end

local function ShowAllHint(panel, singleRow)
    if not Layout.globalEdit or panel.activeScope ~= "core" or Layout.selectedId then return end
    if panel.allHint and panel.allHint.played then return end
    local account = GetLayoutAccount()
    if not account or account.layoutShowAllClicked then return end

    -- 同一轮编辑只播一次。超时或提前收起都不代表玩家点过按钮。
    local hint = panel.allHint or CreateAllHint(panel)
    hint.played = true
    local tip, label = hint.tip, hint.label
    local textWidth = math_min(math.ceil(label:GetStringWidth()) + 2, UIParent:GetWidth() - 48)
    label:SetWidth(textWidth)
    tip:SetSize(textWidth + 24, label:GetStringHeight() + 16)
    tip:ClearAllPoints()
    if singleRow then
        hint.arrow:Show()
        tip:SetPoint("TOP", hint.arrow, "BOTTOM", 0, -2)
    else
        -- 窄屏下第二行也有按钮，提示放到整条工具栏下方。
        hint.arrow:Hide()
        tip:SetPoint("TOP", panel.body, "BOTTOM", 0, -6)
    end
    hint:SetAlpha(1)
    hint.ring:SetAlpha(1)
    hint:Show()
    YUI.Animation:Play(hint.ring, hint.pulseSpec)
    YUI.Animation:Play(hint, hint.fadeSpec)
end

local function RefreshToolbarState(panel)
    local grid = GetOptions().showGrid == true
    panel.snapButton:SetValue(GetOptions().snap == true, true)
    panel.gridButton:SetValue(grid, true)
    panel.gridDensity:SetValue(GetGridDensity(), true)
    panel.gridDensity:SetDisabled(not grid)
    local narrowed = Layout.quickMoverMatches ~= nil or Layout.moverFilterChanged or Layout.hiddenMoverOverlayIds ~= nil
        or Layout.soloMoverId ~= nil or Layout.revealedMover ~= nil
    local active = not narrowed and Layout.moverScope or false
    if panel.activeScope ~= active then
        panel.activeScope = active
        panel.coreButton:SetSelected(active == "core")
        panel.allButton:SetSelected(active == "all")
    end
    local filtering = narrowed or (Layout.moverFilterPanel and Layout.moverFilterPanel:IsShown())
    if panel.allHint and (active ~= "core" or filtering or Layout.selectedId) then HideAllHint(panel) end
    if panel.filterActive ~= (filtering == true) then
        panel.filterActive = filtering == true
        panel.filterButton:SetSelected(panel.filterActive)
    end
end

local function UpdateDockButton(panel)
    local away = panel.manualPosition or panel.clearTop or panel.avoidingTarget or false
    if panel.dockAway == away then return end
    panel.dockAway = away
    panel.dockButton:SetText(L(away and "layout.toolbar.return_top" or "layout.toolbar.clear_top"))
    if panel.dockButton.icon then panel.dockButton.icon:SetRotation(away and math.pi or 0) end
end

local function CloseControlMenus(panel)
    HideAllHint(panel)
    Layout:HideMoverFilterPanel()
    Layout:CloseMoverFinder()
    if GUI2.DropdownFrame and GUI2.DropdownFrame.anchor == panel.gridDensity then GUI2:CloseDropdown(false) end
end

-- 横线沿用 GUI2 分隔线的渐变能力，不能绘制渐变的客户端使用实色。
local function ToolbarLine(body, side, r, g, b, from, to)
    local line = GUI2:CreateTexture(body, { layer = "OVERLAY" })
    line:SetPoint("BOTTOM"..side, body, "BOTTOM"..side, side == "LEFT" and 4 or -4, 0)
    line:SetHeight(2)
    if line.SetGradient and CreateColor then
        line:SetColorTexture(1, 1, 1, 1)
        line:SetGradient("HORIZONTAL", CreateColor(r, g, b, from), CreateColor(r, g, b, to))
    else
        line:SetColorTexture(r, g, b, 0.8)
    end
    return line
end

function Layout:ShowControlPanel()
    local panel = self.controlPanel
    if not panel then
        -- 外层只负责定位和限制屏幕边界，两翼下方的留白允许点击框体。
        panel = GUI2:CreateFrame(UIParent, {
            name = "YUI_LayoutControlPanel", width = 860, height = 64, mouse = false,
        })
        panel:SetFrameStrata(MOVER_PANEL_STRATA)
        panel:SetFrameLevel(MOVER_PANEL_LEVELS.control)
        panel:SetToplevel(false)
        panel:SetClampedToScreen(true)
        panel:SetScript("OnHide", HideAllHint)
        panel.yuiLayoutInternal = true
        panel:SetMovable(true)
        panel.body = GUI2:CreatePanel(panel, {
            surface = "color.surface.popup", border = "color.border.default", shadow = true,
        })
        panel.body:SetPoint("TOP", panel, "TOP", 0, 0)
        panel.leftLine = ToolbarLine(panel.body, "LEFT", 0.48, 0.54, 1, 0.24, 1)
        panel.rightLine = ToolbarLine(panel.body, "RIGHT", 1, 0.54, 0.22, 1, 0.24)
        local row = GUI2:CreateFrame(panel.body, { mouse = false })
        row:SetPoint("TOPLEFT", panel.body, "TOPLEFT", 14, -8)
        panel.controlsRow = row
        local brand = GUI2:CreatePanel(row, {
            width = 116, height = 64, surface = "color.surface.header",
            border = "color.border.default", shadow = true,
        })
        panel.brand = brand
        panel.brandText = GUI2:CreateText(brand, YUI.F and YUI.F.BrandText or "YUI",
            "font.size.title", "color.text.primary")
        panel.brandText:SetPoint("CENTER", brand, "CENTER", 0, 11)
        panel.title = GUI2:CreateText(brand, LayoutPanelTitleText(), "font.size.md", "color.text.primary")
        panel.title:SetPoint("CENTER", brand, "CENTER", 0, -13)
        for _, side in ipairs({ "LEFT", "RIGHT" }) do
            local grip = GUI2:CreateIcon(brand, { icon = GUI2:GetUIIcon("grip-vertical"), size = 14, crop = false })
            grip:SetPoint(side, brand, side, side == "LEFT" and 5 or -5, 0)
            grip:SetAlpha(0.52)
        end
        panel.firstDivider = GUI2:CreateTexture(row, "color.border.default", 1, 22)
        panel.secondDivider = GUI2:CreateTexture(row, "color.border.default", 1, 22)

        local function DragStart()
            panel.yuiLayoutControlDragging = true
            CloseControlMenus(panel)
            panel:StartMoving()
        end
        local function DragStop()
            panel:StopMovingOrSizing()
            panel.yuiLayoutControlDragging = false
            panel.manualPosition, panel.clearTop, panel.avoidingTarget = true, nil, nil
            panel.yuiLayoutControlSuppressClick = true
            UpdateDockButton(panel)
            if Layout.moverPanel and Layout.moverPanel:IsShown() then
                Layout:PositionMoverPanel(Layout.frames[Layout.moverPanelEntryId])
            end
        end
        local function MouseUp(_, button)
            if panel.yuiLayoutControlSuppressClick then
                panel.yuiLayoutControlSuppressClick = false
                return
            end
            if panel.yuiLayoutControlDragging then return end
            if button == "RightButton" and IsShiftKeyDown and IsShiftKeyDown() then
                Layout:HideControlPanel()
                return
            end
            local entry = Layout.frames[Layout.selectedId]
            if not entry then return end
            if button == "RightButton" then
                Layout:OpenPluginSettings(entry.id)
            elseif button == "LeftButton" then
                Layout:ShowMoverPanel(entry)
            end
        end
        for _, handle in ipairs({panel.body, brand}) do
            handle.yuiLayoutInternal = true
            handle:SetToplevel(false)
            handle:EnableMouse(true)
            handle:RegisterForDrag("LeftButton")
            handle:SetScript("OnDragStart", DragStart)
            handle:SetScript("OnDragStop", DragStop)
            handle:SetScript("OnMouseUp", MouseUp)
        end
        panel.layoutMeasure = GUI2:CreateText(panel, "", "font.size.md", "color.text.primary")
        panel.layoutMeasure:Hide()
        panel.hints = GUI2:CreateText(panel.body, L("layout.find.mouse") .. "\n" .. L("layout.find.shortcuts")
            .. "\n" .. L("layout.toolbar.drag"), "font.size.md", "color.text.secondary", "CENTER")
        panel.hints:SetWordWrap(true)
        panel.hints:Hide()

        local function ScopeButton(scope)
            local key = "layout.toolbar." .. scope
            return GUI2.Form:CreateButton(row, {
                text = L(key), tone = "default", tooltip = L(key .. "_tip"),
                onClick = function()
                    CloseControlMenus(panel)
                    Layout:SetMoverScope(scope)
                    -- 筛选里的「全选」也能切到全部范围，只认工具栏上的实际点击。
                    if scope == "all" and panel.activeScope == "all" then
                        local account = GetLayoutAccount()
                        if account then
                            account.layoutShowAllClicked = true
                            account.layoutShowAllHintSeen = nil
                        end
                    end
                end,
            })
        end
        panel.coreButton, panel.allButton = ScopeButton("core"), ScopeButton("all")
        panel.findButton = GUI2.Form:CreateButton(row, {
            text = L("layout.find.action"), tone = "default", icon = GUI2:GetSettingsIcon("search"),
            iconSize = 17, iconCrop = false, contentAlign = "center", tooltip = L("layout.toolbar.find_tip"),
            onClick = function()
                HideAllHint(panel)
                Layout:ShowMoverFinder(panel.findButton)
            end,
        })
        panel.filterButton = GUI2.Form:CreateButton(row, {
            text = L("layout.toolbar.filter"), tone = "default", icon = GUI2:GetUIIcon("funnel"),
            iconSize = 17, iconCrop = false, contentAlign = "center", tooltip = L("layout.toolbar.filter_tip"),
            onClick = function() Layout:ToggleMoverFilterPanel() end,
        })
        panel.dockButton = GUI2.Form:CreateButton(row, {
            text = L("layout.toolbar.clear_top"), tone = "default", border = false,
            icon = GUI2:GetUIIcon("arrow-down-to-line"), iconSize = 16, iconCrop = false, contentAlign = "center",
            onClick = function()
                CloseControlMenus(panel)
                panel.clearTop = not panel.dockAway
                panel.manualPosition, panel.avoidingTarget = nil, nil
                PositionControlPanel(panel)
                local entry = Layout.frames[Layout.moverPanelEntryId]
                if entry then Layout:PositionMoverPanel(entry) end
            end,
        })
        local snap = GUI2.Form:CreateCheckbox(row, {
            label = L("layout.option.snap"),
            width = 58,
            height = 24,
            get = function() return GetOptions().snap end,
            set = function(value) GetOptions().snap = value and true or false end,
        })

        panel.snapButton = snap

        local grid = GUI2.Form:CreateCheckbox(row, {
            label = L("layout.option.grid"),
            width = 54,
            height = 24,
            get = function() return GetOptions().showGrid end,
            set = function(value)
                GetOptions().showGrid = value and true or false
                Layout:UpdateGrid()
                panel.gridDensity:SetDisabled(not value)
            end,
        })

        panel.gridButton = grid

        local gridDensity = GUI2.Form:CreateDropdown(row, {
            width = 76, menuWidth = 164,
            tooltip = L("layout.option.grid_density.tip"),
            height = 24,
            options = GetGridDensityOptions,
            get = GetGridDensity,
            set = SetGridDensity,
        })

        panel.gridDensity = gridDensity
        panel.helpButton = GUI2.Form:CreateButton(row, {
            icon = GUI2:GetSettingsIcon("info"), iconSize = 17, iconCrop = false, contentAlign = "center",
            tone = "default", border = false, tooltip = L("layout.toolbar.help"),
            onClick = function()
                CloseControlMenus(panel)
                panel.helpOpen = not panel.helpOpen
                panel.helpButton:SetSelected(panel.helpOpen)
                if panel.helpOpen then panel.hints:Show() else panel.hints:Hide() end
                SizeControlPanel(panel)
                local entry = Layout.frames[Layout.moverPanelEntryId]
                PositionControlPanel(panel, entry)
                if entry then Layout:PositionMoverPanel(entry) end
            end,
        })
        panel.doneButton = GUI2.Form:CreateButton(row, {
            text = L("layout.action.done"), tone = "accent", state = "selected",
            icon = GUI2:GetSettingsIcon("check"), iconSize = 17, iconCrop = false, contentAlign = "center",
            selectedSurface = "color.interaction.fill", selectedBorder = "color.interaction.border",
            selectedTextColorKey = "color.accent.text",
            onClick = function() Layout:CloseEditMode("panel") end,
        })
        self.controlPanel = panel
    end
    local singleRow = SizeControlPanel(panel)
    panel:Show()
    self:RefreshControlPanel()
    PositionControlPanel(panel, self.frames[self.moverPanelEntryId])
    ShowAllHint(panel, singleRow)
end

function Layout:HideControlPanel()
    if self.CloseMoverFinder then self:CloseMoverFinder() end
    if not self.editing then
        self.quickMoverFilter, self.quickMoverMatches, self.moverFilterChanged = nil, nil, nil
        self.moverOnlyGroup, self.moverGroupChoices = nil, nil
    end
    local panel = self.controlPanel
    if panel then
        if GUI2.DropdownFrame and GUI2.DropdownFrame.anchor == panel.gridDensity then GUI2:CloseDropdown(false) end
        panel:Hide()
        if not self.editing then
            if panel.allHint then panel.allHint.played = nil end
            panel.manualPosition, panel.helpOpen = nil, nil
            panel.clearTop, panel.avoidingTarget = nil, nil
            panel.yuiLayoutControlDragging, panel.yuiLayoutControlSuppressClick = nil, nil
            panel.hints:Hide()
            panel.helpButton:SetSelected(false)
        end
    end
    if self.HideMoverFilterPanel then self:HideMoverFilterPanel() end
end

function Layout:RefreshControlPanel()
    if self.controlPanel then RefreshToolbarState(self.controlPanel) end
end

local function GetMoverPanelEntry()
    local id = Layout.moverPanelEntryId
    return id and Layout.frames[id] or nil
end

local function GetMoverPanelPlacement(entry)
    if not entry then return nil end
    local placement = Layout.moverPanelLiveId == entry.id and Layout.moverPanelLivePlacement or nil
    return placement or Layout:GetPlacement(entry.id)
end

local function TrimText(value)
    value = tostring(value or "")
    value = string_gsub(value, "^%s+", "")
    value = string_gsub(value, "%s+$", "")
    return value
end

local function DisplayAnchorTargetName(value)
    return AnchorTargetDisplayText and AnchorTargetDisplayText(value) or tostring(value or "")
end

local function DisplayAnchorPoint(value)
    return AnchorPointDisplayText and AnchorPointDisplayText(value) or tostring(value or "")
end

local function GetPersistentFrameName(frame)
    if frame == UIParent then return "UIParent" end
    if frame and frame.GetName then
        local name = frame:GetName()
        if name and name ~= "" and _G[name] == frame then
            return name
        end
    end
    return nil
end

local function IsLayoutInternalFrame(frame)
    local current = frame
    while current do
        if current.yuiLayoutInternal or current.yuiLayoutOverlay then
            return true
        end
        current = current.GetParent and current:GetParent() or nil
    end
    return false
end

-- Offer only the same persistent identities that manual picking can save.
function P.CanListAnchorFrame(frame, name)
    return frame and frame ~= UIParent and (frame.GetObjectType or frame.IsObjectType or frame.GetLeft)
        and not (frame.IsForbidden and frame:IsForbidden())
        and GetPersistentFrameName(frame) == name and not IsLayoutInternalFrame(frame)
end

local function GetLayoutOverlayEntry(frame)
    local current = frame
    while current do
        if current.yuiLayoutOverlay and current.yuiLayoutEntry then
            return current.yuiLayoutEntry
        end
        current = current.GetParent and current:GetParent() or nil
    end
    return nil
end

local function ResolveNamedAnchorTarget(name, entry)
    name = TrimText(name)
    if NormalizeAnchorTargetAlias then
        name = NormalizeAnchorTargetAlias(name)
    end
    if name == "" then return nil, name end
    if name == "UIParent" then return UIParent, "UIParent" end

    if IsBuiltinAnchorTarget and IsBuiltinAnchorTarget(name) then
        local frame = ResolveBuiltinAnchorTarget and ResolveBuiltinAnchorTarget(name)
        local status
        if not frame and GetBuiltinAnchorPlaceholder then
            frame = GetBuiltinAnchorPlaceholder(name)
            if frame then status = PLACEMENT_SIMULATED end
        end
        if frame then
            if IsLayoutInternalFrame(frame) and not frame.yuiLayoutAnchorPlaceholder then
                return nil, name
            end
            return frame, name, status
        end
        return nil, name, PLACEMENT_PENDING
    end

    local frame = _G[name]
    if frame and (frame.GetObjectType or frame.IsObjectType or frame.GetLeft) then
        if frame.IsForbidden and frame:IsForbidden() then
            return nil, name
        end
        if IsLayoutInternalFrame(frame) then
            return nil, name
        end
        return frame, name
    end
    if entry and IsAnchorTargetDeclared and IsAnchorTargetDeclared(entry, name) then
        return nil, name, PLACEMENT_PENDING
    end
    return nil, name, "invalid"
end

local function GetCurrentMouseFrame()
    if GetMouseFoci then
        local focus = GetMouseFoci()
        if type(focus) == "table" then
            return focus[1]
        end
        return focus
    end
    return GetMouseFocus and GetMouseFocus() or nil
end

local function GetPickableAnchorTarget(frame)
    local current = frame
    while current do
        if IsLayoutInternalFrame(current) then
            return nil, nil
        end
        local name = GetPersistentFrameName(current)
        if name then
            return current, name
        end
        current = current.GetParent and current:GetParent() or nil
    end
    return nil, nil
end

local SetAnchorPickerStatus

local function SetAnchorInputState(message, borderKey)
    local widgets = Layout.moverPanelWidgets
    if Layout.anchorPickerEntryId and SetAnchorPickerStatus then
        SetAnchorPickerStatus(message, borderKey)
    end
    if not widgets then return end
    local input = widgets.anchorName or widgets.anchorTarget
    if input and input.gui2Bg and GUI2 and GUI2.SetBorderColor then
        GUI2:SetBorderColor(input.gui2Bg, message and (borderKey or "color.border.error") or "color.border.default")
    end
    if widgets.anchorStatus then
        if message and message ~= "" then
            widgets.anchorStatus:SetText(message)
            widgets.anchorStatus:Show()
        else
            widgets.anchorStatus:SetText("")
            widgets.anchorStatus:Hide()
        end
    end
end

local function ReportPlacementError(reason)
    if reason ~= "offscreen" then return false end
    SetAnchorInputState(L("layout.position.offscreen_rejected"), "color.border.error")
    return true
end
P.ReportPlacementError = ReportPlacementError

local function CreateAnchorPickerStatusFrame()
    if Layout.anchorPickerStatusFrame then return Layout.anchorPickerStatusFrame end

    local width = 360
    local height = 34
    local frame
    if GUI2 and GUI2.CreateFrame then
        frame = GUI2:CreateFrame(UIParent, {
            name = "YUI_LayoutAnchorPickerStatus",
            template = "BackdropTemplate",
            width = width,
            height = height,
            frameStrata = MOVER_PANEL_STRATA,
        })
    else
        frame = CreateFrame("Frame", "YUI_LayoutAnchorPickerStatus", UIParent, "BackdropTemplate")
        frame:SetSize(width, height)
        frame:SetFrameStrata(MOVER_PANEL_STRATA)
    end
    frame.yuiLayoutInternal = true
    frame:SetSize(width, height)
    if frame.EnableMouse then frame:EnableMouse(false) end
    if frame.SetFrameLevel then frame:SetFrameLevel(MOVER_PANEL_LEVELS.picker) end
    if frame.SetBackdrop then
        frame:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8" })
        frame:SetBackdropColor(0.04, 0.05, 0.07, 0.94)
    end
    if GUI2 and GUI2.CreateBorder then GUI2:CreateBorder(frame, SELECTED_BORDER) end
    if GUI2 and GUI2.InitStaticCorners then GUI2:InitStaticCorners(frame, {}, "panel") end

    local text
    if GUI2 and GUI2.CreateText then
        text = GUI2:CreateText(frame, "", "font.size.md", "color.text.primary")
    else
        text = frame:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    end
    text:SetPoint("LEFT", frame, "LEFT", 10, 0)
    text:SetPoint("RIGHT", frame, "RIGHT", -10, 0)
    text:SetJustifyH("CENTER")
    text:SetWordWrap(false)
    frame.text = text
    frame:Hide()
    Layout.anchorPickerStatusFrame = frame
    return frame
end

SetAnchorPickerStatus = function(message, borderKey)
    local frame = CreateAnchorPickerStatusFrame()
    if not message or message == "" then
        frame:Hide()
        return
    end
    frame:ClearAllPoints()
    frame:SetPoint("TOP", UIParent, "TOP", 0, -118)
    if GUI2 and GUI2.SetBorderColor then
        GUI2:SetBorderColor(frame, borderKey or "color.border.focus")
    end
    if frame.text then
        frame.text:SetText(message)
        if GUI2 and GUI2.SetTextColorKey then
            GUI2:SetTextColorKey(frame.text, borderKey == "color.border.error" and "color.state.error" or "color.text.primary")
        end
    end
    frame:Show()
end

local function RefreshAnchorPickerButton()
    local widgets = Layout.moverPanelWidgets
    local button = widgets and widgets.pickAnchor
    if not button then return end
    local picking = Layout.anchorPickerEntryId ~= nil
    if button.SetText then
        button:SetText(picking and L("layout.action.picking_frame") or L("layout.action.pick_frame"))
    end
    if button.SetSelected then
        button:SetSelected(picking)
    end
end

local PANEL_GAP = 8
local PANEL_POSITION_ORDER = { "right", "left", "below", "above" }

local function ClampToScreen(value, minValue, maxValue)
    if maxValue < minValue then return minValue end
    return math_max(minValue, math_min(maxValue, value))
end

local function GetFrameRect(frame)
    if not frame or not frame.GetLeft then return nil end
    local left = frame:GetLeft()
    if not left then return nil end
    local right = frame:GetRight()
    local top = frame:GetTop()
    local bottom = frame:GetBottom()
    if not left or not right or not top or not bottom then return nil end
    return left, right, top, bottom
end

local function PlacePanelAt(panel, x, top)
    panel:ClearAllPoints()
    panel:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", Round(x), Round(top))
end

-- 入场固定贴顶居中。只有正在编辑的目标享有临时让位，关闭微调时回到原停靠位置。
PositionControlPanel = function(panel, target)
    if not panel or not panel:IsShown() or panel.manualPosition or panel.yuiLayoutControlDragging then return end
    local width, height = panel:GetWidth(), panel:GetHeight()
    local sw, sh = UIParent:GetWidth(), UIParent:GetHeight()
    local x = (sw-width)/2
    local inset = panel.clearTop and math_min(80, math_max(0, sh-height)) or 0
    local left, right, top, bottom = GetFrameRect(target and target.overlay)
    local covered = left and left < x+width and right > x and top > sh-inset-height and bottom < sh-inset
    local offset = 0
    if covered then
        if bottom >= height + PANEL_GAP then
            inset = sh-bottom+PANEL_GAP
        elseif left >= width + PANEL_GAP then
            offset = left-width-PANEL_GAP-x
        elseif right+width+PANEL_GAP <= sw then
            offset = right+PANEL_GAP-x
        end
    end
    panel.avoidingTarget = covered and (offset ~= 0 or inset > 0) or nil
    panel:ClearAllPoints()
    panel:SetPoint("TOP", UIParent, "TOP", Round(offset), -Round(inset))
    UpdateDockButton(panel)
end

-- 沿候选边平移，保留与被编辑框的间距。两端都有空间时选较近的一端。
local function FitOutside(start, size, limit, low, high)
    local before, after = low - size - PANEL_GAP, high + PANEL_GAP
    if before >= 0 and (after + size > limit or start - before <= after - start) then return before end
    if after + size <= limit then return after end
end

local function PositionPanelNearFrame(panel, anchor)
    if not panel or not anchor then return false end

    local screenWidth = UIParent:GetWidth() or 0
    local screenHeight = UIParent:GetHeight() or 0
    local panelWidth = panel:GetWidth() or 0
    local panelHeight = panel:GetHeight() or 0
    local left, right, top, bottom = GetFrameRect(anchor)
    if not left or screenWidth <= 0 or screenHeight <= 0 or panelWidth <= 0 or panelHeight <= 0 then
        panel:ClearAllPoints()
        panel:SetPoint("CENTER", UIParent, "CENTER", 0, 0)
        return false
    end

    local centerX = (left + right) / 2
    local centerY = (top + bottom) / 2
    local control = Layout.controlPanel
    local controlLeft, controlRight, controlTop, controlBottom
    if control and control:IsShown() then
        controlLeft, controlRight, controlTop, controlBottom = GetFrameRect(control)
    end
    local fallbackX, fallbackY
    for _, side in ipairs(PANEL_POSITION_ORDER) do
        local x, y, fits
        if side == "right" then
            x = right + PANEL_GAP
            y = centerY + panelHeight / 2
            fits = x + panelWidth <= screenWidth
        elseif side == "left" then
            x = left - PANEL_GAP - panelWidth
            y = centerY + panelHeight / 2
            fits = x >= 0
        elseif side == "below" then
            x = centerX - panelWidth / 2
            y = bottom - PANEL_GAP
            fits = y - panelHeight >= 0
        else
            x = centerX - panelWidth / 2
            y = top + PANEL_GAP + panelHeight
            fits = y <= screenHeight
        end
        if fits then
            x = ClampToScreen(x, 0, screenWidth - panelWidth)
            y = ClampToScreen(y, panelHeight, screenHeight)
            if not fallbackX then fallbackX, fallbackY = x, y end
            if controlLeft and x < controlRight + PANEL_GAP and x + panelWidth > controlLeft - PANEL_GAP
                and y > controlBottom - PANEL_GAP and y - panelHeight < controlTop + PANEL_GAP then
                if side == "left" or side == "right" then
                    local newBottom = FitOutside(y - panelHeight, panelHeight, screenHeight, controlBottom, controlTop)
                    y = newBottom and newBottom + panelHeight
                else
                    x = FitOutside(x, panelWidth, screenWidth, controlLeft, controlRight)
                end
            end
            if x and y then
                PlacePanelAt(panel, x, y)
                return true
            end
        end
    end

    -- 空间不足时保留原来的优先方向，由窗口层级保证前景控件可操作。
    PlacePanelAt(panel, fallbackX or ClampToScreen(right + PANEL_GAP, 0, screenWidth - panelWidth),
        fallbackY or ClampToScreen(centerY + panelHeight / 2, panelHeight, screenHeight))
    return true
end

local function ResolveAnchorTargetForEntry(id, name)
    local entry = Layout.frames[id]
    if not entry or not ResolveEntryFrame(entry) or (P.InCombat and P.InCombat()) then return nil end

    local ok, normalized, reasonKey, target, status = EvaluateAnchorTargetCandidate(id, name)
    if not ok then
        SetAnchorInputState(L(reasonKey or "layout.position.invalid_anchor_target"), "color.border.error")
        return nil
    end
    return entry, target, normalized, status
end

local function InferAnchorPointPair(entry, targetFrame, targetName)
    local placement = entry and Layout:GetPlacement(entry.id) or nil
    local anchor = placement and placement.anchor or nil
    if anchor and NormalizeAnchorTargetAlias and NormalizeAnchorTargetAlias(anchor.relative or "UIParent") == targetName then
        return anchor.point or "CENTER", anchor.relativePoint or anchor.point or "CENTER"
    end

    local sourceFrame = ResolveEntryFrame(entry)
    local sourceLeft, sourceRight, sourceTop, sourceBottom = GetFrameRect(sourceFrame)
    local targetLeft, targetRight, targetTop, targetBottom = GetFrameRect(targetFrame)
    if not sourceLeft or not targetLeft then
        return (anchor and anchor.point) or "CENTER", (anchor and (anchor.relativePoint or anchor.point)) or "CENTER"
    end

    local sourceX = (sourceLeft + sourceRight) / 2
    local sourceY = (sourceTop + sourceBottom) / 2
    local targetX = (targetLeft + targetRight) / 2
    local targetY = (targetTop + targetBottom) / 2
    local dx = sourceX - targetX
    local dy = sourceY - targetY
    if math_abs(dx) >= math_abs(dy) then
        if dx >= 0 then
            return "LEFT", "RIGHT"
        end
        return "RIGHT", "LEFT"
    end
    if dy >= 0 then
        return "BOTTOM", "TOP"
    end
    return "TOP", "BOTTOM"
end

local function SetPendingAnchorSelection(entry, target, targetName)
    local point, relativePoint = InferAnchorPointPair(entry, target, targetName)
    Layout.pendingAnchorSourceId = entry.id
    Layout.pendingAnchorTargetName = targetName
    Layout.pendingAnchorPoint = point
    Layout.pendingAnchorRelativePoint = relativePoint
end

local function CreateMoverBlankClickLayer()
    if Layout.moverBlankClickFrame then return Layout.moverBlankClickFrame end

    local frame = CreateFrame("Button", "YUI_LayoutMoverBlankClick", UIParent)
    frame.yuiLayoutInternal = true
    frame:SetAllPoints(UIParent)
    frame:SetFrameStrata("LOW")
    frame:SetFrameLevel(1)
    frame:EnableMouse(true)
    frame:RegisterForClicks("LeftButtonUp")
    frame:SetScript("OnClick", function(_, button)
        if button ~= "LeftButton" then return end
        if Layout.moverFilterPanel and Layout.moverFilterPanel:IsShown() then
            Layout:HideMoverFilterPanel()
        elseif Layout.moverPanel and Layout.moverPanel:IsShown() then
            Layout:HideMoverPanel()
        end
    end)
    frame:Hide()
    Layout.moverBlankClickFrame = frame
    return frame
end

function Layout:RefreshMoverBlankClickLayer()
    local frame = self.moverBlankClickFrame
    local shouldShow = self.editing and not self.anchorPickerEntryId and (
        (self.moverPanel and self.moverPanel:IsShown()) or (self.moverFilterPanel and self.moverFilterPanel:IsShown()))
    if shouldShow then
        frame = frame or CreateMoverBlankClickLayer()
        frame:Show()
    elseif frame then
        frame:Hide()
    end
end

function Layout:BeginAnchorPointConfirm(id, name)
    local entry, target, normalized = ResolveAnchorTargetForEntry(id, name)
    if not entry then return false end
    SetAnchorInputState(nil)
    SetPendingAnchorSelection(entry, target, normalized)
    if self.moverPanel then
        self.moverPanel:Hide()
    end
    self:ShowAnchorPanel(entry)
    self:RefreshOverlayVisuals()
    return true
end

function Layout:ApplyAnchorTargetName(id, name)
    return self:BeginAnchorPointConfirm(id, name)
end

function Layout:ConfirmAnchorPointSelection()
    local id = self.pendingAnchorSourceId
    local entry = id and self.frames[id]
    local targetName = self.pendingAnchorTargetName
    if not entry or not targetName then return false end
    local candidate, target, _, status = ResolveAnchorTargetForEntry(id, targetName)
    if not candidate then return false end
    if not target or status == PLACEMENT_PENDING or status == PLACEMENT_FALLBACK then
        SetAnchorInputState(L("layout.position.anchor_unavailable"), "color.border.error")
        return false
    end

    local placement = self:GetPlacement(id)
    if not placement then return false end
    placement.anchor = placement.anchor or {}
    placement.offset = placement.offset or {}
    placement.anchor.point = self.pendingAnchorPoint or "CENTER"
    placement.anchor.relative = targetName
    placement.anchor.relativePoint = self.pendingAnchorRelativePoint or placement.anchor.point
    placement.offset.x = 0
    placement.offset.y = 0

    local applied, reason = self:CommitPlacementOrRestore(
        id,
        placement,
        "anchor"
    )
    if not applied then
        ReportPlacementError(reason)
        return false
    end

    self.pendingAnchorSourceId = nil
    self.pendingAnchorTargetName = nil
    self.pendingAnchorPoint = nil
    self.pendingAnchorRelativePoint = nil
    self:HideAnchorPanel()
    self:ShowMoverPanel(entry)
    return true
end

function Layout:CancelAnchorPointSelection()
    local id = self.pendingAnchorSourceId
    self.pendingAnchorSourceId = nil
    self.pendingAnchorTargetName = nil
    self.pendingAnchorPoint = nil
    self.pendingAnchorRelativePoint = nil
    self:HideAnchorPanel()
    if id and self.frames[id] then
        self:ShowMoverPanel(id)
    end
    return true
end

function Layout:PickAnchorTargetFromEntry(entry)
    local sourceId = self.anchorPickerEntryId
    if not sourceId or not entry then return false end

    local _, name = GetPickableAnchorTarget(ResolveEntryFrame(entry))
    if not name then
        SetAnchorInputState(L("layout.position.invalid_anchor_target"), "color.border.error")
        return false
    end
    local ok, normalized, reasonKey = EvaluateAnchorTargetCandidate(sourceId, entry)
    if not ok then
        SetAnchorInputState(L(reasonKey or "layout.position.invalid_anchor_target"), "color.border.error")
        return false
    end
    self.anchorPickerCandidate = normalized or name
    if self:BeginAnchorPointConfirm(sourceId, normalized or name) then
        self:StopAnchorTargetPicker(false)
        self:RefreshOverlayVisuals()
        return true
    end
    return false
end

function Layout:CommitAnchorTargetInput(editbox)
    local entry = GetMoverPanelEntry()
    if not entry then return false end
    return self:ApplyAnchorTargetName(entry.id, editbox and editbox:GetText() or nil)
end

function Layout:StopAnchorTargetPicker(restorePanel)
    local restoreId = self.anchorPickerEntryId
    self.anchorPickerEntryId = nil
    self.anchorPickerCandidate = nil
    self.anchorPickerWaitingForRelease = nil
    self.anchorPickerLeftDown = nil
    self.anchorPickerElapsed = nil
    if self.anchorPickerFrame then
        self.anchorPickerFrame:Hide()
        self.anchorPickerFrame:SetScript("OnUpdate", nil)
    end
    if self.anchorPickerStatusFrame then
        self.anchorPickerStatusFrame:Hide()
    end
    RefreshAnchorPickerButton()
    self:RefreshMoverBlankClickLayer()
    self:RefreshOverlayVisuals()
    if restorePanel and restoreId and self.frames[restoreId] then
        self:ShowMoverPanel(restoreId)
    end
end

function Layout:StartAnchorTargetPicker(id)
    local entry = self.frames[id]
    if not entry or not ResolveEntryFrame(entry) or (P.InCombat and P.InCombat()) then return false end
    if self.soloMoverId then self:SetMoverSolo(nil) end
    if self.quickMoverMatches then
        -- 从「只看」进入时，原范围可能没有当前框体。拾取期间保留来源，关闭微调后再收起。
        if self.focusMovers and not self:IsEditMoverVisible(entry) then self.revealedMover = entry end
        self:SetQuickMoverFilter(nil)
    end
    if self.HideMoverFilterPanel then self:HideMoverFilterPanel() end
    if self.CloseMoverFinder then self:CloseMoverFinder() end

    local picker = self.anchorPickerFrame
    if not picker then
        picker = CreateFrame("Frame", "YUI_LayoutAnchorPicker", UIParent)
        picker.yuiLayoutInternal = true
        picker:SetAllPoints(UIParent)
        if picker.EnableMouse then picker:EnableMouse(false) end
        self.anchorPickerFrame = picker
    end

    self.anchorPickerEntryId = id
    self.anchorPickerCandidate = nil
    self.anchorPickerWaitingForRelease = IsMouseButtonDown and IsMouseButtonDown("LeftButton") or false
    self.anchorPickerLeftDown = self.anchorPickerWaitingForRelease
    self.anchorPickerElapsed = 0
    if self.anchorPanel then self.anchorPanel:Hide() end
    self.anchorPanelOpen = false
    if self.moverPanel then self.moverPanel:Hide() end
    picker:SetScript("OnUpdate", function(_, elapsed) Layout:UpdateAnchorTargetPicker(elapsed) end)
    if picker.EnableKeyboard then picker:EnableKeyboard(true) end
    if picker.SetPropagateKeyboardInput then picker:SetPropagateKeyboardInput(true) end
    picker:SetScript("OnKeyDown", function(_, key)
        if key == "ESCAPE" then
            Layout:StopAnchorTargetPicker(true)
        end
    end)
    picker:Show()
    RefreshAnchorPickerButton()
    SetAnchorInputState(L("layout.position.pick_active"), "color.border.focus")
    self:RefreshMoverBlankClickLayer()
    self:RefreshOverlayVisuals()
    return true
end

function Layout:UpdateAnchorTargetPicker(elapsed)
    local id = self.anchorPickerEntryId
    if not id then return end

    self.anchorPickerElapsed = (self.anchorPickerElapsed or 0) + (elapsed or 0)
    if self.anchorPickerElapsed >= MOVER_REFRESH_INTERVAL then
        self.anchorPickerElapsed = 0
        local focus = GetCurrentMouseFrame()
        local overlayEntry = GetLayoutOverlayEntry(focus)
        local _, name
        if overlayEntry then
            _, name = GetPickableAnchorTarget(ResolveEntryFrame(overlayEntry))
        else
            _, name = GetPickableAnchorTarget(focus)
        end
        self.anchorPickerCandidate = name
    end

    if not IsMouseButtonDown then return end
    local leftDown = IsMouseButtonDown("LeftButton") == true
    if self.anchorPickerWaitingForRelease then
        if not leftDown then
            self.anchorPickerWaitingForRelease = nil
        end
    elseif leftDown and not self.anchorPickerLeftDown and self.anchorPickerCandidate then
        local name = self.anchorPickerCandidate
        local focus = GetCurrentMouseFrame()
        local overlayEntry = GetLayoutOverlayEntry(focus)
        if overlayEntry and overlayEntry.overlay then
            SuppressNextOverlayClick(overlayEntry.overlay)
            self:PickAnchorTargetFromEntry(overlayEntry)
        elseif self:BeginAnchorPointConfirm(id, name) then
            self:StopAnchorTargetPicker(false)
            self:RefreshOverlayVisuals()
        end
    end
    self.anchorPickerLeftDown = leftDown
end

local function CreatePanelLabel(parent, text, x, y, width)
    local label = GUI2:CreateText(parent, text, "font.size.md", "color.text.secondary")
    label:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y - 5)
    label:SetWidth(width)
    label:SetJustifyH("LEFT")
    label:SetWordWrap(false)
    return label
end

local function CreateAnchorGridLine(parent)
    local line = GUI2:CreateTexture(parent, "color.border.subtle", "BACKGROUND")
    if line.SetAlpha then line:SetAlpha(0.78) end
    return line
end

local function SetAnchorGridTexturePaint(texture, paint)
    if not texture then return end
    if GUI2.SetTexturePaintKey then
        GUI2:SetTexturePaintKey(texture, paint)
    elseif texture.SetVertexColor and GUI2.GetColor then
        texture:SetVertexColor(GUI2:GetColor(paint))
    end
end

local function RefreshAnchorPointGridVisual(frame)
    if not frame then return end
    local disabled = frame.gui2Disabled == true
    local borderPaint = frame.hoverPoint and not disabled and "color.border.accent" or "color.border.subtle"
    local borderAlpha = disabled and 0.30 or (frame.hoverPoint and 0.95 or 0.78)

    if frame.borderLines then
        for _, line in ipairs(frame.borderLines) do
            SetAnchorGridTexturePaint(line, borderPaint)
            if line.SetAlpha then line:SetAlpha(borderAlpha) end
        end
    end

    if frame.buttons then
        for _, button in ipairs(frame.buttons) do
            local selected = button.anchorPointValue == frame.value
            local hovered = button.anchorPointValue == frame.hoverPoint
            local paint = "color.text.secondary"
            local alpha = 1
            if disabled then
                paint = "color.text.disabled"
                alpha = 0.35
            elseif selected then
                paint = "color.accent.primary"
            elseif hovered then
                paint = "color.text.primary"
            end
            SetAnchorGridTexturePaint(button.anchorPointDot, paint)
            if button.anchorPointDot and button.anchorPointDot.SetAlpha then
                button.anchorPointDot:SetAlpha(alpha)
            end
        end
    end
end

local function CreateAnchorPointGrid(parent, opts)
    opts = opts or {}
    local width = opts.width or 128
    local titleHeight = 18
    local hitSize = opts.hitSize or 22
    local dotSize = opts.dotSize or 8
    local rectWidth = math_min(opts.rectWidth or 104, width - 14)
    local rectHeight = opts.rectHeight or 62
    local rectX = Round((width - rectWidth) / 2)
    local rectY = -(titleHeight + 14)
    local height = opts.height or (titleHeight + 14 + rectHeight + 8)
    local frame = GUI2:CreateFrame(parent, {
        width = width,
        height = height,
    })
    frame.buttons = {}
    frame.borderLines = {}
    frame.value = opts.value or "CENTER"
    frame.onChange = opts.set

    local title = GUI2:CreateText(frame, opts.label or "", "font.size.sm", "color.text.secondary")
    title:SetPoint("TOPLEFT", frame, "TOPLEFT", 0, 0)
    title:SetPoint("TOPRIGHT", frame, "TOPRIGHT", 0, 0)
    title:SetJustifyH("CENTER")
    title:SetWordWrap(false)
    frame.title = title

    local lineSize = 1
    local top = CreateAnchorGridLine(frame)
    top:SetPoint("TOPLEFT", frame, "TOPLEFT", rectX, rectY)
    top:SetSize(rectWidth, lineSize)
    frame.borderLines[#frame.borderLines + 1] = top

    local bottom = CreateAnchorGridLine(frame)
    bottom:SetPoint("TOPLEFT", frame, "TOPLEFT", rectX, rectY - rectHeight)
    bottom:SetSize(rectWidth, lineSize)
    frame.borderLines[#frame.borderLines + 1] = bottom

    local left = CreateAnchorGridLine(frame)
    left:SetPoint("TOPLEFT", frame, "TOPLEFT", rectX, rectY)
    left:SetSize(lineSize, rectHeight)
    frame.borderLines[#frame.borderLines + 1] = left

    local right = CreateAnchorGridLine(frame)
    right:SetPoint("TOPLEFT", frame, "TOPLEFT", rectX + rectWidth, rectY)
    right:SetSize(lineSize, rectHeight)
    frame.borderLines[#frame.borderLines + 1] = right

    local pointX = {
        rectX,
        Round(rectX + (rectWidth / 2)),
        rectX + rectWidth,
    }
    local pointY = {
        rectY,
        Round(rectY - (rectHeight / 2)),
        rectY - rectHeight,
    }

    for index, point in ipairs(ANCHOR_POINTS or {}) do
        local col = ((index - 1) % 3)
        local row = math_floor((index - 1) / 3)
        local button = GUI2:CreateButtonFrame(frame, {
            width = hitSize,
            height = hitSize,
        })
        button:SetPoint("CENTER", frame, "TOPLEFT", pointX[col + 1], pointY[row + 1])
        button.anchorPointValue = point
        local dot = GUI2:CreateTexture(button, nil, "ARTWORK")
        dot:SetSize(dotSize, dotSize)
        dot:SetPoint("CENTER")
        button.anchorPointDot = dot
        button:SetScript("OnClick", function(self)
            if frame.gui2Disabled then return end
            if GameTooltip and GameTooltip:IsOwned(self) then
                YUI.HideGameTooltip()
            end
            frame:SetValue(self.anchorPointValue)
        end)
        button:SetScript("OnEnter", function(self)
            if frame.gui2Disabled then return end
            local value = self.anchorPointValue
            frame.hoverPoint = value
            RefreshAnchorPointGridVisual(frame)
            if GameTooltip then
                GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
                GameTooltip:SetText(L("layout.position.select_anchor_point") .. ": " .. DisplayAnchorPoint(value))
                GameTooltip:Show()
            end
        end)
        button:SetScript("OnLeave", function(self)
            if frame.hoverPoint == self.anchorPointValue then
                frame.hoverPoint = nil
            end
            RefreshAnchorPointGridVisual(frame)
            if GameTooltip and GameTooltip:IsOwned(self) then
                YUI.HideGameTooltip()
            end
        end)
        frame.buttons[#frame.buttons + 1] = button
    end

    function frame:SetValue(value, silent)
        self.value = value or "CENTER"
        RefreshAnchorPointGridVisual(self)
        if not silent and self.onChange then
            self.onChange(self.value)
        end
    end

    function frame:SetDisabled(disabled)
        self.gui2Disabled = disabled and true or false
        for _, button in ipairs(self.buttons) do
            button.gui2Disabled = self.gui2Disabled
            if self.gui2Disabled then
                if GameTooltip and GameTooltip:IsOwned(button) then
                    YUI.HideGameTooltip()
                end
                if button.Disable then button:Disable() end
            elseif button.Enable then
                button:Enable()
            end
        end
        if self.gui2Disabled then self.hoverPoint = nil end
        RefreshAnchorPointGridVisual(self)
    end

    frame:SetValue(frame.value, true)
    return frame
end

local function CommitOffsetInput(axis, editbox)
    local entry = GetMoverPanelEntry()
    if not entry or not editbox then return false end
    if Layout.IsPlacementReady and not Layout:IsPlacementReady(entry.id) then
        Layout:RefreshMovementWidgets()
        return false
    end

    local value = tonumber(editbox:GetText())
    if not value then
        Layout:RefreshMovementWidgets()
        return false
    end
    value = math_max(OFFSET_MIN, math_min(OFFSET_MAX, Round(value)))

    local patch = {}
    patch[axis] = value
    local applied, reason = Layout:PatchPlacement(entry.id, patch)
    if not applied then
        ReportPlacementError(reason)
        Layout:RefreshMovementWidgets()
        return false
    end
    SetAnchorInputState(nil)
    return true
end

local function AddNudgeButton(parent, widgets, dx, dy, x, y, direction)
    local button = GUI2.Form:CreateButton(parent, {
        text = "",
        width = 28,
        height = 24,
        tone = "default",
        onClick = function()
            local entry = GetMoverPanelEntry()
            if entry and (not Layout.IsPlacementReady or Layout:IsPlacementReady(entry.id)) then
                local applied, reason = Layout:NudgeFrame(entry.id, dx, dy)
                if not applied then
                    ReportPlacementError(reason)
                else
                    SetAnchorInputState(nil)
                end
            end
        end,
    })
    button:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y)
    if button.text then button.text:SetText("") end
    local icon = button:CreateTexture(nil, "ARTWORK")
    icon:SetTexture(ARROW_TEXTURE)
    if icon.SetBlendMode then icon:SetBlendMode("BLEND") end
    icon:SetSize(13, 13)
    icon:SetPoint("CENTER")
    SetArrowDirection(icon, direction)
    if icon.SetVertexColor then
        if GUI2 and GUI2.GetColor then
            icon:SetVertexColor(GUI2:GetColor("color.text.accent"))
        else
            icon:SetVertexColor(0.2, 0.72, 1, 1)
        end
    end
    button.icon = icon
    widgets.nudges[#widgets.nudges + 1] = button
    return button
end

function Layout:CreateMoverPanel()
    if self.moverPanel then return self.moverPanel end
    if not GUI2 or not GUI2.Form then return nil end

    local width = 400
    local height = 236
    local padding = 14
    local panel = GUI2:CreateFrame(UIParent, {
        name = "YUI_LayoutMoverPanel",
        template = "BackdropTemplate",
        width = width,
        height = height,
        clamped = true,
        frameStrata = MOVER_PANEL_STRATA,
        frameLevel = MOVER_PANEL_LEVELS.mover,
        toplevel = false,
    })
    panel:SetSize(width, height)
    panel.yuiLayoutInternal = true
    panel:EnableMouse(true)
    if panel.SetBackdrop then
        panel:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8" })
        panel:SetBackdropColor(0.06, 0.07, 0.09, 1)
    end
    if GUI2.CreateBorder then GUI2:CreateBorder(panel, SELECTED_BORDER) end
    if GUI2.InitStaticCorners then GUI2:InitStaticCorners(panel, {}, "panel") end

    local widgets = self.moverPanelWidgets or {}
    self.moverPanelWidgets = widgets

    local title = GUI2:CreateText(panel, "", "font.size.lg", "color.text.accent")
    title:SetPoint("TOPLEFT", panel, "TOPLEFT", padding, -11)
    title:SetPoint("TOPRIGHT", panel, "TOPRIGHT", -48, -11)
    title:SetJustifyH("LEFT")
    title:SetWordWrap(true)
    widgets.title = title

    local close = GUI2:CreateCloseButton(panel, function()
        Layout:HideMoverPanel()
    end)
    close:SetPoint("TOPRIGHT", panel, "TOPRIGHT", -12, -8)
    widgets.close = close

    CreatePanelLabel(panel, "X", padding, -44, 24)
    local offsetX = GUI2.Form:CreateEditBox(panel, {
        width = 84,
        height = 26,
        text = "0",
        onFocusLost = function(editbox)
            CommitOffsetInput("x", editbox)
        end,
    })
    offsetX:SetPoint("TOPLEFT", panel, "TOPLEFT", padding + 28, -44)
    offsetX:SetJustifyH("CENTER")
    offsetX:SetScript("OnEnterPressed", function(editbox)
        CommitOffsetInput("x", editbox)
        editbox:ClearFocus()
    end)
    offsetX:SetScript("OnEscapePressed", function(editbox)
        Layout:RefreshMovementWidgets()
        editbox:ClearFocus()
    end)
    widgets.offsetX = offsetX

    CreatePanelLabel(panel, "Y", padding, -78, 24)
    local offsetY = GUI2.Form:CreateEditBox(panel, {
        width = 84,
        height = 26,
        text = "0",
        onFocusLost = function(editbox)
            CommitOffsetInput("y", editbox)
        end,
    })
    offsetY:SetPoint("TOPLEFT", panel, "TOPLEFT", padding + 28, -78)
    offsetY:SetJustifyH("CENTER")
    offsetY:SetScript("OnEnterPressed", function(editbox)
        CommitOffsetInput("y", editbox)
        editbox:ClearFocus()
    end)
    offsetY:SetScript("OnEscapePressed", function(editbox)
        Layout:RefreshMovementWidgets()
        editbox:ClearFocus()
    end)
    widgets.offsetY = offsetY

    local resetWidth = 76
    local nudgeGroupWidth = 88
    local rightSafe = 20
    widgets.nudges = {}
    local nudgeX = width - padding - rightSafe - nudgeGroupWidth
    local nudgeY = -44
    AddNudgeButton(panel, widgets, 0, 1, nudgeX + 30, nudgeY, "up")
    AddNudgeButton(panel, widgets, -1, 0, nudgeX, nudgeY - 28, "left")
    AddNudgeButton(panel, widgets, 1, 0, nudgeX + 60, nudgeY - 28, "right")
    AddNudgeButton(panel, widgets, 0, -1, nudgeX + 30, nudgeY - 28, "down")

    local anchorY = -112
    local labelWidth = 78
    local controlX = padding + labelWidth
    local selectWidth = 72
    local targetWidth = width - padding * 2 - labelWidth - selectWidth - 8
    CreatePanelLabel(panel, L("layout.position.anchor_target"), padding, anchorY, labelWidth)
    local anchorTarget = GUI2.Form:CreateDropdown(panel, {
        width = targetWidth,
        menuWidth = 280,
        height = 26,
        searchable = function()
            return P.ResolveSpecValue(GetMoverPanelEntry(), "strictAnchorTargets", false) ~= true
        end,
        searchPlaceholder = L("layout.anchor_target.search"),
        searchEmptyText = L("layout.anchor_target.empty"),
        options = function()
            return BuildAnchorTargetOptions(GetMoverPanelEntry())
        end,
        getMenuOptions = function(options)
            return P.BuildAnchorTargetMenu(GetMoverPanelEntry(), options)
        end,
        get = function()
            local placement = GetMoverPanelPlacement(GetMoverPanelEntry())
            return placement and placement.anchor and placement.anchor.relative or "UIParent"
        end,
        set = function(value)
            local entry = GetMoverPanelEntry()
            if entry and not Layout:BeginAnchorPointConfirm(entry.id, value) then
                local placement = GetMoverPanelPlacement(entry)
                widgets.anchorTarget:SetValue(placement and placement.anchor.relative or "UIParent", true)
            end
        end,
    })
    anchorTarget:SetPoint("TOPLEFT", panel, "TOPLEFT", controlX, anchorY)
    widgets.anchorTarget = anchorTarget

    local pickAnchor = GUI2.Form:CreateButton(panel, {
        text = L("layout.action.select_anchor_target"),
        width = selectWidth,
        height = 26,
        tone = "default",
        onClick = function()
            local entry = GetMoverPanelEntry()
            if entry then Layout:StartAnchorTargetPicker(entry.id) end
        end,
    })
    pickAnchor:SetPoint("LEFT", anchorTarget, "RIGHT", 8, 0)
    widgets.pickAnchor = pickAnchor

    local pointY = -148
    local summaryWidth = 100
    CreatePanelLabel(panel, L("layout.position.point"), padding, pointY, labelWidth)
    local pointSummary = GUI2.Form:CreateButton(panel, {
        text = "",
        width = summaryWidth,
        height = 26,
        tone = "default",
        onClick = function()
            local entry = GetMoverPanelEntry()
            local placement = GetMoverPanelPlacement(entry)
            local target = placement and placement.anchor and placement.anchor.relative or "UIParent"
            if entry then Layout:BeginAnchorPointConfirm(entry.id, target) end
        end,
    })
    pointSummary:SetPoint("TOPLEFT", panel, "TOPLEFT", controlX, pointY)
    widgets.pointSummary = pointSummary

    local relativeLabelX = controlX + summaryWidth + 16
    CreatePanelLabel(panel, L("layout.position.target_point"), relativeLabelX, pointY, 76)
    local relativePointSummary = GUI2.Form:CreateButton(panel, {
        text = "",
        width = summaryWidth,
        height = 26,
        tone = "default",
        onClick = function()
            local entry = GetMoverPanelEntry()
            local placement = GetMoverPanelPlacement(entry)
            local target = placement and placement.anchor and placement.anchor.relative or "UIParent"
            if entry then Layout:BeginAnchorPointConfirm(entry.id, target) end
        end,
    })
    relativePointSummary:SetPoint("TOPLEFT", panel, "TOPLEFT", relativeLabelX + 76, pointY)
    widgets.relativePointSummary = relativePointSummary

    local hint = GUI2:CreateText(panel, L("layout.hint.mousewheel_nudge"), "font.size.sm", "color.text.secondary")
    hint:SetPoint("BOTTOMLEFT", panel, "BOTTOMLEFT", padding, 18)
    hint:SetWidth(94)
    hint:SetJustifyH("LEFT")
    hint:SetWordWrap(false)
    widgets.wheelHint = hint

    local solo = GUI2.Form:CreateButton(panel, {
        text = L("layout.find.solo"), width = 128, height = 24, tone = "default",
        onClick = function()
            local entry = GetMoverPanelEntry()
            if not entry or not Layout.editing or P.InCombat() then return end
            if Layout.soloMoverId then Layout:SetMoverSolo(nil) else Layout:SetMoverSolo(entry.id) end
        end,
    })
    solo:SetPoint("BOTTOM", panel, "BOTTOM", 0, 14)
    widgets.solo = solo

    local reset = GUI2.Form:CreateButton(panel, {
        text = L("layout.action.reset_short"),
        width = resetWidth,
        height = 24,
        tone = "default",
        onClick = function()
            local entry = GetMoverPanelEntry()
            if not entry then return end
            local entryId = entry.id
            if YUI.Settings and YUI.Settings.ShowConfirmPopup then
                YUI.Settings:ShowConfirmPopup(L("layout.confirm.reset_selected"), function()
                    if Layout.frames[entryId] then Layout:ResetFrame(entryId) end
                end, {
                    titleText = L("layout.action.reset_selected"),
                    acceptTone = "danger",
                    cancelTone = "default",
                })
            else
                Layout:ResetFrame(entryId)
            end
        end,
    })
    reset:SetPoint("BOTTOMRIGHT", panel, "BOTTOMRIGHT", -padding, 14)
    widgets.reset = reset

    panel:Hide()
    self.moverPanel = panel
    return panel
end

function Layout:CreateAnchorPanel()
    if self.anchorPanel then return self.anchorPanel end
    if not GUI2 or not GUI2.Form then return nil end

    local width = 392
    local height = 224
    local padding = 14
    local contentWidth = width - padding * 2
    local panel = GUI2:CreateFrame(UIParent, {
        name = "YUI_LayoutAnchorPanel",
        template = "BackdropTemplate",
        width = width,
        height = height,
        clamped = true,
        frameStrata = MOVER_PANEL_STRATA,
        frameLevel = MOVER_PANEL_LEVELS.anchor,
        toplevel = false,
    })
    panel:SetSize(width, height)
    panel.yuiLayoutInternal = true
    panel:EnableMouse(true)
    if panel.SetBackdrop then
        panel:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8" })
        panel:SetBackdropColor(0.05, 0.06, 0.08, 1)
    end
    if GUI2.CreateBorder then GUI2:CreateBorder(panel, SELECTED_BORDER) end
    if GUI2.InitStaticCorners then GUI2:InitStaticCorners(panel, {}, "panel") end

    local widgets = self.moverPanelWidgets or {}
    self.moverPanelWidgets = widgets

    local title = GUI2:CreateText(panel, L("layout.action.anchor_settings"), "font.size.md", "color.text.primary")
    title:SetPoint("TOPLEFT", panel, "TOPLEFT", padding, -12)
    title:SetPoint("TOPRIGHT", panel, "TOPRIGHT", -42, -12)
    title:SetJustifyH("LEFT")
    title:SetWordWrap(false)
    widgets.anchorPanelTitle = title

    local close = GUI2:CreateCloseButton(panel, function()
        Layout:CancelAnchorPointSelection()
    end)
    close:SetPoint("TOPRIGHT", panel, "TOPRIGHT", -8, -8)
    widgets.anchorClose = close

    local summary = GUI2:CreateText(panel, "", "font.size.sm", "color.text.secondary")
    summary:SetPoint("TOPLEFT", panel, "TOPLEFT", padding, -40)
    summary:SetWidth(contentWidth)
    summary:SetJustifyH("LEFT")
    summary:SetWordWrap(false)
    widgets.anchorSummary = summary

    local anchorStatus = GUI2:CreateText(panel, "", "font.size.sm", "color.state.warning")
    anchorStatus:SetPoint("TOPLEFT", summary, "BOTTOMLEFT", 0, -4)
    anchorStatus:SetWidth(contentWidth)
    anchorStatus:SetJustifyH("LEFT")
    anchorStatus:SetWordWrap(false)
    anchorStatus:Hide()
    widgets.anchorStatus = anchorStatus

    local y = -78
    local gridGap = 20
    local gridWidth = math_floor((contentWidth - gridGap) / 2)
    local gridHeight = 114
    local point = CreateAnchorPointGrid(panel, {
        width = gridWidth,
        height = gridHeight,
        label = L("layout.position.point"),
        set = function(value)
            Layout.pendingAnchorPoint = value
            Layout:RefreshMovementWidgets()
        end,
    })
    point:SetPoint("TOPLEFT", panel, "TOPLEFT", padding, y)
    widgets.point = point

    local relativePoint = CreateAnchorPointGrid(panel, {
        width = gridWidth,
        height = gridHeight,
        label = L("layout.position.target_point"),
        set = function(value)
            Layout.pendingAnchorRelativePoint = value
            Layout:RefreshMovementWidgets()
        end,
    })
    relativePoint:SetPoint("TOPLEFT", point, "TOPRIGHT", gridGap, 0)
    widgets.relativePoint = relativePoint

    local confirm = GUI2.Form:CreateButton(panel, {
        text = L("common.confirm"),
        width = 112,
        height = 26,
        tone = "accent",
        onClick = function()
            Layout:ConfirmAnchorPointSelection()
        end,
    })
    confirm:SetPoint("BOTTOMRIGHT", panel, "BOTTOMRIGHT", -padding, 12)
    widgets.anchorConfirm = confirm

    local cancel = GUI2.Form:CreateButton(panel, {
        text = L("common.cancel"),
        width = 112,
        height = 26,
        tone = "default",
        onClick = function()
            Layout:CancelAnchorPointSelection()
        end,
    })
    cancel:SetPoint("RIGHT", confirm, "LEFT", -8, 0)
    widgets.anchorCancel = cancel

    panel:Hide()
    self.anchorPanel = panel
    return panel
end

function Layout:PositionMoverPanel(entry)
    local panel = self.moverPanel
    local overlay = entry and entry.overlay
    if not panel or not overlay or not overlay:IsShown() then return end

    PositionPanelNearFrame(panel, overlay)
    if self.anchorPanel and self.anchorPanel:IsShown() then
        self:PositionAnchorPanel(entry)
    end
end

function Layout:PositionAnchorPanel(entry)
    local panel = self.anchorPanel
    if not panel then return end

    local anchor = self.moverPanel and self.moverPanel:IsShown() and self.moverPanel or (entry and entry.overlay)
    if not anchor then return end
    PositionPanelNearFrame(panel, anchor)
end

function Layout:ShowAnchorPanel(entryOrId)
    if not self.editing then return false end
    local entry = type(entryOrId) == "string" and self.frames[entryOrId] or entryOrId or GetMoverPanelEntry()
    if not entry then return false end

    local panel = self:CreateAnchorPanel()
    if not panel then return false end
    if self.pendingAnchorSourceId ~= entry.id or not self.pendingAnchorTargetName then
        local placement = self:GetPlacement(entry.id)
        local targetName = placement and placement.anchor and placement.anchor.relative or "UIParent"
        local resolvedEntry, target, normalized = ResolveAnchorTargetForEntry(entry.id, targetName)
        if not resolvedEntry then return false end
        SetPendingAnchorSelection(entry, target, normalized)
    end
    self.anchorPanelOpen = true
    panel.entryId = entry.id
    panel.targetName = self.pendingAnchorTargetName
    panel:Show()
    self:PositionAnchorPanel(entry)
    self:RefreshMovementWidgets()
    return true
end

function Layout:HideAnchorPanel()
    self.anchorPanelOpen = false
    self:StopAnchorTargetPicker()
    if self.anchorPanel then
        self.anchorPanel.entryId = nil
        self.anchorPanel.targetName = nil
        self.anchorPanel:Hide()
    end
    self.pendingAnchorSourceId = nil
    self.pendingAnchorTargetName = nil
    self.pendingAnchorPoint = nil
    self.pendingAnchorRelativePoint = nil
    if self.moverPanel and self.moverPanel:IsShown() then
        self:RefreshMovementWidgets()
    end
    self:RefreshMoverBlankClickLayer()
end

local function CloseAnchorMenu()
    local widgets = Layout.moverPanelWidgets
    local dropdown = GUI2 and GUI2.DropdownFrame
    if dropdown and widgets and widgets.anchorTarget and dropdown.anchor == widgets.anchorTarget then
        GUI2:CloseDropdown(false)
    end
end

function Layout:ShowMoverPanel(entryOrId)
    if not self.editing then return false end
    local entry = type(entryOrId) == "string" and self.frames[entryOrId] or entryOrId
    if not entry or not entry.overlay or not entry.overlay:IsShown() then return false end
    if self.revealedMover and self.revealedMover ~= entry then self:HideMoverPanel() end

    local panel = self:CreateMoverPanel()
    if not panel then return false end
    if self.HideMoverFilterPanel then self:HideMoverFilterPanel() end
    PositionControlPanel(self.controlPanel, entry)
    local keepAnchorPanelOpen = self.anchorPanelOpen == true and self.anchorPanel and self.anchorPanel:IsShown()
    if self.anchorPickerEntryId and self.anchorPickerEntryId ~= entry.id then
        self:StopAnchorTargetPicker()
    end
    if self.moverPanelEntryId ~= entry.id then CloseAnchorMenu() end
    self.moverPanelEntryId = entry.id
    panel.entryId = entry.id
    panel:Show()
    self:PositionMoverPanel(entry)
    self:RefreshMovementWidgets()
    if keepAnchorPanelOpen then
        self:ShowAnchorPanel(entry)
    end
    self:RefreshMoverBlankClickLayer()
    return true
end

function Layout:RefreshDraggingMover(entry, force)
    if not entry then return end

    local now = GetTime and GetTime() or nil
    if not force and now and self.nextMoverPanelRefresh and now < self.nextMoverPanelRefresh then
        return
    end
    if now then
        self.nextMoverPanelRefresh = now + MOVER_REFRESH_INTERVAL
    end

    local placement = CaptureMoverPlacement(entry)
    if not placement then return end
    self.moverPanelLiveId = entry.id
    self.moverPanelLivePlacement = placement
    if RefreshDragCoordinateInfo then
        RefreshDragCoordinateInfo(entry, placement)
    end
    if self.moverPanelEntryId == entry.id and self.moverPanel and self.moverPanel:IsShown() then
        self:PositionMoverPanel(entry)
        self:RefreshMovementWidgets()
    end
    if self.selectedId == entry.id then
        self:RefreshAnchorLine()
    end
end

function Layout:HideMoverPanel(id)
    if id and self.moverPanelEntryId ~= id then return end
    CloseAnchorMenu()
    local closedEntryId = self.moverPanelEntryId
    local deselectClosedEntry = closedEntryId and self.selectedId == closedEntryId
    if not self.editing then
        if HideDragCoordinateInfo then HideDragCoordinateInfo() end
        if self.hoverInfoFrame then self.hoverInfoFrame:Hide() end
        self.hoveredId = nil
    end
    self.anchorPanelOpen = false
    if self.anchorPanel then
        self.anchorPanel.entryId = nil
        self.anchorPanel.targetName = nil
        self.anchorPanel:Hide()
    end
    self:StopAnchorTargetPicker()
    self.pendingAnchorSourceId = nil
    self.pendingAnchorTargetName = nil
    self.pendingAnchorPoint = nil
    self.pendingAnchorRelativePoint = nil
    self.moverPanelEntryId = nil
    if self.controlPanel and self.controlPanel.avoidingTarget then PositionControlPanel(self.controlPanel) end
    self.moverPanelLiveId = nil
    self.moverPanelLivePlacement = nil
    if self.moverPanel then
        self.moverPanel.entryId = nil
        self.moverPanel:Hide()
    end
    if self.revealedMover then self:EndMoverReveal() end
    if self.soloMoverId then self:SetMoverSolo(nil) end
    if deselectClosedEntry then
        self.selectedId = nil
        self:RefreshOverlayVisuals()
        self:RefreshControlPanel()
        self:RefreshSettingsPanel()
    end
    self:RefreshMoverBlankClickLayer()
end

local function RenderRegisteredOptions(parent, entry)
    local options = entry and (entry.options or entry.spec.options)
    if not options then return 0 end
    if type(options) == "function" then
        local ok, width, height = SafeCall("Layout:renderOptions:" .. tostring(entry.id), options, parent, entry, Layout)
        if ok then return tonumber(height) or 0 end
        return 0
    end
    if type(options) == "table" and YUI.Settings and YUI.Settings.RenderConfig then
        YUI.Settings:RenderConfig(parent, options)
        return 180
    end
    return 0
end

local function RenderSettings(parent)
    if not GUI2 then return end
    local widgets = {}
    Layout.settingsWidgets = widgets

    local width = math_min(parent:GetWidth() or 720, 720)
    local root = GUI2:CreateFrame(parent, { width = width, height = 1 })
    root:SetPoint("TOPLEFT", parent, "TOPLEFT", 0, 0)

    local y = 0
    local title = GUI2:CreateText(root, L("settings.layout.title"), "font.size.xl", "color.text.primary")
    title:SetPoint("TOPLEFT", root, "TOPLEFT", 0, y)
    y = y - 28

    local desc = GUI2:CreateText(root, L("settings.layout.desc"), "font.size.md", "color.text.secondary")
    desc:SetPoint("TOPLEFT", root, "TOPLEFT", 0, y)
    desc:SetWidth(width - 8)
    desc:SetJustifyH("LEFT")
    y = y - 44

    local open = GUI2.Form:CreateButton(root, {
        text = L("layout.action.open"),
        width = 116,
        onClick = function() Layout:OpenEditMode("settings") end,
    })
    open:SetPoint("TOPLEFT", root, "TOPLEFT", 0, y)

    local close = GUI2.Form:CreateButton(root, {
        text = L("layout.action.close"),
        width = 116,
        tone = "default",
        onClick = function() Layout:CloseEditMode("settings") end,
    })
    close:SetPoint("LEFT", open, "RIGHT", 10, 0)

    local resetAll = GUI2.Form:CreateButton(root, {
        text = L("layout.action.reset_all"),
        width = 116,
        tone = "default",
        onClick = function() Layout:ResetAllFrames() end,
    })
    resetAll:SetPoint("LEFT", close, "RIGHT", 10, 0)
    y = y - 42

    local snap = GUI2.Form:CreateCheckbox(root, {
        label = L("layout.option.snap"),
        width = 160,
        get = function() return GetOptions().snap end,
        set = function(value) GetOptions().snap = value and true or false end,
    })
    snap:SetPoint("TOPLEFT", root, "TOPLEFT", 0, y)

    local grid = GUI2.Form:CreateCheckbox(root, {
        label = L("layout.option.grid"),
        width = 160,
        get = function() return GetOptions().showGrid end,
        set = function(value)
            GetOptions().showGrid = value and true or false
            Layout:UpdateGrid()
        end,
    })
    grid:SetPoint("LEFT", snap, "RIGHT", 12, 0)

    local density = GUI2.Form:CreateDropdown(root, {
        width = 140, menuWidth = 164, tooltip = L("layout.option.grid_density.tip"),
        options = GetGridDensityOptions,
        get = GetGridDensity,
        set = SetGridDensity,
    })
    density:SetPoint("LEFT", grid, "RIGHT", 12, 0)

    y = y - 44

    local selected = GUI2:CreateText(root, "", "font.size.md", "color.text.primary")
    selected:SetPoint("TOPLEFT", root, "TOPLEFT", 0, y)
    selected:SetWidth(width)
    selected:SetJustifyH("LEFT")
    widgets.selectedText = selected
    y = y - 30

    local actionsRow = GUI2:CreateFrame(root, { width = width, height = 30 })
    actionsRow:SetPoint("TOPLEFT", root, "TOPLEFT", 0, y)

    local resetSelected = GUI2.Form:CreateButton(actionsRow, {
        text = L("layout.action.reset_selected"),
        width = 126,
        tone = "default",
        onClick = function() if Layout.selectedId then Layout:ResetFrame(Layout.selectedId) end end,
    })
    resetSelected:SetPoint("LEFT", actionsRow, "LEFT", 0, 0)

    local plugin = GUI2.Form:CreateButton(actionsRow, {
        text = L("layout.action.plugin_settings"),
        width = 126,
        tone = "default",
        onClick = function() if Layout.selectedId then Layout:OpenPluginSettings(Layout.selectedId) end end,
    })
    plugin:SetPoint("LEFT", resetSelected, "RIGHT", 10, 0)
    y = y - 42

    local divider = GUI2:CreateDivider(root, width, nil, L("settings.layout.frames"), true)
    divider:SetPoint("TOPLEFT", root, "TOPLEFT", 0, y)
    y = y - 28

    widgets.frameButtons = {}
    if #Layout.order == 0 then
        local empty = GUI2:CreateText(root, L("settings.layout.no_frames"), "font.size.md", "color.text.secondary")
        empty:SetPoint("TOPLEFT", root, "TOPLEFT", 0, y)
        y = y - 28
    else
        for _, id in ipairs(Layout.order) do
            local entry = Layout.frames[id]
            local button = GUI2.Form:CreateButton(root, {
                text = entry.spec.title or id,
                width = width,
                height = 26,
                tone = "default",
                onClick = function()
                    Layout:SelectFrame(id)
                end,
            })
            button:SetPoint("TOPLEFT", root, "TOPLEFT", 0, y)
            widgets.frameButtons[id] = button
            y = y - 32
        end
    end

    local optionsParent = GUI2:CreateFrame(root, { width = width, height = 1 })
    optionsParent:SetPoint("TOPLEFT", root, "TOPLEFT", 0, y - 4)
    widgets.optionsParent = optionsParent
    local entry = Layout.selectedId and Layout.frames[Layout.selectedId]
    local optionsHeight = RenderRegisteredOptions(optionsParent, entry)
    optionsParent:SetHeight(math_max(optionsHeight, 1))
    y = y - optionsHeight - 12

    root:SetHeight(math_abs(y) + 20)
    Layout:RefreshSettingsPanel()
end
P.RenderSettings = RenderSettings

function Layout:RefreshMovementWidgets()
    local widgets = self.moverPanelWidgets
    if not widgets then return end

    local entry = GetMoverPanelEntry()
    local placement = entry and self.moverPanelLiveId == entry.id and self.moverPanelLivePlacement or nil
    placement = placement or (entry and self:GetPlacement(entry.id) or nil)
    local placementState = entry and self:GetPlacementState(entry.id) or nil
    local placementBlocked = placementState == PLACEMENT_PENDING or placementState == PLACEMENT_FALLBACK
    local disabled = placement == nil
    local anchorDisabled = disabled or not (entry and ResolveEntryFrame(entry))
        or (P.InCombat and P.InCombat()) == true
    local pendingForEntry = entry and self.pendingAnchorSourceId == entry.id
    local candidateValid, candidateReason
    if pendingForEntry and not anchorDisabled then
        local ok, _, reason, target, state = EvaluateAnchorTargetCandidate(entry.id, self.pendingAnchorTargetName)
        candidateValid = ok and target ~= nil and state ~= PLACEMENT_PENDING and state ~= PLACEMENT_FALLBACK
        candidateReason = reason or "layout.position.anchor_unavailable"
    end
    local pointDisabled = anchorDisabled or (pendingForEntry and not candidateValid)
        or (not pendingForEntry and placementBlocked)
    local controls = {
        widgets.close,
        widgets.reset,
        widgets.anchorClose,
        widgets.anchorConfirm,
        widgets.anchorCancel,
        widgets.pointSummary,
        widgets.relativePointSummary,
    }
    local placementControls = {
        widgets.offsetX,
        widgets.offsetY,
    }
    local anchorControls = {
        widgets.anchorTarget,
        widgets.pickAnchor,
    }
    if widgets.nudges then
        for _, button in ipairs(widgets.nudges) do
            controls[#controls + 1] = button
        end
    end
    for _, widget in ipairs(controls) do
        if widget and widget.SetDisabled then
            widget:SetDisabled(disabled)
        end
    end
    -- A missing old target must not lock the controls needed to replace it.
    for _, widget in ipairs(anchorControls) do
        if widget and widget.SetDisabled then
            widget:SetDisabled(anchorDisabled)
        end
    end
    if widgets.anchorConfirm and widgets.anchorConfirm.SetDisabled then
        widgets.anchorConfirm:SetDisabled(anchorDisabled or not pendingForEntry or not candidateValid)
    end
    if widgets.point and widgets.point.SetDisabled then widgets.point:SetDisabled(pointDisabled) end
    if widgets.relativePoint and widgets.relativePoint.SetDisabled then widgets.relativePoint:SetDisabled(pointDisabled) end
    for _, widget in ipairs(placementControls) do
        if widget and widget.SetDisabled then
            widget:SetDisabled(disabled or placementBlocked)
        end
    end
    if widgets.nudges then
        for _, button in ipairs(widgets.nudges) do
            if button and button.SetDisabled then button:SetDisabled(disabled or placementBlocked) end
        end
    end
    if self.moverPanel then P.SetBorderRGB(self.moverPanel, P.MOVER_COLOR_SELECTED) end
    if self.anchorPanel then P.SetBorderRGB(self.anchorPanel, P.MOVER_COLOR_SELECTED) end
    RefreshAnchorPickerButton()
    if widgets.title then
        local title = entry and (entry.spec.title or entry.id) or L("settings.layout.position")
        if entry and self.revealedMover == entry then title = title .. "  ·  " .. L("layout.find.revealed") end
        widgets.title:SetText(title)
    end
    if widgets.anchorPanelTitle then
        widgets.anchorPanelTitle:SetText(L("layout.action.anchor_settings"))
    end
    if disabled then
        SetAnchorInputState(nil)
        return
    end

    local anchor = placement.anchor or {}
    local offset = placement.offset or {}
    if widgets.anchorTarget and widgets.anchorTarget.SetValue then
        widgets.anchorTarget:SetValue(anchor.relative or "UIParent", true)
    end
    if self.anchorPickerEntryId ~= entry.id then
        if pendingForEntry then
            if candidateValid then SetAnchorInputState(nil)
            else SetAnchorInputState(L(candidateReason or "layout.position.anchor_unavailable"), "color.state.warning") end
        elseif placementState == PLACEMENT_PENDING then
            SetAnchorInputState(L("layout.position.anchor_pending") .. ": " .. DisplayAnchorTargetName(entry.pendingAnchor or ""), "color.state.warning")
        elseif placementState == PLACEMENT_FALLBACK then
            SetAnchorInputState(L("layout.position.anchor_fallback") .. ": " .. DisplayAnchorTargetName(entry.pendingAnchor or ""), "color.state.warning")
        elseif placementState == PLACEMENT_SIMULATED then
            SetAnchorInputState(L("layout.position.anchor_simulated") .. ": " .. DisplayAnchorTargetName(entry.pendingAnchor or ""), "color.state.warning")
        else
            SetAnchorInputState(nil)
        end
    end
    local displayPoint = pendingForEntry and self.pendingAnchorPoint or anchor.point or "CENTER"
    local displayRelativePoint = pendingForEntry and self.pendingAnchorRelativePoint or anchor.relativePoint or anchor.point or "CENTER"
    local displayRelative = pendingForEntry and self.pendingAnchorTargetName or anchor.relative or "UIParent"
    if widgets.anchorSummary then
        widgets.anchorSummary:SetText((entry.spec.title or entry.id) .. " -> " .. DisplayAnchorTargetName(displayRelative))
    end
    if widgets.pointSummary and widgets.pointSummary.SetText then
        widgets.pointSummary:SetText(DisplayAnchorPoint(displayPoint))
    end
    if widgets.relativePointSummary and widgets.relativePointSummary.SetText then
        widgets.relativePointSummary:SetText(DisplayAnchorPoint(displayRelativePoint))
    end
    if widgets.point and widgets.point.SetValue then
        widgets.point:SetValue(displayPoint, true)
    end
    if widgets.relativePoint and widgets.relativePoint.SetValue then
        widgets.relativePoint:SetValue(displayRelativePoint, true)
    end
    if widgets.offsetX and widgets.offsetX.SetValue and not widgets.offsetX:HasFocus() then
        widgets.offsetX:SetValue(Round(offset.x or 0), true)
    end
    if widgets.offsetY and widgets.offsetY.SetValue and not widgets.offsetY:HasFocus() then
        widgets.offsetY:SetValue(Round(offset.y or 0), true)
    end
end

function Layout:RefreshSettingsPanel()
    local widgets = self.settingsWidgets
    if not widgets then return end
    local entry = self.selectedId and self.frames[self.selectedId]
    if widgets.selectedText then
        local title = entry and (entry.spec.title or entry.id) or L("layout.none_selected")
        widgets.selectedText:SetText(L("layout.panel.selected") .. ": " .. title)
    end
    if widgets.frameButtons then
        for id, button in pairs(widgets.frameButtons) do
            if button.SetState then
                button:SetState(id == self.selectedId and "selected" or "normal")
            end
        end
    end
    self:RefreshMovementWidgets()
end
