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

function Finder:GetOpenBlockReason()
    if not YUI.IsForever or not API.GetPremadeGroupAccess then return end
    local allowed, reason = API.GetPremadeGroupAccess()
    if allowed == false then
        return reason and reason:find("%S") and reason or self.L.premadeUnavailable
    end
end

local function OpenAndSearch()
    local opened, reason = Finder:Open()
    if reason then
        YUI:Print(Finder.title, reason)
        -- 入口已处理，避免信息条和队列按钮继续尝试其他组队界面。
        return true
    end
    if not opened then return false end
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
        if not Finder.bindingCommand then
            Finder.bindingCommand = YUI.GUI2:RegisterBindingClick("YUIGroupFinderToggle", Finder.L["view.action.toggle"], function()
                Finder:ToggleFromClick()
            end)
        end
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
    Finder:SyncFloating()
end

local minimap = YUI.IsForever and YUI.MinimapIcon
local launcherIcon = Finder.standalone and YUI.Assets
    and YUI.Assets:Component(FEATURE_KEY, "icons\\minimap-round.png")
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
        else
            Finder:SyncFloating()
        end
    end,
})

local SELECTOR_WIDTH, NUMBER_WIDTH = 156, 96

local function DisplayGrid(fields)
    return {
        type = "custom", retainedFields = fields,
        render = function(parent, x, y, width)
            local grid, gridWidth, height = YUI.Settings:RenderAlignedFields(parent, {
                fields = fields, x = x, y = y, width = width, columns = 2,
                labelPosition = "top", minColumnWidth = 280, columnGap = 32,
                rowHeight = 32, rowGap = 10, valueGap = 8,
            })
            for _, field in ipairs(fields) do
                local widget = field.widget
                if field.type == "slider" and widget and widget.SetCompactMode then
                    widget:SetCompactMode(true, widget:GetWidth())
                end
            end
            if grid and grid.Relayout then height = grid:Relayout() end
            return gridWidth, height, grid
        end,
    }
end

local function NumberField(label, key, minimum, maximum)
    return {
        type = "slider", label = Finder.L[label], min = minimum, max = maximum, step = 1,
        layoutPreset = "inlineSelector", controlWidth = NUMBER_WIDTH, minControlWidth = NUMBER_WIDTH,
        get = function() return Finder:GetDisplayOptions()[key] end,
        set = function(value) Finder:SetDisplayOption(key, value) end,
    }
end

local function WhisperColorCode()
    local color = API.GetWhisperColor and API.GetWhisperColor()
    if not color then return "|cffff80ff" end
    return ("|cff%02x%02x%02x"):format(math.floor(color[1] * 255 + .5),
        math.floor(color[2] * 255 + .5), math.floor(color[3] * 255 + .5))
end

local function RenderWhisperTags(parent, x, y, width, editor)
    local gui = YUI.GUI2
    local row = gui:CreateFrame(parent, { width = width })
    row:SetPoint("TOPLEFT", x, y)
    local hovered
    local function Enter(button)
        hovered = button
        gui:SetTextColorKey(button.caption, "color.text.accent")
        if gui.Tooltip then
            local key = editor.active and "settings.whisper_insert" or "settings.whisper_select"
            gui.Tooltip:Show(button, { title = Finder.L[key], singleLine = true })
        end
    end
    local function Leave(button)
        if hovered ~= button then return end
        hovered = nil
        gui:SetTextColorKey(button.caption, "color.text.secondary")
        if gui.Tooltip then gui.Tooltip:Hide(button) end
    end
    local function Insert(button)
        -- 点击变量可能先让编辑框失焦。原生 Insert 处理选区、中文和连续插入。
        local edit, cursor = editor.active, editor.cursor
        if not edit or not edit:IsVisible() then return end
        if not edit:HasFocus() then
            edit:SetFocus()
            if cursor then edit:SetCursorPosition(cursor) end
        end
        edit:Insert(button.token)
    end
    local height, lineHeight = 0, 21
    for line in Finder.L["settings.whisper_tags"]:gmatch("[^\n]+") do
        local left = 0
        for token, description in line:gmatch("({%a+})([^{]*)") do
            local button = gui:CreateButtonFrame(row, { clicks = "LeftButtonUp", onClick = Insert })
            local text = editor.color .. token .. "|r" .. description:gsub("%s+$", "")
            local caption = gui:CreateText(button, text, "font.size.md", "color.text.secondary", "LEFT")
            caption:SetPoint("LEFT")
            caption:SetWordWrap(false)
            local size = math.ceil(caption:GetStringWidth())
            if left > 0 and left + size > width then
                left, height = 0, height + lineHeight
            end
            button.token, button.caption = token, caption
            button:SetSize(size, lineHeight)
            button:SetPoint("TOPLEFT", left, -height)
            button:SetScript("OnEnter", Enter)
            button:SetScript("OnLeave", Leave)
            button:HookScript("OnHide", Leave)
            left = left + size + 18
        end
        height = height + lineHeight
    end
    row:SetHeight(height)
    return width, height, row
end

local function RenderWhisperTemplate(parent, x, y, width, label, atMaxLevel, editor)
    local field = {
        type = "editbox", label = label,
        get = function() return Finder:GetWhisperTemplate(atMaxLevel) end,
        set = function(value) Finder:SetWhisperTemplate(value, atMaxLevel) end,
    }
    local resetWidth, gap, labelWidth = SELECTOR_WIDTH, 10, 148
    local formSpace = width - resetWidth - gap
    local row, formWidth, height = YUI.Settings:RenderAlignedFields(parent, {
        fields = { field }, columns = 1, x = x, y = y, width = formSpace,
        labelWidth = labelWidth, labelGap = gap, bodyWidth = math.max(1, formSpace - labelWidth - gap),
    })
    local reset = YUI.GUI2.Form:CreateButton(row, {
        text = Finder.L["settings.whisper_reset"], width = resetWidth, height = field.widget:GetHeight(),
        onClick = function()
            field.set(nil)
            field.widget:SetValue(field.get(), true)
            if editor.active == field.widget then editor.cursor = nil end
        end,
    })
    reset:SetPoint("LEFT", field.widget, "RIGHT", gap, 0)
    formWidth = formWidth + resetWidth + gap
    row:SetWidth(formWidth)
    local preview = YUI.GUI2:CreateText(row, "", "font.size.md", "color.text.secondary", "LEFT")
    preview:SetPoint("TOPLEFT", field.widget, "BOTTOMLEFT", 8, -7)
    preview:SetWidth(formWidth - labelWidth - gap - 8)
    preview:SetWordWrap(false)
    local player
    local function UpdatePreview(edit)
        if not edit:IsVisible() then return end
        player = player or API.GetPlayer()
        local draft = Finder:FormatWhisperTemplate(edit:GetText(), player)
        if not draft then
            draft = Finder.L["settings.whisper_unavailable"]
        elseif not draft:find("%S") then
            draft = "—"
        else
            draft = editor.color .. draft:gsub("|", "||") .. "|r"
        end
        preview:SetText(Finder.L["settings.whisper_preview"]:format(draft))
    end
    local function RefreshPreview(edit)
        player = nil
        UpdatePreview(edit)
    end
    field.widget:HookScript("OnShow", RefreshPreview)
    field.widget:HookScript("OnEditFocusGained", function(edit)
        editor.active, editor.cursor = edit, nil
        RefreshPreview(edit)
    end)
    field.widget:HookScript("OnEditFocusLost", function(edit)
        if editor.active ~= edit then return end
        local cursor = edit:GetCursorPosition()
        if not YUI.API.Security.IsSecretValue(cursor) then editor.cursor = cursor end
    end)
    field.widget:HookScript("OnHide", function(edit)
        if editor.active == edit then editor.active, editor.cursor = nil, nil end
    end)
    field.widget:HookScript("OnTextChanged", UpdatePreview)
    UpdatePreview(field.widget)
    height = height + 24
    row:SetHeight(height)
    return formWidth, height, row
end

local function WhisperTemplateOption(label, atMaxLevel, editor)
    return {
        type = "custom", label = label,
        render = function(parent, x, y, width)
            return RenderWhisperTemplate(parent, x, y, width, label, atMaxLevel, editor)
        end,
    }
end

local transferFields = {
    groupFinderSkin = "string",
    groupFinderFloating = "boolean",
    groupFinderSearchOnOpen = "boolean",
    groupFinderFavoriteFirst = "boolean",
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

local addedPreferences = {
    [3] = "groupFinderFloating",
    [4] = "groupFinderSearchOnOpen",
    [5] = "groupFinderFavoriteFirst",
}

local function MigrateTransfer(payload, version)
    if version >= 2 then
        if type(payload) ~= "table" or type(payload.present) ~= "table" or type(payload.data) ~= "table" then
            return nil, "invalid_module_payload"
        end
        -- Preserve local preferences that older exports could not include.
        local profile = YUI.DB:GetProfile(PRODUCT_ID)
        if not profile then return nil, "profile_unavailable" end
        for added, path in pairs(addedPreferences) do
            if version < added then
                if payload.present[path] ~= nil or payload.data[path] ~= nil then return nil, "invalid_module_payload" end
                payload.present[path] = profile[path] ~= nil
                payload.data[path] = profile[path]
            end
        end
        -- 旧个人数据只有隐藏名单。缺少收藏与主动备份空收藏含义不同。
        local personal = payload.personalData
        if personal ~= nil then
            if type(personal) ~= "table" or personal.schemaVersion ~= 1 or type(personal.data) ~= "table" then
                return nil, "invalid_personal_data"
            end
            personal.schemaVersion, personal.data = 2, { leaders = personal.data }
        end
        return payload
    end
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

local function ValidClass(class)
    return type(class) == "string" and #class <= 24 and class:match("^[A-Z]+$")
end

local function ValidText(text, maxChars)
    if type(text) ~= "string" or #text > 256 or text:find("[%c|]") then return false end
    -- UTF-8 按字符计数，拒绝孤立续字节、过长编码和无效码点。
    local count, index = 0, 1
    while index <= #text do
        count = count + 1
        if maxChars and count > maxChars then return false end
        local first, second = text:byte(index, index + 1)
        local size
        if first < 128 then size = 1
        elseif first < 194 or first > 244 then return false
        elseif first < 224 then size = 2
        elseif first < 240 then size = 3
        else size = 4 end
        for offset = 1, size - 1 do
            local byte = text:byte(index + offset)
            if not byte or byte < 128 or byte > 191 then return false end
        end
        if first == 224 and second < 160 or first == 237 and second >= 160
            or first == 240 and second < 144 or first == 244 and second >= 144 then return false end
        index = index + size
    end
    return true
end

local function ValidName(name)
    return ValidText(name) and name:find("%S")
end

local monthDays = { 31, 28, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31 }
local function ValidDate(value)
    if type(value) ~= "string" then return false end
    local year, month, day = value:match("^(%d%d%d%d)%-(%d%d)%-(%d%d)$")
    if not year then return false end
    year, month, day = tonumber(year), tonumber(month), tonumber(day)
    local days = monthDays[month]
    if month == 2 and year % 4 == 0 and (year % 100 ~= 0 or year % 400 == 0) then days = 29 end
    return year > 0 and days and day >= 1 and day <= days
end

local favoriteFields = { class = true, level = true, source = true, date = true, tags = true, note = true }
function Finder.IsValidFavorite(name, record)
    if not ValidName(name) or type(record) ~= "table" or type(record.tags) ~= "table" then return false end
    for key in pairs(record) do
        if not favoriteFields[key] then return false end
    end
    if record.class ~= nil and not ValidClass(record.class) then return false end
    local level = record.level
    if level ~= nil and (type(level) ~= "number" or level < 1 or level % 1 ~= 0) then return false end
    if record.source ~= nil and not ValidName(record.source) then return false end
    if record.date ~= nil and not ValidDate(record.date) then return false end
    if record.note ~= nil and not ValidText(record.note, 50) then return false end
    for tag, selected in pairs(record.tags) do
        if type(tag) ~= "number" or tag % 1 ~= 0 or tag < 1 or tag > 18 or selected ~= true then return false end
    end
    return true
end

local function NormalizePersonalData(data)
    if type(data) ~= "table" or type(data.leaders) ~= "table"
        or data.favorites ~= nil and type(data.favorites) ~= "table" then return nil, "invalid_personal_data" end
    for key in pairs(data) do
        if key ~= "leaders" and key ~= "favorites" then return nil, "invalid_personal_data" end
    end
    for name, class in pairs(data.leaders) do
        if not ValidName(name) or class ~= true and not ValidClass(class) then return nil, "invalid_personal_data" end
    end
    if data.favorites then
        for name, record in pairs(data.favorites) do
            if not Finder.IsValidFavorite(name, record) then return nil, "invalid_personal_data" end
        end
    end
    return data
end

local function SnapshotPersonalData()
    local favorites, code = Finder:SnapshotFavorites()
    if not favorites then return nil, code end
    return { leaders = Finder:SnapshotHiddenLeaders().leaders, favorites = favorites }
end

local function ReplacePersonalData(data)
    local ok, code = Finder:ReplaceHiddenLeaders(data.leaders)
    if not ok or data.favorites == nil then return ok, code end
    return Finder:ReplaceFavorites(data.favorites)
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
        schemaVersion = 5,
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
            schemaVersion = 2,
            capture = function()
                local data, code = SnapshotPersonalData()
                if not data then return nil, code end
                data.leaders = data.leaders or {}
                return NormalizePersonalData(data)
            end,
            normalize = NormalizePersonalData,
            snapshot = SnapshotPersonalData,
            apply = ReplacePersonalData,
            restore = ReplacePersonalData,
        },
    },
    GetOptions = function()
        local editor = { color = WhisperColorCode() }
        local fields = {
            {
                type = "dropdown", label = Finder.L["settings.skin"], layoutPreset = "inlineSelector",
                controlWidth = SELECTOR_WIDTH,
                options = {
                    { value = "native", text = Finder.L["view.skin.native"] },
                    { value = "dark", text = Finder.L["view.skin.dark"] },
                },
                get = function() return Finder:GetSkin() end,
                set = function(value) Finder:SetSkin(value) end,
            }, {
                type = "dropdown", label = Finder.L["settings.portrait"], layoutPreset = "inlineSelector",
                controlWidth = SELECTOR_WIDTH,
                options = {
                    { value = "3d", text = Finder.L["settings.portrait_3d"] },
                    { value = "2d", text = Finder.L["settings.portrait_2d"] },
                    { value = "off", text = Finder.L["settings.portrait_off"] },
                },
                get = function() return Finder:GetDisplayOptions().portrait end,
                set = function(value) Finder:SetDisplayOption("portrait", value) end,
            },
            NumberField("settings.portrait_size", "portraitSize", 80, 160),
            NumberField("settings.portrait_y", "portraitY", -20, 20),
            {
                type = "checkbox", label = Finder.L["settings.smooth_scroll"],
                get = function() return Finder:GetDisplayOptions().smoothScroll end,
                set = function(value) Finder:SetDisplayOption("smoothScroll", value) end,
            },
            NumberField("settings.scroll_step", "scrollStep", 20, 140),
        }
        if hasMinimapLauncher then
            fields[#fields + 1] = {
                type = "checkbox", label = Finder.L["settings.minimap_button"],
                get = function() return minimap:IsShown(FEATURE_KEY) end,
                set = function(value) minimap:SetShown(FEATURE_KEY, value) end,
            }
        end
        fields[#fields + 1] = {
            type = "checkbox", label = Finder.L["settings.floating"],
            get = function() return Finder:IsFloatingEnabled() end,
            set = function(value) Finder:SetFloatingEnabled(value) end,
        }
        fields[#fields + 1] = {
            type = "checkbox", label = Finder.L["settings.search_on_open"],
            get = function() return Finder:IsSearchOnOpenEnabled() end,
            set = function(value)
                local profile = YUI.DB:GetProfile(PRODUCT_ID)
                if profile then profile.groupFinderSearchOnOpen = value == true end
            end,
        }
        fields[#fields + 1] = {
            type = "checkbox", label = Finder.L["settings.favorite_first"],
            get = function() return Finder:IsFavoriteFirstEnabled() end,
            set = function(value) Finder:SetFavoriteFirstEnabled(value) end,
        }
        return {
            DisplayGrid(fields),
            {
                type = "row", gap = 12, rowGap = 8, children = {
                    {
                        type = "checkbox", label = Finder.L["settings.whisper_enabled"], width = 154,
                        get = function() return Finder:IsWhisperTemplateEnabled() end,
                        set = function(value) Finder:SetWhisperTemplateEnabled(value) end,
                    },
                    {
                        type = "custom", width = 490, label = Finder.L["settings.whisper_tags"],
                        render = function(parent, x, y, width)
                            return RenderWhisperTags(parent, x, y, width, editor)
                        end,
                    },
                },
            },
            WhisperTemplateOption(Finder.L["settings.whisper_template_leveling"], false, editor),
            WhisperTemplateOption(Finder.L["settings.whisper_template_max_level"], true, editor),
        }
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
