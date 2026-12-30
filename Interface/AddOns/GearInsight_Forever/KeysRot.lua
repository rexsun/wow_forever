-- 键位手法 · 手法引擎 + 钉板（10-10，docs/forever-keybind-rotation-design.md §5）
-- 引擎和职业无关：读规则表（KeysRotData，手写 / 公测 / WCL 同一种格式）→ 记账 → 求「现在该按」+ 依据 → 键帽。
-- 《无限》= 12.0 引擎：战斗日志对插件关闭、部分数值是保密值 → 沿用正式服血 DK 的「事件驱动 + 自己记账」：
--   读得到的直接读（IsSpellUsable、冷却、资源…以 P0 探针结论为准），读不到的按施法事件推算；推算的条件在依据里标「推算」。
-- 只显示第一格（现在该按）：09-21 用户「暴雪只算下一个，再往后只能猜，猜错比不显示更糟」。
-- ⛔ HOLD（_hold.txt），测完才进包。
local _, ns = ...; ns = _G.GearInsightForever or ns
local K = ns.Keys

local R = {}
ns.KeysRot = R

local S = { last = {}, lastId = {}, dots = {}, buffs = {}, stacks = {}, cp = 0, fight = { n = 0, hit = 0 }, streak = 0, cdLearn = {} }   -- 12-16 lastId：按施法 ID 记（猎人陷阱 / 照明弹分等级算持续）
R.S = S

local function now() return GetTime and GetTime() or 0 end
local function secret(v) return issecretvalue and v ~= nil and issecretvalue(v) end
local function num(v) if v == nil or secret(v) then return nil end; return tonumber(v) end

-- 当前目标的记账键：GUID 读得到就用 GUID（换目标各记各的），保密 / 没有就统一记 "t"
local function tkey()
    local ok, g = pcall(UnitGUID, "target")
    if ok and g and not secret(g) then return g end
    return "t"
end

-- ---------- 规则表 ----------
local spellCache
local function entryByName(cls, name)
    for _, e in ipairs((ns.Data.keys or {})[cls] or {}) do if e.n == name then return e end end
end
local function resolve(cls, name)
    spellCache = spellCache or {}
    local c = spellCache[name]
    if c == nil then
        local e = entryByName(cls, name)
        local id, loc
        if e then id, loc = K.Resolve(e) end
        c = id and { id = id, name = loc, cd = e.cd or 0 } or false
        spellCache[name] = c
    end
    return c or nil
end
function R.ClearCache() spellCache = nil end

function R.Table(cls, tree)
    local T = (ns.KeysRotData or {})[cls]
    if not T then return nil end
    local t = T[tree or 0]
    if t == false then return nil end   -- 12-15 这一系明确「还没做」（圣骑士神圣）：不退回升级期规则
    return t or T[0]
end
-- 12-15 手法页文案用：这个职业哪些系做了 / 这一系是不是明确没做
function R.Status(cls, tree)
    local T = (ns.KeysRotData or {})[cls]
    if not T then return "none" end
    if tree and T[tree] == false then return "skip" end
    return "ok"
end
-- 12-15 用户实测「防骑天赋不要触发惩戒」：天赋系判不出来（读不到 / 两系一样多）时**不退回升级期规则**（圣骑士升级期是命令圣印那一套，
--   防骑看着就是惩戒）→ 返回 nil，R.unknown = 原因，手法页 / 仪表盘显示「未识别天赋系」。只有总点数不到 10（真在升级）才用升级期规则。
function R.Current()
    local cls = ns.MyClass()
    local tree, _, info = K.MainTree()
    R.unknown = nil
    if not tree and info and info.reason ~= "low" and (ns.KeysRotData or {})[cls] then
        R.unknown = info.reason
        return nil, cls, nil
    end
    return R.Table(cls, tree), cls, tree
end
R.UNKNOWN_WHY = {
    tie = { "两系投点一样多，分不出主系", "two trees have the same points" },
    unread = { "读不到天赋（打开一次天赋面板或 /reload 后再看）", "talents unreadable (open the talent frame once or /reload)" },
}
function R.UnknownText()
    local w = R.UNKNOWN_WHY[R.unknown or ""] or { "原因不明", "unknown reason" }
    return ns.L("未识别天赋系：", "Talent tree not recognized: ") .. ns.L(w[1], w[2])
end

-- ---------- 读 / 推算 ----------
local function usable(id)
    local f = (C_Spell and C_Spell.IsSpellUsable) or IsUsableSpell
    if not f then return nil end
    local ok, u = pcall(f, id)
    if not ok or secret(u) then return nil end
    return u and true or false
end
local function cdReady(sp, nm)
    local f = GetSpellCooldown
    if C_Spell and C_Spell.GetSpellCooldown then
        local ok, c = pcall(C_Spell.GetSpellCooldown, sp.id)
        if ok and c and num(c.startTime) and num(c.duration) then
            if c.duration > 1.6 then S.cdLearn[nm] = c.duration end   -- 12-15 学到真实冷却（天赋减冷却：防骑神圣打击 10 → 6），保密时按它推算
            return c.startTime == 0 or c.duration <= 1.6 or (c.startTime + c.duration - now()) <= 0.1, false
        end
    elseif f then
        local ok, st, du = pcall(f, sp.id)
        if ok and num(st) and num(du) then return st == 0 or du <= 1.6 or (st + du - now()) <= 0.1, false end
    end
    -- 读不到：按上次施放 + 冷却时长推算
    local t = S.last[nm]
    return (not t) or (now() - t) >= (S.cdLearn[nm] or sp.cd or 0) - 0.2, true
end
local function power()
    local ok, v = pcall(UnitPower, "player")
    return ok and num(v) or nil
end
local function manaPct()
    local ok, v = pcall(UnitPower, "player", 0)
    local ok2, m = pcall(UnitPowerMax, "player", 0)
    v, m = ok and num(v), ok2 and num(m)
    if v and m and m > 0 then return v / m * 100 end
end
local FINISHERS = { ["切割"] = true, ["剔骨"] = true, ["割裂"] = true, ["毒针"] = true, ["肾击"] = true, ["刺骨"] = true }
local function combo()
    if GetComboPoints then
        local ok, v = pcall(GetComboPoints, "player", "target")
        if ok and num(v) then return v, false end
    end
    return S.cp, true
end
local function targets()
    local n = 0
    local ok, list = pcall(function() return C_NamePlate and C_NamePlate.GetNamePlates and C_NamePlate.GetNamePlates() end)
    for _, np in ipairs((ok and list) or {}) do
        local u = np.namePlateUnitToken
        if u then
            local ok2, atk = pcall(UnitCanAttack, "player", u)
            if ok2 and atk and not secret(atk) then
                -- 11-12 CheckInteractDistance 战斗中受保护（pcall 挡不住「插件被禁止」）→ 战斗中不调，姓名板上的敌人都算
                local ok3, near = true, nil
                if CheckInteractDistance and not (InCombatLockdown and InCombatLockdown()) then ok3, near = pcall(CheckInteractDistance, u, 3) end   -- 3 = 约 10 码
                if not ok3 or near == nil or secret(near) or near then n = n + 1 end
            end
        end
    end
    return n
end
local function remain(t) if not t then return 0 end; return math.max(0, t - now()) end

-- ---------- 12-15 圣骑士（GI 基础手法 · 惩戒 / 防护）用到的条件：圣印记账 / 回响层数 / 目标类型 / 仇恨 / 设置开关 ----------
-- 规则表字段（只有用到的职业才写，别的职业行为不变）：
--   seals = { "命令圣印", … }（施放这些 = 换了当前圣印，记账 sealDur 秒）· echo = { [圣印名] = { 回响光环 ID… } } ·
--   tauntSeal = "愤怒圣印"（这个圣印下审判会嘲讽）· flags = { jc = { cast = "审判", seal = "十字军圣印" } }（本场战斗标记）·
--   twist = { main =, alt =, fast = { main =, alt = } }（圣印舞成败复盘）
-- 设置开关（规则里写 "opt:键"）：ns.db.rotOpt[键]，nil = 用 R.OPT_DEF 的默认；待验证的默认关
R.OPT_DEF = { twist = true, crusader = false, wspeed = false, rfury = false, pwisdom = false, tauntguard = true,
    -- 12-16 猎人（KeysRotHunter.lua）：爆发技转好就开 / 猎人印记 / 多目标乱射 默认开（WCL 前排都这么打）；胁迫只 10/44 场用 → 默认关
    hburst = true, hmark = true, haoe = true, intim = false }
function R.Opt(k)
    local o
    if ns.db and type(ns.db.rotOpt) == "table" then o = ns.db.rotOpt[k] end
    if o == nil then return R.OPT_DEF[k] and true or false end
    return o and true or false
end
function R.SetOpt(k, v)
    if not ns.db then return end
    ns.db.rotOpt = type(ns.db.rotOpt) == "table" and ns.db.rotOpt or {}
    if (v and true or false) == (R.OPT_DEF[k] and true or false) then ns.db.rotOpt[k] = nil else ns.db.rotOpt[k] = v and true or false end
end
-- 当前圣印（施法记账；《无限》审判不消耗圣印）→ 规则名, 剩余秒, 已上多久
function R.Seal(T)
    T = T or R.Current()
    if not S.seal then return nil, 0, 0 end
    local left = ((T and T.sealDur) or 30) - (now() - S.sealAt)
    if left <= 0 then S.seal = nil; return nil, 0, 0 end
    return S.seal, left, now() - S.sealAt
end
-- 自己身上光环（ids 任一）：层数（没有 = 0）；保密 / 读不到 = nil
function R.Aura(ids)
    local get = C_UnitAuras and C_UnitAuras.GetPlayerAuraBySpellID
    if not get or not ids then return nil end
    local any = false
    for _, id in ipairs(ids) do
        local ok, a = pcall(get, id)
        if not ok or secret(a) then return nil end
        if type(a) == "table" then
            local n = a.applications
            if secret(n) then return nil end
            return (tonumber(n) or 0) > 0 and tonumber(n) or 1, a
        end
        any = true
    end
    return any and 0 or nil
end
function R.Swing()
    local ok, mh = pcall(UnitAttackSpeed or error, "player")
    mh = ok and num(mh)
    if mh and mh > 0.5 then S.swing = mh end
    return S.swing or 3.5
end
-- 目标类型：亡灵 / 恶魔（简繁英都认）；读不到 nil
local CTYPE = { ["亡灵"] = { "亡灵", "不死族", "Undead" }, ["恶魔"] = { "恶魔", "惡魔", "Demon" } }
local function ctypeIs(list)
    local ok, t = pcall(UnitCreatureType or error, "target")
    if not ok or t == nil or secret(t) then return nil end
    for want in list:gmatch("[^/]+") do
        for _, v in ipairs(CTYPE[want] or { want }) do if v == t then return true end end
    end
    return false
end
-- 是不是正在坦当前目标：读得到 true / false；保密 / 没目标 nil
local function tanking()
    if not UnitDetailedThreatSituation then return nil end
    local ok, t = pcall(UnitDetailedThreatSituation, "player", "target")
    if not ok or t == nil or secret(t) then return nil end
    return t and true or false
end
-- 12-16 猎人：宠物在不在 → "up" / "dead" / "none"；读不到 / 保密 nil（条件按「不满足」处理，不乱推召唤宠物）
local function petState()
    local ok, ex = pcall(UnitExists or error, "pet")
    if not ok or ex == nil or secret(ex) then return nil end
    if not ex then return "none" end
    local ok2, dead = pcall(UnitIsDead or error, "pet")
    if ok2 and dead == true then return "dead" end
    return "up"
end
R.PetState = petState
local function fastWeapon()
    local sw = R.Swing()
    return R.Opt("wspeed") and sw >= 2.55 and sw < 3.3
end
-- 主圣印存了几层回响：读得到用读的；读不到（或读到 0 但已经上了两刀以上：战斗中光环可能读成空）→ 按平砍间隔推算
local function echoStacks(T, seal)
    local _, _, up = R.Seal(T)
    local est = math.min(3, math.floor(up / R.Swing()))
    local st = R.Aura(T.echo and T.echo[seal])
    if st == nil or (st == 0 and est >= 2) then return est, true end
    return st, false
end
-- 换过去的圣印吃到一刀没有（圣印舞关掉 = 直接换回）
local function landed(T, seal)
    if not R.Opt("twist") then return true, false end
    local st = R.Aura(T.echo and T.echo[seal])
    if st and st > 0 then return true, false end
    local _, _, up = R.Seal(T)
    return up >= R.Swing(), true
end

-- ---------- 求值 ----------
-- 一个条件 → 满足没有, 是不是推算的（"!条件" = 取反）
local function test(T, cls, r, sp, w, tk)
    local neg = w:sub(1, 1) == "!"
    if neg then w = w:sub(2) end
    local cond, arg = w:match("^(%a+)([<>=:].*)$")
    cond = cond or w
    local ok, est = true, false
    if w == "ready" then
        local u = usable(sp.id)
        if u == false then ok = false else
            local rdy, e = cdReady(sp, r.cast); est = e
            if not rdy then ok = false end
        end
    elseif w == "proc" then
        if usable(sp.id) ~= true then ok = false end
        local rdy = cdReady(sp, r.cast); if not rdy then ok = false end
    elseif cond == "res" then
        local p = power(); local n = tonumber(arg:match("%d+"))
        if p then if p < n then ok = false end else est = true end
    elseif cond == "mana" then
        local m = manaPct(); local n = tonumber(arg:match("%d+"))
        if arg:sub(1, 2) == ">=" then
            if m then ok = m >= n else est = true end   -- 读不到法力 = 不挡（按「够」）
        elseif not m or m >= n then ok = false end
    elseif cond == "cp" then
        local c, e = combo(); est = e
        if c < tonumber(arg:match("%d+")) then ok = false end
    elseif cond == "dot" then
        local d = S.dots[tk] and S.dots[tk][r.cast]
        if remain(d) >= tonumber(arg:match("[%d.]+")) then ok = false end
        est = true
    elseif cond == "buff" then
        if remain(S.buffs[r.cast]) >= tonumber(arg:match("[%d.]+")) then ok = false end
        est = true
    elseif w == "nobuff" then   -- 自己身上没有 r.aura 里的增益（读不到 → 按施法记账 + dur）
        local st = R.Aura(r.aura)
        if st == nil then ok = remain(S.buffs[r.cast]) < 60; est = true else ok = st == 0 end
    elseif cond == "stack" then
        local s = S.stacks[tk] and S.stacks[tk][r.cast]
        local n = (s and remain(s.exp) > 0) and s.n or 0
        if n >= tonumber(arg:match("%d+")) then ok = false end
        est = true
    elseif cond == "targets" then
        if targets() < tonumber(arg:match("%d+")) then ok = false end
    elseif cond == "known" then
        if not resolve(cls, arg:sub(2)) then ok = false end
    elseif cond == "opt" then
        ok = R.Opt(arg:sub(2))
    elseif w == "seal" then
        ok = R.Seal(T) ~= nil
    elseif cond == "seal" then
        local k, left = R.Seal(T)
        if arg:sub(1, 1) == ":" then ok = k == arg:sub(2)
        else ok = (not k) or left < tonumber(arg:match("[%d.]+")) end
        est = true
    elseif cond == "echo" then
        local k = R.Seal(T)
        local n, e = echoStacks(T, k)
        ok = k ~= nil and n >= tonumber(arg:match("%d+")); est = e
    elseif w == "landed" then
        ok, est = landed(T, (R.Seal(T)))
    elseif cond == "ctype" then
        ok = ctypeIs(arg:sub(2)) == true
    elseif cond == "fight" then
        local f = S.fight
        ok = (InCombatLockdown and InCombatLockdown()) and f.t0 ~= nil and (now() - f.t0) < tonumber(arg:match("[%d.]+")) or false
    elseif cond == "flag" then
        ok = S.fight.flags ~= nil and S.fight.flags[arg:sub(2)] == true
    elseif w == "fastw" then
        ok = fastWeapon() and resolve(cls, "命令圣印") ~= nil
    elseif w == "tankok" then   -- 嘲讽类圣印（愤怒圣印）下审判会嘲讽：读得到「没在坦」就不推审判；读不到当在坦
        local k = R.Seal(T)
        if R.Opt("tauntguard") and T.tauntSeal and k == T.tauntSeal then ok = tanking() ~= false end
    elseif w == "offtank" then   -- 读得到：有目标、而且不是我在坦
        ok = tanking() == false
    elseif w == "tank" then      -- 读得到：正在坦当前目标
        ok = tanking() == true
    elseif w == "combat" then    -- 12-16 猎人爆发技：只在战斗中推（脱战不推急速射击 / 狂野怒火）
        ok = (InCombatLockdown and InCombatLockdown()) and true or false
    elseif cond == "pet" then    -- 12-16 猎人：pet:none = 读得到「宠物没在身边」；pet:dead = 宠物尸体还在
        local st = petState()
        ok = st ~= nil and st == arg:sub(2)
    end
    if neg then ok = not ok end
    return ok, est
end
R._test = test   -- 测试用

-- 返回 { id, name, key, why, est = 是否用了推算 } 或 nil
function R.Next()
    local T, cls = R.Current()
    if not T then return nil end
    local tk = tkey()
    for _, r in ipairs(T.rules) do
        local sp = resolve(cls, r.cast)
        if sp then
            local ok, est = true, false
            for _, w in ipairs(r.when or {}) do
                local o, e = test(T, cls, r, sp, w, tk)
                est = est or e
                if not o then ok = false; break end
            end
            if ok then
                local live = R._live or K.LiveMap()
                R._live = live
                local l = live[sp.name]
                return { id = sp.id, name = sp.name, cast = r.cast, key = l and l.key, onBar = l ~= nil, why = r.why, est = est, rule = r,
                    twist = r.twist and true or false }
            end
        end
    end
end

-- ---------- 记账（施法成功事件） ----------
-- 自己法力百分比（读不到 / 保密 → nil）
function R.ManaPct()
    local ok, v = pcall(UnitPower or error, "player", 0)
    local ok2, m = pcall(UnitPowerMax or error, "player", 0)
    v, m = ok and num(v), ok2 and num(m)
    if v and m and m > 0 then return v / m * 100 end
end
local function sealAdd(f, t1)
    if not f.sealT then return end
    local d = math.max(0, math.min(t1, f.sealE or t1) - f.sealT)
    f.sealUp = f.sealUp + d
    if f.sealK then f.sealBy[f.sealK] = (f.sealBy[f.sealK] or 0) + d end
end
local function covAdd(c, t1)
    if c.t then c.up = c.up + math.max(0, math.min(t1, c.e) - c.t); c.t = nil end
end

local function onCast(spellID)
    if not spellID or secret(spellID) then return end
    -- 12-16 猎人：自动射击每 2 秒触发一次施法成功 → 不算「按了技能」（不进空转 / 一致率 / 复盘），只记时间给仪表盘的自动射击计时条
    if spellID == 75 then R.autoAt = now(); return end
    S.lastId[spellID] = now()
    local nm = K.SpellName(spellID)
    if not nm then return end
    if nm == K.SpellName(75) then R.autoAt = now(); return end
    local T, cls = R.Current()
    -- 本地名 → 规则里的中文键（规则按数据里的中文名写；英文客户端靠 resolve 缓存反查）
    local key = nm
    if spellCache then for k, c in pairs(spellCache) do if c and c.name == nm then key = k; break end end end
    local t = now()
    S.last[key] = t
    if T then
        for _, r in ipairs(T.rules) do
            if r.cast == key and r.dur then
                local tk = tkey()
                for _, w in ipairs(r.when or {}) do
                    if w:match("^dot") then S.dots[tk] = S.dots[tk] or {}; S.dots[tk][key] = t + r.dur end
                    if w:match("^buff") then S.buffs[key] = t + r.dur end
                    if w:match("^stack") then
                        S.stacks[tk] = S.stacks[tk] or {}
                        local s = S.stacks[tk][key]
                        local n = (s and remain(s.exp) > 0) and s.n or 0
                        S.stacks[tk][key] = { n = math.min(5, n + 1), exp = t + r.dur }
                    end
                end
            end
        end
    end
    if cls == "ROGUE" or ns.MyClass() == "Rogue" then
        if FINISHERS[key] then S.cp = 0 else S.cp = math.min(5, S.cp + 1) end
    end
    -- 12-15 战斗记录（复盘用，只记自己）+ 圣印记账 / 本场标记 / 圣印舞成败
    local f = S.fight
    local inFight = f.t0 ~= nil
    if inFight then
        f.casts[#f.casts + 1] = t
        f.cnt[key] = (f.cnt[key] or 0) + 1
        for _, cv in ipairs((f.T and f.T.cover) or {}) do   -- 防护：神圣之盾 / 奉献覆盖（施法记账 + 持续时间）
            if cv.cast == key then
                f.cov[key] = f.cov[key] or { up = 0 }
                local c = f.cov[key]
                covAdd(c, t); c.t, c.e = t, t + cv.dur
            end
        end
        local m = R.ManaPct()
        if m then f.manaMin = math.min(f.manaMin or m, m) end
        R.CheckBoss()
    end
    local prevSeal = R.Seal(T)
    if T and T.seals then
        for _, sn in ipairs(T.seals) do
            if sn == key then
                if inFight then
                    sealAdd(f, t)
                    f.sealT, f.sealE, f.sealK = t, t + (T.sealDur or 30), key
                end
                S.seal, S.sealAt = key, t
                break
            end
        end
    end
    if inFight and T then
        for fk, c in pairs(T.flags or {}) do
            if c.cast == key and (not c.seal or c.seal == prevSeal) then f.flags[fk] = true end
        end
        local tw = T.twist
        if tw then
            local pair = (fastWeapon() and tw.fast) or tw
            if key == pair.alt and prevSeal == pair.main then f.twAt = t
            elseif key == pair.main and prevSeal == pair.alt and f.twAt then
                local dt, sw = t - f.twAt, R.Swing()
                if dt >= 0.8 * sw and dt <= 2 * sw then f.tw.ok = f.tw.ok + 1 else f.tw.bad = f.tw.bad + 1 end
                f.twAt = nil
            end
        end
    end
    -- 跟手法对照：按下的是不是刚才建议的那个
    local sug = R._sug
    if sug and (t - (R._sugAt or 0)) < 3 and UnitAffectingCombat and UnitAffectingCombat("player") then
        S.fight.n = S.fight.n + 1
        if sug.name == nm then S.fight.hit = S.fight.hit + 1; S.streak = S.streak + 1; R._fb = { ok = true, at = t }
        else S.streak = 0; R._fb = { ok = false, at = t, got = nm, want = sug.name, why = sug.why } end
    end
    R._live = nil
end
R._onCast = onCast   -- 测试用

-- ---------- 12-15 战斗记录 → 复盘（时长 / 空转 / 每分钟次数 / 圣印覆盖 / 圣印舞成败 / 跟手法一致率 / 冷却技能利用率）----------
R.MIN_FIGHT = 20
-- 12-15 这场按开打那一刻的专精记（复盘标题 / 指标 / 前排基准都跟着它，不会防护打完套惩戒）；判不出专精不记、不出复盘
function R.FightStart()
    local T, cls, tree = R.Current()
    S.fight = { n = 0, hit = 0, t0 = now(), casts = {}, cnt = {}, flags = {}, sealUp = 0, sealBy = {}, cov = {}, tw = { ok = 0, bad = 0 },
        T = T, cls = cls, tree = tree }
    local k, left = R.Seal(T)
    if k then S.fight.sealT, S.fight.sealE, S.fight.sealK = now(), now() + left, k end
    local m = R.ManaPct()
    if m then S.fight.mana0, S.fight.manaMin = m, m end
    R.CheckBoss()
end
-- 12-15 首领战标记（复盘只在首领战后自动弹，用户「不要老弹出，骚扰啊」）：ENCOUNTER_START / END（仪表盘那边接事件调 R.MarkBoss）
--   + 开打 / 每次施法时看一眼 boss1 框（五人本 / 团本首领有）；读不到 / 保密都不算
function R.MarkBoss()
    R._bossAt = now()
    if S.fight.t0 then S.fight.boss = true end
end
function R.CheckBoss()
    if S.fight.boss or not S.fight.t0 then return end
    local ok, ex = pcall(UnitExists or error, "boss1")
    if ok and ex == true then S.fight.boss = true end
end
function R.FightEnd()
    local f = S.fight
    S.fight = { n = 0, hit = 0 }
    if not f.t0 then return nil end
    local t1 = now()
    local T = t1 - f.t0
    sealAdd(f, t1)
    for _, c in pairs(f.cov or {}) do covAdd(c, t1) end
    if T < R.MIN_FIGHT then return nil end
    local Tb, cls = f.T, f.cls
    if not Tb then return nil end   -- 判不出专精（或这一系没做）：不出复盘，免得套别的专精
    local idle = 0
    for i = 2, #f.casts do idle = idle + math.max(0, f.casts[i] - f.casts[i - 1] - 1.5) end
    if #f.casts == 0 then idle = T end
    local main = Tb.tauntSeal   -- 防护：只算愤怒圣印；惩戒：任何圣印
    local m1 = R.ManaPct()
    local r = { T = T, idle = idle / T * 100, cnt = f.cnt, cpm = {}, match = f.n > 0 and (f.hit / f.n * 100) or nil, n = f.n, casts = #f.casts,
        seal = Tb.seals and ((main and (f.sealBy[main] or 0) or f.sealUp) / T * 100) or nil, sealName = main,
        tw = (Tb.twist and f.tw.ok + f.tw.bad > 0) and f.tw or nil, use = {}, cover = {}, bench = Tb.bench,
        spec = Tb.name, ver = Tb.ver, tree = f.tree, kind = Tb.review or "dps", at = t1,
        boss = f.boss or (R._bossAt ~= nil and R._bossAt >= f.t0) or false,
        -- 数据不足（施法事件没进来 / 只按了一两下）：不当结果展示，不自动弹
        thin = #f.casts < 5,
        mana0 = f.mana0, manaMin = (f.manaMin and m1) and math.min(f.manaMin, m1) or f.manaMin or m1, mana1 = m1 }
    for k, c in pairs(f.cnt) do r.cpm[k] = c / T * 60 end
    for _, cv in ipairs(Tb.cover or {}) do
        local c = f.cov[cv.cast]
        r.cover[#r.cover + 1] = { cast = cv.cast, pct = c and (c.up / T * 100) or 0, bench = cv.bench }
    end
    for _, k in ipairs(Tb.reviewCd or {}) do
        local sp = resolve(cls, k)
        local cd = sp and (S.cdLearn[k] or sp.cd or 0) or 0
        if cd > 0 then r.use[#r.use + 1] = { cast = k, pct = math.min(100, (f.cnt[k] or 0) / (math.floor(T / cd) + 1) * 100) } end
    end
    if ns.db then
        ns.db.rotHist = type(ns.db.rotHist) == "table" and ns.db.rotHist or {}
        table.insert(ns.db.rotHist, 1, { T = math.floor(T), tree = f.tree, idle = math.floor(r.idle + 0.5), match = r.match and math.floor(r.match + 0.5),
            seal = r.seal and math.floor(r.seal + 0.5), tw = r.tw and (r.tw.ok .. "/" .. r.tw.bad), at = time and time() or 0 })
        while #ns.db.rotHist > 5 do table.remove(ns.db.rotHist) end
    end
    R.last = r
    return r
end

-- ---------- 钉板 ----------
local board
local function buildBoard()
    local f = CreateFrame("Frame", "GearInsightForeverKeysBoard", UIParent, BackdropTemplateMixin and "BackdropTemplate" or nil)
    f:SetSize(250, 74); f:SetFrameStrata("MEDIUM")
    local pos = ns.db.keysBoardPos
    if pos then f:SetPoint(pos[1], UIParent, pos[1], pos[2], pos[3]) else f:SetPoint("CENTER", 0, -180) end
    f:EnableMouse(true); f:SetMovable(true); f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", f.StartMoving)
    f:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        local p, _, _, x, y = self:GetPoint()
        ns.db.keysBoardPos = { p, x, y }
    end)
    if f.SetBackdrop then
        f:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border", edgeSize = 12,
            insets = { left = 3, right = 3, top = 3, bottom = 3 } })
        f:SetBackdropColor(0, 0, 0, 0.55)
    end
    f.ic = f:CreateTexture(nil, "ARTWORK"); f.ic:SetSize(44, 44); f.ic:SetPoint("TOPLEFT", 8, -8); f.ic:SetTexCoord(0.07, 0.93, 0.07, 0.93)
    f.key = f:CreateFontString(nil, "OVERLAY", "NumberFontNormalLarge"); f.key:SetPoint("BOTTOMRIGHT", f.ic, "BOTTOMRIGHT", -1, 2)
    f.name = f:CreateFontString(nil, "OVERLAY", "GameFontNormal"); f.name:SetPoint("TOPLEFT", f.ic, "TOPRIGHT", 8, 0); f.name:SetPoint("RIGHT", -8, 0)
    f.name:SetJustifyH("LEFT"); f.name:SetWordWrap(false)
    f.why = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall"); f.why:SetPoint("TOPLEFT", f.name, "BOTTOMLEFT", 0, -4); f.why:SetPoint("RIGHT", -8, 0)
    f.why:SetJustifyH("LEFT"); f.why:SetWordWrap(true)
    f.fb = f:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall"); f.fb:SetPoint("BOTTOMLEFT", 8, 6); f.fb:SetPoint("RIGHT", -8, 0); f.fb:SetJustifyH("LEFT")
    f.fbIc = f:CreateTexture(nil, "OVERLAY"); f.fbIc:SetSize(14, 14); f.fbIc:SetPoint("BOTTOMRIGHT", -8, 5)
    f:SetScript("OnEnter", function(self)   -- 依据被截 → 悬停看全
        local s = R._sug
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:AddLine(ns.L("GI 手法 · 现在该按", "GI rotation - press now"), 1, 0.82, 0)
        if s then
            GameTooltip:AddLine(s.name .. (s.key and ("  [" .. s.key .. "]") or ""), 1, 1, 1)
            GameTooltip:AddLine(ns.L(s.why[1], s.why[2]), 0.8, 0.8, 0.8, true)
            if s.est then GameTooltip:AddLine(ns.L("部分条件是按施法推算的（客户端读不到）", "Some conditions are estimated from your casts"), 0.6, 0.6, 0.6, true) end
        end
        local T = R.Current()
        if T then GameTooltip:AddLine(ns.L("手法来源：", "Source: ") .. ns.L("GI 基础手法 · ", "GI basic - ") .. ns.L(T.name[1], T.name[2]), 0.6, 0.6, 0.6) end
        GameTooltip:AddLine(ns.L("右键永久关闭  ·  拖拽移动", "Right: close for good  ·  Drag: move"), 0.25, 0.9, 0.35)
        GameTooltip:Show()
    end)
    f:SetScript("OnLeave", function() GameTooltip:Hide() end)
    -- 11-17 用户「这些弹出的功能都确保能永久关闭」：钉板右键 = 关掉（存档 keysBoard = false，登录不再出；决策 HUD 挂在它下面，一起关）
    f:SetScript("OnMouseUp", function(_, mb) if mb == "RightButton" then GameTooltip:Hide(); R.Never() end end)
    local acc = 0
    f:SetScript("OnUpdate", function(self, el)
        acc = acc + el
        if acc < 0.1 then return end
        acc = 0
        R.Render(self)
    end)
    return f
end

function R.Render(f)
    f = f or board
    if not f then return end
    local s = R.Next()
    R._sug, R._sugAt = s, now()
    if s then
        f.ic:SetTexture((C_Spell and C_Spell.GetSpellTexture and C_Spell.GetSpellTexture(s.id)) or (GetSpellTexture and GetSpellTexture(s.id)) or "Interface\\Icons\\INV_Misc_QuestionMark")
        f.key:SetText(s.key and ns.KeysShortKey(s.key) or (s.onBar and "|cffff5555?|r" or ""))
        f.name:SetText(s.name .. (s.onBar and "" or ns.L("  |cffff5555不在条上|r", "  |cffff5555not on bars|r")))
        f.why:SetText(ns.L(s.why[1], s.why[2]))
        f.ic:SetDesaturated(false)
    else
        f.ic:SetTexture("Interface\\Icons\\INV_Misc_QuestionMark"); f.ic:SetDesaturated(true)
        f.key:SetText(""); f.name:SetText(ns.L("GI 手法", "GI rotation"))
        f.why:SetText(R.Current() and ns.L("现在没有该按的", "Nothing to press right now") or ns.L("这个职业的手法还没做", "No rotation for this class yet"))
    end
    -- 反馈：2.5 秒内显示刚才那一下对不对；平时显示本场一致率
    local fb = R._fb
    if fb and now() - fb.at < 2.5 then
        f.fbIc:SetTexture(fb.ok and "Interface\\RaidFrame\\ReadyCheck-Ready" or "Interface\\RaidFrame\\ReadyCheck-NotReady"); f.fbIc:Show()
        f.fb:SetText(fb.ok and string.format(ns.L("跟手法一致 · 连对 %d", "Matched - streak %d"), S.streak)
            or string.format(ns.L("你按了 %s，手法这里按 %s", "You pressed %s, rotation says %s"), fb.got or "?", fb.want or "?"))
    else
        f.fbIc:Hide()
        local n = S.fight.n
        f.fb:SetText(n > 0 and string.format(ns.L("本场跟手法一致 %d%%（%d 下）", "This fight: %d%% matched (%d casts)"), math.floor(S.fight.hit / n * 100 + 0.5), n) or "")
    end
end

-- 12-15 多轴仪表盘（KeysDash.lua，HOLD）开着时由它代替钉板：屏幕上只留一套（钉板不建 / 藏起来）；存档键 keysBoard 不变
function R.Shown()
    if ns.KeysDash and ns.KeysDash.Active() then return ns.KeysDash.Shown() end
    return board and board:IsShown() and true or false
end
function R.Toggle(on)
    if on == nil then on = not R.Shown() end
    ns.db.keysBoard = on and true or false
    if ns.KeysDash and ns.KeysDash.Active() then
        if board then board:Hide() end
        ns.KeysDash.Toggle(on)
        return on
    end
    if on then board = board or buildBoard(); board:Show() elseif board then board:Hide() end
    return on
end
function R.HideBoard() if board then board:Hide() end end
function R.Never()
    R.Toggle(false)
    if ns.KeysHud and ns.db.keysHud then ns.KeysHud.Toggle(false) end
    if ns.CloseHint then
        ns.CloseHint("keysBoard", ns.L("手法钉板已关闭（登录不再出）。找回：GI 菜单 → 设置 → 窗口与提醒「手法钉板」点「打开」，或职业 →「手法」页勾回来",
            "Rotation board closed. Bring it back: GI menu > Settings > Windows & alerts > Rotation board, or the Rotation page"))
    end
end
R._build = function() board = board or buildBoard(); return board end   -- 测试用
-- 11-12 重构第 1 期：钉板放回默认位置（存的位置一起清）；登记进设置页「窗口与提醒」
function R.ResetPos()
    if ns.db then ns.db.keysBoardPos = nil end
    if board then board:ClearAllPoints(); board:SetPoint("CENTER", 0, -180) end
    if ns.KeysDash and ns.KeysDash.ResetPos then ns.KeysDash.ResetPos() end
end
ns.RegisterWindow({ key = "keysBoard", order = 50, title = function() return ns.L("手法钉板", "Rotation board") end,
    state = function() return R.Shown() and ns.L("显示中", "Shown") or ns.L("已关闭", "Closed") end,
    actions = function()
        local on = R.Shown()
        return {
            { text = on and ns.L("关闭", "Hide") or ns.L("打开", "Show"), fn = function()
                R.Toggle(not on)
                if on and ns.KeysHud and ns.db.keysHud then ns.KeysHud.Toggle(false) end   -- 决策 HUD 锚在钉板下面，钉板关了它跟着关（同手法页勾选框）
            end },
            { text = ns.L("重置位置", "Reset position"), fn = function() R.ResetPos() end },
        }
    end })

-- ---------- 事件 ----------
local ev = CreateFrame("Frame")
pcall(ev.RegisterUnitEvent, ev, "UNIT_SPELLCAST_SUCCEEDED", "player")
for _, e in ipairs({ "PLAYER_REGEN_DISABLED", "PLAYER_REGEN_ENABLED", "PLAYER_DEAD", "SPELLS_CHANGED", "ACTIONBAR_SLOT_CHANGED", "UPDATE_BINDINGS",
    "PLAYER_TARGET_CHANGED", "PLAYER_ENTERING_WORLD", "CHARACTER_POINTS_CHANGED", "TRAIT_CONFIG_UPDATED", "PLAYER_TALENT_UPDATE" }) do pcall(ev.RegisterEvent, ev, e) end
ev:SetScript("OnEvent", function(_, e, a1, a2, a3)
    if e == "UNIT_SPELLCAST_SUCCEEDED" then pcall(onCast, a3)
    elseif e == "PLAYER_REGEN_DISABLED" then R.FightStart(); S.streak = 0
    elseif e == "PLAYER_REGEN_ENABLED" then
        local f = S.fight
        local r = R.FightEnd()
        -- 12-15 多轴仪表盘开着：复盘小窗代替聊天框这一句（只看自己，不发任何频道）
        if r and ns.KeysDash and ns.KeysDash.Active() then
            if ns.KeysDash.OnFightEnd then ns.KeysDash.OnFightEnd(r) end   -- 弹不弹由它按设置定（默认只首领战）
        elseif f.n >= 10 and board and board:IsShown() and not (ns.KeysDash and ns.KeysDash.RMode and ns.KeysDash.RMode() == "never") then
            ns.Print(string.format(ns.L("上一场跟手法一致 %d%%（%d 下）", "Last fight: %d%% matched the rotation (%d casts)"), math.floor(f.hit / f.n * 100 + 0.5), f.n))
        end
        S.cp = 0
    elseif e == "PLAYER_DEAD" then S.seal = nil
    elseif e == "SPELLS_CHANGED" or e == "CHARACTER_POINTS_CHANGED" or e == "TRAIT_CONFIG_UPDATED" or e == "PLAYER_TALENT_UPDATE" then R.ClearCache(); R._live = nil; if K.MainTreeReset then K.MainTreeReset() end
    elseif e == "ACTIONBAR_SLOT_CHANGED" or e == "UPDATE_BINDINGS" then R._live = nil
    elseif e == "PLAYER_ENTERING_WORLD" then
        if ns.db and ns.db.keysBoard then R.Toggle(true) end
    end
end)
ns.KeysRotChanged = function() R.ClearCache(); if ns.KeysHud then ns.KeysHud.ClearCache() end end
-- 11-13 第 4 期：_Class 晚于进世界才加载（存档开着钉板 / HUD 等，登录后条件加载）→ 进世界那一下错过了，补跑一次
ns.AddInit(function()
    if IsLoggedIn and IsLoggedIn() and ns.db and ns.db.keysBoard then R.Toggle(true) end
end)
