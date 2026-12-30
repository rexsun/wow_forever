local YUI = _G.YUI
local YAB = YUI and YUI.YActionBar
local Client = YAB and YAB.Client
if not (Client and Client.itemBars == true and YUI.API) then return end

local isForever = Client.id == "forever"
if not isForever and Client.id ~= "mainline" then return end

local Item, Unit, Spell, Security = YUI.API.Item, YUI.API.Unit, YUI.API.Spell, YUI.API.Security
local Data = { experienceFoodBadgeAtlas = "bonus-objective-star" }
YAB.ConsumableData = Data

-- ItemConsumableSubclass in Forever 1.60.1.71037 and Mainline 12.1.5.70961.
local POTION, ELIXIR, FLASK, FOOD_DRINK, BANDAGE = 1, 2, 3, 5, 7
local orderedCategories = { "red", "blue", "food", "potion", "elixir", "flask" }
local directCategories = { [ELIXIR] = "elixir", [FLASK] = "flask" }
local hideManaPotionsByClass = {
    WARRIOR = true,
    ROGUE = true,
    HUNTER = not isForever,
    DEATHKNIGHT = not isForever,
    DEMONHUNTER = not isForever,
}
local healthstones = { [5512] = true }
local stoneSpells = { [6262] = true }
local classicItems, useSpells = {}, {}
local waterMana, mixedDrinkMana, bandageHealing = {}, {}, {}
local experienceFoods = {}
local flaskAuras, foodAuras = {}, {}
local observedFlaskSpells = {}
local nonFlasks = {}
local spellNames = {}
local requested = {}
local classified = {}
-- Only the last carried inventory. Never cache usability, stack counts or
-- missing data: a public non-consumable class is the only safe exclusion.
local nonConsumables
local showManaPotions, playerClass

local function AddIDs(target, value, ...)
    for i = 1, select("#", ...) do
        target[select(i, ...)] = value
    end
end

-- ItemXItemEffect -> ItemEffect -> SpellEffect. The Forever catalog is a
-- conservative cross-check with local 1.60.1.71139 DB2. The 71037 UI snapshot
-- supplies the API contract, but the matching DB2 tables were unavailable.
AddIDs(useSpells, "red", 439, 440, 441, 2024, 4042, 17534, 2370, 11387, 22729)
AddIDs(useSpells, "blue", 437, 438, 2023, 11903, 17530, 17531)
AddIDs(useSpells, "food", 433, 434, 435, 1127, 1129, 1131, 2639, 5004, 5007, 6410, 7737, 10256)
AddIDs(flaskAuras, true, 17624, 17626, 17627, 17628, 17629)
AddIDs(foodAuras, true, 19705, 24799)

if isForever then
    directCategories[BANDAGE] = "bandage"
    -- Forever 1.60.1.71139 DB2: periodic healing for each bandage item.
    -- Low ranks share the same item level, so item level alone cannot rank them.
    AddIDs(bandageHealing, 11, 1251)
    AddIDs(bandageHealing, 19, 2581)
    AddIDs(bandageHealing, 23, 3530)
    AddIDs(bandageHealing, 43, 3531)
    AddIDs(bandageHealing, 50, 6450)
    AddIDs(bandageHealing, 80, 6451, 19068, 20067, 20235, 20244, 272056)
    AddIDs(bandageHealing, 100, 8544)
    AddIDs(bandageHealing, 138, 8545, 19067, 20065, 20232, 20237, 272057)
    AddIDs(bandageHealing, 170, 14529)
    AddIDs(bandageHealing, 250, 14530, 19066, 19307, 20066, 20234, 20243, 23684, 272058)
    -- Stock Forever 1.60.1.71037 catalog, including the verified hotfix additions:
    -- food item uses that reference the 5% kill experience effect (1243969).
    AddIDs(experienceFoods, true,
        724, 733, 787, 1017, 1082, 2680, 2681, 2682, 2683, 2684, 2685, 2687, 2888, 3220, 3662, 3663,
        3664, 3665, 3666, 3726, 3727, 3728, 3729, 4457, 4592, 4593, 4594, 5095, 5472, 5474, 5476, 5477,
        5479, 5480, 5525, 5526, 5527, 6038, 6290, 6316, 6887, 6888, 6890, 8364, 8957, 10841, 12209,
        12210, 12212, 12213, 12214, 12215, 12216, 12218, 12224, 13851, 13927, 13928, 13929, 13930, 13931,
        13932, 13933, 13934, 13935, 16766, 17222, 18045, 18254, 20074, 20452, 21072, 21217, 249865,
        249866, 249867, 249868, 249869, 249870, 249871, 249872, 249873, 249874, 249875, 249876, 250065,
        250066, 250067, 250068, 250069, 250070, 250071, 250072, 250073, 250074, 250075, 250076, 250077,
        250078, 250079, 250080, 250081, 263509, 263512, 267341, 268912, 268913, 274971, 274976, 286152,
        287973, 287974)
    AddIDs(healthstones, true, 5511, 5509, 5510, 9421, 19004, 19005, 19006, 19007,
        19008, 19009, 19010, 19011, 19012, 19013)
    AddIDs(stoneSpells, true, 6263, 5720, 5723, 11732, 23468, 23469, 23470, 23471,
        23472, 23473, 23474, 23475, 23476, 23477)
    AddIDs(classicItems, "red", 118, 858, 929, 1710, 3928, 13446, 2456, 4596, 9144, 18253)
    AddIDs(classicItems, "blue", 3385, 3827, 6149, 13443, 13444)
    AddIDs(classicItems, "food", 3927, 5349, 13928, 20452)
    AddIDs(classicItems, "potion", 2459, 3384, 3387, 5634, 9172, 13442, 13456, 13457,
        13458, 13459, 13460, 13461, 20008)
    AddIDs(classicItems, "elixir", 9206, 13452, 13454)
    AddIDs(classicItems, "flask", 13506, 13510, 13511, 13512, 13513)
    AddIDs(useSpells, "red", 1231578, 1244863, 1244864, 1244865, 1244866, 1244867, 1295688, 1312698)
    AddIDs(useSpells, "blue", 21395, 21396, 1312702)
    AddIDs(useSpells, "food", 1248401, 1249522)
    -- Forever 1.60.1.71139 ItemXItemEffect -> ItemEffect -> SpellEffect / SpellDuration.
    -- Includes vendor water, conjured ranks and drinks that add a food buff.
    AddIDs(waterMana, 151, 430, 1249914, 1249920)
    AddIDs(waterMana, 436, 431, 1249915, 1249921)
    AddIDs(waterMana, 835, 432, 1249916, 1249922)
    AddIDs(waterMana, 1344, 1133, 1249906, 1249917, 1249923)
    AddIDs(waterMana, 1992, 1135, 1249918, 1249924)
    AddIDs(waterMana, 2934, 1137, 1249919, 1249925, 1330734)
    AddIDs(waterMana, 4200, 22734)
    AddIDs(waterMana, 5100, 468767)
    AddIDs(mixedDrinkMana, 60, 833)
    AddIDs(mixedDrinkMana, 294, 2639)
    AddIDs(mixedDrinkMana, 4410, 23692, 24384, 1269354)
    -- Percentage restoration or a different amount in Naxxramas.
    AddIDs(mixedDrinkMana, false, 25990, 29055, 1226814, 1312719)
    -- The nutrition spells and the seated eating aura are separate from the actual buff.
    AddIDs(foodAuras, true, 1248406, 1248420, 1248421, 1248422, 1249519, 1249520, 1249521, 1249523)
else
    -- Mainline 12.1.5.70961. Current healing/mana uses plus verified shared legacy uses.
    healthstones[224464] = true
    AddIDs(stoneSpells, true, 452930, 200452)
    AddIDs(useSpells, "red", 28495, 43185, 78989, 105708, 156438, 188016, 250870, 307192, 359867,
        370511, 415569, 431416, 431419, 441109, 450794, 1234768, 1236590, 1238009, 1295247)
    AddIDs(useSpells, "blue", 28499, 43186, 78990, 105709, 156436, 188017, 250871, 307193,
        370607, 431418, 441108, 450802, 1236648)
    AddIDs(useSpells, "food", 455289, 455318, 1232919)
    AddIDs(flaskAuras, true, 431971, 431972, 431973, 431974, 432021, 432265, 432286, 432304,
        432306, 432403, 432430, 432452, 432473, 432497, 1235057, 1235108, 1235110, 1235111,
        1236763, 1236767, 1239355, 1239755)
    -- These Nerubian utility items share the subclass despite having non-flask uses.
    AddIDs(nonFlasks, true, 226507, 226511, 226518)
end

local IsSecret = Security.IsSecretValue

local function Number(value)
    if IsSecret(value) or type(value) ~= "number" or value ~= value
        or value == math.huge or value == -math.huge then return nil end
    return value
end

local function Text(value)
    if not IsSecret(value) and type(value) == "string" and value ~= "" then return value end
end

local function Icon(value)
    local id = Number(value)
    if id and id > 0 then return id end
    return Text(value)
end

local function CanReadTable(value)
    if IsSecret(value) or type(value) ~= "table" then return false end
    local accessible = Security.CanAccessTable(value)
    return accessible == true or accessible == nil and not canaccesstable
end

-- True on a relevant successful load. A failure only releases the request so
-- the next ordinary inventory invalidation can retry.
function Data.OnItemDataLoadResult(itemID, success)
    local id = Number(itemID)
    if not id or IsSecret(success) or type(success) ~= "boolean" then return false end
    local request = requested[id]
    if request then request.waiting = false end
    if success and nonConsumables then nonConsumables[id] = nil end
    if success and (request or classified[id]) then
        classified[id] = nil
        return true
    end
    return false
end

local function GetUseText(id)
    local ok, text = pcall(Item.GetPublicUseText, id)
    return ok and Text(text) or nil
end

local function GetSpellName(id)
    if spellNames[id] then return spellNames[id] end
    if not (Spell and Spell.GetName) then return nil end
    local ok, name = pcall(Spell.GetName, id)
    name = ok and Text(name) or nil
    spellNames[id] = name
    return name
end

local function IsFoodUseName(name)
    if not name then return false, false end
    local food = GetSpellName(433)
    if name == food then return true, true end
    local specific = GetSpellName(isForever and 1249522 or 455318)
    return name == specific, food ~= nil and specific ~= nil
end

local function HasText(text, ...)
    for i = 1, select("#", ...) do
        if text:find((select(i, ...)), 1, true) then return true end
    end
    return false
end

local function AfterAmount(text)
    return text and text:match("^%s*%d[%d.,]*%%?%s*(.*)$")
end

local function EnglishRestoration(effect)
    local tail = AfterAmount(effect:match("^restores?%s+(.+)$"))
    if not tail then return end
    tail = AfterAmount(tail:match("^to%s+(.+)$") or tail:match("^%-%s*(.+)$") or tail:match("^–%s*(.+)$")) or tail
    tail = tail:gsub("^of%s+your%s+", ""):gsub("^maximum%s+", "")
    local resource, rest = tail:match("^(%a+)(.*)$")
    if not rest or rest:match("^%s+regeneration") then return end
    if resource == "health" then return "red" end
    if resource == "mana" then
        local second = rest:match("^%s+and%s+(.+)$")
        second = AfterAmount(second) or second
        if second and second:match("^health%f[%A]") and not second:match("^health%s+regeneration") then
            return "red"
        end
        return "blue"
    end
end

local function ChineseResource(tail)
    return (tail:gsub("^％%s*", ""):gsub("^点%s*", ""):gsub("^點%s*", ""):gsub("^的%s*", ""):gsub("^最大%s*", ""))
end

local function ChineseRestoration(effect)
    local tail = AfterAmount(effect:match("^立即恢复%s*(.+)$") or effect:match("^立即恢復%s*(.+)$")
        or effect:match("^恢复%s*(.+)$") or effect:match("^恢復%s*(.+)$"))
    if not tail then return end
    tail = AfterAmount(tail:match("^至%s*(.+)$") or tail:match("^到%s*(.+)$")
        or tail:match("^～%s*(.+)$") or tail:match("^%-%s*(.+)$")) or tail
    tail = ChineseResource(tail)
    if tail:find("^生命值") then return "red" end
    if tail:find("^法力值") or tail:find("^法力") then
        local second = tail:match("^法力值%s*和%s*(.+)$") or tail:match("^法力%s*和%s*(.+)$")
        second = AfterAmount(second) or second
        if second and ChineseResource(second):find("^生命值") then return "red" end
        return "blue"
    end
end

local function UseEffect(text)
    return text:match("^use:%s*(.+)") or text:match("^使用：%s*(.+)") or text:match("^使用:%s*(.+)") or text
end

local function CategoryFromUseText(text, subclass)
    if not text then return nil end
    text = text:lower()
    if subclass == FOOD_DRINK and HasText(text, "while eating", "while you eat", "进食时", "進食時", "充分进食", "充分進食",
        "进食充分", "進食充分", "well fed") then
        return "food"
    end
    if subclass ~= POTION then return nil end

    -- Require a direct restoration Use line. An absorb, a max-resource increase,
    -- or a secondary proc mentioning health/mana is insufficient evidence.
    local effect = UseEffect(text)
    return EnglishRestoration(effect) or ChineseRestoration(effect)
end

local function FlatMana(amount)
    local value = amount and tonumber((amount:gsub(",", "")))
    if value and value > 0 and value < math.huge then return value end
end

local function EnglishDrink(effect)
    if not HasText(effect, "remain seated", "be seated")
        or not HasText(effect, "while drinking", "while eating") then return end
    local sentence = effect:match("^(.-)%.%s") or effect
    local resources = sentence:match("^restores?%s+(.+)%s+over%s+%d[%d.]*%s+sec")
        or sentence:match("^restores?%s+(.+)%s+for%s+%d[%d.]*%s+sec")
    if not resources then return end
    local rate = resources:match("^(.-)%s+per%s+second$")
    resources = rate or resources
    local pure = FlatMana(resources:match("^(%d[%d,]*)%s+mana$"))
    if pure then return true, (not rate) and pure or nil end
    local mixed = FlatMana(resources:match("^%d[%d,]*%s+health%s+and%s+(%d[%d,]*)%s+mana$")
        or resources:match("^(%d[%d,]*)%s+mana%s+and%s+%d[%d,]*%s+health$"))
    if mixed then return false, (not rate) and mixed or nil end
    local scaled = resources:match("^%d+%%%s+of%s+your%s+(.+)$")
    if scaled then
        scaled = scaled:gsub("^maximum%s+", "")
        if scaled == "mana" then return true end
        if scaled == "health and mana" or scaled == "mana and health" then return false end
    end
end

local function ChineseDrink(effect)
    if not HasText(effect, "保持坐姿", "坐著", "坐着")
        or not HasText(effect, "饮水", "飲水", "喝水", "饮用", "飲用", "进食", "進食") then return end
    local sentence = effect:match("^(.-)。") or effect
    sentence = (sentence:match("^(.-)，") or sentence)
        :gsub("秒內", "秒内"):gsub("恢復", "恢复"):gsub("回复", "恢复"):gsub("回復", "恢复")
        :gsub("總計", "总计"):gsub("点", ""):gsub("點", ""):gsub("％", "%%")
    local resources = sentence:match("^在%s*%d[%d.]*%s*秒内恢复%s*(.+)$")
    if resources then
        resources = resources:gsub("^总计%s*", "")
        local pure = FlatMana(resources:match("^(%d[%d,]*)%s*法力值$"))
        if pure then return true, pure end
        local mixed = FlatMana(resources:match("^%d[%d,]*%s*生命值%s*和%s*(%d[%d,]*)%s*法力值$")
            or resources:match("^(%d[%d,]*)%s*法力值%s*和%s*%d[%d,]*%s*生命值$"))
        if mixed then return false, mixed end
        if resources:match("^%d+%%法力值$") then return true end
        if resources:match("^%d+%%生命值和%d+%%法力值$") then return false end
    end
    if sentence:match("^每秒恢复总生命值和法力值的%d+%%") and HasText(effect, "持续", "持續") then
        return false
    end
end

local function ClassifyDrink(id, spellID, useText)
    local mana = waterMana[spellID]
    if mana then return true, mana end
    mana = mixedDrinkMana[spellID]
    if mana ~= nil then return false, mana or nil end
    -- Reuse the legacy classification's typed Use line, including a failed read.
    if useText == nil then useText = GetUseText(id) end
    if not useText then return nil, nil, true end
    local effect = UseEffect(useText:lower())
    local pure, amount = EnglishDrink(effect)
    if pure ~= nil then return pure, amount end
    return ChineseDrink(effect)
end

local function Classify(id, subclass, spellID, spellName)
    if healthstones[id] or stoneSpells[spellID] then return "red", true end
    local category = directCategories[subclass]
    if category then
        if not nonFlasks[id] then return category end
        return nil
    end
    category = useSpells[spellID]
    if subclass == FOOD_DRINK then
        if category == "food" or classicItems[id] == "food" then return "food" end
        local matches, nameReady = IsFoodUseName(spellName)
        if matches then return "food" end
        local text = spellID and (GetUseText(id) or false)
        if CategoryFromUseText(text, subclass) then return "food", nil, nil, text end
        return nil, nil, spellID ~= nil and (not text or not nameReady), text
    elseif subclass == POTION then
        if category == "red" or category == "blue" then return category end
        local text = spellID and not category and GetUseText(id)
        local inferred = CategoryFromUseText(text, subclass)
        if inferred then return inferred end
        local fallback = classicItems[id]
        if fallback == "red" or fallback == "blue" then return fallback, nil, spellID ~= nil and not category and not text end
        return "potion", nil, spellID ~= nil and not category and not text
    elseif subclass == 0 or subclass == 8 then
        return category or classicItems[id]
    end
end

local function ReadCategories(id, subclass, experienceFood, checkDrink, known)
    local category = experienceFood and "food" or nil
    if category and not checkDrink then
        requested[id] = nil
        return category
    end
    if known and known.categoryChecked and not known.provisional and (not checkDrink or known.drinkChecked) then
        if checkDrink then
            return category or known.category, known.stone, false, known.spellID, known.drinkOnly, known.manaRestored
        end
        return known.category, known.stone, false, known.spellID
    end

    local spellRead, spellName, rawSpellID = pcall(Item.GetSpell, id)
    if not spellRead or IsSecret(rawSpellID) or IsSecret(spellName) then return category, nil, true end
    local spellID = Number(rawSpellID)
    if not spellID and not (healthstones[id] or classicItems[id]) then
        local cacheRead, cached = pcall(Item.IsDataCachedByID, id)
        if cacheRead and not IsSecret(cached) and cached == false then Item.RequestDataWithRetry(id, requested) end
        return category, nil, not cacheRead or IsSecret(cached) or cached ~= true
    end

    requested[id] = nil
    local cached = classified[id]
    if not cached or cached.subclass ~= subclass or cached.spellID ~= spellID then
        cached = { subclass = subclass, spellID = spellID }
        classified[id] = cached
    end
    local stone, provisional, useText
    if not experienceFood then
        if not cached.categoryChecked or cached.provisional then
            cached.category, cached.stone, cached.provisional, useText = Classify(id, subclass, spellID, Text(spellName))
            cached.categoryChecked = true
        end
        category, stone, provisional = cached.category, cached.stone, cached.provisional
    end
    if not (checkDrink and spellID) then return category, stone, provisional, spellID end

    if not cached.drinkChecked then
        local drinkPending
        cached.drinkOnly, cached.manaRestored, drinkPending = ClassifyDrink(id, spellID, useText)
        cached.drinkChecked = not drinkPending
    end
    return category, stone, provisional or not cached.drinkChecked, spellID, cached.drinkOnly, cached.manaRestored
end

local function ReadEntry(id, stack, playerLevel, showManaPotions, checkExperienceFood, enableDrink, ignored, reuse, extra)
    -- Only reuse complete public metadata for the very same carried link.
    -- Never reuse level eligibility, usable state, quantity or provisional classification.
    local known = reuse and classified[id]
    local info = known and known.metadata
    local class, subclass, instantIcon, confirmedConsumable
    if info and info.confirmedConsumable and stack.link == info.link and stack.icon == info.texture
        and not known.provisional and not requested[id] then
        class, subclass = info.classID, info.subclassID
        Data.lastMetadataReuses = Data.lastMetadataReuses + 1
    else
        local ok, _, equipLoc
        ok, _, _, _, equipLoc, instantIcon, class, subclass = pcall(Item.GetInfoInstant, id)
        if not ok or IsSecret(class) or IsSecret(subclass) then return nil, nil, true end
        class, subclass = Number(class), Number(subclass)
        local locationKnown = not IsSecret(equipLoc) and type(equipLoc) == "string"
        local trinket = locationKnown and equipLoc == "INVTYPE_TRINKET"
        local uncertain = not class or not locationKnown or class == 4 and equipLoc == ""
        if ignored and (uncertain or trinket) then ignored.possibleTrinket = true end
        -- The audited Forever list includes trade goods (20747 and 211845).
        -- Never put them in the carried non-consumable exclusion cache.
        if not extra and class and class ~= 0 then
            if ignored and class > 0 then ignored[id] = trinket and "trinket" or uncertain and "possible" or true end
            return
        end
        if not extra and subclass and not (directCategories[subclass] or subclass == POTION or subclass == FOOD_DRINK
            or subclass == 0 or subclass == 8 or healthstones[id]) then return end

        local acceptedClass = class == 0 or extra and class == 7
        if not (info and stack.link == info.link and acceptedClass and class == info.classID
            and subclass == known.subclass and Icon(instantIcon) == info.texture) then
            known = nil
            if classified[id] then classified[id].metadata = nil end
            local read
            read, info = pcall(Item.GetInfo, id)
            if not read or not CanReadTable(info) then
                if read and not IsSecret(info) and info == nil then Item.RequestDataWithRetry(id, requested) end
                return nil, nil, true
            end
            if IsSecret(info.classID) or IsSecret(info.subclassID) then return nil, nil, true end
            confirmedConsumable = isForever and acceptedClass and subclass ~= nil and locationKnown and not trinket
                and Number(info.subclassID) == subclass
        end
        class = Number(info.classID) or class
        subclass = Number(info.subclassID) or subclass
        if not extra and class and class ~= 0 then return end
    end
    local experienceFood = not extra and checkExperienceFood and (not subclass or subclass == FOOD_DRINK or subclass == 0 or subclass == 8)
        and checkExperienceFood(id) == true
    if not class or not subclass then
        if not (experienceFood or healthstones[id] or classicItems[id]) then
            Item.RequestDataWithRetry(id, requested)
            return nil, nil, true
        end
        subclass = subclass or 0
    end

    local name, texture, level, quality, required
    if known then
        name, texture, level, quality, required = info.name, info.texture, info.level, info.quality, info.minLevel
    else
        name, texture = Text(info.name), Icon(info.texture) or stack.icon or Icon(instantIcon)
        level, quality, required = Number(info.level), Number(info.quality), Number(info.minLevel)
    end
    if not (name and texture and level and quality and required) then
        if not (IsSecret(info.name) or IsSecret(info.texture) or IsSecret(info.level)
            or IsSecret(info.quality) or IsSecret(info.minLevel)) then Item.RequestDataWithRetry(id, requested) end
        return nil, nil, true
    end
    if extra then required = math.max(required, extra.minLevel) end
    if required > 0 and not playerLevel then return nil, nil, true end
    if required > (playerLevel or 0) then return end

    local category, stone, provisional, spellID, drinkOnly, manaRestored
    if extra then
        category, spellID = extra.scroll and "elixir" or "weapon", extra.spellID
        if not known then classified[id] = { subclass = subclass, spellID = spellID } end
    else
        category, stone, provisional, spellID, drinkOnly, manaRestored =
            ReadCategories(id, subclass, experienceFood, enableDrink and subclass == FOOD_DRINK, known)
    end
    local cached = classified[id]
    if isForever and not known and spellID and cached and not provisional and stack.link
        and Icon(info.texture) == texture and (class == 0 or extra) then
        cached.metadata = { name = name, texture = texture, level = level, quality = quality,
            minLevel = required, classID = class, subclassID = subclass, link = stack.link,
            confirmedConsumable = confirmedConsumable and Icon(instantIcon) == texture }
    end
    if not category and drinkOnly ~= nil then category = "drink" end
    if not category then return nil, nil, provisional end
    if category == "blue" then
        if showManaPotions == nil then return nil, nil, true end
        if not showManaPotions then return nil, nil, provisional end
    end

    local link = stack.link or Text(info.link)
    -- Equipping a different weapon can change usability even with unchanged bags.
    -- Keep the stock here and check it once per candidate in RefreshHands.
    if category == "weapon" then
        return category, { id = id, name = name, icon = texture, count = stack.count, level = level,
            quality = quality, link = link, spellID = spellID, enchantID = extra.enchantID }
    end
    local usableRead, usable, noResource = pcall(Item.IsUsable, link or id)
    if not usableRead or IsSecret(usable) or IsSecret(noResource) or type(usable) ~= "boolean"
        or not usable and type(noResource) ~= "boolean" then
        return nil, nil, true
    end
    if not usable and (extra or noResource ~= true) then return nil, nil, provisional end

    return category, { id = id, name = name, icon = texture, count = stack.count, level = level,
        quality = quality, link = link, stone = stone, experienceFood = experienceFood or nil,
        drinkOnly = drinkOnly, manaRestored = manaRestored }, provisional, spellID
end

local function ReadBag(bag, stacks, ignored)
    local read, size = pcall(C_Container.GetContainerNumSlots, bag)
    size = read and Number(size)
    if not size or size < 0 or size > 200 or size % 1 ~= 0 then return false end
    local readable = true
    for slot = 1, size do
        local skip
        if ignored and nonConsumables then
            local ok, id = pcall(C_Container.GetContainerItemID, bag, slot)
            id = ok and Number(id)
            if id and nonConsumables[id] then
                ignored[id], skip = nonConsumables[id], true
                if ignored[id] == "trinket" then
                    ignored.trinketSlots = (ignored.trinketSlots or 0) + 1
                elseif ignored[id] == "possible" then
                    ignored.possibleTrinket = true
                end
            end
        end
        local ok, info = true, nil
        if not skip then ok, info = pcall(C_Container.GetContainerItemInfo, bag, slot) end
        if not ok or IsSecret(info) then
            readable = false
        elseif info ~= nil then
            if CanReadTable(info) then
                local id, count = Number(info.itemID), Number(info.stackCount)
                if id and id > 0 and count and count > 0 then
                    local stack = stacks[id]
                    if stack then
                        stack.count = stack.count + count
                    else
                        stack = { count = count }
                        stacks[id] = stack
                    end
                    stack.icon = stack.icon or Icon(info.iconFileID)
                    stack.link = stack.link or Text(info.hyperlink)
                else
                    readable = false
                end
            else
                readable = false
            end
        end
    end
    return readable
end

local function BetterEntry(a, b)
    if a.stone or b.stone then
        if a.stone ~= b.stone then return a.stone == true end
    end
    if a.level ~= b.level then return a.level > b.level end
    if a.quality ~= b.quality then return a.quality > b.quality end
    if a.stone then return a.id > b.id end
    return a.id < b.id
end

function Data.BetterBandageEntry(a, b)
    local aHealing, bHealing = bandageHealing[a.id] or 0, bandageHealing[b.id] or 0
    if aHealing ~= bHealing then return aHealing > bHealing end
    return BetterEntry(a, b)
end

-- Apply saved item ranks first, then use this comparator for unranked drinks.
function Data.BetterDrinkEntry(a, b)
    local aWater, bWater = a.drinkOnly == true, b.drinkOnly == true
    if aWater ~= bWater then return aWater end
    local aMana, bMana = a.manaRestored or 0, b.manaRestored or 0
    if aMana ~= bMana then return aMana > bMana end
    return BetterEntry(a, b)
end

local function IsStockExperienceFood(id)
    return experienceFoods[id] == true
end

local function ExperienceFoodClassifier()
    if not isForever then return end
    local classification = YUI.YBags and YUI.YBags.Classification
    local classify = classification and classification.IsExperienceFood
    return type(classify) == "function" and classify or IsStockExperienceFood
end

-- A partial scan can still rule out individual items. Consumers retaining
-- earlier entries should skip IDs in the optional third return.
-- The fourth return reports a newly discovered flask aura ID.
-- The fifth return only rules out carried trinkets after a full, public scan.
-- The sixth counts known trinket slots, including duplicate IDs. A new or
-- uncertain trinket requires the native candidate pass before reuse.
-- Drink is opt-in on Forever. Dual-use entries can also appear in their legacy category.
-- Forever weapon and scroll selectors are independently disabled with false.
function Data.Collect(enableDrink, reuse, enableWeapons, enableScrolls)
    Data.lastMetadataReuses = 0
    reuse = isForever and reuse == true
    enableDrink = isForever and not IsSecret(enableDrink) and enableDrink == true
    local categories = { red = {}, blue = {}, food = {}, potion = {}, elixir = {}, flask = {}, drink = {}, bandage = {} }
    local extras = isForever and YAB.ItemBarConsumables
    if isForever then categories.mainHand, categories.offHand = {}, {} end
    enableWeapons = extras and not IsSecret(enableWeapons) and enableWeapons ~= false
    enableScrolls = extras and not IsSecret(enableScrolls) and enableScrolls ~= false
    if not (C_Container and C_Container.GetContainerNumSlots and C_Container.GetContainerItemInfo) then
        return categories, true
    end

    local stacks, pending = {}, false
    local ignored = isForever and C_Container.GetContainerItemID and {} or nil
    -- Backpack through Bag_4. The reagent bag and all bank/storage bags are excluded.
    local lastBag = Enum and Enum.BagIndex and Enum.BagIndex.Bag_4 or 4
    for bag = 0, lastBag do
        if not ReadBag(bag, stacks, ignored) then pending = true end
    end
    if not pending then
        for id in pairs(requested) do
            if not stacks[id] then requested[id] = nil end
        end
        for id in pairs(classified) do
            if not stacks[id] then classified[id] = nil end
        end
    end

    local level = Unit and Unit.GetPlayerLevel and Unit.GetPlayerLevel()
    -- The player's class stays fixed for the session, even when later reads are restricted.
    if showManaPotions == nil then
        playerClass = Unit and Unit.GetClassToken and Text(Unit.GetClassToken("player"))
        if playerClass then showManaPotions = not hideManaPotionsByClass[playerClass] end
    end
    local checkExperienceFood = ExperienceFoodClassifier()
    local excludedIDs, newFlaskAura, scrolls
    for id, stack in pairs(stacks) do
        local extra = extras and extras.items[id] or nil
        local category, entry, incomplete, spellID
        if not extra or extra.scroll and enableScrolls or not extra.scroll and enableWeapons then
            category, entry, incomplete, spellID =
                ReadEntry(id, stack, level, showManaPotions, checkExperienceFood, enableDrink, ignored, reuse, extra)
        end
        if incomplete then pending = true else requested[id] = nil end
        if entry and extra then
            if extra.scroll then
                scrolls = scrolls or {}
                local best = scrolls[extra.scroll]
                if not best or extra.rank > best.rank then
                    entry.scroll, entry.rank, entry.spellID = extra.scroll, extra.rank, extra.spellID
                    scrolls[extra.scroll] = entry
                end
            else
                categories.weaponStock = categories.weaponStock or {}
                categories.weaponStock[id] = entry
            end
        elseif entry then
            local entries = categories[category]
            if isForever and category == "elixir" then entry.spellID = spellID end
            entries[#entries + 1] = entry
            if category ~= "drink" and entry.drinkOnly ~= nil then
                local drinks = categories.drink
                drinks[#drinks + 1] = entry
            end
            if category == "flask" and spellID and not (flaskAuras[spellID] or observedFlaskSpells[spellID]) then
                observedFlaskSpells[spellID], newFlaskAura = true, true
            end
        elseif not incomplete then
            excludedIDs = excludedIDs or {}
            excludedIDs[id] = true
        end
    end
    nonConsumables = ignored and next(ignored) and ignored or nil
    for _, category in ipairs(orderedCategories) do
        local entries = categories[category]
        if #entries > 1 then table.sort(entries, BetterEntry) end
    end
    if scrolls then
        local entries = categories.elixir
        for _, key in ipairs(extras.scrollOrder) do
            if scrolls[key] then entries[#entries + 1] = scrolls[key] end
        end
    end
    if categories.weaponStock then
        categories.weaponOrder = extras:WeaponOrder(playerClass)
        local _, incomplete = extras:RefreshHands(categories)
        if incomplete then pending, categories.handsPending = true, true end
    end
    if #categories.drink > 1 then table.sort(categories.drink, Data.BetterDrinkEntry) end
    if #categories.bandage > 1 then table.sort(categories.bandage, Data.BetterBandageEntry) end
    local complete = ignored ~= nil and not pending and not ignored.possibleTrinket
        and (NUM_TOTAL_EQUIPPED_BAG_SLOTS or NUM_BAG_SLOTS or 4) == lastBag
    local trinketSlots = complete and ignored.trinketSlots or nil
    return categories, pending, excludedIDs, newFlaskAura, complete and not trinketSlots, trinketSlots
end

-- Call from the button/pool setup; paint only changes visibility on this prepared region.
function Data.PrepareExperienceBadge(button)
    if not (isForever and button) or Security.InCombatLockdown() then return end
    if button.experienceFoodBadge then return end
    local gui = YUI.GUI2
    if not (gui and gui.CreateTexture) then return end
    local badge = gui:CreateTexture(button, {
        atlas = Data.experienceFoodBadgeAtlas, width = 14, height = 14, layer = "OVERLAY", subLevel = 2,
    })
    badge:SetPoint("TOPLEFT", button, "TOPLEFT", 1, -1)
    badge:Hide()
    button.experienceFoodBadge = badge
end

function Data.PaintExperienceBadge(button, entry, show)
    local badge = button and button.experienceFoodBadge
    if not badge then return end
    local shown = isForever and show == true and entry ~= nil and entry.experienceFood == true
    if badge:IsShown() ~= shown then badge:SetShown(shown) end
end

local function MatchesAura(category, spellID, name, wellFedName)
    if category == "food" then
        return foodAuras[spellID] or (name and (name == wellFedName or name == "Well Fed"
            or name == "进食充分" or name == "充分进食" or name == "充分進食"))
    end
    return flaskAuras[spellID] or observedFlaskSpells[spellID]
end

local function TimedAura(aura, spellID, name, latest)
    local icon, duration, expiration = Icon(aura.icon), Number(aura.duration), Number(aura.expirationTime)
    if not (icon and name and duration and expiration) then return latest, false end
    if latest and latest.expirationTime >= expiration then return latest, true end
    return { icon = icon, name = name, duration = duration, expirationTime = expiration, spellID = spellID }, true
end

local function ReadAura(category, aura, spellID, name, wellFedName, latest)
    if not spellID and not name then return latest, false end
    if not MatchesAura(category, spellID, name, wellFedName) then
        if spellID and name then return latest, true end
        return latest, not IsSecret(aura.spellId) and not IsSecret(aura.name)
    end
    return TimedAura(aura, spellID, name, latest)
end

local function ReadPlayerAuras()
    local api = C_UnitAuras and C_UnitAuras.GetUnitAuras
    if not api then return end
    local ok, auras = pcall(api, "player", "HELPFUL")
    if ok and CanReadTable(auras) then return auras end
end

local function CanConfirmAbsence()
    if not (Unit and Unit.IsAuraRestricted) then return false end
    local combat = Security.InCombatLockdown()
    return not IsSecret(combat) and combat == false and Unit.IsAuraRestricted() == false
end

function Data.GetAura(category)
    if IsSecret(category) or (category ~= "flask" and category ~= "food") then return nil, false end
    local food, foodConfirmed, flask, flaskConfirmed = Data.GetAuras(category == "food", category == "flask")
    if category == "food" then return food, foodConfirmed end
    return flask, flaskConfirmed
end

-- A Forever timestamp opts into two extra returns: active scrolls by stat,
-- and whether this read also establishes absence for all other stats.
-- Elixirs may coexist. Index matches by the item's actual use spell, never
-- by a localized name or bottle icon. Reuse the same HELPFUL pass.
function Data.GetAuras(trackFood, trackFlask, now, elixirSpells)
    local extras = isForever and Number(now) and YAB.ItemBarConsumables
    local scrolls = extras and {} or nil
    local elixirs, elixirsReadable = nil, true
    trackFood, trackFlask = trackFood ~= false, trackFlask ~= false
    local auras = ReadPlayerAuras()
    local food, flask, foodConfirmed, flaskConfirmed
    local foodReadable, flaskReadable, scrollsReadable = true, true, true
    if auras then
        local wellFedName = trackFood and GetSpellName(19705) or nil
        for i = 1, #auras do
            local aura = auras[i]
            if CanReadTable(aura) then
                local spellID = Number(aura.spellId)
                local name = (trackFood or trackFlask) and Text(aura.name) or nil
                local readable
                if trackFood then
                    food, readable = ReadAura("food", aura, spellID, name, wellFedName, food)
                    if not readable then foodReadable = false end
                end
                if trackFlask then
                    flask, readable = ReadAura("flask", aura, spellID, name, nil, flask)
                    if not readable then flaskReadable = false end
                end
                if scrolls and (not spellID or not extras:CollectScrollAura(scrolls, aura, spellID, now)) then
                    scrollsReadable = false
                end
                if elixirSpells then
                    if not spellID then
                        elixirsReadable = false
                    elseif elixirSpells[spellID] then
                        local effect
                        effect, readable = TimedAura(aura, spellID, name or Text(aura.name), elixirs and elixirs[spellID])
                        if effect then
                            elixirs = elixirs or {}
                            elixirs[spellID] = effect
                        end
                        if not readable then elixirsReadable = false end
                    end
                end
            else
                foodReadable, flaskReadable, scrollsReadable = false, false, false
                elixirsReadable = false
            end
        end
    end
    local needAbsence = trackFood and not food and foodReadable or trackFlask and not flask and flaskReadable
        or scrolls and scrollsReadable or elixirSpells and elixirsReadable
    local absence = auras ~= nil and needAbsence and CanConfirmAbsence() or false
    if trackFood then foodConfirmed = food ~= nil or foodReadable and absence end
    if trackFlask then flaskConfirmed = flask ~= nil or flaskReadable and absence end
    if elixirSpells then
        return food, foodConfirmed, flask, flaskConfirmed, scrolls, scrolls and scrollsReadable and absence,
            elixirs, elixirsReadable and absence
    end
    if scrolls then return food, foodConfirmed, flask, flaskConfirmed, scrolls, scrollsReadable and absence end
    return food, foodConfirmed, flask, flaskConfirmed
end

function Data.Clear()
    wipe(requested)
    wipe(classified)
    nonConsumables = nil
    Data.lastMetadataReuses = 0
end
