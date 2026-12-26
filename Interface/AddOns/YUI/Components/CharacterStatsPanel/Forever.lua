local addonName, addon = ...
local YUI = _G.YUI or addon
if not YUI or not YUI.IsForever then return end

local Data = YUI.CharacterStatsPanelForeverData
if not Data then return end
local Forever = {}
YUI.CharacterStatsPanelForever = Forever
local standalone = (YUI.GetAddonProductId and YUI:GetAddonProductId(addonName, "suite") or YUI.ProductId) == "toolbox"
local Talent = YUI.API.Talent
local PaperDoll = YUI.API.PaperDoll
local Security = YUI.API.Security
local Unit = YUI.API.Unit
local Frame = YUI.API.Frame
local LAYOUT_ID = "ybar.stats.panel"
local floor, format = math.floor, string.format
local unpack = unpack or table.unpack
local RESIDENT, DETAIL, HIDDEN = "RESIDENT", "DETAIL", "HIDDEN"
local OPTION_DEFAULTS = {
    sheetEnabled = true,
    enlargeCore = true, rowGap = 0, orientation = "VERTICAL",
    valueAlignment = "RIGHT", valueColumnGap = 12,
    showNames = true, showIcons = false, showMeters = false, iconSize = 22, meterYOffset = 0,
}
Forever.FONT_SIZE_MAX = 28
local MIN_PANEL_WIDTH = 80
local ICON_PRODUCT = "CharacterStatsPanel"
local DEFAULT_SKIN = { skinId = "minimal-rounded", skinOptions = {} }
local MAX_METER_TARGET = 1000000
local METER_HEIGHT, METER_GAP, ICON_GAP = 3, 3, 6
local HORIZONTAL_CELL_INSET = 2
local METER_Y_OFFSET_LIMIT = 8
local CACHE_BRIGHTNESS = .85
local BuildOverview, OpenOverview
local RESOURCE_KEYS = { hp = "healthDisplay", mana = "manaDisplay" }
local DEFAULT_RESOURCE_MODE = "CURRENT"
local RESOURCE_MODES = { DEFAULT_RESOURCE_MODE, "CURRENT_PERCENT", "PERCENT", "CURRENT_MAX", "MAX" }
local WHOLE_PERCENT_FORMAT, DECIMAL_PERCENT_FORMAT = "%.0f%%", "%.1f%%"
local RESOURCE_FORMATS = {
    CURRENT_PERCENT = "%d (%.0f%%)", PERCENT = WHOLE_PERCENT_FORMAT,
    CURRENT_MAX = "%d / %d", CURRENT = "%d", MAX = "%d",
}

function Forever.InitializeNewConfig(settings)
    settings.panelWidth = 115
    settings.columnSpacing = 15
    -- 保存新外观的取值，让旧版导入时仍能读到它们。旧配置的缺省值沿用原来行为。
    settings.forever = {
        version = 3,
        showIcons = true,
        iconSize = 18,
        iconSkin = {
            skinId = DEFAULT_SKIN.skinId,
            skinOptions = { [DEFAULT_SKIN.skinId] = { border = "shade" } },
        },
    }
end

local function T(key)
    local locale = YUI.Locale and YUI.Locale:Get("CharacterStatsPanel")
    if key:sub(1, 7) == "common." then locale = YUI.Locale and YUI.Locale:Get("Core") end
    return locale and locale[key] or key
end

local function IsPublic(value)
    local predicate = type(issecretvalue) == "function" and issecretvalue
        or (Security and Security.IsSecretValue)
    if type(predicate) == "function" then
        local ok, restricted = pcall(predicate, value)
        if not ok or restricted ~= false then return false end
    end
    return true
end

local function PublicNumber(value)
    if not IsPublic(value) then return nil end
    if type(value) == "number" and value == value and value ~= math.huge and value ~= -math.huge then
        return value
    end
end

-- Shift the decimal representation instead of rounding a binary product at a boundary.
function Forever.Format(value, percent)
    value = PublicNumber(value)
    if not value then return "—" end
    local decimal = format("%.15g", value)
    local mantissa, exponent = decimal:match("^(.-)[eE]([+-]?%d+)$")
    mantissa, exponent = mantissa or decimal, tonumber(exponent) or 0
    local negative = mantissa:sub(1, 1) == "-"
    if negative then mantissa = mantissa:sub(2) end
    local whole, fraction = mantissa:match("^(%d+)%.?(%d*)$")
    if not whole then return "—" end
    local digits = whole .. fraction
    local shift = #whole + exponent + 1
    local scaled, remainder
    if shift <= 0 then
        scaled, remainder = 0, digits:find("[1-9]") ~= nil
    elseif shift >= #digits then
        scaled, remainder = tonumber(digits) * 10 ^ (shift - #digits), false
    else
        scaled = tonumber(digits:sub(1, shift))
        remainder = digits:sub(shift + 1):find("[1-9]") ~= nil
    end
    if negative then scaled = -scaled - (remainder and 1 or 0) end
    local text = scaled % 10 == 0 and format("%.0f", scaled / 10) or format("%.1f", scaled / 10)
    return text .. (percent and "%" or "")
end

local function ResourceMode(config, id)
    local mode = config[RESOURCE_KEYS[id]]
    return RESOURCE_FORMATS[mode] and mode or DEFAULT_RESOURCE_MODE
end

local function ReadResource(module, id)
    local states = module.foreverResourceStates
    if not states then states = {}; module.foreverResourceStates = states end
    local state, changed
    if id == "hp" then
        state, changed = Unit.ReadHealthDisplay("player", states[id])
    else
        state, changed = Unit.ReadPowerDisplay("player", 0, states[id])
    end
    states[id] = state
    return state, changed
end

local function PaintResourceText(hooks, text, state, mode)
    if not text then return end
    if state.publicMaxValue == 0 then hooks.text(text, "—"); return end
    local current, maximum = state.valueRaw, state.maxValueRaw
    local percentage = state.percentRaw
    if (mode == "PERCENT" or mode == "CURRENT_PERCENT") and not state.secret
        and state.value and state.maxValue and state.maxValue > 0 then
        percentage = math.max(0, math.min(100, state.value / state.maxValue * 100))
    end
    local first, second, count = current, nil, 1
    if mode == "MAX" then
        first = IsPublic(maximum) and state.publicMaxValue or maximum
    elseif mode == "PERCENT" then
        first = percentage
    elseif mode == "CURRENT_MAX" then
        second, count = maximum, 2
    elseif mode == "CURRENT_PERCENT" then
        if not IsPublic(percentage) or PublicNumber(percentage) then
            second, count = percentage, 2
        else
            mode = "CURRENT"
        end
    end
    local firstPublic = IsPublic(first)
    local secondPublic = count == 1 or IsPublic(second)
    local pattern = RESOURCE_FORMATS[mode]
    if (firstPublic and not PublicNumber(first)) or (count == 2 and secondPublic and not PublicNumber(second)) then
        hooks.text(text, "—")
    elseif not firstPublic or not secondPublic then
        hooks.secretText(text, pattern, count, first, second)
    elseif count == 2 then
        hooks.text(text, format(pattern, first, second))
    else
        hooks.text(text, format(pattern, first))
    end
end

local function ResourceTextWidth(mode, size)
    local units = (mode == "CURRENT_PERCENT" or mode == "CURRENT_MAX") and 7 or (mode == "PERCENT" and 2.7 or 4)
    return math.ceil(size * units + 4)
end

local function ValueTextStyle(settings, hooks, labelFont)
    local defaults = hooks.valueTextDefaults
    local font = settings.valueFont or defaults.valueFont
    return font == settings.font and labelFont or hooks.fontPath(font),
        math.min(Forever.FONT_SIZE_MAX, math.max(8, PublicNumber(settings.valueFontSize) or defaults.valueFontSize)),
        settings.valueFontEffect or defaults.valueFontEffect, settings.valueTextMonochrome == true
end

local function ReadStat(id, unit, forDisplay)
    local value, mode = PaperDoll.ReadForeverStat(id, unit, forDisplay)
    if mode then return value, mode end
    return PublicNumber(value)
end

function Forever.Read(id, forDisplay)
    if not PaperDoll or not PaperDoll.ReadForeverStat then return nil end
    if id == "mp5" or id == "pet_hit" or id == "pet_crit" then return nil end
    if id:match("^pet_") then
        if not Unit.UnitExists then return nil end
        local ok, exists = pcall(Unit.UnitExists, "pet")
        if not ok or not IsPublic(exists) or exists ~= true then return nil end
        local petStat = id == "pet_hp" and "hp" or (id == "pet_armor" and "armor" or "ap")
        return ReadStat(petStat, "pet", forDisplay)
    end
    local weapon = id:match("^(.-)_skill$")
    if weapon then
        local rank, rankMode = ReadStat(weapon .. "_skill_rank", "player", forDisplay)
        local modifier, modifierMode = ReadStat(weapon .. "_skill_modifier", "player", forDisplay)
        if rankMode or modifierMode then return nil, "restricted" end
        if rank and modifier then return rank + modifier end
        return nil
    end
    if id == "sp_frostfire" then
        local fire, fireMode = ReadStat("sp_fire", "player", forDisplay)
        local frost, frostMode = ReadStat("sp_frost", "player", forDisplay)
        if fireMode or frostMode then return nil, "restricted" end
        if fire and frost then return math.min(fire, frost) end
        return nil
    end
    return ReadStat(id, "player", forDisplay)
end

local function NumberFormat(multiplier)
    -- Native truncation operates on the scaled significand. Allow for float error at exact tenths.
    return { breakpointData = { {
        breakpoint = 0, abbreviation = "", abbreviationIsGlobal = false,
        significandDivisor = 1 / (10 * multiplier * (1 + 1e-11)), fractionDivisor = 10,
    } } }
end

local SECRET_NUMBER = NumberFormat(1)
local SECRET_REGEN = NumberFormat(5)
-- 属性栏的移速只有整数百分比。常驻面板继续保留一位小数。
local SHEET_SPEED = { breakpointData = { {
    breakpoint = 0, abbreviation = "%", abbreviationIsGlobal = false,
    significandDivisor = 7 / 100 / (1 + 1e-11), fractionDivisor = 1,
} } }

local function StatPercentFormat(def, detailed)
    -- Camelot rounds the block row to a whole percent and shows tenths in its tooltip.
    return not detailed and (def.id == "block" or def.id == "movespeed") and WHOLE_PERCENT_FORMAT or DECIMAL_PERCENT_FORMAT
end

local function FormatStatValue(value, def, detailed)
    if not def.percent then return Forever.Format(value) end
    local pattern = StatPercentFormat(def, detailed)
    if pattern == WHOLE_PERCENT_FORMAT then value = floor(value + .5) end
    return format(pattern, value)
end

local function ReadStatDisplay(module, def, detailed, sheet)
    local id = def.id
    -- 角色栏已按双持状态排版。工具箱保留手动常驻的行位，自动关联的提示则省略空副手。
    if not sheet and (id == "off_damage" or id == "off_speed") and not PaperDoll.IsForeverDualWielding() then
        return "—", nil, "unequipped"
    end
    if id == "movespeed" and not sheet then
        local value, mode = module.foreverRenderHooks.readMovementSpeed()
        if mode then return "—", nil, mode, value end
        return value and FormatStatValue(value, def, detailed) or "—", value
    end
    if id:match("_damage$") then
        local low, lowMode = Forever.Read(id .. "_min", true)
        local high, highMode = Forever.Read(id .. "_max", true)
        if (lowMode == "secret" or low) and (highMode == "secret" or high) then
            if lowMode or highMode then return "—", nil, "range", low, high end
            return Forever.Format(low) .. "–" .. Forever.Format(high)
        end
        return "—"
    end
    local value, mode
    if not sheet and PaperDoll and PaperDoll.ReadForeverSheetHit and id:match("^hit_") then
        -- 复用角色栏的分项判定。仅当次确定为零的分项可省略，不借用其他命中类型的合计。
        value, mode = PaperDoll.ReadForeverSheetHit(id)
        if not mode then value = PublicNumber(value) end
    else
        value, mode = Forever.Read(id, true)
    end
    if mode == "secret" or mode == "per_second" or mode == "secret_speed" then return "—", nil, mode, value end
    local last = module.foreverLastPublicStats
    if value ~= nil then
        if not last then last = {}; module.foreverLastPublicStats = last end
        if not sheet or (id ~= "power" and not id:match("^pet_")) then last[id] = value end
        if sheet then return value, value end
        return FormatStatValue(value, def, detailed), value
    end
    if mode == "restricted" and sheet then return nil, nil, mode end
    if mode == "restricted" and last and last[id] ~= nil then
        return FormatStatValue(last[id], def, detailed), nil, "cached"
    end
    return "—"
end

local function PaintStatText(hooks, text, def, mode, first, second, detailed)
    if mode == "secret_speed" then
        if type(AbbreviateNumbers) ~= "function" then return false end
        local ok = pcall(hooks.secretSpeedText, text, first)
        return ok
    elseif mode == "range" then
        hooks.secretText(text, "%.1f–%.1f", 2, first, second)
    elseif mode == "secret" and def.percent then
        hooks.secretText(text, StatPercentFormat(def, detailed), 1, first)
    elseif mode == "secret" or mode == "per_second" then
        if type(AbbreviateNumbers) == "function" then
            local options = mode == "per_second" and SECRET_REGEN or SECRET_NUMBER
            local ok, formatted = pcall(AbbreviateNumbers, first, options)
            if ok then
                hooks.secretText(text, "%s", 1, formatted)
                return true
            end
        end
        if mode == "per_second" then return false end
        hooks.secretText(text, "%.1f", 1, first)
    else
        return false
    end
    return true
end

-- 角色栏分开读取和绘制，以便在使用缓存前优先显示原生已计算的同名合计。
function Forever.ReadCharacterSheetStat(state, def)
    -- 明细只经过当前这次读取和绘制，不写入常驻面板或最近可读值表。
    if def.id:match("^hit_") and PaperDoll.ReadForeverSheetHit then
        local total, mode, bonus, other = PaperDoll.ReadForeverSheetHit(def.id)
        if mode then return nil, nil, mode, total, nil, bonus, other end
        local value = PublicNumber(total)
        if not value then return nil, nil, "restricted", nil, nil, bonus, other end
        if not state.foreverLastPublicStats then state.foreverLastPublicStats = {} end
        state.foreverLastPublicStats[def.id] = value
        return value, value, nil, nil, nil, bonus, other
    end
    return ReadStatDisplay(state, def, false, true)
end

function Forever.CachedSheetText(state, def)
    local last = state.foreverLastPublicStats
    local id = def.id
    if not last or id == "power" or id:match("^pet_") then return end
    local value = PublicNumber(last[id])
    if value then return FormatStatValue(value, def, false) end
end

function Forever.PaintCharacterSheetStat(sink, text, def, mode, first, second)
    if not sink or (mode ~= "secret_speed" and not text.SetFormattedText) then return false end
    if mode == "secret_speed" then
        if type(AbbreviateNumbers) ~= "function" then return false end
        sink.secretSpeedText(text, first, SHEET_SPEED)
        return true
    end
    if mode == "secret" and not def.percent then
        sink.secretText(text, def.id:match("_speed$") and "%.2f" or "%.0f", 1, first)
        return true
    end
    return PaintStatText(sink, text, def, mode, first, second, false)
end

local function SameParameter(value, default)
    if type(default) ~= "table" then return value == default end
    if type(value) ~= "table" then return false end
    for index = 1, 4 do
        if value[index] ~= default[index] then return false end
    end
    return true
end

local function SaveIconSkin(config, style)
    local skins = YUI.GUI2.IconSkins
    if not skins.definitions[style.skinId] then return end
    local overrides = skins:NormalizeOptions(style.skinOptions or {}) or {}
    for id, values in pairs(overrides) do
        local definition = skins.definitions[id]
        if definition then
            for key, value in pairs(values) do
                if SameParameter(value, definition[key]) then values[key] = nil end
            end
        end
        if not definition or next(values) == nil then overrides[id] = nil end
    end
    if style.skinId == DEFAULT_SKIN.skinId and next(overrides) == nil then
        config.iconSkin = nil
    else
        config.iconSkin = { skinId = style.skinId, skinOptions = overrides }
    end
end

local function GetIconSkin(config)
    local skin = config.iconSkin
    if type(skin) == "table" and YUI.GUI2.IconSkins.definitions[skin.skinId]
        and type(skin.skinOptions) == "table" then return skin end
    return DEFAULT_SKIN
end

local function HasMeter(def)
    return def.meterMax ~= nil and def.id ~= "mp5" and def.id ~= "pet_hit" and def.id ~= "pet_crit"
end

function Forever.GetMeterTarget(config, def)
    if not HasMeter(def) then return nil end
    local target = type(config.meterTargets) == "table" and config.meterTargets[def.id]
    if type(target) == "number" and target >= .1 and target <= MAX_METER_TARGET then return target end
    return def.meterMax
end

local function SetMeterTarget(config, def, input)
    local text = input:match("^%s*(.-)%s*$")
    local value
    if text ~= "" then
        if def.percent then text = text:gsub("%%$", "") end
        value = tonumber(text)
        if not value or not (value >= .1 and value <= MAX_METER_TARGET) then return false end
        value = tonumber(Forever.Format(value))
    end
    local old = Forever.GetMeterTarget(config, def)
    if not value or value == def.meterMax then
        if type(config.meterTargets) == "table" then
            config.meterTargets[def.id] = nil
            if next(config.meterTargets) == nil then config.meterTargets = nil end
        end
    else
        if type(config.meterTargets) ~= "table" then config.meterTargets = {} end
        config.meterTargets[def.id] = value
    end
    return old ~= Forever.GetMeterTarget(config, def)
end

local function LegacyTextHeight(settings, config)
    return math.ceil((tonumber(settings.fontSize) or 14) * (config.enlargeCore ~= false and 1.35 or 1)) + 3
end

function Forever.EnsureSettings(settings)
    if type(settings.forever) ~= "table" then settings.forever = {} end
    local config = settings.forever
    if type(config.selections) ~= "table" then config.selections = {} end
    if type(config.profiles) ~= "table" then config.profiles = {} end
    if type(config.colors) ~= "table" then config.colors = nil end
    if not config.version or config.version == 0 then
        -- Migrate legacy geometry once; a cleared default must not resurrect old spacing.
        if config.columns == nil and settings.panelOrientation == "HORIZONTAL" then config.columns = 2 end
        if type(config.rowGap) ~= "number" then
            config.rowGap = math.max(0, (tonumber(settings.spacing) or 21) - LegacyTextHeight(settings, config))
        end
        config.columns = config.columns == 2 and 2 or nil
        if config.enlargeCore ~= false then config.enlargeCore = nil end
        config.rowGap = math.max(0, config.rowGap)
        for key, value in pairs(OPTION_DEFAULTS) do
            if config[key] == value then config[key] = nil end
        end
        for key, profile in pairs(config.profiles) do
            if type(profile) == "table" and (type(profile.fields) ~= "table" or next(profile.fields) == nil) then
                config.profiles[key] = nil
            end
        end
        Forever.CompactSavedProfiles(config)
        config.version = 1
    end
    if config.version == 1 then
        if config.orientation == nil and config.columns == 2 then config.orientation = "HORIZONTAL" end
        config.columns = nil
        if config.orientation == OPTION_DEFAULTS.orientation then config.orientation = nil end
        config.version = 2
    end
    if config.version == 2 and YUI.GUI2 and YUI.GUI2.IconSkins then
        if not config.iconSkin and (config.iconShape or config.iconBorder or config.iconShadow ~= nil or config.iconShadowAlpha) then
            local skins = YUI.GUI2.IconSkins
            local oldStyle = skins:NormalizeSettings({ iconShape = config.iconShape or "roundedSquare" }, ICON_PRODUCT)
            local values = {}
            values.border = config.iconBorder
            values.shadow = config.iconShadow
            if type(config.iconShadowAlpha) == "number" then values.shadowColor = { 0, 0, 0, config.iconShadowAlpha } end
            oldStyle.skinOptions = { [oldStyle.skinId] = values }
            SaveIconSkin(config, oldStyle)
        end
        config.iconShape, config.iconBorder, config.iconShadow, config.iconShadowAlpha = nil, nil, nil, nil
        config.version = 3
    end
    return config
end

function Forever.GetOption(config, key)
    local value = config[key]
    if key == "enlargeCore" or key == "showNames" or key == "sheetEnabled" then return value ~= false end
    if key == "rowGap" then return type(value) == "number" and math.max(0, value) or 0 end
    if key == "orientation" then return value == "HORIZONTAL" and value or "VERTICAL" end
    if key == "valueAlignment" then return value == "LEFT" and value or OPTION_DEFAULTS[key] end
    if key == "valueColumnGap" then return math.min(60, math.max(0, PublicNumber(value) or OPTION_DEFAULTS[key])) end
    if key == "showIcons" or key == "showMeters" then return value == true end
    if key == "iconSize" then return math.min(40, math.max(12, PublicNumber(value) or OPTION_DEFAULTS[key])) end
    if key == "meterYOffset" then
        return math.min(METER_Y_OFFSET_LIMIT, math.max(-METER_Y_OFFSET_LIMIT, PublicNumber(value) or OPTION_DEFAULTS[key]))
    end
    if value == nil then return OPTION_DEFAULTS[key] end
    return value
end

function Forever.SetOption(config, key, value)
    if value == OPTION_DEFAULTS[key] then config[key] = nil else config[key] = value end
end

function Forever.SyncLegacyLayout(settings, config, resetGap)
    -- 老版本从组件根表读取排列方式和行高。
    settings.panelOrientation = Forever.GetOption(config, "orientation")
    if config.rowGap ~= nil or resetGap then
        settings.spacing = LegacyTextHeight(settings, config) + Forever.GetOption(config, "rowGap")
    end
end

local function ColorCode(r, g, b)
    r, g, b = PublicNumber(r), PublicNumber(g), PublicNumber(b)
    if not r or not g or not b then return nil end
    local function Byte(value) return floor(math.max(0, math.min(1, value)) * 255 + .5) end
    return Byte(r) * 65536 + Byte(g) * 256 + Byte(b)
end

function Forever.GetColor(config, id)
    local value = config.colors and config.colors[id]
    if type(value) == "number" and value >= 0 and value <= 16777215 then
        return floor(value / 65536) / 255, floor(value / 256) % 256 / 255, value % 256 / 255
    end
    local def = Data.byID[id] or (Data.overviewByID and Data.overviewByID[id])
    if def then return unpack(def.color) end
    return 1, 1, 1
end

function Forever.GetLabelColor(settings, config, id)
    if settings.appearanceStyle == "WHITE" or settings.appearanceStyle == "VALUE_COLORED" then return 1, 1, 1 end
    return Forever.GetColor(config, id)
end

function Forever.SetColor(module, id, color, config)
    local def = Data.byID[id]
    if not def or type(color) ~= "table" then return end
    local value = ColorCode(color[1], color[2], color[3])
    if not value then return end
    config = config or Forever.EnsureSettings(module.settings)
    local previous = config.colors and config.colors[id]
    if value == ColorCode(unpack(def.color)) then
        if config.colors then
            config.colors[id] = nil
            if not next(config.colors) then config.colors = nil end
        end
    else
        config.colors = config.colors or {}
        config.colors[id] = value
    end
    if previous == (config.colors and config.colors[id]) then return false end
    if module.settings and module.settings.forever == config then module:UpdateStatsPanel() end
    return true
end

local function InCombat()
    return Security and Security.InCombatLockdown and Security.InCombatLockdown() == true
end

local function FindPreset(class, id)
    local presets = Data.presets[class]
    if presets then
        for _, preset in ipairs(presets) do
            if preset.id == id then return preset end
        end
    end
end

local function GetTreePreset(class)
    local info = Talent.GetCurrentConfigurationSpecializationInfo and Talent.GetCurrentConfigurationSpecializationInfo()
    local trees = Data.treePresets[class]
    return info and trees and trees[info.treeIndex or info.specIndex], info
end

local function TreeForPreset(id)
    return id == "bear" and "cat" or id
end

-- Forever 1.60.1.71139: 变形之力、原始撕咬、掠食戒律、自然反射、割伤。
local FERAL_NODES = { 113563, 104956, 104951, 104954, 104949 }

local function GetFeralPreset(info, manual)
    if manual == "cat" or manual == "bear" then return manual end
    local ranks = Talent.GetAppliedTraitNodeRanks and Talent.GetAppliedTraitNodeRanks(info.configID, FERAL_NODES)
    if not ranks then return nil end
    local shiftingPower, primalBite, discipline, reflexes, lacerate = unpack(ranks)
    local bearPair = reflexes > 0 and lacerate > 0
    if shiftingPower > 0 then
        if primalBite == 0 and not bearPair then return "cat" end
        return nil
    end
    if primalBite > 0 then
        if (reflexes > 0 or lacerate > 0) and (discipline == 0 or bearPair) then return "bear" end
        return nil
    end
    if bearPair then
        if discipline == 0 then return "bear" end
    elseif discipline > 0 then
        return "cat"
    end
end

local function GetTalentIdentity(class)
    local configID = PublicNumber(Talent.GetCurrentConfigID and Talent.GetCurrentConfigID())
    if configID then return class .. ":config:" .. configID end
    local group = PublicNumber(Talent.GetActiveTalentGroup and Talent.GetActiveTalentGroup())
    return class .. ":" .. (group and ("group:" .. group) or "unassigned")
end

-- 原生角色栏只读取玩法，不触发常驻面板的字段整理或临时视图切换。
function Forever.ResolvePreset(config)
    local class = Unit.GetClassToken("player")
    if not IsPublic(class) or type(class) ~= "string" then return nil end
    local recommended, info = GetTreePreset(class)
    local identity = GetTalentIdentity(class)
    local manual = config.selections[identity]
    local feral = recommended == "cat" and GetFeralPreset(info, manual) or nil
    local preset = FindPreset(class, manual)
    local automatic = not preset
    preset = preset or FindPreset(class, feral or recommended) or (Data.presets[class] and Data.presets[class][1])
    return class, preset, identity, automatic, recommended, feral
end

function Forever.IsPlaystyleSelection(identity, value)
    if type(identity) ~= "string" or type(value) ~= "string" then return false end
    local class = identity:match("^([A-Z]+):config:%d+$") or identity:match("^([A-Z]+):group:%d+$")
        or identity:match("^([A-Z]+):unassigned$")
    return class ~= nil and FindPreset(class, value) ~= nil
end

-- 两个设置页共用职业与天赋识别，仅写入各自绑定的玩法表。
function Forever.PlaystyleField(selections, context, isCurrent, changed)
    local class, preset, automatic, tree, feral
    if context then
        class, preset, automatic, tree, feral = context.class, context.preset, context.automatic, context.treePreset, context.feral
    else
        local identity
        class, preset, identity, automatic, tree, feral = Forever.ResolvePreset({ selections = selections })
    end
    if not preset then return end
    local options = {}
    if context then
        local autoText = T("forever.automatic")
        if automatic and (tree ~= "cat" or feral) then autoText = autoText .. " · " .. T(preset.nameKey) end
        options[1] = { text = autoText, value = "AUTO" }
    end
    for _, entry in ipairs(Data.presets[class]) do
        options[#options + 1] = { text = T(entry.nameKey), value = entry.id }
    end
    local field = { type = "dropdown", label = T("forever.playstyle"), options = options,
        get = function()
            local value = selections[GetTalentIdentity(class)]
            return FindPreset(class, value) and value or "AUTO"
        end,
        set = function(value)
            if not isCurrent() or (value ~= "AUTO" and not FindPreset(class, value)) then return end
            local identity = GetTalentIdentity(class)
            if (selections[identity] or "AUTO") == value then return end
            selections[identity] = value ~= "AUTO" and value or nil
            changed()
        end }
    if not context then
        field.currentName = T(preset.nameKey)
        field.recognized = tree ~= nil and (tree ~= "cat" or feral ~= nil)
        field.setManual = function(enabled)
            if not isCurrent() or enabled == (field.get() ~= "AUTO") then return end
            if not enabled then field.set("AUTO"); return end
            -- 页面打开期间可能切换天赋，锁定当前实际使用的玩法。
            local _, current = Forever.ResolvePreset({ selections = selections })
            if current then field.set(current.id) end
        end
    end
    return field
end

function Forever.Resolve(module)
    if module.foreverContext and not module.foreverIdentityDirty then return module.foreverContext end
    if module.foreverContext and InCombat() then return module.foreverContext end
    local config = Forever.EnsureSettings(module.settings)
    local class, preset, identity, automatic, recommended, feral = Forever.ResolvePreset(config)
    if not preset then return nil end
    local profileKey = class .. ":" .. preset.id
    local profile = config.profiles[profileKey]
    local previous = module.foreverContext
    if type(profile) ~= "table" then
        profile = previous and previous.config == config and previous.profileKey == profileKey and previous.profile or { fields = {} }
    end
    if type(profile.fields) ~= "table" then profile.fields = {} end
    module.foreverContext = { class = class, identity = identity, preset = preset, profile = profile, profileKey = profileKey,
        automatic = automatic, known = recommended ~= nil, config = config, treePreset = recommended, feral = feral }
    Forever.SaveProfile(module.foreverContext)
    module.foreverIdentityDirty = false
    module.foreverPlan = nil
    return module.foreverContext
end

local function Contains(list, id)
    if list then for index, entry in ipairs(list) do if entry == id then return index end end end
end

local function RelatedAllowed(context, source, id)
    local class, preset = context.class, context.preset.id
    if source == "armor" then
        if id == "armorpen" then return preset == "protection" or preset == "bear" end
        if id == "piercing" then return class == "PALADIN" and preset == "protection" end
    end
    local agilityAP = class == "ROGUE" or class == "HUNTER" or (class == "DRUID" and preset == "cat")
    if (source == "ap" and id == "agi") or (source == "agi" and id == "ap") then return agilityAP end
    if source == "agi" and id == "rap" then return class == "HUNTER" end
    if source:match("^sp_") then
        if source == "sp_frostfire" then return id == "sp_fire" or id == "sp_frost" end
        local schools = Data.schools[class]
        return schools and schools[id] == true
    end
    return true
end

function Forever.DefaultMode(context, id)
    if context.preset.order[id] then return RESIDENT end
    if id == "str" or id == "agi" or id == "sta" or id == "int" or id == "spirit" then return DETAIL end
    for _, rowID in ipairs(context.preset.rows) do
        local definition = Data.byID[rowID]
        if definition and Contains(definition.related, id) and RelatedAllowed(context, rowID, id) then return DETAIL end
    end
    return HIDDEN
end

local function FieldOverride(context, id)
    local field = context.profile.fields[id]
    if type(field) == "table" then return field end
end

function Forever.Mode(context, id)
    local field = FieldOverride(context, id)
    if field and (field.mode == RESIDENT or field.mode == DETAIL or field.mode == HIDDEN) then return field.mode end
    return Forever.DefaultMode(context, id)
end

local function Order(context, def, index)
    local field = FieldOverride(context, def.id)
    return field and PublicNumber(tonumber(field.order)) or context.preset.order[def.id] or (100 + index)
end

local function ViewContext(module)
    local context = Forever.Resolve(module)
    local temporary = module.foreverTemporaryPreset
    if not context or not temporary then return context end
    if temporary.identity ~= context.identity or temporary.config ~= context.config then
        module.foreverTemporaryPreset = nil
        return context
    end
    if not temporary.context then
        local key = context.class .. ":" .. temporary.preset.id
        local profile = context.config.profiles[key]
        if type(profile) ~= "table" or type(profile.fields) ~= "table" then profile = { fields = {} } end
        temporary.context = { class = context.class, identity = context.identity, preset = temporary.preset,
            profileKey = key, profile = profile,
            config = context.config, temporary = true }
    end
    return temporary.context
end

function Forever.SaveProfile(context)
    local fields, current, defaults = context.profile.fields, {}, {}
    for id, field in pairs(fields) do
        if type(field) ~= "table" then fields[id] = nil end
    end
    for index, def in ipairs(Data.definitions) do
        local field = fields[def.id]
        local defaultOrder = context.preset.order[def.id] or 100 + index
        if field then
            local mode = field.mode
            -- 手选的穿透详情在任意行可见，不能压缩成只跟随治疗或护甲的默认详情。
            local extraDetail = mode == DETAIL and (def.id == "armorpen" or def.id == "piercing")
            if (mode ~= RESIDENT and mode ~= DETAIL and mode ~= HIDDEN)
                or (not extraDetail and mode == Forever.DefaultMode(context, def.id)) then
                field.mode = nil
            end
            field.order = PublicNumber(tonumber(field.order))
            if field.order == defaultOrder then field.order = nil end
            if not next(field) then fields[def.id] = nil end
        end
        if Forever.Mode(context, def.id) == RESIDENT then
            current[#current + 1] = { id = def.id, order = Order(context, def, index), index = index }
            defaults[#defaults + 1] = { id = def.id, order = defaultOrder, index = index }
        end
    end
    local function Less(a, b) return a.order == b.order and a.index < b.index or a.order < b.order end
    table.sort(current, Less)
    table.sort(defaults, Less)
    local same = true
    for index, row in ipairs(current) do if row.id ~= defaults[index].id then same = false; break end end
    if same then
        for id, field in pairs(fields) do
            if Data.byID[id] then
                field.order = nil
                if not next(field) then fields[id] = nil end
            end
        end
    end
    if next(fields) then context.config.profiles[context.profileKey] = context.profile
    else context.config.profiles[context.profileKey] = nil end
end

function Forever.CompactSavedProfiles(config)
    for key, profile in pairs(config.profiles) do
        local class, id
        if type(key) == "string" then class, id = key:match("^(%u+):(.+)$") end
        local preset = class and FindPreset(class, id)
        if preset and type(profile) == "table" and type(profile.fields) == "table" then
            Forever.SaveProfile({ class = class, preset = preset, profile = profile, profileKey = key, config = config })
        end
    end
end

local function BuildPlan(context)
    local plan = { context = context, rows = {} }
    for index, def in ipairs(Data.definitions) do
        if Forever.Mode(context, def.id) == RESIDENT then
            plan.rows[#plan.rows + 1] = { def = def, order = Order(context, def, index), index = index,
                core = Contains(context.preset.core, def.id) ~= nil }
        end
    end
    table.sort(plan.rows, function(a, b)
        if a.order == b.order then return a.index < b.index end
        return a.order < b.order
    end)
    local spellRows = 0
    for _, row in ipairs(plan.rows) do
        if row.def.id:match("^sp_") then spellRows = spellRows + 1 end
    end
    local attack = Contains(context.preset.rows, "hit_melee") and "melee"
        or (Contains(context.preset.rows, "hit_ranged") and "ranged" or "spell")
    for _, row in ipairs(plan.rows) do
        local id = row.def.id
        row.hideAtZero = not row.core and ((row.def.percent and id ~= "movespeed")
            or id == "armorpen" or id == "piercing" or id == "block_value")
        row.shortKey = row.def.shortKey
        if spellRows == 1 and id:match("^sp_") then row.shortKey = "forever.spell_power" end
        for _, kind in ipairs({ "hit", "crit", "haste" }) do
            if id == kind .. "_" .. attack then row.shortKey = Data.byID[kind .. "_melee"].shortKey end
        end
    end
    return plan
end

function Forever.Plan(module)
    local context = ViewContext(module)
    if not context then return nil end
    if module.foreverPlan and (InCombat() or not module.foreverPlanDirty) then return module.foreverPlan end
    local plan = BuildPlan(context)
    module.foreverPlan, module.foreverPlanDirty = plan, false
    return plan
end

function Forever.Invalidate(module, identity)
    module.foreverPlanDirty = true
    if identity then
        module.foreverIdentityDirty = true
        module.foreverTemporaryPreset = nil
        Forever.CloseOverview(module)
    end
end

function Forever.OverviewShown(module)
    return module.foreverOverview and module.foreverOverview:IsShown() or false
end

function Forever.GetMovementSpeedLines(module)
    local frame = module.statsFrame
    if not frame or not frame:IsShown() then return end
    return frame.speedLineValue, Forever.OverviewShown(module) and module.foreverOverview.speedLineValue
end

local function PaintMovementSpeed(hooks, text, value, mode, detailed)
    local def = Data.byID.movespeed
    if not PaintStatText(hooks, text, def, mode, value) then
        hooks.text(text, not mode and value and FormatStatValue(value, def, detailed) or "—")
    end
end

function Forever.RefreshMovementSpeed(module)
    local panelLine, overviewLine = Forever.GetMovementSpeedLines(module)
    if not panelLine and not overviewLine then return false end
    local hooks = module.foreverRenderHooks
    local value, mode = hooks.readMovementSpeed()
    if panelLine then PaintMovementSpeed(hooks, panelLine, value, mode, false) end
    if overviewLine then PaintMovementSpeed(hooks, overviewLine, value, mode, true) end
    return true
end

function Forever.CloseOverview(module)
    if module.foreverOverview then module.foreverOverview:Hide() end
end

function Forever.OnOverviewDataEvent(module, event)
    if not Forever.OverviewShown(module) then return end
    local popup = module.foreverOverview
    if event == "UNIT_INVENTORY_CHANGED" then
        popup.layoutDirty, popup.itemLevelDirty, popup.equipmentDirty = true, true, true
    elseif event == "UNIT_PET" then
        popup.layoutDirty = true
    elseif event == "PLAYER_AVG_ITEM_LEVEL_UPDATE" then
        popup.itemLevelDirty = true
    elseif event == "PLAYER_LEVEL_UP" then
        popup.identityDirty = true
    end
end

function Forever.SelectView(module, value)
    if not module.enabled or not module.statsFrame or not module.statsFrame:IsShown()
        or module.foreverDragging or module:IsStatsLayoutEditing() then return false end
    if value == "ALL" and Forever.OverviewShown(module) then
        Forever.CloseOverview(module)
        return true
    end
    if InCombat() then return false end
    local context = Forever.Resolve(module)
    if not context then return false end
    if value == "ALL" then
        Forever.HideTooltip(module)
        OpenOverview(module, context)
    else
        local preset = value ~= "DEFAULT" and FindPreset(context.class, value) or nil
        if value ~= "DEFAULT" and not preset then return false end
        module.foreverTemporaryPreset = preset and { preset = preset, identity = context.identity, config = context.config } or nil
    end
    Forever.HideTooltip(module)
    Forever.Invalidate(module)
    module:UpdateStatsPanel()
    return true
end

function Forever.CycleView(module)
    if not module.enabled or not module.statsFrame or not module.statsFrame:IsShown()
        or InCombat() or module.foreverDragging or module:IsStatsLayoutEditing() then return false end
    local context = ViewContext(module)
    local presets = context and Data.treePresets[context.class]
    if not presets then return false end
    local index = Contains(presets, TreeForPreset(context.preset.id)) or 0
    local nextID = presets[index % #presets + 1]
    local saved = Forever.Resolve(module)
    return Forever.SelectView(module, nextID == TreeForPreset(saved.preset.id) and "DEFAULT" or nextID)
end

function Forever.HideTooltip(module)
    Forever.RestoreTooltipValue(module)
    if module.foreverHoveredLine and GameTooltip and GameTooltip:IsOwned(module.foreverHoveredLine) then
        GameTooltip:Hide()
    end
    module.foreverHoveredLine = nil
    Forever.SetHoveredRow(module, nil)
end

function Forever.SetHoveredRow(module, line)
    local previous = module.foreverHoveredRow
    if previous == line then return end
    if previous and previous.hoverHighlight then previous.hoverHighlight:Hide() end
    module.foreverHoveredRow = line
    if line and line.hoverHighlight then line.hoverHighlight:Show() end
end

function Forever.RestoreTooltipValue(module, tooltip)
    module.foreverResourceTipCurrent, module.foreverResourceTipMax = nil, nil
    local style = module.foreverTooltipValueStyle
    if not style or (tooltip and style.tooltip ~= tooltip) then return end
    module.foreverTooltipValueStyle = nil
    local path, size, flags = style.region:GetFont()
    if path == style.path and size == style.enlargedSize and (flags or "") == style.flags then
        style.region:SetFont(style.path, style.size, style.flags)
    end
end

local function EnlargeTooltipValue(module, tooltip)
    local value = _G.GameTooltipTextRight1
    if not value or not value.GetFont or not value.SetFont or not tooltip.HookScript then return end
    if not module.foreverTooltipValueHooks then
        local cleared = function(tip) Forever.RestoreTooltipValue(module, tip) end
        local hidden = function(tip)
            Forever.RestoreTooltipValue(module, tip)
            if module.foreverHoveredLine and tip:IsOwned(module.foreverHoveredLine) then
                module.foreverHoveredLine = nil
                Forever.SetHoveredRow(module, nil)
            end
        end
        tooltip:HookScript("OnTooltipCleared", cleared)
        tooltip:HookScript("OnHide", hidden)
        module.foreverTooltipValueHooks = true
    end
    local path, size, flags = value:GetFont()
    if type(path) ~= "string" or type(size) ~= "number" then return end
    local style = module.foreverTooltipValueCache
    if not style then style = {}; module.foreverTooltipValueCache = style end
    module.foreverTooltipValueStyle = style
    style.tooltip, style.region, style.path, style.size, style.flags = tooltip, value, path, size, flags or ""
    style.enlargedSize = math.max(size + 2, math.floor(size * 1.2 + .5))
    value:SetFont(path, style.enlargedSize, style.flags)
end

function Forever.UpdateMoveHighlight(module, forceHide)
    local frame = module.statsFrame
    local highlight = frame and frame.foreverMoveHighlight
    if not highlight then return end
    local shown = false
    if not forceHide and module.enabled and frame:IsShown() and not module:IsStatsLayoutEditing() then
        local hovering = module.isHovering
        if frame.IsMouseOver then hovering = frame:IsMouseOver() end
        shown = module.foreverDragging == true or (hovering == true and not InCombat()
            and Frame and Frame.IsShiftKeyDown and Frame.IsShiftKeyDown() == true
            and not Frame.IsAltKeyDown() and not Frame.IsControlKeyDown())
    end
    shown = shown == true
    if highlight.foreverShown ~= shown then
        highlight.foreverShown = shown
        if shown then highlight:Show() else highlight:Hide() end
    end
end

function Forever.FinishDrag(module, commit)
    if not module.foreverDragging then return end
    local frame = module.statsFrame
    local originalAnchor = module.foreverDragAnchor
    module.foreverDragAnchor = nil
    module.foreverDragging = nil
    frame:StopMovingOrSizing()
    local function RestoreAnchor()
        if originalAnchor and originalAnchor[1] then
            frame:ClearAllPoints()
            frame:SetPoint(unpack(originalAnchor, 1, 5))
        end
    end
    local layout = YUI.Layout
    if layout and layout.CommitFramePosition then
        if commit and not InCombat() then
            if not layout:CommitFramePosition(LAYOUT_ID, frame, "stats-modifier-drag") then RestoreAnchor() end
        else
            RestoreAnchor()
            if layout.RefreshFrame then layout:RefreshFrame(LAYOUT_ID) end
        end
    elseif commit and not InCombat() then
        local point, _, relativePoint, x, y = frame:GetPoint(1)
        module.settings.framePosition = { point = point, relativePoint = relativePoint, x = x, y = y, userPlaced = true }
    else
        RestoreAnchor()
    end
    Forever.UpdateMoveHighlight(module)
end

function Forever.CancelInteraction(module)
    Forever.FinishDrag(module, false)
    Forever.CloseOverview(module)
    if module.foreverTemporaryPreset or (module.foreverPlan and module.foreverPlan.context.temporary) then
        module.foreverPlan, module.foreverPlanDirty = nil, true
    end
    module.foreverTemporaryPreset = nil
    Forever.HideTooltip(module)
    module.isHovering = false
    Forever.UpdateMoveHighlight(module, true)
    if module.statsFrame then
        module.statsFrame.foreverSettingsArmed = nil
        module.statsFrame.foreverClickArmed = nil
        for _, line in ipairs(module.statsFrame.lines) do
            line.foreverSettingsArmed, line.foreverClickArmed = nil, nil
        end
    end
end

function Forever.PrepareMouse(module, target)
    local function Modifier(name)
        return Frame and Frame[name] and Frame[name]() == true
    end
    target:RegisterForDrag("LeftButton")
    target:SetScript("OnMouseDown", function(self, button)
        self.foreverSettingsArmed = button == "LeftButton" and Modifier("IsAltKeyDown")
            and not Modifier("IsShiftKeyDown") and not Modifier("IsControlKeyDown")
        self.foreverClickArmed = (button == "LeftButton" or button == "RightButton")
            and not Modifier("IsAltKeyDown") and not Modifier("IsShiftKeyDown") and not Modifier("IsControlKeyDown") and button or nil
    end)
    target:SetScript("OnMouseUp", function(self, button)
        local armed = self.foreverSettingsArmed
        local clicked = self.foreverClickArmed == button
        self.foreverSettingsArmed, self.foreverClickArmed = nil, nil
        if not module.enabled or module.foreverDragging then return end
        if not armed then
            if not clicked or Modifier("IsAltKeyDown") or Modifier("IsShiftKeyDown") or Modifier("IsControlKeyDown") then return end
            if self.IsMouseOver and not self:IsMouseOver() then return end
            if button == "LeftButton" then Forever.CycleView(module)
            elseif button == "RightButton" then Forever.SelectView(module, "ALL") end
            return
        end
        if button ~= "LeftButton" or not Modifier("IsAltKeyDown")
            or Modifier("IsShiftKeyDown") or Modifier("IsControlKeyDown") then return end
        if not InCombat() then
            Forever.CancelInteraction(module)
            Forever.Invalidate(module)
            module:UpdateStatsPanel()
        end
        Forever.HideTooltip(module)
        if YUI.Settings and YUI.Settings.OpenComponentFeature then
            YUI.Settings:OpenComponentFeature("CharacterStatsPanel")
        end
    end)
    target:SetScript("OnDragStart", function(self, button)
        self.foreverSettingsArmed, self.foreverClickArmed = nil, nil
        if button ~= "LeftButton" or not module.enabled or InCombat() or module:IsStatsLayoutEditing()
            or not Modifier("IsShiftKeyDown") or Modifier("IsAltKeyDown") or Modifier("IsControlKeyDown") then return end
        Forever.HideTooltip(module)
        module.foreverDragAnchor = { module.statsFrame:GetPoint(1) }
        module.foreverDragging = true
        module.statsFrame:StartMoving()
        Forever.UpdateMoveHighlight(module)
    end)
    target:SetScript("OnDragStop", function() Forever.FinishDrag(module, true) end)
end

function Forever.Release(module)
    Forever.CancelInteraction(module)
    module.foreverTooltipValueCache = nil
    module.foreverLastPublicStats = nil
    module.foreverContext, module.foreverPlan = nil, nil
    module.foreverResourceLines, module.foreverResourceStates, module.foreverRenderHooks = nil, nil, nil
    if module.foreverResourceMeters then
        for _, meter in pairs(module.foreverResourceMeters) do
            meter:Hide()
            meter._yuiStatsShown = false
        end
    end
    module.foreverIdentityDirty, module.foreverPlanDirty = true, true
    if module.statsFrame then
        for _, line in ipairs(module.statsFrame.lines) do line.foreverRow = nil end
    end
end

local function GetTooltipValueText(tooltip)
    local name = tooltip.GetName and tooltip:GetName()
    if not name or not tooltip.NumLines then return end
    return _G[name .. "TextRight" .. tooltip:NumLines()]
end

local function AddResourceTooltipLine(tooltip, hooks, title, state, mode, r, g, b, vr, vg, vb)
    tooltip:AddDoubleLine(title, "—", r, g, b, vr, vg, vb)
    local text = GetTooltipValueText(tooltip)
    PaintResourceText(hooks, text, state, mode)
    return text
end

local function AddStatTooltipLine(tooltip, module, hooks, def, related, r, g, b, vr, vg, vb)
    local display, _, mode, first, second = ReadStatDisplay(module, def, true)
    if mode == "unequipped" and related then return end
    if mode == "cached" then
        vr, vg, vb = vr * CACHE_BRIGHTNESS, vg * CACHE_BRIGHTNESS, vb * CACHE_BRIGHTNESS
    end
    tooltip:AddDoubleLine(T(def.nameKey), display, r, g, b, vr, vg, vb)
    if hooks and mode and mode ~= "cached" and mode ~= "unequipped" then
        local text = GetTooltipValueText(tooltip)
        if text then PaintStatText(hooks, text, def, mode, first, second, true) end
    end
    return mode == "cached"
end

function Forever.ShowTooltip(module, line)
    if not GameTooltip or not line.foreverRow or not module.foreverPlan or module.foreverDragging then return end
    Forever.RestoreTooltipValue(module)
    local row = line.foreverRow
    local context = line.foreverContext or module.foreverPlan.context
    local def = row.def
    local tooltip = GameTooltip
    tooltip:SetOwner(line, "ANCHOR_RIGHT")
    tooltip:ClearLines()
    local labelR, labelG, labelB = line.label:GetTextColor()
    -- 提示会重新读取数值，按本次读数决定亮度，不能再次乘上已变暗的行颜色。
    local valueR, valueG, valueB = Forever.GetColor(context.config, def.id)
    local style = module.settings.appearanceStyle
    if style == "WHITE" or style == "LABEL_COLORED" then valueR, valueG, valueB = 1, 1, 1 end
    local resource = not line.foreverOverview and RESOURCE_KEYS[def.id]
    local hooks = module.foreverRenderHooks
    local state = resource and hooks and module.foreverResourceStates and module.foreverResourceStates[def.id]
    local hasCachedValue
    if state then
        module.foreverResourceTipCurrent = AddResourceTooltipLine(tooltip, hooks, T(def.shortKey),
            state, "CURRENT", labelR, labelG, labelB, valueR, valueG, valueB)
    else
        hasCachedValue = AddStatTooltipLine(tooltip, module, hooks, def, false, labelR, labelG, labelB, valueR, valueG, valueB)
    end
    tooltip:AddLine(" ")
    local seen = module.foreverTooltipSeen or {}
    module.foreverTooltipSeen = seen
    for id in pairs(seen) do seen[id] = nil end
    seen[def.id] = true
    local hasDetails = false
    if state then
        module.foreverResourceTipMax = AddResourceTooltipLine(tooltip, hooks, T(def.nameKey),
            state, "MAX", labelR, labelG, labelB, valueR, valueG, valueB)
        hasDetails = true
    end
    local function Add(id, related)
        local other = Data.byID[id]
        if other and not seen[id] and Forever.Mode(context, id) ~= HIDDEN then
            seen[id] = true
            local r, g, b = Forever.GetLabelColor(module.settings, context.config, id)
            local cached = AddStatTooltipLine(tooltip, module, hooks, other, related, r, g, b, Forever.GetColor(context.config, id))
            if cached == nil then return end
            hasDetails = true
            hasCachedValue = hasCachedValue or cached
        end
    end
    for _, id in ipairs(def.related or {}) do
        if RelatedAllowed(context, def.id, id) then Add(id, true) end
    end
    local weapon = def.id:match("^(.-)_skill$")
    if weapon then
        hasDetails = true
        tooltip:AddDoubleLine(T("forever.skill_cap"), Forever.Format(Forever.Read(weapon .. "_skill_max")), .8, .85, .9, 1, 1, 1)
    end
    -- Explicit extra detail choices remain accessible from the same, single tooltip.
    local extraHeader = false
    for _, other in ipairs(Data.definitions) do
        local field = FieldOverride(context, other.id)
        if field and field.mode == DETAIL and not seen[other.id] then
            if not extraHeader then
                tooltip:AddLine(" ")
                tooltip:AddLine(T("forever.details"), .8, .85, .9)
                extraHeader = true
            end
            Add(other.id)
        end
    end
    if def.descriptionKey then
        if hasDetails then tooltip:AddLine(" ") end
        tooltip:AddLine(T(def.descriptionKey), .75, .82, .9, true)
    end
    if hasCachedValue then tooltip:AddLine(T("forever.cached_combat_stat"), .75, .82, .9, true) end
    if not line.foreverOverview then
        local target, value = line.foreverMeterTarget, line.foreverMeterValue
        if target and value then
            local difference = value - target
            local key = "forever.meter_reference"
            if type(context.config.meterTargets) == "table" and context.config.meterTargets[def.id] then key = "forever.meter_custom" end
            tooltip:AddLine(format(T(key), FormatStatValue(target, def, true)), .75, .82, .9, true)
            local changeKey = difference < 0 and "forever.meter_remaining" or "forever.meter_above"
            if difference == 0 then
                tooltip:AddLine(T("forever.meter_reached"), .75, .82, .9, true)
            else
                local delta = tonumber(format("%.9f", math.abs(difference)))
                local amount = delta < .1 and ("< " .. Forever.Format(.1)) or Forever.Format(delta)
                if def.percent then amount = format(T("forever.meter_points"), amount) end
                tooltip:AddLine(format(T(changeKey), amount), .75, .82, .9, true)
            end
        end
        tooltip:AddLine(" ")
        if context.temporary then tooltip:AddLine(format(T("forever.quick_current"), T(context.preset.nameKey)), .75, .82, .9, true) end
        tooltip:AddLine(T("forever.mouse_select_hint"), 1, 1, 1, true)
        tooltip:AddLine(T("forever.mouse_all_hint"), 1, 1, 1, true)
        tooltip:AddLine(T("forever.mouse_drag_hint"), 1, 1, 1, true)
        tooltip:AddLine(" ")
        tooltip:AddLine(T("forever.mouse_settings_hint"), .6, .6, .6, true)
    end
    EnlargeTooltipValue(module, tooltip)
    tooltip:Show()
    module.foreverHoveredLine = line
    Forever.SetHoveredRow(module, line)
end

function Forever.PrepareLine(module, line)
    line:EnableMouse(true)
    line.label.gui2ColorKey, line.value.gui2ColorKey = nil, nil
    Forever.PrepareMouse(module, line)
    line:SetScript("OnEnter", function()
        module.isHovering, module.statsBaseAlpha = true, 1
        module:ApplyLinkedFadeAlpha()
        Forever.UpdateMoveHighlight(module)
        Forever.ShowTooltip(module, line)
        if not module.foreverDragging then Forever.SetHoveredRow(module, line) end
    end)
    line:SetScript("OnLeave", function()
        Forever.HideTooltip(module)
        module.isHovering = false
        module.statsBaseAlpha = (InCombat() or module.layoutPreviewing) and 1 or (module.settings.outOfCombatAlpha or 1)
        module:ApplyLinkedFadeAlpha()
        Forever.UpdateMoveHighlight(module)
    end)
end

local function PositionRegion(region, point, relative, relativePoint, x, y)
    if region.foreverPoint == point and region.foreverRelativePoint == relativePoint
        and region.foreverX == x and region.foreverY == y then return end
    region:ClearAllPoints()
    region:SetPoint(point, relative, relativePoint, x, y)
    region.foreverPoint, region.foreverRelativePoint = point, relativePoint
    region.foreverX, region.foreverY = x, y
end

local function RenderIcon(line, texture, appearance, hooks)
    local gui, icon = YUI.GUI2, line.foreverIcon
    if not appearance then
        if icon then hooks.shown(icon, false) end
        return
    end
    if not icon then
        icon = gui:CreateIconSlot(line, { variant = "bare", size = appearance.size, shape = appearance.shape,
            border = appearance.border, zoom = appearance.zoom, borderColor = appearance.borderColor,
            icon = texture, animate = false })
        icon:EnableMouse(false)
        icon.foreverTexture = texture
        line.foreverIcon = icon
    elseif icon.foreverTexture ~= texture then
        icon:SetIcon(texture)
        icon.foreverTexture = texture
    end
    if icon.foreverAppearance ~= appearance then
        if icon.foreverAppearance then
            icon:SetIconAppearance(appearance)
            icon:SetIconBorderColor(appearance.borderColor)
        end
        if appearance.shadow and appearance.shadowColor[4] > 0 then
            if not icon.foreverShadow then icon.foreverShadow = gui:CreateShapeShadow(icon) end
            gui:ApplyShapeShadow(icon.foreverShadow, { enabled = true, shape = appearance.shape, color = appearance.shadowColor },
                { anchor = icon, width = appearance.width, height = appearance.height })
        elseif icon.foreverShadow then
            gui:HideShapeShadow(icon.foreverShadow)
        end
        icon.foreverAppearance = appearance
    end
    hooks.shown(icon, true)
end

local function RenderMeter(line, fraction, left, bottom, width, r, g, b, hooks)
    local track, fill = line.foreverMeterTrack, line.foreverMeterFill
    if not fraction then
        if track then hooks.shown(track, false); hooks.shown(fill, false) end
        return
    end
    if not track then
        track = YUI.GUI2:CreateTexture(line, { layer = "ARTWORK", subLevel = -2 })
        track:SetColorTexture(0, 0, 0, .58)
        fill = YUI.GUI2:CreateTexture(line, { layer = "ARTWORK", subLevel = -1 })
        fill:SetPoint("LEFT", track, "LEFT")
        line.foreverMeterTrack, line.foreverMeterFill = track, fill
    end
    PositionRegion(track, "BOTTOMLEFT", line, "BOTTOMLEFT", left, bottom)
    hooks.size(track, width, METER_HEIGHT)
    hooks.shown(track, true)
    local pixels = floor(width * fraction + .5)
    if pixels > 0 then
        hooks.size(fill, pixels, METER_HEIGHT)
        if fill.foreverR ~= r or fill.foreverG ~= g or fill.foreverB ~= b then
            fill:SetColorTexture(r, g, b, .88)
            fill.foreverR, fill.foreverG, fill.foreverB = r, g, b
        end
    end
    hooks.shown(fill, pixels > 0)
end

local function PaintResourceMeter(bar, state, hooks)
    if not bar then return end
    local available = state.rawValuesAvailable and state.publicMaxValue ~= 0
    hooks.shown(bar, available)
    if not available then return end
    if state.secret or bar.foreverMax ~= state.maxValue then bar:SetMinMaxValues(0, state.maxValueRaw) end
    if state.secret or bar.foreverValue ~= state.value or bar.foreverMax ~= state.maxValue then
        bar:SetValue(state.valueRaw)
    end
    bar.foreverMax, bar.foreverValue = state.maxValue, state.value
end

local function LayoutResourceMeter(bar, line, left, bottom, width, r, g, b, hooks)
    PositionRegion(bar, "BOTTOMLEFT", line, "BOTTOMLEFT", left, bottom)
    hooks.size(bar, width, METER_HEIGHT)
    if bar.foreverR ~= r or bar.foreverG ~= g or bar.foreverB ~= b then
        bar:SetStatusBarColor(r, g, b, .9)
        bar.foreverR, bar.foreverG, bar.foreverB = r, g, b
    end
end

function Forever.RefreshResource(module, id)
    local hooks = module.foreverRenderHooks
    local plan = module.foreverPlan
    if not hooks or not plan or not module.enabled or not module.statsFrame:IsShown() then return end
    local line = module.foreverResourceLines and module.foreverResourceLines[id]
    if not line then return end
    local state, changed = ReadResource(module, id)
    if not changed then return end
    local mode = ResourceMode(plan.context.config, id)
    PaintResourceText(hooks, line.value, state, mode)
    PaintResourceMeter(line.foreverActiveResourceMeter, state, hooks)
    local hovered = module.foreverHoveredLine
    if hovered == line and GameTooltip and GameTooltip:IsOwned(hovered) then
        PaintResourceText(hooks, module.foreverResourceTipCurrent, state, "CURRENT")
        PaintResourceText(hooks, module.foreverResourceTipMax, state, "MAX")
    end
end

function Forever.Update(module, hooks)
    local frame, settings = module.statsFrame, module.settings
    local plan = Forever.Plan(module)
    if not frame or not plan then return end
    module.foreverRenderHooks = hooks
    local resourceLines = module.foreverResourceLines or {}
    module.foreverResourceLines = resourceLines
    resourceLines.hp, resourceLines.mana = nil, nil
    local previousWidth, previousHeight = frame:GetWidth(), frame:GetHeight()
    frame.speedLineValue = nil
    local config = Forever.EnsureSettings(settings)
    local fontSize = settings.fontSize or 14
    local fontPath = hooks.fontPath(settings.font)
    local valueFont, valueFontSize, valueEffect, valueMonochrome = ValueTextStyle(settings, hooks, fontPath)
    local enlargeCore = Forever.GetOption(config, "enlargeCore")
    local rowGap = Forever.GetOption(config, "rowGap")
    local width = math.max(settings.panelWidth or 128, MIN_PANEL_WIDTH)
    local horizontal = Forever.GetOption(config, "orientation") == "HORIZONTAL"
    local valueAlignment = horizontal and "CENTER" or Forever.GetOption(config, "valueAlignment")
    local valuesLeft = valueAlignment == "LEFT"
    local showNames = Forever.GetOption(config, "showNames")
    local showIcons = Forever.GetOption(config, "showIcons")
    local showMeters = Forever.GetOption(config, "showMeters")
    local appearance
    if showIcons and YUI.GUI2.IconSkins then
        local skin, size = GetIconSkin(config), Forever.GetOption(config, "iconSize")
        appearance = module.foreverIconAppearance
        if not appearance or appearance.skin ~= skin or appearance.size ~= size then
            appearance = YUI.GUI2.IconSkins:Resolve(skin, ICON_PRODUCT)
            appearance.size, appearance.skin = size, skin
            appearance.width, appearance.height = YUI.GUI2:GetIconAppearanceSize(size, appearance.shape)
            module.foreverIconAppearance = appearance
        end
    end
    local labelOffset = horizontal and 0 or (appearance and appearance.width + ICON_GAP or 0)
    local iconHeight = appearance and appearance.height or 0
    local horizontalIconSpace = appearance and iconHeight + ICON_GAP or 0
    local meterBottom = showMeters and (horizontal and 0 or METER_GAP) + Forever.GetOption(config, "meterYOffset") or 0
    -- Reserve any space below the row so a negative offset cannot reach the next row.
    local bottomPadding = math.max(0, -meterBottom)
    meterBottom = meterBottom + bottomPadding
    local meterSpace = (showMeters and METER_GAP + (horizontal and METER_HEIGHT or 0) or 0) + bottomPadding
    local columnGap = horizontal and math.max(0, tonumber(settings.columnSpacing) or 21) or 0
    local nameHeight = showNames and fontSize + 3 or 0
    local valueHeight = math.ceil(valueFontSize * (enlargeCore and 1.35 or 1)) + 3
    local rowHeight = math.max(nameHeight, valueHeight, iconHeight) + meterSpace
    local screenWidth
    if horizontal then
        screenWidth = UIParent and PublicNumber(UIParent:GetWidth())
        screenWidth = screenWidth and screenWidth > 0 and screenWidth or math.huge
        rowHeight = valueHeight + nameHeight + meterSpace + horizontalIconSpace
    end
    local widestLabel, widestValue = 0, 0
    local combat = InCombat()
    for index, row in ipairs(plan.rows) do
        local line, id = frame.lines[index], row.def.id
        local display, value, mode, first, second
        -- 行位只由脱战可读值决定。保留原计划与控件索引，隐藏行不参与排版或测宽。
        if not RESOURCE_KEYS[id] and id ~= "movespeed" and not (combat and row.zeroHidden) then
            display, value, mode, first, second = ReadStatDisplay(module, row.def)
            if row.hideAtZero and not combat and not mode then
                row.zeroHidden = value == 0
            end
        end
        if not row.zeroHidden then
            line.foreverCached = mode == "cached"
            local valueSize = row.core and enlargeCore and valueHeight - 3 or valueFontSize
            hooks.shown(line.label, showNames)
            hooks.textWidth(line.value, 0)
            local labelWidth = 0
            if showNames then
                hooks.textWidth(line.label, 0)
                hooks.font(line.label, fontPath, fontSize, settings.fontEffect)
                labelWidth = hooks.text(line.label, T(row.shortKey)) or fontSize * 2
            end
            hooks.font(line.value, valueFont, valueSize, valueEffect, valueMonochrome)
            local valueWidth
            if RESOURCE_KEYS[id] then
                local resourceMode = ResourceMode(config, id)
                resourceLines[id] = line
                PaintResourceText(hooks, line.value, ReadResource(module, id), resourceMode)
                valueWidth = ResourceTextWidth(resourceMode, valueSize)
            elseif id == "movespeed" then
                frame.speedLineValue = line.value
                valueWidth = valueSize * 4
            elseif PaintStatText(hooks, line.value, row.def, mode, first, second) then
                if horizontal or valuesLeft then
                    valueWidth = hooks.safeWidth(line.value, valueSize * (mode == "range" and 8 or 4))
                end
            else
                valueWidth = hooks.text(line.value, display)
            end
            local target = showMeters and value and Forever.GetMeterTarget(config, row.def) or nil
            line.foreverMeterTarget, line.foreverMeterValue = target, target and value or nil
            if horizontal then
                local contentWidth = math.max(1, labelWidth, valueWidth or valueSize * 4, appearance and appearance.width or 0)
                line.foreverCellWidth = math.min(screenWidth, math.ceil(contentWidth) + HORIZONTAL_CELL_INSET * 2)
            elseif valuesLeft then
                widestLabel = math.max(widestLabel, labelWidth)
                widestValue = math.max(widestValue, valueWidth or valueSize * 4)
            end
        end
    end
    local valueX
    if valuesLeft then
        local nameGap = showNames and Forever.GetOption(config, "valueColumnGap") or 0
        valueX = labelOffset + widestLabel + nameGap
        width = math.max(1, valueX + widestValue)
    end
    local rowPitch = rowHeight + rowGap
    local nextX, slot, visible = 0, 0, 0
    local frameWidth = horizontal and 1 or width
    for index, line in ipairs(frame.lines) do
        local row = plan.rows[index]
        if row and not row.zeroHidden then
            local cellWidth = horizontal and line.foreverCellWidth or width
            local x, y = 0, -visible * rowPitch
            visible = visible + 1
            if horizontal then
                if nextX > 0 and nextX + cellWidth > screenWidth then
                    nextX, slot = 0, slot + 1
                end
                x, y = nextX, -slot * rowPitch
                frameWidth = math.max(frameWidth, x + cellWidth)
                nextX = x + cellWidth + columnGap
            end
            if line.foreverX ~= x or line.foreverY ~= y then
                line:ClearAllPoints()
                line:SetPoint("TOPLEFT", frame.contentFrame, "TOPLEFT", x, y)
                line.foreverX, line.foreverY = x, y
            end
            hooks.size(line, cellWidth, rowHeight)
            local id = row.def.id
            local r, g, b = Forever.GetColor(config, id)
            hooks.color(line, settings.appearanceStyle, r, g, b, line.foreverCached and CACHE_BRIGHTNESS)
            if line.foreverValueAlignment ~= valueAlignment then
                line.label:SetJustifyH(horizontal and "CENTER" or "LEFT")
                line.value:SetJustifyH(valueAlignment)
                line.foreverHorizontal, line.foreverValueAlignment = horizontal, valueAlignment
            end
            RenderIcon(line, row.def.icon, appearance, hooks)
            if horizontal then
                local decorated = appearance or showMeters
                local valueTop = decorated and horizontalIconSpace or nameHeight
                if showNames then
                    local labelY = decorated and -(horizontalIconSpace + valueHeight) or 0
                    PositionRegion(line.label, "TOP", line, "TOP", 0, labelY)
                end
                PositionRegion(line.value, "CENTER", line, "TOP", 0, -(valueTop + valueHeight / 2))
                if appearance then PositionRegion(line.foreverIcon, "TOP", line, "TOP", 0, 0) end
            else
                if showNames then PositionRegion(line.label, "LEFT", line, "LEFT", labelOffset, meterSpace / 2) end
                PositionRegion(line.value, valueAlignment, line, valueAlignment, valueX or 0, meterSpace / 2)
                if appearance and showMeters then
                    PositionRegion(line.foreverIcon, "BOTTOMLEFT", line, "BOTTOMLEFT", 0, meterSpace)
                elseif appearance then
                    PositionRegion(line.foreverIcon, "LEFT", line, "LEFT", 0, meterSpace / 2)
                end
            end
            local meterLeft = horizontal and HORIZONTAL_CELL_INSET or labelOffset
            local meterWidth = math.max(1, cellWidth - meterLeft - (horizontal and HORIZONTAL_CELL_INSET or 0))
            local target = line.foreverMeterTarget
            local fraction = target and math.min(1, math.max(0, line.foreverMeterValue / target))
            RenderMeter(line, fraction, meterLeft, meterBottom, meterWidth, r, g, b, hooks)
            local resourceMeter = RESOURCE_KEYS[id] and showMeters and module.foreverResourceMeters[id] or nil
            line.foreverActiveResourceMeter = resourceMeter
            if resourceMeter then
                LayoutResourceMeter(resourceMeter, line, meterLeft, meterBottom, meterWidth, r, g, b, hooks)
                PaintResourceMeter(resourceMeter, module.foreverResourceStates[id], hooks)
            end
            line.foreverRow = row
            hooks.shown(line, true)
        else
            if module.foreverHoveredLine == line then Forever.HideTooltip(module) end
            line.foreverRow = nil
            line.foreverActiveResourceMeter = nil
            hooks.shown(line, false)
        end
    end
    for id, bar in pairs(module.foreverResourceMeters) do
        if not showMeters or not resourceLines[id] then hooks.shown(bar, false) end
    end
    local rowCount = horizontal and slot + 1 or math.max(visible, 1)
    hooks.size(frame, frameWidth, rowCount * rowHeight + (rowCount - 1) * rowGap)
    hooks.size(frame.contentFrame, frameWidth, frame:GetHeight())
    hooks.scale(frame.contentFrame, 1)
    Forever.UpdateOverview(module, hooks)
    Forever.RefreshMovementSpeed(module)
    module:RefreshSpeedTickerState()
    if module.foreverHoveredLine then
        if GameTooltip and GameTooltip:IsOwned(module.foreverHoveredLine) then
            Forever.ShowTooltip(module, module.foreverHoveredLine)
        else
            Forever.RestoreTooltipValue(module)
            module.foreverHoveredLine = nil
            Forever.SetHoveredRow(module, nil)
        end
    end
    module:RefreshStatsLayoutBounds(previousWidth, previousHeight)
    Forever.UpdateMoveHighlight(module)
end

local function OrderedFields(context)
    local rows = {}
    for index, def in ipairs(Data.definitions) do
        rows[#rows + 1] = { def = def, index = index, mode = Forever.Mode(context, def.id), order = Order(context, def, index) }
    end
    table.sort(rows, function(a, b)
        local aResident, bResident = a.mode == RESIDENT, b.mode == RESIDENT
        if aResident ~= bResident then return aResident end
        if aResident and a.order ~= b.order then return a.order < b.order end
        return a.index < b.index
    end)
    return rows
end

function Forever.PrepareResourceMeters(module, parent)
    local meters = {}
    module.foreverResourceMeters = meters
    for id in pairs(RESOURCE_KEYS) do
        local bar = CreateFrame("StatusBar", nil, parent)
        bar:SetFrameLevel(parent:GetFrameLevel())
        bar:EnableMouse(false)
        bar:SetStatusBarTexture("Interface\\Buttons\\WHITE8X8")
        local background = YUI.GUI2:CreateTexture(bar, { layer = "BACKGROUND" })
        background:SetAllPoints(bar)
        background:SetColorTexture(0, 0, 0, .58)
        bar:Hide()
        bar._yuiStatsShown = false
        meters[id] = bar
    end
end

function Forever.MoveField(module, id, offset)
    local context = Forever.Resolve(module)
    if not context then return false end
    local rows, selected, count = OrderedFields(context), nil, 0
    for index, row in ipairs(rows) do
        if row.mode ~= RESIDENT then break end
        count = count + 1
        if row.def.id == id then selected = index end
    end
    local target = selected and selected + offset
    if not selected or target < 1 or target > count then return false end
    rows[selected], rows[target] = rows[target], rows[selected]
    for index = 1, count do
        local fieldID = rows[index].def.id
        local field = context.profile.fields[fieldID] or {}
        context.profile.fields[fieldID] = field
        field.order = index
    end
    Forever.SaveProfile(context)
    Forever.Invalidate(module)
    module:RefreshStatsSettings()
    return true
end

do
    local INSET, GAP, SECTION = 16, 16, 20
    local OVERVIEW_WIDTH = 426
    local CONTENT_INSET, ROW_GAP = 8, 6
    local SCROLL_GUTTER, OVERVIEW_FONT_EFFECT = 16, "SHADOW"
    local HEADER_TOP, PORTRAIT_SIZE, IDENTITY_GAP, FOOTER_HEIGHT = 12, 44, 3, 22
    local TALENT_SIZE, TALENT_GAP, TALENT_HEIGHT = 23, 6, 30
    local GEAR_MIN, GEAR_MAX, GEAR_GAP = 15, 24, 1
    local GEAR_SHAPE = "roundedSquare"
    local GEAR_SHADOW = { enabled = true, shape = GEAR_SHAPE }
    local VERSION_START, VERSION_END = { .77, .80, .86 }, { 1, .82, .53 }
    local PLAYER = { unit = "player" }
    local CLASS_TEXT = { WARRIOR = { .84, .67, .49 }, SHAMAN = { .42, .71, 1 },
        WARLOCK = { .71, .64, .89 }, DRUID = { 1, .59, .25 } }

    local function PublicText(value)
        return IsPublic(value) and type(value) == "string" and value ~= "" and value or nil
    end

    local function OverviewPreset(popup, context, index)
        local id = Data.treePresets[context.class][index]
        if id == "cat" and popup.bear then id = "bear" end
        return FindPreset(context.class, id)
    end

    local function OverviewEquipment()
        local item = YUI.API.Item
        local enum = _G.Enum
        local offhand = item and item.GetInventoryItemID and PublicNumber(item.GetInventoryItemID("player", 17))
        local offClass, offSubclass
        if offhand and item.GetInfoInstant then
            local ok, _, _, _, _, _, classID, subclassID = pcall(item.GetInfoInstant, offhand)
            if ok then offClass, offSubclass = PublicNumber(classID), PublicNumber(subclassID) end
        end
        local classes = enum and enum.ItemClass
        local armor = enum and enum.ItemArmorSubclass
        local pet = Unit.UnitExists and Unit.UnitExists("pet")
        return {
            offhandWeapon = offClass == (classes and classes.Weapon or 2),
            shield = offClass == (classes and classes.Armor or 4) and offSubclass == (armor and armor.Shield or 6),
            rangedWeapon = item and item.GetInventoryItemID and PublicNumber(item.GetInventoryItemID("player", 18)) ~= nil,
            pet = IsPublic(pet) and pet == true,
        }
    end

    local function OverviewView(popup, context)
        local preset = OverviewPreset(popup, context, popup.tree)
        local profile = context.config.profiles[context.class .. ":" .. preset.id]
        if type(profile) ~= "table" or type(profile.fields) ~= "table" then profile = { fields = {} } end
        return { class = context.class, preset = preset, profile = profile, config = context.config }
    end

    local function OverviewEntries(view)
        local seen, resident = {}, {}
        local extra = Data.overviewByID
        local function Add(rows, id, shortKey, core)
            local def = Data.byID[id] or extra[id]
            if not def or seen[id] then return end
            seen[id] = true
            rows[#rows + 1] = { def = def, shortKey = shortKey or def.shortKey, core = core }
        end
        local fields = Data.BuildOverviewGroups(view.class, view.preset.id, OverviewEquipment())
        for _, id in ipairs(fields.basic) do
            if RESOURCE_KEYS[id] then Add(resident, id, nil, true) end
        end
        local resourceCount = #resident
        local showsSpellPower
        for _, id in ipairs(view.preset.core) do
            if id:match("^sp_") then showsSpellPower = true; break end
        end
        local plan = BuildPlan(view)
        for _, row in ipairs(plan.rows) do
            local id = row.def.id
            if not RESOURCE_KEYS[id] then
                local spellSchool = id:match("^sp_")
                if showsSpellPower and spellSchool then Add(resident, "sp_all", nil, true) end
                Add(resident, id, spellSchool and row.def.shortKey or row.shortKey, row.core)
            end
        end
        if showsSpellPower and not seen.sp_all then
            table.insert(resident, resourceCount + 1, { def = extra.sp_all, shortKey = extra.sp_all.shortKey, core = true })
            seen.sp_all = true
        end
        local function Group(key, ids)
            local rows = {}
            for _, id in ipairs(ids) do Add(rows, id) end
            if #rows > 0 then return { key = key, rows = rows } end
        end
        local basic = Group("forever.overview.basic", fields.basic)
        local combat = {}
        for _, group in ipairs(fields.combat) do combat[#combat + 1] = Group(group.key, group.ids) end
        return resident, basic, combat, Group("forever.overview.defense", fields.defense),
            Group("forever.overview.resistance", fields.resistances)
    end

    local function GroupHeight(group, pitch, columns)
        return group and (math.ceil(#group.rows / (columns or 1)) * pitch + SECTION + 6) or 0
    end

    local function OverviewColumns(basic, combat, defense, pitch)
        local left = { groups = { basic }, height = GroupHeight(basic, pitch) }
        local right = { groups = { combat[1] }, height = GroupHeight(combat[1], pitch) }
        local remaining, placement = {}, {}
        for index = 2, #combat do remaining[#remaining + 1] = combat[index] end
        remaining[#remaining + 1] = defense
        local largestFirst = { unpack(remaining) }
        table.sort(largestFirst, function(a, b) return #a.rows > #b.rows end)
        for _, group in ipairs(largestFirst) do
            local column = left.height <= right.height and left or right
            placement[group] = column
            column.height = column.height + GroupHeight(group, pitch)
        end
        for _, group in ipairs(remaining) do
            local groups = placement[group].groups
            groups[#groups + 1] = group
        end
        return left, right, math.abs(left.height - right.height), math.max(left.height, right.height)
    end

    local function OverviewLayout(width, pitch, corePitch, resident, basic, combat, defense, resistance)
        local layout = { rows = {}, headings = {} }
        local function Grid(rows, x, y, available, count, gap, height, compact)
            local rowWidth = (available - (count - 1) * gap) / count
            for index, row in ipairs(rows) do
                row.x = x + ((index - 1) % count) * (rowWidth + gap)
                row.y = y + floor((index - 1) / count) * height
                row.width, row.height, row.compact = rowWidth, height, compact
                layout.rows[#layout.rows + 1] = row
            end
            return y + math.ceil(#rows / count) * height
        end
        local function Section(group, x, y, available, columns, rowHeight, compact)
            if not group then return y end
            layout.headings[#layout.headings + 1] = { key = group.key, x = x, y = y, width = available }
            return Grid(group.rows, x, y + SECTION, available, columns, compact and 6 or GAP, rowHeight, compact) + 6
        end
        local contentWidth = width - 2 * CONTENT_INSET
        local coreVerticalInset = CONTENT_INSET - ROW_GAP / 2
        local top = Grid(resident, CONTENT_INSET, coreVerticalInset, contentWidth, 2, GAP, corePitch)
        layout.coreHeight = #resident > 0 and top + coreVerticalInset or 0
        top = layout.coreHeight + 8
        local left, right, gap, height = OverviewColumns(basic, combat, defense, pitch)
        local pairedDefense
        if defense and gap > 2 * pitch then
            local l, r, pairedGap, pairedHeight = OverviewColumns(basic, combat, nil, pitch)
            if pairedGap < gap and pairedHeight + GroupHeight(defense, pitch, 2) <= height then
                left, right, pairedDefense = l, r, defense
            end
        end
        local columnWidth = (contentWidth - GAP) / 2
        local bottomLeft, bottomRight = top, top
        for _, group in ipairs(left.groups) do bottomLeft = Section(group, CONTENT_INSET, bottomLeft, columnWidth, 1, pitch) end
        for _, group in ipairs(right.groups) do bottomRight = Section(group, CONTENT_INSET + columnWidth + GAP, bottomRight, columnWidth, 1, pitch) end
        local bottom = Section(pairedDefense, CONTENT_INSET, math.max(bottomLeft, bottomRight), contentWidth, 2, pitch)
        local resistColumns = contentWidth >= 264 and 5 or 3
        layout.height = Section(resistance, CONTENT_INSET, bottom, contentWidth, resistColumns, 36, true)
        return layout
    end

    local function SetOverviewSelection(module, popup, index, bear)
        if InCombat() or not popup:IsShown() or (popup.tree == index and popup.bear == bear) then return end
        Forever.HideTooltip(module)
        popup.tree, popup.bear, popup.layoutDirty = index, bear, true
        popup.scroll:SetVerticalScroll(0)
        module:UpdateStatsPanel()
    end

    local function RefreshPortrait(popup)
        if not popup:IsShown() then return end
        local texture = popup.portrait.icon
        if texture and Unit.SetPortraitTexture and Unit.SetPortraitTexture(texture, "player", true) then
            texture:SetTexCoord(.06, .94, .06, .94)
        else
            local icons = YUI.API.Icons
            local classIcon = icons and icons.GetClassIcon and icons.GetClassIcon(popup.class)
            popup.portrait:SetIcon(classIcon and classIcon.texture or 134400)
            if classIcon and texture then texture:SetTexCoord(unpack(classIcon.texCoord)) end
        end
    end

    local function PlayOverviewBrand(popup)
        local animation, frames = YUI.Animation, popup.brandFrames
        if not (animation and frames and frames[1]) then return end
        local lastStep = 0
        animation:Tween({ owner = popup, target = popup.brand, key = "character_stats.overview_brand",
            from = 0, to = 1, duration = .9, easing = "linear",
            onUpdate = function(progress)
                local step = floor(progress * 12 + .5)
                if step == lastStep then return end
                lastStep = step
                popup.brand:SetText(popup.brandPrefix .. (frames[step] or frames[0]))
            end,
        })
    end

    local function HideOverviewEquipmentTooltip(icon)
        if not (icon and GameTooltip and GameTooltip:IsOwned(icon)) then return end
        if Security and Security.HideTooltip then Security.HideTooltip(GameTooltip)
        else GameTooltip:Hide() end
    end

    local function ShowOverviewEquipmentTooltip(icon)
        local tooltip = GameTooltip
        if not (tooltip and tooltip.SetInventoryItem and icon.equipmentSlot) then return end
        tooltip:SetOwner(icon, "ANCHOR_TOP")
        local hasItem = tooltip:SetInventoryItem("player", icon.equipmentSlot)
        if IsPublic(hasItem) and hasItem then tooltip:Show()
        else HideOverviewEquipmentTooltip(icon) end
    end

    BuildOverview = function(module)
        local gui = YUI.GUI2
        local popup = gui:CreateFrame(UIParent, { name = "YUIStatsSpecializationOverview", hidden = true,
            width = OVERVIEW_WIDTH, height = 380, movable = true, drag = "LeftButton", clamped = true, mouse = true })
        popup:SetFrameStrata("DIALOG")
        popup:SetPoint("CENTER", UIParent, "CENTER")
        local shade = gui:CreateTexture(popup, "color.surface.sunken", "BORDER")
        shade:SetPoint("TOPLEFT", 1, -1)
        shade:SetPoint("BOTTOMRIGHT", -1, 1)
        shade:SetAlpha(.28)
        popup.portrait = gui:CreateIconSlot(popup, { size = PORTRAIT_SIZE, icon = 134400, variant = "bare", shape = "circle",
            border = "thin", animate = false })
        popup.portrait:EnableMouse(false)
        popup.subtitle = gui:CreateText(popup, "", 18, "color.text.primary", "LEFT")
        popup.subtitle.gui2ColorKey = nil
        popup.subtitle:SetWordWrap(true)
        popup.identity = gui:CreateText(popup, "", 12, "color.text.secondary", "LEFT")
        popup.identity:SetPoint("TOPLEFT", popup.subtitle, "BOTTOMLEFT", 0, -IDENTITY_GAP)
        popup.identity:SetWordWrap(false)
        popup.itemLevel = gui:CreateText(popup, "", 18, "color.text.heading", "RIGHT")
        popup.itemLevelLabel = gui:CreateText(popup, T("forever.overview.item_level"), 11, "color.text.secondary", "RIGHT")
        popup.itemLevelLabel:SetPoint("TOPRIGHT", popup.itemLevel, "BOTTOMRIGHT", 0, -1)
        popup.close = gui:CreateBareMicroIconButton(popup, { iconName = "x", size = 22, microIconSize = 12,
            colorKey = "color.text.secondary", tooltip = T("forever.overview_close"),
            onClick = function() popup:Hide() end })
        popup.close:SetPoint("TOPRIGHT", -3, -3)
        popup.equipment = gui:CreateFrame(popup, { hidden = true })
        popup.equipmentEntries, popup.equipmentIcons = {}, {}
        popup.talents = gui:CreateFrame(popup, { height = TALENT_HEIGHT })
        local talentDivider = gui:CreateTexture(popup.talents, "color.border.subtle", "ARTWORK")
        talentDivider:SetPoint("TOPLEFT"); talentDivider:SetPoint("TOPRIGHT"); talentDivider:SetHeight(1)
        popup.talentName = gui:CreateText(popup.talents, "", 13, "color.text.heading", "LEFT")
        popup.talentName:SetPoint("LEFT")
        popup.tabs, popup.forms, popup.rows, popup.headings = {}, {}, {}, {}
        for index = 1, 3 do
            local button = gui:CreateIconSlot(popup.talents, { size = TALENT_SIZE, icon = 134400, variant = "bare", shape = "circle",
                border = "thin", clicks = "LeftButtonUp", selectedBorderColor = { .945, .804, .439, 1 }, animate = false,
                onClick = function() SetOverviewSelection(module, popup, index, popup.bear) end })
            button:SetPoint("RIGHT", popup.talents, "RIGHT", -(3 - index) * (TALENT_SIZE + TALENT_GAP), 0)
            button:HookScript("OnEnter", function()
                if not GameTooltip or not button.overviewName then return end
                popup.hoveredTab = button
                GameTooltip:SetOwner(button, "ANCHOR_TOP")
                GameTooltip:ClearLines()
                GameTooltip:AddLine(button.overviewName)
                GameTooltip:Show()
            end)
            button:HookScript("OnLeave", function()
                if GameTooltip and GameTooltip:IsOwned(button) then GameTooltip:Hide() end
                popup.hoveredTab = nil
            end)
            popup.tabs[index] = button
        end
        for index, key in ipairs({ "cat", "bear" }) do
            local button = gui.Form:CreateButton(popup.talents, { text = T("forever.overview." .. key), width = 40, height = 20,
                onClick = function() SetOverviewSelection(module, popup, 2, key == "bear") end })
            button:SetPoint("LEFT", popup.talentName, "RIGHT", 5 + (index - 1) * 42, 0)
            popup.forms[index] = button
        end
        popup.scroll = gui:CreateScrollFrame(popup, { width = 390, height = 220, childWidth = 390, autoHide = true })
        popup.coreBackground = gui:CreatePanel(popup.scroll.child, { surface = "color.surface.sunken", border = false })
        popup.coreBackground:SetPoint("TOPLEFT")
        popup.coreBackground:SetAlpha(.44)
        local footerDivider = gui:CreateTexture(popup, "color.border.subtle", "ARTWORK")
        footerDivider:SetPoint("BOTTOMLEFT", INSET, FOOTER_HEIGHT)
        footerDivider:SetPoint("BOTTOMRIGHT", -INSET, FOOTER_HEIGHT)
        footerDivider:SetHeight(gui.mult or 1)
        local system = YUI.API.System
        local version = system and system.GetAddOnMetadata and PublicText(system.GetAddOnMetadata(addonName or YUI.AddonName or "YUI", "Version"))
        local functions = YUI.F
        local brand = functions and functions.BrandText or "YUI"
        if version and functions and functions.GetGradientSweepFrames then
            popup.brandFrames = functions:GetGradientSweepFrames(version, VERSION_START, VERSION_END, 255, 255, 247)
        end
        popup.brandPrefix = version and brand .. " " or brand
        popup.brandCaption = popup.brandPrefix .. (popup.brandFrames and popup.brandFrames[0] or version or "")
        popup.brand = gui:CreateText(popup, popup.brandCaption, 11, "color.text.secondary", "CENTER")
        popup.brand:SetPoint("BOTTOM", 0, 4)
        popup.RefreshPortrait = RefreshPortrait
        popup:SetScript("OnHide", function()
            popup:StopMovingOrSizing()
            if YUI.Event then YUI.Event:OffOwner(popup) end
            if popup.brandFrames then
                if YUI.Animation then YUI.Animation:StopOwner(popup, false) end
                popup.brand:SetText(popup.brandCaption)
            end
            if popup.hoveredTab and GameTooltip and GameTooltip:IsOwned(popup.hoveredTab) then GameTooltip:Hide() end
            if GameTooltip and GameTooltip:IsOwned(popup.close) then GameTooltip:Hide() end
            HideOverviewEquipmentTooltip(popup.hoveredEquipment)
            popup.hoveredEquipment = nil
            popup.hoveredTab = nil
            popup.speedLineValue, popup.layout = nil, nil
            if not module.statsFrame.speedLineValue then module:StopSpeedTicker() end
            if module.foreverHoveredLine and module.foreverHoveredLine.foreverOverview then Forever.HideTooltip(module) end
            for _, line in ipairs(popup.rows) do line.foreverRow, line.foreverContext = nil, nil end
        end)
        gui:EnableEscapeClose(popup, function() popup:Hide() end)
        if gui.WindowAppearance then
            gui.WindowAppearance:Register(popup, { role = "dialog", themeCorners = true,
                themeProvider = function() return "native" end })
            if gui.AddCornerLayer then gui:AddCornerLayer(popup, shade) end
        end
        module.foreverOverview = popup
        return popup
    end

    OpenOverview = function(module, context)
        local popup = module.foreverOverview or BuildOverview(module)
        local trees = Data.treePresets[context.class]
        popup.tree = Contains(trees, context.treePreset) or Contains(trees, TreeForPreset(context.preset.id)) or 1
        popup.bear, popup.class = context.feral == "bear" or context.preset.id == "bear", context.class
        popup.itemLevelDirty, popup.identityDirty, popup.layoutDirty, popup.equipmentDirty = true, true, true, true
        popup.scroll:SetVerticalScroll(0)
        popup:Show()
        RefreshPortrait(popup)
        PlayOverviewBrand(popup)
        if YUI.Event then
            YUI.Event:On("UNIT_PORTRAIT_UPDATE", "RefreshPortrait", popup, PLAYER)
            YUI.Event:On("UNIT_MODEL_CHANGED", "RefreshPortrait", popup, PLAYER)
            YUI.Event:On("PORTRAITS_UPDATED", "RefreshPortrait", popup)
        end
    end

    local function OverviewIdentity(popup, hooks)
        local class = popup.class
        local name = Unit.GetCharacterName and Unit.GetCharacterName("player")
        hooks.text(popup.subtitle, PublicText(name) or "—")
        local color = CLASS_TEXT[class]
        local native = not color and Unit.GetClassColor and Unit.GetClassColor(class)
        if color then popup.subtitle:SetTextColor(unpack(color))
        else popup.subtitle:SetTextColor(native and native.r or 1, native and native.g or 1, native and native.b or 1) end
        local token = Unit.GetRaceToken and Unit.GetRaceToken("player")
        local race = token and Unit.GetRaceInfoByFile(token)
        local className = Unit.UnitClass and PublicText(Unit.UnitClass("player")) or class
        local level = Unit.GetLevel and PublicNumber(Unit.GetLevel("player"))
        local identity = race and race.raceName and format(T("forever.overview.race_class"), race.raceName, className) or className
        hooks.text(popup.identity, level and format(T("forever.overview.level_identity"), level, identity) or identity)
        popup.identityDirty = false
    end

    local function OverviewTabs(popup, view, hooks)
        local core = YUI.Locale:Get("Core")
        local icons = YUI.API.Icons
        for index, button in ipairs(popup.tabs) do
            local preset = FindPreset(view.class, Data.treePresets[view.class][index])
            local key = "talent.configuration." .. view.class:lower() .. "." .. index
            button.overviewName = core[key] or T(preset.nameKey)
            button:SetIcon(icons and icons.GetForeverTalentTreeIcon and icons.GetForeverTalentTreeIcon(view.class, index) or 134400)
            button:SetSelected(popup.tree == index)
            button:SetAlpha(popup.tree == index and 1 or .68)
        end
        hooks.text(popup.talentName, popup.tabs[popup.tree].overviewName)
        local showForms = view.class == "DRUID" and popup.tree == 2
        for index, button in ipairs(popup.forms) do
            hooks.shown(button, showForms)
            button:SetSelected(index == (popup.bear and 2 or 1))
        end
    end

    local function ReadOverviewEquipmentStrip(popup)
        local item, entries = YUI.API.Item, popup.equipmentEntries
        local count = 0
        if item and item.GetInventoryItemTexture and PaperDoll.GetSlotDefinitions then
            for _, definition in ipairs(PaperDoll.GetSlotDefinitions()) do
                local slot = definition.slot.slotID
                local texture = item.GetInventoryItemTexture("player", slot)
                local kind = type(texture)
                if IsPublic(texture) and ((kind == "number" and texture > 0) or (kind == "string" and texture ~= "")) then
                    count = count + 1
                    local entry = entries[count] or {}
                    entry.slot, entry.texture = slot, texture
                    entry.quality = item.GetInventoryItemQuality and PublicNumber(item.GetInventoryItemQuality("player", slot))
                    entries[count] = entry
                end
            end
        end
        for index = #entries, count + 1, -1 do entries[index] = nil end
        popup.equipmentDirty = false
    end

    local function LayoutOverviewEquipment(popup, hooks, width, top)
        local refresh = popup.equipmentDirty
        if refresh then ReadOverviewEquipmentStrip(popup) end
        local entries, icons = popup.equipmentEntries, popup.equipmentIcons
        local count = #entries
        for index = count + 1, #icons do
            local icon = icons[index]
            icon.equipmentSlot = nil
            if popup.hoveredEquipment == icon then
                HideOverviewEquipmentTooltip(icon)
                popup.hoveredEquipment = nil
            end
            hooks.shown(icon, false)
        end
        hooks.shown(popup.equipment, count > 0)
        if count == 0 then return 0 end
        local gui = YUI.GUI2
        local perRow = math.max(1, math.min(count, floor((width + GEAR_GAP) / (GEAR_MIN + GEAR_GAP))))
        local size = math.min(GEAR_MAX, floor((width + GEAR_GAP) / perRow - GEAR_GAP))
        local appearance = { size = size, shape = GEAR_SHAPE, border = "contour", zoom = .03, materialTint = true }
        local iconWidth, iconHeight = gui:GetIconAppearanceSize(size, appearance.shape)
        local height = math.ceil(count / perRow) * (iconHeight + GEAR_GAP) - GEAR_GAP
        hooks.size(popup.equipment, width, height)
        PositionRegion(popup.equipment, "TOPLEFT", popup, "TOPLEFT", INSET, -top)
        for index, entry in ipairs(entries) do
            local icon = icons[index]
            if not icon then
                icon = gui:CreateIconSlot(popup.equipment, { size = size, shape = appearance.shape, border = appearance.border,
                    zoom = appearance.zoom, materialTint = true, variant = "bare", animate = false, icon = entry.texture })
                icon:EnableMouse(true)
                icon:SetScript("OnEnter", function(owner)
                    popup.hoveredEquipment = owner
                    ShowOverviewEquipmentTooltip(owner)
                end)
                icon:SetScript("OnLeave", function(owner)
                    HideOverviewEquipmentTooltip(owner)
                    if popup.hoveredEquipment == owner then popup.hoveredEquipment = nil end
                end)
                icon.equipmentTexture = entry.texture
                icon.equipmentShadow = gui:CreateShapeShadow(icon)
                icons[index] = icon
            end
            icon.equipmentSlot = entry.slot
            if icon.equipmentTexture ~= entry.texture then
                icon:SetIcon(entry.texture)
                icon.equipmentTexture = entry.texture
            end
            if icon.equipmentSize ~= size then
                if icon.equipmentSize then icon:SetIconAppearance(appearance) end
                gui:ApplyShapeShadow(icon.equipmentShadow, GEAR_SHADOW, { anchor = icon, width = iconWidth, height = iconHeight })
                icon.equipmentSize = size
            end
            if icon.equipmentQuality ~= entry.quality then
                local red, green, blue
                if entry.quality and YUI.API.Item.GetQualityColor then
                    red, green, blue = YUI.API.Item.GetQualityColor(entry.quality)
                    red, green, blue = PublicNumber(red), PublicNumber(green), PublicNumber(blue)
                end
                icon:SetIconBorderColor(red and green and blue and { red, green, blue, 1 } or nil)
                icon.equipmentQuality = entry.quality
            end
            local row = floor((index - 1) / perRow)
            local rowCount = math.min(perRow, count - row * perRow)
            local left = (width - rowCount * iconWidth - (rowCount - 1) * GEAR_GAP) / 2
            local x = left + ((index - 1) % perRow) * (iconWidth + GEAR_GAP)
            PositionRegion(icon, "TOPLEFT", popup.equipment, "TOPLEFT", x, -row * (iconHeight + GEAR_GAP))
            hooks.shown(icon, true)
        end
        local hovered = popup.hoveredEquipment
        if refresh and hovered and GameTooltip and GameTooltip:IsOwned(hovered) then ShowOverviewEquipmentTooltip(hovered) end
        return height
    end

    local function LayoutOverviewHeader(popup, hooks, width, font)
        hooks.font(popup.subtitle, font, 18, OVERVIEW_FONT_EFFECT)
        hooks.font(popup.identity, font, 12, OVERVIEW_FONT_EFFECT)
        popup.subtitle:SetWidth(math.max(1, width - 2 * INSET - 118))
        hooks.textWidth(popup.identity, math.max(1, width - 2 * INSET - 114))
        local identityHeight = popup.subtitle:GetStringHeight() + IDENTITY_GAP + popup.identity:GetStringHeight()
        local headerHeight = math.max(PORTRAIT_SIZE, identityHeight)
        PositionRegion(popup.portrait, "TOPLEFT", popup, "TOPLEFT", INSET,
            -HEADER_TOP - floor((headerHeight - PORTRAIT_SIZE) / 2 + .5))
        PositionRegion(popup.subtitle, "TOPLEFT", popup, "TOPLEFT", INSET + 54,
            -HEADER_TOP - floor((headerHeight - identityHeight) / 2 + .5))
        PositionRegion(popup.itemLevel, "TOPRIGHT", popup, "TOPRIGHT", -INSET - 9,
            -HEADER_TOP - floor((headerHeight - 30) / 2 + .5))
        local headerBottom = HEADER_TOP + headerHeight
        local equipmentHeight = LayoutOverviewEquipment(popup, hooks, width - 2 * INSET, headerBottom + 5)
        return headerBottom + 5 + (equipmentHeight > 0 and equipmentHeight + 5 or 0)
    end

    local function AcquireOverviewLine(module, popup, index)
        if popup.rows[index] then return popup.rows[index] end
        local gui = YUI.GUI2
        local line = gui:CreateFrame(popup.scroll.child, { mouse = true })
        line.label = gui:CreateText(line, "", 14, "color.text.primary", "LEFT")
        line.value = gui:CreateText(line, "", 14, "color.text.primary", "RIGHT")
        line.label:SetWordWrap(false); line.value:SetWordWrap(false)
        line.label.gui2ColorKey, line.value.gui2ColorKey = nil, nil
        line.foreverOverview = true
        line:SetScript("OnEnter", function() Forever.ShowTooltip(module, line) end)
        line:SetScript("OnLeave", function() Forever.HideTooltip(module) end)
        popup.rows[index] = line
        return line
    end

    local function OverviewIconAppearance(config, size)
        local gui = YUI.GUI2
        local appearance = gui.IconSkins:Resolve(GetIconSkin(config), ICON_PRODUCT)
        appearance.size = size
        appearance.width, appearance.height = gui:GetIconAppearanceSize(size, appearance.shape)
        return appearance
    end

    local function AcquireOverviewHeading(popup, index)
        if popup.headings[index] then return popup.headings[index] end
        local gui = YUI.GUI2
        local heading = gui:CreateFrame(popup.scroll.child, { height = 15 })
        heading.label = gui:CreateText(heading, "", 12, "color.text.secondary", "LEFT")
        heading.label:SetPoint("LEFT")
        local rule = gui:CreateTexture(heading, "color.border.subtle", "ARTWORK")
        rule:SetPoint("LEFT", heading.label, "RIGHT", 6, 0)
        rule:SetPoint("RIGHT")
        rule:SetHeight(gui.mult or 1)
        popup.headings[index] = heading
        return heading
    end

    local function PaintOverviewLayout(module, popup, view, hooks, screenWidth, screenHeight)
        local settings, scroll = module.settings, popup.scroll
        local font = hooks.fontPath(settings.font)
        local labelSize = math.max(11, math.min(settings.fontSize or 14, 16))
        local valueFont, valueSize, _, valueMonochrome = ValueTextStyle(settings, hooks, font)
        valueSize = math.max(11, math.min(valueSize, 16))
        local enlarge = Forever.GetOption(view.config, "enlargeCore")
        local coreSize = enlarge and floor(valueSize * 1.35 + .5) or valueSize
        local width = math.min(OVERVIEW_WIDTH, screenWidth > 100 and screenWidth - 32 or OVERVIEW_WIDTH)
        local scrollWidth = width - 2 * INSET
        local bodyWidth = scrollWidth
        local pitch = math.max(labelSize, valueSize) + ROW_GAP
        local corePitch = math.max(labelSize, coreSize) + ROW_GAP
        local talentsTop = LayoutOverviewHeader(popup, hooks, width, font)
        local bodyTop = talentsTop + TALENT_HEIGHT + ROW_GAP
        local maxHeight = screenHeight > 100 and screenHeight - 32 or 640
        local resident, basic, combat, defense, resistance = OverviewEntries(view)
        local layout = OverviewLayout(bodyWidth, pitch, corePitch, resident, basic, combat, defense, resistance)
        if bodyTop + FOOTER_HEIGHT + layout.height > maxHeight then
            bodyWidth = scrollWidth - SCROLL_GUTTER
            layout = OverviewLayout(bodyWidth, pitch, corePitch, resident, basic, combat, defense, resistance)
        end
        local height = math.min(bodyTop + FOOTER_HEIGHT + layout.height, maxHeight)
        popup.layout, popup.layoutDirty, popup.speedLineValue = layout, false, nil
        popup.screenWidth, popup.screenHeight = screenWidth, screenHeight
        OverviewTabs(popup, view, hooks)
        hooks.size(popup, width, height)
        hooks.size(popup.talents, width - 2 * INSET, TALENT_HEIGHT)
        PositionRegion(popup.talents, "TOPLEFT", popup, "TOPLEFT", INSET, -talentsTop)
        PositionRegion(scroll, "TOPLEFT", popup, "TOPLEFT", INSET, -bodyTop)
        hooks.size(scroll, scrollWidth, math.max(1, height - bodyTop - FOOTER_HEIGHT))
        hooks.size(scroll.child, bodyWidth, layout.height)
        hooks.size(popup.coreBackground, bodyWidth, math.max(1, layout.coreHeight))
        hooks.shown(popup.coreBackground, layout.coreHeight > 0)

        local gui = YUI.GUI2
        local iconLift = gui.mult or 1
        for index, placement in ipairs(layout.headings) do
            local heading = AcquireOverviewHeading(popup, index)
            hooks.text(heading.label, T(placement.key))
            hooks.size(heading, placement.width, 15)
            PositionRegion(heading, "TOPLEFT", scroll.child, "TOPLEFT", placement.x, -placement.y)
            hooks.shown(heading, true)
        end
        for index = #layout.headings + 1, #popup.headings do hooks.shown(popup.headings[index], false) end

        local regularIcon = gui.IconSkins and OverviewIconAppearance(view.config, 16)
        local compactIcon = gui.IconSkins and OverviewIconAppearance(view.config, 13)
        for index, row in ipairs(layout.rows) do
            local line = AcquireOverviewLine(module, popup, index)
            line.foreverRow, line.foreverContext = row, view
            local compact = row.compact
            local labelFontSize = compact and math.min(12, labelSize) or labelSize
            local numericSize = compact and math.min(12, valueSize) or row.core and coreSize or valueSize
            local appearance = row.def.icon and (compact and compactIcon or regularIcon)
            local iconGap = compact and 3 or 4
            local labelInset = appearance and appearance.width + iconGap or 0
            local valueWidth = compact and row.width or row.width * .49
            hooks.size(line, row.width, row.height)
            hooks.font(line.label, font, labelFontSize, OVERVIEW_FONT_EFFECT)
            hooks.font(line.value, valueFont, numericSize, OVERVIEW_FONT_EFFECT, valueMonochrome)
            local red, green, blue = Forever.GetColor(view.config, row.def.id)
            line.foreverCached = false
            hooks.color(line, settings.appearanceStyle, red, green, blue)
            hooks.text(line.label, T(row.shortKey))
            local labelWidth = math.max(1, row.width - labelInset - (compact and 0 or valueWidth + 4))
            local left = 0
            if compact then
                if not line.resistancePlate then
                    local plate = gui:CreateTexture(line, { layer = "BACKGROUND" })
                    plate:SetPoint("TOPLEFT", 0, -1)
                    plate:SetPoint("BOTTOMRIGHT", 0, 1)
                    if gui.InitTextureCorners then gui:InitTextureCorners(line, plate, { border = false }, "control") end
                    line.resistancePlate = plate
                end
                line.resistancePlate:SetColorTexture(red, green, blue, .075)
                labelWidth = math.min(labelWidth, math.ceil(line.label:GetStringWidth()) + 2)
                left = math.max(0, (row.width - labelInset - labelWidth) / 2)
            end
            if line.resistancePlate then hooks.shown(line.resistancePlate, compact == true) end
            hooks.textWidth(line.label, labelWidth)
            hooks.textWidth(line.value, valueWidth)
            line.value:SetJustifyH(compact and "CENTER" or "RIGHT")
            RenderIcon(line, row.def.icon, appearance, hooks)
            PositionRegion(line, "TOPLEFT", scroll.child, "TOPLEFT", row.x, -row.y)
            local labelY = compact and (numericSize + 3) / 2 or 0
            PositionRegion(line.label, "LEFT", line, "LEFT", left + labelInset, labelY)
            if compact then
                local titleHeight = math.max(labelFontSize, appearance and appearance.height or 0)
                PositionRegion(line.value, "CENTER", line, "CENTER", 0, -(titleHeight + 3) / 2)
            else PositionRegion(line.value, "RIGHT", line, "RIGHT", 0, 0) end
            if appearance then PositionRegion(line.foreverIcon, "RIGHT", line.label, "LEFT", -iconGap, iconLift) end
            if row.def.id == "movespeed" then popup.speedLineValue = line.value end
            hooks.shown(line, true)
        end
        for index = #layout.rows + 1, #popup.rows do
            local line = popup.rows[index]
            line.foreverRow, line.foreverContext = nil, nil
            hooks.shown(line, false)
        end
    end

    function Forever.UpdateOverview(module, hooks)
        if not Forever.OverviewShown(module) then return end
        local popup = module.foreverOverview
        if popup.identityDirty then OverviewIdentity(popup, hooks); popup.layoutDirty = true end
        if popup.itemLevelDirty then
            popup.itemLevelDirty = false
            local itemLevel = PaperDoll.ReadAverageItemLevel and PaperDoll.ReadAverageItemLevel("player")
            local equipped = itemLevel and itemLevel.equipped
            local public = PublicNumber(equipped)
            if public then hooks.text(popup.itemLevel, Forever.Format(public))
            elseif not IsPublic(equipped) then hooks.secretText(popup.itemLevel, "%.1f", 1, equipped)
            else hooks.text(popup.itemLevel, "—") end
        end
        local screenWidth, screenHeight = UIParent:GetWidth(), UIParent:GetHeight()
        if not InCombat() and (popup.layoutDirty or popup.screenWidth ~= screenWidth or popup.screenHeight ~= screenHeight) then
            if module.foreverHoveredLine and module.foreverHoveredLine.foreverOverview then Forever.HideTooltip(module) end
            PaintOverviewLayout(module, popup, OverviewView(popup, Forever.Resolve(module)), hooks, screenWidth, screenHeight)
        end
        if not popup.layout then return end
        for index, row in ipairs(popup.layout.rows) do
            if row.def.id ~= "movespeed" then
                local line = popup.rows[index]
                local text = line.value
                local display, _, mode, first, second = ReadStatDisplay(module, row.def, true)
                local cached = mode == "cached"
                if line.foreverCached ~= cached then
                    local r, g, b = Forever.GetColor(line.foreverContext.config, row.def.id)
                    hooks.color(line, module.settings.appearanceStyle, r, g, b, cached and CACHE_BRIGHTNESS)
                    line.foreverCached = cached
                end
                if not PaintStatText(hooks, text, row.def, mode, first, second, true) then hooks.text(text, display) end
            end
        end
    end
end

local function RenderFieldTable(module, context, parent, x, y, width, descriptors)
    local gui = YUI.GUI2
    width = math.max(320, math.min(width or 500, (parent:GetWidth() or 500) - x - 10))
    local showMeters = Forever.GetOption(context.config, "showMeters")
    local stacked = showMeters and width < 490
    local meterWidth = 84
    local meterSpace = showMeters and not stacked and meterWidth + 8 or 0
    local rowHeight, headerHeight = 30, 26
    local pitch = rowHeight + (stacked and 24 or 0)
    local container = gui:CreateFrame(parent, { width = width, height = headerHeight + #Data.definitions * pitch })
    container:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y)
    local modeWidth = math.min(160, math.max(110, math.floor((width - meterSpace) * .3)))
    local modeX, numberX = width - modeWidth - 94 - meterSpace, width - 86
    local meterX = numberX - meterSpace
    local colorX = modeX - 36
    local function Text(label, left, top, textWidth, color)
        local text = gui:CreateText(container, label, "font.size.md", color or "color.text.primary")
        text:SetPoint("TOPLEFT", container, "TOPLEFT", left, top)
        text:SetWidth(textWidth)
        text:SetJustifyH("LEFT")
        text:SetWordWrap(false)
        return text
    end
    Text(T("forever.field"), 0, 0, colorX - 8, "color.text.secondary")
    Text(T("forever.color"), colorX, 0, 36, "color.text.secondary")
    Text(T("forever.field_mode"), modeX, 0, modeWidth, "color.text.secondary")
    if showMeters and not stacked then Text(T("forever.meter_field"), meterX, 0, meterWidth, "color.text.secondary") end
    Text(T("forever.order"), numberX, 0, 86, "color.text.secondary")
    local controls, RefreshRows = {}, nil
    for _, descriptor in ipairs(descriptors) do
        local field = descriptor
        local id = field.id
        local row = gui:CreateFrame(container, { width = width, height = rowHeight })
        local name = gui:CreateText(row, field.label, "font.size.md", "color.text.primary")
        name.gui2ColorKey = nil
        name:SetPoint("LEFT", row, "LEFT", 0, 0)
        name:SetWidth(colorX - 8)
        name:SetJustifyH("LEFT")
        name:SetWordWrap(false)
        name:SetTextColor(Forever.GetLabelColor(module.settings, context.config, id))
        local color = gui.Form:CreateColorPicker(row, {
            type = "color", width = 24, height = 24, field = false, hasAlpha = false,
            tooltip = field.label, default = Data.byID[id].color, get = field.color.get,
            set = function(value)
                field.color.set(value)
                name:SetTextColor(Forever.GetLabelColor(module.settings, context.config, id))
            end,
        })
        color:SetPoint("LEFT", row, "LEFT", colorX, 0)
        local dropdown = gui.Form:CreateDropdown(row, {
            type = "dropdown", width = modeWidth, height = 24, options = field.options, get = field.get,
            tooltip = field.tooltip,
            set = function(value)
                field.set(value)
                RefreshRows()
            end,
        })
        dropdown:SetPoint("LEFT", row, "LEFT", modeX, 0)
        local number = gui:CreateText(row, "", "font.size.md", "color.text.secondary")
        number:SetPoint("LEFT", row, "LEFT", numberX, 0)
        number:SetWidth(28)
        number:SetJustifyH("CENTER")
        local up = gui.Form:CreateButton(row, { text = "↑", width = 24, height = 24,
            tooltip = T("forever.move_up"), onClick = function() Forever.MoveField(module, id, -1); RefreshRows() end })
        up:SetPoint("RIGHT", row, "RIGHT", -28, 0)
        local down = gui.Form:CreateButton(row, { text = "↓", width = 24, height = 24,
            tooltip = T("forever.move_down"), onClick = function() Forever.MoveField(module, id, 1); RefreshRows() end })
        down:SetPoint("RIGHT", row, "RIGHT", 0, 0)
        local meter, meterLabel
        local def = Data.byID[id]
        if showMeters and HasMeter(def) then
            local function ReadTarget() return Forever.Format(Forever.GetMeterTarget(context.config, def), def.percent) end
            meter = gui.Form:CreateEditBox(row, {
                width = meterWidth, height = 22, get = ReadTarget, tooltip = T("forever.meter_edit_hint"),
                onFocusLost = function(edit)
                    if Forever.EnsureSettings(module.settings) == context.config
                        and SetMeterTarget(context.config, def, edit:GetText()) then module:UpdateStatsPanel() end
                    edit:SetValue(ReadTarget(), true)
                end,
            })
            meter:SetScript("OnEnterPressed", function(edit) edit:ClearFocus() end)
            meter:SetScript("OnEscapePressed", function(edit)
                edit:SetValue(ReadTarget(), true)
                edit:ClearFocus()
            end)
            if stacked then
                meterLabel = gui:CreateText(row, T("forever.meter_field"), "font.size.sm", "color.text.secondary")
                meterLabel:SetPoint("LEFT", row, "BOTTOMLEFT", 0, -10)
                meter:SetPoint("LEFT", meterLabel, "RIGHT", 8, 0)
            else
                meter:SetPoint("LEFT", row, "LEFT", meterX, 0)
            end
        end
        controls[id] = { frame = row, label = name, color = color, mode = dropdown, number = number, up = up, down = down,
            meter = meter, meterLabel = meterLabel }
        if YUI.Settings and YUI.Settings.Search then YUI.Settings.Search:Bind(field, dropdown, name) end
    end
    function container:RefreshColors()
        for id, control in pairs(controls) do
            control.label:SetTextColor(Forever.GetLabelColor(module.settings, context.config, id))
        end
    end
    RefreshRows = function()
        local rows, count = OrderedFields(context), 0
        for _, row in ipairs(rows) do if row.mode == RESIDENT then count = count + 1 end end
        for index, row in ipairs(rows) do
            local control = controls[row.def.id]
            control.frame:ClearAllPoints()
            control.frame:SetPoint("TOPLEFT", container, "TOPLEFT", 0, -headerHeight - (index - 1) * pitch)
            control.number:SetText(row.mode == RESIDENT and tostring(index) or "—")
            control.up:SetDisabled(row.mode ~= RESIDENT or index == 1)
            control.down:SetDisabled(row.mode ~= RESIDENT or index == count)
            if control.meter then control.meter:SetShown(row.mode == RESIDENT) end
            if control.meterLabel then control.meterLabel:SetShown(row.mode == RESIDENT) end
        end
    end
    RefreshRows()
    container.foreverFieldControls = controls
    return width, container:GetHeight(), container
end

function Forever.GetOptions(module, feature, shared)
    local context = Forever.Resolve(module)
    if not context then return {} end
    local colorTable
    local function Refresh(rebuild)
        module:RefreshStatsSettings()
        if colorTable and colorTable:IsShown() then colorTable:RefreshColors() end
        if rebuild and feature and feature.RefreshCurrentModule then feature:RefreshCurrentModule() end
    end
    local function Divider(key)
        return { type = "divider", label = T(key), alignLeft = true, collapsible = true,
            collapseKey = "component.character_stats_panel.compact." .. key, collapsed = false }
    end
    local config = context.config
    local gui = YUI.GUI2
    local options = {}
    local function AddGrid(fields, hidden)
        for _, field in ipairs(fields) do
            if field.type ~= "checkbox" then
                field.layoutPreset = "inlineSelector"
                field.labelWidth, field.minLabelWidth = 112, 112
            end
        end
        options[#options + 1] = { type = "custom", hidden = hidden, retainedFields = fields, render = function(parent, x, y, width)
            local _, gridWidth, gridHeight = YUI.Settings:RenderAlignedFields(parent, {
                x = x, y = y, width = width, columns = 2, columnGap = 20, minColumnWidth = 266,
                labelPosition = "top", rowHeight = 30, rowGap = 8, valueGap = 8, fields = fields,
            })
            return gridWidth, gridHeight
        end }
    end
    local formats = {}
    for _, mode in ipairs(RESOURCE_MODES) do
        formats[#formats + 1] = { value = mode, text = T("forever.resource_format." .. mode) }
    end
    local function ResourceField(id)
        local key = RESOURCE_KEYS[id]
        return { type = "dropdown", label = T("forever.resource_display." .. id), options = formats,
            get = function() return ResourceMode(config, id) end,
            set = function(mode)
                if not RESOURCE_FORMATS[mode] then return end
                config[key] = mode ~= DEFAULT_RESOURCE_MODE and mode or nil
                module:UpdateStatsPanel()
            end }
    end
    local function IsCurrent() return module.settings and module.settings.forever == config end
    local basics = {
        { type = "checkbox", label = T("forever.panel_shown"), span = not standalone and "full" or nil,
            get = function() return module.settings.panelShown ~= false end,
            set = function(value)
                if not IsCurrent() then return end
                module:SetPanelShown(value == true)
            end },
        { type = "segmented", label = T("stats.settings.panel_orientation"),
            items = { { text = T("stats.option.vertical"), value = "VERTICAL" },
                { text = T("stats.option.horizontal"), value = "HORIZONTAL" } },
            get = function() return Forever.GetOption(config, "orientation") end,
            set = function(value) Forever.SetOption(config, "orientation", value); Refresh(true) end },
        Forever.PlaystyleField(config.selections, context, IsCurrent, function()
            if standalone and Forever.Sheet and Forever.Sheet.selections == config.selections then Forever.Sheet.RefreshPreset() end
            Refresh(true)
        end),
        ResourceField("hp"), ResourceField("mana"),
    }
    if standalone and Forever.Sheet then
        table.insert(basics, 1, { type = "checkbox", label = T("forever.sheet_enabled"),
            get = function() return Forever.GetOption(module.settings.forever, "sheetEnabled") end,
            set = function(value)
                if not IsCurrent() then return end
                Forever.SetOption(config, "sheetEnabled", value == true)
                Forever.Sheet.Apply(module.enabled and value == true and config.selections or nil)
            end })
    end
    AddGrid(basics)
    options[#options + 1] = { type = "row", gap = 12, rowGap = 8,
        children = {
            { type = "checkbox", label = T("forever.show_names"), width = 140,
                get = function() return Forever.GetOption(config, "showNames") end,
                set = function(value) Forever.SetOption(config, "showNames", value == true); Refresh(true) end },
            { type = "checkbox", label = T("common.show_icon"), width = 112,
                get = function() return Forever.GetOption(config, "showIcons") end,
                set = function(value) Forever.SetOption(config, "showIcons", value == true); Refresh(true) end },
            { type = "checkbox", label = T("forever.show_meters"), width = 135,
                get = function() return Forever.GetOption(config, "showMeters") end,
                set = function(value) Forever.SetOption(config, "showMeters", value == true); Refresh(true) end },
        } }
    if context.automatic and not context.known then
        options[#options + 1] = { type = "text", label = T("forever.auto_unknown"), colorKey = "color.state.warning" }
    end
    local function Setting(fields, kind, key, label, extra, target)
        local field = extra or {}
        field.type, field.label = kind, T(label)
        field.get = function()
            if target then return Forever.GetOption(target, key) end
            return module.settings[key]
        end
        field.set = function(value)
            if not module.settings or module.settings.forever ~= config then return end
            if target then Forever.SetOption(target, key, value) else module.settings[key] = value end
            if key == "rowGap" then Forever.SyncLegacyLayout(module.settings, config, true) end
            Refresh(field.rebuild == true)
        end
        fields[#fields + 1] = field
    end
    local styleFields = {}
    if gui.Form and gui.Form.CreateFontStyle then
        local function FontStyleField(label, key)
            return { type = "custom", label = T(label), fontStyleKey = key,
                render = function(parent, _, width) return gui.Form:CreateFontStyle(parent, { key = key, width = width }) end }
        end
        styleFields[1] = FontStyleField("forever.label_text", "character_stats:text")
        styleFields[2] = FontStyleField("forever.value_text", "character_stats:value")
    else
        Setting(styleFields, "dropdown", "font", "common.font", { options = shared.fontOptions })
        Setting(styleFields, "slider", "fontSize", "common.font_size", { min = 8, max = Forever.FONT_SIZE_MAX, step = 1 })
        Setting(styleFields, "dropdown", "fontEffect", "stats.settings.font_effect", { options = shared.fontEffectOptions })
    end
    Setting(styleFields, "dropdown", "appearanceStyle", "stats.settings.appearance_style", { options = shared.styleOptions })
    Setting(styleFields, "checkbox", "enlargeCore", "forever.enlarge_core", nil, config)
    local function IsVertical() return Forever.GetOption(config, "orientation") == "VERTICAL" end
    local function UsesValueGap() return IsVertical() and Forever.GetOption(config, "valueAlignment") == "LEFT" end
    Setting(styleFields, "dropdown", "valueAlignment", "forever.value_alignment", {
        options = { { value = "LEFT", text = T("stats.option.align_left") }, { value = "RIGHT", text = T("stats.option.align_right") } },
        hidden = function() return not IsVertical() end, rebuild = true,
    }, config)
    Setting(styleFields, "slider", "panelWidth", "stats.settings.panel_width",
        { min = MIN_PANEL_WIDTH, max = 400, step = 1, hidden = function() return not IsVertical() or UsesValueGap() end })
    Setting(styleFields, "slider", "valueColumnGap", "stats.settings.column_spacing",
        { min = 0, max = 60, step = 1,
            hidden = function() return not UsesValueGap() or not Forever.GetOption(config, "showNames") end }, config)
    Setting(styleFields, "slider", "rowGap", "stats.settings.row_spacing", { min = 0, max = 30, step = 1 }, config)
    Setting(styleFields, "slider", "columnSpacing", "stats.settings.column_spacing", { min = 0, max = 60, step = 1,
        hidden = IsVertical })
    Setting(styleFields, "slider", "meterYOffset", "forever.meter_y_offset", {
        min = -METER_Y_OFFSET_LIMIT, max = METER_Y_OFFSET_LIMIT, step = 1,
        tooltip = T("forever.meter_y_offset_hint"),
        hidden = function() return not Forever.GetOption(config, "showMeters") end,
    }, config)
    Setting(styleFields, "slider", "outOfCombatAlpha", "stats.settings.out_of_combat_alpha", { min = 0, max = 1, step = .05 })
    local function IconsHidden() return not Forever.GetOption(config, "showIcons") end
    if gui.IconSkins and gui.Form and gui.Form.CreateIconSkinControl then
        local iconFields = {
            { type = "custom", label = gui.IconSkins:Label("title", T("forever.icon_style")),
                render = function(parent, _, width)
                    return gui.Form:CreateIconSkinControl(parent, {
                        width = width, product = ICON_PRODUCT, builtinOnly = true,
                        getStyle = function() return GetIconSkin(config) end,
                        set = function(style)
                            if Forever.EnsureSettings(module.settings) ~= config then return end
                            SaveIconSkin(config, style)
                            Refresh()
                        end,
                    })
                end },
        }
        Setting(iconFields, "slider", "iconSize", "forever.icon_size", { min = 12, max = 40, step = 1 }, config)
        local iconDivider = Divider("forever.icon_style")
        iconDivider.hidden = IconsHidden
        options[#options + 1] = iconDivider
        AddGrid(iconFields, IconsHidden)
    end
    options[#options + 1] = Divider("forever.text_spacing")
    AddGrid(styleFields)
    options[#options + 1] = Divider("forever.fields")
    options[#options + 1] = { type = "button", label = T("forever.restore"), width = 170,
        onClick = function() context.profile.fields = {}; Forever.SaveProfile(context); Refresh(true) end }
    options[#options + 1] = { type = "text", label = T("forever.fields_hint"), colorKey = "color.text.secondary" }
    options[#options + 1] = { type = "text", label = T("forever.meter_edit_hint"), colorKey = "color.text.secondary",
        hidden = function() return not Forever.GetOption(config, "showMeters") end }
    local modeOptions = {
        { text = T("forever.resident"), value = RESIDENT },
        { text = T("forever.detail"), value = DETAIL },
        { text = T("forever.hidden"), value = HIDDEN },
    }
    local descriptors, retainedFields = {}, {}
    for _, definition in ipairs(Data.definitions) do
        local def = definition
        local color = { type = "color", id = def.id, label = T(def.nameKey),
            get = function()
                local r, g, b = Forever.GetColor(context.config, def.id)
                return { r, g, b, 1 }
            end,
            set = function(value) Forever.SetColor(module, def.id, value, context.config) end,
        }
        local field = { type = "dropdown", id = def.id, label = T(def.nameKey), color = color,
            tooltip = T(def.descriptionKey), options = modeOptions,
            get = function() return Forever.Mode(context, def.id) end,
            set = function(value)
                local fields = context.profile.fields
                if not FieldOverride(context, def.id) then fields[def.id] = {} end
                fields[def.id].mode = value
                Forever.SaveProfile(context)
                Refresh()
            end,
        }
        descriptors[#descriptors + 1] = field
        retainedFields[#retainedFields + 1] = color
        retainedFields[#retainedFields + 1] = field
    end
    options[#options + 1] = { type = "custom", retainedFields = retainedFields, render = function(parent, x, y, width)
        local tableWidth, tableHeight, widget = RenderFieldTable(module, context, parent, x, y, width, descriptors)
        colorTable = widget
        return tableWidth, tableHeight, widget
    end }
    return options
end
