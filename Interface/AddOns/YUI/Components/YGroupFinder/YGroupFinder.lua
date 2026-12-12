local ADDON_NAME, YUI = ...
YUI = _G.YUI or YUI
local Finder = YUI.GroupFinder
local API = YUI.API.GroupFinder
local FEATURE_KEY = "YGroupFinder"
local PRODUCT_ID = YUI:GetAddonProductId(ADDON_NAME, "suite")
local TOOLBOX_MANAGED = PRODUCT_ID == "suite" or PRODUCT_ID == "toolbox"
local hasQueueViewRoute
Finder.L = YUI.Locale:Get("GroupFinder")
Finder.standalone = not TOOLBOX_MANAGED
Finder.title = Finder.L.title

local function OpenAndSearch()
    if not Finder:Open() then return false end
    Finder:SearchOnOpen()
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
    if TOOLBOX_MANAGED then
        if YUI.Components.OpenFeatureSettings then YUI.Components:OpenFeatureSettings(FEATURE_KEY) end
    elseif YUI.Settings and YUI.Settings.OpenProduct then
        YUI.Settings:OpenProduct(PRODUCT_ID)
    end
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
local launcherIcon = Finder.standalone and YUI.Assets
    and YUI.Assets:Component(FEATURE_KEY, "icons\\minimap.png")
local hasMinimapLauncher = minimap and minimap.RegisterLauncher and minimap:RegisterLauncher({
    id = FEATURE_KEY,
    productId = PRODUCT_ID,
    title = Finder.title,
    logo = launcherIcon or "Interface\\Icons\\Achievement_GuildPerk_EverybodysFriend",
    logoCrop = not launcherIcon,
    clickHint = Finder.L["minimap.toggle"]:format(Finder.title),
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

local function RenderWhisperTemplate(parent, x, y, width, label, atMaxLevel)
    local field = {
        type = "editbox", label = label,
        get = function() return Finder:GetWhisperTemplate(atMaxLevel) end,
        set = function(value) Finder:SetWhisperTemplate(value, atMaxLevel) end,
    }
    local resetWidth, gap = 136, 10
    local row, formWidth, height = YUI.Settings:RenderAlignedFields(parent, {
        fields = { field }, columns = 1, x = x, y = y, width = width - resetWidth - gap, bodyWidth = 280,
    })
    local reset = YUI.GUI2.Form:CreateButton(row, {
        text = Finder.L["settings.whisper_reset"], width = resetWidth, height = field.widget:GetHeight(),
        onClick = function()
            field.set(nil)
            field.widget:SetValue(field.get(), true)
        end,
    })
    reset:SetPoint("LEFT", field.widget, "RIGHT", gap, 0)
    formWidth = formWidth + resetWidth + gap
    row:SetWidth(formWidth)
    return formWidth, height, row
end

local function WhisperTemplateOption(label, atMaxLevel)
    return {
        type = "custom", label = label,
        render = function(parent, x, y, width)
            return RenderWhisperTemplate(parent, x, y, width, label, atMaxLevel)
        end,
    }
end

local transferFields = {
    groupFinderSkin = "string",
    groupFinderWhisperEnabled = "boolean",
    groupFinderWhisperTemplate = "string",
    groupFinderWhisperMaxLevelTemplate = "string",
    ["groupFinderDisplay.portrait"] = "string",
    ["groupFinderDisplay.portraitSize"] = "number",
    ["groupFinderDisplay.portraitY"] = "number",
    ["groupFinderDisplay.smoothScroll"] = "boolean",
    ["groupFinderDisplay.scrollStep"] = "number",
    ["YUI_MinimapIcon.launchers.YGroupFinder.hidden"] = "boolean",
    ["YUI_MinimapIcon.launchers.YGroupFinder.angle"] = "number",
}
local transferPaths = {}
for path in pairs(transferFields) do transferPaths[#transferPaths + 1] = path end
table.sort(transferPaths)

local function MigrateTransfer(payload)
    -- Version 1 shipped only the switch and an unused component config path.
    if type(payload) ~= "table" or type(payload.present) ~= "table" or type(payload.data) ~= "table"
        or type(payload.present.YGroupFinder_Config) ~= "boolean" or payload.personalData ~= nil then
        return nil, "invalid_module_payload"
    end
    for path in pairs(payload.present) do
        if path ~= "YGroupFinder_Config" then return nil, "unexpected_data_path" end
    end
    for path in pairs(payload.data) do
        if path ~= "YGroupFinder_Config" or not payload.present[path] then return nil, "unexpected_data_path" end
    end
    local profile = YUI.DB:GetProfile(PRODUCT_ID)
    if not profile then return nil, "profile_unavailable" end
    payload.present, payload.data = {}, {}
    for _, path in ipairs(transferPaths) do
        local value = profile
        for key in path:gmatch("[^%.]+") do
            if type(value) ~= "table" then value = nil; break end
            value = value[key]
        end
        payload.present[path] = value ~= nil
        payload.data[path] = value
    end
    return payload
end

local function NormalizeHiddenLeaders(data)
    if type(data) ~= "table" then return nil, "invalid_personal_data" end
    local leaders = {}
    for name, class in pairs(data) do
        if type(name) ~= "string" or #name > 256 or not name:find("%S") or name:find("[%c|]")
            or (class ~= true and (type(class) ~= "string" or #class > 24 or not class:match("^[A-Z]+$"))) then
            return nil, "invalid_personal_data"
        end
        leaders[name] = class
    end
    return leaders
end

YUI.Components:RegisterFeature(FEATURE_KEY, {
    name = Finder.title,
    description = TOOLBOX_MANAGED and Finder.L.description or Finder.L["standalone.description"],
    product = PRODUCT_ID,
    standalone = true,
    toolboxManaged = TOOLBOX_MANAGED,
    storageKey = FEATURE_KEY,
    default = true,
    settingsMode = "inline",
    order = 401,
    sourceRoot = "Components\\YGroupFinder",
    assetFolders = { "Components\\YGroupFinder\\Media" },
    modSwitchImage = "modswitch\\ygroupfinder-bg.png",
    modSwitchImageCrop = false,
    versions = { forever = true },
    transfer = {
        schemaVersion = 2,
        clients = { forever = true },
        dataRoot = "profile",
        dataPaths = transferPaths,
        migrate = MigrateTransfer,
        prepareStoredValue = function(path, value, context)
            if context.action ~= "snapshot" and type(value) ~= transferFields[path] then
                return nil, "invalid_module_payload"
            end
            return value
        end,
        refresh = function() Finder:RefreshTransferredSettings() end,
        personalData = {
            schemaVersion = 1,
            capture = function() return NormalizeHiddenLeaders(Finder:SnapshotHiddenLeaders().leaders or {}) end,
            normalize = NormalizeHiddenLeaders,
            snapshot = function() return Finder:SnapshotHiddenLeaders() end,
            apply = function(leaders) return Finder:ReplaceHiddenLeaders(leaders) end,
            restore = function(snapshot) return Finder:ReplaceHiddenLeaders(snapshot.leaders) end,
        },
    },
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
            },
            WhisperTemplateOption(Finder.L["settings.whisper_template_leveling"], false),
            WhisperTemplateOption(Finder.L["settings.whisper_template_max_level"], true),
            {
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
