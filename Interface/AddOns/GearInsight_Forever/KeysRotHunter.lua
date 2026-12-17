-- 键位手法 · GI 基础手法 · 猎人（12-16，HOLD；规则表格式同 KeysRotData.lua / KeysRotPaladin.lua，引擎 KeysRot.lua 不分职业）
-- 用户 12-16「然后射击猎和兽王猎手法也做」。定规则：WCL《无限》新团本（海加尔峰 / 深穴）排行日志为准（红线 feedback-rotation-follow-wcl-logs），攻略只当线索。
-- WCL 样本：团本排行每首领前 8 名、跨首领去重（排行抓取 12-15；奥妮克希亚不算）—— 射击 44 场 / 18 个首领，兽王 44 场 / 18 个首领。
--   每场取 Casts / Buffs / 施法事件 / DamageDone（含宠物子项）；脚本在 scratchpad hunter_wcl.py / hunter_agg.py / hunter_timing.py / hunter_dmg.py（没进仓库）。
--   数字和推导都写在下面每条规则的注释里（知识库记忆 project/forever-rot-hunter-1216.md 有同一份摘要）。
-- 技能名 = ns.Data.keys 里的中文名（《无限》客户端 DB2 官方名；KeysRot 按名字对到你学会的最高一级，冷却也按名字查）。
-- 生存：暂时不做（[3] = false：手法页写「生存还没做」，不退回升级期规则）。
-- 只有猎人加载这张表（红线 feedback-class-specific-load-only-for-class）。
local _, ns = ...; ns = _G.GearInsightForever or ns
if not ns or select(2, UnitClass("player")) ~= "HUNTER" then return end
ns.KeysRotData = ns.KeysRotData or {}

-- 两系共用的持续轴：守护（联动 _ClassHunter 守护提醒的读法）/ 强击光环（联动强击光环提醒；没点天赋不显示）/ 宠物 / 毒蛇钉刺（施法记账 15 秒）
local function maint(pet)
    return { { kind = "aspect" }, { kind = "trueshot" }, { kind = "pet", mode = pet }, { kind = "dot", cast = "毒蛇钉刺" }, { kind = "flare" }, { kind = "trap" } }   -- 12-16 加照明弹 / 陷阱计时
end
-- 毒蛇钉刺覆盖：WCL 没给减益表（hostility 查询空），按施法间隔记账估：射击 89.0% / 兽王 88.7%（每次最多算 15 秒）
local COVER = { { cast = "毒蛇钉刺", dur = 15, bench = 89 } }

ns.KeysRotData.Hunter = {
    -- ========== 射击（第 2 系）==========
    -- WCL 44 场：奥术射击 9.9 / 分（间隔 5.3 秒，强化奥术射击后冷却 4.5）、瞄准射击 4.4（间隔 9.0）、毒蛇钉刺 4.2（间隔 14.9）、
    --   狙击 2.3（44/44 场，间隔 22，开场第 8 秒前后）、多重射击 3.9（只 28/44 场，纯单体首领一次不放）、急速射击 44/44 场开场第 6 秒 + 转好就开；
    --   每次施放伤害：多重 1810 / 毒蛇 1662 / 狙击 1612 / 瞄准 1344 / 奥术 693；28/44 场独来独往（不带宠物）；空转中位 46.2%（不含自动射击）。
    --   读条 / 瞬发技能距上次自动射击的时间呈均匀分布（中位 1.1 秒 ≈ 半个射击间隔）→ 前排不卡自动射击节奏，转好就按。
    [2] = { v = 1, src = "hand", ver = "0.1", name = { "射击", "Marksmanship" }, autoshot = true,
        maint = maint("opt"),
        -- 触发（头像上方 + 触发轴）：快速射击（致命守护）/ 疾速杀戮（下一发 +20%）/ 急速射击 / 狙击（射程）
        procs = { 6150, 415407, 3045, 1310786 },
        cds = { "急速射击", "狙击", "瞄准射击", "多重射击", "奥术射击" },
        reviewCd = { "狙击", "瞄准射击", "奥术射击", "急速射击" },
        cover = COVER,
        bench = { n = 44, src = { "WCL 无限团本排行前 8 名去重 44 场（排行 12-15）", "WCL Forever raid top-8, 44 logs (ranks of Dec 15)" },
            idle = 46.2, cpm = { ["奥术射击"] = 9.9, ["瞄准射击"] = 4.4, ["毒蛇钉刺"] = 4.2, ["狙击"] = 2.3, ["急速射击"] = 0.4 } },
        rules = {
            -- M1 急速射击：44/44 场，首次中位第 5.9 秒、之后间隔 189 秒（疾速杀戮减 2 分钟）→ 开场两三个技能后开，转好就开
            { id = "M1", cast = "急速射击", when = { "opt:hburst", "combat", "!fight<5", "ready" },
              why = { "急速射击转好就开（前排开场第 6 秒前后开）", "Rapid Fire on cooldown (top logs open with it ~6s in)" },
              src = { "WCL 44/44 场，间隔 189 秒", "WCL 44/44 logs, every 189s" } },
            -- M2 毒蛇钉刺：间隔 14.9 秒（持续 15 秒）、开场第 2.6 秒先挂上、伤害占比 13%
            { id = "M2", cast = "毒蛇钉刺", when = { "ready", "dot<1.5" }, dur = 15,
              why = { "毒蛇钉刺快掉了 / 没挂：补上（前排覆盖约 89%）", "Serpent Sting missing / about to drop (~89% uptime in top logs)" },
              src = { "WCL 4.2 次/分、间隔 14.9 秒、占伤害 13%", "WCL 4.2/min, every 14.9s, 13% of damage" } },
            -- M3 乱射：18/44 场（都是多目标首领），每次 8798 伤害、占 13%（在用的那些场）；目标数按姓名板数
            { id = "M3", cast = "乱射", when = { "opt:haoe", "ready", "targets>=3" },
              why = { "三个以上敌人：乱射", "3+ enemies: Volley" },
              src = { "WCL 18/44 场（多目标首领），每次 8798 伤害", "WCL 18/44 logs (multi-target bosses), 8798 per cast" } },
            -- M4 多重射击：每次伤害最高（1810），但纯单体首领（WCL 名 Amethrax / Anara Chillwind / Ancient of Decay / Tracker Stillwind / Chillhowl）一次不放 → 两个以上目标才推
            { id = "M4", cast = "多重射击", when = { "ready", "targets>=2" },
              why = { "两个以上敌人：多重射击转好就打", "2+ enemies: Multi-Shot on cooldown" },
              src = { "WCL 28/44 场，单体首领 0 次；每次 1810 伤害", "WCL 28/44 logs, never on single-target bosses; 1810 per cast" } },
            -- M5 狙击：44/44 场，2.3 / 分，每次 1612 伤害（2.7 秒读条）
            { id = "M5", cast = "狙击", when = { "ready" },
              why = { "狙击转好就打（前排开场第 8 秒前后第一发）", "Sniper Shot on cooldown" },
              src = { "WCL 44/44 场、2.3 次/分、每次 1612 伤害", "WCL 44/44 logs, 2.3/min, 1612 per cast" } },
            -- M6 瞄准射击：4.4 / 分、间隔 9.0 秒、每次 1344 伤害
            { id = "M6", cast = "瞄准射击", when = { "ready" },
              why = { "瞄准射击转好就打", "Aimed Shot on cooldown" },
              src = { "WCL 4.4 次/分、每次 1344 伤害", "WCL 4.4/min, 1344 per cast" } },
            -- M7 奥术射击：9.9 / 分、间隔 5.3 秒（冷却 4.5 → 几乎转好就按）、瞬发填空
            { id = "M7", cast = "奥术射击", when = { "ready" },
              why = { "奥术射击转好就打（瞬发填空，前排几乎转好就按）", "Arcane Shot on cooldown (instant filler)" },
              src = { "WCL 9.9 次/分、间隔 5.3 秒", "WCL 9.9/min, every 5.3s" } },
            -- M8 猎人印记：39/44 场战斗中补过（多数开怪前就挂了，首次补在第 84 秒前后 ≈ 2 分钟到期）；团里别的猎人挂了也行 → 设置能关
            { id = "M8", cast = "猎人印记", when = { "opt:hmark", "ready", "dot<1" }, dur = 120,
              why = { "猎人印记没挂 / 快到期：补上（别的猎人挂了可以不补）", "Hunter's Mark missing / expiring (skip if another hunter has it up)" },
              src = { "WCL 39/44 场战斗中补过", "WCL refreshed in 39/44 logs" } },
        } },

    -- ========== 野兽控制（第 1 系）==========
    -- WCL 44 场：召唤雄鹰 5.8 / 分（43/44 场，间隔 8.0，和奥术射击共享冷却 → 奥术只剩 2.3 / 分）、瞄准射击 5.5（间隔 8.0）、毒蛇钉刺 3.8（间隔 15.6）、
    --   狂野怒火 43/44 场开场第 6.1 秒 + 间隔 122.5（转好就开）、急速射击 44/44 场、胁迫只 10/44 场；宠物 44/44 场都在、宠物伤害占 26.3%（爪击 29.7 次/分，宠物自己放）；
    --   治疗宠物前排几乎不放；开场：瞄准射击 → 毒蛇钉刺 → 召唤雄鹰 → 狂野怒火 / 急速射击；空转中位 52.5%（不含自动射击）。
    [1] = { v = 1, src = "hand", ver = "0.1", name = { "野兽控制", "Beast Mastery" }, autoshot = true,
        maint = maint("need"),
        procs = { 6150, 415407, 3045 },
        cds = { "狂野怒火", "急速射击", "瞄准射击", "召唤雄鹰", "多重射击" },
        reviewCd = { "瞄准射击", "召唤雄鹰", "狂野怒火", "急速射击" },
        cover = COVER,
        bench = { n = 44, src = { "WCL 无限团本排行前 8 名去重 44 场（排行 12-15）", "WCL Forever raid top-8, 44 logs (ranks of Dec 15)" },
            idle = 52.5, cpm = { ["召唤雄鹰"] = 5.8, ["瞄准射击"] = 5.5, ["毒蛇钉刺"] = 3.8, ["狂野怒火"] = 0.6, ["急速射击"] = 0.4 } },
        rules = {
            -- B0 宠物没出来：召唤宠物（死了按不了就复活宠物）—— 宠物伤害占 26%，44/44 场都在
            { id = "B0", cast = "召唤宠物", when = { "pet:none", "ready" },
              why = { "宠物没在身边：召唤宠物（宠物占兽王伤害约 26%；死了用复活宠物）", "No pet: Call Pet (~26% of BM damage; Revive Pet if dead)" },
              src = { "WCL 44/44 场都带宠物、宠物伤害 26.3%", "WCL pet in 44/44 logs, 26.3% of damage" } },
            { id = "B0b", cast = "复活宠物", when = { "pet:none", "ready" },
              why = { "宠物死了：复活宠物", "Pet is dead: Revive Pet" }, src = { "同上", "Same as above" } },
            -- B1 狂野怒火：43/44 场，首次第 6.1 秒，间隔 122.5 秒（冷却 2 分钟 = 转好就开）
            { id = "B1", cast = "狂野怒火", when = { "opt:hburst", "combat", "!fight<5", "!pet:none", "ready" },
              why = { "狂野怒火转好就开（前排开场第 6 秒前后开，之后每 2 分钟）", "Bestial Wrath on cooldown (top logs ~6s in, then every 2 min)" },
              src = { "WCL 43/44 场、间隔 122.5 秒", "WCL 43/44 logs, every 122.5s" } },
            { id = "B2", cast = "急速射击", when = { "opt:hburst", "combat", "!fight<5", "ready" },
              why = { "急速射击转好就开（和狂野怒火一起开）", "Rapid Fire on cooldown (with Bestial Wrath)" },
              src = { "WCL 44/44 场", "WCL 44/44 logs" } },
            -- B3 毒蛇钉刺：3.8 / 分、间隔 15.6、开场第 2.4 秒挂上、占伤害 11.8%
            { id = "B3", cast = "毒蛇钉刺", when = { "ready", "dot<1.5" }, dur = 15,
              why = { "毒蛇钉刺快掉了 / 没挂：补上（前排覆盖约 89%）", "Serpent Sting missing / about to drop (~89% uptime in top logs)" },
              src = { "WCL 3.8 次/分、间隔 15.6 秒、占伤害 11.8%", "WCL 3.8/min, every 15.6s, 11.8% of damage" } },
            { id = "B4", cast = "乱射", when = { "opt:haoe", "ready", "targets>=3" },
              why = { "三个以上敌人：乱射", "3+ enemies: Volley" },
              src = { "WCL 17/44 场（多目标首领），每次 5310 伤害", "WCL 17/44 logs (multi-target bosses), 5310 per cast" } },
            { id = "B5", cast = "多重射击", when = { "ready", "targets>=2" },
              why = { "两个以上敌人：多重射击转好就打", "2+ enemies: Multi-Shot on cooldown" },
              src = { "WCL 25/44 场，单体首领 0 次", "WCL 25/44 logs, never on single-target bosses" } },
            -- B6 瞄准射击：5.5 / 分、间隔 8.0、每次 1052 伤害；开场第一发
            { id = "B6", cast = "瞄准射击", when = { "ready" },
              why = { "瞄准射击转好就打（前排开场第一发）", "Aimed Shot on cooldown (top logs open with it)" },
              src = { "WCL 5.5 次/分、每次 1052 伤害", "WCL 5.5/min, 1052 per cast" } },
            -- B7 召唤雄鹰：5.8 / 分、间隔 8.0（冷却 6）、43/44 场；和奥术射击共享冷却 → 学了就用它代替奥术射击
            { id = "B7", cast = "召唤雄鹰", when = { "ready" },
              why = { "召唤雄鹰转好就放（和奥术射击共享冷却，前排用它代替奥术）", "Summon Hawk on cooldown (shares Arcane Shot's cooldown; top logs use it instead)" },
              src = { "WCL 43/44 场、5.8 次/分；奥术只剩 2.3 次/分", "WCL 43/44 logs, 5.8/min; Arcane down to 2.3/min" } },
            { id = "B8", cast = "奥术射击", when = { "!known:召唤雄鹰", "ready" },
              why = { "还没学召唤雄鹰：奥术射击转好就打", "Summon Hawk not learned: Arcane Shot on cooldown" },
              src = { "召唤雄鹰没学时", "When Summon Hawk isn't learned" } },
            -- B9 胁迫：只 10/44 场用 → 默认关（设置能开）
            { id = "B9", cast = "胁迫", when = { "opt:intim", "!pet:none", "ready" },
              why = { "胁迫转好就放（前排少数人用；默认关）", "Intimidation on cooldown (few top logs; off by default)" },
              src = { "WCL 10/44 场", "WCL 10/44 logs" } },
            { id = "B10", cast = "猎人印记", when = { "opt:hmark", "ready", "dot<1" }, dur = 120,
              why = { "猎人印记没挂 / 快到期：补上（别的猎人挂了可以不补）", "Hunter's Mark missing / expiring (skip if another hunter has it up)" },
              src = { "WCL 35/44 场战斗中补过", "WCL refreshed in 35/44 logs" } },
        } },

    -- ========== 生存（第 3 系）：暂时不做 ==========
    [3] = false,

    -- ========== 升级期（天赋还没成形）==========
    [0] = { v = 1, src = "hand", ver = "0.1", name = { "升级期", "Leveling" }, autoshot = true,
        maint = { { kind = "aspect" }, { kind = "pet", mode = "need" }, { kind = "dot", cast = "毒蛇钉刺" }, { kind = "flare" }, { kind = "trap" } },
        procs = { 6150 },
        rules = {
            { id = "L0", cast = "召唤宠物", when = { "pet:none", "ready" }, why = { "宠物没在身边：召唤宠物", "No pet: Call Pet" } },
            { id = "L1", cast = "毒蛇钉刺", when = { "ready", "dot<1.5" }, dur = 15, why = { "毒蛇钉刺没挂：补上", "Serpent Sting missing" } },
            { id = "L2", cast = "多重射击", when = { "ready", "targets>=2" }, why = { "两个以上敌人：多重射击", "2+ enemies: Multi-Shot" } },
            { id = "L3", cast = "瞄准射击", when = { "ready" }, why = { "瞄准射击转好就打", "Aimed Shot on cooldown" } },
            { id = "L4", cast = "奥术射击", when = { "ready" }, why = { "奥术射击转好就打", "Arcane Shot on cooldown" } },
        } },
}
