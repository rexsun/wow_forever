local ADDON_NAME = ...
local YUI = _G.YUI
if not YUI then return end

local YAB = YUI.YActionBar or {}
YUI.YActionBar = YAB
local Client = assert(YAB.Client, "YActionBar client must load before shared runtime")
YAB.SPECIAL_BUTTON_MODE = Client.ownedStanceButtons == true and "owned-stance-template" or "native-reuse"

YAB.PRODUCT_ID = "yactionbar"
YAB.STORAGE_KEY = "YActionBar"
YAB.SETTINGS_ENTRY = "yactionbar.settings"
YAB.VERSION = "0.1.0"

YAB.BAR_ORDER = { "main", "bar2", "bar3", "bar4", "bar5", "bar6", "bar7", "bar8" }
YAB.SPECIAL_BAR_ORDER = { "pet", "stance", "possess", "extraAction", "zoneAbility", "vehicleExit" }
if Client.questItems == true then YAB.SPECIAL_BAR_ORDER[#YAB.SPECIAL_BAR_ORDER + 1] = "questItems" end
if Client.classBars == true then
    local blessingBar
    for _, id in ipairs(YAB.ClassTools and YAB.ClassTools.ids or { "aspects", "totems", "mageTools" }) do
        if id == "paladinBlessings" then blessingBar = id
        else YAB.SPECIAL_BAR_ORDER[#YAB.SPECIAL_BAR_ORDER + 1] = id end
    end
    YAB.SPECIAL_BAR_ORDER[#YAB.SPECIAL_BAR_ORDER + 1] = "classTools"
    if blessingBar then YAB.SPECIAL_BAR_ORDER[#YAB.SPECIAL_BAR_ORDER + 1] = blessingBar end
end
if Client.itemBars == true then
    YAB.SPECIAL_BAR_ORDER[#YAB.SPECIAL_BAR_ORDER + 1] = "equipmentTools"
    YAB.SPECIAL_BAR_ORDER[#YAB.SPECIAL_BAR_ORDER + 1] = "consumables"
end
YAB.SPECIAL_GROUP_ID = "specialActionsGroup"
YAB.SPECIAL_GROUPING_MODE_INDEPENDENT = "independent"
YAB.SPECIAL_GROUPING_MODE_ALL = "all"
YAB.SPECIAL_GROUPING_MODE_ABILITIES = "abilities"

local SPECIAL_GROUPING_MODES = {
    [YAB.SPECIAL_GROUPING_MODE_INDEPENDENT] = true,
    [YAB.SPECIAL_GROUPING_MODE_ALL] = true,
    [YAB.SPECIAL_GROUPING_MODE_ABILITIES] = true,
}

local SPECIAL_GROUP_GROWTH_DIRECTIONS = {
    up = true,
    down = true,
    left = true,
    right = true,
}

local SPECIAL_GROUP_ALIGNMENTS = {
    start = true,
    center = true,
    ["end"] = true,
}

function YAB:NormalizeSpecialGroupingMode(value)
    if SPECIAL_GROUPING_MODES[value] then
        return value
    end
    return self.SPECIAL_GROUPING_MODE_INDEPENDENT
end

function YAB:GetSpecialGroupingMode(db)
    db = db or (self.GetDB and self:GetDB()) or nil
    local grouping = db and db.specialGrouping
    return self:NormalizeSpecialGroupingMode(grouping and grouping.mode)
end

function YAB:NormalizeSpecialGroupGrowthDirection(value)
    return SPECIAL_GROUP_GROWTH_DIRECTIONS[value] and value or "up"
end

function YAB:NormalizeSpecialGroupAlignment(value)
    return SPECIAL_GROUP_ALIGNMENTS[value] and value or "center"
end

function YAB:GetSpecialGroupConfig(db)
    db = db or (self.GetDB and self:GetDB()) or nil
    local grouping = db and db.specialGrouping
    return grouping and grouping.config or nil
end

function YAB:IsSpecialBarGrouped(barId, mode)
    mode = self:NormalizeSpecialGroupingMode(mode)
    if mode == self.SPECIAL_GROUPING_MODE_ALL then
        return barId == "zoneAbility" or barId == "extraAction" or barId == "vehicleExit"
    end
    if mode == self.SPECIAL_GROUPING_MODE_ABILITIES then
        return barId == "zoneAbility" or barId == "extraAction"
    end
    return false
end

local SPECIAL_BAR_RULES = {
    pet = {
        buttonMode = "configurable",
        defaultButtons = 10,
        minButtons = 1,
        maxButtons = 10,
        managedButtons = true,
        compactLayout = false,
        snapshotOverrides = {
            showCounts = false,
            countSize = 12,
            countOffsetX = 0,
            countOffsetY = 0,
            showMacroNames = false,
            macroNameSize = 10,
            macroNameOffsetX = 0,
            macroNameOffsetY = 0,
        },
    },
    stance = {
        buttonMode = "runtime",
        defaultButtons = 10,
        minButtons = 1,
        maxButtons = 10,
        retailCapacity = 10,
        presentationCapacity = 10,
        managedButtons = true,
        compactLayout = true,
        retailSnapshotOverrides = {
            hideEmptySlots = false,
            rangeMode = "none",
            showCounts = false,
            countSize = 12,
            countOffsetX = 0,
            countOffsetY = 0,
            showMacroNames = false,
            macroNameSize = 10,
            macroNameOffsetX = 0,
            macroNameOffsetY = 0,
        },
    },
    possess = {
        buttonMode = "legacy-configurable",
        defaultButtons = 2,
        minButtons = 1,
        maxButtons = 12,
        managedButtons = true,
        keybindable = false,
        compactLayout = true,
    },
    extraAction = {
        buttonMode = "fixed",
        fixedButtons = 1,
        previewButtons = 1,
        keybindable = true,
        snapshotOverrides = {
            hideEmptySlots = false,
            rows = 1,
            spacing = 4,
            alignment = "left",
            showMacroNames = false,
            macroNameSize = 10,
            macroNameOffsetX = 0,
            macroNameOffsetY = 0,
        },
        nonRetailSnapshotOverrides = {
            cooldownTextSize = 0,
        },
    },
    zoneAbility = {
        buttonMode = "external",
        previewButtons = 2,
        keybindable = false,
        snapshotOverrides = {
            buttons = 1,
            hideEmptySlots = false,
            rows = 1,
            alignment = "left",
            rangeMode = "none",
            showHotkeys = false,
            hotkeySize = 12,
            hotkeyOffsetX = 0,
            hotkeyOffsetY = 0,
            showMacroNames = false,
            macroNameSize = 10,
            macroNameOffsetX = 0,
            macroNameOffsetY = 0,
        },
        nonRetailSnapshotOverrides = {
            cooldownTextSize = 0,
            cooldownTextOffsetX = 0,
            cooldownTextOffsetY = 0,
        },
    },
    vehicleExit = {
        buttonMode = "fixed",
        fixedButtons = 1,
        previewButtons = 1,
        keybindable = false,
        snapshotOverrides = {
            hideEmptySlots = false,
            hideSkyriding = false,
            rows = 1,
            spacing = 4,
            alignment = "left",
            iconZoom = 0.08,
            cooldownFade = true,
            cooldownTextSize = 0,
            cooldownTextOffsetX = 0,
            cooldownTextOffsetY = 0,
            rangeMode = "none",
            showHotkeys = false,
            hotkeySize = 12,
            hotkeyOffsetX = 0,
            hotkeyOffsetY = 0,
            showCounts = false,
            countSize = 12,
            countOffsetX = 0,
            countOffsetY = 0,
            showMacroNames = false,
            macroNameSize = 10,
            macroNameOffsetX = 0,
            macroNameOffsetY = 0,
        },
    },
}

local SpecialBars = YAB.SpecialBars or {}
if Client.petEmptySlots ~= true then SPECIAL_BAR_RULES.pet.snapshotOverrides.hideEmptySlots = false end
if Client.classBars == true then
    for _, id in ipairs({ "aspects", "totems" }) do
        SPECIAL_BAR_RULES[id] = {
            buttonMode = "runtime", previewButtons = 6, keybindable = id == "aspects",
            capabilities = { enabled = true, visibility = true, size = true, spacing = true,
                rows = true, alignment = true, flyoutDirection = true, skin = true, iconZoom = true,
                border = true, borderColor = true, background = true, backgroundColor = true,
                shadow = true, shadowColor = true, cooldownFade = true,
                cooldownTextSize = true, cooldownTextOffsetX = true, cooldownTextOffsetY = true,
                showHotkeys = true, hotkeySize = true, hotkeyOffsetX = true, hotkeyOffsetY = true,
                showUnlearned = id == "aspects", showPetUtilities = id == "aspects", aspectOrder = id == "aspects",
                aspectActiveStyle = id == "aspects", ammoThreshold = id == "aspects", classToolsIndependent = true, classToolsInitialized = true,
                classToolsDetached = true },
            snapshotOverrides = { hideEmptySlots = false, rangeMode = "none",
                showCounts = false, showMacroNames = false },
        }
    end
    for _, id in ipairs({ "mageTools", "classTools" }) do
        local capabilities = {}
        for key, value in pairs(SPECIAL_BAR_RULES.totems.capabilities) do capabilities[key] = value end
        capabilities.showCounts, capabilities.countSize = true, true
        capabilities.countColor, capabilities.countOffsetX, capabilities.countOffsetY = true, true, true
        if id == "mageTools" then
            for _, key in ipairs({ "classToolsIndependent", "classToolsInitialized", "classToolsDetached", "mageScroll", "mageIntellect",
                "mageArmor", "mageArmorLeft", "mageArmorMiddle", "mageArmorRight", "mageMissingBuffGlow", "mageManaGemCount",
                "travelTextOffsetX", "travelTextOffsetY" }) do capabilities[key] = true end
        end
        SPECIAL_BAR_RULES[id] = { buttonMode = "runtime", previewButtons = 3, keybindable = false,
            capabilities = capabilities, snapshotOverrides = { hideEmptySlots = false,
                rangeMode = "none", showMacroNames = false } }
    end
    for _, id in ipairs(YAB.ClassTools and YAB.ClassTools.ids or {}) do
        if not SPECIAL_BAR_RULES[id] then
            SPECIAL_BAR_RULES[id] = CopyTable and CopyTable(SPECIAL_BAR_RULES.mageTools) or {
                buttonMode = "runtime", previewButtons = 3, capabilities = {},
                snapshotOverrides = { hideEmptySlots = false, rangeMode = "none", showMacroNames = false },
            }
            if not CopyTable then
                for key, value in pairs(SPECIAL_BAR_RULES.mageTools.capabilities) do SPECIAL_BAR_RULES[id].capabilities[key] = value end
            end
        end
        local rule = SPECIAL_BAR_RULES[id]
        if id ~= "mageTools" then
            for _, key in ipairs({"mageScroll","mageIntellect","mageArmor","mageArmorLeft","mageArmorMiddle","mageArmorRight","mageMissingBuffGlow","mageManaGemCount"}) do
                rule.capabilities[key] = nil
            end
        end
        rule.keybindable = true
        rule.capabilities.classToolOrder, rule.capabilities.classToolDisabled, rule.capabilities.classToolSelected = true, true, true
        if id == "paladinTools" or id == "paladinBlessings" then
            rule.capabilities.teamBlessings = true
            rule.capabilities.teamClassIconOffsetX,rule.capabilities.teamClassIconOffsetY = true,true
        end
        if id == "paladinBlessings" then
            rule.capabilities.buttons, rule.capabilities.classToolDisabled, rule.capabilities.flyoutDirection = false, false, false
        end
        rule.capabilities.teamVisibility = id == "paladinBlessings"
        rule.capabilities.showCounts, rule.capabilities.countSize = true, true
        rule.capabilities.countColor, rule.capabilities.countOffsetX, rule.capabilities.countOffsetY = true, true, true
        rule.snapshotOverrides.showCounts = nil
    end
end
if Client.questItems == true then
    SPECIAL_BAR_RULES.questItems = {
        buttonMode = "runtime", managedButtons = true, compactLayout = false,
        keybindable = false, previewButtons = 3,
        capabilities = { enabled = true, visibility = true, size = true, spacing = true, rows = true,
            alignment = true, skin = true, iconZoom = true, border = true, borderColor = true,
            background = true, backgroundColor = true, shadow = true, shadowColor = true,
            cooldownFade = true, cooldownTextSize = true, cooldownTextOffsetX = true,
            cooldownTextOffsetY = true, showCounts = true, countSize = true,
            countOffsetX = true, countOffsetY = true, flyoutDirection = true, showQuestItems = true, showCampTools = true },
        snapshotOverrides = { hideEmptySlots = false, showHotkeys = false,
            showMacroNames = false, rangeMode = "none" },
    }
end
if Client.itemBars == true then
    for _, id in ipairs({ "equipmentTools", "consumables" }) do
        local consumables = id == "consumables"
        SPECIAL_BAR_RULES[id] = {
            buttonMode = "runtime",
            capabilities = { enabled = true, visibility = true, size = true, spacing = true,
                rows = true, alignment = true, flyoutDirection = true, skin = true, skinId = true,
                skinOptions = true, iconZoom = true,
                border = true, borderColor = true, background = true, backgroundColor = true,
                shadow = true, shadowColor = true, cooldownFade = true, cooldownTextSize = true,
                cooldownTextOffsetX = true, cooldownTextOffsetY = true, showCounts = true,
                countSize = true, countOffsetX = true, countOffsetY = true, showHotkeys = true,
                hotkeySize = true, hotkeyOffsetX = true, hotkeyOffsetY = true,
                itemBarDisabled = true, redLimit = consumables, blueLimit = consumables,
                itemFlyoutSize = true, itemFlyoutLabelSize = not consumables,
                itemReminderFontSize = not consumables,
                itemReminderRaidOnly = not consumables and Client.id == "forever",
                rankOrder = consumables, preferredItems = consumables,
                hideClassEnhancements = consumables and Client.id == "forever",
                showExperienceFoodBadge = consumables and Client.id == "forever",
                keepVisibleOnCooldown = true, keepVisibleInInstance = true },
            snapshotOverrides = { hideEmptySlots = false, showMacroNames = false, rangeMode = "none" },
        }
    end
end
YAB.SpecialBars = SpecialBars
SpecialBars.rules = SPECIAL_BAR_RULES
SpecialBars.itemBarKeys = {
    equipmentTools = { "trinket1", "trinket2", "set" },
    consumables = { "red", "blue", "food", "potion", "elixir", "flask" },
}
SpecialBars.consumableFirstSlots = { red = 1, blue = 3, food = 5, potion = 6, elixir = 7, flask = 8 }
if Client.id == "forever" then
    table.insert(SpecialBars.itemBarKeys.consumables, 3, "drink")
    table.insert(SpecialBars.itemBarKeys.consumables, 3, "bandage")
    table.insert(SpecialBars.itemBarKeys.consumables, "mainHand")
    table.insert(SpecialBars.itemBarKeys.consumables, "offHand")
    SpecialBars.consumableFirstSlots.drink = 9
    SpecialBars.consumableFirstSlots.bandage = 10
    SpecialBars.consumableFirstSlots.mainHand = 11
    SpecialBars.consumableFirstSlots.offHand = 12
end

local ITEM_BAR_DEFAULT_OFF = { set = true, drink = true }

function SpecialBars:IsItemBarButtonDefaultOff(key)
    return ITEM_BAR_DEFAULT_OFF[key] == true
end

function SpecialBars:IsItemBar(barId)
    return self.itemBarKeys[barId] ~= nil
end

function SpecialBars:IsItemBarButtonKey(barId, key)
    local keys = self.itemBarKeys[barId]
    if not keys then return false end
    for _, buttonKey in ipairs(keys) do
        if key == buttonKey then return true end
    end
    return false
end

function SpecialBars:GetItemBarCategoryCount(config, key)
    local disabled = config and config.itemBarDisabled
    if ITEM_BAR_DEFAULT_OFF[key] then return type(disabled) == "table" and disabled[key] == false and 1 or 0 end
    if type(disabled) == "table" and disabled[key] == true then return 0 end
    if key == "red" then return YAB:NormalizeItemBarLimit(config and config.redLimit) end
    if key == "blue" then return YAB:NormalizeItemBarLimit(config and config.blueLimit) end
    return 1
end

function SpecialBars:IsConsumablePreference(key, itemID)
    return (key == "red2" or key == "blue2" or self:IsItemBarButtonKey("consumables", key))
        and type(itemID) == "number" and itemID >= 1 and itemID <= 2147483647 and itemID % 1 == 0
end

function YAB:NormalizeItemBarFlyoutDirection(value)
    return SPECIAL_GROUP_GROWTH_DIRECTIONS[value] and value or "auto"
end

-- 0 保留为跟随值，不把当前主格尺寸或主题字号写入方案。
SpecialBars.itemFlyoutLimits = {
    itemFlyoutSize = { min = 16, max = 64 },
    itemFlyoutLabelSize = { min = 8, max = 24 },
    itemReminderFontSize = { min = 8, max = 24, default = 13 },
}

function SpecialBars:NormalizeItemFlyoutSize(field, value)
    local limit = self.itemFlyoutLimits[field]
    if type(value) == "number" and value >= limit.min and value <= limit.max and value % 1 == 0 then
        return value
    end
    return 0
end

function SpecialBars:NormalizeItemReminderRaidOnly(barId, value)
    local rule = self.rules[barId]
    if rule and rule.capabilities.itemReminderRaidOnly then return value == true end
end

function YAB:NormalizeItemBarLimit(value)
    return tonumber(value) == 2 and 2 or 1
end

local function ClampSpecialButtonCount(value, minimum, maximum, fallback)
    local count = math.floor(tonumber(value) or tonumber(fallback) or minimum or 1)
    if minimum and count < minimum then count = minimum end
    if maximum and count > maximum then count = maximum end
    return count
end

local function GetRuntimeStanceCount(rule, config, snapshot)
    local adapter = YAB.Adapter
    local getForms = adapter and adapter.GetNumShapeshiftForms
    local actual
    if type(getForms) == "function" then
        actual = tonumber(getForms(adapter))
    elseif type(_G.GetNumShapeshiftForms) == "function" then
        actual = tonumber(_G.GetNumShapeshiftForms())
    end
    if actual == nil then
        if Client.ownedStanceButtons == true then
            return rule.retailCapacity or rule.presentationCapacity or rule.defaultButtons
        end
        return ClampSpecialButtonCount(
            snapshot and snapshot.buttons or config and config.buttons,
            rule.minButtons,
            rule.maxButtons,
            rule.defaultButtons
        )
    end

    actual = math.floor(actual)
    if actual < 0 then actual = 0 end
    local capacity = Client.ownedStanceButtons == true
        and (rule.retailCapacity or rule.presentationCapacity or rule.maxButtons)
        or ClampSpecialButtonCount(
            snapshot and snapshot.buttons or config and config.buttons,
            rule.minButtons,
            rule.maxButtons,
            rule.defaultButtons
        )
    if capacity and actual > capacity then actual = capacity end
    return actual
end

function SpecialBars:GetRule(barId)
    return SPECIAL_BAR_RULES[barId]
end

function SpecialBars:IsRuntimeKeybindable(barId)
    local rule = SPECIAL_BAR_RULES[barId]
    if not rule then return true end
    return rule.keybindable ~= false
end

function SpecialBars:GetRuntimeButtonCount(barId, config, snapshot)
    local rule = SPECIAL_BAR_RULES[barId]
    if not rule then return nil end
    if self:IsItemBar(barId) then
        local itemBars = YAB.ItemBars
        return itemBars and itemBars.GetRuntimeButtonCount and itemBars:GetRuntimeButtonCount(barId) or 0
    end
    if barId == "aspects" or barId == "totems" or (YAB.ClassTools and YAB.ClassTools:IsClassBar(barId)) then
        local record = YAB.BarManager and YAB.BarManager.bars[barId]
        local keys = YAB.ClassTools and YAB.ClassTools.buttonKeys[barId]
        return math.max(record and #record.buttons or keys and #keys or 6, 1)
    end
    if barId == "stance" then
        return GetRuntimeStanceCount(rule, config, snapshot)
    end
    if barId == "questItems" then
        local record = YAB.QuestItems and YAB.QuestItems.record
        return math.max(record and #record.buttons or 0, 1)
    end
    if rule.fixedButtons then
        return rule.fixedButtons
    end
    if rule.buttonMode == "external" then
        return nil
    end
    return ClampSpecialButtonCount(
        snapshot and snapshot.buttons or config and config.buttons,
        rule.minButtons,
        rule.maxButtons,
        rule.defaultButtons
    )
end

function SpecialBars:GetPlayerClassToken()
    local unitAPI = YUI.API and YUI.API.Unit
    if unitAPI and type(unitAPI.UnitClass) == "function" then
        local _, token = unitAPI.UnitClass("player")
        if type(token) == "string" then return token end
    end
    if type(UnitClass) == "function" then
        local _, token = UnitClass("player")
        if type(token) == "string" then return token end
    end
    return nil
end

function SpecialBars:GetEditModeButtonCount(barId, config, snapshot)
    local rule = SPECIAL_BAR_RULES[barId]
    if not rule then return nil end
    if self:IsItemBar(barId) then
        return self:GetPreviewButtonCount(barId, config, snapshot)
    end
    if barId == "pet" then
        return rule.maxButtons or rule.defaultButtons or 10
    end
    if barId == "stance" then
        return rule.presentationCapacity or 10
    end
    return self:GetRuntimeButtonCount(barId, config, snapshot)
end

local function ApplySnapshotOverrides(snapshot, overrides)
    for key, value in pairs(overrides or {}) do
        snapshot[key] = value
    end
end

local function ApplyBuiltinText(barId, snapshot)
    if YAB.TextStyle then YAB.TextStyle:ApplySpecialBarBuiltins(barId, snapshot) end
    return snapshot
end

function SpecialBars:NormalizeConfigSnapshot(barId, snapshot, config)
    if type(snapshot) ~= "table" then return snapshot end
    local rule = SPECIAL_BAR_RULES[barId]
    if not rule then return ApplyBuiltinText(barId, snapshot) end

    if self:IsItemBar(barId) then
        ApplySnapshotOverrides(snapshot, rule.snapshotOverrides)
        snapshot.buttons = math.max(self:GetRuntimeButtonCount(barId, config, snapshot), 1)
        snapshot.rows = ClampSpecialButtonCount(config and config.rows or snapshot.rows, 1, 12, 1)
        snapshot.flyoutDirection = YAB:NormalizeItemBarFlyoutDirection(config and config.flyoutDirection)
        snapshot.itemFlyoutSize = self:NormalizeItemFlyoutSize("itemFlyoutSize", config and config.itemFlyoutSize)
        snapshot.itemFlyoutLabelSize = barId == "equipmentTools"
            and self:NormalizeItemFlyoutSize("itemFlyoutLabelSize", config and config.itemFlyoutLabelSize) or nil
        snapshot.itemReminderFontSize = barId == "equipmentTools"
            and self:NormalizeItemFlyoutSize("itemReminderFontSize", config and config.itemReminderFontSize) or nil
        snapshot.itemReminderRaidOnly = self:NormalizeItemReminderRaidOnly(barId, config and config.itemReminderRaidOnly)
        if barId == "consumables" then
            snapshot.redLimit = YAB:NormalizeItemBarLimit(config and config.redLimit)
            snapshot.blueLimit = YAB:NormalizeItemBarLimit(config and config.blueLimit)
        end
        return ApplyBuiltinText(barId, snapshot)
    end

    if barId == "pet" or rule.fixedButtons or Client.deterministicSpecialBars == true then
        local buttonCount = barId == "stance" and Client.ownedStanceButtons == true
            and (rule.retailCapacity or rule.presentationCapacity or rule.defaultButtons)
            or self:GetRuntimeButtonCount(barId, config, snapshot)
        if buttonCount then snapshot.buttons = buttonCount end
    end
    ApplySnapshotOverrides(snapshot, rule.snapshotOverrides)
    if Client.deterministicSpecialBars == true then
        ApplySnapshotOverrides(snapshot, rule.retailSnapshotOverrides)
    else
        ApplySnapshotOverrides(snapshot, rule.nonRetailSnapshotOverrides)
    end
    if barId == "aspects" or barId == "totems" or barId == "classTools" or barId == "questItems" or (YAB.ClassTools and YAB.ClassTools:IsClassBar(barId)) then
        snapshot.rows = ClampSpecialButtonCount(config and config.rows or snapshot.rows, 1, barId == "paladinBlessings" and 10 or 12, 1)
        local direction = config and config.flyoutDirection
        snapshot.flyoutDirection = (direction == "down" or direction == "left" or direction == "right") and direction or "up"
    end
    if barId == "mageTools" or barId == "classTools" then
        snapshot.travelTextOffsetX = math.max(-64, math.min(64, tonumber(config and config.travelTextOffsetX) or (barId == "mageTools" and 2 or 0)))
        snapshot.travelTextOffsetY = math.max(-64, math.min(64, tonumber(config and config.travelTextOffsetY) or 0))
    end
    if barId == "aspects" and YAB.ClassTools then
        snapshot.ammoThreshold = YAB.ClassTools:GetAmmoThreshold(config)
    end
    if barId ~= "aspects" and barId ~= "totems" and barId ~= "questItems" and barId ~= "classTools" and not (YAB.ClassTools and YAB.ClassTools:IsClassBar(barId))
        and (barId == "pet" or Client.deterministicSpecialBars == true) and snapshot.buttons then
        local rowValue = snapshot.rows
        if barId == "pet" or (barId == "stance" and Client.ownedStanceButtons == true) then
            rowValue = config and config.rows or rowValue
        end
        snapshot.rows = ClampSpecialButtonCount(rowValue, 1, snapshot.buttons, 1)
    end
    return ApplyBuiltinText(barId, snapshot)
end

function SpecialBars:GetPreviewButtonCount(barId, config, snapshot)
    if barId == "classTools" then
        return self:GetPreviewButtonCount(YAB.ClassTools:GetPreviewBarId(barId), YAB.ClassTools:GetPreviewConfig(barId), snapshot)
    end
    if barId == "mageTools" then return #YAB.MageTools:GetButtonKeys(config or {}) end
    if YAB.UtilityTools and YAB.ClassTools:IsClassBar(barId) then return YAB.UtilityTools:GetPreviewButtonCount(barId, config or {}) end
    config = config or {}
    local rule = SPECIAL_BAR_RULES[barId]
    if not rule then return nil end
    if self:IsItemBar(barId) then
        local itemBars = YAB.ItemBars
        local count = itemBars and itemBars.GetPreviewButtonCount and itemBars:GetPreviewButtonCount(barId, config)
        if count ~= nil then return count end
        local total = 0
        for _, key in ipairs(self.itemBarKeys[barId]) do
            total = total + self:GetItemBarCategoryCount(config, key)
        end
        return total
    end
    if barId == "pet" then
        return self:GetRuntimeButtonCount(barId, config, snapshot)
    end
    if barId == "questItems" then
        return (config.showQuestItems ~= false and 3 or 0) + (config.showCampTools ~= false and 5 or 0)
    end
    if barId == "totems" then return self:GetRuntimeButtonCount(barId, config, snapshot) end
    if barId == "aspects" and YAB.ClassBars then
        local record = YAB.BarManager and YAB.BarManager.bars[barId]
        if record then return math.max(#record.buttons + (record.petUtilityToggle and config.showPetUtilities ~= false and 1 or 0), 1) end
        local _, _, count = YAB.ClassBars:GetAspectPreview(math.huge, config or {})
        return math.max(count + (config.showPetUtilities ~= false and 1 or 0), 1)
    end
    return rule.previewButtons
end

local function CopyValue(value)
    if type(value) ~= "table" then
        return value
    end
    local result = {}
    for key, item in pairs(value) do
        result[key] = CopyValue(item)
    end
    return result
end

local function FillDefaults(target, defaults)
    if type(target) ~= "table" or type(defaults) ~= "table" then
        return target
    end
    for key, value in pairs(defaults) do
        if target[key] == nil then
            target[key] = CopyValue(value)
        elseif type(target[key]) == "table" and type(value) == "table" then
            FillDefaults(target[key], value)
        end
    end
    return target
end

local function ApplyOverrides(target, overrides)
    if type(target) ~= "table" or type(overrides) ~= "table" then
        return target
    end
    for key, value in pairs(overrides) do
        if type(value) == "table" and type(target[key]) == "table" then
            ApplyOverrides(target[key], value)
        else
            target[key] = CopyValue(value)
        end
    end
    return target
end

local TEXT_DEFAULTS = {
    hotkeyOffsetX = 0,
    hotkeyOffsetY = 0,
    countOffsetX = 0,
    countOffsetY = 0,
    macroNameOffsetX = 0,
    macroNameOffsetY = 0,
    cooldownTextOffsetX = 0,
    cooldownTextOffsetY = 0,
    cooldownTextSize = 12,
}

local PROFESSION_QUALITY_BASELINE_DEFAULTS = {
    showProfessionQuality = true,
    professionQualitySize = 16,
    professionQualityOffsetX = 0,
    professionQualityOffsetY = 0,
}

local PROFESSION_QUALITY_DEFAULTS = {
    showProfessionQuality = true,
    professionQualitySize = 21,
    professionQualityOffsetX = 0,
    professionQualityOffsetY = 0,
}

local function FillTextDefaults(config)
    if type(config) ~= "table" then return end
    FillDefaults(config, TEXT_DEFAULTS)
end

YAB.Defaults = {
    enabled = YUI.GetAddonProductId
        and YUI:GetAddonProductId(ADDON_NAME, "suite") == YAB.PRODUCT_ID or false,
    nativeMode = false,
    activeRecipe = "default",
    runtime = {
        blocked = false,
        blockedReason = nil,
        degraded = {},
        reloadRequired = false,
        reloadRequiredReason = nil,
        deferredOperation = nil,
        deferredMode = nil,
        nativeSuppressionMode = "none",
        takeoverMode = "strong",
        specialButtonMode = YAB.SPECIAL_BUTTON_MODE,
    },
    bars = {
        main = {
            enabled = true,
            kind = "action",
            label = "动作条 1",
            page = 1,
            paging = true,
            buttons = 12,
            rows = 1,
            size = 36,
            spacing = 4,
            alignment = "left",
            alpha = 1,
            visibility = "always",
            hideEmptySlots = false,
            hideSkyriding = false,
            skin = "square",
            iconZoom = 0.08,
            border = "thin",
            borderColor = { 0, 0, 0, 1 },
            background = "black",
            cooldownFade = true,
            rangeMode = "red",
            showHotkeys = true,
            hotkeySize = 12,
            showCounts = true,
            countSize = 12,
            showMacroNames = true,
            macroNameSize = 10,
            layout = { point = "BOTTOM", relativePoint = "BOTTOM", x = 0, y = 38 },
        },
        bar2 = {
            enabled = true,
            kind = "action",
            label = "动作条 2",
            page = 6,
            paging = false,
            buttons = 12,
            rows = 1,
            size = 34,
            spacing = 4,
            alignment = "left",
            alpha = 1,
            visibility = "always",
            hideEmptySlots = false,
            hideSkyriding = false,
            skin = "square",
            iconZoom = 0.08,
            border = "thin",
            borderColor = { 0, 0, 0, 1 },
            background = "black",
            cooldownFade = true,
            rangeMode = "red",
            showHotkeys = true,
            hotkeySize = 12,
            showCounts = true,
            countSize = 12,
            showMacroNames = true,
            macroNameSize = 10,
            layout = { point = "BOTTOM", relativePoint = "BOTTOM", x = 0, y = 80 },
        },
        bar3 = {
            enabled = true,
            kind = "action",
            label = "动作条 3",
            page = 5,
            paging = false,
            buttons = 12,
            rows = 1,
            size = 34,
            spacing = 4,
            alignment = "left",
            alpha = 1,
            visibility = "always",
            hideEmptySlots = false,
            hideSkyriding = false,
            skin = "square",
            iconZoom = 0.08,
            border = "thin",
            borderColor = { 0, 0, 0, 1 },
            background = "black",
            cooldownFade = true,
            rangeMode = "red",
            showHotkeys = true,
            hotkeySize = 12,
            showCounts = true,
            countSize = 12,
            showMacroNames = true,
            macroNameSize = 10,
            layout = { point = "BOTTOM", relativePoint = "BOTTOM", x = 0, y = 122 },
        },
        bar4 = {
            enabled = false,
            kind = "action",
            label = "动作条 4",
            page = 3,
            paging = false,
            buttons = 12,
            rows = 12,
            size = 34,
            spacing = 4,
            alignment = "left",
            alpha = 1,
            visibility = "always",
            hideEmptySlots = false,
            hideSkyriding = false,
            skin = "square",
            iconZoom = 0.08,
            border = "thin",
            borderColor = { 0, 0, 0, 1 },
            background = "black",
            cooldownFade = true,
            rangeMode = "red",
            showHotkeys = true,
            hotkeySize = 12,
            showCounts = true,
            countSize = 12,
            showMacroNames = true,
            macroNameSize = 10,
            layout = { point = "RIGHT", relativePoint = "RIGHT", x = -42, y = 0 },
        },
        bar5 = {
            enabled = false,
            kind = "action",
            label = "动作条 5",
            page = 4,
            paging = false,
            buttons = 12,
            rows = 12,
            size = 34,
            spacing = 4,
            alignment = "left",
            alpha = 1,
            visibility = "always",
            hideEmptySlots = false,
            hideSkyriding = false,
            skin = "square",
            iconZoom = 0.08,
            border = "thin",
            borderColor = { 0, 0, 0, 1 },
            background = "black",
            cooldownFade = true,
            rangeMode = "red",
            showHotkeys = true,
            hotkeySize = 12,
            showCounts = true,
            countSize = 12,
            showMacroNames = true,
            macroNameSize = 10,
            layout = { point = "RIGHT", relativePoint = "RIGHT", x = -82, y = 0 },
        },
        bar6 = {
            enabled = false,
            kind = "action",
            label = "动作条 6",
            page = 13,
            paging = false,
            buttons = 12,
            rows = 12,
            size = 34,
            spacing = 4,
            alignment = "left",
            alpha = 1,
            visibility = "always",
            hideEmptySlots = false,
            hideSkyriding = false,
            skin = "square",
            iconZoom = 0.08,
            border = "thin",
            borderColor = { 0, 0, 0, 1 },
            background = "black",
            cooldownFade = true,
            rangeMode = "red",
            showHotkeys = true,
            hotkeySize = 12,
            showCounts = true,
            countSize = 12,
            showMacroNames = true,
            macroNameSize = 10,
            layout = { point = "RIGHT", relativePoint = "RIGHT", x = -122, y = 0 },
        },
        bar7 = {
            enabled = false,
            kind = "action",
            label = "动作条 7",
            page = 14,
            paging = false,
            buttons = 12,
            rows = 12,
            size = 34,
            spacing = 4,
            alignment = "left",
            alpha = 1,
            visibility = "always",
            hideEmptySlots = false,
            hideSkyriding = false,
            skin = "square",
            iconZoom = 0.08,
            border = "thin",
            borderColor = { 0, 0, 0, 1 },
            background = "black",
            cooldownFade = true,
            rangeMode = "red",
            showHotkeys = true,
            hotkeySize = 12,
            showCounts = true,
            countSize = 12,
            showMacroNames = true,
            macroNameSize = 10,
            layout = { point = "RIGHT", relativePoint = "RIGHT", x = -162, y = 0 },
        },
        bar8 = {
            enabled = false,
            kind = "action",
            label = "动作条 8",
            page = 15,
            paging = false,
            buttons = 12,
            rows = 12,
            size = 34,
            spacing = 4,
            alignment = "left",
            alpha = 1,
            visibility = "always",
            hideEmptySlots = false,
            hideSkyriding = false,
            skin = "square",
            iconZoom = 0.08,
            border = "thin",
            borderColor = { 0, 0, 0, 1 },
            background = "black",
            cooldownFade = true,
            rangeMode = "red",
            showHotkeys = true,
            hotkeySize = 12,
            showCounts = true,
            countSize = 12,
            showMacroNames = true,
            macroNameSize = 10,
            layout = { point = "RIGHT", relativePoint = "RIGHT", x = -202, y = 0 },
        },
    },
    specialBars = {
        pet = {
            enabled = true,
            label = "宠物条",
            buttons = 10,
            rows = 1,
            size = 30,
            spacing = 4,
            alignment = "left",
            visibility = "always",
            hideEmptySlots = false,
            hideSkyriding = false,
            skin = "square",
            iconZoom = 0.08,
            border = "thin",
            borderColor = { 0, 0, 0, 1 },
            background = "black",
            cooldownFade = true,
            rangeMode = "red",
            showHotkeys = true,
            hotkeySize = 12,
            showCounts = true,
            countSize = 12,
            showMacroNames = true,
            macroNameSize = 10,
            layout = { point = "BOTTOM", relativePoint = "BOTTOM", x = 0, y = 164 },
        },
        stance = {
            enabled = true,
            label = "姿态/形态条",
            buttons = 10,
            rows = 1,
            size = 30,
            spacing = 4,
            alignment = "center",
            visibility = "always",
            hideEmptySlots = false,
            hideSkyriding = false,
            skin = "square",
            iconZoom = 0.08,
            border = "thin",
            borderColor = { 0, 0, 0, 1 },
            background = "black",
            cooldownFade = true,
            rangeMode = "red",
            showHotkeys = true,
            hotkeySize = 12,
            showCounts = true,
            countSize = 12,
            showMacroNames = true,
            macroNameSize = 10,
            layout = { point = "BOTTOM", relativePoint = "BOTTOM", x = 0, y = 198 },
        },
        possess = {
            enabled = true,
            label = "控制条",
            buttons = 2,
            rows = 1,
            size = 30,
            spacing = 4,
            alignment = "left",
            visibility = "always",
            hideEmptySlots = false,
            hideSkyriding = false,
            skin = "square",
            iconZoom = 0.08,
            border = "thin",
            borderColor = { 0, 0, 0, 1 },
            background = "black",
            cooldownFade = true,
            rangeMode = "red",
            showHotkeys = true,
            hotkeySize = 12,
            showCounts = true,
            countSize = 12,
            showMacroNames = true,
            macroNameSize = 10,
            layout = { point = "BOTTOM", relativePoint = "BOTTOM", x = 0, y = 232 },
        },
        extraAction = {
            enabled = true,
            label = "额外动作",
            buttons = 1,
            rows = 1,
            size = 52,
            spacing = 4,
            alignment = "left",
            visibility = "always",
            hideEmptySlots = false,
            hideSkyriding = false,
            skin = "blizzard",
            iconZoom = 0.08,
            border = "thin",
            borderColor = { 0, 0, 0, 1 },
            background = "black",
            cooldownFade = true,
            rangeMode = "red",
            showHotkeys = true,
            hotkeySize = 12,
            showCounts = true,
            countSize = 12,
            showMacroNames = true,
            macroNameSize = 10,
            layout = { point = "CENTER", relativePoint = "CENTER", x = 0, y = -180 },
        },
        zoneAbility = {
            enabled = true,
            label = "区域能力",
            buttons = 1,
            rows = 1,
            size = 52,
            spacing = 4,
            alignment = "left",
            visibility = "always",
            hideEmptySlots = false,
            hideSkyriding = false,
            skin = "square",
            iconZoom = 0.08,
            border = "thin",
            borderColor = { 0, 0, 0, 1 },
            background = "black",
            cooldownFade = true,
            rangeMode = "red",
            showHotkeys = true,
            hotkeySize = 12,
            showCounts = true,
            countSize = 12,
            showMacroNames = true,
            macroNameSize = 10,
            layout = { point = "CENTER", relativePoint = "CENTER", x = 64, y = -180 },
        },
        vehicleExit = {
            enabled = true,
            label = "离开载具",
            buttons = 1,
            rows = 1,
            size = 32,
            spacing = 4,
            alignment = "left",
            visibility = "always",
            hideEmptySlots = false,
            hideSkyriding = false,
            skin = "square",
            iconZoom = 0.08,
            border = "thin",
            borderColor = { 0, 0, 0, 1 },
            background = "black",
            cooldownFade = true,
            rangeMode = "red",
            showHotkeys = true,
            hotkeySize = 12,
            showCounts = true,
            countSize = 12,
            showMacroNames = true,
            macroNameSize = 10,
            layout = { point = "CENTER", relativePoint = "CENTER", x = -64, y = -180 },
        },
    },
    appearance = {
        skin = "default",
        buttonSize = 36,
        spacing = 4,
        iconZoom = 0.08,
        pressedEffect = "darken",
        assistedHighlight = true,
        showHotkeys = true,
        showCounts = true,
        showMacroNames = true,
        showAuraTimers = false,
        outOfCombatAlpha = 1,
        nativeMode = false,
    },
    interaction = {
        tooltipMode = "always",
        autoAddSpells = Client.rankUpgrade == true and true or nil,
        autoRankUpgrade = Client.rankUpgrade == true and true or nil,
    },
    specialGrouping = {
        mode = "independent",
        config = {
            enabled = true,
            label = "特殊动作条组",
            size = 52,
            spacing = 4,
            growthDirection = "up",
            groupAlignment = "center",
            visibility = "always",
            hideEmptySlots = false,
            hideSkyriding = false,
            skin = "square",
            iconZoom = 0.08,
            border = "thin",
            borderColor = { 0, 0, 0, 1 },
            background = "black",
            cooldownFade = true,
            rangeMode = "red",
            showHotkeys = true,
            hotkeySize = 12,
            showCounts = true,
            countSize = 12,
            showMacroNames = true,
            macroNameSize = 10,
        },
    },
    recipes = {
        lastApplied = nil,
        previewing = nil,
        snapshot = nil,
    },
    keybinds = {
        enabled = true,
        bindings = {},
        pending = {},
    },
    conflict = {
        last = nil,
    },
    debug = {
        enabled = false,
        verbose = false,
    },
}

-- This preference belongs to the account, outside profiles and action bar presets.
if Client.prowlPaging then
    function YAB:IsProwlPagingEnabled()
        local global = YUI.DB and YUI.DB.GetGlobal and YUI.DB:GetGlobal(self.PRODUCT_ID)
        return global ~= nil and global.yactionbarProwlPaging == true
    end

    function YAB:SetProwlPagingEnabled(enabled)
        local global = YUI.DB and YUI.DB.GetGlobal and YUI.DB:GetGlobal(self.PRODUCT_ID)
        if not global or (global.yactionbarProwlPaging == true) == enabled then return end
        global.yactionbarProwlPaging = enabled == true or nil
        if self.Adapter:UsesFormAuraPaging() then self.BarManager:RefreshMainPaging() end
    end
end

for _, config in pairs(YAB.Defaults.bars or {}) do
    FillTextDefaults(config)
    FillDefaults(config, PROFESSION_QUALITY_BASELINE_DEFAULTS)
end
for _, config in pairs(YAB.Defaults.specialBars or {}) do
    FillTextDefaults(config)
end
FillTextDefaults(YAB.Defaults.specialGrouping and YAB.Defaults.specialGrouping.config)

-- ConfigSets schema 2 stores sparse deltas against the original baseline. Keep
-- that source immutable while the runtime defaults move to the YUI preset.
YAB.ConfigSetBaselineDefaultsV1 = CopyValue(YAB.Defaults)

-- Optional Forever bar is outside the immutable ConfigSets V1 baseline.
if Client.questItems == true then
    local config = CopyValue(YAB.Defaults.specialBars.zoneAbility)
    ApplyOverrides(config, { label = "任务与营火", size = 40, spacing = 4, flyoutDirection = "up", showQuestItems = true, showCampTools = true,
        skin = "roundedSquare", showHotkeys = false, showMacroNames = false,
        rangeMode = "none", layout = { point = "BOTTOM", relativePoint = "BOTTOM", x = 0, y = 200 } })
    YAB.Defaults.specialBars.questItems = config
end
if Client.itemBars == true then
    for _, id in ipairs({ "equipmentTools", "consumables" }) do
        local config = CopyValue(YAB.Defaults.specialBars.zoneAbility)
        local consumables = id == "consumables"
        ApplyOverrides(config, {
            enabled = false,
            label = consumables and "消耗品" or "饰品与装备管理",
            size = YAB.Defaults.appearance.buttonSize,
            flyoutDirection = "auto",
            itemFlyoutSize = 0,
            itemFlyoutLabelSize = not consumables and 0 or nil,
            itemReminderFontSize = not consumables and 0 or nil,
            keepVisibleOnCooldown = true,
            keepVisibleInInstance = true,
            skin = "roundedSquare",
            showMacroNames = false,
            rangeMode = "none",
            layout = { point = "BOTTOM", relativePoint = "BOTTOM", x = 0, y = consumables and 148 or 108 },
        })
        config.buttons = nil
        config.itemBarDisabled = consumables and {} or { set = true }
        if consumables then
            config.redLimit = 1
            config.blueLimit = 1
            config.rankOrder = {}
            config.preferredItems = {}
            if Client.id == "forever" then
                config.itemBarDisabled.drink = true
                config.hideClassEnhancements = true
                config.showExperienceFoodBadge = true
            end
        elseif Client.id == "forever" then
            config.itemReminderRaidOnly = false
        end
        YAB.Defaults.specialBars[id] = config
    end
end

local BUTTON_APPEARANCE_DEFAULTS = {
    shadow = true,
    backgroundColor = { 34 / 255, 34 / 255, 34 / 255, 0.72 },
}
for _, config in pairs(YAB.Defaults.bars or {}) do
    FillDefaults(config, BUTTON_APPEARANCE_DEFAULTS)
    config.chargeRecoveryDisplay = "hideSwipeOnly"
end
for _, config in pairs(YAB.Defaults.specialBars or {}) do
    FillDefaults(config, BUTTON_APPEARANCE_DEFAULTS)
end
FillDefaults(YAB.Defaults.specialGrouping and YAB.Defaults.specialGrouping.config, BUTTON_APPEARANCE_DEFAULTS)
for _, id in ipairs({ "extraAction", "zoneAbility" }) do
    YAB.Defaults.specialBars[id].chargeRecoveryDisplay = "hideSwipeOnly"
end
YAB.Defaults.specialGrouping.config.chargeRecoveryDisplay = "hideSwipeOnly"

for _, config in pairs(YAB.Defaults.bars or {}) do
    ApplyOverrides(config, PROFESSION_QUALITY_DEFAULTS)
end

ApplyOverrides(YAB.Defaults, {
    -- 空范围跟随已启用的普通动作条，按键和临时隐藏状态不属于配置方案。
    interaction = { formPagingSpecs = {}, visibilityShortcutBars = {} },
    appearance = {
        assistedHighlight = false,
        showActionState = true,
    },
    bars = {
        main = {
            spacing = 0,
            countSize = 16,
            countOffsetX = 3,
            countOffsetY = -3,
            macroNameSize = 12,
        },
        bar2 = {
            size = 36,
            spacing = 0,
            countSize = 16,
            countOffsetX = 3,
            countOffsetY = -3,
            macroNameSize = 12,
        },
        bar3 = {
            size = 36,
            spacing = 0,
            countSize = 16,
            countOffsetX = 3,
            countOffsetY = -3,
            macroNameSize = 12,
        },
        bar4 = {
            enabled = true,
            rows = 3,
            size = 32,
            spacing = 0,
            visibility = "mouseover",
            countSize = 14,
            countOffsetX = 4,
            countOffsetY = -4,
            macroNameSize = 12,
        },
        bar5 = {
            enabled = true,
            rows = 3,
            size = 32,
            spacing = 0,
            visibility = "mouseover",
            countSize = 14,
            countOffsetX = 4,
            countOffsetY = -4,
            macroNameSize = 12,
        },
    },
    specialBars = {
        pet = {
            size = 25,
            spacing = 0,
        },
        stance = {
            spacing = 0,
            skin = "flatSquare",
        },
        extraAction = {
            size = 48,
            skin = "roundedSquare",
        },
        zoneAbility = {
            size = 48,
            skin = "roundedSquare",
        },
        vehicleExit = {
            size = 48,
        },
    },
    specialGrouping = {
        mode = "all",
        config = {
            spacing = 0,
            groupAlignment = "start",
            skin = "roundedSquare",
        },
    },
})

local function YUIDefaultPlacement(point, relative, relativePoint, x, y, fallbackX, fallbackY)
    return {
        version = 2,
        anchor = {
            point = point,
            relative = relative,
            relativePoint = relativePoint,
        },
        offset = { x = x, y = y },
        fallback = {
            version = 2,
            anchor = {
                point = "BOTTOM",
                relative = "UIParent",
                relativePoint = "BOTTOM",
            },
            offset = { x = fallbackX, y = fallbackY },
        },
    }
end

YAB.DefaultPlacements = {
    ["yactionbar.main"] = YUIDefaultPlacement(
        "BOTTOM", "UIParent", "BOTTOM", 0, 3, -11, 38
    ),
    ["yactionbar.bar2"] = YUIDefaultPlacement(
        "BOTTOM", "YUI_YActionBar_Mover_main", "TOP", 0, 1, 0, 40
    ),
    ["yactionbar.bar3"] = YUIDefaultPlacement(
        "BOTTOM", "YUI_YActionBar_Mover_bar2", "TOP", 0, 1, 0, 77
    ),
    ["yactionbar.bar4"] = YUIDefaultPlacement(
        "BOTTOMRIGHT", "YUI_YActionBar_Mover_main", "BOTTOMLEFT", -5, 1, -285, 4
    ),
    ["yactionbar.bar5"] = YUIDefaultPlacement(
        "BOTTOMLEFT", "YUI_YActionBar_Mover_main", "BOTTOMRIGHT", 5, 1, 285, 4
    ),
    ["yactionbar.pet"] = YUIDefaultPlacement(
        "BOTTOMLEFT", "YUI_YActionBar_Mover_bar3", "TOPLEFT", 0, 33, -66, 146
    ),
    ["yactionbar.stance"] = YUIDefaultPlacement(
        "BOTTOMLEFT", "YUI_YActionBar_Mover_bar3", "TOPLEFT", 0, 2, -201, 115
    ),
    ["yactionbar.extraAction"] = YUIDefaultPlacement(
        "BOTTOM", "YUI_YActionBar_Mover_zoneAbility", "TOP", 0, 0, 190, 165
    ),
    ["yactionbar.zoneAbility"] = YUIDefaultPlacement(
        "BOTTOMLEFT", "YUI_YActionBar_Mover_main", "TOPRIGHT", 0, 150, 242, 189
    ),
    ["yactionbar.vehicleExit"] = YUIDefaultPlacement(
        "BOTTOM", "YUI_YActionBar_Mover_extraAction", "TOP", 0, 0, 190, 217
    ),
    ["yactionbar.specialActionsGroup"] = YUIDefaultPlacement(
        "BOTTOMRIGHT", "YUI_YActionBar_Mover_main", "TOPRIGHT", 0, 74, 190, 113
    ),
}
if Client.questItems == true then
    YAB.DefaultPlacements["yactionbar.questItems"] = YUIDefaultPlacement(
        "BOTTOM", "UIParent", "BOTTOM", 0, 200, 0, 200
    )
end

local function UpgradeVisibilityConfig(config)
    if config and type(config.visibility) ~= "table" and YUI.Visibility then
        config.visibility = YUI.Visibility:MigrateActionBar(config.visibility, config.hideSkyriding)
        config.hideSkyriding = false
    end
end

-- Preserve the frozen v1 baseline above; runtime defaults use the current schema.
for _, config in pairs(YAB.Defaults.bars or {}) do UpgradeVisibilityConfig(config) end
for _, config in pairs(YAB.Defaults.specialBars or {}) do UpgradeVisibilityConfig(config) end
UpgradeVisibilityConfig(YAB.Defaults.specialGrouping and YAB.Defaults.specialGrouping.config)

function YAB:CopyValue(value)
    return CopyValue(value)
end

function YAB:MergeDefaults(db)
    if type(db) ~= "table" then
        return db
    end
    if self.ClassTools then self.ClassTools:InitializeDB(db) end
    if self.MageTools then self.MageTools:InitializeDB(db) end
    if type(db.interaction) ~= "table" then db.interaction = {} end
    FillDefaults(db, self.Defaults)
    local mask = db.interaction.visibilityShortcutBars
    if self.ConfigSets and self.ConfigSets.NormalizeVisibilityShortcutBars
        and (type(mask) ~= "table" or next(mask) ~= nil) then
        db.interaction.visibilityShortcutBars = self.ConfigSets:NormalizeVisibilityShortcutBars(mask)
    end
    if Client.itemBars == true then
        for _, id in ipairs({ "equipmentTools", "consumables" }) do
            local config = db.specialBars[id]
            if type(config) ~= "table" then
                config = CopyValue(self.Defaults.specialBars[id])
                db.specialBars[id] = config
            end
            config.flyoutDirection = self:NormalizeItemBarFlyoutDirection(config.flyoutDirection)
            config.itemFlyoutSize = SpecialBars:NormalizeItemFlyoutSize("itemFlyoutSize", config.itemFlyoutSize)
            config.itemFlyoutLabelSize = id == "equipmentTools"
                and SpecialBars:NormalizeItemFlyoutSize("itemFlyoutLabelSize", config.itemFlyoutLabelSize) or nil
            config.itemReminderFontSize = id == "equipmentTools"
                and SpecialBars:NormalizeItemFlyoutSize("itemReminderFontSize", config.itemReminderFontSize) or nil
            config.itemReminderRaidOnly = SpecialBars:NormalizeItemReminderRaidOnly(id, config.itemReminderRaidOnly)
            config.keepVisibleOnCooldown = config.keepVisibleOnCooldown ~= false
            config.keepVisibleInInstance = config.keepVisibleInInstance ~= false
            if type(config.itemBarDisabled) ~= "table" then config.itemBarDisabled = {} end
            for key, value in pairs(config.itemBarDisabled) do
                if (value ~= true and (value ~= false or not ITEM_BAR_DEFAULT_OFF[key]))
                    or not SpecialBars:IsItemBarButtonKey(id, key) then
                    config.itemBarDisabled[key] = nil
                end
            end
            FillDefaults(config.itemBarDisabled, self.Defaults.specialBars[id].itemBarDisabled)
            if id == "consumables" then
                config.redLimit = self:NormalizeItemBarLimit(config.redLimit)
                config.blueLimit = self:NormalizeItemBarLimit(config.blueLimit)
                if Client.id == "forever" and type(config.hideClassEnhancements) ~= "boolean" then
                    config.hideClassEnhancements = true
                end
                if Client.id == "forever" and type(config.showExperienceFoodBadge) ~= "boolean" then
                    config.showExperienceFoodBadge = true
                end
                if type(config.rankOrder) ~= "table" then config.rankOrder = {} end
                if type(config.preferredItems) ~= "table" then config.preferredItems = {} end
                for key, itemID in pairs(config.preferredItems) do
                    if not SpecialBars:IsConsumablePreference(key, itemID) then config.preferredItems[key] = nil end
                end
            end
        end
        if self.ConfigSets and self.ConfigSets.NormalizeItemBarProfile then self.ConfigSets:NormalizeItemBarProfile(db, true) end
    end
    if self.ClassTools then self.ClassTools:Invalidate() end
    if YUI.Visibility then
        for _, config in pairs(db.bars or {}) do UpgradeVisibilityConfig(config) end
        for _, config in pairs(db.specialBars or {}) do UpgradeVisibilityConfig(config) end
        UpgradeVisibilityConfig(db.specialGrouping and db.specialGrouping.config)
    end
    db.specialGrouping = db.specialGrouping or {}
    db.specialGrouping.mode = self:NormalizeSpecialGroupingMode(db.specialGrouping.mode)
    db.specialGrouping.config = db.specialGrouping.config or {}
    db.specialGrouping.config.enabled = true
    db.specialGrouping.config.growthDirection = self:NormalizeSpecialGroupGrowthDirection(db.specialGrouping.config.growthDirection)
    db.specialGrouping.config.groupAlignment = self:NormalizeSpecialGroupAlignment(db.specialGrouping.config.groupAlignment)
    return db
end

-- Optional client bars are outside the frozen ConfigSets V1 baseline.
if Client.classBars == true then
    local classDefaults = {}
    for _, id in ipairs(YAB.ClassTools and YAB.ClassTools.ids or { "aspects", "totems", "mageTools" }) do classDefaults[#classDefaults + 1] = id end
    classDefaults[#classDefaults + 1] = "classTools"
    for _, id in ipairs(classDefaults) do
        local config = CopyValue(YAB.Defaults.specialBars.pet)
        config.enabled = true
        config.label = id == "aspects" and "猎人守护条" or id == "totems" and "萨满图腾条" or "职业工具条"
        config.buttons, config.rangeMode = 6, "none"
        config.flyoutDirection = "up"
        config.hideEmptySlots, config.showUnlearned = false, false
        if id == "aspects" then
            config.aspectOrder = { 1, 2, 3, 4, 5, 6, 7, 8 }
            config.aspectActiveStyle = "innerGlow"
            config.showPetUtilities = true
            config.ammoThreshold = 200
        end
        config.showCounts, config.showMacroNames = false, false
        config.classToolDisabled = id == "paladinTools" and { righteous = true, seal = true } or {}
        config.classToolSelected = {}
        if id == "paladinTools" or id == "paladinBlessings" then config.teamBlessings = {};config.teamClassIconOffsetX,config.teamClassIconOffsetY=0,0 end
        if id == "mageTools" then config.travelTextOffsetX, config.travelTextOffsetY = 2, 0 end
        if id ~= "aspects" then config.showCounts = true end
        if id == "totems" then config.spacing = 8 end
        if id == "mageTools" or id == "classTools" then
            config.label, config.buttons, config.showCounts = "职业工具条", 3, true
            config.mageScroll, config.mageIntellect, config.mageArmor = true, true, true
            config.mageArmorLeft, config.mageArmorRight = "auto", "mage"
        end
        if id == "mageTools" then
            config.mageManaGemCount = YAB.ClassTools and YAB.ClassTools.defaultManaGemCount or 3
            config.mageMissingBuffGlow = { style = "pixel", size = 1, lines = 6, thickness = 2,
                length = 20, speed = 0.25, alpha = 0.9, falloff = 0.3, offsetX = 0, offsetY = 0,
                color = { 1, 0.82, 0.12, 1 } }
        end
        if id ~= "classTools" then
            config.classToolsIndependent = false
            config.classToolsInitialized = false
            config.classToolsDetached = false
            if id ~= "paladinBlessings" then config.classToolsEnabled = true end
        end
        config.layout = { point = "BOTTOM", relativePoint = "BOTTOM", x = 0, y = 232 }
        if id == "paladinBlessings" then
            config.label, config.buttons, config.teamVisibility = "骑士团队祝福条", 10, "raid"
            config.classToolsIndependent, config.classToolsDetached, config.classToolsInitialized = true, true, true
            config.size, config.skin = 32, "circle"
            config.layout.x, config.layout.y = -333, 189
        end
        YAB.Defaults.specialBars[id] = config
        YAB.DefaultPlacements["yactionbar." .. id] = {
            version = 2,
            anchor = { point = config.layout.point, relative = "UIParent", relativePoint = config.layout.relativePoint },
            offset = { x = config.layout.x, y = config.layout.y },
        }
    end

    function YAB:GetCorrectedClassBarPlacement(layoutId, placement)
        if type(placement) ~= "table" then return nil end
        local id = layoutId:match("^yactionbar%.(.+)$")
        if id ~= "classTools" and not (self.ClassTools and self.ClassTools:IsClassBar(id)) then return nil end
        local anchor, offset = placement.anchor, placement.offset
        -- The old Core fallback has no captured position. Normal drag commits include one.
        if placement.version == 2 and placement.fallback == nil and type(anchor) == "table" and type(offset) == "table"
            and anchor.point == "CENTER" and anchor.relative == "UIParent" and anchor.relativePoint == "CENTER"
            and offset.x == 0 and offset.y == 0 then
            return self:CopyValue(self.DefaultPlacements[layoutId])
        end
    end
end
