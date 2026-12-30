local YUI = _G.YUI
local HUD, GUI = YUI and YUI.YHUD, YUI and YUI.GUI2
local UI, Model = HUD and HUD.DesignerUI, HUD and HUD.BattlegroundModel
local Settings, View = HUD and HUD.BattlegroundSettings, HUD and HUD.BattlegroundView
if not (YUI and YUI.IsForever and UI and Settings and View and Model and GUI and GUI.Form)
    or UI.RefreshBattlegroundPreview then return end

local Form = GUI.Form
local function T(key) return HUD:T("designer.bg." .. key) end
local function Raid(key) return HUD:T("designer.raid." .. key) end
local maps = { "ab", "ws", "av", "ds" }
local WIDTH, PAD, TOP, ROW, FOOT = 310, 14, 122, 30, 58
local INNER = WIDTH - 2 * PAD
local colors = { "gold", "blue", "green", "purple", "red" }
local map, panel, state, component = "ab"
local callbacks = {}
local function Editing()
    return UI.active and UI.designerMode == "battleground"
end
local function Available()
    return Editing() and state and not UI.battlegroundLayoutActive and not UI.battlegroundCombatPending
        and not UI.saving and not UI.busyKind and not UI.designOperation
end
local function Place(control, parent, x, y)
    control:SetPoint("TOPLEFT", parent, "TOPLEFT", x, -y)
    return control
end
local function Text(parent, caption, x, y, color, font)
    local label = GUI:CreateText(parent, caption, font or "font.size.md",
        color or "color.text.primary", "LEFT")
    label:SetWordWrap(false)
    return Place(label, parent, x, y)
end
local function Button(parent, key, x, y, w, callback)
    return Place(Form:CreateButton(parent, {
        width = w, height = 28, text = T(key),
        onClick = function() if Available() then callback() end end,
    }), parent, x, y)
end
local function Show(frame, visible)
    if frame:IsShown() ~= visible then frame:SetShown(visible) end
end
local function Options(keys)
    local list = {}
    for n, key in ipairs(keys) do list[n] = { value = key, text = T(key) } end
    return list
end

local function PanelOwns(owner)
    while owner and owner ~= panel do owner = owner.GetParent and owner:GetParent() end
    return owner == panel
end

local function ClosePopups()
    -- 材质选择器的菜单可能锚定在内部按钮，归属以整个战场面板为界。
    if GUI.DropdownFrame and PanelOwns(GUI.DropdownFrame.anchor) then GUI:CloseDropdown(false) end
    local picker = GUI.ColorPicker
    if picker and PanelOwns(picker.owner) then picker:Close("cancel") end
end

local function ClearPreview()
    panel.preview, panel.previewControl, panel.previewSlider = nil, nil, nil
    if panel.dragSlider then
        panel.dragSlider.cancelled = true
        panel.dragSlider = nil
    end
end

local function Render()
    callbacks.selected, callbacks.paused = component, panel.collapsed == true
    View:Render(state, panel.preview or Settings:Get(), true, callbacks)
end
-- 普通预览也解析相对锚点。只在打开、改设置、切页和进出 YMove 时同步，演示时钟不注册外框。
local function SyncAnchors(layout)
    if HUD.LayoutBridge and HUD.LayoutBridge.SyncBattlegroundAnchors then
        HUD.LayoutBridge:SyncBattlegroundAnchors(layout)
    end
end
local function Stop()
    if panel and panel.running then
        panel.driver:SetScript("OnUpdate", nil)
        panel.driver:Hide()
        panel.running = nil
    end
end
function UI:SuspendBattlegroundForCombat()
    if not Editing() or not state then return end
    Stop()
    ClearPreview()
    ClosePopups()
    if self.saving or self.busyKind then
        if not self.battlegroundCombatPending then
            self.battlegroundCombatPending = true
            View:Hide()
        end
        return
    end
    if self.designOperation then return end
    self.battlegroundCombatPending = nil
    -- 只挂起工作区，保留草稿。位置编辑中由工作区在布局关闭后调用本方法。
    if self.RestoreRuntimeLayoutSnapshot then self:RestoreRuntimeLayoutSnapshot() end
    self:FinishClose("combat", false)
end
local function OnCombat()
    if not UI.battlegroundLayoutActive then UI:SuspendBattlegroundForCombat() end
end
function UI:FinishPendingBattlegroundCombat()
    -- ClearBusyOperation runs inside the completion / cancel callbacks.
    -- Let them finish restoring the session before closing the workspace.
    if not self.battlegroundCombatPending or panel.combatTimer then return end
    panel.combatTimer = _G.C_Timer.NewTimer(0, function()
        panel.combatTimer = nil
        if UI.battlegroundCombatPending then UI:SuspendBattlegroundForCombat() end
    end)
end

-- 常规页只显示已开启的计时。编辑条形外观时，如当前地图样例全被过滤，借用已开启的复活计时。
local function SyncTimerSample(layout)
    local visible = false
    for _, t in ipairs(state.timers) do
        if t.key ~= "preview:res" and Model:ShowTimer(layout, t.kind) then
            visible = true
            break
        end
    end
    if not visible and component == "timers" and layout.res then
        Model:Timer(state, "preview:res", HUD:T("bg.model.scene.res"), state.team, 15, 31.5, "res")
        return true
    end
    Model:Timer(state, "preview:res")
    return visible and (layout.timers.enabled or component == "timers")
end

local function LoadSample()
    state = Model:Sample(map, Model:DefaultScene(map), 0, "A")
    -- 同屏展示三种争夺图形，只调整设计器样例，不改实战或预测回放。
    if map == "ab" then Model:Point(state, 1, state.points[1].owner, "H", state.now + 12) end
    if panel then panel.driver.elapsed = 0 end
end
-- 每张地图只演示默认片段，计时耗尽或达到 15 秒就重播，避免长时间只剩远期事件。
local function Step(driver, dt)
    if not panel.running or not state or not Editing() or UI.battlegroundLayoutActive
        or UI.battlegroundCombatPending or panel.collapsed then Stop(); return end
    driver.elapsed = driver.elapsed + dt
    if driver.elapsed < 0.1 then return end
    local now = state.now + driver.elapsed
    driver.elapsed = 0
    if now < 15 then Model:Advance(state, now) end
    if now >= 15 or state.phase == "end" or not state.timers[1] then
        LoadSample()
        SyncTimerSample(Settings:Get())
    end
    Render()
end

function UI:SelectBattlegroundComponent(key)
    if not Available() or not panel then return false end
    if key == "common" then key = nil end
    if key and key ~= "info" and key ~= "timers" then return false end
    ClosePopups()
    component, panel.collapsed = key, nil
    self:RefreshBattlegroundPreview()
    return true
end
function callbacks.select(key) UI:SelectBattlegroundComponent(key) end
function callbacks.move(key, x, y)
    if not Available() or (key ~= "info" and key ~= "timers") then return end
    Settings:Patch(key, { x = math.floor(x + 0.5), y = math.floor(y + 0.5) })
end

local function Row(page, label, condition, labelWidth)
    local row = GUI:CreateFrame(page, { width = INNER, height = ROW })
    page.rows[#page.rows + 1] = row
    row.condition = condition
    if label then
        row.label = Text(row, label, 0, 8)
        row.label:SetWidth(labelWidth or INNER - 152)
    end
    return row
end

local function CanEdit(page)
    return Available() and not panel.collapsed and panel.page == page
end

local function TimerStyle(page)
    local row = Row(page, T("style"), nil, 98)
    page.style = Place(Form:CreateDropdown(row, {
        width = 178, height = 28, options = Options({ "bars", "axis" }),
        set = function(value)
            if CanEdit(page) and (value == "bars" or value == "axis") then
                Settings:Patch(nil, { style = value })
            else
                page.style:SetValue(Settings:Get().style, true)
            end
        end,
    }), row, 104, 1)
end

local function CanReplace(layout)
    return map ~= "av" and layout.info.enabled and layout.points
end

local timerTypes = { "capture", "flag", "res", "boss", "start" }
local function BuildCommon(page)
    local function Toggle(key, group, hint, condition)
        local row = Row(page, T(key), condition, INNER - 62)
        local function Read()
            local layout = Settings:Get()
            if key == "replace" then return CanReplace(layout) and layout.replace end
            if group then return layout[key].enabled end
            return layout[key]
        end
        local control
        control = Place(Form:CreateSwitch(row, {
            width = 54, height = 22, motion = false, tooltip = hint and T(hint), get = Read,
            set = function(v)
                if not CanEdit(page) or control.gui2Disabled then control:SetValue(Read(), true); return end
                if group then Settings:Patch(key, { enabled = v })
                else Settings:Patch(nil, { [key] = v }) end
            end,
        }), row, INNER - 54, 4)
        control.rowLabel = row.label
        page[key] = control
    end
    Toggle("replace", false, "replaceTip", "score")
    Toggle("info", true, "replaceTip")
    Toggle("points", false, "replaceTip")
    Toggle("forecast", false, "forecastTip")
    Toggle("timers", true)
    TimerStyle(page)
    Toggle("fill")
    for _, kind in ipairs(timerTypes) do
        local hint = (kind == "capture" or kind == "start") and kind .. "Tip" or nil
        Toggle(kind, false, hint)
    end
    page.layout = Button(Row(page), "layout", 0, 1, INNER, function()
        ClosePopups()
        UI:OpenLayoutMode()
    end)
end

local function SyncToggle(control, value, disabled)
    control:SetValue(value, true)
    if control:SetDisabled(disabled) then
        GUI:SetTextColorKey(control.rowLabel, disabled and "color.text.disabled" or "color.text.primary")
    end
end

local function UpdateCommon(page, layout)
    -- 奥山只调整塔楼统计。条件不满足时开关置灰，保留方案里的接管偏好。
    local available = CanReplace(layout)
    SyncToggle(page.replace, available and layout.replace, not available)
    if page.av ~= (map == "av") then
        page.av = map == "av"
        page.info.rowLabel:SetText(T(page.av and "towers" or "info"))
    end
    page.info:SetValue(layout.info.enabled, true)
    page.points:SetValue(layout.points, true)
    local scores = map == "ab" or map == "ds"
    SyncToggle(page.forecast, layout.forecast, not scores)
    page.timers:SetValue(layout.timers.enabled, true)
    SyncToggle(page.fill, layout.fill, layout.style == "axis")
    for _, kind in ipairs(timerTypes) do
        SyncToggle(page[kind], layout[kind], not layout.timers.enabled)
    end
end

local function CanEditBars(page)
    return CanEdit(page) and page.section == "appearance" and page.tabs:IsVisible()
end

local function TextureSelector(page)
    local row = Row(page, HUD:T("designer.appearance.texture"), "classic", 98)
    local opts = {
        width = 178, height = 28,
        get = function() return Settings:Get().timers.fillTexture end,
        set = function(value)
            if CanEdit(page) and row:IsVisible() then
                Settings:Patch("timers", { fillTexture = value })
            else
                page.fillTexture:SetValue(Settings:Get().timers.fillTexture, true)
            end
        end,
    }
    local media = YUI.Settings
    if media and media.CreateTextureSelector then
        page.fillTexture = media:CreateTextureSelector(row, opts)
    else
        opts.options = {
            { text = HUD:T("designer.texture.solid"), value = "solid" },
            { text = HUD:T("designer.texture.yui_g1"), value = "yui-g1" },
            { text = HUD:T("designer.texture.yui_g2"), value = "yui-g2" },
            { text = Settings.defaultTimerTexture, value = Settings.defaultTimerTexture },
        }
        page.fillTexture = Form:CreateDropdown(row, opts)
    end
    Place(page.fillTexture, row, 104, 1)
end

local function Color(key)
    local r, g, b = Settings:TimerColor(key)
    return { r, g, b, 1 }
end

local function Byte(value) return math.floor(value * 255 + .5) end
local function Hex(c)
    return string.format("#%02x%02x%02x", Byte(c[1]), Byte(c[2]), Byte(c[3]))
end

local paletteFields = { from = true, to = true, bg = true, shine = true }
local function FieldValue(cfg, field)
    if paletteFields[field] then return HUD:RaidBarPalette(cfg)[field] end
    return cfg[field]
end

-- 只写归一化的预览副本或新建的补丁。缺省风格第一次编辑时才复制共享配色。
local function SetField(cfg, field, value)
    if not paletteFields[field] then cfg[field] = value; return end
    local finish = cfg.barFinish
    local palettes = cfg.barPalettes or {}
    if not palettes[finish] then palettes[finish] = HUD:CopyValue(HUD:RaidBarPalette(cfg)) end
    palettes[finish][field] = value
    cfg.barPalettes = palettes
end

local function PatchField(key, field, value)
    if not paletteFields[field] then return Settings:Patch(key, { [field] = value }) end
    -- 拖动光晕时可能还有未确认的取色。只提交本次操作，不把另一项预览带进草稿。
    local cfg = Settings:Get().timers
    local copy = { barFinish = cfg.barFinish, barPalettes = HUD:CopyValue(cfg.barPalettes or {}) }
    SetField(copy, field, value)
    return Settings:Patch("timers", { barPalettes = copy.barPalettes })
end

local function TimerColorPicker(page, row, field, width, labelWidth, x)
    local control
    local function Cancel()
        if panel.previewControl ~= control then return end
        SetField(panel.preview.timers, field, control.boundColor)
        panel.previewControl = nil
        if not panel.previewSlider then panel.preview = nil end
        if CanEdit(page) and control:IsVisible() then Render() end
    end
    control = Place(Form:CreateColorPicker(row, {
        width = width, height = 28, label = labelWidth and T(field) or Raid(field), labelWidth = labelWidth, gap = 6,
        field = labelWidth ~= nil, hasAlpha = false,
        getDefault = function()
            if paletteFields[field] then
                return Color(HUD:RaidBarPalette({ barFinish = Settings:Get().timers.barFinish })[field])
            end
            return Color(panel.defaults.timers[field])
        end,
        preview = function(c)
            if not control.gui2ColorPreviewActive then
                control:SetValue(Color(control.boundColor), true)
                return
            end
            if not CanEdit(page) or not control:IsVisible() then
                if GUI.ColorPicker.owner == control then GUI.ColorPicker:Close("cancel") end
                return
            end
            local value = Hex(c)
            -- 回到原色时保留命名色，只有确认新的 RGB 才写入十六进制值。
            if value == control.boundHex then Cancel(); return end
            panel.preview = panel.preview or Settings:Normalize(Settings:Get())
            panel.previewControl = control
            if FieldValue(panel.preview.timers, field) == value then return end
            SetField(panel.preview.timers, field, value)
            Render()
        end,
        commit = function(c)
            local value = Hex(c)
            if CanEdit(page) and control:IsVisible() and panel.previewControl == control
                and FieldValue(panel.preview.timers, field) == value then
                local _, _, changed = PatchField("timers", field, value)
                if changed then return end
            end
            Cancel()
            control:SetValue(Color(control.boundColor), true)
        end,
        cancel = Cancel,
    }), row, x or 0, 1)
    page[field] = control
end

local function SyncColor(control, key)
    if control.boundColor == key then return false end
    local color = Color(key)
    control:SetValue(color, true)
    control.boundColor, control.boundHex = key, Hex(color)
    return true
end

local function Palette(page)
    local row = Row(page, nil, "appearance")
    TimerColorPicker(page, row, "color", 126, 76)
    page.swatches = {}
    for i, key in ipairs(colors) do
        local r, g, b = Settings:TimerColor(key)
        local button = Place(Form:CreateButton(row, {
            width = 26, height = 24, tooltip = T(key), selectedBorder = "color.border.accent",
            onClick = function()
                if not CanEditBars(page) then return end
                ClosePopups()
                Settings:Patch("timers", { color = key })
            end,
        }), row, INNER - 146 + (i - 1) * 30, 3)
        local chip = GUI:CreateTexture(button, { layer = "ARTWORK" })
        chip:SetPoint("TOPLEFT", 4, -4)
        chip:SetPoint("BOTTOMRIGHT", -4, 4)
        chip:SetColorTexture(r, g, b, 1)
        page.swatches[key] = button
    end
end

local function Slider(page, field, label, low, high, condition, timeline)
    local row = Row(page, nil, condition)
    row.timeline = timeline
    local factor = (field == "scale" or field == "alpha") and 100 or 1
    local period = field == "alertPeriod"
    local key, control = page.key
    local function Stored(value)
        if period then return math.floor(value * 10 + .5) end
        return value / factor
    end
    local function Active()
        return CanEdit(page) and row:IsVisible() and not control.cancelled
    end
    -- 取色和拖动可同时存在。回到起点只还原当前字段，保留未确认的颜色。
    local function Restore()
        if panel.previewSlider == control then
            SetField(panel.preview[key], field, Stored(control.boundValue))
            panel.previewSlider = nil
            if not panel.previewControl then panel.preview = nil end
            if Editing() and state and not UI.battlegroundLayoutActive and not UI.battlegroundCombatPending then
                Render()
            end
        end
        control:SetValue(control.boundValue, true)
    end
    control = Place(Form:CreateSlider(row, {
        width = INNER, inline = true, label = label and T(label) or Raid(field), labelWidth = 114, inputWidth = 46,
        min = low, max = high, step = period and .1 or 1, precision = period and 1 or 0,
        set = function(value)
            if not Active() or value == control.boundValue then return Restore() end
            panel.preview = panel.preview or Settings:Normalize(Settings:Get())
            panel.previewSlider = control
            SetField(panel.preview[key], field, Stored(value))
            Render()
        end,
        onCommit = function(_, value)
            if not Active() then return Restore() end
            if panel.previewSlider ~= control then return end
            local _, _, changed = PatchField(key, field, Stored(value))
            if not changed then Restore() end
        end,
    }), row, 0, 3)
    control.factor = factor
    page.sliders[field] = control
    -- 切页、收起或进入 YMove 后，旧滑轨的最后一次移动和松手不能写回。
    control.slider:HookScript("OnMouseDown", function()
        control.cancelled, panel.dragSlider = not CanEdit(page) or not row:IsVisible(), control
    end)
    control.slider:HookScript("OnMouseUp", function()
        if not Active() then Restore() end
        control.cancelled = nil
        if panel.dragSlider == control then panel.dragSlider = nil end
    end)
    control.inputBox:HookScript("OnEditFocusGained", function() control.cancelled = nil end)
    local function SyncInput(input)
        -- GUI2 在 set 返回后才记录输入的步值，拒绝输入时同步恢复提交基准。
        if not Active() then Restore() end
        input:SetText(string.format(period and "%.1f" or "%.0f", control:GetValue()))
    end
    control.inputBox:HookScript("OnEnterPressed", SyncInput)
    control.inputBox:HookScript("OnEditFocusLost", SyncInput)
end

local function TimerTabs(page)
    page.section = "layout"
    local row = Row(page, nil, "classic")
    page.tabs = Place(Form:CreateUnderlineTabs(row, {
        width = INNER, height = 28, equalWidth = true, gap = 4, showBaseline = true,
        value = page.section, items = {
            { text = HUD:T("designer.page.layout"), value = "layout" },
            { text = HUD:T("designer.page.appearance"), value = "appearance" },
        },
        set = function(value)
            if not CanEdit(page) or not row:IsVisible() then
                page.tabs:SetValue(page.section, true)
                return
            end
            page.section = value
            panel.boundLayout = nil
            UI:RefreshBattlegroundPreview()
        end,
    }), row, 0, 1)
end

local function TimerOptions(page)
    local presets = Row(page, nil, "appearance")
    for i, key in ipairs({ "clean", "orbit" }) do
        page[key] = Place(Form:CreateButton(presets, {
            width = 136, height = 26, text = T(key), tooltip = T(key .. "Tip"),
            onClick = function()
                if not CanEditBars(page) then return end
                ClosePopups()
                Settings:ApplyTimerPreset(key)
            end,
        }), presets, (i - 1) * 146, 2)
    end
    Palette(page)
    page.toggles = {}
    local function Toggle(key, group, x)
        local control
        local function Read() return Settings:Get().timers[key] end
        local function Write(value)
            if not CanEditBars(page) or control.gui2Disabled then control:SetValue(Read(), true); return end
            Settings:Patch("timers", { [key] = value })
        end
        if group then
            control = Place(Form:CreateCheckbox(group, {
                width = 90, height = 26, motion = false, get = Read, set = Write,
                text = key == "border" and HUD:T("designer.appearance.border") or T(key),
            }), group, x, 2)
        else
            local row = Row(page, T(key), "appearance", INNER - 62)
            control = Place(Form:CreateSwitch(row, {
                width = 54, height = 22, motion = false, get = Read, set = Write,
            }), row, INNER - 54, 4)
        end
        page.toggles[key] = control
    end
    Toggle("gradient")
    TimerColorPicker(page, Row(page, nil, "gradient"), "endColor", INNER, 98)
    Toggle("sheen")
    local decorations = Row(page, nil, "appearance")
    Toggle("track", decorations, 0)
    Toggle("border", decorations, 96)
    Toggle("edge", decorations, 192)
    Slider(page, "radius", "radius", 0, 12, "appearance")
    Slider(page, "fillHeight", "fillHeight", 10, 100, "appearance")
end

local function TimelineDropdown(page, field, values, condition)
    local label = field == "alertMode" and T(field) or Raid(field)
    local row = Row(page, label, condition, 98)
    local options = {}
    for i, value in ipairs(values) do
        options[i] = { text = Raid(field .. "." .. value), value = value }
    end
    page[field] = Place(Form:CreateDropdown(row, {
        width = 178, height = 28, options = options,
        set = function(value)
            if CanEdit(page) and row:IsVisible() and HUD:IsRaidTimelineChoice(field, value) then
                if Settings:Patch("timers", { [field] = value }) then return end
            end
            page[field]:SetValue(Settings:Get().timers[field], true)
        end,
    }), row, 104, 1)
end

local function TimelineTabs(page)
    local row = Row(page, nil, "modern")
    page.timelineSection = Place(Form:CreateSegmentedControl(row, {
        width = INNER, height = 26, items = {
            { text = Raid("dimensions"), value = "dimensions" },
            { text = Raid("palette"), value = "palette" },
            { text = Raid("warning"), value = "warning" },
            { text = T("details"), value = "details" },
        },
        set = function(value)
            if not CanEdit(page) or not row:IsVisible() then
                page.timelineSection:SetValue(page.timelineTab, true)
                return
            end
            page.timelineTab = value
            panel.boundLayout = nil
            UI:RefreshBattlegroundPreview()
        end,
    }), row, 0, 2)
end

local function TimelineOptions(page)
    local function Preset(field, condition, key)
        local row = Row(page, nil, condition)
        page[field] = Place(Form:CreateButton(row, {
            width = INNER, height = 28, text = Raid(field),
            onClick = function()
                if not CanEdit(page) or not row:IsVisible() then return end
                ClosePopups()
                Settings:ApplyTimerPreset(key)
            end,
        }), row, 0, 1)
    end
    Slider(page, "barRadius", nil, 0, 12, "dimensions")
    TimelineDropdown(page, "barFinish", { "orbit", "line", "ribbon" }, "palette")
    local swatches = Row(page, nil, "palette")
    TimerColorPicker(page, swatches, "from", 88, nil, 0)
    TimerColorPicker(page, swatches, "to", 88, nil, 97)
    TimerColorPicker(page, swatches, "bg", 88, nil, 194)
    Slider(page, "shine", nil, 0, 100, "palette")
    Preset("resetPalette", "palette", "palette")
    TimelineDropdown(page, "alertMode", { "edge", "glow", "pulse" }, "warning")
    TimerColorPicker(page, Row(page, nil, "warning"), "alertColor", INNER)
    Slider(page, "alertPeriod", nil, .9, 2.4, "pulse")
    page.alertHint = Text(Row(page, nil, "warning"), T("alertHint"), 0, 8, "color.text.secondary", "font.size.sm")
    page.alertHint:SetWidth(INNER)
    Preset("sampleStyle", "modern", "sample")
end

local function BuildAppearance(page)
    page.sliders = {}
    if page.key == "info" then
        Slider(page, "scale", "scale", 55, 160)
        Slider(page, "width", "scoreWidth", 80, 186)
        Slider(page, "height", "scoreHeight", 12, 30)
        Slider(page, "font", "scoreFont", 11, 20)
        Slider(page, "size", "objectiveSize", 18, 40)
        Slider(page, "space", "space", 4, 30)
        Slider(page, "count", "digits", 9, 18)
        Slider(page, "alpha", "alpha", 10, 100)
    else
        TimerStyle(page)
        TimelineDropdown(page, "barStyle", { "classic", "full", "split" }, "bars")
        TextureSelector(page)
        TimerTabs(page)
        TimelineTabs(page)
        Slider(page, "scale", "scale", 55, 160, "layout", "details")
        Slider(page, "width", "barWidth", 108, 360, "barLayout", "dimensions")
        Slider(page, "height", "barHeight", 18, 40, "barLayout", "full")
        Slider(page, "stripHeight", nil, 4, 14, "split")
        Slider(page, "size", "size", 16, 36, "layout", "details")
        Slider(page, "iconX", "iconX", -32, 32, "barLayout", "details")
        Slider(page, "iconY", "iconY", -20, 20, "barLayout", "details")
        Slider(page, "gap", "gap", 0, 20, "layout", "dimensions")
        Slider(page, "iconGap", nil, 0, 16, "barLayout", "dimensions")
        Slider(page, "font", "nameFont", 11, 18, "layout", "details")
        Slider(page, "digits", "digits", 11, 20, "layout", "details")
        Slider(page, "alpha", "alpha", 10, 100, "layout", "details")
    end
end

local function RowVisible(row, page, layout)
    local condition = row.condition
    if not condition then return true end
    if condition == "score" then return map ~= "av" end
    if layout.style ~= "bars" then return condition == "layout" end
    if condition == "bars" then return true end
    local style = layout.timers.barStyle
    if style ~= "classic" then
        local section = row.timeline or condition
        if section == "modern" then return true end
        if section == "full" or section == "split" then return section == style and page.timelineTab == "dimensions" end
        if section == "pulse" then return page.timelineTab == "warning" and layout.timers.alertMode == "pulse" end
        return section == page.timelineTab
    end
    if condition == "classic" then return true end
    if condition == "barLayout" then return page.section == "layout" end
    if condition == "gradient" then return page.section == "appearance" and layout.timers.gradient end
    return condition == page.section
end

local function SyncTimers(page, layout)
    local cfg = layout.timers
    local style = layout.style == "axis" and "axis" or cfg.barStyle
    if page.boundStyle ~= style then
        page.boundStyle, page.timelineTab = style, "dimensions"
        page.timelineSection:SetValue(page.timelineTab, true)
        -- 经典布局最多 15 行，新横条图文页最多 11 行，切页时保持顶边和缩放不变。
        page.layoutHeight = TOP + (style == "classic" and 15 or 11) * ROW + FOOT
    end
    page.barStyle:SetValue(cfg.barStyle, true)
    if style == "classic" then
        if page.section == "appearance" and not page.color then TimerOptions(page) end
    elseif style ~= "axis" then
        if not page.barFinish then TimelineOptions(page) end
        page.barFinish:SetValue(cfg.barFinish, true)
        page.alertMode:SetValue(cfg.alertMode, true)
        local palette = HUD:RaidBarPalette(cfg)
        SyncColor(page.from, palette.from)
        SyncColor(page.to, palette.to)
        SyncColor(page.bg, palette.bg)
        SyncColor(page.alertColor, cfg.alertColor)
    end
end

local function UpdatePage(layout)
    ClearPreview()
    ClosePopups()
    local key = component or "common"
    local page = panel.pages[key]
    if not page then
        page = GUI:CreateFrame(panel, { allPoints = true })
        page.key, page.rows = key, {}
        panel.pages[key] = page
        if component then BuildAppearance(page) else BuildCommon(page) end
    end
    if panel.page ~= page then
        if panel.page then panel.page:Hide() end
        panel.page = page
        page:Show()
        panel.done:SetText(T(component and "done" or "fold"))
    end
    panel.tabs:SetValue(key, true)
    panel.map:SetValue(map, true)
    if page.style then page.style:SetValue(layout.style, true) end
    if component then
        local cfg = layout[component]
        if component == "timers" then SyncTimers(page, layout) end
        for field, slider in pairs(page.sliders) do
            local value = FieldValue(cfg, field)
            slider:SetValue(field == "alertPeriod" and value / 10 or math.floor(value * slider.factor + .5), true)
            slider.boundValue = slider:GetValue()
        end
        if page.fillTexture and page.boundTexture ~= cfg.fillTexture then
            local selector = page.fillTexture
            selector:SetValue(cfg.fillTexture, true)
            -- 重置及切换方案静默赋值，跳过了共享选择器 set 回调中的材质预览更新。
            if selector.bgPreview and GUI.GetStatusBarTexture then
                local path = GUI:GetStatusBarTexture(cfg.fillTexture)
                selector.bgPreview:SetTexture(path)
            end
            page.boundTexture = cfg.fillTexture
        end
        if page.toggles then
            for field, control in pairs(page.toggles) do control:SetValue(cfg[field], true) end
            SyncColor(page.endColor, cfg.endColor)
            if SyncColor(page.color, cfg.color) then
                for name, button in pairs(page.swatches) do button:SetSelected(name == cfg.color) end
            end
        end
    else
        UpdateCommon(page, layout)
    end
    local count = 0
    for _, row in ipairs(page.rows) do
        local visible = RowVisible(row, page, layout)
        Show(row, visible)
        if visible then
            if row.index ~= count then
                row:ClearAllPoints()
                Place(row, page, PAD, TOP + count * ROW)
                row.index = count
            end
            count = count + 1
        end
    end
    local height = TOP + count * ROW + FOOT
    if panel:GetHeight() ~= height then panel:SetHeight(height) end
end

local function StopMoving()
    if panel.moving then panel:StopMovingOrSizing(); panel.moving = nil end
end

local function Fold()
    if not Available() then return end
    panel.collapsed = true
    UI:RefreshBattlegroundPreview()
end

local function Build()
    panel = GUI:CreatePanel(_G.UIParent, { width = WIDTH, height = TOP + 10 * ROW + FOOT,
        surface = "color.surface.panel", border = "color.border.default", shadow = true })
    panel.pages, panel.defaults = {}, Settings:Normalize()
    panel:SetFrameStrata("FULLSCREEN_DIALOG")
    panel:SetFrameLevel(430)
    panel:SetMovable(true)
    panel:SetClampedToScreen(true)
    panel:EnableMouse(true)
    panel:Hide()
    panel:HookScript("OnHide", function()
        StopMoving()
        ClosePopups()
        if not panel:IsShown() then
            Stop()
            ClearPreview()
            panel.boundLayout = nil
        end
    end)
    panel.driver = GUI:CreateFrame(panel, { width = 1, height = 1, mouse = false })
    panel.driver:SetPoint("CENTER")
    panel.driver:Hide()
    local header = Place(GUI:CreateTexture(panel, "color.surface.header", WIDTH - 2, 42, "BACKGROUND"), panel, 1, 1)
    if GUI.AddCornerLayer then GUI:AddCornerLayer(panel, header) end
    local handle = Place(GUI:CreateFrame(panel, { width = WIDTH - 44, height = 42, mouse = true }), panel, 1, 1)
    panel.dragHandle = handle
    handle:RegisterForDrag("LeftButton")
    handle:SetScript("OnDragStart", function()
        if not Available() then return end
        ClosePopups()
        panel.moving, panel.manualPosition = true, true
        panel:StartMoving()
    end)
    handle:SetScript("OnDragStop", StopMoving)
    Place(GUI:CreateTexture(handle, { atlas = "crossedflags", width = 19, height = 19 }), handle, 12, 11)
    panel.title = Text(handle, T("title"), 38, 12, "color.text.heading", "font.size.lg")
    panel.title:SetWidth(124)
    panel.off = Text(handle, T("off"), 168, 14, "color.text.secondary", "font.size.sm")
    panel.off:SetWidth(96)
    panel.fold = Place(GUI:CreateButtonFrame(panel, { width = 30, height = 30, onClick = Fold }), panel, WIDTH - 40, 7)
    GUI:CreateTexture(panel.fold, "color.text.secondary", 12, 2, "ARTWORK"):SetPoint("CENTER")
    GUI:CreateTexture(panel.fold, "color.text.accent", 12, 2, "HIGHLIGHT"):SetPoint("CENTER")

    Text(panel, T("map"), PAD, 57)
    local choices = Options(maps)
    panel.map = Place(Form:CreateDropdown(panel, {
        width = INNER - 82, height = 26, options = function() return choices end,
        set = function(v)
            if v == map then return end
            if not Available() or panel.collapsed or not Model:DefaultScene(v) then
                panel.map:SetValue(map, true)
                return
            end
            map = v
            LoadSample()
            UI:RefreshBattlegroundPreview()
        end,
    }), panel, PAD + 82, 50)
    panel.tabs = Place(Form:CreateUnderlineTabs(panel, {
        width = INNER, height = 34, gap = 4, equalWidth = true, showBaseline = true,
        items = Options({ "common", "info", "timers" }),
        set = function(v)
            if not UI:SelectBattlegroundComponent(v) then panel.tabs:SetValue(component or "common", true) end
        end,
    }), panel, PAD, 81)

    local footer = GUI:CreateFrame(panel, { width = INNER, height = 34 })
    footer:SetPoint("BOTTOMLEFT", panel, "BOTTOMLEFT", PAD, 12)
    Place(GUI:CreateTexture(footer, "color.border.subtle", INNER, 1, "ARTWORK"), footer, 0, -6)
    local half = (INNER - 10) / 2
    panel.reset = Button(footer, "resetOne", 0, 0, half, function()
        ClosePopups()
        Settings:ResetPage(component or "common")
    end)
    panel.reset:SetHeight(34)
    panel.done = Form:StyleDialogPrimary(Button(footer, "fold", half + 10, 0, half, function()
        if component then UI:SelectBattlegroundComponent(nil) else Fold() end
    end))
    panel.reopen = Button(_G.UIParent, "title", 0, 0, 156, function()
        panel.collapsed = nil
        UI:RefreshBattlegroundPreview()
    end)
    panel.reopen:ClearAllPoints()
    panel.reopen:SetPoint("TOPLEFT", panel, "TOPLEFT", 0, 0)
    panel.reopen:SetClampedToScreen(true)
    panel.reopen:SetFrameStrata("FULLSCREEN_DIALOG")
    panel.reopen:SetFrameLevel(432)
    panel.reopen:Hide()
    UI.battlegroundEditor = panel
end

-- 仅在视口或可见行数变化时重排。手动拖动后保留玩家选定的位置。
local function FitPanel()
    if not panel or not state or UI.battlegroundLayoutActive or UI.battlegroundCombatPending then return end
    local width, height = _G.UIParent:GetWidth(), _G.UIParent:GetHeight()
    local dock = UI.toolbar
    local bottom = math.max(148, dock and dock:GetHeight() * dock:GetScale() + 28 or 0)
    local h = panel:GetHeight()
    -- 同一横条布局的子页共用缩放与顶边，展开颜色或呼吸周期时不移动显示方式下拉框。
    if panel.page and panel.page.layoutHeight and panel.page.style:GetValue() == "bars" then
        h = math.max(h, panel.page.layoutHeight)
    end
    if panel.fitWidth == width and panel.fitHeight == height and panel.fitBottom == bottom and panel.fitRows == h then return end
    panel.fitWidth, panel.fitHeight, panel.fitBottom, panel.fitRows = width, height, bottom, h
    local room = math.max(1, height - bottom - 16)
    local scale = math.min(1, room / h, math.max(1, width - 32) / WIDTH)
    if panel:GetScale() ~= scale then
        panel:SetScale(scale)
        panel.reopen:SetScale(scale)
    end
    if not panel.manualPosition then
        local y = 16 + (room - h * scale) / 2
        panel:ClearAllPoints()
        panel:SetPoint("TOPLEFT", _G.UIParent, "TOPLEFT", 16 / scale, -y / scale)
    end
end

function UI:RefreshBattlegroundPreview()
    if self.battlegroundLayoutActive then return true end
    if not Editing() then return self:CloseBattlegroundPreview() end
    if self.battlegroundCombatPending then return end
    -- GUI2 在创建下拉框时立即解析选项。先准备样例，再构建面板。
    if not state then
        LoadSample()
        if HUD.RaidView and HUD.RaidView.SetDesigner then HUD.RaidView:SetDesigner(false, false) end
    end
    if not self.battlegroundEditor then Build() end
    if YUI.Event and not panel.eventsBound then
        YUI.Event:On("PLAYER_REGEN_DISABLED", OnCombat, callbacks,
            { moduleId = HUD.PRODUCT_ID, traceName = "YHUD.BattlegroundDesigner" })
        YUI.Event:On("DISPLAY_SIZE_CHANGED", FitPanel, callbacks)
        YUI.Event:On("UI_SCALE_CHANGED", FitPanel, callbacks)
        panel.eventsBound = true
    end
    if HUD.View.SetDesignerClassLayer then
        HUD.View:SetDesignerClassLayer(false, HUD:GetConsolePreference("showOtherMonitors") == true)
    end
    local layout = Settings:Get()
    local hasTimer = SyncTimerSample(layout)
    SyncAnchors(layout)
    if not panel.collapsed then
        local off = not HUD:IsBattlegroundEnabled()
        if off and not panel.off:IsShown() then
            ClearPreview()
            ClosePopups()
            panel.boundLayout = nil
        end
        Show(panel.off, off)
        -- 草稿提交会替换布局表。同一页、同一布局不重新写控件。
        if panel.boundLayout ~= layout or panel.boundMap ~= map or panel.boundComponent ~= component then
            UpdatePage(layout)
            panel.boundLayout, panel.boundMap, panel.boundComponent = layout, map, component
        end
    end
    FitPanel()
    Show(panel.reopen, panel.collapsed == true)
    Show(panel, not panel.collapsed)
    Render()
    local info = (layout.info.enabled or component == "info") and (map == "av" or layout.replace and layout.points)
    if panel.collapsed or not (info or hasTimer) then Stop()
    elseif not panel.running then
        panel.driver.elapsed = 0
        panel.running = true
        panel.driver:SetScript("OnUpdate", Step)
        panel.driver:Show()
    end
    return true
end

function UI:SetBattlegroundLayoutActive(active)
    if active then
        if self.battlegroundLayoutActive then return true end
        if not Editing() or not state or self.battlegroundCombatPending then return false end
        self.battlegroundLayoutActive = true
        Stop()
        ClosePopups()
        Show(panel, false)
        Show(panel.reopen, false)
        ClearPreview()
        panel.boundLayout = nil
        SyncAnchors(nil)
        View:Render(state, Settings:Get(), true, nil)
        return true
    end
    if not self.battlegroundLayoutActive then return true end
    self.battlegroundLayoutActive = nil
    if self.designEnterState == "exiting" then return true end
    return self:RefreshBattlegroundPreview()
end

function UI:HandleBattlegroundEscape()
    if not Editing() or self.battlegroundLayoutActive then return false end
    if component then return self:SelectBattlegroundComponent(nil) end
    return false
end

function UI:CloseBattlegroundPreview()
    self.battlegroundLayoutActive, self.battlegroundCombatPending = nil, nil
    if not panel or not state then return end
    if panel.combatTimer then panel.combatTimer:Cancel(); panel.combatTimer = nil end
    if panel.eventsBound then YUI.Event:OffOwner(callbacks); panel.eventsBound = nil end
    Stop()
    ClearPreview()
    ClosePopups()
    Show(panel, false)
    Show(panel.reopen, false)
    panel.collapsed, panel.boundLayout = nil, nil
    callbacks.selected, state, component = nil, nil, nil
    View:Hide()
    SyncAnchors(nil)
end
