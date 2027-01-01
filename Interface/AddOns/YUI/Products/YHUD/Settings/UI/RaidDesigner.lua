local YUI = _G.YUI
local HUD = YUI and YUI.YHUD
local UI = HUD and HUD.DesignerUI
local settings = HUD and HUD.RaidSettings
local GUI = YUI and YUI.GUI2
if not (UI and settings and GUI and GUI.Form) or UI.RefreshRaidPreview then return end
for _, factory in ipairs({ "CreateUnderlineTabs", "CreateSegmentedControl", "CreateButton", "CreateDropdown", "CreateSwitch",
    "CreateColorPicker", "CreateCheckbox", "CreateSlider", "BuildFontOutlineOptions" }) do
    if not GUI.Form[factory] then return end
end

local kinds = { "aura", "alert", "cast", "ring", "timeline" }
local palette = { "#ffd773", "#ff816b", "#82e19e", "#67ddec", "#af99f6", "#f5f8ff" }
local detailLabels = { timeline = false, cast = "icon", alert = false, ring = "spell", aura = "detail" }
local function T(key)
    return HUD:T("designer.raid." .. key)
end
local function KindName(kind)
    return HUD:T("raid.view." .. kind)
end
local function CanUsePanel()
    return UI.active and UI.designerMode == "raid" and not UI.raidEditorBlocked
        and not UI.busyKind and not UI.saving and not UI.designOperation
end
local function CanEdit()
    return CanUsePanel() and settings:IsEnabled()
end
local function GetCatalog()
    local catalog = HUD.RaidCatalog
    if not (catalog and catalog.GetRaid and catalog.GetBoss and catalog.Get) then return end
    if catalog.Ensure then catalog:Ensure() end
    return catalog
end

local function GetEncounter()
    local catalog = GetCatalog()
    if not catalog then return end
    local boss = UI.raidBoss and catalog:GetBoss(UI.raidBoss)
    -- 首次进入时对齐当前地图。之后切换首领、调整外观或从演示返回都尊重玩家的选择。
    if not UI.raidDefaultResolved then
        UI.raidDefaultResolved = true
        if not UI.raidUid and not UI.raidPanelReturn then boss = catalog:DefaultBoss(boss) end
    end
    local raid = boss and catalog:GetRaid(boss.map) or (catalog.raids and catalog.raids[1])
    boss = boss or (raid and raid.bosses[1])
    UI.raidBoss = boss and boss.boss
    return raid, boss
end

local function SetBoss(boss)
    if not (CanEdit() and boss) then return false end
    UI.raidBoss, UI.raidUid = boss.boss, nil
    UI:RefreshRaidPreview()
    return true
end

local function PatchFields(kind, fields)
    if not CanEdit() or UI.raidFullPreview or UI.raidCollapsed then return false end
    return settings:PatchLayout(kind, fields)
end

local function Patch(field, value, kind)
    return PatchFields(kind or UI.raidKind, { [field] = value })
end

local function Color(hex)
    return { tonumber(hex:sub(2, 3), 16) / 255, tonumber(hex:sub(4, 5), 16) / 255,
        tonumber(hex:sub(6, 7), 16) / 255, 1 }
end

local function Byte(v) return math.floor(v * 255 + 0.5) end
local function Hex(c)
    return string.format("#%02x%02x%02x", Byte(c[1]), Byte(c[2]), Byte(c[3]))
end

local function BindGlow(control, value)
    control.boundValue = value
    control:SetValue(value, true)
    GUI.Form:RefreshRetainedValues(control.host, control.fields)
end

-- 拖动只更新当前样例。回到起点时 GUI2 不会调用 onCommit，也要撤销临时值。
local function CancelPreview(panel)
    local field = panel.previewField
    if not field then return end
    local kind, control = panel.previewKind, panel.previewControl
    panel.previewField, panel.previewKind, panel.previewValue, panel.previewControl = nil, nil, nil, nil
    if field == "glowAppearance" then BindGlow(control, control.boundValue)
    elseif panel.timelineColors and panel.timelineColors[control] then
        if not GUI.ColorPicker or GUI.ColorPicker.owner ~= control then control:SetValue(Color(control.boundValue), true) end
    elseif field ~= "color" then control:SetValue(control.boundValue, true) end
    local view = HUD.RaidView
    if view and view.PreviewLayout then view:PreviewLayout(kind, field, nil) end
end

local function PreviewField(panel, field, value, control)
    local kind = UI.raidKind
    control = control or panel[field]
    if not kind or panel.page ~= kind or control.dragCancelled or not CanEdit() or not control:IsVisible() then return end
    if panel.previewField and (panel.previewControl ~= control or value == control.boundValue) then
        CancelPreview(panel)
    end
    if value == control.boundValue or value == panel.previewValue then return end
    if field == "alertPeriod" then
        -- 输入框以秒显示，预览与保存共用整数十分之一秒。
        value = math.floor(value * 10 + .5)
    elseif field == "barPalettes" then
        -- 预设和已保存的各套配色均只读。一次手势只替换当前风格。
        local row = settings:Read(true).layout.timeline
        local palettes = HUD:CopyValue(row.barPalettes or {})
        local current = palettes[row.barFinish] or HUD:CopyValue(HUD:RaidBarPalette(row))
        current[control.paletteKey] = value
        palettes[row.barFinish] = current
        value = palettes
    end
    panel.previewField, panel.previewKind, panel.previewValue, panel.previewControl = field, kind, value, control
    local view = HUD.RaidView
    if view and view.PreviewLayout then view:PreviewLayout(kind, field, value) end
end

local function CommitPreview(panel, field, value, control)
    if control and control ~= panel.previewControl then return end
    if panel.previewField ~= field or panel.previewKind ~= UI.raidKind or panel.previewValue ~= value then return end
    local _, _, changed = Patch(field, value)
    -- 有改动时 PatchLayout 已同步调用 RefreshRaidPreview，SetDesigner 会撤销临时值。
    if not changed then
        CancelPreview(panel)
        if field == "color" then panel.color:SetValue(Color(panel.color.boundValue), true) end
    end
end

local function CloseEditorPopups(panel)
    if not panel then return end
    if panel.shape and panel.shape.ClosePopover then panel.shape:ClosePopover() end
    if panel.dragSlider then
        panel.dragSlider.dragCancelled = true
        panel.dragSlider = nil
    end
    local glow = panel.glow
    local owner = GUI.DropdownFrame and GUI.DropdownFrame.anchor
    if owner and (owner == panel.boss or owner == panel.map or owner == panel.outline
        or (glow and owner == glow.dropdown) or owner == panel.shape or owner == panel.textPart or owner == panel.textFont
        or owner == panel.prepareTiming or owner == panel.timelineMode or owner == panel.axisSide or owner == panel.fillTexture
        or owner == panel.barStyle or owner == panel.barFinish or owner == panel.alertMode) then GUI:CloseDropdown(false) end
    local picker = GUI.ColorPicker
    if picker and picker.owner and (picker.owner == panel.color or picker.owner == panel.textColor
        or (panel.timelineColors and panel.timelineColors[picker.owner]) or (glow and picker.owner == glow.color)) then
        picker:Close("cancel")
    end
    CancelPreview(panel)
    local tip = _G.GameTooltip
    if tip and YUI.HideGameTooltip and (tip:IsOwned(panel.map) or tip:IsOwned(panel.boss)
        or tip:IsOwned(panel.previous) or tip:IsOwned(panel.next) or tip:IsOwned(panel.outline)
        or tip:IsOwned(panel.shape) or (panel.sampleStyle and tip:IsOwned(panel.sampleStyle))
        or (glow and (tip:IsOwned(glow.dropdown) or tip:IsOwned(glow.settingsButton)))) then
        YUI.HideGameTooltip()
    end
end

local function FocusComponent(kind, uid)
    CloseEditorPopups(UI.raidEditor)
    if kind then
        if not UI.raidKind then UI.raidListAnimating = UI.raidAnimating == true end
        UI.raidAnimating = true
    elseif UI.raidKind then
        UI.raidAnimating, UI.raidListAnimating = UI.raidListAnimating, nil
    end
    UI.raidKind, UI.raidUid, UI.raidCollapsed = kind, uid, nil
end

function UI:OpenRaidSettings()
    if HUD.IsRaidFaulted and HUD:IsRaidFaulted() then return false end
    local panel = HUD.RaidPanel
    if not self.active or self.busyKind or self.saving or self.designOperation or not (panel and panel.Open) then return false end
    if self.raidPanelReturn then return self:SelectRaidComponent(nil) end
    self:CloseRaidTransientUI()
    GetEncounter()
    return panel:Open("settings", self.raidBoss, self.raidUid)
end

function UI:OpenRaidMode(uid, animate, origin)
    if not settings:IsEnabled() then return false end
    if not self.active or self.busyKind or self.saving or self.designOperation or self.raidEditorBlocked then return false end
    local catalog = GetCatalog()
    local item = uid and catalog and catalog:Get(uid)
    if uid and not item then return false end
    if origin then
        local session = HUD.Designer:GetSession()
        if not session or not item or self.layoutListener then return false end
        origin.draft, origin.designerMode = session.draft, self.designerMode
    end
    if self.designerMode == "raid" then self:CloseRaidTransientUI() end
    self.raidPanelReturn = origin
    if item then
        self.raidBoss = item.boss
        -- 定位与单项演示都先进入选中组。全屏播放由调用方单独开启。
        FocusComponent(settings:Visual(item, true).view, uid)
    else
        FocusComponent(nil)
        self.raidAnimating = animate == true
    end
    -- 重选当前页签不会触发切页，但从机制列表定位或演示需要应用新的选中项。
    if self.designerMode == "raid" then
        if not HUD.GuardRaidCall then self:RefreshRaidPreview(); return true end
        if HUD:GuardRaidCall(self.RefreshRaidPreview, self) then return true end
    elseif self:SetDesignerMode("raid") then return true end
    self:ClearRaidPanelReturn()
    return false
end

function UI:SelectRaidComponent(kind)
    if not CanEdit() or self.raidFullPreview or (kind and detailLabels[kind] == nil) then return false end
    if self.raidKind == kind and not self.raidCollapsed and (not kind or self.raidAnimating) then return true end
    -- 只有明确返回或完成时消费来源。隐藏、切换模式和结束编辑都不能重新打开弹窗。
    local origin = not kind and self.raidPanelReturn
    if origin then
        self:ClearRaidPanelReturn()
        local session = HUD.Designer:GetSession()
        if self.raidCollapsed or self.layoutListener or not session or session.draft ~= origin.draft then origin = nil end
    end
    FocusComponent(kind, self.raidKind == kind and self.raidUid or nil)
    if origin then self.raidBoss = origin.boss end
    if origin and origin.designerMode and origin.designerMode ~= "raid" then
        if not self:SetDesignerMode(origin.designerMode) then return false end
    else
        self:RefreshRaidPreview()
    end
    if origin and self.active then
        return HUD.RaidPanel:Open(origin.mode, origin.boss, origin.uid, origin.owner, origin)
    end
    return true
end

function UI:MoveRaidComponent(kind, x, y)
    if not CanEdit() or self.raidFullPreview or detailLabels[kind] == nil or type(x) ~= "number" or type(y) ~= "number"
        or x ~= x or y ~= y then return false end
    if self.raidKind ~= kind then self:SelectRaidComponent(kind) end
    return settings:PatchLayout(kind, { x = x, y = y })
end

function UI:ToggleOtherMonitors()
    if not self.active or self.busyKind or self.designOperation or not settings:IsEnabled() then return end
    HUD:SetConsolePreference("showOtherMonitors", not HUD:GetConsolePreference("showOtherMonitors"))
    self:RefreshRaidPreview()
end

function UI:ToggleRaidAnimation()
    if not CanEdit() or self.raidFullPreview then return false end
    self.raidCollapsed = nil
    self.raidAnimating = not self.raidAnimating
    self:RefreshRaidPreview()
    return true
end

local function Options(bosses)
    local raid = GetEncounter()
    local catalog = HUD.RaidCatalog
    local list = catalog and catalog.raids
    if bosses then list = raid and raid.bosses end
    local rows = {}
    for i, entry in ipairs(list or {}) do
        rows[i] = { text = bosses and string.format("%02d   %s", i, entry.name) or entry.name,
            selectionText = entry.name, value = bosses and entry.boss or entry.map }
    end
    return rows
end

local function BossIndex(raid, boss)
    for i, entry in ipairs(raid and raid.bosses or {}) do
        if entry == boss then return i end
    end
end

local function StepBoss(step)
    local raid, boss = GetEncounter()
    local index = BossIndex(raid, boss)
    if index and #raid.bosses > 1 then return SetBoss(raid.bosses[(index - 1 + step) % #raid.bosses + 1]) end
end

local function Place(widget, parent, x, y)
    widget:SetPoint("TOPLEFT", parent, "TOPLEFT", x, -y)
    return widget
end
local function Label(parent, text, x, y, color, font)
    local label = GUI:CreateText(parent, text, font or "font.size.md", color or "color.text.primary", "LEFT")
    label:SetWordWrap(false)
    return Place(label, parent, x, y)
end
local function Button(parent, text, x, y, width, callback, opts)
    opts = opts or {}
    opts.text, opts.width, opts.height, opts.onClick = text, width, opts.height or 26, callback
    opts.tone, opts.crop = "default", false
    return Place(GUI.Form:CreateButton(parent, opts), parent, x, y)
end
local transparent = { 0, 0, 0, 0 }
local function Flat(button, color)
    button.gui2SurfaceToken, button.gui2BorderToken = transparent, transparent
    button.gui2HoverBorderToken, button.gui2PressedBorderToken = transparent, transparent
    button.gui2TextColorKey = color or "color.text.primary"
    button.gui2HoverTextColorKey = "color.interaction.text"
    button:RefreshTheme()
    return button
end
local function Check(parent, key, x, y, width, callback)
    return Place(GUI.Form:CreateCheckbox(parent, { text = T(key), width = width,
        height = 26, set = callback }), parent, x, y)
end

local function SetPortrait(panel, boss)
    if not panel.portrait or panel.portraitBoss == boss then return end
    panel.portraitBoss = boss
    if boss then panel.portraitService:Set(panel.portrait, boss, true)
    else panel.portraitService:Clear(panel.portrait) end
end

local function SetPlaybackButton(button, playing, stoppedLabel)
    if button.playing == playing then return end
    button.playing = playing
    GUI:ApplyMicroIcon(button.icon, playing and "square" or "play", 16)
    button:SetText(T(playing and "pause" or stoppedLabel))
    button:SetSelected(playing)
end

-- 标题和副标题作为两行整体居中，右侧给总开关和拖动柄留空。
local headerTextWidth = 116
local function AlignHeaderText(panel, fromList)
    local x = fromList and 131 or 57
    panel.title:ClearAllPoints()
    panel.players:ClearAllPoints()
    panel.title:SetPoint("LEFT", panel.dragHandle, "LEFT", x, 8)
    panel.players:SetPoint("LEFT", panel.dragHandle, "LEFT", x, -10)
    panel.title:SetWidth(fromList and 110 or 0)
    panel.players:SetWidth(fromList and 110 or 0)
end

local function RefreshBackButton(panel)
    local fromList = UI.raidPanelReturn and true
    if panel.fromList == fromList then return end
    panel.fromList = fromList
    panel.back:SetWidth(fromList and 114 or 38)
    panel.back:SetText(fromList and HUD:T("raid.panel.backToList") or "")
    AlignHeaderText(panel, fromList)
end

function UI:ClearRaidPanelReturn()
    if not self.raidPanelReturn then return end
    self.raidPanelReturn = nil
    if self.raidEditor and self.raidEditor:IsShown() then RefreshBackButton(self.raidEditor) end
end

local function BuildHeader(panel)
    local header = Place(GUI:CreateTexture(panel, "color.surface.header", 308, 50, "BACKGROUND"), panel, 1, 1)
    if GUI.AddCornerLayer then GUI:AddCornerLayer(panel, header) end
    local handle = Place(GUI:CreateFrame(panel, { width = 264, height = 50, mouse = true }), panel, 1, 1)
    panel.dragHandle = handle
    handle:RegisterForDrag("LeftButton")
    handle:SetScript("OnDragStart", function()
        if not CanUsePanel() or panel.moving then return end
        CloseEditorPopups(panel)
        panel.moving, panel.manualPosition = true, true
        panel:StartMoving()
    end)
    local function StopDragging()
        if not panel.moving then return end
        panel.moving = nil
        panel:StopMovingOrSizing()
    end
    handle:SetScript("OnDragStop", StopDragging)
    panel:HookScript("OnHide", function()
        StopDragging()
        CloseEditorPopups(panel)
        SetPortrait(panel, nil)
        if CanEdit() and not UI.raidFullPreview and not UI.raidCollapsed and UI.raidAnimating then
            UI.raidAnimating, UI.raidCollapsed = nil, true
            UI:RefreshRaidPreview()
        end
    end)
    panel.grip = GUI:CreateIcon(handle, { icon = GUI:GetUIIcon("grip-vertical"), size = 16, crop = false })
    panel.grip:SetPoint("RIGHT", handle, "RIGHT", -4, 0)
    panel.grip:SetAlpha(0.55)
    panel.title = GUI:CreateText(handle, "", "font.size.lg", "color.text.primary", "LEFT")
    panel.players = GUI:CreateText(handle, "", "font.size.sm", "color.text.secondary", "LEFT")
    panel.title:SetWordWrap(false)
    panel.players:SetWordWrap(false)
    AlignHeaderText(panel, false)
    local portrait = HUD.RaidPortrait
    if portrait and portrait.Create and portrait.Set and portrait.Clear then
        panel.portraitService = portrait
        -- 与机制列表共用整行模型，只有加载前的静态头像使用圆形遮罩。
        panel.portrait = portrait:Create(panel.list, 38, true)
    end
    if panel.portrait then
        panel.portrait:SetSize(52, handle:GetHeight())
        panel.portrait:SetClipsChildren(true)
        panel.portrait:SetPoint("LEFT", handle, "LEFT", 2, 0)
    else
        GUI:CreateIcon(panel.list, { icon = GUI:GetUIIcon("raid-skull"), size = 28, crop = false })
            :SetPoint("CENTER", handle, "LEFT", 28, 0)
    end
    panel.back = Flat(GUI.Form:CreateButton(handle, { width = 38, height = 36, tone = "default", crop = false,
        atlas = "common-icon-backarrow", iconSize = 16, iconLeftPadding = 4, iconGap = 4, textRightPadding = 4,
        onClick = function() UI:SelectRaidComponent(nil) end }), "color.interaction.text")
    panel.back:SetPoint("LEFT", handle, "LEFT", 11, 0)
    panel.close = Flat(GUI.Form:CreateButton(panel, { width = 30, height = 30, tone = "default", crop = false,
        icon = GUI:GetSettingsIcon("x"), iconSize = 16, onClick = function()
            if not CanUsePanel() then return end
            UI:ClearRaidPanelReturn()
            UI.raidCollapsed, UI.raidAnimating = true, nil
            UI:RefreshRaidPreview()
        end }), "color.text.secondary")
    panel.close:SetPoint("LEFT", handle, "RIGHT", 3, 0)
end

function UI:RefreshRaidModuleToggle()
    local enabled = settings:IsEnabled()
    if self.raidEditor then self.raidEditor.module:SetValue(enabled, true) end
    if self.active and self.raidEnabled ~= enabled then
        self:RefreshRaidPreview()
    end
end

local function BuildList(panel)
    local list = panel.list
    local function SetModule(enabled)
        if CanUsePanel() and panel:IsVisible() then settings:SetEnabled(enabled) end
        UI:RefreshRaidModuleToggle()
    end
    local function Enabled() return settings:IsEnabled() end
    panel.gate = settings:CreateEnableGate(panel, true, SetModule)
    panel.module = GUI.Form:CreateSwitch(list, { width = 50, height = 22,
        tooltip = HUD:T("raid.panel.moduleTip"), get=Enabled, set=SetModule, motion=false })
    panel.module:SetPoint("LEFT", panel.dragHandle, "LEFT", 182, 0)
    panel.map = Place(GUI.Form:CreateDropdown(list, { width = 238, height = 26, options = function() return Options(false) end,
        set = function(id)
            local catalog = GetCatalog()
            local raid = catalog and catalog:GetRaid(id)
            SetBoss(raid and raid.bosses[1])
        end }), list, 58, 59)
    panel.mapLabel = GUI:CreateText(list, T("map"), "font.size.md", "color.text.secondary", "LEFT")
    panel.mapLabel:SetPoint("LEFT", panel.map, "LEFT", -44, 0)
    panel.boss = Place(GUI.Form:CreateDropdown(list, { width = 180, height = 26, menuWidth = 282,
        options = function() return Options(true) end,
        set = function(id)
            local catalog = GetCatalog()
            SetBoss(catalog and catalog:GetBoss(id))
        end }), list, 58, 91)
    panel.bossLabel = GUI:CreateText(list, T("boss"), "font.size.md", "color.text.secondary", "LEFT")
    panel.bossLabel:SetPoint("LEFT", panel.boss, "LEFT", -44, 0)
    local function StepButton(anchor, gap, step, atlas, key)
        local button = Flat(GUI.Form:CreateButton(list, { width = 26, height = 26, tone = "default", crop = false,
            atlas = atlas, tooltip = T(key), onClick = function() StepBoss(step) end }))
        button:SetPoint("LEFT", anchor, "RIGHT", gap, 0)
        return button
    end
    panel.previous = StepButton(panel.boss, 3, -1, "common-icon-backarrow", "previous")
    panel.next = StepButton(panel.previous, 3, 1, "common-icon-forwardarrow", "next")
    panel.settings = Button(list, T("settings"), 14, 125, 282, function() UI:OpenRaidSettings() end,
        { height = 34, icon = GUI:GetUIIcon("list-checks"), iconGap = 9, iconLeftPadding = 10, textRightPadding = 74 })
    panel.settings.gui2SurfaceToken = "color.interaction.active"
    panel.settings.gui2BorderToken = "color.interaction.border"
    panel.settings.gui2TextColorKey = "color.interaction.text"
    panel.settings.gui2HoverSurfaceToken = "color.interaction.fill"
    panel.settings:RefreshTheme()
    panel.count = GUI:CreateText(panel.settings, "", "font.size.md", "color.interaction.text", "RIGHT")
    panel.count:SetPoint("RIGHT", panel.settings, "RIGHT", -12, 0)

    Label(list, T("components"), 14, 176, "color.text.heading")
    Flat(Button(list, T("reset"), 178, 169, 118, function()
        if CanEdit() then settings:ResetLayout() end
    end, { icon = GUI:GetUIIcon("rotate-ccw"), iconSize = 14, contentAlign = "center",
        fontSizeKey = "font.size.sm" }), "color.text.secondary")
    local icons = { aura = GUI:GetUIIcon("grid"), alert = GUI:GetSettingsIcon("bell"),
        ring = GUI:GetUIIcon("timer"), timeline = GUI:GetUIIcon("list") }
    for i, kind in ipairs(kinds) do
        local y = 199 + (i - 1) * 32
        local action = Flat(Button(list, KindName(kind), 14, y, 226, function() UI:SelectRaidComponent(kind) end,
            { height = 30, icon = icons[kind], microIcon = kind == "cast" and "rectangle-ellipsis" or nil,
                iconSize = 16, iconGap = 10, iconLeftPadding = 4,
                textRightPadding = 26, preserveIconColor = true }))
        local arrow = GUI:CreateIcon(action, { atlas = "common-icon-forwardarrow", size = 12, crop = false })
        arrow:SetPoint("RIGHT", action, "RIGHT", -6, 0)
        arrow:SetAlpha(0.5)
        panel.actions[kind] = action
        panel.rows[kind] = Place(GUI.Form:CreateSwitch(list, { width = 48, height = 22,
            get = function() return settings:Read(true).layout[kind].show end,
            set = function(value) Patch("show", value, kind) end }), list, 248, y + 4)
    end
    Label(list, T("legend"), 14, 365, "color.text.secondary", "font.size.sm")
    Place(GUI:CreateTexture(list, "color.border.default", 282, GUI.mult or 1), list, 14, 387)
    panel.animate = Button(list, T("animate"), 14, 399, 137, function() UI:ToggleRaidAnimation() end,
        { height = 30, microIcon = "play", contentAlign = "center", selectedTextColorKey = "color.interaction.text" })
    panel.demo = Button(list, T("full"), 159, 399, 137, function() UI:SetRaidFullPreview(true) end,
        { height = 30, microIcon = "panels-top-left", contentAlign = "center" })
    local note = GUI:CreateText(list, T("previewNote"), "font.size.sm", "color.text.secondary", "CENTER")
    note:SetPoint("TOP", list, "TOP", 0, -435)
    list:HookScript("OnHide", function() CloseEditorPopups(panel); SetPortrait(panel, nil) end)
end

local dimensionFields = {
    aura = { "iconSize", "columns", "iconGap", "rowGap" },
    alert = { "iconSize" },
    cast = { "barWidth", "rowHeight", "iconGap" },
    ring = { "diameter", "thickness" },
}
-- GUI2 的参数行随样式变化。仅首次打开构建，同一组参数行由五个分组共用。
local function BuildGlowPage(panel)
    local width = 262
    local scroll = Place(GUI:CreateScrollFrame(panel.props, {
        width = width, height = 230, childWidth = width, autoHide = true,
    }), panel.props, 14, 151)
    panel.glowScroll = scroll
    panel.linkGlow = Check(panel.props, "linkGlow", 14, 151, 282, function(value) Patch("linkGlow", value) end)
    local styles = UI._internal.BuildGlowStyleOptions()
    local labels = UI._internal.BuildGlowControlLabels()
    labels.none, labels.noParams = HUD:T("designer.glow.style.default"), T("glowOff")
    labels.offsetX, labels.offsetY = T("glowExpandX"), T("glowExpandY")
    labels.summaryLines, labels.summaryThickness, labels.summarySpeed = labels.lines, labels.thickness, labels.speed
    labels.summarySize, labels.summaryAlpha, labels.summaryColor = labels.size, labels.alpha, labels.color
    labels.summaryOffset = T("glowExpand")
    table.insert(styles, 1, { value = "soft", text = HUD:T("designer.glow.style.soft") })
    table.insert(styles, 1, { value = "none", text = labels.none })
    local default = HUD:NormalizeRaidGlowAppearance({ style = "none" })
    local cache, expanded = {}, true

    local function CreateControl(value)
        local host = Place(GUI:CreateFrame(scroll.child, { width = width }), scroll.child, 0, 0)
        host.yuiRetainedBindings = {}
        local control
        control = GUI.Form:CreateGlowOptions(host, {
            width = width, panelWidth = width, fieldLabelWidth = 78, inputWidth = 46,
            rowHeight = 28, controlHeight = 28, panelGap = 6, panelInset = 6, buttonGap = 6,
            labels = labels, styleOptions = styles, default = default, applyStyleDefaultsOnChange = true,
            value = value, expanded = expanded,
            setExpanded = function(open)
                if control:GetValue().style ~= "none" then expanded = open end
            end,
            onRequestRefresh = function(frame)
                if panel.glow == frame and frame:IsVisible() and frame.expanded ~= expanded then
                    panel:SyncGlow(settings:Read(true).layout[UI.raidKind])
                end
            end,
            set = function(params)
                if control and panel.dragSlider == control then PreviewField(panel, "glowAppearance", params, control) end
            end,
            onCommit = function(frame, params, source)
                if panel.glow ~= frame or not frame:IsVisible() or panel.page ~= UI.raidKind then return end
                if source == "release" and (frame.dragCancelled or panel.dragSlider ~= frame) then return end
                if source == "selection" then expanded = true end
                local _, _, changed = Patch("glowAppearance", params)
                if not changed then
                    if panel.previewControl == frame then CancelPreview(panel) else BindGlow(frame, frame.boundValue) end
                end
            end,
        })
        Place(control, host, 0, 0)
        control.host, control.fields, control.expanded = host, {}, expanded
        host:SetHeight(control:GetHeight())
        if value.style == "none" then
            local hint = Label(host, labels.noParams, 0, 42, "color.text.secondary", "font.size.sm")
            hint:SetWidth(width)
            hint:SetWordWrap(true)
            host:SetHeight(86)
        end
        for index, binding in ipairs(host.yuiRetainedBindings) do
            local widget = binding.widget
            control.fields[index] = binding.opts
            if widget.slider then
                widget.slider:HookScript("OnMouseDown", function()
                    control.dragCancelled, panel.dragSlider = nil, control
                end)
                widget.slider:HookScript("OnMouseUp", function()
                    if panel.previewControl == control then CancelPreview(panel)
                    elseif control.dragCancelled then BindGlow(control, control.boundValue) end
                    control.dragCancelled = nil
                    if panel.dragSlider == control then panel.dragSlider = nil end
                end)
            elseif widget.SetColorLifecycle then
                -- 取色器默认逐步触发 set。沿用确认回调，只给当前样例传递临时色。
                control.color = widget
                widget:SetColorLifecycle(function(color)
                    local params = HUD:NormalizeRaidGlowAppearance(control:GetValue())
                    params.color[1], params.color[2], params.color[3], params.color[4] = unpack(color)
                    PreviewField(panel, "glowAppearance", params, control)
                end, nil, function() CancelPreview(panel) end)
            end
        end
        return control
    end

    function panel:SyncGlow(row)
        local aura = UI.raidKind == "aura"
        self.linkGlow:SetShown(aura)
        self.linkGlow:SetValue(aura and row.linkGlow, true)
        if self.glowInset ~= aura then
            self.glowInset = aura
            scroll:ClearAllPoints()
            Place(scroll, self.props, 14, aura and 184 or 151)
            scroll:SetHeight(aura and 197 or 230)
        end
        local style = row.glow
        local key = style
        if style ~= "none" and not expanded then key = "closed"
        elseif style == "proc" or style == "pulse" or style == "button" or style == "autocast" then key = "animated" end
        local value = row.glowAppearance or default
        if not row.glowAppearance and style ~= "none" then
            -- 未编辑过的旧式样例使用 GUI2 原始速度、透明度和分组颜色。
            value = HUD:NormalizeRaidGlowAppearance({ style = style, color = Color(row.color),
                speed = .65, alpha = 1, length = 18, falloff = .18 })
        end
        local control = cache[key]
        if not control then
            control = CreateControl(value)
            cache[key] = control
        end
        if self.glow ~= control or control.kind ~= UI.raidKind or control.boundValue.style ~= style then
            scroll:SetVerticalScroll(0)
        end
        if self.glow ~= control then
            if self.glow then self.glow.host:Hide() end
            self.glow = control
            control.host:Show()
        end
        control.kind = UI.raidKind
        BindGlow(control, value)
        if control.color and control.color.SetDisabled then control.color:SetDisabled(aura and row.linkGlow) end
        GUI:FitScrollContent(scroll, control.host:GetHeight())
    end
end

-- 横条与竖轴共用分组和位置。固定两行选择器，下方最多五行，保留小屏上的完成按钮。
local function BuildTimeline(panel, timeline, Slider)
    local sizes = GUI:CreateFrame(timeline, { allPoints = true })
    local colors = GUI:CreateFrame(timeline, { allPoints = true })
    local alerts = GUI:CreateFrame(timeline, { allPoints = true })
    local function Choice(parent, field, y, options)
        local label = Label(parent, T(field), 14, y + 6)
        local control
        control = Place(GUI.Form:CreateDropdown(parent, { width = 178, height = 28, options = options,
            set = function(value)
                local key = field == "timelineMode" and "mode" or field
                if control:IsVisible() and UI.raidKind == "timeline" and Patch(key, value) then return end
                control:SetValue(settings:Read(true).layout.timeline[key], true)
            end }), parent, 118, y)
        panel[field] = control
        return label
    end
    Choice(timeline, "timelineMode", 150, {
        {text = T("bars"), value = "bars"}, {text = T("axis"), value = "axis"},
    })
    panel.styleLabel = Choice(timeline, "barStyle", 183, {
        {text = T("barStyle.classic"), value = "classic"}, {text = T("barStyle.full"), value = "full"},
        {text = T("barStyle.split"), value = "split"},
    })
    panel.sideLabel = Choice(timeline, "axisSide", 183, {
        {text = T("axisRight"), value = "right"}, {text = T("axisLeft"), value = "left"},
    })
    local function ShowSection(section)
        CloseEditorPopups(panel)
        sizes:SetShown(section == "dimensions")
        colors:SetShown(section == "palette")
        alerts:SetShown(section == "warning")
    end
    panel.timelineSection = Place(GUI.Form:CreateSegmentedControl(timeline, {
        width = 282, height = 26, set = ShowSection, items = {
            {text = T("dimensions"), value = "dimensions"}, {text = T("palette"), value = "palette"},
            {text = T("warning"), value = "warning"},
        },
    }), timeline, 14, 216)
    panel.textureLabel = Label(sizes, HUD:T("designer.appearance.texture"), 14, 363)
    local opts = { width = 178, height = 28,
        get = function() return settings:Read(true).layout.timeline.fillTexture end,
        set = function(value)
            if panel.fillTexture:IsVisible() and UI.raidKind == "timeline" and Patch("fillTexture", value) then return end
            panel.fillTexture:SetValue(settings:Read(true).layout.timeline.fillTexture, true)
        end }
    local media = YUI.Settings
    if media and media.CreateTextureSelector then
        panel.fillTexture = media:CreateTextureSelector(sizes, opts)
    else
        opts.options = {
            { text = HUD:T("designer.texture.solid"), value = "solid" },
            { text = HUD:T("designer.texture.yui_g1"), value = "yui-g1" },
            { text = HUD:T("designer.texture.yui_g2"), value = "yui-g2" },
        }
        panel.fillTexture = GUI.Form:CreateDropdown(sizes, opts)
    end
    Place(panel.fillTexture, sizes, 118, 357)

    local rows = { barWidth = 1, rowHeight = 2, stripHeight = 2, rowGap = 3, iconGap = 4,
        axisWidth = 1, axisSize = 2, axisLength = 4, barRadius = 5 }
    for field, index in pairs(rows) do
        local low, high = HUD:RaidAppearanceRange("timeline", field)
        Slider(field, 249 + (index - 1) * 27, low, high, 1, 0, sizes)
    end

    Choice(colors, "barFinish", 250, {
        {text = T("barFinish.orbit"), value = "orbit"}, {text = T("barFinish.line"), value = "line"},
        {text = T("barFinish.ribbon"), value = "ribbon"},
    })
    panel.timelineColors = {}
    local function Swatch(parent, key, x, y, width)
        local field = key == "alertColor" and "alertColor" or "barPalettes"
        local control = Place(GUI.Form:CreateColorPicker(parent, {
            width = width, height = 28, label = T(key), hasAlpha = false,
            getDefault = function()
                if field == "alertColor" then return Color("#ffac3e") end
                local finish = settings:Read(true).layout.timeline.barFinish
                return Color(HUD:RaidBarPalette({barFinish=finish})[key])
            end,
            preview = function(c, picker) PreviewField(panel, field, Hex(c), picker) end,
            commit = function(c, picker)
                if panel.previewControl ~= picker then PreviewField(panel, field, Hex(c), picker) end
                if panel.previewControl == picker then CommitPreview(panel, field, panel.previewValue, picker)
                else picker:SetValue(Color(picker.boundValue), true) end
            end,
            cancel = function(_, picker)
                if panel.previewControl == picker then CancelPreview(panel) end
            end,
        }), parent, x, y)
        if field == "barPalettes" then control.paletteKey = key end
        panel.timelineColors[control] = field
        return control
    end
    panel.barFrom = Swatch(colors, "from", 14, 283, 88)
    panel.barTo = Swatch(colors, "to", 111, 283, 88)
    panel.barBg = Swatch(colors, "bg", 208, 283, 88)
    Slider("shine", 317, 0, 100, 1, 0, colors)
    panel.shine.paletteKey = "shine"
    local function ResetPalette(row)
        local palettes = HUD:CopyValue(row.barPalettes or {})
        palettes[row.barFinish] = nil
        return palettes
    end
    panel.resetPalette = Button(colors, T("resetPalette"), 14, 350, 282, function()
        if not panel.resetPalette:IsVisible() then return end
        CloseEditorPopups(panel)
        Patch("barPalettes", ResetPalette(settings:Read(true).layout.timeline))
    end)
    Choice(alerts, "alertMode", 250, {
        {text = T("alertMode.edge"), value = "edge"}, {text = T("alertMode.glow"), value = "glow"},
        {text = T("alertMode.pulse"), value = "pulse"},
    })
    panel.alertColor = Swatch(alerts, "alertColor", 14, 283, 282)
    local low, high = HUD:RaidAppearanceRange("timeline", "alertPeriod")
    Slider("alertPeriod", 317, low / 10, high / 10, .1, 1, alerts)
    Label(alerts, T("alertHint"), 14, 355, "color.text.secondary", "font.size.sm")

    function panel:ApplySampleStyle()
        if UI.raidKind ~= "timeline" or not self.sampleStyle:IsVisible() then return end
        CloseEditorPopups(self)
        local row = settings:Read(true).layout.timeline
        local patch = { rowGap = 7, barRadius = 6, alertMode = "pulse", alertColor = "#ffac3e",
            alertPeriod = 14, showType = true, showWave = true }
        if row.mode == "axis" then
            patch.axisSize, patch.axisTextBackground = 32, true
        else
            patch.barWidth, patch.iconGap = 180, 0
            if row.barStyle == "split" then patch.stripHeight = 7 else patch.rowHeight = 27 end
            patch.barPalettes = ResetPalette(row)
        end
        PatchFields("timeline", patch)
    end

    function panel:SyncTimeline(row)
        local axis = row.mode == "axis"
        local classic = not axis and row.barStyle == "classic"
        local split = not axis and row.barStyle == "split"
        local layout = axis and "axis" or row.barStyle
        if self.timelineLayout ~= layout then
            self.timelineLayout = layout
            self.timelineSection:SetValue("dimensions", true)
            self.timelineSection:SetItemDisabled("palette", axis or classic)
            ShowSection("dimensions")
            self.styleLabel:SetShown(not axis)
            self.barStyle:SetShown(not axis)
            self.sideLabel:SetShown(axis)
            self.axisSide:SetShown(axis)
            self.textureLabel:SetShown(classic)
            self.fillTexture:SetShown(classic)
            self.barWidth:SetShown(not axis)
            self.rowHeight:SetShown(not axis and not split)
            self.stripHeight:SetShown(split)
            self.iconGap:SetShown(not axis)
            self.axisWidth:SetShown(axis)
            self.axisSize:SetShown(axis)
            self.axisLength:SetShown(axis)
            self.barRadius:SetShown(not classic)
        elseif self.timelineFinish ~= row.barFinish then
            CloseEditorPopups(self)
        end
        self.timelineFinish = row.barFinish
        self.timelineMode:SetValue(row.mode, true)
        self.barStyle:SetValue(row.barStyle, true)
        self.axisSide:SetValue(row.axisSide, true)
        self.axisTextBackground:SetShown(axis)
        self.axisTextBackground:SetValue(row.axisTextBackground, true)
        self.sampleStyle:SetShown(not classic)
        local selector = self.fillTexture
        if selector.boundTexture ~= row.fillTexture then
            selector:SetValue(row.fillTexture, true)
            -- 切方案、重置时静默赋值不会触发选项点击，材质小样也要同步。
            if selector.bgPreview and GUI.GetStatusBarTexture then
                local path = GUI:GetStatusBarTexture(row.fillTexture)
                selector.bgPreview:SetTexture(path)
            end
            selector.boundTexture = row.fillTexture
        end
        for field in pairs(rows) do
            local control = self[field]
            control:SetValue(row[field], true)
            control.boundValue = control:GetValue()
        end
        self.showType:SetValue(row.showType, true)
        self.showWave:SetValue(row.showWave, true)
        self.barFinish:SetValue(row.barFinish, true)
        self.alertMode:SetValue(row.alertMode, true)
        self.alertPeriod:SetShown(row.alertMode == "pulse")
        self.alertPeriod:SetValue(row.alertPeriod / 10, true)
        self.alertPeriod.boundValue = self.alertPeriod:GetValue()
        local current = HUD:RaidBarPalette(row)
        self.shine:SetValue(current.shine, true)
        self.shine.boundValue = current.shine
        for control, field in pairs(self.timelineColors) do
            local hex = control.paletteKey and current[control.paletteKey] or row.alertColor
            local picking = GUI.ColorPicker and GUI.ColorPicker.owner == control
            if control.boundValue ~= hex then
                if picking then GUI.ColorPicker:Close("cancel") end
                control.boundValue = hex
                control:SetValue(Color(hex), true)
            elseif picking then
                -- 暂停或切换参考层时，按当前草稿重新叠加尚未确认的颜色。
                PreviewField(self, field, Hex(control:GetValue()), control)
            end
        end
    end
end

local function BuildProperties(panel)
    local props = panel.props
    panel.show = Check(props, "show", 14, 59, 132, function(value) Patch("show", value) end)
    panel.preview = Button(props, T("pause"), 154, 58, 142, function() UI:ToggleRaidAnimation() end,
        { height = 28, microIcon = "square", contentAlign = "center", selectedTextColorKey = "color.interaction.text" })
    panel.previewHint = Label(props, T("previewHint"), 14, 94, "color.text.secondary", "font.size.sm")
    local layout = GUI:CreateFrame(props, { allPoints = true })
    local appearance = GUI:CreateFrame(props, { allPoints = true })
    local timeline = GUI:CreateFrame(props, { allPoints = true, hidden = true })
    local dimensions = GUI:CreateFrame(props, { allPoints = true, hidden = true })
    dimensions:Hide()
    timeline:Hide()
    appearance:Hide()
    panel.pages = {
        { text = HUD:T("designer.page.layout"), value = "layout" },
        { text = HUD:T("designer.page.appearance"), value = "appearance" },
        { text = T("dimensions"), value = "dimensions" },
        { text = HUD:T("designer.glow.section"), value = "glow" },
        { text = HUD:T("designer.page.text"), value = "text" },
    }
    panel.timelinePages = { panel.pages[1], panel.pages[2], {text = T("timelineTab"), value = "timeline"},
        panel.pages[4], panel.pages[5], {text = T("prepareTab"), value = "prepare"} }
    local function SetPrepare(field, value)
        if CanEdit() and UI.raidKind == "timeline" then settings:PatchPrepare(field, value) end
        panel:SyncPrepare()
    end
    function panel:SyncPrepare()
        local page = self.preparePage
        if not page then
            page = GUI:CreateFrame(props, { allPoints = true })
            self.preparePage = page
            self.prepareEntry = Label(page, "", 14, 152, "color.text.secondary", "font.size.sm")
            self.prepareEntry:SetWidth(282)
            self.prepareEntry:SetWordWrap(true)
            self.prepareChecks = {}
            for i, field in ipairs({"heavy", "aoe", "share", "move", "adds"}) do
                local key = field
                self.prepareChecks[key] = Check(page, "prepareLabel." .. key, 14, 191 + (i - 1) * 31, 282,
                    function(on) SetPrepare(key, on) end)
            end
            self.prepareTiming = Place(GUI.Form:CreateDropdown(page, { width = 282, height = 28,
                options = { { text = T("prepareNormal"), value = "normal" },
                    { text = T("prepareEarly"), value = "early" }, { text = T("prepareLate"), value = "late" } },
                set = function(value) SetPrepare("timing", value) end }), page, 14, 350)
        end
        local options = settings:Read(true).prepare or {}
        local disabled = options.enabled == false
        self.prepareEntry:SetText(T(disabled and "prepareEntryOff" or "prepareEntry"))
        GUI:SetTextColorKey(self.prepareEntry, disabled and "color.state.warning" or "color.text.secondary")
        for key, check in pairs(self.prepareChecks) do
            check:SetValue(options[key] ~= false, true)
            check:SetDisabled(disabled)
        end
        self.prepareTiming:SetValue(options.timing or "normal", true)
        self.prepareTiming:SetDisabled(disabled)
    end
    local function ShowPage(page)
        CloseEditorPopups(panel)
        layout:SetShown(page == "layout")
        appearance:SetShown(page == "appearance")
        timeline:SetShown(page == "timeline")
        if page == "prepare" then panel:SyncPrepare() end
        if panel.preparePage then panel.preparePage:SetShown(page == "prepare") end
        if UI.raidKind == "timeline" then panel.previewHint:SetText(T(page == "prepare" and "prepareHint" or "timelineHint")) end
        dimensions:SetShown(page == "dimensions")
        if page == "glow" then
            if not panel.glowScroll then BuildGlowPage(panel) end
            panel:SyncGlow(settings:Read(true).layout[UI.raidKind])
        end
        if panel.glowScroll then panel.glowScroll:SetShown(page == "glow") end
        if panel.linkGlow and page ~= "glow" then panel.linkGlow:Hide() end
        if page == "text" then panel:SyncText(settings:Read(true).layout[UI.raidKind]) end
        if panel.textPage then panel.textPage:SetShown(page == "text") end
        if page == "dimensions" then panel:SyncDimensions(UI.raidKind, settings:Read(true).layout[UI.raidKind]) end
    end
    panel.showPage = ShowPage
    panel.propertyTabs = Place(GUI.Form:CreateUnderlineTabs(props, {
        width = 282, height = 34, gap = 4, equalWidth = true, showBaseline = true, value = "layout",
        items = panel.pages, set = ShowPage,
    }), props, 14, 110)
    local function Slider(field, y, min, max, step, precision, parent, owner, textSize)
        parent = parent or layout
        owner = owner or panel
        local control
        local function PendingColor()
            if field ~= "shine" and field ~= "alertPeriod" then return end
            local picker = GUI.ColorPicker and GUI.ColorPicker.owner
            if picker and panel.timelineColors[picker] then return picker end
        end
        control = Place(GUI.Form:CreateSlider(parent, { width = 282, inline = true,
            label = textSize and HUD:T("designer.text.size") or T(field), labelWidth = 104, inputWidth = 52, min = min, max = max,
            step = step, precision = precision,
            set = function(value)
                if textSize then panel:PreviewText("size", value, control)
                elseif field == "shine" then PreviewField(panel, "barPalettes", value, control)
                else PreviewField(panel, field, value, control) end
            end,
            onCommit = function(_, value)
                -- 与战场一致，实际提交滑杆时丢弃未确认的色值。
                if panel.previewControl == control and PendingColor() then GUI.ColorPicker:Close("cancel") end
                if textSize then CommitPreview(panel, "texts", panel.previewValue, control)
                elseif field == "shine" then CommitPreview(panel, "barPalettes", panel.previewValue, control)
                elseif field == "alertPeriod" then CommitPreview(panel, field, panel.previewValue, control)
                else CommitPreview(panel, field, value, control) end
            end }), parent, 14, y)
        owner[field] = control
        -- 切组或隐藏后，原生滑轨仍可能送来最后一次移动和松手。不能写入新绑定的分组。
        local function EndDrag()
            if textSize and panel.previewControl == control then CancelPreview(panel) end
            if control.dragCancelled or not CanEdit() then control:SetValue(control.boundValue, true) end
            control.dragCancelled = nil
            if panel.dragSlider == control then panel.dragSlider = nil end
            -- 滑杆拖回起点不会触发 onCommit，重新叠加仍在取色的预览。
            local picker = PendingColor()
            if picker and not panel.previewField then
                PreviewField(panel, panel.timelineColors[picker], Hex(picker:GetValue()), picker)
            end
        end
        control.slider:HookScript("OnMouseDown", function()
            control.dragCancelled, panel.dragSlider = nil, control
        end)
        control.slider:HookScript("OnMouseUp", EndDrag)
        control.inputBox:HookScript("OnEditFocusGained", EndDrag)
        local function SyncInput(input)
            if not CanEdit() then control:SetValue(control.boundValue, true) end
            local value = control:GetValue()
            if value then input:SetText(string.format(precision == 1 and "%.1f" or "%.0f", value)) end
        end
        control.inputBox:HookScript("OnEnterPressed", SyncInput)
        control.inputBox:HookScript("OnEditFocusLost", SyncInput)
    end
    -- 每个文字部位仅保存改动过的属性。其余值继续跟随图标、圆环或时间轴。
    local function TextPatch(field, value)
        local kind, part = UI.raidKind, panel.textKey
        if not part or kind ~= panel.textKind or not panel.textPage:IsVisible() then return end
        local row = settings:Read(true).layout[kind]
        local texts = HUD:CopyValue(row.texts or {})
        if field then
            texts[part] = texts[part] or {}
            texts[part][field] = value
        else texts[part] = nil end
        return texts
    end
    function panel:PreviewText(field, value, control)
        local texts = TextPatch(field, value)
        if not texts then return end
        if field == "size" and value == control.boundValue then
            if self.previewControl == control then CancelPreview(self) end
            return
        end
        PreviewField(self, "texts", texts, control)
    end
    local function BuildText()
        local host = GUI:CreateFrame(props, { allPoints = true })
        panel.textPage = host
        panel.textPartLabel = Label(host, T("textPart"), 14, 159)
        panel.textPart = Place(GUI.Form:CreateDropdown(host, {
            width = 194, height = 28,
            options = function()
                local list = {}
                for _, part in ipairs(HUD:RaidTextParts(panel.textKind) or {}) do
                    list[#list+1] = {text=T("text_" .. part), value=part}
                end
                return list
            end,
            set = function(value)
                CloseEditorPopups(panel)
                panel.textKey = value
                panel:SyncText(settings:Read(true).layout[UI.raidKind])
            end,
        }), host, 102, 153)
        Label(host, HUD:T("designer.text.font"), 14, 199)
        panel.textFont = Place(GUI.Form:CreateLSMFontDropdown(host, {
            width = 194, height = 28, menuWidth = 244, prependOptions = UI._internal.BuildFontOptions,
            set = function(value)
                local texts = TextPatch("font", value)
                if texts then Patch("texts", texts) end
            end,
        }), host, 102, 193)
        Slider("textSize", 233, 8, 48, 1, 0, host, panel, true)
        panel.textColor = Place(GUI.Form:CreateColorPicker(host, {
            width = 282, height = 28, label = HUD:T("designer.text.color"), labelWidth = 82,
            gap = 6, field = true, hasAlpha = false,
            preview = function(c) panel:PreviewText("color", Hex(c), panel.textColor) end,
            commit = function() CommitPreview(panel, "texts", panel.previewValue, panel.textColor) end,
            cancel = function() CancelPreview(panel) end,
        }), host, 14, 273)
        panel.resetText = Button(host, T("resetText"), 14, 338, 282, function()
            local texts = TextPatch()
            if texts then Patch("texts", texts) end
        end)
    end
    function panel:SyncText(row)
        local kind = UI.raidKind
        if not self.textPage then BuildText() end
        if self.textKind ~= kind then
            local parts = HUD:RaidTextParts(kind)
            self.textKind, self.textKey = kind, parts[1]
            self.textPartLabel:SetShown(#parts > 1)
            self.textPart:SetShown(#parts > 1)
            self.textPage:ClearAllPoints()
            self.textPage:SetPoint("TOPLEFT", props, "TOPLEFT", 0, #parts == 1 and 40 or 0)
            self.textPage:SetPoint("BOTTOMRIGHT", props, "BOTTOMRIGHT")
        end
        local part = self.textKey
        local spec = row.texts and row.texts[part]
        self.textPart:SetValue(part, true)
        self.textFont:SetValue(spec and spec.font or "default", true)
        self.textSize.boundValue = spec and spec.size or HUD:RaidTextDefaultSize(kind, part, row)
        self.textSize:SetValue(self.textSize.boundValue, true)
        local accent = kind == "alert" and part == "title" or kind == "timeline"
            and row.mode ~= "axis" and part == "timer"
        self.textColor.boundValue = Color(spec and spec.color or accent and row.color or "#ffffff")
        self.textColor:SetValue(self.textColor.boundValue, true)
    end
    Slider("size", 160, 60, 160, 5, 0)
    Slider("opacity", 200, 20, 100, 5, 0)
    panel.entranceLabel = Label(layout, T("entrance"), 14, 246)
    panel.entrance = Place(GUI.Form:CreateDropdown(layout, {
        width = 178, height = 28, options = {
            { text = T("entrance.pop"), value = "pop" },
            { text = T("entrance.fade"), value = "fade" },
            { text = T("entrance.none"), value = "none" },
        },
        set = function(value)
            local kind = UI.raidKind
            if Patch("entrance", value, kind) and HUD.RaidView and HUD.RaidView.PreviewEntrance then
                HUD.RaidView:PreviewEntrance(kind)
            end
        end,
    }), layout, 118, 240)
    panel.positionHeading = Label(layout, T("position"), 14, 280, "color.text.heading")
    panel.smoothBars = Check(layout, "smoothBars", 157, 273, 139, function(value)
        if UI.raidKind == "timeline" and panel.smoothBars:IsVisible() then Patch("smoothBars", value) end
    end)
    Slider("x", 307, 0, 100, 0.1, 1)
    Slider("y", 347, 0, 100, 0.1, 1)
    -- 同名的滑块在不同组有不同范围。首次查看时创建各自的控件，切换后复用。
    local pages = {}
    function panel:SyncDimensions(kind, row)
        local fields = dimensionFields[kind]
        if not fields then return end
        local page = pages[kind]
        if not page then
            page = GUI:CreateFrame(dimensions, { allPoints = true })
            pages[kind] = page
            for i, field in ipairs(fields) do
                local low, high = HUD:RaidAppearanceRange(kind, field)
                Slider(field, 160 + (i - 1) * 40, low, high, 1, 0, page, page)
            end
        end
        if self.dimensions ~= page then
            if self.dimensions then self.dimensions:Hide() end
            self.dimensions = page
            page:Show()
        end
        for _, field in ipairs(fields) do
            local control = page[field]
            control:SetValue(row[field], true)
            control.boundValue = control:GetValue()
        end
    end
    function panel:BuildTimeline()
        if not self.timelineMode then BuildTimeline(self, timeline, Slider) end
    end
    for _, axis in ipairs({ "x", "y" }) do
        local input = panel[axis].inputBox
        if input and input.HookScript then
            input:HookScript("OnArrowPressed", function(box, key)
                if not CanEdit() or not UI.raidKind or not box:IsVisible() or (key ~= "UP" and key ~= "DOWN") then return end
                local value = settings:Read(true).layout[UI.raidKind][axis]
                local nextValue = math.max(0, math.min(100, value + (key == "UP" and 0.1 or -0.1)))
                if Patch(axis, nextValue) then box:SetText(string.format("%.1f", nextValue)) end
            end)
        end
    end
    panel.color = Place(GUI.Form:CreateColorPicker(appearance, {
        width = 282, height = 28, label = T("color"), labelWidth = 82, gap = 6, field = true, hasAlpha = false,
        preview = function(c) PreviewField(panel, "color", Hex(c)) end,
        commit = function(c) CommitPreview(panel, "color", Hex(c)) end,
        cancel = function() CancelPreview(panel) end,
    }), appearance, 14, 151)
    panel.swatches = {}
    for i, hex in ipairs(palette) do
        local swatch = Button(appearance, "", 14 + (i - 1) * 48, 184, 42, function() Patch("color", hex) end)
        panel.swatches[i] = swatch
        local chip = GUI:CreateTexture(swatch, { layer = "ARTWORK" })
        chip:SetPoint("TOPLEFT", 5, -5)
        chip:SetPoint("BOTTOMRIGHT", -5, 5)
        chip:SetColorTexture(unpack(Color(hex)))
    end
    local colors = HUD.RaidView and HUD.RaidView.dispelColors
    if colors then
        local parts = {}
        for _, name in ipairs({ "Poison", "Disease", "Magic", "Curse", "Bleed" }) do
            local caption = HUD:T("raid.catalog.category." .. name:lower())
            parts[#parts + 1] = "|cff" .. Hex(colors[name]):sub(2) .. caption .. "|r"
        end
        panel.dispelLegend = Label(appearance, table.concat(parts, "   "), 14, 191, nil, "font.size.sm")
    end
    local function Choice(field, y, options)
        return Place(GUI.Form:CreateDropdown(appearance, { width = 194, height = 28, menuWidth = 220,
            options = options, set = function(value) Patch(field, value) end }), appearance, 102, y)
    end
    local core = YUI.Locale and YUI.Locale.Get and YUI.Locale:Get("Core") or {}
    panel.shapeLabel = Label(appearance, HUD:T("designer.appearance.shape"), 14, 223)
    if GUI.Form.CreateIconSkinControl then
        panel.shape = Place(GUI.Form:CreateIconSkinControl(appearance, {
            width = 194, product = "Halo", builtinOnly = true,
            getPopupAnchor = function() return panel end,
            getContext = function()
                local kind = UI.raidKind
                return { groupId = kind, groupLabel = kind and KindName(kind) }
            end,
            getStyle = function()
                local kind = UI.raidKind
                local row = kind and settings:Read(true).layout[kind]
                if not row then return end
                if row.skin then return row.skin end
                return { iconShape = row.shape, iconZoom = .07, iconShadow = false,
                    iconBorder = kind == "aura" and (row.bold and "medium" or "thin") or "none",
                    iconBorderColor = Color(row.color) }
            end,
            set = function(skin)
                if panel.page == UI.raidKind and panel.shape:IsVisible() then Patch("skin", skin) end
            end,
        }), appearance, 102, 217)
    else
        panel.shape = Choice("shape", 217, {
            { text = core["common.shape.square"], value = "square" },
            { text = core["common.shape.rounded_square"], value = "roundedSquare" },
            { text = core["common.shape.circle"], value = "circle" },
        })
    end
    panel.tintHint = Label(appearance, T("tintHint"), 14, 256, "color.text.secondary", "font.size.sm")
    panel.textHeading = Label(appearance, HUD:T("designer.page.text"), 14, 256, "color.text.heading")
    panel.axisTextBackground = Check(appearance, "axisTextBackground", 14, 253, 282,
        function(value) Patch("axisTextBackground", value) end)
    local outlines = GUI.Form:BuildFontOutlineOptions({
        noneText = HUD:T("designer.outline.none"), outlineText = HUD:T("designer.outline.normal"),
        thickText = HUD:T("designer.outline.thick"), shadowText = HUD:T("designer.outline.shadow"),
        outlineShadowText = HUD:T("designer.outline.outline_shadow"),
    })
    outlines[#outlines + 1] = { text = HUD:T("designer.outline.thick_shadow"), value = "thickShadow" }
    Label(appearance, HUD:T("designer.text.outline"), 14, 289)
    panel.outline = Choice("outline", 283, outlines)
    panel.bold = Check(appearance, "bold", 14, 317, 152, function(value) Patch("bold", value) end)
    panel.colorByType = Check(appearance, "colorByType", 174, 317, 122, function(value) Patch("colorByType", value) end)
    panel.showType = Check(appearance, "showType", 174, 317, 122, function(value) Patch("showType", value) end)
    panel.showWave = Check(appearance, "showWave", 14, 350, 142, function(value) Patch("showWave", value) end)
    panel.sampleStyle = Button(appearance, T("sampleStyle"), 159, 350, 137,
        function() panel:ApplySampleStyle() end, { tooltip = T("sampleHint") })
    panel.detail = Check(appearance, "detail", 14, 350, 282, function(value) Patch("detail", value) end)
    Place(GUI:CreateTexture(props, "color.border.default", 282, GUI.mult or 1), props, 14, 390)
    Flat(Button(props, T("resetOne"), 14, 406, 137, function()
        if CanEdit() then settings:PatchLayout(UI.raidKind, { reset = true }) end
    end, { height = 34 }), "color.text.secondary")
    GUI.Form:StyleDialogPrimary(Button(props, T("done"), 159, 406, 137, function() UI:SelectRaidComponent(nil) end))
end

local function BuildEditor()
    local panel = GUI:CreatePanel(_G.UIParent, { width = 310, height = 458,
        surface = "color.surface.panel", border = "color.border.default", shadow = true })
    panel:SetFrameStrata("FULLSCREEN_DIALOG")
    panel:SetFrameLevel(430)
    panel:SetMovable(true)
    panel:SetClampedToScreen(true)
    panel:EnableMouse(true)
    panel:Hide()
    panel.list, panel.rows, panel.actions = GUI:CreateFrame(panel, { allPoints = true }), {}, {}
    panel.props = GUI:CreateFrame(panel, { allPoints = true })
    BuildHeader(panel)
    BuildList(panel)
    BuildProperties(panel)
    panel.reopen = GUI.Form:CreateButton(_G.UIParent, { width = 148, height = 30, tone = "default",
        text = T("expand"), icon = GUI:GetUIIcon("list-checks"), crop = false, contentAlign = "center", onClick = function()
            if CanUsePanel() then UI.raidCollapsed = nil; UI:RefreshRaidPreview() end
        end })
    panel.reopen:SetPoint("TOPLEFT", panel, "TOPLEFT", 0, 0)
    panel.reopen:SetClampedToScreen(true)
    panel.reopen:SetFrameStrata("FULLSCREEN_DIALOG")
    panel.reopen:SetFrameLevel(430)
    panel.reopen:Hide()
    return panel
end

function UI:SetRaidFullPreview(enabled)
    if not CanEdit() then return false end
    local backToList = self.raidFullPreview and not enabled and self.raidPanelReturn
    if enabled and not self.raidReturn then
        local security = YUI.API and YUI.API.Security
        if security and security.InCombatLockdown and security.InCombatLockdown() then return false end
        self.raidPreviewInput = GUI:CreateFrame(_G.UIParent, { allPoints = true, mouse = false,
            strata = "FULLSCREEN_DIALOG", level = 402 })
        self.raidReturn = GUI.Form:CreateButton(self.raidPreviewInput, { width = 222, height = 44,
            atlas = "common-icon-backarrow", crop = false, iconSize = 22, iconGap = 10,
            contentAlign = "center", fontSizeKey = "font.size.lg",
            selectedSurface = "color.text.heading", selectedBorder = "color.text.heading",
            selectedTextColorKey = "color.control.bg",
            onClick = function() UI:SetRaidFullPreview(false) end })
        self.raidReturn:SetSelected(true)
        self.raidReturn:SetPassThroughButtons("RightButton", "MiddleButton", "Button4", "Button5")
        self.raidReturn:SetPoint("TOP", 0, -72)
        self.raidReturn:SetFrameStrata("FULLSCREEN_DIALOG")
        self.raidReturn:SetFrameLevel(430)
    end
    if enabled then
        self.raidReturn:SetText(self.raidPanelReturn and HUD:T("raid.panel.backToList") or T("return"))
    end
    self.raidFullPreview = enabled == true
    self.toolbar:SetShown(not enabled)
    self.modeSwitcher:SetShown(not enabled)
    if self.raidPreviewInput then self.raidPreviewInput:SetShown(enabled) end
    if backToList then return self:SelectRaidComponent(nil) end
    self:RefreshRaidPreview()
    return true
end

function UI:CloseRaidTransientUI()
    if self.HideSpellAlertPreview then self:HideSpellAlertPreview() end
    local picker = GUI.ColorPicker
    if picker and picker.owner and picker.Close then picker:Close("cancel") end
    if HUD.RaidPanel and HUD.RaidPanel.Close then HUD.RaidPanel:Close() end
    if self.HideSpecializationPicker then self:HideSpecializationPicker() end
    if self.HideGlobalSettings then self:HideGlobalSettings() end
    if self.HideSchemePicker then self:HideSchemePicker() end
    if self.recommendedLibrary then self.recommendedLibrary:Hide() end
    if self.visibilityRuleEditor then self.visibilityRuleEditor:ClosePanel() end
end

function UI:HideRaidWorkspace()
    self:ClearRaidPanelReturn()
    self.raidAnimating, self.raidListAnimating = nil, nil
    if self.raidEditor then self.raidEditor:Hide(); self.raidEditor.reopen:Hide() end
    if self.raidPreviewInput then self.raidPreviewInput:Hide() end
    if HUD.RaidPanel and HUD.RaidPanel.Close then HUD.RaidPanel:Close() end
    if HUD.RaidView and HUD.RaidView.SetDesigner then HUD.RaidView:SetDesigner(false, false) end
    self.raidFullPreview, self.raidUid, self.raidKind = nil, nil, nil
    self.raidDefaultResolved = nil
    self.raidCollapsed = nil
    self.raidEditorBlocked = nil
end

function UI:BlockRaidEditor(blocked)
    if blocked then
        if self.designerMode ~= "raid" or not self.raidEditor or self.raidEditorBlocked then return end
        self.raidEditorBlocked = true
        self:RefreshRaidPreview()
    elseif self.raidEditorBlocked then
        self.raidEditorBlocked = nil
        if self.active and self.designerMode == "raid" then self:RefreshRaidPreview() end
    end
end

local function RefreshList(panel, raid, boss, layout)
    if panel.currentBoss ~= boss or not panel.listReady then
        panel.currentBoss, panel.listReady = boss, true
        panel.map:SetValue(raid and raid.map, true)
        panel.boss:SetValue(boss and boss.boss, true)
        local index = BossIndex(raid, boss)
        if index then
            local players = string.format(T("players"), raid.players)
            local number = index.." / "..#raid.bosses
            panel.players:SetText(players.." · "..T("boss").." "..number)
            if panel.players:GetStringWidth() > headerTextWidth then panel.players:SetText(players.." · "..number) end
        else
            panel.players:SetText("")
        end
        local canStep = index and #raid.bosses > 1
        panel.previous:SetShown(canStep == true)
        panel.next:SetShown(canStep == true)
        panel.boss:SetWidth(canStep and 180 or 238)
        panel.count:SetText(boss and string.format(HUD:T("raid.panel.count"), #boss.items) .. "  ›" or "")
    end
    SetPortrait(panel, boss)
    panel.settings:SetDisabled(not (boss and HUD.RaidPanel and HUD.RaidPanel.Open))
    for _, key in ipairs(kinds) do
        local row, action = layout[key], panel.actions[key]
        panel.rows[key]:SetValue(row.show, true)
        if action.accent ~= row.color then
            action.accent = row.color
            action.icon:SetVertexColor(unpack(Color(row.color)))
        end
        if action.componentShown ~= row.show then
            action.componentShown = row.show
            action:SetAlpha(row.show and 1 or 0.6)
        end
    end
    SetPlaybackButton(panel.animate, UI.raidAnimating == true, "animate")
end

local propertyFields = { "show", "bold", "x", "y", "size", "opacity" }
function UI:RefreshRaidPreview()
    if HUD.IsRaidFaulted and HUD:IsRaidFaulted() then return end
    local editing = self.active and self.designerMode == "raid"
    local enabled = settings:IsEnabled()
    if editing and not enabled and self.raidEnabled ~= false then
        CloseEditorPopups(self.raidEditor)
        self:ClearRaidPanelReturn()
        self.raidCollapsed = nil
    end
    self.raidEnabled = enabled
    -- 战场页自行管理职业参考层和工具栏，只清除副本预览。
    local battleground = self.designerMode == "battleground"
    local ghost = not battleground and enabled and HUD:GetConsolePreference("showOtherMonitors") == true
    if not battleground then
        if self.otherMonitorsButton then
            self.otherMonitorsButton:SetShown(enabled)
            self.otherMonitorsButton:SetSelected(ghost)
        end
        if HUD.View.SetDesignerClassLayer then HUD.View:SetDesignerClassLayer(not editing, editing and ghost) end
    end
    if not editing or not enabled then
        if self.raidPanelReturn then self:ClearRaidPanelReturn() end
        if self.raidFullPreview then
            self.raidFullPreview = nil
            self.raidPreviewInput:Hide()
            if self.active then self.toolbar:Show(); self.modeSwitcher:Show() end
        end
        if not editing and self.raidEditor then self.raidEditor:Hide(); self.raidEditor.reopen:Hide() end
        self.raidAnimating, self.raidListAnimating, self.raidUid, self.raidKind = nil, nil, nil, nil
    end
    local visible = editing and not self.raidEditorBlocked and not self.raidCollapsed
    local playing = visible and (self.raidAnimating == true or self.raidFullPreview == true) or false
    local kind = visible and self.raidKind or nil
    -- 暂停仅关掉播放，保留选中组和播放进度。
    local solo = kind ~= nil and not self.raidFullPreview
    if not battleground and self.spellAlertPreviewButton then
        self.spellAlertPreviewButton:SetSelected(playing or not editing and self.spellAlertPreviewEnabled == true)
    end
    local raid, boss
    if enabled and (editing or (self.active and ghost)) then raid, boss = GetEncounter() end
    local panel = self.raidEditor
    local picking = panel and GUI.ColorPicker and GUI.ColorPicker.owner == panel.color
    local pendingColor = picking and panel.previewField == "color" and panel.previewValue
    local pendingText = panel and panel.textColor and GUI.ColorPicker and GUI.ColorPicker.owner == panel.textColor
        and panel.previewKind == kind and panel.previewField == "texts" and panel.previewValue
    local pendingGlow = panel and panel.glow and panel.glow.color and GUI.ColorPicker
        and GUI.ColorPicker.owner == panel.glow.color and panel.previewKind == kind
        and panel.previewField == "glowAppearance" and panel.previewValue
    if panel then
        panel.previewKind, panel.previewField, panel.previewValue, panel.previewControl = nil, nil, nil, nil
    end
    if HUD.RaidView and HUD.RaidView.SetDesigner then
        HUD.RaidView:SetDesigner(enabled and editing == true, self.active and not editing and ghost or false,
            boss and boss.boss, kind, playing, kind and self.raidUid or nil, solo)
    end
    if not editing then return end
    panel = panel or BuildEditor()
    self.raidEditor = panel
    self:SizeRaidEditor()
    panel.reopen:SetShown(not self.raidFullPreview and not self.raidEditorBlocked and self.raidCollapsed == true)
    if not visible or self.raidFullPreview then
        panel:Hide()
        return
    end
    RefreshBackButton(panel)
    panel.module:SetValue(enabled, true)
    panel.gate:SetShown(not enabled)
    if not enabled then
        panel.page = "locked"
        panel.list:Hide()
        panel.props:Hide()
        panel.back:Hide()
        SetPortrait(panel, nil)
        panel.title:SetText(T("mode"))
        panel.players:SetText(HUD:T("raid.panel.moduleOffShort"))
        GUI:SetTextColorKey(panel.players, "color.state.warning")
        panel.gate:Refresh()
        panel:Show()
        return
    end
    local layout = settings:Read(true).layout
    if panel.page ~= (kind or "list") then
        panel.page = kind or "list"
        panel.list:SetShown(not kind)
        panel.props:SetShown(kind ~= nil)
        panel.back:SetShown(kind ~= nil)
        GUI:SetTextColorKey(panel.players, "color.text.secondary")
        if kind then
            panel.title:SetText(KindName(kind))
            panel.players:SetText(T("components"))
            local axisPage = kind == "timeline"
            local detailLabel = detailLabels[kind]
            panel.detail:SetShown(detailLabel ~= false)
            if detailLabel then panel.detail.text:SetText(T(detailLabel)) end
            panel.shapeLabel:SetShown(kind ~= "ring")
            panel.shape:SetShown(kind ~= "ring")
            panel.textHeading:SetShown(kind == "ring")
            panel.colorByType:SetShown(kind == "aura")
            panel.showType:SetShown(axisPage)
            panel.showWave:SetShown(axisPage)
            panel.axisTextBackground:Hide()
            panel.sampleStyle:Hide()
            if axisPage then panel:BuildTimeline() end
            if axisPage or panel.propertyTabs.items == panel.timelinePages then
                local page = axisPage and "timeline" or "layout"
                panel.propertyTabs:SetItems(axisPage and panel.timelinePages or panel.pages, page)
                panel.showPage(page)
            end
            panel.previewHint:SetText(T(axisPage and "timelineHint" or "previewHint"))
        else
            panel.title:SetText(T("mode"))
            panel.listReady = nil
        end
    end
    panel:Show()
    if kind then
        local row = layout[kind]
        SetPlaybackButton(panel.preview, playing, "resume")
        if row.detail ~= nil then panel.detail:SetValue(row.detail, true) end
        for _, field in ipairs(propertyFields) do
            local control = panel[field]
            control:SetValue(row[field], true)
            control.boundValue = control:GetValue()
        end
        panel.entrance:SetValue(row.entrance, true)
        local bars = kind == "timeline" and row.mode == "bars"
        panel.smoothBars:SetShown(bars)
        if bars then panel.smoothBars:SetValue(row.smoothBars, true) end
        panel.positionHeading:SetText(T(bars and "barPosition" or "position"))
        panel.outline:SetValue(row.outline or "outlineShadow", true)
        panel.tintHint:SetShown(kind == "aura" and row.colorByType == true)
        if panel.propertyTabs:GetValue() == "text" then
            if pendingText then PreviewField(panel, "texts", pendingText, panel.textColor)
            else panel:SyncText(row) end
        end
        if panel.propertyTabs:GetValue() == "glow" then
            if pendingGlow and pendingGlow.style == row.glow
                and (not row.glowAppearance or row.glowAppearance == panel.glow.boundValue) then
                PreviewField(panel, "glowAppearance", pendingGlow, panel.glow)
            else
                panel:SyncGlow(row)
            end
        end
        if kind ~= "ring" then panel.shape:SetValue(row.shape, true) end
        if kind == "aura" then panel.colorByType:SetValue(row.colorByType, true) end
        if panel.dispelLegend then
            local typed = kind == "aura" and row.colorByType == true
            if panel.typedPalette ~= typed then
                panel.typedPalette = typed
                panel.dispelLegend:SetShown(typed)
                if panel.color.text then panel.color.text:SetText(T(typed and "fallbackColor" or "color")) end
                for _, swatch in ipairs(panel.swatches) do swatch:SetShown(not typed) end
            end
        end
        if kind == "timeline" then
            panel:SyncTimeline(row)
            if panel.preparePage and panel.preparePage:IsShown() then panel:SyncPrepare() end
        elseif panel.propertyTabs:GetValue() == "dimensions" then
            panel:SyncDimensions(kind, row)
        end
        if panel.color.boundValue ~= row.color then
            if picking then GUI.ColorPicker:Close("cancel") end
            panel.color.boundValue = row.color
            panel.color:SetValue(Color(row.color), true)
        elseif pendingColor then
            -- 暂停、继续或切换参考层会重绘画布，取色尚未确认时恢复临时色。
            PreviewField(panel, "color", pendingColor)
        end
    else
        RefreshList(panel, raid, boss, layout)
    end
end

function UI:SizeRaidEditor()
    local panel = self.raidEditor
    if not panel then return end
    local width, height = _G.UIParent:GetWidth(), _G.UIParent:GetHeight()
    if panel.fitWidth == width and panel.fitHeight == height then return end
    panel.fitWidth, panel.fitHeight = width, height
    -- 默认位置避开顶部工具栏和切换栏。手动拖动后只缩放面板，保留原生屏幕约束。
    local top, margin = 140, 16
    local scale = math.max(0.4, math.min(1, (height - top - margin) / panel:GetHeight(),
        (width - 2 * margin) / panel:GetWidth()))
    if panel:GetScale() ~= scale then panel:SetScale(scale) end
    if not panel.manualPosition then
        local y = math.max(top, (height - panel:GetHeight() * scale) / 2 + 24)
        panel:ClearAllPoints()
        panel:SetPoint("TOPLEFT", _G.UIParent, "TOPLEFT", margin / scale, -y / scale)
    end
end
