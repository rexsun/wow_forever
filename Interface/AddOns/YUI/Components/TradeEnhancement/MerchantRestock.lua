local _, addonTable = ...
local YUI = _G.YUI or addonTable
if not (YUI and YUI.IsForever and YUI.Components) or YUI.Components.MerchantRestock then return end

local Restock = {}
YUI.Components.MerchantRestock = Restock

local L = YUI.Locale:Get("Core")
local PREFIX = "settings.general.feature.trade_enhancement.restock."
local EMPTY = {}
local MAX_TARGET = 9999
local MAX_PORTABLE_PRICE = math.floor(9007199254740991 / MAX_TARGET)
local MAX_CHUNK = 500
local SHOP_RETRIES = 8
local SHOP_RETRY_INTERVAL = 0.12
local ACK_INTERVAL = 0.2
local ACK_ATTEMPTS = 5
local RECEIPT_TIMEOUT = 5

-- Forever 1.60.1.71139: SpellReagents and ItemSparse. Prices are copper per vendor pack.
local CLASS_MATERIALS = {
    MAGE = {
        { id = 17031, target = 10, price = 1000, spells = { 3561, 3562, 3563, 3565, 3566, 3567, 1297659 } },
        { id = 17032, target = 5, price = 2000, spells = { 10059, 11416, 11417, 11418, 11419, 11420 } },
        { id = 17020, target = 20, price = 1000, spells = { 23028 } },
        { id = 17056, spells = { 130, 1302508 } },
    },
    PRIEST = {
        { id = 17029, target = 20, price = 1000, spells = { 21564, 27681, 27683 } },
        { id = 17028, target = 10, price = 700, spells = { 21562 }, replacedBy = 21564 },
        { id = 17056, spells = { 1706 } },
    },
    PALADIN = {
        { id = 21177, target = 40, price = 3000, pack = 20, spells = { 25782, 25894, 25898, 25916, 25918 } },
        { id = 17033, target = 5, price = 2000, spells = { 19752 } },
    },
    DRUID = {
        { id = 17038, target = 5, price = 2000, spells = { 20748 }, family = "rebirth" },
        { id = 17037, target = 5, price = 1400, spells = { 20747 }, family = "rebirth" },
        { id = 17036, target = 5, price = 800, spells = { 20742 }, family = "rebirth" },
        { id = 17035, target = 5, price = 400, spells = { 20739 }, family = "rebirth" },
        { id = 17034, target = 5, price = 200, spells = { 20484 }, family = "rebirth" },
        { id = 17026, target = 20, price = 1000, spells = { 21850 }, family = "gift" },
        { id = 17021, target = 20, price = 700, spells = { 21849 }, family = "gift" },
    },
    SHAMAN = {
        { id = 17030, target = 5, price = 2000, spells = { 20608, 21169 } },
        { id = 17057, spells = { 131 } },
        { id = 17058, spells = { 546 } },
    },
    WARLOCK = {
        { id = 5565, target = 3, price = 5000, spells = { 1122 } },
        { id = 16583, target = 1, price = 10000, spells = { 18540 } },
    },
    ROGUE = {
        { id = 5140, target = 20, price = 25, spells = { 1856, 1857, 1285372 } },
        { id = 5530, spells = { 2094 } },
    },
}

local HUNTER_AMMO = {
    arrows = {
        { id = 11285, level = 40, price = 1000 },
        { id = 3030, level = 25, price = 300 },
        { id = 2515, level = 10, price = 50 },
        { id = 2512, level = 1, price = 10 },
    },
    bullets = {
        { id = 11284, level = 40, price = 1000 },
        { id = 3033, level = 25, price = 300 },
        { id = 2519, level = 10, price = 50 },
        { id = 2516, level = 1, price = 10 },
    },
}

local function IsPublic(value)
    local security = YUI.API and YUI.API.Security
    if security and security.IsSecretValue then return not security.IsSecretValue(value) end
    return not (_G.issecretvalue and _G.issecretvalue(value))
end

local function Read(func, ...)
    if type(func) ~= "function" then return end
    local ok, value = pcall(func, ...)
    if ok and IsPublic(value) then return value end
end

local function Integer(value, minimum, maximum)
    if not IsPublic(value) or type(value) ~= "number" or value < minimum or value > maximum
        or value ~= math.floor(value) then return end
    return value
end

local function Guid(unit)
    local guid = Read(_G.UnitGUID, unit)
    if type(guid) == "string" and guid ~= "" then return guid end
end

local function PlayerClass()
    local unit = YUI.API and YUI.API.Unit
    local class = Read(unit and unit.GetClassToken, "player")
    if type(class) == "string" then return class end
    if type(_G.UnitClass) == "function" then
        local ok, _, token = pcall(_G.UnitClass, "player")
        if ok and IsPublic(token) and type(token) == "string" then return token end
    end
end

local function KnowsSpell(spellID)
    local spells = YUI.API and YUI.API.Spell
    local book = _G.C_SpellBook
    local isKnown = spells and spells.IsKnown or book and book.IsSpellKnown or _G.IsSpellKnown
    return Read(isKnown, spellID) == true
end

local function ResolveHunterAmmo()
    local api = YUI.API or EMPTY
    local items = api.Item
    local getInventoryItemID = items and items.GetInventoryItemID or _G.GetInventoryItemID
    local slot = Integer(Read(_G.GetInventorySlotInfo, "RangedSlot"), 1, 255) or 18
    local weaponID = Integer(Read(getInventoryItemID, "player", slot), 1, math.huge)
    local getLevel = api.Unit and api.Unit.GetLevel or _G.UnitLevel
    local level = Integer(Read(getLevel, "player"), 1, math.huge)
    local nativeItems = _G.C_Item
    local getInfo = items and items.GetInfoInstant or nativeItems and nativeItems.GetItemInfoInstant
    if not (weaponID and level and type(getInfo) == "function") then return end

    local ok, _, _, _, _, _, class, subclass = pcall(getInfo, weaponID)
    if not ok or Integer(class, 0, math.huge) ~= 2 then return end
    subclass = Integer(subclass, 0, math.huge)
    -- ItemWeaponSubclass: Bows = 2, Guns = 3, Crossbow = 18.
    local ammo = subclass == 3 and HUNTER_AMMO.bullets
        or (subclass == 2 or subclass == 18) and HUNTER_AMMO.arrows
    if not ammo then return end
    for _, row in ipairs(ammo) do
        if level >= row.level then return row end
    end
end

local function CollectClassMaterials(offers)
    local class = PlayerClass()
    if class == "HUNTER" then
        local row = ResolveHunterAmmo()
        if row and (not offers or offers[row.id]) then
            return { { id = row.id, target = 1200, price = row.price, pack = 200 } }
        end
        return EMPTY
    end

    local materials = CLASS_MATERIALS[class]
    if not materials then return EMPTY end
    local selected = {}
    local families = not offers and {} or nil
    for _, row in ipairs(materials) do
        local eligible
        if offers then
            eligible = offers[row.id]
        else
            eligible = row.target and not families[row.family] and (not row.replacedBy or not KnowsSpell(row.replacedBy))
        end
        if eligible then
            for _, spellID in ipairs(row.spells) do
                if KnowsSpell(spellID) then
                    selected[#selected + 1] = row
                    if families and row.family then families[row.family] = true end
                    break
                end
            end
        end
    end
    return selected
end

local function ItemName(itemID)
    local item = YUI.API and YUI.API.Item
    local nativeItems = _G.C_Item
    local getName = item and item.GetNameByID or nativeItems and nativeItems.GetItemNameByID
    local name = Read(getName, itemID)
    if type(name) == "string" and name ~= "" then return name end
end

local function ItemIcon(itemID)
    local item = YUI.API and YUI.API.Item
    local nativeItems = _G.C_Item
    local getIcon = item and item.GetIcon or nativeItems and nativeItems.GetItemIconByID
    local icon = Read(getIcon, itemID)
    if type(icon) == "string" or type(icon) == "number" then return icon end
end

local function CharacterRecord(rules)
    local unit = YUI.API and YUI.API.Unit
    local name = Read(unit and unit.GetCharacterName, "player") or Read(_G.UnitName, "player")
    local realm = Read(_G.GetRealmName)
    return {
        rules = rules, class = PlayerClass(),
        name = type(name) == "string" and name or nil,
        realm = type(realm) == "string" and realm or nil,
    }
end

local function CountEquippedItemInBags(itemID)
    local containers = _G.C_Container
    if not (containers and type(containers.GetContainerItemInfo) == "function") then return end
    local total = 0
    local lastBag = _G.NUM_TOTAL_EQUIPPED_BAG_SLOTS or _G.NUM_BAG_SLOTS or 4
    for bag = 0, lastBag do
        local slots = Integer(Read(containers.GetContainerNumSlots, bag), 0, math.huge)
        if not slots then return end
        for slot = 1, slots do
            local ok, info = pcall(containers.GetContainerItemInfo, bag, slot)
            if not ok or not IsPublic(info) then return end
            if info then
                local id = Integer(info.itemID, 1, math.huge)
                if not id then return end
                if id == itemID then
                    local count = Integer(info.stackCount, 1, math.huge)
                    if not count then return end
                    total = total + count
                end
            end
        end
    end
    return total
end

local function BagCount(itemID)
    local items = YUI.API and YUI.API.Item
    local isEquipped = items and items.IsEquipped or (_G.C_Item and _G.C_Item.IsEquippedItem)
    if Read(isEquipped, itemID) == true then return CountEquippedItemInBags(itemID) end
    local nativeCount = _G.GetItemCount or (_G.C_Item and _G.C_Item.GetItemCount)
    if type(nativeCount) ~= "function" then return end
    local getCount = items and items.GetCount or nativeCount
    return Integer(Read(getCount, itemID, false, false, false, false), 0, math.huge)
end

local function ReadOffer(index, listedItems)
    local merchant = _G.C_MerchantFrame
    local info = Read(merchant and merchant.GetItemInfo, index)
    if type(info) ~= "table" then return nil, true end
    if not IsPublic(info.hasExtendedCost) or not IsPublic(info.currencyID)
        or not IsPublic(info.isPurchasable) then return nil, true end
    local hasExtendedCost = info.hasExtendedCost or info.currencyID
    if hasExtendedCost and not listedItems then return end

    local link = Read(_G.GetMerchantItemLink, index)
    local id = type(link) == "string" and tonumber(link:match("|Hitem:(%d+)"))
    if listedItems and id then listedItems[id] = true end
    if hasExtendedCost then return end
    local price = Integer(info.price, 1, math.huge)
    local pack = Integer(info.stackCount, 1, math.huge)
    local stock = Integer(info.numAvailable, -1, math.huge)
    local name = IsPublic(info.name) and type(info.name) == "string" and info.name or nil
    if not (id and price and pack and stock and name) then
        return nil, not id or stock == nil or not name or not pack or not IsPublic(info.price) or info.price == nil
    end
    return {
        id = id, index = index, price = price, pack = pack, stock = stock,
        name = name, link = link,
        icon = IsPublic(info.texture) and info.texture or nil,
        purchasable = info.isPurchasable == true,
    }
end

local function CanReplaceOffer(old, offer)
    if not old then return true end
    if old.purchasable ~= offer.purchasable then return offer.purchasable end
    if (old.stock == 0) ~= (offer.stock == 0) then return offer.stock ~= 0 end
    return offer.price * old.pack < old.price * offer.pack
end

function Restock:T(key)
    return L[PREFIX .. key] or (PREFIX .. key)
end

function Restock:Configure(options)
    self.options = options
end

function Restock:GetMerchant()
    local frame = _G.MerchantFrame
    if self.session and self.options.isEnabled() and frame and Read(frame.IsShown, frame)
        and (not frame.IsForbidden or Read(frame.IsForbidden, frame) == false)
        and Integer(frame.selectedTab, 1, 1) then return frame end
end

function Restock:IsNativeAppearance(frame)
    return self.options.isNativeAppearance(frame)
end

local function CharacterLists(global, create)
    if not global then return end
    local lists = global.MerchantRestockCharacters
    if type(lists) == "table" then return lists end
    if create then
        lists = {}
        global.MerchantRestockCharacters = lists
        return lists
    end
end

local function LegacyLists(db)
    return type(db.merchantRestockRules) == "table" and db.merchantRestockRules or EMPTY
end

local function RuleFromQuote(quote, target)
    return { target = target, name = quote.name, icon = quote.icon, price = quote.price, pack = quote.pack }
end

local function CopyStoredRules(rules)
    local copy = {}
    for id, rule in pairs(rules) do
        if Integer(id, 1, math.huge) and type(rule) == "table" and Integer(rule.target, 1, MAX_TARGET) then
            copy[id] = RuleFromQuote(rule, rule.target)
        end
    end
    return copy
end

function Restock:GetRules()
    local db = self.options.getConfig()
    local character = Guid("player")
    local global = self.options.getGlobal()
    if not character then return EMPTY, character, db, global end

    local lists = CharacterLists(global, false)
    local record = lists and lists[character]
    if type(record) == "table" and type(record.rules) == "table" then
        return record.rules, character, db, global
    end

    local legacy = LegacyLists(db)[character]
    if type(legacy) ~= "table" then return EMPTY, character, db, global end
    if global then
        local migrated = CopyStoredRules(legacy)
        lists = lists or CharacterLists(global, true)
        lists[character] = CharacterRecord(migrated)
        return migrated, character, db, global
    end
    return legacy, character, db, global
end

function Restock:ScanCatalog()
    local session = self.session
    if not self:GetMerchant() then return false end
    session.catalogScans = (session.catalogScans or 0) + 1
    local count = Integer(Read(_G.GetMerchantNumItems), 0, math.huge)
    if not count or count == 0 then
        session.catalogIncomplete = true
        return false
    end
    local offers, catalog, listedItems = {}, {}, {}
    local incomplete
    for index = 1, count do
        local offer, unresolved = ReadOffer(index, listedItems)
        incomplete = incomplete or unresolved
        if offer and CanReplaceOffer(offers[offer.id], offer) then
            offers[offer.id] = offer
        end
    end
    for _, offer in pairs(offers) do catalog[#catalog + 1] = offer end
    table.sort(catalog, function(a, b) return a.index < b.index end)
    session.offers, session.catalog, session.listedItems = offers, catalog, listedItems
    session.catalogIncomplete = incomplete
    return true
end

local function ScheduleCatalogRetry(restock, session)
    if session.done and session.catalogIncomplete and (session.catalogScans or 0) < SHOP_RETRIES then
        restock:Schedule(SHOP_RETRY_INTERVAL, restock.RetryCatalog)
    end
end

function Restock:RetryCatalog()
    local session = self.session
    if not self:GetMerchant() or not session.done then return end
    self:ScanCatalog()
    ScheduleCatalogRetry(self, session)
    self:RefreshWindow()
end

local function RequestCatalog(restock, session)
    if not session.catalogScans and not restock.settlingReceipt then restock:ScanCatalog() end
    ScheduleCatalogRetry(restock, session)
end

function Restock:GetCatalog()
    if not self:GetMerchant() then return EMPTY end
    local session = self.session
    RequestCatalog(self, session)
    local catalog = session.catalog or EMPTY
    if #catalog < 2 then return catalog end

    local preferred = CollectClassMaterials(session.offers or EMPTY)
    if #preferred == 0 then return catalog end
    local preferredIDs, sorted = {}, {}
    for _, row in ipairs(preferred) do preferredIDs[row.id] = true end
    for _, offer in ipairs(catalog) do
        if preferredIDs[offer.id] then sorted[#sorted + 1] = offer end
    end
    if #sorted == 0 or #sorted == #catalog then return catalog end
    for _, offer in ipairs(catalog) do
        if not preferredIDs[offer.id] then sorted[#sorted + 1] = offer end
    end
    return sorted
end

function Restock:GetClassPreset()
    local session = self:GetMerchant() and self.session
    if session then RequestCatalog(self, session) end
    local offers = session and session.offers or EMPTY
    local entries = {}
    for _, row in ipairs(CollectClassMaterials()) do
        local quote = offers[row.id] or row
        entries[#entries + 1] = {
            id = row.id, target = row.target,
            name = quote.name or ItemName(row.id) or tostring(row.id),
            icon = quote.icon or ItemIcon(row.id),
            price = quote.price, pack = quote.pack or 1,
        }
    end
    return entries
end

local function EntriesForRules(rules, offers, merchantOnly, listedItems)
    local entries = {}
    for id, rule in pairs(rules) do
        local offer = offers[id]
        if type(rule) == "table" and Integer(id, 1, math.huge) and Integer(rule.target, 1, MAX_TARGET)
            and (offer or not merchantOnly) then
            local quote = offer or rule
            local name = type(quote.name) == "string" and quote.name
                or type(rule.name) == "string" and rule.name
            local placeholder = tostring(id)
            if not name or name == placeholder then name = ItemName(id) or placeholder end
            local icon = quote.icon or rule.icon or ItemIcon(id)
            entries[#entries + 1] = {
                id = id, target = rule.target,
                name = name, icon = (type(icon) == "string" or type(icon) == "number") and icon or nil,
                price = Integer(quote.price, 1, math.huge), pack = Integer(quote.pack, 1, math.huge),
                soldHere = listedItems and listedItems[id],
            }
        end
    end
    table.sort(entries, function(a, b) return a.id < b.id end)
    return entries
end

function Restock:GetEntries(merchantOnly)
    local rules = self:GetRules()
    local session = self.session
    return EntriesForRules(rules, session and session.offers or EMPTY, merchantOnly, session and session.listedItems)
end

local function SourceRules(db, lists, guid)
    local record = lists and lists[guid]
    if type(record) == "table" and type(record.rules) == "table" then return record.rules end
    local legacy = LegacyLists(db)[guid]
    if type(legacy) == "table" then return legacy end
end

function Restock:MigrateLegacyLists()
    local global = self.options.getGlobal()
    if not global then return end
    local character = Guid("player")
    local lists = CharacterLists(global, false)
    self.options.visitLegacyLists(function(legacy)
        for guid, rules in pairs(legacy) do
            if type(guid) == "string" and type(rules) == "table" and not (lists and lists[guid]) then
                lists = lists or CharacterLists(global, true)
                local copy = CopyStoredRules(rules)
                lists[guid] = guid == character and CharacterRecord(copy) or { rules = copy }
            end
        end
    end)
end

function Restock:GetCopySources()
    local _, character, db, global = self:GetRules()
    if not (character and global) then return {} end
    local lists = CharacterLists(global, false) or EMPTY
    local sources, seen = {}, {}
    local known
    local class = PlayerClass()
    local legacy = LegacyLists(db)
    local function Add(guid)
        if type(guid) ~= "string" or guid == character or seen[guid] then return end
        seen[guid] = true
        local rules = SourceRules(db, lists, guid)
        if not rules or not next(rules) then return end
        local record = type(lists[guid]) == "table" and lists[guid] or EMPTY
        if not known and (not record.name or not record.class) then
            known = {}
            for _, row in ipairs(self.options.getKnownCharacters()) do
                if row.guid then known[row.guid] = row end
            end
        end
        local cached = known and known[guid] or EMPTY
        local name, realm = record.name or cached.name, record.realm or cached.realm
        name = type(name) == "string" and name or self:T("unknown_character"):format(guid:match("[^-]+$") or guid)
        if type(realm) == "string" and realm ~= "" then name = name .. " - " .. realm end
        local token = record.class or cached.class
        sources[#sources + 1] = { guid = guid, name = name, class = token, sameClass = class ~= nil and class == token }
    end
    for guid in pairs(lists) do Add(guid) end
    for guid in pairs(legacy) do Add(guid) end
    table.sort(sources, function(a, b)
        if a.sameClass ~= b.sameClass then return a.sameClass end
        if a.name ~= b.name then return a.name < b.name end
        return a.guid < b.guid
    end)
    return sources
end

function Restock:GetCopyEntries(guid)
    local _, character, db, global = self:GetRules()
    if not (character and global and type(guid) == "string" and guid ~= character) then return {} end
    local rules = SourceRules(db, CharacterLists(global, false), guid)
    return EntriesForRules(rules or EMPTY, EMPTY, false)
end

function Restock:NormalizePersonalData(data)
    if type(data) ~= "table" then return nil, "invalid_personal_data" end
    local rules = {}
    for id, rule in pairs(data) do
        if not Integer(id, 1, 2147483647) or type(rule) ~= "table" or not Integer(rule.target, 1, MAX_TARGET) then
            return nil, "invalid_personal_data"
        end
        local name = rule.name
        rules[id] = {
            target = rule.target,
            name = type(name) == "string" and #name <= 384 and not name:find("[%c|]") and name or nil,
            icon = Integer(rule.icon, 1, 2147483647),
            price = Integer(rule.price, 1, MAX_PORTABLE_PRICE),
            pack = Integer(rule.pack, 1, 2147483647),
        }
    end
    return rules
end

function Restock:CapturePersonalData()
    local character, global = Guid("player"), self.options.getGlobal()
    if not (character and global) then return nil, "personal_data_unavailable" end
    local rules = SourceRules(EMPTY, CharacterLists(global, false), character)
    if not rules then
        self.options.visitLegacyLists(function(legacy)
            if not rules and type(legacy[character]) == "table" then rules = legacy[character] end
        end)
    end
    return self:NormalizePersonalData(CopyStoredRules(rules or EMPTY))
end

function Restock:SnapshotPersonalData()
    local character, global = Guid("player"), self.options.getGlobal()
    if not (character and global) then return nil, "personal_data_unavailable" end
    local lists = CharacterLists(global, false)
    local record = lists and lists[character]
    local copy
    if type(record) == "table" and type(record.rules) == "table" then
        copy = { name = record.name, class = record.class, realm = record.realm, rules = CopyStoredRules(record.rules) }
    end
    return { character = character, record = copy, hadLists = lists ~= nil }
end

function Restock:RefreshPersonalData()
    local view = YUI.Components.MerchantRestockView
    if view then view:Hide() end
    self:StopBuying("pending")
    self:ScanCatalog()
    self:RefreshWindow()
    return true
end

function Restock:ApplyPersonalData(data, snapshot)
    local character, global = Guid("player"), self.options.getGlobal()
    if not (character and global and snapshot and snapshot.character == character) then
        return nil, "personal_data_unavailable"
    end
    local rules, code = self:NormalizePersonalData(data)
    if not rules then return nil, code end
    CharacterLists(global, true)[character] = CharacterRecord(rules)
    return self:RefreshPersonalData()
end

function Restock:RestorePersonalData(snapshot)
    local character, global = Guid("player"), self.options.getGlobal()
    if not (character and global and snapshot and snapshot.character == character) then
        return nil, "personal_data_unavailable"
    end
    local lists = CharacterLists(global, snapshot.record ~= nil)
    if lists then
        lists[character] = snapshot.record
        if not snapshot.hadLists and not next(lists) then global.MerchantRestockCharacters = nil end
    end
    return self:RefreshPersonalData()
end

function Restock:ClearPersonalData()
    local character, global = Guid("player"), self.options.getGlobal()
    if not (character and global) then return false end
    self.options.visitLegacyLists(function(legacy) legacy[character] = nil end)
    local lists = CharacterLists(global, false)
    if lists then
        lists[character] = nil
        if not next(lists) then global.MerchantRestockCharacters = nil end
    end
    return self:RefreshPersonalData()
end

function Restock:GetConfigIdentity()
    return self.options.getConfig()
end

function Restock:SaveRules(draft, configIdentity, copySource, useClassPreset)
    if type(draft) ~= "table" or not self.options.isEnabled() then return false end
    if configIdentity and configIdentity ~= self:GetConfigIdentity() then return false end
    local previous, character, db, global = self:GetRules()
    if not character or not global then return false end
    local lists = CharacterLists(global, false)
    local source = type(copySource) == "string" and copySource ~= character and SourceRules(db, lists, copySource) or EMPTY
    local preset = EMPTY
    if useClassPreset == true then
        preset = {}
        for _, entry in ipairs(self:GetClassPreset()) do preset[entry.id] = entry end
    end
    local offers = self:GetMerchant() and self.session.offers or EMPTY
    local rules = {}
    for id, target in pairs(draft) do
        local quote = offers[id] or source[id] or previous[id] or preset[id]
        if not (Integer(id, 1, math.huge) and Integer(target, 1, MAX_TARGET) and type(quote) == "table") then
            return false
        end
        rules[id] = RuleFromQuote(quote, target)
    end
    lists = lists or CharacterLists(global, true)
    lists[character] = CharacterRecord(rules)
    self:StopBuying("pending")
    self:RefreshWindow()
    return true
end

local function GetSettledSession(restock)
    local session = restock.session
    if session and session.done and restock.settlingReceipt ~= session then return session end
end

function Restock:GetStatus()
    local session = GetSettledSession(self)
    if session then return session.status, session.warning, session.statusReason end
end

function Restock:GetReceipt()
    local session = GetSettledSession(self)
    if session then return session.receipt end
end

function Restock:UpdateStatus()
    local session = GetSettledSession(self)
    if not session then return false end
    local shortfalls, warning, statusReason
    local rules, _, db = self:GetRules()
    for _, entry in ipairs(session.queue or EMPTY) do
        local reason = session.reasons[entry.id]
        if reason and not db.autoRestock then reason = "disabled" end
        if reason == "disabled" and db.autoRestock then reason = "pending" end
        local rule = rules[entry.id]
        if reason and rule and rule.target == entry.target then
            local current = BagCount(entry.id)
            if current and current < entry.target then
                local detail = reason == "pack" and self:T("pack"):format(entry.pack) or self:T(reason)
                local previousFailure = reason == "pending" and session.purchaseFailure or nil
                if previousFailure then detail = self:T("previous_purchase"):format(self:T(previousFailure)) end
                shortfalls = shortfalls or {}
                shortfalls[#shortfalls + 1] = self:T("shortfall"):format(entry.name, entry.target - current, detail)
                warning = warning or (reason ~= "disabled" and reason ~= "pending") or previousFailure ~= nil
                statusReason = statusReason or detail
            end
        end
    end
    local text = shortfalls and table.concat(shortfalls, " · ")
    local changed = session.status ~= text or session.warning ~= warning or session.statusReason ~= statusReason
    session.status, session.warning, session.statusReason = text, warning, statusReason
    return changed
end

local function HasWindowPosition(frame)
    return frame ~= nil and type(Read(frame.GetLeft, frame)) == "number"
        and type(Read(frame.GetBottom, frame)) == "number"
end

local function IsMerchantWindowClosed()
    local frame = _G.MerchantFrame
    return frame and Read(frame.IsShown, frame) == false
end

local function IsMerchantBuybackSelected()
    local frame = _G.MerchantFrame
    return frame and Integer(frame.selectedTab, 2, 2) ~= nil
end

function Restock:RefreshWindow()
    local session = self.session
    if session then
        local frame = self:GetMerchant()
        local filter = frame and frame.FilterDropdown
        session.frame = frame
        session.windowPositioned = HasWindowPosition(frame)
        session.width = frame and Read(frame.GetWidth, frame)
        session.filterLeft = filter and Read(filter.IsShown, filter) and Read(filter.GetLeft, filter) or nil
        session.native = frame and self:IsNativeAppearance(frame)
    end
    local view = YUI.Components.MerchantRestockView
    if view then view:Refresh(self) end
end

function Restock:OnWindowUpdate()
    local session = self.session
    if not session then return end
    local frame = self:GetMerchant()
    if not frame and session.queue then
        if IsMerchantWindowClosed() then self:Close(); return end
        if (not session.done or session.resumeAfterReceipt) and IsMerchantBuybackSelected() then
            self:StopBuying("pending")
        end
    end
    local filter = frame and frame.FilterDropdown
    if session.frame ~= frame or session.width ~= (frame and Read(frame.GetWidth, frame))
        or session.windowPositioned ~= HasWindowPosition(frame)
        or session.filterLeft ~= (filter and Read(filter.IsShown, filter) and Read(filter.GetLeft, filter) or nil)
        or session.native ~= (frame and self:IsNativeAppearance(frame)) then
        self:RefreshWindow()
    end
end

function Restock:OpenSettings(anchor, itemID)
    local view = YUI.Components.MerchantRestockView
    if not view or not self.options.isEnabled() then return end
    local session = self.session
    if session and session.done and session.catalogIncomplete and (session.catalogScans or 0) >= SHOP_RETRIES then
        session.catalogScans = nil
    end
    view:Open(self, anchor, itemID)
end

function Restock:Schedule(delay, callback)
    local session = self.session
    local timer = _G.C_Timer
    if not session or session.timer or self.settlingReceipt or not (timer and type(timer.NewTimer) == "function") then return end
    session.timer = timer.NewTimer(delay, function()
        if self.session ~= session then return end
        session.timer = nil
        callback(self)
    end)
end

local function CancelTimer(session)
    if session.timer then
        session.timer:Cancel()
        session.timer = nil
    end
end

local function Unlisten(restock, session)
    if session and session.listening then
        session.listening = nil
        YUI.Event:OffOwner(restock)
    end
end

local function RecordReceipt(session, offer, quantity, cost)
    local receipt = session.receipt
    if not receipt then
        receipt = { items = {}, total = 0 }
        session.receipt = receipt
    end
    local items = receipt.items
    local item = items[#items]
    if not item or item.id ~= offer.id then
        item = { id = offer.id, name = offer.name, icon = offer.icon, link = offer.link, quantity = 0 }
        items[#items + 1] = item
    end
    item.quantity = item.quantity + quantity
    receipt.total = receipt.total + cost
end

local function ObservePendingReceipt(session, moneyOnly)
    local pending = session.pending
    if not pending or pending.ignoreReceipt then return end
    local offer = pending.offer
    if not moneyOnly then
        local current = BagCount(pending.id)
        if current then
            local gain = math.min(pending.quantity, math.max(0, current - pending.before))
            pending.gain = math.max(pending.gain, gain)
        end
    end
    local balance = Integer(Read(_G.GetMoney), 0, math.huge)
    if balance then
        local debit = pending.balance - balance
        if debit > 0 and debit % offer.price == 0 then
            local quantity = debit / offer.price * offer.pack
            if quantity <= pending.quantity then pending.paid = math.max(pending.paid, quantity) end
        end
    end
    return pending
end

local function ConfirmPendingReceipt(session, allowPartial)
    local pending = ObservePendingReceipt(session)
    if not pending then return false end
    local quantity = pending.paid
    if quantity == 0 or pending.gain < quantity or (not allowPartial and quantity < pending.quantity) then return false end
    pending.received = quantity
    local offer = pending.offer
    RecordReceipt(session, offer, quantity, (quantity / offer.pack) * offer.price)
    return true
end

-- A closed window can settle before the delivery arrives. Reopening the same
-- vendor must not give that order a new deadline or a second authorization.
local function RememberUnconfirmed(restock, pending)
    if not pending or pending.received == pending.quantity or _G.GetTime() >= pending.deadline then return end
    restock.unconfirmed = restock.unconfirmed or {}
    restock.unconfirmed[pending.id] = {
        expected = pending.before + pending.quantity, deadline = pending.deadline,
    }
end

local function IsUnconfirmed(restock, id, count)
    local order = restock.unconfirmed and restock.unconfirmed[id]
    if not order then return false end
    if _G.GetTime() < order.deadline and (count or BagCount(id) or 0) < order.expected then return true end
    restock.unconfirmed[id] = nil
    return false
end

local function FinishReceiptSettlement(restock, allowResume)
    local session = restock.settlingReceipt
    if not session then return end
    restock.settlingReceipt = nil
    CancelTimer(session)
    Unlisten(restock, session)
    local pending = session.pending
    RememberUnconfirmed(restock, pending)
    session.pending = nil
    local canResume = allowResume and session.resumeAfterReceipt and pending and pending.received == pending.quantity
    session.resumeAfterReceipt = nil
    if restock.session == session then
        if canResume then
            local block, waitingForMerchant = restock:GetPurchaseBlockReason()
            if waitingForMerchant then block = nil end
            session.purchaseFailure = nil
            for index = session.position, #session.queue do
                session.reasons[session.queue[index].id] = block
            end
            if not block then
                session.done = false
                restock:Schedule(0, restock.Advance)
                return
            end
        end
        restock:UpdateStatus()
        restock:RefreshWindow()
    else
        if restock.session and pending and pending.received ~= pending.quantity then
            restock.session.unconfirmedItem = pending.id
        end
        restock:Wake()
    end
end

local function CompleteSettlement(restock, session)
    if restock.settlingReceipt ~= session then return end
    session.timer = nil
    ConfirmPendingReceipt(session, true)
    FinishReceiptSettlement(restock, true)
end

local function WakeReceipt(restock, session)
    local pending = session.pending
    if not pending or pending.waking or pending.gain < pending.quantity or pending.paid < pending.quantity then return end
    if session ~= restock.settlingReceipt then
        if not session.done and pending.checks > 0 and not session.merchantChecks then
            pending.waking = true
            CancelTimer(session)
            restock:Schedule(0, restock.Verify)
        end
        return
    end
    pending.waking = true
    CancelTimer(session)
    session.timer = _G.C_Timer.NewTimer(0, function() CompleteSettlement(restock, session) end)
end

local function OnMoneyChanged()
    local session = Restock.settlingReceipt or Restock.session
    if session and session.pending and (session == Restock.settlingReceipt or Restock:IsSameMerchant()) then
        ObservePendingReceipt(session, true)
        WakeReceipt(Restock, session)
    end
end

local function SettleReceipt(restock, session, grace)
    local pending = session.pending
    local timer = _G.C_Timer
    if not pending or not (timer and type(timer.NewTimer) == "function") then
        session.pending = nil
        Unlisten(restock, session)
        return
    end

    -- Observe before stopping, but finalize outside any native purchase callbacks.
    ObservePendingReceipt(session)
    local checks = grace and ACK_ATTEMPTS or math.max(1, ACK_ATTEMPTS - pending.checks)
    local delay = checks * ACK_INTERVAL
    if session.resumeAfterReceipt then
        delay = math.max(0, pending.deadline - _G.GetTime())
    end
    restock.settlingReceipt = session
    session.timer = timer.NewTimer(delay, function() CompleteSettlement(restock, session) end)
end

function Restock:Close(disabled)
    local session = self.session
    self.session = nil
    if session and self.settlingReceipt ~= session then CancelTimer(session) end
    Unlisten(self, session)
    Unlisten(self, self.settlingReceipt)
    local view = YUI.Components.MerchantRestockView
    if disabled and view then view:Hide() else self:RefreshWindow() end
    if disabled then
        if session and session ~= self.settlingReceipt then RememberUnconfirmed(self, session.pending) end
        FinishReceiptSettlement(self)
    elseif session and self.settlingReceipt ~= session then
        SettleReceipt(self, session)
    end
end

function Restock:StopBuying(reason, resumeAfterReceipt)
    local session = self.session
    if not session then return end
    session.resumeAfterReceipt = resumeAfterReceipt
    if not resumeAfterReceipt then Unlisten(self, session) end
    if session.done then return end
    CancelTimer(session)
    session.done = true
    for index = session.position or 1, #(session.queue or EMPTY) do
        local entry = session.queue[index]
        session.reasons[entry.id] = session.reasons[entry.id] or reason
    end
    SettleReceipt(self, session, resumeAfterReceipt or session.purchaseFailure ~= nil)
    if self.settlingReceipt ~= session then
        self:UpdateStatus()
        self:RefreshWindow()
    end
end

function Restock:IsSameMerchant()
    if not self.session then return false end
    local guid = Guid("npc")
    return not guid or not self.session.guid or guid == self.session.guid
end

function Restock:IsBuying(itemID)
    local session = self.session
    return self.settlingReceipt ~= nil or (session and session.queue and not session.done)
        or (itemID and IsUnconfirmed(self, itemID))
end

function Restock:Open(allowBuy)
    if not (self.options and self.options.isEnabled()) or self:IsSameMerchant() then return end
    if self.session then self:Close() end
    self.session = { guid = Guid("npc"), buyOnOpen = allowBuy == true, reasons = {}, shopTries = 0 }
    if self.unconfirmed then
        local now = _G.GetTime()
        for id, order in pairs(self.unconfirmed) do
            if now >= order.deadline then self.unconfirmed[id] = nil end
        end
    end
    local settling = self.settlingReceipt
    if settling then
        -- Only the old payment may unblock this visit. Do not restore its error listener.
        if YUI.Event and not settling.listening then
            YUI.Event:On("PLAYER_MONEY", OnMoneyChanged, self)
            settling.listening = true
        end
        ObservePendingReceipt(settling)
        WakeReceipt(self, settling)
        return
    end
    self:Schedule(0, self.Prepare)
end

function Restock:Wake()
    local session = self.session
    if session and not session.done and not session.queue then self:Schedule(0, self.Prepare) end
end

function Restock:OnSwitchChanged()
    if not self.options.getConfig().autoRestock then self:StopBuying("disabled") end
    self:UpdateStatus()
    self:RefreshWindow()
end

function Restock:OnExternalPurchase()
    if self.issuing then return end
    local session = self.session
    local settling = self.settlingReceipt
    -- Later bag and balance changes can belong to this manual transaction.
    if settling and settling.pending then settling.pending.ignoreReceipt = true end
    if session and session.pending then session.pending.ignoreReceipt = true end
    if session then self:StopBuying("pending") end
end

function Restock:Prepare()
    local session = self.session
    local rules = self:GetRules()
    local frame = self:GetMerchant()
    session.shopTries = session.shopTries + 1
    local positioned = HasWindowPosition(frame)
    if frame and (session.frame ~= frame or session.windowPositioned ~= positioned) then self:RefreshWindow() end
    if not positioned or (next(rules) and not self:ScanCatalog()) or session.catalogIncomplete then
        if session.shopTries < SHOP_RETRIES then
            self:Schedule(SHOP_RETRY_INTERVAL, self.Prepare)
            return
        end
        if frame and not positioned and next(rules) then self:ScanCatalog() end
    end
    self:RefreshWindow()
    if not frame or not next(rules) then self:StopBuying(); return end
    if self.options.isSelling() then return end

    session.guid = session.guid or Guid("npc")
    session.rules = rules
    session.queue = self:GetEntries(true)
    session.position = 1
    if not self.options.getConfig().autoRestock then self:StopBuying("disabled"); return end
    if not session.buyOnOpen then self:StopBuying("pending"); return end
    self:Advance()
end

function Restock:GetPurchaseBlockReason()
    local session = self.session
    if not self.options.isEnabled() or self:GetRules() ~= session.rules or self.options.isSelling()
        or self.options.isManualBuying() then return "pending" end
    if self.options.getConfig().autoRestock ~= true then return "disabled" end
    local combatOK, inCombat = pcall(_G.InCombatLockdown)
    if not combatOK or not IsPublic(inCombat) then return "unavailable" end
    if inCombat then return "combat" end
    local guid = Guid("npc")
    if guid and session.guid and guid ~= session.guid then return "pending" end
    if not self:GetMerchant() then
        if IsMerchantWindowClosed() or IsMerchantBuybackSelected() then return "pending" end
        return "merchant_unavailable", true
    end
    if not guid then return "merchant_unavailable", true end
    session.guid = session.guid or guid
    session.merchantChecks = nil
end

local function WaitForMerchant(restock, callback)
    local session = restock.session
    local checks = (session.merchantChecks or 0) + 1
    if checks >= SHOP_RETRIES then return false end
    session.merchantChecks = checks
    restock:Schedule(SHOP_RETRY_INTERVAL, callback)
    return true
end

local function PlanChunk(offer, deficit)
    local pack = offer.pack
    if deficit < pack then return nil, "pack" end
    if offer.stock == 0 then return nil, "sold_out" end
    if offer.stock > 0 and pack > 1 then return nil, "limited_pack" end
    local money = Integer(Read(_G.GetMoney), 0, math.huge)
    if not money then return nil, "unavailable" end
    local affordable = math.floor(money / offer.price) * pack
    if affordable < pack then return nil, "money" end
    if not offer.purchasable then return nil, "unavailable", nil, true end
    local limit = Integer(Read(_G.GetMerchantItemMaxStack, offer.index), 1, math.huge)
    local highPrice = Integer(_G.MERCHANT_HIGH_PRICE_COST, 1, math.huge)
    if not limit or not highPrice then return nil, "unavailable", nil, not limit end
    if offer.price >= highPrice then return nil, "confirm" end
    if offer.stock >= 0 then limit = math.min(limit, offer.stock) end
    local quantity = math.floor(math.min(deficit, affordable, limit, MAX_CHUNK) / pack) * pack
    if quantity < pack then return nil, "unavailable" end
    return quantity, nil, money
end

function Restock:Advance()
    local session = self.session
    if not session or session.done or session.pending then return end
    local block, waitingForMerchant = self:GetPurchaseBlockReason()
    if block then
        if waitingForMerchant and WaitForMerchant(self, self.Advance) then return end
        if IsMerchantWindowClosed() or not self:IsSameMerchant() then self:Close(); return end
        self:StopBuying(block)
        return
    end
    while session.position <= #session.queue do
        local entry = session.queue[session.position]
        local current = BagCount(entry.id)
        local reason, retry
        if not current then
            reason = "unavailable"
        elseif session.unconfirmedItem == entry.id or IsUnconfirmed(self, entry.id, current)
            or (self.options.isBatchPending and self.options.isBatchPending(entry.id)) then
            reason = "unconfirmed"
        elseif current < entry.target then
            local previousOffer = session.offers[entry.id]
            local offer
            if previousOffer then offer, retry = ReadOffer(previousOffer.index) end
            if offer and offer.id == entry.id and offer.price == entry.price and offer.pack == entry.pack then
                local quantity, balance
                -- A transient lower count must never authorize replacement of an issued order.
                entry.remaining = math.min(entry.remaining or entry.target, entry.target - current)
                if entry.remaining > 0 then
                    quantity, reason, balance, retry = PlanChunk(offer, entry.remaining)
                else
                    reason = "pending"
                end
                if quantity then
                    entry.remaining = entry.remaining - quantity
                    entry.offerChecks = nil
                    self:Buy(offer, current, quantity, balance)
                    return
                end
            else
                reason = "unavailable"
            end
        end
        if retry and (entry.offerChecks or 0) < SHOP_RETRIES then
            entry.offerChecks = (entry.offerChecks or 0) + 1
            self:Schedule(SHOP_RETRY_INTERVAL, self.Advance)
            return
        end
        session.reasons[entry.id] = reason
        session.position = session.position + 1
    end
    self:StopBuying()
end

local function OnError(_, errorID, message)
    local session = Restock.session
    if not session or not session.pending then return end
    local reason = Restock.options.getPurchaseError(errorID, message)
    if reason then Restock:FailPurchase(reason) end
end

function Restock:FailPurchase(reason)
    local session = self.session
    if session.pending then
        session.reasons[session.pending.id] = reason
    end
    session.purchaseFailure = reason
    self:StopBuying("pending", reason == "unconfirmed")
end

function Restock:Buy(offer, current, quantity, balance)
    local session = self.session
    session.pending = {
        id = offer.id, offer = offer, before = current, quantity = quantity,
        deadline = _G.GetTime() + RECEIPT_TIMEOUT,
        balance = balance, checks = 0, gain = 0, paid = 0,
    }
    if not session.listening and YUI.Event then
        YUI.Event:On("UI_ERROR_MESSAGE", OnError, self)
        YUI.Event:On("PLAYER_MONEY", OnMoneyChanged, self)
        session.listening = true
    end
    self.issuing = session
    local ok = pcall(_G.BuyMerchantItem, offer.index, quantity)
    self.issuing = nil
    if session.done or self.session ~= session then return end
    if not ok then self:FailPurchase("unavailable"); return end
    self:Schedule(ACK_INTERVAL, self.Verify)
end

function Restock:Verify()
    local session = self.session
    local pending = session.pending
    if not pending then return end
    local block, waitingForMerchant = self:GetPurchaseBlockReason()
    if block then
        if waitingForMerchant and WaitForMerchant(self, self.Verify) then return end
        if IsMerchantWindowClosed() or not self:IsSameMerchant() then self:Close(); return end
        self:StopBuying(block)
        return
    end
    if ConfirmPendingReceipt(session) then
        session.pending = nil
        self:Advance()
        return
    end
    pending.checks = pending.checks + 1
    if pending.checks >= ACK_ATTEMPTS then
        self:FailPurchase("unconfirmed")
    else
        self:Schedule(ACK_INTERVAL, self.Verify)
    end
end

function Restock:OnBagChanged()
    local session = self.session
    local settling = self.settlingReceipt
    if settling then
        ObservePendingReceipt(settling)
        WakeReceipt(self, settling)
    end
    if session and session ~= settling and session.pending and self:IsSameMerchant() then
        ObservePendingReceipt(session)
        WakeReceipt(self, session)
    elseif session and session.done and session.status and self:UpdateStatus() then
        self:RefreshWindow()
    end
end
