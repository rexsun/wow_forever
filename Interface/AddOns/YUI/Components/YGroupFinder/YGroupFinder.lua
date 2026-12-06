local ADDON_NAME, YUI = ...
YUI = _G.YUI or YUI
local Finder = YUI.GroupFinder
local API = YUI.API.GroupFinder
local FEATURE_KEY = "YGroupFinder"
local PRODUCT_ID = YUI:GetAddonProductId(ADDON_NAME, "suite")
local hasQueueViewRoute
Finder.L = YUI.Locale:Get("GroupFinder")

local function OpenAndSearch()
    if not Finder:Open() then return false end
    Finder:Search()
    return true
end

function Finder:ToggleFromClick()
    if not self.enabled then return false end
    if self.open then
        self:Close()
        return true
    end
    return OpenAndSearch()
end

function Finder:OpenSettings()
    if YUI.Components.OpenFeatureSettings then YUI.Components:OpenFeatureSettings(FEATURE_KEY) end
end

local function ApplyFeatureEnabled(enabled)
    Finder.enabled = enabled
    if enabled then
        Finder:ObserveNativeSearch()
        API.SetQueueToggleRoute(function()
            return API.CanBrowse() and Finder:ToggleFromClick()
        end)
        if not hasQueueViewRoute then
            hasQueueViewRoute = API.RouteQueueView(function() return Finder.enabled and API.CanBrowse() end,
                function() return Finder.open == true or OpenAndSearch() end)
        end
    else
        API.SetQueueToggleRoute()
        Finder:Close(true)
    end
end

local minimap = YUI.IsForever and YUI.MinimapIcon
local hasMinimapLauncher = minimap and minimap.RegisterLauncher and minimap:RegisterLauncher({
    id = FEATURE_KEY,
    productId = PRODUCT_ID,
    title = Finder.L.title,
    logo = "Interface\\Icons\\Achievement_GuildPerk_EverybodysFriend",
    clickHint = Finder.L["minimap.toggle"],
    isEnabled = function() return Finder.enabled == true end,
    onClick = function() Finder:ToggleFromClick() end,
    onProfileChanged = function()
        local configured = YUI.Components:GetConfiguredEnableState(FEATURE_KEY)
        if configured == "enabled" and not Finder.enabled then
            ApplyFeatureEnabled(true)
        elseif configured == "disabled" and Finder.enabled then
            ApplyFeatureEnabled(false)
        end
    end,
})

local function RenderWhisperTemplate(parent, x, y, width)
    local field = {
        type = "editbox", label = Finder.L["settings.whisper_template"],
        get = function() return Finder:GetWhisperTemplate() end,
        set = function(value) Finder:SetWhisperTemplate(value) end,
    }
    local resetWidth, gap = 136, 10
    local row, formWidth, height = YUI.Settings:RenderAlignedFields(parent, {
        fields = { field }, columns = 1, x = x, y = y, width = width - resetWidth - gap, bodyWidth = 280,
    })
    local reset = YUI.GUI2.Form:CreateButton(row, {
        text = Finder.L["settings.whisper_reset"], width = resetWidth, height = field.widget:GetHeight(),
        onClick = function()
            Finder:SetWhisperTemplate(nil)
            field.widget:SetValue(Finder:GetWhisperTemplate(), true)
        end,
    })
    reset:SetPoint("LEFT", field.widget, "RIGHT", gap, 0)
    formWidth = formWidth + resetWidth + gap
    row:SetWidth(formWidth)
    return formWidth, height, row
end

YUI.Components:RegisterFeature(FEATURE_KEY, {
    name = Finder.L.title,
    description = Finder.L.description,
    product = PRODUCT_ID,
    default = true,
    settingsMode = "inline",
    order = 401,
    sourceRoot = "Components\\YGroupFinder",
    assetFolders = { "Components\\YGroupFinder\\Media" },
    modSwitchImage = "modswitch\\ygroupfinder-bg.png",
    modSwitchImageCrop = false,
    versions = { forever = true },
    GetOptions = function()
        local options = {
            {
                type = "dropdown", label = Finder.L["settings.skin"], layoutPreset = "inlineSelector",
                options = {
                    { value = "native", text = Finder.L["view.skin.native"] },
                    { value = "dark", text = Finder.L["view.skin.dark"] },
                },
                get = function() return Finder:GetSkin() end,
                set = function(value) Finder:SetSkin(value) end,
            }, {
                type = "dropdown", label = Finder.L["settings.portrait"], layoutPreset = "inlineSelector",
                options = {
                    { value = "3d", text = Finder.L["settings.portrait_3d"] },
                    { value = "2d", text = Finder.L["settings.portrait_2d"] },
                    { value = "off", text = Finder.L["settings.portrait_off"] },
                },
                get = function() return Finder:GetDisplayOptions().portrait end,
                set = function(value) Finder:SetDisplayOption("portrait", value) end,
            }, {
                type = "slider", label = Finder.L["settings.portrait_size"], min = 80, max = 160, step = 1,
                get = function() return Finder:GetDisplayOptions().portraitSize end,
                set = function(value) Finder:SetDisplayOption("portraitSize", value) end,
            }, {
                type = "slider", label = Finder.L["settings.portrait_y"], min = -20, max = 20, step = 1,
                get = function() return Finder:GetDisplayOptions().portraitY end,
                set = function(value) Finder:SetDisplayOption("portraitY", value) end,
            }, {
                type = "checkbox", label = Finder.L["settings.smooth_scroll"],
                get = function() return Finder:GetDisplayOptions().smoothScroll end,
                set = function(value) Finder:SetDisplayOption("smoothScroll", value) end,
            }, {
                type = "slider", label = Finder.L["settings.scroll_step"], min = 20, max = 140, step = 1,
                get = function() return Finder:GetDisplayOptions().scrollStep end,
                set = function(value) Finder:SetDisplayOption("scrollStep", value) end,
            }, {
                type = "checkbox", label = Finder.L["settings.whisper_enabled"],
                get = function() return Finder:IsWhisperTemplateEnabled() end,
                set = function(value) Finder:SetWhisperTemplateEnabled(value) end,
            }, {
                type = "custom", label = Finder.L["settings.whisper_template"], render = RenderWhisperTemplate,
            }, {
                type = "text", label = Finder.L["settings.whisper_tags"], colorKey = "color.text.secondary",
            },
        }
        if hasMinimapLauncher then
            options[#options + 1] = {
                type = "checkbox", label = Finder.L["settings.minimap_button"],
                get = function() return minimap:IsShown(FEATURE_KEY) end,
                set = function(value) minimap:SetShown(FEATURE_KEY, value) end,
            }
        end
        return options
    end,
    callback = function(enabled)
        ApplyFeatureEnabled(enabled)
        if hasMinimapLauncher then minimap:Refresh(FEATURE_KEY) end
    end,
})

YUI.Commands:Register({
    id = "group_finder.open",
    productId = PRODUCT_ID,
    aliases = { "/ylfg", "/ygroupfinder" },
    handler = function()
        if not Finder.enabled then YUI.Components:SetFeatureEnabled(FEATURE_KEY, true) end
        OpenAndSearch()
    end,
})
