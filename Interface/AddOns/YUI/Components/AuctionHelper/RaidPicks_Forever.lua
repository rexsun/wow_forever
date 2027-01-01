-- 国服无限 1.60.1.71619。只读推荐，不依赖完整目录，也不写入自定义清单。
local _, addonNs = ...
local ns = _G.YUI or addonNs
if not (ns and ns.IsForever) then return end

local RaidPicks = {}
ns.AuctionHelperRaidPicks = RaidPicks

-- 同效物品仍按各自的 ID 单独搜索。没有覆盖短签时沿用完整目录的物品键。
local tags = {
    [274273] = "forever.effect.hit", [274274] = "forever.effect.crit",
    [274275] = "forever.effect.expertise", [274276] = "forever.effect.haste",
    [20452] = "forever.effect.str", [250070] = "forever.effect.str", [250071] = "forever.effect.str",
    [250069] = "forever.effect.agi", [250072] = "forever.effect.agi",
    [13929] = "forever.effect.crit", [13932] = "forever.tag.i13934", [13933] = "forever.raid.tag.spell28",
    [13935] = "forever.raid.tag.spell28", [13931] = "forever.raid.tag.spell22",
    [21023] = "forever.raid.tag.sta25", [250068] = "forever.raid.tag.sta20", [250081] = "forever.raid.tag.sta20",
    [250066] = "forever.effect.int", [250067] = "forever.effect.int", [250075] = "forever.effect.int",
    [277493] = "forever.effect.int",
    [249870] = "tag.healing", [249876] = "forever.tag.i250344",
    [9206] = "forever.effect.str", [9187] = "forever.effect.agi",
    [12820] = "forever.raid.tag.firewater", [246948] = "forever.raid.tag.purified",
    [12217] = "forever.raid.tag.chili", [21151] = "forever.raid.tag.rum",
    [13454] = "forever.effect.spell", [6373] = "tag.flame", [17708] = "forever.raid.tag.frost",
    [250341] = "forever.raid.tag.mp5", [250333] = "tag.healing",
    [250943] = "forever.tag.i13934", [250937] = "forever.effect.spell", [250949] = "tag.healing",
    [13442] = "forever.raid.tag.rage", [7676] = "forever.raid.tag.energy",
    [9224] = "forever.raid.tag.demon", [250955] = "forever.raid.tag.beast", [250954] = "forever.raid.tag.elemental",
    [250953] = "forever.raid.tag.dragon", [8956] = "forever.raid.tag.immolation",
    [277499] = "forever.raid.tag.frostBlast", [260814] = "forever.raid.tag.dynamite", [18641] = "forever.raid.tag.engineer",
    [13446] = "tag.health", [13444] = "tag.mana", [18253] = "forever.raid.tag.both", [20520] = "tag.rune",
    [250335] = "forever.tag.i2458", [20004] = "forever.raid.tag.regen", [9088] = "forever.raid.tag.gift",
    [13455] = "forever.raid.tag.stoneshield", [3387] = "forever.raid.tag.physical",
    [18262] = "forever.effect.crit", [12404] = "tag.blade", [12643] = "tag.blunt",
    [20749] = "forever.raid.tag.brilliant", [20750] = "forever.raid.tag.wizard",
    [20748] = "forever.raid.tag.betterManaOil", [20747] = "forever.raid.tag.manaOil",
    [277502] = "forever.effect.crit", [277500] = "tag.flame", [277501] = "forever.raid.tag.frost",
    [277494] = "forever.effect.hit", [18283] = "forever.effect.hit", [10548] = "tag.damage",
    [279272] = "forever.effect.crit", [252488] = "forever.raid.tag.attackKit",
    [252487] = "forever.raid.tag.spellKit", [279258] = "forever.raid.tag.tankKit",
}
local items = {}
local function Item(id)
    local item = items[id]
    if not item then
        item = { id = id, tagKey = tags[id] or "forever.tag.i" .. id }
        items[id] = item
    end
    return item
end

-- 首项为主系不明确时的默认打法。换角色后不沿用其他职业的打法及专用品。
local roles = {
    WARRIOR = { "arms", "tank" }, PALADIN = { "ret", "heal", "tank" },
    SHAMAN = { "enhance", "elemental", "heal" }, DRUID = { "cat", "balance", "tank", "heal" },
    PRIEST = { "shadow", "heal" }, MAGE = { "mage" }, ROGUE = { "rogue" },
    HUNTER = { "hunter" }, WARLOCK = { "warlock" },
}
RaidPicks.roles = roles

-- 复用购物目录的分类配色。团本分组按实际用途映射到相同色系。
local colors = {
    flasks = "CC6600", food = "339933", pairs = "CC6600", firewater = "CC6600",
    hunter = "CC6600", crit = "2266AA", school = "2266AA", healing = "339933",
    tank = "339933", threat = "CC6600", burst = "8E44AD", gear = "9933CC",
    staff = "9933CC", scope = "9933CC", recovery = "8E44AD", mana = "8E44AD", defense = "557C53",
}

-- ReadContext 已把急救 2942 归到 129。只列团本常用的符文布两档。
local function Bandage(rank)
    if rank >= 225 then return 14530 end
    if rank >= 200 then return 14529 end
end

function RaidPicks:Build(ctx, role, L, job)
    local class, level = ctx.class, ctx.level
    local options = roles[class]
    local data = {}
    if not options or not level or level < 55 or level > 60 then return { data = data } end
    local selected = options[1]
    for i = 2, #options do
        if options[i] == role then selected = role end
    end
    role = selected
    local survival = role == "hunter" and job and job.survival
    local tank, heal, hunter = role == "tank", role == "heal", role == "hunter" and not survival
    -- 单一打法的职业仍区分学派。未确定主系时保留原来的多学派候选。
    local mage, warlock = role == "mage", role == "warlock"
    local focused = ctx.tree and job
    local fire = (mage or warlock) and (not focused or job.school == 6373)
    local frost = mage and (not focused or job.school == 17708)
    local shadow = warlock and (not focused or job.school == 9264)
    local paladin = class == "PALADIN"
    local feral = role == "cat" or (tank and class == "DRUID")
    local melee = tank or feral or survival or role == "arms" or role == "ret" or role == "enhance" or role == "rogue"
    local physical = melee or hunter
    local caster = not (physical or heal)
    local hybrid = role == "ret" or role == "enhance" or (tank and paladin)
    local mana = class ~= "WARRIOR" and class ~= "ROGUE"
    local ranks = ctx.ranks
    local aid = Bandage(ranks and ranks[129] or 0)
    local engineer = (ranks and ranks[202] or 0) >= 250
    local function Group(key, ...)
        local row = {}
        for i = 1, select("#", ...) do
            local id = select(i, ...)
            if id then row[#row + 1] = Item(id) end
        end
        data[#data + 1] = { key = key, name = L["forever.raid." .. key], color = colors[key], rows = { row } }
    end

    -- 自然系列的额外属性仅在海加尔山、海加尔峰和深穴生效。精确只针对躲闪/招架。
    Group("flasks", (caster or hybrid) and 13512, mana and 13511, 13510, tank and 13513,
        not heal and 274273, 274274, melee and 274275, 274276)

    if tank then
        Group("food", 21023, 250068, 250081)
        Group("tank", 250329, 250335, 20004, 13455, 9088, 21151)
        Group("threat", 12820, 246948, 13452, 9206, 12217, paladin and 13454, paladin and 21546, mana and 250341)
    elseif heal then
        -- 先知茶 +44 治疗强度，邪恶冰沙 +20 精神（并非固定回蓝），法系输出优先法伤和爆击食物。
        Group("food", 249870, 249876, 250075, 250066, 250067)
        Group("crit", 250337, 250338, 250348)
        Group("healing", 250333, 250341, 250336, 21151)
    elseif hunter then
        -- 火酒只增加近战攻强。猎人可选敏捷/爆击或敏捷/智力。
        Group("food", 250072, 250069, 13932, 13934)
        Group("hunter", 13452, 250328, 250341, 21151)
    elseif melee then
        if role == "ret" then
            Group("food", 20452, 13935, 13933)
        elseif role == "rogue" or feral or survival then
            Group("food", 250072, 250069, 13932, 13934)
        else
            Group("food", 20452, 250071, 250070, 13932, 13934)
        end
        -- 猫鼬+力量 / 灰熊+敏捷。不能把两个带爆击的药剂配为一组。
        Group("pairs", 13452, 9206, 250351, 9187)
        local school = paladin and 21546 or role == "enhance" and 250343
        Group("firewater", 12820, 246948, 12217, 21151, mana and 250341,
            hybrid and 13454, school, role == "enhance" and 6373)
    else
        Group("food", 13935, 13933, 13931, 13928, 13929)
        Group("crit", 250337, 250338, 250348, 13452, 250351, role == "mage" and 277493)
        Group("school", 13454, (role == "balance" or role == "elemental") and 250343,
            (role == "shadow" or shadow) and 9264, frost and 17708,
            (fire or role == "elemental") and 6373, 250341, 21151)
    end

    -- 屠魔、屠兽均有近战和远程效果，元素清除仅提高法术伤害。安全型号无工程门槛。
    if not heal then
        Group("burst", (class == "WARRIOR" or feral) and 13442, physical and 250943,
            (caster or hybrid) and 250937, physical and 9224, physical and 250955,
            (caster or hybrid) and 250954, not (hunter or tank) and 250953,
            not (hunter or tank or hybrid) and 8956,
            role == "mage" and 277499, 260814, engineer and 18641)
    end

    -- 18262 是可交易的元素磨刀石，同名 287980 绑定。变形不推荐武器伤害石。
    local kit = (caster or heal) and 252487 or 252488
    if tank and level == 60 then kit = 279258 end
    if hunter then
        Group("scope", level == 60 and 279272, 18283, 10548, 20748, 20747, kit)
    elseif role == "mage" then
        Group("staff", 20749, 20750, kit, 277502, fire and 277500, frost and 277501, 277494)
    elseif caster or heal or feral then
        Group("gear", not feral and 20749, caster and 20750, 20748, 20747, kit)
    else
        Group("gear", 18262, 12404, 12643, paladin and 20749, paladin and 20750, kit, role == "ret" and 252487)
    end

    -- 蓟叶茶职业掩码 1032（盗贼、德鲁伊），只供能量打法。黑暗符文会消耗生命。
    Group(mana and "mana" or "recovery", 13446, mana and 13444, mana and 18253, mana and 20520,
        (role == "rogue" or role == "cat") and 7676, aid, heal and 250949,
        not tank and 250329, not tank and 250335, not mana and not tank and 20004, not mana and not tank and 3387)
    Group("defense", 13457, 13456, 13458, 13459, 13461, 5634, 13462)
    return { data = data, role = role }
end
