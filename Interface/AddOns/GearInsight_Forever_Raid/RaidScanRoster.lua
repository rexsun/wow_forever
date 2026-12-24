-- 无限「团本」页签：团队扫描 · 名单对照（J，12-09，HOLD）—— 从 GuildInsight addon-guild/GuildInsight/RaidScanRoster.lua（b930f3c3c9）移植
-- 用户 12-09：「排团名单导入，可以监控是否上线，一键邀请」
--   · 名单来源（插件不能联网）：
--       ① 同步包：GuildInsight 装着时它的 RaidEv.Pick()（更新器写进 GuildSync.lua 的排团 / 报名名单，契约 docs/guild-event-api.md §16）
--       ② 导入串：网站排团页「复制导入串」（GIRP1|标题|名 姓,T/H/D,m/b;…），或手打「名 姓 坦/治疗/输出 替补」一行一个
--   · 对照：报名了没来 / 来了没报名 / 替补谁能顶（同职责、优先同职业、在线没进团）
--   · 在线监控：公会名册 + 好友列表能看到的才知道在不在线；都看不到 =「未知」；⛔ 不自动 /who（要硬件事件）
--     名单里的人上线 → 只在本地聊天框提示（设置开关，默认开）；⛔ 不发言
--     来源是「同步包这场」且 GuildInsight 的团队扫描开着 → 只让 GuildInsight 提示（同一份名单），这边不重复；导入的名单这边照常提示
--     导入后 12 小时内重登 / 重载：内核 RaidStub.lua 进世界时加载本子插件，接着盯
--   · 邀请：单个点「邀请」/「一键邀请」名单里在线、没进团的；没组队时先拉 4 个，有人进队后自动转团队（R.pendingRaid，下面 Init 的事件里转）
--     ⛔ InviteUnit 用全名（「名 姓」）；同一个人 60 秒内不重复邀请
-- 12-10 导入串 v2（网站排团页「复制插件导入串」，⛔ 契约固定）：
--   GIRP2|<团名>|<开打 YYYY-MM-DD HH:MM 北京>|<团长全名>|<指挥全名>|<人1>;<人2>;…
--   人 = <角色全名「名 姓」>,<职责 T|H|D>,<位置 slot：mt1 / ot / h:Priest:1 / d:9>,<职业英文>,<专精中文>,<建议小队 0-8，0=没定>,<状态 a|p|b>
--   解析结果（J.Parse / J.Import 存进 imports[1]，J.Current() 原样带出 —— 自动进组 RaidAutoInv.lua、调小队 RaidGroups.lua、任务分配都读这里）：
--     名单级：title（团名）· start（开打时间，Unix 秒，按北京时间 UTC+8 换算；解析不了 = nil）· startText（原文）· lead（团长全名）· cmd（指挥全名）· v = 2
--     每人 ppl[i]：n（全名）· r（tank / heal / dps；缺省时按 slot 推：mt*/ot* = tank，h: = heal，d: = dps）· st（main / bench；state b = bench）
--                  · slot（原样字符串，没有 = nil）· cls（职业 class file 大写：Priest → PRIEST，Death Knight → DEATHKNIGHT；没有 = nil）
--                  · spec（专精中文原样）· grp（建议小队 0-8 数字，0 = 没定）· state（a 已接受 / p 待回复 / b 替补）· c（= cls，给页面上色用）
--   GIRP1 / 手打的名单没有这些额外字段（slot / cls / spec / grp / state 都是 nil，grp 按 0 处理）
local _, ns = ...; ns = _G.GearInsightForever or ns
local API = ns.Raid.API
local L = function(cn, en) return ns.L(cn, en) end

local J = {}
ns.RaidScanRoster = J
local S = ns.RaidScan

J.REINVITE = 60
J.SEEN_TTL = 600              -- 秒：密语 / 频道发言认出在线的缓存时长
J.OFF_TTL = 300               -- 秒：试邀返回「未在线」后记为离线的缓存时长
J.IMPORT_KEEP = 5
J.IMPORT_TTL = 12 * 3600      -- 导入的名单 12 小时内算「当前」
J.WATCH_BEFORE = 2 * 3600     -- 同步包这场：开团前 2 小时 ～
J.WATCH_AFTER = 3 * 3600      -- 开团后 3 小时 盯上线
J.TICK = 30                   -- 秒：盯上线时多久要一次公会名册（不是 OnUpdate，是 C_Timer.NewTicker）
J.seen = {}                   -- [key] = { name, on, at, via = "whisper"|"chat"|"inv" }

function J.DB()
    local s = S.DB()
    s.imports = type(s.imports) == "table" and s.imports or {}
    s.invited = type(s.invited) == "table" and s.invited or {}
    return s
end

-- ---------- 导入串 ----------
-- 两种写法都认：
--   A. 网站「复制导入串」（建议格式，单行）：GIRP1|标题|名 姓,r,st;名 姓,r,st;…    r = T/H/D（坦 / 治 / 输出），st = m/b（正式 / 替补），可省
--   B. 手打 / 从群里复制：第一行可选「#标题」；每行一个人「名 姓 [坦|治疗|输出] [替补]」；也可以一行里用 , ， 、 ; ；分隔
local ROLE_WORD = { ["坦"] = "tank", ["坦克"] = "tank", ["t"] = "tank", ["tank"] = "tank", ["治"] = "heal", ["治疗"] = "heal", ["奶"] = "heal", ["h"] = "heal", ["heal"] = "heal", ["healer"] = "heal",
    ["输出"] = "dps", ["dps"] = "dps", ["d"] = "dps" }
local ST_WORD = { ["替补"] = "bench", ["候补"] = "bench", ["b"] = "bench", ["bench"] = "bench", ["正式"] = "main", ["m"] = "main", ["main"] = "main" }
local function trim(s) return (tostring(s or ""):gsub("^[ \t\r\n　]+", ""):gsub("[ \t\r\n　]+$", "")) end
local function lowAscii(s) return (s:gsub("[A-Z]", function(ch) return string.char(ch:byte() + 32) end)) end

local function person(raw)
    raw = trim(raw)
    if raw == "" then return nil end
    local words = {}
    for w in raw:gmatch("[^ \t]+") do words[#words + 1] = w end
    local r, st = nil, "main"
    -- 末尾的职责 / 替补词剥掉，剩下的是名字（名字里有空格：「名 姓」）
    while #words > 1 do
        local w = lowAscii(words[#words])
        if ROLE_WORD[w] and not r then r = ROLE_WORD[w]; table.remove(words)
        elseif ST_WORD[w] then st = ST_WORD[w]; table.remove(words)
        else break end
    end
    local n = table.concat(words, " ")
    if n == "" then return nil end
    return { n = n, r = r, st = st }
end

-- 「YYYY-MM-DD HH:MM」北京时间 → Unix 秒（不靠客户端时区：按公历算天数，再减 8 小时）
function J.BJTime(s)
    local y, m, d, h, mi = tostring(s or ""):match("(%d%d%d%d)%-(%d%d?)%-(%d%d?)[ T]+(%d%d?):(%d%d)")
    if not y then return nil end
    y, m, d, h, mi = tonumber(y), tonumber(m), tonumber(d), tonumber(h), tonumber(mi)
    if m < 1 or m > 12 or d < 1 or d > 31 or h > 23 or mi > 59 then return nil end
    if m <= 2 then y = y - 1 end
    local era = math.floor(y / 400)
    local yoe = y - era * 400
    local doy = math.floor((153 * ((m + 9) % 12) + 2) / 5) + d - 1
    local days = era * 146097 + yoe * 365 + math.floor(yoe / 4) - math.floor(yoe / 100) + doy - 719468
    return days * 86400 + h * 3600 + mi * 60 - 8 * 3600
end
local SLOT_ROLE = { m = "tank", o = "tank", h = "heal", d = "dps" }
local function v2(one, push, out)
    local title, st, lead, cmd, body = one:match("^GIRP2|([^|]*)|([^|]*)|([^|]*)|([^|]*)|(.*)$")
    if not title then return end
    out.v, out.title, out.startText, out.lead, out.cmd = 2, trim(title), trim(st), trim(lead), trim(cmd)
    out.start = J.BJTime(out.startText)
    for item in (body or ""):gmatch("[^;]+") do
        local f = {}
        for x in (item .. ","):gmatch("([^,]*),") do f[#f + 1] = trim(x) end
        if (f[1] or "") ~= "" then
            local slot = (f[3] or "") ~= "" and f[3] or nil
            local r = ROLE_WORD[lowAscii(f[2] or "")] or (slot and SLOT_ROLE[lowAscii(slot):sub(1, 1)])
            local cls = (f[4] or "") ~= "" and (f[4]:upper():gsub("[^A-Z]", "")) or nil
            local state = lowAscii(f[7] or "")
            -- 12-11 状态 r = 网站「同时邀请中」（还没确认抢到位）：和替补一样不进一键邀请 / 不自动接密语，只能单点邀请
            push({ n = f[1], r = r, st = (state == "b" or state == "r") and "bench" or "main", slot = slot, cls = cls, c = cls,
                spec = (f[5] or "") ~= "" and f[5] or nil, grp = math.max(0, math.min(8, math.floor(tonumber(f[6]) or 0))),
                state = (state == "a" or state == "p" or state == "b" or state == "r") and state or nil })
        end
    end
end

function J.Parse(text)
    text = tostring(text or "")
    if text:find("^%s*GIRP%d||") then text = text:gsub("||", "|") end   -- 输入框把「|」转成「||」时整串都是双的（⛔ 别无条件换：空字段「||」会被吞）
    local out = { ppl = {} }
    local seen = {}
    local function push(p)
        if p and not seen[S.Key(p.n)] then seen[S.Key(p.n)] = true; out.ppl[#out.ppl + 1] = p end
    end
    local one = trim(text)
    if one:sub(1, 6) == "GIRP2|" then v2(one, push, out); return out end
    if one:sub(1, 6) == "GIRP1|" then
        local _, title, body = one:match("^(GIRP1)|([^|]*)|(.*)$")
        out.title = trim(title)
        for item in (body or ""):gmatch("[^;]+") do
            local n, r, st = item:match("^([^,]*),?([^,]*),?([^,]*)$")
            n = trim(n)
            if n ~= "" then
                push({ n = n, r = ROLE_WORD[lowAscii(trim(r))], st = ST_WORD[lowAscii(trim(st))] or "main" })
            end
        end
        return out
    end
    for line in (text .. "\n"):gmatch("([^\n]*)\n") do
        line = trim(line)
        if line:sub(1, 1) == "#" then out.title = trim(line:sub(2))
        elseif line ~= "" then
            -- 一行多个人：按 , ， 、 ; ； 拆
            line = line:gsub("，", ","):gsub("、", ","):gsub("；", ","):gsub(";", ",")
            for part in line:gmatch("[^,]+") do push(person(part)) end
        end
    end
    return out
end

function J.Import(text)
    local p = J.Parse(text)
    if #p.ppl == 0 then return nil end
    local d = J.DB()
    table.insert(d.imports, 1, { title = p.title ~= "" and p.title or nil, at = API.now(), ppl = p.ppl,
        v = p.v, start = p.start, startText = p.startText, lead = p.lead, cmd = p.cmd })
    while #d.imports > J.IMPORT_KEEP do table.remove(d.imports) end
    d.src = "import"
    J.prev = nil
    J._rkAt = nil
    return p
end

-- ---------- 当前名单 ----------
-- 返回 { title, src = "event" | "import", ppl = { {n, r, st, c} } } 或 nil（GIRP2 导入的另带 start / lead / cmd 和每人 slot / cls / spec / grp / state，见文件头）
function J.Current()
    local d = J.DB()
    local imp = d.imports[1]
    local ev
    local RE = ns.Raid.Ev()
    if RE and RE.Pick then
        local ok, e = pcall(RE.Pick)
        if ok and type(e) == "table" then ev = e end
    end
    local useImp = imp and (d.src == "import" or not ev)
    if useImp then return { title = imp.title or L("导入的名单", "Imported list"), src = "import", at = imp.at, ppl = imp.ppl,
        v = imp.v, start = tonumber(imp.start), startText = imp.startText, lead = imp.lead, cmd = imp.cmd } end
    if ev then
        local ppl = {}
        for _, p in ipairs(type(ev.ppl) == "table" and ev.ppl or {}) do
            -- 单条坏数据（不是表 / 没名字）跳过，别让整页挂
            local n = type(p) == "table" and (type(p.n) == "string" and p.n or (type(p.n) == "number" and tostring(p.n))) or nil
            if n and n ~= "" and (p.st == "main" or p.st == "bench") then
                ppl[#ppl + 1] = { n = n, r = type(p.r) == "string" and p.r or nil, st = p.st, c = type(p.c) == "string" and p.c or nil }
            end
        end
        return { title = tostring(ev.title or ""), src = "event", start = tonumber(ev.start), ppl = ppl }
    end
    return nil
end
function J.SetSource(src) J.DB().src = src; J.prev = nil; J._rkAt = nil end

local function isSec(v) return v ~= nil and issecretvalue ~= nil and issecretvalue(v) end

-- 记录非公会 / 非好友成员的近期在线或试邀离线状态（只收在当前名单里的人，防止陌生人撑大表）
function J.NoteSeen(name, online, via)
    if isSec(name) or type(name) ~= "string" or name == "" then return false end
    local k = S.Key(name)
    if k == "" then return false end
    J.seen[k] = { name = S.Short(name), on = online and true or false, at = API.now(), via = via or "chat" }
    return true
end

local function inCurrentRoster(name)
    if isSec(name) or type(name) ~= "string" or name == "" then return false end
    local now = API.now()
    if not J._rkMap or not J._rkAt or now - J._rkAt >= 5 then
        local map = {}
        local list = J.Current()
        if list and type(list.ppl) == "table" then
            for _, p in ipairs(list.ppl) do
                if type(p) == "table" and not isSec(p.n) and type(p.n) == "string" and p.n ~= "" then
                    map[S.Key(p.n)] = true
                end
            end
        end
        J._rkMap, J._rkAt = map, now
    end
    return J._rkMap[S.Key(name)] == true
end

local function parseOfflineSys(msg)
    if isSec(msg) or type(msg) ~= "string" or msg == "" then return nil end
    return msg:match("未找到名为「(.-)」的在线玩家")
        or msg:match("未找到名为“(.-)”的在线玩家")
        or msg:match("未找到名为'(.-)'的在线玩家")
        or msg:match("找不到名为「(.-)」的在线玩家")
        or msg:match("找不到名为“(.-)”的在线玩家")
        or msg:match("找不到名为'(.-)'的在线玩家")
        or msg:match("未找到名為「(.-)」的在線玩家")
        or msg:match("No player named '(.-)' is currently playing")
end

-- 在线来源：公会名册 + 游戏内好友 + 战网好友 + 近期密语/频道活动或试邀反馈 → key → { name（邀请用全名）, on, via }
function J.OnlineMap()
    local map = {}
    for _, m in ipairs(API.roster()) do
        local k = S.Key(m.name)
        map[k] = { name = S.Short(m.name), on = m.online, via = "guild" }
    end
    if C_FriendList and C_FriendList.GetNumFriends and C_FriendList.GetFriendInfoByIndex then
        local ok, n = pcall(C_FriendList.GetNumFriends)
        for i = 1, (ok and tonumber(n) or 0) do
            local ok2, f = pcall(C_FriendList.GetFriendInfoByIndex, i)
            if ok2 and type(f) == "table" and type(f.name) == "string" and not (issecretvalue and issecretvalue(f.name)) then
                local k = S.Key(f.name)
                if not (map[k] and map[k].on) then map[k] = { name = S.Short(f.name), on = f.connected and true or false, via = "friend" } end
            end
        end
    end
    -- 12-22 战网实名好友（跨公会外援常见加的是战网好友而非角色好友）
    local BN = rawget(_G, "C_BattleNet")
    if type(BN) == "table" and BN.GetNumFriends and BN.GetFriendAccountInfo then
        local function addGA(ga)
            if type(ga) == "table" and ga.isOnline and (ga.clientProgram == "WoW" or ga.clientProgram == nil)
                and type(ga.characterName) == "string" and not (issecretvalue and issecretvalue(ga.characterName))
                and ga.characterName ~= "" then
                local k = S.Key(ga.characterName)
                if not (map[k] and map[k].on) then map[k] = { name = S.Short(ga.characterName), on = true, via = "bnet" } end
            end
        end
        local ok, bn = pcall(BN.GetNumFriends)
        for i = 1, (ok and tonumber(bn) or 0) do
            local ok2, acc = pcall(BN.GetFriendAccountInfo, i)
            if ok2 and type(acc) == "table" then addGA(acc.gameAccountInfo) end
            if BN.GetFriendNumGameAccounts and BN.GetFriendGameAccountInfo then
                local ok3, ng = pcall(BN.GetFriendNumGameAccounts, i)
                for j = 1, (ok3 and tonumber(ng) or 0) do
                    local ok4, ga = pcall(BN.GetFriendGameAccountInfo, i, j)
                    if ok4 then addGA(ga) end
                end
            end
        end
    end
    -- 12-22 近期密语/聊天确认在线，或试邀收到「未在线」反馈
    local now = API.now()
    for k, v in pairs(J.seen) do
        local ttl = v.on and J.SEEN_TTL or J.OFF_TTL
        if now - (v.at or 0) > ttl then
            J.seen[k] = nil
        elseif not map[k] or (v.on and not map[k].on) then
            map[k] = { name = v.name, on = v.on, via = v.via }
        end
    end
    return map
end

-- 队里的人：全名 key + 只有名（没拿到姓）的 名 key
function J.GroupKeys()
    local full, first = {}, {}
    if not API.inGroup() then return full, first end
    for _, m in ipairs(S.Units()) do
        full[m.key] = m
        if not m.full:find(" ", 1, true) then first[S.Key(m.full)] = m end
    end
    return full, first
end

-- 对照：每人状态 + 报名没来 / 来了没报名 / 替补建议
--   st: group（已在团）/ online / offline / unknown（名册 / 好友都看不到）
function J.Compare(list)
    list = list or J.Current()
    local res = { rows = {}, noShow = {}, extra = {}, subs = {}, online = 0, inGroup = 0, unknown = 0, offline = 0 }
    if not list then return res end
    local on = J.OnlineMap()
    local gFull, gFirst = J.GroupKeys()
    local me = S.Key(API.me())
    local listed = {}
    local good = {}
    for _, p in ipairs(type(list.ppl) == "table" and list.ppl or {}) do
        if type(p) == "table" and type(p.n) == "string" and p.n ~= "" then good[#good + 1] = p end
    end
    for _, p in ipairs(good) do
        local k = S.Key(p.n)
        local row = { p = p, key = k, me = k == me }
        local gm = gFull[k] or gFirst[S.Key(S.First(p.n))]
        if gm or row.me and API.inGroup() then row.st = "group"; listed[gm and gm.key or k] = true; res.inGroup = res.inGroup + 1
        elseif on[k] then
            row.st = on[k].on and "online" or "offline"; row.name = on[k].name; row.via = on[k].via
            if on[k].on then res.online = res.online + 1 else res.offline = res.offline + 1 end
        else row.st = "unknown"; res.unknown = res.unknown + 1 end
        if row.me and not API.inGroup() then row.st = "online" end
        row.name = row.name or p.n
        listed[k] = true
        res.rows[#res.rows + 1] = row
        if p.state == "r" then res.race = (res.race or 0) + 1 elseif p.st == "bench" then res.bench = (res.bench or 0) + 1 else res.main = (res.main or 0) + 1 end
        if p.st ~= "bench" and row.st ~= "group" and not row.me then res.noShow[#res.noShow + 1] = row end
    end
    -- 来了没报名：队里的人既不在名单全名里，也（只拿到名时）对不上名单里任何人的名
    local firstListed = {}
    for _, p in ipairs(good) do firstListed[S.Key(S.First(p.n))] = true end
    for k, m in pairs(gFull) do
        local noSurname = not m.full:find(" ", 1, true)
        if not m.me and not listed[k] and not (noSurname and firstListed[k]) then res.extra[#res.extra + 1] = m.name end
    end
    table.sort(res.extra)
    -- 替补：没来的正式 → 同职责、优先同职业、在线没进团的替补
    local used = {}
    for _, miss in ipairs(res.noShow) do
        local best
        for _, row in ipairs(res.rows) do
            local b = row.p
            if b.st == "bench" and b.state ~= "r" and row.st == "online" and not used[row.key] and (not miss.p.r or b.r == miss.p.r) then
                if not best or ((b.c and b.c == miss.p.c) and not (best.p.c and best.p.c == miss.p.c)) then best = row end
            end
        end
        if best then used[best.key] = true; res.subs[#res.subs + 1] = { out = miss.p.n, sub = best.p.n } end
    end
    return res
end

-- ---------- 邀请 ----------
function J.CanLead()
    if not API.inGroup() then return true end
    return API.isLeader() or (UnitIsGroupAssistant and UnitIsGroupAssistant("player")) and true or false
end

function J.Queue(cmp, includeUnknown)
    cmp = cmp or J.Compare()
    local d, now, q = J.DB(), API.now(), {}
    for _, row in ipairs(cmp.rows) do
        -- 12-11 用户：「替补不要直接组」—— 替补（state b）不进一键邀请，只能在行上单点「邀请」
        -- 12-22 includeUnknown=true（右键一键邀请）：同时试邀非公会/非好友的「未知」正式成员
        local okSt = row.st == "online" or (includeUnknown and row.st == "unknown")
        if okSt and not row.me and row.p.st ~= "bench" and now - (tonumber(d.invited[row.key]) or 0) >= J.REINVITE then q[#q + 1] = row end
    end
    return q
end

-- 邀请一个人（全名）；没进团、队伍要满 5 人时先转团队 / 让 Core 在有人进队后转
local function room()
    if API.inRaid() then return 40 - ((GetNumGroupMembers and GetNumGroupMembers()) or 0) end
    local n = API.inGroup() and ((GetNumGroupMembers and GetNumGroupMembers()) or 1) or 1
    return 5 - n
end
function J.InviteRow(row)
    if not J.CanLead() then return false, "notlead" end
    if not S.Opt("rosterInvite") then return false, "off" end
    if room() <= 0 and not API.inRaid() then
        if API.inGroup() and API.isLeader() then API.convertToRaid() else return false, "full" end
    end
    local ok, err = pcall(API.invite, row.name or row.p.n)
    if not ok then return false, tostring(err) end
    J.DB().invited[row.key] = API.now()
    return true
end

function J.InviteAll(includeUnknown)
    local res = { sent = 0, errs = {} }
    J.lastInvite = res
    if not S.Opt("rosterInvite") then res.why = "off"; return res end
    if not J.CanLead() then res.why = "notlead"; return res end
    local q = J.Queue(nil, includeUnknown)
    if #q == 0 then res.why = "none"; return res end
    local cap
    if API.inRaid() then cap = room()
    elseif API.inGroup() and API.isLeader() and #q > room() then
        API.convertToRaid()    -- 已经在小队、我是队长：先转团队再拉（ConvertToRaid 要求队里至少有 1 个人，这里满足）
        res.converted = true
        cap = 40
    else
        cap = room()
        if #q > cap then ns.Raid.pendingRaid = true end   -- 还没组队：先拉 4 个，有人进队后（下面 Init 的 GROUP_ROSTER_UPDATE）自动转团，再点一次拉剩下的
    end
    local d = J.DB()
    for i = 1, math.min(cap, #q) do
        local row = q[i]
        local ok, err = pcall(API.invite, row.name or row.p.n)
        if ok then res.sent = res.sent + 1; d.invited[row.key] = API.now()
        else res.errs[#res.errs + 1] = (row.name or row.p.n) .. ": " .. tostring(err); break end
    end
    res.left = #q - res.sent
    return res
end

-- ---------- 盯上线（只本地提示）----------
function J.Watching()
    if not (S.Opt("roster") and S.Opt("rosterAlert")) then return false end
    local list = J.Current()
    if not list or #list.ppl == 0 then return false end
    if list.src == "event" and ns.Raid.GIScanOn() then return false end   -- 同一份同步包名单：GuildInsight 那边在盯，这边不重复提示
    local now = API.now()
    if list.src == "import" then return now - (tonumber(list.at) or 0) < J.IMPORT_TTL end
    local s = tonumber(list.start) or 0
    return now >= s - J.WATCH_BEFORE and now <= s + J.WATCH_AFTER
end

-- 和上一次比：之前看到「离线」、这次「在线」且没进团 → 提示（第一次看到不提示，免得一登录刷一屏）
function J.CheckOnline()
    if not J.Watching() then J.prev = nil; return {} end
    local cmp = J.Compare()
    local cur, came = {}, {}
    for _, row in ipairs(cmp.rows) do
        cur[row.key] = row.st
        if J.prev and J.prev[row.key] == "offline" and row.st == "online" and not row.me then came[#came + 1] = row.p.n end
    end
    J.prev = cur
    if #came > 0 then
        ns.Print(string.format(L("|cff33ff99名单里的人上线了：|r%s（还没进团，团本页签「团队扫描 → 名单对照」可以邀请）", "|cff33ff99Listed players online:|r %s"), S.Join(came, 8)))
        if S.UI and S.UI.Refresh then pcall(S.UI.Refresh) end
    end
    return came
end

local chkQueued, chkUI = false, false
local function scheduleCheck(refreshUI)
    if refreshUI then chkUI = true end
    if API.inCombat() then return end
    if not (C_Timer and C_Timer.After) then
        pcall(J.CheckOnline)
        if chkUI and S.UI and S.UI.IsShown and S.UI.IsShown() and S.UI.Refresh then pcall(S.UI.Refresh) end
        chkUI = false
        return
    end
    if chkQueued then return end
    chkQueued = true
    C_Timer.After(2, function()
        chkQueued = false
        local doUI = chkUI; chkUI = false
        if API.inCombat() then return end
        pcall(J.CheckOnline)
        if doUI and S.UI and S.UI.IsShown and S.UI.IsShown() and S.UI.Refresh then pcall(S.UI.Refresh) end
    end)
end

function J.Init()
    J.DB()
    local fr = CreateFrame("Frame")
    J.frame = fr
    API.regEvents(fr, { "GUILD_ROSTER_UPDATE", "FRIENDLIST_UPDATE", "BN_FRIEND_ACCOUNT_ONLINE", "BN_FRIEND_INFO_CHANGED",
        "GROUP_ROSTER_UPDATE", "CHAT_MSG_WHISPER", "CHAT_MSG_SAY", "CHAT_MSG_YELL", "CHAT_MSG_CHANNEL", "CHAT_MSG_SYSTEM" })
    fr:SetScript("OnEvent", function(_, e, a1, a2)
        if e == "GROUP_ROSTER_UPDATE" then
            -- 一键邀请时还没组队、人数超 5：第一个人进队后转团队（只在我是队长、还没转时）
            if ns.Raid.pendingRaid and API.inGroup() and not API.inRaid() and API.isLeader() and not API.inCombat() then
                ns.Raid.pendingRaid = false
                API.convertToRaid()
            end
            return
        elseif e == "CHAT_MSG_WHISPER" or e == "CHAT_MSG_SAY" or e == "CHAT_MSG_YELL" or e == "CHAT_MSG_CHANNEL" then
            if e ~= "CHAT_MSG_WHISPER" and API.inCombat() then return end
            if not isSec(a2) and type(a2) == "string" and a2 ~= "" and inCurrentRoster(a2) then
                J.NoteSeen(a2, true, e == "CHAT_MSG_WHISPER" and "whisper" or "chat")
                scheduleCheck(true)
            end
            return
        elseif e == "CHAT_MSG_SYSTEM" then
            if isSec(a1) or type(a1) ~= "string" then return end
            local off = parseOfflineSys(a1)
            if off and inCurrentRoster(off) then
                J.NoteSeen(off, false, "inv")
                if S.UI and S.UI.IsShown and S.UI.IsShown() and S.UI.Refresh then pcall(S.UI.Refresh) end
            end
            return
        end
        scheduleCheck(e == "BN_FRIEND_ACCOUNT_ONLINE" or e == "BN_FRIEND_INFO_CHANGED")
    end)
    -- 盯上线时每 30 秒要一次公会名册（名册变化走上面的事件）；不盯就什么都不做（C_Timer.NewTicker，不是 OnUpdate）
    if C_Timer and C_Timer.NewTicker then
        J.ticker = C_Timer.NewTicker(J.TICK, function()
            if J.Watching() and not API.inCombat() then pcall(API.requestRoster) end
        end)
    end
end
