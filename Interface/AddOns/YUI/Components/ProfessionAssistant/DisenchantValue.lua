local ADDON_NAME, YUI = ...
YUI = _G.YUI or YUI
local bootstrap = _G.YUI_CORE_EMBED_STATE and _G.YUI_CORE_EMBED_STATE[ADDON_NAME]
if not YUI or not YUI.IsForever or (bootstrap and bootstrap.productEnabled == false) then return end

local L = YUI.Locale:Get("ProfessionAssistant")
local Bags, Item, Security = YUI.API.Bags, YUI.API.Item, YUI.API.Security
local CACHE_SECONDS, OLD_PRICE_DAYS = 10, 7
local priceByID, estimateByBand = {}, {}
local currentPrice, currentAge, expires
local Value = {}

function Value.Clear()
    priceByID, estimateByBand = {}, {}
    currentPrice, currentAge, expires = nil, nil, nil
end

local function ReadNumber(getter, itemID)
    if type(getter) ~= "function" then return end
    local ok, value = pcall(getter, "YUI", itemID)
    if ok and type(value) == "number" and not Security.IsSecretValue(value)
        and value >= 0 and value < math.huge then
        return value
    end
end

local function GetQuote(itemID)
    local quote = priceByID[itemID]
    if quote == nil then
        local price = ReadNumber(currentPrice, itemID)
        quote = false
        if price and price > 0 then
            local days = ReadNumber(currentAge, itemID)
            quote = { price = price, days = days and math.floor(days) }
        end
        priceByID[itemID] = quote
    end
    return quote
end

local function FormatMoney(amount)
    local copper = math.floor(amount + 0.5)
    local utilities = _G.Auctionator and _G.Auctionator.Utilities
    local formatter = utilities and utilities.CreatePaddedMoneyString
    if type(formatter) == "function" then
        local ok, formatted = pcall(formatter, copper)
        formatted = ok and Security.SafeString(formatted)
        if formatted then return formatted end
    end
    return Bags.MoneyText(copper, 12)
end

function Value.GetUnitPriceTexts(estimate)
    if not estimate or not estimate.unitPrices then return end
    if not estimate.unitPriceTexts then
        estimate.unitPriceTexts = {}
        for index, unitPrice in pairs(estimate.unitPrices) do
            estimate.unitPriceTexts[index] = FormatMoney(unitPrice)
        end
    end
    return estimate.unitPriceTexts
end

local function PrepareQuotes()
    local addon = _G.Auctionator
    local versions = type(addon) == "table" and addon.API
    local api = type(versions) == "table" and versions.v1
    local getPrice = type(api) == "table" and api.GetAuctionPriceByItemID
    if type(getPrice) ~= "function" then
        if currentPrice then Value.Clear() end
        return nil
    end
    local getAge = api.GetAuctionAgeByItemID
    local now = GetTime()
    if currentPrice ~= getPrice or currentAge ~= getAge or now >= expires then
        priceByID, estimateByBand = {}, {}
        currentPrice, currentAge, expires = getPrice, getAge, now + CACHE_SECONDS
    end
    return true
end

local Estimate

-- 同一次结算只打开一次报价缓存，跨过缓存过期点也不会混用两套单价。
function Value.GetLootTotal(loot, item)
    if not loot or #loot == 0 or not PrepareQuotes() then return end
    local total = 0
    for _, material in ipairs(loot) do
        local count = Security.SafeNumber(material.count)
        local link = Security.SafeString(material.link)
        if not link or not count or count <= 0 or count >= math.huge or count % 1 ~= 0 then return end
        local ok, itemID = pcall(Item.GetInfoInstant, link)
        itemID = ok and Security.SafeNumber(itemID)
        if not itemID or itemID <= 0 or itemID >= math.huge or itemID % 1 ~= 0 then return end
        local quote = GetQuote(itemID)
        if not quote then return end
        total = total + quote.price * count
    end
    if not (total > 0 and total < math.huge) then return end
    local actual = math.floor(total + 0.5)
    local level = item and Security.SafeNumber(item.level)
    local data = YUI.ProfessionAssistantDisenchantData
    -- 产出表只用于估算原装备的预期，已确认的拾取按全部材料的实际价值参与比较。
    local results = level and data and data.Find(Security.SafeNumber(item.quality),
        Security.SafeNumber(item.classID), level, Security.SafeNumber(item.itemID))
    local estimate = results and not results.unconfirmed and Estimate(results)
    if estimate and estimate.expected then return actual, estimate end
    return actual
end

Estimate = function(results)
    local cached = estimateByBand[results]
    if cached then return cached end

    -- 未设定概率的材料只为 Shift 提示提供单价。
    if results.unconfirmed then
        local prices = {}
        for index, result in ipairs(results) do
            local quote = GetQuote(result.itemID)
            if quote then prices[index] = quote.price end
        end
        local estimate = { unitPrices = next(prices) and prices }
        estimateByBand[results] = estimate
        return estimate
    end

    local total, priced, oldest, unknownAge = 0, 0, 0, false
    local lowest, highest = results.combined and 0 or math.huge, 0
    local unitPrices = {}
    for index, result in ipairs(results) do
        local quote = GetQuote(result.itemID)
        if quote then
            unitPrices[index] = quote.price
            total = total + result.probability * (result.min + result.max) * quote.price / 200
            if results.combined then
                -- 同次可得的材料累加上限，下限只计必得部分。
                if result.probability == 100 then lowest = lowest + result.min * quote.price end
                highest = highest + result.max * quote.price
            else
                lowest = math.min(lowest, result.min * quote.price)
                highest = math.max(highest, result.max * quote.price)
            end
            priced = priced + 1
            if quote.days then oldest = math.max(oldest, quote.days) else unknownAge = true end
        end
    end

    local estimate = {}
    if priced == 0 then
        estimate.message = L["tooltip.noPrices"]
    else
        estimate.money = FormatMoney(total)
        estimate.unitPrices = unitPrices
        estimate.partial = priced < #results
        if not estimate.partial and total > 0 and highest < math.huge then
            estimate.expected = math.floor(total + .5)
            estimate.minimum = math.floor(lowest + .5)
            estimate.maximum = math.floor(highest + .5)
            estimate.fresh = not unknownAge and oldest < OLD_PRICE_DAYS
        end
        if oldest >= OLD_PRICE_DAYS then
            local ageKey = unknownAge and "tooltip.knownOldest" or "tooltip.oldest"
            estimate.note = L[ageKey]:format(oldest)
        elseif unknownAge then
            estimate.note = L["tooltip.unknownAge"]
        end
    end
    estimateByBand[results] = estimate
    return estimate
end

function Value.Get(results)
    if PrepareQuotes() then return Estimate(results) end
end

-- 与提示共用同一批报价。缺价、日期未知或过期时不建议卖店。
function Value.UpdateVendorHints(items, enabled)
    local data = enabled and #items > 0 and PrepareQuotes() and YUI.ProfessionAssistantDisenchantData
    for _, item in ipairs(items) do
        item.vendorGain = nil
        local price = item.sellPrice
        if data and price and price > 0 and price < math.huge then
            local results = data.Find(item.quality, item.classID, item.level, item.itemID)
            local estimate = results and not results.unconfirmed and Estimate(results)
            if estimate and estimate.fresh and price > estimate.expected then
                item.vendorGain = price - estimate.expected
            end
        end
    end
end

YUI.ProfessionAssistantDisenchantValue = Value
