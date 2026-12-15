-- 键位手法 · GI 基础手法 · 圣骑士（12-15，HOLD；规则表格式同 KeysRotData.lua，引擎 KeysRot.lua 不分职业）
-- 定规则的方法（12-15 用户 / 协调者）：中英文主流攻略整理要点 → 用 WCL《无限》团本排行日志逐条验证 → 一致直接用；
--   冲突以 WCL 为准并写清；攻略有、日志样本不够的标「待验证」，按攻略实现、默认关（设置「手法仪表盘」组里能开）。
--   每条的出处、数字见 docs/forever-rotation-dashboard-design.md §2（惩戒）/ §2b（防护）。
-- 技能名 = 《无限》客户端 DB2 SpellName（1.60.1.71139 zhCN）= 游戏官方名；规则里写的是 ns.Data.keys 的中文名（KeysRot 按它找各等级、按本地名认施法）。
-- 神圣：暂时不做（[1] = false：手法页写「神圣还没做」，不退回升级期规则）。
-- 12-15 用户截图「这样不可用吧」：原先另起的 _Dash 子插件撤掉，规则并进这套现有框架（钉板 / 决策 HUD / 手法页 / 教练解读同一份数据）。
local _, ns = ...; ns = _G.GearInsightForever or ns
ns.KeysRotData = ns.KeysRotData or {}

local SEALS = { "命令圣印", "正义圣印", "十字军圣印", "愤怒圣印", "智慧圣印", "光明圣印", "公正圣印" }
-- 命令回响 1311703 / 正义回响 1311704（《无限》圣印舞：在场圣印每刀存一份，最多 3 层，换圣印那一刀全部重放）
local ECHO = { ["命令圣印"] = { 1311703 }, ["正义圣印"] = { 1311704 } }

ns.KeysRotData.Paladin = {
    -- ========== 惩戒（第 3 系）==========
    -- 攻略：[A] 暴雪国服职业解析 · [B] TimeSaver · [C] ConquestCapped · [D] WoWCalc · [E] Zockify
    -- WCL：团本排行（海加尔峰 / 深穴）每首领前 8 名、跨首领去重 45 场（12-10 ~ 12-14）
    [3] = { v = 1, src = "hand", ver = "0.1", name = { "惩戒", "Retribution" }, seals = SEALS, sealDur = 30, echo = ECHO,
        flags = { jc = { cast = "审判", seal = "十字军圣印" } },
        twist = { main = "命令圣印", alt = "正义圣印", fast = { main = "正义圣印", alt = "命令圣印" } },
        maint = { { kind = "seal" }, { kind = "aura" }, { kind = "bless" }, { kind = "echo" } },
        -- 触发（头像上方 + 触发轴）：复仇 / 命令回响 / 正义回响 / 神圣力量（十字军附魔）/ 命运 / 十字军之怒
        procs = { 20050, 20052, 20053, 20054, 20055, 1311703, 1311704, 20007, 17152, 27499 },
        cds = { "审判", "神圣打击", "奉献", "愤怒之锤", "驱邪术" },
        reviewCd = { "审判", "神圣打击", "奉献" },
        bench = { n = 45, src = { "WCL 无限团本排行前 8 名去重 45 场（12-10 ~ 12-14）", "WCL Forever raid top-8, 45 logs (Dec 10-14)" },
            idle = 34.1, seal = 72.3, twist = 68.6, cpm = { ["审判"] = 7.2, ["神圣打击"] = 5.6, ["奉献"] = 5.7, ["命令圣印"] = 4.0, ["正义圣印"] = 3.6, ["愤怒之锤"] = 1.9 } },
        rules = {
            -- R2 开场十字军审判：攻略 B D「团里没别的骑士负责时」；WCL 只有 10 / 45 场用过、日志看不出谁负责 → 待验证，默认关
            { id = "R2", cast = "十字军圣印", when = { "opt:crusader", "fight<15", "!flag:jc", "!seal:十字军圣印", "ready" },
              why = { "开场先上十字军圣印（团里没别的骑士负责时；待验证）", "Opener: Seal of the Crusader (if no other paladin does it; unverified)" },
              src = { "攻略 B D；WCL 10/45 场用过", "Guides B D; WCL 10/45 logs" } },
            { id = "R2b", cast = "审判", when = { "opt:crusader", "seal:十字军圣印", "!flag:jc", "ready" },
              why = { "审判十字军圣印，给首领挂上十字军审判", "Judge Crusader onto the boss" }, src = { "攻略 B D", "Guides B D" } },
            -- R1 命令圣印常驻：攻略 A B C D 一致；WCL 命令圣印覆盖 72.3%、审判时身上是命令 769 / 1119
            { id = "R1", cast = "命令圣印", when = { "!fastw", "seal<3", "ready" },
              why = { "没有圣印 / 圣印快掉了：上命令圣印", "No seal / seal about to drop: Seal of Command" },
              src = { "攻略 A B C D 一致；WCL 命令覆盖 72.3%", "Guides A B C D; WCL Command uptime 72.3%" } },
            { id = "R1b", cast = "正义圣印", when = { "seal<3", "ready" },
              why = { "没有圣印 / 圣印快掉了：上正义圣印", "No seal / seal about to drop: Seal of Righteousness" },
              src = { "还没学命令圣印 / 快武器节奏", "Command not learned yet / fast-weapon cadence" } },
            { id = "R2c", cast = "命令圣印", when = { "seal:十字军圣印", "flag:jc", "ready" },
              why = { "十字军审判已挂上：换回命令圣印", "Crusader judged: back to Seal of Command" }, src = { "攻略 B D", "Guides B D" } },
            -- R3 愤怒之锤：攻略 B C D 一致（目标 20% 以下）；WCL 1.9 / 分。游戏里只有目标 <20% 才能按 → 当触发技
            { id = "R3", cast = "愤怒之锤", when = { "proc" },
              why = { "目标进斩杀线（20% 以下）：愤怒之锤", "Target under 20%: Hammer of Wrath" },
              src = { "攻略 B C D；WCL 1.9 次/分", "Guides B C D; WCL 1.9/min" } },
            -- R4 圣印舞：攻略 B「3 命令 1 正义」、C ≥3.3 秒武器同；WCL 453 / 524 = 86% 在命令回响 3 层时换，同一刀命令 + 正义伤害 614 次（回响重放确认）
            { id = "R4", cast = "正义圣印", twist = true, when = { "opt:twist", "!fastw", "seal:命令圣印", "echo>=3", "ready" },
              why = { "命令回响叠满 3 层：换正义圣印吃一刀（圣印舞）", "Echo of Command at 3: twist to Righteousness for one swing" },
              src = { "攻略 B C；WCL 86% 在 3 层时换", "Guides B C; WCL 86% swap at 3 stacks" } },
            { id = "R5", cast = "命令圣印", twist = true, when = { "!fastw", "seal:正义圣印", "landed", "ready" },
              why = { "正义圣印已经吃到一刀：换回命令圣印", "Righteousness has landed: back to Seal of Command" },
              src = { "攻略 B C；WCL 换回时正义回响 1 层 68%", "Guides B C; WCL 68% swap back at 1 stack" } },
            -- R4w / R5w 快武器（2.55 ~ 3.29 秒）节奏：只有攻略 C；WCL 38 场里快武器只有 2 场 → 待验证，默认关
            { id = "R4w", cast = "命令圣印", twist = true, when = { "opt:twist", "fastw", "seal:正义圣印", "echo>=2", "ready" },
              why = { "正义回响存了 2 层：换命令圣印吃一刀（快武器节奏，待验证）", "Echo of Righteousness at 2: twist to Command (fast weapon, unverified)" },
              src = { "攻略 C；WCL 快武器样本 2 场", "Guide C; WCL only 2 fast-weapon logs" } },
            { id = "R5w", cast = "正义圣印", twist = true, when = { "fastw", "seal:命令圣印", "landed", "ready" },
              why = { "命令圣印已经吃到一刀：换回正义圣印", "Command has landed: back to Righteousness" }, src = { "攻略 C", "Guide C" } },
            -- R6 审判转好就打：全部攻略一致；WCL 7.2 / 分、间隔 8.0 秒（强化审判 10 → 8）
            { id = "R6", cast = "审判", when = { "ready", "seal" },
              why = { "审判转好就打（前排每 8 秒一次）", "Judgement on cooldown (every 8s in top logs)" },
              src = { "攻略全部一致；WCL 7.2 次/分", "All guides; WCL 7.2/min" } },
            -- R7 神圣打击：攻略 B C D；WCL 5.6 / 分、间隔 10.1 秒
            { id = "R7", cast = "神圣打击", when = { "ready" },
              why = { "神圣打击转好就打（前排每 10 秒一次）", "Holy Strike on cooldown (every 10s)" },
              src = { "攻略 B C D；WCL 5.6 次/分", "Guides B C D; WCL 5.6/min" } },
            -- R8 驱邪术只打亡灵 / 恶魔：攻略一致；WCL 只在恶魔 / 亡灵首领出现（2.6 ~ 4.5 / 分），其余 0；读不到目标类型 = 不推
            { id = "R8", cast = "驱邪术", when = { "ready", "ctype:亡灵/恶魔" },
              why = { "目标是亡灵 / 恶魔：驱邪术", "Undead / Demon target: Exorcism" },
              src = { "攻略一致；WCL 只在恶魔 / 亡灵首领", "All guides; WCL only on demon / undead bosses" } },
            -- R9 奉献：⚠ 冲突 —— 攻略 B C D「单体不放 / 法力够才放」，WCL 首领战 5.7 / 分、覆盖 75.6%（转好就放）→ 以 WCL 为准；
            --   保留攻略的法力顾虑：法力读得到且 <15% 时不推
            { id = "R9", cast = "奉献", when = { "ready", "mana>=15" },
              why = { "奉献转好就放（前排首领战覆盖 76%；法力 <15% 先不放）", "Consecration on cooldown (76% uptime in top logs; skip under 15% mana)" },
              src = { "冲突：攻略说单体不放，WCL 覆盖 75.6% → 以 WCL 为准", "Conflict: guides skip it single-target, WCL 75.6% uptime -> WCL wins" } },
        } },

    -- ========== 防护（第 2 系）==========
    -- 攻略：[M] Method（1.60.1）· [C] ConquestCapped · [T] TimeSaver（1.60.1）
    -- WCL：团本排行每首领前 8 名、跨首领去重 29 场（12-10 ~ 12-14；scratchpad prot_wcl.py / prot_agg.py）
    -- 12-15 防护不带回响（echo）/ 圣印舞（twist）：那是惩戒的东西，用户「防骑天赋不要触发惩戒」
    [2] = { v = 1, src = "hand", ver = "0.1", name = { "防护", "Protection" }, seals = SEALS, sealDur = 30,
        tauntSeal = "愤怒圣印",
        -- 复盘按坦克指标：空转 / 愤怒圣印覆盖 / 神圣之盾覆盖 / 奉献覆盖 / 法力（开打 → 最低 → 结束）/ 每分钟对照前排（WCL 29 场中位）
        review = "tank",
        cover = { { cast = "神圣之盾", dur = 10, bench = 70.3 }, { cast = "奉献", dur = 8, bench = 76.9 } },
        flags = { jw = { cast = "审判", seal = "智慧圣印" } },
        -- 持续轴：圣印 / 光环（防骑虔诚光环提醒接这里，不另外提醒）/ 祝福 / 正义之怒 / 神圣之盾
        maint = { { kind = "seal" }, { kind = "aura" }, { kind = "bless" },
            { kind = "buff", cast = "正义之怒", aura = { 25780 }, opt = "rfury" },
            { kind = "buff", cast = "神圣之盾", aura = { 1239570, 20925, 20927, 20928 }, dur = 10 } },
        -- 触发：盾牌壁垒 / 清算 / 圣光之怒 / 钢铁信条 / 以盾为誓 / 神圣力量 / 十字军之怒
        procs = { 20128, 1326084, 1310927, 1311033, 1328551, 20007, 27499 },
        cds = { "审判", "迅捷审判", "神圣打击", "神圣之盾", "奉献", "圣殿骑士壁垒" },
        reviewCd = { "审判", "神圣打击", "神圣之盾", "奉献" },
        bench = { n = 29, src = { "WCL 无限团本排行前 8 名去重 29 场（12-10 ~ 12-14）", "WCL Forever raid top-8, 29 logs (Dec 10-14)" },
            idle = 31.4, seal = 81.4, cpm = { ["神圣打击"] = 8.4, ["审判"] = 6.0, ["奉献"] = 5.9, ["神圣之盾"] = 4.9, ["愤怒圣印"] = 2.3, ["迅捷审判"] = 0.9 } },
        rules = {
            -- P0 正义之怒：攻略 M C T 都说开怪前开着；⚠ WCL 29 场只有 3 场身上有正义之怒 → 冲突以 WCL 为准：默认不推（待验证，设置能开）
            { id = "P0", cast = "正义之怒", when = { "opt:rfury", "nobuff" }, aura = { 25780 }, dur = 1800,
              why = { "正义之怒没开：开上（攻略要求；前排日志多数没开，待验证）", "Righteous Fury is off (guides; most top logs skip it, unverified)" },
              src = { "冲突：攻略 M C T 要开，WCL 3/29 场 → 默认关", "Conflict: guides M C T say on, WCL 3/29 -> off by default" } },
            -- P1 开场先审判智慧圣印（挂回蓝减益）：攻略 C T「这个减益归你时」；WCL 第一个圣印：愤怒 11 / 智慧 6 / 光明 5 / 正义 5 / 十字军 2 → 待验证，默认关
            { id = "P1", cast = "智慧圣印", when = { "opt:pwisdom", "fight<15", "!flag:jw", "!seal:智慧圣印", "ready" },
              why = { "开场先上智慧圣印（团里回蓝减益归你挂时；待验证）", "Opener: Seal of Wisdom (if Judgement of Wisdom is your job; unverified)" },
              src = { "攻略 C T；WCL 6/29 场先上智慧", "Guides C T; WCL 6/29 open with Wisdom" } },
            { id = "P1b", cast = "审判", when = { "opt:pwisdom", "seal:智慧圣印", "!flag:jw", "ready" },
              why = { "审判智慧圣印，给首领挂上回蓝减益", "Judge Wisdom onto the boss" }, src = { "攻略 C T", "Guides C T" } },
            -- P2 愤怒圣印常驻（坦克圣印）：攻略 M C T 一致；WCL 29 / 29 场、覆盖 81.4%
            { id = "P2", cast = "愤怒圣印", when = { "!offtank", "seal<3", "ready" },
              why = { "没有圣印 / 圣印快掉了：上愤怒圣印（坦克圣印）", "No seal / about to drop: Seal of Fury (tank seal)" },
              src = { "攻略 M C T 一致；WCL 29/29 场、覆盖 81.4%", "Guides M C T; WCL 29/29, 81.4% uptime" } },
            { id = "P2b", cast = "愤怒圣印", when = { "seal:智慧圣印", "flag:jw", "ready" },
              why = { "智慧审判已挂上：换回愤怒圣印", "Wisdom judged: back to Seal of Fury" }, src = { "攻略 C T", "Guides C T" } },
            -- P2c / P2d 副坦：愤怒圣印下审判会嘲讽（DB2 说明）→ 不在坦时换正义圣印、重新坦上换回愤怒（只在仇恨读得到时判断）
            --   攻略 M C 一致；WCL 正义圣印 16 / 29 场、在场 23.5%（换坦阶段）
            { id = "P2c", cast = "正义圣印", when = { "offtank", "!seal:正义圣印", "ready" },
              why = { "现在不是你在坦：换正义圣印（愤怒圣印的审判会把怪嘲讽过来）", "You're not tanking: Seal of Righteousness (Fury's Judgement taunts)" },
              src = { "攻略 M C；WCL 正义圣印 16/29 场", "Guides M C; WCL Righteousness in 16/29" } },
            { id = "P2d", cast = "愤怒圣印", when = { "tank", "seal:正义圣印", "ready" },
              why = { "怪在你身上了：换回愤怒圣印", "You're tanking again: back to Seal of Fury" }, src = { "攻略 M C", "Guides M C" } },
            -- P3 审判转好就打：攻略 C T 排第 2、M 排第 3；WCL 6.0 / 分、间隔 8.6 秒（转好后平均 0.6 秒内就按）
            { id = "P3", cast = "审判", when = { "ready", "seal", "tankok" },
              why = { "审判转好就打（愤怒圣印下顺带嘲讽）", "Judgement on cooldown (taunts under Seal of Fury)" },
              src = { "攻略 M C T；WCL 6.0 次/分", "Guides M C T; WCL 6.0/min" } },
            -- P4 神圣打击：⚠ 攻略 M C 把神圣之盾排在神圣打击前；WCL 神圣打击 8.4 / 分、转好后中位 0.5 秒就按，神圣之盾 0.9 秒 → 以 WCL 为准，神打在前
            { id = "P4", cast = "神圣打击", when = { "ready" },
              why = { "神圣打击转好就打（前排每 6.5 秒一次）", "Holy Strike on cooldown (every 6.5s in top logs)" },
              src = { "冲突：攻略神圣之盾在前，WCL 神打转好 0.5 秒就按 → 以 WCL 为准", "Conflict: guides put Holy Shield first, WCL presses Holy Strike within 0.5s -> WCL wins" } },
            -- P5 神圣之盾：攻略 M C T 一致转好就按；WCL 4.9 / 分、覆盖 70.3%
            { id = "P5", cast = "神圣之盾", when = { "ready" },
              why = { "神圣之盾转好就开（格挡反伤 + 额外仇恨）", "Holy Shield on cooldown (block damage + threat)" },
              src = { "攻略 M C T；WCL 覆盖 70.3%", "Guides M C T; WCL 70.3% uptime" } },
            -- P6 奉献：攻略 C T「法力够才放」，M 排最后；WCL 5.9 / 分、覆盖 76.9% → 首领战照样转好就放；法力读得到且 <20% 先不放（攻略的法力顾虑）
            { id = "P6", cast = "奉献", when = { "ready", "mana>=20" },
              why = { "奉献转好就放（法力 <20% 先停：它最费蓝）", "Consecration on cooldown (skip under 20% mana)" },
              src = { "攻略 C T 法力够才放；WCL 覆盖 76.9%", "Guides C T: if mana allows; WCL 76.9% uptime" } },
            -- P7 迅捷审判：⚠ 攻略 C T「紧跟审判」；WCL 0.9 / 分（29 场 28 场在用）但只有 19 / 92 次紧跟审判 → 以 WCL 为准：转好就补，不强求紧跟
            { id = "P7", cast = "迅捷审判", when = { "ready", "seal", "tankok" },
              why = { "迅捷审判转好就补（和审判不共冷却）", "Swift Judgement when ready (separate cooldown)" },
              src = { "冲突：攻略说紧跟审判，WCL 只有 21% 紧跟 → 转好就补", "Conflict: guides pair it with Judgement, WCL only 21% -> use when ready" } },
            -- P8 驱邪术：攻略 C T 一致（亡灵 / 恶魔）；WCL 只在恶魔 / 亡灵首领出现
            { id = "P8", cast = "驱邪术", when = { "ready", "ctype:亡灵/恶魔" },
              why = { "目标是亡灵 / 恶魔：驱邪术", "Undead / Demon target: Exorcism" }, src = { "攻略 C T；WCL 同", "Guides C T; WCL agrees" } },
            -- P9 愤怒之锤：攻略 C T 排最后；WCL 0.5 / 分、14 / 29 场
            { id = "P9", cast = "愤怒之锤", when = { "proc" },
              why = { "目标 20% 以下：愤怒之锤", "Target under 20%: Hammer of Wrath" }, src = { "攻略 C T；WCL 0.5 次/分", "Guides C T; WCL 0.5/min" } },
        } },

    -- ========== 神圣（第 1 系）：暂时不做 ==========
    [1] = false,

    -- ========== 升级期（天赋还没成形）==========
    [0] = { v = 1, src = "hand", ver = "0.1", name = { "升级期", "Leveling" }, seals = SEALS, sealDur = 30, echo = ECHO,
        maint = { { kind = "seal" }, { kind = "aura" }, { kind = "bless" } },
        procs = { 20007, 27499 },
        rules = {
            { id = "L1", cast = "命令圣印", when = { "seal<3", "ready" }, why = { "没有圣印：上命令圣印", "No seal: Seal of Command" } },
            { id = "L1b", cast = "正义圣印", when = { "seal<3", "ready" }, why = { "没有圣印：上正义圣印", "No seal: Seal of Righteousness" } },
            { id = "L2", cast = "愤怒之锤", when = { "proc" }, why = { "目标 20% 以下：愤怒之锤", "Target under 20%: Hammer of Wrath" } },
            { id = "L3", cast = "审判", when = { "ready", "seal" }, why = { "审判转好就打", "Judgement on cooldown" } },
            { id = "L4", cast = "神圣打击", when = { "ready" }, why = { "神圣打击转好就打", "Holy Strike on cooldown" } },
            { id = "L5", cast = "驱邪术", when = { "ready", "ctype:亡灵/恶魔" }, why = { "目标是亡灵 / 恶魔：驱邪术", "Undead / Demon target: Exorcism" } },
            { id = "L6", cast = "奉献", when = { "ready", "mana>=30" }, why = { "法力够：奉献", "Mana to spare: Consecration" } },
        } },
}
