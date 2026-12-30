local YUI = _G.YUI

local function HasClientCapability(name)
    local product = YUI and YUI.YActionBar
    local client = product and product.Client
    return client and client[name] == true or false
end
if not YUI then return end

local S = YUI.Settings
local GUI2 = YUI.GUI2
if not S or not GUI2 then return end

local Locale = YUI.Locale
local L = Locale and Locale:Get("YActionBar") or {}
local LC = Locale and Locale:Get("Core") or {}
local CelestialSeries = S.CelestialSeries
local ACTION_BAR_NAV_ICON = CelestialSeries
    and CelestialSeries:GetIcon("yactionbar", 128)
    or 237290

local selectedBarId = "main"
local selectedGroup = "layout"
local DEFAULT_BORDER_COLOR = { 0, 0, 0, 1 }
local DEFAULT_BACKGROUND_COLOR = { 34 / 255, 34 / 255, 34 / 255, 0.72 }
local PREVIEW_MODE_PREVIEW = "preview"
local TEXT_OFFSET_MIN = -16
local TEXT_OFFSET_MAX = 16
local SETTINGS_BODY_FIXED_HEIGHT = 250
local SETTINGS_TAB_HEIGHT = 30
local SELECTOR_DOT_SIZE = 8
local HEADER_CONFIG_SET_WIDTH = 92
local HEADER_CONTROL_HEIGHT = 26
local TEXT_ROW_CHECKBOX_WIDTH = 180
local TEXT_ROW_GEAR_GAP = 10
local TEXT_POPOVER_WIDTH = 300
local TEXT_POPOVER_CONTENT_WIDTH = 268
local TEXT_POPOVER_LABEL_WIDTH = 84
local TEXT_POPOVER_BODY_WIDTH = 166
local PREVIEW_DISABLED_ALPHA = 0.55
local MODULE_PAGE_LAYOUT = S.ModulePageLayout
    or { insetX = 20, titleTop = 20 }
local PAGE_TITLE_TOP = MODULE_PAGE_LAYOUT.titleTop
local PAGE_HEADER_TOP = 46
local previewProfessionQualityAtlas
local PREVIEW_PROFESSION_QUALITY_ATLAS = "Professions-Icon-Quality-12-Tier2-Inv"
local SpecialSettings = {}
local EffectPreview = {}
SpecialSettings.shadowColor = GUI2.ShapeShadowDefaults and GUI2.ShapeShadowDefaults.color or { 0, 0, 0, 0.5 }
SpecialSettings.specialGroupId = "specialActionsGroup"
SpecialSettings.specialGroupOrder = { "zoneAbility", "extraAction", "vehicleExit" }
SpecialSettings.growthDirectionOptionKeys = {
    "growth_direction.up",
    "growth_direction.down",
    "growth_direction.left",
    "growth_direction.right",
}
SpecialSettings.groupAlignmentOptionKeys = {
    "group_alignment.start",
    "group_alignment.center",
    "group_alignment.end",
}

local editorState = {
    mode = PREVIEW_MODE_PREVIEW,
    panX = 0,
    panY = 0,
    previewButtons = nil,
    previewFrame = nil,
    previewContent = nil,
    previewParent = nil,
    previewDb = nil,
    previewBarId = nil,
    previewWidth = nil,
    previewOnRerender = nil,
    modePromptLabel = nil,
    modePromptPulse = nil,
    textSettingsPopover = nil,
    textSettingsDismiss = nil,
    textSettingsType = nil,
}

local RefreshPreviewOnly
local CloseTextSettingsPopover
local T
local CT
local PreviewSafety = {
    security = YUI.API and YUI.API.Security,
}

function PreviewSafety:IsSecret(value)
    local security = self.security
    if security and type(security.IsSecretValue) == "function" then
        return security.IsSecretValue(value) == true
    end
    return false
end

function PreviewSafety:Number(value)
    local security = self.security
    if security and type(security.SafeNumber) == "function" then
        return security.SafeNumber(value)
    end
    if self:IsSecret(value) then return nil end
    if type(value) == "number" then return value end
    if type(value) ~= "string" then return nil end
    local ok, numberValue = pcall(tonumber, value)
    return ok and numberValue or nil
end

function PreviewSafety:String(value)
    local security = self.security
    if security and type(security.SafeString) == "function" then
        return security.SafeString(value)
    end
    if self:IsSecret(value) then return nil end
    return type(value) == "string" and value or nil
end

function PreviewSafety:Boolean(value)
    local security = self.security
    if security and type(security.SafeBoolean) == "function" then
        return security.SafeBoolean(value)
    end
    if self:IsSecret(value) then return nil end
    if type(value) == "boolean" then return value end
    return nil
end

function PreviewSafety:Value(value)
    if self:IsSecret(value) then return nil end
    return value
end

function PreviewSafety:Call(object, getter, ...)
    if not object or type(getter) ~= "function" then return false end
    return pcall(getter, object, ...)
end

function PreviewSafety:GetNumber(object, getter)
    local ok, value = self:Call(object, getter)
    if not ok then return nil, false end
    local numberValue = self:Number(value)
    return numberValue, numberValue ~= nil
end

local SETTING_FIELDS = {
    "enabled",
    "visibility",
    "keepVisibleOnCooldown",
    "keepVisibleInInstance",
    "hideEmptySlots",
    "hideSkyriding",
    "buttons",
    "size",
    "spacing",
    "alignment",
    "rows",
    "skinId",
    "skinOptions",
    "skin",
    "aspectActiveStyle",
    "showPetUtilities",
    "ammoThreshold",
    "mageMissingBuffGlow",
    "mageScroll", "mageIntellect", "mageArmor", "mageArmorLeft", "mageArmorMiddle", "mageArmorRight", "mageManaGemCount",
    "classToolOrder", "classToolDisabled", "classToolSelected", "teamBlessings", "teamVisibility", "aspectOrder",
    "travelTextOffsetX", "travelTextOffsetY",
    "teamClassIconOffsetX", "teamClassIconOffsetY",
    "flyoutDirection",
    "itemFlyoutSize", "itemFlyoutLabelSize", "itemReminderFontSize", "itemReminderRaidOnly",
    "itemBarDisabled",
    "hideClassEnhancements",
    "showExperienceFoodBadge",
    "redLimit",
    "blueLimit",
    "showQuestItems",
    "showCampTools",
    "iconZoom",
    "border",
    "borderColor",
    "background",
    "backgroundColor",
    "shadow",
    "shadowColor",
    "cooldownFade",
    "chargeRecoveryDisplay",
    "cooldownTextSize",
    "cooldownTextOffsetX",
    "cooldownTextOffsetY",
    "rangeMode",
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
    "showProfessionQuality",
    "professionQualitySize",
    "professionQualityOffsetX",
    "professionQualityOffsetY",
}

local TEXT_COLOR_CAPABILITIES = {
    hotkeyColor = "hotkeySize",
    countColor = "countSize",
    macroNameColor = "macroNameSize",
    cooldownTextColor = "cooldownTextSize",
}

local DEFAULT_SETTING_CAPABILITIES = {}
for _, key in ipairs(SETTING_FIELDS) do
    DEFAULT_SETTING_CAPABILITIES[key] = true
end
DEFAULT_SETTING_CAPABILITIES.aspectActiveStyle = false
DEFAULT_SETTING_CAPABILITIES.showPetUtilities = false
DEFAULT_SETTING_CAPABILITIES.ammoThreshold = false
DEFAULT_SETTING_CAPABILITIES.mageMissingBuffGlow = false
for _, key in ipairs({ "mageScroll", "mageIntellect", "mageArmor", "mageArmorLeft", "mageArmorMiddle", "mageArmorRight", "mageManaGemCount" }) do
    DEFAULT_SETTING_CAPABILITIES[key] = false
end
DEFAULT_SETTING_CAPABILITIES.classToolOrder, DEFAULT_SETTING_CAPABILITIES.classToolDisabled, DEFAULT_SETTING_CAPABILITIES.classToolSelected = false, false, false
DEFAULT_SETTING_CAPABILITIES.teamBlessings = false
DEFAULT_SETTING_CAPABILITIES.teamVisibility = false
DEFAULT_SETTING_CAPABILITIES.teamClassIconOffsetX,DEFAULT_SETTING_CAPABILITIES.teamClassIconOffsetY = false,false
DEFAULT_SETTING_CAPABILITIES.travelTextOffsetX, DEFAULT_SETTING_CAPABILITIES.travelTextOffsetY = false, false
DEFAULT_SETTING_CAPABILITIES.aspectOrder = false
DEFAULT_SETTING_CAPABILITIES.flyoutDirection = false
DEFAULT_SETTING_CAPABILITIES.itemFlyoutSize = false
DEFAULT_SETTING_CAPABILITIES.itemFlyoutLabelSize = false
DEFAULT_SETTING_CAPABILITIES.itemReminderFontSize = false
DEFAULT_SETTING_CAPABILITIES.itemReminderRaidOnly = false
DEFAULT_SETTING_CAPABILITIES.itemBarDisabled = false
DEFAULT_SETTING_CAPABILITIES.hideClassEnhancements = false
DEFAULT_SETTING_CAPABILITIES.showExperienceFoodBadge = false
DEFAULT_SETTING_CAPABILITIES.redLimit = false
DEFAULT_SETTING_CAPABILITIES.blueLimit = false
DEFAULT_SETTING_CAPABILITIES.showQuestItems = false
DEFAULT_SETTING_CAPABILITIES.showCampTools = false

local BAR_SETTING_CAPABILITIES = {
    specialActionsGroup = {
        chargeRecoveryDisplay = true,
        visibility = true,
        hideSkyriding = true,
        size = true,
        spacing = true,
        skin = true,
        iconZoom = true,
        border = true,
        borderColor = true,
        background = true,
        backgroundColor = true,
        shadow = true,
        shadowColor = true,
        cooldownFade = true,
        cooldownTextSize = true,
        cooldownTextOffsetX = true,
        cooldownTextOffsetY = true,
        rangeMode = true,
        showHotkeys = true,
        hotkeySize = true,
        hotkeyOffsetX = true,
        hotkeyOffsetY = true,
        showCounts = true,
        countSize = true,
        countOffsetX = true,
        countOffsetY = true,
        showMacroNames = true,
        macroNameSize = true,
        macroNameOffsetX = true,
        macroNameOffsetY = true,
    },
    pet = {
        enabled = true,
        hideEmptySlots = true,
        visibility = true,
        hideSkyriding = true,
        buttons = true,
        size = true,
        spacing = true,
        alignment = true,
        rows = true,
        skin = true,
        iconZoom = true,
        border = true,
        borderColor = true,
        background = true,
        backgroundColor = true,
        shadow = true,
        shadowColor = true,
        cooldownFade = true,
        cooldownTextSize = true,
        cooldownTextOffsetX = true,
        cooldownTextOffsetY = true,
        rangeMode = true,
        showHotkeys = true,
        hotkeySize = true,
        hotkeyOffsetX = true,
        hotkeyOffsetY = true,
    },
    extraAction = {
        enabled = true,
        visibility = true,
        hideSkyriding = true,
        size = true,
        skin = true,
        iconZoom = true,
        border = true,
        borderColor = true,
        background = true,
        backgroundColor = true,
        shadow = true,
        shadowColor = true,
        cooldownFade = true,
        cooldownTextOffsetX = true,
        cooldownTextOffsetY = true,
        rangeMode = true,
        showHotkeys = true,
        hotkeySize = true,
        hotkeyOffsetX = true,
        hotkeyOffsetY = true,
        showCounts = true,
        countSize = true,
        countOffsetX = true,
        countOffsetY = true,
    },
    zoneAbility = {
        enabled = true,
        visibility = true,
        hideSkyriding = true,
        size = true,
        spacing = true,
        skin = true,
        iconZoom = true,
        border = true,
        borderColor = true,
        background = true,
        backgroundColor = true,
        shadow = true,
        shadowColor = true,
        cooldownFade = true,
        showCounts = true,
        countSize = true,
        countOffsetX = true,
        countOffsetY = true,
    },
    vehicleExit = {
        enabled = true,
        visibility = true,
        size = true,
        skin = true,
        border = true,
        borderColor = true,
        background = true,
        backgroundColor = true,
        shadow = true,
        shadowColor = true,
    },
}

SpecialSettings.retailCapabilities = {
    stance = {
        enabled = true,
        visibility = true,
        hideSkyriding = true,
        size = true,
        spacing = true,
        alignment = true,
        rows = true,
        skin = true,
        iconZoom = true,
        border = true,
        borderColor = true,
        background = true,
        backgroundColor = true,
        shadow = true,
        shadowColor = true,
        cooldownFade = true,
        cooldownTextSize = true,
        cooldownTextOffsetX = true,
        cooldownTextOffsetY = true,
        showHotkeys = true,
        hotkeySize = true,
        hotkeyOffsetX = true,
        hotkeyOffsetY = true,
    },
    extraAction = {
        enabled = true,
        visibility = true,
        hideSkyriding = true,
        size = true,
        skin = true,
        iconZoom = true,
        border = true,
        borderColor = true,
        background = true,
        backgroundColor = true,
        shadow = true,
        shadowColor = true,
        cooldownFade = true,
        cooldownTextSize = true,
        cooldownTextOffsetX = true,
        cooldownTextOffsetY = true,
        rangeMode = true,
        showHotkeys = true,
        hotkeySize = true,
        hotkeyOffsetX = true,
        hotkeyOffsetY = true,
        showCounts = true,
        countSize = true,
        countOffsetX = true,
        countOffsetY = true,
    },
    zoneAbility = {
        enabled = true,
        visibility = true,
        hideSkyriding = true,
        size = true,
        spacing = true,
        skin = true,
        iconZoom = true,
        border = true,
        borderColor = true,
        background = true,
        backgroundColor = true,
        shadow = true,
        shadowColor = true,
        cooldownFade = true,
        cooldownTextSize = true,
        cooldownTextOffsetX = true,
        cooldownTextOffsetY = true,
        showCounts = true,
        countSize = true,
        countOffsetX = true,
        countOffsetY = true,
    },
    vehicleExit = {
        enabled = true,
        visibility = true,
        size = true,
        skin = true,
        border = true,
        borderColor = true,
        background = true,
        backgroundColor = true,
        shadow = true,
        shadowColor = true,
    },
}

for _, id in ipairs({ "extraAction", "zoneAbility" }) do
    BAR_SETTING_CAPABILITIES[id].chargeRecoveryDisplay = true
    SpecialSettings.retailCapabilities[id].chargeRecoveryDisplay = true
end

function SpecialSettings:IsItemBar(barId)
    local yab = YUI.YActionBar
    local specialBars = yab and yab.SpecialBars
    return specialBars and specialBars.IsItemBar and specialBars:IsItemBar(barId) or false
end

local function GetSettingCapabilities(barId)
    if barId == "pet" then
        BAR_SETTING_CAPABILITIES.pet.hideEmptySlots = HasClientCapability("petEmptySlots")
    end
    local yab = YUI.YActionBar
    if SpecialSettings:IsItemBar(barId) or barId == "questItems" or barId == "aspects" or barId == "totems" or barId == "classTools"
        or (yab and yab.ClassTools and yab.ClassTools:IsClassBar(barId)) then
        local rule = yab and yab.SpecialBars and yab.SpecialBars:GetRule(barId)
        return rule and rule.capabilities or {}
    end
    if HasClientCapability("deterministicSpecialBars") and SpecialSettings.retailCapabilities[barId] then
        return SpecialSettings.retailCapabilities[barId]
    end
    return BAR_SETTING_CAPABILITIES[barId] or DEFAULT_SETTING_CAPABILITIES
end

local function IsSettingSupported(barId, key)
    if key == "skinId" or key == "skinOptions" then key = "skin" end
    local capabilities = GetSettingCapabilities(barId)
    return capabilities and capabilities[key] == true
end

local function AddSettingField(fields, barId, key, field)
    if IsSettingSupported(barId, key) then
        fields[#fields + 1] = field
    end
end

SpecialSettings.textTypeSettingKeys = {
    hotkey = "hotkeySize",
    count = "countSize",
    macro = "macroNameSize",
    cooldown = "cooldownTextSize",
    professionQuality = "professionQualitySize",
}

function SpecialSettings:IsTextTypeSupported(barId, textType)
    if textType == "professionQuality" and not HasClientCapability("professionQuality") then return false end
    local textStyle = YUI.YActionBar and YUI.YActionBar.TextStyle
    if (textType == "hotkey" or textType == "count" or textType == "cooldown")
        and textStyle and textStyle.IsSpecialBuiltinEnabled
        and not textStyle:IsSpecialBuiltinEnabled(barId, textType) then return false end
    local key = self.textTypeSettingKeys[textType]
    return key ~= nil and IsSettingSupported(barId, key)
end

function SpecialSettings:GetRegisteredTexts(barId)
    local textStyle = YUI.YActionBar and YUI.YActionBar.TextStyle
    return textStyle and textStyle.GetSpecialTexts and textStyle:GetSpecialTexts(barId)
end

function SpecialSettings:IsTextSettingsSupported(barId)
    local registered = self:GetRegisteredTexts(barId)
    return (registered and #registered > 0) or self:IsTextTypeSupported(barId, "hotkey")
        or self:IsTextTypeSupported(barId, "count")
        or self:IsTextTypeSupported(barId, "macro")
        or self:IsTextTypeSupported(barId, "cooldown")
        or self:IsTextTypeSupported(barId, "professionQuality")
end

function SpecialSettings:ShouldCopyPreviewTextGeometry(options)
    return not options or options.copyRealTextGeometry ~= false
end

function SpecialSettings:IsSettingsGroupSupported(barId, groupId)
    if groupId == "items" then
        return HasClientCapability("itemBars") and self:IsItemBar(barId)
    end
    if groupId == "class" then
        local yab = YUI.YActionBar
        return yab and yab.ClassTools and (barId == "classTools" or yab.ClassTools:IsClassBar(barId)) or false
    end
    if groupId == "text" then
        return self:IsTextSettingsSupported(barId)
    end
    return true
end

local BAR_BUTTON_LABELS = {
    main = "1",
    bar2 = "2",
    bar3 = "3",
    bar4 = "4",
    bar5 = "5",
    bar6 = "6",
    bar7 = "7",
    bar8 = "8",
}

local SPECIAL_BUTTON_WIDTHS = {
    stance = 74,
    pet = 68,
    possess = 86,
    extraAction = 74,
    zoneAbility = 74,
    vehicleExit = 96,
    specialActionsGroup = 110,
    questItems = 136,
    equipmentTools = 142,
    consumables = 120,
    classTools = 136,
    paladinBlessings = 168,
    mageTools = 152,
    aspects = 152,
    totems = 152,
}

local LAYOUT_SKIN_ASPECTS = {
    flatSquare = 1.35,
    flatRounded = 1.35,
    wideSquare = 10 / 9,
    wideRounded = 10 / 9,
}

local SPECIAL_PREVIEW_COUNTS = {
    pet = 10,
    stance = 10,
    possess = 10,
    extraAction = 1,
    zoneAbility = 2,
    vehicleExit = 1,
}

local PREVIEW_COLORS = {
    { 0.16, 0.22, 0.34 },
    { 0.24, 0.18, 0.27 },
    { 0.15, 0.27, 0.25 },
    { 0.17, 0.23, 0.33 },
    { 0.27, 0.18, 0.26 },
    { 0.15, 0.26, 0.24 },
    { 0.18, 0.23, 0.34 },
    { 0.25, 0.18, 0.27 },
    { 0.15, 0.26, 0.24 },
    { 0.17, 0.22, 0.32 },
    { 0.26, 0.18, 0.25 },
    { 0.15, 0.25, 0.25 },
}

T = function(key, fallback)
    local value = L and L[key]
    if value == nil or value == "" then return fallback or key end
    return value
end

CT = function(key, fallback)
    local value = LC and LC[key]
    if value == nil or value == "" then return fallback or key end
    return value
end

local function GetYAB()
    return YUI.YActionBar
end

local function GetDB()
    local yab = GetYAB()
    -- 设置可原地重置/复制字段，沿用完整规范化；游戏热路径使用 GetDB。
    if yab and yab.EnsureDB then return yab:EnsureDB() end
    return yab and yab.GetDB and yab:GetDB() or nil
end

function SpecialSettings:IsSpecialGroupBar(db, barId)
    if barId ~= self.specialGroupId then return false end
    local yab = GetYAB()
    local mode = yab and yab.GetSpecialGroupingMode and yab:GetSpecialGroupingMode(db)
        or db and db.specialGrouping and db.specialGrouping.mode
        or "independent"
    return mode ~= "independent"
        and db
        and db.specialGrouping
        and type(db.specialGrouping.config) == "table"
end

function SpecialSettings:GetSpecialGroupMembers(db)
    local yab = GetYAB()
    local mode = yab and yab.GetSpecialGroupingMode and yab:GetSpecialGroupingMode(db)
        or db and db.specialGrouping and db.specialGrouping.mode
        or "independent"
    if mode == "all" then
        return self.specialGroupOrder
    end
    if mode == "abilities" then
        return { "zoneAbility", "extraAction" }
    end
    return {}
end

function SpecialSettings:IsDeterministicSpecialPreview(barId)
    if barId == "pet" then return true end
    if not HasClientCapability("deterministicSpecialBars") then return false end
    return barId == "stance"
        or barId == "extraAction"
        or barId == "zoneAbility"
        or barId == "vehicleExit"
end

function SpecialSettings:GetBarLabelKey(barId, short)
    local prefix = short == true and "bar.short." or "bar."
    if barId == "stance" and HasClientCapability("ownedStanceButtons") then
        return prefix .. "stance.retail"
    end
    return prefix .. tostring(barId)
end

local function ClampNumber(value, minValue, maxValue, fallback)
    local numberValue = tonumber(value) or fallback or minValue
    if minValue and numberValue < minValue then numberValue = minValue end
    if maxValue and numberValue > maxValue then numberValue = maxValue end
    return numberValue
end

function SpecialSettings:GetLayoutButtonCount(barId, cfg, snapshot)
    local yab = GetYAB()
    if SpecialSettings:IsItemBar(barId) then
        return ClampNumber(yab.SpecialBars:GetPreviewButtonCount(barId, cfg, snapshot), 1, 12, 1)
    end
    if barId == "classTools" and yab.ClassTools then
        cfg = yab.ClassTools:GetPreviewConfig(barId)
        barId = yab.ClassTools:GetPreviewBarId(barId)
        if barId == "mageTools" then return math.max(#yab.MageTools:GetButtonKeys(cfg), 1) end
        if not yab.UtilityTools and barId == "aspects" and yab.SpecialBars:GetPlayerClassToken() ~= "HUNTER" then
            return cfg.showPetUtilities ~= false and 7 or 6
        end
    end
    if barId == "aspects" and yab.UtilityTools then return math.max(#yab.UtilityTools:GetPreviewKeys(barId, cfg), 1) end
    if yab.UtilityTools and yab.ClassTools:IsClassBar(barId) then return math.max(yab.UtilityTools:GetPreviewButtonCount(barId, cfg), 1) end
    if barId == "questItems" then
        return math.max((cfg.showQuestItems ~= false and 3 or 0) + (cfg.showCampTools ~= false and 5 or 0), 1)
    end
    local specialBars = yab and yab.SpecialBars
    if barId == "aspects" and specialBars and specialBars.GetPreviewButtonCount then
        return ClampNumber(specialBars:GetPreviewButtonCount(barId, cfg, snapshot), 1, 12, 1)
    end
    if specialBars and specialBars.GetRuntimeButtonCount then
        local count = specialBars:GetRuntimeButtonCount(barId, cfg, snapshot)
        if count then return ClampNumber(count, 1, 12, 1) end
    end
    return ClampNumber(snapshot and snapshot.buttons or cfg and cfg.buttons, 1, 12, 12)
end

local function IsAlignmentEffective(barId, cfg, snapshot)
    if not IsSettingSupported(barId, "alignment") then return false end
    local count = SpecialSettings:GetLayoutButtonCount(barId, cfg, snapshot)
    local rows = ClampNumber(snapshot and snapshot.rows or cfg and cfg.rows, 1, count, 1)
    if rows <= 1 then return false end
    local columns = math.max(math.ceil(count / rows), 1)
    return columns > 1 and (count % columns) ~= 0
end

local function CopyValue(value)
    local yab = GetYAB()
    if yab and yab.CopyValue then
        return yab:CopyValue(value)
    end
    if type(value) ~= "table" then return value end
    local result = {}
    for key, item in pairs(value) do
        result[key] = CopyValue(item)
    end
    return result
end

local function GetDefaultBar(barId)
    local yab = GetYAB()
    if not yab or not yab.Defaults then return nil end
    if yab.Defaults.bars and yab.Defaults.bars[barId] then
        return yab.Defaults.bars[barId]
    end
    if yab.Defaults.specialBars and yab.Defaults.specialBars[barId] then
        return yab.Defaults.specialBars[barId]
    end
    if barId == SpecialSettings.specialGroupId
        and yab.Defaults.specialGrouping
        and yab.Defaults.specialGrouping.config then
        return yab.Defaults.specialGrouping.config
    end
    return nil
end

local function IsOrdinaryBar(db, barId)
    return db and db.bars and db.bars[barId] ~= nil
end

local function IsSpecialBar(db, barId)
    return db and db.specialBars and db.specialBars[barId] ~= nil
end

local function IsSettingsSpecialBarVisible(yab, barId)
    if SpecialSettings:IsItemBar(barId) then return HasClientCapability("itemBars") end
    if barId == "aspects" or barId == "totems" or barId == "mageTools" or barId == "classTools" then
        return yab and yab.Client and yab.Client.classBars == true
    end
    if barId == "questItems" then return yab and yab.Client and yab.Client.questItems == true end
    if barId == "possess" and yab and yab.Adapter and yab.Adapter.UseMainActionBarForPossess then
        return not yab.Adapter:UseMainActionBarForPossess()
    end
    return true
end

local function IsClassBarSamplePreview(barId)
    local yab = GetYAB()
    if not (yab and yab.Client and yab.Client.classBars == true) then return false end
    if barId == "classTools" or barId == "mageTools" then return true end
    if barId == "aspects" and yab.UtilityTools then return true end
    if yab.ClassTools and yab.ClassTools:IsClassBar(barId) and barId ~= "aspects" and barId ~= "totems" then return true end
    if barId ~= "aspects" and barId ~= "totems" then return false end
    return yab.SpecialBars:GetPlayerClassToken() ~= (barId == "aspects" and "HUNTER" or "SHAMAN")
end

local function GetSettingsSpecialBarOrder(yab, db)
    local source = yab and yab.SPECIAL_BAR_ORDER or {}
    local order = {}
    db = db or GetDB()
    local mode = yab and yab.GetSpecialGroupingMode and yab:GetSpecialGroupingMode(db)
        or db and db.specialGrouping and db.specialGrouping.mode
        or "independent"
    for _, barId in ipairs(source) do
        if barId ~= "extraAction" and barId ~= "zoneAbility" and barId ~= "vehicleExit" and barId ~= "questItems"
            and IsSettingsSpecialBarVisible(yab, barId) then
            order[#order + 1] = barId
        end
    end
    if mode == "independent" then
        order[#order + 1] = "extraAction"
        order[#order + 1] = "zoneAbility"
        order[#order + 1] = "vehicleExit"
    else
        order[#order + 1] = SpecialSettings.specialGroupId
        if mode == "abilities" then
            order[#order + 1] = "vehicleExit"
        end
    end
    if HasClientCapability("questItems") then order[#order + 1] = "questItems" end
    return yab and yab.ClassTools and yab.ClassTools:GetSettingsOrder(order, db) or order
end

local function IsSelectableBar(db, barId)
    if IsOrdinaryBar(db, barId) then return true end
    if SpecialSettings:IsSpecialGroupBar(db, barId) then return true end
    if IsSpecialBar(db, barId) then
        local yab = GetYAB()
        local mode = yab and yab.GetSpecialGroupingMode and yab:GetSpecialGroupingMode(db)
            or db and db.specialGrouping and db.specialGrouping.mode
            or "independent"
        if yab and yab.IsSpecialBarGrouped and yab:IsSpecialBarGrouped(barId, mode) then
            return false
        end
        if yab and yab.ClassTools then
            if barId == "classTools" then return yab.ClassTools:HasSharedClasses(db) end
            if yab.ClassTools:IsClassBar(barId) then return yab.ClassTools:IsIndependent(barId, db) end
        end
        return IsSettingsSpecialBarVisible(GetYAB(), barId)
    end
    return false
end

local function GetBarConfig(db, barId)
    if IsOrdinaryBar(db, barId) then
        return db.bars[barId], "normal", db.bars
    end
    if IsSpecialBar(db, barId) then
        return db.specialBars[barId], "special", db.specialBars
    end
    if SpecialSettings:IsSpecialGroupBar(db, barId) then
        return db.specialGrouping.config, "specialGroup", nil
    end
    return nil, nil, nil
end

local function SelectSettingsBar(db, barId, preferPlayerClass)
    barId = barId ~= nil and tostring(barId) or nil
    local yab = GetYAB()
    if yab and yab.ClassTools then
        local tools = yab.ClassTools
        if preferPlayerClass and barId == "classTools"
            and not SpecialSettings:IsSettingsGroupSupported(selectedBarId, "class") then
            barId = tools:SelectClass(yab.SpecialBars:GetPlayerClassToken(), db)
                or tools:SelectClass(tools.previewClass, db) or barId
        elseif tools:IsClassBar(barId) then
            for _, class in ipairs(tools.classOrder) do
                if tools.classes[class] == barId then
                    barId = tools:SelectClass(class, db)
                    break
                end
            end
        end
        barId = tools:GetSettingsBarId(barId, db)
    end
    if barId and IsSelectableBar(db, barId) then
        selectedBarId = barId
        return true
    end
    return false
end

local function GetOrderForGroup(group)
    local yab = GetYAB()
    if group == "special" then
        return GetSettingsSpecialBarOrder(yab, GetDB())
    end
    return yab and yab.BAR_ORDER or {}
end

local function EnsureSelectedBar(db)
    local yab = GetYAB()
    if yab and yab.ClassTools then selectedBarId = yab.ClassTools:GetSettingsBarId(selectedBarId, db) end
    if IsSelectableBar(db, selectedBarId) then
        return selectedBarId
    end
    local order = yab and yab.BAR_ORDER or {}
    for _, barId in ipairs(order) do
        if IsOrdinaryBar(db, barId) then
            selectedBarId = barId
            return barId
        end
    end
    for _, barId in ipairs(GetSettingsSpecialBarOrder(yab, db)) do
        if IsSelectableBar(db, barId) then
            selectedBarId = barId
            return barId
        end
    end
    return selectedBarId
end

local function GetBarLabel(barId, cfg)
    return T(SpecialSettings:GetBarLabelKey(barId, false), cfg and cfg.label or tostring(barId))
end

local function BeginSliderDiagnosticPhase(name)
    local form = GUI2 and GUI2.Form
    if form and type(form.BeginSliderDiagnosticPhase) == "function" then
        return form:BeginSliderDiagnosticPhase(name)
    end
    return nil
end

local function EndSliderDiagnosticPhase(token)
    if not token then return end
    local form = GUI2 and GUI2.Form
    if form and type(form.EndSliderDiagnosticPhase) == "function" then
        form:EndSliderDiagnosticPhase(token)
    end
end

local function SyncConfigSnapshot(db, barId, scope)
    if barId == SpecialSettings.specialGroupId then return end
    local yab = GetYAB()
    local manager = yab and yab.BarManager
    if manager and manager.RefreshConfigSnapshot then
        manager:RefreshConfigSnapshot(barId, db)
    end
    if scope == "itemReminder" then
        local context = yab and yab.ItemBarContext
        if context and context.RefreshReminderPolicy then context:RefreshReminderPolicy() end
    elseif manager and manager.runtimeActive then
        if scope == "itemFlyout" and yab.ItemBars then
            yab.ItemBars:QueueFlyoutRefresh(barId)
        elseif manager.QueueSettingsRefresh then
            manager:QueueSettingsRefresh(barId, scope or "full")
        else
            if manager.ApplyVisibility then
                manager:ApplyVisibility()
            end
            if manager.QueueFullRefresh then
                manager:QueueFullRefresh("settings")
            end
        end
    end
end

local function AutoSaveCurrentConfigSet(reason)
    local yab = GetYAB()
    local configSets = yab and yab.ConfigSets
    if configSets and type(configSets.SaveActive) == "function" then
        configSets:SaveActive(reason or "settings", S.YActionBarModule)
    end
end

local function PatchConfigSetSettings(barId, values, reason)
    local yab = GetYAB()
    local configSets = yab and yab.ConfigSets
    if not (configSets and type(configSets.SaveActiveSettings) == "function") then
        return nil, "config-sets-unavailable"
    end
    local autosavePhase = BeginSliderDiagnosticPhase("autosave")
    local result, code, detail = configSets:SaveActiveSettings(
        barId,
        values,
        reason or "settings",
        S.YActionBarModule
    )
    EndSliderDiagnosticPhase(autosavePhase)
    return result, code, detail
end

local function PatchConfigSetSetting(barId, field, value, reason)
    return PatchConfigSetSettings(
        barId,
        {
            { field = field, value = value },
        },
        reason or ("settings:" .. tostring(field))
    )
end

local function PatchGlobalConfigSetSetting(section, field, value, reason)
    local yab = GetYAB()
    local configSets = yab and yab.ConfigSets
    if not (configSets and type(configSets.SaveActiveGlobalSetting) == "function") then
        return nil, "config-sets-unavailable"
    end
    return configSets:SaveActiveGlobalSetting(
        section,
        field,
        value,
        reason or ("settings:" .. tostring(field)),
        S.YActionBarModule
    )
end

local function SyncAllConfigSnapshots(db)
    local yab = GetYAB()
    local manager = yab and yab.BarManager
    if manager and manager.RefreshConfigSnapshots then
        manager:RefreshConfigSnapshots(db)
    end
    if manager and manager.ApplyVisibility then
        manager:ApplyVisibility()
    end
    if manager and manager.runtimeActive and manager.QueueFullRefresh then
        manager:QueueFullRefresh("settings")
    end
end

local function ApplyStructuralRefresh(db, barId, reason)
    local result
    if barId == SpecialSettings.specialGroupId then
        local yab = GetYAB()
        local manager = yab and yab.BarManager
        if manager and manager.RefreshSpecialGroupingRuntime then
            result = manager:RefreshSpecialGroupingRuntime(
                db,
                reason or "settings:special-group"
            )
        else
            result = true
        end
    else
        local yab = GetYAB()
        if yab then
            local manager = yab.BarManager
            if manager and manager.RefreshConfigSnapshot then
                manager:RefreshConfigSnapshot(barId, db)
            end
            if manager and manager.ApplyBarStructureChange then
                result = manager:ApplyBarStructureChange(barId, reason or "settings")
            elseif yab.Refresh then
                result = yab:Refresh(reason or "settings")
            end
        end
    end
    return result
end

local function SyncSelectedConfigSnapshot(scope, previewReason)
    if selectedBarId == SpecialSettings.specialGroupId then
        local db = GetDB()
        local yab = GetYAB()
        local manager = yab and yab.BarManager
        local configPhase = BeginSliderDiagnosticPhase("config")
        if previewReason == "text-position" then
            for _, memberId in ipairs(manager and manager.specialGroupOrder or {}) do
                SyncConfigSnapshot(db, memberId, "visual")
            end
        elseif manager and manager.RefreshSpecialGroupingRuntime then
            manager:RefreshSpecialGroupingRuntime(db, "settings:special-group-" .. tostring(scope or "full"))
        end
        EndSliderDiagnosticPhase(configPhase)
        local previewPhase = BeginSliderDiagnosticPhase("preview")
        if RefreshPreviewOnly then
            RefreshPreviewOnly(previewReason or scope or "full")
        end
        EndSliderDiagnosticPhase(previewPhase)
        return
    end
    local configPhase = BeginSliderDiagnosticPhase("config")
    SyncConfigSnapshot(GetDB(), selectedBarId, scope)
    EndSliderDiagnosticPhase(configPhase)
    local previewPhase = BeginSliderDiagnosticPhase("preview")
    if RefreshPreviewOnly then
        RefreshPreviewOnly(previewReason or scope or "full")
    end
    EndSliderDiagnosticPhase(previewPhase)
end

local function SetSetting(cfg, key, value, refreshScope, deferSave)
    if cfg then
        cfg[key] = value
        if selectedBarId == SpecialSettings.specialGroupId then
            SyncSelectedConfigSnapshot(refreshScope or "full")
            if deferSave ~= true then
                PatchConfigSetSetting(
                    selectedBarId,
                    key,
                    cfg[key],
                    "settings:" .. tostring(key)
                )
            end
            return
        end
        if refreshScope == "structure" then
            ApplyStructuralRefresh(GetDB(), selectedBarId, "settings:" .. tostring(key))
            if RefreshPreviewOnly then
                RefreshPreviewOnly(refreshScope or "structure")
            end
        else
            SyncSelectedConfigSnapshot(refreshScope or "full")
        end
        if deferSave ~= true then
            PatchConfigSetSetting(
                selectedBarId,
                key,
                cfg[key],
                "settings:" .. tostring(key)
            )
        end
    end
end

local function CopySettings(source, target, targetBarId, sourceBarId)
    if type(source) ~= "table" or type(target) ~= "table" then return end
    local capabilities = GetSettingCapabilities(targetBarId)
    local itemSource = SpecialSettings:IsItemBar(sourceBarId)
    local itemTarget = SpecialSettings:IsItemBar(targetBarId)
    for _, key in ipairs(SETTING_FIELDS) do
        local capabilityKey = TEXT_COLOR_CAPABILITIES[key] or key
        local barMap = key == "itemBarDisabled" or key == "classToolOrder" or key == "classToolDisabled"
            or key == "classToolSelected" or key == "teamBlessings" or key == "aspectOrder" or key == "ammoThreshold"
        local itemCopy = not (itemSource or itemTarget) or not sourceBarId or sourceBarId == targetBarId
            or (IsSettingSupported(sourceBarId, capabilityKey) and (key ~= "flyoutDirection" or itemTarget or source[key] ~= "auto"))
        if itemCopy and capabilities[capabilityKey] == true and (not barMap or not sourceBarId or sourceBarId == targetBarId) then
            target[key] = CopyValue(source[key])
        end
    end
    if sourceBarId == targetBarId then
        local styles
        if type(source.specialText) == "table" then
            for _, spec in ipairs(SpecialSettings:GetRegisteredTexts(targetBarId) or {}) do
                if type(source.specialText[spec.id]) == "table" then
                    styles = styles or {}
                    styles[spec.id] = CopyValue(source.specialText[spec.id])
                end
            end
        end
        target.specialText = styles
    end
end

local function ResetSettingsToDefault(barId, cfg)
    local defaults = GetDefaultBar(barId)
    if not defaults or not cfg then return end
    editorState.specialTextEpoch = (editorState.specialTextEpoch or 0) + 1
    CopySettings(defaults, cfg, barId, barId)
    local tools = GetYAB().ClassTools
    if tools and (barId == "classTools" or tools:IsClassBar(barId)) then
        tools:ResetClassOptions(tools:GetPreviewBarId(barId))
    end
    if barId == SpecialSettings.specialGroupId then
        cfg.growthDirection = defaults.growthDirection
        cfg.groupAlignment = defaults.groupAlignment
        local yab = GetYAB()
        local manager = yab and yab.BarManager
        if manager and manager.RefreshSpecialGroupingRuntime then
            manager:RefreshSpecialGroupingRuntime(GetDB(), "settings:special-group-reset")
        end
        if RefreshPreviewOnly then RefreshPreviewOnly("structure") end
        AutoSaveCurrentConfigSet("settings:special-group-reset")
        return
    end
    ApplyStructuralRefresh(GetDB(), barId, "settings:reset")
    AutoSaveCurrentConfigSet("settings:reset")
end

local function BuildOptions(keys)
    local commonShapeKeys = {
        ["skin.square"] = "common.shape.square",
        ["skin.rounded_square"] = "common.shape.rounded_square",
        ["skin.flat_square"] = "common.shape.flat_square",
        ["skin.flat_rounded"] = "common.shape.flat_rounded",
        ["skin.wide_square"] = "common.shape.wide_square",
        ["skin.wide_rounded"] = "common.shape.wide_rounded",
        ["skin.circle"] = "common.shape.circle",
    }
    local options = {}
    for _, key in ipairs(keys) do
        local commonKey = commonShapeKeys[key]
        options[#options + 1] = {
            text = commonKey
                and CT(commonKey, key)
                or T("settings.option." .. key, key),
            value = key,
        }
    end
    return options
end



local SKIN_OPTION_KEYS = {
    "skin.square",
    "skin.rounded_square",
    "skin.flat_square",
    "skin.flat_rounded",
    "skin.wide_square",
    "skin.wide_rounded",
    "skin.circle",
}
local EXTRA_ACTION_SKIN_OPTION_KEYS = {
    "skin.blizzard",
    "skin.square",
    "skin.rounded_square",
    "skin.flat_square",
    "skin.flat_rounded",
    "skin.wide_square",
    "skin.wide_rounded",
    "skin.circle",
}

local BORDER_OPTION_KEYS = {
    "border.none",
    "border.thin",
    "border.medium",
    "border.thick",
    "border.extra_thick",
}

local BACKGROUND_OPTION_KEYS = {
    "background.transparent",
    "background.solid",
    "background.blizzard",
}

local RANGE_OPTION_KEYS = {
    "range.none",
    "range.red",
}

local ALIGNMENT_OPTION_KEYS = {
    "alignment.left",
    "alignment.center",
    "alignment.right",
}

local PRESSED_EFFECT_OPTION_KEYS = {
    "pressed_effect.darken",
    "pressed_effect.inner_glow",
}

local TOOLTIP_MODE_OPTION_KEYS = {
    "tooltip_mode.always",
    "tooltip_mode.out_of_combat",
}

local SPECIAL_GROUPING_OPTION_KEYS = {
    "special_grouping.independent",
    "special_grouping.all",
    "special_grouping.abilities",
}

local VALUE_MAP = {
    ["visibility.hidden"] = "hidden",
    ["visibility.always"] = "always",
    ["visibility.mouseover"] = "mouseover",
    ["visibility.combat"] = "combat",
    ["visibility.out_of_combat"] = "outOfCombat",
    ["visibility.mounted"] = "mounted",
    ["visibility.unmounted"] = "unmounted",
    ["skin.blizzard"] = "blizzard",
    ["skin.square"] = "square",
    ["skin.rounded_square"] = "roundedSquare",
    ["skin.flat_square"] = "flatSquare",
    ["skin.flat_rounded"] = "flatRounded",
    ["skin.wide_square"] = "wideSquare",
    ["skin.wide_rounded"] = "wideRounded",
    ["skin.circle"] = "circle",
    ["border.none"] = "none",
    ["border.thin"] = "thin",
    ["border.medium"] = "medium",
    ["border.thick"] = "thick",
    ["border.extra_thick"] = "extraThick",
    ["background.transparent"] = "transparent",
    ["background.solid"] = "black",
    ["background.blizzard"] = "blizzard",
    ["range.none"] = "none",
    ["range.red"] = "red",
    ["alignment.left"] = "left",
    ["alignment.center"] = "center",
    ["alignment.right"] = "right",
    ["pressed_effect.darken"] = "darken",
    ["pressed_effect.inner_glow"] = "innerGlow",
    ["tooltip_mode.always"] = "always",
    ["tooltip_mode.out_of_combat"] = "outOfCombat",
    ["special_grouping.independent"] = "independent",
    ["special_grouping.all"] = "all",
    ["special_grouping.abilities"] = "abilities",
    ["growth_direction.up"] = "up",
    ["growth_direction.down"] = "down",
    ["growth_direction.left"] = "left",
    ["growth_direction.right"] = "right",
    ["group_alignment.start"] = "start",
    ["group_alignment.center"] = "center",
    ["group_alignment.end"] = "end",
}

local function BuildMappedOptions(keys)
    local options = BuildOptions(keys)
    for _, option in ipairs(options) do
        option.value = VALUE_MAP[option.value] or option.value
    end
    return options
end

local function GetSkinOptionKeys(barId)
    if barId == "extraAction" then
        return EXTRA_ACTION_SKIN_OPTION_KEYS
    end
    return SKIN_OPTION_KEYS
end

local function GetDefaultSkin(barId)
    if barId == "extraAction" then
        return "blizzard"
    end
    return "square"
end

local ShowCopySourcePopup
local ShowCopyTargetsPopup

local function SettingsIcon(name)
    if GUI2 and GUI2.GetSettingsIcon then
        return GUI2:GetSettingsIcon(name)
    end
    return nil
end

local function CreateButton(parent, text, width, onClick, tone, height, iconName)
    return GUI2.Form:CreateButton(parent, {
        text = text,
        width = width,
        height = height or 26,
        tone = tone or "accent",
        microIcon = iconName,
        iconSize = iconName and 16 or nil,
        contentAlign = iconName and "center" or nil,
        onClick = onClick,
    })
end

local function CreateTextLink(parent, text, width, onClick)
    if GUI2.Form and GUI2.Form.CreateTextLink then
        return GUI2.Form:CreateTextLink(parent, {
            text = text,
            width = width,
            onClick = onClick,
        })
    end
    return CreateButton(parent, text, width, onClick, "default", 22)
end

local function CreateSelectorItem(parent, text, width, enabled, selected, onClick, maxWidth)
    local button = CreateButton(parent, "", width, onClick, "default", 24)
    if button.text then button.text:SetText("") end
    if button.SetSelected then button:SetSelected(selected == true) end

    local dotInset, labelGap, labelInset = 10, 8, 6
    local dot = GUI2:CreateFrame(button, { width = SELECTOR_DOT_SIZE, height = SELECTOR_DOT_SIZE })
    dot:SetPoint("LEFT", button, "LEFT", dotInset, 0)
    local dotTexture = dot:CreateTexture(nil, "ARTWORK")
    dotTexture:SetAllPoints()
    local colorKey = enabled == false and "color.text.disabled" or "color.state.success"
    local r, g, b, a = GUI2:GetColor(colorKey)
    dotTexture:SetColorTexture(r or 1, g or 1, b or 1, a == nil and 1 or a)
    dot.texture = dotTexture

    local label = GUI2:CreateText(button, text or "", "font.size.md", enabled == false and "color.text.disabled" or "color.text.accent", "LEFT")
    if maxWidth then
        local measure = label.GetUnboundedStringWidth or label.GetStringWidth
        local textWidth = math.ceil(measure(label))
        button:SetWidth(math.min(maxWidth, math.max(width, dotInset + SELECTOR_DOT_SIZE + labelGap + textWidth + labelInset)))
    end
    label:SetPoint("LEFT", dot, "RIGHT", labelGap, 0)
    label:SetPoint("RIGHT", button, "RIGHT", -labelInset, 0)
    label:SetJustifyH("LEFT")
    label:SetWordWrap(false)
    button.yabSelectorDot = dot
    button.yabSelectorLabel = label
    return button
end

local function TrackPreviewButton(button)
    if not button then return end
    editorState.previewButtons = editorState.previewButtons or {}
    editorState.previewButtons[#editorState.previewButtons + 1] = button
end

local function ReleasePreviewButtons()
    local buttons = editorState.previewButtons
    if type(buttons) ~= "table" then return end
    editorState.previewButtons = nil
    local yab = GetYAB()
    local visuals = yab and yab.Visuals
    local classTools = yab and yab.ClassTools
    for index = 1, #buttons do
        local button = buttons[index]
        if button then
            if classTools and button.classToolKey then classTools:CancelDrag(button) end
            if button.yabAmmoPreviewGlow then button.yabAmmoPreviewGlow:SetGlowShown(false) end
            if visuals and visuals.ReleaseButton then
                visuals:ReleaseButton(button)
            end
            if visuals and visuals.buttons then
                visuals.buttons[button] = nil
            end
            if button.Hide then button:Hide() end
        end
        buttons[index] = nil
    end
end

local function StopModePromptPulse()
    local group = editorState.modePromptPulse
    if group and group.Stop then
        group:Stop()
    end
    if group and editorState.modePromptLabel and editorState.modePromptLabel.SetAlpha then
        editorState.modePromptLabel:SetAlpha(1)
    end
    editorState.modePromptPulse = nil
    editorState.modePromptLabel = nil
end

-- 仅用于本页不再复用的子树。先触发隐藏清理，再整体注销，遮罩和纹理始终同父。
local function ReleaseEditorWidget(key, scaleWindow)
    local root = editorState[key]
    if not root then return end
    editorState[key] = nil
    if root.gui2Released then return end
    if root:IsShown() then root:Hide() end
    if scaleWindow and S.UnregisterScaleWindow then S:UnregisterScaleWindow(root) end
    GUI2:ReleaseWidgetTree(root)
    root:SetParent(nil)
end

local function ClearPreviewTransientState()
    if editorState.dragFrame and editorState.dragFrame.StopMovingOrSizing then
        editorState.dragFrame:StopMovingOrSizing()
    end
    editorState.dragFrame = nil
    editorState.dragging = nil
    editorState.dragContext = nil
    StopModePromptPulse()
    ReleasePreviewButtons()
    if EffectPreview.Hide then EffectPreview:Hide() end
    ReleaseEditorWidget("selectorMenu")
    ReleaseEditorWidget("copyMenu")
    if GameTooltip then GameTooltip:Hide() end
end

local function CleanupPreviewEditor(preserveState)
    local mode = editorState.mode
    -- 关闭编辑器可能回调刷新，先断开旧页的预览入口。整页由 ClearConfig 统一注销。
    editorState.owner = nil
    editorState.previewParent = nil
    ClearPreviewTransientState()
    ReleaseEditorWidget("copyPopup", true)
    if CloseTextSettingsPopover then CloseTextSettingsPopover(true) end
    if preserveState then
        editorState.mode = mode or PREVIEW_MODE_PREVIEW
    else
        editorState.mode = PREVIEW_MODE_PREVIEW
        editorState.panX = 0
        editorState.panY = 0
    end
    editorState.previewFrame = nil
    editorState.previewContent = nil
    editorState.previewDb = nil
    editorState.previewBarId = nil
    editorState.previewWidth = nil
    editorState.previewOnRerender = nil
    return true
end

local function ResetEditorForBarChange()
    CleanupPreviewEditor()
    editorState.panX = 0
    editorState.panY = 0
end

local function GetPreviewBindingText(barId, index, realButton, classToolKey)
    local yab = GetYAB()
    local keybinds = yab and yab.Keybinds
    if not (keybinds and keybinds.GetBindingText) then
        return ""
    end
    if barId == "consumables" and keybinds.GetConsumablePreviewBindingText then
        return keybinds:GetConsumablePreviewBindingText(index) or ""
    end
    local factory = yab.SecureFactory
    local meta = realButton and factory and factory.GetButtonMeta and factory:GetButtonMeta(realButton)
    local buttonKey = meta and meta.buttonKey
    if not buttonKey and classToolKey and yab.ClassTools and yab.ClassTools:IsClassBar(barId) then
        local key = classToolKey
        if barId == "aspects" then key = tonumber(key:match("^aspect(%d+)$")) or key
        elseif barId == "totems" then key = ({ fire=1, earth=2, water=3, air=4 })[key] or key end
        buttonKey = barId .. "." .. key
    end
    buttonKey = buttonKey or (keybinds.GetButtonKey and keybinds:GetButtonKey(barId, index))
        or (tostring(barId) .. "." .. tostring(index))
    return keybinds:GetBindingText(buttonKey) or ""
end

local function BuildModePromptText()
    return T("settings.preview.title", "预览")
end

local function StartModePromptPulse(label)
    StopModePromptPulse()
    editorState.modePromptLabel = label
end

local function GetPreviewSnapshot(db, barId, cfg)
    if barId == SpecialSettings.specialGroupId then
        return GUI2.IconSkins:ApplyRecipe(CopyValue(cfg or {}), "Flare")
    end
    local yab = GetYAB()
    local manager = yab and yab.BarManager
    local snapshot = manager and manager.RefreshConfigSnapshot and manager:RefreshConfigSnapshot(barId, db) or nil
    if not snapshot and manager and manager.GetConfigSnapshot then
        snapshot = manager:GetConfigSnapshot(barId)
    end
    local previewSnapshot = snapshot or cfg or {}
    local specialBars = yab and yab.SpecialBars
    if specialBars and specialBars.NormalizeConfigSnapshot and not IsOrdinaryBar(db, barId) then
        previewSnapshot = CopyValue(previewSnapshot)
        previewSnapshot.barId = barId
        specialBars:NormalizeConfigSnapshot(barId, previewSnapshot, cfg)
    end
    return previewSnapshot
end

local function BuildPreviewCountText(state, snapshot)
    if not state or state.hasAction ~= true then return "" end
    if snapshot and snapshot.showCounts == false then return "" end
    local display = state.displayCount
    if display ~= nil and display ~= "" then
        if type(display) == "number" or type(display) == "string" then
            return tostring(display)
        end
        return display
    end
    local count = type(state.count) == "number" and state.count or 0
    return count > 1 and tostring(count) or ""
end

local function BuildPreviewNameText(state, snapshot)
    if snapshot and snapshot.showMacroNames == false then return "" end
    return type(state and state.macroText) == "string" and state.macroText or ""
end

local function GetPreviewRecord(barId)
    local yab = GetYAB()
    if barId == "questItems" then return yab and yab.QuestItems and yab.QuestItems.record end
    local manager = yab and yab.BarManager
    return manager and manager.bars and manager.bars[barId] or nil
end

local function GetPreviewRecordButton(record, index)
    if not record then return nil end
    if record.classToolPrepared and GetYAB().ClassTools then return GetYAB().ClassTools:GetLayoutButtons(record)[index] end
    if record.externalButtons and record.externalButtons[index] then
        return record.externalButtons[index]
    end
    return record.buttons and record.buttons[index] or nil
end

local function CountPreviewRecordButtons(record)
    if not record then return 0 end
    local external = record.externalButtons and #record.externalButtons or 0
    local ordinary = record.buttons and #record.buttons or 0
    return math.max(external, ordinary)
end

local function GetPreviewButtonDimensions(snapshot, cfg, realButton)
    local width, height
    local liveGeometrySafe = true
    if realButton then
        width, liveGeometrySafe = PreviewSafety:GetNumber(realButton, realButton.GetWidth)
        local heightSafe
        height, heightSafe = PreviewSafety:GetNumber(realButton, realButton.GetHeight)
        liveGeometrySafe = liveGeometrySafe and heightSafe
    end
    local size = PreviewSafety:Number(snapshot and snapshot.size)
        or PreviewSafety:Number(cfg and cfg.size)
        or width
        or 36
    if not (width and width > 0) then
        width = size
    end
    if not (height and height > 0) then
        height = size
        local aspect = LAYOUT_SKIN_ASPECTS[snapshot and snapshot.skin]
        if aspect then
            height = math.floor((size / aspect) + 0.5)
            if height < 1 then height = 1 end
        end
    end
    return width, height, size, liveGeometrySafe
end

function SpecialSettings:BuildSpecialGroupPreviewLayout(db, cfg, snapshot)
    local members = self:GetSpecialGroupMembers(db)
    local spacing = ClampNumber(snapshot and snapshot.spacing or cfg and cfg.spacing, -10, 64, 4)
    local buttonWidth, buttonHeight, visualSize = GetPreviewButtonDimensions(snapshot, cfg, nil)
    local yab = GetYAB()
    local direction = yab and yab.NormalizeSpecialGroupGrowthDirection
        and yab:NormalizeSpecialGroupGrowthDirection(cfg and cfg.growthDirection)
        or cfg and cfg.growthDirection
        or "up"
    local alignment = yab and yab.NormalizeSpecialGroupAlignment
        and yab:NormalizeSpecialGroupAlignment(cfg and cfg.groupAlignment)
        or cfg and cfg.groupAlignment
        or "center"
    local vertical = direction == "up" or direction == "down"
    local units = {}
    local mainLength = 0
    local crossLength = 1
    for _, memberBarId in ipairs(members) do
        local memberConfig = db and db.specialBars and db.specialBars[memberBarId]
        if not memberConfig or memberConfig.enabled ~= false then
            local memberCount = memberBarId == "zoneAbility" and 2 or 1
            for memberIndex = 1, memberCount do
                units[#units + 1] = {
                    barId = memberBarId,
                    memberIndex = memberIndex,
                    width = buttonWidth,
                    height = buttonHeight,
                }
                mainLength = mainLength + (vertical and buttonHeight or buttonWidth)
                crossLength = math.max(crossLength, vertical and buttonWidth or buttonHeight)
            end
        end
    end
    if #units > 1 then
        mainLength = mainLength + spacing * (#units - 1)
    end
    mainLength = math.max(mainLength, 1)
    local width = vertical and crossLength or mainLength
    local height = vertical and mainLength or crossLength
    local positions = {}
    local cursor = (direction == "up" or direction == "left") and mainLength or 0
    for _, unit in ipairs(units) do
        local unitX = 0
        local unitY = 0
        if vertical then
            if alignment == "center" then
                unitX = (width - unit.width) * 0.5
            elseif alignment == "end" then
                unitX = width - unit.width
            end
            if direction == "up" then
                cursor = cursor - unit.height
                unitY = cursor
                cursor = cursor - spacing
            else
                unitY = cursor
                cursor = cursor + unit.height + spacing
            end
        else
            if alignment == "center" then
                unitY = (height - unit.height) * 0.5
            elseif alignment == "end" then
                unitY = height - unit.height
            end
            if direction == "left" then
                cursor = cursor - unit.width
                unitX = cursor
                cursor = cursor - spacing
            else
                unitX = cursor
                cursor = cursor + unit.width + spacing
            end
        end
        positions[#positions + 1] = {
            memberBarId = unit.barId,
            memberIndex = unit.memberIndex,
            x = unitX,
            y = -unitY,
            width = buttonWidth,
            height = buttonHeight,
            visualSize = visualSize,
        }
    end
    return {
        count = #positions,
        width = math.max(width, 1),
        height = math.max(height, 1),
        positions = positions,
        fromRecord = false,
    }
end

function SpecialSettings:IsItemTextPreviewActive(barId, id)
    return editorState.specialTextPreviewBar == barId and editorState.specialTextPreviewId == id
end

local function GetPreviewButtonCount(db, barId, cfg, snapshot, record)
    if not IsOrdinaryBar(db, barId) then
        if barId == "stance" then
            return SpecialSettings:GetLayoutButtonCount(barId, cfg, snapshot)
        end
        local yab = GetYAB()
        local specialBars = yab and yab.SpecialBars
        if specialBars and specialBars.GetPreviewButtonCount then
            local specialCount = specialBars:GetPreviewButtonCount(barId, cfg, snapshot)
            if specialCount then
                if barId == "equipmentTools" and SpecialSettings:IsItemTextPreviewActive(barId, "equipmentSetName")
                    and specialBars:GetItemBarCategoryCount(cfg, "set") == 0 then
                    specialCount = specialCount + 1
                end
                return specialCount
            end
        end
    end
    if IsSettingSupported(barId, "buttons") then
        return ClampNumber(snapshot and snapshot.buttons or cfg and cfg.buttons, 1, 12, 12)
    end
    if not IsOrdinaryBar(db, barId) then
        return SPECIAL_PREVIEW_COUNTS[barId] or ClampNumber(snapshot and snapshot.buttons or cfg and cfg.buttons, 1, 12, 1)
    end
    local realCount = CountPreviewRecordButtons(record)
    if realCount > 0 then
        return realCount
    end
    return SPECIAL_PREVIEW_COUNTS[barId] or ClampNumber(snapshot and snapshot.buttons or cfg and cfg.buttons, 1, 12, 1)
end

local function NormalizePreviewAlignment(value, fallback)
    value = tostring(value or "")
    if value == "left" or value == "center" or value == "right" then
        return value
    end
    return fallback or "left"
end

local function TryBuildRealPreviewLayout(db, barId, cfg, snapshot, record, count, expectedLayout)
    if not record or count < 1 then return nil end
    local holder = record.holder or record.mover
    local firstButton = GetPreviewRecordButton(record, 1)
    if not holder and firstButton and firstButton.GetParent then
        local ok, parent = PreviewSafety:Call(firstButton, firstButton.GetParent)
        holder = ok and PreviewSafety:Value(parent) or nil
    end
    if not holder then return nil end

    local holderLeft = PreviewSafety:GetNumber(holder, holder.GetLeft)
    local holderTop = PreviewSafety:GetNumber(holder, holder.GetTop)
    local layoutWidthSecret = PreviewSafety:IsSecret(record.layoutWidth)
    local layoutHeightSecret = PreviewSafety:IsSecret(record.layoutHeight)
    if layoutWidthSecret or layoutHeightSecret then return nil end
    local width = PreviewSafety:Number(record.layoutWidth)
    local height = PreviewSafety:Number(record.layoutHeight)
    if record.layoutWidth ~= nil and width == nil then return nil end
    if record.layoutHeight ~= nil and height == nil then return nil end
    if width == nil then width = PreviewSafety:GetNumber(holder, holder.GetWidth) end
    if height == nil then height = PreviewSafety:GetNumber(holder, holder.GetHeight) end
    if not (holderLeft and holderTop and width and height and width > 0 and height > 0) then
        return nil
    end

    -- Settings rebuild the preview before the queued runtime layout is applied.
    -- Reuse live geometry only after bounds, positions and sizes match the config.
    if math.abs(width - expectedLayout.width) > 0.5
        or math.abs(height - expectedLayout.height) > 0.5 then
        return nil
    end
    local expectedWidth, expectedHeight = GetPreviewButtonDimensions(snapshot, cfg, nil)
    local positions = {}
    for index = 1, count do
        local button = GetPreviewRecordButton(record, index)
        if not (button and button.GetLeft and button.GetTop) then
            return nil
        end
        local left = PreviewSafety:GetNumber(button, button.GetLeft)
        local top = PreviewSafety:GetNumber(button, button.GetTop)
        if not (left and top) then
            return nil
        end
        local expectedPosition = expectedLayout.positions[index]
        if math.abs((left - holderLeft) - expectedPosition.x) > 0.5
            or math.abs((top - holderTop) - expectedPosition.y) > 0.5 then
            return nil
        end
        local buttonWidth, buttonHeight, visualSize, liveGeometrySafe = GetPreviewButtonDimensions(snapshot, cfg, button)
        if not liveGeometrySafe
            or math.abs(buttonWidth - expectedWidth) > 0.5
            or math.abs(buttonHeight - expectedHeight) > 0.5 then
            return nil
        end
        positions[index] = {
            x = left - holderLeft,
            y = top - holderTop,
            width = buttonWidth,
            height = buttonHeight,
            visualSize = visualSize,
            realButton = button,
        }
    end

    return {
        count = count,
        width = width,
        height = height,
        positions = positions,
        fromRecord = true,
    }
end

local function BuildFallbackPreviewLayout(db, barId, cfg, snapshot, count, record)
    local rows = IsSettingSupported(barId, "rows")
        and ClampNumber(snapshot and snapshot.rows or cfg and cfg.rows, 1, count, 1)
        or 1
    local columns = math.max(math.ceil(count / rows), 1)
    local spacing = ClampNumber(snapshot and snapshot.spacing or cfg and cfg.spacing, -10, 64, 4)
    local buttonWidth, buttonHeight, visualSize = GetPreviewButtonDimensions(snapshot, cfg, nil)
    local width = columns * buttonWidth + math.max(columns - 1, 0) * spacing
    local height = rows * buttonHeight + math.max(rows - 1, 0) * spacing
    local alignment = IsSettingSupported(barId, "alignment")
        and NormalizePreviewAlignment(snapshot and snapshot.alignment, barId == "stance" and "center" or "left")
        or "left"
    local positions = {}

    for index = 1, count do
        local row = math.floor((index - 1) / columns)
        local col = (index - 1) % columns
        local rowStart = row * columns + 1
        local rowCount = math.min(columns, count - rowStart + 1)
        local rowWidth = rowCount * buttonWidth + math.max(rowCount - 1, 0) * spacing
        local offsetX = 0
        if alignment == "center" then
            offsetX = (width - rowWidth) * 0.5
        elseif alignment == "right" then
            offsetX = width - rowWidth
        end
        positions[index] = {
            x = offsetX + col * (buttonWidth + spacing),
            y = -(row * (buttonHeight + spacing)),
            width = buttonWidth,
            height = buttonHeight,
            visualSize = visualSize,
            realButton = GetPreviewRecordButton(record, index),
        }
    end

    return {
        count = count,
        width = math.max(width, 1),
        height = math.max(height, 1),
        positions = positions,
        fromRecord = false,
    }
end

local function BuildPreviewLayout(db, barId, cfg, snapshot)
    if barId == SpecialSettings.specialGroupId then
        return SpecialSettings:BuildSpecialGroupPreviewLayout(db, cfg, snapshot)
    end
    if barId == "questItems" and cfg.showQuestItems == false and cfg.showCampTools == false then
        return { count = 0, width = 1, height = 1, positions = {}, fromRecord = false }
    end
    local sample = IsClassBarSamplePreview(barId)
    local utility = GetYAB().UtilityTools
    if sample and barId == "aspects" and utility then
        return BuildFallbackPreviewLayout(db, barId, cfg, snapshot, #utility:GetPreviewKeys(barId, cfg))
    end
    local record = GetPreviewRecord(barId)
    local count = sample and (utility and utility:GetPreviewButtonCount(barId, cfg)
        or barId == "mageTools" and #GetYAB().MageTools:GetButtonKeys(cfg)
        or barId == "aspects" and cfg.showPetUtilities ~= false and 7 or 6)
        or GetPreviewButtonCount(db, barId, cfg, snapshot, record)
    if count == 0 and SpecialSettings:IsItemBar(barId) then
        return { count = 0, width = 1, height = 1, positions = {}, fromRecord = false }
    end
    local configuredLayout = BuildFallbackPreviewLayout(db, barId, cfg, snapshot, count, record)
    if sample or barId == "questItems" or SpecialSettings:IsItemBar(barId) then return configuredLayout end
    if record and record.classToolPrepared then
        local buttons = GetYAB().ClassTools:GetLayoutButtons(record)
        for index, position in ipairs(configuredLayout.positions) do position.realButton = buttons[index] end
        return configuredLayout
    end
    if barId == "aspects" and record and record.petUtilityToggle and cfg.showPetUtilities ~= false then
        configuredLayout.positions[#configuredLayout.positions].realButton = record.petUtilityToggle
        return configuredLayout
    end
    local deterministic = SpecialSettings:IsDeterministicSpecialPreview(barId)
    if not deterministic then
        local realLayout = TryBuildRealPreviewLayout(db, barId, cfg, snapshot, record, count, configuredLayout)
        if realLayout then return realLayout end
    end
    return configuredLayout
end

local function GetPreviewActionSlot(adapter, snapshot, cfg, index, barId)
    local page = ClampNumber(snapshot and snapshot.page or cfg and cfg.page, 1, nil, 1)
    local yab = GetYAB()
    local manager = yab and yab.BarManager
    local record = GetPreviewRecord(barId)
    if manager and manager.GetActionPageForRecord and record then
        page = ClampNumber(manager:GetActionPageForRecord(barId, record, cfg), 1, nil, page)
    end
    if adapter and adapter.GetActionSlot then
        return adapter:GetActionSlot(page, index)
    end
    return ((page - 1) * 12) + index
end

local function ReadPreviewFontStringText(fontString)
    if not fontString then return nil end
    if fontString.IsShown then
        local ok, shown = PreviewSafety:Call(fontString, fontString.IsShown)
        shown = ok and PreviewSafety:Boolean(shown) or nil
        if shown ~= true then return nil end
    end
    if fontString.GetAlpha then
        local alpha, alphaSafe = PreviewSafety:GetNumber(fontString, fontString.GetAlpha)
        if not alphaSafe or alpha <= 0 then return nil end
    end
    if fontString.GetText then
        local ok, text = PreviewSafety:Call(fontString, fontString.GetText)
        if ok then return PreviewSafety:String(text) end
    end
    return nil
end

local function IsPreviewRegionVisible(region)
    if not region then return false end
    local ok, shown = PreviewSafety:Call(region, region.IsVisible or region.IsShown)
    return ok and PreviewSafety:Boolean(shown) == true or false
end

local function CopyRealButtonVisualState(state, realButton, includeText, readVisibleIcon)
    if not (state and realButton) then return false end
    local icon = realButton.icon or realButton.Icon
    local texture
    -- Slot APIs own action identity. Only visible external buttons supply icons.
    if readVisibleIcon == true and IsPreviewRegionVisible(realButton)
        and IsPreviewRegionVisible(icon) and icon.GetTexture then
        local ok, value = PreviewSafety:Call(icon, icon.GetTexture)
        texture = ok and PreviewSafety:Value(value) or nil
    end
    if texture then
        state.texture = texture
        state.hasAction = true
    end
    if includeText == true then
        local hotkey = ReadPreviewFontStringText(realButton.HotKey)
        local count = state.hasAction == true and ReadPreviewFontStringText(realButton.Count) or nil
        local name = state.hasAction == true and ReadPreviewFontStringText(realButton.Name) or nil
        if hotkey ~= nil then state.hotkeyText = hotkey end
        if count ~= nil then state.countText = count end
        if name ~= nil then state.nameText = name end
        return texture ~= nil or hotkey ~= nil or count ~= nil or name ~= nil
    end
    return texture ~= nil
end

SpecialSettings.itemPreview = {
    trinket1 = { icon = 134092, firstSlot = 1 },
    trinket2 = { icon = 133434, firstSlot = 2 },
    set = { icon = 132725, firstSlot = 3 },
    red = { icon = 134829 },
    blue = { icon = 134851 },
    bandage = { icon = 133682 },
    drink = { icon = 132794 },
    food = { icon = 133964, durationText = "15m", auraSpell = 19705 },
    potion = { icon = 134712 },
    elixir = { icon = 134873 },
    flask = { icon = 134821, durationText = "60m" },
    mainHand = { icon = 135252, durationText = "30m" },
    offHand = { icon = 135259, durationText = "30m" },
}

SpecialSettings.ammoPreviewCount = 199

function SpecialSettings:GetAmmoPreviewIcon()
    local item = YUI.API and YUI.API.Item
    local ammo = item and item.ReadEquippedAmmo and item.ReadEquippedAmmo()
    return ammo and PreviewSafety:Value(ammo.icon) or 132383
end

function SpecialSettings:ApplyItemBarPreviewSample(state, barId, cfg, index)
    local specialBars = GetYAB().SpecialBars
    for _, key in ipairs(specialBars.itemBarKeys[barId]) do
        local count = specialBars:GetItemBarCategoryCount(cfg, key)
        if key == "set" and self:IsItemTextPreviewActive(barId, "equipmentSetName") then count = 1 end
        if index <= count then
            local sample = self.itemPreview[key]
            state.texture = sample.icon
            local firstSlot = sample.firstSlot or specialBars.consumableFirstSlots[key]
            state.itemBarSlot = firstSlot + index - 1
            state.itemBarDurationSample = sample.durationText
            state.hasAction = true
            if sample.auraSpell and selectedGroup == "text" and (PreviewSafety:Number(cfg.cooldownTextSize) or 0) > 0 then
                local spell = YUI.API and YUI.API.Spell
                local icon = spell and spell.GetTexture and PreviewSafety:Value(spell.GetTexture(sample.auraSpell))
                state.texture = icon or state.texture
            end
            if key == "set" then
                local textStyle = GetYAB().TextStyle
                local spec = textStyle and textStyle.GetSpecialText and textStyle:GetSpecialText(barId, "equipmentSetName")
                local sampleText = spec and spec.sample
                state.itemSetCaption = sampleText and T(sampleText, sampleText) or T("item_bars.equipment_set_sample")
            elseif index == 1 and (key == "trinket1" or key == "trinket2") then
                state.itemTrinket = true
            end
            if barId == "consumables" then state.count = key == "red" and index == 1 and 5 or 2 end
            return
        end
        index = index - count
    end
end

local function BuildPreviewButtonState(db, barId, cfg, snapshot, index, realButton, copyRealText)
    local yab = GetYAB()
    local adapter = yab and yab.Adapter
    if barId == "aspects" and yab and yab.UtilityTools then
        realButton = nil
    else
        realButton = realButton or GetPreviewRecordButton(GetPreviewRecord(barId), index)
    end
    local aspectMeta = barId == "aspects" and realButton and yab and yab.SecureFactory
        and yab.SecureFactory:GetButtonMeta(realButton)
    local state = {
        texture = nil,
        hasAction = false,
        usable = true,
        rangeMode = snapshot and snapshot.rangeMode or "red",
        inRange = nil,
        checked = false,
        procGlow = false,
        count = 0,
        displayCount = "",
        macroText = "",
        hotkeyText = "",
        countText = "",
        nameText = "",
    }
    if IsOrdinaryBar(db, barId) and adapter then
        local slot = GetPreviewActionSlot(adapter, snapshot, cfg, index, barId)
        state.slot = slot
        if adapter.ReadActionIdentity then
            adapter:ReadActionIdentity(slot, state)
        else
            state.hasAction = adapter.HasAction and adapter:HasAction(slot) == true or false
            state.texture = adapter.GetActionTexture and adapter:GetActionTexture(slot) or nil
            state.count = tonumber(adapter.GetActionCount and adapter:GetActionCount(slot)) or 0
            state.displayCount = adapter.GetActionDisplayCount and adapter:GetActionDisplayCount(slot) or ""
            state.macroText = adapter.GetActionText and adapter:GetActionText(slot) or ""
        end
        if adapter.ReadActionCooldown then adapter:ReadActionCooldown(slot, state) end
        if adapter.ReadActionUsable then adapter:ReadActionUsable(slot, state) end
        if snapshot and snapshot.rangeMode ~= "none" and adapter.ReadActionRange then
            adapter:ReadActionRange(slot, state)
        else
            state.inRange = nil
        end
        if adapter.ReadActionState then adapter:ReadActionState(slot, state) end
        if adapter.ReadActionGlow then adapter:ReadActionGlow(slot, state) end
    elseif yab.ClassBars and IsClassBarSamplePreview(barId) then
        local spellID, sampleKey, itemIcon = yab.ClassBars:GetSampleSpellID(barId, index, cfg)
        local info = spellID and YUI.API.Spell.GetInfo(spellID)
        state.texture = itemIcon or info and (PreviewSafety:Value(info.originalIconID) or PreviewSafety:Value(info.iconID))
        state.classToolKey, state.classToolSpell = sampleKey, spellID
        if barId == "paladinBlessings" and sampleKey and sampleKey~="manage" then
            state.classToolClass=sampleKey
            state.classToolCaption=T("class_tools.blessing_short_"..sampleKey)
        end
        if barId == "paladinBlessings" and sampleKey == "manage" then state.texture = PreviewSafety:Value(YUI.API.Item.GetIcon(21177)) end
        if barId == "aspects" and (sampleKey == "pet" or not sampleKey and index == 7) then state.texture = yab.ClassBars.petUtilityAbsentTexture end
        state.hasAction = state.texture ~= nil
        if barId == "aspects" and (sampleKey and sampleKey:match("^aspect%d+$") or not sampleKey and index <= 6) then
            state.aspectActiveStyle = "dimOthers"
            state.checked = sampleKey == "aspect2" or not sampleKey and index == 2
            state.aspectDimmed = not state.checked
        end
    elseif barId == "aspects" and yab and yab.ClassBars and yab.ClassBars.petUtilities
        and realButton == yab.ClassBars.petUtilities.toggle and realButton ~= nil then
        local live = yab.ClassBars.petUtilities.toggleState
        state.texture = PreviewSafety:Value(live.texture)
        state.hasAction, state.usable = state.texture ~= nil, true
        state.checked = live.checked == true
        state.aspectActiveStyle = "innerGlow"
    elseif barId == "aspects" and yab and yab.ClassBars then
        local family = aspectMeta and yab.ClassBars.aspectFamilies[aspectMeta.index]
        local spellID, known
        if family then
            spellID, known = yab.ClassBars:ResolveAspect(family)
        elseif not aspectMeta then
            spellID, known = yab.ClassBars:GetAspectPreview(index, cfg)
        end
        if spellID and known then
            local info = YUI.API.Spell.GetInfo(spellID)
            state.texture = info and (PreviewSafety:Value(info.originalIconID) or PreviewSafety:Value(info.iconID))
            state.hasAction = state.texture ~= nil
            state.aspectActiveStyle = "dimOthers"
            local live = realButton and yab.ClassBars.states[realButton]
            if live then
                state.checked = live.visual.checked == true
                state.aspectDimmed = live.visual.aspectDimmed == true
                state.texture = live.visual.texture or state.texture
            end
        end
    elseif barId == "totems" then
        local button = realButton and (realButton.actionButton or realButton)
        local icon = button and (button.icon or button.Icon or _G[button:GetName() .. "Icon"])
        state.texture = icon and PreviewSafety:Value(icon:GetTexture())
        state.hasAction = state.texture ~= nil
    elseif SpecialSettings:IsItemBar(barId) then
        SpecialSettings:ApplyItemBarPreviewSample(state, barId, cfg, index)
        -- 消耗品预览按配置排满，实际按钮缺货补位后，同一位置可能属于另一个键位。
        if barId == "consumables" then copyRealText = false end
    elseif barId == "questItems" then
        local items = yab and yab.QuestItems
        local entry = items and items.bound and items.bound[realButton]
        local questCount = cfg.showQuestItems ~= false and 3 or 0
        if index <= questCount and entry then
            state.texture = PreviewSafety:Value(entry.texture)
            state.hasAction = state.texture ~= nil
            state.count = PreviewSafety:Number(entry.charges) or 0
            local live = entry.visualState
            if live then
                state.cooldownStart = PreviewSafety:Number(live.cooldownStart)
                state.cooldownDuration = PreviewSafety:Number(live.cooldownDuration)
                state.cooldownEnable = PreviewSafety:Boolean(live.cooldownEnable) == true
                state.cooldownActive = PreviewSafety:Boolean(live.cooldownActive) == true
            end
        elseif index <= questCount then
            state.texture = ({ "Interface\\Icons\\INV_Misc_Book_09", "Interface\\Icons\\INV_Misc_Key_03", "Interface\\Icons\\INV_Misc_Orb_01" })[index]
            state.hasAction, state.count = true, index == 1 and 2 or 0
        elseif cfg.showCampTools ~= false then
            local sampleIndex = index - questCount
            local item = YUI.API and YUI.API.Item
            local tentIcon = item and item.GetIcon and PreviewSafety:Value(item.GetIcon(288185))
            local sleepingIcon = item and item.GetIcon and PreviewSafety:Value(item.GetIcon(211527))
            state.texture = ({ 135805, sleepingIcon or 133662, tentIcon or "Interface\\Icons\\INV_Misc_Bag_10",
                134250, "Interface\\Icons\\INV_Misc_Bag_08" })[sampleIndex]
            state.hasAction = state.texture ~= nil
        end
    elseif adapter and barId == "pet" and adapter.GetPetActionInfo then
        local ok, name, texture, isToken, isActive, autoCastAllowed, autoCastEnabled =
            PreviewSafety:Call(adapter, adapter.GetPetActionInfo, index)
        name = ok and PreviewSafety:String(name) or nil
        texture = ok and PreviewSafety:Value(texture) or nil
        if PreviewSafety:Boolean(isToken) == true then
            state.texture = type(texture) == "string" and PreviewSafety:Value(_G[texture]) or nil
        else
            state.texture = texture
        end
        state.hasAction = name ~= nil or state.texture ~= nil
        state.checked = PreviewSafety:Boolean(isActive) == true
        state.usable = not state.hasAction or not adapter.IsPetActionUsable or adapter:IsPetActionUsable(index)
        state.petAutoCastAllowed = PreviewSafety:Boolean(autoCastAllowed) == true
        state.petAutoCastEnabled = PreviewSafety:Boolean(autoCastEnabled) == true
        if adapter.GetPetActionCooldown then
            local _, start, duration, enable = PreviewSafety:Call(adapter, adapter.GetPetActionCooldown, index)
            state.cooldownStart = PreviewSafety:Number(start)
            state.cooldownDuration = PreviewSafety:Number(duration)
            state.cooldownEnable = state.hasAction
                and (PreviewSafety:Boolean(enable) == true or PreviewSafety:Number(enable) == 1)
            state.cooldownActive = state.hasAction and state.cooldownEnable
                and state.cooldownDuration ~= nil and state.cooldownDuration > 0
        end
    elseif adapter and barId == "stance" and adapter.GetShapeshiftFormInfo then
        local ok, texture, active, castable = PreviewSafety:Call(adapter, adapter.GetShapeshiftFormInfo, index)
        state.texture = ok and PreviewSafety:Value(texture) or nil
        state.hasAction = state.texture ~= nil
        state.checked = PreviewSafety:Boolean(active) == true
        state.usable = PreviewSafety:Boolean(castable) ~= false
        if adapter.GetShapeshiftFormCooldown then
            local _, start, duration, enable = PreviewSafety:Call(adapter, adapter.GetShapeshiftFormCooldown, index)
            state.cooldownStart = PreviewSafety:Number(start)
            state.cooldownDuration = PreviewSafety:Number(duration)
            state.cooldownEnable = state.hasAction
                and (PreviewSafety:Boolean(enable) == true or PreviewSafety:Number(enable) == 1)
            state.cooldownActive = state.hasAction and state.cooldownEnable
                and state.cooldownDuration ~= nil and state.cooldownDuration > 0
        end
    elseif adapter and barId == "possess" and adapter.GetPossessInfo then
        local ok, texture, spellID, enabled = PreviewSafety:Call(adapter, adapter.GetPossessInfo, index)
        state.texture = ok and PreviewSafety:Value(texture) or nil
        state.hasAction = state.texture ~= nil
        state.usable = PreviewSafety:Boolean(enabled) ~= false
    elseif barId == "vehicleExit" and YUI.Assets and YUI.Assets.Product
        and IsPreviewRegionVisible(realButton or _G.MainMenuBarVehicleLeaveButton or _G.VehicleExitButton) then
        state.texture = YUI.Assets:Product("yactionbar", "icons\\vehicle-exit-modern.tga")
        state.hasAction = true
    end

    local externalIcon = barId == "extraAction" or barId == "zoneAbility"
    if barId == "extraAction" and not realButton and index == 1 then realButton = _G.ExtraActionButton1 end
    CopyRealButtonVisualState(state, realButton, false, externalIcon)

    if aspectMeta and not state.classToolKey then state.classToolKey = aspectMeta.classToolKey end
    if barId == "aspects" and state.classToolKey == "ammo" then
        state.texture = SpecialSettings:GetAmmoPreviewIcon()
        state.hasAction = true
        state.count = SpecialSettings.ammoPreviewCount
        state.ammoWarning = state.count < yab.ClassTools:GetAmmoThreshold(cfg)
        copyRealText = false
    end

    state.rangeMode = snapshot and snapshot.rangeMode or state.rangeMode
    if snapshot and snapshot.showHotkeys == false then
        state.hotkeyText = ""
    elseif state.itemBarSlot then
        state.hotkeyText = GetPreviewBindingText(barId, state.itemBarSlot)
    else
        state.hotkeyText = GetPreviewBindingText(barId, index, realButton, state.classToolKey)
    end
    state.countText = BuildPreviewCountText(state, snapshot)
    state.nameText = BuildPreviewNameText(state, snapshot)
    CopyRealButtonVisualState(state, realButton, copyRealText == true)
    if not SpecialSettings:IsTextTypeSupported(barId, "hotkey") then state.hotkeyText = "" end
    if not SpecialSettings:IsTextTypeSupported(barId, "count") then state.countText = "" end
    if not SpecialSettings:IsTextTypeSupported(barId, "macro") then state.nameText = "" end
    if snapshot then
        if snapshot.showHotkeys == false then state.hotkeyText = "" end
        if snapshot.showCounts == false then state.countText = "" end
        if snapshot.showMacroNames == false then state.nameText = "" end
    end
    if barId == "aspects" and state.classToolKey == "ammo" then
        state.countText, state.hotkeyText = tostring(SpecialSettings.ammoPreviewCount), ""
    end

    return state
end

local function UpdatePreviewStripPosition(viewport, strip)
    if not (viewport and strip) then return end
    local panX = tonumber(editorState.panX) or 0
    local panY = tonumber(editorState.panY) or 0
    local viewportWidth = viewport.GetWidth and viewport:GetWidth() or 0
    local viewportHeight = viewport.GetHeight and viewport:GetHeight() or 0
    local stripWidth = strip.GetWidth and strip:GetWidth() or 0
    local stripHeight = strip.GetHeight and strip:GetHeight() or 0
    if viewportWidth > 0 and stripWidth > 0 and math.abs(panX) > (viewportWidth + stripWidth) * 0.5 then
        panX = 0
    end
    if viewportHeight > 0 and stripHeight > 0 and math.abs(panY) > (viewportHeight + stripHeight) * 0.5 then
        panY = 0
    end
    editorState.panX = panX
    editorState.panY = panY
    strip:ClearAllPoints()
    strip:SetPoint("CENTER", viewport, "CENTER", panX, panY)
end

local function ResetPreviewPan(onRerender)
    editorState.panX = 0
    editorState.panY = 0
    if RefreshPreviewOnly then
        RefreshPreviewOnly("center")
    elseif onRerender then
        onRerender()
    end
end

local StopPreviewDrag

StopPreviewDrag = function()
    local frame = editorState.dragFrame
    local context = editorState.dragContext
    if frame and frame.StopMovingOrSizing then
        frame:StopMovingOrSizing()
    end
    if context and editorState.dragging == "pan" then
        local viewport = context.viewport
        local strip = context.strip
        if viewport and strip and viewport.GetCenter and strip.GetCenter then
            local vx, vy = viewport:GetCenter()
            local sx, sy = strip:GetCenter()
            if vx and vy and sx and sy then
                editorState.panX = sx - vx
                editorState.panY = sy - vy
            end
            UpdatePreviewStripPosition(viewport, strip)
        end
    end
    editorState.dragFrame = nil
    editorState.dragging = nil
    editorState.dragContext = nil
end

local function StartPreviewPanDrag(frame, viewport, strip)
    if not strip then return end
    if strip.SetMovable then strip:SetMovable(true) end
    editorState.dragFrame = strip
    editorState.dragging = "pan"
    editorState.dragContext = { viewport = viewport, strip = strip }
    if strip.StartMoving then strip:StartMoving() end
end

local function CreatePreviewFontString(parent, template)
    if not (parent and parent.CreateFontString) then return nil end
    local text = parent:CreateFontString(nil, "OVERLAY", template or "GameFontHighlight")
    if text.SetWordWrap then text:SetWordWrap(false) end
    if text.SetNonSpaceWrap then text:SetNonSpaceWrap(false) end
    if text.SetMaxLines then text:SetMaxLines(1) end
    return text
end

local function CreatePreviewCooldown(button)
    if not (button and type(CreateFrame) == "function") then return nil end
    local ok, cooldown = pcall(CreateFrame, "Cooldown", nil, button, "CooldownFrameTemplate")
    if not (ok and cooldown) then return nil end
    if cooldown.EnableMouse then cooldown:EnableMouse(false) end
    if cooldown.Hide then cooldown:Hide() end
    return cooldown
end

local function GetPreviewFrameLevel(frame)
    if not (frame and type(frame.GetFrameLevel) == "function") then return nil end
    local ok, level = pcall(frame.GetFrameLevel, frame)
    if ok then return tonumber(level) end
    return nil
end

local function SyncPreviewTextOverlayLevel(button)
    local overlay = button and button.TextOverlayContainer
    if not (overlay and type(overlay.SetFrameLevel) == "function") then return false end
    local maxLevel = GetPreviewFrameLevel(button) or 0
    local frames = {
        button.cooldown,
        button.Cooldown,
        button.chargeCooldown,
        button.ChargeCooldown,
    }
    for _, frame in pairs(frames) do
        local level = GetPreviewFrameLevel(frame)
        if level and level > maxLevel then maxLevel = level end
    end
    overlay:SetFrameLevel(maxLevel + 1)
    return true
end

function SpecialSettings:AnchorCooldownTextSample(button, visual, snapshot, anchors)
    local label = button.yabCooldownTextSample
    if not label then return end
    anchors:ApplySingle(label, visual.cooldown, "CENTER", 0, 0,
        anchors:OffsetValue(snapshot, "cooldownTextOffsetX"), anchors:OffsetValue(snapshot, "cooldownTextOffsetY"))
end

function SpecialSettings:RenderCooldownTextSample(button, visuals, durationText)
    local visual = visuals and visuals.buttons and visuals.buttons[button]
    local cooldown = visual and visual.cooldown
    if not (cooldown and cooldown.GetCountdownFontString and visuals.CaptureStatusTimerStyle) then return false end
    local style = visuals:CaptureStatusTimerStyle(button)
    if not (style and style.font and style.size and not style.hidden) then return false end

    local host = button.TextOverlayContainer
    if not host then
        host = GUI2:CreateFrame(button)
        host:SetFrameLevel(math.max(GetPreviewFrameLevel(button) or 0, GetPreviewFrameLevel(cooldown) or 0,
            GetPreviewFrameLevel(visual.chargeCooldown) or 0) + 1)
    end
    local label = CreatePreviewFontString(host)
    if not label then return false end
    label:SetFont(style.font, style.size, style.flags)
    label:SetTextColor(style.r, style.g, style.b, style.a)
    label:SetAlpha(style.alpha)
    label:SetShadowColor(style.sr, style.sg, style.sb, style.sa)
    label:SetShadowOffset(style.sx, style.sy)
    label:SetText(durationText or "45")
    button.yabCooldownTextSample = label
    self:AnchorCooldownTextSample(button, visual, button.yabConfigSnapshot, visuals.TextAnchors)
    if cooldown.SetHideCountdownNumbers then cooldown:SetHideCountdownNumbers(true) end
    local charge = visual.chargeCooldown
    if charge and charge.SetHideCountdownNumbers then charge:SetHideCountdownNumbers(true) end
    return true
end

local function CreatePreviewVisualButton(parent, db, barId, snapshot, width, height, effectPreview)
    local button
    if effectPreview then
        button = GUI2:CreateFrame(parent, { type = "CheckButton", width = width, height = height, mouse = false })
        button.yabEffectPreview = true
        button:SetCheckedTexture(button:CreateTexture(nil, "OVERLAY"))
    else
        button = GUI2:CreateButtonFrame(parent, { width = width, height = height })
    end
    button.yabPreviewButton = true
    button.yabConfigSnapshot = snapshot
    local icon = button:CreateTexture(nil, "ARTWORK")
    button.icon = icon
    button.Icon = icon
    button.HotKey = CreatePreviewFontString(button, "GameFontHighlight")
    button.Count = CreatePreviewFontString(button, "GameFontHighlight")
    button.Name = CreatePreviewFontString(button, "GameFontHighlight")
    button.cooldown = CreatePreviewCooldown(button)
    button.Cooldown = button.cooldown
    button.chargeCooldown = CreatePreviewCooldown(button)
    if not effectPreview then TrackPreviewButton(button) end
    return button
end

local function GetPreviewProfessionQualityAtlas()
    if previewProfessionQualityAtlas ~= nil then
        return previewProfessionQualityAtlas or nil
    end
    local reader = _G.C_Texture and _G.C_Texture.GetAtlasInfo
    if type(reader) ~= "function" then
        previewProfessionQualityAtlas = false
        return nil
    end
    local ok, info = pcall(reader, PREVIEW_PROFESSION_QUALITY_ATLAS)
    if ok and info then
        previewProfessionQualityAtlas = PREVIEW_PROFESSION_QUALITY_ATLAS
        return previewProfessionQualityAtlas
    end
    previewProfessionQualityAtlas = false
    return nil
end

local function ApplyPreviewVisual(button, db, barId, snapshot, width, height, visualSize, state)
    local yab = GetYAB()
    local visuals = yab and yab.Visuals
    if not (button and visuals and visuals.ApplyButton) then return false end

    local options = {
        snapshot = snapshot,
        size = visualSize or width,
        width = width,
        height = height,
        zoom = snapshot and snapshot.iconZoom,
        previewAction = true,
    }
    if barId == "extraAction" or barId == "zoneAbility" or barId == "vehicleExit" then
        options.externalSpecialKind = barId
        if barId == "zoneAbility" then
            options.externalSpecialFrame = button:GetParent()
        end
    end

    visuals:ApplyButton(button, snapshot and snapshot.skin, options)
    if visuals.UpdateButton then
        visuals:UpdateButton(button, state, "full")
    end
    if state.ammoWarning ~= nil and GUI2.CreateGlow then
        local glow = GUI2:CreateGlow(button, yab.ClassBars:GetAmmoGlowOptions(button, snapshot and snapshot.skin))
        button.yabAmmoPreviewGlow = glow
        if glow then glow:SetGlowShown(state.ammoWarning) end
    end
    return true
end

function EffectPreview:Hide(owner)
    if GUI2.AssistedHighlightTooltip then GUI2.AssistedHighlightTooltip:Hide(owner) end
    if not self.owner or (owner and self.owner ~= owner) then return end
    self.owner = nil
    local yab = GetYAB()
    for _, button in ipairs(self.buttons or {}) do
        if yab and yab.Visuals then yab.Visuals:ReleaseButton(button) end
        button:Hide()
    end
    if self.panel then
        if self.panel:IsShown() then self.panel:Hide() end
        self.panel:ClearAllPoints()
    end
end

function EffectPreview:Show(anchor, kind, db)
    self:Hide()
    if kind == "assisted" then
        GUI2.AssistedHighlightTooltip:Show(anchor, T("settings.assisted_highlight"))
        return
    end
    local yab = GetYAB()
    if not (yab and yab.Visuals) then return end
    if not self.panel then
        self.panel = GUI2:CreatePanel(UIParent, { width = 220, height = 132,
            surface = "color.surface.popup", border = "color.popup.border", shadow = true })
        self.panel:SetFrameStrata("TOOLTIP")
        if S.RegisterScaleWindow then S:RegisterScaleWindow(self.panel) end
        self.panel:SetClampedToScreen(true)
        self.panel:EnableMouse(false)
        self.title = GUI2:CreateText(self.panel, "", "font.size.md", "color.text.heading")
        self.title:SetPoint("TOP", 0, -10)
        self.footer = GUI2:CreateText(self.panel, "", "font.size.sm", "color.text.secondary")
        self.footer:SetWidth(196)
        self.footer:SetJustifyH("CENTER")
        self.footer:SetWordWrap(true)
        self.footer:SetPoint("BOTTOM", 0, 10)
        self.buttons = {}
        for index = 1, 2 do
            local button = CreatePreviewVisualButton(self.panel, db, "main", nil, 42, 42, true)
            button:SetPoint("TOPLEFT", index == 1 and 44 or 134, -38)
            self.buttons[index] = button
            local label = GUI2:CreateText(self.panel, T(index == 1 and "settings.effect_on" or "settings.effect_off"),
                "font.size.sm", "color.text.primary")
            label:SetPoint("TOP", button, "BOTTOM", 0, -8)
        end
        self.panel:HookScript("OnHide", function() if self.owner then self:Hide() end end)
    end
    self.owner = anchor
    self.panel:SetPoint("BOTTOMLEFT", anchor, "TOPLEFT", 0, 10)
    self.title:SetText(T("settings.show_action_state"))
    self.footer:SetText("")
    self.panel:SetHeight(128)
    local barId = IsOrdinaryBar(db, selectedBarId) and selectedBarId or "main"
    local base = GetPreviewSnapshot(db, barId, db.bars[barId])
    for index, button in ipairs(self.buttons) do
        local snapshot = CopyValue(base)
        snapshot.showActionState = index == 1
        snapshot.showHotkeys, snapshot.showMacroNames, snapshot.showCounts = false, false, false
        snapshot.showProfessionQuality = false
        button.yabConfigSnapshot = snapshot
        button:Show()
        ApplyPreviewVisual(button, db, "main", snapshot, 42, 42, 42, {
            hasAction = true, texture = 132261, usable = true, checked = true,
            hotkey = "", countText = "", name = "",
        })
        yab.Visuals:SetAssistedHighlight(button, false)
    end
    self.panel:Show()
end

function EffectPreview:Bind(field, kind, db, labelInset)
    if field.widget and field.widget.SetHitRectInsets and labelInset then
        field.widget:SetHitRectInsets(-labelInset, 0, 0, 0)
    end
    for _, region in pairs({ field.widget, field.labelRegion }) do
        if region and region.HookScript then
            region:HookScript("OnEnter", function(self) EffectPreview:Show(self, kind, db) end)
            region:HookScript("OnLeave", function(self) EffectPreview:Hide(self) end)
            region:HookScript("OnHide", function(self) EffectPreview:Hide(self) end)
        end
    end
end

local function MapPreviewTextRelativeFrame(relativeTo, realButton, previewButton)
    if not relativeTo then return previewButton end
    if relativeTo == realButton then return previewButton end
    if realButton and previewButton then
        if relativeTo == realButton.icon or relativeTo == realButton.Icon then
            return previewButton.icon or previewButton.Icon or previewButton
        end
        if relativeTo == realButton.HotKey then return previewButton.HotKey or previewButton end
        if relativeTo == realButton.Count then return previewButton.Count or previewButton end
        if relativeTo == realButton.Name then return previewButton.Name or previewButton end
    end
    return previewButton
end

local function CopyPreviewFontStringGeometry(target, source, realButton, previewButton, copyAnchors)
    if not (target and source and previewButton) then return false end
    local width = source.GetWidth and PreviewSafety:GetNumber(source, source.GetWidth) or nil
    local height = source.GetHeight and PreviewSafety:GetNumber(source, source.GetHeight) or nil
    if width and width > 0 and target.SetWidth then target:SetWidth(width) end
    if height and height > 0 and target.SetHeight then target:SetHeight(height) end
    if source.GetJustifyH and target.SetJustifyH then
        local ok, value = PreviewSafety:Call(source, source.GetJustifyH)
        value = ok and PreviewSafety:String(value) or nil
        if value then target:SetJustifyH(value) end
    end
    if source.GetJustifyV and target.SetJustifyV then
        local ok, value = PreviewSafety:Call(source, source.GetJustifyV)
        value = ok and PreviewSafety:String(value) or nil
        if value then target:SetJustifyV(value) end
    end
    if source.CanWordWrap and target.SetWordWrap then
        local ok, value = PreviewSafety:Call(source, source.CanWordWrap)
        if ok then value = PreviewSafety:Boolean(value) else value = nil end
        if value ~= nil then target:SetWordWrap(value) end
    end

    -- The live button refresh is queued after a settings write, so its points
    -- may still describe the previous text offsets. Preview positions already
    -- come from the current snapshot through Visuals.TextAnchors.
    if copyAnchors == false then return true end

    local pointCount = source.GetNumPoints and PreviewSafety:GetNumber(source, source.GetNumPoints) or nil
    if not pointCount or pointCount <= 0 then return false end
    pointCount = math.floor(pointCount)
    local anchors = {}
    for pointIndex = 1, pointCount do
        local ok, rawPoint, rawRelativeTo, rawRelativePoint, rawX, rawY = PreviewSafety:Call(source, source.GetPoint, pointIndex)
        if ok then
            local point = PreviewSafety:String(rawPoint)
            local relativeToSafe = not PreviewSafety:IsSecret(rawRelativeTo)
            local relativePointSafe = not PreviewSafety:IsSecret(rawRelativePoint)
            local xSafe = not PreviewSafety:IsSecret(rawX)
            local ySafe = not PreviewSafety:IsSecret(rawY)
            local relativePoint = relativePointSafe and (rawRelativePoint == nil and point or PreviewSafety:String(rawRelativePoint)) or nil
            local x = xSafe and (rawX == nil and 0 or PreviewSafety:Number(rawX)) or nil
            local y = ySafe and (rawY == nil and 0 or PreviewSafety:Number(rawY)) or nil
            if point and relativeToSafe and relativePoint and x ~= nil and y ~= nil then
                anchors[#anchors + 1] = {
                    point,
                    MapPreviewTextRelativeFrame(rawRelativeTo, realButton, previewButton),
                    relativePoint,
                    x,
                    y,
                }
            end
        end
    end
    if #anchors < 1 then return false end
    if target.ClearAllPoints then target:ClearAllPoints() end
    for _, anchor in ipairs(anchors) do
        target:SetPoint(anchor[1], anchor[2], anchor[3], anchor[4], anchor[5])
    end
    return true
end

local function ApplyPreviewTextGeometry(button, realButton)
    if not (button and realButton) then return end
    CopyPreviewFontStringGeometry(button.HotKey, realButton.HotKey, realButton, button, false)
    CopyPreviewFontStringGeometry(button.Count, realButton.Count, realButton, button, false)
end

function SpecialSettings:RenderItemTextPreview(button, barId, cfg, state, index)
    local itemBars = GetYAB().ItemBars
    if not itemBars then return end
    local id
    if state.itemSetCaption and itemBars.CreateSetCaption then
        id = "equipmentSetName"
    elseif index == 1 and state.itemTrinket and itemBars.CreateTrinketLevelPreview
        and self:IsItemTextPreviewActive(barId, "trinketItemLevel") then
        id = "trinketItemLevel"
    else
        return
    end
    local preview = cfg
    if self:IsItemTextPreviewActive(barId, id) then
        local textStyle = GetYAB().TextStyle
        local spec = textStyle:GetSpecialText(barId, id)
        if spec and not self:IsRegisteredTextEnabled(cfg, spec) then
            -- An editor sample is useful even when the live label is switched off.
            local value = CopyValue(textStyle:ReadSpecialText(cfg, spec))
            value.enabled = true
            preview = { specialText = { [id] = value } }
        end
    end
    button.yabSpecialTextId = id
    if id == "equipmentSetName" then
        button.yabSpecialTextLabel = itemBars:CreateSetCaption(button, state.itemSetCaption, preview)
    else
        button.yabSpecialTextLabel = itemBars:CreateTrinketLevelPreview(button, preview)
    end
end

local function RenderPreviewButton(parent, db, barId, cfg, snapshot, index, width, height, visualSize, x, y, onRerender, options)
    options = options or {}
    local state = BuildPreviewButtonState(db, barId, cfg, snapshot, index, options.realButton, options.copyRealText == true)
    local button = CreatePreviewVisualButton(parent, db, barId, snapshot, width, height)
    button:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y)
    if button.SetFrameLevel and parent.GetFrameLevel then
        button:SetFrameLevel((parent:GetFrameLevel() or 1) + 1)
    end
    ApplyPreviewVisual(button, db, barId, snapshot, width, height, visualSize, state)
    local yab = GetYAB()
    local consumableData = yab.ConsumableData
    if selectedGroup == "items" and barId == "consumables" and state.itemBarSlot == yab.SpecialBars.consumableFirstSlots.food
        and IsSettingSupported(barId, "showExperienceFoodBadge") and cfg.showExperienceFoodBadge ~= false and consumableData then
        consumableData.PrepareExperienceBadge(button)
        consumableData.PaintExperienceBadge(button, { experienceFood = true }, true)
    end
    SpecialSettings:RenderItemTextPreview(button, barId, cfg, state, index)
    if yab.UtilityTools and yab.ClassTools:IsClassBar(barId) then
        local key = state.classToolKey or select(2, yab.UtilityTools:GetSampleSpellID(barId, index, cfg))
        local liveButton = options.realButton or not IsClassBarSamplePreview(barId) and GetPreviewRecordButton(GetPreviewRecord(barId), index)
        if liveButton then
            local meta = yab.SecureFactory:GetButtonMeta(liveButton)
            key = meta and meta.classToolKey or key
        end
        button.classToolId, button.classToolKey = barId, key
        button:RegisterForDrag("LeftButton")
        button:SetScript("OnDragStart", function(self)
            if yab.ClassTools:BeginDrag(self, self.classToolId, editorState.previewButtons, snapshot.rows or cfg.rows) then
                StopPreviewDrag()
            end
        end)
        button:SetScript("OnDragStop", function(self)
            if yab.ClassTools:FinishDrag(self) and onRerender then onRerender() end
        end)
        yab.ClassTools:PrepareDragFeedback(button)
        local city = state.classToolSpell and yab.ClassToolData.cityKeys[state.classToolSpell]
        if city or state.classToolCaption then
            local visual = yab.Visuals.buttons[button]
            local caption = state.classToolCaption or T("class_tools.city_" .. city)
            local label = GUI2:CreateText(visual and visual.classTextHost or button, caption, "font.size.sm", "color.text.primary", "CENTER")
            if state.classToolClass then yab.ClassTools:AnchorTeamClassCaption(label,button,state.classToolClass,cfg)
            else yab.ClassTools:AnchorCaption(label,button,snapshot);yab.ClassTools:StyleText(label) end
        end
    end
    local professionQualityPreviewActive = editorState.textSettingsType == "professionQuality"
        and editorState.textSettingsPopover ~= nil
    if index == 1
        and professionQualityPreviewActive
        and HasClientCapability("professionQuality")
        and IsOrdinaryBar(db, barId) then
        local yab = GetYAB()
        local visuals = yab and yab.Visuals
        if visuals and visuals.ApplyProfessionQuality then
            visuals:ApplyProfessionQuality(button, GetPreviewProfessionQualityAtlas(), {
                showProfessionQuality = true,
                professionQualitySize = snapshot and snapshot.professionQualitySize,
                professionQualityOffsetX = snapshot and snapshot.professionQualityOffsetX,
                professionQualityOffsetY = snapshot and snapshot.professionQualityOffsetY,
            })
        end
    end
    if SpecialSettings:ShouldCopyPreviewTextGeometry(options) then
        ApplyPreviewTextGeometry(button, options.realButton)
    end
    SyncPreviewTextOverlayLevel(button)
    button:SetScript("OnMouseDown", function(self)
        if self.classToolKey and IsShiftKeyDown() then return end
        local strip = self:GetParent()
        local viewport = strip and strip:GetParent()
        StartPreviewPanDrag(self, viewport, strip)
    end)
    button:SetScript("OnMouseUp", StopPreviewDrag)

    return button, state
end

local function ApplyDisabledPreviewPresentation(strip)
    if not strip then return end
    strip:SetAlpha(PREVIEW_DISABLED_ALPHA)
    for _, button in ipairs(editorState.previewButtons or {}) do
        if button and button.GetParent and button:GetParent() == strip
            and button.icon and button.icon.SetDesaturated then
            button.icon:SetDesaturated(true)
        end
    end
end

local function RenderActionBarPreview(parent, db, barId, cfg, viewport, onRerender)
    local yab = GetYAB()
    if yab and yab.ClassTools and (barId == "classTools" or yab.ClassTools:IsClassBar(barId)) then
        cfg = yab.ClassTools:GetPreviewConfig(barId, db)
        barId = yab.ClassTools:GetPreviewBarId(barId)
    end
    local snapshot = GetPreviewSnapshot(db, barId, cfg)
    local layout = BuildPreviewLayout(db, barId, cfg, snapshot)
    local count = layout.count or 1
    local width = layout.width or 1
    local height = layout.height or 1
    local shadowInset = snapshot.shadow ~= false and (tonumber(snapshot.size) or 36) / 6 or 0
    local strip = GUI2:CreateFrame(parent, { width = width + shadowInset * 2, height = height + shadowInset * 2 })
    strip:SetSize(width + shadowInset * 2, height + shadowInset * 2)
    if strip.SetFrameLevel and parent.GetFrameLevel then
        strip:SetFrameLevel((parent:GetFrameLevel() or 1) + 1)
    end
    UpdatePreviewStripPosition(viewport, strip)

    local sampleShown, emptySampleButton
    for index = 1, count do
        local position = layout.positions and layout.positions[index]
        if position then
            local previewBarId = position.memberBarId or barId
            local previewIndex = position.memberIndex or index
            local previewSnapshot = snapshot
            if position.memberBarId then
                previewSnapshot = CopyValue(snapshot)
                local yab = GetYAB()
                local specialBars = yab and yab.SpecialBars
                if specialBars and specialBars.NormalizeConfigSnapshot then
                    specialBars:NormalizeConfigSnapshot(previewBarId, previewSnapshot, cfg)
                end
            end
            local button, state = RenderPreviewButton(
                strip,
                db,
                previewBarId,
                cfg,
                previewSnapshot,
                previewIndex,
                position.width or 36,
                position.height or position.width or 36,
                position.visualSize or position.width or 36,
                (position.x or 0) + shadowInset,
                (position.y or 0) - shadowInset,
                onRerender,
                {
                    realButton = position.realButton,
                    copyRealText = editorState.mode == PREVIEW_MODE_PREVIEW and cfg.enabled ~= false,
                }
            )
            if selectedGroup == "text" and not state.itemSetCaption
                and SpecialSettings:IsTextTypeSupported(previewBarId, "cooldown")
                and (PreviewSafety:Number(previewSnapshot.cooldownTextSize) or 0) > 0 then
                if state.itemBarDurationSample then
                    SpecialSettings:RenderCooldownTextSample(button, yab.Visuals, state.itemBarDurationSample)
                elseif not sampleShown then
                    if state.hasAction then
                        sampleShown = SpecialSettings:RenderCooldownTextSample(button, yab.Visuals)
                    elseif not emptySampleButton then
                        emptySampleButton = button
                    end
                end
            end
        end
    end
    if not sampleShown and emptySampleButton then
        SpecialSettings:RenderCooldownTextSample(emptySampleButton, yab.Visuals)
    end
    if cfg.enabled == false then
        ApplyDisabledPreviewPresentation(strip)
    end
    return strip, width, height
end

local function RenderSelectorMenu(anchor, db, onSelect)
    local wasOpen = editorState.selectorMenu and editorState.selectorMenu:IsShown()
    ReleaseEditorWidget("selectorMenu")
    if wasOpen then return end

    local yab = GetYAB()
    local menuWidth = 370
    local padding = 12
    local normalButtonWidth = 56
    local normalGap = 10
    local rowHeight = 28
    local menu = GUI2:CreatePanel(anchor, {
        width = menuWidth,
        height = 172,
        surface = "color.surface.popup",
        border = "color.popup.border",
        shadow = true,
    })
    menu:SetPoint("TOPLEFT", anchor, "BOTTOMLEFT", 0, -4)
    menu:SetClampedToScreen(true)
    menu:SetFrameLevel((anchor:GetFrameLevel() or 1) + 20)
    editorState.selectorMenu = menu

    local titleNormal = GUI2:CreateText(menu, T("settings.selector.normal_bars", "普通动作条"), "font.size.sm", "color.text.secondary")
    titleNormal:SetPoint("TOPLEFT", 12, -10)
    for index, barId in ipairs(yab and yab.BAR_ORDER or {}) do
        if db.bars and db.bars[barId] then
            local cfg = db.bars[barId]
            local current = barId
            local row = math.floor((index - 1) / 4)
            local col = (index - 1) % 4
            local button = CreateSelectorItem(menu, BAR_BUTTON_LABELS[barId] or tostring(barId), normalButtonWidth, cfg.enabled ~= false, current == selectedBarId, function()
                ResetEditorForBarChange()
                SelectSettingsBar(db, current)
                if onSelect then onSelect() end
            end)
            button:SetPoint("TOPLEFT", menu, "TOPLEFT", padding + col * (normalButtonWidth + normalGap), -30 - row * rowHeight)
        end
    end

    local order = GetSettingsSpecialBarOrder(yab, db)
    local cursorY, usedBottom = -88, -76
    local function RenderSection(titleKey, fallback, classTools)
        local cursorX, started = padding, false
        for _, barId in ipairs(order) do
            local cfg = GetBarConfig(db, barId)
            if cfg and SpecialSettings:IsSettingsGroupSupported(barId, "class") == classTools then
                if not started then
                    local title = GUI2:CreateText(menu, T(titleKey, fallback), "font.size.sm", "color.text.secondary")
                    title:SetPoint("TOPLEFT", padding, cursorY)
                    cursorY, started = cursorY - 20, true
                end
                local current = barId
                local minWidth = SPECIAL_BUTTON_WIDTHS[barId] or 78
                local maxWidth = classTools and (menuWidth - padding * 2) or nil
                local label = T(SpecialSettings:GetBarLabelKey(barId, true), GetBarLabel(barId, cfg))
                local button = CreateSelectorItem(menu, label, minWidth, cfg.enabled ~= false, current == selectedBarId, function()
                    ResetEditorForBarChange()
                    SelectSettingsBar(db, current, true)
                    if onSelect then onSelect() end
                end, maxWidth)
                local width = button:GetWidth()
                if cursorX > padding and (barId == "questItems" or (cursorX + width) > (menuWidth - padding)) then
                    cursorX = padding
                    cursorY = cursorY - rowHeight
                end
                button:SetPoint("TOPLEFT", menu, "TOPLEFT", cursorX, cursorY)
                cursorX = cursorX + width + 6
                usedBottom = cursorY - 24
            end
        end
        if started then cursorY = usedBottom - 10 end
    end
    RenderSection("settings.selector.special_bars", "特殊动作条", false)
    RenderSection("settings.selector.class_tools", "职业工具条", true)
    menu:SetHeight(math.max(142, math.abs(usedBottom) + 12))
    menu:Show()
end

local function RenderBarSelector(parent, db, x, y, width, onSelect)
    local frame = GUI2:CreateFrame(parent, { width = width, height = HEADER_CONTROL_HEIGHT })
    frame:SetPoint("TOPLEFT", x, y)
    local barId = EnsureSelectedBar(db)
    local cfg = GetBarConfig(db, barId)
    local selector = GUI2:CreateButtonFrame(frame, {
        template = "BackdropTemplate",
        width = width,
        height = HEADER_CONTROL_HEIGHT,
        onClick = function(button)
            RenderSelectorMenu(button, db, onSelect)
        end,
    })
    GUI2:SkinDropdownButton(selector)
    selector:SetPoint("TOPLEFT", 0, 0)
    local selectorDot = GUI2:CreateFrame(selector, { width = SELECTOR_DOT_SIZE, height = SELECTOR_DOT_SIZE })
    selectorDot:SetPoint("LEFT", selector, "LEFT", 10, 0)
    local selectorDotTexture = selectorDot:CreateTexture(nil, "ARTWORK")
    selectorDotTexture:SetAllPoints()
    local colorKey = cfg.enabled == false and "color.text.disabled" or "color.state.success"
    local r, g, b, a = GUI2:GetColor(colorKey)
    selectorDotTexture:SetColorTexture(r or 1, g or 1, b or 1, a == nil and 1 or a)
    selectorDot.texture = selectorDotTexture
    if selector.text then
        selector.text:SetText(GetBarLabel(barId, cfg))
        selector.text:ClearAllPoints()
        selector.text:SetPoint("LEFT", selectorDot, "RIGHT", 8, 0)
        selector.text:SetPoint("RIGHT", selector, "RIGHT", -24, 0)
    end
    selector.yabSelectorDot = selectorDot
    return frame, 26
end

local function ShowCopyMenu(parent, db, barId, onRerender)
    local wasOpen = editorState.copyMenu and editorState.copyMenu:IsShown()
    ReleaseEditorWidget("copyMenu")
    if wasOpen then return end
    local menu = GUI2:CreatePanel(parent, {
        width = 154,
        height = 64,
        surface = "color.surface.popup",
        border = "color.popup.border",
        shadow = true,
    })
    menu:SetPoint("TOPRIGHT", parent, "TOPRIGHT", -12, -36)
    menu:SetFrameLevel((parent:GetFrameLevel() or 1) + 20)
    editorState.copyMenu = menu

    local copyTo = CreateButton(menu, T("settings.copy_to_other_bars", "复制到其他条"), 132, function()
        ReleaseEditorWidget("copyMenu")
        ShowCopyTargetsPopup(db, barId, onRerender)
    end, "default", 24, "copy")
    copyTo:SetPoint("TOP", 0, -6)
    local copyFrom = CreateButton(menu, T("settings.copy_from_other_bar", "从其他条复制"), 132, function()
        ReleaseEditorWidget("copyMenu")
        ShowCopySourcePopup(db, barId, onRerender)
    end, "default", 24, "copy")
    copyFrom:SetPoint("TOP", 0, -34)
    menu:Show()
end

SpecialSettings.itemVisibilityOptions = {
    { field = "keepVisibleOnCooldown", label = "item_bars.keep_visible_on_cooldown" },
    { field = "keepVisibleInInstance", label = "item_bars.keep_visible_in_instance" },
}

function SpecialSettings:CloseItemVisibilityPopup()
    local popup = self.itemVisibilityPopup
    if popup and popup:IsShown() then popup:Hide() end
end

function SpecialSettings:OpenItemVisibilityPopup(anchor, cfg)
    local popup = self.itemVisibilityPopup
    if popup and popup:IsShown() and popup.anchor == anchor then popup:Hide(); return end
    if GUI2.VisibilityRuleOpenEditor then GUI2.VisibilityRuleOpenEditor:ClosePanel() end
    if GameTooltip then GameTooltip:Hide() end
    if not popup then
        local blocker = GUI2:CreateFrame(UIParent, { mouse = true, hidden = true })
        blocker:SetAllPoints(UIParent)
        blocker:SetFrameStrata("FULLSCREEN_DIALOG")
        blocker:SetFrameLevel(715)
        popup = GUI2:CreatePanel(UIParent, { width = 320, height = 172,
            surface = "color.surface.popup", border = "color.popup.border", shadow = true })
        popup:Hide()
        popup:SetFrameStrata("FULLSCREEN_DIALOG")
        -- The standard branch detail and its dismiss layer open above this panel.
        popup:SetFrameLevel(716)
        popup:SetClampedToScreen(true)
        if S.RegisterScaleWindow then S:RegisterScaleWindow(popup) end
        popup:EnableMouse(true)
        popup:EnableKeyboard(true)
        popup:SetScript("OnKeyDown", function(self, key)
            self:SetPropagateKeyboardInput(key ~= "ESCAPE")
            if key == "ESCAPE" and not self.rules:IsPanelOpen() then self:Hide() end
        end)
        popup:SetScript("OnHide", function(self)
            self.rules:ClosePanel()
            self.rules.binding = nil
            self:ClearAllPoints()
            self.anchor, self.config = nil, nil
            blocker:Hide()
        end)
        blocker:SetScript("OnMouseDown", function() popup:Hide() end)
        popup.blocker = blocker
        local title = GUI2:CreateText(popup, CT("visibility.title", "显示规则"), "font.size.md", "color.text.heading", "LEFT")
        title:SetPoint("TOPLEFT", 12, -12)
        local close = CreateButton(popup, "", 24, function() popup:Hide() end, "default", 24, "x")
        close:SetPoint("TOPRIGHT", -6, -6)
        local function WriteSetting(field, value, profileOnly)
            local config = popup.config
            if not config or config ~= GetBarConfig(GetDB(), selectedBarId) then
                popup:Hide()
                return
            end
            SetSetting(config, field, value, "visibility", profileOnly)
        end
        popup.rules = GUI2.Form:CreateVisibilityRuleEditor(popup, {
            width = 296, labelWidth = 84, controlWidth = 212, allowHover = true,
            set = function(rule)
                WriteSetting("visibility", rule)
                if popup.anchor then popup.anchor:SetValue(rule, true) end
            end,
        })
        popup.rules:SetPoint("TOPLEFT", 12, -36)
        popup.checkboxes = {}
        for index, option in ipairs(self.itemVisibilityOptions) do
            local checkbox = GUI2.Form:CreateCheckbox(popup, {
                text = T(option.label), width = 296, height = 26,
                set = function(value) WriteSetting(option.field, value == true, true) end,
            })
            checkbox:SetPoint("TOPLEFT", 12, -108 - (index - 1) * 27)
            popup.checkboxes[index] = checkbox
        end
        self.itemVisibilityPopup = popup
    end
    popup.anchor, popup.config, popup.rules.binding = anchor, cfg, cfg
    popup.rules:SetValue(cfg.visibility, true)
    for index, option in ipairs(self.itemVisibilityOptions) do
        popup.checkboxes[index]:SetValue(cfg[option.field] ~= false, true)
    end
    popup:ClearAllPoints()
    local below = (anchor:GetBottom() or 0) * anchor:GetEffectiveScale()
    if below < (popup:GetHeight() + 4) * popup:GetEffectiveScale() then
        popup:SetPoint("BOTTOMLEFT", anchor, "TOPLEFT", 0, 4)
    else
        popup:SetPoint("TOPLEFT", anchor, "BOTTOMLEFT", 0, -4)
    end
    popup.blocker:Show()
    popup:Show()
end

local function CreateVisibilityEditor(parent, cfg, width, compact)
    if selectedBarId == "paladinBlessings" then
        return GUI2.Form:CreateDropdown(parent, {width=width,height=compact and 24 or 28,
            options={{value="raid",text=T("class_tools.blessing_visibility_raid")},
                {value="group",text=T("class_tools.blessing_visibility_group")},
                {value="always",text=T("class_tools.blessing_visibility_always")}},
            get=function() return cfg.teamVisibility or "raid" end,
            set=function(value) SetSetting(cfg,"teamVisibility",value,"structure") end})
    end
    local editor = GUI2.Form:CreateVisibilityRuleEditor(parent, {
        width = width, height = compact and 24 or nil, popupWidth = 320,
        labelWidth = compact and 128 or math.min(128, math.floor(width * 0.35)),
        controlWidth = compact and 270 or math.max(width - math.min(128, math.floor(width * 0.35)) - 12, 60),
        compact = compact, allowHover = true, binding = cfg,
        value = cfg.visibility,
        get = function() return cfg.visibility end,
        set = function(rule) SetSetting(cfg, "visibility", rule, "visibility") end,
    })
    if compact and SpecialSettings:IsItemBar(selectedBarId) then
        editor.button:SetScript("OnMouseUp", function()
            if not editor.gui2Disabled then SpecialSettings:OpenItemVisibilityPopup(editor, cfg) end
        end)
        editor:HookScript("OnHide", function()
            local popup = SpecialSettings.itemVisibilityPopup
            if popup and popup.anchor == editor then popup:Hide() end
        end)
    end
    return editor
end

local PREVIEW_CONTROL_GAP = 10
local PREVIEW_CONTROL_WIDTHS = {
    enabled = 80,
    visibility = 250,
}

local function BuildPreviewControlSpecs(barId)
    local enabledLabelExtraWidth = barId == "classTools" and 30 or 0
    local specs = barId == SpecialSettings.specialGroupId
        and {
            { id = "visibility", width = PREVIEW_CONTROL_WIDTHS.visibility },
        }
        or {
            { id = "enabled", width = PREVIEW_CONTROL_WIDTHS.enabled + enabledLabelExtraWidth },
            { id = "visibility", width = PREVIEW_CONTROL_WIDTHS.visibility - enabledLabelExtraWidth },
        }
    local width = math.max(#specs - 1, 0) * PREVIEW_CONTROL_GAP
    for index = 1, #specs do
        width = width + specs[index].width
    end
    return specs, width
end

local function RenderPreviewControls(parent, db, barId, cfg, onRerender)
    if editorState.mode ~= PREVIEW_MODE_PREVIEW then return end
    local controlLevel = parent and parent.GetFrameLevel and ((parent:GetFrameLevel() or 1) + 8) or nil
    local function RaisePreviewControl(control)
        if control and controlLevel and control.SetFrameLevel then
            control:SetFrameLevel(controlLevel)
        end
    end

    local y = 12
    local specs, groupWidth = BuildPreviewControlSpecs(barId)
    local controlGroup = GUI2:CreateFrame(parent, { width = groupWidth, height = 24 })
    controlGroup:SetPoint("BOTTOM", parent, "BOTTOM", 0, y)
    local previous
    for index = 1, #specs do
        local spec = specs[index]
        local control
        if spec.id == "enabled" then
            local actionText = cfg.enabled == false
                and T("settings.enable_bar_action", "启用")
                or T("settings.disable_bar_action", "停用")
            if barId == "classTools" then
                actionText = T(cfg.enabled == false and "class_tools.enable_shared" or "class_tools.disable_shared")
            end
            control = CreateButton(controlGroup, actionText, spec.width, function()
                cfg.enabled = cfg.enabled == false
                ApplyStructuralRefresh(GetDB(), selectedBarId, "settings:enabled")
                PatchConfigSetSetting(
                    selectedBarId,
                    "enabled",
                    cfg.enabled,
                    "settings:enabled"
                )
                if not SpecialSettings:IsItemBar(selectedBarId) and IsSpecialBar(GetDB(), selectedBarId) and S.ShowReload then
                    S:ShowReload()
                end
                if onRerender then
                    onRerender()
                elseif RefreshPreviewOnly then
                    RefreshPreviewOnly("structure")
                end
            end, cfg.enabled == false and "success" or "default", 24,
                barId ~= "classTools" and (cfg.enabled == false and "play" or "square") or nil)
        elseif spec.id == "visibility" then
            control = CreateVisibilityEditor(controlGroup, cfg, spec.width, true)
        end
        if control then
            if previous then
                control:SetPoint("LEFT", previous, "RIGHT", PREVIEW_CONTROL_GAP, 0)
            else
                control:SetPoint("LEFT", controlGroup, "LEFT", 0, 0)
            end
            RaisePreviewControl(control)
            previous = control
        end
    end
end

function SpecialSettings:RenderClassToolsPreview(frame, db, barId, onRerender)
    local tools = GetYAB().ClassTools
    local previewId = tools:GetPreviewBarId(barId)
    for index, class in ipairs(tools.classOrder) do
        local id = tools.classes[class]
        local coords = CLASS_ICON_TCOORDS and CLASS_ICON_TCOORDS[class]
        if coords then
            local insetX, insetY = (coords[2] - coords[1]) / 16, (coords[4] - coords[3]) / 16
            coords = { coords[1] + insetX, coords[2] - insetX, coords[3] + insetY, coords[4] - insetY }
        end
        local button = GUI2:CreateIconSlot(frame, {
            shape = "theme",
            size = 26,
            icon = "Interface\\GLUES\\CHARACTERCREATE\\UI-CHARACTERCREATE-CLASSES",
            texCoords = coords,
            crop = false,
            selected = previewId == id,
            onClick = function()
                selectedBarId = tools:SelectClass(class, db)
                if onRerender then onRerender() end
            end,
        })
        button:SetPoint("TOPLEFT", 12 + (index - 1) * 32, -12)
        button:SetFrameLevel(frame:GetFrameLevel() + 12)
        local config = tools:GetConfig(id, db)
        if config and button.icon and button.icon.SetDesaturated then
            button.icon:SetDesaturated(config.enabled == false)
        end
    end
    local independent = tools:IsIndependent(previewId, db)
    local actionWidth = 120
    local toggle = CreateButton(frame, T(independent and "class_tools.join" or "class_tools.detach"), actionWidth, function()
        if tools:SetIndependent(previewId, not independent) then
            selectedBarId = tools:GetSettingsBarId(previewId)
            if onRerender then onRerender() end
        end
    end, "default", 24)
    toggle:SetPoint("BOTTOMRIGHT", -12, 10)
    toggle:SetFrameLevel(frame:GetFrameLevel() + 12)
    if barId == "classTools" then
        local own = db.specialBars[previewId]
        local disabled = own.classToolsEnabled == false
        local classToggle = CreateButton(frame, T(disabled and "class_tools.enable_class" or "class_tools.disable_class"), actionWidth, function()
            own.classToolsEnabled = disabled
            local reason = "settings:classToolsEnabled"
            ApplyStructuralRefresh(db, previewId, reason)
            PatchConfigSetSetting(previewId, "classToolsEnabled", disabled, reason)
            if onRerender then onRerender() end
        end, disabled and "success" or "default", 24)
        classToggle:SetPoint("BOTTOMRIGHT", toggle, "TOPRIGHT", 0, 4)
        classToggle:SetFrameLevel(frame:GetFrameLevel() + 12)
    end
end

local function RenderPreviewContent(panel, db, barId, width, onRerender)
    local cfg = GetBarConfig(db, barId)
    -- 普通容器只划分生命周期，沿用外框的坐标、层级和缩放。
    local frame = GUI2:CreateFrame(panel, {
        allPoints = true,
        frameLevel = panel:GetFrameLevel(),
    })
    editorState.previewContent = frame
    editorState.previewDb = db
    editorState.previewBarId = barId

    local label = GUI2:CreateText(frame, BuildModePromptText(), "font.size.md", "color.text.primary", "LEFT")
    label:SetPoint("TOPLEFT", 12, -18)
    StartModePromptPulse(label)

    local viewportHeight = 154
    local viewport = GUI2:CreateFrame(frame, { width = width - 24, height = viewportHeight })
    viewport:SetPoint("TOPLEFT", 12, -12)
    if viewport.SetFrameLevel and frame.GetFrameLevel then
        viewport:SetFrameLevel((frame:GetFrameLevel() or 1) + 1)
    end
    if viewport.SetClipsChildren then viewport:SetClipsChildren(true) end
    viewport:EnableMouse(true)

    local strip = RenderActionBarPreview(viewport, db, barId, cfg, viewport, onRerender)
    viewport:SetScript("OnMouseDown", function(self)
        StartPreviewPanDrag(self, viewport, strip)
    end)
    viewport:SetScript("OnMouseUp", StopPreviewDrag)

    local copy
    if barId ~= SpecialSettings.specialGroupId then
        copy = GUI2.Form:CreateIconButton(frame, {
            size = 24,
            icon = SettingsIcon("copy"),
            crop = false,
            tooltip = T("settings.copy_to_other_bars", "复制"),
            onClick = function()
                ShowCopyMenu(frame, db, barId, onRerender)
            end,
        })
        copy:SetPoint("TOPRIGHT", -12, -14)
        if copy.SetFrameLevel and frame.GetFrameLevel then
            copy:SetFrameLevel((frame:GetFrameLevel() or 1) + 8)
        end
    end

    local reset = GUI2.Form:CreateIconButton(frame, {
        size = 24,
        icon = SettingsIcon("rotate-ccw"),
        crop = false,
        tooltip = T("settings.restore_default", "恢复默认"),
        onClick = function()
            local function ApplyReset()
                if frame.gui2Released then return end
                ResetSettingsToDefault(barId, cfg)
                if onRerender then
                    onRerender()
                elseif RefreshPreviewOnly then
                    RefreshPreviewOnly("structure")
                end
            end
            if S.ShowConfirmPopup then
                S:ShowConfirmPopup(T("settings.confirm_restore_default", "恢复当前动作条的设置默认值？"), ApplyReset, {
                    acceptTone = "danger",
                    ownerFrame = frame,
                    dismissWithOwner = true,
                })
            else
                ApplyReset()
            end
        end,
    })
    if copy then
        reset:SetPoint("RIGHT", copy, "LEFT", -6, 0)
    else
        reset:SetPoint("TOPRIGHT", -12, -14)
    end
    if reset.SetFrameLevel and frame.GetFrameLevel then
        reset:SetFrameLevel((frame:GetFrameLevel() or 1) + 8)
    end

    RenderPreviewControls(frame, db, barId, cfg, onRerender)
    if barId ~= "paladinBlessings" and SpecialSettings:IsSettingsGroupSupported(barId, "class") then
        label:Hide()
        SpecialSettings:RenderClassToolsPreview(frame, db, barId, onRerender)
    end
end

local function RenderPreviewEditor(parent, db, barId, x, y, width, onRerender)
    local frame = GUI2:CreatePanel(parent, {
        width = width,
        height = 178,
        surface = "color.settings.panel",
        border = "color.border.default",
        pixelOutline = true,
    })
    frame:SetPoint("TOPLEFT", x, y)
    frame:EnableMouse(true)
    frame:SetScript("OnMouseUp", StopPreviewDrag)
    editorState.owner = parent
    editorState.previewFrame = frame
    editorState.previewParent = parent
    editorState.previewWidth = width
    editorState.previewOnRerender = onRerender
    RenderPreviewContent(frame, db, barId, width, onRerender)
    return frame, 178
end

RefreshPreviewOnly = function(reason)
    -- Visibility changes update summaries through the shared editor binding.
    -- Rebuilding here destroys the open popup owner and interrupts multi-selection.
    if reason == "visibility" then return true end
    local parent = editorState.previewParent
    if editorState.refreshingPreview or not parent or parent.gui2Released then
        return false
    end
    local db = GetDB() or editorState.previewDb
    local barId = selectedBarId or editorState.previewBarId
    local cfg = db and GetBarConfig(db, barId)
    if not (db and cfg) then return false end

    if reason == "text-position" then
        local yab = GetYAB()
        local visuals = yab and yab.Visuals
        if not (visuals and visuals.TextAnchors) then return false end
        -- Keep the existing preview frames, contents and pan position while dragging.
        for _, button in ipairs(editorState.previewButtons or {}) do
            local snapshot = button.yabConfigSnapshot
            local visual = visuals.buttons and visuals.buttons[button]
            if snapshot and visual then
                for _, prefix in ipairs(yab.TextStyle.prefixes) do
                    snapshot[prefix.."OffsetX"] = cfg[prefix.."OffsetX"] or 0
                    snapshot[prefix.."OffsetY"] = cfg[prefix.."OffsetY"] or 0
                end
                visuals.TextAnchors:Apply(button, visual, snapshot)
                SpecialSettings:AnchorCooldownTextSample(button, visual, snapshot, visuals.TextAnchors)
            end
        end
        return true
    end

    local panel = editorState.previewFrame
    if not panel or panel.gui2Released then return false end
    editorState.refreshingPreview = true
    ClearPreviewTransientState()
    ReleaseEditorWidget("previewContent")
    RenderPreviewContent(panel, db, barId, editorState.previewWidth, editorState.previewOnRerender)
    editorState.refreshingPreview = nil
    return true
end

local function CreateCopyPopup(width, height)
    ReleaseEditorWidget("copyPopup", true)
    local popup = GUI2:CreatePanel(UIParent, {
        width = width,
        height = height,
        surface = "color.surface.popup",
        border = "color.popup.border",
        shadow = true,
    })
    editorState.copyPopup = popup
    S:RegisterScaleWindow(popup)
    popup:SetPoint("CENTER")
    popup:SetFrameStrata("FULLSCREEN_DIALOG")
    popup:SetFrameLevel(9999)
    popup:EnableMouse(true)
    local function Close()
        if editorState.copyPopup == popup then ReleaseEditorWidget("copyPopup", true) end
    end
    return popup, Close
end

ShowCopySourcePopup = function(db, targetBarId, onComplete)
    if not (GUI2 and GUI2.Form and UIParent and db) then return end
    local targetConfig, group, groupTable = GetBarConfig(db, targetBarId)
    if not targetConfig or not groupTable then return end

    local popup, Close = CreateCopyPopup(340, 260)
    local title = GUI2:CreateText(popup, T("settings.copy_source_title", "从其他条复制"), "font.size.lg", "color.text.heading")
    title:SetPoint("TOP", 0, -18)

    local close = CreateButton(popup, T("settings.close", "关闭"), 82, Close, "default", nil, "x")
    close:SetPoint("BOTTOM", 0, 18)

    local order = GetOrderForGroup(group)
    local columns = 2
    local itemWidth = 126
    local itemHeight = 26
    local gapX = 14
    local gapY = 10
    local startX = -((columns * itemWidth + (columns - 1) * gapX) / 2)
    local index = 0

    for _, sourceBarId in ipairs(order) do
        if sourceBarId ~= targetBarId and groupTable[sourceBarId] then
            index = index + 1
            local row = math.floor((index - 1) / columns)
            local col = (index - 1) % columns
            local currentSource = sourceBarId
            local button = CreateButton(popup, GetBarLabel(currentSource, groupTable[currentSource]), itemWidth, function()
                CopySettings(groupTable[currentSource], targetConfig, targetBarId, currentSource)
                ApplyStructuralRefresh(db, targetBarId, "settings:copy")
                AutoSaveCurrentConfigSet("settings:copy")
                Close()
                if onComplete then onComplete() end
            end, "accent")
            button:SetPoint("TOPLEFT", popup, "TOP", startX + col * (itemWidth + gapX), -56 - row * (itemHeight + gapY))
        end
    end

    popup:Show()
end

ShowCopyTargetsPopup = function(db, sourceBarId, onComplete)
    if not (GUI2 and GUI2.Form and UIParent and db) then return end
    local sourceConfig, group, groupTable = GetBarConfig(db, sourceBarId)
    if not sourceConfig or not groupTable then return end

    local targetIds = {}
    for _, targetBarId in ipairs(GetOrderForGroup(group)) do
        if targetBarId ~= sourceBarId and groupTable[targetBarId] then
            targetIds[#targetIds + 1] = targetBarId
        end
    end

    local columns = 2
    local itemWidth = 170
    local itemHeight = 28
    local gapX = 16
    local gapY = 8
    local rows = math.max(math.ceil(#targetIds / columns), 1)
    local popupWidth = 430
    local popupHeight = math.max(246, 154 + rows * (itemHeight + gapY))
    local selectedTargets = {}
    local checkboxes = {}

    local popup, Close = CreateCopyPopup(popupWidth, popupHeight)
    local title = GUI2:CreateText(popup, T("settings.copy_targets_title", "复制到指定动作条"), "font.size.lg", "color.text.heading")
    title:SetPoint("TOP", 0, -18)

    local feedback = GUI2:CreateText(popup, "", "font.size.sm", "color.text.warning", "CENTER")
    feedback:SetPoint("BOTTOM", popup, "BOTTOM", 0, 58)
    feedback:SetWidth(popupWidth - 44)

    local function SetFeedback(text)
        if feedback and feedback.SetText then
            feedback:SetText(text or "")
        end
    end

    local function SetAllTargets(value)
        value = value == true
        for _, targetBarId in ipairs(targetIds) do
            selectedTargets[targetBarId] = value or nil
            local checkbox = checkboxes[targetBarId]
            if checkbox and checkbox.SetChecked then
                checkbox:SetChecked(value, true)
            end
        end
        SetFeedback("")
    end

    local selectAll = CreateButton(popup, T("settings.copy_targets_select_all", "全选"), 82, function()
        SetAllTargets(true)
    end, "default", 24, "check")
    selectAll:SetPoint("TOP", popup, "TOP", -48, -48)

    local clear = CreateButton(popup, T("settings.copy_targets_clear", "清空"), 82, function()
        SetAllTargets(false)
    end, "default", 24, "x")
    clear:SetPoint("LEFT", selectAll, "RIGHT", 12, 0)

    local startX = -((columns * itemWidth + (columns - 1) * gapX) / 2)
    for index, targetBarId in ipairs(targetIds) do
        local row = math.floor((index - 1) / columns)
        local col = (index - 1) % columns
        local currentTarget = targetBarId
        local checkbox = GUI2.Form:CreateCheckbox(popup, {
            label = GetBarLabel(currentTarget, groupTable[currentTarget]),
            width = itemWidth,
            height = itemHeight,
            get = function() return selectedTargets[currentTarget] == true end,
            set = function(value)
                selectedTargets[currentTarget] = value == true or nil
                SetFeedback("")
            end,
        })
        checkbox:SetPoint("TOPLEFT", popup, "TOP", startX + col * (itemWidth + gapX), -84 - row * (itemHeight + gapY))
        checkboxes[currentTarget] = checkbox
    end

    local copy = CreateButton(popup, T("settings.copy_targets_apply", "复制"), 104, function()
        local changedBars = {}
        for _, targetBarId in ipairs(targetIds) do
            if selectedTargets[targetBarId] == true then
                CopySettings(sourceConfig, groupTable[targetBarId], targetBarId, sourceBarId)
                changedBars[#changedBars + 1] = targetBarId
            end
        end
        if #changedBars == 0 then
            SetFeedback(T("settings.copy_targets_empty", "请选择至少一个目标动作条。"))
            return
        end
        SyncAllConfigSnapshots(db)
        for _, changedBarId in ipairs(changedBars) do
            ApplyStructuralRefresh(db, changedBarId, "settings:copy")
        end
        AutoSaveCurrentConfigSet("settings:copy-targets")
        Close()
        if onComplete then onComplete() end
    end, "accent", nil, "copy")
    copy:SetPoint("BOTTOM", popup, "BOTTOM", -62, 18)

    local close = CreateButton(popup, T("settings.close", "关闭"), 104, Close, "default", nil, "x")
    close:SetPoint("LEFT", copy, "RIGHT", 20, 0)

    popup:Show()
end

local ALIGNED_LAYOUT = {
    labelWidth = 118,
    labelGap = 10,
    valueWidth = 56,
    valueGap = 10,
    rowHeight = 32,
    rowGap = 10,
    columnGap = 32,
    minBodyWidth = 150,
}

local COMPACT_TWO_COLUMN_LAYOUT = {
    labelWidth = 112,
    labelGap = 8,
    columnGap = 20,
    minBodyWidth = 120,
}

local APPEARANCE_LAYOUT = {
    labelWidth = 112, labelGap = 8, columnGap = 20, minBodyWidth = 120,
    rowGap = 4,
}

local function GetAlignedBodyWidth(width, layout)
    layout = type(layout) == "table" and layout or ALIGNED_LAYOUT
    local availableWidth = math.max(tonumber(width) or 640, 320)
    local columnGap = tonumber(layout.columnGap) or ALIGNED_LAYOUT.columnGap
    local labelWidth = tonumber(layout.labelWidth) or ALIGNED_LAYOUT.labelWidth
    local labelGap = tonumber(layout.labelGap) or ALIGNED_LAYOUT.labelGap
    local minBodyWidth = tonumber(layout.minBodyWidth) or ALIGNED_LAYOUT.minBodyWidth
    local bodyWidth = math.floor((availableWidth - columnGap) / 2) - labelWidth - labelGap
    return math.max(bodyWidth, minBodyWidth)
end

local function RenderAligned(parent, fields, x, y, width, columns, layout)
    layout = type(layout) == "table" and layout or nil
    local _, _, height = S:RenderAlignedFields(parent, {
        fields = fields,
        x = x,
        y = y,
        width = width,
        columns = columns or 2,
        labelWidth = layout and layout.labelWidth or ALIGNED_LAYOUT.labelWidth,
        labelGap = layout and layout.labelGap or ALIGNED_LAYOUT.labelGap,
        bodyWidth = layout and layout.bodyWidth or GetAlignedBodyWidth(width, layout),
        valueWidth = ALIGNED_LAYOUT.valueWidth,
        valueGap = ALIGNED_LAYOUT.valueGap,
        rowHeight = layout and layout.rowHeight or ALIGNED_LAYOUT.rowHeight,
        rowGap = layout and layout.rowGap or ALIGNED_LAYOUT.rowGap,
        columnGap = layout and layout.columnGap or ALIGNED_LAYOUT.columnGap,
        minBodyWidth = layout and layout.minBodyWidth or ALIGNED_LAYOUT.minBodyWidth,
    })
    return height or 0
end

local function RenderDivider(parent, title, x, y, width)
    local divider = GUI2:CreateDivider(parent, width, nil, title, true)
    divider:SetPoint("TOPLEFT", x, y)
    return divider:GetHeight() or 22
end

local function RenderSection(parent, title, fields, x, y, width, columns)
    if not fields or #fields == 0 then return y end
    local dividerHeight = RenderDivider(parent, title, x, y, width)
    local fieldsY = y - dividerHeight - 10
    local fieldsHeight = RenderAligned(parent, fields, x, fieldsY, width, columns or 2)
    return fieldsY - fieldsHeight - 18
end

local function RenderFieldBlock(parent, fields, x, y, width, columns, bottomGap, layout)
    if not fields or #fields == 0 then return y end
    local fieldsHeight = RenderAligned(parent, fields, x, y, width, columns or 2, layout)
    return y - fieldsHeight - (bottomGap or 18)
end

local TEXT_SETTING_TYPES = {
    {
        id = "hotkey",
        labelKey = "settings.preview.text_hotkey",
        labelFallback = "键位文本",
        enabledKey = "showHotkeys",
        sizeKey = "hotkeySize",
        offsetXKey = "hotkeyOffsetX",
        offsetYKey = "hotkeyOffsetY",
        colorKey = "hotkeyColor",
        sizeMin = 8,
        sizeMax = 24,
        sizeFallback = 12,
    },
    {
        id = "count",
        labelKey = "settings.preview.text_count",
        labelFallback = "数量文本",
        enabledKey = "showCounts",
        sizeKey = "countSize",
        offsetXKey = "countOffsetX",
        offsetYKey = "countOffsetY",
        colorKey = "countColor",
        sizeMin = 8,
        sizeMax = 24,
        sizeFallback = 12,
    },
    {
        id = "macro",
        labelKey = "settings.preview.text_macro",
        labelFallback = "宏名称文本",
        enabledKey = "showMacroNames",
        sizeKey = "macroNameSize",
        offsetXKey = "macroNameOffsetX",
        offsetYKey = "macroNameOffsetY",
        colorKey = "macroNameColor",
        sizeMin = 8,
        sizeMax = 24,
        sizeFallback = 10,
    },
    {
        id = "cooldown",
        labelKey = "settings.preview.text_cooldown",
        labelFallback = "冷却文本",
        sizeKey = "cooldownTextSize",
        offsetXKey = "cooldownTextOffsetX",
        offsetYKey = "cooldownTextOffsetY",
        colorKey = "cooldownTextColor",
        sizeMin = 0,
        sizeMax = 32,
        sizeFallback = 12,
    },
    {
        id = "professionQuality",
        labelKey = "settings.preview.profession_quality",
        labelFallback = "专业品质图标",
        enabledKey = "showProfessionQuality",
        enabledRefreshScope = "visual",
        sizeKey = "professionQualitySize",
        offsetXKey = "professionQualityOffsetX",
        offsetYKey = "professionQualityOffsetY",
        sizeLabelKey = "common.size",
        sizeLabelFallback = "尺寸",
        sizeMin = 8,
        sizeMax = 32,
        sizeFallback = 21,
        offsetXFallback = 0,
        offsetYFallback = 0,
    },
}

local function ClampColorComponent(value, fallback)
    value = tonumber(value)
    if value == nil then value = fallback or 1 end
    if value < 0 then return 0 end
    if value > 1 then return 1 end
    return value
end

local function NormalizeTextColor(value, fallback)
    local source = type(value) == "table" and value or fallback
    if type(source) ~= "table" then source = { 1, 1, 1, 1 } end
    local alpha = source[4]
    if alpha == nil then alpha = source.a end
    return {
        ClampColorComponent(source[1] or source.r, 1),
        ClampColorComponent(source[2] or source.g, 1),
        ClampColorComponent(source[3] or source.b, 1),
        ClampColorComponent(alpha, 1),
    }
end

local function GetTextSettingEnabled(cfg, spec)
    if spec.enabledKey then return cfg[spec.enabledKey] ~= false end
    return (tonumber(cfg[spec.sizeKey]) or 0) > 0
end

local function SetTextSettingEnabled(cfg, spec, enabled)
    if spec.enabledKey then
        SetSetting(cfg, spec.enabledKey, enabled == true, spec.enabledRefreshScope or "action")
        return
    end
    SetSetting(cfg, spec.sizeKey, enabled == true and spec.sizeFallback or 0, "visual")
end

local function GetEffectiveTextColor(cfg, spec)
    if type(cfg[spec.colorKey]) == "table" then
        return NormalizeTextColor(cfg[spec.colorKey])
    end
    local r, g, b, a = GUI2:GetColor("color.text.primary")
    return NormalizeTextColor({ r, g, b, a })
end

SpecialSettings.textProviderId = "yactionbar-special"

function SpecialSettings:TextEditorKey(barId, spec)
    return self.textProviderId .. ":" .. barId .. "/" .. spec.id
end

CloseTextSettingsPopover = function(suppressPreviewRefresh)
    local professionQualityPreviewWasActive = editorState.textSettingsType == "professionQuality"
    local registeredTextPreviewWasActive = editorState.specialTextPreviewId ~= nil
    editorState.specialTextPreviewId, editorState.specialTextPreviewBar = nil, nil
    if GUI2.FontStyle then
        GUI2.FontStyle:CloseForProvider("yactionbar")
        GUI2.FontStyle:CloseForProvider(SpecialSettings.textProviderId)
    end
    -- 仅自建弹窗带有子级遮挡层，共享字体编辑器可能已被其他页面复用。
    if editorState.textSettingsDismiss then ReleaseEditorWidget("textSettingsPopover", true) end
    editorState.textSettingsPopover = nil
    editorState.textSettingsDismiss = nil
    editorState.textSettingsType = nil
    if (professionQualityPreviewWasActive or registeredTextPreviewWasActive)
        and suppressPreviewRefresh ~= true
        and RefreshPreviewOnly then
        RefreshPreviewOnly("text-sample-closed")
    end
    return professionQualityPreviewWasActive or registeredTextPreviewWasActive
end

local function CreateTextSettingsPopover(anchor, parent, cfg, spec, barId, registered)
    local currentPopup = editorState.textSettingsPopover
    local sharedEditor = GUI2.FontStyle and GUI2.FontStyle.editor
    if editorState.textSettingsType == spec.id and currentPopup and currentPopup:IsShown()
        and (currentPopup ~= sharedEditor or currentPopup.anchor == anchor) then
        CloseTextSettingsPopover()
        return nil
    end
    local sampleWasActive = CloseTextSettingsPopover(true)

    if registered then
        local style = GUI2.FontStyle
        local popup = style and style.OpenEditor
            and style:OpenEditor(SpecialSettings:TextEditorKey(barId, spec), anchor, { placement = "right" })
        if popup then
            editorState.textSettingsPopover = popup
            editorState.textSettingsType = spec.id
            editorState.specialTextPreviewId, editorState.specialTextPreviewBar = spec.id, barId
            if not popup.yabSpecialTextHideHook then
                popup.yabSpecialTextHideHook = true
                popup:HookScript("OnHide", function()
                    if editorState.specialTextPreviewId then CloseTextSettingsPopover() end
                end)
            end
        end
        if (sampleWasActive or popup) and RefreshPreviewOnly then
            RefreshPreviewOnly("text-sample-opened")
        end
        return popup
    end

    if spec.id ~= "professionQuality" and GUI2.FontStyle and GUI2.FontStyle.OpenEditor then
        local prefix = spec.sizeKey:sub(1, -5)
        editorState.textSettingsPopover = GUI2.FontStyle:OpenEditor("yactionbar:" .. barId .. "/" .. prefix, anchor, {placement="right"})
        editorState.textSettingsType = spec.id
        if sampleWasActive and RefreshPreviewOnly then RefreshPreviewOnly("text-sample-closed") end
        return editorState.textSettingsPopover
    end

    local host = editorState.owner or parent
    local hostLevel = host and host.GetFrameLevel and (host:GetFrameLevel() or 1) or 1
    local popup = GUI2:CreatePanel(UIParent, {
        width = TEXT_POPOVER_WIDTH,
        height = spec.colorKey and 222 or 178,
        surface = "color.surface.popup",
        border = "color.popup.border",
        shadow = true,
        shadowKey = "shadow.popup.size",
    })
    S:SyncOwnedWindowScale(popup, host)
    popup:SetFrameStrata("DIALOG")
    popup:SetFrameLevel(hostLevel + 42)
    popup:SetToplevel(true)
    popup:EnableMouse(true)
    if popup.SetClampedToScreen then popup:SetClampedToScreen(true) end
    popup:SetPoint("TOPLEFT", anchor, "TOPRIGHT", 10, 0)
    popup:Raise()
    local popupLevel = popup:GetFrameLevel()

    local dismiss = GUI2:CreateButtonFrame(popup)
    dismiss:SetFrameStrata("DIALOG")
    dismiss:SetFrameLevel(popupLevel > 0 and (popupLevel - 1) or popupLevel)
    dismiss:SetAllPoints(UIParent)
    dismiss:RegisterForClicks("AnyUp")
    dismiss:SetScript("OnClick", CloseTextSettingsPopover)

    local titleText = spec.id == "professionQuality"
        and T("settings.preview.profession_quality_sample", "Profession quality icon (sample)")
        or T(spec.labelKey, spec.labelFallback)
    local title = GUI2:CreateText(popup, titleText, "font.size.lg", "color.text.heading", "LEFT")
    title:SetPoint("TOPLEFT", 16, -14)

    local fields = {
        {
            type = "slider",
            label = CT(spec.sizeLabelKey or "common.text_size", spec.sizeLabelFallback or "文本尺寸"),
            min = spec.sizeMin,
            max = spec.sizeMax,
            step = 1,
            default = spec.sizeFallback,
            get = function() return tonumber(cfg[spec.sizeKey]) or spec.sizeFallback end,
            set = function(value)
                SetSetting(
                    cfg,
                    spec.sizeKey,
                    ClampNumber(value, spec.sizeMin, spec.sizeMax, spec.sizeFallback),
                    "visual",
                    true
                )
            end,
            onCommit = function()
                PatchConfigSetSetting(
                    barId,
                    spec.sizeKey,
                    cfg[spec.sizeKey],
                    "settings:" .. tostring(spec.sizeKey)
                )
            end,
        },
        {
            type = "slider",
            label = CT("common.offset_x", "X 偏移"),
            min = TEXT_OFFSET_MIN,
            max = TEXT_OFFSET_MAX,
            step = 1,
            default = spec.offsetXFallback or 0,
            get = function() return tonumber(cfg[spec.offsetXKey]) or spec.offsetXFallback or 0 end,
            set = function(value)
                SetSetting(
                    cfg,
                    spec.offsetXKey,
                    ClampNumber(value, TEXT_OFFSET_MIN, TEXT_OFFSET_MAX, spec.offsetXFallback or 0),
                    "visual",
                    true
                )
            end,
            onCommit = function()
                PatchConfigSetSetting(
                    barId,
                    spec.offsetXKey,
                    cfg[spec.offsetXKey],
                    "settings:" .. tostring(spec.offsetXKey)
                )
            end,
        },
        {
            type = "slider",
            label = CT("common.offset_y", "Y 偏移"),
            min = TEXT_OFFSET_MIN,
            max = TEXT_OFFSET_MAX,
            step = 1,
            default = spec.offsetYFallback or 0,
            get = function() return tonumber(cfg[spec.offsetYKey]) or spec.offsetYFallback or 0 end,
            set = function(value)
                SetSetting(
                    cfg,
                    spec.offsetYKey,
                    ClampNumber(value, TEXT_OFFSET_MIN, TEXT_OFFSET_MAX, spec.offsetYFallback or 0),
                    "visual",
                    true
                )
            end,
            onCommit = function()
                PatchConfigSetSetting(
                    barId,
                    spec.offsetYKey,
                    cfg[spec.offsetYKey],
                    "settings:" .. tostring(spec.offsetYKey)
                )
            end,
        },
    }
    if spec.colorKey then
        fields[#fields + 1] = {
            type = "color",
            label = CT("common.text_color", "文本颜色"),
            hasAlpha = true,
            default = GetEffectiveTextColor(cfg, spec),
            get = function() return GetEffectiveTextColor(cfg, spec) end,
            set = function(value)
                SetSetting(cfg, spec.colorKey, NormalizeTextColor(value), "visual")
            end,
        }
    end
    RenderAligned(popup, fields, 16, -48, TEXT_POPOVER_CONTENT_WIDTH, 1, {
        labelWidth = TEXT_POPOVER_LABEL_WIDTH,
        bodyWidth = TEXT_POPOVER_BODY_WIDTH,
        valueWidth = 54,
        rowGap = 8,
    })

    editorState.textSettingsPopover = popup
    editorState.textSettingsDismiss = dismiss
    editorState.textSettingsType = spec.id
    if (sampleWasActive or spec.id == "professionQuality") and RefreshPreviewOnly then
        RefreshPreviewOnly("profession-quality-popover-opened")
    end
    return popup
end

function SpecialSettings:GetTextStyleDB()
    local yab = GetYAB()
    local profile = yab and yab.GetProfile and yab:GetProfile()
    if profile then return profile[yab.STORAGE_KEY] end
    return yab and yab.db
end

function SpecialSettings:SaveRegisteredText(barId, cfg, styles)
    if styles and not next(styles) then styles = nil end
    local previous = cfg.specialText
    if GUI2.FontStyle.Equal(previous, styles) then return true end
    cfg.specialText = styles
    local ok, result, code = pcall(PatchConfigSetSetting, barId, "specialText", styles, "settings:special-text")
    if ok and (result or result == nil and (code == "set_not_found" or code == "provider_not_found"
        or code == "config-sets-unavailable" or code == "config-sets-service-unavailable")) then return true end
    cfg.specialText = previous
    return false
end

function SpecialSettings:RefreshRegisteredText(db, barId)
    SyncConfigSnapshot(db, barId, "visual")
    if barId == selectedBarId and RefreshPreviewOnly then RefreshPreviewOnly("special-text") end
end

function SpecialSettings:IsRegisteredTextEnabled(cfg, spec)
    local enabled = GetYAB().TextStyle:ReadSpecialText(cfg, spec).enabled
    if type(enabled) == "boolean" then return enabled end
    return spec.enabledByDefault ~= false
end

function SpecialSettings:SetRegisteredTextEnabled(barId, cfg, spec, enabled)
    local db = self:GetTextStyleDB()
    if not db or cfg ~= GetBarConfig(db, barId) then return false end
    if enabled == self:IsRegisteredTextEnabled(cfg, spec) then return true end
    local styles = CopyValue(cfg.specialText or {})
    local value = CopyValue(GetYAB().TextStyle:ReadSpecialText(cfg, spec))
    value.enabled = nil
    if enabled ~= (spec.enabledByDefault ~= false) then value.enabled = enabled end
    styles[spec.id] = next(value) and value or nil
    if not self:SaveRegisteredText(barId, cfg, styles) then return false end
    self:RefreshRegisteredText(db, barId)
    return true
end

function SpecialSettings:MoveRegisteredTextPreview(barId, spec, x, y)
    if barId ~= selectedBarId then return end
    for _, button in ipairs(editorState.previewButtons or {}) do
        local label = button.yabSpecialTextId == spec.id and button.yabSpecialTextLabel
        if label then
            local point = spec.point or "CENTER"
            label:ClearAllPoints()
            label:SetPoint(point, button, spec.relativePoint or point, x, y)
        end
    end
end

function SpecialSettings:BuildRegisteredTextTarget(style, barId, cfg, spec, current, refresh)
    local textStyle = GetYAB().TextStyle
    local function Saved() return textStyle:ReadSpecialText(cfg, spec) end
    local minimum, maximum = spec.minSize or 8, spec.maxSize or 24
    local defaults = textStyle:GetSpecialTextDefaults(spec)
    local target = {
        id = barId .. "/" .. spec.id,
        label = GetBarLabel(barId) .. " · " .. T(spec.labelKey),
        capabilities = { font = true, size = true, outline = true, shadow = true, monochrome = true, color = true },
        minSize = minimum, maxSize = maximum,
        colorModes = { state = true, class = true },
        fontOptionsPosition = "last",
        fontOptions = function()
            return { { value = "__theme", text = CT("font_style.follow_theme"), fontPath = defaults.font } }
        end,
        readStoredFont = function() return Saved().font end,
    }
    target.parent = function(key) return style.Copy(defaults[key]) end
    target.read = function()
        local saved = Saved()
        local value = style.Copy(defaults)
        for _, key in ipairs(style.attributes) do
            if saved[key] ~= nil then value[key] = style.Copy(saved[key]) end
        end
        value.font = saved.font and style.FontPath(saved.font, defaults.font) or defaults.font
        return value
    end
    target.colorInfo = function(mode)
        local color = Saved().color or defaults.color
        mode = mode or color.mode or "custom"
        if mode == "custom" then
            return { mode = mode, color = (not color.mode or color.mode == "custom") and color or nil }
        end
        if mode == "class" then
            local class = color and color.mode == "class" and color or { mode = "class", alpha = 1 }
            return { mode = mode, color = { style.ColorRGBA(class) } }
        end
        if defaults.color.mode ~= "state" then
            return { mode = "state", color = { style.ColorRGBA(defaults.color) } }
        end
        if spec.qualityColor then return { mode = "state", dynamic = true } end
        return { mode = "state", label = CT("font_style.follow_theme"),
            color = { GUI2:GetColor("color.text.primary") } }
    end

    local pending, before
    local function Position()
        local saved = Saved()
        return { x = saved.x or spec.x or 0, y = saved.y or spec.y or 0 }
    end
    local function WritePosition(x, y)
        local styles = CopyValue(cfg.specialText or {})
        local value = CopyValue(Saved())
        value.x, value.y = x, y
        styles[spec.id] = next(value) and value or nil
        return self:SaveRegisteredText(barId, cfg, styles)
    end
    target.position = {
        x = { min = -64, max = 64 }, y = { min = -64, max = 64 },
        read = function() return style.Copy(pending or Position()) end,
        apply = function(values)
            if not current() then return false end
            for axis, value in pairs(values) do
                if (axis ~= "x" and axis ~= "y") or type(value) ~= "number" or value ~= value
                    or value < -64 or value > 64 then return false end
            end
            local saved = Position()
            if before and not style.Equal(before, saved) then return false end
            local proposed = pending or style.Copy(saved)
            for axis, value in pairs(values) do proposed[axis] = value end
            if style.Equal(proposed, saved) then pending, before = nil, nil
            else pending, before = proposed, before or saved end
            self:MoveRegisteredTextPreview(barId, spec, proposed.x, proposed.y)
            return true
        end,
        commit = function()
            if not current() then return false end
            if not pending then return true end
            local saved = Position()
            local proposed, original = pending, before
            pending, before = nil, nil
            local value = Saved()
            local x, y = value.x, value.y
            if proposed.x ~= original.x then
                x = proposed.x ~= (spec.x or 0) and proposed.x or nil
            end
            if proposed.y ~= original.y then
                y = proposed.y ~= (spec.y or 0) and proposed.y or nil
            end
            local ok = style.Equal(saved, original) and WritePosition(x, y)
            if ok then refresh()
            else self:MoveRegisteredTextPreview(barId, spec, saved.x, saved.y) end
            return ok
        end,
        reset = function()
            if not current() then return false end
            pending, before = nil, nil
            local ok = WritePosition(nil, nil)
            if ok then refresh()
            else
                local saved = Position()
                self:MoveRegisteredTextPreview(barId, spec, saved.x, saved.y)
            end
            return ok
        end,
    }
    return target
end

function SpecialSettings:RegisterSpecialTextEditor(style)
    style:Register(self.textProviderId, function()
        local db = self:GetTextStyleDB()
        if not db then return end
        local group = { label = T("settings.title"), targets = {} }
        local entries, bars = {}, {}
        local epoch = editorState.specialTextEpoch
        local function Current()
            if self:GetTextStyleDB() ~= db or editorState.specialTextEpoch ~= epoch then return false end
            for barId, cfg in pairs(bars) do
                if cfg ~= GetBarConfig(db, barId) then return false end
            end
            return true
        end
        local textStyle = GetYAB().TextStyle
        local function Add(barId, cfg, spec)
            local target = self:BuildRegisteredTextTarget(style, barId, cfg, spec, Current,
                function() self:RefreshRegisteredText(db, barId) end)
            entries[target.id] = { barId = barId, cfg = cfg, spec = spec, target = target }
            bars[barId] = cfg
            group.targets[#group.targets + 1] = target
        end
        for _, barId in ipairs(GetSettingsSpecialBarOrder(GetYAB(), db)) do
            local cfg = GetBarConfig(db, barId)
            if cfg then
                for _, spec in ipairs(self:GetRegisteredTexts(barId) or {}) do Add(barId, cfg, spec) end
            end
        end
        if #group.targets == 0 then return end
        group.current = Current
        group.snapshot = function(id)
            local entry = entries[id]
            if not entry then return end
            local value = {}
            local saved = textStyle:ReadSpecialText(entry.cfg, entry.spec)
            for _, key in ipairs(style.attributes) do value[key] = style.Copy(saved[key]) end
            return value
        end
        local function Write(changes, restore, attributes)
            if not Current() then return false end
            local batches, byBar = {}, {}
            for id, change in pairs(changes) do
                local entry = entries[id]
                if not entry then return false end
                local values = restore and change or change.values or {}
                local reset = not restore and change.reset
                if not restore and next(values) then
                    local edited = {}
                    for key in pairs(values) do edited[key] = true end
                    if not style.Validate(entry.target, values, edited) then return false end
                end
                local barId, cfg, spec = entry.barId, entry.cfg, entry.spec
                local batch = byBar[barId]
                if not batch then
                    batch = { id = barId, cfg = cfg, before = cfg.specialText, styles = CopyValue(cfg.specialText or {}) }
                    byBar[barId] = batch
                    batches[#batches + 1] = batch
                end
                local edited = CopyValue(textStyle:ReadSpecialText(cfg, spec))
                for _, key in ipairs(style.attributes) do
                    if restore then
                        if not attributes or attributes[key] then edited[key] = style.Copy(values[key]) end
                    elseif reset and reset[key] then
                        edited[key] = nil
                    elseif values[key] ~= nil then
                        local value = values[key]
                        if key == "font" and value == "__theme" or key == "color" and value.mode == "state" then
                            value = nil
                        end
                        edited[key] = style.Copy(value)
                    end
                end
                batch.styles[spec.id] = next(edited) and edited or nil
            end
            for index, batch in ipairs(batches) do
                if not self:SaveRegisteredText(batch.id, batch.cfg, batch.styles) then
                    for rollbackIndex = index - 1, 1, -1 do
                        local previous = batches[rollbackIndex]
                        self:SaveRegisteredText(previous.id, previous.cfg, previous.before)
                    end
                    return false
                end
            end
            for _, batch in ipairs(batches) do
                if batch.before ~= batch.cfg.specialText then self:RefreshRegisteredText(db, batch.id) end
            end
            return true
        end
        group.apply = function(changes) return Write(changes, false) end
        group.restore = function(changes, attributes) return Write(changes, true, attributes) end
        return group
    end)
end

local function RegisterTextStyle()
    local textStyle = YUI.YActionBar and YUI.YActionBar.TextStyle
    if not (textStyle and GUI2.FontStyle) then return false end
    if editorState.textStyleProvider == textStyle and editorState.fontStyleRegistry == GUI2.FontStyle then return true end
    -- Suite settings load before the product; standalone may load them after it.
    for _, field in ipairs(textStyle.fieldOrder) do
        if not TEXT_COLOR_CAPABILITIES[field] then SETTING_FIELDS[#SETTING_FIELDS+1] = field end
        TEXT_COLOR_CAPABILITIES[field] = textStyle.fields[field].capability
        DEFAULT_SETTING_CAPABILITIES[field] = true
    end
    textStyle:RegisterEditor({
        getDB=function() return SpecialSettings:GetTextStyleDB() end,
        getConfig=GetBarConfig, defaults=GetDefaultBar,
        label=GetBarLabel,
        supported=function(barId,role)
            return IsSettingsSpecialBarVisible(GetYAB(),barId) and SpecialSettings:IsTextTypeSupported(barId,role)
        end,
        save=function(barId,values)
            local result,code=PatchConfigSetSettings(barId,values,"settings:text-style")
            -- No active personal set is a normal direct-profile edit.
            if result==nil and code~="set_not_found" and code~="provider_not_found"
                and code~="config-sets-unavailable" and code~="config-sets-service-unavailable" then return false end
            return result~=false
        end,
        refresh=function(barId,positionOnly)
            if barId==selectedBarId then SyncSelectedConfigSnapshot("visual", positionOnly and "text-position")
            elseif barId==SpecialSettings.specialGroupId then
                local manager=GetYAB().BarManager
                if manager and manager.RefreshSpecialGroupingRuntime then manager:RefreshSpecialGroupingRuntime(GetDB(),"text-style") end
            else SyncConfigSnapshot(GetDB(),barId,"visual") end
        end,
    })
    SpecialSettings:RegisterSpecialTextEditor(GUI2.FontStyle)
    editorState.textStyleProvider, editorState.fontStyleRegistry = textStyle, GUI2.FontStyle
    return true
end

local function RenderTextSettingsRows(parent, cfg, barId, x, y, width)
    RegisterTextStyle()
    local rowHeight = 34
    local rowGap = 8
    local rendered = 0
    local function RenderRow(spec, registered)
        local row = GUI2:CreateFrame(parent, { width = width, height = rowHeight })
        row:SetPoint("TOPLEFT", x, y - rendered * (rowHeight + rowGap))
        local checkboxWidth = math.min(TEXT_ROW_CHECKBOX_WIDTH, math.max(width - 42, 120))
        local function Enabled()
            if registered then return SpecialSettings:IsRegisteredTextEnabled(cfg, spec) end
            return GetTextSettingEnabled(cfg, spec)
        end
        local checkbox
        checkbox = GUI2.Form:CreateCheckbox(row, {
            width = checkboxWidth,
            height = rowHeight,
            text = T(spec.labelKey, spec.labelFallback),
            tooltip = CT("common.enable", "启用"),
            get = Enabled,
            set = function(value)
                if registered then
                    if not SpecialSettings:SetRegisteredTextEnabled(barId, cfg, spec, value == true) then
                        checkbox:SetValue(Enabled(), true)
                    end
                else
                    SetTextSettingEnabled(cfg, spec, value == true)
                end
            end,
        })
        checkbox:SetPoint("LEFT", 0, 0)
        local gear = GUI2.Form:CreateIconButton(row, {
            size = 26,
            icon = SettingsIcon("settings"),
            crop = false,
            tooltip = CT("common.settings", "设置"),
            onClick = function(button)
                CreateTextSettingsPopover(button, parent, cfg, spec, barId, registered)
            end,
        })
        gear:SetPoint("LEFT", checkbox, "RIGHT", TEXT_ROW_GEAR_GAP, 0)
        gear:HookScript("OnHide", function(button)
            local editor = GUI2.FontStyle and GUI2.FontStyle.editor
            if editor and editor.anchor == button then GUI2.FontStyle:CloseEditor() end
        end)
        if gear.SetFrameLevel then gear:SetFrameLevel((parent:GetFrameLevel() or 1) + 41) end
        rendered = rendered + 1
    end
    for _, spec in ipairs(TEXT_SETTING_TYPES) do
        if SpecialSettings:IsTextTypeSupported(barId, spec.id) then RenderRow(spec, false) end
    end
    for _, spec in ipairs(SpecialSettings:GetRegisteredTexts(barId) or {}) do RenderRow(spec, true) end
    return rendered * rowHeight + math.max(rendered - 1, 0) * rowGap
end

local function RenderDisplaySection(parent, cfg, barId, x, y, width, specialParent)
    local cursorY, specialY = y, y
    specialParent = specialParent or parent
    local fieldLayout = { labelWidth = 112, labelGap = 8, bodyWidth = math.max(width - 120, 60), minBodyWidth = 60 }
    local enabledFields = {}
    AddSettingField(enabledFields, barId, "enabled", {
        type = "checkbox", label = T("settings.bar_enabled"), default = not SpecialSettings:IsItemBar(barId),
        get = function() return cfg.enabled == true end,
        set = function(value)
            SetSetting(cfg, "enabled", value == true, "structure")
            if not SpecialSettings:IsItemBar(barId) and IsSpecialBar(GetDB(), barId) and S.ShowReload then S:ShowReload() end
        end,
    })
    AddSettingField(enabledFields, barId, "hideEmptySlots", {
        type = "checkbox", label = T("settings.hide_empty_slots"), default = false,
        get = function() return cfg.hideEmptySlots == true end,
        set = function(value) SetSetting(cfg, "hideEmptySlots", value == true, "action") end,
    })
    if #enabledFields > 0 then cursorY = cursorY - RenderAligned(parent, enabledFields, x, cursorY, width, 1, fieldLayout) - 18 end
    if GetSettingCapabilities(barId).visibility then
        local title = GUI2:CreateText(parent, CT("visibility.title", "显示规则"), "font.size.md", "color.text.heading", "LEFT")
        title:SetPoint("TOPLEFT", x, cursorY)
        local editor = CreateVisibilityEditor(parent, cfg, width, false)
        editor:SetPoint("TOPLEFT", x, cursorY - 28)
        cursorY = cursorY - 28 - editor:GetHeight() - 16
    end
    if barId == "main" then
        local db = GetDB()
        db.interaction = db.interaction or {}
        local field = {
            type = "specMultiSelect", label = T("settings.form_paging"), defaultSelected = true,
            panelTitle = T("settings.form_paging"), tooltip = T("settings.form_paging_tooltip"),
            get = function() return CopyValue(db.interaction.formPagingSpecs or {}) end,
            summaryFormatter = function(selected, total)
                return T(selected == total and "settings.paging_all" or selected == 0 and "settings.paging_none" or "settings.paging_selected")
            end,
            set = function(value)
                local yab = GetYAB()
                local mask = yab.ConfigSets:NormalizeFormPagingSpecs(value)
                if not mask then return end
                db.interaction.formPagingSpecs = mask
                if yab.BarManager and yab.BarManager.RefreshMainPaging then yab.BarManager:RefreshMainPaging() end
                PatchGlobalConfigSetSetting("interaction", "formPagingSpecs", mask, "settings:form-paging")
            end,
        }
        specialY = specialY - RenderAligned(specialParent, { field }, x, specialY, width, 1, fieldLayout) - 16
        if field.widget and GUI2.Tooltip then
            field.widget:HookScript("OnEnter", function(owner)
                GUI2.Tooltip:Show(owner, { title = field.label, content = function(tip)
                    tip:AddLine(field.tooltip)
                    if HasClientCapability("heldBindings") then tip:AddLine(T("settings.form_paging_warning"), "warning") end
                end })
            end)
            field.widget:HookScript("OnLeave", function(owner) GUI2.Tooltip:Hide(owner) end)
        end
        if HasClientCapability("prowlPaging") then
            local yab = GetYAB()
            local prowl = {
                type = "checkbox", label = T("settings.prowl_paging"), default = false,
                get = function() return yab:IsProwlPagingEnabled() end,
                set = function(value) yab:SetProwlPagingEnabled(value == true) end,
            }
            specialY = specialY - RenderAligned(specialParent, { prowl }, x, specialY, width, 1, fieldLayout) - 16
        end
    end
    local specialFields = {}
    if not SpecialSettings:IsSettingsGroupSupported(barId, "class") then
    AddSettingField(specialFields, barId, "showPetUtilities", {
        type = "checkbox", label = T("settings.show_pet_utilities"), default = true,
        get = function() return cfg.showPetUtilities ~= false end,
        set = function(value) SetSetting(cfg, "showPetUtilities", value == true, "structure") end,
    })
    end
    if #specialFields > 0 then specialY = specialY - RenderAligned(specialParent, specialFields, x, specialY, width, 1, fieldLayout) - 16 end
    return cursorY, specialY
end

local function RenderGameCVarSetting(parent, x, y, width, cvar, label, tooltip, layout)
    local system = YUI.API and YUI.API.System
    local function IsAvailable()
        return system and system.GetCVarSafe and system.GetCVarBool and system.SetCVar
            and system.GetCVarSafe(cvar) ~= nil
    end
    local function IsInCombat()
        return InCombatLockdown and InCombatLockdown()
    end
    local checkbox
    local field = {
        type = "checkbox",
        label = label,
        get = function() return IsAvailable() and system.GetCVarBool(cvar) == true or false end,
        set = function(value)
            if IsAvailable() and not IsInCombat() then
                -- This explicit user setting uses the game setter; the conservative
                -- SetCVarSafe preflight rejects secure CVars even outside combat.
                system.SetCVar(cvar, value and 1 or 0)
            end
            -- Read back the game value even when a write was rejected.
            if checkbox then checkbox:RefreshGameCVar() end
        end,
    }
    local height = RenderAligned(parent, { field }, x, y, width, 1, layout)
    checkbox = field.widget
    -- Include the aligned label in the checkbox's hover/click area.
    if checkbox.SetHitRectInsets then
        checkbox:SetHitRectInsets(-(ALIGNED_LAYOUT.labelWidth + ALIGNED_LAYOUT.labelGap), 0, 0, 0)
    end
    -- Aligned fields remove the widget label. Supply the title separately so
    -- the full description is rendered as a wrapping body, not a title line.
    checkbox:HookScript("OnEnter", function(self)
        if not GameTooltip then return end
        local titleColor = NORMAL_FONT_COLOR
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText(label, titleColor and titleColor.r or 1,
            titleColor and titleColor.g or 0.82, titleColor and titleColor.b or 0)
        GameTooltip:AddLine(tooltip, 1, 1, 1, true)
        GameTooltip:Show()
    end)
    checkbox:HookScript("OnLeave", function(self)
        if GameTooltip and GameTooltip.GetOwner and GameTooltip:GetOwner() == self and YUI.HideGameTooltip then
            YUI.HideGameTooltip()
        end
    end)
    function checkbox:RefreshGameCVar()
        local available = IsAvailable()
        self:SetChecked(available and system.GetCVarBool(cvar) == true or false, true)
        self:SetDisabled(not available or IsInCombat())
    end
    function checkbox:OnGameCVarChanged(_, name)
        if name == cvar then self:RefreshGameCVar() end
    end
    local function OnShow(self)
        if YUI.Event then
            YUI.Event:OffOwner(self)
            YUI.Event:On("CVAR_UPDATE", "OnGameCVarChanged", self)
            YUI.Event:On("PLAYER_REGEN_DISABLED", "RefreshGameCVar", self)
            YUI.Event:On("PLAYER_REGEN_ENABLED", "RefreshGameCVar", self)
        end
        self:RefreshGameCVar()
    end
    checkbox:HookScript("OnShow", OnShow)
    checkbox:HookScript("OnHide", function(self)
        if YUI.Event then YUI.Event:OffOwner(self) end
        if GameTooltip and GameTooltip.GetOwner and GameTooltip:GetOwner() == self and YUI.HideGameTooltip then
            YUI.HideGameTooltip()
        end
    end)
    checkbox:RefreshGameCVar()
    if checkbox:IsShown() then OnShow(checkbox) end
    return height + ALIGNED_LAYOUT.rowGap
end

local function RenderKeyDownSetting(parent, x, y, width, layout)
    return RenderGameCVarSetting(parent, x, y, width, "ActionButtonUseKeyDown",
        T("settings.key_down", "按下施法"),
        T("settings.key_down_tooltip", "开启后，按下按键时施法；关闭后，松开按键时施法。直接修改游戏 CVar：ActionButtonUseKeyDown，与游戏设置同步，不随 YUI 配置方案保存或切换。战斗中无法修改。"), layout)
end

local function RenderKeyHeldSetting(parent, x, y, width)
    return RenderGameCVarSetting(parent, x, y, width, "ActionButtonUseKeyHeldSpell",
        T("settings.key_held", "按住施法"),
        T("settings.key_held_tooltip", "开启后，持续按住按键可连续施放支持此功能的法术，松开停止。直接修改游戏 CVar：ActionButtonUseKeyHeldSpell，与游戏设置同步，不随 YUI 配置方案保存或切换。战斗中无法修改。"))
end

local function RenderSpellSettings(parent, db, x, y, width)
    local upgrade = {
        type = "checkbox",
        label = T("settings.auto_rank_upgrade"),
        tooltip = T("settings.auto_rank_upgrade_tooltip"),
        default = true,
        get = function() return db.interaction.autoRankUpgrade ~= false end,
        set = function(value)
            local yab = GetYAB()
            if not (yab and yab.RankUpgrade) then return end
            local enabled = value == true
            if (db.interaction.autoRankUpgrade ~= false) == enabled then return end
            yab.RankUpgrade:SetEnabled(enabled)
            PatchGlobalConfigSetSetting("interaction", "autoRankUpgrade", enabled, "settings:auto-rank-upgrade")
            if enabled and S.ShowConfirmPopup then
                local count, apply, preview = yab.RankUpgrade:PrepareConfirmation()
                if count then
                    local lines, detail = {}, T("rank_upgrade.detail")
                    for index, spell in ipairs(preview) do
                        lines[index] = string.format(detail, spell.name, spell.oldRank, spell.newRank)
                    end
                    local remaining = count - #lines
                    if remaining > 0 then
                        lines[#lines + 1] = string.format(T("rank_upgrade.confirm_more"), remaining)
                    end
                    S:ShowConfirmPopup(string.format(T("rank_upgrade.confirm"), count), apply, {
                        ownerFrame = parent,
                        dismissWithOwner = true,
                        acceptText = T("rank_upgrade.confirm_accept"),
                        noteText = table.concat(lines, "\n"),
                        height = 150 + 24 * #lines,
                    })
                end
            end
        end,
    }
    local add = {
        type = "checkbox",
        label = T("settings.auto_add_spells"),
        tooltip = T("settings.auto_add_spells_tooltip"),
        default = true,
        get = function() return db.interaction.autoAddSpells ~= false end,
        set = function(value)
            local yab = GetYAB()
            if not (yab and yab.RankUpgrade) then return end
            local enabled = value == true
            if (db.interaction.autoAddSpells ~= false) == enabled then return end
            yab.RankUpgrade:SetAddEnabled(enabled)
            PatchGlobalConfigSetSetting("interaction", "autoAddSpells", enabled, "settings:auto-add-spells")
        end,
    }
    local fields = { upgrade, add }
    local height = RenderAligned(parent, fields, x, y, width, 1, { bodyWidth = 24, minBodyWidth = 24 })
    for _, field in ipairs(fields) do
        if field.widget and field.widget.SetHitRectInsets then
            field.widget:SetHitRectInsets(-(ALIGNED_LAYOUT.labelWidth + ALIGNED_LAYOUT.labelGap), 0, 0, 0)
        end
    end
    return height + ALIGNED_LAYOUT.rowGap
end

local function BuildChargeRecoveryPreviewStyle(cfg)
    cfg = GUI2.IconSkins:ApplyRecipe(CopyValue(cfg), "Flare")
    local fontStyle = GUI2.FontStyle
    local function TextStyle(prefix, size, enabled, position, offsetY)
        local effect = fontStyle.Decode(cfg[prefix .. "Outline"] or "OUTLINE",
            cfg[prefix .. "Shadow"] ~= false, cfg[prefix .. "Monochrome"])
        return {
            enabled = enabled, size = size, font = cfg[prefix .. "Font"],
            outline = fontStyle.EncodeEffect(effect, "camel"), monochrome = effect.monochrome,
            color = { fontStyle.ColorRGBA(cfg[prefix .. "Color"]) },
            position = position, offsetX = cfg[prefix .. "OffsetX"] or 0,
            offsetY = (cfg[prefix .. "OffsetY"] or 0) + (offsetY or 0),
        }
    end
    return {
        iconShape = cfg.skin == "blizzard" and "square" or cfg.skin,
        iconBorder = cfg.border, iconZoom = cfg.iconZoom, iconBorderColor = cfg.borderColor,
        iconBackgroundColor = cfg.background == "transparent" and { 0, 0, 0, 0 } or cfg.backgroundColor,
        iconShadow = cfg.shadow, iconShadowColor = cfg.shadowColor,
        cooldownSwipeColor = { 0, 0, 0, 0.42 },
        cooldownTextStyle = TextStyle("cooldownText", cfg.cooldownTextSize or 12,
            (cfg.cooldownTextSize or 12) > 0, "center"),
        countTextStyle = TextStyle("count", cfg.countSize or 12,
            cfg.showCounts ~= false, "bottom-right", -1),
    }
end

function SpecialSettings:RenderClassToolsOptions(parent, width, onRerender)
    local yab, db = GetYAB(), GetDB()
    local id = yab.ClassTools:GetPreviewBarId(selectedBarId)
    local cfg, fields = db.specialBars[id], {}
    local function Set(key, value)
        cfg[key] = value
        ApplyStructuralRefresh(db, id, "settings:" .. key)
        PatchConfigSetSetting(id, key, value, "settings:" .. key)
        if onRerender then onRerender() end
    end
    local availableWidth = math.max(width - 40, 1)
    local toggleHeight = 0
    if yab.UtilityTools and id ~= "paladinBlessings" then
        for _, key in ipairs(yab.ClassTools:GetButtonOrder(id, cfg)) do
            local gemSlot = id == "mageTools" and yab.ClassTools.manaGemSlot[key]
            local show = id ~= "aspects" or yab.ClassBars:IsAspectOptionAvailable(key)
            if show and (not gemSlot or gemSlot == 1) then
                local spell = yab.ClassToolData.preview[id] and yab.ClassToolData.preview[id][key]
                local definition = yab.ClassToolData.catalog[id] and yab.ClassToolData.catalog[id][key]
                local info = spell and YUI.API.Spell.GetInfo(spell)
                local icon = key == "ammo" and self:GetAmmoPreviewIcon()
                    or definition and definition.previewIcon
                    or info and (PreviewSafety:Value(info.originalIconID) or PreviewSafety:Value(info.iconID)) or 134400
                local labelKey = id == "totems" and key == "water" and "water_totem" or key
                local label = key == "ammo" and T("class_tools.show_ammo", T("class_tools.ammo"))
                    or key == "soulLink" and T("class_tools.show_soul_link", T("class_tools.soulLink"))
                    or key:match("^aspect%d+$") and info and info.name or T("class_tools." .. labelKey)
                fields[#fields + 1] = {type="checkbox", height=24,
                    label="|T" .. tostring(icon) .. ":16:16:0:0:64:64:4:60:4:60|t " .. label,
                    tooltip=definition and definition.sharpening and T("class_tools.enhancement_help") or nil,
                    get=function() return yab.ClassTools:IsButtonEnabled(id, key, cfg) end,
                    set=function(value)
                        yab.ClassTools:SetButtonEnabled(id, key, value == true)
                        if onRerender then onRerender() end
                    end}
            end
        end
        local _, _, height = S:RenderAlignedFields(parent, {fields=fields,x=20,y=-12,width=availableWidth,
            columns=4,labelPosition="top",columnGap=12,minColumnWidth=132,rowHeight=24,rowGap=4})
        toggleHeight = height
        fields = {}
    end
    if id == "mageTools" then
        local formWidth = availableWidth
        local iconCoords = { 1 / 16, 15 / 16, 1 / 16, 15 / 16 }
        local function Icon(info)
            return info and (PreviewSafety:Value(info.originalIconID) or PreviewSafety:Value(info.iconID)) or 134400
        end
        for _, entry in ipairs(yab.UtilityTools and {} or { { "mageScroll", "scroll", yab.MageData.comprehendSpellID },
            { "mageIntellect", "intellect", yab.MageData.intellectSpellID },
            { "mageArmor", "armor", yab.MageTools:ResolveArmor(cfg.mageArmorLeft) } }) do
            local key = entry[1]
            local icon = Icon(YUI.API.Spell.GetInfo(entry[3]))
            fields[#fields + 1] = { type = "checkbox", height = 24,
                label = "|T" .. tostring(icon) .. ":16:16:0:0:64:64:4:60:4:60|t " .. T("class_tools." .. entry[2]),
                get = function() return cfg[key] ~= false end, set = function(value) Set(key, value == true) end }
        end
        if #fields > 0 then
            local _, _, legacyToggleHeight = S:RenderAlignedFields(parent, { fields = fields, x = 20, y = -12,
                width = math.min(availableWidth, 324), columns = 3, labelPosition = "top", columnGap = 12,
                minColumnWidth = 96, rowHeight = 24, rowGap = 4 })
            toggleHeight = math.max(toggleHeight, legacyToggleHeight)
        end
        fields = {}
        local infoFrost = YUI.API.Spell.GetInfo(yab.MageData.armorSpells.frost)
        local infoMage = YUI.API.Spell.GetInfo(yab.MageData.armorSpells.mage)
        local options = {
            { value = "auto", text = T("class_tools.armor_auto"), icon = Icon(infoFrost), iconSize = 16, texCoords = iconCoords },
            { value = "mage", text = T("class_tools.armor_mage"), icon = Icon(infoMage), iconSize = 16, texCoords = iconCoords },
        }
        for _, entry in ipairs({ { "mageArmorLeft", "left" }, { "mageArmorRight", "right" } }) do
            local key = entry[1]
            fields[#fields + 1] = { type = "dropdown", layoutPreset="inlineSelector",
                label = T("class_tools.armor") .. " · " .. T("class_tools." .. entry[2]), options = options,
                get = function() return cfg[key] == "mage" and "mage" or "auto" end,
                set = function(value) Set(key, value) end }
        end
        for _, axis in ipairs({"X", "Y"}) do
            local key = "travelTextOffset" .. axis
            fields[#fields + 1] = {type="slider", layoutPreset="inlineSelector", controlWidth=80, minControlWidth=80,
                label=T("class_tools.travel_offset_" .. axis:lower()), min=-64, max=64, step=1,
                get=function() return cfg[key] or (axis == "X" and 2 or 0) end,
                set=function(value)
                    cfg[key] = value
                    yab.ClassTools:Invalidate()
                    if yab.BarManager and yab.BarManager.QueueSettingsRefresh then yab.BarManager:QueueSettingsRefresh(id, "text") end
                    if RefreshPreviewOnly then RefreshPreviewOnly("text") end
                end,
                onCommit=function() PatchConfigSetSetting(id, key, cfg[key], "settings:" .. key) end}
        end
        fields[#fields + 1] = { type="dropdown", layoutPreset="inlineSelector", label=T("settings.flyout_direction"), options=BuildMappedOptions(SpecialSettings.growthDirectionOptionKeys),
            get=function() return cfg.flyoutDirection or "up" end, set=function(value) Set("flyoutDirection", value) end }
        if yab.UtilityTools then
            local counts = {}
            for count = 1, #yab.ClassTools.manaGemKeys do
                counts[count] = { value = count, text = tostring(count) }
            end
            fields[#fields + 1] = { type = "dropdown", layoutPreset = "inlineSelector",
                label = T("class_tools.mana_gem_count"), options = counts,
                get = function() return yab.ClassTools:GetManaGemCount(cfg) end,
                set = function(value) Set("mageManaGemCount", value) end }
        end
        local glowOptions = {}
        for _, style in ipairs({ "none", "pixel", "soft", "button", "autocast", "proc", "pulse", "masque" }) do
            glowOptions[#glowOptions + 1] = { value = style, text = T("class_tools.glow_" .. style) }
        end
        local labels = {}
        for _, key in ipairs({ "color", "lines", "thickness", "speed", "alpha", "size", "offsetX", "offsetY", "type", "params", "paramsDetail", "reset" }) do
            labels[key] = T("class_tools.glow_" .. key)
        end
        labels.none, labels.noneSummary = T("class_tools.glow_none"), T("class_tools.glow_none")
        labels.summaryLines, labels.summaryThickness, labels.summarySpeed = labels.lines, labels.thickness, labels.speed
        labels.summarySize, labels.summaryAlpha, labels.summaryColor = labels.size, labels.alpha, labels.color
        labels.summaryOffset = T("class_tools.glow_offset")
        fields[#fields + 1] = { type = "glow", span = "full", label = T("class_tools.missing_glow"),
            bodyWidth = math.min(formWidth, 280), panelWidth = formWidth,
            options = glowOptions, labels = labels, applyStyleDefaultsOnChange = true,
            default = yab.Defaults.specialBars.mageTools.mageMissingBuffGlow,
            getExpanded = function() return SpecialSettings.mageGlowExpanded == true end,
            setExpanded = function(value) SpecialSettings.mageGlowExpanded = value == true end,
            onRequestRefresh = function() if onRerender then onRerender() end end,
            get = function() return cfg.mageMissingBuffGlow end,
            set = function(value)
                cfg.mageMissingBuffGlow = CopyValue(value)
                yab.ClassTools:Invalidate()
                yab.MageTools:ApplyMissingGlowSettings(yab.ClassTools:GetConfig(id, db))
            end,
            onCommit = function()
                if GetDB() == db then
                    PatchConfigSetSetting(id, "mageMissingBuffGlow", cfg.mageMissingBuffGlow, "settings:mage-missing-glow")
                end
            end,
        }
        local form, _, height = S:RenderAlignedFields(parent, { fields = fields, x = 20, y = -toggleHeight - 24,
            width = formWidth, columns = 2, labelPosition = "top", columnGap = 12, minColumnWidth = 216,
            rowHeight = 26, rowGap = 8, topLabelGap = 4 })
        for _, field in ipairs(fields) do
            if field.type == "slider" and field.widget and field.widget.SetCompactMode then
                field.widget:SetCompactMode(true, field.widget:GetWidth(), field.onCommit)
            end
        end
        if form and form.Relayout then height = form:Relayout() end
        return toggleHeight + height + 36
    end
    local threshold
    if id == "aspects" and yab.UtilityTools then
        threshold = { type = "slider", layoutPreset = "inlineSelector", controlWidth = 80, minControlWidth = 80,
            label = T("class_tools.ammo_threshold"), min = 0, max = 99999, step = 1,
            get = function() return yab.ClassTools:GetAmmoThreshold(cfg) end,
            set = function(value)
                for _, button in ipairs(editorState.previewButtons or {}) do
                    local glow = button.yabAmmoPreviewGlow
                    if glow then
                        glow:SetGlowShown(self.ammoPreviewCount < value)
                        break
                    end
                end
            end,
            onCommit = function(_, value)
                if GetDB() ~= db or db.specialBars[id] ~= cfg or value == yab.ClassTools:GetAmmoThreshold(cfg) then return end
                cfg.ammoThreshold = value
                local manager = yab.BarManager
                if manager and manager.RefreshConfigSnapshot then manager:RefreshConfigSnapshot(id, db)
                else yab.ClassTools:Invalidate() end
                if manager and manager.QueueSpecialRefresh then manager:QueueSpecialRefresh(id, "settings:ammoThreshold", "ammo") end
                PatchConfigSetSetting(id, "ammoThreshold", value, "settings:ammoThreshold")
            end,
        }
        fields[#fields + 1] = threshold
    elseif id == "aspects" then
        fields[#fields + 1] = { type = "checkbox", label = T("settings.show_pet_utilities"),
            get = function() return cfg.showPetUtilities == true end,
            set = function(value) Set("showPetUtilities", value == true) end }
    end
    if id == "paladinBlessings" then
        for _,axis in ipairs({"X","Y"}) do
            local key="teamClassIconOffset"..axis
            fields[#fields+1]={type="slider",label=T("class_tools.team_icon_offset_"..axis:lower()),min=-64,max=64,step=1,
                get=function() return cfg[key] or 0 end,
                set=function(value)
                    cfg[key]=value;yab.ClassTools:Invalidate()
                    if yab.PaladinBlessings and yab.PaladinBlessings.entry then yab.PaladinBlessings:LayoutToolbar(yab.PaladinBlessings.record) end
                    if RefreshPreviewOnly then RefreshPreviewOnly("text") end
                end,
                onCommit=function() PatchConfigSetSetting(id,key,cfg[key],"settings:"..key) end}
        end
    end
    if id ~= "paladinBlessings" then
    fields[#fields + 1] = { type = "dropdown", label = T("settings.flyout_direction"),
        options = BuildMappedOptions(SpecialSettings.growthDirectionOptionKeys),
        get = function() return cfg.flyoutDirection or "up" end, set = function(value) Set("flyoutDirection", value) end }
    end
    if threshold then
        local form, _, height = S:RenderAlignedFields(parent, { fields = fields, x = 20, y = -toggleHeight - 16,
            width = availableWidth, columns = 2, labelPosition = "top", columnGap = 12,
            minColumnWidth = 216, rowHeight = 26, rowGap = 8, topLabelGap = 4 })
        local widget = threshold.widget
        if widget and widget.SetCompactMode then widget:SetCompactMode(true, widget:GetWidth(), threshold.onCommit) end
        if form and form.Relayout then height = form:Relayout() end
        return toggleHeight + (height or 0) + 32
    end
    return RenderAligned(parent, fields, 20, -toggleHeight - 16, width - 40, 2) + toggleHeight + 32
end

function SpecialSettings:RenderItemBarOptions(parent, barId, cfg, width)
    local yab = GetYAB()
    local fields = {}
    for _, key in ipairs(yab.SpecialBars.itemBarKeys[barId]) do
        local icon = self.itemPreview[key].icon
        local label = key == "elixir" and yab.Client.id == "forever" and T("item_bars.elixir_scrolls")
            or T("item_bars.button." .. key)
        fields[#fields + 1] = {
            type = "checkbox",
            label = "|T" .. icon .. ":16:16:0:0:64:64:4:60:4:60|t " .. label,
            height = 24,
            get = function()
                return yab.SpecialBars:GetItemBarCategoryCount(cfg, key) > 0
            end,
            set = function(value)
                local enabled = value == true
                if enabled == (yab.SpecialBars:GetItemBarCategoryCount(cfg, key) > 0) then return end
                local disabled = CopyValue(cfg.itemBarDisabled or {})
                if yab.SpecialBars:IsItemBarButtonDefaultOff(key) then
                    disabled[key] = not enabled
                else
                    disabled[key] = not enabled and true or nil
                end
                SetSetting(cfg, "itemBarDisabled", disabled, "structure")
            end,
        }
    end
    local _, _, height = S:RenderAlignedFields(parent, {
        fields = fields, x = 20, y = -12, width = width,
        columns = 3, labelPosition = "top", columnGap = 12, minColumnWidth = 132, rowHeight = 24, rowGap = 4,
    })
    local y = -12 - height
    if IsSettingSupported(barId, "itemReminderRaidOnly") then
        y = y - 12 - RenderAligned(parent, { {
            type = "checkbox", label = T("item_bars.reminder"),
            checkboxText = T("item_bars.reminder_raid_only"), tooltip = T("item_bars.reminder_raid_only_help"),
            default = false,
            get = function() return cfg.itemReminderRaidOnly == true end,
            set = function(value)
                local enabled = value == true
                if enabled == (cfg.itemReminderRaidOnly == true) then return end
                local db = yab:GetDB()
                if GetBarConfig(db, barId) ~= cfg then return end
                cfg.itemReminderRaidOnly = enabled
                SyncConfigSnapshot(db, barId, "itemReminder")
                PatchConfigSetSetting(barId, "itemReminderRaidOnly", enabled)
            end,
        } }, 20, y - 12, width, 1)
    elseif barId == "consumables" then
        if IsSettingSupported(barId, "hideClassEnhancements") then
            y = y - 12 - RenderAligned(parent, { {
                type = "checkbox",
                label = T("item_bars.hide_class_enhancements"),
                get = function() return cfg.hideClassEnhancements ~= false end,
                set = function(value)
                    local enabled = value == true
                    if enabled ~= (cfg.hideClassEnhancements ~= false) then
                        SetSetting(cfg, "hideClassEnhancements", enabled, "structure")
                    end
                end,
            } }, 20, y - 12, width, 1)
        end
        local limits = {}
        for _, option in ipairs({ { "redLimit", "item_bars.red_limit" }, { "blueLimit", "item_bars.blue_limit" } }) do
            local field = option[1]
            limits[#limits + 1] = {
                type = "dropdown",
                label = T(option[2]),
                options = { { text = "1", value = 1 }, { text = "2", value = 2 } },
                default = 1,
                get = function() return yab:NormalizeItemBarLimit(cfg[field]) end,
                set = function(value)
                    local limit = yab:NormalizeItemBarLimit(value)
                    if cfg[field] ~= limit then SetSetting(cfg, field, limit, "structure") end
                end,
            }
        end
        y = y - 12 - RenderAligned(parent, limits, 20, y - 12, width, 2)
        if IsSettingSupported(barId, "showExperienceFoodBadge") then
            local badge = yab.ConsumableData and yab.ConsumableData.experienceFoodBadgeAtlas
            local label = T("item_bars.experience_food_badge")
            if badge then label = label .. "  |A:" .. badge .. ":16:16|a" end
            y = y - 12 - RenderAligned(parent, { {
                type = "checkbox",
                label = label,
                get = function() return cfg.showExperienceFoodBadge ~= false end,
                set = function(value)
                    local enabled = value == true
                    if enabled ~= (cfg.showExperienceFoodBadge ~= false) then
                        SetSetting(cfg, "showExperienceFoodBadge", enabled, "visual")
                    end
                end,
            } }, 20, y - 12, width, 1)
        end
    end
    return -y + 8
end

function SpecialSettings:RenderItemFlyoutOptions(parent, barId, cfg, x, y, width, group)
    local rules = GetYAB().SpecialBars
    local fields, samples = {}, {}
    local insetLeft, insetRight, insetY = 9, 10, 3
    local function Value(field)
        return rules:NormalizeItemFlyoutSize(field, cfg[field])
    end
    local function DefaultSize(field)
        if field == "itemFlyoutSize" then return cfg.size or 36 end
        return GUI2:GetMetric("font.size.sm", 11)
    end
    local function EffectiveSize(field)
        local value = Value(field)
        return value > 0 and value or DefaultSize(field)
    end
    local function UpdateSample(field)
        local size = EffectiveSize(field)
        for _, sample in ipairs(samples) do
            if field == "itemFlyoutSize" then
                sample.icon:SetIconAppearance({ size = size })
            elseif sample.label then
                GUI2:ApplyFontAppearance(sample.label, { font = sample.font, size = size, outline = "outlineShadow" })
                sample.tag:SetSize(math.ceil(sample.label:GetStringWidth()) + insetLeft + insetRight,
                    math.max(size, math.ceil(sample.label:GetStringHeight())) + 2 * insetY)
            end
        end
    end
    local function AddSize(field, modeKey, defaultKey, sizeKey, tooltip)
        local limit = rules.itemFlyoutLimits[field]
        local committed = Value(field)
        local previous = committed > 0 and committed or nil
        local function Commit()
            local value = Value(field)
            if value == committed or GetBarConfig(GetDB(), barId) ~= cfg then return end
            committed = value
            SyncConfigSnapshot(GetDB(), barId, "itemFlyout")
            PatchConfigSetSetting(barId, field, value, "settings:" .. field)
        end
        local slider = {
            type = "slider", label = T(sizeKey), tooltip = tooltip, disabled = committed == 0,
            min = limit.min, max = limit.max, step = 1, default = DefaultSize(field),
            get = function() return EffectiveSize(field) end,
            set = function(value)
                local size = Value(field)
                if size == 0 or value == size or rules:NormalizeItemFlyoutSize(field, value) == 0 then return end
                cfg[field] = value
                UpdateSample(field)
            end,
            onCommit = function() Commit() end,
        }
        fields[#fields + 1] = {
            type = "dropdown", label = T(modeKey), tooltip = tooltip, default = "default",
            options = {
                { text = T(defaultKey), value = "default" },
                { text = T("item_bars.flyout_custom"), value = "custom" },
            },
            get = function() return Value(field) == 0 and "default" or "custom" end,
            set = function(mode)
                local follow = mode == "default"
                if follow == (Value(field) == 0) then return end
                if follow then previous = Value(field) end
                cfg[field] = follow and 0 or previous or ClampNumber(DefaultSize(field), limit.min, limit.max)
                slider.disabled = follow
                if slider.widget then
                    slider.widget:SetValue(EffectiveSize(field), true)
                    slider.widget:SetDisabled(follow)
                end
                if slider.labelRegion then
                    GUI2:SetTextColorKey(slider.labelRegion, follow and "color.text.disabled" or "color.text.primary")
                end
                UpdateSample(field)
                Commit()
            end,
        }
        fields[#fields + 1] = slider
        return slider
    end
    local buttonSize
    local hasLabels = IsSettingSupported(barId, "itemFlyoutLabelSize")
    if group == "text" then
        AddSize("itemFlyoutLabelSize", "item_bars.flyout_label_mode", "item_bars.flyout_label_default",
            "item_bars.flyout_label_size", T("item_bars.flyout_label_help"))
    else
        buttonSize = AddSize("itemFlyoutSize", "item_bars.flyout_mode", "item_bars.flyout_follow", "item_bars.flyout_size")
    end
    y = RenderFieldBlock(parent, fields, x, y, width, 2, 8)
    local preview = {
        type = "custom", label = T("item_bars.flyout_preview"),
        render = function(host, _, bodyWidth)
            local row = GUI2:CreateFrame(host, { width = bodyWidth, height = 68 })
            local style = GetPreviewSnapshot(GetDB(), barId, cfg)
            local function AddSample(key, text)
                local previous = samples[#samples]
                local sample = {}
                if text then
                    sample.tag = GUI2:CreateSolidRoundedSurface(row, {
                        surface = "color.surface.popup", radiusKey = "layout.radius.badge",
                        mouse = false, frameLevel = row:GetFrameLevel(),
                    })
                    sample.tag:SetAlpha(.92)
                    if previous then sample.tag:SetPoint("LEFT", previous.icon, "RIGHT", 24, 0)
                    else sample.tag:SetPoint("LEFT", row, "LEFT", 0, 0) end
                    sample.label = GUI2:CreateText(row, text, "font.size.sm", "color.text.primary", "RIGHT")
                    sample.font = sample.label:GetFont()
                    sample.label:SetWordWrap(false)
                    sample.label:SetPoint("LEFT", sample.tag, "LEFT", insetLeft, 0)
                end
                sample.icon = GUI2:CreateIconSlot(row, {
                    variant = "bare", icon = self.itemPreview[key].icon, size = EffectiveSize("itemFlyoutSize"),
                    shape = style.skin, border = style.border, borderColor = style.borderColor, zoom = style.iconZoom,
                })
                if text then sample.icon:SetPoint("LEFT", sample.tag, "RIGHT", 2, 0)
                else sample.icon:SetPoint("LEFT", row, "LEFT", 0, 0) end
                samples[#samples + 1] = sample
            end
            if hasLabels then
                if bodyWidth >= 360 then AddSample("trinket1", T("item_bars.trinket.tag.forest")) end
                AddSample("set", T("item_bars.equipment_set_sample"))
                UpdateSample("itemFlyoutLabelSize")
            else
                AddSample("potion")
            end
            return row
        end,
    }
    y = RenderFieldBlock(parent, { preview }, x, y, width, 1, 4, { rowHeight = 68, bodyWidth = width - 128 })
    if not buttonSize then return y end
    return y, function()
        if Value("itemFlyoutSize") ~= 0 then return end
        if buttonSize.widget then buttonSize.widget:SetValue(buttonSize.get(), true) end
        UpdateSample("itemFlyoutSize")
    end
end

function SpecialSettings:RenderItemReminderOptions(parent, barId, cfg, x, y, width)
    local rules, field = GetYAB().SpecialBars, "itemReminderFontSize"
    local limit = rules.itemFlyoutLimits[field]
    local function IsCurrent()
        -- 拖动时只核对当前档案，避免设置页 GetDB() 每步都重新规范化。
        return GetBarConfig(GetYAB():GetDB(), barId) == cfg
    end
    local function Size()
        local value = rules:NormalizeItemFlyoutSize(field, cfg[field])
        return value > 0 and value or limit.default
    end

    local layout = ALIGNED_LAYOUT
    local labelWidth = layout.labelWidth + layout.labelGap
    local columnWidth = math.floor((width - layout.columnGap) / 2)
    local inline = columnWidth >= labelWidth + layout.minBodyWidth
    local previewWidth = inline and columnWidth or width
    local progressHeight = 3
    local previewHeight = limit.max * 2 + 20 + progressHeight
    local notice = GUI2:CreatePanel(parent, {
        surface = "color.surface.popup", border = "color.popup.border", radiusKey = "layout.radius.badge",
    })
    notice:EnableMouse(false)
    local sampleName = T("item_bars.reminder_sample_name")
    local title = GUI2:CreateText(notice, "", "font.size.sm", "color.tooltip.heading", "LEFT")
    local benefit = GUI2:CreateText(notice, T("item_bars.reminder_sample_gain"), "font.size.sm", "color.tooltip.success", "LEFT")
    title:SetWordWrap(false)
    benefit:SetWordWrap(false)
    local track = GUI2:CreateTexture(notice, { layer = "BACKGROUND", paintKey = "color.control.hover", height = progressHeight })
    local progress = GUI2:CreateTexture(notice, { layer = "ARTWORK", paintKey = "color.accent.primary", height = progressHeight })
    track:SetPoint("BOTTOMLEFT")
    progress:SetPoint("BOTTOMLEFT")
    if GUI2.AddCornerLayer then
        GUI2:AddCornerLayer(notice, track)
        GUI2:AddCornerLayer(notice, progress)
    end
    local appearance = { font = title:GetFont(), outline = "outlineShadow" }
    local function FitLabel(label)
        GUI2:ApplyFontAppearance(label, appearance)
        label:SetWidth(0)
        local measured = math.ceil(label:GetStringWidth())
        if measured <= previewWidth - 12 then return measured end
        label:SetWidth(previewWidth - 12)
        return previewWidth - 12
    end
    local function UpdatePreview(size)
        appearance.size = size
        local iconSize = math.max(16, size + 3)
        title:SetText(GUI2.Tooltip:IconText(sampleName, 133612, iconSize))
        local nameWidth, gainWidth = FitLabel(title), FitLabel(benefit)
        local lineHeight = math.ceil(math.max(iconSize, title:GetStringHeight(), benefit:GetStringHeight()))
        title:ClearAllPoints()
        benefit:ClearAllPoints()
        local noticeWidth, noticeHeight = nameWidth + gainWidth + 19, lineHeight + 8
        if noticeWidth <= previewWidth then
            title:SetPoint("LEFT", notice, "LEFT", 6, progressHeight / 2)
            benefit:SetPoint("LEFT", title, "RIGHT", 7, 0)
        else
            title:SetPoint("TOPLEFT", notice, "TOPLEFT", 6, -4)
            benefit:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -2)
            noticeWidth, noticeHeight = math.max(nameWidth, gainWidth) + 12, lineHeight * 2 + 10
        end
        notice:SetSize(noticeWidth, noticeHeight + progressHeight)
        track:SetWidth(noticeWidth)
        progress:SetWidth(math.floor(noticeWidth * 2 / 3 + .5))
    end

    local committed = Size()
    UpdatePreview(committed)
    local slider = {
        type = "slider", label = T("item_bars.reminder_font_size"),
        min = limit.min, max = limit.max, step = 1, default = limit.default, get = Size,
        set = function(value)
            local size = rules:NormalizeItemFlyoutSize(field, value)
            if size == 0 or size == Size() or not IsCurrent() then return end
            cfg[field] = size == limit.default and 0 or size
            UpdatePreview(size)
            local context = GetYAB().ItemBarContext
            if context and context.RefreshNoticeSize then context:RefreshNoticeSize() end
        end,
        onCommit = function()
            local size = Size()
            if size == committed or not IsCurrent() then return end
            committed = size
            PatchConfigSetSetting(barId, field, cfg[field])
        end,
    }
    local bottom = RenderFieldBlock(parent, { slider }, x, y, width, 1, 4, {
        bodyWidth = (inline and columnWidth or width) - labelWidth,
        rowHeight = inline and previewHeight or layout.rowHeight,
    })
    notice:SetPoint("LEFT", parent, "TOPLEFT", x + width - previewWidth, (inline and y or bottom) - previewHeight / 2)
    return inline and bottom or bottom - previewHeight
end

local function RenderCurrentOptions(parent, cfg, formWidth, onRerender, db)
    local width = math.max(tonumber(formWidth) or 640, 320)
    local x = 20
    local y = -22
    local sectionWidth = math.max(width - x * 2, 280)

    local barId = selectedBarId
    if selectedGroup == "class" then return SpecialSettings:RenderClassToolsOptions(parent, formWidth, onRerender) end
    if selectedGroup == "items" then return SpecialSettings:RenderItemBarOptions(parent, barId, cfg, sectionWidth) end
    if selectedGroup == "global" then
        db = db or GetDB()
        db.appearance = db.appearance or {}
        db.interaction = db.interaction or {}
        db.specialGrouping = db.specialGrouping or {}
        local rankUpgrade = HasClientCapability("rankUpgrade")
        local labelInset = ALIGNED_LAYOUT.labelWidth + ALIGNED_LAYOUT.labelGap
        local leftColumnWidth = labelInset + GetAlignedBodyWidth(sectionWidth)
        local rightColumnWidth = sectionWidth - leftColumnWidth - ALIGNED_LAYOUT.columnGap
        local secondColumn = rightColumnWidth >= labelInset + 24
        local stateX = secondColumn and x + leftColumnWidth + ALIGNED_LAYOUT.columnGap or x
        local stateWidth = secondColumn and rightColumnWidth or sectionWidth
        local rankAlongside = rankUpgrade and secondColumn
        if rankUpgrade then y = -10 end
        local stateFieldsY = y
        y = y - RenderKeyDownSetting(parent, x, y, rankAlongside and leftColumnWidth or sectionWidth,
            rankAlongside and { bodyWidth = 24, minBodyWidth = 24 } or nil)
        if rankAlongside then
            stateFieldsY = stateFieldsY - RenderSpellSettings(parent, db, stateX, stateFieldsY, stateWidth)
        elseif rankUpgrade then
            y = y - RenderSpellSettings(parent, db, x, y, sectionWidth)
        end
        if HasClientCapability("heldBindings") then
            y = y - RenderKeyHeldSetting(parent, x, y, sectionWidth)
        end
        local globalFields = {
            {
                type = "dropdown",
                label = T("settings.pressed_effect", "按压效果"),
                options = BuildMappedOptions(PRESSED_EFFECT_OPTION_KEYS),
                default = "darken",
                get = function() return db.appearance.pressedEffect == "innerGlow" and "innerGlow" or "darken" end,
                set = function(value)
                    db.appearance.pressedEffect = value == "innerGlow" and "innerGlow" or "darken"
                    SyncAllConfigSnapshots(db)
                    if RefreshPreviewOnly then RefreshPreviewOnly("visual") end
                    PatchGlobalConfigSetSetting(
                        "appearance",
                        "pressedEffect",
                        db.appearance.pressedEffect,
                        "settings:pressed-effect"
                    )
                end,
            },
            {
                type = "dropdown",
                label = T("settings.tooltip_mode", "鼠标提示"),
                options = BuildMappedOptions(TOOLTIP_MODE_OPTION_KEYS),
                default = "always",
                get = function() return db.interaction.tooltipMode == "outOfCombat" and "outOfCombat" or "always" end,
                set = function(value)
                    db.interaction.tooltipMode = value == "outOfCombat" and "outOfCombat" or "always"
                    local yab = GetYAB()
                    local factory = yab and yab.SecureFactory
                    if factory and factory.HideRestrictedCombatTooltip then
                        factory:HideRestrictedCombatTooltip()
                    end
                    PatchGlobalConfigSetSetting(
                        "interaction",
                        "tooltipMode",
                        db.interaction.tooltipMode,
                        "settings:tooltip-mode"
                    )
                end,
            },
            {
                type = "dropdown",
                label = T("settings.special_bar_grouping", "特殊动作条分组"),
                options = BuildMappedOptions(SPECIAL_GROUPING_OPTION_KEYS),
                default = "independent",
                get = function()
                    local yab = GetYAB()
                    if yab and yab.NormalizeSpecialGroupingMode then
                        return yab:NormalizeSpecialGroupingMode(db.specialGrouping.mode)
                    end
                    return (db.specialGrouping.mode == "all" or db.specialGrouping.mode == "abilities")
                        and db.specialGrouping.mode
                        or "independent"
                end,
                set = function(value)
                    local yab = GetYAB()
                    local normalized = yab and yab.NormalizeSpecialGroupingMode
                        and yab:NormalizeSpecialGroupingMode(value)
                        or (value == "all" or value == "abilities") and value
                        or "independent"
                    if db.specialGrouping.mode == normalized then return end
                    db.specialGrouping.mode = normalized
                    if normalized == "independent" then
                        if selectedBarId == SpecialSettings.specialGroupId then
                            selectedBarId = "extraAction"
                        end
                    else
                        selectedBarId = SpecialSettings.specialGroupId
                    end
                    local manager = yab and yab.BarManager
                    if manager and manager.RefreshSpecialGroupingRuntime then
                        manager:RefreshSpecialGroupingRuntime(db, "settings:special-group-mode")
                    end
                    PatchGlobalConfigSetSetting(
                        "specialGrouping",
                        "mode",
                        db.specialGrouping.mode,
                        "settings:special-group-mode"
                    )
                    if onRerender then
                        onRerender()
                    end
                end,
            },
        }
        y = RenderFieldBlock(parent, globalFields, x, y, sectionWidth, 1, rankUpgrade and 4 or nil)
        local stateFields = {
            {
                type = "checkbox",
                label = T("settings.show_action_state"),
                default = true,
                get = function() return db.appearance.showActionState ~= false end,
                set = function(value)
                    local enabled = value == true
                    if (db.appearance.showActionState ~= false) == enabled then return end
                    db.appearance.showActionState = enabled
                    SyncAllConfigSnapshots(db)
                    if RefreshPreviewOnly then RefreshPreviewOnly("visual") end
                    PatchGlobalConfigSetSetting("appearance", "showActionState", enabled, "settings:action-state")
                end,
            },
        }
        if HasClientCapability("assistedHighlight") then
            table.insert(stateFields, 1,
                {
                    type = "checkbox",
                    label = T("settings.assisted_highlight"),
                    default = false,
                    get = function() return db.appearance.assistedHighlight == true end,
                    set = function(value)
                        local enabled = value == true
                        if (db.appearance.assistedHighlight == true) == enabled then return end
                        db.appearance.assistedHighlight = enabled
                        local yab = GetYAB()
                        if yab and yab.BarManager and yab.BarManager.SyncAssistedHighlight then
                            yab.BarManager:SyncAssistedHighlight()
                        end
                        PatchGlobalConfigSetSetting("appearance", "assistedHighlight", enabled, "settings:assisted-highlight")
                    end,
                }
            )
        end
        local stateY = RenderFieldBlock(parent, stateFields, stateX,
            secondColumn and stateFieldsY or y, stateWidth, 1, nil,
            { bodyWidth = 24, minBodyWidth = 24 })
        y = math.min(y, stateY)
        for _, field in ipairs(stateFields) do
            if field.label == T("settings.assisted_highlight") then
                if field.widget and field.widget.SetHitRectInsets then
                    field.widget:SetHitRectInsets(-labelInset, 0, 0, 0)
                end
                GUI2.AssistedHighlightTooltip:Bind(field.widget, field.label)
                GUI2.AssistedHighlightTooltip:Bind(field.labelRegion, field.label)
            else
                EffectPreview:Bind(field, "state", db, labelInset)
            end
        end
        return math.abs(y) + 4
    end
    if selectedGroup == "display" then
        local gap = COMPACT_TWO_COLUMN_LAYOUT.columnGap
        local twoColumns = sectionWidth >= 516
        local columnWidth = twoColumns and math.floor((sectionWidth - gap) / 2) or sectionWidth
        local left = GUI2:CreateFrame(parent, { width = columnWidth, height = 1, mouse = false })
        local right = GUI2:CreateFrame(parent, { width = columnWidth, height = 1, mouse = false })
        left:SetPoint("TOPLEFT", x, y)
        right:SetPoint("TOPLEFT", x + columnWidth + gap, y)
        local commonTitle = GUI2:CreateText(left, T("settings.common_options"), "font.size.md", "color.text.heading")
        local specialTitle = GUI2:CreateText(right, T("settings.bar_options"), "font.size.md", "color.text.heading")
        commonTitle:SetPoint("TOPLEFT", 0, 0)
        specialTitle:SetPoint("TOPLEFT", 0, 0)
        local leftY, rightY = RenderDisplaySection(left, cfg, barId, 0, -28, columnWidth, right)
        rightY = rightY or -28
        if barId == "questItems" and GetYAB().QuestItems then
            local items = GetYAB().QuestItems
            for _, spec in ipairs({ { "showQuestItems", "quest_items.toggle" }, { "showCampTools", "camp.toggle" } }) do
                local key = spec[1]
                local checkbox = GUI2.Form:CreateCheckbox(right, {
                    label = T(spec[2]), width = columnWidth,
                    get = function() return cfg[key] ~= false end,
                    set = function(value)
                        SetSetting(cfg, key, value == true, "structure")
                        if onRerender then onRerender() end
                    end,
                })
                checkbox:SetPoint("TOPLEFT", 0, rightY)
                rightY = rightY - 32
            end
            if cfg.showQuestItems ~= false then
                if items:HasSnoozedItems() then
                    local restore = CreateButton(right, T("quest_items.restore"), 160, function()
                        items:RestoreSnoozedItems()
                        S.YActionBarModule.SelectBar("questItems", true, "display")
                    end, "default", 28)
                    restore:SetPoint("TOPLEFT", 0, rightY)
                    rightY = rightY - 36
                end
            end
        end
        left:SetHeight(math.abs(leftY) + 4)
        right:SetHeight(math.abs(rightY) + 4)
        if not twoColumns then
            right:ClearAllPoints()
            right:SetPoint("TOPLEFT", x, y - left:GetHeight() - 16)
        end
        return math.abs(y) + (twoColumns and math.max(left:GetHeight(), right:GetHeight()) or left:GetHeight() + right:GetHeight() + 16) + 4
    end

    local layoutFields, refreshFlyoutSize = {}
    local buttonMaximum = barId == "pet" and 10 or 12
    local buttonDefault = barId == "pet" and 10 or 12
    local layoutButtonCount = SpecialSettings:GetLayoutButtonCount(barId, cfg)
    AddSettingField(layoutFields, barId, "buttons", {
            type = "slider",
            label = T("settings.buttons", "按钮数量"),
            min = 1,
            max = buttonMaximum,
            step = 1,
            default = ClampNumber(cfg.buttons, 1, buttonMaximum, buttonDefault),
            get = function() return ClampNumber(cfg.buttons, 1, buttonMaximum, buttonDefault) end,
            set = function(value)
                local alignmentWasEffective = IsAlignmentEffective(barId, cfg)
                cfg.buttons = ClampNumber(value, 1, buttonMaximum, buttonDefault)
                cfg.rows = ClampNumber(cfg.rows, 1, cfg.buttons, math.min(cfg.buttons, 1))
                SyncSelectedConfigSnapshot("layout")
                if alignmentWasEffective ~= IsAlignmentEffective(barId, cfg) and onRerender then
                    onRerender()
                end
            end,
            onCommit = function()
                PatchConfigSetSettings(
                    barId,
                    {
                        { field = "buttons", value = cfg.buttons },
                        { field = "rows", value = cfg.rows },
                    },
                    "settings:buttons"
                )
            end,
    })
    AddSettingField(layoutFields, barId, "size", {
            type = "slider",
            label = T("settings.size", "尺寸"),
            min = 24,
            max = 64,
            step = 1,
            default = cfg.size or 36,
            get = function() return cfg.size or 36 end,
            set = function(value)
                cfg.size = ClampNumber(value, 24, 64, 36)
                SyncSelectedConfigSnapshot("layout")
                if refreshFlyoutSize then refreshFlyoutSize() end
            end,
            onCommit = function()
                PatchConfigSetSetting(
                    barId,
                    "size",
                    cfg.size,
                    "settings:size"
                )
            end,
    })
    AddSettingField(layoutFields, barId, "spacing", {
            type = "slider",
            label = T("settings.spacing", "间距"),
            min = -10,
            max = 12,
            step = 1,
            default = cfg.spacing or 4,
            get = function() return cfg.spacing or 4 end,
            set = function(value)
                cfg.spacing = ClampNumber(value, -10, 12, 4)
                SyncSelectedConfigSnapshot("layout")
            end,
            onCommit = function()
                PatchConfigSetSetting(
                    barId,
                    "spacing",
                    cfg.spacing,
                    "settings:spacing"
                )
            end,
    })
    if barId == SpecialSettings.specialGroupId then
        layoutFields[#layoutFields + 1] = {
            type = "dropdown",
            label = T("settings.growth_direction", "生长方向"),
            options = BuildMappedOptions(SpecialSettings.growthDirectionOptionKeys),
            default = "up",
            get = function()
                local yab = GetYAB()
                return yab and yab.NormalizeSpecialGroupGrowthDirection
                    and yab:NormalizeSpecialGroupGrowthDirection(cfg.growthDirection)
                    or cfg.growthDirection
                    or "up"
            end,
            set = function(value)
                local yab = GetYAB()
                local normalized = yab and yab.NormalizeSpecialGroupGrowthDirection
                    and yab:NormalizeSpecialGroupGrowthDirection(value)
                    or value
                    or "up"
                SetSetting(cfg, "growthDirection", normalized, "layout")
            end,
        }
        layoutFields[#layoutFields + 1] = {
            type = "dropdown",
            label = T("settings.group_alignment", "组内对齐"),
            options = BuildMappedOptions(SpecialSettings.groupAlignmentOptionKeys),
            default = "center",
            get = function()
                local yab = GetYAB()
                return yab and yab.NormalizeSpecialGroupAlignment
                    and yab:NormalizeSpecialGroupAlignment(cfg.groupAlignment)
                    or cfg.groupAlignment
                    or "center"
            end,
            set = function(value)
                local yab = GetYAB()
                local normalized = yab and yab.NormalizeSpecialGroupAlignment
                    and yab:NormalizeSpecialGroupAlignment(value)
                    or value
                    or "center"
                SetSetting(cfg, "groupAlignment", normalized, "layout")
            end,
        }
    end
    local layoutRowLimit = barId == "paladinBlessings" and 10 or layoutButtonCount
    AddSettingField(layoutFields, barId, "rows", {
            type = "slider",
            label = T("settings.rows", "行数"),
            min = 1,
            max = layoutRowLimit,
            step = 1,
            default = ClampNumber(cfg.rows, 1, layoutRowLimit, 1),
            get = function() return ClampNumber(cfg.rows, 1, layoutRowLimit, 1) end,
            set = function(value)
                local alignmentWasEffective = IsAlignmentEffective(barId, cfg)
                cfg.rows = ClampNumber(value, 1, barId == "paladinBlessings" and 10 or SpecialSettings:GetLayoutButtonCount(barId, cfg), 1)
                SyncSelectedConfigSnapshot("layout")
                if alignmentWasEffective ~= IsAlignmentEffective(barId, cfg) and onRerender then
                    onRerender()
                end
            end,
            onCommit = function()
                PatchConfigSetSetting(
                    barId,
                    "rows",
                    cfg.rows,
                    "settings:rows"
                )
            end,
    })
    AddSettingField(layoutFields, barId, "alignment", {
            type = "dropdown",
            label = T("settings.alignment", "末行对齐"),
            options = BuildMappedOptions(ALIGNMENT_OPTION_KEYS),
            default = barId == "stance" and "center" or "left",
            get = function() return cfg.alignment or (barId == "stance" and "center" or "left") end,
            set = function(value) SetSetting(cfg, "alignment", value or "left", "layout") end,
            hidden = function() return not IsAlignmentEffective(barId, cfg) end,
    })
    if SpecialSettings:IsItemBar(barId) then
        local yab = GetYAB()
        local directions = BuildMappedOptions(SpecialSettings.growthDirectionOptionKeys)
        table.insert(directions, 1, { text = T("settings.option.flyout_direction.auto"), value = "auto" })
        layoutFields[#layoutFields + 1] = {
            type = "dropdown",
            label = T("settings.flyout_direction"),
            options = directions,
            default = "auto",
            get = function() return yab:NormalizeItemBarFlyoutDirection(cfg.flyoutDirection) end,
            set = function(value)
                SetSetting(cfg, "flyoutDirection", yab:NormalizeItemBarFlyoutDirection(value), "layout")
            end,
        }
    elseif not SpecialSettings:IsSettingsGroupSupported(barId, "class") then
    AddSettingField(layoutFields, barId, "flyoutDirection", {
        type = "dropdown",
        label = barId == "aspects" and T("settings.pet_utility_direction", "宠物技能展开方向")
            or T("settings.flyout_direction", "展开方向"),
        options = BuildMappedOptions(SpecialSettings.growthDirectionOptionKeys),
        default = "up",
        get = function() return cfg.flyoutDirection or "up" end,
        set = function(value) SetSetting(cfg, "flyoutDirection", value or "up", "layout") end,
    })
    end
    if selectedGroup == "layout" then
        local hasFlyout = IsSettingSupported(barId, "itemFlyoutSize")
        y = RenderFieldBlock(parent, layoutFields, x, y, sectionWidth, 2, hasFlyout and 10 or nil)
        if hasFlyout then
            y, refreshFlyoutSize = SpecialSettings:RenderItemFlyoutOptions(parent, barId, cfg, x, y, sectionWidth, selectedGroup)
        end
        return math.abs(y) + 4
    end

    local appearanceFields = {}
    AddSettingField(appearanceFields, barId, "skin", {
        type = "custom",
        label = GUI2.IconSkins:Label("title", "皮肤"),
        tooltip = GUI2.IconSkins:Label("help"),
        render = function(host, _, bodyWidth)
            return GUI2.Form:CreateIconSkinControl(host, {
                width = bodyWidth, product = "Flare", native = barId == "extraAction",
                getPopupAnchor = function() return parent end,
                getStyle = function() return cfg end,
                getContext = function() return { groupId = barId } end,
                set = function(patch)
                    cfg.skinId, cfg.skinOptions = patch.skinId, patch.skinOptions
                    SyncSelectedConfigSnapshot("layout")
                    PatchConfigSetSettings(barId, {
                        { field = "skinId", value = cfg.skinId },
                        { field = "skinOptions", value = cfg.skinOptions },
                    }, "settings:skin")
                end,
            })
        end,
    })
    AddSettingField(appearanceFields, barId, "cooldownFade", {
            type = "checkbox",
            label = T("settings.cooldown_fade", "冷却褪色"),
            default = true,
            get = function() return cfg.cooldownFade ~= false end,
            set = function(value) SetSetting(cfg, "cooldownFade", value == true, "visual") end,
    })
    AddSettingField(appearanceFields, barId, "rangeMode", {
            type = "dropdown",
            label = T("settings.range_mode", "超出范围"),
            options = BuildMappedOptions(RANGE_OPTION_KEYS),
            default = "red",
            get = function() return cfg.rangeMode or "red" end,
            set = function(value) SetSetting(cfg, "rangeMode", value or "red", "action") end,
    })
    AddSettingField(appearanceFields, barId, "chargeRecoveryDisplay", {
        type = "custom",
        searchKey = "settings.charge_recovery_display",
        label = T("settings.charge_recovery_display", "充能未耗尽时"),
        render = function(host, _, bodyWidth)
            local control = GUI2.Form:CreateChargeRecoveryControl(host, {
                width = bodyWidth, showLabel = false,
                get = function() return cfg.chargeRecoveryDisplay or "hideSwipeOnly" end,
                set = function(value) SetSetting(cfg, "chargeRecoveryDisplay", value, "visual") end,
                getPreviewStyle = function() return BuildChargeRecoveryPreviewStyle(cfg) end,
            })
            control:SetPresentationLimits(true, (cfg.cooldownTextSize or 12) > 0)
            return control
        end,
    })
    if selectedGroup == "appearance" then
        -- 完整皮肤合并外观项，按实际字段数计算高度。
        return RenderAligned(parent, appearanceFields, x, -4, sectionWidth, 2, APPEARANCE_LAYOUT) + 8
    end

    if selectedGroup == "text" then
        if barId == SpecialSettings.specialGroupId then
            local note = GUI2:CreateText(
                parent,
                T("settings.special_group_text_note", "文字设置仅对支持该文字的组内按钮生效。"),
                "font.size.sm",
                "color.text.secondary",
                "LEFT"
            )
            note:SetPoint("TOPLEFT", x, y)
            note:SetWidth(sectionWidth)
            y = y - 28
        end
        local height = RenderTextSettingsRows(parent, cfg, barId, x, y, sectionWidth)
        y = y - height
        if IsSettingSupported(barId, "itemFlyoutLabelSize") then
            y = SpecialSettings:RenderItemFlyoutOptions(parent, barId, cfg, x, y - 10, sectionWidth, selectedGroup)
        end
        if barId == "equipmentTools" and IsSettingSupported(barId, "itemReminderFontSize") then
            y = SpecialSettings:RenderItemReminderOptions(parent, barId, cfg, x, y, sectionWidth)
        end
        return math.abs(y) + 4
    end

    return math.abs(y) + 4
end

local SETTINGS_GROUPS = {
    { id = "display", label = "settings.section.display", fallback = "显示", icon = "eye" },
    { id = "layout", label = "settings.section.layout", fallback = "布局", icon = "panels-top-left" },
    { id = "appearance", label = "settings.section.appearance", fallback = "外观", icon = "paintbrush" },
    { id = "text", label = "settings.section.text", fallback = "文本", icon = "text-initial" },
    { id = "global", label = "settings.section.global", fallback = "全局", icon = "settings" },
    { id = "class", label = "class_tools.tab", fallback = "职业条", icon = "user" },
    { id = "items" },
}

local function RenderSettingsBody(parent, db, onRerender)
    local barId = EnsureSelectedBar(db)
    local cfg = GetBarConfig(db, barId)
    if not cfg then return 0 end
    SyncConfigSnapshot(db, barId)

    local bodyWidth = math.max(parent:GetWidth() or 700, 360)
    local body = GUI2:CreateFrame(parent)
    body:SetPoint("TOPLEFT", 0, 0)
    body:SetWidth(bodyWidth)

    local visibleGroups = {}
    for _, group in ipairs(SETTINGS_GROUPS) do
        if SpecialSettings:IsSettingsGroupSupported(barId, group.id) then
            visibleGroups[#visibleGroups + 1] = group
        end
    end
    if not SpecialSettings:IsSettingsGroupSupported(barId, selectedGroup) then
        selectedGroup = visibleGroups[1] and visibleGroups[1].id or "display"
    end

    local tabItems = {}
    for _, group in ipairs(visibleGroups) do
        tabItems[#tabItems + 1] = {
            text = group.id == "items" and T("bar.short." .. barId) or T(group.label, group.fallback),
            value = group.id,
        }
    end

    local tabs = GUI2.Form:CreateUnderlineTabs(body, {
        width = bodyWidth,
        value = selectedGroup,
        fontSizeKey = "font.size.lg",
        showBaseline = true,
        baselineHeight = 1,
        baselineColorKey = "color.border.subtle",
        indicatorHeight = 2,
        indicatorColorKey = "color.text.accent",
        items = tabItems,
        onChange = function(_, value)
            selectedGroup = value or selectedGroup
            if onRerender then onRerender() end
        end,
    })
    tabs:SetPoint("TOPLEFT", 0, 0)

    local bodyHeight = SETTINGS_BODY_FIXED_HEIGHT
    local panelHeight = math.max(bodyHeight - SETTINGS_TAB_HEIGHT, 120)
    local panel = GUI2:CreateFrame(body, {
        width = bodyWidth,
        height = panelHeight,
    })
    panel:SetPoint("TOPLEFT", 0, -SETTINGS_TAB_HEIGHT)

    local scroll = GUI2:CreateScrollFrame(panel, {
        template = "UIPanelScrollFrameTemplate",
        childWidth = math.max(bodyWidth - 28, 320),
        childHeight = panelHeight,
    })
    scroll:SetPoint("TOPLEFT", panel, "TOPLEFT", 0, 0)
    scroll:SetPoint("BOTTOMRIGHT", panel, "BOTTOMRIGHT", -4, 0)
    local scrollBar = scroll.ScrollBar or scroll.gui2ScrollBar
    if scrollBar then
        scrollBar:ClearAllPoints()
        scrollBar:SetPoint("TOPRIGHT", panel, "TOPRIGHT", -12, -8)
        scrollBar:SetPoint("BOTTOMRIGHT", panel, "BOTTOMRIGHT", -12, 8)
    end
    local scrollChild = scroll.child or scroll.scrollChild
    local contentHeight = RenderCurrentOptions(scrollChild or panel, cfg, math.max(bodyWidth - 28, 320), onRerender, db)
    if scrollChild then
        scrollChild:SetWidth(math.max(bodyWidth - 28, 320))
        scrollChild:SetHeight(math.max(contentHeight, panelHeight))
    end
    local needsScroll = contentHeight > panelHeight
    if scrollBar then
        if needsScroll then
            scrollBar:Show()
            if scrollBar.UpdateVisualThumb then scrollBar:UpdateVisualThumb() end
        else
            if scrollBar.visualThumb then scrollBar.visualThumb:Hide() end
            scrollBar:Hide()
        end
    end
    scroll:EnableMouseWheel(needsScroll)
    if not needsScroll and scroll.SetVerticalScroll then scroll:SetVerticalScroll(0) end

    body:SetHeight(bodyHeight)
    return bodyHeight
end

function SpecialSettings:ShortcutLocked()
    local security = YUI.API and YUI.API.Security
    if security and security.InCombatLockdown then return security.InCombatLockdown() end
    return InCombatLockdown and InCombatLockdown()
end

-- 浮层只保留一份。勾选值是本次编辑的草稿，确认前不触碰配置或手动隐藏状态。
function SpecialSettings:CreateShortcutPopup()
    local width, inset = 424, 16
    local dismiss = GUI2:CreateFrame(UIParent, { allPoints = true, mouse = true, hidden = true })
    dismiss:SetFrameStrata("FULLSCREEN_DIALOG")
    dismiss:SetFrameLevel(715)
    local popup = GUI2:CreatePanel(UIParent, { width = width, height = 320,
        surface = "color.surface.popup", border = "color.popup.border", shadow = true })
    popup:Hide()
    popup:SetFrameStrata("FULLSCREEN_DIALOG")
    popup:SetFrameLevel(716)
    popup:SetClampedToScreen(true)
    popup:EnableMouse(true)
    if S.RegisterScaleWindow then S:RegisterScaleWindow(popup) end
    GUI2:EnableEscapeClose(popup)
    local function Close() popup:Hide() end
    dismiss:SetScript("OnMouseDown", Close)
    popup:SetScript("OnHide", function()
        dismiss:Hide()
        popup:ClearAllPoints()
        if popup.owner then popup.owner.restoreButton:SetShown(popup.owner.hiddenBars) end
        popup.owner = nil
    end)
    local function Text(key, color)
        return GUI2:CreateText(popup, key and T(key) or "", "font.size.md", color or "color.text.heading", "LEFT")
    end
    Text("settings.visibility_shortcut.label"):SetPoint("TOPLEFT", inset, -13)
    local headerLine = GUI2:CreateTexture(popup, "color.border.default", "ARTWORK")
    headerLine:SetSize(width - 2 * inset, 1)
    headerLine:SetPoint("TOPLEFT", inset, -36)
    local footerLine = GUI2:CreateTexture(popup, "color.border.default", "ARTWORK")
    footerLine:SetSize(width - 2 * inset, 1)
    footerLine:SetPoint("BOTTOMLEFT", inset, 49)
    CreateButton(popup, "", 22, Close, "default", 22, "x"):SetPoint("TOPRIGHT", -inset, -9)
    local status = Text(nil, "color.text.accent")
    status:SetPoint("TOPLEFT", inset, -50)
    local restore = CreateButton(popup, T("settings.visibility_shortcut.restore"), 166, function()
        if popup.owner then popup.owner:RestoreBars() end
    end, "default")
    restore:SetPoint("TOPRIGHT", -inset, -44)
    local hint = Text("settings.visibility_shortcut.hint", "color.text.secondary")
    hint:SetWidth(width - inset * 2)
    hint:SetWordWrap(true)
    local count = Text(nil, "color.text.secondary")
    count:SetPoint("BOTTOMLEFT", inset, 18)
    CreateButton(popup, CT("common.cancel"), 78, Close, "default"):SetPoint("BOTTOMRIGHT", -108, 12)
    local groups = {}
    local apply = CreateButton(popup, CT("common.confirm"), 84, function()
        local owner = popup.owner
        if not owner or SpecialSettings:ShortcutLocked() then return end
        local mask, changed = {}, false
        for _, group in ipairs(groups) do
            for i = 1, group.size do
                local box = group.boxes[i]
                local selected = box:GetChecked() and owner.shortcut:IsAvailable(box.barId) or false
                if selected then mask[box.barId] = true end
                if selected ~= box.initial then changed = true end
            end
        end
        if not next(mask) then return end
        if changed and owner.shortcut:SetScope(mask) == false then
            count:SetText(T("settings.visibility_shortcut.failed"))
            return
        end
        if popup.owner == owner then Close() end
    end)
    apply:SetPoint("BOTTOMRIGHT", -inset, 12)

    local function UpdateDraft()
        local total = 0
        for _, group in ipairs(groups) do
            local selected, available = 0, 0
            for i = 1, group.size do
                local box = group.boxes[i]
                if box.available then
                    available = available + 1
                    if box:GetChecked() then selected = selected + 1 end
                end
            end
            total = total + selected
            group.all = available > 0 and selected == available
            group.toggle:SetText(T(group.all and "settings.visibility_shortcut.none" or "settings.visibility_shortcut.all"))
            group.toggle:SetDisabled(available == 0)
        end
        count:SetText(total > 0 and T("settings.visibility_shortcut.selected"):format(total)
            or T("settings.visibility_shortcut.empty"))
        apply:SetDisabled(total == 0)
    end
    local function Group(key, columns)
        local group = { title = Text(key), columns = columns, boxes = {} }
        group.toggle = CreateTextLink(popup, "", 122, function()
            if not popup.owner or SpecialSettings:ShortcutLocked() then return end
            for i = 1, group.size do
                local box = group.boxes[i]
                if box.available then box:SetChecked(not group.all, true) end
            end
            UpdateDraft()
        end)
        groups[#groups + 1] = group
    end
    Group("settings.selector.normal_bars", 4)
    Group("settings.visibility_shortcut.utility", 3)

    local function CreateBox()
        local box = GUI2.Form:CreateCheckbox(popup, { width = 160, height = 28, onClick = UpdateDraft })
        local disabled = GUI2:CreateFrame(box, { allPoints = true, mouse = true })
        disabled:SetScript("OnEnter", function(frame)
            GUI2.Tooltip:Show(frame, { title = box.text:GetText(), content = function(body)
                body:AddLine(T("settings.visibility_shortcut.unavailable"))
            end })
        end)
        local function HideTip(frame) GUI2.Tooltip:Hide(frame) end
        disabled:SetScript("OnLeave", HideTip)
        disabled:SetScript("OnHide", HideTip)
        box.disabledHint = disabled
        return box
    end

    function popup:Layout(hidden, selected)
        status:SetShown(hidden)
        restore:SetShown(hidden)
        if hidden then status:SetText(T("settings.visibility_shortcut.hidden"):format(selected)) end
        local top = hidden and 82 or 46
        for _, group in ipairs(groups) do
            group.title:ClearAllPoints()
            group.title:SetPoint("TOPLEFT", inset, -top)
            group.toggle:ClearAllPoints()
            group.toggle:SetPoint("TOPRIGHT", -inset, -top + 4)
            top = top + 22
            local step = math.floor((width - 2 * inset) / group.cols)
            for i = 1, group.size do
                local box = group.boxes[i]
                box:ClearAllPoints()
                box:SetPoint("TOPLEFT", inset + ((i - 1) % group.cols) * step, -top - math.floor((i - 1) / group.cols) * 30)
                box:SetWidth(step - 4)
                box.text:SetWidth(step - 30)
            end
            top = top + math.ceil(group.size / group.cols) * 30 + 10
        end
        hint:ClearAllPoints()
        hint:SetPoint("TOPLEFT", inset, -top)
        self:SetHeight(top + hint:GetStringHeight() + 62)
    end

    -- 仅隐藏状态变化时保留草稿。外部切换范围或启停条时，丢弃旧草稿。
    function popup:MatchesScope(normal, utility)
        for index, group in ipairs(groups) do
            local ids = index == 1 and normal or utility
            if #ids ~= group.size then return false end
            for i, id in ipairs(ids) do
                local box = group.boxes[i]
                if id ~= box.barId or box.available ~= (self.owner.shortcut:IsAvailable(id) == true)
                    or box.initial ~= (self.owner.shortcut:IsSelected(id) == true) then return false end
            end
        end
        return true
    end

    function popup:Open(owner)
        self.owner = owner
        owner.restoreButton:Hide()
        local normal, utility = owner.shortcut:GetBarIds()
        for index, group in ipairs(groups) do
            local ids = index == 1 and normal or utility
            group.size = #ids
            local widest = 1
            for i, id in ipairs(ids) do
                local box = group.boxes[i] or CreateBox()
                group.boxes[i] = box
                box.barId = id
                box.available = owner.shortcut:IsAvailable(id) == true
                box.initial = box.available and owner.shortcut:IsSelected(id) == true
                box.text:SetText(index == 1 and GetBarLabel(id) or T(SpecialSettings:GetBarLabelKey(id, true), GetBarLabel(id)))
                local measure = box.text.GetUnboundedStringWidth or box.text.GetStringWidth
                widest = math.max(widest, measure(box.text) + 30)
                box:SetDisabled(not box.available)
                box.disabledHint:SetShown(not box.available)
                box:SetChecked(box.initial, true)
                box:Show()
            end
            for i = #ids + 1, #group.boxes do group.boxes[i]:Hide() end
            group.cols = math.max(1, math.min(group.columns, math.floor((width - 2 * inset) / widest)))
        end
        UpdateDraft()
        self:Layout(owner.hiddenBars, owner.selectedCount)
        self:SetPoint("TOPRIGHT", owner, "BOTTOMRIGHT", 0, -4)
        dismiss:Show()
        self:Show()
    end
    return popup
end

function SpecialSettings:RenderVisibilityShortcut(content, title, width, right)
    local shortcut = GetYAB().VisibilityShortcut
    if not shortcut or not GUI2.CreateKeyBinding then return 0 end
    local command = shortcut:GetCommand()
    if not command or command == "" then return 0 end
    local range = GUI2:CreateButtonFrame(content, { template = "BackdropTemplate", width = 104, height = 24 })
    GUI2:SkinDropdownButton(range)
    if range.bg then
        range.bg:Hide()
        range:HookScript("OnEnter", function() range.bg:Show() end)
        range:HookScript("OnLeave", function() range.bg:Hide() end)
    end
    range.shortcut = shortcut
    local function CloseScope()
        local popup = SpecialSettings.shortcutPopup
        if popup and popup.owner == range then popup:Hide() end
    end
    range:SetScript("OnClick", function()
        if SpecialSettings:ShortcutLocked() or not range:IsVisible() then return end
        local popup = SpecialSettings.shortcutPopup or SpecialSettings:CreateShortcutPopup()
        SpecialSettings.shortcutPopup = popup
        if popup.owner == range then CloseScope(); return end
        popup:Open(range)
    end)
    local maxKeyWidth = width < 390 and 66 or 100
    local key = GUI2:CreateKeyBinding(content, {
        command = command, title = T("settings.visibility_shortcut.command"), style = "key",
        maxKeyWidth = maxKeyWidth, beforeOpen = CloseScope,
    })
    key:SetPoint("RIGHT", range, "LEFT", -18, 0)
    local label = GUI2:CreateText(key, T("settings.visibility_shortcut.label"), "font.size.md", "color.text.primary")
    label:SetPoint("RIGHT", key, "LEFT", -5, 0)
    local icon = GUI2:CreateTexture(key, { layer = "ARTWORK", texture = GUI2:GetSettingsIcon("keyboard") })
    icon:SetSize(18, 18)
    icon:SetPoint("RIGHT", label, "LEFT", -6, 0)
    local prefix = math.ceil(label:GetStringWidth()) + 29
    key:SetHitRectInsets(-prefix, 0, 0, 0)
    local divider = GUI2:CreateTexture(range, "color.border.default", "ARTWORK")
    divider:SetSize(1, 16)
    divider:SetPoint("RIGHT", range, "LEFT", -9, 0)
    local offset = width < title:GetStringWidth() + prefix + maxKeyWidth + 154 and 28 or 0
    range:SetPoint("TOPRIGHT", content, "TOPRIGHT", -right, -PAGE_TITLE_TOP + 3 - offset)

    function range:RestoreBars()
        if self:IsVisible() and not SpecialSettings:ShortcutLocked() and shortcut:IsHidden() then
            shortcut:Restore()
        end
    end
    local compact = width < 460
    local restore = CreateButton(content, T("settings.visibility_shortcut.compact"), compact and 120 or 274,
        function() range:RestoreBars() end, "default", 24)
    restore:SetPoint("TOP", content, "TOPLEFT", 20 + math.min(width, 630) / 2, -PAGE_HEADER_TOP - offset - 42)
    restore:SetFrameLevel(content:GetFrameLevel() + 10)
    range.restoreButton = restore

    function range:RefreshShortcut()
        local locked = not not SpecialSettings:ShortcutLocked()
        if locked then CloseScope() end
        if self.locked ~= locked then
            self.locked = locked
            self:SetEnabled(not locked)
            key:SetEnabled(not locked)
            restore:SetDisabled(locked)
            self:SetAlpha(locked and 0.55 or 1)
            key:SetAlpha(locked and 0.55 or 1)
        end
        local normal, utility = shortcut:GetBarIds()
        local popup = SpecialSettings.shortcutPopup
        if popup and popup.owner == self and not popup:MatchesScope(normal, utility) then CloseScope() end
        local n = 0
        for _, id in ipairs(normal) do if shortcut:IsSelected(id) then n = n + 1 end end
        for _, id in ipairs(utility) do if shortcut:IsSelected(id) then n = n + 1 end end
        local hidden = shortcut:IsHidden() == true
        if self.selectedCount == n and self.hiddenBars == hidden then return end
        if self.selectedCount ~= n then self.text:SetText(T("settings.visibility_shortcut.scope"):format(n)) end
        self.selectedCount, self.hiddenBars = n, hidden
        restore:SetShown(hidden and not (popup and popup.owner == self))
        if hidden and not compact then
            restore:SetText(T("settings.visibility_shortcut.hidden"):format(n) .. "  ·  " .. T("settings.visibility_shortcut.compact"))
        end
        if popup and popup.owner == self then popup:Layout(hidden, n) end
    end
    local function Listen()
        YUI.Event:OffOwner(range)
        YUI.Event:On("YUI_YACTIONBAR_VISIBILITY_SHORTCUT_CHANGED", "RefreshShortcut", range)
        YUI.Event:On("PLAYER_REGEN_DISABLED", "RefreshShortcut", range)
        YUI.Event:On("PLAYER_REGEN_ENABLED", "RefreshShortcut", range)
        range:RefreshShortcut()
    end
    range:HookScript("OnShow", Listen)
    range:HookScript("OnHide", function()
        YUI.Event:OffOwner(range)
        CloseScope()
        GUI2.Tooltip:Hide(key)
    end)
    if range:IsVisible() then Listen() end
    return offset
end

local function Render(parent)
    parent.gui2ReleaseConfigChildren = true
    local yab = GetYAB()
    local db = GetDB()
    if not yab or not db then
        local text = GUI2:CreateText(parent, T("settings.not_loaded", "YActionBar 尚未加载。"), GUI2.Fonts.size_normal)
        text:SetPoint("TOPLEFT", 20, -20)
        parent:SetHeight(80)
        return
    end

    local controller, yielded = yab.GetYieldController and yab:GetYieldController()
    if not yielded and yab.ConflictGuard and type(yab.ConflictGuard.Check) == "function" then
        local conflict = yab.ConflictGuard:Check()
        if type(conflict) == "table" and conflict.blocked == true
            and conflict.status == "active" then
            controller, yielded = conflict.controller, true
        end
    end
    if yielded then
        CleanupPreviewEditor(true)
        S:RenderConfig(parent, {
            { type = "text", label = S:FormatYieldNotice("actionbar", controller), colorKey = "color.text.primary" },
        })
        return
    end

    db.bars = db.bars or {}
    db.specialBars = db.specialBars or {}
    EnsureSelectedBar(db)

    if not parent.yabPreviewEditorHideHooked and parent.HookScript then
        parent.yabPreviewEditorHideHooked = true
        parent:HookScript("OnHide", function(frame)
            CleanupPreviewEditor()
            frame.yabPreviewEditorNeedsRerender = true
        end)
        parent:HookScript("OnShow", function(frame)
            if frame.gui2Released or not frame.yabPreviewEditorNeedsRerender or frame.yabPreviewEditorRendering then
                return
            end
            frame.yabPreviewEditorNeedsRerender = nil
            frame.yabPreviewEditorRendering = true
            if S.ClearConfig then
                S:ClearConfig(frame)
            end
            Render(frame)
            frame.yabPreviewEditorRendering = nil
        end)
    end
    parent.yabPreviewEditorNeedsRerender = nil

    local content = GUI2:CreateFrame(parent)
    -- 外部刷新会直接替换内容，缓存的模块容器本身不会触发 OnHide。
    content:SetScript("OnHide", function(frame)
        if editorState.previewParent == frame then CleanupPreviewEditor(true) end
    end)
    content:SetPoint("TOPLEFT", 0, 0)
    local viewportWidth = parent:GetWidth() or 820
    if viewportWidth <= 0 then viewportWidth = 820 end
    local contentWidth = math.max(viewportWidth - 28, 360)
    local innerX = 20
    local innerRight = 22
    local innerWidth = math.max(contentWidth - innerX - innerRight, 320)
    content:SetWidth(contentWidth)

    local title = GUI2:CreateText(
        content,
        CelestialSeries
            and CelestialSeries:GetTitle(
                "yactionbar",
                T("product.brand_suffix", "Action Bar")
            )
            or T("settings.title", "Flare Action Bar"),
        "font.size.title",
        "color.text.heading"
    )
    title:SetPoint("TOPLEFT", innerX, -PAGE_TITLE_TOP)

    local function Rerender()
        if content.gui2Released or parent.yabPreviewEditorNeedsRerender or not S.ClearConfig then return end
        if editorState.previewParent == content then CleanupPreviewEditor(true) end
        S:ClearConfig(parent)
        Render(parent)
    end

    local selectorY = -PAGE_HEADER_TOP - SpecialSettings:RenderVisibilityShortcut(content, title, innerWidth, innerRight)
    local selectorWidth = 190
    local _, selectorHeight = RenderBarSelector(content, db, innerX, selectorY, selectorWidth, function()
        Rerender()
    end)

    local configSets = GUI2.Form:CreateButton(content, {
        text = T("settings.config_sets", "方案"),
        width = HEADER_CONFIG_SET_WIDTH,
        height = HEADER_CONTROL_HEIGHT,
        microIcon = "save",
        iconSize = 16,
        contentAlign = "center",
        onClick = function()
            CloseTextSettingsPopover()
            local picker = S.ConfigSetPicker
            if picker and picker.Open then
                picker:Open(parent, {
                    providerId = "yactionbar",
                    ownerFrame = parent,
                    title = CT(
                        "settings.config_sets.title",
                        "配置方案"
                    ) .. " - " .. T("settings.title", "动作条"),
                    onApplied = function(result)
                        local providerResult = result and result.result
                        if providerResult and providerResult.reloadRequired and S.ShowReload then
                            S:ShowReload()
                        end
                    end,
                })
            end
        end,
    })
    configSets:SetPoint("TOPRIGHT", content, "TOPRIGHT", -innerRight, selectorY)
    if S.Search then S.Search:Bind({ searchKey = "settings.config_sets" }, configSets) end

    local previewGap = 2
    local previewY = selectorY - selectorHeight - previewGap
    local previewWidth = math.min(630, math.max(innerWidth, 320))
    local previewX = innerX
    local _, previewHeight = RenderPreviewEditor(content, db, selectedBarId, previewX, previewY, previewWidth, Rerender)

    local body = GUI2:CreateFrame(content)
    body:SetPoint("TOPLEFT", innerX, previewY - previewHeight - 14)
    body:SetWidth(innerWidth)
    local bodyHeight = RenderSettingsBody(body, db, Rerender)
    body:SetHeight(bodyHeight)

    local contentHeight = math.abs(previewY - previewHeight - 14) + bodyHeight + 20
    content:SetHeight(contentHeight)
    parent:SetHeight(contentHeight)
    if S.RefreshCurrentModuleScroll then
        S:RefreshCurrentModuleScroll(false)
    end
end

local function RerenderSettingsModule()
    SpecialSettings:CloseItemVisibilityPopup()
    local yab = GetYAB()
    local moduleId = yab and yab.SETTINGS_ENTRY or "yactionbar.settings"
    local module = S.modulesById and S.modulesById[moduleId]
    if not (module and module.frame and module.frame.IsShown and module.frame:IsShown())
        or module.frame.gui2Released or module.frame.yabPreviewEditorNeedsRerender then
        return false
    end
    if editorState.previewParent then CleanupPreviewEditor(true) end
    if S.ClearConfig then
        S:ClearConfig(module.frame)
    end
    Render(module.frame)
    return true
end

S.YActionBarModule = S.YActionBarModule or {}

function S.YActionBarModule:RegisterTextStyle()
    return RegisterTextStyle()
end
S.YActionBarModule:RegisterTextStyle()

function S.YActionBarModule:HideEffectPreview()
    EffectPreview:Hide()
end

function S.YActionBarModule:RefreshFromConfigSet(_, providerId)
    if providerId ~= "yactionbar" then return false end
    editorState.specialTextEpoch = (editorState.specialTextEpoch or 0) + 1
    return RerenderSettingsModule()
end

function S.YActionBarModule.SelectBar(barId, rerender, group)
    local ok = SelectSettingsBar(GetDB(), barId)
    if ok and (group == "layout" or group == "appearance" or group == "display" or group == "text" or group == "class"
        or group == "items" and SpecialSettings:IsSettingsGroupSupported(selectedBarId, group)) then
        selectedGroup = group
    end
    if ok and rerender then
        RerenderSettingsModule()
    end
    return ok
end

if YUI.Event and YUI.Event.On then
    YUI.Event:On(
        "YUI_CONFIG_SET_ACTIVE_CHANGED",
        "RefreshFromConfigSet",
        S.YActionBarModule,
        {
            moduleId = "settings.yactionbar",
            traceName = "YActionBarSettings:RefreshFromConfigSet",
        }
    )
end

S:RegisterModule("Flare Action Bar", ACTION_BAR_NAV_ICON, Render, {
    id = "yactionbar.settings",
    product = "yactionbar",
    scope = "yactionbar",
    titleKey = "settings.title",
    titleNamespace = "YActionBar",
    navTitleKey = "settings.nav.action_bar",
    navIconCrop = false,
    navIconSize = CelestialSeries and CelestialSeries.NAV_ICON_SIZE or 26,
    navToggle = { moduleId = "yactionbar" },
})

if S.Search then
    S.Search:RegisterRoute("yactionbar.settings", function(group)
        if group == "keybind" and S:IsActionBarKeybindAvailable() then
            S.Search:Bind({ searchKey = "settings.keybind" }, S.Elements.actionBarKeybindBtn)
        elseif group == "global" or group == "layout" or group == "appearance" or group == "display" or group == "text" then
            selectedGroup = group
        end
    end, function(group)
        return group ~= "keybind" or S:IsActionBarKeybindAvailable()
    end)
end
