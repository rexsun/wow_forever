-- 无限 · 团长指挥 · 战斗中的事件引擎（12-12 第 2 批，HOLD）—— 只解释规则，不带任何副本数据
-- 规则 = 副本模块里每个首领的 fight（data/forever_raid_deeps.json → 生成器校验 → 构建函数），字段：
--   npc = { 首领的 NPC ID… }   drill = 演练跑多少秒   berserk = 硬狂暴秒数
--   timers = { { k, id, ev = "s" 读条开始 | "c" 施放成功, first = 首次, every = 间隔, from = { { 触发技能, { 之后几秒… } } },
--                who = 谁看得到这条, bar = false 只在读条时提示不出倒计时（WCL 回放误差大的）, warn = { 提前几秒, 受众, { 中, 英 } } } }
--   cycle  = { len = 一轮多长, steps = { { k, id, 轮内时间, 首轮时间? } } }      循环时间轴：见到读条就重新对齐
--   casts  = { { id, ev, who, t = { 中, 英 }, big, nth = 一串里的第几下, rot = 岗位里的人轮流 } }
--   auras  = { { k, id, on = "tanks" | "raid", row = 面板层数行的名字, at = 数值岗位 key（到这个层数提醒）, only, stop_hp,
--                me = 到层数给本人, gain = 刚中给本人, other = { 受众, 文案 }（{name} {n}）, drill = 演练怎么模拟 } }
--   hp     = { { pct, at = 提前到几 % 就说, pre = { 几 %, 文案 {x} }, who, t, big } }
--   twin   = { npcs = { 甲, 乙 }, delay = 一只死后几秒另一只狂暴, zh, en }
--   log    = { { ev = "summon" | "died", npc, who, t, drill } }     要战斗日志的：经 R.DL.Sub 订阅（⛔ 这里不注册战斗日志事件）
--   calls  = 首领专属的团长口令（RaidCmdCall.lua 用）
-- 受众：all / tank / curtank（首领现在打的是我）/ offtank / heal / dps / mt / ot / p:<岗位> / disp:<驱散类> / self（被点名的人）/ lead，逗号 = 或。
--   岗位来自任务分配（团长同步的优先，没有用我自己排的）；没有分配 = 按团队职责 / 天赋兜底。
-- 事件来源：ENCOUNTER_START / END（引擎主文件转过来）、脱战进战兜底（boss1 的 NPC ID 对得上）、
--   UNIT_SPELLCAST_START / SUCCEEDED（boss1~5，另认 target / focus）、UNIT_HEALTH（boss1~5）、UNIT_AURA（自己和团员）。
--   这四个单位事件只在打首领期间注册，打完就注销；一个 0.2 秒的 C_Timer 定时器推进倒计时，打完取消。
-- 归一化入口（真事件 / 演练 / 测试回放都走这几个）：F.Start(key, opt) F.Cast(ev, id, t) F.Stack(k, 名字, 层数, 是不是我) F.Hp(pct, t, npc) F.Log(ev, npc) F.Stop()
-- 第 3 批（协调，12-12）：marks 自动标记 / rot 减伤轮转 / slow 减速监控 / twin.gap 血量差 / late 狂暴进度 / recap 机制复盘
--   这些规则由 RaidCmdCoord.lua（RC.Coord）解释；这里只在各归一化入口转一下（co("Begin" | "Cast" | "Stack" | "Hp" | "Log" | "Tick" | "End" | "View")）。
--   ⛔ 这里读到的队友层数只放在这一场的内存里（F.st），打完整张丢掉：不存档、不上传、不做统计、不打分不排名
-- ⛔ 不建逐帧刷新；读到的血量 / 光环 / GUID 先过 ns.Secret，机密值 = 那一项不显示；战斗中不建受保护框体
local _, ns = ...; ns = _G.GearInsightForever or ns
local L = function(a, b) return ns.L(a, b) end
local RC = ns.RaidCmd
if type(RC) ~= "table" then return end
local R = ns.Raid
local API, A, M = R.API, R.ASG, R.CMD
local S = ns.RaidScan
local F = {}
RC.Fight = F
F.TICK = 0.2
F.MAXLEN = 900      -- 一场最长（没收到结束事件的兜底）
F.out = {}          -- 这一场出过的提示（最多 30 条，只在内存，打完 / 关引擎清掉）

local function clock() return (GetTime and GetTime()) or API.now() end
local function sec(v) return ns.Secret and ns.Secret(v) end
local function npcOf(u)
    local ok, g = pcall(UnitGUID, u)
    if not ok or sec(g) or type(g) ~= "string" then return nil end
    return tonumber(g:match("^%a+%-%d+%-%d+%-%d+%-%d+%-(%d+)"))
end
local function fill(s, v) return (s:gsub("{(%a+)}", function(k) return v and v[k] ~= nil and tostring(v[k]) or nil end)) end
function F.T() local st = F.st; return st and (clock() - st.g0) * st.speed or 0 end
function F.Probe(k, pred, t) if F.probe then F.probe(k, pred, t) end end
-- 转给协调部件（RaidCmdCoord.lua）；它出错不能带倒事件引擎
local function co(fn, ...)
    local Co = RC.Coord
    if not (Co and Co[fn]) then return end
    local ok, err = pcall(Co[fn], ...)
    if not ok then RC.lastErr = err end
end

-- ---------- 受众 ----------
function F.Roles(key)
    local st = F.st
    if st and st.key == key and st.roles then return st.roles end
    local set, me = { all = 1 }, API.me()
    local a = RC.Asg(key)
    if a then
        local list, tank = RC.Roles(me, a)
        for _, r in ipairs(list) do set[r.key] = r.i or 1 end
        if tank then set.tank = 1 end
    else
        local ok, pool = pcall(A.Pool)
        local p = ok and type(pool) == "table" and A.Find(pool, me)
        set[p and p.r or "dps"] = 1
    end
    set.asg = a
    if st and st.key == key then st.roles = set end
    return set
end
function F.Tanking()
    for i = 1, 5 do
        local ok, v = pcall(UnitIsUnit, "boss" .. i .. "target", "player")
        if ok and not sec(v) and v then return true end
    end
    return false
end
function F.ForMe(who, ctx, key)
    local st = F.st
    key = key or (st and st.key)
    local set = key and F.Roles(key) or { all = 1 }
    local drill = st and st.drill
    for w in tostring(who or "all"):gmatch("[^,]+") do
        if w == "all" or (w ~= "asg" and set[w]) then return true end
        if w == "curtank" and set.tank and (drill or F.Tanking()) then return true end
        if w == "offtank" and set.tank and (drill or not F.Tanking()) then return true end
        if w == "self" and ctx and ctx.me then return true end
        if w == "lead" and A.CanAssist() then return true end
    end
    return false
end

-- ---------- 提示 ----------
-- 大字 / 小字走 BossWarn 的通用提示（R.BW.Note），没有那个模块就打一行字。force = 团长口令（它有自己的开关）
function F.Show(text, big, force)
    local st = F.st
    if st and st.drill then text = L("[演练] ", "[Drill] ") .. text end
    if not (force or M.DB().alert) then return false end
    local o = F.out
    o[#o + 1] = { t = text, big = big and true or false, at = F.T() }
    if #o > 30 then table.remove(o, 1) end
    local BW = R.BW
    if not (BW and BW.Note and BW.Note(text, big and 4 or 5, big)) then R.Print("|cffffd200" .. text .. "|r") end
    if big and M.DB().snd and PlaySound and clock() - (F.sndAt or -9) > 1.5 then
        F.sndAt = clock()
        pcall(PlaySound, 8959, "Master")
    end
    return true
end
function F.Tell(who, t, big, ctx, vars)
    if type(t) ~= "table" or not F.ForMe(who, ctx) then return false end
    return F.Show(fill(L(t[1], t[2]), vars), big)
end

-- ---------- 循环时间轴 ----------
local function stepT(c, i, n) local x = c.steps[i]; return (n == 0 and x[4]) or x[3] end
function F.StepAt()
    local st = F.st
    return st.cb + stepT(st.f.cycle, st.ci, st.cn)
end
function F.StepNext()
    local st = F.st
    local c = st.f.cycle
    st.ci = st.ci + 1
    if st.ci > #c.steps then st.ci, st.cn, st.cb = 1, st.cn + 1, st.cb + c.len end
end

-- ---------- 归一化入口 ----------
local function sim(st, at, fn) st.sim[#st.sim + 1] = { at, fn } end
local function drillWho(st, d)
    if (d.who or "me") == "me" or F.Roles(st.key).tank then return API.me(), true end
    return L("主坦", "Main tank"), false
end
-- 演练：这下施法带出来的光环 / 战斗日志事件
local function drillAfter(st, id, at)
    for _, a in ipairs(st.f.auras or {}) do
        local d = a.drill
        if d and d.cast == id then
            local name, me = drillWho(st, d)
            local lim = a.at and RC.Num(F.Roles(st.key).asg, st.B, a.at) or 0
            sim(st, at + (d.lag or 1), function() F.Stack(a.k, name, 1, me) end)
            if d.rate then
                local top = math.min(lim, 8)       -- 演练不真叠十几层：前几层照常，最后一下直接到「要处理」的层数
                for n = 2, top do sim(st, at + d.lag + (n - 1) * d.rate, function() F.Stack(a.k, name, n == top and lim or n, me) end) end
                sim(st, at + d.lag + math.max(1, math.min(lim, 8)) * d.rate + 2, function() F.Stack(a.k, name, 0, me) end)
            else
                sim(st, at + (d.lag or 1) + 6, function() F.Stack(a.k, name, 0, me) end)
            end
        end
    end
    for _, x in ipairs(st.f.log or {}) do
        if x.drill and x.drill.cast == id then sim(st, at + (x.drill.lag or 1), function() F.Log(x.ev, x.npc) end) end
    end
end

-- 首领的一下施法：ev = "s" 读条开始 | "c" 施放成功
function F.Cast(ev, id, t)
    local st = F.st
    if not (st and st.ids[id]) then return end
    t = t or F.T()
    local dk = ev .. id
    if st.last[dk] and t - st.last[dk] < 0.5 then return end      -- 同一下（几个单位各报一次）
    st.last[dk] = t
    local c = st.cnt[dk]
    if not c or t - c.t > 15 then c = { n = 0 }; st.cnt[dk] = c end
    c.n, c.t = c.n + 1, t
    st.tot[dk] = (st.tot[dk] or 0) + 1
    co("Cast", st, ev, id, t)
    local f = st.f
    for _, tm in ipairs(f.timers or {}) do
        if tm.id == id and tm.ev == ev then
            local q = st.q[tm.k]
            local g = tm.every and math.max(4, tm.every * 0.4) or 6
            F.Probe(tm.k, q[1], t)
            while q[1] and q[1] < t + g do table.remove(q, 1) end
            if not q[1] and tm.every then q[1] = t + tm.every end
        end
    end
    if st.tev[id] == ev then
        for _, tm in ipairs(f.timers or {}) do
            for _, x in ipairs(tm.from or {}) do
                if x[1] == id then
                    local q = {}
                    for i, d in ipairs(x[2]) do q[i] = t + d end
                    st.q[tm.k] = q
                end
            end
        end
    end
    local cy = f.cycle
    if cy and ev == "s" then
        local i, n, b = st.ci, st.cn, st.cb
        for _ = 1, #cy.steps do
            if cy.steps[i][2] == id then
                F.Probe(cy.steps[i][1], b + stepT(cy, i, n), t)
                st.ci, st.cn, st.cb = i, n, t - stepT(cy, i, n)
                F.StepNext()
                break
            end
            i = i + 1
            if i > #cy.steps then i, n, b = 1, n + 1, b + cy.len end
        end
    end
    for _, x in ipairs(f.casts or {}) do
        if x.id == id and x.ev == ev and (not x.nth or x.nth == c.n) then
            F.Tell(x.who, x.t, x.big)
        end
    end
    if st.drill then drillAfter(st, id, t) end
end

-- 某人身上某条规则的光环层数变了（0 = 没了）
function F.Stack(k, name, n, isMe)
    local st = F.st
    local tab = st and st.stacks[k]
    if not tab or type(name) ~= "string" then return end
    n = tonumber(n) or 0
    local prev = tab[name] or 0
    if prev == n then return end
    tab[name] = n > 0 and n or nil
    co("Stack", st, k, name, prev, n)
    local a = st.arule[k]
    local vars = { n = n, name = R.Short(name) }
    if prev == 0 and n > 0 then
        if isMe then
            if a.gain then F.Show(fill(L(a.gain[1], a.gain[2]), vars), true) end
        elseif a.other and not a.at then
            F.Tell(a.other[1], a.other[2], false, nil, vars)
        end
    end
    local lim = a.at and RC.Num(F.Roles(st.key).asg, st.B, a.at)
    if lim and lim > 0 and prev < lim and n >= lim then
        if a.stop_hp and st.hp and st.hp <= a.stop_hp then return end
        if isMe then
            if (not a.only or F.ForMe(a.only)) and a.me then F.Show(fill(L(a.me[1], a.me[2]), vars), true) end
        elseif a.other then
            F.Tell(a.other[1], a.other[2], true, nil, vars)
        end
    end
end

function F.Dead(npc, t)
    local st = F.st
    local tw = st and st.f.twin
    if not tw or st.dead then return end
    for i, n in ipairs(tw.npcs) do
        if n == npc then
            st.dead = npc
            st.enrageAt = (t or F.T()) + tw.delay
            F.Tell("all", { "{a}死了：{n} 秒内杀掉{b}，否则狂暴！", "{a} is dead: kill {b} within {n}s or it enrages!" }, true, nil,
                { a = L(tw.zh[i], tw.en[i]), b = L(tw.zh[3 - i], tw.en[3 - i]), n = tw.delay })
        end
    end
end

-- 首领血量（百分比）；npc = 哪一只（双子）
function F.Hp(pct, t, npc)
    local st = F.st
    if not st or type(pct) ~= "number" then return end
    t = t or F.T()
    local f = st.f
    if npc then st.hps[npc] = pct; co("Hp", st, t) end
    if npc and f.twin and npc ~= f.npc[1] then return end
    st.hp = pct
    local h = st.hist
    if #h == 0 or t - h[#h][1] >= 1 then h[#h + 1] = { t, pct } end
    while h[1] and t - h[1][1] > 25 do table.remove(h, 1) end
    for i, x in ipairs(f.hp or {}) do
        local at = x.at or x.pct
        if x.pre and pct <= x.pre[1] and pct > at and not st.done["hp" .. i] then
            st.done["hp" .. i] = true
            F.Tell(x.who, x.pre[2], false, nil, { x = math.ceil(pct - x.pct) })
        end
        if pct <= at and not st.done["hq" .. i] then
            st.done["hq" .. i] = true
            F.Tell(x.who, x.t, x.big)
        end
    end
end

-- 战斗日志来的：ev = "summon" | "died"
function F.Log(ev, npc, t, guid)
    local st = F.st
    if not st then return end
    t = t or F.T()
    co("Log", st, ev, npc, t, guid)
    for i, x in ipairs(st.f.log or {}) do
        if x.ev == ev and x.npc == npc and t - (st.last["l" .. i] or -99) >= 8 then
            st.last["l" .. i] = t
            F.Tell(x.who, x.t, x.big)
        end
    end
    if ev == "died" then F.Dead(npc, t) end
end
F.onLog = function(_, sub, _, _, _, _, _, dGUID)
    local st = F.st
    if not (st and st.wantLog) or sec(sub) or (sub ~= "SPELL_SUMMON" and sub ~= "UNIT_DIED") then return end
    if sec(dGUID) or type(dGUID) ~= "string" then return end
    local n = tonumber(dGUID:match("^%a+%-%d+%-%d+%-%d+%-%d+%-(%d+)"))
    if n then F.Log(sub == "UNIT_DIED" and "died" or "summon", n, nil, dGUID) end
end

-- ---------- 单位事件（只在打首领期间注册）----------
local UEV = { "UNIT_SPELLCAST_START", "UNIT_SPELLCAST_SUCCEEDED", "UNIT_HEALTH", "UNIT_AURA" }
F.UEV = UEV
local function listen(on)
    if on and not F.fr and CreateFrame then
        F.fr = CreateFrame("Frame")
        F.fr:SetScript("OnEvent", function(_, e, u, a2, a3)
            local ok, err = pcall(F.OnUnit, e, u, a2, a3)
            if not ok then RC.lastErr = err end
        end)
    end
    if not F.fr then return end
    for _, e in ipairs(UEV) do      -- 这个首领没有光环规则 = 不听光环事件
        local want = on and (e ~= "UNIT_AURA" or (F.st and F.st.aid ~= nil))
        pcall(want and F.fr.RegisterEvent or F.fr.UnregisterEvent, F.fr, e)
    end
    F.listening = on and true or nil
end
function F.ReadHp(u)
    local st = F.st
    local ok, h = pcall(UnitHealth, u)
    local ok2, m = pcall(UnitHealthMax, u)
    if not (ok and ok2) or sec(h) or sec(m) or type(h) ~= "number" or type(m) ~= "number" or m <= 0 then st.hpHid = true return end
    local n = npcOf(u)
    if n and not st.npc[n] then return end
    st.hpHid = nil
    F.Hp(h / m * 100, nil, n)
    if h <= 0 and n then F.Dead(n) end
end
function F.ReadAura(u)
    local st = F.st
    local ok, name = pcall(GetUnitName, u, true)
    if not ok or sec(name) or type(name) ~= "string" or name == "" then return end
    local key = S.Key(name)
    local ok2, me = pcall(UnitIsUnit, u, "player")
    me = ok2 and not sec(me) and me and true or false
    local found = {}
    local CU = C_UnitAuras
    for i = 1, 40 do
        local sid, n
        if CU and CU.GetAuraDataByIndex then
            local okA, a = pcall(CU.GetAuraDataByIndex, u, i, "HARMFUL")
            if not okA or type(a) ~= "table" then break end
            sid, n = a.spellId, a.applications
        else
            local f = UnitDebuff or UnitAura
            if not f then break end
            local okA, a1, _, cnt, _, _, _, _, _, _, s = pcall(f, u, i, "HARMFUL")
            if not okA or not a1 then break end
            sid, n = s, cnt
        end
        if sec(sid) or sec(n) then st.auraHid = true return end      -- 机密值：层数行不显示
        if st.aid[sid] then found[sid] = math.max(tonumber(n) or 1, 1) end
    end
    for _, a in ipairs(st.f.auras) do
        if a.on ~= "tanks" or st.tanks[key] or me then F.Stack(a.k, name, found[a.id] or 0, me) end
    end
end
function F.OnUnit(e, u, _, id)
    local st = F.st
    if not st or st.drill or type(u) ~= "string" then return end
    if e == "UNIT_SPELLCAST_START" or e == "UNIT_SPELLCAST_SUCCEEDED" then
        if sec(id) or not st.ids[id] then return end
        if not (u:find("^boss%d$") or u == "target" or u == "focus") then return end
        local n = npcOf(u)
        if n and not st.npc[n] then return end
        F.Cast(e == "UNIT_SPELLCAST_START" and "s" or "c", id)
    elseif e == "UNIT_HEALTH" then
        if u:find("^boss%d$") then F.ReadHp(u) end
    elseif e == "UNIT_AURA" then
        if st.aid and (u == "player" or u:find("^raid%d+$")) then F.ReadAura(u) end
    end
end

-- ---------- 开始 / 推进 / 结束 ----------
-- opt = { drill = 演练, speed = 倍速, how = "enc" | "regen" | "remote" }
function F.Start(key, opt)
    opt = opt or {}
    if F.st then F.Stop("restart") end
    local B = RC.Boss(key)
    local f = B and B.fight
    if not f then return false end
    local st = { key = key, B = B, f = f, g0 = clock(), speed = opt.drill and math.max(1, math.min(4, tonumber(opt.speed) or 1)) or 1,
        drill = opt.drill and true or nil, how = opt.how,
        q = {}, last = {}, cnt = {}, tot = {}, stacks = {}, arule = {}, hps = {}, hist = {}, done = {}, sim = {},
        names = {}, ids = {}, npc = {}, tev = {}, tanks = {}, ci = 1, cn = 0, cb = 0 }
    for _, m in ipairs(B.mech or {}) do st.names[m.id] = RC.SpellName(m) end
    for _, n in ipairs(f.npc or {}) do st.npc[n] = true end
    for _, tm in ipairs(f.timers or {}) do st.q[tm.k] = { tm.first }; st.ids[tm.id] = true; st.tev[tm.id] = tm.ev end
    for _, x in ipairs(f.cycle and f.cycle.steps or {}) do st.ids[x[2]] = true; st.tev[x[2]] = st.tev[x[2]] or "s" end
    for _, x in ipairs(f.casts or {}) do st.ids[x.id] = true end
    for _, a in ipairs(f.auras or {}) do
        st.stacks[a.k], st.arule[a.k] = {}, a
        st.aid = st.aid or {}
        st.aid[a.id] = a
    end
    st.wantLog = (f.log or f.twin or (f.marks and f.marks.npcs) or (f.recap and f.recap.life)) and true or nil
    F.st = st
    F.out = {}
    local set = F.Roles(key)
    local ok, pool = pcall(A.Pool)
    for _, p in ipairs(ok and type(pool) == "table" and pool.ppl or {}) do if p.r == "tank" then st.tanks[p.key] = true end end
    for _, r in ipairs(set.asg and set.asg.rows or {}) do
        if r.k == "mt" or r.k == "ot" then for _, n in ipairs(r.who or {}) do st.tanks[S.Key(n)] = true end end
    end
    if st.drill then
        RC.Hold("drill", true)
        for _, a in ipairs(f.auras or {}) do
            local d = a.drill
            if d and d.start then
                local name, me = drillWho(st, d)
                local lim = a.at and RC.Num(set.asg, B, a.at) or 3
                for n = 1, math.min(lim + 1, 12) do sim(st, d.start + (n - 1) * (d.rate or 4), function() F.Stack(a.k, name, n, me) end) end
            end
        end
    else
        M.DB().boss = key
        listen(true)
        if st.wantLog and R.DL and R.DL.Sub then R.DL.Sub(F.onLog); F.subbed = true end
    end
    co("Begin", st)
    if C_Timer and C_Timer.NewTicker then
        st.tk = C_Timer.NewTicker(F.TICK, function() local okT, err = pcall(F.Tick); if not okT then RC.lastErr = err end end)
    end
    F.starts = (F.starts or 0) + 1
    F.Paint()
    return true
end
function F.Paint()
    if RC.Panel and RC.Panel.Refresh then pcall(RC.Panel.Refresh) end
end
-- 演练：到点就替首领「放」一下，血量匀速往下掉
local function drillStep(st, t)
    local f = st.f
    local len = f.drill or 120
    for _, tm in ipairs(f.timers or {}) do
        local q, n = st.q[tm.k], 0
        while q[1] and q[1] <= t and n < 5 do
            n = n + 1
            local at = q[1]
            F.Cast(tm.ev, tm.id, at)
            q = st.q[tm.k]
            if q[1] == at then table.remove(q, 1) end
        end
    end
    if f.cycle then
        local n = 0
        while F.StepAt() <= t and n < 5 do
            n = n + 1
            local at, id = F.StepAt(), f.cycle.steps[st.ci][2]
            F.Cast("s", id, at)
            sim(st, at + 1.5, function() F.Cast("c", id) end)
        end
    end
    local hp = math.max(1, 100 * (1 - t / len))
    if f.twin then
        F.Hp(hp, t, f.twin.npcs[1])
        F.Hp(math.max(1, hp - ((f.twin.gap and t >= 30 and t < 50) and 8 or 2)), t, f.twin.npcs[2])     -- 30~50 秒故意拉开差距：演示血量差提示
        if t >= len - 12 then F.Dead(f.twin.npcs[2], t) end
    else
        F.Hp(hp, t)
    end
end
function F.Tick()
    local st = F.st
    if not st then return end
    local t, f = F.T(), st.f
    if st.drill then drillStep(st, t) end
    if #st.sim > 0 then
        local due = {}
        for i = #st.sim, 1, -1 do if st.sim[i][1] <= t then table.insert(due, 1, table.remove(st.sim, i)) end end
        for _, x in ipairs(due) do pcall(x[2]) end
    end
    for _, tm in ipairs(f.timers or {}) do
        local q = st.q[tm.k]
        local g = tm.every and math.max(4, tm.every * 0.4) or 6
        while q[1] and t > q[1] + g do
            local was = table.remove(q, 1)
            if not q[1] and tm.every then q[1] = was + tm.every end
        end
        local w = tm.warn
        if w and q[1] and q[1] - t <= w[1] and q[1] > t and st.done["w" .. tm.k] ~= q[1] then
            st.done["w" .. tm.k] = q[1]
            F.Tell(w[2], w[3])
        end
    end
    if f.cycle and not st.drill and t > F.StepAt() + 5 then F.StepNext() end
    if f.berserk and not st.done.bz and f.berserk - t <= 30 then
        st.done.bz = true
        F.Tell("all", { "30 秒后狂暴：爆发全交！", "Berserk in 30s: burn everything!" }, true)
    end
    if st.drill and t >= (f.drill or 120) then
        F.Show(L("演练结束", "Drill finished"))
        F.Stop("done")
        return
    end
    if not st.drill and t > F.MAXLEN then F.Stop("timeout") return end
    co("Tick", st, t)
    F.Paint()
end
function F.Stop(why)
    local st = F.st
    if not st then return end
    co("End", st, why)
    F.st = nil
    F.lastWhy = why
    if st.tk and st.tk.Cancel then pcall(st.tk.Cancel, st.tk) end
    listen(false)
    if F.subbed then F.subbed = nil; if R.DL and R.DL.Unsub then R.DL.Unsub(F.onLog) end end
    F.Paint()
    if RC.Call and RC.Call.Update then pcall(RC.Call.Update) end
    if RC.UI and RC.UI.Refresh then pcall(RC.UI.Refresh) end
    if st.drill then RC.Hold("drill", false, 5) end
end
function F.Shutdown()
    F.Stop("down")
    listen(false)
    RC.Cancel("pull")
    F.out = {}
    F.tipBoss, F.tipHow = nil, nil
    if RC.UI and RC.UI.HideTip then pcall(RC.UI.HideTip) end
end

-- ---------- 演练 ----------
-- all = 全团演练（团长 / 助理）：通过插件通道让装了的人一起跑。⛔ 演练不发任何聊天
function F.Drill(key, speed, all)
    key = key or RC.CurBoss()
    if API.inCombat() then return false, "combat" end
    if F.st and not F.st.drill then return false, "fight" end
    local B = RC.Boss(key)
    if not (B and B.fight) then return false, "nodata" end
    speed = math.max(1, math.min(4, tonumber(speed) or 1))
    if all then
        if not API.inRaid() then return false, "noraid" end
        if not A.CanAssist() then return false, "notlead" end
        if clock() - (F.drillSent or -99) < 5 then return false, "busy" end
        F.drillSent = clock()
        RC.Send("P\t" .. key .. "\t" .. speed)
    end
    return F.Start(key, { drill = true, speed = speed })
end
function F.StopDrill(all)
    if all and API.inRaid() and A.CanAssist() then RC.Send("P\t-") end
    if F.st and F.st.drill then F.Stop("user") end
end
function F.OnDrillMsg(f)
    if not M.DB().drill then return end
    local st = F.st
    if f[2] == "-" then
        if st and st.drill then F.Stop("remote") end
        return
    end
    if API.inCombat() or (st and not st.drill) or not RC.IndexOf(f[2]) then return end
    if F.Start(f[2], { drill = true, speed = tonumber(f[3]), how = "remote" }) then
        F.Show(L("团长发起了全团演练", "The leader started a raid-wide drill"))
    end
end

-- ---------- 开战 / 结束（引擎主文件把事件转过来）----------
local function matchName(b, nm)
    if type(nm) ~= "string" or nm == "" or sec(nm) then return false end
    if nm == b.zh or nm == b.en then return true end
    for _, a in ipairs(b.aka or {}) do if nm == a then return true end end
    if type(b.zh) == "string" and b.zh ~= "" and nm:find(b.zh, 1, true) then return true end
    return false
end
local function popTip(b, how)
    if not (b and b.tips and M.DB().bosstip and RC.UI and RC.UI.TipCard) then return false end
    if F.tipBoss == b.key and RC.UI.TipShown and RC.UI.TipShown() then return true end
    F.tipBoss, F.tipHow = b.key, how
    pcall(RC.UI.TipCard, b, false)
    return true
end
local function clearTip()
    if not F.tipBoss then return end
    F.tipBoss, F.tipHow = nil, nil
    if RC.UI and RC.UI.HideTip then pcall(RC.UI.HideTip) end
end
function F.Enc(id, nm)
    local x = RC.HereRaid()
    local def = x and RC.LoadRaid(x.key)
    for _, b in ipairs(def and def.bosses or {}) do
        if (id and b.enc == id) or matchName(b, nm) then
            local tipped = popTip(b, "enc")
            if b.fight then
                if F.st and not F.st.drill and F.st.key == b.key then F.st.how = "enc" return true end
                return F.Start(b.key, { how = "enc" })
            end
            return tipped
        end
    end
    return false
end
-- 没收到开战事件的兜底：进战斗 1.5 秒后 boss1~5 里有认识的首领（或带经验卡的首领名匹配）
function F.Pull()
    local x = RC.HereRaid()
    local def = x and RC.LoadRaid(x.key)
    if not def then return end
    if not (F.st and not F.st.drill) then
        for i = 1, 5 do
            local n = npcOf("boss" .. i)
            if n then
                for _, b in ipairs(def.bosses) do
                    for _, id in ipairs(b.fight and b.fight.npc or {}) do
                        if id == n then popTip(b, "regen"); return F.Start(b.key, { how = "regen" }) end
                    end
                end
            end
        end
    end
    if not F.tipBoss and UnitName then
        local units = { "boss1", "boss2", "boss3", "boss4", "boss5", "target" }
        for _, u in ipairs(units) do
            local ok, nm = pcall(UnitName, u)
            if ok and type(nm) == "string" and nm ~= "" and not sec(nm) then
                for _, b in ipairs(def.bosses) do
                    if b.tips and matchName(b, nm) then return popTip(b, "regen") end
                end
            end
        end
    end
end
function F.OnEvent(e, a1, a2, _, _, a5)
    local st = F.st
    if e == "ENCOUNTER_START" then
        F.Enc(tonumber(a1), not sec(a2) and a2 or nil)
    elseif e == "ENCOUNTER_END" then
        if st and not st.drill then
            if a5 ~= nil and not sec(a5) then st.kill = (a5 == 1 or a5 == true) end      -- 第 5 个参数：打过了没有
            F.Stop("end")
        end
        clearTip()
    elseif e == "PLAYER_REGEN_DISABLED" then
        if st and st.drill then F.Stop("combat") end
        RC.Later("pull", 1.5, F.Pull)
    elseif e == "PLAYER_REGEN_ENABLED" then
        local ok, dead = pcall(UnitIsDeadOrGhost, "player")
        local alive = not (ok and dead)
        if st and not st.drill and st.how == "regen" and alive then F.Stop("regen") end
        if F.tipBoss and F.tipHow == "regen" and alive then clearTip() end
    elseif e == "GROUP_ROSTER_UPDATE" then
        if st then st.roles = nil end
    end
end

-- ---------- 给面板的 ----------
local function mmss(s) s = math.max(0, math.floor(s)); return string.format("%d:%02d", math.floor(s / 60), s % 60) end
F.mmss = mmss
-- 按最近 20 秒的掉血速度估还要打多久：→ 预计还要几秒, 离狂暴还剩几秒（估不出 = nil）
function F.Eta(st, t)
    local f, hp = st.f, not st.hpHid and st.hp or nil
    if not (f.berserk and hp) then return nil end
    local h = st.hist
    local old = h[1]
    for _, x in ipairs(h) do if t - x[1] <= 20 then old = x break end end
    if old and t - old[1] >= 5 and old[2] > hp then return hp / ((old[2] - hp) / (t - old[1])), f.berserk - t end
end
-- → { title, time, hp, drill, bars = { { n = 名字, left = 还剩几秒 } }（最多 4 条，按时间排）, lines = { 文字 } }；没在打 = nil
function F.View()
    local st = F.st
    if not st then return nil end
    local t, f, B = F.T(), st.f, st.B
    local v = { title = L(B.zh, B.en), time = t, hp = not st.hpHid and st.hp or nil, drill = st.drill, bars = {}, lines = {} }
    if M.BarsOn and M.BarsOn() then
        for _, tm in ipairs(f.timers or {}) do
            local q = st.q[tm.k]
            if tm.bar ~= false and q[1] and (not tm.who or F.ForMe(tm.who)) then
                v.bars[#v.bars + 1] = { n = st.names[tm.id] or tostring(tm.id), left = math.max(0, q[1] - t) }
            end
        end
        if f.cycle then
            local i, n, b = st.ci, st.cn, st.cb
            for _ = 1, 3 do
                local x = f.cycle.steps[i]
                v.bars[#v.bars + 1] = { n = st.names[x[2]] or tostring(x[2]), left = math.max(0, b + stepT(f.cycle, i, n) - t) }
                i = i + 1
                if i > #f.cycle.steps then i, n, b = 1, n + 1, b + f.cycle.len end
            end
        end
        table.sort(v.bars, function(a, b) return a.left < b.left end)
    end
    if st.enrageAt then table.insert(v.bars, 1, { n = L("狂暴", "Enrage"), left = math.max(0, st.enrageAt - t), hot = true }) end
    while #v.bars > 4 do table.remove(v.bars) end
    if f.berserk then
        local left = f.berserk - t
        local s = L("狂暴 ", "Berserk ") .. mmss(left)
        local eta = F.Eta(st, t)
        if eta then
            s = s .. " · " .. (eta <= left and "|cff60d060" or "|cffff6060") .. L("预计击杀 ", "kill in ") .. mmss(eta)
                .. (eta > left and string.format(L("（差 %d 秒）", " (%ds short)"), math.ceil(eta - left)) or "") .. "|r"
        end
        v.lines[#v.lines + 1] = s
    end
    if not st.auraHid then
        for _, a in ipairs(f.auras or {}) do
            if a.row then
                local list = {}
                for name, n in pairs(st.stacks[a.k]) do list[#list + 1] = { name, n } end
                table.sort(list, function(x, y) if x[2] ~= y[2] then return x[2] > y[2] end return x[1] < y[1] end)
                local parts = {}
                for i = 1, math.min(3, #list) do parts[i] = R.Short(list[i][1]) .. " " .. list[i][2] end
                local lim = a.at and RC.Num(F.Roles(st.key).asg, B, a.at)
                v.lines[#v.lines + 1] = L(a.row[1], a.row[2]) .. (lim and lim > 0 and string.format(L("（%d 层处理）", " (act at %d)"), lim) or "")
                    .. L("：", ": ") .. (#parts > 0 and table.concat(parts, " · ") or "-")
            end
        end
    end
    local tw = f.twin
    if tw and st.hps[tw.npcs[1]] and st.hps[tw.npcs[2]] and not st.hpHid then
        local a, b = st.hps[tw.npcs[1]], st.hps[tw.npcs[2]]
        v.lines[#v.lines + 1] = string.format("%s %d%% · %s %d%% · %s %d%%", L(tw.zh[1], tw.en[1]), a, L(tw.zh[2], tw.en[2]), b, L("差", "gap"), math.abs(a - b)) .. (st.gapHint or "")
    end
    co("View", st, v, t)
    return v
end
