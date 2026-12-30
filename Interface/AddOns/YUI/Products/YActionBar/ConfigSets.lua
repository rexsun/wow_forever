local YUI = _G.YUI
if not YUI or not YUI.YActionBar then return end

local YAB = YUI.YActionBar
local Client = assert(YAB.Client, "YActionBar client must load before shared runtime")
local ConfigSets = {}
YAB.ConfigSets = ConfigSets
local dormantPlacementsByProfile = setmetatable({}, { __mode = "k" })
ConfigSets.dormantConfigOverrides = {}

ConfigSets.PROVIDER_ID = "yactionbar"
ConfigSets.SCHEMA_VERSION = 8
ConfigSets.BASELINE_VERSION = 1
ConfigSets.DEFAULT_BUILTIN_ID = "classic-three-row"

local BAR_IDS = YAB.BAR_ORDER or {
    "main", "bar2", "bar3", "bar4", "bar5", "bar6", "bar7", "bar8",
}
local SPECIAL_BAR_IDS = YAB.SPECIAL_BAR_ORDER or {
    "pet", "stance", "possess", "extraAction", "zoneAbility", "vehicleExit",
}
local CLASS_BAR_IDS = YAB.ClassTools and YAB.ClassTools.ids or { "aspects", "totems", "mageTools" }
local ITEM_BAR_IDS = { "equipmentTools", "consumables" }
local SPECIAL_GROUP_ID = YAB.SPECIAL_GROUP_ID or "specialActionsGroup"

local SCOPE_ORDER = {
    "display",
    "layout",
    "appearance",
    "text",
    "global",
    "screenPosition",
}

local SCOPE_DEFINITIONS = {
    display = {
        labelKey = "config_sets.scope.display",
        label = "显示",
        defaultSelected = true,
    },
    layout = {
        labelKey = "config_sets.scope.layout",
        label = "布局",
        defaultSelected = true,
    },
    appearance = {
        labelKey = "config_sets.scope.appearance",
        label = "外观",
        defaultSelected = true,
    },
    text = {
        labelKey = "config_sets.scope.text",
        label = "文本",
        defaultSelected = true,
    },
    global = {
        labelKey = "config_sets.scope.global",
        label = "全局",
        defaultSelected = true,
    },
    screenPosition = {
        labelKey = "config_sets.scope.screen_positions",
        label = "屏幕位置",
        defaultSelected = true,
    },
}

local CONFIG_FIELDS = {
    display = {
        "enabled",
        "visibility",
        "hideEmptySlots",
        "showUnlearned",
        "showPetUtilities",
        "ammoThreshold",
        "showQuestItems",
        "showCampTools",
        "itemBarDisabled",
        "itemReminderRaidOnly",
        "hideClassEnhancements",
        "teamVisibility", "classToolsEnabled", "classToolsIndependent", "classToolsInitialized", "classToolsDetached", "mageScroll", "mageIntellect", "mageArmor", "classToolDisabled",
        "hideSkyriding",
    },
    layout = {
        "buttons",
        "rows",
        "size",
        "spacing",
        "alignment",
        "aspectOrder",
        "classToolOrder", "classToolSelected", "teamBlessings",
        "travelTextOffsetX", "travelTextOffsetY",
        "teamClassIconOffsetX", "teamClassIconOffsetY",
        "flyoutDirection",
        "itemFlyoutSize", "itemFlyoutLabelSize",
        "redLimit", "blueLimit", "rankOrder", "preferredItems",
        "mageArmorLeft", "mageArmorMiddle", "mageArmorRight", "mageManaGemCount",
    },
    appearance = {
        "skinId",
        "skinOptions",
        "skin",
        "aspectActiveStyle",
        "mageMissingBuffGlow",
        "iconZoom",
        "border",
        "borderColor",
        "background",
        "backgroundColor",
        "shadow",
        "shadowColor",
        "cooldownFade",
        "chargeRecoveryDisplay",
        "rangeMode",
        "showExperienceFoodBadge",
    },
    text = {
        "showHotkeys",
        "hotkeyColor",
        "hotkeySize",
        "hotkeyOffsetX",
        "hotkeyOffsetY",
        "showCounts",
        "countColor",
        "countSize",
        "countOffsetX",
        "countOffsetY",
        "showMacroNames",
        "macroNameColor",
        "macroNameSize",
        "macroNameOffsetX",
        "macroNameOffsetY",
        "cooldownTextColor",
        "cooldownTextSize",
        "cooldownTextOffsetX",
        "cooldownTextOffsetY",
        "showProfessionQuality",
        "professionQualitySize",
        "professionQualityOffsetX",
        "professionQualityOffsetY",
        "itemReminderFontSize",
        "specialText",
    },
}

for _, field in ipairs(YAB.TextStyle and YAB.TextStyle.fieldOrder or {}) do
    CONFIG_FIELDS.text[#CONFIG_FIELDS.text+1] = field
end

local SPECIAL_GROUP_FIELDS = {
    display = {
        "visibility",
        "hideSkyriding",
    },
    layout = {
        "size",
        "spacing",
        "growthDirection",
        "groupAlignment",
    },
    appearance = CONFIG_FIELDS.appearance,
    text = CONFIG_FIELDS.text,
}

local FIELD_SCOPE = {}
for scopeId, fields in pairs(CONFIG_FIELDS) do
    for _, field in ipairs(fields) do
        FIELD_SCOPE[field] = scopeId
    end
end
FIELD_SCOPE.growthDirection = "layout"
FIELD_SCOPE.groupAlignment = "layout"

local OPTIONAL_FIELDS = {
    skinId = true,
    skinOptions = true,
    backgroundColor = true,
    shadow = true,
    shadowColor = true,
    hotkeyColor = true,
    countColor = true,
    macroNameColor = true,
    cooldownTextColor = true,
    specialText = true,
}
for field in pairs(YAB.TextStyle and YAB.TextStyle.fields or {}) do OPTIONAL_FIELDS[field] = true end

local TEXT_COLOR_CAPABILITY = {
    skinId = "skin",
    skinOptions = "skin",
    hotkeyColor = "hotkeySize",
    countColor = "countSize",
    macroNameColor = "macroNameSize",
    cooldownTextColor = "cooldownTextSize",
}
for field, spec in pairs(YAB.TextStyle and YAB.TextStyle.fields or {}) do TEXT_COLOR_CAPABILITY[field] = spec.capability end

local function MakeSet(values)
    local result = {}
    for _, value in ipairs(values or {}) do
        result[value] = true
    end
    return result
end

local ITEM_BAR_ID_SET = MakeSet(ITEM_BAR_IDS)
local ITEM_BAR_LAYOUT_IDS = MakeSet({ "yactionbar.equipmentTools", "yactionbar.consumables" })
local ITEM_BAR_SETTING_FIELDS = MakeSet({
    "itemBarDisabled", "itemFlyoutSize", "itemFlyoutLabelSize", "itemReminderFontSize", "itemReminderRaidOnly",
    "redLimit", "blueLimit", "rankOrder", "preferredItems", "showExperienceFoodBadge", "hideClassEnhancements",
})
local CONSUMABLE_RANK_CATEGORIES = MakeSet({ "food", "potion", "elixir", "flask" })
if Client.id == "forever" then
    CONSUMABLE_RANK_CATEGORIES.drink = true
    CONSUMABLE_RANK_CATEGORIES.bandage = true
    CONSUMABLE_RANK_CATEGORIES.mainHand = true
    CONSUMABLE_RANK_CATEGORIES.offHand = true
end

local ALL_CONFIG_CAPABILITIES = {}
for _, fields in pairs(CONFIG_FIELDS) do
    for _, field in ipairs(fields) do
        ALL_CONFIG_CAPABILITIES[field] = true
    end
end

local SPECIAL_CAPABILITIES = {
    pet = MakeSet({
        "enabled", "visibility", "hideSkyriding", "hideEmptySlots",
        "buttons", "size", "spacing", "alignment", "rows",
        "skin", "iconZoom", "border", "borderColor", "background", "backgroundColor", "shadow", "shadowColor", "cooldownFade", "rangeMode",
        "showHotkeys", "hotkeySize", "hotkeyOffsetX", "hotkeyOffsetY",
        "cooldownTextSize", "cooldownTextOffsetX", "cooldownTextOffsetY",
    }),
    extraAction = MakeSet({
        "enabled", "visibility", "hideSkyriding",
        "size",
        "skin", "iconZoom", "border", "borderColor", "background", "backgroundColor", "shadow", "shadowColor", "cooldownFade", "rangeMode",
        "showHotkeys", "hotkeySize", "hotkeyOffsetX", "hotkeyOffsetY",
        "showCounts", "countSize", "countOffsetX", "countOffsetY",
        "cooldownTextOffsetX", "cooldownTextOffsetY",
    }),
    zoneAbility = MakeSet({
        "enabled", "visibility", "hideSkyriding",
        "size", "spacing",
        "skin", "iconZoom", "border", "borderColor", "background", "backgroundColor", "shadow", "shadowColor", "cooldownFade",
        "showCounts", "countSize", "countOffsetX", "countOffsetY",
    }),
    vehicleExit = MakeSet({
        "enabled", "visibility",
        "size",
        "skin", "border", "borderColor", "background", "backgroundColor", "shadow", "shadowColor",
    }),
}

local RETAIL_SPECIAL_CAPABILITIES = {
    stance = MakeSet({
        "enabled", "visibility", "hideSkyriding",
        "size", "spacing", "alignment", "rows",
        "skin", "iconZoom", "border", "borderColor", "background", "backgroundColor", "shadow", "shadowColor", "cooldownFade",
        "showHotkeys", "hotkeySize", "hotkeyOffsetX", "hotkeyOffsetY",
        "cooldownTextSize", "cooldownTextOffsetX", "cooldownTextOffsetY",
    }),
    extraAction = MakeSet({
        "enabled", "visibility", "hideSkyriding",
        "size",
        "skin", "iconZoom", "border", "borderColor", "background", "backgroundColor", "shadow", "shadowColor", "cooldownFade", "rangeMode",
        "showHotkeys", "hotkeySize", "hotkeyOffsetX", "hotkeyOffsetY",
        "showCounts", "countSize", "countOffsetX", "countOffsetY",
        "cooldownTextSize", "cooldownTextOffsetX", "cooldownTextOffsetY",
    }),
    zoneAbility = MakeSet({
        "enabled", "visibility", "hideSkyriding",
        "size", "spacing",
        "skin", "iconZoom", "border", "borderColor", "background", "backgroundColor", "shadow", "shadowColor", "cooldownFade",
        "showCounts", "countSize", "countOffsetX", "countOffsetY",
        "cooldownTextSize", "cooldownTextOffsetX", "cooldownTextOffsetY",
    }),
    vehicleExit = SPECIAL_CAPABILITIES.vehicleExit,
}

local SPECIAL_GROUP_CAPABILITIES = MakeSet({
    "chargeRecoveryDisplay",
    "visibility", "hideSkyriding",
    "size", "spacing", "growthDirection", "groupAlignment",
    "skin", "iconZoom", "border", "borderColor", "background", "backgroundColor", "shadow", "shadowColor", "cooldownFade", "rangeMode",
    "showHotkeys", "hotkeySize", "hotkeyOffsetX", "hotkeyOffsetY",
    "showCounts", "countSize", "countOffsetX", "countOffsetY",
    "showMacroNames", "macroNameSize", "macroNameOffsetX", "macroNameOffsetY",
    "cooldownTextSize", "cooldownTextOffsetX", "cooldownTextOffsetY",
})

for _, id in ipairs({ "extraAction", "zoneAbility" }) do
    SPECIAL_CAPABILITIES[id].chargeRecoveryDisplay = true
    RETAIL_SPECIAL_CAPABILITIES[id].chargeRecoveryDisplay = true
end

local VALID_VISIBILITY = MakeSet({
    "hidden", "always", "mouseover", "combat", "outOfCombat", "mounted", "unmounted",
})
local VALID_ALIGNMENT = MakeSet({ "left", "center", "right" })
local VALID_SKIN = MakeSet({ "square", "roundedSquare", "flatSquare", "flatRounded", "wideSquare", "wideRounded", "circle", "diamond" })
local VALID_EXTRA_SKIN = MakeSet({ "blizzard", "square", "roundedSquare", "flatSquare", "flatRounded", "wideSquare", "wideRounded", "circle", "diamond" })
local VALID_BORDER = MakeSet({ "none", "thin", "medium", "thick", "extraThick", "contour", "shade" })
local VALID_BACKGROUND = MakeSet({ "transparent", "black", "blizzard" })
local VALID_RANGE = MakeSet({ "none", "red" })
local VALID_PRESSED_EFFECT = MakeSet({ "darken", "innerGlow" })
local VALID_TOOLTIP_MODE = MakeSet({ "always", "outOfCombat" })
local VALID_GROUPING_MODE = MakeSet({ "independent", "all", "abilities" })
local VALID_BLIZZARD_ELEMENT_VISIBILITY = MakeSet({ "show", "hide" })
local VALID_GROWTH_DIRECTION = MakeSet({ "up", "down", "left", "right" })
local VALID_GROUP_ALIGNMENT = MakeSet({ "start", "center", "end" })
local VALID_ANCHOR_POINT = MakeSet({
    "TOPLEFT", "TOP", "TOPRIGHT",
    "LEFT", "CENTER", "RIGHT",
    "BOTTOMLEFT", "BOTTOM", "BOTTOMRIGHT",
})

local BOOLEAN_FIELDS = MakeSet({
    "enabled", "hideEmptySlots", "hideSkyriding", "cooldownFade", "shadow", "showUnlearned", "showPetUtilities", "showQuestItems", "showCampTools",
    "showHotkeys", "showCounts", "showMacroNames", "showProfessionQuality", "showExperienceFoodBadge", "hideClassEnhancements",
    "itemReminderRaidOnly",
    "classToolsEnabled", "classToolsIndependent", "classToolsInitialized", "classToolsDetached", "mageScroll", "mageIntellect", "mageArmor",
})

local NUMBER_LIMITS = {
    buttons = { 1, 12, true },
    rows = { 1, 12, true },
    size = { 24, 64, true },
    spacing = { -10, 12, true },
    iconZoom = { 0, 0.2, false },
    hotkeySize = { 8, 24, true },
    countSize = { 8, 24, true },
    macroNameSize = { 8, 24, true },
    cooldownTextSize = { 0, 32, true },
    hotkeyOffsetX = { -64, 64, true },
    hotkeyOffsetY = { -64, 64, true },
    countOffsetX = { -64, 64, true },
    countOffsetY = { -64, 64, true },
    travelTextOffsetX = { -64, 64, true },
    travelTextOffsetY = { -64, 64, true },
    teamClassIconOffsetX = { -64, 64, true },
    teamClassIconOffsetY = { -64, 64, true },
    macroNameOffsetX = { -64, 64, true },
    macroNameOffsetY = { -64, 64, true },
    cooldownTextOffsetX = { -64, 64, true },
    cooldownTextOffsetY = { -64, 64, true },
    professionQualitySize = { 8, 32, true },
    professionQualityOffsetX = { -16, 16, true },
    professionQualityOffsetY = { -16, 16, true },
}

local BAR_ID_SET = MakeSet(BAR_IDS)
local SPECIAL_BAR_ID_SET = MakeSet(SPECIAL_BAR_IDS)
local LAYOUT_ID_SET = {}
local LAYOUT_IDS = {}

local function AddLayoutId(id)
    local layoutId = "yactionbar." .. tostring(id)
    LAYOUT_ID_SET[layoutId] = true
    LAYOUT_IDS[#LAYOUT_IDS + 1] = layoutId
end

for _, id in ipairs(BAR_IDS) do AddLayoutId(id) end
for _, id in ipairs(SPECIAL_BAR_IDS) do AddLayoutId(id) end
AddLayoutId(SPECIAL_GROUP_ID)

local function CopyValue(value)
    if type(value) ~= "table" then return value end
    local result = {}
    for key, item in pairs(value) do
        result[key] = CopyValue(item)
    end
    return result
end

local function ValuesEqual(left, right)
    if type(left) ~= type(right) then return false end
    if type(left) ~= "table" then return left == right end
    for key, value in pairs(left) do
        if not ValuesEqual(value, right[key]) then return false end
    end
    for key in pairs(right) do
        if left[key] == nil then return false end
    end
    return true
end

local function Clamp(value, minimum, maximum, integer)
    value = tonumber(value)
    if value == nil then return nil end
    if integer then value = math.floor(value + 0.5) end
    if minimum and value < minimum then value = minimum end
    if maximum and value > maximum then value = maximum end
    return value
end

local function NormalizeColor(value)
    if type(value) ~= "table" then return nil end
    local result = {}
    for index = 1, 4 do
        local component = value[index]
        if component == nil then
            component = index == 1 and value.r
                or index == 2 and value.g
                or index == 3 and value.b
                or value.a
        end
        component = Clamp(component, 0, 1, false)
        if component == nil then
            component = index == 4 and 1 or 0
        end
        result[index] = component
    end
    return result
end

local function NormalizeScopeIds(scopeIds)
    local result = {}
    if type(scopeIds) == "string" then
        if SCOPE_DEFINITIONS[scopeIds] then result[scopeIds] = true end
    elseif type(scopeIds) == "table" then
        for key, value in pairs(scopeIds) do
            local scopeId = type(key) == "number" and value or key
            local selected = type(key) == "number" or value == true
            if selected and SCOPE_DEFINITIONS[scopeId] then
                result[scopeId] = true
            end
        end
    end
    if next(result) == nil then
        for _, scopeId in ipairs(SCOPE_ORDER) do
            result[scopeId] = true
        end
    end
    return result
end

local function ScopeIdsToArray(scopeSet)
    local result = {}
    for _, scopeId in ipairs(SCOPE_ORDER) do
        if scopeSet[scopeId] then result[#result + 1] = scopeId end
    end
    return result
end

local function IsInCombat()
    if YAB.Adapter and type(YAB.Adapter.InCombat) == "function" then
        return YAB.Adapter:InCombat() == true
    end
    return type(_G.InCombatLockdown) == "function" and _G.InCombatLockdown() == true or false
end

local function GetSpecialCapabilities(barId)
    if barId == "pet" then SPECIAL_CAPABILITIES.pet.hideEmptySlots = Client.petEmptySlots == true end
    if barId == "questItems" or barId == "aspects" or barId == "totems" or barId == "mageTools" or barId == "classTools"
        or (YAB.ClassTools and YAB.ClassTools:IsClassBar(barId)) then
        local rule = YAB.SpecialBars:GetRule(barId)
        return rule and rule.capabilities or {}
    end
    if Client.deterministicSpecialBars == true and RETAIL_SPECIAL_CAPABILITIES[barId] then
        return RETAIL_SPECIAL_CAPABILITIES[barId]
    end
    return SPECIAL_CAPABILITIES[barId] or ALL_CONFIG_CAPABILITIES
end

local function IsFieldSupported(kind, id, field)
    if field == "specialText" then
        if kind ~= "specialBars" or not SPECIAL_BAR_ID_SET[id]
            or (ITEM_BAR_ID_SET[id] and Client.itemBars ~= true) then return false end
        local style = YAB.TextStyle
        local specs = style and style.GetSpecialTexts and style:GetSpecialTexts(id)
        return type(specs) == "table" and #specs > 0
    end
    if kind == "specialBars" and ITEM_BAR_ID_SET[id] then
        local rule = Client.itemBars == true and YAB.SpecialBars:GetRule(id)
        return rule and rule.capabilities[TEXT_COLOR_CAPABILITY[field] or field] == true or false
    end
    if ITEM_BAR_SETTING_FIELDS[field] then return false end
    if field == "teamVisibility" then return Client.classBars == true and kind == "specialBars" and id == "paladinBlessings" end
    if field == "classToolsEnabled" then
        return Client.classBars == true and kind == "specialBars" and id ~= "paladinBlessings"
            and YAB.ClassTools and YAB.ClassTools:IsClassBar(id) == true
    end
    if field == "teamBlessings" or field == "teamClassIconOffsetX" or field == "teamClassIconOffsetY" then return Client.classBars == true and kind == "specialBars" and (id == "paladinTools" or id == "paladinBlessings") end
    if field == "classToolOrder" or field == "classToolDisabled" or field == "classToolSelected" then
        return Client.classBars == true and kind == "specialBars" and YAB.ClassTools and YAB.ClassTools:IsClassBar(id) == true
    end
    if field == "mageMissingBuffGlow" or field == "mageManaGemCount" then
        return Client.classBars == true and kind == "specialBars" and id == "mageTools"
    end
    if field == "flyoutDirection" then
        return kind == "specialBars" and ((Client.classBars == true and (id == "aspects" or id == "totems" or id == "mageTools" or id == "classTools" or YAB.ClassTools and YAB.ClassTools:IsClassBar(id)))
            or (Client.questItems == true and id == "questItems"))
    end
    if field == "showQuestItems" or field == "showCampTools" then return Client.questItems == true and kind == "specialBars" and id == "questItems" end
    if field == "aspectOrder" or field == "aspectActiveStyle" or field == "showPetUtilities" or field == "ammoThreshold" then
        return Client.classBars == true and kind == "specialBars" and id == "aspects"
    end
    local capabilityField = TEXT_COLOR_CAPABILITY[field] or field
    if kind == "bars" then return ALL_CONFIG_CAPABILITIES[capabilityField] == true end
    if kind == "specialBars" then
        local capabilities = GetSpecialCapabilities(id)
        return capabilities and capabilities[capabilityField] == true or false
    end
    if kind == "specialGrouping" then
        return SPECIAL_GROUP_CAPABILITIES[capabilityField] == true
    end
    return false
end

local function IsPortableFieldSupported(kind, id, field)
    if field == "specialText" or ITEM_BAR_SETTING_FIELDS[field]
        or (kind == "specialBars" and ITEM_BAR_ID_SET[id]) then
        return IsFieldSupported(kind, id, field)
    end
    if field == "teamVisibility" then return Client.classBars == true and kind == "specialBars" and id == "paladinBlessings" end
    if field == "classToolsEnabled" then return IsFieldSupported(kind, id, field) end
    if field == "teamBlessings" or field == "teamClassIconOffsetX" or field == "teamClassIconOffsetY" then return IsFieldSupported(kind, id, field) end
    if field == "classToolOrder" or field == "classToolDisabled" or field == "classToolSelected" then return IsFieldSupported(kind, id, field) end
    if field == "mageMissingBuffGlow" or field == "mageManaGemCount" then return IsFieldSupported(kind, id, field) end
    if field == "aspectOrder" or field == "aspectActiveStyle" or field == "showPetUtilities" or field == "ammoThreshold"
        or field == "flyoutDirection" or field == "showQuestItems" or field == "showCampTools" then
        return IsFieldSupported(kind, id, field)
    end
    local capabilityField = TEXT_COLOR_CAPABILITY[field] or field
    if kind == "bars" then return ALL_CONFIG_CAPABILITIES[capabilityField] == true end
    if kind == "specialBars" then
        return SPECIAL_BAR_ID_SET[id] == true
            and ALL_CONFIG_CAPABILITIES[capabilityField] == true
    end
    if kind == "specialGrouping" then
        return SPECIAL_GROUP_CAPABILITIES[capabilityField] == true
    end
    return false
end

function ConfigSets:NormalizeMageGlow(value)
    if type(value) ~= "table" then return nil, "expected glow options" end
    local defaults = YAB.Defaults.specialBars.mageTools and YAB.Defaults.specialBars.mageTools.mageMissingBuffGlow
    if not defaults then return nil, "mage glow unavailable" end
    local styles = { none = true, pixel = true, soft = true, button = true, autocast = true,
        proc = true, pulse = true, masque = true }
    local style = value.style or defaults.style
    if not styles[style] then return nil, "invalid glow style" end
    local result = { style = style }
    local limits = { size = { 0.25, 5 }, lines = { 1, 20 }, thickness = { 1, 20 }, length = { 4, 128 },
        speed = { 0, 4 }, alpha = { 0, 1 }, falloff = { 0, 1 }, offsetX = { -1, 1 }, offsetY = { -1, 1 } }
    for key, limit in pairs(limits) do
        local number = value[key]
        if number == nil then number = defaults[key] end
        if type(number) ~= "number" or number ~= number or number == math.huge or number == -math.huge then
            return nil, "invalid glow parameter " .. key
        end
        number = math.max(limit[1], math.min(limit[2], number))
        result[key] = (key == "lines" or key == "thickness" or key == "length") and math.floor(number) or number
    end
    local color = value.color or defaults.color
    if type(color) ~= "table" then return nil, "invalid glow color" end
    result.color = {}
    for index = 1, 4 do
        local number = color[index]
        if number == nil then number = defaults.color[index] end
        if type(number) ~= "number" or number ~= number or number == math.huge or number == -math.huge then
            return nil, "invalid glow color"
        end
        result.color[index] = math.max(0, math.min(1, number))
    end
    return result
end

local function IsNumberInRange(value, minimum, maximum)
    return type(value) == "number" and value >= minimum and value <= maximum
end

local RGBA_CHANNELS = { r = 1, g = 2, b = 3, a = 4 }

local function NormalizeSpecialTextColor(value)
    if type(value) ~= "table" then return nil end
    if value.mode == "class" then
        for key in pairs(value) do
            if key ~= "mode" and key ~= "alpha" then return nil end
        end
        if not IsNumberInRange(value.alpha, 0, 1) then return nil end
        return { mode = "class", alpha = value.alpha }
    end
    if value.mode ~= nil and value.mode ~= "custom" then return nil end

    local result = {}
    for key, channel in pairs(value) do
        if key ~= "mode" then
            local index = RGBA_CHANNELS[key] or key
            if not IsNumberInRange(index, 1, 4) or index % 1 ~= 0
                or not IsNumberInRange(channel, 0, 1) or result[index] ~= nil then return nil end
            result[index] = channel
        end
    end
    if result[1] == nil or result[2] == nil or result[3] == nil then return nil end
    result[4] = result[4] or 1
    return result
end

local function NormalizeSpecialText(value, barId, repair)
    if type(value) ~= "table" then return nil, "expected special text map" end
    local style = YAB.TextStyle
    local result = {}
    for id, overrides in pairs(value) do
        local spec = type(id) == "string" and style and style.GetSpecialText and style:GetSpecialText(barId, id)
        if not spec and not repair then return nil, "unregistered special text " .. tostring(id) end
        if type(overrides) ~= "table" and not repair then return nil, "expected special text overrides" end
        if spec and type(overrides) == "table" then
            local text = {}
            for attribute, setting in pairs(overrides) do
                local normalized
                local valid
                if attribute == "enabled" or attribute == "shadow" or attribute == "monochrome" then
                    valid = type(setting) == "boolean"
                elseif attribute == "font" then
                    valid = type(setting) == "string" and setting ~= "" and #setting <= 512
                elseif attribute == "outline" then
                    valid = setting == "NONE" or setting == "OUTLINE" or setting == "THICKOUTLINE"
                elseif attribute == "size" then
                    valid = IsNumberInRange(setting, spec.minSize or 8, spec.maxSize or 24)
                elseif attribute == "x" or attribute == "y" then
                    valid = IsNumberInRange(setting, -64, 64)
                elseif attribute == "color" then
                    normalized = NormalizeSpecialTextColor(setting)
                    valid = normalized ~= nil
                end
                if valid then text[attribute] = normalized or setting
                elseif not repair then return nil, "invalid special text " .. id .. "." .. tostring(attribute) end
            end
            if next(text) then result[id] = text end
        end
    end
    if next(result) then return result end
end

local function NormalizeRankEntries(category, entries)
    if not CONSUMABLE_RANK_CATEGORIES[category] or type(entries) ~= "table" then
        return nil, "invalid consumable rank category"
    end
    local length = #entries
    local order, seen, count = {}, {}, 0
    for index, itemId in pairs(entries) do
        if type(index) ~= "number" or index % 1 ~= 0 or index < 1 or index > length
            or type(itemId) ~= "number" or itemId % 1 ~= 0 or itemId <= 0 or seen[itemId] then
            return nil, "invalid consumable rank entry"
        end
        order[index], seen[itemId], count = itemId, true, count + 1
    end
    if count ~= length then return nil, "invalid consumable rank order" end
    return order
end

local function NormalizeConsumableRankOrder(value, repair)
    if type(value) ~= "table" then return nil, "invalid consumable rank order" end
    local result = {}
    for category, entries in pairs(value) do
        local order, err = NormalizeRankEntries(category, entries)
        if order then result[category] = order
        elseif not repair then return nil, err end
    end
    return result
end

function ConfigSets:NormalizeItemBarProfile(db, repair)
    if Client.itemBars ~= true then return db end
    if type(db) ~= "table" then return nil, "expected action bar configuration" end
    local specialBars = db.specialBars
    if specialBars == nil and not repair then
        specialBars = {}
        db.specialBars = specialBars
    end
    if type(specialBars) ~= "table" then
        if specialBars ~= nil and not repair then return nil, "specialBars: expected table" end
        return db
    end
    for _, id in ipairs(ITEM_BAR_IDS) do
        local config = specialBars[id]
        if config == nil and not repair then
            config = CopyValue(YAB.Defaults.specialBars[id])
            specialBars[id] = config
        end
        if config ~= nil and type(config) ~= "table" and not repair then
            return nil, "specialBars." .. id .. ": expected table"
        end
        if type(config) == "table" then
            local raidOnly = YAB.SpecialBars:NormalizeItemReminderRaidOnly(id, config.itemReminderRaidOnly)
            if not repair and config.itemReminderRaidOnly ~= nil and config.itemReminderRaidOnly ~= raidOnly then
                return nil, "specialBars." .. id .. ".itemReminderRaidOnly: expected boolean on equipmentTools"
            end
            config.itemReminderRaidOnly = raidOnly
            for field in pairs(YAB.SpecialBars.itemFlyoutLimits) do
                local value = config[field]
                local normalized = IsFieldSupported("specialBars", id, field)
                    and YAB.SpecialBars:NormalizeItemFlyoutSize(field, value) or nil
                if not repair and value ~= nil and value ~= normalized then
                    return nil, "specialBars." .. id .. "." .. field .. ": invalid flyout size"
                end
                if value ~= normalized then config[field] = normalized end
            end
        end
        if type(config) == "table" and config.specialText ~= nil then
            local text, err = NormalizeSpecialText(config.specialText, id, repair)
            if err and not repair then return nil, "specialBars." .. id .. ".specialText: " .. err end
            if not ValuesEqual(config.specialText, text) then config.specialText = text end
        end
        if not repair and type(config) == "table" then
            for _, field in ipairs({ "keepVisibleOnCooldown", "keepVisibleInInstance" }) do
                local value = config[field]
                if value ~= nil and type(value) ~= "boolean" then
                    return nil, "specialBars." .. id .. "." .. field .. ": expected boolean"
                end
                if value == nil then config[field] = true end
            end
        end
    end
    local consumables = specialBars.consumables
    if not repair and Client.id == "forever" and type(consumables) == "table" and consumables.showExperienceFoodBadge ~= nil
        and type(consumables.showExperienceFoodBadge) ~= "boolean" then
        return nil, "specialBars.consumables.showExperienceFoodBadge: expected boolean"
    end
    if Client.id == "forever" and type(consumables) == "table" and type(consumables.hideClassEnhancements) ~= "boolean" then
        if not repair and consumables.hideClassEnhancements ~= nil then
            return nil, "specialBars.consumables.hideClassEnhancements: expected boolean"
        end
        consumables.hideClassEnhancements = true
    end
    if type(consumables) == "table" and consumables.rankOrder ~= nil then
        local order, err = NormalizeConsumableRankOrder(consumables.rankOrder, repair)
        if err and not repair then return nil, "specialBars.consumables.rankOrder: " .. err end
        order = order or {}
        if not ValuesEqual(consumables.rankOrder, order) then consumables.rankOrder = order end
    end
    return db
end

local function NormalizeFieldValue(field, value, id)
    if YAB.SpecialBars.itemFlyoutLimits[field] then
        if value ~= YAB.SpecialBars:NormalizeItemFlyoutSize(field, value) then return nil, "invalid flyout size" end
        return value
    end
    if field == "specialText" then return NormalizeSpecialText(value, id) end
    if field == "itemBarDisabled" then
        if type(value) ~= "table" then return nil, "invalid item bar switches" end
        local result = {}
        for key, disabled in pairs(value) do
            if type(disabled) ~= "boolean" or not YAB.SpecialBars:IsItemBarButtonKey(id, key) then
                return nil, "invalid item bar switch"
            end
            if disabled or YAB.SpecialBars:IsItemBarButtonDefaultOff(key) then result[key] = disabled end
        end
        -- V2 switch maps saved before drink was added omit its default-off flag.
        if id == "consumables" and Client.id == "forever" and result.drink == nil then
            result.drink = true
        end
        return result
    end
    if field == "redLimit" or field == "blueLimit" then
        if value == 1 or value == 2 then return value end
        return nil, "invalid potion slot limit"
    end
    if field == "preferredItems" then
        if type(value) ~= "table" then return nil, "invalid consumable preferences" end
        local result = {}
        for key, itemID in pairs(value) do
            if not YAB.SpecialBars:IsConsumablePreference(key, itemID) then
                return nil, "invalid consumable preference"
            end
            result[key] = itemID
        end
        return result
    end
    if field == "rankOrder" then return NormalizeConsumableRankOrder(value) end
    if field == "teamVisibility" then
        if id == "paladinBlessings" and (value == "raid" or value == "group" or value == "always") then return value end
        return nil, "invalid blessing visibility"
    end
    if field == "teamBlessings" then
        if (id ~= "paladinTools" and id ~= "paladinBlessings") or type(value) ~= "table" then return nil, "invalid team blessings" end
        local result, classes = {}, {MAGE=true,HUNTER=true,SHAMAN=true,WARLOCK=true,ROGUE=true,PRIEST=true,PALADIN=true,DRUID=true,WARRIOR=true}
        for class, spell in pairs(value) do
            if not classes[class] or (spell ~= 25782 and spell ~= 25894 and spell ~= 25898) then return nil, "invalid team blessing assignment" end
            result[class] = spell
        end
        return result
    end
    if field == "classToolOrder" or field == "classToolDisabled" or field == "classToolSelected" then
        local valid = YAB.ClassTools and YAB.ClassTools.buttonKeys[id]
        if not valid or type(value) ~= "table" then return nil, "invalid class toolbar configuration" end
        local result, allowed, seen = {}, {}, {}
        for _, key in ipairs(valid) do allowed[key] = true end
        if id == "paladinTools" then allowed.teamBlessing = true end
        -- Older layouts offered both hands to every class. Validate the old
        -- item against the same supply list, but never apply it to the main hand.
        local retired = allowed.mainhandStone and not allowed.offhandStone and "offhandStone"
        if retired then allowed[retired] = true end
        if field == "classToolOrder" then
            for _, key in ipairs(value) do
                if not allowed[key] or seen[key] then return nil, "invalid class toolbar order" end
                seen[key] = true
                if key ~= retired then result[#result + 1] = key end
            end
        else
            for key, selection in pairs(value) do
                if not allowed[key] then return nil, "invalid class toolbar button" end
                if field == "classToolDisabled" then
                    if type(selection) ~= "boolean" then return nil, "invalid class toolbar switch" end
                elseif type(selection) ~= "number" or selection <= 0 or selection % 1 ~= 0 then return nil, "invalid class toolbar selection" end
                if field == "classToolSelected" and YAB.ClassToolData
                    and not YAB.ClassToolData:SupportsSelection(id, key == retired and "mainhandStone" or key, selection) then
                    return nil, "selection does not belong to the class toolbar button"
                end
                if key ~= retired then result[key] = selection end
            end
        end
        return result
    end
    if field == "mageMissingBuffGlow" then
        if id ~= "mageTools" then return nil, "mage glow belongs to mage tools" end
        return ConfigSets:NormalizeMageGlow(value)
    end
    if field == "mageArmorLeft" or field == "mageArmorMiddle" or field == "mageArmorRight" then
        if field ~= "mageArmorMiddle" and value == "auto" then return value end
        if value == "mage" or value == "ice" or value == "frost" then return value end
        return nil, "invalid mage armor"
    end
    if field == "skinOptions" then
        local skins = YUI.GUI2 and YUI.GUI2.IconSkins
        if skins then return skins:NormalizeOptions(value) end
        return nil, "icon skins unavailable"
    end
    if field == "skinId" then
        if type(value) == "string" and #value <= 80 and value:match("^[%w_-]+$") then return value end
        return nil, "invalid icon skin id"
    end
    if field == "aspectActiveStyle" then
        if value == "innerGlow" or value == "nativeIcon" or value == "dimOthers" then return value end
        return nil, "invalid aspect active style"
    end
    if field == "aspectOrder" then
        local config = YAB.Defaults.specialBars.aspects
        local count = config and #config.aspectOrder or 0
        if id ~= "aspects" or type(value) ~= "table" or #value ~= count or count == 0 then
            return nil, "expected aspect family order"
        end
        local result, seen = {}, {}
        for key, index in pairs(value) do
            if type(key) ~= "number" or key % 1 ~= 0 or key < 1 or key > count
                or type(index) ~= "number" or index % 1 ~= 0 or index < 1 or index > count or seen[index] then
                return nil, "expected unique aspect families"
            end
            result[key], seen[index] = index, true
        end
        return result
    end
    if field == "chargeRecoveryDisplay" then
        if value == "normal" or value == "hideSwipe"
            or value == "hideCountdown" or value == "hideBoth"
            or value == "hideEdge" or value == "hideEdgeAndCountdown"
            or value == "hideSwipeOnly" or value == "hideSwipeAndCountdown" then
            return value
        end
        return nil, "invalid charge recovery display"
    end
    if YAB.TextStyle and YAB.TextStyle.fields[field] then return YAB.TextStyle:Normalize(field,value) end
    if BOOLEAN_FIELDS[field] then
        if type(value) ~= "boolean" then return nil, "expected boolean" end
        return value
    end
    if field == "mageManaGemCount" then
        local count = tonumber(value)
        if not count or count ~= count then return nil, "expected number" end
        return YAB.ClassTools:GetManaGemCount({mageManaGemCount=count})
    end
    if field == "ammoThreshold" then
        local count = tonumber(value)
        if not count or count ~= count then return nil, "expected number" end
        return YAB.ClassTools:GetAmmoThreshold({ ammoThreshold = count })
    end
    local limits = NUMBER_LIMITS[field]
    if limits then
        local maximum = limits[2]
        if field == "buttons" and id == "pet" then maximum = 10 end
        local normalized = Clamp(value, limits[1], maximum, limits[3])
        if normalized == nil then return nil, "expected number" end
        return normalized
    end
    if OPTIONAL_FIELDS[field] or field == "borderColor" then
        if TEXT_COLOR_CAPABILITY[field] and type(value)=="table" and value.mode=="class" then
            local alpha=tonumber(value.alpha)
            if not alpha or alpha~=alpha or alpha<0 or alpha>1 then return nil,"expected alpha" end
            return {mode="class",alpha=alpha}
        end
        local color = NormalizeColor(value)
        if not color then return nil, "expected color" end
        return color
    end
    if field == "visibility" then
        if type(value) == "table" and YUI.Visibility then
            local valid, code = YUI.Visibility:ValidateBranches(value, { hover = true })
            if not valid then return nil, code end
            return YUI.Visibility:NormalizeBranches(value)
        end
        if VALID_VISIBILITY[value] then return value end
        return nil, "invalid visibility"
    end
    if field == "alignment" then
        if VALID_ALIGNMENT[value] then return value end
        return nil, "invalid alignment"
    end
    if field == "skin" then
        local values = id == "extraAction" and VALID_EXTRA_SKIN or VALID_SKIN
        if values[value] then return value end
        return nil, "invalid skin"
    end
    if field == "border" then
        if value == "soft" then value = "thin" end
        if VALID_BORDER[value] then return value end
        return nil, "invalid border"
    end
    if field == "background" then
        if VALID_BACKGROUND[value] then return value end
        return nil, "invalid background"
    end
    if field == "rangeMode" then
        if VALID_RANGE[value] then return value end
        return nil, "invalid range mode"
    end
    if field == "flyoutDirection" then
        if VALID_GROWTH_DIRECTION[value] or (ITEM_BAR_ID_SET[id] and value == "auto") then return value end
        return nil, "invalid flyout direction"
    end
    if field == "growthDirection" then
        if VALID_GROWTH_DIRECTION[value] then return value end
        return nil, "invalid growth direction"
    end
    if field == "groupAlignment" then
        if VALID_GROUP_ALIGNMENT[value] then return value end
        return nil, "invalid group alignment"
    end
    return nil, "unsupported field"
end

local function AddUnset(bucket, path)
    bucket.unset = bucket.unset or {}
    bucket.unset[#bucket.unset + 1] = path
end

local function CaptureConfigBucket(bucket, containerName, sourceTable, ids, scopeId, kind, supports)
    local fields = kind == "specialGrouping" and SPECIAL_GROUP_FIELDS[scopeId] or CONFIG_FIELDS[scopeId]
    supports = supports or IsFieldSupported
    if not fields then return end
    if kind == "specialGrouping" then
        local target = {}
        for _, field in ipairs(fields) do
            if supports(kind, SPECIAL_GROUP_ID, field) then
                local value = sourceTable and sourceTable[field]
                if value == nil then
                    if OPTIONAL_FIELDS[field] then AddUnset(bucket, "specialGrouping." .. field) end
                else
                    target[field] = CopyValue(value)
                end
            end
        end
        if next(target) ~= nil then bucket.specialGrouping = target end
        return
    end

    local container = {}
    for _, id in ipairs(ids or {}) do
        local source = sourceTable and sourceTable[id]
        if type(source) == "table" then
            local target = {}
            for _, field in ipairs(fields) do
                if supports(kind, id, field) then
                    local value = source[field]
                    if value == nil then
                        if OPTIONAL_FIELDS[field] then
                            AddUnset(bucket, containerName .. "." .. id .. "." .. field)
                        end
                    else
                        target[field] = CopyValue(value)
                    end
                end
            end
            if next(target) ~= nil then container[id] = target end
        end
    end
    if next(container) ~= nil then bucket[containerName] = container end
end

local function CaptureRegisteredPlacement(layout, layoutId)
    if not (layout and type(layout.GetPlacement) == "function") then return nil end
    local placement = layout:GetPlacement(layoutId)
    return type(placement) == "table" and CopyValue(placement) or nil
end

local function GetDormantPlacements(reset)
    local profile = YAB.GetProfile and YAB:GetProfile() or YAB:GetDB()
    local placements = dormantPlacementsByProfile[profile]
    if reset or not placements then
        placements = {}
        dormantPlacementsByProfile[profile] = placements
    end
    return placements
end

function ConfigSets:GetDormantPlacement(layoutId)
    return CopyValue(GetDormantPlacements()[layoutId])
end

function ConfigSets:ClearDormantPlacement(layoutId)
    GetDormantPlacements()[layoutId] = nil
end

local function CapturePlacement(layout, layoutId)
    local placement = CaptureRegisteredPlacement(layout, layoutId)
    if placement then return placement end
    placement = GetDormantPlacements()[layoutId]
    if not placement and ITEM_BAR_LAYOUT_IDS[layoutId] and layout and layout._private and layout._private.GetSavedPlacement then
        placement = layout._private.GetSavedPlacement(layoutId)
    end
    return type(placement) == "table" and CopyValue(placement) or nil
end

-- 只按客户端定义筛选，不依赖当前职业、启用状态或已创建的运行时框体。
local VISIBILITY_SHORTCUT_BAR_IDS = MakeSet(BAR_IDS)
VISIBILITY_SHORTCUT_BAR_IDS.pet = true
VISIBILITY_SHORTCUT_BAR_IDS.stance = true
if Client.questItems == true then VISIBILITY_SHORTCUT_BAR_IDS.questItems = true end
if Client.classBars == true then
    VISIBILITY_SHORTCUT_BAR_IDS.classTools = true
    for _, id in ipairs(CLASS_BAR_IDS) do VISIBILITY_SHORTCUT_BAR_IDS[id] = true end
end
if Client.itemBars == true then
    for _, id in ipairs(ITEM_BAR_IDS) do VISIBILITY_SHORTCUT_BAR_IDS[id] = true end
end

local function NormalizeVisibilityShortcutBars(mask, repair)
    if mask == nil then return {} end
    if type(mask) ~= "table" then
        if repair then return {} end
        return nil, "visibilityShortcutBars: expected table"
    end
    local result = {}
    for id, selected in pairs(mask) do
        if VISIBILITY_SHORTCUT_BAR_IDS[id] and selected == true then
            result[id] = true
        elseif not repair then
            return nil, "visibilityShortcutBars: invalid bar selection"
        end
    end
    return result
end

function ConfigSets:NormalizeVisibilityShortcutBars(mask)
    return NormalizeVisibilityShortcutBars(mask, true)
end

function ConfigSets:Capture(scopeIds, context)
    local db = YAB.GetDB and YAB:GetDB() or nil
    if type(db) ~= "table" then return nil, "missing-db" end
    local scopeSet = NormalizeScopeIds(scopeIds)
    local skins = YUI.GUI2 and YUI.GUI2.IconSkins
    if skins and scopeSet.appearance then
        -- 采集只迁移副本，避免改写导入事务已经记录的当前配置快照。
        db = CopyValue(db)
        for _, container in ipairs({ db.bars or {}, db.specialBars or {} }) do
            for _, config in pairs(container) do skins:NormalizeSettings(config, "Flare") end
        end
        if db.specialGrouping and db.specialGrouping.config then skins:NormalizeSettings(db.specialGrouping.config, "Flare") end
    end
    local data = {}

    for _, scopeId in ipairs({ "display", "layout", "appearance", "text" }) do
        if scopeSet[scopeId] then
            local bucket = {}
            CaptureConfigBucket(bucket, "bars", db.bars, BAR_IDS, scopeId, "bars")
            CaptureConfigBucket(bucket, "specialBars", db.specialBars, SPECIAL_BAR_IDS, scopeId, "specialBars")
            CaptureConfigBucket(
                bucket,
                nil,
                db.specialGrouping and db.specialGrouping.config,
                nil,
                scopeId,
                "specialGrouping"
            )
            data[scopeId] = bucket
        end
    end

    if scopeSet.global then
        data.global = {
            appearance = {
                pressedEffect = db.appearance and db.appearance.pressedEffect == "innerGlow" and "innerGlow" or "darken",
                assistedHighlight = not db.appearance or db.appearance.assistedHighlight ~= false,
                showActionState = not db.appearance or db.appearance.showActionState ~= false,
            },
            interaction = {
                tooltipMode = db.interaction and db.interaction.tooltipMode == "outOfCombat" and "outOfCombat" or "always",
                formPagingSpecs = CopyValue(db.interaction and db.interaction.formPagingSpecs or {}),
                visibilityShortcutBars = self:NormalizeVisibilityShortcutBars(
                    db.interaction and db.interaction.visibilityShortcutBars
                ),
            },
            specialGrouping = {
                mode = YAB.NormalizeSpecialGroupingMode
                    and YAB:NormalizeSpecialGroupingMode(db.specialGrouping and db.specialGrouping.mode)
                    or (db.specialGrouping and db.specialGrouping.mode)
                    or "independent",
            },
        }
        if Client.rankUpgrade == true then
            data.global.interaction.autoAddSpells = not db.interaction or db.interaction.autoAddSpells ~= false
            data.global.interaction.autoRankUpgrade = not db.interaction or db.interaction.autoRankUpgrade ~= false
        end
    end

    if scopeSet.screenPosition then
        local layout = YUI.Layout
        if not (layout and type(layout.GetPlacement) == "function") then
            return nil, "screen-position-unavailable"
        end
        local placements = {}
        for _, layoutId in ipairs(LAYOUT_IDS) do
            local placement = CapturePlacement(layout, layoutId)
            if placement then placements[layoutId] = placement end
        end
        if next(placements) == nil and #ScopeIdsToArray(scopeSet) == 1 then
            return nil, "screen-position-unavailable"
        end
        data.screenPosition = { placements = placements }
    end

    return data
end

local function ValidateKeys(source, allowed, path)
    if type(source) ~= "table" then return false, path .. ": expected table" end
    for key in pairs(source) do
        if not allowed[key] then
            return false, path .. ": unsupported key " .. tostring(key)
        end
    end
    return true
end

local function IsRetiredCampField(kind, id, field, scopeId)
    return kind == "specialBars" and id == "questItems" and field == "campAlwaysShow" and scopeId == "display"
end

local function NormalizeConfigContainer(source, scopeId, kind, supports)
    if type(source) ~= "table" then return nil, "expected table" end
    supports = supports or IsFieldSupported
    local ids = kind == "bars" and BAR_ID_SET or SPECIAL_BAR_ID_SET
    local result = {}
    for id, fields in pairs(source) do
        if not ids[id] then return nil, "unsupported " .. kind .. " id " .. tostring(id) end
        if type(fields) ~= "table" then return nil, kind .. "." .. tostring(id) .. ": expected table" end
        local target = {}
        for field, value in pairs(fields) do
            if IsRetiredCampField(kind, id, field, scopeId) then
                if type(value) ~= "boolean" then return nil, "invalid retired camp setting" end
            else
                if FIELD_SCOPE[field] ~= scopeId or not supports(kind, id, field) then
                    return nil, kind .. "." .. tostring(id) .. ": unsupported field " .. tostring(field)
                end
                local normalized, err = NormalizeFieldValue(field, value, id)
                if err then return nil, kind .. "." .. tostring(id) .. "." .. tostring(field) .. ": " .. err end
                target[field] = normalized
            end
        end
        result[id] = target
    end
    return result
end

local function NormalizeSpecialGroupConfig(source, scopeId, supports)
    if type(source) ~= "table" then return nil, "expected table" end
    supports = supports or IsFieldSupported
    local result = {}
    for field, value in pairs(source) do
        if FIELD_SCOPE[field] ~= scopeId or not supports("specialGrouping", SPECIAL_GROUP_ID, field) then
            return nil, "specialGrouping: unsupported field " .. tostring(field)
        end
        local normalized, err = NormalizeFieldValue(field, value, SPECIAL_GROUP_ID)
        if err then return nil, "specialGrouping." .. tostring(field) .. ": " .. err end
        result[field] = normalized
    end
    return result
end

local function ValidateUnsetPath(path, scopeId, supports)
    supports = supports or IsFieldSupported
    if type(path) ~= "string" then return false end
    local container, id, field = path:match("^(bars)%.([%w_]+)%.([%w_]+)$")
    if not container then
        container, id, field = path:match("^(specialBars)%.([%w_]+)%.([%w_]+)$")
    end
    if container then
        local ids = container == "bars" and BAR_ID_SET or SPECIAL_BAR_ID_SET
        return ids[id] == true
            and OPTIONAL_FIELDS[field] == true
            and FIELD_SCOPE[field] == scopeId
            and supports(container, id, field)
    end
    field = path:match("^specialGrouping%.([%w_]+)$")
    return OPTIONAL_FIELDS[field] == true
        and FIELD_SCOPE[field] == scopeId
        and supports("specialGrouping", SPECIAL_GROUP_ID, field)
end

local function NormalizeUnset(source, scopeId, supports)
    if source == nil then return nil end
    if type(source) ~= "table" then return nil, "unset: expected array" end
    local length = #source
    local count = 0
    for key in pairs(source) do
        if type(key) ~= "number"
            or key < 1
            or key > length
            or key ~= math.floor(key) then
            return nil, "unset: expected dense array"
        end
        count = count + 1
    end
    if count ~= length then return nil, "unset: expected dense array" end
    local result = {}
    local seen = {}
    for index, path in ipairs(source) do
        if not ValidateUnsetPath(path, scopeId, supports) then
            return nil, "unset: unsupported path " .. tostring(path)
        end
        if not seen[path] then
            result[#result + 1] = path
            seen[path] = true
        end
    end
    return result
end

local function NormalizeConfigScopeBucket(source, scopeId, supports)
    local ok, err = ValidateKeys(source, {
        bars = true,
        specialBars = true,
        specialGrouping = true,
        unset = true,
    }, scopeId)
    if not ok then return nil, err end
    local result = {}
    if source.bars ~= nil then
        result.bars, err = NormalizeConfigContainer(source.bars, scopeId, "bars", supports)
        if not result.bars then return nil, err end
    end
    if source.specialBars ~= nil then
        result.specialBars, err = NormalizeConfigContainer(source.specialBars, scopeId, "specialBars", supports)
        if not result.specialBars then return nil, err end
    end
    if source.specialGrouping ~= nil then
        result.specialGrouping, err = NormalizeSpecialGroupConfig(source.specialGrouping, scopeId, supports)
        if not result.specialGrouping then return nil, err end
    end
    if source.unset ~= nil then
        result.unset, err = NormalizeUnset(source.unset, scopeId, supports)
        if not result.unset then return nil, err end
    end
    return result
end

local function NormalizeFormPagingSpecs(source)
    if source == nil then return {} end
    if type(source) ~= "table" then return nil, "formPagingSpecs: expected table" end
    local result, count = {}, 0
    for key, value in pairs(source) do
        local class, id
        if type(key) == "string" then class, id = key:match("^([A-Z]+):([1-9]%d*)$") end
        if not class or not (" WARRIOR PALADIN HUNTER ROGUE PRIEST DEATHKNIGHT SHAMAN MAGE WARLOCK MONK DRUID DEMONHUNTER EVOKER "):find(" " .. class .. " ", 1, true)
            or #key > 48 or not tonumber(id) or type(value) ~= "boolean" then
            return nil, "formPagingSpecs: invalid specialization"
        end
        count = count + 1
        if count > 128 then return nil, "formPagingSpecs: too many specializations" end
        if value == false then result[key] = false end
    end
    return result
end
ConfigSets.NormalizeFormPagingSpecs = function(_, source) return NormalizeFormPagingSpecs(source) end

local function NormalizeGlobalBucket(source)
    local ok, err = ValidateKeys(source, {
        appearance = true,
        interaction = true,
        blizzardUI = true,
        specialGrouping = true,
    }, "global")
    if not ok then return nil, err end
    local result = {}
    if source.appearance ~= nil then
        ok, err = ValidateKeys(source.appearance, { pressedEffect = true, assistedHighlight = true, showActionState = true }, "global.appearance")
        if not ok then return nil, err end
        local value = source.appearance.pressedEffect
        if not VALID_PRESSED_EFFECT[value] then return nil, "global.appearance.pressedEffect: invalid value" end
        local highlight = source.appearance.assistedHighlight
        if highlight ~= nil and type(highlight) ~= "boolean" then
            return nil, "global.appearance.assistedHighlight: invalid value"
        end
        local showActionState = source.appearance.showActionState
        if showActionState ~= nil and type(showActionState) ~= "boolean" then
            return nil, "global.appearance.showActionState: invalid value"
        end
        result.appearance = { pressedEffect = value, assistedHighlight = highlight ~= false, showActionState = showActionState ~= false }
    end
    if source.interaction ~= nil then
        ok, err = ValidateKeys(source.interaction, {
            tooltipMode = true, autoAddSpells = true, autoRankUpgrade = true,
            prowlPaging = true, formPagingSpecs = true, visibilityShortcutBars = true,
        }, "global.interaction")
        if not ok then return nil, err end
        local value = source.interaction.tooltipMode
        if not VALID_TOOLTIP_MODE[value] then return nil, "global.interaction.tooltipMode: invalid value" end
        result.interaction = { tooltipMode = value }
        -- Accept the preview build's profile field, but never import it into account preferences.
        local prowl = source.interaction.prowlPaging
        if prowl ~= nil and type(prowl) ~= "boolean" then return nil, "global.interaction.prowlPaging: invalid value" end
        local mask, maskError = NormalizeFormPagingSpecs(source.interaction.formPagingSpecs)
        if not mask then return nil, maskError end
        result.interaction.formPagingSpecs = mask
        mask, maskError = NormalizeVisibilityShortcutBars(source.interaction.visibilityShortcutBars)
        if not mask then return nil, maskError end
        result.interaction.visibilityShortcutBars = mask
        local addSpells = source.interaction.autoAddSpells
        if addSpells ~= nil and type(addSpells) ~= "boolean" then
            return nil, "global.interaction.autoAddSpells: invalid value"
        end
        local upgrade = source.interaction.autoRankUpgrade
        if upgrade ~= nil and type(upgrade) ~= "boolean" then
            return nil, "global.interaction.autoRankUpgrade: invalid value"
        end
        if Client.rankUpgrade == true then
            result.interaction.autoAddSpells = addSpells ~= false
            result.interaction.autoRankUpgrade = upgrade
        end
    end
    if source.blizzardUI ~= nil then
        ok, err = ValidateKeys(source.blizzardUI, {
            statusTrackingBars = true,
            microMenu = true,
            bagsBar = true,
        }, "global.blizzardUI")
        if not ok then return nil, err end
        for key, value in pairs(source.blizzardUI) do
            if not VALID_BLIZZARD_ELEMENT_VISIBILITY[value] then
                return nil, "global.blizzardUI." .. key .. ": invalid value"
            end
        end
    end
    if source.specialGrouping ~= nil then
        ok, err = ValidateKeys(source.specialGrouping, { mode = true }, "global.specialGrouping")
        if not ok then return nil, err end
        local value = source.specialGrouping.mode
        if not VALID_GROUPING_MODE[value] then return nil, "global.specialGrouping.mode: invalid value" end
        result.specialGrouping = { mode = value }
    end
    return result
end

local function NormalizePlacement(source, path)
    if type(source) ~= "table" then return nil, path .. ": expected table" end
    local ok, err = ValidateKeys(source, {
        version = true,
        anchor = true,
        offset = true,
        fallback = true,
    }, path)
    if not ok then return nil, err end
    if type(source.anchor) ~= "table" or type(source.offset) ~= "table" then
        return nil, path .. ": missing anchor or offset"
    end
    ok, err = ValidateKeys(source.anchor, {
        point = true,
        relative = true,
        relativePoint = true,
    }, path .. ".anchor")
    if not ok then return nil, err end
    ok, err = ValidateKeys(source.offset, { x = true, y = true }, path .. ".offset")
    if not ok then return nil, err end
    local point = source.anchor.point
    local relativePoint = source.anchor.relativePoint
    local relative = source.anchor.relative
    if not VALID_ANCHOR_POINT[point] or not VALID_ANCHOR_POINT[relativePoint] then
        return nil, path .. ": invalid anchor point"
    end
    if type(relative) ~= "string" or relative == "" or #relative > 128 then
        return nil, path .. ": invalid relative frame"
    end
    local x = tonumber(source.offset.x)
    local y = tonumber(source.offset.y)
    if x == nil or y == nil then return nil, path .. ": invalid offset" end
    local roundedX = x >= 0 and math.floor(x + 0.5) or math.ceil(x - 0.5)
    local roundedY = y >= 0 and math.floor(y + 0.5) or math.ceil(y - 0.5)
    local result = {
        version = tonumber(source.version) or 2,
        anchor = {
            point = point,
            relative = relative,
            relativePoint = relativePoint,
        },
        offset = {
            x = roundedX,
            y = roundedY,
        },
    }
    if source.fallback ~= nil then
        result.fallback, err = NormalizePlacement(source.fallback, path .. ".fallback")
        if not result.fallback then return nil, err end
    end
    return result
end

local function NormalizeScreenPositionBucket(source)
    local ok, err = ValidateKeys(source, { placements = true }, "screenPosition")
    if not ok then return nil, err end
    if type(source.placements) ~= "table" then return nil, "screenPosition.placements: expected table" end
    local placements = {}
    for layoutId, placement in pairs(source.placements) do
        if not LAYOUT_ID_SET[layoutId] then
            return nil, "screenPosition.placements: unsupported id " .. tostring(layoutId)
        end
        placements[layoutId], err = NormalizePlacement(placement, "screenPosition.placements." .. layoutId)
        if not placements[layoutId] then return nil, err end
    end
    return { placements = placements }
end

function ConfigSets:Normalize(data, scopeIds, context)
    if type(data) ~= "table" then return nil, "invalid-data" end
    local scopeSet = NormalizeScopeIds(scopeIds)
    local normalized = {}
    for scopeId, bucket in pairs(data) do
        if not SCOPE_DEFINITIONS[scopeId] or not scopeSet[scopeId] then
            return nil, "unsupported-scope:" .. tostring(scopeId)
        end
        if type(bucket) ~= "table" then return nil, "invalid-scope:" .. tostring(scopeId) end
        local value, err
        if CONFIG_FIELDS[scopeId] then
            value, err = NormalizeConfigScopeBucket(bucket, scopeId)
        elseif scopeId == "global" then
            value, err = NormalizeGlobalBucket(bucket)
        elseif scopeId == "screenPosition" then
            value, err = NormalizeScreenPositionBucket(bucket)
        end
        if not value then return nil, err or ("invalid-scope:" .. tostring(scopeId)) end
        normalized[scopeId] = value
    end
    return normalized
end

local function NormalizeLegacyPortable(data, scopeIds)
    if type(data) ~= "table" then return nil, "invalid-data" end
    local scopeSet = NormalizeScopeIds(scopeIds)
    local normalized = {}
    for scopeId, bucket in pairs(data) do
        if not SCOPE_DEFINITIONS[scopeId] or not scopeSet[scopeId] then
            return nil, "unsupported-scope:" .. tostring(scopeId)
        end
        if type(bucket) ~= "table" then return nil, "invalid-scope:" .. tostring(scopeId) end
        local value, err
        if CONFIG_FIELDS[scopeId] then
            value, err = NormalizeConfigScopeBucket(
                bucket,
                scopeId,
                IsPortableFieldSupported
            )
        elseif scopeId == "global" then
            value, err = NormalizeGlobalBucket(bucket)
        elseif scopeId == "screenPosition" then
            value, err = NormalizeScreenPositionBucket(bucket)
        end
        if not value then return nil, err or ("invalid-scope:" .. tostring(scopeId)) end
        normalized[scopeId] = value
    end
    return normalized
end

local function FrozenPlacement(config)
    local layout = config and config.layout or nil
    return {
        version = 2,
        anchor = {
            point = layout and layout.point or "CENTER",
            relative = "UIParent",
            relativePoint = layout and layout.relativePoint
                or layout and layout.point
                or "CENTER",
        },
        offset = {
            x = layout and layout.x or 0,
            y = layout and layout.y or 0,
        },
    }
end

local function BuildBaseline(supports, defaults, defaultPlacements)
    defaults = defaults or YAB.Defaults or {}
    -- Special text styles inherit from their live registration when absent.
    local function SupportsBaseline(kind, id, field)
        return field ~= "specialText" and supports(kind, id, field)
    end
    local data = {}
    for _, scopeId in ipairs({ "display", "layout", "appearance", "text" }) do
        local bucket = {}
        CaptureConfigBucket(
            bucket,
            "bars",
            defaults.bars,
            BAR_IDS,
            scopeId,
            "bars",
            SupportsBaseline
        )
        CaptureConfigBucket(
            bucket,
            "specialBars",
            defaults.specialBars,
            SPECIAL_BAR_IDS,
            scopeId,
            "specialBars",
            SupportsBaseline
        )
        CaptureConfigBucket(
            bucket,
            nil,
            defaults.specialGrouping and defaults.specialGrouping.config,
            nil,
            scopeId,
            "specialGrouping",
            SupportsBaseline
        )
        data[scopeId] = bucket
    end
    data.global = {
        appearance = {
            pressedEffect = defaults.appearance
                and defaults.appearance.pressedEffect
                or "darken",
            assistedHighlight = not defaults.appearance or defaults.appearance.assistedHighlight ~= false,
            showActionState = not defaults.appearance or defaults.appearance.showActionState ~= false,
        },
        interaction = {
            tooltipMode = defaults.interaction
                and defaults.interaction.tooltipMode
                or "always",
            formPagingSpecs = CopyValue(defaults.interaction and defaults.interaction.formPagingSpecs or {}),
            visibilityShortcutBars = ConfigSets:NormalizeVisibilityShortcutBars(
                defaults.interaction and defaults.interaction.visibilityShortcutBars
            ),
        },
        specialGrouping = {
            mode = defaults.specialGrouping and defaults.specialGrouping.mode or "independent",
        },
    }
    local placements = {}
    for _, id in ipairs(BAR_IDS) do
        local layoutId = "yactionbar." .. id
        placements[layoutId] = CopyValue(defaultPlacements and defaultPlacements[layoutId])
            or FrozenPlacement(defaults.bars and defaults.bars[id])
    end
    for _, id in ipairs(SPECIAL_BAR_IDS) do
        local layoutId = "yactionbar." .. id
        placements[layoutId] = CopyValue(defaultPlacements and defaultPlacements[layoutId])
            or FrozenPlacement(defaults.specialBars and defaults.specialBars[id])
    end
    local groupLayoutId = "yactionbar." .. SPECIAL_GROUP_ID
    placements[groupLayoutId] = CopyValue(defaultPlacements and defaultPlacements[groupLayoutId])
        or FrozenPlacement({
            layout = {
                point = "CENTER",
                relativePoint = "CENTER",
                x = 0,
                y = -180,
            },
        })
    data.screenPosition = { placements = placements }
    return data
end

local function HashFeed(hash, value)
    value = tostring(value)
    for index = 1, #value do
        hash = (hash * 33 + value:byte(index)) % 4294967291
    end
    return hash
end

local function HashValue(hash, value)
    local valueType = type(value)
    hash = HashFeed(hash, valueType)
    if valueType ~= "table" then return HashFeed(hash, value) end
    local keys = {}
    for key in pairs(value) do keys[#keys + 1] = key end
    table.sort(keys, function(left, right)
        local leftType, rightType = type(left), type(right)
        if leftType ~= rightType then return leftType < rightType end
        return left < right
    end)
    for _, key in ipairs(keys) do
        hash = HashValue(hash, key)
        hash = HashValue(hash, value[key])
    end
    return HashFeed(hash, "end")
end

local schemaBaselineDefaults = YAB.ConfigSetBaselineDefaultsV1 or YAB.Defaults
local FROZEN_BASELINE = BuildBaseline(function(kind, id, field)
    -- Optional appearance fields added after baseline V1 do not change its hash.
    return field ~= "backgroundColor" and field ~= "shadow" and field ~= "shadowColor"
        and field ~= "skinId" and field ~= "skinOptions"
        and field ~= "chargeRecoveryDisplay"
        and not (YAB.TextStyle and YAB.TextStyle.fields[field])
        and IsPortableFieldSupported(kind, id, field)
end, schemaBaselineDefaults)
-- Adding an optional client-specific bar must not change existing sparse hashes.
local optionalBarIds = { "questItems", "classTools" }
for _, id in ipairs(CLASS_BAR_IDS) do
    optionalBarIds[#optionalBarIds + 1] = id
end
for _, id in ipairs(ITEM_BAR_IDS) do optionalBarIds[#optionalBarIds + 1] = id end
for _, id in ipairs(optionalBarIds) do
    for _, scopeId in ipairs({ "display", "layout", "appearance", "text" }) do
        if FROZEN_BASELINE[scopeId].specialBars then FROZEN_BASELINE[scopeId].specialBars[id] = nil end
    end
    FROZEN_BASELINE.screenPosition.placements["yactionbar." .. id] = nil
end
-- Keep the V1 signature stable; missing optional highlight settings mean enabled.
FROZEN_BASELINE.global.appearance.assistedHighlight = nil
FROZEN_BASELINE.global.appearance.showActionState = nil
FROZEN_BASELINE.global.interaction.formPagingSpecs = nil
FROZEN_BASELINE.global.interaction.visibilityShortcutBars = nil
local runtimeBaselineDefaults = schemaBaselineDefaults
if Client.questItems == true or Client.classBars == true or Client.itemBars == true then
    runtimeBaselineDefaults = CopyValue(schemaBaselineDefaults)
    for _, id in ipairs(optionalBarIds) do
        local config = YAB.Defaults.specialBars[id]
        if config then runtimeBaselineDefaults.specialBars[id] = CopyValue(config) end
    end
end
local RUNTIME_BASELINE = BuildBaseline(IsFieldSupported, runtimeBaselineDefaults)
for _, config in pairs(RUNTIME_BASELINE.appearance.bars or {}) do
    config.chargeRecoveryDisplay = "hideSwipeOnly"
end
for _, id in ipairs({ "extraAction", "zoneAbility" }) do
    local config = RUNTIME_BASELINE.appearance.specialBars and RUNTIME_BASELINE.appearance.specialBars[id]
    if config then config.chargeRecoveryDisplay = "hideSwipeOnly" end
end
if RUNTIME_BASELINE.appearance.specialGrouping then
    RUNTIME_BASELINE.appearance.specialGrouping.chargeRecoveryDisplay = "hideSwipeOnly"
end
local CURRENT_DEFAULT_SNAPSHOT = BuildBaseline(
    function(kind, id, field)
        if kind == "specialBars" and (id == "classTools" or id == "questItems" or YAB.ClassTools and YAB.ClassTools:IsClassBar(id)) then
            return IsFieldSupported(kind, id, field)
        end
        return IsPortableFieldSupported(kind, id, field)
    end,
    YAB.Defaults,
    YAB.DefaultPlacements
)
local ITEM_BAR_DEFAULT_PLACEMENTS = {}
for layoutId in pairs(ITEM_BAR_LAYOUT_IDS) do
    ITEM_BAR_DEFAULT_PLACEMENTS[layoutId] = CURRENT_DEFAULT_SNAPSHOT.screenPosition.placements[layoutId]
    CURRENT_DEFAULT_SNAPSHOT.screenPosition.placements[layoutId] = nil
end
local blessingAppearance = CURRENT_DEFAULT_SNAPSHOT.appearance.specialBars
    and CURRENT_DEFAULT_SNAPSHOT.appearance.specialBars.paladinBlessings
local iconSkins = YUI.GUI2 and YUI.GUI2.IconSkins
if blessingAppearance and iconSkins then iconSkins:NormalizeSettings(blessingAppearance, "Flare") end
YAB.ConfigSetBaselineDefaultsV1 = nil
ConfigSets.BASELINE_SIGNATURE = string.format("%08x", HashValue(5381, FROZEN_BASELINE))
ConfigSets.EXPECTED_BASELINE_SIGNATURE = "7e1c8478"

local UNSET_MARKER_KEY = "unset"

local function IsUnsetMarker(value)
    if type(value) ~= "table" or value[UNSET_MARKER_KEY] ~= true then return false end
    for key in pairs(value) do
        if key ~= UNSET_MARKER_KEY then return false end
    end
    return true
end

local function NewUnsetMarker()
    return { [UNSET_MARKER_KEY] = true }
end

local function ParseConfigPath(path)
    local container, id, field = path:match("^(bars)%.([%w_]+)%.([%w_]+)$")
    if not container then
        container, id, field = path:match("^(specialBars)%.([%w_]+)%.([%w_]+)$")
    end
    if container then return container, id, field end
    field = path:match("^specialGrouping%.([%w_]+)$")
    if field then return "specialGrouping", SPECIAL_GROUP_ID, field end
    return nil
end

local function GetConfigPathValue(bucket, path)
    local container, id, field = ParseConfigPath(path)
    if not container then return nil end
    if container == "specialGrouping" then
        return bucket.specialGrouping and bucket.specialGrouping[field]
    end
    return bucket[container]
        and bucket[container][id]
        and bucket[container][id][field]
end

local function GetSparseBaselineValue(scopeId, path)
    local container, id = ParseConfigPath(path)
    local baseline = container == "specialBars" and ITEM_BAR_ID_SET[id] and RUNTIME_BASELINE or FROZEN_BASELINE
    return GetConfigPathValue(baseline[scopeId], path)
end

-- Only a payload using the new bars needs the newer profile module format.
-- The caller owns the export copy and can omit defaults without touching saved variables.
function ConfigSets:PrepareItemBarExport(payload)
    local profile = payload.data[YAB.STORAGE_KEY]
    local bars = type(profile) == "table" and profile.specialBars
    local usesItemBars = false
    for _, id in ipairs(ITEM_BAR_IDS) do
        local config = type(bars) == "table" and bars[id]
        if config then
            if ValuesEqual(config, YAB.Defaults.specialBars[id]) then
                bars[id] = nil
            else
                usesItemBars = true
            end
        end
        if payload.layoutPresent["yactionbar." .. id] then usesItemBars = true end
    end
    local provider = payload.configSets and payload.configSets.providers[ConfigSets.PROVIDER_ID]
    for _, set in ipairs(provider and provider.sets or {}) do
        for scopeId, values in pairs(set.data) do
            for path, value in pairs(values) do
                local _, id = ParseConfigPath(path)
                if ITEM_BAR_ID_SET[id] then return 2 end
                if scopeId == "screenPosition" and ITEM_BAR_LAYOUT_IDS[path] then
                    local default = ITEM_BAR_DEFAULT_PLACEMENTS[path]
                    if not ValuesEqual(value, NormalizePlacement(default, path)) then return 2 end
                end
            end
        end
    end
    if usesItemBars then return 2 end
    for layoutId in pairs(ITEM_BAR_LAYOUT_IDS) do
        payload.layoutPresent[layoutId] = nil
        for _, set in ipairs(provider and provider.sets or {}) do
            if set.data.screenPosition then set.data.screenPosition[layoutId] = nil end
        end
    end
    return 1
end

local function NormalizeSparseConfigBucket(source, scopeId)
    if type(source) ~= "table" then return nil, "expected table" end
    local result = {}
    for path, value in pairs(source) do
        if type(path) ~= "string" then return nil, "invalid sparse path" end
        local container, id, field = ParseConfigPath(path)
        if IsRetiredCampField(container, id, field, scopeId) then
            if type(value) ~= "boolean" then return nil, "invalid retired camp setting" end
        else
            if not container
                or FIELD_SCOPE[field] ~= scopeId
                or not IsPortableFieldSupported(container, id, field) then
                return nil, "unsupported sparse path " .. tostring(path)
            end
            local baseline = GetSparseBaselineValue(scopeId, path)
            if type(value) == "table" and value[UNSET_MARKER_KEY] ~= nil and not IsUnsetMarker(value) then
                return nil, "invalid unset marker " .. tostring(path)
            end
            if IsUnsetMarker(value) then
                if not OPTIONAL_FIELDS[field] then
                    return nil, "unsupported unset path " .. tostring(path)
                end
                if baseline ~= nil then result[path] = NewUnsetMarker() end
            else
                local normalized, err = NormalizeFieldValue(field, value, id)
                if err then return nil, tostring(path) .. ": " .. err end
                if not ValuesEqual(normalized, baseline) then result[path] = normalized end
            end
        end
    end
    if scopeId == "layout" then
        if source["specialBars.mageTools.mageArmorLeft"] == "mage"
            and source["specialBars.mageTools.mageArmorMiddle"] == "ice"
            and source["specialBars.mageTools.mageArmorRight"] == "frost" then
            result["specialBars.mageTools.mageArmorLeft"], result["specialBars.mageTools.mageArmorRight"] = "auto", "mage"
        end
        result["specialBars.mageTools.mageArmorMiddle"] = nil
    end
    if Client.classBars == true then
        if scopeId == "display" then
            local disabled = result["specialBars.paladinTools.classToolDisabled"]
            if result["specialBars.paladinBlessings.enabled"] == nil and type(disabled) == "table"
                and type(disabled.teamBlessing) == "boolean" then
                result["specialBars.paladinBlessings.enabled"] = not disabled.teamBlessing
            end
        elseif scopeId == "layout" then
            for _, field in ipairs({ "teamBlessings", "teamClassIconOffsetX", "teamClassIconOffsetY" }) do
                local target = "specialBars.paladinBlessings." .. field
                if result[target] == nil then
                    result[target] = CopyValue(result["specialBars.paladinTools." .. field])
                end
            end
        end
    end
    return result
end

local GLOBAL_PATHS = {
    ["appearance.pressedEffect"] = true,
    ["appearance.assistedHighlight"] = true,
    ["appearance.showActionState"] = true,
    ["interaction.tooltipMode"] = true,
    ["interaction.formPagingSpecs"] = true,
    ["interaction.visibilityShortcutBars"] = true,
    ["specialGrouping.mode"] = true,
}
if Client.rankUpgrade == true then
    GLOBAL_PATHS["interaction.autoAddSpells"] = true
    GLOBAL_PATHS["interaction.autoRankUpgrade"] = true
end

local function GetGlobalPathValue(bucket, path)
    local section, field = path:match("^([%w_]+)%.([%w_]+)$")
    if section and bucket[section] then
        local value = bucket[section][field]
        if value == nil and Client.rankUpgrade == true
            and (path == "interaction.autoAddSpells" or path == "interaction.autoRankUpgrade") then return true end
        if value == nil and path == "appearance.assistedHighlight" then return true end
        if value == nil and path == "appearance.showActionState" then return true end
        if value == nil and (path == "interaction.formPagingSpecs" or path == "interaction.visibilityShortcutBars") then
            return {}
        end
        return value
    end
end

local function NormalizeSparseGlobalBucket(source)
    if type(source) ~= "table" then return nil, "expected table" end
    local result = {}
    for path, value in pairs(source) do
        local legacyProwl = path == "interaction.prowlPaging"
        if not GLOBAL_PATHS[path] and not legacyProwl then return nil, "unsupported global path " .. tostring(path) end
        if path == "interaction.formPagingSpecs" then
            local err
            value, err = NormalizeFormPagingSpecs(value)
            if not value then return nil, err end
        elseif path == "interaction.visibilityShortcutBars" then
            local err
            value, err = NormalizeVisibilityShortcutBars(value)
            if not value then return nil, err end
        end
        local valid = path == "appearance.pressedEffect" and VALID_PRESSED_EFFECT[value]
            or path == "interaction.formPagingSpecs" and type(value) == "table"
            or path == "interaction.visibilityShortcutBars" and type(value) == "table"
            or path == "interaction.tooltipMode" and VALID_TOOLTIP_MODE[value]
            or path == "specialGrouping.mode" and VALID_GROUPING_MODE[value]
            or path == "interaction.autoAddSpells" and type(value) == "boolean"
            or path == "interaction.autoRankUpgrade" and type(value) == "boolean"
            or legacyProwl and type(value) == "boolean"
            or path == "appearance.assistedHighlight" and type(value) == "boolean"
            or path == "appearance.showActionState" and type(value) == "boolean"
        if not valid then return nil, "invalid global value " .. tostring(path) end
        if not legacyProwl and not ValuesEqual(value, GetGlobalPathValue(FROZEN_BASELINE.global, path)) then result[path] = value end
    end
    return result
end

local function NormalizeSparseScreenPositionBucket(source)
    if type(source) ~= "table" then return nil, "expected table" end
    local result = {}
    for layoutId, placement in pairs(source) do
        if not LAYOUT_ID_SET[layoutId] then
            return nil, "unsupported screen position id " .. tostring(layoutId)
        end
        local normalized, err = NormalizePlacement(
            placement,
            "screenPosition." .. tostring(layoutId)
        )
        if not normalized then return nil, err end
        local baseline = FROZEN_BASELINE.screenPosition.placements[layoutId]
        if not ValuesEqual(normalized, baseline) then result[layoutId] = normalized end
    end
    return result
end

function ConfigSets:NormalizeSparse(data, scopeIds)
    if self.BASELINE_SIGNATURE ~= self.EXPECTED_BASELINE_SIGNATURE then
        return nil, "baseline-schema-mismatch"
    end
    if type(data) ~= "table" then return nil, "invalid-data" end
    local scopeSet = NormalizeScopeIds(scopeIds)
    for scopeId in pairs(data) do
        if not SCOPE_DEFINITIONS[scopeId] or not scopeSet[scopeId] then
            return nil, "unsupported-scope:" .. tostring(scopeId)
        end
    end
    local normalized = {}
    for _, scopeId in ipairs(SCOPE_ORDER) do
        if scopeSet[scopeId] then
            local source = data[scopeId] or {}
            local value, err
            if CONFIG_FIELDS[scopeId] then
                value, err = NormalizeSparseConfigBucket(source, scopeId)
            elseif scopeId == "global" then
                value, err = NormalizeSparseGlobalBucket(source)
            elseif scopeId == "screenPosition" then
                value, err = NormalizeSparseScreenPositionBucket(source)
            end
            if not value then return nil, err end
            normalized[scopeId] = value
        end
    end
    return normalized
end

local function AddSparseConfigFields(result, target, scopeId)
    for _, container in ipairs({ "bars", "specialBars" }) do
        for id, fields in pairs(target[container] or {}) do
            for field, value in pairs(fields) do
                local path = container .. "." .. id .. "." .. field
                local baselineValue = GetSparseBaselineValue(scopeId, path)
                if IsPortableFieldSupported(container, id, field)
                    and FIELD_SCOPE[field] == scopeId
                    and not ValuesEqual(value, baselineValue) then
                    result[path] = CopyValue(value)
                end
            end
        end
    end
    for field, value in pairs(target.specialGrouping or {}) do
        local path = "specialGrouping." .. field
        local baselineValue = GetSparseBaselineValue(scopeId, path)
        if IsPortableFieldSupported("specialGrouping", SPECIAL_GROUP_ID, field)
            and FIELD_SCOPE[field] == scopeId
            and not ValuesEqual(value, baselineValue) then
            result[path] = CopyValue(value)
        end
    end
    for _, path in ipairs(target.unset or {}) do
        if GetSparseBaselineValue(scopeId, path) ~= nil then
            result[path] = NewUnsetMarker()
        end
    end
end

function ConfigSets:BuildSparseFromFull(data, scopeIds)
    local scopeSet = NormalizeScopeIds(scopeIds)
    local result = {}
    for _, scopeId in ipairs(SCOPE_ORDER) do
        if scopeSet[scopeId] then
            local bucket = {}
            local source = data[scopeId] or {}
            if CONFIG_FIELDS[scopeId] then
                AddSparseConfigFields(bucket, source, scopeId)
            elseif scopeId == "global" then
                for path in pairs(GLOBAL_PATHS) do
                    local value = GetGlobalPathValue(source, path)
                    if value ~= nil
                        and not ValuesEqual(value, GetGlobalPathValue(FROZEN_BASELINE.global, path)) then
                        bucket[path] = CopyValue(value)
                    end
                end
            elseif scopeId == "screenPosition" then
                for layoutId, placement in pairs(source.placements or {}) do
                    local baseline = FROZEN_BASELINE.screenPosition.placements[layoutId]
                    if not ValuesEqual(placement, baseline) then
                        bucket[layoutId] = CopyValue(placement)
                    end
                end
            end
            result[scopeId] = bucket
        end
    end
    return self:NormalizeSparse(result, scopeIds)
end

local function RemoveUnsetPath(bucket, path)
    local unset = bucket.unset
    if type(unset) ~= "table" then return end
    for index = #unset, 1, -1 do
        if unset[index] == path then table.remove(unset, index) end
    end
    if #unset == 0 then bucket.unset = nil end
end

local function AddUnsetPath(bucket, path)
    bucket.unset = bucket.unset or {}
    for _, existing in ipairs(bucket.unset) do
        if existing == path then return end
    end
    bucket.unset[#bucket.unset + 1] = path
end

local function SetMaterializedConfigValue(bucket, path, value)
    local container, id, field = ParseConfigPath(path)
    if container == "specialGrouping" then
        bucket.specialGrouping = bucket.specialGrouping or {}
        bucket.specialGrouping[field] = IsUnsetMarker(value) and nil or CopyValue(value)
    else
        bucket[container] = bucket[container] or {}
        bucket[container][id] = bucket[container][id] or {}
        bucket[container][id][field] = IsUnsetMarker(value) and nil or CopyValue(value)
    end
    if IsUnsetMarker(value) then AddUnsetPath(bucket, path)
    else RemoveUnsetPath(bucket, path) end
end

function ConfigSets:MaterializeSparse(data, scopeIds)
    local normalized, err = self:NormalizeSparse(data, scopeIds)
    if not normalized then return nil, err end
    local scopeSet = NormalizeScopeIds(scopeIds)
    local result = {}
    for _, scopeId in ipairs(SCOPE_ORDER) do
        if scopeSet[scopeId] then
            local target = CopyValue(
                CONFIG_FIELDS[scopeId]
                    and RUNTIME_BASELINE[scopeId]
                    or FROZEN_BASELINE[scopeId]
            )
            if CONFIG_FIELDS[scopeId] then
                for path, value in pairs(normalized[scopeId]) do
                    local container, id, field = ParseConfigPath(path)
                    if IsFieldSupported(container, id, field) then
                        SetMaterializedConfigValue(target, path, value)
                    end
                end
                if scopeId == "text" then
                    for _, id in ipairs(SPECIAL_BAR_IDS) do
                        if IsFieldSupported("specialBars", id, "specialText") then
                            local path = "specialBars." .. id .. ".specialText"
                            if normalized.text[path] == nil then AddUnsetPath(target, path) end
                        end
                    end
                end
            elseif scopeId == "global" then
                if target.appearance.assistedHighlight == nil then target.appearance.assistedHighlight = true end
                if target.appearance.showActionState == nil then target.appearance.showActionState = true end
                target.interaction.formPagingSpecs = {}
                target.interaction.visibilityShortcutBars = {}
                if Client.rankUpgrade == true then
                    target.interaction.autoAddSpells = true
                    target.interaction.autoRankUpgrade = true
                end
                for path, value in pairs(normalized.global) do
                    local section, field = path:match("^([%w_]+)%.([%w_]+)$")
                    target[section][field] = CopyValue(value)
                end
            elseif scopeId == "screenPosition" then
                for layoutId, placement in pairs(normalized.screenPosition) do
                    target.placements[layoutId] = CopyValue(placement)
                end
            end
            if scopeId == "display" and YUI.Visibility then
                local function Upgrade(fields)
                    if fields and type(fields.visibility) ~= "table" then
                        fields.visibility = YUI.Visibility:MigrateActionBar(fields.visibility, fields.hideSkyriding)
                        fields.hideSkyriding = false
                    end
                end
                for _, fields in pairs(target.bars or {}) do Upgrade(fields) end
                for _, fields in pairs(target.specialBars or {}) do Upgrade(fields) end
                Upgrade(target.specialGrouping)
            end
            result[scopeId] = target
        end
    end
    return result, normalized
end

function ConfigSets:CaptureSparse(scopeIds, context)
    local full, err = self:Capture(scopeIds, context)
    if not full then return nil, err end
    local sparse
    sparse, err = self:BuildSparseFromFull(full, scopeIds)
    if not sparse then return nil, err end
    local scopeSet = NormalizeScopeIds(scopeIds)
    for scopeId, overrides in pairs(self.dormantConfigOverrides or {}) do
        if scopeSet[scopeId] and CONFIG_FIELDS[scopeId] then
            sparse[scopeId] = sparse[scopeId] or {}
            for path, value in pairs(overrides) do
                sparse[scopeId][path] = CopyValue(value)
            end
        end
    end
    if scopeSet.screenPosition then
        sparse.screenPosition = sparse.screenPosition or {}
        for layoutId, placement in pairs(GetDormantPlacements()) do
            local baseline = FROZEN_BASELINE.screenPosition.placements[layoutId]
            if not ITEM_BAR_LAYOUT_IDS[layoutId] and not ValuesEqual(placement, baseline) then
                sparse.screenPosition[layoutId] = CopyValue(placement)
            end
        end
    end
    return sparse
end

function ConfigSets:ApplySparse(data, scopeIds, context)
    local materialized, normalized = self:MaterializeSparse(data, scopeIds)
    if not materialized then return false, normalized end
    local scopeSet = NormalizeScopeIds(scopeIds)
    if scopeSet.screenPosition then GetDormantPlacements(true) end
    self.dormantConfigOverrides = self.dormantConfigOverrides or {}
    for scopeId in pairs(CONFIG_FIELDS) do
        if scopeSet[scopeId] then self.dormantConfigOverrides[scopeId] = nil end
    end
    for scopeId, overrides in pairs(normalized) do
        if CONFIG_FIELDS[scopeId] then
            for path, value in pairs(overrides) do
                local container, id, field = ParseConfigPath(path)
                if not IsFieldSupported(container, id, field) then
                    self.dormantConfigOverrides[scopeId] =
                        self.dormantConfigOverrides[scopeId] or {}
                    self.dormantConfigOverrides[scopeId][path] = CopyValue(value)
                end
            end
        end
    end
    return self:ApplyData(materialized, scopeIds, {
        sparseData = normalized,
        serviceContext = context,
    })
end

local function RecordBarChange(result, kind, id, scopeId, field)
    result.changed = true
    result.touchedBars[kind] = result.touchedBars[kind] or {}
    local touched = result.touchedBars[kind][id]
    if not touched then
        touched = {}
        result.touchedBars[kind][id] = touched
    end
    touched[scopeId] = true
    touched.fields = touched.fields or {}
    touched.fields[field] = true
    local classDisplayStructure = Client.classBars == true and kind == "specialBars"
        and (field == "classToolsEnabled" or field == "classToolsDetached" or field == "classToolOrder" or field == "classToolDisabled" or field == "classToolSelected" or field == "teamBlessings" or field == "teamVisibility"
            or id == "aspects" and (field == "showUnlearned" or field == "showPetUtilities")
            or id == "mageTools" and field == "mageManaGemCount")
    local itemBarStructure = kind == "specialBars" and ITEM_BAR_ID_SET[id] and
        (field == "itemBarDisabled" or field == "hideClassEnhancements" or field == "redLimit"
            or field == "blueLimit" or field == "preferredItems")
    if itemBarStructure or classDisplayStructure or field == "enabled" or field == "classToolsIndependent" or field == "mageScroll"
        or field == "mageIntellect" or field == "mageArmor" or field:match("^mageArmor") then
        result.structuralBars[id] = true
        if kind == "specialBars" and not ITEM_BAR_ID_SET[id] and field ~= "classToolsEnabled" and field ~= "mageManaGemCount" then
            result.reloadRequired = true
        end
    end
end

local function ApplyFields(target, fields, result, kind, id, scopeId)
    for field, value in pairs(fields or {}) do
        if not ValuesEqual(target[field], value) then
            target[field] = CopyValue(value)
            RecordBarChange(result, kind, id, scopeId, field)
        end
    end
    if scopeId == "layout" and not ITEM_BAR_ID_SET[id] and id ~= "questItems" and id ~= "aspects" and id ~= "totems" and id ~= "mageTools" and id ~= "classTools"
        and not (YAB.ClassTools and YAB.ClassTools:IsClassBar(id))
        and target.buttons ~= nil and target.rows ~= nil then
        local maximum = math.max(1, math.floor(tonumber(target.buttons) or 1))
        local rows = math.max(1, math.min(math.floor(tonumber(target.rows) or 1), maximum))
        if target.rows ~= rows then
            target.rows = rows
            RecordBarChange(result, kind, id, scopeId, "rows")
        end
    end
end

local function ApplyUnsetPath(db, scopeId, path, result)
    local containerName, id, field = path:match("^(bars)%.([%w_]+)%.([%w_]+)$")
    if not containerName then
        containerName, id, field = path:match("^(specialBars)%.([%w_]+)%.([%w_]+)$")
    end
    if containerName then
        local target = db[containerName] and db[containerName][id]
        if target and target[field] ~= nil then
            target[field] = nil
            RecordBarChange(result, containerName, id, scopeId, field)
        end
        return
    end
    field = path:match("^specialGrouping%.([%w_]+)$")
    local target = db.specialGrouping and db.specialGrouping.config
    if field and target and target[field] ~= nil then
        target[field] = nil
        result.changed = true
        result.specialGroupConfigChanged = true
        result.specialGroupScopes[scopeId] = true
    end
end

local function ApplyConfigScope(db, scopeId, bucket, result)
    for id, fields in pairs(bucket.bars or {}) do
        db.bars[id] = db.bars[id] or {}
        ApplyFields(db.bars[id], fields, result, "bars", id, scopeId)
    end
    for id, fields in pairs(bucket.specialBars or {}) do
        db.specialBars[id] = db.specialBars[id] or {}
        ApplyFields(db.specialBars[id], fields, result, "specialBars", id, scopeId)
    end
    if bucket.specialGrouping then
        db.specialGrouping = db.specialGrouping or {}
        db.specialGrouping.config = db.specialGrouping.config or {}
        local before = CopyValue(db.specialGrouping.config)
        ApplyFields(
            db.specialGrouping.config,
            bucket.specialGrouping,
            result,
            "specialGrouping",
            SPECIAL_GROUP_ID,
            scopeId
        )
        if not ValuesEqual(before, db.specialGrouping.config) then
            result.specialGroupConfigChanged = true
            result.specialGroupScopes[scopeId] = true
        end
    end
    for _, path in ipairs(bucket.unset or {}) do
        ApplyUnsetPath(db, scopeId, path, result)
    end
    local skins = YUI.GUI2 and YUI.GUI2.IconSkins
    if scopeId == "appearance" and skins then
        for id in pairs(bucket.bars or {}) do skins:NormalizeSettings(db.bars[id], "Flare") end
        for id in pairs(bucket.specialBars or {}) do skins:NormalizeSettings(db.specialBars[id], "Flare") end
        if bucket.specialGrouping then skins:NormalizeSettings(db.specialGrouping.config, "Flare") end
    end
end

local function ApplyGlobalScope(db, bucket, result)
    if bucket.interaction then
        local mask = bucket.interaction.formPagingSpecs or {}
        if not ValuesEqual(db.interaction.formPagingSpecs or {}, mask) then
            db.interaction.formPagingSpecs = CopyValue(mask)
            result.changed = true
            result.formPagingSpecsChanged = true
        end
        local bars = bucket.interaction.visibilityShortcutBars or {}
        if not ValuesEqual(db.interaction.visibilityShortcutBars or {}, bars) then
            db.interaction.visibilityShortcutBars = CopyValue(bars)
            result.changed = true
            result.visibilityShortcutBarsChanged = true
        end
    end
    if bucket.appearance then
        local showActionState = bucket.appearance.showActionState ~= false
        if (db.appearance.showActionState ~= false) ~= showActionState then
            db.appearance.showActionState = showActionState
            result.changed = true
            result.showActionStateChanged = true
        end
    end
    if bucket.appearance and Client.assistedHighlight == true then
        local highlight = bucket.appearance.assistedHighlight ~= false
        if (db.appearance.assistedHighlight ~= false) ~= highlight then
            db.appearance.assistedHighlight = highlight
            result.changed = true
            result.assistedHighlightChanged = true
        end
    end
    if bucket.appearance and db.appearance.pressedEffect ~= bucket.appearance.pressedEffect then
        db.appearance.pressedEffect = bucket.appearance.pressedEffect
        result.changed = true
        result.pressedEffectChanged = true
    end
    if bucket.interaction and db.interaction.tooltipMode ~= bucket.interaction.tooltipMode then
        db.interaction.tooltipMode = bucket.interaction.tooltipMode
        result.changed = true
        result.tooltipModeChanged = true
    end
    if Client.rankUpgrade == true and bucket.interaction then
        local addSpells = bucket.interaction.autoAddSpells
        if addSpells ~= nil and db.interaction.autoAddSpells ~= addSpells then
            db.interaction.autoAddSpells = addSpells
            result.changed = true
            result.autoAddSpellsChanged = true
        end
        local upgrade = bucket.interaction.autoRankUpgrade
        if upgrade ~= nil and db.interaction.autoRankUpgrade ~= upgrade then
            db.interaction.autoRankUpgrade = upgrade
            result.changed = true
            result.autoRankUpgradeChanged = true
        end
    end
    if bucket.specialGrouping and db.specialGrouping.mode ~= bucket.specialGrouping.mode then
        db.specialGrouping.mode = bucket.specialGrouping.mode
        result.changed = true
        result.specialGroupingModeChanged = true
    end
end

function ConfigSets:ApplyData(data, scopeIds, context)
    local db = YAB.GetDB and YAB:GetDB() or nil
    if type(db) ~= "table" then return false, "missing-db" end
    -- 方案原地写入前失效，失败回滚和下一次读取均重新规范化。
    if YAB.InvalidateDB then YAB:InvalidateDB() end
    db.bars = db.bars or {}
    db.specialBars = db.specialBars or {}
    db.specialGrouping = db.specialGrouping or { mode = "independent", config = {} }
    db.specialGrouping.config = db.specialGrouping.config or {}
    db.appearance = db.appearance or {}
    db.interaction = db.interaction or {}

    local result = {
        changed = false,
        touchedBars = {},
        structuralBars = {},
        specialGroupScopes = {},
        placements = {},
        placementWasReadable = {},
        placementOverrides = {},
        reloadRequired = false,
    }

    for _, scopeId in ipairs({ "display", "layout", "appearance", "text" }) do
        if data[scopeId] then ApplyConfigScope(db, scopeId, data[scopeId], result) end
    end
    if data.global then ApplyGlobalScope(db, data.global, result) end
    if data.screenPosition then
        local layout = YUI.Layout
        for layoutId, placement in pairs(
            data.screenPosition.placements or {}
        ) do
            result.placementOverrides[layoutId] = type(context) == "table"
                and type(context.sparseData) == "table"
                and type(context.sparseData.screenPosition) == "table"
                and context.sparseData.screenPosition[layoutId] ~= nil
                or false
            local current = CapturePlacement(layout, layoutId)
            result.placementWasReadable[layoutId] = current ~= nil
            if current == nil or not ValuesEqual(current, placement) then
                result.placements[layoutId] = CopyValue(placement)
                result.hasPlacements = true
                result.changed = true
            end
        end
    end

    if YAB.InvalidateDB then YAB:InvalidateDB() end
    return result
end

local function ApplyPlacement(layout, layoutId, placement)
    if not (layout and type(layout.SetPlacement) == "function") then
        return false, "screen-position-unavailable"
    end
    local ok, reason = layout:SetPlacement(layoutId, placement, true)
    if ok == false then return false, reason or ("placement-failed:" .. layoutId) end
    return true
end

local function CaptureSnapshotExtension(result, layout, layoutId)
    if result.placementWasReadable[layoutId] == true then return end
    local current = CapturePlacement(layout, layoutId)
    if not current then return end
    result.snapshotExtension = result.snapshotExtension or {}
    result.snapshotExtension.screenPosition = result.snapshotExtension.screenPosition or {}
    result.snapshotExtension.screenPosition[layoutId] = current
    result.placementWasReadable[layoutId] = true
end

local function ApplyAvailablePlacements(result, pending)
    local layout = YUI.Layout
    local dormant = GetDormantPlacements()
    for layoutId, placement in pairs(result.placements or {}) do
        if CaptureRegisteredPlacement(layout, layoutId) then
            CaptureSnapshotExtension(result, layout, layoutId)
            local ok, err = ApplyPlacement(layout, layoutId, placement)
            if not ok then return false, err end
            dormant[layoutId] = nil
        else
            pending[layoutId] = placement
        end
    end
    return true
end

local function ApplyPendingPlacements(result, pending)
    local layout = YUI.Layout
    local dormant = GetDormantPlacements()
    for layoutId, placement in pairs(pending) do
        CaptureSnapshotExtension(result, layout, layoutId)
        if not CaptureRegisteredPlacement(layout, layoutId) then
            dormant[layoutId] = CopyValue(placement)
        else
            local ok, err = ApplyPlacement(layout, layoutId, placement)
            if not ok then return false, err end
            dormant[layoutId] = nil
        end
    end
    return true
end

function ConfigSets:PreserveDormantPlacement(layoutId, placement)
    if not LAYOUT_ID_SET[layoutId] or type(placement) ~= "table" then
        return false, "invalid-placement"
    end
    GetDormantPlacements()[layoutId] = CopyValue(placement)
    return true
end

function ConfigSets:CopyClassToolsPlacement(source, target)
    local placement = YUI.Layout and YUI.Layout.GetPlacement and YUI.Layout:GetPlacement(source)
        or GetDormantPlacements()[source]
        or CURRENT_DEFAULT_SNAPSHOT.screenPosition.placements[source]
    if not placement then return false end
    return self:PreserveDormantPlacement(target, placement)
end

function ConfigSets:ApplyDormantPlacement(layoutId)
    local dormant = GetDormantPlacements()
    local placement = dormant[layoutId]
    if not placement then return false, "no-dormant-placement" end
    if not CaptureRegisteredPlacement(YUI.Layout, layoutId) then
        return false, "screen-position-frame-unavailable"
    end
    local ok, err = ApplyPlacement(YUI.Layout, layoutId, placement)
    if not ok then return false, err end
    dormant[layoutId] = nil
    return true
end

local function CompleteSnapshotExtension(result, context)
    local extension = result and result.snapshotExtension
    if type(extension) ~= "table" then return end
    for _, scopeId in ipairs(context and context.scopeIds or {}) do
        if extension[scopeId] == nil then
            extension[scopeId] = {}
        end
    end
end

local function QueueTouchedBarRefreshes(manager, result)
    for kind, records in pairs(result.touchedBars or {}) do
        if kind == "bars" or kind == "specialBars" then
            for id, scopes in pairs(records) do
                if not result.structuralBars[id] then
                    if manager.RefreshConfigSnapshot then
                        manager:RefreshConfigSnapshot(id, YAB:GetDB())
                    end
                    local fields = scopes.fields or {}
                    if fields.itemReminderRaidOnly and YAB.ItemBarContext and YAB.ItemBarContext.RefreshReminderPolicy then
                        YAB.ItemBarContext:RefreshReminderPolicy()
                    end
                    if fields.ammoThreshold and manager.QueueSpecialRefresh then
                        manager:QueueSpecialRefresh(id, "config-set", "ammo")
                    end
                    if manager.QueueSettingsRefresh then
                        local needsLayout = scopes.layout == true
                        local needsVisual = scopes.appearance == true
                            or scopes.text == true
                        local needsAction = needsLayout
                            or fields.hideEmptySlots == true
                            or fields.rangeMode == true
                            or fields.cooldownFade == true
                            or fields.ammoThreshold == true and not manager.QueueSpecialRefresh
                        local needsVisibility = fields.visibility == true
                            or fields.hideSkyriding == true

                        if needsLayout then
                            manager:QueueSettingsRefresh(id, "layout")
                        elseif needsVisual then
                            manager:QueueSettingsRefresh(id, "visual")
                        end
                        if needsAction and not needsLayout then
                            manager:QueueSettingsRefresh(id, "action")
                        end
                        if needsVisibility then
                            manager:QueueSettingsRefresh(id, "visibility")
                        end
                    end
                end
            end
        end
    end
end

local function QueueGlobalVisualRefresh(manager)
    local db = YAB:GetDB()
    if manager.RefreshConfigSnapshots then manager:RefreshConfigSnapshots(db) end
    if not manager.QueueSettingsRefresh then return end
    for _, id in ipairs(BAR_IDS) do manager:QueueSettingsRefresh(id, "visual") end
    for _, id in ipairs(SPECIAL_BAR_IDS) do manager:QueueSettingsRefresh(id, "visual") end
end

local function ApplyStructuralBarChanges(manager, result, reason)
    if type(manager.ApplyBarStructureChanges) == "function" then
        return manager:ApplyBarStructureChanges(
            result.structuralBars,
            reason or "config-set"
        )
    end
    if type(manager.ApplyBarStructureChange) ~= "function" then
        return false, "runtime-structure-refresh-unavailable"
    end
    for id in pairs(result.structuralBars or {}) do
        local applied, applyReason = manager:ApplyBarStructureChange(
            id,
            reason or "config-set",
            true
        )
        if applied == false then
            return false, applyReason or "runtime-structure-refresh-failed"
        end
    end
    return true
end

function ConfigSets:Refresh(reason, result, context)
    result = result or {}
    if IsInCombat() then return false, "combat-lockdown" end

    local manager = YAB.BarManager
    local runtimeActive = manager and manager.runtimeActive == true
    if result.hasPlacements and not runtimeActive then
        return false, "screen-position-runtime-inactive"
    end

    local pendingPlacements = {}
    local ok, err = ApplyAvailablePlacements(result, pendingPlacements)
    if not ok then return false, err end

    local hasStructuralChanges = next(result.structuralBars or {}) ~= nil

    if runtimeActive and hasStructuralChanges then
        local applied, applyReason = ApplyStructuralBarChanges(
            manager,
            result,
            reason
        )
        if applied == false then
            return false, applyReason or "runtime-structure-refresh-failed"
        end
    end
    if runtimeActive then
        if result.specialGroupingModeChanged or result.specialGroupConfigChanged then
            if manager.RefreshSpecialGroupingRuntime then
                local refreshed, refreshReason = manager:RefreshSpecialGroupingRuntime(
                    YAB:GetDB(),
                    reason or "config-set"
                )
                if refreshed == false and refreshReason ~= "combat deferred" then
                    return false, refreshReason or "special-group-refresh-failed"
                end
            end
        end
        QueueTouchedBarRefreshes(manager, result)
        if result.pressedEffectChanged or result.showActionStateChanged then QueueGlobalVisualRefresh(manager) end
        if result.assistedHighlightChanged and manager.SyncAssistedHighlight then manager:SyncAssistedHighlight() end
        if result.formPagingSpecsChanged and manager.RefreshMainPaging then manager:RefreshMainPaging() end
    elseif result.changed and YAB.Refresh then
        YAB:Refresh(reason or "config-set")
    end

    if result.tooltipModeChanged then
        local factory = YAB.SecureFactory
        if factory and factory.HideRestrictedCombatTooltip then
            factory:HideRestrictedCombatTooltip()
        end
    end

    ok, err = ApplyPendingPlacements(result, pendingPlacements)
    if not ok then return false, err end
    if (result.autoAddSpellsChanged or result.autoRankUpgradeChanged) and YAB.RankUpgrade then
        YAB.RankUpgrade:SyncEnabled()
    end
    CompleteSnapshotExtension(result, context)
    return {
        snapshotExtension = result.snapshotExtension,
        reloadRequired = result.reloadRequired == true,
    }
end

function ConfigSets:CanApply(context)
    if IsInCombat() then return false, "combat-lockdown" end
    if not (YAB.IsEnabled and YAB:IsEnabled()) then
        return false, "product-disabled"
    end
    return true
end

local function UpgradeSparseVisibility(data, err)
    if not data then return nil, err end
    local service = YUI.Visibility
    local display = data.display
    if not (service and display) then return data end
    local function Upgrade(prefix, baseline)
        if baseline.visibility == nil then return end
        local mode = display[prefix .. "visibility"]
        if mode == nil then mode = baseline.visibility end
        if type(mode) ~= "table" then
            local sky = display[prefix .. "hideSkyriding"]
            if sky == nil then sky = baseline.hideSkyriding end
            display[prefix .. "visibility"] = service:MigrateActionBar(mode, sky)
            display[prefix .. "hideSkyriding"] = nil
        end
    end
    for _, container in ipairs({ "bars", "specialBars" }) do
        for id, baseline in pairs(FROZEN_BASELINE.display[container] or {}) do
            Upgrade(container .. "." .. id .. ".", baseline)
        end
    end
    Upgrade("specialGrouping.", FROZEN_BASELINE.display.specialGrouping or {})
    return data
end

function ConfigSets:PreserveLegacyClassModes(data)
    if Client.classBars == true and data and data.display then
        for _, id in ipairs({ "aspects", "totems" }) do
            data.display["specialBars." .. id .. ".classToolsIndependent"] = false
            data.display["specialBars." .. id .. ".classToolsDetached"] = false
            data.display["specialBars." .. id .. ".classToolsInitialized"] = true
        end
    end
    return data
end

local function RepairLegacyClassPlacements(data, source)
    if YAB.GetCorrectedClassBarPlacement and data.screenPosition then
        for layoutId in pairs(data.screenPosition) do
            -- Normalization rounds offsets. Match the original bad value only.
            local corrected = YAB:GetCorrectedClassBarPlacement(layoutId, source[layoutId])
            if corrected then data.screenPosition[layoutId] = corrected end
        end
    end
    return data
end

function ConfigSets:Migrate(data, fromVersion, toVersion, context)
    fromVersion = tonumber(fromVersion) or self.SCHEMA_VERSION
    toVersion = tonumber(toVersion) or self.SCHEMA_VERSION
    local scopeIds = {}
    for _, scopeId in ipairs(SCOPE_ORDER) do
        if type(data) == "table" and data[scopeId] ~= nil then
            scopeIds[#scopeIds + 1] = scopeId
        end
    end
    if #scopeIds == 0 then return nil, "invalid-data" end
    if fromVersion == toVersion and toVersion == self.SCHEMA_VERSION then
        return UpgradeSparseVisibility(self:NormalizeSparse(data, scopeIds))
    end
    if not self:CanMigrate(fromVersion, toVersion) then
        return nil, "unsupported-schema-version"
    end
    if fromVersion == 7 then
        local normalized, err = self:NormalizeSparse(data, scopeIds)
        if not normalized then return nil, err end
        return RepairLegacyClassPlacements(normalized, data.screenPosition)
    end
    if fromVersion == 1 then
        local legacy, err = NormalizeLegacyPortable(data, scopeIds)
        if not legacy then return nil, err end
        local sparse, sparseError = self:BuildSparseFromFull(legacy, scopeIds)
        if not sparse then return nil, sparseError end
        return RepairLegacyClassPlacements(UpgradeSparseVisibility(self:PreserveLegacyClassModes(sparse)),
            data.screenPosition and data.screenPosition.placements)
    end

    local migrated = CopyValue(data)
    self:PreserveLegacyClassModes(migrated)
    local global = migrated.global
    if global ~= nil then
        if type(global) ~= "table" then return nil, "global: expected table" end
        local legacyPaths = {
            "blizzardUI.statusTrackingBars",
            "blizzardUI.microMenu",
            "blizzardUI.bagsBar",
        }
        for _, path in ipairs(legacyPaths) do
            local value = global[path]
            if value ~= nil and not VALID_BLIZZARD_ELEMENT_VISIBILITY[value] then
                return nil, "invalid global value " .. path
            end
            global[path] = nil
        end
        for path, value in pairs(global) do
            if type(path) == "string" and path:match("^blizzardUI%.") then
                return nil, "unsupported global path " .. tostring(path)
            end
        end
    end
    local normalized, err = self:NormalizeSparse(migrated, scopeIds)
    if not normalized then return nil, err end
    return RepairLegacyClassPlacements(UpgradeSparseVisibility(normalized), data.screenPosition)
end

function ConfigSets:CanMigrate(fromVersion, toVersion)
    fromVersion = tonumber(fromVersion)
    return fromVersion ~= nil and fromVersion >= 1 and fromVersion <= 7 and fromVersion % 1 == 0
        and tonumber(toVersion) == self.SCHEMA_VERSION
end

local BUILTINS = {
    {
        id = "classic-three-row",
        nameKey = "config_sets.builtin.yui.name",
        titleKey = "config_sets.builtin.yui.name",
        name = "YUI",
        title = "YUI",
        label = "YUI",
        descriptionKey = "config_sets.builtin.yui.description",
        description = "YUI 默认动作条配置。",
        schemaVersion = ConfigSets.SCHEMA_VERSION,
        scopeIds = {
            "display",
            "layout",
            "appearance",
            "text",
            "global",
            "screenPosition",
        },
        preview = {
            kind = "product",
            productId = "yactionbar",
            path = "presets\\classic-three-row.png",
            width = 256,
            height = 144,
        },
        data = CURRENT_DEFAULT_SNAPSHOT,
    },
}

for _, builtin in ipairs(BUILTINS) do
    local sparse, err = ConfigSets:BuildSparseFromFull(builtin.data, builtin.scopeIds)
    if not sparse then error("invalid YActionBar builtin: " .. tostring(err)) end
    builtin.data = sparse
end

local BUILTIN_BY_ID = {}
for _, builtin in ipairs(BUILTINS) do BUILTIN_BY_ID[builtin.id] = builtin end
BUILTIN_BY_ID.default = BUILTIN_BY_ID[ConfigSets.DEFAULT_BUILTIN_ID]

ConfigSets.Builtins = BUILTINS
ConfigSets.ScopeOrder = SCOPE_ORDER
ConfigSets.Scopes = SCOPE_DEFINITIONS

function ConfigSets:GetBuiltin(id)
    if id == nil or id == "" then id = self.DEFAULT_BUILTIN_ID end
    return BUILTIN_BY_ID[id]
end

function ConfigSets:GetBuiltins()
    return BUILTINS
end

local function MergeSnapshotExtension(snapshot, extension)
    if type(snapshot) ~= "table" or type(extension) ~= "table" then return snapshot end
    for scopeId, bucket in pairs(extension) do
        snapshot[scopeId] = snapshot[scopeId] or {}
        if scopeId == "screenPosition" then
            for layoutId, placement in pairs(bucket or {}) do
                if snapshot[scopeId][layoutId] == nil then
                    snapshot[scopeId][layoutId] = CopyValue(placement)
                end
            end
        end
    end
    return snapshot
end

function ConfigSets:ApplyBuiltinDirect(id, context)
    local builtin = self:GetBuiltin(id)
    if not builtin then return false, "builtin-not-found" end
    local allowed, err = self:CanApply(context)
    if not allowed then return false, err end
    local snapshot
    snapshot, err = self:CaptureSparse(builtin.scopeIds, context)
    if not snapshot then return false, err end
    local normalized
    normalized, err = self:NormalizeSparse(builtin.data, builtin.scopeIds, context)
    if not normalized then return false, err end
    local result
    result, err = self:ApplySparse(normalized, builtin.scopeIds, context)
    if result == false then return false, err end
    local refreshed
    refreshed, err = self:Refresh("config-set:" .. builtin.id, result, context)
    if refreshed == false then
        local rollback = self:ApplySparse(snapshot, builtin.scopeIds, context)
        if rollback then self:Refresh("config-set-rollback:" .. builtin.id, rollback, context) end
        return false, err
    end
    MergeSnapshotExtension(snapshot, result.snapshotExtension)
    self.directUndo = {
        data = snapshot,
        scopeIds = CopyValue(builtin.scopeIds),
        id = builtin.id,
    }
    if YAB.VisibilityShortcut then YAB.VisibilityShortcut:Sync(true) end
    return true, result
end

function ConfigSets:UndoDirect(context)
    local undo = self.directUndo
    if not undo then return false, "nothing-to-undo" end
    local normalized, err = self:NormalizeSparse(undo.data, undo.scopeIds, context)
    if not normalized then return false, err end
    local result
    result, err = self:ApplySparse(normalized, undo.scopeIds, context)
    if result == false then return false, err end
    local refreshed
    refreshed, err = self:Refresh("config-set-undo:" .. tostring(undo.id), result, context)
    if refreshed == false then return false, err end
    self.directUndo = nil
    if YAB.VisibilityShortcut then YAB.VisibilityShortcut:Sync(true) end
    return true, result
end

local Provider = {
    id = ConfigSets.PROVIDER_ID,
    productId = YAB.PRODUCT_ID or "yactionbar",
    schemaVersion = ConfigSets.SCHEMA_VERSION,
    localeNamespace = "YActionBar",
    editableUserSets = true,
    userSetScopePolicy = "all",
    configurationModes = {
        isolatedLibraries = true,
        defaultMode = "specialization",
    },
    previewZoom = false,
    specializationAssignments = true,
    defaultAssignment = {
        kind = "builtin",
        id = ConfigSets.DEFAULT_BUILTIN_ID,
    },
    autoApplyAssignments = true,
    scopeOrder = SCOPE_ORDER,
    scopes = SCOPE_DEFINITIONS,
    builtins = BUILTINS,
    maxUserSets = 30,
}

Provider.assignmentReady = function(context)
    if IsInCombat() then
        return false, "combat-lockdown"
    end
    if not (YAB.IsEnabled and YAB:IsEnabled()) then
        return false, "product-disabled"
    end
    if not (YAB.BarManager and YAB.BarManager.runtimeActive == true) then
        return false, "runtime-inactive"
    end
    return true
end
Provider.canApply = function(context)
    return ConfigSets:CanApply(context)
end
Provider.capture = function(scopeIds, context)
    return ConfigSets:CaptureSparse(scopeIds, context)
end
Provider.normalize = function(data, scopeIds, context)
    return ConfigSets:NormalizeSparse(data, scopeIds, context)
end
Provider.apply = function(data, scopeIds, context)
    return ConfigSets:ApplySparse(data, scopeIds, context)
end
Provider.restore = function(snapshot, scopeIds, context)
    return ConfigSets:ApplySparse(snapshot, scopeIds, context)
end
Provider.refresh = function(reason, result, context)
    return ConfigSets:Refresh(reason, result, context)
end
Provider.migrate = function(data, fromVersion, toVersion, context)
    return ConfigSets:Migrate(data, fromVersion, toVersion, context)
end
Provider.canMigrate = function(fromVersion, toVersion)
    return ConfigSets:CanMigrate(fromVersion, toVersion)
end

ConfigSets.Provider = Provider

function ConfigSets:RegisterWithService(service)
    if type(service) ~= "table" or type(service.RegisterProvider) ~= "function" then
        return false, "config-sets-service-unavailable"
    end
    if self.registeredService == service then return true end
    local ok, result, err = pcall(service.RegisterProvider, service, Provider)
    if not ok then return false, tostring(result) end
    if not result then return false, err or "provider-registration-failed" end
    self.registeredService = service
    return true
end

function ConfigSets:GetService()
    return YUI.Settings and YUI.Settings.ConfigSets or nil
end

local function AppendActiveSettingChanges(changes, barId, field, value)
    local scopeId = FIELD_SCOPE[field]
    if not scopeId then return nil, "unsupported-field" end

    local containerName
    local targetId = barId
    if barId == SPECIAL_GROUP_ID then
        containerName = "specialGrouping"
        targetId = nil
    elseif BAR_ID_SET[barId] then
        containerName = "bars"
    elseif SPECIAL_BAR_ID_SET[barId] then
        containerName = "specialBars"
    else
        return nil, "unsupported-bar"
    end
    if not IsFieldSupported(containerName, barId, field) then
        return nil, "unsupported-field"
    end

    local sparsePath = containerName .. "."
        .. (targetId and (tostring(targetId) .. ".") or "")
        .. tostring(field)
    local baseline = GetSparseBaselineValue(scopeId, sparsePath)
    local change = { path = { scopeId, sparsePath } }
    if value == nil and YAB.SpecialBars.itemFlyoutLimits[field] then value = 0 end
    if value == nil then
        if not OPTIONAL_FIELDS[field] then return nil, "invalid-value" end
        if baseline == nil then change.remove = true
        else change.value = NewUnsetMarker() end
    else
        local normalized, err = NormalizeFieldValue(field, value, barId)
        if err then return nil, "invalid-value" end
        if ValuesEqual(normalized, baseline) then change.remove = true
        else change.value = normalized end
    end
    changes[#changes + 1] = change
    return true
end

function ConfigSets:PatchActive(changes, reason, owner)
    local service = self:GetService()
    if not (service and type(service.PatchActiveUserSet) == "function") then
        return nil, "config-sets-service-unavailable"
    end
    local result, code, detail = service:PatchActiveUserSet(
        self.PROVIDER_ID,
        changes,
        {
            reason = reason,
            owner = owner or self,
        }
    )
    return result, code, detail
end

function ConfigSets:SaveActiveSettings(barId, values, reason, owner)
    if type(values) ~= "table" or #values == 0 then
        return nil, "invalid-settings"
    end
    local changes = {}
    for index = 1, #values do
        local entry = values[index]
        if type(entry) ~= "table" or type(entry.field) ~= "string" then
            return nil, "invalid-settings"
        end
        local ok, code = AppendActiveSettingChanges(
            changes,
            barId,
            entry.field,
            entry.value
        )
        if not ok then return nil, code end
    end
    return self:PatchActive(changes, reason, owner)
end

function ConfigSets:SaveActiveSetting(barId, field, value, reason, owner)
    return self:SaveActiveSettings(
        barId,
        {
            { field = field, value = value },
        },
        reason,
        owner
    )
end

function ConfigSets:SaveActiveGlobalSetting(section, field, value, reason, owner)
    if section == "interaction" and field == "visibilityShortcutBars" and value == nil then value = {} end
    if type(section) ~= "string" or type(field) ~= "string" or value == nil then
        return nil, "invalid-settings"
    end
    local sparsePath = section .. "." .. field
    local normalized, err = NormalizeSparseGlobalBucket({
        [sparsePath] = value,
    })
    if not normalized then return nil, err or "invalid-settings" end
    local change = { path = { "global", sparsePath } }
    if normalized[sparsePath] == nil then change.remove = true
    else change.value = normalized[sparsePath] end
    return self:PatchActive({ change }, reason, owner)
end

local function BuildActivePlacementChange(layoutId, placement)
    if not LAYOUT_ID_SET[layoutId] then return nil, "unsupported-layout" end
    local normalized, err = NormalizePlacement(
        placement,
        "screenPosition." .. tostring(layoutId)
    )
    if not normalized then return nil, err or "invalid-placement" end

    local change = { path = { "screenPosition", layoutId } }
    local baseline = FROZEN_BASELINE.screenPosition.placements[layoutId]
    if ValuesEqual(normalized, baseline) then change.remove = true
    else change.value = normalized end
    return change, normalized
end

function ConfigSets:PatchActivePlacement(layoutId, placement, reason, owner)
    local change, normalized = BuildActivePlacementChange(layoutId, placement)
    if not change then return nil, normalized end
    local result, code, detail = self:PatchActive(
        { change },
        reason or "layout-placement-commit",
        owner
    )
    if not result then return nil, code, detail end
    return normalized, result.changed == true, result
end

function ConfigSets:SyncReadableActivePlacements(reason, owner)
    local changes = {}
    for _, layoutId in ipairs(LAYOUT_IDS) do
        local placement = CapturePlacement(YUI.Layout, layoutId)
        if placement then
            local change, normalized = BuildActivePlacementChange(layoutId, placement)
            if not change then return nil, normalized end
            changes[#changes + 1] = change
        end
    end
    if #changes == 0 then return true, false end

    local result, code, detail = self:PatchActive(
        changes,
        reason or "config-transfer-export",
        owner
    )
    if not result then return nil, code, detail end
    return true, result.changed == true, result
end

function ConfigSets:SaveActive(reason, owner)
    local service = self:GetService()
    if not (service and type(service.SaveActiveUserSet) == "function") then
        return nil, "config-sets-service-unavailable"
    end
    return service:SaveActiveUserSet(self.PROVIDER_ID, {
        reason = reason,
        owner = owner or self,
    })
end

ConfigSets:RegisterWithService(ConfigSets:GetService())
