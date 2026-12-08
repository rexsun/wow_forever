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

function Value.GetLootTotal(loot)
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
    if total > 0 and total < math.huge then return math.floor(total + 0.5) end
end

function Value.Get(results)
    if not PrepareQuotes() then return end
    local cached = estimateByBand[results]
    if cached then return cached end

    local total, priced, oldest, unknownAge = 0, 0, 0, false
    local unitPrices = {}
    for index, result in ipairs(results) do
        local quote = GetQuote(result.itemID)
        if quote then
            unitPrices[index] = quote.price
            total = total + result.probability * (result.min + result.max) * quote.price / 200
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

YUI.ProfessionAssistantDisenchantValue = Value
