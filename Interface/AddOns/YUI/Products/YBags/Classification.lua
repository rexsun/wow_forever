local YUI = _G.YUI
local B = YUI and YUI.YBags
if not B then return end

local Unit = YUI.API.Unit
local C = {}
B.Classification = C
C.sections = { "recent", "general", "consumable", "equipment", "material", "system", "other", "junk" }
C.tradeGroup = "limited_trade"
local onEquip = Enum and Enum.ItemBind and Enum.ItemBind.OnEquip or 2
-- wowf 1.60.1.70938，核验方式见 Docs/Products/YBags/forever-common-items.md。
local classSpellReagents = {
    [5140]={ROGUE=true}, [5530]={ROGUE=true}, -- 消失、致盲
    [5565]={WARLOCK=true}, [6265]={WARLOCK=true}, [16583]={WARLOCK=true}, -- 召唤、造石、仪式
    [17020]={MAGE=true}, [17031]={MAGE=true}, [17032]={MAGE=true}, -- 团队增益、传送、传送门
    [17056]={MAGE=true, PRIEST=true}, -- 缓落术、漂浮术共用轻羽毛
    [17021]={DRUID=true}, [17026]={DRUID=true}, -- 野性赐福
    [17034]={DRUID=true}, [17035]={DRUID=true}, [17036]={DRUID=true}, [17037]={DRUID=true}, [17038]={DRUID=true}, -- 复生
    [17028]={PRIEST=true}, [17029]={PRIEST=true}, -- 祷言
    [17030]={SHAMAN=true}, [17057]={SHAMAN=true}, [17058]={SHAMAN=true}, -- 复生、水下呼吸、水上行走
    [17033]={PALADIN=true}, [21177]={PALADIN=true}, -- 神圣干涉、强效祝福
}
local playerClass
local hearthstoneID = 6948
local nightWatchTorchID = 280612
local cozySleepingBagID = 211527
-- 符文附魔工具（wowf 1.60.1.71139 Item/ItemSparse，TotemCategoryID 373–377）。
local enchantingRods = { [6218]=true, [6339]=true, [11130]=true, [11145]=true, [16207]=true }
local conjuredItems = {
    -- 法师造水
    [2136]=true, [2288]=true, [3772]=true, [5350]=true, [8077]=true, [8078]=true, [8079]=true, [231778]=true,
    -- 法师造食
    [1113]=true, [1114]=true, [1487]=true, [5349]=true, [8075]=true, [8076]=true, [22895]=true,
    -- 法力宝石
    [5513]=true, [5514]=true, [8007]=true, [8008]=true,
    -- 治疗石（含强化变体）
    [5509]=true, [5510]=true, [5511]=true, [5512]=true, [9421]=true, [19004]=true, [19005]=true,
    [19006]=true, [19007]=true, [19008]=true, [19009]=true, [19010]=true, [19011]=true, [19012]=true, [19013]=true,
    -- 灵魂石
    [5232]=true, [16892]=true, [16893]=true, [16895]=true, [16896]=true,
    -- 火焰石
    [1254]=true, [13699]=true, [13700]=true, [13701]=true,
    -- 法术石
    [5522]=true, [13602]=true, [13603]=true,
}

function C:IsClassSpellReagent(itemID)
    return classSpellReagents[itemID] ~= nil
end

function C.IsConjured(item)
    return conjuredItems[item.itemID] == true
end

function C.IsCampingItem(item)
    return item.system == "camp" or item.itemID == cozySleepingBagID
end

function C.IsEnchantingRod(item)
    return enchantingRods[item.itemID] == true
end

-- wowf 1.60.1.71139：按物品的主动使用效果筛选，再核对作用目标。
local weaponEnhancements = {
    -- 武器油，含同名的次级巫师之油。
    [3824]=true, [3829]=true, [20744]=true, [20745]=true, [20746]=true, [20747]=true,
    [20748]=true, [20749]=true, [20750]=true, [23123]=true, [287979]=true,
    -- 磨刀石和平衡石。
    [2862]=true, [2863]=true, [2871]=true, [3239]=true, [3240]=true, [3241]=true,
    [7964]=true, [7965]=true, [12404]=true, [12643]=true, [18262]=true, [23122]=true,
    [211845]=true, [287978]=true, [287980]=true,
    -- 可涂在武器上的毒药。
    [2892]=true, [2893]=true, [3775]=true, [3776]=true, [5237]=true, [5654]=true,
    [6947]=true, [6949]=true, [6950]=true, [6951]=true, [8926]=true, [8927]=true,
    [8928]=true, [8984]=true, [8985]=true, [9186]=true, [10918]=true, [10920]=true,
    [10921]=true, [10922]=true, [20844]=true, [217345]=true, [217346]=true,
    [217347]=true, [226374]=true, [234444]=true,
}

function C.IsWeaponEnhancement(item)
    return YUI.IsForever and weaponEnhancements[item.itemID] == true
end

-- wowf 1.60.1.71037：引用击杀经验法术 1243969 的饮食，含本机热修复补充。
local experienceFoods = {
    [724]=true, [733]=true, [787]=true, [1017]=true, [1082]=true, [2680]=true, [2681]=true, [2682]=true,
    [2683]=true, [2684]=true, [2685]=true, [2687]=true, [2888]=true, [3220]=true, [3662]=true, [3663]=true,
    [3664]=true, [3665]=true, [3666]=true, [3726]=true, [3727]=true, [3728]=true, [3729]=true, [4457]=true,
    [4592]=true, [4593]=true, [4594]=true, [5095]=true, [5472]=true, [5474]=true, [5476]=true, [5477]=true,
    [5479]=true, [5480]=true, [5525]=true, [5526]=true, [5527]=true, [6038]=true, [6290]=true, [6316]=true,
    [6887]=true, [6888]=true, [6890]=true, [8364]=true, [8957]=true, [10841]=true, [12209]=true, [12210]=true,
    [12212]=true, [12213]=true, [12214]=true, [12215]=true, [12216]=true, [12218]=true, [12224]=true, [13851]=true,
    [13927]=true, [13928]=true, [13929]=true, [13930]=true, [13931]=true, [13932]=true, [13933]=true, [13934]=true,
    [13935]=true, [16766]=true, [17222]=true, [18045]=true, [18254]=true, [20074]=true, [20452]=true, [21072]=true,
    [21217]=true, [249865]=true, [249866]=true, [249867]=true, [249868]=true, [249869]=true, [249870]=true, [249871]=true,
    [249872]=true, [249873]=true, [249874]=true, [249875]=true, [249876]=true, [250065]=true, [250066]=true, [250067]=true,
    [250068]=true, [250069]=true, [250070]=true, [250071]=true, [250072]=true, [250073]=true, [250074]=true, [250075]=true,
    [250076]=true, [250077]=true, [250078]=true, [250079]=true, [250080]=true, [250081]=true, [263509]=true, [263512]=true,
    [267341]=true, [268912]=true, [268913]=true, [274971]=true, [274976]=true, [286152]=true, [287973]=true, [287974]=true,
}
function C.IsExperienceFood(itemID)
    return experienceFoods[itemID] == true
end

-- 无限服已理解与未理解的法师卷轴，背包分类和银行快捷存取共用。
local mageScrolls = {}
for _, id in ipairs({
    211780,211784,211785,211786,211787,211853,211854,211855,
    213543,213544,213545,213546,213547,281015,281016,281017,281018,
    211800,211953,211954,211955,211956,211957,213548,213549,213550,213551,
    213564,216879,217495,217496,223171,274947,275067,275069,
    277483,277484,277485,277486,277487,277488,277489,277490,277491,277492,277493,
    277494,277495,277496,277497,277498,277499,277500,277501,277502,277503,277504,
}) do mageScrolls[id] = true end
function C.IsMageScroll(item)
    return mageScrolls[item.itemID] == true
end

-- wowf 70959 ItemSparse：遭劫的空箱、各类待填装箱、交付用的密封箱。
local supplyCrates = {[248549]=true}
for id=248682,248699 do supplyCrates[id]=true end
for id=248702,248713 do supplyCrates[id]=true end
for id=248765,248779 do supplyCrates[id]=true end

function C:IsSupplyCrate(itemID)
    return supplyCrates[itemID]==true
end

function C.HasEquipSlot(slot)
    return slot ~= nil and slot ~= "" and slot ~= "INVTYPE_NON_EQUIP" and slot ~= "INVTYPE_NON_EQUIP_IGNORE"
end
function C:IsUnboundEquipment(item)
    return (item.classID == 2 or item.classID == 4) and item.bindType == onEquip and item.bound == false
        and not item.gearTrade and C.HasEquipSlot(item.equipLoc)
end

local setGroupPrefix = "equipment-set:"
function C:SetGroupName(group)
    if group and group:sub(1,#setGroupPrefix)==setGroupPrefix then return group:sub(#setGroupPrefix+1) end
end
function C:IsFixedGearGroup(group)
    return group==self.tradeGroup or self:SetGroupName(group)~=nil
end
local equipmentOrder = { INVTYPE_WEAPON=1, INVTYPE_2HWEAPON=1, INVTYPE_WEAPONMAINHAND=1,
    INVTYPE_WEAPONOFFHAND=2, INVTYPE_SHIELD=2, INVTYPE_HOLDABLE=2, INVTYPE_HEAD=3, INVTYPE_NECK=4,
    INVTYPE_SHOULDER=5, INVTYPE_CLOAK=6, INVTYPE_CHEST=7, INVTYPE_ROBE=7, INVTYPE_WRIST=8,
    INVTYPE_HAND=9, INVTYPE_WAIST=10, INVTYPE_LEGS=11, INVTYPE_FEET=12, INVTYPE_FINGER=13,
    INVTYPE_TRINKET=14, INVTYPE_RANGED=15, INVTYPE_RANGEDRIGHT=15, INVTYPE_THROWN=15,
    INVTYPE_RELIC=15, INVTYPE_BODY=16, INVTYPE_TABARD=17 }
local validSections = {}
for _, id in ipairs(C.sections) do validSections[id] = true end

C.ruleSections = { "general", "consumable", "equipment", "material", "system", "other" }
C.ruleLimits = { rules = 100, types = 24, itemIDs = 64, classID = 255, subClassID = 255, itemID = 2147483647 }
local function IsInteger(value, min, max)
    return type(value) == "number" and value >= min and value <= max and value == math.floor(value)
end
local function IsBoundedList(list, limit)
    if type(list) ~= "table" or #list > limit then return false end
    local count = 0
    for index in pairs(list) do
        if not IsInteger(index, 1, #list) then return false end
        count = count + 1
    end
    return count == #list
end

-- Additional schema fields. The profile validator still owns the legacy fields.
function C:ValidateRuleFields(rule)
    if type(rule) ~= "table" then return false end
    local limits = self.ruleLimits
    if rule.binding ~= nil and rule.binding ~= "unboundBoe" then return false end
    if rule.types ~= nil then
        if not IsBoundedList(rule.types, limits.types) then return false end
        local seen = {}
        for _, entry in ipairs(rule.types) do
            if type(entry) ~= "table" or not IsInteger(entry.classID, 0, limits.classID)
                or entry.subClassID ~= nil and not IsInteger(entry.subClassID, 0, limits.subClassID) then return false end
            for key in pairs(entry) do if key ~= "classID" and key ~= "subClassID" then return false end end
            local key = entry.subClassID and entry.classID * 256 + entry.subClassID or -entry.classID - 1
            if seen[key] then return false end
            seen[key] = true
        end
    end
    if rule.itemIDs ~= nil then
        if not IsBoundedList(rule.itemIDs, limits.itemIDs) then return false end
        local seen = {}
        for _, id in ipairs(rule.itemIDs) do
            if not IsInteger(id, 1, limits.itemID) or seen[id] then return false end
            seen[id] = true
        end
    end
    return true
end

local function Priority(rule)
    local value = tonumber(rule.priority)
    if value and value == value then return value end
    return 0
end
function C:OrderRules(rules, includeDisabled)
    local result = {}
    for _, rule in ipairs(type(rules) == "table" and rules or {}) do
        if type(rule) == "table" and (includeDisabled or rule.enabled ~= false)
            and type(rule.id) == "string" and validSections[rule.section] then
            result[#result + 1] = rule
        end
    end
    table.sort(result, function(a,b)
        local ap, bp = Priority(a), Priority(b)
        if ap ~= bp then return ap > bp end
        return a.id < b.id
    end)
    return result
end

local function CompileRule(rule)
    local result = {
        id = rule.id, section = rule.section, name = rule.name, order = tonumber(rule.order) or 0,
        contains = rule.contains, exclude = rule.exclude, any = rule.any,
        classID = tonumber(rule.classID), quality = tonumber(rule.quality),
        equipLoc = rule.equipLoc, minLevel = tonumber(rule.minLevel),
        binding = rule.binding,
    }
    if type(rule.types) == "table" and #rule.types > 0 then
        result.classID, result.typeLookup = nil, {}
        for _, entry in ipairs(rule.types) do
            if entry.subClassID == nil then
                result.typeLookup[entry.classID] = true
            elseif result.typeLookup[entry.classID] ~= true then
                local subclasses = result.typeLookup[entry.classID] or {}
                subclasses[entry.subClassID] = true
                result.typeLookup[entry.classID] = subclasses
            end
        end
    end
    if type(rule.itemIDs) == "table" and #rule.itemIDs > 0 then
        result.itemLookup = {}
        for _, id in ipairs(rule.itemIDs) do result.itemLookup[id] = true end
    end
    return result
end

function C:PrepareRule(rule)
    if self:ValidateRuleFields(rule) then return CompileRule(rule) end
end

function C:Compile(rules)
    local result = self:OrderRules(rules)
    result.byID = {}
    local count = 0
    for _, rule in ipairs(result) do
        if self:ValidateRuleFields(rule) then
            count = count + 1
            local entry = CompileRule(rule)
            result[count] = entry
            if not result.byID[entry.id] then result.byID[entry.id] = entry end
            if entry.binding then result.usesBinding = true end
        end
    end
    for index = #result, count + 1, -1 do result[index] = nil end
    return result
end

local function Contains(name, text)
    return type(name) == "string" and name:find(text, 1, true) ~= nil
end
local function MatchRule(rule, item)
    if type(rule.exclude) == "string" and rule.exclude ~= "" and Contains(item.name, rule.exclude) then return false end
    local any = rule.any == true
    local checked = false
    if rule.typeLookup or rule.classID ~= nil then
        local classes = rule.typeLookup
        local entry = classes and classes[item.classID]
        local match = classes and (entry == true or type(entry) == "table" and entry[item.subClassID] == true)
            or not classes and item.classID == rule.classID
        if match == any then return any end
        checked = true
    end
    if rule.quality ~= nil then
        if (item.quality == rule.quality) == any then return any end
        checked = true
    end
    if type(rule.equipLoc) == "string" and rule.equipLoc ~= "" then
        if (item.equipLoc == rule.equipLoc) == any then return any end
        checked = true
    end
    if rule.minLevel and rule.minLevel > 0 then
        if ((item.level or 0) >= rule.minLevel) == any then return any end
        checked = true
    end
    if type(rule.contains) == "string" and rule.contains ~= "" then
        if Contains(item.name, rule.contains) == any then return any end
        checked = true
    end
    if rule.binding == "unboundBoe" then
        if C:IsUnboundEquipment(item) == any then return any end
        checked = true
    end
    if rule.itemLookup then
        if (rule.itemLookup[item.itemID] == true) == any then return any end
        checked = true
    end
    return checked and not any
end
function C:RuleMatches(rule, item)
    local entry = self:PrepareRule(rule)
    return entry ~= nil and MatchRule(entry, item)
end

function C:CompiledRuleMatches(rule, item)
    return MatchRule(rule, item)
end

function C.IsJunk(item)
    return item.quality==0 and item.system~="toy"
end
function C:IsFixedItemCategory(item)
    return item.gearTrade or item.gearSet or item.quality == 0
end

function C:Classify(item, config, compiled, ignoreRecent)
    if item.gearTrade then return "equipment", self.tradeGroup, -2, nil, "trade" end
    if item.gearSet then return "equipment", setGroupPrefix..item.gearSet.name, -1, nil, "set" end
    if item.system == "toy" then return "general", "collection", 2 end
    if item.quality == 0 then return "junk", "", 0, nil, "junk" end
    if item.new and not ignoreRecent and config.showRecentItems~=false then return "recent", "", 0, nil, "recent" end
    local itemKey = tostring(item.itemID)
    local manual = config.manual[itemKey]
    if compiled then
        local target = manual and compiled.byID and compiled.byID[manual]
        if target then return target.section, target.name or target.id, target.order, target.id, "manual" end
        for _, rule in ipairs(compiled) do
            if MatchRule(rule, item) then return rule.section, rule.name or rule.id, rule.order, rule.id, "rule" end
        end
    end
    if config.favorites[itemKey] or YUI.IsForever
        and (item.itemID == hearthstoneID or item.itemID == nightWatchTorchID or C.IsConjured(item)) then
        return "general", "favorites", 0
    end
    if YUI.IsForever then
        local reagentClasses = classSpellReagents[item.itemID]
        if reagentClasses then
            playerClass = playerClass or Unit.GetClassToken("player")
            if reagentClasses[playerClass] then return "general", "favorites", 0 end
            return "other", "spell_reagents", -1
        end
        if C.IsCampingItem(item) then return "system", "camp", item.itemID == cozySleepingBagID and -2 or 0 end
        if C.IsEnchantingRod(item) then return "material", "enchanting_rods", 11.5 end -- 原生附魔材料的子类顺序为 12。
    end
    if item.system then return "system", item.system, 0 end
    local class = item.classID
    if YUI.IsForever and supplyCrates[item.itemID] then return "other", "supply_crates", -2 end
    local relation=B:GetQuestItemRelation(item.itemID)
    local taskOnly=relation and relation.questOnly and class==(relation.classID or 12)
    if class==12 or taskOnly or item.quest and not (relation and relation.ordinary) then
        if YUI.IsForever then return "other", "quest", -3 end
        return "general", "quest", 1
    end
    if YUI.IsForever and (C.IsMageScroll(item) or class == 0 and item.subClassID == 4) then
        return "consumable", "scrolls", 4
    end
    if C.IsWeaponEnhancement(item) then return "consumable", "enhancement", 7 end
    if YUI.IsForever and (class == 1 or class == 11) then return "other", "bags", -.5 end
    if class == 2 or class == 4 then
        if YUI.IsForever then
            if item.equipLoc ~= nil and not C.HasEquipSlot(item.equipLoc) then return "other", "", 0 end
            if self:IsUnboundEquipment(item) then return "equipment", "boe", math.huge end
        end
        return "equipment", item.equipLoc or "equipment", equipmentOrder[item.equipLoc] or 99
    elseif class == 0 or class == 3 or class == 8 then
        return "consumable", item.subType or "consumable", item.subClassID or 99
    elseif class == 5 or class == 7 or class == 9 or class == 19 then
        return "material", item.subType or "material", item.subClassID or 99
    elseif class == 15 and (item.subClassID == 2 or item.subClassID == 5) then return "general", "collection", 2 end
    return "other", "", 0
end
function C:Matches(item, query)
    if not query or query == "" then return true end
    local haystack = string.lower((item.name or "") .. " " .. (item.subType or "") .. " " .. tostring(item.itemID or ""))
    for token in string.gmatch(string.lower(query), "%S+") do
        local operator, level = token:match("^([<>]=?)(%d+)$")
        if operator then
            local n, value = tonumber(level), item.level or 0
            if operator == ">" and value <= n or operator == ">=" and value < n or operator == "<" and value >= n or operator == "<=" and value > n then return false end
        elseif token == "new" or token == B:T("search.new") then
            if not item.new then return false end
        elseif not haystack:find(token, 1, true) then return false end
    end
    return true
end
-- 这些物品每件独占一格，只允许随身分类背包合并显示。
local singleSlotDisplayItems = {
    [6265]="ignoreBinding", -- 灵魂碎片
    [5523]=true, [5524]=true, [7973]=true, -- 小蚌壳、厚蚌壳、巨型蚌壳
    [18232]=true, -- 修理机器人74A型
}
local function GroupKey(item, allowSingleSlotItems)
    if item.empty or item.held or not item.itemID or item.classID==2 or item.classID==4 then return nil end
    if item.maxCharges and item.charges==nil then return nil end
    local ignoreBinding
    if (item.maxStack or 1)<=1 then
        local listed=allowSingleSlotItems and item.link and item.link~="" and singleSlotDisplayItems[item.itemID]
        local charged=YUI.IsForever and item.charges~=nil and (item.classID==0 or item.chargeConsumable)
        if item.maxStack~=1 or not (listed or charged) or C.HasEquipSlot(item.equipLoc) then return nil end
        ignoreBinding=listed=="ignoreBinding"
    end
    local binding=ignoreBinding and "" or tostring(item.bound==true)
    return tostring(item.itemID).."\031"..tostring(item.link or "").."\031"..binding.."\031"..tostring(item.quality)
        .."\031"..tostring(item.maxStack).."\031"..tostring(item.charges or ""),ignoreBinding
end
function C:StackKey(item)
    return (GroupKey(item))
end
function C:DisplayGroupKey(item)
    return GroupKey(item,YUI.IsForever)
end
function C:SameStack(a,b,ignoreDisplayBinding)
    return a and b and a.itemID==b.itemID and a.link==b.link and (ignoreDisplayBinding or (a.bound==true)==(b.bound==true))
        and a.quality==b.quality and a.maxStack==b.maxStack and a.charges==b.charges and a.classID==b.classID
end
function C:QuickAccessOrder(itemID)
    if itemID == hearthstoneID then return 1 end
    if itemID == nightWatchTorchID then return 2 end
    return classSpellReagents[itemID] and 4 or 3
end
function C:Compare(a,b)
    if a.section == "junk" and b.section == "junk" then
        local av, bv = (a.price or math.huge) * (a.displayCount or a.count), (b.price or math.huge) * (b.displayCount or b.count)
        if av ~= bv then return av < bv end
    end
    if a.groupOrder ~= b.groupOrder then return a.groupOrder < b.groupOrder end
    if a.groupOrder == -1 then
        local ao,bo=a.gearSet and a.gearSet.order or 0,b.gearSet and b.gearSet.order or 0
        if ao~=bo then return ao<bo end
    end
    if a.group ~= b.group then return a.group < b.group end
    if a.itemID and b.itemID then
        if a.itemID~=b.itemID then
            if YUI.IsForever and a.section=="general" and b.section=="general" and a.group=="favorites" then
                local ao,bo=self:QuickAccessOrder(a.itemID),self:QuickAccessOrder(b.itemID)
                if ao~=bo then return ao<bo end
            end
            return a.itemID<b.itemID
        end
        if a.charges~=b.charges then
            if a.charges==nil or b.charges==nil then return b.charges==nil end
            if a.charges==0 or b.charges==0 then return b.charges==0 end
            return a.charges<b.charges
        end
        if a.link~=b.link then return tostring(a.link)<tostring(b.link) end
        if (a.bound==true)~=(b.bound==true) then return a.bound~=true end
        if a.quality~=b.quality then return (a.quality or -1)<(b.quality or -1) end
        if a.count~=b.count then return a.count<b.count end
    end
    if a.bag ~= b.bag then return a.bag < b.bag end
    return a.slot < b.slot
end
