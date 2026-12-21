-- 无限「团本」页签：任务分配（12-10，HOLD）—— 逻辑；页面见 RaidAssignUI.lua
-- 用户 12-10：「然后自动的分配任务。目前自动分配任务还是太繁琐了，要做一个视图，这些都一次性的这个插件里就做好」
--   · 人从哪来：在团里（≥2 人）= 当前团队成员（GetRaidRosterInfo），名单里有同名的就借它的 slot / 职责 / 专精 / 职业；
--     不在团里 = 当前名单（名单对照 J.Current：导入串 / 同步包这场，替补不算）
--     职责：slot（mt*/ot* 坦，h: 治，d: 输出）→ 名单 r（T/H/D）→ 专精字 → 团队职责 → 主坦克标记 → 按职业估（标「估」）
--   · 一键自动分配：主坦 / 副坦（slot mt* / ot* 优先）· 治疗先每个坦克 2 个、剩下按小队 · 驱散按职业能力平均分 · 打断近战轮流
--     首领模板（A.BOSSES）：腐朽古树「疾病驱散」排满 + 三条提示行；班达拉尔暂用通用
--   · 发布：只在玩家点按钮时发（团队 / 团队警告，逐人密语），每行间隔 0.3~0.5 秒（C_Timer.After 链，不是逐帧刷新）；
--     ⛔ 文案不带插件名；超过 255 字节按人名边界拆行
--   · 存档 GearInsightForeverDB.raidAssign（账号级）：每个首领留最近 A.KEEP 场，打开同一首领自动带出；名单里没有的人页面上标红
--   ⛔ 不注册战斗日志事件、不建逐帧刷新、不打分不排名
local _, ns = ...; ns = _G.GearInsightForever or ns
local L = function(a, b) return ns.L(a, b) end
local C = function(a, b) return ns.ChatL and ns.ChatL(a, b) or a end
local R = ns.Raid
local API = R.API
local A = {}
R.ASG = A

A.KEEP = 5        -- 每个首领留最近几场
A.SLOTS = 5       -- 一行最多几个人（驱散 / 打断 / 自定义）
A.MAXB = 255
A.WMAX = 40
A.RATES = { 0.3, 0.4, 0.5 }

-- 首领：key 进存档，⛔ 别改；新首领往这里加（full = 哪类驱散排满，dl = 驱散行改名，notes = 提示行）
A.BOSSES = {
    { key = "bandalar", zh = "班达拉尔（巅峰守卫）", en = "Bandalar" },
    { key = "ancient", zh = "腐朽古树", en = "Rotting Ancient", full = { disease = true },
        dl = { disease = { "疾病（真菌感染）", "Disease (Fungal Infection)" } },
        notes = {
            { "身上有真菌感染的人跑开别扎堆", "Fungal Infection on you: move away from others" },
            { "除坦克外别站 Boss 正面（腐烂打击/腐烂吐息）", "Non-tanks: never stand in front of the boss" },
            { "蘑菇孢子爆炸别站", "Stay out of mushroom spore explosions" },
        } },
    { key = "onyxia", zh = "奥妮克希亚", en = "Onyxia",
        notes = {
            { "P1/P3 龙头背对人群，龙尾不站人", "Face Onyxia away from raid, stay clear of tail" },
            { "P2 分散躲深呼吸，近战/法师优先清幼龙", "Spread for Deep Breath in P2, clear whelps fast" },
        } },
    { key = "gen", zh = "通用", en = "General" },
}
-- 驱散：哪些职业能驱
A.DISP = {
    { k = "disease", zh = "疾病", en = "Disease", cls = { PRIEST = true, PALADIN = true, SHAMAN = true } },
    { k = "magic", zh = "魔法", en = "Magic", cls = { PRIEST = true, PALADIN = true } },
    { k = "curse", zh = "诅咒", en = "Curse", cls = { MAGE = true, DRUID = true } },
    { k = "poison", zh = "中毒", en = "Poison", cls = { DRUID = true, PALADIN = true, SHAMAN = true } },
}
A.INT = { ROGUE = 1, WARRIOR = 2, SHAMAN = 3, MAGE = 4 }   -- 打断：近战先
A.MK = { { "星星", "Star" }, { "大饼", "Circle" }, { "菱形", "Diamond" }, { "三角", "Triangle" }, { "月亮", "Moon" }, { "方块", "Square" }, { "红叉", "Cross" }, { "骷髅", "Skull" } }
local HORD = { PALADIN = 1, PRIEST = 2, DRUID = 3, SHAMAN = 4 }   -- 上坦克的治疗：骑 > 牧 > 德 > 萨（萨满留给小队）
local DEF = { on = true, rw = false, wsp = true, notes = true, mark = true, rate = 0.4, rc = true }   -- 12-15 rc = 岗位按当前团核对

-- ---------- 存档 ----------
function A.DB()
    local db = ns.db or {}
    db.raidAssign = type(db.raidAssign) == "table" and db.raidAssign or {}
    local d = db.raidAssign
    for k, v in pairs(DEF) do if d[k] == nil then d[k] = v end end
    d.saves = type(d.saves) == "table" and d.saves or {}
    return d
end
function A.On() return A.DB().on and true or false end
function A.Rate()
    local r = tonumber(A.DB().rate) or 0.4
    return math.max(0.3, math.min(0.5, r))
end
function A.Boss(key)
    key = key or A.DB().boss
    for _, b in ipairs(A.BOSSES) do
        if b.key == key then
            -- 12-11 团长指挥：副本模块（按需子插件）里的首领先只占个名字，第一次用到才让指挥引擎把那个副本模块加载进来
            if b.lazy and A.Lazy then local z = b.lazy; b.lazy = nil; pcall(A.Lazy, b, z) end
            return b
        end
    end
    return A.BOSSES[#A.BOSSES]
end
-- 12-11 追加首领（指挥引擎 / 副本模块调）：⛔ 只增不改 —— 同 key 的把新字段并进原来那张表，「通用」永远留在最后
function A.AddBoss(b)
    if type(b) ~= "table" or type(b.key) ~= "string" then return nil end
    for _, x in ipairs(A.BOSSES) do
        if x.key == b.key then
            if x ~= b then for k, v in pairs(b) do x[k] = v end end
            return x
        end
    end
    table.insert(A.BOSSES, #A.BOSSES, b)
    return b
end
function A.Saves(key)
    local d = A.DB()
    local s = type(d.saves[key]) == "table" and d.saves[key] or {}
    d.saves[key] = s
    for i = #s, 1, -1 do if type(s[i]) ~= "table" or type(s[i].rows) ~= "table" then table.remove(s, i) end end
    return s
end
function A.Store(a)
    if type(a) ~= "table" then return end
    a.at = API.now()
    local s = A.Saves(a.boss)
    for i = #s, 1, -1 do if s[i] == a then table.remove(s, i) end end
    table.insert(s, 1, a)
    while #s > A.KEEP do table.remove(s) end
end

-- ---------- 人 ----------
local RW = { t = "tank", tank = "tank", h = "heal", heal = "heal", healer = "heal", d = "dps", dps = "dps" }
local RM = { TANK = "tank", HEALER = "heal", DAMAGER = "dps" }
local GUESS = { PRIEST = "heal", PALADIN = "heal", SHAMAN = "heal", DRUID = "heal" }
local function low(s) return (s:gsub("[A-Z]", function(c) return string.char(c:byte() + 32) end)) end
local function role(r) return type(r) == "string" and RW[low(r)] or nil end
local CN2F
local function clsFile(c)
    if type(c) ~= "string" or c == "" then return nil end
    local CN = ns.RaidScanData.CLASS_CN
    local u = c:gsub("[a-z]", function(x) return string.char(x:byte() - 32) end)
    if CN[u] then return u end
    if not CN2F then CN2F = {}; for f, n in pairs(CN) do CN2F[n] = f end end
    return CN2F[c]
end
local function specRole(s)
    if type(s) ~= "string" then return nil end
    if s:find("防护") or s:find("守护") or s:find("坦") then return "tank" end
    if s:find("神圣") or s:find("戒律") or s:find("恢复") or s:find("治疗") then return "heal" end
    return nil
end
local function slotRole(s)
    if type(s) ~= "string" then return nil end
    if s:find("^mt") or s:find("^ot") then return "tank" elseif s:find("^h:") then return "heal" elseif s:find("^d:") then return "dps" end
end
local function mk(p, m)
    local S = ns.RaidScan
    local x = { n = p and p.n or m.full, slot = p and type(p.slot) == "string" and p.slot or nil, spec = p and p.spec,
        cls = clsFile(p and p.cls) or (m and m.cls) or (p and type(p.slot) == "string" and clsFile(p.slot:match("^%a+:(%a+)"))),
        grp = tonumber(m and m.group) or tonumber(p and p.grp), unit = m and m.unit, me = m and m.me, mtf = m and m.mt or nil }
    if m and m.full and m.full:find(" ", 1, true) then x.n = m.full end
    x.key = S.Key(x.n)
    x.r = slotRole(x.slot) or role(p and p.r) or specRole(x.spec)
    if not x.r and m and m.unit and UnitGroupRolesAssigned then
        local ok, v = pcall(UnitGroupRolesAssigned, m.unit)
        x.r = ok and RM[v] or nil
    end
    if not x.r and m and m.mt then x.r = "tank" end
    if not x.r then x.r = GUESS[x.cls or ""] or "dps"; x.guess = true end
    return x
end
-- { src = "group" | "list" | nil, title, ppl = { 人 }, byKey }
function A.Pool()
    local S, J = ns.RaidScan, ns.RaidScanRoster
    local list
    if J and J.Current then local ok, v = pcall(J.Current); if ok and type(v) == "table" then list = v end end
    local byKey, byFirst, lst = {}, {}, {}
    for _, p in ipairs(list and type(list.ppl) == "table" and list.ppl or {}) do
        if type(p) == "table" and type(p.n) == "string" and p.n ~= "" then
            byKey[S.Key(p.n)] = p; byFirst[S.Key(S.First(p.n))] = p; lst[#lst + 1] = p
        end
    end
    local out = { ppl = {}, byKey = {}, title = list and list.title }
    local units = API.inGroup() and S.Units() or {}
    if #units >= 2 then
        out.src = "group"
        for _, m in ipairs(units) do
            local p = byKey[m.key] or (not m.full:find(" ", 1, true) and byFirst[m.key]) or nil
            out.ppl[#out.ppl + 1] = mk(p, m)
        end
    elseif #lst > 0 then
        out.src = "list"
        for _, p in ipairs(lst) do if p.st ~= "bench" then out.ppl[#out.ppl + 1] = mk(p, nil) end end
    end
    for _, x in ipairs(out.ppl) do out.byKey[x.key] = x end
    return out
end
function A.Find(pool, name) return type(name) == "string" and pool.byKey[ns.RaidScan.Key(name)] or nil end

-- ---------- 12-15 岗位按当前团核对（用户截图：深穴岗位里排着上一场的「不惑之刃 丨 / 小米 随心 / 永恩 双剑划斩」，「和当前的团队不符合」）----------
--   根因：存档按首领存（saves[首领] 留最近 A.KEEP 场），打开首领 / 指挥战术卡都直接拿最近一场，不管是不是这个团排的
--   名字对人（同 RaidAutoInv AI.InGroup）：先比全名「名 姓」；对不上、且有一边只有名 → 按名对，团里这个名只有一个人才算
function A.Match(pool, name)
    if type(name) ~= "string" or name == "" or type(pool) ~= "table" then return nil end
    local p = A.Find(pool, name)
    if p then return p end
    local S = ns.RaidScan
    local f, only, hit = S.Key(S.First(name)), not name:find(" ", 1, true), nil
    for _, x in ipairs(pool.ppl or {}) do
        if (only or not tostring(x.n):find(" ", 1, true)) and S.Key(S.First(x.n)) == f then
            if hit then return nil end   -- 同名不止一个：不猜
            hit = x
        end
    end
    return hit
end
-- 这份分配和当前团对得上多少（只在团里核对；设置关了 / 不在团里 → nil）
--   → { named = 分配里排了几个人, here = 其中在团里的, miss = { 名字 = true }, nmiss, stale = 上一场 / 别的团留下的 }
--   stale：不在团的 ≥2 人且占排了的人 ≥1/4（换一两个替补不算；截图那场 9 人里 3 个不在）
function A.Fit(a, pool)
    if not (A.DB().rc and type(a) == "table" and type(pool) == "table" and pool.src == "group" and #pool.ppl > 0) then return nil end
    local seen, o = {}, { named = 0, here = 0, nmiss = 0, miss = {} }
    for _, row in ipairs(type(a.rows) == "table" and a.rows or {}) do
        for _, n in ipairs(type(row.who) == "table" and row.who or {}) do
            if type(n) == "string" and n ~= "" and not seen[n] then
                seen[n] = true; o.named = o.named + 1
                if A.Match(pool, n) then o.here = o.here + 1 else o.miss[n] = true; o.nmiss = o.nmiss + 1 end
            end
        end
    end
    o.stale = o.nmiss >= 2 and o.nmiss * 4 >= o.named
    return o
end
-- 这个首领现在该用哪一份：最近一场对得上当前团就用它；对不上 → 存档里另一场对得上的（别的团 / 上次这个团排过的）提到最前面（⛔ 不删任何一场）；
--   都对不上 → 还是最近一场（页面 / 战术卡提示「按当前团重新分配」）
function A.Pick(key, pool)
    local s = A.Saves(key)
    local f = s[1] and A.Fit(s[1], pool or A.Pool())
    if not (f and f.stale) then return s[1], f end
    pool = pool or A.Pool()
    for i = 2, #s do
        local g = A.Fit(s[i], pool)
        if g and not g.stale and g.here > 0 then local x = s[i]; table.remove(s, i); table.insert(s, 1, x); return x, g end
    end
    return s[1], f
end
-- 空着的岗位（要人的、一个没排 / 排的人都不在团）：当前团里能上的人（主坦不算），最多 n 个
function A.PostSuggest(row, a, pool)
    local P = A.PostDef(row, a)
    if not (P and (tonumber(P.n) or 0) > 0 and P.auto ~= "tanks" and type(pool) == "table") then return nil end
    local skip
    for _, r in ipairs(a and a.rows or {}) do
        local m = r.k == "mt" and type(r.who) == "table" and A.Match(pool, r.who[1])
        if m then skip = { [m.key] = true } end
    end
    local out = {}
    for _, p in ipairs(A.PostCands(P, pool, skip)) do if #out < math.min(tonumber(P.n), A.SLOTS) then out[#out + 1] = p.n end end
    return out
end

-- ---------- 12-11 首领专属岗位（副本模块的 B.posts；行 k = "post"）----------
--   岗位 P = { k, zh, en, n = 最多几人（0 = 只有数值）, ord = 有先后, roles = { 职责… }, cls = { 职业优先级… }, strict = 只要这些职业,
--             part = { 第几份, 共几份 }（把能选的人平均分）, auto = "tanks"（主坦、副坦）, num = { def, opts = {…}, unit = { 中, 英 }, zero = { 中, 英 } } }
--   行 = { k = "post", pk = P.k, t = 中文名, en = 英文名, who = {…}, v = 数值 }（名字存在行里：副本模块没加载也照样能显示）
function A.PostDef(row, a)
    local B = A.Boss(a and a.boss)
    for _, P in ipairs(B.posts or {}) do if P.k == row.pk then return P end end
end
local function idx(list, v) for i, x in ipairs(list or {}) do if x == v then return i end end end
function A.PostCands(P, pool, skip)
    local out = {}
    for _, p in ipairs(pool.ppl) do
        local okp = not (skip and skip[p.key])
        if okp and P.roles and #P.roles > 0 then okp = idx(P.roles, p.r) ~= nil end
        if okp and P.strict then okp = idx(P.cls, p.cls) ~= nil end
        if okp then out[#out + 1] = p end
    end
    table.sort(out, function(x, y)
        local i, j = idx(P.roles, x.r) or 9, idx(P.roles, y.r) or 9
        if i ~= j then return i < j end
        i, j = idx(P.cls, x.cls) or 99, idx(P.cls, y.cls) or 99
        if i ~= j then return i < j end
        return x.n < y.n
    end)
    return out
end
function A.PostRows(B, pool, rows, mt, ot)
    local load = {}
    local skip = mt and { [mt.key] = true } or nil   -- 主坦不排别的岗位
    for _, P in ipairs(B.posts or {}) do
        local row = { k = "post", pk = P.k, t = P.zh, en = P.en, who = {} }
        if P.num then row.v = P.num.def end
        local n = math.min(tonumber(P.n) or 0, A.SLOTS)
        if n > 0 and P.auto == "tanks" then
            row.who = { mt and mt.n, mt and ot and ot.n or nil }
        elseif n > 0 then
            local c = A.PostCands(P, pool, skip)
            if P.part then
                for i, p in ipairs(c) do if (i - 1) % P.part[2] + 1 == P.part[1] and #row.who < n then row.who[#row.who + 1] = p.n end end
            else
                -- 身上专属岗位少的先排（同样多的保持 PostCands 的顺序）
                local pick = {}
                for i, p in ipairs(c) do pick[i] = { p = p, i = i, l = load[p.key] or 0 } end
                table.sort(pick, function(x, y) if x.l ~= y.l then return x.l < y.l end return x.i < y.i end)
                for i = 1, math.min(n, #pick) do row.who[i] = pick[i].p.n; load[pick[i].p.key] = (load[pick[i].p.key] or 0) + 1 end
            end
        end
        rows[#rows + 1] = row
    end
end
function A.NumText(row, a, chat)
    local P = A.PostDef(row, a)
    local N = P and P.num
    local function t2(x) if chat then return C(x[1], x[2]) end return L(x[1], x[2]) end
    if N and N.zero and tonumber(row.v) == 0 then return t2(N.zero) end
    return tostring(row.v) .. (N and N.unit and t2(N.unit) or "")
end
-- 点一下换下一个可选值
function A.NextNum(a, row)
    local P = A.PostDef(row, a)
    local o = P and P.num and P.num.opts
    if not o or #o == 0 then return end
    row.v = o[(idx(o, row.v) or 0) % #o + 1]
    A.Store(a)
end

-- ---------- 自动分配 ----------
local function byName(a, b) return a.n < b.n end
local function trank(p)
    local s = p.slot or ""
    if s:find("^mt") then return 1 elseif s:find("^ot") then return 2 elseif p.mtf then return 3 end
    return p.guess and 5 or 4
end
function A.Groups(pool)
    local seen, gs = {}, {}
    for _, p in ipairs(pool.ppl) do if p.grp and not seen[p.grp] then seen[p.grp] = true; gs[#gs + 1] = p.grp end end
    if #gs == 0 then for g = 1, math.max(1, math.ceil(#pool.ppl / 5)) do gs[#gs + 1] = g end end
    table.sort(gs)
    return gs
end
function A.Auto(key, pool)
    pool = pool or A.Pool()
    local B = A.Boss(key)
    local tanks, heals = {}, {}
    for _, p in ipairs(pool.ppl) do
        if p.r == "tank" then tanks[#tanks + 1] = p elseif p.r == "heal" then heals[#heals + 1] = p end
    end
    table.sort(tanks, function(a, b)
        local x, y = trank(a), trank(b)
        if x ~= y then return x < y end
        if (a.slot or "") ~= (b.slot or "") then return (a.slot or "") < (b.slot or "") end
        return a.n < b.n
    end)
    local mt = tanks[1]
    local ot
    for i = 2, #tanks do if trank(tanks[i]) == 2 then ot = tanks[i]; break end end
    ot = ot or tanks[2]
    local rows = { { k = "mt", who = { mt and mt.n }, mk = 6 }, { k = "ot", who = { ot and ot.n }, mk = 7 } }
    -- 治疗：每个坦克先 2 个（交替主 / 副），剩下的按小队（自己那队优先），队比人少 → 多出来的治疗管全团
    table.sort(heals, function(a, b)
        local x, y = HORD[a.cls or ""] or 9, HORD[b.cls or ""] or 9
        if x ~= y then return x < y end
        if (a.slot or "") ~= (b.slot or "") then return (a.slot or "") < (b.slot or "") end
        return a.n < b.n
    end)
    local tk = {}
    if mt then tk[#tk + 1] = "mt" end
    if ot then tk[#tk + 1] = "ot" end
    local nT = math.min(#heals, 2 * #tk)
    local hr = {}
    for i = 1, nT do hr[i] = { k = "heal", who = { heals[i].n }, tgt = tk[(i - 1) % #tk + 1] } end
    local rest = {}
    for i = nT + 1, #heals do rest[#rest + 1] = heals[i] end
    if #rest > 0 then
        local gs = A.Groups(pool)
        local tg = {}
        if #rest >= #gs then
            local left = {}
            for _, g in ipairs(gs) do left[g] = true end
            for i, h in ipairs(rest) do if h.grp and left[h.grp] then tg[i] = "g" .. h.grp; left[h.grp] = nil end end
            for i = 1, #rest do
                if not tg[i] then
                    for _, g in ipairs(gs) do if left[g] then tg[i] = "g" .. g; left[g] = nil; break end end
                    tg[i] = tg[i] or "all"
                end
            end
        else
            local per = math.ceil(#gs / #rest)
            for i = 1, #rest do
                local part = {}
                for j = (i - 1) * per + 1, math.min(i * per, #gs) do part[#part + 1] = "g" .. gs[j] end
                tg[i] = (#part > 0 and #part < #gs) and table.concat(part, "+") or "all"
            end
        end
        for i, h in ipairs(rest) do hr[#hr + 1] = { k = "heal", who = { h.n }, tgt = tg[i] } end
    end
    for _, x in ipairs(hr) do rows[#rows + 1] = x end
    -- 驱散：能驱的人少的类先排；每类默认 2 人（模板 full = 排满），谁身上任务少先给谁，输出先于治疗；坦克不排
    local load, dr = {}, {}
    local order = {}
    for _, d in ipairs(A.DISP) do
        local c = {}
        for _, p in ipairs(pool.ppl) do if p.r ~= "tank" and p.cls and d.cls[p.cls] then c[#c + 1] = p end end
        order[#order + 1] = { d = d, c = c }
    end
    table.sort(order, function(a, b) if #a.c ~= #b.c then return #a.c < #b.c end return a.d.k < b.d.k end)
    for _, o in ipairs(order) do
        local want = (B.full and B.full[o.d.k]) and A.SLOTS or 2
        table.sort(o.c, function(a, b)
            local x, y = load[a.key] or 0, load[b.key] or 0
            if x ~= y then return x < y end
            if (a.r == "heal") ~= (b.r == "heal") then return b.r == "heal" end
            return a.n < b.n
        end)
        local who = {}
        for i = 1, math.min(want, #o.c) do who[i] = o.c[i].n; load[o.c[i].key] = (load[o.c[i].key] or 0) + 1 end
        dr[o.d.k] = { k = "disp", dt = o.d.k, who = who }
    end
    for _, d in ipairs(A.DISP) do rows[#rows + 1] = dr[d.k] end
    -- 打断：盗贼 / 战士 / 萨满 / 法师（不含坦克 / 治疗），近战先，最多 4 个轮流
    local ints = {}
    for _, p in ipairs(pool.ppl) do if p.r == "dps" and A.INT[p.cls or ""] then ints[#ints + 1] = p end end
    table.sort(ints, function(a, b) local x, y = A.INT[a.cls], A.INT[b.cls]; if x ~= y then return x < y end return a.n < b.n end)
    local iw = {}
    for i = 1, math.min(4, #ints) do iw[i] = ints[i].n end
    rows[#rows + 1] = { k = "int", who = iw }
    A.PostRows(B, pool, rows, mt, ot)
    for _, n in ipairs(B.notes or {}) do rows[#rows + 1] = { k = "note", t = n[1], en = n[2] } end
    local a = { boss = B.key, src = pool.src, rows = rows }
    A.Store(a)
    return a
end

-- 当前首领的分配：存档里最近一场；没有就按名单自动生成一份（有人的时候）
function A.Select(key)
    local d = A.DB()
    d.boss = A.Boss(key).key
    A.cur = A.Pick(d.boss)   -- 12-15 最近一场对不上当前团、存档里另一场对得上 → 用那一场
    if not A.cur then
        local pool = A.Pool()
        if #pool.ppl > 0 then A.cur = A.Auto(d.boss, pool) end
    end
    return A.cur
end
function A.Cur()
    local k = A.Boss().key
    if not (A.cur and A.cur.boss == k) then A.Select(k) end
    return A.cur
end

-- ---------- 改 ----------
function A.SetWho(a, row, i, name)
    if type(row) ~= "table" then return end
    row.who = type(row.who) == "table" and row.who or {}
    if name == nil then if row.who[i] then table.remove(row.who, i) end
    else
        for j = #row.who, 1, -1 do if row.who[j] == name and j ~= i then table.remove(row.who, j); if j < i then i = i - 1 end end end
        if i > #row.who + 1 then i = #row.who + 1 end
        row.who[i] = name
    end
    A.Store(a)
end
function A.SetTgt(a, row, t) row.tgt = t; A.Store(a) end
function A.SetMark(a, row, m) row.mk = m; A.Store(a) end
function A.AddCustom(a, text)
    text = tostring(text or ""):gsub("^[ \t　]+", ""):gsub("[ \t　]+$", "")
    if text == "" or type(a) ~= "table" then return nil end
    local row = { k = "cust", t = text, who = {} }
    a.rows[#a.rows + 1] = row
    A.Store(a)
    return row
end
function A.DelRow(a, idx) if a and a.rows[idx] then table.remove(a.rows, idx); A.Store(a) end end
-- 空白分配（没人时也能手动排）
function A.Blank(key)
    local a = A.Auto(key, { ppl = {}, byKey = {} })
    A.cur = a
    return a
end

-- ---------- 12-20 一键读入所有人物ID填满全本 BOSS + 跨 BOSS 调换任务 ----------
function A.EnsureBosses()
    if R.CMD and R.CMD.On() and R.CMD.Load then pcall(R.CMD.Load) end
    return A.BOSSES
end

function A.StepBoss(delta)
    A.EnsureBosses()
    local curK = A.Boss().key
    local pos = 1
    for i, b in ipairs(A.BOSSES) do
        if b.key == curK then pos = i; break end
    end
    local n = #A.BOSSES
    local nxt = ((pos - 1 + (delta or 1)) % n) + 1
    return A.Select(A.BOSSES[nxt].key), A.BOSSES[nxt]
end

-- 读入当前团队/名单所有人物 ID，一次性自动填入全部非通用 BOSS（bossKeys 可选，默认全部 BOSS）
function A.AutoAll(pool, bossKeys)
    A.EnsureBosses()
    pool = pool or A.Pool()
    if #pool.ppl == 0 then return 0, 0, "nobody" end
    local keys = bossKeys
    if type(keys) ~= "table" or #keys == 0 then
        keys = {}
        for _, b in ipairs(A.BOSSES) do
            if b.key ~= "gen" then keys[#keys + 1] = b.key end
        end
    end
    local curK = A.Boss().key
    local filled = 0
    for _, k in ipairs(keys) do
        local a = A.Auto(k, pool)
        if a then
            filled = filled + 1
            if k == curK then A.cur = a end
        end
    end
    if not A.cur or A.cur.boss ~= curK then A.Select(curK) end
    return filled, #pool.ppl
end

-- 当前 BOSS 内直接互换两个格子里的人物（如把主坦与副坦、驱散1与打断2 直接对调）
function A.SwapSlots(a, r1, s1, r2, s2)
    a = a or A.Cur()
    if not (a and a.rows and a.rows[r1] and a.rows[r2]) then return false end
    if r1 == r2 and s1 == s2 then return false end
    local row1, row2 = a.rows[r1], a.rows[r2]
    row1.who = type(row1.who) == "table" and row1.who or {}
    row2.who = type(row2.who) == "table" and row2.who or {}
    local n1, n2 = row1.who[s1], row2.who[s2]
    if not n1 and not n2 then return false end
    if r1 == r2 then
        row1.who[s1], row1.who[s2] = n2, n1
        -- 压缩空洞
        local comp = {}
        for j = 1, A.SLOTS do if row1.who[j] then comp[#comp + 1] = row1.who[j] end end
        row1.who = comp
    else
        A.SetWho(a, row1, s1, n2)
        A.SetWho(a, row2, s2, n1)
    end
    A.Store(a)
    return true, n1, n2
end

-- 按人名互换/替换任务（allBosses=true 跨全部 BOSS 一键互换 A <-> B；false 仅当前 BOSS）
function A.SwapPlayers(nameA, nameB, allBosses)
    if type(nameA) ~= "string" or nameA == "" or type(nameB) ~= "string" or nameB == "" or nameA == nameB then
        return 0
    end
    local S = ns.RaidScan
    local kA, kB = S.Key(nameA), S.Key(nameB)
    local function swapIn(a)
        if type(a) ~= "table" or type(a.rows) ~= "table" then return false end
        local touched = false
        for _, row in ipairs(a.rows) do
            if type(row.who) == "table" then
                for j, nm in ipairs(row.who) do
                    local k = S.Key(nm)
                    if k == kA then row.who[j] = nameB; touched = true
                    elseif k == kB then row.who[j] = nameA; touched = true end
                end
            end
        end
        if touched then A.Store(a) end
        return touched
    end
    if not allBosses then
        return swapIn(A.Cur()) and 1 or 0
    end
    A.EnsureBosses()
    local cnt = 0
    local curK = A.Boss().key
    for _, b in ipairs(A.BOSSES) do
        local s = A.Saves(b.key)
        local target = (b.key == curK and A.cur) or s[1]
        if target and swapIn(target) then cnt = cnt + 1 end
    end
    return cnt
end

-- 某一行能选的人（驱散 / 打断按职业过滤；治疗行先列治疗；坦克行先列坦克）
local RO = { tank = 1, heal = 2, dps = 3 }
function A.Cands(row, pool)
    local out = {}
    local d
    if row.k == "post" then
        local P = A.PostDef(row, A.cur)
        if P then
            out = A.PostCands(P, pool)
            if #out > 0 then return out end
        end
    end
    if row.k == "disp" then for _, x in ipairs(A.DISP) do if x.k == row.dt then d = x end end end
    for _, p in ipairs(pool.ppl) do
        local okp = true
        if d then okp = p.cls ~= nil and d.cls[p.cls] == true
        elseif row.k == "int" then okp = A.INT[p.cls or ""] ~= nil
        elseif row.k == "heal" then okp = p.r == "heal" end
        if okp then out[#out + 1] = p end
    end
    if row.k == "heal" and #out == 0 then for _, p in ipairs(pool.ppl) do out[#out + 1] = p end end
    local first = row.k == "mt" or row.k == "ot"
    table.sort(out, function(a, b)
        if first and (a.r == "tank") ~= (b.r == "tank") then return a.r == "tank" end
        local x, y = RO[a.r] or 4, RO[b.r] or 4
        if x ~= y then return x < y end
        return a.n < b.n
    end)
    return out
end
-- 名单变了：分配里有、现在名单 / 团队里没有的人（页面标红）
function A.Missing(a, pool)
    local out = {}
    if not (a and pool and #pool.ppl > 0) then return out end
    for _, row in ipairs(a.rows) do
        for _, n in ipairs(type(row.who) == "table" and row.who or {}) do if not A.Match(pool, n) then out[n] = true end end   -- 12-15 只有名的按唯一名对
    end
    return out
end

-- ---------- 文字 ----------
local function tx(chat, a, b) if chat then return C(a, b) end return L(a, b) end
function A.BossName(key, chat) local b = A.Boss(key); return tx(chat, b.zh, b.en) end
function A.TgtText(tgt, a, chat)
    local tank
    if tgt == "mt" or tgt == "ot" then
        for _, r in ipairs(a and a.rows or {}) do if r.k == tgt then tank = r.who and r.who[1] end end
        local s = tgt == "mt" and tx(chat, "主坦", "MT") or tx(chat, "副坦", "OT")
        return tank and (s .. "(" .. tank .. ")") or s
    end
    if tgt == "all" then return tx(chat, "全团", "Raid") end
    local gs = {}
    for g in tostring(tgt or ""):gmatch("g(%d)") do gs[#gs + 1] = g end
    if #gs > 0 then return string.format(tx(chat, "%s队", "Grp %s"), table.concat(gs, "+")) end
    return "?"
end
function A.MarkName(i, chat) local m = A.MK[tonumber(i) or 0]; return m and tx(chat, m[1], m[2]) or tx(chat, "不标", "none") end
function A.DispName(dt, a, chat)
    local b = A.Boss(a and a.boss)
    local o = b.dl and b.dl[dt]
    if o then return tx(chat, o[1], o[2]) end
    for _, d in ipairs(A.DISP) do if d.k == dt then return tx(chat, d.zh, d.en) end end
    return tostring(dt)
end
function A.RowLabel(row, a)
    local k = row.k
    if k == "mt" then return L("主坦", "Main tank") elseif k == "ot" then return L("副坦", "Off tank")
    elseif k == "heal" then return L("治疗", "Healer")
    elseif k == "disp" then return L("驱散·", "Dispel: ") .. A.DispName(row.dt, a)
    elseif k == "int" then return L("打断顺序", "Interrupts")
    elseif k == "note" then return L("提示：", "Note: ") .. L(row.t or "", row.en or row.t or "")
    elseif k == "post" then return L(row.t or "", row.en or row.t or "") end
    return tostring(row.t or "")
end

-- 按字节切，不切断中文（UTF-8 续字节 0x80-0xBF 不当切点）
local function cut(s, max)
    if #s <= max then return s, nil end
    local i = max
    while i > 1 do
        local b = s:byte(i + 1)
        if not b or b < 0x80 or b >= 0xC0 then break end
        i = i - 1
    end
    return s:sub(1, i), s:sub(i + 1)
end
A.Cut = cut
-- 前缀 + 一串人：超长按人名边界拆成多行（续行同前缀）
local function pack(out, prefix, items, sep)
    local cur = prefix
    local n = 0
    for _, it in ipairs(items) do
        local nxt = n == 0 and (cur .. it) or (cur .. sep .. it)
        if #nxt > A.MAXB and n > 0 then out[#out + 1] = cur; cur = prefix .. it; n = 1
        else cur = nxt; n = n + 1 end
    end
    while #cur > A.MAXB do local h, t = cut(cur, A.MAXB); out[#out + 1] = h; cur = t end
    if cur ~= "" then out[#out + 1] = cur end
end
local function mkIcon(i) i = tonumber(i); return (i and i >= 1 and i <= 8) and ("{rt" .. i .. "}") or "" end

-- 团队频道：一行一个任务
function A.Lines(a, withNotes)
    local out = {}
    if type(a) ~= "table" then return out end
    if withNotes == nil then withNotes = A.DB().notes end
    local sep = C("、", ", ")
    out[#out + 1] = string.format(C("【%s】任务分配：", "[%s] assignments:"), A.BossName(a.boss, true))
    local t = {}
    for _, r in ipairs(a.rows) do
        if (r.k == "mt" or r.k == "ot") and r.who and r.who[1] then
            t[#t + 1] = (r.k == "mt" and C("主坦 ", "MT ") or C("副坦 ", "OT ")) .. mkIcon(r.mk) .. r.who[1]
        end
    end
    if #t > 0 then pack(out, C("坦克：", "Tanks: "), t, C("，", ", ")) end
    -- 治疗：按目标合并（主坦 → 副坦 → 各队 → 全团）
    local tg, ord = {}, {}
    for _, r in ipairs(a.rows) do
        if r.k == "heal" and r.who and r.who[1] then
            local k = r.tgt or "all"
            if not tg[k] then tg[k] = {}; ord[#ord + 1] = k end
            tg[k][#tg[k] + 1] = r.who[1]
        end
    end
    local function w(k) if k == "mt" then return 0 elseif k == "ot" then return 1 elseif k == "all" then return 99 end return 10 + (tonumber(k:match("g(%d)")) or 9) end
    table.sort(ord, function(x, y) if w(x) ~= w(y) then return w(x) < w(y) end return x < y end)
    for _, k in ipairs(ord) do pack(out, C("治疗 ", "Heal ") .. A.TgtText(k, a, true) .. C("：", ": "), tg[k], sep) end
    for _, r in ipairs(a.rows) do
        local who = type(r.who) == "table" and r.who or {}
        if r.k == "disp" and #who > 0 then pack(out, C("驱散 ", "Dispel ") .. A.DispName(r.dt, a, true) .. C("：", ": "), who, sep)
        elseif r.k == "int" and #who > 0 then pack(out, C("打断顺序：", "Interrupt order: "), who, " → ")
        elseif r.k == "cust" then
            if #who > 0 then pack(out, tostring(r.t) .. C("：", ": "), who, sep) else pack(out, "", { tostring(r.t) }, "") end
        elseif r.k == "post" then
            local P = A.PostDef(r, a)
            local lb = C(r.t or "", r.en or r.t or "") .. (r.v ~= nil and (" " .. A.NumText(r, a, true)) or "")
            if #who > 0 then pack(out, lb .. C("：", ": "), who, P and P.ord and " → " or sep)
            elseif r.v ~= nil then pack(out, "", { lb }, "") end
        end
    end
    if withNotes then
        for _, r in ipairs(a.rows) do if r.k == "note" then pack(out, C("提示：", "Note: "), { C(r.t or "", r.en or r.t or "") }, "") end end
    end
    return out
end

-- 逐人：{ { name, { 消息 } } }，每人汇总他自己的所有任务（不密自己）
function A.Duties(a)
    local per, ord = {}, {}
    if type(a) ~= "table" then return ord end
    local function add(n, s)
        if type(n) ~= "string" or n == "" then return end
        if not per[n] then per[n] = {}; ord[#ord + 1] = n end
        per[n][#per[n] + 1] = s
    end
    for _, r in ipairs(a.rows) do
        local who = type(r.who) == "table" and r.who or {}
        if r.k == "mt" or r.k == "ot" then
            add(who[1], (r.k == "mt" and C("主坦", "main tank") or C("副坦", "off tank")) .. (r.mk and ("(" .. mkIcon(r.mk) .. ")") or ""))
        elseif r.k == "heal" then add(who[1], C("治疗 ", "heal ") .. A.TgtText(r.tgt or "all", a, true))
        elseif r.k == "disp" then for _, n in ipairs(who) do add(n, C("驱散", "dispel ") .. A.DispName(r.dt, a, true)) end
        elseif r.k == "int" then
            for i, n in ipairs(who) do add(n, string.format(C("打断第%d位（%s）", "interrupt #%d (%s)"), i, table.concat(who, "→"))) end
        elseif r.k == "cust" then for _, n in ipairs(who) do add(n, tostring(r.t)) end
        elseif r.k == "post" then
            local P = A.PostDef(r, a)
            for i, n in ipairs(who) do add(n, C(r.t or "", r.en or r.t or "") .. (P and P.ord and string.format(C("第%d位", " #%d"), i) or "")) end
        end
    end
    local me = ns.RaidScan.Key(API.me())
    local out = {}
    for _, n in ipairs(ord) do
        if ns.RaidScan.Key(n) ~= me then
            local msgs = {}
            pack(msgs, string.format(C("%s 你的任务：", "%s - your job: "), A.BossName(a.boss, true)), per[n], C("；", "; "))
            out[#out + 1] = { n, msgs }
        end
    end
    return out
end

-- ---------- 发 ----------
function A.CanAssist()
    return (API.isLeader() or (UnitIsGroupAssistant and UnitIsGroupAssistant("player"))) and true or false
end
function A.Channel()
    if not API.inGroup() then return nil end
    if not API.inRaid() then return "PARTY" end
    if A.DB().rw and A.CanAssist() then return "RAID_WARNING" end
    return "RAID"
end
local Q, busy = {}, false
local function pump()
    local m = table.remove(Q, 1)
    if not m then busy = false; if A.UI and A.UI.Refresh then pcall(A.UI.Refresh) end; return end
    if m[3] then API.whisper(m[3], m[1]) else pcall(SendChatMessage, m[1], m[2]) end
    A.sent = (A.sent or 0) + 1
    if C_Timer and C_Timer.After then C_Timer.After(A.Rate(), pump) else pump() end
end
function A.Busy() return busy end
local function queue(list)
    if busy then return false, "busy" end
    if #list == 0 then return false, "nothing" end
    local n = #list
    Q, busy, A.sent, A.total = list, true, 0, n
    pump()
    return true, n
end
-- 发到团队频道（只在点按钮时调）
function A.Post(a)
    a = a or A.Cur()
    local ch = A.Channel()
    if not ch then return false, "nogroup" end
    local list = {}
    for _, s in ipairs(A.Lines(a)) do list[#list + 1] = { s, ch } end
    return queue(list)
end
-- 提取单场 BOSS 每个人的任务条目表（供单 BOSS 与全本汇总复用）
local function collectBossDuties(a, outPer, outOrd)
    if type(a) ~= "table" or type(a.rows) ~= "table" then return end
    local per = {}
    local function add(n, s)
        if type(n) ~= "string" or n == "" then return end
        if not per[n] then per[n] = {} end
        per[n][#per[n] + 1] = s
    end
    for _, r in ipairs(a.rows) do
        local who = type(r.who) == "table" and r.who or {}
        if r.k == "mt" or r.k == "ot" then
            add(who[1], (r.k == "mt" and C("主坦", "main tank") or C("副坦", "off tank")) .. (r.mk and ("(" .. mkIcon(r.mk) .. ")") or ""))
        elseif r.k == "heal" then add(who[1], C("治疗 ", "heal ") .. A.TgtText(r.tgt or "all", a, true))
        elseif r.k == "disp" then for _, n in ipairs(who) do add(n, C("驱散", "dispel ") .. A.DispName(r.dt, a, true)) end
        elseif r.k == "int" then
            for i, n in ipairs(who) do add(n, string.format(C("打断第%d位（%s）", "interrupt #%d (%s)"), i, table.concat(who, "→"))) end
        elseif r.k == "cust" then for _, n in ipairs(who) do add(n, tostring(r.t)) end
        elseif r.k == "post" then
            local P = A.PostDef(r, a)
            for i, n in ipairs(who) do add(n, C(r.t or "", r.en or r.t or "") .. (P and P.ord and string.format(C("第%d位", " #%d"), i) or "")) end
        end
    end
    local bName = A.BossName(a.boss, true)
    for _, r in ipairs(a.rows) do
        for _, n in ipairs(type(r.who) == "table" and r.who or {}) do
            if per[n] then
                if not outPer[n] then outPer[n] = {}; outOrd[#outOrd + 1] = n end
                outPer[n][#outPer[n] + 1] = bName .. C("：", ": ") .. table.concat(per[n], C("、", ", "))
                per[n] = nil
            end
        end
    end
end

-- 12-20 汇总全本所有已排 BOSS 的每人任务：{ { name, { 消息… }, bossCount } }（不密自己）
function A.AllBossDuties(bossKeys)
    A.EnsureBosses()
    local per, ord = {}, {}
    local curK = A.Boss().key
    local keys = bossKeys
    if type(keys) ~= "table" or #keys == 0 then
        keys = {}
        for _, b in ipairs(A.BOSSES) do
            if b.key ~= "gen" then keys[#keys + 1] = b.key end
        end
    end
    local usedBosses = 0
    for _, k in ipairs(keys) do
        local a = (k == curK and A.cur) or A.Saves(k)[1]
        if a and type(a.rows) == "table" then
            collectBossDuties(a, per, ord)
            usedBosses = usedBosses + 1
        end
    end
    if usedBosses == 0 and A.cur then
        collectBossDuties(A.cur, per, ord)
        usedBosses = 1
    end
    local me = ns.RaidScan.Key(API.me())
    local out = {}
    for _, n in ipairs(ord) do
        if ns.RaidScan.Key(n) ~= me then
            local msgs = {}
            pack(msgs, C("【全本任务】", "[All Bosses] "), per[n], C("；", "; "))
            out[#out + 1] = { n, msgs, #per[n] }
        end
    end
    return out, usedBosses
end

-- 逐人密语他的全本全部 BOSS 任务（只在团长点按钮时发，按限速队列逐条发，不带插件名）
function A.WhisperAllBosses(bossKeys)
    if not A.DB().wsp then return false, "off" end
    local duties, usedBosses = A.AllBossDuties(bossKeys)
    local list, n = {}, 0
    for _, x in ipairs(duties) do
        if n >= A.WMAX then break end
        n = n + 1
        for _, s in ipairs(x[2]) do list[#list + 1] = { s, "WHISPER", x[1] } end
    end
    local ok, total = queue(list)
    return ok, total, n, usedBosses
end

-- 逐人密语他的任务（只在点按钮时调）
function A.WhisperAll(a)
    a = a or A.Cur()
    if not A.DB().wsp then return false, "off" end
    local list, n = {}, 0
    for _, x in ipairs(A.Duties(a)) do
        if n >= A.WMAX then break end
        n = n + 1
        for _, s in ipairs(x[2]) do list[#list + 1] = { s, "WHISPER", x[1] } end
    end
    return queue(list)
end
-- 一键把坦克标记打到坦克身上（团队里要团长 / 助理；已经是这个标记的不动，免得同号再打 = 取消）
function A.MarkTanks(a)
    a = a or A.Cur()
    if not A.DB().mark then return false, "off" end
    if not API.inGroup() then return false, "nogroup" end
    if API.inRaid() and not A.CanAssist() then return false, "notlead" end
    if not SetRaidTarget then return false, "api" end
    local S = ns.RaidScan
    local units = {}
    for _, m in ipairs(S.Units()) do units[m.key] = m.unit; units[S.Key(S.First(m.full))] = units[S.Key(S.First(m.full))] or m.unit end
    local n = 0
    for _, r in ipairs(a and a.rows or {}) do
        local nm = (r.k == "mt" or r.k == "ot") and r.who and r.who[1]
        local u = nm and (units[S.Key(nm)] or units[S.Key(S.First(nm))])
        local m = tonumber(r.mk)
        if u and m and m >= 1 and m <= 8 then
            local cur = GetRaidTargetIndex and GetRaidTargetIndex(u)
            if cur ~= m then pcall(SetRaidTarget, u, m) end
            n = n + 1
        end
    end
    return n > 0, n
end

-- ---------- 设置（追加进「团本」组；子插件加载后出现）----------
local OPTS = {
    { id = "raid.as", k = "on", cn = "任务分配（团本页签「任务分配」：一键按名单分配坦克 / 治疗 / 驱散 / 打断，可发团队频道 / 逐人密语）", en = "Raid assignments (Raids tab: one-click tanks / healers / dispels / interrupts)", kw = "任务 分配 坦克 治疗 驱散 打断 assign" },
    { id = "raid.asrw", k = "rw", ind = 18, cn = "任务分配：发团队频道时用团队警告（你是团长 / 助理时）", en = "Assignments: post as raid warning (leader / assistant)", kw = "任务 分配 团队警告 频道" },
    { id = "raid.aswsp", k = "wsp", ind = 18, cn = "任务分配：「逐人密语任务」按钮（每人一条，只在你点时发）", en = "Assignments: \"Whisper each player\" button", kw = "任务 分配 密语 逐人" },
    { id = "raid.asnote", k = "notes", ind = 18, cn = "任务分配：发团队频道时带上首领提示行", en = "Assignments: include boss notes when posting", kw = "任务 分配 提示 首领" },
    { id = "raid.asmark", k = "mark", ind = 18, cn = "任务分配：「标记坦克」按钮（把主坦 / 副坦标记打到坦克身上，要团长 / 助理）", en = "Assignments: \"Mark tanks\" button", kw = "任务 分配 标记 坦克 团队标记" },
    { id = "raid.asrc", k = "rc", ind = 18, cn = "任务分配：按当前团核对岗位（不在团的人灰掉标「不在团」、上一场的分配提示按当前团重排、空岗位给候选）", en = "Assignments: check posts against the current raid (grey out absent players, flag old assignments, suggest people for empty posts)", kw = "任务 分配 岗位 不在团 核对 重新分配 候选" },
}
A.OPTS = OPTS
function A.AppendSettings()
    local g = ns.SettingsGroup and ns.SettingsGroup("raid")
    if not (g and g.items) or g.asgOpts then return end
    g.asgOpts = true
    local items = ns._SettingsItems
    local function put(it) it.group = g; g.items[#g.items + 1] = it; if items then items[it.id] = it end end
    for _, o in ipairs(OPTS) do
        put({ type = "check", id = o.id, indent = o.ind, keys = o.kw, text = function() return L(o.cn, o.en) end,
            get = function() return A.DB()[o.k] and true or false end,
            set = function(v) A.DB()[o.k] = v and true or false; pcall(R.OnSetting, o.id) end })
    end
    put({ type = "button", id = "raid.asrate", indent = 18, w = 300, dyn = true, keys = "任务 分配 间隔 限速 秒",
        text = function() return string.format(L("任务分配：每行发言间隔 %.1f 秒", "Assignments: %.1fs between lines"), A.Rate()) end,
        click = function()
            local d, r = A.DB(), A.Rate()
            d.rate = A.RATES[1]
            for i, v in ipairs(A.RATES) do if math.abs(v - r) < 0.01 then d.rate = A.RATES[i % #A.RATES + 1] end end
            if ns.RefreshSettings then pcall(ns.RefreshSettings) end
        end })
end

function A.Init() A.DB() end   -- 设置由 RaidCore.lua R.Init 在团队扫描细项之后调 A.AppendSettings
