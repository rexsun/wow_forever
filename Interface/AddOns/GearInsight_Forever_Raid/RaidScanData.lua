-- 无限「团本」页签：团队扫描 · 数据表（12-09 从 GuildInsight 团队扫描第一批 addon-guild/GuildInsight/RaidScanData.lua 原样移植，HOLD）
--   原需求：用户 12-09「gins插件，增加 团队扫描功能，看看BUFF全不全，合剂全不全，各种有必要的检查」→ 再「Gearinsight增加团本页签，里面整和团队扫描功能」
--   ⛔ 两份数据表要一起改（GuildInsight 那份保持不动、仍 HOLD）
-- 来源（⛔ 别凭记忆加 id，加之前照下面的路子查客户端数据）：
--   ① 团队 BUFF：开服客户端技能书 services/dashboard/static/data/forever/spellbook.json（1.60.1.70862），
--      同《无限》插件 GearInsight_Forever_BuffCheck/BuffCheck.lua 的 B.TYPES（11-25 逐条核过）；
--      另补 wago.tools SpellName（build 1.60.1.70862）里同名的高等级 / 新 id：坚韧祷言 450086、王者祝福 1213408
--   ② 圣骑士祝福：技能书里圣骑士只有 力量 / 智慧 / 王者（天赋）+ 强效力量 / 强效智慧 / 强效王者；
--      ⛔ 拯救 / 光明 / 庇护：技能书里没有（0 条），SpellName 里「Blessing of Salvation」只剩 DNT 测试法术 →《无限》没有这几种，不列
--   ③ 合剂 / 药剂 / 食物：wago.tools DB2（build 1.60.1.70862）Item(ClassID 0 / SubclassID 3 合剂 · 2 药剂 · 5 食物)
--      → ItemXItemEffect → ItemEffect.SpellID → SpellMisc.DurationIndex（持续 ≥ 10 分钟的才算增益）；
--      食物增益按 SpellEffect.EffectTriggerSpell 往下追到「进食充分」（Well Fed，15 分钟）+ SpellName 里所有「Well Fed」
--      剔掉的工具类：语言药剂 2336、侦测类 6512 / 11389 / 11407 / 12608、水下呼吸 7178 / 22807、水上行走 11319、采集透视 1250887、变大 1328118、经验 1328127
--   ④ 叠加规则（客户端能看到的只有这一条）：Spell.Description 里四种合剂都写「You can only have the effect of one flask at a time」（同时只能有一种合剂）；
--      药剂描述里没有任何互斥 / 战斗药剂 / 守护药剂字样，客户端也没有药剂分组表 —— 经典旧世「同类药剂互相顶掉」是服务器端规则 → ⛔ 未核实，待真机喝两瓶看
--      所以默认口径：有合剂或者有任意一瓶药剂就不算缺（设置里能改成「必须有合剂」）
--   ⑤ 灵魂石：GearInsight_Forever_ClassWarlock/SoulstoneTrack.lua（物品 → 物品效果 → 法术）：初级 20707 · 次级 20762 · 灵魂石 20763 · 强效 20764 · 特效 20765
local _, ns = ...; ns = _G.GearInsightForever or ns

local D = {}
ns.RaidScanData = D

-- 职业：没蓝的（智力 / 精神 / 智慧祝福对他们没用）；近战 + 猎人（力量祝福有用）
D.NO_MANA = { WARRIOR = true, ROGUE = true, DEATHKNIGHT = true }
D.MELEE = { WARRIOR = true, ROGUE = true, HUNTER = true, PALADIN = true, SHAMAN = true, DRUID = true }
D.CLASSES = { "WARRIOR", "PALADIN", "SHAMAN", "HUNTER", "ROGUE", "MAGE", "WARLOCK", "PRIEST", "DRUID" }
D.CLASS_CN = { WARRIOR = "战士", PALADIN = "圣骑士", SHAMAN = "萨满", HUNTER = "猎人", ROGUE = "盗贼", MAGE = "法师", WARLOCK = "术士", PRIEST = "牧师", DRUID = "德鲁伊" }
D.CLASS_EN = { WARRIOR = "Warrior", PALADIN = "Paladin", SHAMAN = "Shaman", HUNTER = "Hunter", ROGUE = "Rogue", MAGE = "Mage", WARLOCK = "Warlock", PRIEST = "Priest", DRUID = "Druid" }
D.CLASS_HEX = { WARRIOR = "c79c6e", PALADIN = "f58cba", HUNTER = "abd473", ROGUE = "fff569", PRIEST = "ffffff", SHAMAN = "0070de", MAGE = "69ccf0", WARLOCK = "9482c9", DRUID = "ff7d0a" }
-- 阵容「缺哪个关键职业」看这几个（12-09 用户例子：没萨满 / 没德鲁伊 / 没术士）
D.KEY_CLASSES = { "PRIEST", "MAGE", "DRUID", "PALADIN", "SHAMAN", "WARLOCK", "WARRIOR" }

-- 团队 BUFF：k = 设置键；cls = 谁能给；mana = 只对有蓝的；talent = 天赋（团里没人身上有就不算缺，只提示）；opt = 默认不算缺（设置里能打开）
D.BUFFS = {
    { k = "fort", cls = "PRIEST", cn = "耐力", en = "Stamina", ids = { 1243, 1244, 1245, 2791, 10937, 10938, 21562, 21564, 450086 } },          -- 真言术：韧 1-6 / 坚韧祷言
    { k = "int", cls = "MAGE", mana = true, cn = "智力", en = "Intellect", ids = { 1459, 1460, 1461, 10156, 10157, 23028 } },                     -- 奥术智慧 1-5 / 奥术光辉
    { k = "motw", cls = "DRUID", cn = "野性印记", en = "Mark of the Wild", ids = { 1126, 5232, 6756, 5234, 8907, 9884, 9885, 21849, 21850 } },   -- 野性印记 1-7 / 野性赐福
    { k = "spirit", cls = "PRIEST", mana = true, talent = true, cn = "精神", en = "Spirit", ids = { 14752, 14818, 14819, 27841, 27681 } },      -- 神圣之灵 1-4（天赋）/ 精神祷言
    { k = "shadow", cls = "PRIEST", opt = true, cn = "暗影防护", en = "Shadow Prot.", ids = { 976, 10957, 10958, 27683 } },                     -- 防护暗影 1-3 / 暗影防护祷言
}
-- 圣骑士祝福：一个圣骑士给一个人只能挂一种；同一个人身上不同圣骑士的不同祝福可以并存
D.BLESS = {
    { k = "might", melee = true, cn = "力量", en = "Might", ids = { 19740, 19834, 19835, 19836, 19837, 19838, 25291, 25782, 25916 } },
    { k = "wis", mana = true, cn = "智慧", en = "Wisdom", ids = { 19742, 19850, 19852, 19853, 19854, 25290, 25894, 25918 } },
    { k = "kings", talent = true, cn = "王者", en = "Kings", ids = { 20217, 25898, 1213408 } },
}
-- 合剂（2 小时，死亡不掉；同时只能一种）
D.FLASK = { 17624, 17626, 17627, 17628, 17629, 1293740, 1293741, 1293742, 1293743 }
-- 药剂（30 / 60 分钟；含赞扎 2 小时）
D.ELIXIR = {
    673, 2367, 2374, 2378, 3160, 3164, 3166, 3219, 3220, 3222, 3223, 3593, 7844, 11328, 11334, 11348, 11349, 11371, 11390, 11396, 11405, 11474,
    17038, 17535, 17537, 17538, 17539, 21920, 24361, 24363, 439959, 1245244, 1245249, 1310077,
    1250918, 1250920, 1250922, 1250924, 1250925, 1250926, 1250928, 1250931, 1250932, 1250940, 1250941, 1250942, 1250944, 1250948,
    1250971, 1250972, 1250974, 1250976, 1250978, 1250979, 1250981, 1250984, 1250985, 1250986, 1250988, 1250989,
    1327736, 1327737, 1327738, 1327751, 1327753, 1328032,
    24382, 24383, 24417, 30003, 30331, 30336, 30338,   -- 赞扎之魂 / 迅捷 / 光泽（含永久版）
}
-- 食物（进食充分 15 分钟；几种小吃 / 饮料 10 分钟）；另按名字认（客户端「进食充分」= GetSpellName(19705)）
D.FOOD = {
    19705, 19706, 19708, 19709, 19710, 19711, 24799, 24870, 25694, 25941, 25661, 18125, 18141, 18191, 23697, 470361, 470367,
    1225778, 1225779, 1225780, 1225782, 1248406, 1248420, 1248421, 1248422, 1248688, 1249519, 1249520, 1249521, 1249523,
    1249907, 1249926, 1249927, 1283082, 1294007, 1302064, 1319310,
}
D.FOOD_NAME_ID = 19705
D.SOULSTONE = { 20707, 20762, 20763, 20764, 20765 }

-- spellId → { kind, k }（kind = buff / bless / flask / elixir / food / ss）
local BYID = {}
for _, t in ipairs(D.BUFFS) do for _, id in ipairs(t.ids) do BYID[id] = { kind = "buff", k = t.k } end end
for _, t in ipairs(D.BLESS) do for _, id in ipairs(t.ids) do BYID[id] = { kind = "bless", k = t.k } end end
for _, id in ipairs(D.FLASK) do BYID[id] = { kind = "flask", k = "flask" } end
for _, id in ipairs(D.ELIXIR) do BYID[id] = { kind = "elixir", k = "elixir" } end
for _, id in ipairs(D.FOOD) do BYID[id] = { kind = "food", k = "food" } end
for _, id in ipairs(D.SOULSTONE) do BYID[id] = { kind = "ss", k = "ss" } end
D.BYID = BYID

-- 名字兜底（客户端法术名 → 同上）：读不到 spellId 时按名字认；第一次用时填
local BYNAME, named = {}, false
function D.ByName(n)
    if not named then
        named = true
        local function nameOf(id)
            local ok, v
            if C_Spell and C_Spell.GetSpellName then ok, v = pcall(C_Spell.GetSpellName, id) end
            if (not ok or (issecretvalue and issecretvalue(v)) or type(v) ~= "string" or v == "") and GetSpellInfo then ok, v = pcall(GetSpellInfo, id) end
            if ok and not (issecretvalue and issecretvalue(v)) and type(v) == "string" and v ~= "" then return v end
            return nil
        end
        for id, v in pairs(BYID) do
            local s = nameOf(id)
            if s and not BYNAME[s] then BYNAME[s] = v end
        end
        local wf = nameOf(D.FOOD_NAME_ID)
        if wf then BYNAME[wf] = { kind = "food", k = "food" } end
    end
    return BYNAME[n]
end
function D.Classify(sid, name)
    if sid and BYID[sid] then return BYID[sid] end
    if name then return D.ByName(name) end
    return nil
end
function D.Buff(k) for _, t in ipairs(D.BUFFS) do if t.k == k then return t end end end
function D.Bless(k) for _, t in ipairs(D.BLESS) do if t.k == k then return t end end end
