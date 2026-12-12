local ADDON_NAME, addon = ...
local YUI = _G.YUI or addon
local bootstrap = _G.YUI_CORE_EMBED_STATE and _G.YUI_CORE_EMBED_STATE[ADDON_NAME]
if not (YUI and YUI.IsForever and YUI.Components) or (bootstrap and bootstrap.productEnabled == false) then return end

local Glow = {}
YUI.InteractionGlow = Glow

local Components = YUI.Components
local KEY, CONFIG = "InteractionGlow", "InteractionGlow_Config"
Glow.product = YUI:GetAddonProductId(ADDON_NAME, "suite") or "suite"
Glow.CATEGORIES = { "ore", "herb", "quest", "chest", "bobber", "book" }
Glow.STYLE_ORDER = { "reticle", "clear", "pillar", "starlight", "pin", "echo", "jade", "cloud", "twin-arcs", "scope", "random" }

local categoryDefaults = {
    ore = { style = "jade", rgb = { 255, 209, 137 } },
    herb = { style = "cloud", rgb = { 165, 243, 205 } },
    quest = { style = "pillar", rgb = { 235, 183, 27 } },
    chest = { style = "pillar", rgb = { 149, 53, 215 } },
    bobber = { style = "echo", rgb = { 44, 138, 196 } },
    book = { style = "random", rgb = { 158, 168, 255 } },
}
local defaultStyle = Glow.STYLE_ORDER[1]
local defaults = { categories = {}, protectCharacter = true }
for _, kind in ipairs(Glow.CATEGORIES) do
    local category = categoryDefaults[kind]
    local rgb = category.rgb
    defaults.categories[kind] = {
        enabled = true, style = category.style,
        color = { r = rgb[1] / 255, g = rgb[2] / 255, b = rgb[3] / 255 },
    }
end
local styles = {}
for _, style in ipairs(Glow.STYLE_ORDER) do styles[style] = true end
local sessionSeed

local function ValidColor(value)
    return type(value) == "number" and value >= 0 and value <= 1
end

local function ReadConfig()
    local config = Components:EnsureConfig(CONFIG, defaults, Glow.product)
    if not config then return end
    if type(config.categories) ~= "table" then config.categories = {} end
    for _, kind in ipairs(Glow.CATEGORIES) do
        local category = config.categories[kind]
        local original = defaults.categories[kind]
        if type(category) ~= "table" then
            category = {}
            config.categories[kind] = category
        end
        if type(category.enabled) ~= "boolean" then category.enabled = original.enabled end
        if not styles[category.style] then category.style = original.style end
        if type(category.color) ~= "table" then category.color = {} end
        local color = category.color
        if not ValidColor(color.r) then color.r = original.color.r end
        if not ValidColor(color.g) then color.g = original.color.g end
        if not ValidColor(color.b) then color.b = original.color.b end
    end
    return config
end

function Glow:GetSettings()
    local config = ReadConfig()
    if not config then return { enabled = false, categories = defaults.categories, protectCharacter = defaults.protectCharacter } end
    return {
        enabled = Components:IsEnabled(KEY) == true, categories = config.categories,
        protectCharacter = config.protectCharacter == true,
    }
end

function Glow:SetDisplayEnabled(value)
    return Components:SetFeatureEnabled(KEY, value == true)
end

function Glow:SetProtectCharacter(value)
    local config = ReadConfig()
    value = value == true
    if not config or config.protectCharacter == value then return end
    config.protectCharacter = value
    if self.RefreshCharacterMask then self:RefreshCharacterMask(value) end
end

local function Changed(kind)
    if Glow.RefreshDisplay then Glow:RefreshDisplay(kind) end
end

local function GetCategory(kind)
    if not defaults.categories[kind] then return end
    local config = ReadConfig()
    return config and config.categories[kind]
end

function Glow:SetCategoryEnabled(kind, value)
    local category = GetCategory(kind)
    value = value == true
    if not category or category.enabled == value then return end
    category.enabled = value
    Changed(kind)
end

function Glow:SetCategoryColor(kind, r, g, b)
    if not (ValidColor(r) and ValidColor(g) and ValidColor(b)) then return end
    local category = GetCategory(kind)
    if not category then return end
    local color = category.color
    if color.r == r and color.g == g and color.b == b then return end
    color.r, color.g, color.b = r, g, b
    Changed(kind)
end

function Glow:GetDefaultCategoryColor(kind)
    local category = defaults.categories[kind]
    if category then
        local color = category.color
        return { color.r, color.g, color.b, 1 }
    end
end

function Glow:SetCategoryStyle(kind, style)
    if not styles[style] then return end
    local category = GetCategory(kind)
    if not category or category.style == style then return end
    category.style = style
    Changed(kind)
end

function Glow:ApplyStyleToAll(style)
    if not styles[style] then return end
    local config = ReadConfig()
    if not config then return end
    local changed
    for _, kind in ipairs(self.CATEGORIES) do
        local category = config.categories[kind]
        if category.style ~= style then
            category.style = style
            changed = true
        end
    end
    if changed then Changed() end
end

function Glow:ResolveStyle(style, instanceKey)
    if style ~= "random" then return styles[style] and style or defaultStyle end
    if type(instanceKey) ~= "string" or instanceKey == "" then return defaultStyle end
    if not sessionSeed then sessionSeed = math.floor(math.random() * 2147483646) + 1 end
    local hash = sessionSeed
    for index = 1, #instanceKey do
        hash = (hash * 131 + string.byte(instanceKey, index)) % 2147483647
    end
    return self.STYLE_ORDER[1 + hash % (#self.STYLE_ORDER - 1)]
end
