-- 12-28 角色面板 / 观察窗「GI 装备洞察」侧边栏 v2（按需加载子插件 GearInsight_Forever_GearSide）
--   2026 暗黑磨砂玻璃（Linear / Midnight HUD）设计语言 + 多图标视觉体系：
--   ① 深邃暗夜底板 + 职业色 2px 顶部辉光线 + 柔和微渐变顶栏，彻底告别老式黄框线；
--   ② 顶部角色头像（SetPortraitTexture）+ 等级胶囊 + 职业/GI 标识 + 图标化「最佳装备 / 简报 / 关闭」微按钮；
--   ③ Bento 战备总览卡片：28 专精真实技能图标下拉切换 + 精确套装件数（2/5）+ 渐变进度条 + 图标化平均装等 / 达标 / 附魔 / 耐久 KPI + 缺口筛选；
--   ④ 22px 舒展行高 + 20px 裁边品质框图标 + 左侧状态色条与柔和水平渐变晕染 + 图标化附魔指示（绿勾/金钻/橙叹）+ 实时评分/海山前20排名与概率；
--   ⑤ < 60 级自带 GetItemStats 实时权重兜底评分（世界掉落 / 无限新装一样出精准评分，不再出大片 --）；按职业区分「圣契 / 图腾 / 神像 / 远程」。
--   ⛔ 晚于主插件加载：文件头 ns = _G.GearInsightForever or ns；保密值先过 ns.Secret；不碰暴雪全局、只 HookScript；提示用 SetInventoryItem
local _, ns = ...; ns = _G.GearInsightForever or ns

local GS = {}
ns.GearSide = GS
local L = function(a, b) return ns.L and ns.L(a, b) or a end
local FONT = STANDARD_TEXT_FONT or "Fonts\\ARKai_T.ttf"

local SLOTS = {
    { "head",     "HeadSlot",          "头部", "Head",  true  },
    { "neck",     "NeckSlot",          "颈部", "Neck",  true  },
    { "shoulder", "ShoulderSlot",      "肩部", "Shld",  true  },
    { "back",     "BackSlot",          "背部", "Back",  true  },
    { "chest",    "ChestSlot",         "胸部", "Chest", true  },
    { "wrist",    "WristSlot",         "手腕", "Wrist", true  },
    { "hands",    "HandsSlot",         "手部", "Hands", true  },
    { "waist",    "WaistSlot",         "腰部", "Waist", false },
    { "legs",     "LegsSlot",          "腿部", "Legs",  true  },
    { "feet",     "FeetSlot",          "脚部", "Feet",  true  },
    { "finger1",  "Finger0Slot",       "戒 1", "Rng1",  false },
    { "finger2",  "Finger1Slot",       "戒 2", "Rng2",  false },
    { "trinket1", "Trinket0Slot",      "饰 1", "Trk1",  false },
    { "trinket2", "Trinket1Slot",      "饰 2", "Trk2",  false },
    { "main",     "MainHandSlot",      "主手", "Main",  true  },
    { "off",      "SecondaryHandSlot", "副手", "Off",   true  },
    { "ranged",   "RangedSlot",        "远程", "Rngd",  true  },
}
GS.SLOTS = SLOTS

local RANGED_LABEL = {
    Paladin = { "圣契", "Libram" },
    Shaman  = { "图腾", "Totem" },
    Druid   = { "神像", "Idol" },
}
local CK = { finger1 = "finger", finger2 = "finger", trinket1 = "trinket", trinket2 = "trinket" }
local PAIR = { finger1 = "finger2", finger2 = "finger1", trinket1 = "trinket2", trinket2 = "trinket1" }
local SLOT_CN_SCORE = {
    head = "头部", neck = "颈部", shoulder = "肩部", back = "背部", chest = "胸部", wrist = "手腕",
    hands = "手", waist = "腰部", legs = "腿部", feet = "脚", finger1 = "手指", finger2 = "手指",
    trinket1 = "饰品", trinket2 = "饰品", main = "武器", off = "副手", ranged = "远程",
}
local NO_ENCH_RANGED = { Paladin = true, Shaman = true, Druid = true, Priest = true, Mage = true, Warlock = true }

local SPEC_ZH_FALLBACK = {
    Arms = "武器", Fury = "狂怒", Protection = "防护", Retribution = "惩戒", Holy = "神圣",
    BeastMastery = "野兽控制", Marksmanship = "射击", Survival = "生存",
    Assassination = "刺杀", Combat = "战斗", Subtlety = "敏锐",
    Shadow = "暗影", Discipline = "戒律", Enhancement = "增强", Elemental = "元素", Restoration = "恢复",
    Arcane = "奥术", Fire = "火焰", Frost = "冰霜",
    Affliction = "痛苦", Demonology = "恶魔", Destruction = "毁灭",
    Feral = "野性", Guardian = "守护", Balance = "平衡",
}

-- 28 专精原生经典图标（全部 1.12 / 1.60.1 内置贴图，绝不绿块）
local SPEC_ICON = {
    ["Warrior/Arms"]          = "Interface\\Icons\\INV_Sword_04",
    ["Warrior/Fury"]          = "Interface\\Icons\\Ability_Warrior_InnerRage",
    ["Warrior/Protection"]    = "Interface\\Icons\\Ability_Warrior_DefensiveStance",
    ["Paladin/Retribution"]   = "Interface\\Icons\\Spell_Holy_AuraOfLight",
    ["Paladin/Protection"]    = "Interface\\Icons\\Spell_Holy_DevotionAura",
    ["Paladin/Holy"]          = "Interface\\Icons\\Spell_Holy_HolyBolt",
    ["Hunter/BeastMastery"]   = "Interface\\Icons\\Ability_Hunter_BeastTaming",
    ["Hunter/Marksmanship"]   = "Interface\\Icons\\Ability_Marksmanship",
    ["Hunter/Survival"]       = "Interface\\Icons\\Ability_Hunter_SwiftStrike",
    ["Rogue/Assassination"]   = "Interface\\Icons\\Ability_Rogue_Eviscerate",
    ["Rogue/Combat"]          = "Interface\\Icons\\Ability_BackStab",
    ["Rogue/Subtlety"]        = "Interface\\Icons\\Ability_Stealth",
    ["Priest/Shadow"]         = "Interface\\Icons\\Spell_Shadow_ShadowWordPain",
    ["Priest/Discipline"]     = "Interface\\Icons\\Spell_Holy_WordFortitude",
    ["Priest/Holy"]           = "Interface\\Icons\\Spell_Holy_Renew",
    ["Shaman/Enhancement"]    = "Interface\\Icons\\Spell_Nature_LightningShield",
    ["Shaman/Elemental"]      = "Interface\\Icons\\Spell_Nature_Lightning",
    ["Shaman/Restoration"]    = "Interface\\Icons\\Spell_Nature_MagicImmunity",
    ["Mage/Arcane"]           = "Interface\\Icons\\Spell_Holy_MagicalSentry",
    ["Mage/Fire"]             = "Interface\\Icons\\Spell_Fire_FlameBolt",
    ["Mage/Frost"]            = "Interface\\Icons\\Spell_Frost_FrostBolt02",
    ["Warlock/Affliction"]    = "Interface\\Icons\\Spell_Shadow_DeathCoil",
    ["Warlock/Demonology"]    = "Interface\\Icons\\Spell_Shadow_SummonVoidWalker",
    ["Warlock/Destruction"]   = "Interface\\Icons\\Spell_Shadow_RainOfFire",
    ["Druid/Feral"]           = "Interface\\Icons\\Ability_Druid_CatForm",
    ["Druid/Guardian"]        = "Interface\\Icons\\Ability_Racial_BearForm",
    ["Druid/Balance"]         = "Interface\\Icons\\Spell_Nature_StarFall",
    ["Druid/Restoration"]     = "Interface\\Icons\\Spell_Nature_HealingTouch",
}
local CLASS_ICON = {
    WARRIOR = "Interface\\Icons\\INV_Sword_27",
    PALADIN = "Interface\\Icons\\INV_Hammer_01",
    HUNTER  = "Interface\\Icons\\INV_Weapon_Bow_07",
    ROGUE   = "Interface\\Icons\\INV_ThrowingKnife_04",
    PRIEST  = "Interface\\Icons\\INV_Staff_30",
    SHAMAN  = "Interface\\Icons\\Spell_Nature_BloodLust",
    MAGE    = "Interface\\Icons\\INV_Staff_13",
    WARLOCK = "Interface\\Icons\\Spell_Nature_Drowsy",
    DRUID   = "Interface\\Icons\\INV_Misc_MonsterClaw_04",
}

-- 现代暗黑屏高对比品质色（比 2004 原版 #0070dd 在暗底上更通透清晰）
local QC_HEX = {
    [0] = "94a3b8", [1] = "e2e8f0", [2] = "4ade80", [3] = "38bdf8", [4] = "c084fc", [5] = "fb923c",
}
local Q_RGB = {
    [0] = { 0.58, 0.64, 0.72 }, [1] = { 0.89, 0.91, 0.94 }, [2] = { 0.29, 0.87, 0.50 },
    [3] = { 0.22, 0.74, 0.97 }, [4] = { 0.75, 0.52, 0.99 }, [5] = { 0.98, 0.57, 0.24 },
}
local CLASS_RGB = {
    WARRIOR = { 0.78, 0.61, 0.43 }, PALADIN = { 0.96, 0.55, 0.73 }, HUNTER  = { 0.67, 0.83, 0.45 },
    ROGUE   = { 1.00, 0.96, 0.41 }, PRIEST  = { 0.94, 0.96, 1.00 }, SHAMAN  = { 0.14, 0.58, 0.98 },
    MAGE    = { 0.25, 0.78, 0.92 }, WARLOCK = { 0.65, 0.55, 0.92 }, DRUID   = { 1.00, 0.55, 0.16 },
}

-- GetItemStats 键 → SpecGearData 统一键（<60 级世界掉落/新装实时打分兜底，彻底消除 --）
local STAT_MAP = {
    ITEM_MOD_STRENGTH_SHORT = "str",
    ITEM_MOD_AGILITY_SHORT = "agi",
    ITEM_MOD_STAMINA_SHORT = "sta",
    ITEM_MOD_INTELLECT_SHORT = "int",
    ITEM_MOD_SPIRIT_SHORT = "spi",
    RESISTANCE0_NAME = "armor",
    ITEM_MOD_ATTACK_POWER_SHORT = "ap",
    ITEM_MOD_RANGED_ATTACK_POWER_SHORT = "rap",
    ITEM_MOD_FERAL_ATTACK_POWER_SHORT = "fap",
    ITEM_MOD_SPELL_POWER_SHORT = "sp",
    ITEM_MOD_SPELL_DAMAGE_DONE_SHORT = "spdmg",
    ITEM_MOD_SPELL_HEALING_DONE_SHORT = "heal",
    ITEM_MOD_DEFENSE_SKILL_RATING_SHORT = "defR",
    ITEM_MOD_DODGE_RATING_SHORT = "dodgeR",
    ITEM_MOD_PARRY_RATING_SHORT = "parryR",
    ITEM_MOD_BLOCK_RATING_SHORT = "blockR",
    ITEM_MOD_BLOCK_VALUE_SHORT = "blockv",
    ITEM_MOD_HIT_RATING_SHORT = "hitR",
    ITEM_MOD_HIT_MELEE_RATING_SHORT = "hitR",
    ITEM_MOD_HIT_RANGED_RATING_SHORT = "hitR",
    ITEM_MOD_HIT_SPELL_RATING_SHORT = "shitR",
    ITEM_MOD_CRIT_RATING_SHORT = "critR",
    ITEM_MOD_CRIT_MELEE_RATING_SHORT = "critR",
    ITEM_MOD_CRIT_RANGED_RATING_SHORT = "critR",
    ITEM_MOD_CRIT_SPELL_RATING_SHORT = "scritR",
    ITEM_MOD_HASTE_RATING_SHORT = "hasteR",
    ITEM_MOD_MANA_REGENERATION_SHORT = "mp5",
    ITEM_MOD_POWER_REGEN0_SHORT = "mp5",
    ITEM_MOD_DAMAGE_PER_SECOND_SHORT = "dps",
}

local PW, ROW_H, HEAD_H, HERO_H, FOOT_H = 356, 22, 42, 68, 22
local THR_ROW_H, THR_GAP, THR_PAD = 20, 2, 3
local IC_SPYGLASS = "Interface\\Icons\\INV_Misc_Spyglass_02"
local IC_CROWN    = "Interface\\Icons\\INV_Crown_01"
local IC_NOTE     = "Interface\\Icons\\INV_Misc_Note_01"
local IC_ENCH     = "Interface\\Icons\\Trade_Engraving"
local IC_DURA     = "Interface\\Icons\\Trade_BlackSmithing"
local IC_SET      = "Interface\\Icons\\INV_Chest_Plate06"
local IC_ILVL     = "Interface\\Icons\\INV_Helmet_03"
local IC_OK       = "Interface\\RaidFrame\\ReadyCheck-Ready"
local IC_ALERT    = "Interface\\GossipFrame\\AvailableQuestIcon"
local IC_STAR     = "Interface\\TargetingFrame\\UI-RaidTargetingIcon_1"

local function sec(v) return v ~= nil and ns.Secret and ns.Secret(v) end
local function clean(v) if v == nil or sec(v) then return nil end return v end
local function num(v) v = clean(v); return type(v) == "number" and v or 0 end
local function ckey(tok)
    tok = clean(tok)
    return (type(tok) == "string" and tok ~= "") and (tok:sub(1, 1):upper() .. tok:sub(2):lower()) or nil
end
local function slotId(inv)
    local BC = ns.BisCorner
    if BC and BC._SlotId then return BC._SlotId(inv) end
    if not GetInventorySlotInfo then return nil end
    local ok, id = pcall(GetInventorySlotInfo, inv)
    return ok and clean(id) or nil
end

local panels = {}   -- ["player"] = frame, ["inspect"] = frame
local toggles = {}  -- ["player"] = btn, ["inspect"] = btn
local detailPop     -- 原地悬浮信息框（装备前5 / 推荐附魔前3，点行/点附魔胶囊直接开，不弹 GI 主窗口）
local syncToggle    -- 同步宿主顶栏「洞察」胶囊展开/收起视觉状态
GS.panels = panels

local ARMOR_AT40 = { Warrior = "板甲", Paladin = "板甲", Hunter = "锁甲", Shaman = "锁甲" }
local DW_CLASS = { Warrior = true, Rogue = true, Hunter = true }

function GS.Enabled() return not (ns.db and ns.db.ui and ns.db.ui.gearSide == false) end
function GS.SetEnabled(on)
    ns.db = ns.db or {}; ns.db.ui = ns.db.ui or {}
    if on then
        ns.db.ui.gearSide = nil
        if panels.player then panels.player.userClosed = false end
        if panels.inspect then panels.inspect.userClosed = false end
    else
        ns.db.ui.gearSide = false
        if detailPop and detailPop.Hide then detailPop:Hide() end
    end
    GS.RefreshAll()
end

function GS.ParseLink(link)
    link = clean(link)
    if type(link) ~= "string" then return nil, 0 end
    local id, ench = link:match("item:(%d+):(%d*)")
    return tonumber(id), tonumber(ench) or 0
end

local function itemInfo(linkOrId)
    local get = (C_Item and C_Item.GetItemInfo) or GetItemInfo
    if not get then return nil end
    local ok, name, link, q, ilvl, _, _, _, _, loc, icon, _, _, _, _, _, setID = pcall(get, linkOrId)
    if not ok then return nil end
    name, q, ilvl, loc, icon, setID = clean(name), tonumber(clean(q)), tonumber(clean(ilvl)), clean(loc), clean(icon), tonumber(clean(setID))
    if not name then return nil end
    return { name = name, link = clean(link), q = q or 1, ilvl = ilvl or 0, loc = loc or "", icon = icon, setID = setID }
end

local function itemNameFallback(id)
    local bi = id and ns.BisItemInfo and ns.BisItemInfo(id)
    if bi and bi.n and bi.n ~= "" then return bi.n, tonumber((bi.q or ""):match("(%d)")) or 3, bi.i, bi.ilvl or 0 end
    local ii = id and itemInfo(id)
    if ii then return ii.name, ii.q, ii.icon, ii.ilvl end
    return id and ("#" .. id) or "", 1, nil, 0
end

-- 实时权重打分兜底：SpecGearData.st 里没有的世界掉落/无限新装，用 GetItemStats(link) 按同一套专精权重实时算出
local function liveScore(link, id, slotCn, cls, sgKey, lv)
    local SG = ns.SpecGear
    if not (SG and SG.Available and SG.Available() and sgKey) then return nil end
    if id then
        local sc = SG.Score(id, slotCn, cls, sgKey, lv)
        if sc ~= nil then return sc end
    end
    if not link then return nil end
    local getSt = (C_Item and C_Item.GetItemStats) or GetItemStats
    if not getSt then return nil end
    local ok, raw = pcall(getSt, link)
    if not (ok and type(raw) == "table") then return nil end
    local d = ns.SpecGearData
    local sp = SG.SpecInfo and SG.SpecInfo(cls, sgKey)
    if not (d and sp and sp.w) then return nil end
    local w, rating, f = sp.w, d.rating or {}, SG.RatingFactor and SG.RatingFactor(lv) or 1
    local s, any, hasDmg, hasHeal = 0, false, false, false
    for k, v in pairs(raw) do
        local mk = STAT_MAP[k]
        local nv = tonumber(clean(v))
        if mk and nv and nv ~= 0 then
            any = true
            local r = rating[mk]
            if r then
                local wt = (mk == "hitR") and math.max(w.hit or 0, w.shit or 0)
                    or (mk == "critR") and math.max(w.crit or 0, w.scrit or 0)
                    or (w[r[1]] or 0)
                s = s + wt * nv / (r[2] * f)
            elseif mk == "dps" then
                s = s + (w[slotCn == "远程" and "dps_r" or "dps_m"] or 0) * nv * (slotCn == "副手" and 0.5 or 1)
            else
                if (mk == "sp" or mk == "spdmg") and nv > 0 then hasDmg = true end
                if mk == "heal" and nv > 0 then hasHeal = true end
                s = s + (w[mk] or 0) * nv
            end
        end
    end
    if hasHeal and (w.heal or 0) == 0 and not hasDmg then s = s * 0.5 end
    return any and s or nil
end

-- 从原生提示读套装总件数（如「克罗多克战甲 (2/5)」→ 5），失败返回 nil
local function scanSetTotal(unit, sid, setName)
    local TI = rawget(_G, "C_TooltipInfo")
    if not (TI and TI.GetInventoryItem and sid and setName and setName ~= "") then return nil end
    local ok, data = pcall(TI.GetInventoryItem, unit, sid)
    if not (ok and type(data) == "table" and type(data.lines) == "table") then return nil end
    for _, ln in ipairs(data.lines) do
        local txt = clean(ln.leftText)
        if type(txt) == "string" and txt:find(setName, 1, true) then
            local tot = txt:match("%(%d+/(%d+)%)") or txt:match("（%d+/(%d+)）")
            if tot then return tonumber(tot) end
        end
    end
    return nil
end

local function specIconOf(cls, ws, tok)
    if cls and ws and SPEC_ICON[cls .. "/" .. ws] then return SPEC_ICON[cls .. "/" .. ws] end
    return (tok and CLASS_ICON[tok]) or IC_SPYGLASS
end

-- 读观察对象 / 自己的专精列表与当前专精
local function detectSpec(unit, cls, tok, overrideKey)
    local SG, B = ns.SpecGear, ns.BisData
    local m = B and B.map and B.map[cls] or {}
    local specs = (SG and SG.Available and SG.Available() and SG.Specs(cls)) or {}
    local list = {}
    for _, s in ipairs(specs) do
        local v = m[s.k]
        if type(v) == "table" then
            local seen = {}
            for _, ws in ipairs(v) do
                if type(ws) == "string" and not seen[ws] then
                    seen[ws] = true
                    list[#list + 1] = { key = s.k .. ":" .. ws, sgKey = s.k, ws = ws, zh = SPEC_ZH_FALLBACK[ws] or ws, icon = specIconOf(cls, ws, tok) }
                end
            end
        else
            list[#list + 1] = { key = s.k, sgKey = s.k, ws = v, zh = (s.s and ns.L and ns.L(s.s, s.sEn or s.s)) or (v and SPEC_ZH_FALLBACK[v]) or s.k, icon = specIconOf(cls, v, tok) }
        end
    end
    if overrideKey then
        for _, o in ipairs(list) do if o.key == overrideKey or o.ws == overrideKey then return o, list, false end end
    end
    if unit == "player" then
        local curKey = SG and SG.Available and SG.Available() and SG.Current(cls)
        local tree = ns.MyMainTree and select(2, pcall(ns.MyMainTree))
        if curKey then
            local v = m[curKey]
            local ws = type(v) == "table" and (v[tree] or v.d) or v
            for _, o in ipairs(list) do
                if (ws and o.ws == ws) or o.sgKey == curKey then return o, list, false end
            end
        end
    else
        local sp
        if ns.InspBis and ns.InspBis.Spec then
            local ok, res = pcall(ns.InspBis.Spec, cls)
            if ok and type(res) == "table" then sp = res end
        end
        if sp then
            for _, o in ipairs(list) do
                if (sp.ws and o.ws == sp.ws) or (sp.spec and o.sgKey == sp.spec) then return o, list, sp.guess and true or false end
            end
        end
    end
    return list[1] or { key = "default", sgKey = nil, ws = nil, zh = cls or "", icon = specIconOf(cls, nil, tok) }, list, true
end

-- ==================== 专精属性阈值（无限服 1.60.1 团本首领 +3 / 练级同级） ====================
-- 1.60.1 客户端实测硬上限：物理近战/远程命中 8%、法术命中 17%、坦克防御免爆 440（基础 300+140）；
-- 治疗专精无命中硬上限，参考海山 WCL 前 10 高手治疗效果均值（与 StatThrData 同源）。
local THR_HEAL_REF = {
    ["Paladin/Holy"]       = 570,
    ["Priest/Holy"]        = 586,
    ["Priest/Discipline"]  = 552,
    ["Shaman/Restoration"] = 602,
    ["Druid/Restoration"]  = 584,
}
local THR_SPEC_MAP = {
    ["Warrior/Arms"]        = { "mhit" },
    ["Warrior/Fury"]        = { "mhit" },
    ["Warrior/Protection"]  = { "def", "mhit" },
    ["Paladin/Retribution"] = { "mhit" },
    ["Paladin/Protection"]  = { "def", "mhit" },
    ["Paladin/Holy"]        = { "heal" },
    ["Hunter/BeastMastery"] = { "rhit" },
    ["Hunter/Marksmanship"] = { "rhit" },
    ["Hunter/Survival"]     = { "rhit" },
    ["Rogue/Assassination"] = { "mhit" },
    ["Rogue/Combat"]        = { "mhit" },
    ["Rogue/Subtlety"]      = { "mhit" },
    ["Priest/Shadow"]       = { "shit" },
    ["Priest/Discipline"]   = { "heal" },
    ["Priest/Holy"]         = { "heal" },
    ["Shaman/Enhancement"]  = { "mhit" },
    ["Shaman/Elemental"]    = { "shit" },
    ["Shaman/Restoration"]  = { "heal" },
    ["Mage/Arcane"]         = { "shit" },
    ["Mage/Fire"]           = { "shit" },
    ["Mage/Frost"]          = { "shit" },
    ["Warlock/Affliction"]  = { "shit" },
    ["Warlock/Demonology"]  = { "shit" },
    ["Warlock/Destruction"] = { "shit" },
    ["Druid/Feral"]         = { "mhit" },
    ["Druid/Guardian"]      = { "def", "mhit" },
    ["Druid/Balance"]       = { "shit" },
    ["Druid/Restoration"]   = { "heal" },
}
local THR_SG_FALLBACK = {
    arms = { "mhit" }, fury = { "mhit" }, tank = { "def", "mhit" },
    ret = { "mhit" }, prot = { "def", "mhit" }, holy = { "heal" },
    mm = { "rhit" }, bm = { "rhit" }, sv = { "rhit" },
    combat = { "mhit" }, assa = { "mhit" }, sub = { "mhit" },
    shadow = { "shit" }, heal = { "heal" },
    enh = { "mhit" }, ele = { "shit" }, resto = { "heal" },
    frost = { "shit" }, fire = { "shit" }, arcane = { "shit" },
    aff = { "shit" }, demo = { "shit" }, destro = { "shit" },
    cat = { "mhit" }, bear = { "def", "mhit" }, balance = { "shit" },
}
local THR_DW_SPECS = {
    ["Warrior/Fury"] = true, ["Rogue/Assassination"] = true, ["Rogue/Combat"] = true,
    ["Rogue/Subtlety"] = true, ["Shaman/Enhancement"] = true,
}
-- 观察对象 / 离线回退用的永久附魔命中与防御表（与 1.60.1 SpellItemEnchantment 对齐）
local THR_ENCH = {
    [2523] = { r = 3 }, [8057] = { r = 3 }, [2586] = { m = 1 }, [2588] = { s = 1 }, [7098] = { m = 2 },
    [7614] = { m = 1, s = 1 }, [7617] = { m = 1, s = 1 }, [7625] = { m = 1, s = 1 },
    [7627] = { m = 1, s = 1 }, [7630] = { m = 1, s = 1 }, [7631] = { m = 1, s = 1, d = 7 },
    [7866] = { m = 3, s = 3 },
    [923] = { d = 7 }, [924] = { d = 3 }, [925] = { d = 5 }, [2503] = { d = 3 }, [2583] = { d = 7 },
    [2584] = { d = 7 }, [7616] = { d = 7 }, [7618] = { d = 7 }, [7624] = { d = 7 }, [7629] = { d = 7 },
    [7633] = { d = 7 }, [7885] = { d = 7 }, [8214] = { d = 9 }, [8719] = { d = 4 },
}
local lastCleanStat = {}

local function shadowFocusBonus()
    local CT = rawget(_G, "C_Traits")
    if not (CT and CT.GetActiveConfigID and CT.GetNodeInfo) then return 0 end
    local okC, cfg = pcall(CT.GetActiveConfigID)
    cfg = okC and clean(cfg) or nil
    if not cfg or cfg == 0 then return 0 end
    local okN, ni = pcall(CT.GetNodeInfo, cfg, 110851)
    if okN and type(ni) == "table" then
        local rk = tonumber(clean(ni.activeRank or ni.currentRank)) or 0
        if rk > 0 then return math.min(5, rk) end
    end
    return 0
end

local function readLiveStat(kind, cls, ws)
    local function cacheOrFallback(k, val)
        if val ~= nil then
            lastCleanStat[k] = val
            return val
        end
        return lastCleanStat[k]
    end
    if kind == "mhit" or kind == "rhit" or kind == "shit" then
        local getCR = rawget(_G, "GetCombatRatingBonus")
        local crId = kind == "rhit" and (rawget(_G, "CR_HIT_RANGED") or 7)
            or (kind == "shit" and (rawget(_G, "CR_HIT_SPELL") or 8) or (rawget(_G, "CR_HIT_MELEE") or 6))
        local modFn = kind == "rhit" and (rawget(_G, "GetRangedHitModifier") or rawget(_G, "GetHitModifier"))
            or (kind == "shit" and rawget(_G, "GetSpellHitModifier") or rawget(_G, "GetHitModifier"))
        if not getCR and not modFn then return nil end
        local bonus, flat
        if getCR then
            local ok, v = pcall(getCR, crId)
            bonus = ok and clean(v) or nil
            if bonus == nil and kind == "rhit" then
                local ok2, v2 = pcall(getCR, rawget(_G, "CR_HIT_MELEE") or 6)
                bonus = ok2 and clean(v2) or nil
            end
        end
        if modFn then
            local ok, v = pcall(modFn)
            flat = ok and clean(v) or nil
        end
        if type(bonus) ~= "number" and type(flat) ~= "number" then
            return lastCleanStat[kind]
        end
        local tot = math.max(0, type(bonus) == "number" and bonus or 0) + math.max(0, type(flat) == "number" and flat or 0)
        if kind == "shit" and cls == "Priest" and ws == "Shadow" then
            tot = tot + shadowFocusBonus()
        end
        return cacheOrFallback(kind, tot)
    elseif kind == "def" then
        local fn = rawget(_G, "UnitDefenseSkill") or rawget(_G, "UnitDefense")
        if not fn then return nil end
        local ok, base, mod = pcall(fn, "player")
        base, mod = ok and clean(base) or nil, ok and clean(mod) or nil
        if type(base) ~= "number" and type(mod) ~= "number" then return lastCleanStat.def end
        return cacheOrFallback("def", (type(base) == "number" and base or 0) + (type(mod) == "number" and mod or 0))
    elseif kind == "heal" then
        local fn = rawget(_G, "GetSpellBonusHealing")
        if not fn then return nil end
        local ok, v = pcall(fn)
        v = ok and clean(v) or nil
        if type(v) ~= "number" then return lastCleanStat.heal end
        return cacheOrFallback("heal", math.max(0, v))
    end
    return nil
end

local function scanWornThresholds(worn, lv)
    local SG = ns.SpecGear
    local sgData = ns.SpecGearData
    local f = (SG and SG.RatingFactor and SG.RatingFactor(lv)) or 1
    local getSt = (C_Item and C_Item.GetItemStats) or GetItemStats
    local mhit, rhit, shit, def, heal = 0, 0, 0, math.max(1, lv or 60) * 5, 0
    for _, w in pairs(worn) do
        if w and (w.link or w.id) then
            local gotApi = false
            if getSt and w.link then
                local ok, raw = pcall(getSt, w.link)
                if ok and type(raw) == "table" then
                    for k, v in pairs(raw) do
                        local mk, nv = STAT_MAP[k], tonumber(clean(v))
                        if mk and nv and nv ~= 0 then
                            gotApi = true
                            if mk == "hitR" then
                                local p = nv / (10 * f)
                                mhit, rhit, shit = mhit + p, rhit + p, shit + p
                            elseif mk == "shitR" then
                                shit = shit + nv / (8 * f)
                            elseif mk == "defR" then
                                def = def + nv / (1.5 * f)
                            elseif mk == "heal" or mk == "sp" then
                                heal = heal + nv
                            end
                        end
                    end
                end
            end
            if not gotApi and w.id and sgData and sgData.st and sgData.st[w.id] then
                local st = sgData.st[w.id]
                local hp = (st.hitP or 0) + (st.hitR or 0) / (10 * f)
                mhit, rhit = mhit + hp, rhit + hp
                shit = shit + hp + (st.shitP or 0) + (st.shitR or 0) / (8 * f)
                def = def + (st.def or 0) + (st.defR or 0) / (1.5 * f)
                heal = heal + (st.heal or 0) + (st.sp or 0)
            end
            local en = w.enchId and THR_ENCH[w.enchId]
            if en then
                if en.m then mhit, rhit = mhit + en.m, rhit + en.m end
                if en.r then rhit = rhit + en.r end
                if en.s then shit = shit + en.s end
                if en.d then def = def + en.d end
            end
        end
    end
    return { mhit = mhit, rhit = rhit, shit = shit, def = math.floor(def + 0.5), heal = math.floor(heal + 0.5) }
end

local function thrTipNote(kind, full, is60)
    if kind == "rhit" then
        return is60 and L("60级团本首领(+3级)远程命中上限 8%；同级/PvP 需 5%。满后溢出无收益，可转堆暴击/敏捷。",
            "Raid boss (+3) ranged hit cap is 8%; equal-level/PvP is 5%. Excess hit adds no value.")
            or L("练级打同级怪远程命中需 5%；满级团本首领需 8%。", "5% ranged hit for equal-level mobs; 8% for level-60 raid bosses.")
    elseif kind == "mhit" then
        if THR_DW_SPECS[full] then
            return is60 and L("60级团本首领技能(黄字)硬上限 8% 优先堆满；双持平砍上限 27%，达标后可转堆暴击/攻强。",
                "8% special-attack (yellow) hit cap vs raid boss; dual-wield white cap is 27%.")
                or L("练级打同级怪技能命中需 5%；满级团本首领技能硬上限 8%。", "5% melee hit vs equal-level mobs; 8% yellow cap vs raid bosses.")
        end
        return is60 and L("60级团本首领(+3级)近战命中上限 8%（同级/PvP 5%）；达标后溢出无收益，建议转堆暴击/攻强。",
            "Raid boss (+3) melee hit cap is 8% (5% PvP). Excess hit adds no value.")
            or L("练级打同级怪近战命中需 5%；满级团本首领需 8%。", "5% melee hit vs equal-level mobs; 8% vs level-60 raid bosses.")
    elseif kind == "shit" then
        local talNote = ""
        if full == "Priest/Shadow" then talNote = L("（暗牧天赋「暗影」满级 +5% 已自动计入）", " (Shadow Focus +5% included)")
        elseif full == "Druid/Balance" then talNote = L("（平衡天赋「自然延伸」满级 +4% 仅作用于平衡法术）", " (Nature's Reach +4% for Balance spells)")
        elseif full == "Mage/Arcane" or full == "Mage/Fire" or full == "Mage/Frost" then talNote = L("（含法师天赋「精准」最高 +6%）", " (includes Mage Precision up to +6%)")
        elseif full == "Warlock/Affliction" or full == "Warlock/Demonology" or full == "Warlock/Destruction" then talNote = L("（含术士天赋「镇压」最高 +5%）", " (includes Suppression up to +5%)")
        elseif full == "Shaman/Elemental" then talNote = L("（含萨满天赋「潮汐集中」最高 +5%）", " (includes Tidal Focus up to +5%)")
        end
        return is60 and (L("60级团本首领(+3级)法术命中上限 17%（同级/PvP 4%）。", "Raid boss (+3) spell hit cap is 17% (4% PvP).") .. talNote)
            or (L("练级打同级怪法术命中需 4%；满级团本首领需 17%。", "4% spell hit vs equal-level mobs; 17% vs raid bosses.") .. talNote)
    elseif kind == "def" then
        return is60 and L("60级团本首领(+3级) 440 防御技能可免暴击（基础 300 + 装备/附魔/天赋 140）。",
            "440 Defense makes you uncrittable by level-63 raid bosses (300 base + 140 bonus).")
            or L("练级期参考防御目标（基础等级×5 + 40）；满级团本免爆上限 440。", "Leveling defense target (lv*5 + 40); raid boss uncrittable cap is 440.")
    else
        return is60 and L("治疗无命中硬上限，目标值取自海山 WCL 前 10 同专精高手平均治疗效果。",
            "Healers have no hit cap; target is Hyjal WCL Top 10 spec average healing power.")
            or L("练级期治疗效果参考值（随等级缩放），满级海山高手参考 550~600+。", "Level-scaled healing power reference; Hyjal top 10 avg is 550-600+.")
    end
end

local function computeThresholds(unit, cls, specObj, lv, is60, worn)
    local ws = specObj and specObj.ws
    local full = ws and (cls .. "/" .. ws) or nil
    local kinds = (full and THR_SPEC_MAP[full]) or (specObj and specObj.sgKey and THR_SG_FALLBACK[specObj.sgKey]) or { "mhit" }
    local gearStats
    local out = {}
    for _, kind in ipairs(kinds) do
        local cur, src
        if unit == "player" then
            cur = readLiveStat(kind, cls, ws)
            if cur ~= nil then src = "live" end
        end
        if cur == nil then
            gearStats = gearStats or scanWornThresholds(worn, lv)
            cur = gearStats[kind] or 0
            src = "gear"
        end
        local cap, isPct, hardCap, lbl
        if kind == "rhit" or kind == "mhit" then
            cap = is60 and 8 or 5
            isPct, hardCap = true, true
            lbl = L("命中", "Hit")
        elseif kind == "shit" then
            cap = is60 and 17 or 4
            isPct, hardCap = true, true
            lbl = L("法术命中", "Spell Hit")
        elseif kind == "def" then
            cap = is60 and 440 or (math.max(1, lv or 60) * 5 + 40)
            isPct, hardCap = false, false
            lbl = L("防御", "Defense")
        else
            local ref = (full and THR_HEAL_REF[full]) or 570
            cap = is60 and ref or math.max(40, math.floor(ref * (math.min(60, lv or 60) / 60) ^ 2 + 0.5))
            isPct, hardCap = false, false
            lbl = L("治疗效果", "Healing")
        end
        out[#out + 1] = {
            kind = kind, label = lbl, cur = cur, cap = cap, isPct = isPct, hardCap = hardCap,
            src = src, is60 = is60, full = full, note = thrTipNote(kind, full, is60),
        }
    end
    return out
end

local function thrFmt(v, isPct)
    if isPct then
        local r = math.floor((v or 0) * 10 + 0.5) / 10
        if r == math.floor(r) then return string.format("%.0f%%", r) end
        return string.format("%.1f%%", r)
    end
    return tostring(math.floor((v or 0) + 0.5))
end

local function thrCurFmt(v, isPct)
    if isPct then return string.format("%.1f%%", v or 0) end
    return tostring(math.floor((v or 0) + 0.5))
end

-- 读取某单位全部装备、套装、平均装等、BiS 排名与附魔状态
function GS.Scan(unit, overrideSpec)
    unit = unit or "player"
    if not (UnitExists and UnitExists(unit)) and unit ~= "player" then return nil end
    if ns.PlanLoad then pcall(ns.PlanLoad) end
    local _, tok = UnitClass(unit)
    tok = clean(tok)
    local cls = ckey(tok)
    if not cls then return nil end
    local name = clean(UnitName and UnitName(unit)) or "?"
    local lv = num(UnitLevel and UnitLevel(unit))
    if lv <= 0 then lv = 60 end
    local capLv = math.min(60, lv)
    local specObj, specList, specGuess = detectSpec(unit, cls, tok, overrideSpec)

    local B = ns.BisData
    local is60 = B and capLv >= (B.lv or 60)
    local curTop
    if is60 then
        local full = specObj.ws and (cls .. "/" .. specObj.ws)
        curTop = (full and ns.BisSpecRaw and ns.BisSpecRaw(full))
            or (ns.PlanBisFor and specObj.sgKey and ns.PlanBisFor(cls, specObj.sgKey, capLv))
        if curTop and not curTop.full and full then curTop.full = full end
    end
    if is60 and not ns.BisEnchSpec and not ns._gearSideBisTried then
        ns._gearSideBisTried = true
        pcall((C_AddOns and C_AddOns.LoadAddOn) or LoadAddOn, "GearInsight_Forever_Bis")
    end
    local enchSpec = (is60 and curTop and curTop.full and ns.BisEnchSpec) and ns.BisEnchSpec(curTop.full) or nil
    local planPicks = (not is60 and ns.PlanBestGearItems and specObj.sgKey) and ns.PlanBestGearItems(capLv, cls, specObj.sgKey) or {}

    local worn, setMap = {}, {}
    local ilvlSum, ilvlN, mainTwo = 0, 0, false
    for _, s in ipairs(SLOTS) do
        local key, inv = s[1], s[2]
        local sid = slotId(inv)
        local link = sid and GetInventoryItemLink and clean(GetInventoryItemLink(unit, sid))
        local id, enchId = GS.ParseLink(link)
        if not id and sid and GetInventoryItemID then
            local rawId = clean(GetInventoryItemID(unit, sid))
            id = tonumber(rawId)
        end
        local ii = (link and itemInfo(link)) or (id and itemInfo(id))
        local ilvl = ii and ii.ilvl or 0
        if ilvl == 0 and id and ns.ItemLevel and ns.ItemLevel.Info then
            local lv2 = ns.ItemLevel.Info(link or id)
            if lv2 then ilvl = lv2 end
        end
        local q = ii and ii.q or 1
        local iname = ii and ii.name
        local icon = (sid and GetInventoryItemTexture and clean(GetInventoryItemTexture(unit, sid))) or (ii and ii.icon)
        if not iname and id then
            local n2, q2, ic2, il2 = itemNameFallback(id)
            iname, q, ilvl = n2, q2 or q, (ilvl > 0 and ilvl or il2)
            if not icon and ic2 then icon = "Interface\\Icons\\" .. ic2 end
        end
        if key == "main" and ii and (ii.loc == "INVTYPE_2HWEAPON" or ii.loc == "INVTYPE_RANGED" or ii.loc == "INVTYPE_RANGEDRIGHT") then
            mainTwo = true
        end
        if ii and ii.setID and ii.setID > 0 then
            local sm = setMap[ii.setID]
            if not sm then
                local sname = (C_Item and C_Item.GetItemSetInfo and clean(C_Item.GetItemSetInfo(ii.setID)))
                    or (GetItemSetInfo and clean(GetItemSetInfo(ii.setID)))
                sm = { id = ii.setID, name = sname or "", count = 0, total = nil, sampleSid = sid }
                setMap[ii.setID] = sm
            end
            sm.count = sm.count + 1
        end
        if key ~= "ranged" then
            ilvlSum = ilvlSum + ilvl
            ilvlN = ilvlN + 1
        end
        worn[key] = { id = id, link = link, enchId = enchId or 0, name = iname, q = q, ilvl = ilvl, icon = icon, slotId = sid }
    end
    if mainTwo and worn.main and worn.main.ilvl > 0 and (not worn.off or not worn.off.id) then
        ilvlSum = ilvlSum + worn.main.ilvl
    end

    local avgIlvl
    if unit == "player" and ns.ItemLevel and ns.ItemLevel.Average then
        local ok, a = pcall(ns.ItemLevel.Average)
        if ok and type(a) == "number" and a > 0 then avgIlvl = a end
    elseif unit ~= "player" and C_PaperDollInfo and C_PaperDollInfo.GetInspectItemLevel then
        local ok, a = pcall(C_PaperDollInfo.GetInspectItemLevel, unit)
        a = ok and clean(a)
        if type(a) == "number" and a > 0 then avgIlvl = a end
    end
    if not avgIlvl then avgIlvl = ilvlN > 0 and (math.floor(ilvlSum * 10 / ilvlN + 0.5) / 10) or 0 end

    local sets = {}
    for _, sm in pairs(setMap) do
        if sm.count >= 2 and sm.name ~= "" then
            sm.total = scanSetTotal(unit, sm.sampleSid, sm.name)
            sets[#sets + 1] = sm
        end
    end
    table.sort(sets, function(a, b) return a.count > b.count end)

    local duraAvg, duraLo
    if unit == "player" then
        if ns.Dura and ns.Dura.Summary then
            local ok, a, l = pcall(ns.Dura.Summary)
            if ok and a then duraAvg, duraLo = a, l end
        elseif GetInventoryItemDurability then
            local sum, n, lo = 0, 0, nil
            for _, s in ipairs(SLOTS) do
                local sid = worn[s[1]] and worn[s[1]].slotId
                if sid then
                    local ok, c, m = pcall(GetInventoryItemDurability, sid)
                    c, m = ok and tonumber(clean(c)), ok and tonumber(clean(m))
                    if c and m and m > 0 then
                        local r = c / m
                        sum, n = sum + r, n + 1
                        if not lo or r < lo then lo = r end
                    end
                end
            end
            if n > 0 then
                duraAvg = math.floor(sum * 100 / n + 0.5)
                duraLo = math.floor((lo or 0) * 100)
            end
        end
    end

    local rows = {}
    local scorePts, slotDenom = 0, 0
    local bisDone, top5Done, enchOk, enchBis, enchNeed, enchMiss = 0, 0, 0, 0, 0, 0

    for _, s in ipairs(SLOTS) do
        local key, inv, cnLbl, enLbl, canEnch = s[1], s[2], s[3], s[4], s[5]
        if key == "ranged" and RANGED_LABEL[cls] then
            cnLbl, enLbl = RANGED_LABEL[cls][1], RANGED_LABEL[cls][2]
        end
        local w = worn[key]
        local offSkipped = (key == "off" and mainTwo and not w.id)
        local row = {
            key = key, inv = inv, label = L(cnLbl, enLbl),
            worn = w, offSkipped = offSkipped,
            state = "empty",
            rank = nil, pct = nil, topList = nil, rec = nil,
            score = nil, recScore = nil, gainPct = nil,
            enchState = "none", enchTop = nil,
        }

        local needEnch = canEnch and w.id and not offSkipped
        if key == "ranged" and NO_ENCH_RANGED[cls] then needEnch = false end
        if key == "off" and is60 and enchSpec and not enchSpec.off then needEnch = false end
        if needEnch then
            local es = enchSpec and enchSpec[key]
            local topList = es and es.top
            row.enchTop = topList
            local trackEnch = (not is60) or (topList and #topList > 0)
            if trackEnch then
                enchNeed = enchNeed + 1
                if w.enchId and w.enchId > 0 then
                    local enchRank = nil
                    if topList and ns.BisEnchInfo then
                        for idx, te in ipairs(topList) do
                            local ei = ns.BisEnchInfo(te.spell)
                            if ei and ei.ench == w.enchId then enchRank = idx; break end
                        end
                    end
                    if is60 and topList and #topList > 0 then
                        if enchRank == 1 then
                            row.enchState = "bis"
                            enchBis = enchBis + 1
                        elseif enchRank then
                            row.enchState = "top"
                        else
                            row.enchState = "ok"
                        end
                    else
                        row.enchState = "top"
                    end
                    row.enchRank = enchRank
                    enchOk = enchOk + 1
                else
                    row.enchState = "miss"
                    enchMiss = enchMiss + 1
                end
            end
        end

        if offSkipped then
            row.state = "skip"
        elseif is60 and curTop then
            local ck = CK[key] or key
            local lst = curTop[ck] or {}
            row.topList = lst
            local wantRank = (PAIR[key] and 2 or 1)
            if #lst > 0 then
                slotDenom = slotDenom + 1
                if w.id then
                    for idx, e in ipairs(lst) do
                        if e.id == w.id then
                            row.rank = e.rank or idx
                            row.pct = e.pct
                            break
                        end
                    end
                    if row.rank then
                        top5Done = top5Done + 1
                        if row.rank <= wantRank then
                            row.state = "bis"
                            bisDone = bisDone + 1
                            scorePts = scorePts + 1.0
                        elseif row.rank <= 3 then
                            row.state = "top5"
                            scorePts = scorePts + 0.75
                        else
                            row.state = "top5"
                            scorePts = scorePts + 0.50
                        end
                    else
                        row.state = "upgrade"
                    end
                else
                    row.state = "empty"
                end
            else
                row.state = w.id and "top5" or "empty"
            end
        else
            local rec = planPicks[key]
            row.rec = rec
            local wSc = w.id and liveScore(w.link, w.id, SLOT_CN_SCORE[key], cls, specObj.sgKey, capLv) or nil
            local rSc = (rec and rec.id) and liveScore(nil, rec.id, SLOT_CN_SCORE[key], cls, specObj.sgKey, capLv) or nil
            row.score, row.recScore = wSc, rSc
            if rec and rec.id then
                slotDenom = slotDenom + 1
                if not w.id then
                    row.state = "empty"
                elseif w.id == rec.id or (wSc and rSc and wSc >= rSc * 0.98) then
                    row.state = "bis"
                    bisDone = bisDone + 1
                    top5Done = top5Done + 1
                    scorePts = scorePts + 1.0
                else
                    row.state = "upgrade"
                    if wSc and rSc and rSc > 0 then
                        local ratio = math.max(0, math.min(0.95, wSc / rSc))
                        scorePts = scorePts + ratio
                        if wSc > 0 then row.gainPct = math.floor((rSc - wSc) * 100 / wSc + 0.5) end
                    elseif w.ilvl > 0 and (rec.ilvl or 0) > 0 then
                        scorePts = scorePts + math.max(0, math.min(0.95, w.ilvl / rec.ilvl))
                    end
                end
            else
                row.state = w.id and "top5" or "empty"
            end
        end

        rows[#rows + 1] = row
    end

    local readyPct = slotDenom > 0 and math.floor(scorePts * 100 / slotDenom + 0.5) or 0
    local thresholds = computeThresholds(unit, cls, specObj, lv, is60 and curTop ~= nil, worn)
    return {
        unit = unit, name = name, cls = cls, tok = tok, lv = lv, is60 = is60 and curTop ~= nil,
        spec = specObj, specList = specList, specGuess = specGuess,
        sampleN = curTop and curTop.n or 0,
        avgIlvl = avgIlvl, sets = sets,
        duraAvg = duraAvg, duraLo = duraLo,
        readyPct = readyPct, bisDone = bisDone, top5Done = top5Done, slotDenom = slotDenom,
        enchOk = enchOk, enchBis = enchBis, enchNeed = enchNeed, enchMiss = enchMiss,
        rows = rows, thresholds = thresholds,
    }
end

function GS.SummaryText(data)
    if not data then return "" end
    local setTxt = ""
    if data.sets and data.sets[1] then
        local st = data.sets[1]
        local cnt = st.total and (st.count .. "/" .. st.total) or (st.count .. "件")
        setTxt = " · " .. st.name .. "(" .. cnt .. ")"
    end
    if data.is60 then
        return string.format("[GI洞察] %s %d级%s · 装等 %.1f · 海山BiS %d%%（毕业%d/进前5:%d/%d）· 附魔 %d/%d%s",
            data.name, data.lv, data.spec.zh or "", data.avgIlvl or 0, data.readyPct or 0,
            data.bisDone or 0, data.top5Done or 0, data.slotDenom or 0,
            data.enchOk or 0, data.enchNeed or 0, setTxt)
    end
    return string.format("[GI洞察] %s %d级%s · 装等 %.1f · 同级推荐 %d%%（达标 %d/%d）· 附魔 %d/%d%s",
        data.name, data.lv, data.spec.zh or "", data.avgIlvl or 0, data.readyPct or 0,
        data.bisDone or 0, data.slotDenom or 0, data.enchOk or 0, data.enchNeed or 0, setTxt)
end

-- ==================== UI 构建（2026 暗黑磨砂玻璃 + 多图标语言） ====================
local function border1px(f, r, g, b, a)
    local t1 = f:CreateTexture(nil, "BORDER"); t1:SetColorTexture(r, g, b, a); t1:SetHeight(1); t1:SetPoint("TOPLEFT"); t1:SetPoint("TOPRIGHT")
    local t2 = f:CreateTexture(nil, "BORDER"); t2:SetColorTexture(r, g, b, a); t2:SetHeight(1); t2:SetPoint("BOTTOMLEFT"); t2:SetPoint("BOTTOMRIGHT")
    local t3 = f:CreateTexture(nil, "BORDER"); t3:SetColorTexture(r, g, b, a); t3:SetWidth(1); t3:SetPoint("TOPLEFT"); t3:SetPoint("BOTTOMLEFT")
    local t4 = f:CreateTexture(nil, "BORDER"); t4:SetColorTexture(r, g, b, a); t4:SetWidth(1); t4:SetPoint("TOPRIGHT"); t4:SetPoint("BOTTOMRIGHT")
    return { t1, t2, t3, t4 }
end

local function setGradH(tex, r1, g1, b1, a1, r2, g2, b2, a2)
    tex:SetColorTexture(1, 1, 1, 1)
    if tex.SetGradient and CreateColor then
        pcall(tex.SetGradient, tex, "HORIZONTAL", CreateColor(r1, g1, b1, a1), CreateColor(r2, g2, b2, a2))
    elseif tex.SetGradientAlpha then
        pcall(tex.SetGradientAlpha, tex, "HORIZONTAL", r1, g1, b1, a1, r2, g2, b2, a2)
    else
        tex:SetColorTexture(r1, g1, b1, a1)
    end
end

local function setGradV(tex, r1, g1, b1, a1, r2, g2, b2, a2)
    tex:SetColorTexture(1, 1, 1, 1)
    if tex.SetGradient and CreateColor then
        pcall(tex.SetGradient, tex, "VERTICAL", CreateColor(r2, g2, b2, a2), CreateColor(r1, g1, b1, a1))
    elseif tex.SetGradientAlpha then
        pcall(tex.SetGradientAlpha, tex, "VERTICAL", r2, g2, b2, a2, r1, g1, b1, a1)
    else
        tex:SetColorTexture(r1, g1, b1, a1)
    end
end

-- 现代无硬黄框的磨砂暗灰胶囊按钮（可选 14x14 前置图标）
local function makeChip(parent, text, iconPath, w, h, onClick, tipText)
    local b = CreateFrame("Button", nil, parent)
    b:SetSize(w, h)
    b.bg = b:CreateTexture(nil, "BACKGROUND"); b.bg:SetAllPoints(); b.bg:SetColorTexture(0.10, 0.13, 0.20, 0.92)
    b.bd = border1px(b, 0.58, 0.65, 0.78, 0.16)
    if iconPath then
        b.ic = b:CreateTexture(nil, "OVERLAY"); b.ic:SetSize(13, 13)
        b.ic:SetTexture(iconPath)
        if b.ic.SetTexCoord then b.ic:SetTexCoord(0.08, 0.92, 0.08, 0.92) end
        if text and text ~= "" then
            b.ic:SetPoint("LEFT", 6, 0)
        else
            b.ic:SetPoint("CENTER", 0, 0)
        end
    end
    if text and text ~= "" then
        b.tx = b:CreateFontString(nil, "OVERLAY"); b.tx:SetFont(FONT, 11, "")
        if iconPath then
            b.tx:SetPoint("LEFT", b.ic, "RIGHT", 4, 0)
        else
            b.tx:SetPoint("CENTER", 0, 0)
        end
        b.tx:SetTextColor(0.88, 0.92, 0.98)
        b.tx:SetText(text)
    end
    b:SetScript("OnEnter", function(self)
        self.bg:SetColorTexture(0.16, 0.21, 0.31, 0.98)
        for _, t in ipairs(self.bd) do t:SetColorTexture(0.75, 0.82, 0.95, 0.32) end
        if tipText and GameTooltip then
            GameTooltip:SetOwner(self, "ANCHOR_TOP")
            GameTooltip:AddLine(tipText, 0.92, 0.95, 1)
            GameTooltip:Show()
        end
    end)
    b:SetScript("OnLeave", function(self)
        self.bg:SetColorTexture(0.10, 0.13, 0.20, 0.92)
        for _, t in ipairs(self.bd) do t:SetColorTexture(0.58, 0.65, 0.78, 0.16) end
        if tipText and GameTooltip then GameTooltip:Hide() end
    end)
    b:SetScript("OnClick", onClick)
    return b
end

-- 专精下拉弹层（带 16x16 真实技能图标）
local specMenu
local function showSpecMenu(anchor, panel, list, curKey)
    if not list or #list == 0 then return end
    if not specMenu then
        specMenu = CreateFrame("Frame", "GIFGearSideSpecMenu", UIParent)
        specMenu:SetFrameStrata("TOOLTIP")
        specMenu:EnableMouse(true)
        specMenu.bg = specMenu:CreateTexture(nil, "BACKGROUND"); specMenu.bg:SetAllPoints(); specMenu.bg:SetColorTexture(0.06, 0.08, 0.12, 0.98)
        border1px(specMenu, 0.58, 0.65, 0.78, 0.26)
        specMenu.btns = {}
    end
    if specMenu:IsShown() and specMenu.owner == anchor then specMenu:Hide(); return end
    specMenu.owner = anchor
    for _, b in ipairs(specMenu.btns) do b:Hide() end
    local y = -5
    for i, sp in ipairs(list) do
        local b = specMenu.btns[i]
        if not b then
            b = CreateFrame("Button", nil, specMenu)
            b:SetSize(124, 24)
            b.hl = b:CreateTexture(nil, "HIGHLIGHT"); b.hl:SetAllPoints(); b.hl:SetColorTexture(0.35, 0.55, 0.85, 0.20)
            b.ic = b:CreateTexture(nil, "OVERLAY"); b.ic:SetSize(16, 16); b.ic:SetPoint("LEFT", 6, 0)
            if b.ic.SetTexCoord then b.ic:SetTexCoord(0.08, 0.92, 0.08, 0.92) end
            b.tx = b:CreateFontString(nil, "OVERLAY"); b.tx:SetFont(FONT, 12, ""); b.tx:SetPoint("LEFT", b.ic, "RIGHT", 6, 0)
            specMenu.btns[i] = b
        end
        b:ClearAllPoints(); b:SetPoint("TOPLEFT", 5, y)
        b.ic:SetTexture(sp.icon or IC_SPYGLASS)
        local active = (sp.key == curKey)
        b.tx:SetText(sp.zh or sp.key)
        b.tx:SetTextColor(active and 0.29 or 0.86, active and 0.87 or 0.90, active and 0.50 or 0.96)
        b:SetScript("OnClick", function()
            specMenu:Hide()
            rawset(panel, "specOverride", sp.key)
            GS.UpdatePanel(panel.kind)
            if detailPop and detailPop:IsShown() and rawget(detailPop, "ownerPanel") == panel and panel.scan then
                local pk, pm = rawget(detailPop, "popKey"), rawget(detailPop, "popMode")
                rawset(detailPop, "popKey", nil)
                for _, rr in ipairs(panel.scan.rows or {}) do
                    if rr.key == pk then
                        if pm == "ench" then GS.ShowEnchPop(panel, rr) else GS.ShowSlotPop(panel, rr) end
                        break
                    end
                end
            end
        end)
        b:Show()
        y = y - 24
    end
    specMenu:SetSize(134, #list * 24 + 10)
    specMenu:ClearAllPoints()
    specMenu:SetPoint("TOPLEFT", anchor, "BOTTOMLEFT", 0, -3)
    specMenu:Show()
end

local function itemIconFallback(id, biIcon)
    if biIcon and biIcon ~= "" then
        return biIcon:find("\\") and biIcon or ("Interface\\Icons\\" .. biIcon)
    end
    local getIc = (C_Item and C_Item.GetItemIconByID) or GetItemIcon
    if id and getIc then
        local ok, ic = pcall(getIc, id)
        if ok and clean(ic) then return clean(ic) end
    end
    local ii = id and itemInfo(id)
    if ii and ii.icon then return ii.icon end
    return "Interface\\Icons\\INV_Misc_QuestionMark"
end

local function enchIconFallback(ei)
    local getIc = (C_Item and C_Item.GetItemIconByID) or GetItemIcon
    if ei and getIc then
        for _, iid in ipairs({ ei.scroll, ei.recipe, ei.kit }) do
            if iid then
                local ok, ic = pcall(getIc, iid)
                if ok and clean(ic) then return clean(ic) end
            end
        end
    end
    return IC_ENCH
end

local function levelSrcText(it)
    if not it then return "" end
    if (it.src == "craft" or it.src == "vendor") and ns.GearSourceText then
        local t = ns.GearSourceText(it)
        if t and t ~= "" then return t end
    end
    local td = ns.TD or function(x) return x end
    if it.src == "quest" then
        return L("任务：", "Quest: ") .. td(it.srcName or "")
    end
    local sn = td(it.srcName or it.dn or "")
    return sn ~= "" and (L("副本：", "Dungeon: ") .. sn) or L("地下城掉落", "Dungeon drop")
end

-- < 60 级同部位推荐前 5（与 PagePlan.lua 同一套筛选 + 专精打分规则，按物品 ID 去重）
local function levelTop5(cls, capLv, sgKey, slotKey, rec)
    local slotCn = SLOT_CN_SCORE[slotKey]
    if not (cls and slotCn) then return {} end
    local SG = ns.SpecGear
    local hasSG = SG and SG.Available and SG.Available()
    local allowT = ns.ItemRecommendIds
    local dw = (hasSG and sgKey and SG.DualWield and SG.DualWield(cls, sgKey)) or (not sgKey and DW_CLASS[cls])
    local function offOk(it) return dw or it.type == nil or it.type == "" or it.type == "盾牌" end
    local seen, cand = {}, {}
    local function addCand(it, scoreSlot)
        if not (it and it.id) then return end
        local sc = (hasSG and sgKey and SG.Score) and SG.Score(it.id, scoreSlot, cls, sgKey, capLv) or nil
        local prev = seen[it.id]
        if prev then
            if sc and (not prev.sc or sc > prev.sc) then prev.sc = sc; prev.it = it end
            return
        end
        local entry = { it = it, sc = sc }
        seen[it.id] = entry
        cand[#cand + 1] = entry
    end
    for _, it in ipairs((ns.Data and ns.Data.gear or {})[cls] or {}) do
        local req = (it.req and it.req > 0) and it.req or (it.min or 0)
        if req <= capLv and not (capLv < 40 and it.type == ARMOR_AT40[cls])
            and not (SG and SG.Missing and SG.Missing(it.id))
            and (it.src == "vendor" or not (SG and allowT) or allowT[it.id]) then
            if it.slot == slotCn then
                if slotKey ~= "off" or offOk(it) then addCand(it, slotCn) end
            elseif slotKey == "off" and dw and it.slot == "武器" and not it.two then
                addCand(it, "副手")
            end
        end
    end
    if rec and rec.id and not seen[rec.id] then addCand(rec, slotCn) end
    table.sort(cand, function(a, b)
        local ha, hb = a.sc ~= nil, b.sc ~= nil
        if ha ~= hb then return ha end
        if ha and hb and math.abs(a.sc - b.sc) > 1e-6 then return a.sc > b.sc end
        if (a.it.ilvl or 0) ~= (b.it.ilvl or 0) then return (a.it.ilvl or 0) > (b.it.ilvl or 0) end
        return (a.it.id or 0) < (b.it.id or 0)
    end)
    local out = {}
    for i = 1, math.min(5, #cand) do out[i] = cand[i] end
    return out
end

local POP_W = 376
local function hideDetailPop()
    if detailPop and detailPop.Hide then detailPop:Hide() end
end
GS.HidePop = hideDetailPop
GS._PopFrame = function() return detailPop end

local function placeDetailPop(f, panel)
    f:ClearAllPoints()
    local screenW = (UIParent and UIParent.GetWidth and UIParent:GetWidth()) or 1280
    local pr = (panel and panel.GetRight and panel:GetRight()) or 0
    if pr > 0 and (pr + POP_W + 10) > screenW then
        f:SetPoint("TOPRIGHT", panel, "TOPLEFT", -6, 0)
    else
        f:SetPoint("TOPLEFT", panel, "TOPRIGHT", 6, 0)
    end
end

local function insertOrPrint(txt, label)
    if not txt or txt == "" then return end
    if ChatEdit_GetActiveWindow and ChatEdit_GetActiveWindow() and ChatEdit_InsertLink then
        pcall(ChatEdit_InsertLink, txt)
        return
    end
    if ns.Print then
        ns.Print((label or "") .. txt .. L("（先按回车打开聊天框再点即可直接插入）", " (open chat first to insert)"))
    end
end

local function enchClickAction(ei)
    local nm = (ei and ei.zh and ei.zh ~= "") and ei.zh or ""
    if nm == "" then return end
    if _G.AuctionFrame and _G.AuctionFrame.IsShown and _G.AuctionFrame:IsShown() and _G.BrowseName and _G.BrowseName.SetText then
        pcall(_G.BrowseName.SetText, _G.BrowseName, nm)
        if ns.Print then ns.Print(L("已填入拍卖行搜索：", "Filled AH search: ") .. nm) end
        return
    end
    insertOrPrint(nm, L("附魔：", "Enchant: "))
end

local function ensureDetailPop()
    if detailPop then return detailPop end
    local f = CreateFrame("Frame", "GIFGearSidePop", UIParent)
    f:SetSize(POP_W, 240)
    f:SetFrameStrata("DIALOG")
    if f.SetFrameLevel then f:SetFrameLevel(60) end
    f:EnableMouse(true)
    if f.SetClampedToScreen then f:SetClampedToScreen(true) end
    f.bg = f:CreateTexture(nil, "BACKGROUND"); f.bg:SetAllPoints(); f.bg:SetColorTexture(0.043, 0.055, 0.088, 0.97)
    f.bd = border1px(f, 0.58, 0.66, 0.80, 0.28)
    f.accentLine = f:CreateTexture(nil, "OVERLAY")
    f.accentLine:SetPoint("TOPLEFT", 1, -1); f.accentLine:SetPoint("TOPRIGHT", -1, -1); f.accentLine:SetHeight(2)
    f.accentGlow = f:CreateTexture(nil, "ARTWORK")
    f.accentGlow:SetPoint("TOPLEFT", 1, -3); f.accentGlow:SetPoint("TOPRIGHT", -1, -3); f.accentGlow:SetHeight(34)

    f.headIc = f:CreateTexture(nil, "OVERLAY"); f.headIc:SetSize(16, 16); f.headIc:SetPoint("TOPLEFT", 10, -10)
    if f.headIc.SetTexCoord then f.headIc:SetTexCoord(0.08, 0.92, 0.08, 0.92) end
    f.title = f:CreateFontString(nil, "OVERLAY"); f.title:SetFont(FONT, 12, "OUTLINE")
    f.title:SetPoint("LEFT", f.headIc, "RIGHT", 6, 0); f.title:SetPoint("RIGHT", -34, 0); f.title:SetJustifyH("LEFT")
    if f.title.SetWordWrap then f.title:SetWordWrap(false) end

    f.closeBtn = makeChip(f, "x", nil, 20, 20, function() f:Hide() end, L("关闭信息框（ESC）", "Close (ESC)"))
    f.closeBtn:SetPoint("TOPRIGHT", -8, -8)
    f.closeBtn.tx:SetFont(FONT, 11, "OUTLINE"); f.closeBtn.tx:SetTextColor(0.68, 0.74, 0.84)

    local divTop = f:CreateTexture(nil, "ARTWORK")
    divTop:SetPoint("TOPLEFT", 8, -35); divTop:SetPoint("TOPRIGHT", -8, -35); divTop:SetHeight(1)
    divTop:SetColorTexture(0.58, 0.66, 0.78, 0.15)

    f.cards = {}
    for i = 1, 5 do
        local c = CreateFrame("Button", nil, f)
        c:SetSize(POP_W - 16, 44)
        c:SetPoint("TOPLEFT", 8, -42 - (i - 1) * 48)
        c.bg = c:CreateTexture(nil, "BACKGROUND"); c.bg:SetAllPoints(); c.bg:SetColorTexture(0.068, 0.088, 0.138, 0.92)
        c.wash = c:CreateTexture(nil, "BACKGROUND", nil, 1); c.wash:SetPoint("TOPLEFT", 3, -1); c.wash:SetPoint("BOTTOMRIGHT", -1, 1)
        c.bd = border1px(c, 0.58, 0.66, 0.78, 0.14)
        c.hl = c:CreateTexture(nil, "ARTWORK"); c.hl:SetAllPoints(); c.hl:SetColorTexture(0.55, 0.74, 0.98, 0.12); c.hl:Hide()
        c.bar = c:CreateTexture(nil, "OVERLAY"); c.bar:SetWidth(3); c.bar:SetPoint("TOPLEFT", 0, -2); c.bar:SetPoint("BOTTOMLEFT", 0, 2)

        c.icBg = c:CreateTexture(nil, "ARTWORK"); c.icBg:SetSize(30, 30); c.icBg:SetPoint("LEFT", 8, 0)
        c.ic = c:CreateTexture(nil, "OVERLAY"); c.ic:SetSize(28, 28); c.ic:SetPoint("CENTER", c.icBg)
        if c.ic.SetTexCoord then c.ic:SetTexCoord(0.08, 0.92, 0.08, 0.92) end

        c.nameTx = c:CreateFontString(nil, "OVERLAY"); c.nameTx:SetFont(FONT, 12, "OUTLINE")
        c.nameTx:SetPoint("TOPLEFT", c.icBg, "TOPRIGHT", 8, -1); c.nameTx:SetWidth(208); c.nameTx:SetJustifyH("LEFT")
        if c.nameTx.SetWordWrap then c.nameTx:SetWordWrap(false) end

        c.statTx = c:CreateFontString(nil, "OVERLAY"); c.statTx:SetFont(FONT, 11, "OUTLINE")
        c.statTx:SetPoint("TOPRIGHT", -8, -5); c.statTx:SetWidth(104); c.statTx:SetJustifyH("RIGHT")
        if c.statTx.SetWordWrap then c.statTx:SetWordWrap(false) end

        c.subTx = c:CreateFontString(nil, "OVERLAY"); c.subTx:SetFont(FONT, 10, "")
        c.subTx:SetPoint("BOTTOMLEFT", c.icBg, "BOTTOMRIGHT", 8, 1); c.subTx:SetPoint("RIGHT", -8, 0); c.subTx:SetJustifyH("LEFT")
        c.subTx:SetTextColor(0.64, 0.70, 0.80)
        if c.subTx.SetWordWrap then c.subTx:SetWordWrap(false) end

        c:SetScript("OnEnter", function(self)
            self.hl:Show()
            local fn = rawget(self, "onEnterFn")
            if fn then fn(self) end
        end)
        c:SetScript("OnLeave", function(self)
            self.hl:Hide()
            if GameTooltip then GameTooltip:Hide() end
        end)
        c:SetScript("OnClick", function(self)
            local fn = rawget(self, "onClickFn")
            if fn then fn(self) end
        end)
        c:Hide()
        f.cards[i] = c
    end

    f.emptyTx = f:CreateFontString(nil, "OVERLAY"); f.emptyTx:SetFont(FONT, 11, "")
    f.emptyTx:SetPoint("TOPLEFT", 14, -50); f.emptyTx:SetWidth(POP_W - 28); f.emptyTx:SetJustifyH("LEFT")
    f.emptyTx:SetTextColor(0.66, 0.72, 0.82)
    f.emptyTx:Hide()

    f.footDiv = f:CreateTexture(nil, "ARTWORK"); f.footDiv:SetHeight(1)
    f.footDiv:SetColorTexture(0.58, 0.66, 0.78, 0.14)
    f.footIc = f:CreateTexture(nil, "OVERLAY"); f.footIc:SetSize(13, 13)
    if f.footIc.SetTexCoord then f.footIc:SetTexCoord(0.08, 0.92, 0.08, 0.92) end
    f.footTx = f:CreateFontString(nil, "OVERLAY"); f.footTx:SetFont(FONT, 10, "")
    f.footTx:SetJustifyH("LEFT"); f.footTx:SetTextColor(0.76, 0.82, 0.92)
    if f.footTx.SetWordWrap then f.footTx:SetWordWrap(false) end
    f.switchBtn = makeChip(f, L("附魔前3", "Enchants"), IC_ENCH, 76, 20, function()
        local fn = rawget(f, "switchFn")
        if fn then fn() end
    end, L("切换查看该部位装备前 5 / 推荐附魔前 3", "Switch between Top 5 gear and Top 3 enchants"))
    f.switchBtn.ic:SetSize(12, 12); f.switchBtn.tx:SetFont(FONT, 10, "OUTLINE")

    f.pinHint = f:CreateFontString(nil, "OVERLAY"); f.pinHint:SetFont(FONT, 10, "")
    f.pinHint:SetTextColor(0.58, 0.72, 0.90)
    f.pinHint:SetText(L("点击锁定", "Click to pin"))
    f.pinHint:Hide()

    rawset(f, "popMode", nil); rawset(f, "popKey", nil); rawset(f, "ownerPanel", nil); rawset(f, "pinned", false)
    f:SetScript("OnHide", function(self) rawset(self, "pinned", false) end)
    if UISpecialFrames then table.insert(UISpecialFrames, "GIFGearSidePop") end
    detailPop = f
    return f
end

local function cardTipAnchor(card)
    local screenW = (UIParent and UIParent.GetWidth and UIParent:GetWidth()) or 1280
    local r = (detailPop and detailPop.GetRight and detailPop:GetRight()) or 0
    return (r > 0 and r + 300 > screenW) and "ANCHOR_LEFT" or "ANCHOR_RIGHT"
end

local function styleCard(c, r, g, b, isTop1)
    if isTop1 then
        c.bar:SetColorTexture(r, g, b, 1.00)
        setGradH(c.wash, r, g, b, 0.22, r, g, b, 0.04)
        for _, t in ipairs(c.bd) do t:SetColorTexture(r, g, b, 0.42) end
    else
        c.bar:SetColorTexture(r, g, b, 0.80)
        setGradH(c.wash, r, g, b, 0.09, r, g, b, 0.0)
        for _, t in ipairs(c.bd) do t:SetColorTexture(0.58, 0.66, 0.78, 0.14) end
    end
end

function GS.ShowEnchPop(p, r, preview)
    if not (p and p.scan and r) then return nil end
    local d = p.scan
    local f = ensureDetailPop()
    local isPreview = (preview == true)
    if not isPreview and f:IsShown() and rawget(f, "pinned") == true and rawget(f, "ownerPanel") == p and rawget(f, "popMode") == "ench" and rawget(f, "popKey") == r.key then
        f:Hide()
        return nil
    end
    if specMenu and specMenu.Hide then specMenu:Hide() end
    if not isPreview and GameTooltip then GameTooltip:Hide() end
    rawset(f, "ownerPanel", p); rawset(f, "popMode", "ench"); rawset(f, "popKey", r.key); rawset(f, "pinned", not isPreview)
    f:EnableMouse(not isPreview)
    f.closeBtn:SetShown(not isPreview)

    -- 秘法紫晶顶栏呼应 FM BiS #1 配色
    f.accentLine:SetColorTexture(0.76, 0.52, 1.00, 0.95)
    setGradV(f.accentGlow, 0.76, 0.52, 1.00, 0.16, 0.043, 0.055, 0.088, 0.0)
    f.headIc:SetTexture(IC_ENCH)
    local spZh = (d.spec and d.spec.zh) or ""
    f.title:SetText(string.format("|cffd8b4fe%s|r · %s（%s）", r.label,
        d.is60 and L("海山前20推荐附魔", "Hyjal Top 20 Enchants") or L("附魔信息", "Enchant Info"), spZh))

    for _, c in ipairs(f.cards) do c:Hide() end
    local list = r.enchTop or {}
    local shown = 0
    if d.is60 and #list > 0 and ns.BisEnchInfo then
        f.emptyTx:Hide()
        for idx = 1, math.min(3, #list) do
            local te = list[idx]
            local ei = ns.BisEnchInfo(te.spell) or {}
            local c = f.cards[idx]
            shown = idx
            local enm = (ei.zh and ei.zh ~= "") and ei.zh or ("#" .. tostring(te.spell))
            local wornMatch = r.worn and r.worn.enchId and r.worn.enchId > 0 and ei.ench == r.worn.enchId
            local isTop1 = (idx == 1)
            if isTop1 then
                styleCard(c, 0.76, 0.52, 1.00, true)
                c.icBg:SetColorTexture(0.76, 0.52, 1.00, 0.90)
            else
                styleCard(c, 0.18, 0.84, 0.74, false)
                c.icBg:SetColorTexture(0.18, 0.84, 0.74, 0.70)
            end
            c.ic:SetTexture(enchIconFallback(ei))
            local mark = wornMatch and " |cffc084fc<已附|r" or ""
            local rkHex = isTop1 and "d8b4fe" or "5eead4"
            c.nameTx:SetText(string.format("|cff%s#%d|r |cfff1f5f9%s|r%s", rkHex, idx, enm, mark))
            local cnt = te.cnt or te.n or 0
            c.statTx:SetText(string.format("|cff%s%s%%|r |cff94a3b8(%d/%d)|r",
                isTop1 and "d8b4fe" or "5eead4", tostring(te.pct or 0), cnt, d.sampleN or 20))
            local eff = (ei.eff and ei.eff ~= "") and ei.eff or ""
            local src = (ei.s and ei.s ~= "") and (ns.BisSrcText and ns.BisSrcText(ei.how, ei.s, ei.sEn) or ei.s) or ""
            local sub = eff
            if src ~= "" then sub = (sub ~= "" and (sub .. " · ") or "") .. src end
            c.subTx:SetText(sub ~= "" and sub or L("附魔专业制作 / 拍卖行购买卷轴", "Enchanting / AH scroll"))
            rawset(c, "onEnterFn", function(self)
                if not GameTooltip then return end
                GameTooltip:SetOwner(self, cardTipAnchor(self))
                GameTooltip:ClearLines()
                GameTooltip:AddLine(string.format("#%d %s", idx, enm), 0.85, 0.70, 1.00)
                if eff ~= "" then GameTooltip:AddLine(eff, 0.30, 0.95, 0.55, true) end
                if src ~= "" then GameTooltip:AddLine(L("来源：", "Source: ") .. src, 0.78, 0.84, 0.92, true) end
                GameTooltip:AddLine(string.format(L("海山总BOSS前 20 使用率：%s%%（%d/%d 人）", "Hyjal Top 20 usage: %s%% (%d/%d)"),
                    tostring(te.pct or 0), cnt, d.sampleN or 20), 1, 0.84, 0.30)
                if wornMatch then GameTooltip:AddLine(L("当前部位已附此附魔", "Currently applied"), 0.76, 0.52, 1.00) end
                GameTooltip:AddLine(L("点击：拍卖行搜索 / 复制名称到聊天框", "Click: Search AH / paste to chat"), 0.55, 0.62, 0.72)
                GameTooltip:Show()
            end)
            rawset(c, "onClickFn", function() enchClickAction(ei) end)
            c:Show()
        end
    else
        local msg
        if not d.is60 then
            msg = L("60 级后自动展示海山总BOSS前 20 实测附魔前 3；练级阶段建议武器/靴子/手套附性价比附魔即可。",
                "Lv 60 unlocks Hyjal Top 20 enchant rankings. While leveling, basic enchants on weapon/boots/gloves are enough.")
        else
            msg = L("该部位当前专精暂无海山前 20 附魔统计数据。", "No Hyjal Top 20 enchant data for this slot.")
        end
        f.emptyTx:SetText(msg)
        f.emptyTx:Show()
    end

    local bodyH = shown > 0 and (shown * 48) or 46
    local footTop = -42 - bodyH - 4
    f.footDiv:ClearAllPoints(); f.footDiv:SetPoint("TOPLEFT", 8, footTop); f.footDiv:SetPoint("TOPRIGHT", -8, footTop)
    f.footIc:ClearAllPoints(); f.footIc:SetPoint("TOPLEFT", 10, footTop - 9); f.footIc:SetTexture(IC_ENCH)
    local curSt = r.enchState == "bis" and L("当前：FM BiS #1 毕业附魔", "Current: FM BiS #1")
        or r.enchState == "top" and L("当前：海山前 3 热门附魔", "Current: Top 3 enchant")
        or r.enchState == "ok" and L("当前：已附魔（非海山前 3）", "Current: Applied (off-meta)")
        or r.enchState == "miss" and L("当前：未附魔", "Current: Missing enchant")
        or L("当前：无需附魔", "No enchant required")
    f.footTx:ClearAllPoints(); f.footTx:SetPoint("LEFT", f.footIc, "RIGHT", 5, 0); f.footTx:SetWidth(POP_W - 118)
    f.footTx:SetText(curSt)
    f.switchBtn:ClearAllPoints(); f.switchBtn:SetPoint("TOPRIGHT", -8, footTop - 6)
    f.switchBtn.ic:SetTexture(IC_CROWN)
    f.switchBtn.tx:SetText(L("装备前5", "Top 5"))
    rawset(f, "switchFn", function() GS.ShowSlotPop(p, r, false) end)
    f.switchBtn:SetShown(not isPreview)
    f.pinHint:ClearAllPoints(); f.pinHint:SetPoint("TOPRIGHT", -10, footTop - 9)
    f.pinHint:SetShown(isPreview)

    f:SetHeight(42 + bodyH + 38)
    placeDetailPop(f, p)
    f:Show()
    return f
end

function GS.ShowSlotPop(p, r, preview)
    if not (p and p.scan and r) then return nil end
    local d = p.scan
    local f = ensureDetailPop()
    local isPreview = (preview == true)
    if not isPreview and f:IsShown() and rawget(f, "pinned") == true and rawget(f, "ownerPanel") == p and rawget(f, "popMode") == "slot" and rawget(f, "popKey") == r.key then
        f:Hide()
        return nil
    end
    if specMenu and specMenu.Hide then specMenu:Hide() end
    if not isPreview and GameTooltip then GameTooltip:Hide() end
    rawset(f, "ownerPanel", p); rawset(f, "popMode", "slot"); rawset(f, "popKey", r.key); rawset(f, "pinned", not isPreview)
    f:EnableMouse(not isPreview)
    f.closeBtn:SetShown(not isPreview)

    local cr = CLASS_RGB[d.tok or ""] or { 0.35, 0.78, 0.95 }
    if d.is60 then
        f.accentLine:SetColorTexture(0.98, 0.80, 0.22, 0.95)
        setGradV(f.accentGlow, 0.98, 0.80, 0.22, 0.14, 0.043, 0.055, 0.088, 0.0)
        f.headIc:SetTexture(IC_CROWN)
        f.title:SetText(string.format("|cfffde047%s|r · %s（%s）", r.label,
            L("海山总BOSS前20", "Hyjal Top 20"), (d.spec and d.spec.zh) or ""))
    else
        f.accentLine:SetColorTexture(cr[1], cr[2], cr[3], 0.95)
        setGradV(f.accentGlow, cr[1], cr[2], cr[3], 0.14, 0.043, 0.055, 0.088, 0.0)
        f.headIc:SetTexture((d.spec and d.spec.icon) or IC_CROWN)
        f.title:SetText(string.format("|cff38bdf8%s|r · %s（%d级 %s）", r.label,
            L("推荐装备前5", "Top 5 Gear"), d.lv or 1, (d.spec and d.spec.zh) or ""))
    end

    for _, c in ipairs(f.cards) do c:Hide() end
    local shown = 0
    local top1Sc = nil

    if d.is60 then
        local list = r.topList or {}
        if #list > 0 then
            f.emptyTx:Hide()
            local ck = CK[r.key] or r.key
            local full = d.spec and d.spec.full
            for idx = 1, math.min(5, #list) do
                local e = list[idx]
                local c = f.cards[idx]
                shown = idx
                local nm, q, biIcon = itemNameFallback(e.id)
                if ns.BisItemName then
                    local okN, bn = pcall(ns.BisItemName, e.id)
                    if okN and bn and bn ~= "" and bn:sub(1, 1) ~= "#" then nm = bn end
                end
                local bi = ns.BisItemInfo and ns.BisItemInfo(e.id) or {}
                local qc = Q_RGB[q] or Q_RGB[3]
                local hex = QC_HEX[q] or "38bdf8"
                local isTop1 = (idx == 1)
                local wornMatch = r.worn and r.worn.id == e.id
                if isTop1 then
                    styleCard(c, 0.98, 0.80, 0.22, true)
                elseif wornMatch then
                    styleCard(c, 0.29, 0.87, 0.50, false)
                else
                    styleCard(c, qc[1], qc[2], qc[3], false)
                end
                c.icBg:SetColorTexture(qc[1], qc[2], qc[3], 0.86)
                c.ic:SetTexture(itemIconFallback(e.id, bi.i or biIcon))
                local star = isTop1 and string.format("|T%s:10:10|t ", IC_STAR) or ""
                local rkCol = isTop1 and "fde047" or "94a3b8"
                local mark = wornMatch and " |cff4ade80<已穿|r" or ""
                c.nameTx:SetText(string.format("%s|cff%s#%d|r |cff%s%s|r%s", star, rkCol, idx, hex, nm, mark))
                c.statTx:SetText(string.format("|cff%s%s%%|r |cff94a3b8(%d/%d)|r",
                    isTop1 and "fde047" or "fbbf24", tostring(e.pct or 0), e.n or e.cnt or 0, d.sampleN or 20))
                local src = (bi.s and bi.s ~= "") and (ns.BisSrcText and ns.BisSrcText(bi.how, bi.s, bi.sEn) or bi.s) or L("来源待补", "Source TBA")
                local scTxt = ""
                if ns.BisScore and full then
                    local okS, sc = pcall(ns.BisScore, full, ck, e.id)
                    if okS and sc then scTxt = string.format(L("强度 %d · ", "Score %d · "), sc) end
                end
                c.subTx:SetText(scTxt .. src)
                rawset(c, "onEnterFn", function(self)
                    if not GameTooltip then return end
                    GameTooltip:SetOwner(self, cardTipAnchor(self))
                    local okT = GameTooltip.SetItemByID and pcall(GameTooltip.SetItemByID, GameTooltip, e.id)
                    if not okT or (GameTooltip.NumLines and (GameTooltip:NumLines() or 0) == 0) then
                        GameTooltip:ClearLines()
                        GameTooltip:AddLine("|cff" .. hex .. nm .. "|r")
                    end
                    GameTooltip:AddLine(" ")
                    GameTooltip:AddLine(string.format(L("海山总BOSS前20 第 %d 名 · %s%%（%d/%d 人）", "Hyjal Top 20 #%d · %s%% (%d/%d)"),
                        idx, tostring(e.pct or 0), e.n or e.cnt or 0, d.sampleN or 20), 1, 0.84, 0.30)
                    if src ~= "" then GameTooltip:AddLine(L("获取：", "Source: ") .. src, 0.78, 0.84, 0.92, true) end
                    GameTooltip:AddLine(L("Shift + 点击发聊天 · Ctrl + 点击试穿", "Shift-click: link · Ctrl-click: DressUp"), 0.55, 0.62, 0.72)
                    GameTooltip:Show()
                end)
                rawset(c, "onClickFn", function()
                    if ns.ItemModClick and ns.ItemModClick(e.id, nm) then return end
                    local ii = itemInfo(e.id)
                    local lk = (ii and ii.link) or string.format("|cff%s|Hitem:%d:0:0:0:0:0:0:0|h[%s]|h|r", hex, e.id, nm)
                    if IsShiftKeyDown and IsShiftKeyDown() and ChatEdit_InsertLink then
                        ChatEdit_InsertLink(lk)
                    elseif IsControlKeyDown and IsControlKeyDown() and DressUpItemLink then
                        DressUpItemLink(lk)
                    elseif ChatEdit_GetActiveWindow and ChatEdit_GetActiveWindow() and ChatEdit_InsertLink then
                        ChatEdit_InsertLink(lk)
                    end
                end)
                c:Show()
            end
        else
            f.emptyTx:SetText(r.offSkipped and L("当前装备双手武器，副手槽位无需装备。", "Equipped 2H weapon; off-hand slot is skipped.")
                or L("该部位暂无海山前 20 榜单数据。", "No Hyjal Top 20 data for this slot."))
            f.emptyTx:Show()
        end
    else
        local capLv = math.max(10, math.min(59, d.lv or 50))
        local list = levelTop5(d.cls, capLv, d.spec and d.spec.sgKey, r.key, r.rec)
        if #list > 0 then
            f.emptyTx:Hide()
            top1Sc = list[1].sc
            for idx, entry in ipairs(list) do
                local it, sc = entry.it, entry.sc
                local c = f.cards[idx]
                shown = idx
                local q = tonumber((tostring(it.q or "")):match("(%d)")) or 3
                local qc = Q_RGB[q] or Q_RGB[3]
                local hex = QC_HEX[q] or "38bdf8"
                local nm = (ns.ItemNm and ns.ItemNm(it)) or it.n or itemNameFallback(it.id)
                local isTop1 = (idx == 1)
                local wornMatch = r.worn and r.worn.id == it.id
                if isTop1 then
                    styleCard(c, 0.98, 0.80, 0.22, true)
                elseif wornMatch then
                    styleCard(c, 0.29, 0.87, 0.50, false)
                else
                    styleCard(c, qc[1], qc[2], qc[3], false)
                end
                c.icBg:SetColorTexture(qc[1], qc[2], qc[3], 0.86)
                c.ic:SetTexture(itemIconFallback(it.id, it.i))
                local star = isTop1 and string.format("|T%s:10:10|t ", IC_STAR) or ""
                local rkCol = isTop1 and "fde047" or "94a3b8"
                local mark = wornMatch and " |cff4ade80<已穿|r" or ""
                c.nameTx:SetText(string.format("%s|cff%s#%d|r |cff%s%s|r%s", star, rkCol, idx, hex, nm, mark))
                local stRight = sc and string.format("|cff%s%.1f|r |cff94a3b8(%d装)|r", isTop1 and "fde047" or "e2e8f0", sc, it.ilvl or 0)
                    or string.format("|cff94a3b8装等 %d|r", it.ilvl or 0)
                c.statTx:SetText(stRight)
                local req = (it.req and it.req > 0) and it.req or (it.min or 0)
                local src = levelSrcText(it)
                c.subTx:SetText((req > 0 and string.format(L("需 %d 级 · ", "Req %d · "), req) or "") .. src)
                rawset(c, "onEnterFn", function(self)
                    if not GameTooltip then return end
                    GameTooltip:SetOwner(self, cardTipAnchor(self))
                    local okT = GameTooltip.SetItemByID and pcall(GameTooltip.SetItemByID, GameTooltip, it.id)
                    if not okT or (GameTooltip.NumLines and (GameTooltip:NumLines() or 0) == 0) then
                        GameTooltip:ClearLines()
                        GameTooltip:AddLine("|cff" .. hex .. nm .. "|r")
                    end
                    GameTooltip:AddLine(" ")
                    if sc then GameTooltip:AddLine(string.format(L("专精权重评分：%.1f（装等 %d）", "Spec score: %.1f (ilvl %d)"), sc, it.ilvl or 0), 1, 0.84, 0.30) end
                    if src ~= "" then GameTooltip:AddLine(L("获取：", "Source: ") .. src, 0.78, 0.84, 0.92, true) end
                    GameTooltip:AddLine(L("Shift + 点击发聊天 · Ctrl + 点击试穿", "Shift-click: link · Ctrl-click: DressUp"), 0.55, 0.62, 0.72)
                    GameTooltip:Show()
                end)
                rawset(c, "onClickFn", function()
                    if ns.ItemModClick and ns.ItemModClick(it.id, nm) then return end
                    local ii = itemInfo(it.id)
                    local lk = (ii and ii.link) or string.format("|cff%s|Hitem:%d:0:0:0:0:0:0:0|h[%s]|h|r", hex, it.id, nm)
                    if IsShiftKeyDown and IsShiftKeyDown() and ChatEdit_InsertLink then
                        ChatEdit_InsertLink(lk)
                    elseif IsControlKeyDown and IsControlKeyDown() and DressUpItemLink then
                        DressUpItemLink(lk)
                    elseif ChatEdit_GetActiveWindow and ChatEdit_GetActiveWindow() and ChatEdit_InsertLink then
                        ChatEdit_InsertLink(lk)
                    end
                end)
                c:Show()
            end
        else
            f.emptyTx:SetText(r.offSkipped and L("当前装备双手武器，副手槽位无需装备。", "Equipped 2H weapon; off-hand slot is skipped.")
                or L("当前等级段该部位暂无副本/任务/商人推荐候选。", "No leveling gear candidates for this slot yet."))
            f.emptyTx:Show()
        end
    end

    local bodyH = shown > 0 and (shown * 48) or 46
    local footTop = -42 - bodyH - 4
    f.footDiv:ClearAllPoints(); f.footDiv:SetPoint("TOPLEFT", 8, footTop); f.footDiv:SetPoint("TOPRIGHT", -8, footTop)
    f.footIc:ClearAllPoints(); f.footIc:SetPoint("TOPLEFT", 10, footTop - 9)
    f.footTx:ClearAllPoints(); f.footTx:SetPoint("LEFT", f.footIc, "RIGHT", 5, 0)

    local hasEnch = d.is60 and r.enchTop and #r.enchTop > 0 and ns.BisEnchInfo
    if hasEnch then
        local te = r.enchTop[1]
        local ei = ns.BisEnchInfo(te.spell) or {}
        local enm = (ei.zh and ei.zh ~= "") and ei.zh or ("#" .. tostring(te.spell))
        f.footIc:SetTexture(IC_ENCH)
        f.footTx:SetWidth(POP_W - 118)
        f.footTx:SetText(string.format("|cffc084fc%s|r %s |cff94a3b8(%s%%)|r", L("推荐FM:", "Top FM:"), enm, tostring(te.pct or 0)))
        f.switchBtn:ClearAllPoints(); f.switchBtn:SetPoint("TOPRIGHT", -8, footTop - 6)
        f.switchBtn.ic:SetTexture(IC_ENCH)
        f.switchBtn.tx:SetText(L("附魔前3", "Enchants"))
        rawset(f, "switchFn", function() GS.ShowEnchPop(p, r, false) end)
        f.switchBtn:SetShown(not isPreview)
        f.pinHint:ClearAllPoints(); f.pinHint:SetPoint("TOPRIGHT", -10, footTop - 9)
        f.pinHint:SetShown(isPreview)
    else
        f.footIc:SetTexture(IC_SPYGLASS)
        f.footTx:SetWidth(isPreview and (POP_W - 92) or (POP_W - 34))
        if not d.is60 and r.score and top1Sc and top1Sc > 0 then
            local diff = top1Sc > r.score and string.format(" |cff4ade80(+%d%%)|r", math.floor((top1Sc - r.score) * 100 / math.max(1, r.score) + 0.5)) or " |cfffde047(已达标)|r"
            f.footTx:SetText(string.format(L("当前评分 %.1f · 第1名 %.1f%s", "Current %.1f · #1 %.1f%s"), r.score, top1Sc, diff))
        else
            f.footTx:SetText(L("悬停看完整属性 · Shift发聊天 · Ctrl试穿", "Hover: tooltip · Shift: link · Ctrl: DressUp"))
        end
        f.switchBtn:Hide()
        f.pinHint:ClearAllPoints(); f.pinHint:SetPoint("TOPRIGHT", -10, footTop - 9)
        f.pinHint:SetShown(isPreview)
    end

    f:SetHeight(42 + bodyH + 38)
    placeDetailPop(f, p)
    f:Show()
    return f
end

-- 悬停交互：不再把 15 行前 5 榜单塞到原生 GameTooltip 最底部（容易被 Auctionator/Bagnon/idTip/其他BiS插件挤出屏幕）；
-- 改为左侧显示干净的装备原生提示，右侧同步弹出独立高置顶暗黑玻璃信息框（完全免疫其他插件挤兑），点击后锁定可交互！
local function rowOnEnter(self, popMode)
    local p, r = self.panel, self.data
    if not (p and p.scan and r) then return end
    local d = p.scan
    self.hl:Show()
    if not (detailPop and detailPop:IsShown() and rawget(detailPop, "pinned") == true) then
        if popMode == "ench" then
            GS.ShowEnchPop(p, r, true)
        else
            GS.ShowSlotPop(p, r, true)
        end
    end
    local tt = GameTooltip
    if not tt then return end
    local leftSpace = (p.GetLeft and p:GetLeft()) or 320
    local anchorSide = leftSpace >= 260 and "ANCHOR_LEFT" or "ANCHOR_RIGHT"
    tt:SetOwner(self, anchorSide)
    tt:ClearLines()
    if r.worn and r.worn.id and r.worn.slotId and tt.SetInventoryItem then
        local ok = pcall(tt.SetInventoryItem, tt, d.unit, r.worn.slotId)
        if not ok then tt:AddLine(r.worn.name or ("#" .. r.worn.id), 1, 1, 1) end
    else
        tt:AddLine(r.label .. L(" · 空槽", " · Empty"), 0.72, 0.75, 0.82)
    end
    tt:AddLine("|cff33ff99GI|r " .. L("右侧独立框看前5/附魔 · 点击锁定 · Shift发聊天", "Top 5 on right · Click: pin · Shift: link"), 0.56, 0.70, 0.84)
    tt:Show()
end

local function rowOnLeave(self)
    self.hl:Hide()
    if GameTooltip then GameTooltip:Hide() end
    if detailPop and detailPop:IsShown() and rawget(detailPop, "pinned") ~= true then
        detailPop:Hide()
    end
end

local function rowOnClick(self)
    local p, r = self.panel, self.data
    if not (p and p.scan and r) then return end
    local link = r.worn and r.worn.link
    if IsShiftKeyDown and IsShiftKeyDown() and link then
        if ChatEdit_InsertLink then ChatEdit_InsertLink(link) end
        return
    end
    if IsControlKeyDown and IsControlKeyDown() and link then
        if DressUpItemLink then DressUpItemLink(link) end
        return
    end
    GS.ShowSlotPop(p, r, false)
end

local function buildPanel(kind, host)
    if InCombatLockdown and InCombatLockdown() then return nil end
    local p = CreateFrame("Frame", "GIFGearSide_" .. kind, host)
    local totalH = HEAD_H + HERO_H + (#SLOTS * ROW_H) + FOOT_H + 16
    p:SetSize(PW, totalH)
    p:SetFrameStrata("HIGH")
    p:EnableMouse(true)
    p.kind = kind
    p.host = host
    p.onlyGap = false
    p.userClosed = false

    -- 暗夜磨砂底板 + 通透冷灰 1px 细边（无刺眼黄框）
    p.bg = p:CreateTexture(nil, "BACKGROUND"); p.bg:SetAllPoints(); p.bg:SetColorTexture(0.043, 0.055, 0.086, 0.96)
    border1px(p, 0.58, 0.66, 0.78, 0.20)

    -- 顶部 2px 职业色辉光线 + 柔和微光渐变
    p.accentLine = p:CreateTexture(nil, "OVERLAY")
    p.accentLine:SetPoint("TOPLEFT", 1, -1); p.accentLine:SetPoint("TOPRIGHT", -1, -1); p.accentLine:SetHeight(2)
    p.accentGlow = p:CreateTexture(nil, "ARTWORK")
    p.accentGlow:SetPoint("TOPLEFT", 1, -3); p.accentGlow:SetPoint("TOPRIGHT", -1, -3); p.accentGlow:SetHeight(HEAD_H)

    -- 顶栏（42px）：头像 + 等级胶囊 + 玩家名 + GI 图标 + 无硬边图标按钮
    p.portFrame = CreateFrame("Frame", nil, p)
    p.portFrame:SetSize(28, 28); p.portFrame:SetPoint("TOPLEFT", 10, -8)
    p.portBd = border1px(p.portFrame, 0.65, 0.75, 0.90, 0.45)
    p.portTex = p.portFrame:CreateTexture(nil, "ARTWORK"); p.portTex:SetPoint("TOPLEFT", 1, -1); p.portTex:SetPoint("BOTTOMRIGHT", -1, 1)
    if p.portTex.SetTexCoord then p.portTex:SetTexCoord(0.08, 0.92, 0.08, 0.92) end

    -- 等级微徽章贴在头像右下角
    p.lvBg = p.portFrame:CreateTexture(nil, "OVERLAY")
    p.lvBg:SetSize(18, 12); p.lvBg:SetPoint("BOTTOMRIGHT", 3, -2); p.lvBg:SetColorTexture(0.06, 0.08, 0.13, 0.95)
    p.lvTx = p.portFrame:CreateFontString(nil, "OVERLAY"); p.lvTx:SetFont(FONT, 9, "OUTLINE")
    p.lvTx:SetPoint("CENTER", p.lvBg, "CENTER", 0, 0); p.lvTx:SetTextColor(0.95, 0.97, 1)

    p.title = p:CreateFontString(nil, "OVERLAY"); p.title:SetFont(FONT, 13, "OUTLINE")
    p.title:SetPoint("TOPLEFT", p.portFrame, "TOPRIGHT", 8, -1); p.title:SetWidth(148); p.title:SetJustifyH("LEFT")
    if p.title.SetWordWrap then p.title:SetWordWrap(false) end

    p.subIcon = p:CreateTexture(nil, "OVERLAY"); p.subIcon:SetSize(11, 11)
    p.subIcon:SetPoint("BOTTOMLEFT", p.portFrame, "BOTTOMRIGHT", 8, 1); p.subIcon:SetTexture(IC_SPYGLASS)
    if p.subIcon.SetTexCoord then p.subIcon:SetTexCoord(0.08, 0.92, 0.08, 0.92) end
    p.subTag = p:CreateFontString(nil, "OVERLAY"); p.subTag:SetFont(FONT, 10, "")
    p.subTag:SetPoint("LEFT", p.subIcon, "RIGHT", 4, 0); p.subTag:SetTextColor(0.58, 0.65, 0.76)
    p.subTag:SetText(L("GearInsight 洞察", "GearInsight"))

    -- 顶栏右侧三键：最佳装备（带皇冠图标）/ 简报（带便签图标）/ 关闭
    p.closeBtn = makeChip(p, "x", nil, 22, 22, function()
        p.userClosed = true
        p:Hide()
        if detailPop and rawget(detailPop, "ownerPanel") == p then detailPop:Hide() end
    end, L("收起洞察面板", "Close panel"))
    p.closeBtn:SetPoint("TOPRIGHT", -10, -11)
    p.closeBtn.tx:SetFont(FONT, 12, "OUTLINE"); p.closeBtn.tx:SetTextColor(0.65, 0.72, 0.82)

    p.shareBtn = makeChip(p, "", IC_NOTE, 24, 22, function()
        local txt = GS.SummaryText(p.scan)
        if txt ~= "" then insertOrPrint(txt, L("配装简报：", "Summary: ")) end
    end, L("复制配装简报（开聊天框时直接插入）", "Copy gear summary"))
    p.shareBtn:SetPoint("RIGHT", p.closeBtn, "LEFT", -5, 0)

    p.bisBtn = makeChip(p, L("最佳装备", "Best"), IC_CROWN, 76, 22, function()
        if ns.db and ns.db.ui then ns.db.ui.gearTgt = nil end
        if ns.OpenPage then
            pcall(ns.OpenPage, "gear")
            if ns.RefreshGearPage then pcall(ns.RefreshGearPage) end
        elseif ns.ToggleMain then
            pcall(ns.ToggleMain, "gear")
        end
    end, L("打开 GI 推荐装备与海山 BiS", "Open GI BiS & Gear page"))
    p.bisBtn:SetPoint("RIGHT", p.shareBtn, "LEFT", -5, 0)

    -- Bento 战备总览卡片（68px，内嵌圆润感暗面卡片）
    local heroTop = -(HEAD_H + 4)
    p.hero = CreateFrame("Frame", nil, p)
    p.hero:SetPoint("TOPLEFT", 8, heroTop); p.hero:SetPoint("TOPRIGHT", -8, heroTop); p.hero:SetHeight(HERO_H)
    p.heroBg = p.hero:CreateTexture(nil, "BACKGROUND"); p.heroBg:SetAllPoints(); p.heroBg:SetColorTexture(0.067, 0.088, 0.138, 0.94)
    border1px(p.hero, 0.58, 0.66, 0.78, 0.13)

    -- Hero 第 1 行：专精带技能图标按钮 + 激活套装胶囊
    p.specBtn = makeChip(p.hero, L("专精", "Spec"), IC_SPYGLASS, 108, 22, function(self)
        if p.scan then showSpecMenu(self, p, p.scan.specList, p.scan.spec and p.scan.spec.key) end
    end, L("点击切换专精预览", "Switch spec preview"))
    p.specBtn:SetPoint("TOPLEFT", 8, -6)
    p.specBtn.ic:SetSize(15, 15)
    p.specBtn.tx:SetFont(FONT, 11, "OUTLINE")

    p.setChip = CreateFrame("Frame", nil, p.hero)
    p.setChip:SetSize(192, 20); p.setChip:SetPoint("TOPRIGHT", -8, -7)
    p.setBg = p.setChip:CreateTexture(nil, "BACKGROUND"); p.setBg:SetAllPoints(); p.setBg:SetColorTexture(0.06, 0.16, 0.12, 0.85)
    p.setIc = p.setChip:CreateTexture(nil, "OVERLAY"); p.setIc:SetSize(13, 13); p.setIc:SetPoint("LEFT", 5, 0); p.setIc:SetTexture(IC_SET)
    if p.setIc.SetTexCoord then p.setIc:SetTexCoord(0.08, 0.92, 0.08, 0.92) end
    p.setText = p.setChip:CreateFontString(nil, "OVERLAY"); p.setText:SetFont(FONT, 10, "")
    p.setText:SetPoint("LEFT", p.setIc, "RIGHT", 4, 0); p.setText:SetPoint("RIGHT", -5, 0); p.setText:SetJustifyH("LEFT")
    if p.setText.SetWordWrap then p.setText:SetWordWrap(false) end

    -- Hero 第 2 行：渐变进度条 + 百分比 + 图标装等
    p.barTrack = CreateFrame("Frame", nil, p.hero)
    p.barTrack:SetSize(166, 8); p.barTrack:SetPoint("TOPLEFT", 8, -34)
    p.barBg = p.barTrack:CreateTexture(nil, "BACKGROUND"); p.barBg:SetAllPoints(); p.barBg:SetColorTexture(0.04, 0.055, 0.09, 0.98)
    border1px(p.barTrack, 0.58, 0.66, 0.78, 0.15)
    p.barFill = p.barTrack:CreateTexture(nil, "OVERLAY")
    p.barFill:SetPoint("TOPLEFT", 1, -1); p.barFill:SetSize(1, 6)

    p.pctText = p.hero:CreateFontString(nil, "OVERLAY"); p.pctText:SetFont(FONT, 11, "OUTLINE")
    p.pctText:SetPoint("LEFT", p.barTrack, "RIGHT", 7, 0); p.pctText:SetTextColor(0.95, 0.97, 1)

    p.ilvlText = p.hero:CreateFontString(nil, "OVERLAY"); p.ilvlText:SetFont(FONT, 12, "OUTLINE")
    p.ilvlText:SetPoint("TOPRIGHT", -8, -31); p.ilvlText:SetTextColor(0.96, 0.98, 1)
    p.ilvlIc = p.hero:CreateTexture(nil, "OVERLAY"); p.ilvlIc:SetSize(13, 13)
    p.ilvlIc:SetPoint("RIGHT", p.ilvlText, "LEFT", -4, 0); p.ilvlIc:SetTexture(IC_ILVL)
    if p.ilvlIc.SetTexCoord then p.ilvlIc:SetTexCoord(0.08, 0.92, 0.08, 0.92) end

    -- Hero 第 3 行：带微图标的 达标 / 附魔 / 耐久 KPI + 缺口筛选按钮
    p.kpiText = p.hero:CreateFontString(nil, "OVERLAY"); p.kpiText:SetFont(FONT, 10, "")
    p.kpiText:SetPoint("BOTTOMLEFT", 8, 6); p.kpiText:SetWidth(264); p.kpiText:SetJustifyH("LEFT")
    if p.kpiText.SetWordWrap then p.kpiText:SetWordWrap(false) end

    p.gapBtn = makeChip(p.hero, L("缺口", "Gaps"), IC_SPYGLASS, 52, 17, function()
        p.onlyGap = not p.onlyGap
        GS.Render(p, p.scan)
    end, L("高亮可提升或缺少附魔的部位", "Highlight upgrades & missing enchants"))
    p.gapBtn:SetPoint("BOTTOMRIGHT", -8, 4)
    p.gapBtn.ic:SetSize(11, 11); p.gapBtn.tx:SetFont(FONT, 10, "")

    -- 17 行装备洞察（22px 舒展行高 + 20px 图标 + 柔和渐变状态晕染）
    p.rows = {}
    local listTop = heroTop - HERO_H - 6
    for i = 1, #SLOTS do
        local row = CreateFrame("Button", nil, p)
        row:SetSize(PW - 16, ROW_H)
        row:SetPoint("TOPLEFT", 8, listTop - (i - 1) * ROW_H)
        row.panel = p

        row.bg = row:CreateTexture(nil, "BACKGROUND"); row.bg:SetAllPoints()
        row.bg:SetColorTexture(0.06, 0.078, 0.12, (i % 2 == 1) and 0.52 or 0.22)

        -- 左侧/整条状态柔光水平渐变晕染（BiS #1 整条尊金铺满 + 微金上下发丝边；非 BiS #1 仅左侧短晕染）
        row.wash = row:CreateTexture(nil, "BACKGROUND", nil, 1)
        row.wash:SetPoint("TOPLEFT", 3, -1); row.wash:SetPoint("BOTTOMLEFT", 3, 1); row.wash:SetWidth(PW - 20)

        row.bisEdgeT = row:CreateTexture(nil, "BORDER")
        row.bisEdgeT:SetPoint("TOPLEFT", 3, 0); row.bisEdgeT:SetPoint("TOPRIGHT", 0, 0); row.bisEdgeT:SetHeight(1)
        row.bisEdgeT:SetColorTexture(0.98, 0.80, 0.22, 0.24); row.bisEdgeT:Hide()
        row.bisEdgeB = row:CreateTexture(nil, "BORDER")
        row.bisEdgeB:SetPoint("BOTTOMLEFT", 3, 0); row.bisEdgeB:SetPoint("BOTTOMRIGHT", 0, 0); row.bisEdgeB:SetHeight(1)
        row.bisEdgeB:SetColorTexture(0.98, 0.80, 0.22, 0.20); row.bisEdgeB:Hide()

        row.hl = row:CreateTexture(nil, "ARTWORK"); row.hl:SetAllPoints()
        row.hl:SetColorTexture(0.55, 0.72, 0.98, 0.12); row.hl:Hide()

        -- 左侧 3px 状态色条
        row.bar = row:CreateTexture(nil, "OVERLAY"); row.bar:SetWidth(3)
        row.bar:SetPoint("TOPLEFT", 0, -2); row.bar:SetPoint("BOTTOMLEFT", 0, 2)

        -- 部位名（34px）
        row.slotTx = row:CreateFontString(nil, "OVERLAY"); row.slotTx:SetFont(FONT, 11, "")
        row.slotTx:SetPoint("LEFT", 7, 0); row.slotTx:SetWidth(32); row.slotTx:SetJustifyH("LEFT")
        row.slotTx:SetTextColor(0.58, 0.65, 0.76)

        -- 19x19 裁边图标 + 1px 品质细框
        row.icBg = row:CreateTexture(nil, "ARTWORK"); row.icBg:SetSize(19, 19); row.icBg:SetPoint("LEFT", 40, 0)
        row.ic = row:CreateTexture(nil, "OVERLAY"); row.ic:SetSize(17, 17); row.ic:SetPoint("CENTER", row.icBg)
        if row.ic.SetTexCoord then row.ic:SetTexCoord(0.08, 0.92, 0.08, 0.92) end

        -- 装等（24px）
        row.ilvlTx = row:CreateFontString(nil, "OVERLAY"); row.ilvlTx:SetFont(FONT, 11, "")
        row.ilvlTx:SetPoint("LEFT", 63, 0); row.ilvlTx:SetWidth(22); row.ilvlTx:SetJustifyH("CENTER")

        -- 物品名（144px，12px 清晰字号）
        row.nameTx = row:CreateFontString(nil, "OVERLAY"); row.nameTx:SetFont(FONT, 12, "")
        row.nameTx:SetPoint("LEFT", 87, 0); row.nameTx:SetWidth(144); row.nameTx:SetJustifyH("LEFT")
        if row.nameTx.SetWordWrap then row.nameTx:SetWordWrap(false) end

        -- 独立附魔染色微胶囊（28x15 可点击按钮：FM BiS #1 = 秘法紫晶 / 前3 = 翡翠青 / 非主流 = 柔琥珀 / 缺附魔 = 绯红预警；点击直接开附魔前3信息框）
        row.enchPill = CreateFrame("Button", nil, row)
        row.enchPill:SetSize(28, 15); row.enchPill:SetPoint("LEFT", 235, 0)
        row.enchBg = row.enchPill:CreateTexture(nil, "BACKGROUND"); row.enchBg:SetAllPoints()
        row.enchBd = border1px(row.enchPill, 0.75, 0.52, 0.99, 0.65)
        row.enchIc = row.enchPill:CreateTexture(nil, "OVERLAY"); row.enchIc:SetSize(11, 11); row.enchIc:SetPoint("LEFT", 3, 0)
        row.enchTx = row.enchPill:CreateFontString(nil, "OVERLAY"); row.enchTx:SetFont(FONT, 9, "OUTLINE")
        row.enchTx:SetPoint("RIGHT", -3, 0)
        row.enchPill:SetScript("OnEnter", function() rowOnEnter(row, "ench") end)
        row.enchPill:SetScript("OnLeave", function() rowOnLeave(row) end)
        row.enchPill:SetScript("OnClick", function()
            if row.data then GS.ShowEnchPop(p, row.data, false) end
        end)
        row.enchPill:Hide()

        -- 右侧排名 / 概率 / 评分（70px 右对齐，11px 清晰字号）
        row.badgeTx = row:CreateFontString(nil, "OVERLAY"); row.badgeTx:SetFont(FONT, 11, "OUTLINE")
        row.badgeTx:SetPoint("RIGHT", -6, 0); row.badgeTx:SetWidth(70); row.badgeTx:SetJustifyH("RIGHT")

        row:SetScript("OnEnter", function(self) rowOnEnter(self, "slot") end)
        row:SetScript("OnLeave", rowOnLeave)
        row:SetScript("OnClick", rowOnClick)
        p.rows[i] = row
    end

    -- 专精阈值要求条（1~2 条动态高度：物理/法系命中、坦克防御+命中、治疗效果参考；紧贴 17 格装备下方）
    local thrTop = listTop - #SLOTS * ROW_H - 4
    p.thrWrap = CreateFrame("Frame", nil, p)
    p.thrWrap:SetPoint("TOPLEFT", 8, thrTop); p.thrWrap:SetPoint("TOPRIGHT", -8, thrTop)
    p.thrWrap:SetHeight(THR_ROW_H + THR_PAD * 2)
    p.thrBg = p.thrWrap:CreateTexture(nil, "BACKGROUND"); p.thrBg:SetAllPoints()
    p.thrBg:SetColorTexture(0.058, 0.076, 0.122, 0.92)
    border1px(p.thrWrap, 0.58, 0.66, 0.78, 0.13)

    p.thrBars = {}
    local trackW = (PW - 20) - 66 - 92
    for i = 1, 2 do
        local tb = CreateFrame("Button", nil, p.thrWrap)
        tb:SetSize(PW - 20, THR_ROW_H)
        tb:SetPoint("TOPLEFT", 2, -(THR_PAD + (i - 1) * (THR_ROW_H + THR_GAP)))
        tb.panel = p
        tb.hl = tb:CreateTexture(nil, "ARTWORK"); tb.hl:SetAllPoints()
        tb.hl:SetColorTexture(0.55, 0.72, 0.98, 0.10); tb.hl:Hide()

        tb.lbl = tb:CreateFontString(nil, "OVERLAY"); tb.lbl:SetFont(FONT, 11, "")
        tb.lbl:SetPoint("LEFT", 6, 0); tb.lbl:SetWidth(58); tb.lbl:SetJustifyH("LEFT")
        tb.lbl:SetTextColor(0.84, 0.89, 0.96)
        if tb.lbl.SetWordWrap then tb.lbl:SetWordWrap(false) end

        tb.track = CreateFrame("Frame", nil, tb)
        tb.track:SetSize(trackW, 8); tb.track:SetPoint("LEFT", 66, 0)
        tb.trackBg = tb.track:CreateTexture(nil, "BACKGROUND"); tb.trackBg:SetAllPoints()
        tb.trackBg:SetColorTexture(0.035, 0.048, 0.082, 0.98)
        border1px(tb.track, 0.58, 0.66, 0.78, 0.16)

        tb.fill = tb.track:CreateTexture(nil, "ARTWORK")
        tb.fill:SetPoint("TOPLEFT", 1, -1); tb.fill:SetSize(1, 6)

        -- 阈值目标刻度线（固定在 80% 轨道处 = 100% 达标，超出刻度直观可见溢出/余量）
        tb.tick = tb.track:CreateTexture(nil, "OVERLAY")
        tb.tick:SetSize(2, 12)
        tb.tick:SetPoint("CENTER", tb.track, "LEFT", math.floor(trackW * 0.80), 0)
        tb.tick:SetColorTexture(0.95, 0.98, 1.00, 0.90)
        tb._trackW = trackW

        tb.val = tb:CreateFontString(nil, "OVERLAY"); tb.val:SetFont(FONT, 11, "OUTLINE")
        tb.val:SetPoint("RIGHT", -6, 0); tb.val:SetWidth(86); tb.val:SetJustifyH("RIGHT")

        tb:SetScript("OnEnter", function(self)
            self.hl:Show()
            local t = self.thr
            if not (t and GameTooltip) then return end
            local leftSpace = (p.GetLeft and p:GetLeft()) or 320
            GameTooltip:SetOwner(self, leftSpace >= 260 and "ANCHOR_LEFT" or "ANCHOR_RIGHT")
            GameTooltip:ClearLines()
            local specZh = (p.scan and p.scan.spec and p.scan.spec.zh) or ""
            local modeZh = t.is60 and L("60级团本首领", "Lv60 Raid Boss") or L("练级参考", "Leveling")
            GameTooltip:AddLine(string.format("%s%s · %s（%s）", t.label, L("阈值", " Cap"), specZh, modeZh), 0.98, 0.84, 0.30)
            local diff = (t.cur or 0) - (t.cap or 0)
            local tol = t.isPct and 0.05 or 0.5
            local statusTxt
            if diff >= -tol then
                if t.hardCap and diff >= 1.0 then
                    statusTxt = string.format("|cfffbbf24%s (+%s)|r", L("已达标·略溢出", "Capped · Over"), thrFmt(diff, t.isPct))
                else
                    statusTxt = "|cff4ade80" .. L("已达标", "Reached") .. "|r"
                end
            else
                statusTxt = string.format("|cfffb7185%s %s|r", L("还差", "Short"), thrFmt(-diff, t.isPct))
            end
            GameTooltip:AddLine(string.format(L("当前 %s   目标 %s   %s", "Current %s   Goal %s   %s"),
                "|cffffffff" .. thrCurFmt(t.cur, t.isPct) .. "|r", "|cff38bdf8" .. thrFmt(t.cap, t.isPct) .. "|r", statusTxt), 0.90, 0.94, 0.98)
            GameTooltip:AddLine(t.src == "live"
                and L("口径：实时角色属性（含装备、附魔与天赋）", "Source: Live character stats (gear + enchants + talents)")
                or L("口径：装备与附魔合计（不含对方天赋与 BUFF）", "Source: Equipped gear & enchants (excludes talents/buffs)"), 0.62, 0.70, 0.82)
            if t.note and t.note ~= "" then
                GameTooltip:AddLine(t.note, 0.82, 0.88, 0.95, true)
            end
            GameTooltip:AddLine("|cff33ff99GI|r " .. L("点击打开「阈值·高手配装」查看全属性对比", "Click to open GI Caps & Top Sets"), 0.56, 0.76, 0.86)
            GameTooltip:Show()
        end)
        tb:SetScript("OnLeave", function(self)
            self.hl:Hide()
            if GameTooltip then GameTooltip:Hide() end
        end)
        tb:SetScript("OnClick", function()
            if ns.OpenPage then
                pcall(ns.OpenPage, "stat")
            elseif ns.ToggleMain then
                pcall(ns.ToggleMain, "stat")
            end
        end)
        tb:Hide()
        p.thrBars[i] = tb
    end

    -- 底栏（22px，锚定在面板底部以便阈值区 1/2 行动态伸缩）
    p.divFoot = p:CreateTexture(nil, "ARTWORK")
    p.divFoot:SetPoint("BOTTOMLEFT", 10, FOOT_H + 1); p.divFoot:SetPoint("BOTTOMRIGHT", -10, FOOT_H + 1); p.divFoot:SetHeight(1)
    p.divFoot:SetColorTexture(0.58, 0.66, 0.78, 0.12)

    p.footIc = p:CreateTexture(nil, "OVERLAY"); p.footIc:SetSize(11, 11); p.footIc:SetPoint("BOTTOMLEFT", 10, 5); p.footIc:SetTexture(IC_SPYGLASS)
    if p.footIc.SetTexCoord then p.footIc:SetTexCoord(0.08, 0.92, 0.08, 0.92) end
    p.footL = p:CreateFontString(nil, "OVERLAY"); p.footL:SetFont(FONT, 10, "")
    p.footL:SetPoint("LEFT", p.footIc, "RIGHT", 4, 0); p.footL:SetTextColor(0.52, 0.59, 0.70)

    p.footR = p:CreateFontString(nil, "OVERLAY"); p.footR:SetFont(FONT, 10, "")
    p.footR:SetPoint("BOTTOMRIGHT", -10, 5); p.footR:SetTextColor(0.60, 0.68, 0.80)
    p.footR:SetText(L("悬停右侧出框 · 点击锁定交互", "Hover: side card · Click: pin"))

    p:SetScript("OnShow", function()
        if syncToggle then syncToggle(kind) end
    end)
    p:SetScript("OnHide", function(self)
        if detailPop and rawget(detailPop, "ownerPanel") == self then detailPop:Hide() end
        if syncToggle then syncToggle(kind) end
    end)

    panels[kind] = p
    return p
end

local function anchorPanel(p, host)
    local xOff = 4
    if host and host.GetRight then
        local hr = host:GetRight() or 0
        for _, gname in ipairs({ "InspectFrame", "PaperDollFrame" }) do
            local gf = _G[gname]
            if gf and gf.GetChildren then
                for _, ch in ipairs({ gf:GetChildren() }) do
                    if ch ~= p and ch.IsShown and ch:IsShown() and ch.GetLeft and ch.GetRight then
                        local cl, cr = ch:GetLeft(), ch:GetRight()
                        if cl and cr and cl >= hr - 8 and cr > hr + 40 and (cr - cl) >= 120 and (cr - cl) <= 360 then
                            local need = (cr - hr) + 6
                            if need > xOff then xOff = need end
                        end
                    end
                end
            end
        end
    end
    p:ClearAllPoints()
    p:SetPoint("TOPLEFT", host, "TOPRIGHT", xOff, 0)
end

function GS.Render(p, d)
    if not (p and d) then return end
    p.scan = d
    local cr = CLASS_RGB[d.tok or ""] or { 0.35, 0.78, 0.95 }
    local chex = string.format("%02x%02x%02x", math.floor(cr[1] * 255), math.floor(cr[2] * 255), math.floor(cr[3] * 255))

    -- 顶部职业辉光 + 头像
    p.accentLine:SetColorTexture(cr[1], cr[2], cr[3], 0.92)
    setGradV(p.accentGlow, cr[1], cr[2], cr[3], 0.14, 0.043, 0.055, 0.086, 0.0)
    for _, t in ipairs(p.portBd) do t:SetColorTexture(cr[1], cr[2], cr[3], 0.65) end
    local okPort = SetPortraitTexture and pcall(SetPortraitTexture, p.portTex, d.unit)
    if not okPort then p.portTex:SetTexture(CLASS_ICON[d.tok or ""] or IC_SPYGLASS) end
    p.lvTx:SetText(tostring(d.lv))
    p.title:SetText("|cff" .. chex .. d.name .. "|r")

    -- 专精按钮（带 15x15 真实专精技能图标；用 ARKai_T 确认有字形的 ▼，避免小三角缺字形变方块）
    p.specBtn.ic:SetTexture((d.spec and d.spec.icon) or CLASS_ICON[d.tok or ""] or IC_SPYGLASS)
    p.specBtn.tx:SetText((d.spec and d.spec.zh or L("专精", "Spec")) .. (d.specGuess and "?" or "") .. " |cff94a3b8▼|r")

    -- 套装胶囊（精确 X/Y）
    if d.sets and d.sets[1] then
        local st = d.sets[1]
        local cnt = st.total and (st.count .. "/" .. st.total) or (st.count .. L("件", "pc"))
        p.setText:SetText("|cff4ade80" .. st.name .. " " .. cnt .. "|r")
        p.setBg:SetColorTexture(0.06, 0.18, 0.13, 0.88)
        p.setChip:Show()
    else
        p.setChip:Hide()
    end

    -- 渐变进度条 + 百分比 + 装等
    local pct = math.max(0, math.min(100, d.readyPct or 0))
    p.barFill:SetWidth(math.max(2, math.floor(164 * pct / 100)))
    if pct >= 80 then
        setGradH(p.barFill, 0.85, 0.58, 0.12, 0.98, 0.98, 0.82, 0.28, 0.98)
    elseif pct >= 50 then
        setGradH(p.barFill, 0.12, 0.66, 0.45, 0.98, 0.29, 0.88, 0.52, 0.98)
    else
        setGradH(p.barFill, 0.12, 0.46, 0.86, 0.98, 0.22, 0.74, 0.97, 0.98)
    end
    p.pctText:SetText((d.is60 and L("BiS ", "BiS ") or L("评分 ", "Score ")) .. pct .. "%")
    p.ilvlText:SetText(string.format(L("装等 %.1f", "iLvl %.1f"), d.avgIlvl or 0))

    -- 图标化微 KPI 汇总（用 |T...|t 内嵌 11x11 原生图标，紧凑利落）
    local parts = {}
    if d.is60 then
        parts[#parts + 1] = string.format("|T%s:11:11|t |cff4ade80#1 %d|r · |cfffbbf24前5 %d/%d|r", IC_OK, d.bisDone, d.top5Done, d.slotDenom)
    else
        parts[#parts + 1] = string.format("|T%s:11:11|t |cff4ade80推荐 %d/%d|r", IC_OK, d.bisDone, d.slotDenom)
    end
    if d.enchNeed > 0 then
        local ec = d.enchMiss > 0 and "|cfffb7185" or (d.is60 and d.enchBis == d.enchNeed and "|cffc084fc" or "|cff2dd4bf")
        local bisTag = (d.is60 and (d.enchBis or 0) > 0) and string.format(" |cffc084fc(BiS %d)|r", d.enchBis) or ""
        parts[#parts + 1] = string.format("|T%s:11:11:0:0:64:64:5:59:5:59|t %s%d/%d|r%s", IC_ENCH, ec, d.enchOk, d.enchNeed, bisTag)
    end
    if d.duraAvg then
        local dc = d.duraLo and d.duraLo < 20 and "|cfffb7185" or (d.duraLo and d.duraLo < 50 and "|cfffbbf24" or "|cffcbd5e1")
        parts[#parts + 1] = string.format("|T%s:11:11:0:0:64:64:5:59:5:59|t %s%d%%|r", IC_DURA, dc, d.duraAvg)
    end
    p.kpiText:SetText(table.concat(parts, "   "))

    if p.onlyGap then
        p.gapBtn.bg:SetColorTexture(0.28, 0.16, 0.08, 0.95)
        p.gapBtn.tx:SetTextColor(0.99, 0.78, 0.35)
    else
        p.gapBtn.bg:SetColorTexture(0.10, 0.13, 0.20, 0.92)
        p.gapBtn.tx:SetTextColor(0.76, 0.82, 0.92)
    end

    -- 17 行渲染
    for i, r in ipairs(d.rows) do
        local row = p.rows[i]
        row.data = r
        row.slotTx:SetText(r.label)
        local isGap = (r.state == "upgrade" or r.state == "empty" or r.enchState == "miss")
        row:SetAlpha((p.onlyGap and not isGap) and 0.26 or 1)

        -- 左状态条 + 染色体系（BiS #1 整条流光金铺满 + 淡金微边 + 亮金部位字；其余克制左侧短晕染）
        if r.state == "bis" then
            row.bar:SetColorTexture(0.98, 0.80, 0.22, 1.00)
            row.wash:SetWidth(PW - 20)
            setGradH(row.wash, 0.96, 0.75, 0.18, 0.20, 0.96, 0.75, 0.18, 0.05)
            row.bisEdgeT:Show(); row.bisEdgeB:Show()
            row.slotTx:SetTextColor(0.99, 0.88, 0.48)
        elseif r.state == "top5" then
            row.bar:SetColorTexture(0.29, 0.87, 0.50, 0.92)
            row.wash:SetWidth(68)
            setGradH(row.wash, 0.29, 0.87, 0.50, 0.11, 0.29, 0.87, 0.50, 0)
            row.bisEdgeT:Hide(); row.bisEdgeB:Hide()
            row.slotTx:SetTextColor(0.64, 0.74, 0.82)
        elseif r.state == "upgrade" then
            row.bar:SetColorTexture(0.22, 0.74, 0.97, 0.92)
            row.wash:SetWidth(58)
            setGradH(row.wash, 0.22, 0.74, 0.97, 0.11, 0.22, 0.74, 0.97, 0)
            row.bisEdgeT:Hide(); row.bisEdgeB:Hide()
            row.slotTx:SetTextColor(0.58, 0.65, 0.76)
        elseif r.state == "skip" then
            row.bar:SetColorTexture(0.22, 0.26, 0.34, 0.30)
            row.wash:SetWidth(1); row.wash:SetColorTexture(0, 0, 0, 0)
            row.bisEdgeT:Hide(); row.bisEdgeB:Hide()
            row.slotTx:SetTextColor(0.45, 0.50, 0.60)
        else
            row.bar:SetColorTexture(0.32, 0.38, 0.48, 0.55)
            row.wash:SetWidth(1); row.wash:SetColorTexture(0, 0, 0, 0)
            row.bisEdgeT:Hide(); row.bisEdgeB:Hide()
            row.slotTx:SetTextColor(0.52, 0.58, 0.68)
        end

        local w = r.worn
        if w and w.id then
            local qc = Q_RGB[w.q] or Q_RGB[1]
            row.icBg:SetColorTexture(qc[1], qc[2], qc[3], 0.78)
            row.ic:SetTexture(w.icon or "Interface\\Icons\\INV_Misc_QuestionMark")
            row.ic:Show()
            row.ilvlTx:SetText(w.ilvl > 0 and tostring(w.ilvl) or "")
            row.ilvlTx:SetTextColor(qc[1], qc[2], qc[3])
            row.nameTx:SetText(w.name or ("#" .. w.id))
            row.nameTx:SetTextColor(qc[1], qc[2], qc[3])
        else
            row.icBg:SetColorTexture(0.12, 0.15, 0.22, 0.70)
            row.ic:Hide()
            row.ilvlTx:SetText("")
            row.nameTx:SetText(r.offSkipped and L("双手占用", "2H occupied") or L("空", "Empty"))
            row.nameTx:SetTextColor(0.42, 0.48, 0.58)
        end

        -- 独立附魔微胶囊染色（与装备流光金形成金×紫皇家配色区分，0.1秒同时识别双毕业！）
        local function setPillStyle(bgR, bgG, bgB, bgA, bdR, bdG, bdB, bdA)
            row.enchBg:SetColorTexture(bgR, bgG, bgB, bgA)
            for _, t in ipairs(row.enchBd) do t:SetColorTexture(bdR, bdG, bdB, bdA) end
        end
        if r.enchState == "bis" then
            -- FM BiS #1：秘法紫晶胶囊 + 发光紫附魔图标 + "1"
            setPillStyle(0.20, 0.08, 0.36, 0.94, 0.76, 0.52, 1.00, 0.88)
            row.enchIc:SetTexture(IC_ENCH)
            if row.enchIc.SetTexCoord then row.enchIc:SetTexCoord(0.08, 0.92, 0.08, 0.92) end
            row.enchIc:SetVertexColor(0.92, 0.76, 1.00)
            row.enchTx:SetText("1"); row.enchTx:SetTextColor(0.90, 0.74, 1.00)
            row.enchPill:Show()
        elseif r.enchState == "top" then
            -- FM 热门前3（非#1）或练级已附：翡翠青胶囊 + 绿勾
            setPillStyle(0.05, 0.20, 0.18, 0.90, 0.18, 0.84, 0.74, 0.65)
            row.enchIc:SetTexture(IC_OK)
            if row.enchIc.SetTexCoord then row.enchIc:SetTexCoord(0, 1, 0, 1) end
            row.enchIc:SetVertexColor(0.24, 0.92, 0.80)
            row.enchTx:SetText(r.enchRank and tostring(r.enchRank) or ""); row.enchTx:SetTextColor(0.45, 0.95, 0.86)
            row.enchPill:Show()
        elseif r.enchState == "ok" then
            -- 已附但非海山前3：暗琥珀胶囊 + 柔金图标
            setPillStyle(0.22, 0.15, 0.05, 0.88, 0.92, 0.65, 0.18, 0.60)
            row.enchIc:SetTexture(IC_ENCH)
            if row.enchIc.SetTexCoord then row.enchIc:SetTexCoord(0.08, 0.92, 0.08, 0.92) end
            row.enchIc:SetVertexColor(0.96, 0.76, 0.30)
            row.enchTx:SetText("-"); row.enchTx:SetTextColor(0.95, 0.76, 0.32)
            row.enchPill:Show()
        elseif r.enchState == "miss" then
            -- 缺附魔：绯红预警胶囊 + 感叹号图标
            setPillStyle(0.26, 0.06, 0.10, 0.92, 0.98, 0.42, 0.50, 0.78)
            row.enchIc:SetTexture(IC_ALERT)
            if row.enchIc.SetTexCoord then row.enchIc:SetTexCoord(0, 1, 0, 1) end
            row.enchIc:SetVertexColor(1.00, 0.52, 0.45)
            row.enchTx:SetText(L("缺", "!")); row.enchTx:SetTextColor(1.00, 0.52, 0.58)
            row.enchPill:Show()
        else
            row.enchPill:Hide()
        end

        -- 右侧排名 / 概率 / 实时评分（BiS #1 尊金星标 + 亮金字；前2-5 翠绿；可提升冰蓝）
        if r.state == "skip" then
            row.badgeTx:SetText(""); row.badgeTx:SetTextColor(0.45, 0.50, 0.60)
        elseif d.is60 then
            if r.rank then
                local pt = r.pct and (tostring(r.pct) .. "%") or ""
                if r.state == "bis" then
                    row.badgeTx:SetText(string.format("|T%s:10:10|t |cfffde047#%d %s|r", IC_STAR, r.rank, pt))
                else
                    row.badgeTx:SetText("|cff4ade80#" .. r.rank .. " " .. pt .. "|r")
                end
            elseif w and w.id then
                row.badgeTx:SetText("|cff38bdf8" .. L("可提升", "Upgrade") .. "|r")
            else
                row.badgeTx:SetText("")
            end
        else
            if r.state == "bis" then
                row.badgeTx:SetText(string.format("|T%s:10:10|t |cfffde047%s|r", IC_STAR, L("推荐", "BiS")))
            elseif r.score then
                row.badgeTx:SetText(string.format("|cffe2e8f0%.1f|r", r.score))
            elseif w and w.id then
                row.badgeTx:SetText("|cff64748b0.0|r")
            else
                row.badgeTx:SetText("")
            end
        end
    end

    -- 专精阈值要求条渲染 + 面板动态高度适配
    local thrs = d.thresholds or {}
    local thrN = math.min(2, #thrs)
    local thrH = thrN > 0 and (thrN * THR_ROW_H + (thrN - 1) * THR_GAP + THR_PAD * 2) or 0
    if p.thrWrap then
        if thrN > 0 then
            p.thrWrap:SetHeight(thrH)
            p.thrWrap:Show()
        else
            p.thrWrap:Hide()
        end
        for i = 1, 2 do
            local tb = p.thrBars[i]
            local t = thrs[i]
            if tb and t then
                tb.thr = t
                tb.lbl:SetText(t.label)
                local cap = (t.cap and t.cap > 0) and t.cap or 1
                local cur = t.cur or 0
                local ratio = cur / cap
                local frac = math.max(0, math.min(1, ratio / 1.25))
                local maxFillW = math.max(1, (tb._trackW or 174) - 2)
                if cur <= 0 then
                    tb.fill:Hide()
                else
                    tb.fill:SetWidth(math.max(2, math.floor(maxFillW * frac + 0.5)))
                    tb.fill:Show()
                end
                local tol = t.isPct and 0.05 or 0.5
                local met = (cur >= cap - tol)
                local over = met and t.hardCap and ((cur - cap) >= 1.5)
                if over then
                    setGradH(tb.fill, 0.16, 0.72, 0.48, 0.98, 0.98, 0.76, 0.24, 0.98)
                    tb.val:SetText(string.format("|cff4ade80%s|r|cff64748b/%s|r", thrCurFmt(cur, t.isPct), thrFmt(cap, t.isPct)))
                elseif met then
                    setGradH(tb.fill, 0.12, 0.68, 0.45, 0.98, 0.29, 0.88, 0.54, 0.98)
                    tb.val:SetText(string.format("|cff4ade80%s|r|cff64748b/%s|r", thrCurFmt(cur, t.isPct), thrFmt(cap, t.isPct)))
                elseif ratio >= 0.75 then
                    setGradH(tb.fill, 0.88, 0.54, 0.12, 0.98, 0.98, 0.78, 0.26, 0.98)
                    tb.val:SetText(string.format("|cfffbbf24%s|r|cff64748b/%s|r", thrCurFmt(cur, t.isPct), thrFmt(cap, t.isPct)))
                else
                    setGradH(tb.fill, 0.86, 0.28, 0.36, 0.98, 0.96, 0.54, 0.22, 0.98)
                    tb.val:SetText(string.format("|cfffb7185%s|r|cff64748b/%s|r", thrCurFmt(cur, t.isPct), thrFmt(cap, t.isPct)))
                end
                tb:Show()
            elseif tb then
                tb.thr = nil
                tb:Hide()
            end
        end
        local totalH = HEAD_H + HERO_H + (#SLOTS * ROW_H) + (thrH > 0 and (thrH + 6) or 0) + FOOT_H + 16
        p:SetHeight(totalH)
    end

    if d.is60 then
        p.footL:SetText(string.format(L("海山总BOSS前20实测 · 样本 %d", "Hyjal Top 20 Boss DPS · n=%d"), d.sampleN or 20))
    else
        p.footL:SetText(L("GI 专精权重实时评分", "GI Spec-Weighted Score"))
    end
end

syncToggle = function(kind, hover)
    local b = toggles[kind]
    if not b then return end
    local p = panels[kind]
    local on = (p and p.IsShown and p:IsShown()) and true or false
    if on then
        if hover then
            b.bg:SetColorTexture(0.08, 0.21, 0.17, 0.96)
            for _, t in ipairs(b.bd) do t:SetColorTexture(0.32, 0.92, 0.70, 0.72) end
        else
            b.bg:SetColorTexture(0.05, 0.14, 0.12, 0.92)
            for _, t in ipairs(b.bd) do t:SetColorTexture(0.22, 0.80, 0.62, 0.46) end
        end
        b.sheen:SetColorTexture(0.45, 0.96, 0.78, 0.12)
        b.ind:SetWidth(24); b.ind:SetColorTexture(0.29, 0.87, 0.50, 0.95)
        b.tx:SetTextColor(0.94, 0.98, 0.96)
    else
        if hover then
            b.bg:SetColorTexture(0.13, 0.16, 0.22, 0.96)
            for _, t in ipairs(b.bd) do t:SetColorTexture(0.68, 0.76, 0.90, 0.48) end
        else
            b.bg:SetColorTexture(0.075, 0.085, 0.11, 0.88)
            for _, t in ipairs(b.bd) do t:SetColorTexture(0.48, 0.54, 0.64, 0.24) end
        end
        b.sheen:SetColorTexture(1, 1, 1, 0.06)
        b.ind:SetWidth(18); b.ind:SetColorTexture(0.48, 0.54, 0.64, 0.30)
        b.tx:SetTextColor(0.78, 0.83, 0.90)
    end
end

local function ensureToggle(kind, host)
    if toggles[kind] or not host then return toggles[kind] end
    if InCombatLockdown and InCombatLockdown() then return nil end
    local b = CreateFrame("Button", nil, host)
    b:SetSize(58, 18)
    b.bg = b:CreateTexture(nil, "BACKGROUND"); b.bg:SetAllPoints()
    b.bd = border1px(b, 0.48, 0.54, 0.64, 0.24)
    -- 顶部 1px 柔和玻璃高光 + 底部居中对称状态指示条（展开亮翠绿 / 收起暗冷灰）
    b.sheen = b:CreateTexture(nil, "ARTWORK")
    b.sheen:SetPoint("TOPLEFT", 1, -1); b.sheen:SetPoint("TOPRIGHT", -1, -1); b.sheen:SetHeight(1)
    b.ind = b:CreateTexture(nil, "OVERLAY")
    b.ind:SetPoint("BOTTOM", 0, 1); b.ind:SetSize(18, 2)
    -- 图标 + 文字单段居中渲染，左右留白与垂直基线 100% 严格对称
    b.tx = b:CreateFontString(nil, "OVERLAY"); b.tx:SetFont(FONT, 11, "")
    b.tx:SetPoint("CENTER", 0, 1)
    b.tx:SetText(string.format("|T%s:11:11:0:0:64:64:6:58:6:58|t %s", IC_SPYGLASS, L("洞察", "GI")))
    b:SetScript("OnEnter", function(self)
        syncToggle(kind, true)
        if GameTooltip then
            GameTooltip:SetOwner(self, "ANCHOR_TOP")
            local p = panels[kind]
            local on = p and p.IsShown and p:IsShown()
            GameTooltip:AddLine(L("GearInsight 装备洞察", "GearInsight Gear Side"), 0.29, 0.87, 0.50)
            GameTooltip:AddLine(on and L("点击收起右侧洞察面板", "Click to collapse side panel") or L("点击展开右侧洞察面板", "Click to expand side panel"), 0.85, 0.90, 0.96)
            GameTooltip:Show()
        end
    end)
    b:SetScript("OnLeave", function()
        syncToggle(kind, false)
        if GameTooltip then GameTooltip:Hide() end
    end)
    b:SetScript("OnClick", function()
        local p = panels[kind]
        if p and p:IsShown() then
            p.userClosed = true
            p:Hide()
        else
            if not GS.Enabled() then GS.SetEnabled(true) end
            if p then p.userClosed = false end
            GS.UpdatePanel(kind, true)
        end
        syncToggle(kind, true)
    end)
    -- 紧贴宿主关闭按钮左侧并与其严格垂直居中对齐（兼容 ElvUI / 露露 / 暴雪原生皮肤）
    local closeBtn = rawget(host, "CloseButton") or (kind == "player" and _G.CharacterFrameCloseButton or _G.InspectFrameCloseButton)
    if type(closeBtn) == "table" and closeBtn.GetPoint then
        local cw = (closeBtn.GetWidth and closeBtn:GetWidth()) or 20
        b:SetPoint("RIGHT", closeBtn, "LEFT", cw >= 28 and -1 or -6, 0)
    else
        b:SetPoint("TOPRIGHT", host, "TOPRIGHT", -30, -3)
    end
    b:SetFrameLevel((host.GetFrameLevel and host:GetFrameLevel() or 1) + 12)
    toggles[kind] = b
    syncToggle(kind, false)
    return b
end

function GS.UpdatePanel(kind, forceShow)
    local host = (kind == "player") and (_G.CharacterFrame or _G.PaperDollFrame) or _G.InspectFrame
    if not (host and host.IsShown and host:IsShown()) then return end
    if kind == "player" and _G.PaperDollFrame and _G.PaperDollFrame.IsShown and not _G.PaperDollFrame:IsShown() then
        if panels.player then panels.player:Hide() end
        return
    end
    ensureToggle(kind, host)
    if not GS.Enabled() and not forceShow then
        if panels[kind] then panels[kind]:Hide() end
        return
    end
    local p = panels[kind] or buildPanel(kind, host)
    if not p then return end
    if p.userClosed == true and not forceShow then p:Hide(); return end
    local unit = (kind == "player") and "player" or (host.unit and clean(host.unit) or "target")
    if kind == "inspect" and rawget(p, "lastUnit") ~= unit then
        rawset(p, "specOverride", nil)
        rawset(p, "lastUnit", unit)
    end
    local data = GS.Scan(unit, rawget(p, "specOverride"))
    if not data then p:Hide(); return end
    anchorPanel(p, host)
    GS.Render(p, data)
    p:Show()
    syncToggle(kind, false)
end

function GS.RefreshAll()
    GS.UpdatePanel("player")
    GS.UpdatePanel("inspect")
end

local hooked = {}
function GS.HookFrames()
    local pf = _G.PaperDollFrame
    if pf and not hooked.paper then
        hooked.paper = true
        pf:HookScript("OnShow", function() GS.UpdatePanel("player") end)
        pf:HookScript("OnHide", function()
            if panels.player then panels.player:Hide() end
            if specMenu then specMenu:Hide() end
            if detailPop and rawget(detailPop, "ownerPanel") == panels.player then detailPop:Hide() end
        end)
    end
    local inf = _G.InspectFrame
    if inf and not hooked.inspect then
        hooked.inspect = true
        inf:HookScript("OnShow", function() GS.UpdatePanel("inspect") end)
        inf:HookScript("OnHide", function()
            if panels.inspect then panels.inspect:Hide() end
            if specMenu then specMenu:Hide() end
            if detailPop and rawget(detailPop, "ownerPanel") == panels.inspect then detailPop:Hide() end
        end)
    end
end

local ev = CreateFrame("Frame")
for _, e in ipairs({ "PLAYER_EQUIPMENT_CHANGED", "INSPECT_READY", "UPDATE_INVENTORY_DURABILITY", "CHARACTER_POINTS_CHANGED", "COMBAT_RATING_UPDATE", "PLAYER_TALENT_UPDATE" }) do
    if not (C_EventUtils and C_EventUtils.IsEventValid) or C_EventUtils.IsEventValid(e) then
        pcall(ev.RegisterEvent, ev, e)
    end
end
ev:SetScript("OnEvent", function(_, event)
    GS.HookFrames()
    if event == "INSPECT_READY" then
        GS.UpdatePanel("inspect")
    elseif event == "COMBAT_RATING_UPDATE" or event == "PLAYER_TALENT_UPDATE" then
        if panels.player and panels.player:IsShown() then GS.UpdatePanel("player") end
    else
        GS.UpdatePanel("player")
    end
end)

if ns.RegisterSlash then
    ns.RegisterSlash("side", function(arg)
        arg = (arg or ""):lower():gsub("^%s+", ""):gsub("%s+$", "")
        if arg == "off" or arg == "关" then
            GS.SetEnabled(false)
            if ns.Print then ns.Print(L("GI 装备洞察侧边栏已关闭（/gi side on 重新打开）", "GI Gear Side panel disabled")) end
        elseif arg == "on" or arg == "开" then
            if panels.player then panels.player.userClosed = false end
            if panels.inspect then panels.inspect.userClosed = false end
            GS.SetEnabled(true)
            if ns.Print then ns.Print(L("GI 装备洞察侧边栏已开启", "GI Gear Side panel enabled")) end
        else
            GS.SetEnabled(not GS.Enabled())
        end
    end)
end

GS.HookFrames()
GS.RefreshAll()
