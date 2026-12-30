local ADDON, ns = ...
local YUI = _G.YUI or ns
local A = YUI and YUI.RaidBuffAssistant
if not A then return end

local Security, Chat = YUI.API.Security, YUI.API.ChatInput
local PREFIX, CHUNK, MAX_PARTS, TTL = "YUIRBA1", 184, 48, 16
local owner = {}
local stats = { sent = 0, failed = 0, received = 0, plans = 0, skills = 0, expired = 0, throttled = 0 }
local session, serial, revision, author = nil, 0, 0, nil
-- 脱战重启可继续响应同一份已发布计划。弱键不持有旧名单，也不让默认分工变成发布。
local published = setmetatable({}, { __mode = "k" })
local function Channel()
    if not A.active or A.preview or Security.SafeBoolean(Security.InCombatLockdown()) ~= false then return end
    local channel = Chat and Chat.ResolveGroupChatType and Chat.ResolveGroupChatType()
    if channel == "PARTY" or channel == "RAID" or channel == "INSTANCE_CHAT" then return channel end
end

local function Current(s)
    return s and s == session and s.channel == Channel() and s.me == A.me
        and A.byId[s.me] and A.byId[s.me].online
end

-- 服务器秒 + 同秒序号。补发只更新传输时间，绝不提升原分工的版本。
local function Stamp()
    serial = math.max(serial + 1, revision + 1, GetServerTime() * 1000)
    return serial
end

local function Member(sender)
    if #sender > 160 then return end
    if A.byId[sender] then return A.byId[sender] end
    local name, realm = sender:match("^(.+)%-(.+)$")
    if not name then name, realm = sender, YUI.API.Unit.GetKnownRealmName() end
    if not realm then return end
    -- 无限服名字内可能有姓氏分隔空格，仅规范化服务器名。
    local id = name .. "-" .. realm:gsub("%s+", "")
    return A.byId[id]
end

-- 首字段标明祝福状态。R 仅发布常规分工，B 已发布骑士祝福。
-- r 普通分工，p 锁定，k 骑士（按槽位），c 职业行，s 该行的单补。
local codes = { [""] = "-", kings = "K", might = "M", wisdom = "W" }
local blessings = { ["-"] = "", K = "kings", M = "might", W = "wisdom" }
local function Encode(plan)
    if not plan or not A:ValidatePlan(plan) then return end
    local records = { plan.blessPublished and "B" or "R" }
    for _, key in ipairs(A.keys) do
        local id = plan.regular[key]
        if id then records[#records + 1] = "r" .. key .. "=" .. id end
        if plan.pins[key] then records[#records + 1] = "p" .. key end
    end
    for _, id in ipairs(plan.knights) do records[#records + 1] = "k" .. id end
    for _, class in ipairs(A.classes) do
        local row = plan.rows[class]
        if row then
            local text = "c" .. class .. "=" .. (row.lock and "1" or "0")
            for _, key in ipairs(row.a) do text = text .. codes[key] end
            records[#records + 1] = text
            for id, one in pairs(row.single) do
                records[#records + 1] = "s" .. one.slot .. codes[one.key] .. id
            end
        end
    end
    return table.concat(records, ";")
end

local function Decode(text)
    local mode = text:match("^([RB]);")
    if not mode or text:find(";;", 1, true) or text:sub(-1) == ";" then return end
    local plan = { regular = {}, pins = {}, knights = {}, rows = {}, blessPublished = mode == "B" }
    local row, class, rows = nil, nil, 0
    for record in text:gmatch(";([^;]+)") do
        local tag, data = record:sub(1, 1), record:sub(2)
        if tag == "r" then
            local key, id = data:match("^([a-z]+)=(.+)$")
            if not A.buffs[key] or not A.byId[id] or plan.regular[key] then return end
            plan.regular[key] = id
        elseif tag == "p" then
            if not A.buffs[data] or plan.pins[data] then return end
            plan.pins[data] = true
        elseif tag == "k" then
            if not A.byId[data] or #plan.knights >= 3 then return end
            plan.knights[#plan.knights + 1] = data
        elseif tag == "c" then
            local token, lock, slots = data:match("^([A-Z]+)=([01])([KMW%-]*)$")
            rows = rows + 1
            if not token or rows > #A.classes or plan.rows[token] or #slots > 3 then return end
            class, row = token, { lock = lock == "1", a = {}, single = {} }
            plan.rows[class] = row
            for i = 1, #slots do row.a[i] = blessings[slots:sub(i, i)] end
        elseif tag == "s" then
            local slot, code, id = data:match("^([123])([KMW])(.+)$")
            if not row or not A.byId[id] or A.byId[id].class ~= class or row.single[id] then return end
            row.single[id] = { slot = tonumber(slot), key = blessings[code] }
        else
            return
        end
    end
    if rows == #A.classes and (not plan.blessPublished or #plan.knights > 0) then return plan end
end

-- 专精 0 表示未知。技能空字段与明确未学的 0 分开，强化等级也可单独上报。
local function Abilities(m)
    local text = tostring(m.spec or 0)
    for _, key in ipairs(A.keys) do
        if A.buffs[key].class == m.class then
            local spell, boost = m.skills[key], m.boosts and m.boosts[key]
            if spell or boost then text = text .. ";" .. key .. "=" .. (spell or "") .. "/" .. (boost or "") end
        end
    end
    return text
end

local function ReadAbilities(m, body)
    local spec = tonumber(body:match("^([0-3])"))
    if not spec or (#body > 1 and body:sub(2, 2) ~= ";") or body:sub(-1) == ";" or body:find(";;", 1, true) then return end
    local skills, boosts = {}, {}
    for record in body:gmatch(";([^;]+)") do
        local key, value, rank = record:match("^([a-z]+)=(%d*)/(%d*)$")
        if not A.buffs[key] or A.buffs[key].class ~= m.class or skills[key] or boosts[key]
            or #value > 8 or #rank > 1 or (value == "" and rank == "") then return end
        local spell, boost = tonumber(value), tonumber(rank)
        if spell and spell ~= 0 and not A:ValidSkill(key, spell) then return end
        local talents = A.buffs[key].talents
        if boost and boost > (talents and #talents or 0) then return end
        skills[key], boosts[key] = spell, boost
    end
    return skills, spec > 0 and spec or nil, boosts
end

local function Cancel(s, key)
    if s[key] then s[key]:Cancel(); s[key] = nil end
end

local function ClearReceive(s)
    Cancel(s, "expiry")
    s.incoming = nil
end

local function StartPlan(s, plan, replay)
    local text = Encode(plan)
    if not text or #text > CHUNK * MAX_PARTS then return false end
    local parts, first = {}, 1
    while first <= #text do
        local last = math.min(first + CHUNK - 1, #text)
        -- 不在 UTF-8 字符中间截断消息。
        while last > first and last < #text and text:byte(last + 1) >= 128 and text:byte(last + 1) < 192 do
            last = last - 1
        end
        parts[#parts + 1] = text:sub(first, last)
        if #parts > MAX_PARTS then return false end
        first = last + 1
    end
    local stamp = Stamp()
    if not replay then
        revision, author = stamp, s.me
        ClearReceive(s)
    end
    s.outgoing = { plan = plan, parts = parts, part = 1, stamp = stamp, revision = revision,
        header = "P" .. stamp .. ":" .. revision .. ":" }
    return true
end

-- 只有一个发送队列和一个可取消的驱动；重复发布覆盖未发完的旧计划。
local Pump
local function Schedule(s, delay)
    local when = math.max(GetTime() + delay, s.nextSend)
    if s.timer and s.due <= when then return end
    Cancel(s, "timer")
    s.due = when
    s.timer = C_Timer.NewTimer(math.max(0, when - GetTime()), function()
        s.timer = nil
        Pump(s)
    end)
end

local function Answered(s)
    s.answered, s.retryAt = true, nil
    if not s.outgoing and not s.pending and not s.reply then Cancel(s, "timer") end
end

local function Send(s, message)
    s.nextSend = GetTime() + 0.18
    local ok, result = Security.SafeCall("RaidBuffAssistant.Send", C_ChatInfo.SendAddonMessage, PREFIX, message, s.channel)
    local codes = Enum.SendAddonMessageResult
    if ok and not Security.IsSecretValue(result) then
        if result == codes.Success then
            stats.sent, s.retries = stats.sent + 1, 0
            return true
        end
        if (result == codes.AddonMessageThrottle or result == codes.ChannelThrottle) and s.retries < 2 then
            stats.throttled, s.retries = stats.throttled + 1, s.retries + 1
            s.nextSend = GetTime() + s.retries
            return nil
        end
    end
    stats.failed, s.retries = stats.failed + 1, 0
    return false
end

Pump = function(s)
    if not Current(s) then return false end
    local me, now = A.byId[s.me], GetTime()
    if s.retryAt and now >= s.retryAt then
        s.retryAt = nil
        if not s.answered and not A.published then s.pending, s.hello = true, true end
    end
    if s.reply and now >= s.reply and not s.outgoing then
        s.reply, s.nextReply = nil, now + 8
        -- 真正开始补发时再消费中断标记，等待期间可能再次进战。
        if author == s.me and A.published and published[A.live] == -revision then
            published[A.live] = revision
        end
        if author == s.me and published[A.live] == revision and A:IsOfficer(me) then
            StartPlan(s, A.live, true)
        end
        if s.report ~= "0" then s.pending = true end
    end
    local tx, result = s.outgoing, true
    if tx then
        if not A:IsOfficer(me) or tx.revision ~= revision or GetServerTime() * 1000 - tx.stamp > TTL * 1000 then
            s.outgoing = nil
            result = false
        else
            result = Send(s, tx.header .. tx.part .. "/" .. #tx.parts .. ":" .. tx.parts[tx.part])
            if result then tx.part = tx.part + 1 end
            if tx.part > #tx.parts then published[tx.plan] = tx.revision end
            if result == false or tx.part > #tx.parts then s.outgoing = nil end
        end
    elseif s.pending and now >= s.reportAt then
        local stamp = Stamp()
        result = Send(s, (s.hello and "H" or "S") .. stamp .. ":" .. s.report)
        if result ~= nil then
            if result and s.hello then
                -- 初次报到早于团长的名单刷新时，复用发送计时器，退避后只重试一次。
                if not s.request and not s.answered and not A.published and not A:IsOfficer(me) then
                    s.retryAt = now + 9 + s.delay
                end
                s.request = stamp
            end
            s.pending, s.hello, s.reportAt = nil, nil, now + 3
        end
    end
    local due = s.outgoing and now or (s.pending and s.reportAt)
    if s.reply then due = math.min(due or s.reply, s.reply) end
    if s.retryAt then due = math.min(due or s.retryAt, s.retryAt) end
    if due then Schedule(s, math.max(0, due - now)) end
    return result ~= false
end

local function Newer(rev, id, other, otherId)
    return rev > other or (rev == other and id > otherId)
end

local function ApplyIncoming(s, rx)
    if not A:IsOfficer(A.byId[rx.id]) then ClearReceive(s); return end
    -- 技能刷新可能晚于传输有效期，此时接收端的清理计时器还未到点。
    if GetServerTime() * 1000 - rx.stamp > TTL * 1000 then
        ClearReceive(s)
        stats.expired = stats.expired + 1
        return
    end
    -- 技能报告与计划分片可能乱序。最多保留当前一份完整计划，沿用原分片超时。
    if not A:ValidatePlan(rx.plan) then return end
    ClearReceive(s)
    if A:AcceptPlan(rx.plan, rx.id) == false then return end
    revision, author, s.outgoing = rx.revision, rx.id, nil
    Answered(s)
    stats.plans = stats.plans + 1
end

local function ReceivePart(s, peer, m, stamp, body)
    local rev, part, total, text = body:match("^(%d+):(%d+)/(%d+):(.+)$")
    if not rev or #rev > 13 or #part > 2 or #total > 2 or #text > CHUNK then return end
    rev, part, total = tonumber(rev), tonumber(part), tonumber(total)
    if rev <= 0 or rev > stamp or part < 1 or part > total or total > MAX_PARTS then return end
    -- 补发只在本机刚刚请求过时接收；迟到的补发无法覆盖已接受的新版。
    if rev ~= stamp and (not s.request or stamp < s.request - 2000 or stamp > s.request + TTL * 1000) then return end
    -- 退团会清除 live。重入原团后允许应本次请求补回同一版，不放行旧的主动广播。
    local restoring = rev ~= stamp and (not A.live or A.published == false)
    if not Newer(rev, m.id, revision, author) and not (restoring and rev == revision and m.id == author) then return end
    local rx = s.incoming
    if not rx or rx.id ~= m.id or rx.stamp ~= stamp then
        if stamp <= (peer.transfer or 0) or (rx and not Newer(rev, m.id, rx.revision, rx.id)
            and not (rx.id == m.id and rx.revision == rev)) then return end
        ClearReceive(s)
        rx = { id = m.id, revision = rev, stamp = stamp, total = total, count = 0, parts = {} }
        s.incoming, peer.transfer = rx, stamp
        s.expiry = C_Timer.NewTimer(TTL, function()
            s.expiry, s.incoming = nil, nil
            stats.expired = stats.expired + 1
        end)
    end
    if rx.revision ~= rev or rx.total ~= total or (rx.parts[part] and rx.parts[part] ~= text) then
        ClearReceive(s)
        return
    end
    if rx.parts[part] then return end
    rx.parts[part], rx.count = text, rx.count + 1
    if rx.count < total then return end
    rx.plan = Decode(table.concat(rx.parts))
    if not rx.plan then ClearReceive(s); return end
    ApplyIncoming(s, rx)
end

local function OnMessage(_, prefix, message, channel, sender)
    local s = session
    if Security.IsSecretValue(prefix) or prefix ~= PREFIX or not s or Security.SafeString(channel) ~= s.channel then return end
    message, sender = Security.SafeString(message), Security.SafeString(sender)
    if not message or #message > 232 or not sender or not Current(s) then return end
    local m = Member(sender)
    if not m or not m.online or m.id == s.me then return end
    local now, peer = GetTime(), s.peers[m.id]
    if not peer then
        peer = { budget = MAX_PARTS + 4, last = now }
        s.peers[m.id] = peer
    end
    peer.budget = math.min(MAX_PARTS + 4, peer.budget + (now - peer.last) * 8)
    peer.last = now
    if peer.budget < 1 then stats.throttled = stats.throttled + 1; return end
    peer.budget = peer.budget - 1
    local kind, stamp, body = message:match("^([PHS])(%d+):(.+)$")
    if not stamp or #stamp > 13 or body:find("[%c|]") then return end
    stamp = tonumber(stamp)
    local wall = GetServerTime() * 1000
    if stamp < math.max(s.started - 2000, wall - TTL * 1000) or stamp > wall + 2999 then return end
    stats.received = stats.received + 1
    if kind == "P" then
        if A:IsOfficer(m) then
            ReceivePart(s, peer, m, stamp, body)
        elseif s.incoming and s.incoming.id == m.id then
            ClearReceive(s)
        end
        return
    end
    if stamp <= (peer.stamp or 0) or now < (peer.nextReport or 0) then return end
    local skills, spec, boosts = ReadAbilities(m, body)
    if not skills then return end
    peer.stamp, peer.nextReport = stamp, now + 1
    if not A.published and A:IsOfficer(m) then
        Answered(s)
        -- 团长长时间战斗后刚恢复监听，原请求已过期。沿用正常回包，附带索取计划。
        if kind == "H" and s.request and stamp > s.request + TTL * 1000 and not A:IsOfficer(A.byId[s.me]) then
            s.pending, s.hello = true, true
            Schedule(s, 0.3 + s.delay)
        end
    end
    -- 报到可能晚于本机发布。若此前没有接收者，首份有效的技能回复也可以触发一次补发。
    local deferred = s.deferred and published[A.live] == revision and author == s.me
    if (kind == "H" or deferred) and now >= (peer.nextRequest or 0) then
        s.deferred = nil
        peer.nextRequest = now + 8
        if not s.reply and ((not s.hello and s.report ~= "0") or author == s.me) then
            s.reply = math.max(now + 0.6 + s.delay, s.nextReply)
            Schedule(s, s.reply - now)
        end
    end
    if body ~= peer.body then
        peer.body = body
        stats.skills = stats.skills + 1
        A:AcceptSkills(m.id, skills, spec, boosts)
    end
end

function A:StopSync(forget)
    local s = session
    if forget then
        revision, author = 0, nil
    elseif s and s.outgoing and s.outgoing.plan == self.live and self.published and author == s.me then
        -- 进战或预览打断分片后，这份已确认的计划仍能按原版本从头补发。
        published[self.live] = -s.outgoing.revision
    end
    if not s then return end
    session = nil
    YUI.Event:OffOwner(owner)
    Cancel(s, "timer")
    ClearReceive(s)
    s.outgoing, s.peers = nil, nil
end

function A:SyncRoster()
    local s = session
    if not s then return end
    if not Current(s) then
        self:StopSync()
        return self:StartSync()
    end
    for id in pairs(s.peers) do
        local m = self.byId[id]
        if not m or not m.online then s.peers[id] = nil end
        if s.incoming and s.incoming.id == id and (not m or not m.online or not self:IsOfficer(m)) then
            ClearReceive(s)
        end
    end
    if s.incoming and s.incoming.plan then ApplyIncoming(s, s.incoming) end
    local me = self.byId[s.me]
    if s.outgoing and (not self:IsOfficer(me) or not self:ValidatePlan(s.outgoing.plan)) then s.outgoing = nil end
    local report = Abilities(me)
    if report ~= s.report then
        s.report, s.pending = report, true
        Schedule(s, 0.3 + s.delay)
    end
end

function A:StartSync()
    if self.incomplete then self:StopSync(); return false end
    if Current(session) then self:SyncRoster(); return true end
    self:StopSync()
    local channel = Channel()
    local me = self.byId and self.byId[self.me]
    if not channel or not me or not me.online or not C_ChatInfo or not C_ChatInfo.SendAddonMessage
        or not Enum or not Enum.RegisterAddonMessagePrefixResult or not Enum.SendAddonMessageResult
        or not GetServerTime or not C_Timer or not C_Timer.NewTimer then return false end
    local ok, result = Security.SafeCall("RaidBuffAssistant.Register", C_ChatInfo.RegisterAddonMessagePrefix, PREFIX)
    local codes = Enum.RegisterAddonMessagePrefixResult
    if not ok or Security.IsSecretValue(result) or (result ~= codes.Success and result ~= codes.DuplicatePrefix) then
        return false
    end
    -- 用本人的完整名字错开发包时间；名单重排不会改变消息内容。
    local jitter = 0
    for i = 1, #self.me do jitter = (jitter * 31 + self.me:byte(i)) % 500 end
    session = { me = self.me, channel = channel, peers = {}, started = GetServerTime() * 1000, delay = jitter / 1000,
        hello = true, reportAt = 0, nextSend = 0, nextReply = 0, retries = 0 }
    if author == self.me and self.published and published[self.live] == -revision then
        session.reply = GetTime() + 1 + session.delay
    end
    YUI.Event:On("CHAT_MSG_ADDON", OnMessage, owner)
    self:SyncRoster()
    return true
end

function A:SendPlan(plan, afterChat)
    local s = session
    if not Current(s) then
        if afterChat then return end
        return false
    end
    if not self:IsOfficer(self.byId[s.me]) then return false end
    s.deferred = nil
    -- 聊天已发出。尚无其他客户端报到时只记录版本，跳过编码、分片和发送计时器。
    if afterChat and not next(s.peers) then
        revision, author = Stamp(), s.me
        ClearReceive(s)
        s.outgoing, s.deferred = nil, true
        published[plan] = revision
        return true
    end
    if not StartPlan(s, plan, false) then return false end
    if GetTime() < s.nextSend then Schedule(s, 0); return true end
    Cancel(s, "timer")
    return Pump(s)
end

function A:SyncStats()
    local s, peers = session, 0
    if s then for _ in pairs(s.peers) do peers = peers + 1 end end
    return {
        active = s ~= nil, channel = s and s.channel, listeners = s and 1 or 0, peers = peers,
        timers = (s and s.timer and 1 or 0) + (s and s.expiry and 1 or 0),
        incoming = s and s.incoming and s.incoming.count or 0,
        outgoing = s and s.outgoing and #s.outgoing.parts - s.outgoing.part + 1 or 0,
        sent = stats.sent, failed = stats.failed, received = stats.received, plans = stats.plans,
        skills = stats.skills, expired = stats.expired, throttled = stats.throttled,
    }
end
