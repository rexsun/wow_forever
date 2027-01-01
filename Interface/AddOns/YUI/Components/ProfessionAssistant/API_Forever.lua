local ADDON_NAME, YUI = ...
YUI = _G.YUI or YUI
local bootstrap = _G.YUI_CORE_EMBED_STATE and _G.YUI_CORE_EMBED_STATE[ADDON_NAME]
if not YUI or not YUI.IsForever or (bootstrap and bootstrap.productEnabled == false) then return end
local API = { spellID = 13262 }
YUI.API.ProfessionAssistant = API
local Item, Profession, Security, Bags = YUI.API.Item, YUI.API.Profession, YUI.API.Security, YUI.API.Bags
local ENCHANTING_SKILL_LINE = 333
local function ItemGUID(bag, slot)
    local location = ItemLocation:CreateFromBagAndSlot(bag, slot)
    -- GetItemGUID rejects empty locations after disenchanting or moving equipment.
    if not C_Item.DoesItemExist(location) then return nil end
    return C_Item.GetItemGUID(location)
end

function API.Known()
    return C_SpellBook and C_SpellBook.IsSpellKnown and C_SpellBook.IsSpellKnown(API.spellID) == true
end

local function IsEnchanting(index)
    index = Security.SafeNumber(index)
    if not index then return false end
    local ok, skillLine = pcall(Profession.GetProfessionInfo, index)
    return ok and Security.SafeNumber(skillLine) == ENCHANTING_SKILL_LINE
end

function API.HasEnchanting()
    if not Profession then return false end
    local ok, first, second = pcall(Profession.GetProfessions)
    return ok and (IsEnchanting(first) or IsEnchanting(second))
end

function API.InCombat()
    return YUI.API.Security.InCombatLockdown()
end

local function PublicTable(value)
    if not Security.IsSecretValue(value) and type(value) == "table" then return value end
end

local function Read(func, ...)
    if type(func) ~= "function" then return end
    local ok, value = pcall(func, ...)
    if ok and not Security.IsSecretValue(value) then return value end
end

function API.GetResearchConfigID()
    local constants = Constants and Constants.LegacyConsts
    local treeID = constants and constants.LEGACY_TREE_PROFESSIONS_ID
    return treeID and C_Traits and Security.SafeNumber(Read(C_Traits.GetConfigIDByTreeID, treeID))
end

function API.IsResearchLearned()
    local config = API.GetResearchConfigID()
    if not config then return nil end
    -- Forever 1.60.1.71619: Profession tree 1187, node 110284, spell 1225469.
    local node = PublicTable(Read(C_Traits.GetNodeInfo, config, 110284))
    local rank = node and Security.SafeNumber(node.activeRank)
    if rank ~= nil then return rank > 0 end
end

function API.GetPlayerRecipeContext()
    local trade = C_TradeSkillUI
    if not (trade and Read(trade.IsTradeSkillReady) == true)
        or Read(trade.IsTradeSkillLinked) == true or Read(trade.IsTradeSkillGuild) == true
        or Read(trade.IsTradeSkillGuildMember) == true or Read(trade.IsNPCCrafting) == true then return end
    local info = PublicTable(Read(trade.GetBaseProfessionInfo))
    return info and Security.SafeNumber(info.professionID)
end

function API.IsResting()
    local value = Read(IsResting)
    return value == true or Security.SafeNumber(value) == 1
end

function API.IsCooldownRecipeLearned(id, inContext)
    if inContext then
        local recipe = PublicTable(Read(C_TradeSkillUI.GetRecipeInfo, id))
        local learned = recipe and Security.SafeBoolean(recipe.learned)
        if learned ~= nil then return learned end
    end
    local spell = YUI.API.Spell
    if spell and spell.IsKnownOrInSpellBook and spell.IsKnownOrInSpellBook(id) then return true end
end

-- A cooldown started before boot can have a negative start or its unsigned
-- millisecond equivalent. Only undo one wrap when the result is plausible.
local CLOCK_WRAP = 4294967296 / 1000
local CLOCK_SLOP = 2
function API.RecoverWrappedRemaining(seconds, limit)
    local corrected = seconds - CLOCK_WRAP
    -- The wake-up runs just after expiry and may still see the last start.
    if corrected >= -CLOCK_SLOP and corrected <= limit then return math.max(0, corrected) end
end

local function TimedRemaining(start, duration, rate, now, limit)
    if not (start and duration and duration >= 0 and rate and rate > 0) then return nil end
    if duration <= 2 then return 0 end -- Ignore the global cooldown.
    local span = duration / rate
    if start == 0 or not (span > 0 and span <= limit) then return nil end
    local remaining = start + span - now
    if start > now + CLOCK_SLOP then
        remaining = API.RecoverWrappedRemaining(remaining, span + CLOCK_SLOP)
    end
    if remaining and remaining <= limit and remaining >= -limit then
        return math.max(0, remaining)
    end
end

-- A nil recipe cooldown means no cooldown in the verified player recipe view.
-- Outside that view, require a readable spell cooldown, including its enabled flag.
function API.ReadProfessionCooldown(id, inContext, now, limit)
    local spell = YUI.API.Spell
    local cooldown = spell and spell.GetCooldown(id)
    local spellRemaining
    if cooldown and cooldown.isEnabled then
        spellRemaining = TimedRemaining(cooldown.startTime, cooldown.duration, cooldown.modRate, now, limit)
    end
    local trade = C_TradeSkillUI
    if inContext and trade and type(trade.GetRecipeCooldown) == "function" then
        local ok, raw = pcall(trade.GetRecipeCooldown, id)
        if ok and not Security.IsSecretValue(raw) then
            local recipeRemaining = raw == nil and 0 or Security.SafeNumber(raw)
            if recipeRemaining and recipeRemaining > 0 and recipeRemaining <= limit then
                -- Prefer a direct countdown over an inferred start, even after wrap correction.
                return recipeRemaining, (spellRemaining or 0) == 0, true
            elseif recipeRemaining == 0 then
                -- A just-cast shared cooldown can reach the spell API first.
                return spellRemaining or 0, false, true
            end
        end
    end
    return spellRemaining, false
end

function API.ReadSaltShakerCooldown(itemID, now, limit)
    local ok, cooldown = pcall(Item.GetCooldown, itemID)
    cooldown = ok and PublicTable(cooldown)
    if not cooldown or Security.SafeBoolean(cooldown.isEnabled) ~= true then return nil end
    local start = Security.SafeNumber(cooldown.startTime)
    local duration = Security.SafeNumber(cooldown.duration)
    return TimedRemaining(start, duration, 1, now, limit)
end

function API.GetCooldownRecipeAction(id, skillLine)
    local trade = C_TradeSkillUI
    if trade and trade.OpenRecipe then
        return {kind = "macro", macrotext = "/run C_TradeSkillUI.OpenRecipe(" .. id .. ")"}
    end
    if trade and trade.OpenTradeSkill then
        return {kind = "macro", macrotext = "/run C_TradeSkillUI.OpenTradeSkill(" .. skillLine .. ")"}
    end
end

function API.GetTooltipBagSlot(item)
    local expected = Security.SafeString(item.guid)
    local bag, slot = Security.SafeNumber(item.bag), Security.SafeNumber(item.slot)
    if not expected or not bag or not slot then return end
    local ok, guid = pcall(ItemGUID, bag, slot)
    if ok and Security.SafeString(guid) == expected then return bag, slot end
end

-- 无限服远程栏独立。双栏位逐件比较，不把两件装备的最低品质与最低装等拼在一起。
local equipSlots = {
    INVTYPE_HEAD=1, INVTYPE_NECK=2, INVTYPE_SHOULDER=3, INVTYPE_BODY=4, INVTYPE_CHEST=5, INVTYPE_ROBE=5,
    INVTYPE_WAIST=6, INVTYPE_LEGS=7, INVTYPE_FEET=8, INVTYPE_WRIST=9, INVTYPE_HAND=10, INVTYPE_FINGER=11,
    INVTYPE_TRINKET=13, INVTYPE_CLOAK=15, INVTYPE_WEAPON=16, INVTYPE_2HWEAPON=16, INVTYPE_WEAPONMAINHAND=16,
    INVTYPE_SHIELD=17, INVTYPE_WEAPONOFFHAND=17, INVTYPE_HOLDABLE=17, INVTYPE_RANGED=18,
    INVTYPE_RANGEDRIGHT=18, INVTYPE_THROWN=18, INVTYPE_RELIC=18, INVTYPE_TABARD=19,
}
local function GearSnapshot()
    return { sets = Bags.EquipmentSetCandidates(), locations = {}, equipped = {}, wearable = {} }
end

local function ComparableItem(snapshot, item, slot)
    local current = snapshot.equipped[slot]
    if current == nil then
        local quality = Security.SafeNumber(Item.GetInventoryItemQuality("player", slot))
        if not quality then
            local link = Security.SafeString(Item.GetInventoryItemLink("player", slot))
            local data = link and Item.GetInfo(link)
            quality = data and Security.SafeNumber(data.quality)
        end
        local level = quality and quality >= 0 and Bags.EquippedLevel(slot)
        current = level and { slot = slot, quality = quality, level = level } or false
        snapshot.equipped[slot] = current
    end
    if current and item.quality >= current.quality and item.level >= current.level then return current end
end

local function CheckGear(item, equipLoc, snapshot)
    local sets = snapshot.sets[item.itemID]
    if sets then
        local _, set = Bags.ReadGearState(item.bag, item.slot, sets, false, snapshot.locations, item.itemID)
        if set then item.gearSet = set.name end
    end
    local slot = equipSlots[equipLoc]
    if not slot then return end
    local current = ComparableItem(snapshot, item, slot)
    if not current and (slot == 11 or slot == 13 or
        (equipLoc == "INVTYPE_WEAPON" and CanDualWield and Security.SafeBoolean(CanDualWield()))) then
        current = ComparableItem(snapshot, item, slot + 1)
    end
    if not current then return end
    local wearable = snapshot.wearable[item.link]
    if wearable == nil then
        wearable = Bags.CanWearEquipment(item.itemID, item.link)
        snapshot.wearable[item.link] = wearable
    end
    if wearable then item.equipped = current end
end

-- A scan shares one snapshot. A single read before casting checks current gear and sets again.
function API.Read(bag, slot, snapshot)
    local info = C_Container.GetContainerItemInfo(bag, slot)
    if not info or info.isLocked or not info.hyperlink or (info.stackCount or 1) ~= 1 then return end
    local data = Item.GetInfo(info.hyperlink)
    if not data or not data.name or not data.quality or data.quality < 2 or data.quality > 4 then return end
    if (data.classID ~= 2 and data.classID ~= 4) or not data.equipLoc or data.equipLoc == "" then return end
    local itemID = Security.SafeNumber(info.itemID) or Security.SafeNumber(Item.GetInfoInstant(info.hyperlink))
    local rules = YUI.ProfessionAssistantDisenchantData
    if not itemID or itemID <= 0 or rules.IsExcluded(itemID) then return end
    local location = ItemLocation:CreateFromBagAndSlot(bag, slot)
    local guid = ItemGUID(bag, slot)
    if not guid then return end
    local tooltip = C_TooltipInfo and C_TooltipInfo.GetBagItem and C_TooltipInfo.GetBagItem(bag, slot)
    if not rules.AllowsTooltip(tooltip) then return end
    local level = C_Item.GetDetailedItemLevelInfo(info.hyperlink) or data.level
    if not level then return end
    local item = { guid = guid, bag = bag, slot = slot, link = info.hyperlink, name = data.name,
        itemID = itemID, sellPrice = Security.SafeNumber(data.sellPrice),
        defaultProtected = rules.DefaultProtected(itemID, data.bindType),
        icon = info.iconFileID, quality = data.quality, classID = data.classID, level = level,
        boe = data.bindType == 2 and not C_Item.IsBound(location) }
    CheckGear(item, data.equipLoc, snapshot or GearSnapshot())
    return item
end

function API.Scan()
    local items, byGUID, snapshot = {}, {}, GearSnapshot()
    for bag = 0, NUM_BAG_SLOTS or 4 do
        for slot = 1, C_Container.GetContainerNumSlots(bag) do
            local item = API.Read(bag, slot, snapshot)
            if item then items[#items + 1], byGUID[item.guid] = item, item end
        end
    end
    return items, byGUID
end

function API.Exists(guid)
    if not guid then return false end
    for bag = 0, NUM_BAG_SLOTS or 4 do
        for slot = 1, C_Container.GetContainerNumSlots(bag) do
            if ItemGUID(bag, slot) == guid then return true end
        end
    end
    return false
end

-- Snapshot quantities before auto-loot clears slots. No predicted loot or bag deltas.
function API.Loot()
    local loot, sources = {}, {}
    local slots = GetNumLootItems()
    for slot = 1, slots do
        local icon, name, count, _, quality = GetLootSlotInfo(slot)
        local link = Security.SafeString(GetLootSlotLink(slot))
        local source = { GetLootSourceInfo(slot) }
        for i = 1, #source, 2 do sources[#sources + 1] = source[i] end
        if link then loot[#loot + 1] = { link = link, icon = icon, name = name, count = count, quality = quality } end
    end
    return loot, sources, #loot == slots
end
