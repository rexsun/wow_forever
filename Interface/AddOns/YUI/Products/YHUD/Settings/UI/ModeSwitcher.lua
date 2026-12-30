local YUI = _G.YUI
local YHUD = YUI and YUI.YHUD
if not YHUD then return end

local GUI2 = YUI.GUI2
local DesignerUI = YHUD.DesignerUI
local Designer = YHUD.Designer
local View = YHUD.View
if not (GUI2 and GUI2.Form and DesignerUI and Designer and View) then return end

local function T(key, fallback)
    return YHUD:T(key, fallback)
end

local SKYRIDING_GROUP_ID = YHUD.GROUP_IDS and YHUD.GROUP_IDS.SKYRIDING
    or "group:system:skyriding"
local SUPPORTS_SKYRIDING = not (YHUD.Client and YHUD.Client.skyriding == false)
local SKYRIDING_GEOMETRY_FIELDS = {
    width = true, speedHeight = true, vigorHeight = true, secondWindHeight = true,
    rowGap = true, pipGap = true, resourceHeight = true, iconSize = true, ringThickness = true,
    cooldownStyle = true, cooldownBarHeight = true,
}

local function ThemeColor(key)
    return { GUI2:GetColor(key) }
end

local function CooldownTabName()
    local skyriding = YHUD.Skyriding
    return skyriding and skyriding.GetCooldownSpellName and skyriding:GetCooldownSpellName()
        or T("skyriding.settings.cooldown_ability", "技能冷却")
end

local function SkyridingEnabled()
    local profile = Designer.GetProfile and Designer:GetProfile()
    local settings = profile and YHUD.GetSkyridingSettings and YHUD:GetSkyridingSettings(profile)
    return settings and settings.enabled == true or false, settings and Designer.SetSkyridingSettings
end

local function SetSkyridingEnabled(value)
    if DesignerUI.skyridingSettingsRefreshing then return end
    local saved = Designer:SetSkyridingSettings({ enabled = value == true })
    if saved then DesignerUI:ApplySkyridingPreview(false) end
    DesignerUI:RefreshSkyridingSettingsPanel()
    DesignerUI:RefreshMonitorModules()
    return not not saved
end

function DesignerUI:ApplySkyridingPreview(appearanceOnly)
    local session = Designer:GetSession()
    local skyriding = YHUD.Skyriding
    if not (session and View.designMode and self.designerMode == "skyriding"
        and skyriding and skyriding.ApplySettings) then
        return self:ApplyPreview()
    end
    local profile = Designer.GetPresentationProfile
        and Designer:GetPresentationProfile() or Designer:GetProfile()
    if not skyriding:ApplySettings(profile, true, appearanceOnly == true) then return false end
    if appearanceOnly ~= true then
        local synced = skyriding:SyncConfigurationActivity()
        if synced == nil then return false end
        if View.RefreshDesignProjectionAnchors then View:RefreshDesignProjectionAnchors() end
    end
    return true
end

function DesignerUI:RefreshSkyridingSettingsPanel()
    local panel = self.skyridingSettingsPanel
    if not panel then return false end
    local profile = Designer.GetPresentationProfile
        and Designer:GetPresentationProfile() or Designer:GetProfile()
    local settings = YHUD.GetSkyridingSettings
        and YHUD:GetSkyridingSettings(profile) or {}
    local styleId = "halo"
    local styleSettings = settings.styles and settings.styles[styleId] or {}
    self.skyridingSettingsRefreshing = true
    panel.enabled:SetValue(settings.enabled == true, true)
    panel.styleSelector:SetValue(styleId, true)
    panel.styleSelector:Hide()
    panel.width:SetValue(tonumber(styleSettings.width) or 287, true)
    panel.cooldownStyle:SetValue(styleSettings.cooldownStyle or "right", true)
    panel.speedHeight:SetValue(tonumber(styleSettings.speedHeight) or 16, true)
    panel.rowGap:SetValue(tonumber(styleSettings.rowGap) or 1, true)
    panel.pipGap:SetValue(tonumber(styleSettings.pipGap) or 2, true)
    panel.resourceHeight:SetValue(
        tonumber(styleSettings.resourceHeight) or 8,
        true
    )
    panel.iconSize:SetValue(tonumber(styleSettings.iconSize) or 48, true)
    panel.ringThickness:SetValue(
        tonumber(styleSettings.ringThickness) or 4,
        true
    )
    panel.vigorHeight:SetValue(tonumber(styleSettings.vigorHeight) or 9, true)
    panel.secondWindHeight:SetValue(
        tonumber(styleSettings.secondWindHeight) or 9,
        true
    )
    panel.vigorColor:SetValue(
        styleSettings.vigorColor or { 0.10, 0.88, 0.64, 1 },
        true
    )
    panel.secondWindColor:SetValue(
        styleSettings.secondWindColor or { 1.00, 0.76, 0.18, 1 },
        true
    )
    panel.speedFont:SetTarget("yhud:skyriding/speedText")
    panel.cooldownBarTextFont:SetTarget("yhud:skyriding/cooldownBarText")
    for _, field in ipairs({ "cooldownBarHeight", "cooldownBarTexture", "cooldownBarColor",
        "cooldownBarBackgroundColor", "cooldownBarBorder", "cooldownBarText" }) do
        panel[field]:SetValue(styleSettings[field], true)
    end
    panel.cooldownBarBorderColor:SetValue(type(styleSettings.cooldownBarBorderColor) == "table"
        and styleSettings.cooldownBarBorderColor or ThemeColor("color.border.subtle"), true)
    panel.fillTexture:SetValue(styleSettings.fillTexture or "solid", true)
    panel.border:SetValue(styleSettings.border or 1, true)
    panel.speedText:SetValue(styleSettings.speedText ~= false, true)
    for _, field in ipairs({ "speedColor", "thrillColor", "backgroundColor", "emptyColor" }) do
        panel[field]:SetValue(styleSettings[field], true)
    end
    panel.borderColor:SetValue(type(styleSettings.borderColor) == "table"
        and styleSettings.borderColor or ThemeColor("color.border.subtle"), true)
    local horizon = styleId == "horizon"
    panel.resourceHeight:SetShown(horizon)
    panel.iconSize:SetShown(horizon)
    panel.ringThicknessLabel:SetShown(horizon)
    panel.ringThickness:SetShown(horizon)
    panel.vigorHeight:SetShown(not horizon)
    panel.secondWindHeight:SetShown(not horizon)
    local extraHeight = horizon and 38 or 0
    panel:SetHeight(540 + extraHeight)
    local barMode = styleSettings.cooldownStyle == "bar"
    local page = panel.page or "layout"
    local abilityName = CooldownTabName()
    if panel.tabItems[4].text ~= abilityName then
        panel.tabItems[4].text = abilityName
        panel.tabs:SetItems(panel.tabItems, page)
    end
    panel.tabs:SetValue(page, true)
    for id, controls in pairs(panel.pages) do
        for index = 1, #controls do controls[index]:SetShown(id == page) end
    end
    for _, control in ipairs(panel.cooldownBarControls) do
        control:SetShown(page == "cooldown" and barMode)
    end
    self.skyridingSettingsRefreshing = false
    return true
end

function DesignerUI:EnsureSkyridingSettingsPanel()
    if not SUPPORTS_SKYRIDING then return nil end
    if self.skyridingSettingsPanel then return self.skyridingSettingsPanel end
    local panel = GUI2:CreatePanel(_G.UIParent, {
        width = 360,
        height = 578,
        surface = "color.surface.panel",
        border = "color.border.default",
    })
    panel:SetFrameStrata("FULLSCREEN_DIALOG")
    panel:SetFrameLevel(430)
    panel:EnableMouse(true)
    panel:SetMovable(true)
    panel:SetClampedToScreen(true)
    panel:Hide()

    panel.dragHandle = GUI2:CreateFrame(panel, {
        width = 324,
        height = 34,
        mouse = true,
    })
    panel.dragHandle:SetPoint("TOP", panel, "TOP", 0, -8)
    panel.dragHandle:RegisterForDrag("LeftButton")
    panel.dragHandle:SetScript("OnDragStart", function()
        if DesignerUI.active then
            DesignerUI.manualPanel = true
            panel:StartMoving()
        end
    end)
    panel.dragHandle:SetScript("OnDragStop", function()
        panel:StopMovingOrSizing()
    end)
    local lastHeaderClick = 0
    panel.dragHandle:SetScript("OnMouseUp", function(_, button)
        if button and button ~= "LeftButton" then return end
        local now = _G.GetTime and _G.GetTime() or 0
        if now - lastHeaderClick <= 0.35 then
            DesignerUI.manualPanel = false
            if DesignerUI.PositionSkyridingSettingsPanel then
                DesignerUI:PositionSkyridingSettingsPanel(true)
            end
            lastHeaderClick = 0
        else
            lastHeaderClick = now
        end
    end)

    panel.title = GUI2:CreateText(
        panel.dragHandle,
        T("skyriding.settings.title", "驭龙术设置"),
        "font.size.lg",
        "color.text.primary",
        "LEFT"
    )
    panel.title:SetPoint("LEFT", panel.dragHandle, "LEFT", 2, 0)

    panel.enabledLabel = GUI2:CreateText(
        panel,
        T("skyriding.settings.enabled", "启用"),
        "font.size.md",
        "color.text.primary",
        "LEFT"
    )
    panel.enabledLabel:SetPoint("TOPLEFT", panel, "TOPLEFT", 18, -58)
    panel.enabled = GUI2.Form:CreateSwitch(panel, {
        width = 64,
        height = 24,
        get = SkyridingEnabled,
        set = SetSkyridingEnabled,
    })
    panel.enabled:SetPoint("TOPRIGHT", panel, "TOPRIGHT", -18, -52)

    panel.styleSelector = GUI2.Form:CreateSegmentedControl(panel, {
        width = 324,
        height = 28,
        value = "horizon",
        items = {
            {
                text = T("skyriding.style.horizon", "横贯式"),
                value = "horizon",
            },
            {
                text = T("skyriding.style.halo", "堆叠式"),
                value = "halo",
            },
        },
        set = function(value)
            if DesignerUI.skyridingSettingsRefreshing then return end
            if Designer:SetSkyridingSettings({ style = value }) then
                DesignerUI:ApplySkyridingPreview(false)
                DesignerUI:RefreshSkyridingSettingsPanel()
                if DesignerUI.PositionSkyridingSettingsPanel then
                    DesignerUI:PositionSkyridingSettingsPanel(false)
                end
            end
        end,
    })
    panel.styleSelector:SetPoint("TOPLEFT", panel, "TOPLEFT", 18, -52)
    panel.styleSelector:Hide()

    local function SetDraftSetting(patch)
        if DesignerUI.skyridingSettingsRefreshing then return end
        local styleId = "halo"
        local settings = Designer:SetSkyridingStyleSettings(styleId, patch)
        if not settings then return end
        local appearanceOnly = true
        for field in pairs(patch) do
            if SKYRIDING_GEOMETRY_FIELDS[field] then appearanceOnly = false; break end
        end
        DesignerUI:ApplySkyridingPreview(appearanceOnly)
        DesignerUI:RefreshSkyridingSettingsPanel()
    end

    local fieldWidth, labelWidth, columnGap = 324, 118, 10
    local controlOffset = labelWidth + columnGap
    local controlWidth = fieldWidth - controlOffset
    local rowHeight, rowStep, firstRowTop = 30, 38, 140
    local function PlaceRow(control, row, label)
        local centerY = -firstRowTop - (row - 1) * rowStep - rowHeight / 2
        control:ClearAllPoints()
        control:SetPoint("LEFT", panel, "TOPLEFT", 18 + (label and controlOffset or 0), centerY)
        if label then
            label:SetWidth(labelWidth)
            label:SetWordWrap(false)
            label:ClearAllPoints()
            label:SetPoint("LEFT", panel, "TOPLEFT", 18, centerY)
        end
        return control
    end

    local function CreateSettingSlider(field, label, minimum, maximum, step)
        local control = GUI2.Form:CreateSlider(panel, {
            width = fieldWidth,
            inline = true,
            label = label,
            labelWidth = controlOffset,
            inputWidth = 56,
            min = minimum,
            max = maximum,
            step = step,
            precision = 0,
            set = function(value)
                local patch = {}
                patch[field] = tonumber(value)
                SetDraftSetting(patch)
            end,
        })
        panel[field] = control
        return control
    end

    PlaceRow(CreateSettingSlider(
        "width",
        T("skyriding.settings.width", "宽度"),
        180,
        720,
        5
    ), 1)
    PlaceRow(CreateSettingSlider(
        "speedHeight",
        T("skyriding.settings.speed_height", "速度条高度"),
        8,
        40,
        1
    ), 2)
    CreateSettingSlider(
        "resourceHeight",
        T("skyriding.settings.resource_height", "资源高度"),
        4,
        28,
        1
    ):SetPoint("TOPLEFT", panel, "TOPLEFT", 18, -170)
    CreateSettingSlider(
        "iconSize",
        T("skyriding.settings.icon_size", "中央图标尺寸"),
        28,
        96,
        1
    ):SetPoint("TOPLEFT", panel, "TOPLEFT", 18, -208)
    PlaceRow(CreateSettingSlider(
        "vigorHeight",
        T("skyriding.settings.vigor_height", "精力高度"),
        4,
        28,
        1
    ), 3)
    PlaceRow(CreateSettingSlider(
        "secondWindHeight",
        T("skyriding.settings.second_wind_height", "复苏之风高度"),
        4,
        28,
        1
    ), 4)

    panel.ringThicknessLabel = GUI2:CreateText(
        panel,
        T("skyriding.settings.ring_thickness", "圆环粗细"),
        "font.size.md",
        "color.text.primary",
        "LEFT"
    )
    panel.ringThicknessLabel:SetWidth(118)
    panel.ringThicknessLabel:SetPoint(
        "LEFT",
        panel,
        "TOPLEFT",
        18,
        -261
    )

    panel.ringThickness = GUI2.Form:CreateDropdown(panel, {
        width = 196,
        height = 30,
        options = {
            { text = "4", value = 4 },
            { text = "8", value = 8 },
            { text = "14", value = 14 },
        },
        set = function(value)
            SetDraftSetting({ ringThickness = tonumber(value) })
        end,
    })
    panel.ringThickness:SetPoint("TOPLEFT", panel, "TOPLEFT", 146, -246)

    PlaceRow(CreateSettingSlider(
        "rowGap",
        T("skyriding.settings.row_gap", "行间距"),
        0,
        16,
        1
    ), 5)
    PlaceRow(CreateSettingSlider(
        "pipGap",
        T("skyriding.settings.pip_gap", "格子间距"),
        0,
        12,
        1
    ), 6)

    panel.speedFontLabel = GUI2:CreateText(
        panel,
        T("skyriding.settings.speed_font", "速度文字字体"),
        "font.size.md",
        "color.text.primary",
        "LEFT"
    )
    panel.speedFont = GUI2.Form:CreateFontStyle(panel, {key="yhud:skyriding/speedText", width=controlWidth})
    PlaceRow(panel.speedFont, 2, panel.speedFontLabel)

    panel.pages = {
        layout = { panel.width, panel.speedHeight, panel.vigorHeight, panel.secondWindHeight,
            panel.rowGap, panel.pipGap },
        appearance = {},
        text = { panel.speedFontLabel, panel.speedFont },
        cooldown = {},
    }
    panel.page = "layout"
    panel.tabItems = {
        { text = T("designer.page.layout", "布局"), value = "layout" },
        { text = T("designer.page.appearance", "外观"), value = "appearance" },
        { text = T("designer.page.text", "文字"), value = "text" },
        { text = CooldownTabName(), value = "cooldown" },
    }
    panel.tabs = GUI2.Form:CreateUnderlineTabs(panel, {
        width = 324, height = 30, equalWidth = true, gap = 8, showBaseline = true,
        overflow = "scroll", contentAlignment = "CENTER",
        value = panel.page,
        items = panel.tabItems,
        set = function(value)
            panel.page = value
            DesignerUI:RefreshSkyridingSettingsPanel()
        end,
    })
    panel.tabs:SetPoint("TOPLEFT", panel, "TOPLEFT", 18, -94)

    local function Keep(page, control)
        local controls = panel.pages[page]
        controls[#controls + 1] = control
        return control
    end
    panel.cooldownStyleLabel = Keep("cooldown", GUI2:CreateText(panel,
        T("skyriding.settings.ability_style", "显示样式"),
        "font.size.md", "color.text.primary", "LEFT"))
    panel.cooldownStyle = Keep("cooldown", GUI2.Form:CreateDropdown(panel, {
        width = controlWidth, height = rowHeight, value = "right",
        options = {
            { text = T("skyriding.cooldown.left", "图标在左侧"), value = "left" },
            { text = T("skyriding.cooldown.right", "图标在右侧"), value = "right" },
            { text = T("skyriding.cooldown.bar", "进度条"), value = "bar" },
        },
        set = function(value) SetDraftSetting({ cooldownStyle = value }) end,
    }))
    PlaceRow(panel.cooldownStyle, 1, panel.cooldownStyleLabel)
    local textureLabel = Keep("appearance", GUI2:CreateText(panel,
        T("designer.appearance.texture", "条材质"), "font.size.md", "color.text.primary", "LEFT"))
    panel.fillTexture = Keep("appearance", YUI.Settings:CreateTextureSelector(panel, {
        width = controlWidth, height = rowHeight,
        get = function()
            local profile = Designer.GetPresentationProfile
                and Designer:GetPresentationProfile() or Designer:GetProfile()
            return YHUD:GetSkyridingSettings(profile).styles.halo.fillTexture
        end,
        set = function(value) SetDraftSetting({ fillTexture = value }) end,
    }))
    PlaceRow(panel.fillTexture, 1, textureLabel)
    PlaceRow(Keep("appearance", CreateSettingSlider("border",
        T("designer.appearance.border", "边框"), 0, 12, 1)), 2)

    local function CreateColor(field, label, page, row, defaultToken)
        local control = GUI2.Form:CreateColorPicker(panel, {
            width = fieldWidth, height = rowHeight, label = label,
            labelWidth = labelWidth, gap = columnGap,
            field = false, hasAlpha = true,
            set = function(value)
                local patch = {}; patch[field] = value; SetDraftSetting(patch)
            end,
            getDefault = function()
                if defaultToken then return ThemeColor(defaultToken) end
                return YHUD:GetDefaultSkyridingStyleSettings("halo")[field]
            end,
        })
        panel[field] = Keep(page, control)
        PlaceRow(control, row)
    end
    CreateColor("speedColor", T("skyriding.settings.speed_color", "速度颜色"), "appearance", 3)
    CreateColor("thrillColor", T("skyriding.settings.thrill_color", "高速颜色"), "appearance", 4)
    CreateColor("vigorColor", T("skyriding.settings.vigor_color", "精力颜色"), "appearance", 5)
    CreateColor("secondWindColor", T("skyriding.settings.second_wind_color", "复苏之风颜色"), "appearance", 6)
    CreateColor("backgroundColor", T("skyriding.settings.speed_background", "速度背景"), "appearance", 7)
    CreateColor("emptyColor", T("skyriding.settings.resource_background", "资源背景"), "appearance", 8)
    CreateColor("borderColor", T("designer.appearance.border_color", "边框颜色"),
        "appearance", 9, "color.border.subtle")
    local speedTextLabel = Keep("text", GUI2:CreateText(panel,
        T("skyriding.settings.speed_text", "显示速度文字"), "font.size.md", "color.text.primary", "LEFT"))
    panel.speedText = Keep("text", GUI2.Form:CreateSwitch(panel, {
        width = 64, height = 24,
        set = function(value) SetDraftSetting({ speedText = value == true }) end,
    }))
    PlaceRow(panel.speedText, 1, speedTextLabel)

    PlaceRow(Keep("cooldown", CreateSettingSlider("cooldownBarHeight",
        T("skyriding.settings.cooldown_bar_height", "高度"), 4, 40, 1)), 2)
    local cooldownTextureLabel = Keep("cooldown", GUI2:CreateText(panel,
        T("designer.appearance.texture", "条材质"), "font.size.md", "color.text.primary", "LEFT"))
    panel.cooldownBarTexture = Keep("cooldown", YUI.Settings:CreateTextureSelector(panel, {
        width = controlWidth, height = rowHeight,
        get = function()
            local profile = Designer.GetPresentationProfile
                and Designer:GetPresentationProfile() or Designer:GetProfile()
            return YHUD:GetSkyridingSettings(profile).styles.halo.cooldownBarTexture
        end,
        set = function(value) SetDraftSetting({ cooldownBarTexture = value }) end,
    }))
    PlaceRow(panel.cooldownBarTexture, 3, cooldownTextureLabel)
    CreateColor("cooldownBarColor", T("skyriding.settings.cooldown_bar_color", "填充颜色"), "cooldown", 4)
    CreateColor("cooldownBarBackgroundColor", T("skyriding.settings.cooldown_bar_background", "背景颜色"), "cooldown", 5)
    PlaceRow(Keep("cooldown", CreateSettingSlider("cooldownBarBorder",
        T("designer.appearance.border", "边框"), 0, 12, 1)), 6)
    CreateColor("cooldownBarBorderColor", T("designer.appearance.border_color", "边框颜色"),
        "cooldown", 7, "color.border.subtle")
    local cooldownTextLabel = Keep("cooldown", GUI2:CreateText(panel,
        T("skyriding.settings.cooldown_bar_text", "显示倒计时"), "font.size.md", "color.text.primary", "LEFT"))
    panel.cooldownBarText = Keep("cooldown", GUI2.Form:CreateSwitch(panel, {
        width = 64, height = 24,
        set = function(value) SetDraftSetting({ cooldownBarText = value == true }) end,
    }))
    PlaceRow(panel.cooldownBarText, 8, cooldownTextLabel)
    local cooldownFontLabel = Keep("cooldown", GUI2:CreateText(panel,
        T("skyriding.settings.cooldown_font", "倒计时字体"), "font.size.md", "color.text.primary", "LEFT"))
    panel.cooldownBarTextFont = Keep("cooldown", GUI2.Form:CreateFontStyle(panel, {
        key = "yhud:skyriding/cooldownBarText", width = controlWidth,
    }))
    PlaceRow(panel.cooldownBarTextFont, 9, cooldownFontLabel)
    panel.cooldownBarControls = {
        panel.cooldownBarHeight, cooldownTextureLabel, panel.cooldownBarTexture,
        panel.cooldownBarColor, panel.cooldownBarBackgroundColor, panel.cooldownBarBorder,
        panel.cooldownBarBorderColor, cooldownTextLabel, panel.cooldownBarText,
        cooldownFontLabel, panel.cooldownBarTextFont,
    }

    panel.resetSettings = GUI2.Form:CreateButton(panel, {
        text = T("skyriding.settings.reset", "恢复默认设置"),
        width = 144,
        height = 30,
        onClick = function()
            local styleId = "halo"
            local defaults = YHUD:GetDefaultSkyridingStyleSettings(styleId)
            if Designer:SetSkyridingStyleSettings(styleId, defaults) then
                DesignerUI:ApplySkyridingPreview(false)
                DesignerUI:RefreshSkyridingSettingsPanel()
            end
        end,
    })
    panel.resetSettings:SetPoint("BOTTOMLEFT", panel, "BOTTOMLEFT", 18, 16)

    self.skyridingSettingsPanel = panel
    if self.PositionSkyridingSettingsPanel then
        self:PositionSkyridingSettingsPanel(false)
    end
    return panel
end

function View:SetDesignerSurfaceVisible(visible)
    visible = visible ~= false
    if self.designerSurfaceVisible == visible then return false end
    self.designerSurfaceVisible = visible
    if visible then
        if self.ProjectAllGroupVisibility then
            self:ProjectAllGroupVisibility()
        end
        if self.designMode and self.RefreshDesignModePresentation then
            self:RefreshDesignModePresentation(true, true, true)
        end
    else
        for _, runtime in pairs(self.groups or {}) do
            if runtime.frame then runtime.frame:Hide() end
            if runtime.designHeader then runtime.designHeader:Hide() end
            if runtime.designMover then runtime.designMover:Hide() end
            if runtime.designOutline then runtime.designOutline:Hide() end
        end
        if self.ProjectAllGroupVisibility then
            self:ProjectAllGroupVisibility()
        end
    end
    return true
end

local function SupportsBattleground()
    return YHUD.Client and YHUD.Client.id == "forever"
        and YHUD.BattlegroundSettings and DesignerUI.RefreshBattlegroundPreview
end

local function RaidFaulted()
    return YHUD.IsRaidFaulted and YHUD:IsRaidFaulted()
end

local function ResolveMode(mode)
    if mode == "raid" and YHUD.RaidSettings and DesignerUI.RefreshRaidPreview
        and not RaidFaulted() then return mode end
    if mode == "battleground" and SupportsBattleground() then return mode end
    if mode == "skyriding" and SUPPORTS_SKYRIDING then return mode end
    return "cooldown"
end

-- 页签只切换预览，旁边的开关独立控制实战。
local function ModuleState(mode)
    if mode == "cooldown" then
        return not YHUD.IsClassMonitorEnabled or YHUD:IsClassMonitorEnabled(),
            YHUD.IsClassMonitorEnabled and YHUD.SetClassMonitorEnabled
    elseif mode == "battleground" then
        return YHUD.IsBattlegroundEnabled and YHUD:IsBattlegroundEnabled(),
            YHUD.IsBattlegroundEnabled and YHUD.SetBattlegroundEnabled
    elseif mode == "raid" then
        local sound = YUI.Sound
        local enabled = sound and sound.IsRaidMonitorEnabled and sound:IsRaidMonitorEnabled()
        return enabled, sound and sound.IsRaidMonitorEnabled and sound.SetRaidMonitorEnabled
            and (enabled or (sound.RaidRules and not sound.raidFaulted and not RaidFaulted()))
    end
    if mode == "skyriding" and SUPPORTS_SKYRIDING then
        return SkyridingEnabled()
    end
end

function DesignerUI:RefreshMonitorModules()
    if not self.monitorModules then return end
    for _, item in ipairs(self.monitorModules) do
        local mode, toggle = item.value, item.toggle
        local enabled, writable = ModuleState(mode)
        enabled = enabled == true
        if toggle:GetValue() ~= enabled then toggle:SetValue(enabled, true) end
        local disabled = self.monitorSwitchesBlocked == true or not writable
        if item.toggleDisabled ~= disabled then
            item.toggleDisabled = disabled
            toggle:SetDisabled(disabled)
        end
        if mode == "raid" then
            local faulted = RaidFaulted() == true
            if item.faulted ~= faulted then
                item.faulted = faulted
                self.modeSwitcher:SetItemDisabled(mode, faulted)
            end
        end
    end
end

local function SetRaidEnabled(value)
    local ok, code = YUI.Sound:SetRaidMonitorEnabled(value)
    if ok and DesignerUI.RefreshRaidModuleToggle then DesignerUI:RefreshRaidModuleToggle() end
    return ok, code
end

function DesignerUI:SetMonitorModuleEnabled(mode, value)
    if not self.active or self.monitorSwitchesBlocked or self.busyKind or self.saving or self.designOperation then
        self:RefreshMonitorModules()
        return false
    end
    local enabled, writable = ModuleState(mode)
    local ok
    if writable and type(value) == "boolean" and enabled ~= value then
        if mode == "cooldown" then
            ok = YHUD:SetClassMonitorEnabled(value)
        elseif mode == "battleground" then
            ok = YHUD:SetBattlegroundEnabled(value)
            if ok and self.designerMode == mode then self:RefreshBattlegroundPreview() end
        elseif mode == "raid" then
            if YHUD.GuardRaidCall then
                local safe, saved = YHUD:GuardRaidCall(SetRaidEnabled, value)
                ok = safe and saved
            else
                ok = SetRaidEnabled(value)
            end
        elseif mode == "skyriding" then
            return SetSkyridingEnabled(value)
        end
    end
    -- 写入失败时，撤回开关控件已经显示的临时值。
    self:RefreshMonitorModules()
    return ok == true
end

-- 标题、开关分别命中，保持两个客户端的相邻模块间距一致。
local TAB_WIDTH, TAB_GAP, SWITCH_WIDTH, SWITCH_OFFSET = 136, 88, 50, 8
local function AddBattlegroundBadge(button)
    if not (GUI2.Data and GUI2.Data.CreateNewFeatureBadge) then return end
    local contour = YUI.Assets and YUI.Assets:Product("yhud", "gui\\bar-corners\\mask-8-15.tga")
    local badge = GUI2.Data:CreateNewFeatureBadge(button, T("designer.mode.new"), contour)
    if not badge then return end
    local label = button.text
    local space = badge:GetWidth() + 5
    local width = label:GetStringWidth()
    -- 让标题和「新」作为整体居中，长译名不会进入开关热区。
    if width + space > TAB_WIDTH - 4 then label:SetScale((TAB_WIDTH - 4 - space) / width) end
    label:ClearAllPoints()
    label:SetPoint("CENTER", button, "CENTER", -space / (2 * label:GetScale()), 0)
    badge:SetPoint("LEFT", label, "RIGHT", 5, 1)
end

function DesignerUI:EnsureModeSwitcher()
    if self.modeSwitcher then return self.modeSwitcher end
    local raid = YHUD.RaidSettings and self.RefreshRaidPreview
    local battleground = SupportsBattleground()
    if not SUPPORTS_SKYRIDING and not raid and not battleground then return nil end
    local items = {
        { value = "cooldown", text = "|A:class:18:18|a " .. T("designer.raid.class") },
    }
    if raid then
        items[#items + 1] = { value = "raid", text = "|A:raid:18:18|a " .. T("designer.raid.mode") }
    end
    if battleground then
        items[#items + 1] = { value = "battleground", text = "|A:crossedflags:18:18|a " .. T("designer.mode.battleground") }
    end
    if SUPPORTS_SKYRIDING then
        items[#items + 1] = { value = "skyriding", text = "|A:dragon-rostrum:18:18|a " .. T("designer.mode.skyriding") }
    end
    local tabs = GUI2.Form:CreateUnderlineTabs(self.toolbar, {
        name = "YUI_YHUD_DesignerModeSwitcher",
        width = #items * (TAB_WIDTH + TAB_GAP) - TAB_GAP,
        height = 38,
        gap = TAB_GAP,
        equalWidth = true,
        contentAlignment = "CENTER",
        showBaseline = false,
        lineOffsetY = 0,
        indicatorHeight = 3,
        value = self.designerMode or "cooldown",
        items = items,
        set = function(value) DesignerUI:SetDesignerMode(value) end,
    })
    tabs:SetPoint("BOTTOM", self.toolbar, "BOTTOM", -(SWITCH_WIDTH + SWITCH_OFFSET) / 2, 1)
    tabs:SetFrameLevel(self.toolbar:GetFrameLevel() + 2)
    for index, item in ipairs(items) do
        local button = tabs.buttons[index]
        if item.value == "battleground" then AddBattlegroundBadge(button) end
        local mode = item.value
        item.toggle = GUI2.Form:CreateSwitch(tabs, {
            width = SWITCH_WIDTH, height = 22, motion = false, label = item.text,
            tooltip = T(mode == "skyriding" and "designer.mode.skyriding_tip" or "designer.toolbar.immediate"),
            get = function() return ModuleState(mode) == true end,
            set = function(value) self:SetMonitorModuleEnabled(mode, value) end,
        })
        item.toggle:SetPoint("LEFT", button, "RIGHT", SWITCH_OFFSET, 0)
        if index < #items then
            local line = GUI2:CreateTexture(tabs, nil, "ARTWORK")
            GUI2:SetTexturePaintKey(line, "color.border.subtle")
            line:SetPoint("LEFT", button, "RIGHT", (TAB_GAP + SWITCH_WIDTH + SWITCH_OFFSET) / 2, 0)
            line:SetSize(GUI2.mult or 1, 24)
        end
        button:HookScript("OnEnter", function(owner)
            local tip = item.value == "skyriding" and "designer.mode.skyriding_tip"
                or not item.toggle:GetValue() and "designer.mode.off_tip"
            if tip then GUI2.Tooltip:Show(owner, { title = T(tip) }) end
        end)
        button:HookScript("OnLeave", function() YUI.HideGameTooltip() end)
    end
    tabs:Hide()
    self.modeSwitcher = tabs
    self.monitorModules = items
    self.designerMode = self.designerMode or "cooldown"
    if self.UpdateToolbarDock then self:UpdateToolbarDock() end
    self:RefreshMonitorModules()
    return tabs
end

function DesignerUI:SyncDesignerModePresentation()
    local mode = ResolveMode(self.designerMode)
    self.designerMode = mode
    local skyriding = YHUD.Skyriding
    if View.SetDesignerSkyridingState then
        View:SetDesignerSkyridingState(mode == "skyriding")
    end
    if self.RefreshRaidPreview and not RaidFaulted() then
        if YHUD.GuardRaidCall then
            local ok = YHUD:GuardRaidCall(self.RefreshRaidPreview, self)
            if not ok and mode == "raid" then
                mode = "cooldown"
                self.designerMode = mode
            end
        else self:RefreshRaidPreview() end
    end
    if self.modeSwitcher then self.modeSwitcher:SetValue(mode, true) end
    if self.UpdateToolbarDock then self:UpdateToolbarDock() end
    self:RefreshMonitorModules()
    if mode ~= "cooldown" then
        self:HideMonitorPicker()
        self:HideGlowEditor()
        if self.panel then self.panel:Hide() end
    end
    if mode ~= "skyriding" then
        if self.skyridingSettingsPanel then self.skyridingSettingsPanel:Hide() end
        if skyriding and skyriding.SetDesignerPreview then skyriding:SetDesignerPreview(false) end
    end
    if mode == "battleground" then
        local ghost = YHUD:GetConsolePreference("showOtherMonitors") == true
        if View.SetDesignerClassLayer then View:SetDesignerClassLayer(false, ghost) end
        local button = self.otherMonitorsButton
        if button then
            if not button:IsShown() then button:Show() end
            if button.gui2Selected ~= ghost then button:SetSelected(ghost) end
        end
        self:RefreshBattlegroundPreview()
        return true
    end
    if mode == "raid" then return true end
    if View.SetDesignerClassLayer then View:SetDesignerClassLayer(mode == "cooldown", false) end
    if mode == "skyriding" then
        if self.HideSpecializationPicker then self:HideSpecializationPicker() end
        local settingsPanel = self:EnsureSkyridingSettingsPanel()
        self:RefreshSkyridingSettingsPanel()
        settingsPanel:Show()
        if self.PositionSkyridingSettingsPanel then
            self:PositionSkyridingSettingsPanel(false)
        end
        if skyriding and skyriding.SetDesignerPreview then
            skyriding:SetDesignerPreview(true)
        end
        if View.SetDesignSelection then
            View:SetDesignSelection(SKYRIDING_GROUP_ID, nil)
        end
    else
        local session = Designer:GetSession()
        if View.SetDesignSelection then
            View:SetDesignSelection(
                session and session.selectedGroupId or nil,
                session and session.selectedMonitorId or nil
            )
        end
        if self.panel and session and session.selectedGroupId then
            self.panel:Show()
        end
    end
    return true
end

function DesignerUI:SetDesignerMode(mode)
    local combat = YUI.API and YUI.API.Combat
    if self.busyKind or self.saving or self.designOperation
        or (mode == "battleground" and combat and combat.InCombatLockdown and combat.InCombatLockdown()) then
        if self.modeSwitcher then self.modeSwitcher:SetValue(self.designerMode or "cooldown", true) end
        return false
    end
    mode = ResolveMode(mode)
    local previous = self.designerMode
    if previous == mode then
        if self.modeSwitcher then self.modeSwitcher:SetValue(mode, true) end
        return true
    end
    local separate = mode == "raid" or previous == "raid"
        or mode == "battleground" or previous == "battleground"
    if separate and self.CloseRaidTransientUI then
        self:CloseRaidTransientUI()
    else
        if self.HideSpellAlertPreview then self:HideSpellAlertPreview() end
        if self.visibilityRuleEditor then self.visibilityRuleEditor:ClosePanel() end
    end
    local anchor = GUI2.DropdownFrame and GUI2.DropdownFrame.anchor
    while anchor do
        if anchor == self.panel or anchor == self.skyridingSettingsPanel then
            GUI2:CloseDropdown(false)
            break
        end
        anchor = anchor.GetParent and anchor:GetParent()
    end
    if self.HideToolbarPopups then self:HideToolbarPopups() end
    if self.HideReplicationDialog then self:HideReplicationDialog() end
    if self.HideNewGroupDialog then self:HideNewGroupDialog() end
    if self.CancelMonitorIdentityEdit then self:CancelMonitorIdentityEdit(true) end
    if self.HideMonitorDeleteConfirm then self:HideMonitorDeleteConfirm() end
    if self.StopResourceValuePreview then self:StopResourceValuePreview(true, false) end
    self.designerMode = mode
    if previous == "battleground" and self.CloseBattlegroundPreview then self:CloseBattlegroundPreview() end
    -- 副本和战场各自管理侧栏，保留职业检查器的手动停靠位置。
    if not separate then self.manualPanel = false end
    self:SyncDesignerModePresentation()
    if self.active then
        if not separate then self:ApplyPreview() end
        if self.designerMode == "cooldown" then self:Refresh(false, false) end
    end
    return true
end

function DesignerUI:SelectRuntimeGroup(groupId)
    if not SUPPORTS_SKYRIDING then return false end
    if groupId ~= SKYRIDING_GROUP_ID then return false end
    if self.designerMode ~= "skyriding" then
        self:SetDesignerMode("skyriding")
    end
    self:HideMonitorPicker()
    self:HideGlowEditor()
    if self.panel then self.panel:Hide() end
    local settingsPanel = self:EnsureSkyridingSettingsPanel()
    self:RefreshSkyridingSettingsPanel()
    settingsPanel:Show()
    if self.PositionSkyridingSettingsPanel then
        self:PositionSkyridingSettingsPanel(false)
    end
    if View.SetDesignSelection then
        View:SetDesignSelection(SKYRIDING_GROUP_ID, nil)
    end
    return true
end
