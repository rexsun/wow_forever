local YUI = _G.YUI
local YAB = YUI and YUI.YActionBar
local Client = YAB and YAB.Client
if not (Client and Client.itemBars == true) then return end

local Item, Security = YUI.API.Item, YUI.API.Security
local Number, String, Boolean = Security.SafeNumber, Security.SafeString, Security.SafeBoolean
local Equipment = {}
YAB.ItemBarEquipment = Equipment

local FIRST_TRINKET, LAST_TRINKET = 13, 14
local SWAP_CONFIRMATION_WINDOW = 5
local SLOT_NAMES = {
    [0] = "AMMOSLOT", "HEADSLOT", "NECKSLOT", "SHOULDERSLOT", "SHIRTSLOT", "CHESTSLOT",
    "WAISTSLOT", "LEGSSLOT", "FEETSLOT", "WRISTSLOT", "HANDSSLOT", "FINGER0SLOT", "FINGER1SLOT",
    "TRINKET0SLOT", "TRINKET1SLOT", "BACKSLOT", "MAINHANDSLOT", "SECONDARYHANDSLOT", "RANGEDSLOT", "TABARDSLOT",
}
local pending
local requested = {}

local function Read(fn, ...)
    if type(fn) ~= "function" then return nil, false end
    local ok, value = pcall(fn, ...)
    if ok and not Security.IsSecretValue(value) then return value, true end
    return nil, false
end

local function ReadableTable(value)
    if Security.IsSecretValue(value) or type(value) ~= "table" then return false end
    local accessible = Security.CanAccessTable(value)
    return accessible == true or accessible == nil and not canaccesstable
end

local function Positive(value)
    local number = Number(value)
    if number and number > 0 then return number end
end

local function ReadIdentity(id, link, quality)
    local info, readable = Read(Item.GetInfo, link or id)
    local uncached = readable and info == nil
    if not ReadableTable(info) then info = nil end
    return {
        id = id,
        link = link,
        name = info and String(info.name) or link and link:match("|h%[(.-)%]|h"),
        quality = quality or info and Number(info.quality),
        icon = info and Positive(info.texture),
    }, info, uncached
end

local function InventoryID(slot)
    if type(GetInventoryItemID) ~= "function" then return nil, false end
    local id, readable = Read(Item.GetInventoryItemID, "player", slot)
    local publicID = Positive(id)
    return publicID, readable and (id == nil or id == 0 or publicID ~= nil)
end

local function InventoryIdentity(slot, id)
    local link = String((Read(Item.GetInventoryItemLink, "player", slot)))
    local quality = Number((Read(Item.GetInventoryItemQuality, "player", slot)))
    return ReadIdentity(id, link, quality)
end

local function BagInfo(bag, slot)
    local info, readable = Read(C_Container and C_Container.GetContainerItemInfo, bag, slot)
    if ReadableTable(info) then return info, true end
    return nil, readable and info == nil
end

local function ReadGUID(bag, slot)
    if not (C_Item and C_Item.GetItemGUID) then return nil end
    local location = bag ~= nil and { bagID = bag, slotIndex = slot } or { equipmentSlotIndex = slot }
    return String((Read(C_Item.GetItemGUID, location)))
end

local function CanWear(id, required, playerLevel)
    if required == nil then return false end
    if required > 0 and (playerLevel or Number((Read(UnitLevel, "player"))) or 0) < required then return false end
    return Boolean((Read(C_PlayerInfo and C_PlayerInfo.CanUseItem, id))) == true
end

local function IsCarriedBag(bag)
    local last = NUM_TOTAL_EQUIPPED_BAG_SLOTS or NUM_BAG_SLOTS or 4
    return bag and bag >= 0 and bag <= last and bag % 1 == 0
end

local function ReadLocation(packed)
    if not packed or packed <= 1 then return nil end
    local location = Read(EquipmentManager_GetLocationData, packed)
    if ReadableTable(location) then return location end

    -- The shared decoder's TOC entry excludes Camelot. Its packed layout is
    -- defined by the same FrameXML constants used by the native flyout.
    local player, bags, bank = ITEM_INVENTORY_LOCATION_PLAYER, ITEM_INVENTORY_LOCATION_BAGS, ITEM_INVENTORY_LOCATION_BANK
    local offset = ITEM_INVENTORY_BAG_BIT_OFFSET
    if not (player and bags and bank and offset) or packed >= bank * 2 then return nil end
    local isPlayer = packed % (player * 2) >= player
    local isBank = packed % (bank * 2) >= bank
    local isBags = packed % (bags * 2) >= bags
    local slot = packed - (isPlayer and player or isBank and bank or 0)
    local bag
    if isBags then
        local width = 2 ^ offset
        slot = slot - bags
        bag, slot = math.floor(slot / width), slot % width
        if isBank then bag = bag + (ITEM_INVENTORY_BANK_BAG_OFFSET or 0) end
    end
    return { isPlayer = isPlayer, isBank = isBank, isBags = isBags, bag = bag, slot = slot }
end

local function ReadSet(api, id)
    if type(api.GetEquipmentSetInfo) ~= "function" then return nil end
    local ok, name, icon, setID, equipped, _, _, _, lost = pcall(api.GetEquipmentSetInfo, id)
    if not ok then return nil end
    name = String(name)
    equipped = Boolean(equipped)
    if not name or name == "" or Number(setID) ~= id or equipped == nil then return nil end
    return { id = id, name = name, icon = Number(icon), isEquipped = equipped, missing = Number(lost) }
end

local function TrackItemData(id, incomplete, uncached)
    if uncached then Item.RequestDataWithRetry(id, requested) end
    local request = requested[id]
    if request then
        request.seen = true
        request.incomplete = request.incomplete or incomplete
    end
end

function Equipment.OnItemDataLoadResult(itemID, success, snapshot)
    local id, loaded = Positive(itemID), Boolean(success)
    local request = id and requested[id]
    if request and loaded ~= nil then
        request.waiting = false
        return loaded
    end
    -- A successful external load can replace metadata without changing the link.
    if loaded and id and snapshot and Client.id == "forever" then
        for i = 1, 2 do
            local worn = snapshot.trinkets[i]
            if worn and worn.id == id then return true end
        end
        for _, entry in ipairs(snapshot.candidates) do
            if entry.id == id then return true end
        end
    end
    return false
end

local function ExpirePending()
    if not (pending and pending.deadline) then return end
    local now = Number((Read(GetTime)))
    if now and now >= pending.deadline then pending = nil end
end

local function BeginSwap(request)
    local now = Number((Read(GetTime)))
    request.deadline = now and now + SWAP_CONFIRMATION_WINDOW
    pending = request
end

local function ConfirmCandidate(entry, raw, playerLevel)
    if not (entry.guid and entry.guid ~= "" and entry.link and entry.link ~= "" and entry.name and entry.level
        and entry.minLevel and entry.icon and entry.quality) then return false end
    if not raw or Positive(raw.itemID) ~= entry.id or String(raw.hyperlink) ~= entry.link
        or Number(raw.iconFileID) ~= entry.icon or Number(raw.quality) ~= entry.quality
        or ReadGUID(entry.bag, entry.slot) ~= entry.guid then return false end
    local locked = Boolean(raw.isLocked)
    if locked == nil or locked ~= entry.locked then return false end
    if locked then return entry.usable == false, playerLevel end
    if entry.minLevel > 0 and not playerLevel then
        playerLevel = Positive((Read(UnitLevel, "player")))
        if not playerLevel then return false end
    end
    if entry.minLevel > 0 and playerLevel < entry.minLevel then return entry.usable == false, playerLevel end
    local allowed = Boolean((Read(C_PlayerInfo and C_PlayerInfo.CanUseItem, entry.id)))
    return allowed ~= nil and allowed == entry.usable, playerLevel
end

function Equipment.CollectCandidates(result, previous)
    local indexed, seen = {}, {}
    local reused, playerLevel = 0
    -- The shared bag pass may not know the total. Still enumerate BOTH native
    -- indexes. Reuse only matching entries in the locations they actually return.
    if previous then
        for _, entry in ipairs(previous) do seen[entry.bag .. ":" .. entry.slot] = entry end
    end
    local dataPending = false
    for destination = FIRST_TRINKET, LAST_TRINKET do
        local _, readable = Read(GetInventoryItemsForSlot, destination, indexed)
        if not readable or not ReadableTable(indexed) then
            dataPending = true
            break
        end
        for packed in pairs(indexed) do
            local location = ReadLocation(Number(packed))
            local bag = location and Number(location.bag)
            local slot = location and Positive(location.slot)
            if slot and IsCarriedBag(bag) and Boolean(location.isBags) == true and Boolean(location.isBank) == false then
                local key = bag .. ":" .. slot
                local old = seen[key]
                if old ~= true then
                    seen[key] = true
                    local raw, bagReadable = BagInfo(bag, slot)
                    local id = raw and Positive(raw.itemID)
                    local matches
                    if old and id then matches, playerLevel = ConfirmCandidate(old, raw, playerLevel) end
                    if matches then
                        result[#result + 1] = old
                        reused = reused + 1
                    elseif not bagReadable or raw and not id then
                        dataPending = true
                    elseif id then
                        local entry, info, uncached = ReadIdentity(id, String(raw.hyperlink), Number(raw.quality))
                        local equipLoc = info and String(info.equipLoc)
                        local required = info and Number(info.minLevel)
                        local incomplete = not equipLoc or not required
                        TrackItemData(id, incomplete, uncached)
                        if equipLoc == nil or equipLoc == "INVTYPE_TRINKET" then
                            entry.bag, entry.slot = bag, slot
                            entry.icon = Number(raw.iconFileID)
                            entry.level = Positive((Read(Item.GetLevel, entry.link or id)))
                            entry.guid = ReadGUID(bag, slot)
                            if not incomplete then entry.minLevel = required end
                            entry.locked = Boolean(raw.isLocked)
                            entry.usable = entry.locked == false and entry.guid ~= nil and CanWear(id, required)
                            result[#result + 1] = entry
                            if incomplete then dataPending = true end
                        end
                    end
                end
            end
        end
        for location in pairs(indexed) do indexed[location] = nil end
    end
    if previous and not dataPending and reused == #previous and reused == #result then
        return false, reused, true
    end
    table.sort(result, function(a, b)
        if a.bag ~= b.bag then return a.bag < b.bag end
        return a.slot < b.slot
    end)
    return dataPending, reused
end

-- The shared inventory pass accounted for every carried trinket slot. Only
-- retain the native list if each distinct location still holds the same
-- instance and its live eligibility agrees. Never infer new candidates here.
function Equipment.ConfirmCandidates(candidates)
    local playerLevel
    for _, entry in ipairs(candidates) do
        local matches
        matches, playerLevel = ConfirmCandidate(entry, BagInfo(entry.bag, entry.slot), playerLevel)
        if not matches then return false end
    end
    return true
end

-- Called on inventory invalidation or when opening the menu. No cooldown or frame polling.
-- Readable slots/lists can be empty. Unreadable ones can be merged with the
-- last snapshot by the caller. The second return tracks incomplete item data.
function Equipment.Collect(previous, noBagTrinkets, trinketSlots, bagPending)
    -- Only ordinary Forever bag changes can reuse a complete equipped identity.
    -- Swaps, uncertain spell data and equipment events require full confirmation.
    local miss
    if Client.id ~= "forever" or not previous then
        previous, miss = nil, "trinketMissForced"
    elseif pending or next(requested) then
        previous, miss = nil, "trinketMissPending"
    end
    local result = { trinkets = {}, trinketReadable = {}, sets = {}, setsReadable = false }
    for _, request in pairs(requested) do
        request.seen, request.incomplete = nil, nil
    end
    local dataPending = false
    for slot = FIRST_TRINKET, LAST_TRINKET do
        local index = slot - FIRST_TRINKET + 1
        local id, readable = InventoryID(slot)
        result.trinketReadable[index] = readable
        if not readable then
            dataPending = true
        elseif id then
            local old = previous and previous.trinketReadable[index] and previous.trinkets[index]
            local guid = ReadGUID(nil, slot)
            if old and old.identityComplete and old.id == id and guid and old.guid == guid and old.link and old.link ~= ""
                and String((Read(Item.GetInventoryItemLink, "player", slot))) == old.link then
                result.trinkets[index] = old
            else
                local entry, info, uncached = InventoryIdentity(slot, id)
                entry.slot = slot
                entry.icon = Number((Read(Item.GetInventoryItemTexture, "player", slot)))
                entry.level = Positive((Read(Item.GetLevel, entry.link or id)))
                entry.guid = guid
                -- Primary binding follows the item's on-use identity across cooldowns.
                local ok, name, spellID = pcall(Item.GetSpell, entry.link or id)
                local spellReadable = ok and not Security.IsSecretValue(name) and not Security.IsSecretValue(spellID)
                if spellReadable then entry.useSpellID = Positive(spellID) end
                local spellPending = not spellReadable
                if spellReadable and not entry.useSpellID then
                    local cached = Boolean((Read(Item.IsDataCachedByID, id)))
                    spellPending = cached ~= true
                    uncached = uncached or cached == false
                end
                entry.useSpellPending = spellPending or nil
                entry.usable = entry.useSpellID ~= nil
                result.trinkets[index] = entry
                local incomplete = not info or spellPending
                entry.identityComplete = not incomplete and entry.name and entry.level and entry.icon and entry.quality ~= nil
                TrackItemData(id, incomplete, uncached)
                if incomplete then dataPending = true end
                if pending and pending.kind == "trinket" and pending.slot == slot and entry.guid == pending.guid then
                    pending = nil
                end
            end
        end
    end
    local candidatesPending = false
    local nativeReuse
    if previous then
        if dataPending or previous.candidatesPending then
            miss = "trinketMissPending"
        elseif previous.trinkets[1] ~= result.trinkets[1] or previous.trinkets[2] ~= result.trinkets[2] then
            miss = "trinketMissEquipped"
        elseif bagPending then
            miss = "trinketMissBagPending"
        elseif noBagTrinkets == true and #previous.candidates == 0 then
            result.candidates = previous.candidates
            result.emptyCandidatesConfirmed = true
        elseif not trinketSlots or trinketSlots <= 0 or trinketSlots ~= #previous.candidates then
            miss = (noBagTrinkets or trinketSlots) and "trinketMissCount" or "trinketMissUnknown"
            if #previous.candidates > 0 and not noBagTrinkets then nativeReuse = previous.candidates end
        elseif Equipment.ConfirmCandidates(previous.candidates) then
            result.candidates = previous.candidates
            result.candidatesConfirmed = true
        else
            miss = "trinketMissIdentity"
        end
    end
    if not result.candidates then
        result.candidateMiss = miss
        result.candidates = {}
        candidatesPending, result.entryReuses, result.nativeConfirmed = Equipment.CollectCandidates(result.candidates, nativeReuse)
        if result.nativeConfirmed then result.candidates = nativeReuse end
        result.candidatesPending = candidatesPending
    end
    dataPending = dataPending or candidatesPending
    for id, request in pairs(requested) do
        if request.seen and not request.incomplete or not dataPending then requested[id] = nil end
    end

    local api = C_EquipmentSet
    local ids = api and Read(api.GetEquipmentSetIDs)
    if ReadableTable(ids) then
        result.setsReadable = true
        for index = 1, #ids do
            local id = Number(ids[index])
            local entry = id and ReadSet(api, id)
            if entry then
                result.sets[#result.sets + 1] = entry
                if pending and pending.kind == "set" and pending.id == id and entry.isEquipped then pending = nil end
            else
                result.setsReadable = false
            end
        end
    end
    ExpirePending()
    result.pending = pending
    return result, dataPending
end

-- Ignored/unspecified slots are omitted. An explicit empty target is nil;
-- a missing target retains the saved ID, with no inferred physical link.
function Equipment.GetDiff(setID)
    local api, id = C_EquipmentSet, Number(setID)
    if not api or not id then return {}, "unavailable" end
    local ids = Read(api.GetItemIDs, id)
    local locations = Read(api.GetItemLocations, id)
    local ignored = Read(api.GetIgnoredSlots, id)
    if not (ReadableTable(ids) and ReadableTable(locations) and ReadableTable(ignored)) then
        return {}, "unavailable"
    end

    local rows, partial = {}, false
    for slot = Client.itemBarFirstEquipmentSlot or 1, #SLOT_NAMES do
        local rawLocation, rawID, ignoredSlot = locations[slot], ids[slot], ignored[slot]
        local packed = Number(rawLocation)
        if packed == 1 or Boolean(ignoredSlot) == true then
            -- Ignored slots provide no target.
        elseif Security.IsSecretValue(ignoredSlot) or Security.IsSecretValue(rawLocation)
            or Security.IsSecretValue(rawID) then
            partial = true
        else
            local targetID = Positive(rawID)
            local empty = packed == 0 and (rawID == nil or Number(rawID) == 0)
            local missing = packed == -1 and targetID ~= nil
            local location = targetID and ReadLocation(packed)
            local sourceSlot = location and Number(location.slot)
            local inBags = location and Boolean(location.isBags)
            local inBank = location and Boolean(location.isBank)
            local onPlayer = location and Boolean(location.isPlayer)
            local knownSource = sourceSlot and sourceSlot >= 0 and inBags ~= nil and inBank ~= nil
                and onPlayer ~= nil and (inBags or inBank or onPlayer)
            if empty or missing or knownSource then
                local currentID, readable = InventoryID(slot)
                if not readable then
                    partial = true
                elseif (not empty or currentID) and (not onPlayer or inBags or inBank or sourceSlot ~= slot or currentID ~= targetID) then
                    local current = currentID and InventoryIdentity(slot, currentID)
                    local target
                    if inBags then
                        local bag = Number(location.bag)
                        local raw = bag and BagInfo(bag, sourceSlot)
                        if raw and Positive(raw.itemID) == targetID then
                            target = ReadIdentity(targetID, String(raw.hyperlink), Number(raw.quality))
                            target.icon = Positive(raw.iconFileID) or target.icon
                        elseif not inBank then
                            partial = true
                        end
                    elseif sourceSlot and onPlayer and not inBank then
                        if InventoryID(sourceSlot) == targetID then
                            target = InventoryIdentity(sourceSlot, targetID)
                        else
                            partial = true
                        end
                    end
                    target = target or targetID and ReadIdentity(targetID)
                    rows[#rows + 1] = {
                        slot = slot, slotName = String(_G[SLOT_NAMES[slot]]) or tostring(slot),
                        current = current, target = target, missing = missing,
                    }
                end
            elseif targetID or packed == 0 then
                partial = true
            end
        end
    end
    return rows, partial and "partial" or nil
end

local function ClickAllowed()
    local combat, readable = Read(Security.InCombatLockdown)
    if not readable or Boolean(combat) ~= false then return false, "combat" end
    local cursor, known = Read(GetCursorInfo)
    if not known or cursor ~= nil then return false, "cursor-busy" end
    ExpirePending()
    if pending then return false, "pending" end
    return true
end

local function IsTrinketSlot(slot)
    return slot == FIRST_TRINKET or slot == LAST_TRINKET
end

local function InventorySlotUnlocked(slot)
    local locked, readable = Read(IsInventoryItemLocked, slot)
    return readable and (locked == nil or Boolean(locked) == false)
end

-- Both entry points are for the runtime's out-of-combat user click handler.
-- A true result means the native action was submitted; Collect observes confirmation.
function Equipment.EquipSet(setID)
    local allowed, reason = ClickAllowed()
    if not allowed then return false, reason end
    local api, id = C_EquipmentSet, Number(setID)
    if not (api and id and type(api.UseEquipmentSet) == "function") then return false, "unavailable" end
    if api.CanUseEquipmentSets and Boolean((Read(api.CanUseEquipmentSets))) ~= true then return false, "unavailable" end
    local entry = ReadSet(api, id)
    if not entry then return false, "stale" end
    if entry.isEquipped then return false, "already-equipped" end
    if api.EquipmentSetContainsLockedItems and Boolean((Read(api.EquipmentSetContainsLockedItems, id))) ~= false then
        return false, "locked"
    end
    local request = { kind = "set", id = id }
    BeginSwap(request)
    if Boolean((Read(api.UseEquipmentSet, id))) ~= true or request.failed then
        if pending == request then pending = nil end
        return false, "rejected"
    end
    return true
end

function Equipment.EquipTrinket(slot, entry)
    slot = Number(slot)
    if not IsTrinketSlot(slot) or not ReadableTable(entry) then return false, "invalid" end
    local allowed, reason = ClickAllowed()
    if not allowed then return false, reason end
    local paperDoll = C_PaperDollInfo
    local canPlace = paperDoll and (paperDoll.CanCursorCanGoInSlot or paperDoll.CursorCanGoInSlot)
    if not (canPlace and PickupInventoryItem and IsInventoryItemLocked and CursorHasItem and ClearCursor) then
        return false, "unavailable"
    end
    local bag, source, id, guid = Number(entry.bag), Positive(entry.slot), Positive(entry.id), String(entry.guid)
    if not (source and source % 1 == 0 and id and guid) or Security.IsSecretValue(entry.bag) then return false, "invalid" end
    if not InventorySlotUnlocked(slot) then return false, "locked" end

    local picked
    if entry.bag ~= nil then
        if not IsCarriedBag(bag) then return false, "invalid" end
        local pickup = C_Container and C_Container.PickupContainerItem
        if type(pickup) ~= "function" then return false, "unavailable" end
        local raw = BagInfo(bag, source)
        if not raw or Positive(raw.itemID) ~= id or ReadGUID(bag, source) ~= guid then return false, "stale" end
        if Boolean(raw.isLocked) ~= false then return false, "locked" end
        local info = Read(Item.GetInfo, String(raw.hyperlink) or id)
        if not ReadableTable(info) or String(info.equipLoc) ~= "INVTYPE_TRINKET" or not CanWear(id, Number(info.minLevel)) then
            return false, "unusable"
        end
        picked = pcall(pickup, bag, source)
    else
        if not IsTrinketSlot(source) or source == slot then return false, "invalid" end
        if InventoryID(source) ~= id or ReadGUID(nil, source) ~= guid then return false, "stale" end
        if not InventorySlotUnlocked(source) then return false, "locked" end
        picked = pcall(PickupInventoryItem, source)
    end

    local hasItem = Boolean((Read(CursorHasItem))) == true
    if not picked or not hasItem then
        if hasItem then Read(ClearCursor) end
        return false, "rejected"
    end
    if Boolean((Read(Security.InCombatLockdown))) ~= false or not InventorySlotUnlocked(slot)
        or Boolean((Read(canPlace, slot))) ~= true then
        Read(ClearCursor)
        return false, "unusable"
    end

    -- The native equipment swap puts an occupied target's item back at the source.
    -- The pickup has no success receipt. Publish the request before native events fire.
    local request = { kind = "trinket", slot = slot, id = id, guid = guid }
    BeginSwap(request)
    local submitted = pcall(PickupInventoryItem, slot)
    local held = Boolean((Read(CursorHasItem)))
    if (submitted and held == false) or ReadGUID(nil, slot) == guid then return true end
    if held then Read(ClearCursor) end
    if pending == request then pending = nil end
    return false, "rejected"
end

-- Forward the native failure event. Native success still needs an equipment read.
function Equipment.OnEquipmentSwapFinished(success, setID)
    if pending and pending.kind == "set" and Boolean(success) == false and Number(setID) == pending.id then
        pending.failed = true
        pending = nil
    end
end

function Equipment.ClearPending()
    pending = nil
    for id in pairs(requested) do requested[id] = nil end
end
