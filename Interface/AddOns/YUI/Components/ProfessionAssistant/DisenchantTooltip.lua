local ADDON_NAME, YUI = ...
YUI = _G.YUI or YUI
local bootstrap = _G.YUI_CORE_EMBED_STATE and _G.YUI_CORE_EMBED_STATE[ADDON_NAME]
if not YUI or not YUI.IsForever or (bootstrap and bootstrap.productEnabled == false) then return end

local Bags, Item, Security = YUI.API.Bags, YUI.API.Item, YUI.API.Security
local Event, L = YUI.Event, YUI.Locale:Get("ProfessionAssistant")
local View = YUI.ProfessionAssistantView
local Data, Value = YUI.ProfessionAssistantDisenchantData, YUI.ProfessionAssistantDisenchantValue
local Anchor = YUI.ProfessionAssistantDisenchantPriceAnchor
local itemType = Enum and Enum.TooltipDataType and Enum.TooltipDataType.Item
local targets = {
    "GameTooltip", "ItemRefTooltip", "ShoppingTooltip1", "ShoppingTooltip2",
    "ItemRefShoppingTooltip1", "ItemRefShoppingTooltip2",
}
local catalogGetters = {
    GetItemByID = true,
    GetRecipeResultItem = true,
    GetRecipeReagentItem = true,
}
local RECIPE_RETRY_SECONDS = 0.25
local Tooltip, owner, modifierOwner = {}, {}, {}
local MAIN_PROBABILITY_COLOR, SECONDARY_PROBABILITY_COLOR = "|cffffe2a1", "|cffcbd3df"
local materials, rowsByBand, requests = {}, {}, {}
local displayed = setmetatable({}, { __mode = "k" })
local nativeTail = setmetatable({}, { __mode = "k" })
local enabled, installed, showPrices, showDetails = false, false, false, false
local rendered, rebuilds = 0, 0

local function PublicTable(value)
    return type(value) == "table" and not Security.IsSecretValue(value) and Security.CanAccessTable(value) ~= false
end

local function CanUse(tooltip)
    if Security.IsSecretValue(tooltip) or not tooltip then return false end
    for _, name in ipairs(targets) do
        if tooltip == _G[name] then
            return Security.SafeBoolean(tooltip:IsForbidden()) == false
                and Security.SafeBoolean(tooltip:IsProtected()) == false
        end
    end
    return false
end

local function PositiveInteger(value)
    local number = Security.SafeNumber(value)
    if number and number > 0 and number < math.huge and number % 1 == 0 then return number end
end

local function RecipeOutputLink(processing)
    local args = processing.getterArgs
    if not PublicTable(args) or not (C_TradeSkillUI and C_TradeSkillUI.GetRecipeOutputItemData) then return end
    local ok, output = pcall(C_TradeSkillUI.GetRecipeOutputItemData, args[1], args[2], args[3], args[5])
    if ok and PublicTable(output) then return Security.SafeString(output.hyperlink) end
end

local function ReadReference(tooltip, data, processing, getterName, filteredID)
    if Security.IsSecretValue(data.hyperlink) or Security.IsSecretValue(data.id)
        or Security.IsSecretValue(data.overrideItemLevel) then return end
    local itemID = filteredID or PositiveInteger(data.id)
    local overrideLevel = PositiveInteger(data.overrideItemLevel)
    local link = Security.SafeString(data.hyperlink)
    local guid = Security.SafeString(data.guid)
    if (not link or link == "") and guid and C_Item and C_Item.GetItemLinkByGUID then
        local ok, itemLink = pcall(C_Item.GetItemLinkByGUID, guid)
        if ok and Security.IsSecretValue(itemLink) then return end
        link = ok and Security.SafeString(itemLink)
    end
    if (not link or link == "") and getterName == "GetRecipeResultItem" then
        link = RecipeOutputLink(processing)
    end
    if not link or link == "" then
        local ok, _, itemLink = pcall(tooltip.GetItem, tooltip)
        if ok and Security.IsSecretValue(itemLink) then return end
        link = ok and Security.SafeString(itemLink)
    end
    local linkID = link and tonumber(link:match("^item:(%d+):") or link:match("^item:(%d+)$")
        or link:match("|Hitem:(%d+)[:|]"))
    if linkID and linkID > 0 and (not itemID or itemID == linkID) then return link, overrideLevel end
    if getterName == "GetItemKey" and PublicTable(processing.getterArgs) then
        local key = processing.getterArgs[1]
        if not PublicTable(key) then return end
        local keyID, keyLevel = PositiveInteger(key.itemID), PositiveInteger(key.itemLevel)
        if keyID and keyLevel and (not itemID or itemID == keyID) then return keyID, overrideLevel or keyLevel end
    end
    -- Only a catalog preview can stand on the base item data alone.
    if catalogGetters[getterName] then return itemID, overrideLevel end
end

local function ReadFilteredProfessionItem(tooltip, processing, data, getterName)
    if tooltip ~= GameTooltip or getterName ~= "GetItemByID" or not PublicTable(processing.excludeLines) then return end
    local ok, anchor = pcall(tooltip.GetOwner, tooltip)
    if not ok or Security.IsSecretValue(anchor) then return end
    local found, itemID = pcall(Bags.GetProfessionTooltipItemID, tooltip, anchor, processing, data)
    if found then return PositiveInteger(itemID) end
end

local function ComparisonOwner(tooltip)
    local parent
    if tooltip == ShoppingTooltip1 or tooltip == ShoppingTooltip2 then
        parent = GameTooltip
    elseif tooltip == ItemRefShoppingTooltip1 or tooltip == ItemRefShoppingTooltip2 then
        parent = ItemRefTooltip
    end
    if not CanUse(parent) then return end
    local ok, anchor = pcall(tooltip.GetOwner, tooltip)
    if ok and not Security.IsSecretValue(anchor) and anchor == parent then return parent end
end

local function AllowsDisenchant(data)
    if not PublicTable(data.lines) then return false end
    local blocked = ITEM_DISENCHANT_NOT_DISENCHANTABLE
    for _, line in ipairs(data.lines) do
        if not PublicTable(line) or Security.IsSecretValue(line.leftText) then return false end
        if blocked and line.leftText == blocked then return false end
    end
    return true
end

local function GetResults(record, reference, getterName, overrideLevel)
    local recipeOutput = getterName == "GetRecipeResultItem"
    if reference ~= record.reference or getterName ~= record.getter then
        record.reference, record.getter = reference, getterName
        record.knownEquipment, record.quality, record.class = false, nil, nil
        record.recipeResolved, record.recipeResults, record.retryAt = false, nil, nil
    end
    if record.retryAt and GetTime() < record.retryAt then return end
    record.retryAt = nil
    if not record.knownEquipment then
        local ok, info = pcall(Item.GetInfo, reference)
        local readable = ok and PublicTable(info)
        local quality = readable and Security.SafeNumber(info.quality)
        local class = readable and Security.SafeNumber(info.classID)
        local slot = readable and Security.SafeString(info.equipLoc)
        if not quality or not class or not slot then
            if recipeOutput then record.retryAt = GetTime() + RECIPE_RETRY_SECONDS end
            return
        end
        record.knownEquipment = true
        if quality >= 2 and quality <= 4 and (class == 2 or class == 4) and slot ~= "" then
            record.quality, record.class = quality, class
        end
    end
    if not record.quality then return end
    if overrideLevel then return Data.Find(record.quality, record.class, overrideLevel) end
    -- The profession output rebuilds every frame with the same item until the preview changes.
    if recipeOutput and record.recipeResolved then return record.recipeResults end
    local ok, level = pcall(Item.GetLevel, reference)
    level = ok and Security.SafeNumber(level)
    if level and level > 0 and level < math.huge then
        local results = Data.Find(record.quality, record.class, level)
        if recipeOutput then record.recipeResolved, record.recipeResults = true, results end
        return results
    end
    if recipeOutput then record.retryAt = GetTime() + RECIPE_RETRY_SECONDS end
end

local function GetMaterial(itemID)
    if materials[itemID] then return materials[itemID] end
    if requests[itemID] and requests[itemID].waiting then return end
    local ok, info = pcall(Item.GetInfo, itemID)
    local name = ok and PublicTable(info) and Security.SafeString(info.name)
    local quality = name and Security.SafeNumber(info.quality)
    if not (name and name ~= "" and quality) then
        Item.RequestDataWithRetry(itemID, requests)
        return materials[itemID]
    end
    requests[itemID] = nil
    local icon = Security.SafeNumber(info.texture) or 134400
    local _, _, _, hex = Item.GetQualityColor(quality)
    hex = Security.SafeString(hex)
    if not hex or not hex:match("^%x%x%x%x%x%x%x%x$") then hex = "ffffffff" end
    local text = ("|T%d:14:14:0:0:64:64:4:60:4:60|t |c%s%s|r"):format(icon, hex, name)
    materials[itemID] = text
    return text
end

local function GetRows(results)
    local rows = rowsByBand[results]
    if rows then return rows end
    local ready, highest = true, 0
    for _, result in ipairs(results) do
        if not GetMaterial(result.itemID) then ready = false end
        highest = math.max(highest, result.probability)
    end
    if not ready then return end
    rows = {}
    for index, result in ipairs(results) do
        local quantity = result.min == result.max and L["tooltip.quantity"]:format(result.min)
            or L["tooltip.quantityRange"]:format(result.min, result.max)
        local probability = ("%.12g%%"):format(result.probability)
        if #results > 1 then
            local color = result.probability == highest and MAIN_PROBABILITY_COLOR or SECONDARY_PROBABILITY_COLOR
            probability = color .. probability .. "|r"
        end
        rows[index] = {
            left = materials[result.itemID] .. " " .. quantity,
            right = probability,
        }
    end
    rowsByBand[results] = rows
    return rows
end

local function PriceEstimate(record)
    if showPrices and not record.checkedPrice then
        record.checkedPrice, record.estimate = true, Value.Get(record.results)
    end
    return record.estimate
end

local function DrawPrice(tooltip, record, labelKey)
    if not showPrices or record.valueDrawn then return end
    local estimate = PriceEstimate(record)
    if not estimate then return end
    local label = L[labelKey]
    if estimate.partial then label = label .. " |cffe9c77e· " .. L["tooltip.partial"] .. "|r" end
    if estimate.note then label = label .. " |cffe9c77e· " .. estimate.note .. "|r" end
    record.valueDrawn = Security.SafeMethod("ProfessionAssistant:disenchant-value", tooltip, "AddDoubleLine",
        label, estimate.money or estimate.message, 1, .82, 0, 1, 1, 1)
    return record.valueDrawn
end

local function IsShiftDown()
    return IsShiftKeyDown and Security.SafeBoolean(IsShiftKeyDown()) == true
end

local function DrawDetails(tooltip, rows, unitPriceTexts)
    tooltip:AddLine(" ")
    tooltip:AddLine(L["tooltip.results"], 1, .82, 0)
    for index, row in ipairs(rows) do
        local money = unitPriceTexts and unitPriceTexts[index]
        local right = money and money .. "  " .. row.right or row.right
        tooltip:AddDoubleLine(" " .. row.left, right, 1, 1, 1, 1, 1, 1)
    end
end

local function DrawReady(tooltip, record)
    local detailsDrawn
    if showDetails and not record.drawn then
        if record.building then return end
        record.building = true
        local rows = GetRows(record.results)
        record.building = false
        if not rows then return end
        local estimate = PriceEstimate(record)
        record.showUnitPrices = estimate and estimate.unitPrices and IsShiftDown()
        local unitPriceTexts = record.showUnitPrices and Value.GetUnitPriceTexts(estimate)
        detailsDrawn = Security.SafeCall("ProfessionAssistant:disenchant-tooltip", DrawDetails, tooltip, rows, unitPriceTexts)
        record.drawn = detailsDrawn
        if detailsDrawn then rendered = rendered + 1 end
    end
    return DrawPrice(tooltip, record, "tooltip.value") or detailsDrawn
end

local function ResetRecord(tooltip)
    local record = displayed[tooltip]
    if not record then return end
    record.revision = record.revision + 1
    record.data, record.processing, record.parent, record.results, record.estimate = nil, nil, nil, nil, nil
    record.drawn, record.valueDrawn, record.checkedPrice, record.nativeDone, record.priced = false, false, false, false, false
    record.showUnitPrices = nil
end

local function Prepare(tooltip, data, processing, preserveCurrent)
    if not enabled or not CanUse(tooltip) or not PublicTable(data) or Security.SafeNumber(data.type) ~= itemType then return end
    if not PublicTable(processing) or Security.IsSecretValue(processing.append)
        or Security.IsSecretValue(processing.getterName) or Security.IsSecretValue(processing.getterFunction)
        or Security.IsSecretValue(processing.excludeLines) then return end
    local getterName = Security.SafeString(processing.getterName)
    local parent
    if tooltip == GameTooltip or tooltip == ItemRefTooltip then
        if processing.append then return end
    else
        parent = ComparisonOwner(tooltip)
        if not parent or getterName or processing.getterFunction or processing.excludeLines then return end
        local primaryOK, primary = pcall(tooltip.GetPrimaryTooltipInfo, tooltip)
        if not primaryOK or not PublicTable(primary) or primary ~= processing then return end
    end

    local record = displayed[tooltip]
    if record then
        if preserveCurrent and record.processing == processing and record.data == data then
            if record.results then return record end
        else
            ResetRecord(tooltip)
        end
    else
        record = { revision = 1 }
        displayed[tooltip] = record
    end
    record.data, record.processing = data, processing
    local filteredID
    if processing.excludeLines then
        filteredID = ReadFilteredProfessionItem(tooltip, processing, data, getterName)
        if not filteredID then return end
    end
    local reference, overrideLevel = ReadReference(tooltip, data, processing, getterName, filteredID)
    local results = reference and GetResults(record, reference, getterName, overrideLevel)
    if not results or not AllowsDisenchant(data) then return end
    record.parent, record.results = parent, results
    return record
end

local function OnItemTooltip(tooltip, data)
    if not enabled or not CanUse(tooltip) then return end
    local useTail = showPrices and nativeTail[tooltip] and Anchor.IsAttached()
    local ok, processing = pcall(tooltip.GetProcessingTooltipInfo, tooltip)
    local record = ok and Prepare(tooltip, data, processing, useTail)
    if record and not useTail then DrawReady(tooltip, record) end
end

local function ItemString(link)
    if type(link) ~= "string" then return end
    return link:match("|H(item:[^|]+)|h") or link:match("^(item:[^|]+)$")
end

local function PrimaryInfo(tooltip)
    local ok, info = pcall(tooltip.GetPrimaryTooltipInfo, tooltip)
    if ok and PublicTable(info) then return info end
end

local function ReadOwner(tooltip)
    local ok, result = pcall(tooltip.GetOwner, tooltip)
    if ok and not Security.IsSecretValue(result) then return result, true end
end

local function PrepareAnchor(tooltip, link)
    if not showPrices or Security.IsSecretValue(tooltip) or not nativeTail[tooltip] then return end
    local displayLink = ItemString(Security.SafeString(link))
    if not displayLink then return end
    local info = PrimaryInfo(tooltip)
    local record = info and Prepare(tooltip, info.tooltipData, info, true)
    if not record then return end
    local nativeLink = ItemString(record.reference)
    if nativeLink ~= displayLink then
        -- A hyperlink getter can return a normalized link, while pricing receives the original argument.
        local args = info.getterArgs
        if record.getter ~= "GetHyperlink" or not nativeLink or not PublicTable(args)
            or ItemString(Security.SafeString(args[1])) ~= displayLink
            or nativeLink:match("^item:(%d+)") ~= displayLink:match("^item:(%d+)") then return end
    end
    local anchor, ok = ReadOwner(tooltip)
    if ok then return record, anchor end
end

local function IsCurrent(tooltip, record, revision, anchor)
    if not enabled or displayed[tooltip] ~= record or record.revision ~= revision or not CanUse(tooltip) then return false end
    local info = PrimaryInfo(tooltip)
    local currentAnchor, ok = ReadOwner(tooltip)
    return ok and currentAnchor == anchor and info == record.processing and PublicTable(info)
        and PublicTable(info.tooltipData) and info.tooltipData == record.data
end

local function OnPricePassFinished(tooltip, record)
    record.priced = true
    if record.nativeDone then DrawReady(tooltip, record) end
end

local function OnNativeDone(tooltip, processing)
    local record = showPrices and Anchor.IsAttached() and displayed[tooltip]
    if not record or not record.results or not PublicTable(processing) or record.processing ~= processing
        or not CanUse(tooltip) then return end
    record.nativeDone = true
    if not Anchor.IsPending(tooltip, record) and DrawReady(tooltip, record) then
        Security.SafeMethod("ProfessionAssistant:disenchant-show", tooltip, "Show")
    end
end

local function InstallNativeTail(tooltip)
    if not CanUse(tooltip) or nativeTail[tooltip] then return end
    if Security.SafeHook("ProfessionAssistant:disenchant-tail", tooltip, "ProcessInfo", OnNativeDone) then
        nativeTail[tooltip] = true
        Security.SafeMethod("ProfessionAssistant:disenchant-clear", tooltip, "HookScript", "OnTooltipCleared", ResetRecord)
        Security.SafeMethod("ProfessionAssistant:disenchant-hide", tooltip, "HookScript", "OnHide", ResetRecord)
    end
end

local bridgeCallbacks = {
    prepare = PrepareAnchor,
    current = IsCurrent,
    anchor = function(tooltip, record) return DrawPrice(tooltip, record, "tooltip.price") end,
    finished = OnPricePassFinished,
    visible = function(tooltip) return Security.SafeBoolean(tooltip:IsShown()) == true end,
}

local function InstallPriceAnchor()
    if not showPrices then return end
    if Anchor.Attach(bridgeCallbacks) then
        InstallNativeTail(GameTooltip)
        InstallNativeTail(ItemRefTooltip)
    end
end

local function RefreshShown(tooltip, expected, parent)
    if not CanUse(tooltip) or Security.SafeBoolean(tooltip:IsShown()) ~= true then return end
    local ok, data = pcall(tooltip.GetPrimaryTooltipData, tooltip)
    if not ok or not PublicTable(data) or Security.SafeNumber(data.type) ~= itemType
        or (expected and expected ~= data) then return end
    if parent then
        -- Rebuild the comparison through its manager so its native delta rows are also regenerated.
        local manager = TooltipComparisonManager
        if ComparisonOwner(tooltip) == parent and PublicTable(manager)
            and not Security.IsSecretValue(manager.tooltip) and manager.tooltip == parent
            and PublicTable(manager.comparisonItem)
            and Security.SafeMethod("ProfessionAssistant:disenchant-comparison", manager, "CompareItem",
                manager.comparisonItem, parent, manager.anchorFrame) then
            rebuilds = rebuilds + 1
            return true
        end
        return
    end
    if (View and View.RefreshItemTooltip(tooltip))
        or Security.SafeMethod("ProfessionAssistant:disenchant-rebuild", tooltip, "RebuildFromTooltipInfo") then
        rebuilds = rebuilds + 1
        return true
    end
end

local function OnMaterialLoaded(_, itemID, success)
    itemID = Security.SafeNumber(itemID)
    local request = itemID and requests[itemID]
    if not request then return end
    request.waiting = false
    if Security.SafeBoolean(success) ~= true or not GetMaterial(itemID) then return end
    for tooltip, record in pairs(displayed) do
        if record.results and not record.drawn and not record.building then
            for _, result in ipairs(record.results) do
                if result.itemID == itemID then
                    if GetRows(record.results) then RefreshShown(tooltip, record.data, record.parent) end
                    break
                end
            end
        end
    end
end

local function RefreshVisibleComparison()
    for index = 3, #targets do
        local tooltip = _G[targets[index]]
        if CanUse(tooltip) and Security.SafeBoolean(tooltip:IsShown()) == true then
            local parent = ComparisonOwner(tooltip)
            if parent and RefreshShown(tooltip, nil, parent) then return end
        end
    end
end

local function OnModifierChanged(_, key)
    key = Security.SafeString(key)
    if key ~= "LSHIFT" and key ~= "RSHIFT" then return end
    local showUnitPrices = IsShiftDown()
    for _, name in ipairs(targets) do
        local tooltip = _G[name]
        local record = displayed[tooltip]
        if record and record.drawn and record.estimate and record.estimate.unitPrices
            and record.showUnitPrices ~= showUnitPrices then
            local parent = record.parent
            if RefreshShown(tooltip, record.data, parent) and parent then return end
        end
    end
end

function Tooltip.OnAddonLoaded(addonName)
    if addonName == "Auctionator" and showPrices then
        Value.Clear()
        InstallPriceAnchor()
    end
end

function Tooltip.Configure(featureEnabled, pricesEnabled, detailsEnabled)
    local nextPrices = featureEnabled == true and pricesEnabled ~= false
    local nextDetails = featureEnabled == true and detailsEnabled == true
    local nextEnabled = nextPrices or nextDetails
    if nextEnabled and not installed then
        installed = Bags.RegisterItemTooltip(OnItemTooltip)
        if not installed then return end
    end
    if nextEnabled == enabled and nextPrices == showPrices and nextDetails == showDetails then return end
    local hadDetails, hadAmounts = showDetails, showDetails and showPrices
    enabled, showPrices, showDetails = nextEnabled, nextPrices, nextDetails
    Value.Clear()
    if showDetails and not hadDetails then
        Event:On("ITEM_DATA_LOAD_RESULT", OnMaterialLoaded, owner)
    elseif hadDetails and not showDetails then
        Event:OffOwner(owner)
        requests = {}
    end
    if showDetails and showPrices and not hadAmounts then
        Event:On("MODIFIER_STATE_CHANGED", OnModifierChanged, modifierOwner)
    elseif hadAmounts and not (showDetails and showPrices) then
        Event:OffOwner(modifierOwner)
    end
    if showPrices then InstallPriceAnchor() else Anchor.Detach() end

    if enabled then
        RefreshShown(GameTooltip)
        RefreshShown(ItemRefTooltip)
        RefreshVisibleComparison()
    else
        local comparisonRefreshed = false
        for tooltip, record in pairs(displayed) do
            if record.drawn or record.valueDrawn then
                if not record.parent then
                    RefreshShown(tooltip, record.data)
                elseif not comparisonRefreshed then
                    comparisonRefreshed = RefreshShown(tooltip, record.data, record.parent) == true
                end
            end
            displayed[tooltip] = nil
        end
    end
end

function Tooltip.GetStats()
    return { enabled = enabled, details = showDetails, prices = showPrices, installed = installed,
        rendered = rendered, rebuilds = rebuilds }
end

YUI.ProfessionAssistantTooltip = Tooltip
