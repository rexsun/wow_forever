-- 无限 · 团长指挥 · 协调（12-12 第 3 批，HOLD）—— 把「只有团长一个人盯得过来」的几件事交给引擎
--   副本模块只给规则（首领 fight 表里多出来的几项），这里解释执行；自己不注册事件、不建定时器、不建框体：
--   全部挂在事件引擎（RaidCmdFight.lua）的入口上 —— Begin / Cast / Stack / Hp / Log / Tick / End / View。
--     marks = { tanks = true, npcs = { { NPC ID, 标记号 }, … }, auras = { 光环规则 k = { 可用标记号, … } } }
--         自动标记：坦克（用任务分配里给坦克选的标记）/ 图腾这类小怪（纠爪：火图腾骷髅）/ 被水泡困住的人。
--         ⛔ 只由一位执行者打（开着「指挥模式」的团长 > 助理按全名排序第一个，和真菌感染标记共用 R.Elect）；默认关。
--         敌方单位要有单位 token 才打得上（目标 / 焦点 / 鼠标指向 / 首领 / 姓名板 / 团员的目标），拿不到就不标、不报错。
--         打完清掉自己打的（还是那个标记才清）；演练不打标。
--     rot = { tm = 计时 k, post = 岗位 k, lead = 提前几秒, t = { 中, 英 } }
--         减伤轮转：岗位里的人按顺序循环，第 n 下轮到第 (n-1) % 人数 + 1 个；提前 lead 秒给轮到的人出大字，面板一行「下一次：某某」。
--         轮到的人自报「冷却中」且赶不上 → 顺延到下一位，并提示团长。没装的人 = 状态未知，不猜、不顺延。
--     slow = { npc = NPC ID, when = 光环规则 k, post = 岗位 k, gap = 秒, zh, en }
--         减速监控：有人带着 when 那个光环（= 被追）期间，npc 身上超过 gap 秒没有任何减速 → 只提示岗位里的人 + 面板一行红字。
--         读敌方光环同样要单位 token；拿不到 = 这一行不显示、也不计时。
--     twin.gap = { on = 5, off = 3, cd = 10 }      血量差超过 on% 提示全团「多打 X」，回到 off% 以内才撤（迟滞），cd 秒内最多一次
--     late = { over = 10, max = 2, t = { 中, 英 } } 狂暴进度：按现在的速度会超时 over 秒以上 → 给团长 / 助理一条提示，每场最多 max 次
--     recap = { life = { { npc, zh, en }, … }, free = { { k, zh, en }, … }, swap = { { k, zh, en }, … } }
--         机制复盘：打完（击杀 / 灭团）出一张卡，只讲机制 —— 小怪平均存活几秒、被困的人平均几秒救出、换嘲时几层、
--         减速中断几次共几秒、离狂暴还差多少秒、各技能出现几次。
-- 减伤状态靠自报：GIFRC1 的 D 消息（见 RaidCmd.lua 顶上的协议）。只有「这一场有轮转规则 + 我在那个岗位里」才报，
--   只在状态变了才发、两条间隔 ≥ 2 秒；设置里能关。收到的状态只挂在这一场，打完就丢。
-- ⛔ 红线（用户 12-11 拍板）：读到 / 收到的队友状态只在战斗中实时显示；不存档、不上传、不出个人统计、不排名、不打分；
--    复盘卡里没有任何人的名字、不排序、不点评人（收集时就只留总数 / 平均数）；只留内存里最近一场，出本清掉。
--    对外发言只有「把复盘发到团队频道」一处：默认关、点了才发、不带插件名、一次最多 4 行。
-- ⛔ 不建逐帧刷新、不注册战斗日志（小怪出现 / 死亡借事件引擎已经订的那一路）、不给暴雪全局表赋值；读单位数据先过 ns.Secret
local _, ns = ...; ns = _G.GearInsightForever or ns
local L = function(a, b) return ns.L(a, b) end
local C = function(a, b) return (ns.ChatL or ns.L)(a, b) end
local RC = ns.RaidCmd
if type(RC) ~= "table" then return end
local R = ns.Raid
local API, A, M = R.API, R.ASG, R.CMD
local S = ns.RaidScan
local Co = {}
RC.Coord = Co
Co.SCAN, Co.SLOWGAP, Co.CDGAP, Co.CDRECV, Co.POSTGAP, Co.MINLEN = 0.4, 6, 2, 1, 30, 20
Co.mine = {}        -- 我打的标记：["p:" .. 名字键] / 小怪 GUID → 标记号

-- 减伤技能（60 级无限服；按职业，学了哪个算哪个，有一个转好了就算「可用」）
Co.CDS = {
    WARRIOR = { 871, 12975 },                                   -- 盾墙、破釜沉舟
    PALADIN = { 10278, 5599, 1022, 20729, 6940 },               -- 保护祝福、牺牲祝福
    PRIEST = { 10901, 10900, 10899, 10898, 33206 },             -- 真言术：盾、痛苦压制（学了才算）
    DRUID = { 22812 },                                          -- 树皮术
}
-- 减速 debuff（认法术 ID；同名的别的等级按名字兜底）
Co.SLOWS = { 1715, 7372, 7373,                                  -- 断筋
    2974, 14267, 14268,                                         -- 摔绊
    3409, 11201,                                                -- 致残毒药
    5116,                                                       -- 震荡射击
    8056, 8058, 10472, 10473,                                   -- 冰霜震击
    3600,                                                       -- 地缚
    116, 205, 837, 7322, 8406, 8407, 8408, 10179, 10180, 10181, 25304,   -- 寒冰箭
    120, 8492, 10159, 10160, 10161,                             -- 冰锥术
    12323,                                                      -- 刺耳怒吼
    15407, 17311, 17312, 17313, 17314, 18807,                   -- 精神鞭笞
    18223 }                                                     -- 疲劳诅咒
local slowId, slowName
local function slowSets()
    if slowId then return slowId, slowName end
    slowId, slowName = {}, {}
    for _, id in ipairs(Co.SLOWS) do
        slowId[id] = true
        local ok, n = pcall(GetSpellInfo or error, id)
        if ok and type(n) == "string" and n ~= "" then slowName[n] = true end
    end
    return slowId, slowName
end

local function clock() return (GetTime and GetTime()) or API.now() end
local function sec(v) return ns.Secret and ns.Secret(v) end
local function db() return M.DB() end
local function fill(s, v) return (s:gsub("{(%a+)}", function(k) return v and v[k] ~= nil and tostring(v[k]) or nil end)) end
local function key(n) return S.Key(R.Short(n)) end
local function isMe(n) return key(n) == key(API.me()) end
local function guidOf(u)
    local ok, g = pcall(UnitGUID or error, u)
    if not ok or sec(g) or type(g) ~= "string" then return nil end
    return g, tonumber(g:match("^%a+%-%d+%-%d+%-%d+%-%d+%-(%d+)"))
end
local function markOf(u)
    local ok, i = pcall(GetRaidTargetIndex or error, u)
    if not ok or sec(i) then return nil end
    return tonumber(i) or 0
end
local function unitOf(name)
    local k = key(name)
    for _, m in ipairs(S.Units()) do if m.key == k or key(m.full) == k then return m.unit end end
end
-- 能看到敌方单位的那些 token（按「最可能有」的顺序）
local function tokens()
    local out = { "target", "focus", "mouseover", "boss1", "boss2", "boss3", "boss4", "boss5" }
    for i = 1, 40 do out[#out + 1] = "nameplate" .. i end
    local ok, n = pcall(GetNumGroupMembers or error)
    for i = 1, math.min(ok and tonumber(n) or 0, 40) do out[#out + 1] = "raid" .. i .. "target" end
    return out
end
-- 找一个 NPC ID 对得上的单位（want：NPC ID → 任意值）：回调 fn(unit, guid, npc)，回 true = 不用再找
local function eachNpc(want, fn)
    local seen = {}
    for _, u in ipairs(tokens()) do
        local g, n = guidOf(u)
        if g and n and want[n] and not seen[g] then
            seen[g] = true
            if fn(u, g, n) then return true end
        end
    end
    return false
end
Co.EachNpc = eachNpc

-- ---------- 指挥模式 + 执行者 ----------
function Co.Mode() return db().mode and true or false end
function Co.CanMark() return API.inRaid() and A.CanAssist() and SetRaidTarget and true or false end
-- 我开着指挥模式并且有权限 → 告诉大家（只在变了的时候发；hello = 有人刚装上线问了一声，开着才回）
function Co.Announce(hello)
    if not (API.inRaid() and A.CanAssist()) then return end
    local v = Co.Mode() and "1" or "0"
    if hello then if v == "0" then return end
    elseif (Co.sentMode or "0") == v then return end
    Co.sentMode = v
    RC.Send("M\t" .. v)
end
function Co.SetMode(on)
    db().mode = on and true or false
    Co.Zone()
    if RC.Call and RC.Call.Update then pcall(RC.Call.Update) end
end
-- 自动标记的执行者（全名）：开着指挥模式的团长；没有 → 开着的助理按全名排序第一个
function Co.Exec()
    return R.Elect(function(n, me)
        if me then return Co.Mode() and A.CanAssist() end
        local p = RC.peers[key(n)]
        return p and p.mode
    end)
end
function Co.IsExec() return db().mark and Co.Mode() and Co.CanMark() and Co.Exec() == API.me() end

-- ---------- 自动标记 ----------
local function setMark(u, i) return pcall(SetRaidTarget, u, i) end
-- 给团员打：已经有标记的不动（同号再打 = 取消）；i = 候选标记号表里第一个没人用的
local function markPlayer(name, list)
    local k = "p:" .. key(name)
    if Co.mine[k] then return end
    local u = unitOf(name)
    if not u or (markOf(u) or 1) > 0 then return end
    local used = R.MarksUsed()
    for _, i in pairs(Co.mine) do used[i] = true end
    for _, i in ipairs(list) do
        if not used[i] then
            if setMark(u, i) then Co.mine[k] = i; Co.sets = (Co.sets or 0) + 1 end
            return i
        end
    end
end
local function unmarkPlayer(name)
    local k = "p:" .. key(name)
    local i = Co.mine[k]
    if not i then return end
    Co.mine[k] = nil
    local u = unitOf(name)
    if u and Co.CanMark() and markOf(u) == i then setMark(u, 0) end
end
-- 小怪：看得到的、规则里有的、还没打过的 → 打上
function Co.ScanMarks(st)
    local rule = st.f.marks and st.f.marks.npcs
    if not rule then return end
    local want = {}
    for _, x in ipairs(rule) do want[x[1]] = x[2] end
    eachNpc(want, function(u, g, n)
        if Co.mine[g] then return end
        local ok, dead = pcall(UnitIsDead or error, u)
        if ok and not sec(dead) and dead then return end
        local cur = markOf(u)
        if cur == nil then return end
        if cur ~= want[n] and setMark(u, want[n]) then Co.sets = (Co.sets or 0) + 1 end
        Co.mine[g] = want[n]
    end)
end
-- 打完 / 关指挥模式 / 出本：清掉自己打的（还是那个标记才清；小怪要还看得到才清得了，死了的标记本来就没了）
function Co.ClearMarks()
    local mine = Co.mine
    Co.mine = {}
    if not next(mine) or not Co.CanMark() then return end
    for k, i in pairs(mine) do
        if k:sub(1, 2) == "p:" then
            for _, m in ipairs(S.Units()) do
                if "p:" .. m.key == k and markOf(m.unit) == i then setMark(m.unit, 0) end
            end
        end
    end
    for _, u in ipairs(tokens()) do
        local g = guidOf(u)
        if g and mine[g] and markOf(u) == mine[g] then setMark(u, 0); mine[g] = nil end
    end
end
local function markTanks(st)
    local a = RC.Fight.Roles(st.key).asg
    for _, r in ipairs(a and a.rows or {}) do
        local nm = (r.k == "mt" or r.k == "ot") and r.who and r.who[1]
        local m = tonumber(r.mk)
        local u = nm and unitOf(nm)
        if u and m and m >= 1 and m <= 8 and not Co.mine["p:" .. key(nm)] then
            local cur = markOf(u)
            if cur and cur ~= m and setMark(u, m) then Co.mine["p:" .. key(nm)] = m; Co.sets = (Co.sets or 0) + 1 end
        end
    end
end

-- ---------- 减伤自报 ----------
-- 我自己的减伤："1" 可用 / "0", 剩余秒 / "-" 一个都没学 / nil 读不到
function Co.MyCd()
    local ok, _, cls = pcall(UnitClass, "player")
    local list = ok and Co.CDS[cls]
    if not ok or not (IsPlayerSpell or IsSpellKnown) or not GetSpellCooldown then return nil end     -- 读不到 = 未知，不猜
    if not list then return "-" end
    local known, best = false, nil
    for _, id in ipairs(list) do
        local okK, k = pcall(IsPlayerSpell or IsSpellKnown or error, id)
        if okK and k and not sec(k) then
            known = true
            local okC, s, d = pcall(GetSpellCooldown or error, id)
            if okC and type(s) == "table" then s, d = s.startTime, s.duration end
            if not okC or sec(s) or sec(d) or type(s) ~= "number" or type(d) ~= "number" then return nil end
            local left = (s > 0 and d > 1.5) and math.max(0, s + d - clock()) or 0
            if left <= 0 then return "1" end
            best = math.min(best or left, left)
        end
    end
    if not known then return "-" end
    return "0", best
end
-- 某人的减伤状态："ok" / "cd", 剩余秒 / "none" / nil = 未知（没装 / 没报）
function Co.CdOf(name)
    if isMe(name) then
        local s, left = Co.MyCd()
        if s == "1" then return "ok" elseif s == "0" then return "cd", left elseif s == "-" then return "none" end
        return nil
    end
    local p = RC.peers[key(name)]
    local c = p and p.cd
    if not c then return nil end
    if c.s == "cd" then
        local left = c.till - clock()
        if left <= 0 then return "ok" end
        return "cd", left
    end
    return c.s
end
-- 收到 D 消息（p = 发的人那条 peers 记录）：只在打首领时收，同一个人 1 秒内只收一条
function Co.OnCd(p, f)
    local st = RC.Fight and RC.Fight.st
    if not (st and st.f.rot) then return end
    local t = clock()
    if t - (p.cdAt or -99) < Co.CDRECV then return end
    local v = f[2]
    if v == "1" then p.cd = { s = "ok" }
    elseif v == "0" then p.cd = { s = "cd", till = t + math.max(0, math.min(tonumber(f[3]) or 0, 3600)) }
    elseif v == "-" then p.cd = { s = "none" }
    else return end
    p.cdAt = t
end
-- 我在轮转岗位里 → 状态变了就报一声
local function report(st)
    local c = st.co
    if st.drill or not (db().cdrep and st.f.rot and API.inRaid()) then return end
    if not RC.Fight.Roles(st.key)["p:" .. st.f.rot.post] then return end
    local s, left = Co.MyCd()
    if not s or s == c.cdSent then return end
    local t = clock()
    if t - (c.cdSentAt or -99) < Co.CDGAP then return end
    c.cdSent, c.cdSentAt = s, t
    RC.Send("D\t" .. s .. (s == "0" and ("\t" .. math.ceil(left or 0)) or ""))
end

-- ---------- 减伤轮转 ----------
local function rotList(st)
    local a = RC.Fight.Roles(st.key).asg
    for _, r in ipairs(a and a.rows or {}) do
        if r.k == "post" and r.pk == st.f.rot.post and type(r.who) == "table" then return r.who end
    end
    return {}
end
-- 第 cnt + 1 下轮到谁：→ 名字, 状态, 剩余秒, 被顺延掉的那位（没顺延 = nil）
function Co.RotPick(st, cnt, eta)
    local list = rotList(st)
    local n = #list
    if n == 0 then return nil end
    local base = cnt % n + 1
    for j = 0, n - 1 do
        local name = list[(base - 1 + j) % n + 1]
        local s, left = Co.CdOf(name)
        -- 只有「明确报了还在冷却」才顺延；未知 / 没有清单里的技能（团长既然排了他，就照排的来）都不跳
        if not (s == "cd" and left > math.max(0, eta or 0) + 0.5) then
            return name, s, left, j > 0 and list[base] or nil
        end
    end
    local s, left = Co.CdOf(list[base])
    return list[base], s, left, nil
end
local function rotTell(st, cnt, eta)
    local c, F = st.co, RC.Fight
    if c.rotFor == cnt then return end
    c.rotFor = cnt
    if not db().rot then return end
    local name, _, _, skipped = Co.RotPick(st, cnt, eta)
    -- 演练：没排轮转表 / 没轮到我也出一行，让人看到这个提示长什么样
    if not name then if st.drill then F.Show(L(st.f.rot.t[1], st.f.rot.t[2]), true) end return end
    if isMe(name) then F.Show(L(st.f.rot.t[1], st.f.rot.t[2]), true)
    elseif st.drill then F.Show(fill(L("减伤轮转：这一下轮到 {a}", "Cooldown rotation: {a} covers this one"), { a = R.Short(name) }), false) end
    if skipped then
        F.Tell("lead", { "{a} 的减伤还在冷却：这一下顺延给 {b}", "{a}'s cooldown is not ready: {b} covers this one" }, false, nil,
            { a = R.Short(skipped), b = R.Short(name) })
    end
end
local STATE = { ok = { "可用", "ready" }, none = { "没有减伤技能", "no cooldown" } }

-- ---------- 减速监控 ----------
-- → true 有减速 / false 没有 / nil 看不到（没有 token / 机密值）
function Co.ReadSlow(st)
    local sl = st.f.slow
    local c = st.co
    if st.drill then        -- 演练：前两次被追，各有 3.5 秒故意「没人减速」
        local d = RC.Fight.T() - (c.fixAt or 0)
        return not ((c.fixN or 0) <= 2 and d >= 1.5 and d < 5)
    end
    local ids, names = slowSets()
    local res
    eachNpc({ [sl.npc] = true }, function(u)
        local CU = C_UnitAuras
        for i = 1, 40 do
            local sid, nm
            if CU and CU.GetAuraDataByIndex then
                local ok, a = pcall(CU.GetAuraDataByIndex, u, i, "HARMFUL")
                if not ok or type(a) ~= "table" then break end
                sid, nm = a.spellId, a.name
            else
                local f = UnitDebuff or UnitAura
                if not f then return true end
                local ok, a1, _, _, _, _, _, _, _, _, s = pcall(f, u, i, "HARMFUL")
                if not ok or not a1 then break end
                sid, nm = s, a1
            end
            if sec(sid) or sec(nm) then res = nil return true end
            if ids[sid] or names[nm] then res = true return true end
        end
        res = false
        return true
    end)
    return res
end
local function slowClose(c, t)
    if not c then return end
    if c.noSince and c.slowOpen then
        c.rc.slowSec = c.rc.slowSec + (t - c.noSince)
    end
    c.noSince, c.slowOpen, c.slowAt = nil, nil, nil
end
local function slowTick(st, t)
    local sl, c = st.f.slow, st.co
    local on = next(st.stacks[sl.when] or {}) ~= nil
    if on and not c.fixOn then c.fixAt, c.fixN = t, (c.fixN or 0) + 1 end
    c.fixOn = on
    c.slowState = nil
    if not (on and db().slow) then slowClose(st.co, t) return end
    local s = Co.ReadSlow(st)
    if s == nil then slowClose(st.co, t) return end       -- 看不到：不显示、不计时
    c.rc.slowSeen = true
    if s then slowClose(st.co, t); c.slowState = "ok" return end
    c.noSince = c.noSince or t
    local gap = t - c.noSince
    if gap <= (sl.gap or 2) then c.slowState = "ok" return end
    c.slowState = "bad"
    if not c.slowOpen then c.slowOpen = true; c.rc.slowN = c.rc.slowN + 1 end
    if not c.slowAt or t - c.slowAt >= Co.SLOWGAP then
        c.slowAt = t
        RC.Fight.Tell(st.drill and "all" or ("p:" .. sl.post), { "{x}没被减速！快补减速", "{x} is not slowed! Slow it now" }, true, nil, { x = L(sl.zh, sl.en) })
    end
end

-- ---------- 引擎的各个入口 ----------
function Co.Begin(st)
    local f = st.f
    st.co = { rc = { slowN = 0, slowSec = 0, life = {}, free = {}, swap = {} } }
    for _, p in pairs(RC.peers) do p.cd, p.cdAt = nil, nil end
    if f.rot then for _, tm in ipairs(f.timers or {}) do if tm.k == f.rot.tm then st.co.rtm = tm end end end
    if f.marks and f.marks.tanks and not st.drill and Co.IsExec() then markTanks(st) end
end
function Co.Cast(st, ev, id, t)
    local c = st.co
    local tm = c and c.rtm
    if tm and tm.id == id and tm.ev == ev then rotTell(st, st.tot[ev .. id] - 1, 0) end
end
function Co.Stack(st, k, name, prev, n)
    local c = st.co
    if not c then return end
    local t = RC.Fight.T()
    local rc, rule = c.rc, st.f.recap
    for _, x in ipairs(rule and rule.free or {}) do
        if x.k == k then
            local r = rc.free[k] or { n = 0, sum = 0, open = {} }
            rc.free[k] = r
            if prev == 0 and n > 0 then r.open[name] = t
            elseif n == 0 and r.open[name] then r.n, r.sum = r.n + 1, r.sum + (t - r.open[name]); r.open[name] = nil end
        end
    end
    for _, x in ipairs(rule and rule.swap or {}) do
        if x.k == k then
            local r = rc.swap[k] or { at = {}, peak = {} }
            rc.swap[k] = r
            if n > 0 then r.peak[name] = math.max(r.peak[name] or 0, n)
            elseif r.peak[name] then r.at[#r.at + 1] = r.peak[name]; r.peak[name] = nil end
        end
    end
    local list = st.f.marks and st.f.marks.auras and st.f.marks.auras[k]
    if list and not st.drill then
        if prev == 0 and n > 0 then if Co.IsExec() then markPlayer(name, list) end
        elseif n == 0 then unmarkPlayer(name) end
    end
end
function Co.Hp(st, t)
    local c, tw = st.co, st.f.twin
    local g = tw and tw.gap
    if not (c and g) then return end
    local a, b = st.hps[tw.npcs[1]], st.hps[tw.npcs[2]]
    if not (a and b) or st.dead or not db().gap then c.gapOn, st.gapHint = nil, nil return end
    local d = math.abs(a - b)
    if c.gapOn and d <= g.off then c.gapOn, st.gapHint = nil, nil end
    if not c.gapOn and d > g.on then c.gapOn = true end
    if not c.gapOn then return end
    local i = a > b and 1 or 2
    local x = L(tw.zh[i], tw.en[i])
    st.gapHint = "  |cffff6060" .. L("多打", "focus ") .. x .. "|r"
    if t - (c.gapAt or -99) >= g.cd then
        c.gapAt = t
        RC.Fight.Tell("all", { "两只血量差 {n}%：多打{x}", "HP gap {n}%: focus {x}" }, false, nil, { n = math.floor(d + 0.5), x = x })
    end
end
function Co.Log(st, ev, npc, t, guid)
    local c = st.co
    if not c then return end
    for _, x in ipairs(st.f.recap and st.f.recap.life or {}) do
        if x.npc == npc then
            local r = c.rc.life[npc] or { n = 0, sum = 0, seen = 0, open = {}, q = {} }
            c.rc.life[npc] = r
            if ev == "summon" then
                r.seen = r.seen + 1
                if guid then r.open[guid] = t else r.q[#r.q + 1] = t end
            elseif ev == "died" then
                local at = guid and r.open[guid]
                if at then r.open[guid] = nil else at = table.remove(r.q, 1) end
                if at then r.n, r.sum = r.n + 1, r.sum + (t - at) end
            end
        end
    end
    if ev == "died" and guid then Co.mine[guid] = nil end
end
function Co.Tick(st, t)
    local c, f = st.co, st.f
    if not c then return end
    if f.rot and c.rtm then
        local q = st.q[c.rtm.k]
        local cnt = st.tot[c.rtm.ev .. c.rtm.id] or 0
        if q and q[1] and q[1] > t and q[1] - t <= (f.rot.lead or 3) then rotTell(st, cnt, q[1] - t) end
    end
    if t - (c.scanAt or -9) >= Co.SCAN then
        c.scanAt = t
        if f.marks and f.marks.npcs and not st.drill and Co.IsExec() then Co.ScanMarks(st) end
        if f.slow then slowTick(st, t) end
        if f.rot then report(st) end
        local la = f.late
        if la and db().late and (c.lateN or 0) < la.max and t - (c.lateAt or -99) >= 45 then
            -- 开打头 30 秒的速度不作数（起手 / 走位）；连续 5 秒都算出来会超才提示（血量是一格一格跳的，单次估算会抖）
            local eta, left = RC.Fight.Eta(st, t)
            if t >= 30 and eta and left > 30 and eta - left > la.over then
                c.lateSince = c.lateSince or t
                if t - c.lateSince >= 5 then
                    c.lateN, c.lateAt, c.lateSince = (c.lateN or 0) + 1, t, nil
                    RC.Fight.Tell("lead", la.t, true, nil, { n = math.ceil(eta - left) })
                end
            else
                c.lateSince = nil
            end
        end
    end
end
function Co.View(st, v, t)
    local c, f = st.co, st.f
    if not c then return end
    if f.rot and c.rtm and db().rot then
        local q = st.q[c.rtm.k]
        local name, s, left = Co.RotPick(st, st.tot[c.rtm.ev .. c.rtm.id] or 0, q and q[1] and q[1] - t or 0)
        if name then
            local txt = (s == "cd" and string.format(L("冷却 %d 秒", "%ds cooldown"), math.ceil(left))) or (STATE[s] and L(STATE[s][1], STATE[s][2])) or L("未知", "unknown")
            v.lines[#v.lines + 1] = L("减伤轮转 下一次：", "Next cooldown: ") .. "|cffffffff" .. R.Short(name) .. "|r |cff999999(" .. txt .. ")|r"
        end
    end
    if f.slow and c.slowState then
        local x = L(f.slow.zh, f.slow.en)
        v.lines[#v.lines + 1] = c.slowState == "bad"
            and ("|cffff4040" .. string.format(L("%s没被减速 %d 秒！", "%s not slowed for %ds!"), x, math.floor(t - (c.noSince or t))) .. "|r")
            or ("|cff60d060" .. string.format(L("%s减速中", "%s slowed"), x) .. "|r")
    end
end

-- ---------- 机制复盘 ----------
-- 用 T（界面语言 / 发言语言）把这一场攒下的总数写成几行；⛔ 这里拿不到任何人的名字（收集时就没留）
local function recapLines(d, T)
    local out = {}
    local function avg(r) return r.n > 0 and r.sum / r.n or 0 end
    for _, x in ipairs(d.life) do
        out[#out + 1] = string.format(T("%s：出现 %d 次", "%s: %d spawned"), T(x.zh, x.en), x.seen)
            .. (x.n > 0 and string.format(T("，平均存活 %.1f 秒", ", avg alive %.1fs"), avg(x)) or "")
    end
    for _, x in ipairs(d.free) do
        out[#out + 1] = string.format(T("%s：%d 次，平均 %.1f 秒被救出", "%s: %d times, freed in %.1fs on average"), T(x.zh, x.en), x.n, avg(x))
    end
    for _, x in ipairs(d.swap) do
        out[#out + 1] = string.format(T("%s：换嘲 %d 次，换的时候 %s 层", "%s: %d tank swaps at %s stacks"), T(x.zh, x.en), #x.at, table.concat(x.at, " / "))
    end
    if d.slowN then
        out[#out + 1] = string.format(T("减速中断 %d 次，共 %d 秒", "Slow dropped %d times, %ds total"), d.slowN, math.floor(d.slowSec + 0.5))
    end
    if d.left then
        out[#out + 1] = d.left >= 0 and string.format(T("离狂暴还剩 %d 秒", "%ds before berserk"), math.floor(d.left))
            or string.format(T("超过狂暴 %d 秒", "%ds past berserk"), math.floor(-d.left))
    end
    if #d.casts > 0 then
        local parts = {}
        for i, x in ipairs(d.casts) do parts[i] = x[1] .. " ×" .. x[2] end
        out[#out + 1] = T("技能次数：", "Abilities: ") .. table.concat(parts, " · ")
    end
    return out
end
function Co.End(st, why)
    local c = st.co
    st.co = nil
    for _, p in pairs(RC.peers) do p.cd, p.cdAt = nil, nil end        -- 自报状态打完就丢
    if not st.drill then Co.ClearMarks() end
    if not c or not (why == "end" or why == "done") then return end
    local F = RC.Fight
    local t, f, B, rc = F.T(), st.f, st.B, c.rc
    if t < Co.MINLEN then return end
    slowClose(c, t)
    local d = { life = {}, free = {}, swap = {}, casts = {}, drill = st.drill, kill = st.kill, len = t, zh = B.zh, en = B.en }
    local rule = f.recap or {}
    for _, x in ipairs(rule.life or {}) do
        local r = rc.life[x.npc]
        if r and r.seen > 0 then d.life[#d.life + 1] = { zh = x.zh, en = x.en, seen = r.seen, n = r.n, sum = r.sum } end
    end
    for _, x in ipairs(rule.free or {}) do
        local r = rc.free[x.k]
        if r and r.n > 0 then d.free[#d.free + 1] = { zh = x.zh, en = x.en, n = r.n, sum = r.sum } end
    end
    for _, x in ipairs(rule.swap or {}) do
        local r = rc.swap[x.k]
        if r and #r.at > 0 then
            local at = {}
            for i = 1, math.min(#r.at, 8) do at[i] = r.at[i] end
            d.swap[#d.swap + 1] = { zh = x.zh, en = x.en, at = at }
        end
    end
    if f.slow and rc.slowSeen then d.slowN, d.slowSec = rc.slowN, rc.slowSec end
    if f.berserk then d.left = f.berserk - t end
    local seen = {}
    for _, m in ipairs(B.mech or {}) do
        local n = math.max(st.tot["s" .. m.id] or 0, st.tot["c" .. m.id] or 0)
        if n > 0 and not seen[m.id] then seen[m.id] = true; d.casts[#d.casts + 1] = { st.names[m.id] or tostring(m.id), n } end
    end
    Co.last = d
    if db().recap then Co.ShowRecap() end
end
function Co.RecapTitle(d, T)
    local res = d.drill and T("演练", "drill") or (d.kill == true and T("击杀", "kill")) or (d.kill == false and T("未击杀", "wipe")) or nil
    return T(d.zh, d.en) .. T(" · 机制复盘", " - mechanics recap") .. T("（", " (") .. (res and (res .. T("，", ", ")) or "")
        .. T("用时 ", "") .. RC.Fight.mmss(d.len) .. T("）", ")")
end
function Co.RecapLines(T)
    local d = Co.last
    if not d then return nil end
    local lines = recapLines(d, T or L)
    if #lines == 0 then lines[1] = (T or L)("这一场没有可复盘的机制数据。", "Nothing to recap for this pull.") end
    return lines, Co.RecapTitle(d, T or L)
end
function Co.CanPost() return db().post and Co.last and API.inRaid() and A.CanAssist() and true or false end
function Co.ShowRecap()
    local lines, title = Co.RecapLines(L)
    if not (lines and RC.UI and RC.UI.Card) then return false end
    local show = {}
    for i, s in ipairs(lines) do show[i] = "· " .. s end
    show[#show + 1] = "|cff999999" .. L("只讲机制，不记任何人；只留最近一场，出本就清。", "Mechanics only, nobody is named; kept for the last pull only.") .. "|r"
    local permOff = { "|cffff7777" .. L("永久关闭", "Never show") .. "|r", function()
        db().recap = false
        if RC.UI and RC.UI.HideCard then RC.UI.HideCard() end
        if R and R.Print then R.Print(L("已永久关闭团本机制复盘卡（可在 设置 → 团本 重新打开）", "Raid mechanics recap card disabled permanently (re-enable in Settings > Raids)")) end
    end }
    RC.UI.Card(title, show, Co.CanPost() and { L("发到团队频道", "Post to raid chat"), function() Co.Post() end } or nil, permOff)
    return true
end
-- 发到团队频道：点了才发；团长 / 助理；一次最多 4 行；不带插件名
function Co.Post()
    if not Co.CanPost() then return false, db().post and "notlead" or "off" end
    local t = clock()
    if t - (Co.postAt or -99) < Co.POSTGAP then return false, "cd" end
    local lines, title = Co.RecapLines(C)
    local out, cur = { title }, nil
    for _, s in ipairs(lines) do
        if cur and #cur + #s + 3 <= 240 and #out < 4 then cur = cur .. C("；", "; ") .. s
        else
            if cur then out[#out + 1] = cur end
            cur = s
        end
    end
    if cur then out[#out + 1] = cur end
    while #out > 4 do table.remove(out) end
    Co.postAt = t
    for _, s in ipairs(out) do if SendChatMessage then pcall(SendChatMessage, s:sub(1, 255), "RAID") end end
    return true, #out
end

-- ---------- 设置变了 / 进出副本 / 出本关闭 ----------
function Co.Zone()
    Co.Announce()
    if not Co.IsExec() and next(Co.mine) then Co.ClearMarks() end
end
function Co.OnEvent(e)
    if e == "GROUP_ROSTER_UPDATE" then Co.Announce() end
end
function Co.Shutdown()
    pcall(Co.ClearMarks)
    Co.mine = {}
    Co.last, Co.sentMode, Co.postAt, Co.sets = nil, nil, nil, nil
end
