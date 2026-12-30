local YUI = _G.YUI
local YAB = YUI and YUI.YActionBar
local Client = YAB and YAB.Client
if not (Client and Client.id == "forever" and Client.itemBars == true and YUI.API) then return end

local Item, Security = YUI.API.Item, YUI.API.Security
local IsSecret = Security.IsSecretValue
local items, weapons, byEnchant, byAura = {}, {}, {}, {}
local Consumables = { items = items, weapons = weapons, scrollOrder = {} }
YAB.ItemBarConsumables = Consumables

-- Forever 1.60.1.71619, ItemEffect -> SpellEffect. Within each family use
-- potency, not required level: the level-1 and level-30 lesser oils are equal.
-- Item, required level, use spell, temporary enchant, icon, subclass mask.
-- Oils use inventory mask 6430720 (13, 17, 21, 22) instead.
local function RegisterFamily(rows)
    local ids = {}
    for index, row in ipairs(rows) do
        local id, enchant = row[1], row[4]
        local spec = { id = id, minLevel = row[2], spellID = row[3], enchantID = enchant, icon = row[5], weaponMask = row[6] }
        items[id], weapons[#weapons + 1], ids[index] = spec, spec, id
        -- Use the canonical ID for display, keeping the exact carried ID for the action.
        byEnchant[enchant] = byEnchant[enchant] or spec
    end
    return ids
end

local stones = RegisterFamily({
    {12404,35,16138,1643,135252,33219}, {12643,35,16622,1703,135259,9264},
    {7964,25,9900,483,135251,33219},    {7965,25,9903,484,135258,9264},
    {2871,15,2830,14,135250,33219},     {3241,15,3114,21,135257,9264},
    {2863,5,2829,13,135249,33219},      {3240,5,3113,20,135256,9264},
    {2862,1,2828,40,135248,33219},      {287978,1,2828,40,135248,33219},
    {3239,1,3112,19,135255,9264},
    {18262,50,22756,2506,135228,42483}, {287980,1,22756,2506,135228,42483},
    {23122,50,28891,2684,135249,1097203}, {211845,0,430392,7098,134417,42483},
})
local mana = RegisterFamily({
    {20748,45,25123,2629,134722}, {20747,40,25120,2625,134879}, {20745,20,25118,2624,134878},
})
local wizard = RegisterFamily({
    {20749,45,25122,2628,134727}, {20750,40,25121,2627,134726}, {20746,30,25119,2626,134725},
    {287979,1,25119,2626,134725}, {20744,5,25117,2623,134711},
})
local undead = RegisterFamily({{23123,50,28898,2685,134806}})

-- Both bars filter these shared orders without sorting on bag or equipment events.
local function WeaponOrder(...)
    local order = {}
    for _, family in ipairs({...}) do
        for _, id in ipairs(family) do order[#order + 1] = id end
    end
    return order
end
local stonesFirst = WeaponOrder(stones, mana, wizard, undead)
local wizardFirst = WeaponOrder(wizard, mana, undead, stones)
local manaFirst = WeaponOrder(mana, wizard, undead, stones)
function Consumables:WeaponOrder(class)
    if class == "MAGE" or class == "WARLOCK" then return wizardFirst end
    if class == "PRIEST" then return manaFirst end
    return stonesFirst
end

-- One row per stat, four (item, required level, aura) triples.
for index, row in ipairs({
    {"strength",   954,10,8118, 2289,25,8119, 4426,40,8120, 10310,55,12179},
    {"agility",   3012,10,8115, 1477,25,8116, 4425,40,8117, 10309,55,12174},
    {"stamina",   1180, 5,8099, 1711,20,8100, 4422,35,8101, 10307,50,12178},
    {"intellect",  955, 5,8096, 2290,20,8097, 4419,35,8098, 10308,50,12176},
    {"spirit",    1181, 1,8112, 1712,15,8113, 4424,30,8114, 10306,45,12177},
    {"protection",3013, 1,8091, 1478,15,8094, 4421,30,8095, 10305,45,12175},
}) do
    Consumables.scrollOrder[index] = row[1]
    for rank = 1, 4 do
        local i = rank * 3
        local id, level, spell = row[i - 1], row[i], row[i + 1]
        local spec = { id = id, minLevel = level, spellID = spell, scroll = row[1], rank = rank }
        items[id], byAura[spell] = spec, spec
    end
end

local function Number(value)
    if not IsSecret(value) and type(value) == "number" and value > -math.huge and value < math.huge then
        return value
    end
end

local function Readable(value)
    if IsSecret(value) or type(value) ~= "table" then return false end
    local accessible = Security.CanAccessTable(value)
    return accessible == true or accessible == nil and not canaccesstable
end

function Consumables:ScrollKey(itemID)
    local spec = items[Number(itemID)]
    return spec and spec.scroll
end

-- Keep item counts and actual charges separate. Never multiply bottles by
-- the static charge capacity, or include banked items.
function Consumables:ReadUses(itemID)
    local spec = items[Number(itemID)]
    if not spec or spec.scroll or spec.weaponMask or not Item.GetCount then return nil end
    local ok, count = pcall(Item.GetCount, itemID, false, true, false, false)
    count = ok and Number(count)
    -- Item.GetCount uses 0 for an absent native API.
    if count == 0 and not (GetItemCount or C_Item and C_Item.GetItemCount) then return nil end
    if count and count >= 0 and count % 1 == 0 then return count end
end

-- Return the equipped weapon's single subclass bit, or nil for a non-weapon.
local function WeaponBit(hand)
    local ok, id = pcall(Item.GetInventoryItemID, "player", hand)
    if not ok or IsSecret(id) then return nil, true end
    if not id or id == 0 then return nil, false end
    if not Number(id) or id < 1 then return nil, true end
    local read, _, _, _, loc, icon, class, subclass = pcall(Item.GetInfoInstant, id)
    if not read or IsSecret(loc) or not Number(class) then return nil, true end
    if class ~= 2 then return nil, false end
    if not loc or loc == "" then return nil, true end
    if not (loc == "INVTYPE_WEAPON" or hand == 16 and (loc == "INVTYPE_2HWEAPON" or loc == "INVTYPE_WEAPONMAINHAND")
        or hand == 17 and loc == "INVTYPE_WEAPONOFFHAND") then return nil, false end
    if not Number(subclass) or subclass < 0 or subclass > 31 or subclass % 1 ~= 0 then return nil, true end
    return 2 ^ subclass, false, id, icon
end

-- Read only the hovered hand. Prefer the equipped link's actual suffix over
-- the base item name. A restricted or empty slot must not reuse old gear.
function Consumables:ReadWeaponTarget(hand)
    if hand ~= 16 and hand ~= 17 then return end
    local bit, _, id, icon = WeaponBit(hand)
    if not bit then return end
    local ok, link = pcall(Item.GetInventoryItemLink, "player", hand)
    local name
    if ok and not IsSecret(link) and type(link) == "string" then
        name = link:match("|h%[(.-)%]|h")
    end
    if not name or name == "" then
        ok, name = pcall(Item.GetNameByID, id)
        if not ok or IsSecret(name) or type(name) ~= "string" or name == "" then name = nil end
    end
    local hasIcon, texture = pcall(Item.GetInventoryItemTexture, "player", hand)
    local hasQuality, quality = pcall(Item.GetInventoryItemQuality, "player", hand)
    local equipped = hasIcon and Number(texture)
    icon = Number(icon)
    return equipped and equipped > 0 and equipped or icon and icon > 0 and icon or nil,
        name, hasQuality and Number(quality) or nil
end

local function Fits(spec, bit)
    return bit and (not spec.weaponMask or spec.weaponMask % (bit * 2) >= bit)
end
Consumables.FitsWeapon = Fits

local function Append(entries, source, hand, uses)
    entries[#entries + 1] = { id = source.id, name = source.name, icon = source.icon, link = source.link,
        level = source.level, quality = source.quality, count = source.count, uses = uses, hand = hand,
        spellID = source.spellID, enchantID = source.enchantID }
end

local function SameHand(before, after)
    if not before or #before ~= #after then return false end
    for i, entry in ipairs(before) do
        if entry.id ~= after[i].id or entry.uses ~= after[i].uses then return false end
    end
    return true
end

-- Refilter the last carried stock on PLAYER_EQUIPMENT_CHANGED (16/17).
-- No bag traversal, no persistent copy of the inventory or equipped state.
function Consumables:RefreshHands(snapshot)
    local stock = snapshot and snapshot.weaponStock
    if not stock then return false, false end
    local main, pending = WeaponBit(16)
    local off, offPending = WeaponBit(17)
    local mainHand, offHand = {}, {}
    for _, id in ipairs(snapshot.weaponOrder or stonesFirst) do
        local source = stock[id]
        if source then
            local spec = items[id]
            local fitsMain, fitsOff = Fits(spec, main), Fits(spec, off)
            if fitsMain or fitsOff then
                local ok, usable = pcall(Item.IsUsable, source.link or source.id)
                if not ok or IsSecret(usable) or type(usable) ~= "boolean" then
                    pending = true
                elseif usable then
                    local uses = self:ReadUses(source.id)
                    if fitsMain then Append(mainHand, source, 16, uses) end
                    if fitsOff then Append(offHand, source, 17, uses) end
                end
            end
        end
    end
    local changed = not SameHand(snapshot.mainHand, mainHand) or not SameHand(snapshot.offHand, offHand)
    if changed then snapshot.mainHand, snapshot.offHand = mainHand, offHand end
    return changed, pending or offPending
end

local enchantBuffer = { temporary = {}, imbue = {} }
local function ReadHand(hand, now, previous)
    local fallback = previous and previous.expirationTime > now and previous or nil
    local bit, pending = WeaponBit(hand)
    if pending then return fallback, true end
    if not bit or not Item.ReadWeaponEnchants then return end
    local read = Item.ReadWeaponEnchants(hand, enchantBuffer)
    local effect = Readable(read) and read.temporary
    -- A restricted read cannot disprove the last confirmed coating. The
    -- caller invalidates this fallback on a change to this equipment slot.
    if not Readable(effect) or IsSecret(effect.hasEnchant) or type(effect.hasEnchant) ~= "boolean" then
        return fallback, true
    end
    if not effect.hasEnchant then return end
    if not Number(effect.enchantID) then return fallback, true end
    local spec = byEnchant[Number(effect.enchantID)]
    local remaining = Number(effect.remainingMS)
    if not spec or not Fits(spec, bit) then return end
    if not remaining then return fallback and fallback.enchantID == spec.enchantID and fallback or nil, true end
    if remaining <= 0 then return end
    local ok, name = pcall(Item.GetNameByID, spec.id)
    if not ok or IsSecret(name) or type(name) ~= "string" or name == "" then
        local spell = YUI.API.Spell
        ok, name = pcall(spell and spell.GetName, spec.spellID)
        if not ok or IsSecret(name) or type(name) ~= "string" or name == "" then
            name = fallback and fallback.id == spec.id and fallback.name or nil
        end
    end
    local seconds = remaining / 1000
    return { id = spec.id, name = name, icon = spec.icon, hand = hand, spellID = spec.spellID,
        enchantID = spec.enchantID, duration = seconds, expirationTime = now + seconds }
end

function Consumables:ReadWeapons(now, previous, resetMain, resetOff)
    if not Number(now) then return {} end
    local main, mainPending = ReadHand(16, now, not resetMain and previous and previous.mainHand)
    local off, offPending = ReadHand(17, now, not resetOff and previous and previous.offHand)
    return { mainHand = main, offHand = off }, mainPending or offPending
end

-- Called from the existing player HELPFUL pass with a public aura and ID.
-- Shared icons and similarly named class buffs are not evidence.
function Consumables:CollectScrollAura(result, aura, id, now)
    local spec = byAura[id]
    if not spec then return true end
    local expiry = Number(aura.expirationTime)
    if not expiry or expiry <= 0 then return false end
    local old = result[spec.scroll]
    if expiry > now and (not old or spec.rank > old.rank
        or spec.rank == old.rank and expiry > old.expirationTime) then
        result[spec.scroll] = { id = spec.id, rank = spec.rank, spellID = id,
            expirationTime = expiry, duration = Number(aura.duration) }
    end
    return true
end

function Consumables:ReadScrolls(now)
    if not Number(now) then return {}, false end
    local _, _, _, _, scrolls, confirmed = YAB.ConsumableData.GetAuras(false, false, now)
    return scrolls, confirmed
end
