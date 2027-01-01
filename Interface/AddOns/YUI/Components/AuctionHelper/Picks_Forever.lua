-- 无限服推荐是目录的只读视图，绝不把角色筛选结果写入 DIY 清单。
local _, addonNs = ...
local ns = _G.YUI or addonNs
if not (ns and ns.IsForever and ns.AuctionHelperForeverData) then return end

local catalog = ns.AuctionHelperForeverData
local Picks = {}
ns.AuctionHelperPicks = Picks

-- 1.60.1.71619 SkillLine。营地要求父技能，绷带要求无限服子技能。
local skills = { 164, 165, 171, 197, 202, 333, 182, 186, 393, 185, 129, 356 }
local parent = {
    [2937] = 171, [2938] = 164, [2939] = 185, [2940] = 333, [2941] = 202, [2942] = 129,
    [2943] = 356, [2944] = 182, [2945] = 165, [2946] = 186, [2947] = 393, [2948] = 197,
}
local camp = {
    [164] = 279944, [165] = 279978, [171] = 279956, [202] = 279950, [333] = 279976,
    [182] = 279962, [186] = 279960, [393] = 279979, [185] = 279981, [129] = 279968, [356] = 279967,
}

-- 由 Core 校验当前职业和已应用的三系分组。零点或并列时没有唯一主系。
local function ReadTree(class)
    local talent = ns.API.Talent
    local info = talent and talent.GetCurrentConfigurationSpecializationInfo
        and talent.GetCurrentConfigurationSpecializationInfo()
    if not info or info.classFile ~= class then return end
    local a, b, c = info.points1, info.points2, info.points3
    if not (a and b and c) then return end
    if (a > b and a > c) or (b > a and b > c) or (c > a and c > b) then
        return info.treeIndex, info.name
    end
end

function Picks:ReadContext(faction, newLevel)
    local api = ns.API
    local unit, prof, security = api.Unit, api.Profession, api.Security
    local level = unit and unit.GetPlayerLevel and unit.GetPlayerLevel()
    if security then level = security.SafeNumber(newLevel) or level end
    local ranks = {}
    if prof and security and prof.GetProfessions and prof.GetProfessionInfo then
        local indexes = { pcall(prof.GetProfessions) }
        if indexes[1] then
            -- 不能用 ipairs：采集/辅助专业槽位之前可能有空位。
            for i = 2, 8 do
                local slot = security.SafeNumber(indexes[i])
                if slot and slot > 0 then
                    local ok, skill, _, rank = pcall(prof.GetProfessionInfo, slot)
                    if ok then
                        skill, rank = security.SafeNumber(skill), security.SafeNumber(rank)
                        if skill and rank and rank > 0 then ranks[parent[skill] or skill] = rank end
                    end
                end
            end
        end
    end
    if prof and prof.GetSkillLineRank then
        for child, skill in pairs(parent) do
            local rank = prof.GetSkillLineRank(child)
            if not rank or rank <= 0 then rank = ranks[skill] or prof.GetSkillLineRank(skill) end
            if rank and rank > 0 then ranks[skill] = rank end
        end
    end
    local class = unit and unit.GetClassToken and unit.GetClassToken("player")
    local tree, treeName = ReadTree(class)
    return {
        level = level, faction = faction, ranks = ranks,
        class = class, tree = tree, treeName = treeName,
    }
end

function Picks:SameContext(a, b)
    if not a or not b or a.level ~= b.level or a.class ~= b.class or a.faction ~= b.faction
        or a.tree ~= b.tree then return false end
    for _, id in ipairs(skills) do
        if a.ranks[id] ~= b.ranks[id] then return false end
    end
    return true
end

-- 每对数字为 ItemSparse.RequiredLevel（绷带为 RequiredSkillRank）与物品 ID。
-- 同系列只取当前最高可用档，效果按 ItemXItemEffect → ItemEffect → Spell 核对。
local tiers = {
    health = { 1,118, 3,858, 12,929, 21,1710, 35,3928, 45,13446 },
    mana = { 5,2455, 14,3385, 22,3827, 31,6149, 41,13443, 49,13444 },
    rejuvenation = { 5,2456, 35,9144, 50,18253 },
    rage = { 4,5631, 25,5633, 46,13442 },
    aid = { 1,1251, 20,2581, 50,3530, 75,3531, 100,6450, 125,6451, 150,8544, 175,8545, 200,14529, 225,14530 },
    drink = { 1,249871, 5,249872, 15,249873, 25,249874, 35,249875, 45,249876 },
    staminaFood = { 1,6888, 5,250080, 15,3665, 25,250078, 35,17222, 45,250068 },
    agilityFood = { 1,2680, 5,3662, 15,12209, 25,3728, 35,18045, 45,250069 },
    strengthFood = { 1,2681, 5,3220, 15,2685, 25,250074, 35,250065, 45,20452 },
    intellectFood = { 1,250079, 5,250077, 15,12210, 25,250073, 35,250076, 45,250075 },
    healingFood = { 1,249865, 5,249866, 15,249867, 25,249868, 35,249869, 45,249870 },
    attackFood = { 1,787, 5,4592, 25,8364, 35,13932, 45,13934 },
    -- 25 级咸水海鲜炖肉 +14 法伤，30 级美味鼠尾鱼只有 +7，后者仅在展开时补充。
    spellFood = { 5,5095, 10,21072, 25,274971, 35,13931, 45,13935 },
    spell = { 5,250932, 15,250933, 25,250934, 35,250935, 45,250936, 55,250937 },
    attack = { 5,250938, 15,250939, 25,250940, 35,250941, 45,250942, 55,250943 },
    healing = { 5,250944, 15,250945, 25,250946, 35,250947, 45,250948, 55,250949 },
    strength = { 1,2454, 20,3391, 45,250349, 48,9206, 55,250351 },
    agility = { 2,2457, 18,3390, 27,8949, 38,9187, 46,13452 },
    arcane = { 1,247754, 25,250342, 37,9155, 47,13454 },
    intellect = { 10,3383, 37,9179, 55,250337 },
    spirit = { 5,250344, 25,250345, 45,250346, 55,250347 },
    restoration = { 5,250330, 25,250331, 45,250332, 55,250333 },
    regen = { 5,250339, 25,250340, 40,20007, 55,250341 },
    fortitude = { 2,2458, 25,3825, 45,250334, 55,250335 },
    armor = { 16,3389, 29,8951, 43,13445, 55,250329 },
    shield = { 33,4623, 46,13455 },
    wizardOil = { 5,20744, 30,20746, 40,20750, 45,20749 },
    manaOil = { 20,20745, 40,20747, 45,20748 },
    sharp = { 1,2862, 5,2863, 15,2871, 25,7964, 35,12404, 50,18262 },
    blunt = { 1,3239, 5,3240, 15,3241, 25,7965, 35,12643 },
    scope = { 5,4405, 10,4406, 20,4407, 30,10546, 40,10548, 50,18283, 60,279272 },
    kit = { 1,2304, 5,2313, 20,4265, 30,8173, 40,15564, 50,18251 },
    magicKit = { 15,252436, 30,252452, 40,252462, 50,252487 },
    attackKit = { 15,252437, 30,252453, 40,252463, 50,252488 },
}
local function Best(key, value)
    local series = tiers[key]
    for i = #series - 1, 1, -2 do
        if value >= series[i] then return series[i + 1] end
    end
    return nil
end

-- 未确定主系时保留职业通用选择，萨满的近战补给走力量。
local roles = {
    WARRIOR = { melee = true, strength = true, tank = true, rage = true },
    ROGUE = { melee = true, agility = true },
    HUNTER = { ranged = true, agility = true, mana = true },
    MAGE = { caster = true, mana = true },
    WARLOCK = { caster = true, mana = true },
    PRIEST = { caster = true, healer = true, mana = true },
    PALADIN = { melee = true, strength = true, tank = true, healer = true, mana = true },
    SHAMAN = { melee = true, strength = true, caster = true, healer = true, mana = true },
    DRUID = { melee = true, agility = true, tank = true, rage = true, caster = true, healer = true, mana = true },
}

-- wowf 1.60.1.71619 TraitNodeGroupDisplayInfo.OrderIndex，与 Core 的三系顺序一致。
-- 共用消耗品的天赋复用同一项。野性兼顾猫熊，团本可手选坦克。
local healer = { role = "heal", healer = true, mana = true }
local warrior = { role = "arms", melee = true, strength = true, rage = true }
local trees = {
    WARRIOR = { warrior, warrior,
        { role = "tank", melee = true, strength = true, tank = true, rage = true } },
    PALADIN = { healer,
        { role = "tank", melee = true, strength = true, tank = true, mana = true, school = 21546 },
        { role = "ret", melee = true, strength = true, mana = true, school = 21546 } },
    HUNTER = { roles.HUNTER, roles.HUNTER, { melee = true, agility = true, mana = true, survival = true } },
    ROGUE = { roles.ROGUE, roles.ROGUE, roles.ROGUE },
    PRIEST = { healer, healer, { role = "shadow", caster = true, mana = true, school = 9264 } },
    SHAMAN = {
        { role = "elemental", caster = true, mana = true, school = 250343 },
        { role = "enhance", melee = true, strength = true, mana = true, school = 250343 },
        healer },
    MAGE = { roles.MAGE, { caster = true, mana = true, school = 6373 },
        { caster = true, mana = true, school = 17708 } },
    WARLOCK = { { caster = true, mana = true, school = 9264 },
        { caster = true, mana = true, school = 9264 }, { caster = true, mana = true, school = 6373 } },
    DRUID = { { role = "balance", caster = true, mana = true, school = 250343 },
        { role = "cat", melee = true, agility = true, mana = true, rage = true, tank = true },
        healer },
}
local schoolLevels = { [6373] = 18, [17708] = 28, [9264] = 40, [21546] = 40, [250343] = 55 }

local function Job(ctx)
    local classTrees = trees[ctx.class]
    return classTrees and classTrees[ctx.tree] or roles[ctx.class] or {}
end

-- 11 类是通用材料包。草药、附魔为专用容器；初级采矿包和剥皮包拾取绑定。
local function ReagentBags(ctx, group, add)
    for _, skill in ipairs(skills) do
        if (ctx.ranks[skill] or 0) > 0 then
            group("reagent-bags")
            add(254079, 254133, 254139)
            if (ctx.ranks[182] or 0) > 0 then add(22251, 22252) end
            if (ctx.ranks[333] or 0) > 0 then add(22248, 22249) end
            return
        end
    end
end
local function Supplies(ctx, raid, group, add)
    local level = ctx.level or 1
    local job = Job(ctx)
    local physical = job.melee or job.ranged
    local magic = job.caster or job.healer
    local tank = job.role == "tank"
    local function best(key) return Best(key, level) end

    if raid and level >= 50 then
        group("flasks")
        if level >= 55 then
            add(274273, 274274, 274276, job.melee and 274275)
        end
        add(job.tank and 13510, job.caster and 13512, job.mana and 13511, 13513)
    end
    group(raid and "raidFood" or "xpFood")
    add(tank and best("staminaFood"), tank and level >= 35 and 286152,
        job.strength and best("strengthFood"), job.agility and best("agilityFood"),
        physical and best("attackFood"), job.caster and best("spellFood"),
        job.healer and best("healingFood"), magic and best("intellectFood"),
        level >= 35 and 13928, not tank and best("staminaFood"),
        job.mana and best("drink"), level >= 55 and 267341)

    group("recovery")
    add(best("health"), job.mana and best("mana"), job.mana and best("rejuvenation"),
        Best("aid", ctx.ranks[129] or 0), job.rage and best("rage"))
    group("burst")
    add(physical and best("attack"), job.caster and best("spell"), job.healer and best("healing"))

    group("elixirs")
    add(tank and best("armor"), tank and best("fortitude"),
        job.healer and best("restoration"), job.strength and best("strength"), job.agility and best("agility"),
        physical and level < 18 and 247755, job.melee and level >= 55 and 250350,
        job.ranged and level >= 55 and 250328, job.school and level >= schoolLevels[job.school] and job.school,
        job.caster and best("arcane"), magic and best("intellect"), magic and best("spirit"),
        job.mana and best("regen"),
        not tank and job.tank and best("armor"), not tank and best("fortitude"))
    if raid then
        group("protection")
        add(job.tank and best("shield"), level >= 45 and 3387, level >= 32 and level < 48 and 9036)
        if level >= 48 then add(13457, 13456, 13458, 13459, 13460, 13461) end
    end
    group("enhance")
    local weapon = job.melee and ctx.class ~= "DRUID"
    add(tank and level >= 60 and 279258, job.ranged and best("scope"), weapon and best("sharp"), weapon and best("blunt"),
        job.healer and best("manaOil"), magic and best("wizardOil"), magic and best("magicKit"),
        physical and best("attackKit"), not tank and job.tank and level >= 60 and 279258,
        (not job.tank or level < 60) and best("kit"))
    group("utility")
    add(not raid and level >= 5 and 2459, level >= 20 and 5634, level >= 32 and 9030, level >= 47 and 13462)
    if not raid then
        group("bags")
        if level < 15 then add(4238, 4240, 4245)
        elseif level < 35 then add(4245, 10050, 14046)
        else add(10050, 14046, 4500) end
        add(14155, 14156)
        ReagentBags(ctx, group, add)
    end
end

local function Materials(ctx, group, add, locale, all)
    local tools = {}
    for _, id in ipairs(skills) do
        local rank, stages = ctx.ranks[id], catalog.professionMaterials[id]
        if rank and stages then
            for i = #stages, 1, -1 do
                local stage = stages[i]
                if rank >= stage[1] then
                    local category = group("materials", locale["forever.skill." .. id] .. "  ·  " .. rank, id)
                    if all then category.stages, category.stage = stages, i end
                    for j = 2, #stage do add(stage[j]) end
                    break
                end
            end
            if rank >= (id == 185 and 1 or 20) then
                local item = camp[id]
                if id == 197 then
                    item = ctx.faction == "Horde" and 279972 or ctx.faction == "Alliance" and 279973 or nil
                end
                if item then tools[#tools + 1] = item end
            end
        end
    end
    group("camp-basic")
    -- 基础营火消耗普通木柴，三档营火均需要燧石和火绒。专业配方的木柴仍可在原栏展开。
    if #tools > 0 then add(4470, 4471) end
    for _, id in ipairs(tools) do add(id) end
    ReagentBags(ctx, group, add)
end

-- 保留完整目录的等级短签；推荐页已按等级过滤，直接标记收益方便选择。
local effectTags = {
    [6888] = "sta", [250080] = "sta", [3665] = "sta",
    [2680] = "agi", [3662] = "agi", [12209] = "agi",
    [3220] = "str", [250074] = "str", [21217] = "spell",
    [250077] = "int", [250073] = "int", [250076] = "int",
    [274273] = "hit", [274274] = "crit", [274275] = "expertise", [274276] = "haste",
}
-- 补齐升级档位，不扩充可复制目录或占用 DIY 容量。
local foodTags = {
    strengthFood = "forever.effect.str", agilityFood = "forever.effect.agi",
    intellectFood = "forever.effect.int", staminaFood = "forever.effect.sta",
    attackFood = "forever.tag.i13934", spellFood = "forever.effect.spell", healingFood = "tag.healing",
}
local colorSource = {
    xpFood = "food-level", raidFood = "food-level", elixirs = "caster",
    enhance = "armor-kits", materials = "ore-bars",
}
local function RaidOptions(view, ctx)
    if view == "raid" and (ctx.level or 0) >= 55 and ctx.level <= 60 and ns.AuctionHelperRaidPicks then
        return ns.AuctionHelperRaidPicks.roles[ctx.class]
    end
end

-- 展开时给同名的低档药剂和食物加上等级，保留原始短签供右键加入清单。
local rankTags = {
    staminaFood = "sta", agilityFood = "agi", strengthFood = "str", intellectFood = "int", spellFood = "spell",
    attackFood = "ap", healingFood = "heal",
    strength = "str", agility = "agi", intellect = "int", spirit = "spi", arcane = "spell",
    restoration = "heal", regen = "regen", armor = "armor", fortitude = "fort",
}
local function IndexRanks(items, locale)
    local ranked, lower = {}, {
        [279258] = 18251, [250338] = 250347,
        [13933] = 13931,
        [14155] = 4500, [4500] = 14046, [14046] = 10050, [10050] = 4245, [4245] = 4240, [4240] = 4238,
        [254079] = 254035, [254035] = 253973, [253973] = 253667, [253667] = 253664, [253664] = 277715,
        [22251] = 22250, [22248] = 22246,
    }
    for key, series in pairs(tiers) do
        local format = rankTags[key] and locale["forever.tier." .. rankTags[key]]
        for i = 2, #series, 2 do
            local id = series[i]
            if i > 2 then lower[id] = series[i - 2] end
            if format and items[id] then
                ranked[id] = { id = id, tagKey = items[id].tagKey, tag = format:format(series[i - 1]) }
            end
        end
    end
    lower[13931], lower[21217] = 21217, 274971
    ranked[21217] = { id = 21217, tagKey = items[21217].tagKey, tag = locale["forever.tier.spell"]:format(30) }
    -- 15 级两种耐力食物同档，推荐页仍只显示原来的代表项。
    lower[3665], lower[5527] = 5527, 250080
    if ranked[3665] and items[5527] then
        ranked[5527] = { id = 5527, tagKey = items[5527].tagKey, tag = ranked[3665].tag }
    end
    return lower, ranked
end

-- 只沿当前页已选物品向下找同系档位。团本有独立物品，不能从目录反推整页。
local function Expand(tab, picks, ctx, seen)
    if not seen then
        seen = {}
        for _, category in ipairs(tab.data) do
            for _, row in ipairs(category.rows) do
                for _, item in ipairs(row) do seen[item.id] = true end
            end
        end
    end
    -- 展开低档和补充材料时沿用推荐行的去重范围。
    for _, category in ipairs(tab.data) do
        local included = seen[category] or seen
        local rows, originalCount, extra = category.rows, #category.rows
        local function Append(id)
            if included[id] then return end
            local item = picks.ranked[id] or picks.items[id]
            if not item and category.stages then
                -- 配方补充材料按需创建，复用同一物品，不占用可复制的内置清单和 DIY 容量。
                item = { id = id, tagKey = "forever.tag.i" .. id }
                picks.items[id] = item
            end
            if not item then return end
            if not extra or #extra == 8 then
                extra = {}
                rows[#rows + 1] = extra
            end
            extra[#extra + 1], included[id] = item, true
        end
        if category.stages then
            -- 本专业核心材料排在跨专业辅料之前，避免低档精华被大量配方用料隔开。
            for i = category.stage, 1, -1 do
                local stage = category.stages[i]
                if i < category.stage then
                    for j = 2, #stage do Append(stage[j]) end
                end
                if stage.extra then
                    for _, id in ipairs(stage.extra) do
                        if catalog.materialPriority[id] == category.skill then Append(id) end
                    end
                end
            end
            for i = category.stage, 1, -1 do
                local more = category.stages[i].extra
                if more then
                    for _, id in ipairs(more) do Append(id) end
                end
            end
            category.stages, category.stage = nil, nil
        else
            local function AppendSeries(id)
                while id do
                    Append(id)
                    id = picks.lower[id]
                end
            end
            -- 神圣防护和海加尔山移速属于特定场景，展开团本清单时才补进原组。
            if category.key == "defense" then Append(13460) end
            if category.key == "food" then
                if tab.role == "tank" then Append(286152) end
                if tab.role == "ret" then AppendSeries(13934) end
                Append(267341)
            end
            -- 团本推荐只收录符文布绷带，急救不足 200 时仍可展开当前能用的低档。
            if category.key == "mana" or category.key == "recovery" then
                local aid = ctx.ranks and ctx.ranks[129] or 0
                if aid > 0 and aid < 200 then AppendSeries(Best("aid", aid)) end
            end
            for i = 1, originalCount do
                for _, item in ipairs(rows[i]) do
                    local id = item.id
                    if id == 274971 and ctx.level >= 30 then Append(21217) end
                    -- 法系团本只取猫鼬、灰熊的爆击收益，不扩展成纯力量、敏捷药剂。
                    if not (category.key == "crit" and (id == 13452 or id == 250351)) then
                        AppendSeries(picks.lower[id])
                    end
                end
            end
        end
    end
    return tab
end

function Picks:Build(view, ctx, locale, role, all)
    local options = RaidOptions(view, ctx)
    local job = options and Job(ctx)
    local raid = options and ns.AuctionHelperRaidPicks:Build(ctx, role or job.role or options[1], locale, job)
    if raid and not all then return raid end
    if not self.items then
        -- 燧石和火绒仅用于动态营地清单，不占用可复制的内置清单容量。
        self.items, self.colors = {
            [4471] = { id = 4471, tagKey = "forever.tag.i4471" },
            [286152] = { id = 286152, tagKey = "forever.tag.i3389" },
        }, {}
        for _, category in ipairs(catalog.data) do
            self.colors[category.key] = category.bgColor
            for _, row in ipairs(category.rows) do
                for _, item in ipairs(row) do
                    local effect = effectTags[item.id]
                    self.items[item.id] = effect and { id = item.id, tagKey = "forever.effect." .. effect } or item
                end
            end
        end
        for key, tagKey in pairs(foodTags) do
            local series = tiers[key]
            for i = 2, #series, 2 do
                local id = series[i]
                if not self.items[id] then self.items[id] = { id = id, tagKey = tagKey } end
            end
        end
    end
    if all and self.rankLocale ~= locale then
        self.lower, self.ranked = IndexRanks(self.items, locale)
        self.rankLocale = locale
    end
    if raid then return Expand(raid, self, ctx) end
    local categories, seen = {}, {}
    local category, row
    local function Group(key, title, skill)
        category = { name = title or locale["forever.category." .. key], color = self.colors[colorSource[key] or key], rows = {} }
        -- 专业各自列出共用材料，其他分组继续整页去重。
        if skill then
            category.skill = skill
            seen[category] = {}
        end
        categories[#categories + 1] = category
        row = nil
        return category
    end
    local function Add(...)
        local included = seen[category] or seen
        for i = 1, select("#", ...) do
            local id = select(i, ...)
            local item = self.items[id]
            if item and not included[id] then
                if not row or #row >= 8 then
                    row = {}
                    category.rows[#category.rows + 1] = row
                end
                row[#row + 1] = item
                included[id] = true
            end
        end
    end
    if view == "materials" then
        Materials(ctx, Group, Add, locale, all)
    else
        Supplies(ctx, view == "raid", Group, Add)
    end
    local tab = { data = categories }
    if all then Expand(tab, self, ctx, seen) end
    for i = #categories, 1, -1 do
        if #categories[i].rows == 0 then table.remove(categories, i) end
    end
    return tab
end

local Header = {}
Header.__index = Header
local views = { level = true, raid = true, materials = true, custom = true }

function Header:ReadPlayer(faction, newLevel)
    local nextContext = Picks:ReadContext(faction, newLevel)
    if Picks:SameContext(self.context, nextContext) then return false end
    self.context = nextContext
    if self.db and not self.db.foreverView and self.view ~= "custom" then self.view = self:DefaultView() end
    return true
end

function Header:RefreshTalent(event, configID)
    local ctx, talent = self.context, ns.API.Talent
    if not ctx or not talent then return false end
    if event == "TRAIT_CONFIG_UPDATED" and talent.IsAppliedTraitConfigUpdate
        and not talent.IsAppliedTraitConfigUpdate(configID) then return false end
    local tree, name = ReadTree(ctx.class)
    if ctx.tree == tree then return false end
    ctx.tree, ctx.treeName = tree, name
    return not self.trading and (self.view == "level" or self.view == "raid")
end

function Header:DefaultView()
    return (self.context.level or 1) >= 60 and "raid" or "level"
end

function Header:SelectList(id, edit)
    if edit and (not id or ns.AuctionHelperProfiles:IsOfficial(id)) then return end
    local editor = ns.AuctionHelperEditor
    if editor.window and editor.window:IsShown() then
        self.nav:SetValue(self.trading and "trade" or self.view, true)
        self.dropdown:SetValue(editor.profileID, true)
        editor:RequestProfileSwitch(id)
        return
    end
    if not ns.AuctionHelperProfiles:Select(self.config.getDB(), id) then return end
    if editor.RefreshSettings then editor:RefreshSettings() end
    self.config.onChanged()
    if edit then editor:Open(self.config) end
end

function Header:SelectView(view)
    if view == "trade" or (self.trading and view == self.view) then
        self.trading = view == "trade"
        self.rebuild()
        return
    end
    if not views[view] then return end
    if view == self.view and not self.all and not self.trading then return end
    self.view, self.all, self.trading = view, false, false
    self.config.getDB().foreverView = view
    self.rebuild(1)
end

function Header:Resolve(profile, lists, changed)
    local L, ctx, db = self.locale, self.context, self.config.getDB()
    local custom = not profile.official
    if changed or self.db ~= db then
        self.db = db
        local view = changed and "custom" or db.foreverView
        self.view = views[view] and view or (custom and "custom" or self:DefaultView())
        self.all, self.trading = false, false
        if changed then db.foreverView = self.view end
    end
    local diy = not self.trading and self.view == "custom"
    self.nav:SetValue(self.trading and "trade" or self.view, true)
    local options = not self.trading and RaidOptions(self.view, ctx)
    local chooseRole = options and #options > 1
    self.role:SetShown(not not chooseRole)
    self.hint:SetWidth(chooseRole and 108 or self.width - 94)
    self.toggle:SetShown(not self.trading and not diy)
    self.new:SetShown(diy)
    self.dropdown:SetShown(diy)
    self.edit:SetShown(diy and custom)
    self.hint:SetShown(not self.trading and not diy)
    self.customID = diy and custom and profile.id or nil
    if self.trading then return {}, false end
    if diy then
        -- 内置清单只在下拉框中合并展示，不复制到玩家存档。
        local profiles = ns.AuctionHelperProfiles
        local builtIn = profiles.defaultTemplate
        self.options = {
            { text = L["forever.custom.builtin"]:format(profiles:GetProfileName(builtIn, L)), value = builtIn.id },
        }
        for _, list in ipairs(lists.profiles) do
            self.options[#self.options + 1] = { text = list.name, value = list.id }
        end
        self.dropdown:SetWidth(self.width - (custom and 120 or 60))
        self.dropdown:RefreshOptions()
        self.dropdown:SetValue(profile.id, true)
        return profile.tabs, true
    end
    self.toggle:SetText(L[self.all and "forever.view.back" or "forever.view.all"])
    local role
    if chooseRole then
        local saved = type(db.foreverRaidRoles) == "table" and db.foreverRaidRoles[ctx.class]
        local auto = Job(ctx).role or options[1]
        if self.roleClass ~= ctx.class or self.autoRole ~= auto then
            self.roleClass, self.autoRole, self.roleItems = ctx.class, auto, {}
            for i, key in ipairs(options) do
                self.roleItems[i] = { text = L["forever.role." .. key], value = key }
            end
            self.roleItems[#options + 1] = { text = L["forever.role.auto"]:format(L["forever.role." .. auto]), value = "auto" }
            self.role:RefreshOptions()
        end
        for _, key in ipairs(options) do if key == saved then role = saved end end
        self.role:SetValue(role or "auto", true)
    end
    local tab = Picks:Build(self.view, ctx, L, role, self.all)
    if self.view == "materials" then
        self.hint:SetText(L[self.all and "forever.view.catalog" or "forever.view.bySkill"])
        if #tab.data == 0 then
            self.toggle:Hide()
            self.hint:SetText(L["forever.view.noSkill"])
            -- 无专业时仍能直接浏览可复制的内置材料清单。
            return { ns.AuctionHelperProfiles.defaultTemplate.tabs[4] }, false
        end
    elseif not ctx.level then
        self.hint:SetText(L["forever.view.unknown"])
    else
        local class = ctx.class and roles[ctx.class] and L["forever.class." .. ctx.class] or ""
        local tree = not chooseRole and ctx.treeName
        local player = L[(chooseRole or self.all or tree) and "forever.view.shortPlayer" or "forever.view.player"]
            :format(ctx.level, tree and self.all and tree or class)
        if tree and not self.all then player = player .. " · " .. tree end
        if self.all and not chooseRole then player = player .. " · " .. L["forever.view.catalog"] end
        self.hint:SetText(player)
    end
    return { tab }, false
end

function Header:Track(control)
    self.controls[#self.controls + 1] = control
    return control
end

function Header:CreateTabs(parent, width, items, value, onChange, secondary)
    return self:Track(ns.AuctionHelperControls:Tabs(parent, {
        width = width, height = 26, items = items, value = value,
        equalWidth = true, gap = 2, itemPaddingX = 3, indicatorOverhang = 0, secondary = secondary,
        fontSizeKey = "font.size.md", onChange = onChange,
    }, self.skin))
end

function Header:Button(parent, options)
    return self:Track(ns.AuctionHelperControls:Button(parent, options, self.skin))
end

function Header:Field(field)
    return self:Track(ns.AuctionHelperControls:Field(field, self.skin))
end

function Header:RefreshControls()
    for _, control in ipairs(self.controls) do control:RefreshSkin() end
end

function Picks:CreateHeader(frame, config, rebuild, text, locale, width, inset, skin)
    local form = ns.GUI2.Form
    local self = setmetatable({
        config = config, rebuild = rebuild, locale = locale, options = {}, width = width,
        roleItems = {}, controls = {}, skin = skin,
    }, Header)
    local function Button(key, w, x, y, click)
        local button = self:Button(frame, {
            text = locale[key], width = w, height = 24, fontSizeKey = "font.size.md", tone = "default", onClick = click,
        })
        button:SetPoint("TOPLEFT", inset + x, y)
        return button
    end
    local items = {}
    for i, view in ipairs({ "level", "raid", "materials", "custom" }) do
        local key = view == "custom" and "forever.view.shortCustom" or "forever.view." .. view
        items[i] = { text = locale[key], value = view }
    end
    if ns.AuctionHelperTrade then
        items[#items + 1] = { text = locale["forever.trade.open"], value = "trade" }
    end
    self.canvas = self:Track(ns.AuctionHelperControls:Canvas(frame, skin))
    -- 顶部操作区横跨整个窗口，物品网格仍在右侧为滚动条留白。
    self.nav = self:CreateTabs(frame, width, items, "level", function(_, view) self:SelectView(view) end)
    self.nav:SetPoint("TOPLEFT", inset, -30)
    self.hint = text(frame, "", 12, "color.text.secondary", "LEFT")
    self.canvas:Label(self.hint, "cream")
    self.hint:SetPoint("TOPLEFT", inset + 2, -66)
    self.hint:SetWidth(width - 98)
    self.hint:SetWordWrap(false)
    self.role = self:Field(form:CreateDropdown(frame, {
        width = width - 206, height = 24, options = function() return self.roleItems end,
        onChange = function(_, value)
            local class, db = self.roleClass, self.db
            if not class or not db or self.trading or self.view ~= "raid" then return end
            if value == "auto" then
                if type(db.foreverRaidRoles) == "table" then db.foreverRaidRoles[class] = nil end
            else
                if type(db.foreverRaidRoles) ~= "table" then db.foreverRaidRoles = {} end
                db.foreverRaidRoles[class] = value
            end
            self.rebuild(1)
        end,
    }))
    self.role:SetPoint("TOPLEFT", inset + 112, -60)
    self.toggle = Button("forever.view.all", 88, width - 88, -60, function()
        self.all = not self.all
        self.rebuild(1)
    end)
    self.new = Button("common.new", 56, width - 56, -60, function()
        ns.AuctionHelperEditor:NewCustom(config)
    end)
    self.edit = Button("common.edit", 56, width - 116, -60, function()
        self:SelectList(self.customID, true)
    end)
    self.dropdown = self:Field(form:CreateDropdown(frame, {
        width = width - 120, height = 24, options = function() return self.options end,
        onChange = function(_, id) self:SelectList(id) end,
    }))
    self.dropdown:SetPoint("TOPLEFT", inset, -60)
    return self
end
