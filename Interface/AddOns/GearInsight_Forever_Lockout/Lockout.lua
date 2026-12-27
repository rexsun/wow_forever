-- 12-15 爆本监控（HOLD，待游戏内验收）
--   来历：用户截图小队聊天里别人插件发的「爆本监控信息：1: [14:30] 2: 可用」→「这个功能也整合到我的插件，看一下他们的代码」「提示写本插件」
--   ⛔ 只参考了别家插件的思路（进本 / 重置 / 被拒三路信号、队伍里互相报名额），代码和界面全是自己写的，不照搬
--   ① 记账：本账号每进一个「新」副本（地下城 / 团本）记一条时间，存主插件账号级存档 ns.db.lockout.ev（同账号所有角色共用，DD 单文件夹包也存得住）
--      什么算「新」副本：第一次 / 换了角色 / 换了副本 / 上次进本后有人重置过 / 在副本里退过队 / 队伍成员整个换了 / 离开超过 60 分钟（副本可能已自动重置）
--      不算：跑尸回本、同队同副本出来又进去；战场 / 竞技场不算
--   ② 名额：最近 60 分钟内的记录数 = 已用，每条 60 分钟后恢复；默认每小时 2 次（无限服现行规则，设置里可换 5 / 10），每日上限默认不限（可换 30）
--      收到「进入的副本过多」= 服务器拒了 → 标「受限」到最早那条恢复（没记录就先标 30 分钟），下次真进本成功自动解除
--   ③ 面板：每个名额一行「可用」或「HH:MM 恢复 · 还剩 N 分」；下面列队友的名额（只在内存里，不存档、不上传）
--   ④ 发送：玩家自己点「发送」才发到团队 / 小队，常规包带插件名前缀「[GearInsight爆本]」；⛔ 网易DD 包（toc X-GIF-Channel: dd）一律不带插件名
--      自动发言（队友问了自动回复 / 出副本自动通报）默认关，而且不管哪个包都不带插件名（12-13 DD 下架教训）
--   ⑤ 队友：认队伍 / 团队聊天里的「爆本监控信息」（含别家插件两种格式）+ 插件消息（我们自己的 GIFvLO、别家的 BYFBT1 只收不发）→ 只显示，不存
--   触发：组队信标 _Group 的 LockoutHook.lua（开关默认开 → 登录 LoadAddOn）
--   ⛔ 不给暴雪全局赋值；这里的文件晚于主插件加载：ns = _G.GearInsightForever or ns
local _, ns = ...; ns = _G.GearInsightForever or ns
if ns.Lockout then return end
local Lk = {}
ns.Lockout = Lk
local L = function(cn, en) return ns.L and ns.L(cn, en) or cn end
local function G(name) return rawget(_G, name) end
local function CL(cn, en) return ns.ChatL and ns.ChatL(cn, en) or cn end

Lk.HOUR = 3600
Lk.DAY = 86400
Lk.AWAY = 3600          -- 离开副本超过这么久再进同一个本 = 当新副本（可能已自动重置）
Lk.PREFIX = "GIFvLO"    -- 我们自己的插件消息前缀（只发自己的名额）
Lk.PEER = "BYFBT1"      -- 别家插件的插件消息前缀：只收不发
Lk.HOURS = { 2, 5, 10 }
Lk.DAYS = { 0, 30 }
Lk.MAXEV = 80
Lk.mates = {}           -- [名字] = { slots = {到期时刻 / 0 可用 / -1 受限}, used, limit, nextAt, t }：只在内存里
Lk.MATE_TTL = 1800

local function now() local f = G("time"); return f and f() or 0 end
Lk.Now = now
local function clock(t)
    local d = G("date")
    if not d then return "" end
    local ok, s = pcall(d, "%H:%M", t)
    return ok and s or ""
end
Lk.Clock = clock
local function mmss(sec)
    sec = math.max(0, math.floor(sec + 0.5))
    return string.format("%02d:%02d", math.floor(sec / 60), sec % 60)
end
Lk.MMSS = mmss
local function mins(sec) return math.max(1, math.ceil(sec / 60)) end

-- ---------- 设置 ----------
function Lk.Opt()
    ns.db.lockout = ns.db.lockout or {}
    local o = ns.db.lockout
    o.ev = o.ev or {}
    return o
end
function Lk.On() local d = ns.db and ns.db.lockout; return ns.db ~= nil and (d == nil or d.on ~= false) end
local function flag(k, def) local d = ns.db and ns.db.lockout; local v = d and d[k]; if v == nil then return def end; return v == true end
Lk.Flag = flag
local function setFlag(k, v, def) local o = Lk.Opt(); if (v and true or false) == def then o[k] = nil else o[k] = v and true or false end end
function Lk.HourLimit()
    local h = ns.db and ns.db.lockout and tonumber(ns.db.lockout.hour)
    if h and h >= 1 and h <= 30 then return math.floor(h) end
    return 2
end
function Lk.DayLimit()
    local d = ns.db and ns.db.lockout and tonumber(ns.db.lockout.day)
    if d and d >= 0 then return math.floor(d) end
    return 0
end
local function cycle(list, cur) for i, v in ipairs(list) do if v == cur then return list[i % #list + 1] end end; return list[1] end
function Lk.CycleHour() local o = Lk.Opt(); local v = cycle(Lk.HOURS, Lk.HourLimit()); o.hour = (v ~= 2) and v or nil; Lk.Refresh() end
function Lk.CycleDay() local o = Lk.Opt(); local v = cycle(Lk.DAYS, Lk.DayLimit()); o.day = (v ~= 0) and v or nil; Lk.Refresh() end

-- 网易DD 包（toc ## X-GIF-Channel: dd，gi_forever_pack.dd_variant 加；同 Layer.lua / VerNotice.lua）：文件加载时读一次
do
    local get = (G("C_AddOns") and G("C_AddOns").GetAddOnMetadata) or G("GetAddOnMetadata")
    Lk.DD = get ~= nil and select(2, pcall(get, "GearInsight_Forever", "X-GIF-Channel")) == "dd"
end

-- ---------- 记账 ----------
function Lk.Prune(t)
    local o = Lk.Opt()
    local keep = {}
    for _, e in ipairs(o.ev) do
        if type(e) == "table" and tonumber(e.t) and e.t > t - Lk.DAY and e.t <= t + 300 then keep[#keep + 1] = e end
    end
    table.sort(keep, function(a, b) return a.t < b.t end)
    while #keep > Lk.MAXEV do table.remove(keep, 1) end
    o.ev = keep
    if o.block and o.block <= t then o.block = nil end
    return keep
end
-- 返回 已用、最近一小时的记录（按时间升序）、今日（24 小时内）次数、受限剩余秒数
function Lk.State(t)
    t = t or now()
    local ev = Lk.Prune(t)
    local hour = {}
    for _, e in ipairs(ev) do if e.t > t - Lk.HOUR then hour[#hour + 1] = e end end
    local o = Lk.Opt()
    local blk = (o.block and o.block > t) and (o.block - t) or 0
    return #hour, hour, #ev, blk
end
-- 下一个名额什么时候空出来（没用满 = 0）
function Lk.NextFree(t)
    t = t or now()
    local used, hour, day = Lk.State(t)
    local wait = 0
    if used >= Lk.HourLimit() and hour[1] then
        wait = hour[used - Lk.HourLimit() + 1].t + Lk.HOUR - t
    end
    local dl = Lk.DayLimit()
    if dl > 0 and day >= dl then
        local ev = Lk.Opt().ev
        local w2 = ev[day - dl + 1].t + Lk.DAY - t
        if w2 > wait then wait = w2 end
    end
    return math.max(0, wait)
end
function Lk.Me() local f = G("UnitName"); return f and f("player") or "?" end
function Lk.Add(t, zone, why)
    local o = Lk.Opt()
    o.ev[#o.ev + 1] = { t = t, z = zone, c = Lk.Me(), w = why }
    o.block = nil
    Lk.Prune(t)
    local used = Lk.State(t)
    local lim = Lk.HourLimit()
    if flag("tip", true) then
        if used >= lim then
            ns.Print(string.format(L("爆本监控：进了 %s，这小时 %d/%d 名额用完了，下一个 %s 恢复", "Instance cap: entered %s, %d/%d used this hour; next slot frees at %s"),
                tostring(zone), used, lim, clock(t + Lk.NextFree(t))))
        else
            ns.Print(string.format(L("爆本监控：进了 %s，记一次（这小时 %d/%d）", "Instance cap: entered %s, logged (%d/%d this hour)"), tostring(zone), used, lim))
        end
    end
    Lk.Broadcast(true)
    Lk.Refresh()
end
function Lk.AddManual() local t = now(); Lk.Add(t, L("手动记一次", "Manual"), "manual") end
function Lk.Remove(i)
    local _, hour = Lk.State()
    local e = hour[i]
    if not e then return end
    local o = Lk.Opt()
    for k, x in ipairs(o.ev) do if x == e then table.remove(o.ev, k); break end end
    Lk.Broadcast(true)
    Lk.Refresh()
end
function Lk.Clear() local o = Lk.Opt(); o.ev = {}; o.block = nil; Lk.Broadcast(true); Lk.Refresh() end

-- ---------- 系统消息：重置成功 / 进本被拒 ----------
local function plainHas(s, p) return type(s) == "string" and p ~= nil and p ~= "" and s:find(p, 1, true) ~= nil end
local function fmtPattern(gs)
    if type(gs) ~= "string" or gs == "" then return nil end
    local p = gs:gsub("([%(%)%.%+%-%*%?%[%]%^%$])", "%%%1")
    p = p:gsub("%%%%%d?%$?s", ".+"):gsub("%%%%%d?%$?d", "%%d+")
    return "^" .. p .. "$"
end
Lk.FmtPattern = fmtPattern
local RESET_OK = { "已被重置", "已經重置", "已被重設", "已重置", "has been reset" }
local RESET_BAD = { "无法重置", "無法重置", "不能重置", "重置失败", "cannot be reset", "could not be reset", "Cannot reset" }
local function strip(s) return (tostring(s or ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")) end
function Lk.IsReset(msg)
    if type(msg) ~= "string" or msg == "" then return false end
    local s = strip(msg)
    for _, k in ipairs({ "INSTANCE_RESET_FAILED", "INSTANCE_RESET_FAILED_OFFLINE", "INSTANCE_RESET_FAILED_ZONING" }) do
        local p = fmtPattern(G(k)); if p and s:find(p) then return false end
    end
    for _, b in ipairs(RESET_BAD) do if plainHas(s, b) then return false end end
    local p = fmtPattern(G("INSTANCE_RESET_SUCCESS"))
    if p and s:find(p) then return true end
    for _, k in ipairs(RESET_OK) do if plainHas(s, k) then return true end end
    return false
end
function Lk.IsReject(msg)
    if type(msg) ~= "string" or msg == "" then return false end
    local s = strip(msg)
    for _, k in ipairs({ "TRANSFER_ABORT_TOO_MANY_INSTANCES", "ERR_INSTANCE_LIMIT" }) do
        local g = G(k); if type(g) == "string" and g ~= "" and plainHas(s, g) then return true end
    end
    if plainHas(s, "副本过多") or plainHas(s, "副本過多") or plainHas(s, "too many instances") then return true end
    if (plainHas(s, "进入副本") or plainHas(s, "進入副本")) and (plainHas(s, "次数过多") or plainHas(s, "次數過多") or plainHas(s, "上限")) then return true end
    return false
end
function Lk.OnReset(t)
    local o = Lk.Opt()
    t = t or now()
    if t > now() then t = now() end
    if (o.reset or 0) < t then o.reset = t end
    Lk.Refresh()
end
function Lk.OnReject()
    local t = now()
    local used, hour = Lk.State(t)
    local o = Lk.Opt()
    local untilT = hour[1] and (hour[1].t + Lk.HOUR) or (t + 1800)
    if untilT <= t then untilT = t + 1800 end
    o.block = untilT
    ns.Print(string.format(L("爆本监控：服务器说进本次数过多，预计 %s 后能再进（这小时记到 %d/%d，没记上的可能是别的电脑 / 插件没开时进的）",
        "Instance cap: the server says too many instances; try again around %s (%d/%d logged this hour)"), clock(untilT), used, Lk.HourLimit()))
    Lk.Broadcast(true)
    Lk.Refresh()
end

-- ---------- 进本判断 ----------
function Lk.CurInstance()
    local ii = G("IsInInstance")
    if not ii then return nil end
    local inside, itype = ii()
    if not inside then return nil end
    if itype ~= nil and itype ~= "party" and itype ~= "raid" then return nil end
    local gi = G("GetInstanceInfo")
    local name = gi and gi() or nil
    if type(name) ~= "string" or name == "" then name = L("副本", "Instance") end
    return name
end
-- 队伍成员（只在内存里比，不存档）
function Lk.Roster()
    local set, n = {}, 0
    local inRaid = G("IsInRaid") and G("IsInRaid")()
    local inGroup = G("IsInGroup") and G("IsInGroup")()
    if not (inRaid or inGroup) then return nil end
    local un = G("UnitName")
    local pre, max = inRaid and "raid" or "party", inRaid and 40 or 4
    for i = 1, max do
        local nm = un and un(pre .. i)
        if type(nm) == "string" and nm ~= "" and nm ~= Lk.Me() then set[nm] = true; n = n + 1 end
    end
    return set, n
end
local function rosterChanged(a, b)
    if (a == nil) ~= (b == nil) then return true end
    if a == nil then return false end
    for k in pairs(a) do if b[k] then return false end end
    return next(a) ~= nil or next(b) ~= nil
end
local function ghost()
    local f = G("UnitIsGhost")
    if f and f("player") then return true end
    return false
end
function Lk.OnZone(isLogin)
    if not Lk.On() then return end
    local t = now()
    local name = Lk.CurInstance()
    local o = Lk.Opt()
    if not name then
        if Lk.inside then
            Lk.inside = false
            if o.last then o.last.inside = t end
            if flag("leave", false) and Lk.Channel() and t - (Lk.lastLeave or 0) >= 20 then
                Lk.lastLeave = t
                Lk.Send(true)
            end
        end
        return
    end
    if Lk.inside then
        if o.last then o.last.inside = t end
        return
    end
    Lk.inside = true
    local roster = Lk.Roster()
    if ghost() then
        if o.last then o.last.inside = t end
        return
    end
    local last = o.last
    local why
    if not last or not last.z then why = "first"
    elseif last.c ~= Lk.Me() then why = "char"
    elseif last.z ~= name then why = "zone"
    elseif (o.reset or 0) > (last.at or 0) then why = "reset"
    elseif Lk.leftInside then why = "leftgroup"
    elseif not isLogin and Lk.sigKnown and rosterChanged(Lk.sig, roster) then why = "group"
    elseif t - (last.inside or last.at or 0) > Lk.AWAY then why = "away"
    end
    Lk.leftInside = false
    Lk.sig, Lk.sigKnown = roster, true
    if why then
        o.last = { z = name, at = t, inside = t, c = Lk.Me() }
        Lk.Add(t, name, why)
    else
        last.inside = t
    end
    if flag("autoShow", true) then Lk.Show(true) end
end
function Lk.OnRoster()
    local roster = Lk.Roster()
    if Lk.inside and Lk.wasGrouped and roster == nil then Lk.leftInside = true end
    Lk.wasGrouped = roster ~= nil
    if not Lk.inside then
        -- 在副本外换了队：下次进本按新名单比（同一个副本、成员整个换了 = 新副本）
        if Lk.sig == nil and roster ~= nil and not Lk.sigKnown then Lk.sig, Lk.sigKnown = roster, true end
    end
    if roster == nil then Lk.mates = {} end
    Lk.Broadcast(false)
    Lk.Refresh()
end

-- ---------- 对外消息 ----------
function Lk.Channel()
    if G("IsInRaid") and G("IsInRaid")() then return "RAID" end
    if G("IsInGroup") and G("IsInGroup")() then return "PARTY" end
    return nil
end
-- branded = 玩家自己点「发送」：常规包带插件名；DD 包 / 自动发言一律不带
function Lk.Report(branded)
    local t = now()
    local used, hour, day, blk = Lk.State(t)
    local lim = Lk.HourLimit()
    local parts = {}
    for i = 1, lim do
        local e = hour[i]
        if e then parts[#parts + 1] = i .. ": [" .. mmss(e.t + Lk.HOUR - t) .. "]"
        elseif blk > 0 then parts[#parts + 1] = i .. ": " .. CL("受限", "blocked")
        else parts[#parts + 1] = i .. ": " .. CL("可用", "free") end
    end
    local msg = CL("爆本监控信息：", "Instance cap: ") .. table.concat(parts, "  ")
    local dl = Lk.DayLimit()
    if dl > 0 then msg = msg .. "  " .. string.format(CL("今日 %d/%d", "today %d/%d"), day, dl) end
    if branded and not Lk.DD then msg = CL("[GearInsight爆本] ", "[GearInsight cap] ") .. msg end
    return msg
end
function Lk.Send(auto)
    local msg = Lk.Report(not auto)
    local ch = Lk.Channel()
    local scm = G("SendChatMessage")
    if not ch or not scm then
        if not auto then ns.Print(L("不在队伍里，只在本地显示：", "Not in a group, shown locally: ") .. msg) end
        return false, msg
    end
    local t = now()
    if not auto and t - (Lk.lastSend or 0) < 3 then return false, msg end
    if not auto then Lk.lastSend = t end
    pcall(scm, msg, ch)
    return true, msg
end

-- 认别人发的「爆本监控信息」：
--   「1: [14:30]  2: 可用」（剩余 分:秒）· 别家另一种「[爆本监控] 01:[59:30] 02:[可用]」· 「3: 受限」· 繁体 / 英文（free / blocked）
function Lk.ParseReport(text)
    if type(text) ~= "string" then return nil end
    local s = strip(text)
    if not (plainHas(s, "爆本监控") or plainHas(s, "爆本監控") or plainHas(s, "Instance cap")) then return nil end
    -- 只看关键词后面那段（前面可能有时间戳「14:30」之类）；⛔ Lua 的 [] 字符集按字节算，中文不能放进 []，逐个 plain find
    local body
    for _, k in ipairs({ "监控", "監控", "Instance cap" }) do
        local _, e = s:find(k, 1, true)
        if e then body = s:sub(e + 1); break end
    end
    body = body or s
    local slots, n, t = {}, 0, now()
    for idx, m, sec in body:gmatch("(%d+)%s*:%s*%[(%d+):(%d+)%]") do
        idx = tonumber(idx); if idx and idx >= 1 and idx <= 30 then slots[idx] = t + tonumber(m) * 60 + tonumber(sec); n = math.max(n, idx) end
    end
    for idx in body:gmatch("(%d+)%s*:%s*%[?可用") do idx = tonumber(idx); if idx and idx <= 30 then slots[idx] = 0; n = math.max(n, idx) end end
    for idx in body:gmatch("(%d+)%s*:%s*%[?free") do idx = tonumber(idx); if idx and idx <= 30 then slots[idx] = 0; n = math.max(n, idx) end end
    for idx in body:gmatch("(%d+)%s*:%s*%[?受限") do idx = tonumber(idx); if idx and idx <= 30 then slots[idx] = -1; n = math.max(n, idx) end end
    for idx in body:gmatch("(%d+)%s*:%s*%[?blocked") do idx = tonumber(idx); if idx and idx <= 30 then slots[idx] = -1; n = math.max(n, idx) end end
    if n == 0 then return nil end
    for i = 1, n do if slots[i] == nil then slots[i] = 0 end end
    return slots, n
end
-- 队友在队伍里问名额（自动回复用；本身是报告的不算）
local ASK = { "爆本吗", "爆本没", "爆本了", "爆本?", "爆本？", "爆没爆", "还能进几", "还能刷几", "能进几个", "能进几次", "剩几个本", "几个名额", "爆本情况", "lockout?", "instance cap?" }
function Lk.IsAsk(text)
    if type(text) ~= "string" or text == "" then return false end
    local s = strip(text)
    if Lk.ParseReport(s) or plainHas(s, "监控") or plainHas(s, "監控") then return false end
    local low = s:gsub("[A-Z]", function(c) return string.char(c:byte() + 32) end)
    for _, k in ipairs(ASK) do if plainHas(low, k) then return true end end
    return false
end
local function short(sender) return (tostring(sender or ""):match("^([^%-]+)")) or tostring(sender) end
function Lk.IsMe(sender)
    local s = short(sender)
    local me = Lk.Me()
    if s == me then return true end
    local full = G("GetUnitName") and G("GetUnitName")("player", true)
    return full ~= nil and s == short(full)
end
function Lk.OnChat(text, sender, ch)
    if Lk.IsMe(sender) then return end
    local name = short(sender)
    if flag("parse", true) then
        local slots, n = Lk.ParseReport(text)
        if slots then
            Lk.mates[name] = { slots = slots, limit = n, t = now() }
            Lk.Refresh()
            return
        end
    end
    local s = strip(text)
    if (plainHas(s, "副本") or plainHas(s, "instance") or plainHas(s, "Instance")) and (plainHas(s, "重置副本成功") or plainHas(s, "重置成功") or Lk.IsReset(s)) then
        Lk.OnReset(now())
        return
    end
    if flag("reply", false) and Lk.IsAsk(text) then
        local t = now()
        if t - (Lk.lastReply or 0) >= 60 then
            Lk.lastReply = t
            Lk.Send(true)
        end
    end
end

-- ---------- 插件消息（不进聊天框）----------
function Lk.Broadcast(force)
    if not flag("sync", true) or not Lk.On() then return end
    local ch = Lk.Channel()
    local ci = G("C_ChatInfo")
    local send = (ci and ci.SendAddonMessage) or G("SendAddonMessage")
    if not ch or not send then return end
    local t = now()
    if not force and t - (Lk.lastBeat or 0) < 15 then return end
    Lk.lastBeat = t
    local used, _, day, blk = Lk.State(t)
    local nextS = Lk.NextFree(t)
    if blk > nextS then nextS = blk end
    pcall(send, Lk.PREFIX, string.format("1|%d|%d|%d|%d", used, Lk.HourLimit(), math.floor(nextS), day), ch)
end
function Lk.OnAddon(prefix, msg, ch, sender)
    if type(msg) ~= "string" or Lk.IsMe(sender) then return end
    local name = short(sender)
    local p = {}
    for x in (msg .. "|"):gmatch("([^|]*)|") do p[#p + 1] = x end
    local t = now()
    if prefix == Lk.PREFIX and p[1] == "1" then
        local used, lim, nx = tonumber(p[2]), tonumber(p[3]), tonumber(p[4])
        if used and lim then Lk.mates[name] = { used = used, limit = lim, nextAt = t + (nx or 0), t = t }; Lk.Refresh() end
    elseif prefix == Lk.PEER and flag("parse", true) then
        if p[1] == "2" then
            local ts = tonumber(p[2]); if ts then Lk.OnReset(math.min(ts, t)) end
        elseif p[1] == "1" then
            local used, rec = tonumber(p[2]), tonumber(p[3])
            if used then Lk.mates[name] = { used = used, nextAt = t + (rec or 0), t = t }; Lk.Refresh() end
        end
    end
end
-- 一个队友的状态一句话
function Lk.MateText(m, t)
    t = t or now()
    if m.slots then
        local free, blocked, soon = 0, false, nil
        for i = 1, m.limit do
            local v = m.slots[i] or 0
            if v == -1 then blocked = true
            elseif v <= t then free = free + 1
            elseif not soon or v < soon then soon = v end
        end
        if free > 0 then return string.format(L("|cff33ff99可用 %d/%d|r", "|cff33ff99%d/%d free|r"), free, m.limit) end
        if blocked then return L("|cffff5555受限|r", "|cffff5555blocked|r") end
        return string.format(L("|cffffaa33满了，%d 分后空一格|r", "|cffffaa33full, a slot frees in %dm|r"), mins((soon or t) - t))
    end
    local lim = m.limit
    local wait = (m.nextAt or t) - t
    if lim and m.used < lim then return string.format(L("|cff33ff99可用 %d/%d|r", "|cff33ff99%d/%d free|r"), lim - m.used, lim) end
    if wait <= 0 then return lim and string.format(L("|cff33ff99可用 1/%d|r", "|cff33ff991/%d free|r"), lim) or L("|cff33ff99应该能进|r", "|cff33ff99should be free|r") end
    return string.format(L("|cffffaa33已用 %d，%d 分后空一格|r", "|cffffaa33%d used, a slot frees in %dm|r"), m.used, mins(wait))
end
function Lk.MateList(t)
    t = t or now()
    local out = {}
    for name, m in pairs(Lk.mates) do
        if t - (m.t or 0) > Lk.MATE_TTL then Lk.mates[name] = nil else out[#out + 1] = name end
    end
    table.sort(out)
    return out
end

-- ---------- 面板 ----------
local W, ROWH = 260, 20
local function txt(parent, tmpl, x, y)
    local fs = parent:CreateFontString(nil, "OVERLAY", tmpl or "GameFontHighlightSmall")
    fs:SetPoint("TOPLEFT", x, y)
    fs:SetJustifyH("LEFT")
    return fs
end
function Lk.Build()
    if Lk.f then return Lk.f end
    local f = CreateFrame("Frame", "GIFvLockoutPanel", UIParent)
    Lk.f = f
    f:SetSize(W, 136)
    f:SetFrameStrata("MEDIUM")
    f:SetMovable(true)
    f:SetClampedToScreen(true)
    f:EnableMouse(true)
    local bdr = f:CreateTexture(nil, "BACKGROUND", nil, -2); bdr:SetAllPoints(); bdr:SetColorTexture(0.85, 0.68, 0.25, 0.48)
    local bg = f:CreateTexture(nil, "BACKGROUND", nil, -1)
    bg:SetPoint("TOPLEFT", 1, -1); bg:SetPoint("BOTTOMRIGHT", -1, 1); bg:SetColorTexture(0.04, 0.04, 0.07, 0.90)
    local hln = f:CreateTexture(nil, "ARTWORK")
    hln:SetPoint("TOPLEFT", 6, -24); hln:SetPoint("TOPRIGHT", -6, -24); hln:SetHeight(1); hln:SetColorTexture(0.85, 0.68, 0.25, 0.38)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", function(self) self:StartMoving() end)
    f:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        local p, _, rp, x, y = self:GetPoint()
        Lk.Opt().pos = { p or "CENTER", rp or "CENTER", math.floor((x or 0) + 0.5), math.floor((y or 0) + 0.5) }
    end)
    f.title = txt(f, "GameFontNormal", 9, -6)
    f.title:SetText("|cff33ff99GI|r |cfff5e2b0" .. L("爆本监控", "Instance cap") .. "|r")
    local x = ns.Button(f, "|cffff7777x|r", 20, 18, function() Lk.Hide() end)
    x:SetPoint("TOPRIGHT", -4, -3)
    f.sum = txt(f, "GameFontHighlightSmall", 9, -29)
    f.pfill = f:CreateTexture(nil, "ARTWORK")
    f.pfill:SetPoint("TOPLEFT", 8, -45); f.pfill:SetSize(1, 3); f.pfill:SetColorTexture(0.28, 0.92, 0.52, 0.90)
    f.rows = {}
    f.mh = txt(f, "GameFontNormalSmall", 8, 0)
    f.mh:SetText("|cfff5e2b0" .. L("队友", "Group") .. "|r")
    f.ml = {}
    f.bSend = ns.Button(f, L("发送", "Send"), 74, 20, function() Lk.Send(false) end)
    f.bAdd = ns.Button(f, L("记一次", "Log one"), 74, 20, function() Lk.AddManual() end)
    f.bSet = ns.Button(f, L("设置", "Options"), 74, 20, function() if ns.JumpToSetting then ns.JumpToSetting("lockout.on") end end)
    f.bSend:SetScript("OnEnter", function(self)
        if not GameTooltip then return end
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:AddLine(L("发到团队 / 小队（不在队伍里只在本地显示）", "Post to raid / party (local only when solo)"), 1, 0.82, 0)
        GameTooltip:AddLine(Lk.Report(true), 1, 1, 1, true)
        GameTooltip:Show()
    end)
    f.bSend:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
    local acc = 0
    f:SetScript("OnUpdate", function(_, el) acc = acc + (el or 0); if acc >= 1 then acc = 0; Lk.Refresh() end end)
    f:Hide()
    Lk.Place()
    return f
end
function Lk.Place()
    local f = Lk.f
    if not f then return end
    local p = Lk.Opt().pos
    f:ClearAllPoints()
    if type(p) == "table" then f:SetPoint(p[1], UIParent, p[2], p[3], p[4]) else f:SetPoint("CENTER", UIParent, "CENTER", 320, 120) end
end
function Lk.ResetPos() Lk.Opt().pos = nil; Lk.Place() end
local function row(i)
    local f = Lk.f
    local r = f.rows[i]
    if r then return r end
    r = CreateFrame("Button", nil, f)
    r:SetSize(W - 16, ROWH - 1)
    r:RegisterForClicks("RightButtonUp")
    r.n = txt(r, "GameFontNormalSmall", 2, -3)
    r.v = txt(r, "GameFontHighlightSmall", 26, -3)
    r:SetScript("OnClick", function(self, btn) if btn == "RightButton" and self.used then Lk.Remove(self.idx) end end)
    r:SetScript("OnEnter", function(self)
        if not (GameTooltip and self.ev) then return end
        local e = self.ev
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:AddLine(tostring(e.z or "?"), 1, 0.82, 0)
        GameTooltip:AddLine(string.format(L("%s 进本（%s）· %s 恢复", "Entered %s (%s) · frees at %s"), clock(e.t), tostring(e.c or "?"), clock(e.t + Lk.HOUR)), 1, 1, 1)
        GameTooltip:AddLine(L("右键：删掉这条（记错了的时候用）", "Right-click: delete this entry"), 0.6, 0.6, 0.6)
        GameTooltip:Show()
    end)
    r:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
    f.rows[i] = r
    return r
end
function Lk.Refresh()
    local f = Lk.f
    if not (f and f:IsShown()) then return end
    local t = now()
    local used, hour, day, blk = Lk.State(t)
    local lim, dl = Lk.HourLimit(), Lk.DayLimit()
    local s
    if blk > 0 then
        s = string.format(L("|cffff5555服务器拒了：约 %s 后能再进|r", "|cffff5555Blocked by the server until about %s|r"), clock(t + blk))
    elseif used >= lim or (dl > 0 and day >= dl) then
        local w = Lk.NextFree(t)
        s = string.format(L("|cffffaa33爆本了：%s 能再进（还剩 %d 分）|r", "|cffffaa33Capped: next entry at %s (%dm)|r"), clock(t + w), mins(w))
    else
        s = string.format(L("这小时已用 %d/%d", "%d/%d used this hour"), used, lim)
    end
    s = s .. "  " .. (dl > 0 and string.format(L("今日 %d/%d", "today %d/%d"), day, dl) or string.format(L("今日 %d 次", "today %d"), day))
    f.sum:SetText(s)
    local frac = lim > 0 and math.min(1, (blk > 0 and lim or used) / lim) or 0
    local pr, pg, pb = 0.28, 0.92, 0.52
    if blk > 0 or used >= lim then pr, pg, pb = 0.95, 0.30, 0.28
    elseif used >= math.max(1, lim - 1) then pr, pg, pb = 1.0, 0.72, 0.18 end
    if f.pfill then
        f.pfill:SetWidth(math.max(1, math.floor((W - 16) * frac)))
        f.pfill:SetShown(frac > 0)
        if f.pfill.SetColorTexture then f.pfill:SetColorTexture(pr, pg, pb, 0.90) end
    end
    local y = -53
    for i = 1, math.max(lim, #f.rows) do
        local r = row(i)
        if i <= lim then
            local e = hour[i]
            r.idx, r.ev, r.used = i, e, e ~= nil
            if e then
                local left = e.t + Lk.HOUR - t
                r.n:SetText("|cffffaa33" .. i .. ".|r")
                r.v:SetText(string.format(L("|cffffaa33%s 恢复|r · 还剩 %d 分", "|cffffaa33frees %s|r · %dm left"), clock(e.t + Lk.HOUR), mins(left)))
            elseif blk > 0 then
                r.n:SetText("|cffff5555" .. i .. ".|r")
                r.v:SetText(L("|cffff5555受限|r", "|cffff5555blocked|r"))
            else
                r.n:SetText("|cff33ff99" .. i .. ".|r")
                r.v:SetText(L("|cff33ff99可用|r", "|cff33ff99free|r"))
            end
            r:ClearAllPoints(); r:SetPoint("TOPLEFT", 8, y); r:Show()
            y = y - ROWH
        else
            r:Hide()
        end
    end
    local names = Lk.MateList(t)
    if #names > 0 then
        y = y - 4
        f.mh:ClearAllPoints(); f.mh:SetPoint("TOPLEFT", 8, y); f.mh:Show()
        y = y - 16
    else
        f.mh:Hide()
    end
    for i = 1, math.max(#names, #f.ml) do
        local fs = f.ml[i]
        if not fs then fs = txt(f, "GameFontHighlightSmall", 8, 0); f.ml[i] = fs end
        if names[i] and i <= 8 then
            fs:SetText(names[i] .. "：" .. Lk.MateText(Lk.mates[names[i]], t))
            fs:ClearAllPoints(); fs:SetPoint("TOPLEFT", 12, y); fs:Show()
            y = y - 15
        else
            fs:Hide()
        end
    end
    y = y - 7
    f.bSend:ClearAllPoints(); f.bSend:SetPoint("TOPLEFT", 8, y)
    f.bAdd:ClearAllPoints(); f.bAdd:SetPoint("LEFT", f.bSend, "RIGHT", 6, 0)
    f.bSet:ClearAllPoints(); f.bSet:SetPoint("LEFT", f.bAdd, "RIGHT", 6, 0)
    f:SetHeight(-y + 28)
end
function Lk.Show(auto)
    if not Lk.On() then return end
    Lk.Build():Show()
    if not auto then Lk.Opt().shown = true end
    Lk.Refresh()
end
function Lk.Hide() if Lk.f then Lk.f:Hide() end; if ns.db and ns.db.lockout then ns.db.lockout.shown = nil end end
function Lk.Toggle() if Lk.f and Lk.f:IsShown() then Lk.Hide() else Lk.Show() end end
function Lk.Shown() return Lk.f ~= nil and Lk.f:IsShown() end

-- ---------- 命令：/gi 爆本 [发 | 记 | 清] ----------
function Lk.Slash(rest)
    rest = rest or ""
    if not Lk.On() then
        ns.Print(L("爆本监控关着：设置 → 通用「爆本监控」打开", "Instance cap tracker is off: Settings > General > Instance cap tracker"))
        return
    end
    if rest == "发" or rest == "send" then Lk.Send(false)
    elseif rest == "记" or rest == "add" then Lk.AddManual()
    elseif rest == "清" or rest == "clear" then Lk.Clear(); ns.Print(L("爆本监控：记录已清空", "Instance cap: log cleared"))
    else Lk.Toggle() end
end

-- ---------- 启停 ----------
local EVENTS = { "PLAYER_ENTERING_WORLD", "ZONE_CHANGED_NEW_AREA", "CHAT_MSG_SYSTEM", "UI_ERROR_MESSAGE", "UI_INFO_MESSAGE", "GROUP_ROSTER_UPDATE",
    "CHAT_MSG_PARTY", "CHAT_MSG_PARTY_LEADER", "CHAT_MSG_RAID", "CHAT_MSG_RAID_LEADER", "CHAT_MSG_ADDON" }
local ev
local function onEvent(_, e, a, b, c, d)
    if e == "PLAYER_ENTERING_WORLD" then Lk.OnZone(a == true or b == true)
    elseif e == "ZONE_CHANGED_NEW_AREA" then Lk.OnZone(false)
    elseif e == "CHAT_MSG_SYSTEM" then
        if Lk.IsReject(a) then Lk.OnReject() elseif Lk.IsReset(a) then Lk.OnReset(now()); Lk.Broadcast(true) end
    elseif e == "UI_ERROR_MESSAGE" or e == "UI_INFO_MESSAGE" then
        if Lk.IsReject(a) or Lk.IsReject(b) then Lk.OnReject()
        elseif Lk.IsReset(a) or Lk.IsReset(b) then Lk.OnReset(now()) end
    elseif e == "GROUP_ROSTER_UPDATE" then Lk.OnRoster()
    elseif e == "CHAT_MSG_ADDON" then Lk.OnAddon(a, b, c, d)
    else Lk.OnChat(a, b, e) end
end
function Lk.Enable()
    if not ev then
        ev = CreateFrame("Frame")
        ev:SetScript("OnEvent", function(...) local ok, err = pcall(onEvent, ...); if not ok then Lk.lastErr = err end end)
        local ci = G("C_ChatInfo")
        local reg = (ci and ci.RegisterAddonMessagePrefix) or G("RegisterAddonMessagePrefix")
        if reg then pcall(reg, Lk.PREFIX); pcall(reg, Lk.PEER) end
    end
    for _, e in ipairs(EVENTS) do ev:RegisterEvent(e) end
    Lk.wasGrouped = Lk.Roster() ~= nil
    Lk.OnZone(true)
    if ns.db and ns.db.lockout and ns.db.lockout.shown then Lk.Show(true) end
end
function Lk.Disable()
    if ev then ev:UnregisterAllEvents() end
    Lk.inside = false
    if Lk.f then Lk.f:Hide() end
end
function Lk.Init()
    if Lk.inited then return end
    Lk.inited = true
    if Lk.On() then Lk.Enable() end
end

-- ---------- 设置 → 通用「界面」组：总开关（LockoutHook.lua 登记）后面追加子项 ----------
local KEYS = "爆本 爆本监控 副本次数 进本次数 每小时 副本上限 名额 重置副本 lockout instance cap limit reset"
do
    local g = ns.SettingsGroup and ns.SettingsGroup("ui")
    if g and g.items and ns.AddSettingItem then
        local at
        for i, it in ipairs(g.items) do if it.id == "lockout.on" then at = i + 1 end end
        local same = { __index = { indent = 18, keys = KEYS } }
        local list = {
            setmetatable({ type = "button", id = "lockout.panel", w = 150, text = function() return L("打开 / 收起面板", "Show / hide panel") end, click = function() Lk.Toggle() end }, same),
            setmetatable({ type = "button", id = "lockout.hour", w = 260, dyn = true,
              text = function() return string.format(L("每小时上限：%d 次（点了换）", "Per hour: %d (click to change)"), Lk.HourLimit()) end, click = function() Lk.CycleHour() end }, same),
            setmetatable({ type = "button", id = "lockout.day", w = 260, dyn = true,
              text = function() local d = Lk.DayLimit(); return d > 0 and string.format(L("每日上限：%d 次（点了换）", "Per day: %d (click to change)"), d) or L("每日上限：不限（点了换）", "Per day: none (click to change)") end,
              click = function() Lk.CycleDay() end }, same),
            { type = "note", id = "lockout.ruleNote", indent = 18, text = function() return L("无限服现行每小时 2 次、每日不限；规则变了在这里改。被服务器拒绝时面板会标「受限」",
                "Forever currently allows 2 per hour, no daily cap; change here if the rule changes. A server rejection shows as 'blocked'") end },
        }
        local chk = {
            { "tip", true, "记一次时在聊天框提示（只有自己看得到）", "Print a line when an entry is logged (only you see it)" },
            { "autoShow", true, "进副本时自动显示面板", "Show the panel when entering an instance" },
            { "parse", true, "面板里显示队友的名额（认队伍聊天里的「爆本监控信息」，别家插件发的也认；只显示不保存）", "Show group members' slots (reads 'instance cap' reports in group chat, other addons too; display only, never saved)" },
            { "sync", true, "和队友的 GearInsight 互相同步名额（插件消息，不发聊天）", "Sync slots with group members' GearInsight (addon messages, no chat)" },
            { "reply", false, "队友在队伍里问「爆本了吗 / 还能进几个」时自动回复我的名额（默认关；自动发的不带插件名）", "Auto-reply with my slots when someone in the group asks (off by default; auto messages carry no addon name)" },
            { "leave", false, "出副本时自动在队伍里报一次名额（默认关；不带插件名）", "Post my slots to the group when leaving an instance (off by default; no addon name)" },
        }
        for _, c in ipairs(chk) do
            local k, def, zh, en = c[1], c[2], c[3], c[4]
            list[#list + 1] = setmetatable({ type = "check", id = "lockout." .. k, text = function() return L(zh, en) end,
                get = function() return flag(k, def) end,
                set = function(v) setFlag(k, v, def); if k == "parse" and not v then Lk.mates = {} end end }, same)
        end
        list[#list + 1] = { type = "note", id = "lockout.sendNote", indent = 18, text = function() return Lk.DD and L("面板「发送」或 /gi 爆本 发：在团队 / 小队里报名额", "Panel 'Send' or /gi lockout send posts your slots to raid / party")
            or L("面板「发送」或 /gi 爆本 发：在团队 / 小队里报名额（自己点的才带「[GearInsight爆本]」前缀）", "Panel 'Send' or /gi lockout send posts your slots to raid / party (only manual sends carry the [GearInsight cap] prefix)") end }
        for k, it in ipairs(list) do ns.AddSettingItem("ui", it, at and (at + k - 1) or nil) end
    end
end
if ns.RegisterWindow then
    ns.RegisterWindow({ key = "lockout", order = 56.2, title = function() return L("爆本监控", "Instance cap tracker") end,
        avail = function() return ns.Lockout ~= nil and ns.Lockout ~= false end,
        state = function() return Lk.Shown() and L("开着", "Shown") or L("已收起（/gi 爆本 打开）", "Hidden (/gi lockout)") end,
        actions = function()
            return { { text = Lk.Shown() and L("收起", "Hide") or L("打开", "Show"), fn = function() Lk.Toggle() end },
                { text = L("重置位置", "Reset position"), fn = Lk.ResetPos } }
        end })
end

-- 已经登录了（组队信标登录时拉起 / 手动 LoadAddOn）：当场启用；网易DD 包并进主文件夹（主插件加载期间 ns.db 还没有）→ 等 PLAYER_LOGIN
if ns.db and G("IsLoggedIn") and G("IsLoggedIn")() then
    local ok, err = pcall(Lk.Init); if not ok then Lk.lastErr = err end
else
    local f = CreateFrame("Frame")
    f:RegisterEvent("PLAYER_LOGIN")
    f:SetScript("OnEvent", function(self) self:UnregisterAllEvents(); local ok, err = pcall(Lk.Init); if not ok then Lk.lastErr = err end end)
end
