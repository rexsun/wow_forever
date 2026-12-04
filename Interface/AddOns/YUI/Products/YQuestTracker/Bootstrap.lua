local addonName = ...
local YUI = _G.YUI
if not YUI or YUI.IsForever ~= true then return end
local host = YUI.GetAddonProductId and YUI:GetAddonProductId(addonName, "suite") or YUI.ProductId or "suite"
if host ~= "suite" then return end

local turnInColor = _G.GREEN_FONT_COLOR
local P = {
    PRODUCT_ID = "yquesttracker",
    HOST_ID = host,
    ADDON_NAME = addonName,
    STORAGE_KEY = "YQuestTracker",
    SETTINGS_ENTRY = "yquesttracker.settings",
    DefaultPlacement = {
        anchor = { point = "RIGHT", relative = "UIParent", relativePoint = "RIGHT" },
        offset = { x = 0, y = 290 },
    },
    TurnInTextColor = {
        turnInColor and turnInColor.r or 0.1,
        turnInColor and turnInColor.g or 1,
        turnInColor and turnInColor.b or 0.1,
        1,
    },
    Defaults = {
        enabled = false, width = 260, height = 375, scrollbarMode = "hover", smoothScroll = true,
        smoothScrollStep = 50, collapsedHeaderSide = "right",
        displayMode = "standard",
        itemLayout = "side", itemSide = "left", itemSize = 25,
        focusFirst = false, completionMark = false, linkNavigation = true, showQuestTooltipActions = true,
        showQuestTooltipID = true,
        showQuestTypeIcons = true, showQuestCompletionOutput = true,
        showProgressBar = true, progressBarEnabled = true, progressMode = "capacity", progressShowCompleted = true,
        progressBarHeight = 3, progressBarOffset = 2, progressBarTexture = "solid", progressBarShadow = true,
        questGap = 0, objectiveGap = 0, wrapTitles = true, wrapObjectives = true,
        fonts = {
            heading = { size = 14, color = { 1, 209/255, 0, 1 } },
            section = { size = 14 },
            title = { size = 14 },
            objective = { size = 14 },
        },
        sectionColors = {
            current = { 73/255, 183/255, 1, 1 },
            remote = { 146/255, 219/255, 1, 1 },
            dungeon = { 186/255, 148/255, 1, 1 },
            pinned = { 199/255, 212/255, 227/255, 1 },
        },
        progressColors = {
            line = { 141/255, 151/255, 147/255, 1 },
            track = { 91/255, 100/255, 97/255, 1 },
            fill = { 0.82251111622128, 0.64698912899288, 0.11119083464691, 1 },
            done = { 0.12469300842108, 0.63780677424242, 0.12469300842108, 1 },
        },
    },
}
YUI.YQuestTracker = P
P.ItemAppearance = { shape = "roundedSquare", border = "medium", zoom = 0.03, enabled = true }
P.QuestTypeAtlas = { elite = "nameplates-icon-elite-gold", dungeon = "questlog-questtypeicon-dungeon" }

function P:T(key, fallback)
    local locale = YUI.Locale and YUI.Locale:Get(self.STORAGE_KEY)
    local value = locale and locale[key]
    return value and value ~= key and value or fallback or key
end

local ranges = { width = {150, 600}, height = {100, 1200}, itemSize = {16, 40},
    smoothScrollStep = {20, 100},
    questGap = {0, 20}, objectiveGap = {0, 10}, progressBarHeight = {1, 12}, progressBarOffset = {0, 20} }
local choices = {
    itemLayout = { side = true, row = true, above = true, below = true },
    itemSide = { left = true, right = true },
    scrollbarMode = { hover = true, always = true, never = true },
    collapsedHeaderSide = { left = true, right = true },
    displayMode = { standard = true, minimal = true },
    progressMode = { capacity = true, area = true },
}
for _, style in pairs(P.Defaults.fonts) do
    style.outline, style.shadow, style.monochrome = "OUTLINE", true, false
end

local function Clamp(value, default, minValue, maxValue)
    if type(value) ~= "number" or value ~= value then return default end
    return math.max(minValue, math.min(maxValue, math.floor(value + 0.5)))
end

local outlines = { NONE = true, OUTLINE = true, THICKOUTLINE = true }
local legacySectionDefaults = {
    { 199/255, 212/255, 227/255, 1 },
    { 212/255, 221/255, 185/255, 1 },
}

local function ValidColor(color)
    if type(color) ~= "table" then return end
    for i = 1, 4 do
        local value = color[i]
        if type(value) ~= "number" or value ~= value or value < 0 or value > 1 then return end
    end
    return color
end

local function SameColor(a, b)
    return a and b and a[1] == b[1] and a[2] == b[2] and a[3] == b[3] and a[4] == b[4]
end

local function NormalizeFont(style, default)
    style.size = Clamp(style.size, nil, 8, 24)
    if type(style.font) ~= "string" or style.font == "" then style.font = nil end
    if not outlines[style.outline] then style.outline = nil end
    if type(style.shadow) ~= "boolean" then style.shadow = nil end
    if type(style.monochrome) ~= "boolean" then style.monochrome = nil end
    style.color = default.color and ValidColor(style.color)
end

local function NormalizeColors(config, defaults, field)
    if type(config[field]) ~= "table" then config[field] = {} end
    local colors = config[field]
    for key in pairs(defaults[field]) do colors[key] = ValidColor(colors[key]) end
    return colors
end

local function Normalize(config, defaults)
    for key, default in pairs(defaults) do
        if ranges[key] then
            config[key] = Clamp(config[key], default, ranges[key][1], ranges[key][2])
        elseif choices[key] then
            if not choices[key][config[key]] then config[key] = default end
        elseif type(default) == "boolean" and type(config[key]) ~= "boolean" then
            config[key] = default
        end
    end
    if type(config.progressBarTexture) ~= "string" or config.progressBarTexture == "" then
        config.progressBarTexture = defaults.progressBarTexture
    end
    if type(config.fonts) ~= "table" then config.fonts = {} end
    local colors = NormalizeColors(config, defaults, "sectionColors")
    NormalizeColors(config, defaults, "progressColors")
    local section = config.fonts.section
    local legacyColor = type(section) == "table" and ValidColor(section.color)
    if not colors.remote and legacyColor
        and not SameColor(legacyColor, legacySectionDefaults[1])
        and not SameColor(legacyColor, legacySectionDefaults[2]) then
        colors.remote = legacyColor
    end
    for key, default in pairs(defaults.fonts) do
        local style = config.fonts[key]
        if type(style) ~= "table" then style = {}; config.fonts[key] = style end
        NormalizeFont(style, default)
    end
    return config
end

function P:GetSectionColor(key, config)
    config = config or self:GetConfig()
    return config.sectionColors[key] or self.Defaults.sectionColors[key]
end

local function SetColorOverride(self, field, key, value)
    local config = self:GetConfig()
    local default = self.Defaults[field][key]
    value = ValidColor(value)
    if config == self.Defaults or not default or not value then return end
    local colors = config[field]
    if SameColor(default, value) then
        if not colors[key] then return end
        colors[key] = nil
    elseif not SameColor(colors[key], value) then
        colors[key] = { value[1], value[2], value[3], value[4] }
    else
        return
    end
    self:ConfigChanged()
end

function P:SetSectionColor(key, value)
    SetColorOverride(self, "sectionColors", key, value)
end

function P:GetProgressColor(key, config)
    config = config or self:GetConfig()
    return config.progressColors[key] or self.Defaults.progressColors[key]
end

function P:SetProgressColor(key, value)
    SetColorOverride(self, "progressColors", key, value)
end

function P:GetConfig()
    local profile = YUI.DB:GetProfile(self.HOST_ID)
    if type(profile) ~= "table" then return self.Defaults end
    if type(profile[self.STORAGE_KEY]) ~= "table" then profile[self.STORAGE_KEY] = {} end
    local config = profile[self.STORAGE_KEY]
    if config ~= self.config then self.config = Normalize(config, self.Defaults) end
    return self.config
end

function P:GetState()
    local db = YUI.DB:GetAceDB(self.HOST_ID)
    local char = db and db.char
    if not char then
        if not self.sessionState then self.sessionState = { closed = {}, pinned = {} } end
        return self.sessionState
    end
    if type(char[self.STORAGE_KEY]) ~= "table" then char[self.STORAGE_KEY] = {} end
    local state = char[self.STORAGE_KEY]
    if type(state.closed) ~= "table" then state.closed = {} end
    if type(state.pinned) ~= "table" then state.pinned = {} end
    if state ~= self.characterState then
        for _, key in ipairs({"closed", "pinned"}) do
            for entry, value in pairs(state[key]) do
                if value ~= true then state[key][entry] = nil end
            end
        end
        state.watchedOnly = state.watchedOnly == true or nil
        state.localOnly = state.localOnly == true or nil
        state.collapsed = state.collapsed == true or nil
        self.characterState = state
    end
    return state
end

function P:Notify(message)
    if YUI.Print then YUI:Print(self:T(message, message)) end
end

function P:IsEnabled()
    return self:GetConfig().enabled == true
end

function P:SetEnabled(enabled, lifecycle)
    if not lifecycle then return YUI.Module:SetEnabled(self.PRODUCT_ID, enabled == true) end
    local config = self:GetConfig()
    if config == self.Defaults then return false end
    config.enabled = enabled == true
    return true
end
