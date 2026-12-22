-- 无限「团本」页签：死亡记录（12-09，HOLD）—— 逻辑；界面在 DeathLogUI.lua
-- 用户 12-09 问「死亡记录，什么插件可以做到」→ 推荐 Details! / Death Note / WCL，提议做进 GI，用户「做」
--   · 只在团本副本（GetInstanceInfo 第 2 个返回 == "raid"）+ 总开关开着时注册 COMBAT_LOG_EVENT_UNFILTERED（_Raid 里只有这个文件注册），出团本注销
--   · 每个团队成员（按 GUID）一个环形缓冲：最多 25 条，快照只取死前 10 秒；记受到的伤害（来源 / 技能 / 数值 / 超杀 / 暴击 / 学派）、
--     受到的治疗（来源 / 技能 / 数值 / 过量）、获得 / 失去 DEBUFF；顺手记当时血量 %（拿不到就省略）
--   · UNIT_DIED（团队成员、不是猎人假死）→ 快照成一条死亡记录：时间、本场第几秒、死者、职业、致命一击、死前 10 秒总承伤 / 总治疗、
--     是否「被雷劈」（苍穹之怒：复用 BossWarn 的名字 / ID）、完整事件列表
--   · 分场：ENCOUNTER_START / END = 首领战；没有首领时按进战 / 脱战分段（小怪）
--   · 存储：会话内存最多 10 场；存档 ns.db.raidDeath.fights 只留最近 N 场首领战（设置 1 / 3 / 5，默认 3），每场最多 40 条死亡
--   ⛔ 不发言（只有「复制成文本」框，玩家自己复制）；不建 OnUpdate；CLEU 回调先查「是不是团队成员」，不是直接 return；缓冲槽位复用不新建表
-- 存档：ns.db.raidDeath = { on（nil = 开）, keep（1 / 3 / 5，nil = 3）, fights = { 首领战… } }
--   一场 = { b = 名字, boss = true, eid, zn = 副本, at = time(), ok = 击杀 true / 团灭 false, d = { 死亡… }, more = 超 40 条没记的数 }
--   一条死亡 = { at, ft = 本场第几秒, n = 全名, c = 职业 token, kb = { 来源, 技能, 数值, 超杀 }, dm = 承伤, hl = 治疗, wr = 被雷劈, ev = { 事件… } }
--   一条事件 = { 相对死亡秒数, 种类（1 伤害 / 2 治疗 / 3 得 DEBUFF / 4 掉 DEBUFF）, 来源, 技能, 数值, 超杀（治疗 = 过量）, 暴击, 学派, 血量% }
local _, ns = ...; ns = _G.GearInsightForever or ns
local R = ns.Raid
local API = R.API
local L = function(a, b) return ns.L(a, b) end

local DL = {}
R.DL = DL
DL.MAX, DL.WIN, DL.CAP, DL.SESSION = 25, 10, 40, 10
local members, cur, lastCur, fr, CLEU, cleuReg = {}, nil, nil, nil, nil, false
local seenRecap, pendingDM, dmFights, dmRetry = {}, {}, {}, nil
DL.members = members
DL.fights = {}

local function sec(v) return v ~= nil and ns.Secret and ns.Secret(v) end
local function num(v) if sec(v) or type(v) ~= "number" then return nil end return v end
local function str(v) if sec(v) or type(v) ~= "string" or v == "" then return nil end return v end

function DL.DB() local d = ns.db.raidDeath; if type(d) ~= "table" then d = {}; ns.db.raidDeath = d end; return d end
function DL.On() return DL.DB().on ~= false end
function DL.Keep() local k = tonumber(DL.DB().keep); return (k == 1 or k == 5) and k or 3 end
local function now() return (GetTime and GetTime()) or API.now() end
function DL.InRaid()
    if not GetInstanceInfo then return false end
    local ok, _, t = pcall(GetInstanceInfo)
    return ok and t == "raid"
end
local function uname(u)
    local ok, n = pcall(GetUnitName, u, true)
    if not ok or type(n) ~= "string" or n == "" or (ns.Secret and ns.Secret(n)) then return nil end
    return R.Short(n)
end

-- 苍穹之怒（BossWarn 的名字表 + 第一次认出时记下的 spellId；经典客户端 CLEU 的 spellId 可能是 0，主要靠名字）
local function wrath(n, sid)
    local B = R.BW
    if not B then return false end
    if n and B.NAMES[n] then return true end
    if sid and sid ~= 0 then local ids = B.DB().ids; return type(ids) == "table" and ids[sid] ~= nil end
    return false
end
DL.Wrath = wrath

-- 团队成员表（GUID → 成员）：进团本 / GROUP_ROSTER_UPDATE 重建；同一个 GUID 沿用原来那张表（缓冲不丢）
local function add(new, u)
    local ok, g = pcall(UnitGUID or error, u)
    g = ok and str(g) or nil
    if not g or new[g] then return end
    local m = members[g] or { b = {}, h = 0, k = 0 }
    m.u = u
    m.n = uname(u) or m.n or "?"
    local ok2, _, c = pcall(UnitClass or error, u)
    m.c = (ok2 and str(c)) or m.c
    new[g] = m
end
function DL.Roster()
    local new = {}
    add(new, "player")
    if API.inRaid() then
        for i = 1, math.min(tonumber(GetNumGroupMembers and GetNumGroupMembers()) or 0, 40) do add(new, "raid" .. i) end
    else
        for i = 1, 4 do add(new, "party" .. i) end
    end
    members = new
    DL.members = new
end

local function hp(u)
    if not (u and UnitHealthMax and UnitHealth) then return nil end
    local ok1, mx = pcall(UnitHealthMax, u)
    mx = ok1 and num(mx) or nil
    if not mx or mx <= 0 then return nil end
    local ok2, h = pcall(UnitHealth, u)
    h = ok2 and num(h) or nil
    if not h then return nil end
    return math.floor(h * 100 / mx + 0.5)
end
-- 写一条：槽位表复用（满 25 条转回第 1 格覆盖最旧的）
local function push(m, t, k, src, sp, amt, ok, crit, sch)
    local i = m.h % DL.MAX + 1
    m.h = i
    local e = m.b[i]
    if not e then e = {}; m.b[i] = e end
    e[1], e[2], e[3], e[4], e[5], e[6], e[7], e[8], e[9] = t, k, src, sp, amt, ok, crit, sch, hp(m.u)
    if m.k < DL.MAX then m.k = m.k + 1 end
end
DL.Push = push
-- 缓冲里还算数的（死前 10 秒内），旧 → 新；测试 / 快照用
function DL.Recent(m, T)
    local out = {}
    for j = 0, m.k - 1 do
        local e = m.b[(m.h - 1 - j) % DL.MAX + 1]
        if not e or e[1] < T - DL.WIN then break end
        table.insert(out, 1, e)
    end
    return out
end

local DMG = { SWING_DAMAGE = 1, SPELL_DAMAGE = 2, RANGE_DAMAGE = 2, SPELL_PERIODIC_DAMAGE = 2, ENVIRONMENTAL_DAMAGE = 3, SPELL_INSTAKILL = 4 }
local HEAL = { SPELL_HEAL = true, SPELL_PERIODIC_HEAL = true }
local ENV = { Falling = { "摔落", "Falling" }, Drowning = { "溺水", "Drowning" }, Fatigue = { "疲劳", "Fatigue" }, Fire = { "火焰", "Fire" }, Lava = { "熔岩", "Lava" }, Slime = { "软泥", "Slime" } }
local MELEE = L("近战", "Melee")
local function over(x) x = tonumber(x); return x and x > 0 and x or nil end

-- 猎人假死：UnitIsFeignDeath，拿不到再看 BUFF（假死 / Feign Death / 5384）
local FD = { ["假死"] = true, ["Feign Death"] = true }
local function feign(m)
    local u = m.u
    if not u then return false end
    if UnitIsFeignDeath then
        local ok, r = pcall(UnitIsFeignDeath, u)
        if ok and r then return true end
    end
    if m.c ~= "HUNTER" then return false end
    local CU = C_UnitAuras
    for i = 1, 40 do
        local n, sid
        if CU and CU.GetAuraDataByIndex then
            local ok, a = pcall(CU.GetAuraDataByIndex, u, i, "HELPFUL")
            if not ok or type(a) ~= "table" then break end
            n, sid = a.name, a.spellId
        else
            local f = UnitBuff or UnitAura
            if not f then break end
            local ok, a1, _, _, _, _, _, _, _, _, s = pcall(f, u, i, "HELPFUL")
            if not ok or not a1 then break end
            n, sid = a1, s
        end
        if FD[n] or tonumber(sid) == 5384 then return true end
    end
    return false
end
DL.Feign = feign

local function newFight(boss, name, eid)
    return { b = name or L("小怪", "Trash"), boss = boss or nil, eid = eid, zn = API.zoneName(), at = API.now(), t0 = now(), d = {} }
end
-- 存档：只留最近 N 场首领战（不含模拟），会话内存最多 10 场
function DL.Save()
    local keep, out = DL.Keep(), {}
    while #DL.fights > DL.SESSION do table.remove(DL.fights) end
    for _, f in ipairs(DL.fights) do
        if f.boss and not f.test and #out < keep then out[#out + 1] = f end
    end
    DL.DB().fights = out
end

local function attachDeath(f, d)
    if #f.d >= DL.CAP then f.more = (f.more or 0) + 1; return nil end
    table.insert(f.d, 1, d)
    if f.d[1] == d and #f.d == 1 then
        local seen
        for _, x in ipairs(DL.fights) do if x == f then seen = true end end
        if not seen then table.insert(DL.fights, 1, f) end
    end
    DL.Save()
    if DL.UI and DL.UI.OnNew then pcall(DL.UI.OnNew, f, d) end
    return d
end

-- 死了：缓冲快照成一条死亡记录（f = 记进哪一场；模拟时传进来）
function DL.Snap(m, T, f)
    local ev, kb, dm, hl, wr = {}, nil, 0, 0, m.wrOn and true or (m.wrOff and T - m.wrOff <= 1.5) or false
    for _, e in ipairs(DL.Recent(m, T)) do
        local k = e[2]
        ev[#ev + 1] = { math.floor((e[1] - T) * 10 + 0.5) / 10, k, e[3], e[4], e[5], e[6], e[7], e[8], e[9] }
        if k == 1 then
            dm = dm + (tonumber(e[5]) or 0)
            kb = e
        elseif k == 2 then
            hl = hl + math.max(0, (tonumber(e[5]) or 0) - (tonumber(e[6]) or 0))
        end
        if k == 1 and wrath(e[4]) then wr = true end   -- 死前 10 秒挨过雷（劈到别人时溅到的也算）
    end
    local d = { at = API.now(), ft = math.max(0, math.floor(T - (f.t0 or T) + 0.5)), n = m.n, c = m.c, dm = dm, hl = hl, wr = wr or nil, ev = ev }
    if kb then d.kb = { kb[3], kb[4], kb[5], kb[6] } end
    m.h, m.k, m.wrOn, m.wrOff = 0, 0, nil, nil
    return attachDeath(f, d)
end

-- 12-17 GI-484：《无限》（16001 / 12.0 引擎）COMBAT_LOG_EVENT_UNFILTERED 对插件受限，正常打永远收不到 CLEU。
--   改用暴雪官方 12.0 接口 C_DamageMeter（Enum.DamageMeterType.Deaths）+ C_DeathRecap.GetRecapEvents(deathRecapID)：
--   · deathRecapID 战斗中也非机密、每条死亡唯一 → 按 rid 去重，同一人战复/复生再死也能两条都记；
--   · 战斗中若回放事件/名字/时间返回机密值 → 暂存 pendingDM，脱战（ENCOUNTER_END / PLAYER_REGEN_ENABLED + 延迟补拉）或打开页面时解出明文写入。
local function inCombat() return InCombatLockdown and InCombatLockdown() and true or false end
local function dmReady()
    return C_DamageMeter and Enum and Enum.DamageMeterType and Enum.DamageMeterType.Deaths
        and (C_DamageMeter.GetCombatSessionFromType or C_DamageMeter.GetCombatSessionFromID) and true or false
end
local function cleuAllowed()
    if not CLEU or dmReady() then return false end
    if C_EventUtils and C_EventUtils.IsEventRestricted then
        local ok, r = pcall(C_EventUtils.IsEventRestricted, "COMBAT_LOG_EVENT_UNFILTERED")
        if ok and r then return false end
    end
    return true
end
local function recapToDeath(rid, info, force)
    local raw, secretHit
    if C_DeathRecap and C_DeathRecap.GetRecapEvents then
        local ok, r = pcall(C_DeathRecap.GetRecapEvents, rid)
        if ok and type(r) == "table" and #r > 0 then raw = r end
    end
    if not raw then
        if not force then return nil, "empty" end
    else
        for i = 1, #raw do
            local e = raw[i]
            if type(e) == "table" and (sec(e.event) or sec(e.amount) or sec(e.spellName) or sec(e.timestamp)) then
                secretHit = true; break
            end
        end
        if secretHit and not force then return nil, "secret" end
    end
    local maxHP
    if C_DeathRecap and C_DeathRecap.GetRecapMaxHealth then
        local ok, mh = pcall(C_DeathRecap.GetRecapMaxHealth, rid)
        maxHP = ok and num(mh) or nil
        if maxHP and maxHP <= 0 then maxHP = nil end
    end
    local ev, kb, dm, hl, wr = {}, nil, 0, 0, false
    if raw then
        local deathT
        for i = 1, #raw do
            local et = type(raw[i]) == "table" and num(raw[i].timestamp)
            if et and (not deathT or et > deathT) then deathT = et end
        end
        for i = #raw, 1, -1 do
            local e = raw[i]
            if type(e) == "table" then
                local et = num(e.timestamp)
                if not (et and deathT and et < deathT - DL.WIN) then
                    local evType = str(e.event) or ""
                    local isHeal = HEAL[evType] and true or false
                    local dt = (et and deathT) and (math.floor((et - deathT) * 10 + 0.5) / 10) or 0
                    if dt > 0 then dt = 0 end
                    local sN = str(e.sourceName)
                    local spId = num(e.spellId)
                    local spName = str(e.spellName)
                    if not spName then
                        if evType == "SWING_DAMAGE" then spName = MELEE
                        elseif evType == "ENVIRONMENTAL_DAMAGE" then
                            local ex = ENV[str(e.environmentalType) or ""]
                            spName = ex and L(ex[1], ex[2]) or L("环境", "Environment")
                            sN = sN or spName
                        elseif spId and ns.SpellNameRaw then
                            spName = str(ns.SpellNameRaw(spId))
                        end
                    end
                    spName = spName or (isHeal and L("治疗", "Heal") or L("未知", "Unknown"))
                    local amt = num(e.amount) or 0
                    local okVal = isHeal and over(num(e.overhealing)) or over(num(e.overkill))
                    local crit = (not sec(e.critical) and e.critical) and true or nil
                    local sch = num(e.school)
                    local chp = num(e.currentHP)
                    local hpPct = (chp and maxHP) and math.min(100, math.max(0, math.floor(chp * 100 / maxHP + 0.5))) or nil
                    local row = { dt, isHeal and 2 or 1, sN, spName, amt, okVal, crit, sch, hpPct }
                    ev[#ev + 1] = row
                    if isHeal then
                        hl = hl + math.max(0, amt - (okVal or 0))
                    else
                        dm = dm + amt
                        kb = row
                        if wrath(spName, spId) then wr = true end
                    end
                end
            end
        end
    end
    local f = info.f or cur or lastCur
    if not f then f = newFight(false); cur = f end
    local T = now()
    local ft = info.dt or math.max(0, math.floor((info.seenAt or T) - (f.t0 or T) + 0.5))
    local d = { at = info.at or API.now(), ft = math.max(0, math.floor(ft + 0.5)), n = info.n or "?", c = info.c, dm = dm, hl = hl, wr = wr or nil, ev = ev }
    if kb then d.kb = { kb[3], kb[4], kb[5], kb[6] } end
    seenRecap[rid] = true
    pendingDM[rid] = nil
    return attachDeath(f, d)
end
local function ingestDM(session, f, sid)
    if type(session) ~= "table" or type(session.combatSources) ~= "table" then return end
    local combat = inCombat()
    for _, src in ipairs(session.combatSources) do
        if type(src) == "table" then
            local rid = num(src.deathRecapID)
            if rid and rid > 0 and not seenRecap[rid] then
                local g = str(src.sourceGUID)
                local m = g and members[g]
                local isFeign = m and feign(m)
                if not isFeign then
                    local nm = str(src.name)
                    nm = (nm and R.Short(nm)) or (m and m.n)
                    local cls = str(src.classFilename) or (m and m.c)
                    local dt = num(src.deathTimeSeconds)
                    local info = pendingDM[rid] or { f = f, sid = sid, seenAt = now(), at = API.now(), tries = 0 }
                    if nm then info.n = nm end
                    if cls then info.c = cls end
                    if dt then info.dt = dt end
                    if f and not info.f then info.f = f end
                    pendingDM[rid] = info
                    if info.n and not combat then
                        recapToDeath(rid, info, false)
                    end
                end
            end
        end
    end
end
function DL.PullDM(reason)
    if not (DL.active and dmReady()) then return end
    local dt = Enum.DamageMeterType.Deaths
    local combat = inCombat()
    -- 1. 当前战斗会话
    if C_DamageMeter.GetCombatSessionFromType and Enum.DamageMeterSessionType and Enum.DamageMeterSessionType.Current ~= nil then
        local ok, s = pcall(C_DamageMeter.GetCombatSessionFromType, Enum.DamageMeterSessionType.Current, dt)
        if ok and s then ingestDM(s, cur or lastCur, nil) end
    end
    -- 2. 脱战后扫历史会话（补齐战斗中漏掉或重载前未解的死亡）
    if not combat and C_DamageMeter.GetAvailableCombatSessions and C_DamageMeter.GetCombatSessionFromID then
        local ok, list = pcall(C_DamageMeter.GetAvailableCombatSessions)
        if ok and type(list) == "table" then
            local n = #list
            for i = math.max(1, n - DL.SESSION + 1), n do
                local meta = list[i]
                local sid = type(meta) == "table" and num(meta.sessionID)
                if sid then
                    local ok2, s = pcall(C_DamageMeter.GetCombatSessionFromID, sid, dt)
                    if ok2 and type(s) == "table" and type(s.combatSources) == "table" and #s.combatSources > 0 then
                        local f = dmFights[sid]
                        if not f then
                            local nm = str(meta.name)
                            if lastCur and lastCur.boss and (not nm or nm == lastCur.b) and not lastCur._sid then
                                f = lastCur; f._sid = sid
                            else
                                f = newFight(nm ~= nil, nm or L("团本战斗", "Raid fight"))
                                f._sid = sid
                            end
                            dmFights[sid] = f
                        end
                        ingestDM(s, f, sid)
                    end
                end
            end
        end
    end
    -- 3. 脱战后解出所有待决 pendingDM（最多重试 4 次，超过后即使回放拿不到也照样记下死亡行）
    if not combat then
        local rem = {}
        for rid, info in pairs(pendingDM) do rem[#rem + 1] = { rid, info } end
        for _, pair in ipairs(rem) do
            local rid, info = pair[1], pair[2]
            if not seenRecap[rid] then
                info.tries = (info.tries or 0) + 1
                if info.n or info.tries >= 4 then
                    recapToDeath(rid, info, info.tries >= 4)
                end
            end
        end
    end
end
local function scheduleDM()
    if dmRetry or not (C_Timer and C_Timer.After) then return end
    dmRetry = true
    C_Timer.After(0.8, function()
        dmRetry = nil
        if DL.active then pcall(DL.PullDM, "delay1") end
        if next(pendingDM) and C_Timer and C_Timer.After then
            C_Timer.After(2.0, function() if DL.active then pcall(DL.PullDM, "delay2") end end)
        end
    end)
end

local function died(g)
    local m = members[g]
    if not m or feign(m) then return end
    if not cur then cur = newFight(false) end
    DL.Snap(m, now(), cur)
end

-- COMBAT_LOG_EVENT_UNFILTERED：先查目标是不是团队成员，不是直接 return（不建表、不拼字符串）
local function onLog()
    local _, sub, _, _, sN, _, _, dG, _, _, _, a1, a2, a3, a4, a5, a6, a7, a8, a9, a10 = CLEU()
    local m = members[dG]
    if not m then return end
    local d = DMG[sub]
    if d then
        local t = now()
        if d == 1 then push(m, t, 1, sN, MELEE, a1, over(a2), a7 and true or nil, a3)
        elseif d == 2 then push(m, t, 1, sN, a2, a4, over(a5), a10 and true or nil, a6 or a3)
        elseif d == 3 then local x = ENV[a1]; push(m, t, 1, x and L(x[1], x[2]) or tostring(a1 or ""), x and L(x[1], x[2]) or L("环境", "Environment"), a2, over(a3), a8 and true or nil, a4)
        else push(m, t, 1, sN, a2, 0, nil, nil, a3) end
    elseif HEAL[sub] then
        push(m, now(), 2, sN, a2, a4, over(a5), a7 and true or nil, a3)
    elseif sub == "SPELL_AURA_APPLIED" or sub == "SPELL_AURA_REMOVED" then
        if a4 ~= "DEBUFF" then return end
        local t, on = now(), sub == "SPELL_AURA_APPLIED"
        push(m, t, on and 3 or 4, sN, a2, nil, nil, nil, a3)
        if wrath(a2, a1) then if on then m.wrOn = true else m.wrOn, m.wrOff = nil, t end end
    elseif sub == "UNIT_DIED" then
        died(dG)
    end
end
DL.OnLog = onLog

-- 12-12 战斗日志订阅（团长指挥引擎要「图腾被召唤 / 小怪死了」，⛔ 全插件只有这一处监听战斗日志，别处一律走这里）：
--   DL.Sub(fn) / DL.Unsub(fn)：fn(CombatLogGetCurrentEventInfo 的全部返回)。只在团本副本里、有订阅者时分发，每个订阅者 pcall 包住；
--   死亡记录关着但有订阅者 → 只注册战斗日志这一个事件（不记死亡、不分场），没人订了 / 出本就注销。死亡记录自己的行为不变。
local subs, nsub = {}, 0
DL.subs = subs
local function fan(...)
    for fn in pairs(subs) do pcall(fn, ...) end
end
function DL.SyncSub()
    if not fr then return end
    local want = (not DL.active) and nsub > 0 and DL.InRaid() and cleuAllowed() and true or false
    if want == (DL.subOnly or false) then return end
    DL.subOnly = want
    if want then
        if not cleuReg then cleuReg = true; pcall(fr.RegisterEvent, fr, "COMBAT_LOG_EVENT_UNFILTERED") end
    elseif cleuReg and not DL.active then
        cleuReg = false; pcall(fr.UnregisterEvent, fr, "COMBAT_LOG_EVENT_UNFILTERED")
    end
end
function DL.Sub(fn)
    if type(fn) ~= "function" or subs[fn] then return end
    subs[fn] = true; nsub = nsub + 1
    DL.SyncSub()
end
function DL.Unsub(fn)
    if not subs[fn] then return end
    subs[fn] = nil; nsub = nsub - 1
    DL.SyncSub()
end
function DL.SubCount() return nsub end

-- 进出团本 / 开关改了：团本里才注册战斗统计 / 分场事件（CLEU 仅在未受限客户端注册）
local EVS = { "GROUP_ROSTER_UPDATE", "ENCOUNTER_START", "ENCOUNTER_END", "PLAYER_REGEN_DISABLED", "PLAYER_REGEN_ENABLED", "DAMAGE_METER_COMBAT_SESSION_UPDATED" }
function DL.Zone()
    if not fr then return end
    local on = DL.On() and DL.InRaid() and true or false
    if on == DL.active then DL.SyncSub() return end
    DL.active = on
    local f = on and fr.RegisterEvent or fr.UnregisterEvent
    for _, e in ipairs(EVS) do pcall(f, fr, e) end
    if on and cleuAllowed() then
        if not cleuReg then cleuReg = true; pcall(fr.RegisterEvent, fr, "COMBAT_LOG_EVENT_UNFILTERED") end
    elseif cleuReg then
        cleuReg = false; pcall(fr.UnregisterEvent, fr, "COMBAT_LOG_EVENT_UNFILTERED")
    end
    if on then DL.Roster(); pcall(DL.PullDM, "zone") else members = {}; DL.members = members; cur = nil; lastCur = nil end
    DL.subOnly = nil
    DL.SyncSub()
end

local function onEvent(_, e, a, b, _, _, x)
    if e == "COMBAT_LOG_EVENT_UNFILTERED" then
        if nsub > 0 and (DL.active or DL.subOnly) then fan(CLEU()) end
        if DL.active then onLog() end
        return
    end
    if e == "PLAYER_ENTERING_WORLD" or e == "ZONE_CHANGED_NEW_AREA" then DL.Zone() return end
    if not DL.active then return end
    if e == "DAMAGE_METER_COMBAT_SESSION_UPDATED" then pcall(DL.PullDM, "dm")
    elseif e == "GROUP_ROSTER_UPDATE" then DL.Roster()
    elseif e == "ENCOUNTER_START" then
        cur = newFight(true, type(b) == "string" and b ~= "" and b or L("首领", "Boss"), a)
        lastCur = cur
    elseif e == "ENCOUNTER_END" then
        if cur and cur.boss then cur.ok = x == 1 or x == true; DL.Save() end
        lastCur = cur or lastCur
        cur = nil
        pcall(DL.PullDM, "enc_end"); scheduleDM()
    elseif e == "PLAYER_REGEN_DISABLED" then if not cur then cur = newFight(false); lastCur = cur end
    elseif e == "PLAYER_REGEN_ENABLED" then
        local dead = UnitIsDeadOrGhost and UnitIsDeadOrGhost("player")
        if cur and not cur.boss and not dead then lastCur = cur; cur = nil end
        pcall(DL.PullDM, "regen"); scheduleDM()
    end
end
function DL.Cur() return cur end

function DL.Clear()
    DL.fights = {}
    DL.DB().fights = {}
    pendingDM = {}; dmFights = {}; lastCur = nil
    if DL.UI and DL.UI.OnNew then pcall(DL.UI.OnNew) end
end

-- 「模拟一次」：假队友「测试 队友」挨了几下、吃了两口奶、中了苍穹之怒被劈死（不进团本也能看界面；不进存档、不发言）
function DL.Test()
    local T = now()
    local boss = L("班达拉尔", "Bandalar")
    local f = { b = L("模拟 · 班达拉尔", "Test · Bandalar"), boss = true, test = true, zn = L("海加尔山", "Hyjal Summit"), at = API.now(), t0 = T - 83, d = {} }
    local m = { b = {}, h = 0, k = 0, n = L("测试 队友", "Test Mate"), c = "WARRIOR" }
    local W = L("苍穹之怒", "Heaven's Wrath")
    local pr = L("测试 牧师", "Test Priest")
    push(m, T - 14, 1, boss, MELEE, 1500, nil, nil, 1)   -- 超过 10 秒：不进快照
    push(m, T - 9.1, 1, boss, MELEE, 2100, nil, nil, 1)
    push(m, T - 7.4, 2, pr, L("快速治疗", "Flash Heal"), 1800, 300, nil, 2)
    push(m, T - 6.2, 3, boss, W, nil, nil, nil, 8)
    push(m, T - 4.8, 1, boss, MELEE, 3300, nil, true, 1)
    push(m, T - 3.0, 2, pr, L("恢复", "Renew"), 600, nil, nil, 2)
    push(m, T - 1.6, 1, boss, MELEE, 1900, nil, nil, 1)
    push(m, T - 0.1, 4, boss, W, nil, nil, nil, 8)
    push(m, T, 1, boss, W, 5230, 1200, nil, 8)
    local hpv = { 100, 81, 96, 96, 62, 70, 41, 41, 0 }
    for i = 1, m.k do m.b[i][9] = hpv[i] end
    m.wrOff = T - 0.1
    for i = #DL.fights, 1, -1 do if DL.fights[i].test then table.remove(DL.fights, i) end end
    local U = DL.UI
    if U then U.sel, U.off, U.toff = nil, 0, 0 end
    local d = DL.Snap(m, T, f)
    if U then U.sel = d; if U.OnNew then pcall(U.OnNew) end end
    return d, f
end

function DL.Init()
    local d = DL.DB()
    DL.fights = {}
    if type(d.fights) == "table" then for _, f in ipairs(d.fights) do if type(f) == "table" and type(f.d) == "table" then DL.fights[#DL.fights + 1] = f end end end
    DL.Save()
    CLEU = CombatLogGetCurrentEventInfo
    if not CLEU and not dmReady() then return end
    fr = CreateFrame("Frame")
    DL.frame = fr
    API.regEvents(fr, { "PLAYER_ENTERING_WORLD", "ZONE_CHANGED_NEW_AREA" })
    fr:SetScript("OnEvent", onEvent)
    DL.Zone()
end

-- 职业显示：ns.CLASS_COLOR / classCn 的键是 "Warrior"（UnitClass 第 2 个返回是 "WARRIOR"）
function DL.ClassKey(c) c = tostring(c or ""); return c:sub(1, 1) .. c:sub(2):lower() end
function DL.ClassName(c)
    local k = DL.ClassKey(c)
    local cn = ns.Data and ns.Data.classCn and ns.Data.classCn[k]
    return L(cn or k, k)
end
function DL.Colored(n, c)
    local col = ns.CLASS_COLOR and ns.CLASS_COLOR[DL.ClassKey(c)]
    return col and ("|cff" .. col .. tostring(n) .. "|r") or tostring(n)
end
local SCH = { [1] = { "物理", "Physical" }, [2] = { "神圣", "Holy" }, [4] = { "火焰", "Fire" }, [8] = { "自然", "Nature" }, [16] = { "冰霜", "Frost" }, [32] = { "暗影", "Shadow" }, [64] = { "奥术", "Arcane" } }
function DL.School(s) local x = SCH[tonumber(s) or 0]; return x and L(x[1], x[2]) or nil end
function DL.KB(d)
    local k = d.kb
    if not k then return L("（没记到伤害）", "(no damage logged)") end
    local s = tostring(k[2] or "?") .. " " .. tostring(k[3] or 0)
    if k[4] then s = s .. string.format(L("（超杀 %s）", " (overkill %s)"), tostring(k[4])) end
    return s
end
-- 「复制成文本」：一行（玩家自己复制去贴；⛔ 插件不发）
function DL.Text(d, f)
    local s = string.format(L("[死亡] %s（%s）%s 第%d秒 · 致命：%s%s · 死前10秒 承伤 %d / 治疗 %d", "[Death] %s (%s) %s @%ds · killing blow: %s%s · last 10s taken %d / healed %d"),
        tostring(d.n), DL.ClassName(d.c), tostring(f and f.b or ""), tonumber(d.ft) or 0, DL.KB(d),
        d.kb and d.kb[1] and string.format(L("（%s）", " (%s)"), tostring(d.kb[1])) or "", tonumber(d.dm) or 0, tonumber(d.hl) or 0)
    if d.wr then s = s .. L(" · 被雷劈（苍穹之怒）", " · Heaven's Wrath") end
    local ev, tail = d.ev or {}, {}
    for i = math.max(1, #ev - 4), #ev do
        local e = ev[i]
        local sign = e[2] == 1 and "-" or e[2] == 2 and "+" or ""
        tail[#tail + 1] = string.format("%.1fs %s%s", e[1], tostring(e[4] or ""), (e[2] == 1 or e[2] == 2) and (" " .. sign .. tostring(e[5] or 0)) or (e[2] == 3 and " +DEBUFF" or " -DEBUFF"))
    end
    if #tail > 0 then s = s .. " | " .. table.concat(tail, ", ") end
    return s
end
