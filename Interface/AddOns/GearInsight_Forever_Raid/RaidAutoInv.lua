-- 无限「团本」页签：按排团名单自动进组（AI，12-10，HOLD）
-- 用户 12-10：「团本要是必须的，可以读取到我已经排好了团，然后可以打开自动接密语进组，然后可以自动检测是否在团里的人，
--   如果不是的话，回复请稍等，然后如果是的话，直接组进来，然后看看有没有接口可以自动的把人调对……这些都一次性的这个插件里就做好」
--   · 名单 = 名单对照的「当前名单」（J.Current()：导入串 GIRP1 / GIRP2 / 手打，或 GuildInsight 同步包这场）；
--     只认「新鲜」的：开打时间前后 6 小时内，或导入后 12 小时内（同步包没开打时间 = 一直算）；过期 = 不自动拉，页面上写「名单过期」
--   · 收到密语（CHAT_MSG_WHISPER）：
--       口令（默认 zu，可自定义；多个用逗号 / 顿号 / 分号 / 空格分开；全角 / 大小写 / 前后空格不管，整句等于才算）——
--       或「名单里的人密任何话都拉」（设置，默认关）
--       在名单里（全名匹配；密语给的名字可能带「-服务器」，也可能只有名没有姓 → 名唯一时按名对上）且不是替补 → 直接邀请：
--         没组队 = 先拉，第一个人进队后自动转团队（R.pendingRaid，RaidScanRoster.lua 里转）；在小队里且是队长 = 先转团队再拉；
--         已在队里不重复；我不是队长 / 助理 = 只在本地聊天框提示
--       替补（状态 b）默认不拉（设置「替补也拉」）
--       不在名单 / 替补没拉 → 回一句（默认「请稍等」）；团满（40 / 当前团本人数上限）→ 回「团已满」——
--         ⛔ 两句都归「自动回复」开关（默认关，玩家自己打开）；⛔ 内容绝不带插件名（发之前把 GearInsight / GuildInsight 字样剥掉）；
--         只回「密了口令」的人（名单外的人随便聊天不回）；每人 60 秒最多 1 条；全部自动回复每分钟最多 10 条
--   · 邀请限流：同一个人 10 秒内只邀一次；每分钟最多邀 30 个
--   · 邀请用密我的原名；5 秒内系统回「未找到名为 X 的在线玩家」= 写法不对，换写法（带服务器 ↔ 去掉服务器）再邀一次（同 GuildInsight JinInvite.lua）
--   · 「全员到齐后自动调一次小队」（设置，默认关）：GROUP_ROSTER_UPDATE 合并 2 秒检查一次，名单里正式的人都进团了 → RaidGroups.lua 调一次（每份名单只自动调一次）
--   · 12-15 邀请后系统回「X已经加入了别的队伍」：他其实在我团里 = 只提示；否则本地提示「让他先退队再密」、清掉 10 秒冷却；
--     「自动回复」开着才回他「先退队再密我 zu」（默认关，不带插件名）
--   ⛔ 不注册 COMBAT_LOG_EVENT_UNFILTERED、不建 OnUpdate（换写法重邀靠系统消息，不靠计时）
local _, ns = ...; ns = _G.GearInsightForever or ns
local R = ns.Raid
local API = R.API
local L = function(cn, en) return ns.L(cn, en) end
local C = function(cn, en) return ns.ChatL and ns.ChatL(cn, en) or cn end
local S = ns.RaidScan
local J = ns.RaidScanRoster

local AI = {}
R.AI = AI
AI.DEF_WORDS = "zu"
AI.INV_CD = 10            -- 秒：同一个人重复密只邀一次
AI.INV_MIN = 30           -- 每分钟最多邀几个
AI.REPLY_CD = 60          -- 秒：同一个人多久最多回 1 条
AI.REPLY_MIN = 10         -- 全部自动回复每分钟最多几条
AI.NOTE_CD = 30           -- 秒：本地提示同一个人多久一次
AI.WAIT = 5               -- 秒：邀请后等「找不到」多久
AI.MAX = 255
AI.LIST_BEFORE = 6 * 3600
AI.LIST_AFTER = 6 * 3600
AI.stats = { inv = 0, wait = 0, bench = 0, full = 0, notLead = 0, rate = 0, replied = 0 }
AI.pend = {}

-- 存档：和团队扫描同一个 ns.db.raidScan（账号级）；aiWait / aiFull 空 = 用默认文字（跟着对外语言走）
local DEF = { ai = false, aiOpen = false, aiWords = "zu", aiAny = false, aiBench = false, aiReply = false, aiWait = "", aiFull = "", grpAuto = false }
AI.DEFAULTS = DEF
function AI.DB()
    local s = S.DB()
    for k, v in pairs(DEF) do if type(s[k]) ~= type(v) then s[k] = v end end
    return s
end
function AI.Set(k, v)
    AI.DB()[k] = v
    if R.OnSetting then pcall(R.OnSetting, "raid.ai") end
end

local function clock() return (GetTime and GetTime()) or API.now() end
local function trim(s) return (tostring(s or ""):gsub("^[ \t\r\n]+", ""):gsub("[ \t\r\n]+$", "")) end

-- ---------- 口令 ----------
-- 全角 ASCII（U+FF01~FF5E）→ 半角；全角空格 → 空格（同 GuildInsight WhisperInvite.lua V.Norm）
local function halfWidth(s)
    s = s:gsub("\227\128\128", " ")
    s = s:gsub("\239([\188\189])([\128-\191])", function(a, b)
        local cp = 0xFF00 + (a:byte() - 0xBC) * 64 + (b:byte() - 0x80)
        if cp >= 0xFF01 and cp <= 0xFF5E then return string.char(cp - 0xFEE0) end
        return "\239" .. a .. b
    end)
    return s
end
function AI.Norm(s)
    s = halfWidth(tostring(s or ""))
    s = s:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
    return (s:gsub("^%s+", ""):gsub("%s+$", ""):lower())
end
-- 分隔符：全角逗号 / 顿号 / 分号按整串替换（⛔ 别放进 [] 字符类：Lua 按字节匹配，会切坏中文字）
local function seps(s)
    s = tostring(s or "")
    for _, x in ipairs({ "，", "、", "；" }) do s = s:gsub(x, ",") end
    return (s:gsub("[;%s]", ","))
end
function AI.Words()
    local out, seen = {}, {}
    for w in seps(AI.DB().aiWords):gmatch("[^,]+") do
        local n = AI.Norm(w)
        if n ~= "" and not seen[n] then seen[n] = true; out[#out + 1] = n end
    end
    if #out == 0 then out[1] = AI.DEF_WORDS end
    return out
end
function AI.SetWords(s)
    s = trim(s)
    AI.Set("aiWords", (s ~= "" and seps(s):gsub(",", "") ~= "") and s or AI.DEF_WORDS)
end
function AI.Match(msg)
    local m = AI.Norm(msg)
    if m == "" then return false end
    for _, w in ipairs(AI.Words()) do if m == w then return true end end
    return false
end

-- ---------- 自动回复文字 ----------
-- ⛔ 不许带插件名（11-13 网易因自动发言带插件名下架过）：自定义文字里的 GearInsight / GuildInsight / gins 一律剥掉；剥空 = 默认
local BAN = { "[Gg][Ee][Aa][Rr]%s*[Ii][Nn][Ss][Ii][Gg][Hh][Tt]", "[Gg][Uu][Ii][Ll][Dd]%s*[Ii][Nn][Ss][Ii][Gg][Hh][Tt]", "%f[%a][Gg][Ii][Nn][Ss]%f[%A]" }
local function cutBytes(s, n)
    if #s <= n then return s end
    s = s:sub(1, n)
    local i = #s
    while i > 0 and s:byte(i) >= 0x80 and s:byte(i) < 0xC0 do i = i - 1 end
    if i > 0 and s:byte(i) >= 0xC0 then
        local need = s:byte(i) >= 0xF0 and 4 or s:byte(i) >= 0xE0 and 3 or 2
        if #s - i + 1 < need then s = s:sub(1, i - 1) end
    end
    return s
end
function AI.Clean(t)
    t = tostring(t or ""):gsub("[\r\n|]+", " ")
    for _, p in ipairs(BAN) do t = t:gsub(p, "") end
    t = t:gsub("  +", " "):gsub("^ +", ""):gsub(" +$", "")
    return cutBytes(t, AI.MAX)
end
function AI.DefaultText(kind)
    if kind == "full" then return C("团已满", "Sorry, the raid is full") end
    if kind == "busy" then return string.format(C("你现在还在别的队伍里，先退队再密我 %s", "You're still in another group - leave it, then whisper me %s again"), AI.Words()[1]) end
    return C("请稍等", "Please wait a moment")
end
function AI.Text(kind)
    if kind == "busy" then return AI.Clean(AI.DefaultText("busy")) end
    local d = AI.DB()
    local t = AI.Clean(kind == "full" and d.aiFull or d.aiWait)
    if t == "" then t = AI.DefaultText(kind) end
    return t
end
function AI.SetText(kind, v)
    v = AI.Clean(v)
    if v == AI.DefaultText(kind) then v = "" end
    AI.Set(kind == "full" and "aiFull" or "aiWait", v)
end

local lastReply, replyLog, lastInv, invLog, lastNote = {}, {}, {}, {}, {}
local function under(log, n)
    local c, k = clock(), 0
    for i = #log, 1, -1 do if c - log[i] < 60 then k = k + 1 else table.remove(log, i) end end
    return k < n
end
-- 自动回一句（kind = wait / full）；返回 true = 发了
function AI.Reply(sender, kind)
    if not AI.DB().aiReply then return false, "off" end
    local k, c = S.Key(sender), clock()
    if c - (lastReply[k] or -1e9) < AI.REPLY_CD then return false, "cd" end
    if not under(replyLog, AI.REPLY_MIN) then return false, "rate" end
    lastReply[k] = c
    replyLog[#replyLog + 1] = c
    AI.stats.replied = AI.stats.replied + 1
    API.whisper(sender, AI.Text(kind))   -- 回给密我的原名（「名 姓-服务器」原样）
    return true
end
local function note(sender, msg)
    local k, c = S.Key(sender), clock()
    if c - (lastNote[k] or -1e9) < AI.NOTE_CD then return end
    lastNote[k] = c
    R.Print(msg)
end

-- ---------- 名单 ----------
-- 当前名单（新鲜的才算）：list 或 nil, why（none / old）
function AI.List()
    local ok, list = pcall(J.Current)
    if not ok or type(list) ~= "table" or type(list.ppl) ~= "table" or #list.ppl == 0 then return nil, "none" end
    local now, s = API.now(), tonumber(list.start)
    if s and now >= s - AI.LIST_BEFORE and now <= s + AI.LIST_AFTER then return list end
    if list.src == "import" and now - (tonumber(list.at) or 0) < J.IMPORT_TTL then return list end
    if list.src == "event" and not s then return list end
    return nil, "old"
end
-- 发密语的人在不在名单：全名（去服务器、去空格、英文小写）对；没拿到姓时名在名单里唯一才算
function AI.Find(list, sender)
    local full, first = {}, {}
    for _, p in ipairs(list and list.ppl or {}) do
        if type(p) == "table" and type(p.n) == "string" and p.n ~= "" then
            full[S.Key(p.n)] = p
            local fk = S.Key(S.First(p.n))
            first[fk] = first[fk] == nil and p or false
        end
    end
    local k = S.Key(sender)
    if full[k] then return full[k] end
    local sh = R.Short(sender)
    if not sh:find(" ", 1, true) then return first[k] or nil end
    return nil
end
local function call(f, ...) if type(f) ~= "function" then return nil end local ok, v = pcall(f, ...); return ok and v or nil end
function AI.InGroup(sender)
    if not API.inGroup() then return false end
    for _, n in ipairs({ sender, R.Short(sender) }) do
        if call(UnitInRaid, n) or call(UnitInParty, n) then return true end
    end
    local full, first = J.GroupKeys()
    local k = S.Key(sender)
    if full[k] then return true end
    return first[S.Key(S.First(sender))] ~= nil   -- 队里有人只拿到名（没姓）：按名对
end
function AI.Cap()
    local ok, _, it, _, _, mx = pcall(GetInstanceInfo)
    if ok and it == "raid" and tonumber(mx) and tonumber(mx) > 0 then return tonumber(mx) end
    return 40
end
local function size() return tonumber((call(GetNumGroupMembers))) or 0 end

-- ---------- 收到密语 ----------
-- 返回处理结果（测试 / 页面统计用）：ignore / self / ingroup / notlisted / bench / notlead / full / cd / rate / invited
function AI.OnWhisper(msg, sender, flag)
    if issecretvalue and (issecretvalue(msg) or issecretvalue(sender)) then return "ignore" end
    if type(sender) ~= "string" or sender == "" or type(msg) ~= "string" then return "ignore" end
    local d = AI.DB()
    if not d.ai or flag == "GM" then return "ignore" end
    local list, open = AI.List(), d.aiOpen and true or false
    if not list and not open then return "ignore" end
    if S.Key(sender) == S.Key(API.me()) then return "self" end
    local hit = AI.Match(msg)
    local p = list and AI.Find(list, sender) or nil
    if not hit and not (p and d.aiAny) then return "ignore" end
    if AI.InGroup(sender) then return "ingroup" end
    local who = R.Short(sender)
    if not open then
        if not p then
            AI.stats.wait = AI.stats.wait + 1
            local sent = AI.Reply(sender, "wait")
            note(sender, string.format(L("自动进组：|cffffd200%s|r 不在名单里%s", "Auto-invite: %s is not on the list%s"), who, sent and L("（已回「", " (replied \"") .. AI.Text("wait") .. L("」）", "\")") or ""))
            return "notlisted"
        end
        if p.st == "bench" and (p.state == "r" or not d.aiBench) then   -- 「同时邀请中」（r，还没确认抢到位）即使开了「替补也拉」也不自动拉
            AI.stats.bench = AI.stats.bench + 1
            local sent = AI.Reply(sender, "wait")
            note(sender, string.format(L("自动进组：|cffffd200%s|r 是替补，没拉%s（设置里可打开「替补也拉」）", "Auto-invite: %s is a sub, not invited%s"), who, sent and L("，已回「", ", replied \"") .. AI.Text("wait") .. L("」", "\"") or ""))
            return "bench"
        end
    end
    if not J.CanLead() then
        AI.stats.notLead = AI.stats.notLead + 1
        note(sender, string.format(L("自动进组：|cffffd200%s|r 想进组，你不是团长 / 助理，拉不了", "Auto-invite: %s wants in, but you're not leader / assist"), who))
        return "notlead"
    end
    if API.inRaid() and size() >= AI.Cap() then
        AI.stats.full = AI.stats.full + 1
        AI.Reply(sender, "full")
        note(sender, string.format(L("自动进组：|cffffd200%s|r 想进组，团已满（%d 人）", "Auto-invite: %s wants in, raid is full (%d)"), who, AI.Cap()))
        return "full"
    end
    local k, c = S.Key(sender), clock()
    if c - (lastInv[k] or -1e9) < AI.INV_CD then return "cd" end
    if not under(invLog, AI.INV_MIN) then AI.stats.rate = AI.stats.rate + 1; return "rate" end
    lastInv[k] = c
    invLog[#invLog + 1] = c
    AI.Invite(sender, p)
    return "invited"
end

-- 邀请：没组队 = 直接邀 + 等第一个人进队转团；在小队里且是队长 = 先转团队，0.3 秒后再邀
local function altName(n)
    if n:find("-", 1, true) then return R.Short(n) end
    local r = call(GetNormalizedRealmName) or call(GetRealmName) or ""
    return r ~= "" and (n .. "-" .. r) or nil
end
local function send(n, p)
    AI.pend[S.Key(n)] = { tried = { n }, alt = altName(n), at = clock(), p = p }
    local ok, err = pcall(API.invite, n)
    if not ok then R.Print(L("自动进组：邀请出错 ", "Auto-invite error ") .. tostring(err)); return end
    if p and p.n then J.DB().invited[S.Key(p.n)] = API.now() end
    AI.stats.inv = AI.stats.inv + 1
    local role = p and ({ tank = L("坦", "T"), heal = L("治", "H"), dps = L("输出", "D") })[p.r or ""] or nil
    R.Print(string.format(L("自动进组：已邀请 |cff33ff99%s|r%s", "Auto-invite: invited %s%s"), R.Short(n), role and ("（" .. role .. "）") or ""))
    if S.UI and S.UI.Refresh then pcall(S.UI.Refresh) end
end
function AI.Invite(sender, p)
    if API.inGroup() and not API.inRaid() and API.isLeader() then
        API.convertToRaid()
        if C_Timer and C_Timer.After then C_Timer.After(0.3, function() send(sender, p) end) else send(sender, p) end
        return
    end
    if not API.inGroup() then R.pendingRaid = true end
    send(sender, p)
end

-- 系统消息：「未找到名为“X”的在线玩家」→ 换写法重邀一次；两种都不行 = 本地打出试过的写法 + 系统原话
local function toPat(f)
    return "^" .. f:gsub("[%^%$%(%)%%%.%[%]%*%+%-%?]", "%%%0"):gsub("%%%%%d?%%?%$?s", "(.-)") .. "$"
end
function AI.NotFound(msg)
    for _, g in ipairs({ "ERR_CHAT_PLAYER_NOT_FOUND_S", "ERR_BAD_PLAYER_NAME_S" }) do
        local f = _G[g]
        if type(f) == "string" and f ~= "" then
            local who = msg:match(toPat(f))
            if who then return who end
        end
    end
    return msg:find("未找到名为", 1, true) and true or nil
end
-- 12-15「X已经加入了别的队伍」（ERR_ALREADY_IN_GROUP_S）→ X；不是这句 = nil
function AI.Busy(msg)
    local f = _G.ERR_ALREADY_IN_GROUP_S
    if type(f) == "string" and f ~= "" then
        local who = msg:match(toPat(f))
        if who and who ~= "" then return who end
    end
    local who = msg:match("^(.-)已经加入了别的队伍") or msg:match("^(.-) is already in a group")
    return who ~= "" and who or nil
end
-- 邀请后系统说他在别的队伍：只认我们自动邀的人；人其实在我团里 = 只提示；否则本地讲清楚「让他先退队」，自动回复开着才回他（不带插件名）
local function onBusy(who)
    local c, k = clock(), S.Key(who)
    local hit
    for kk, x in pairs(AI.pend) do
        if c - x.at > AI.WAIT then AI.pend[kk] = nil
        elseif kk == k or S.Key(x.tried[#x.tried]) == k or S.Key(S.First(x.tried[1])) == k then hit = kk end
    end
    local x = hit and AI.pend[hit]
    if not x then return end
    AI.pend[hit] = nil
    local sender, nm = x.tried[1], R.Short(x.tried[1])
    if AI.InGroup(sender) then
        R.Print(string.format(L("自动进组：|cffffd200%s|r 已经在团里了，不用再邀", "Auto-invite: %s is already in your raid"), nm))
        return
    end
    AI.stats.busy = (AI.stats.busy or 0) + 1
    lastInv[S.Key(sender)] = nil   -- 他退队后马上再密就能再邀
    local sent = AI.Reply(sender, "busy")
    R.Print(string.format(L("自动进组：|cffffd200%s|r 还在别的队伍里，邀请进不来 —— 让他先退队再密「%s」%s", "Auto-invite: %s is in another group - ask them to leave it and whisper \"%s\" again%s"),
        nm, AI.Words()[1], sent and L("（已自动回他）", " (auto-replied)") or (AI.DB().aiReply and "" or L("（自动回复没开，没回他）", " (auto-reply off, not told)"))))
end
function AI.OnSystem(msg)
    if type(msg) ~= "string" or (issecretvalue and issecretvalue(msg)) or not next(AI.pend) then return end
    local busy = AI.Busy(msg)
    if busy then onBusy(busy); return end
    local who = AI.NotFound(msg)
    if not who then return end
    local c, hit, n = clock(), nil, 0
    for kk, x in pairs(AI.pend) do
        if c - x.at > AI.WAIT then AI.pend[kk] = nil
        else
            n = n + 1
            if type(who) == "string" and (kk == S.Key(who) or S.Key(x.tried[#x.tried]) == S.Key(who)) then hit = kk end
        end
    end
    if not hit and n == 1 then hit = next(AI.pend) end
    local x = hit and AI.pend[hit]
    if not x then return end
    AI.pend[hit] = nil
    if x.alt then
        local a = x.alt
        x.alt, x.at, x.tried[#x.tried + 1] = nil, c, a
        AI.pend[S.Key(a)] = x
        pcall(API.invite, a)
        return
    end
    R.Print(string.format(L("自动进组：邀请没发出去 —— 试过「%s」，系统说：%s", "Auto-invite failed (tried %s): %s"), table.concat(x.tried, "」「"), msg))
end

-- ---------- 全员到齐自动调小队 ----------
function AI.ListId(list) return tostring(list.title or "") .. "@" .. tostring(list.start or list.at or "") end
function AI.CheckAllHere()
    local d = AI.DB()
    if not d.grpAuto or not R.GR or not API.inRaid() or not J.CanLead() then return false end
    local list = AI.List()
    if not list then return false end
    local id = AI.ListId(list)
    if d.grpDone == id then return false end
    local cmp = J.Compare(list)
    if #cmp.noShow > 0 or cmp.inGroup < 2 then return false end
    d.grpDone = id
    R.Print(L("名单里的人都到齐了：自动调一次小队", "Everyone listed is here: arranging groups once"))
    R.GR.Run()
    return true
end
function AI.OnRoster()
    if not AI.DB().grpAuto or AI.armed then return end
    AI.armed = true
    local function go() AI.armed = false; pcall(AI.CheckAllHere) end
    if C_Timer and C_Timer.After then C_Timer.After(2, go) else go() end
end

-- ---------- 开关 ----------
function AI.Toggle(on)
    local d = AI.DB()
    if on == nil then on = not d.ai end
    local list, why = AI.List()
    if on and not list and not d.aiOpen then d.aiOpen = true end
    AI.Set("ai", on and true or false)
    if not on then R.Print(L("自动接密语进组：|cff999999已关|r", "Auto-invite: |cff999999OFF|r")); return false end
    if d.aiOpen then
        R.Print(string.format(L("自动接密语进组：|cff33ff99已开（不限名单）|r —— 任何人密你「%s」直接拉进团", "Auto-invite: |cff33ff99ON (open)|r (%s)"), table.concat(AI.Words(), " / ")))
    else
        R.Print(string.format(L("自动接密语进组：|cff33ff99已开|r —— 名单里的人密你「%s」就自动拉进团%s", "Auto-invite: |cff33ff99ON|r (keyword: %s)%s"), table.concat(AI.Words(), " / "),
            d.aiReply and string.format(L("；不在名单的回「%s」", "; others get \"%s\""), AI.Text("wait")) or L("；自动回复没开（设置里开）", "; auto-reply off")))
    end
    local g = R.GI()
    local jin = g and type(g.JinInv) == "table" and g.JinInv.DB and select(2, pcall(g.JinInv.DB))
    if type(jin) == "table" and jin.on then R.Print(L("|cffffd200GuildInsight 的「密口令进组」也开着：它会给所有密口令的人发邀请，建议关掉一个|r", "|cffffd200GuildInsight whisper-invite is also on; turn one off|r")) end
    return true
end

-- ---------- 名单对照页底部一行：开关 + 状态 + 调小队 + 到齐自动调（RaidScanUI.lua 调）----------
local function tipOn(b, title, lines)
    b:SetScript("OnEnter", function(self)
        if not GameTooltip then return end
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:AddLine(title, 1, 0.82, 0)
        for _, l in ipairs(type(lines) == "function" and lines() or lines) do GameTooltip:AddLine(l, 1, 1, 1, true) end
        GameTooltip:Show()
    end)
    b:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
end
AI.Tip = tipOn
function AI.Bar(p)
    if rawget(p, "aiBar") then return end
    local b = CreateFrame("Frame", nil, p)
    b:SetSize(650, 20); b:SetPoint("TOPLEFT", 0, -410)
    p.aiBar = b
    b.tog = R.TextButton(b, "", 124, 20); b.tog:SetPoint("LEFT", 0, 0)
    b.tog:SetScript("OnClick", function() AI.Toggle() end)
    tipOn(b.tog, L("自动接密语进组", "Auto-invite by whisper"), function() return {
        L("开着时：密口令直接拉进团（没组队先拉、有人进队自动转团队；/gi zu 随时开关）。", "Whisper keyword to auto-invite (/gi zu)."),
        L("口令：", "Keyword: ") .. table.concat(AI.Words(), " / ") .. L("　范围：", "  Scope: ") .. (AI.DB().aiOpen and L("不限名单", "Any") or L("仅名单", "List")),
        L("口令、回复文字、替补等在「设置」（团本组，搜「进组」）。", "More in Settings (Raids).") } end)
    b.open = R.TextButton(b, "", 66, 20); b.open:SetPoint("LEFT", b.tog, "RIGHT", 4, 0)
    b.open:SetScript("OnClick", function() AI.Set("aiOpen", not AI.DB().aiOpen) end)
    tipOn(b.open, L("进组范围", "Invite scope"), { L("不限名单：不用排团名单，任何人密口令（默认 zu）直接拉。仅名单：只拉当前排团名单里的人。", "Any: no roster needed. List: roster only.") })
    b.st = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    b.st:SetPoint("LEFT", 198, 0); b.st:SetWidth(250); b.st:SetJustifyH("LEFT")
    if b.st.SetWordWrap then b.st:SetWordWrap(false) end
    b.auto = R.TextButton(b, "", 120, 20); b.auto:SetPoint("RIGHT", 0, 0)
    b.auto:SetScript("OnClick", function() AI.Set("grpAuto", not AI.DB().grpAuto) end)
    tipOn(b.auto, L("全员到齐后自动调小队", "Auto-arrange when all here"), { L("名单里正式的人都进团了，自动按名单调一次小队（每份名单一次；战斗中等脱战）。要团长 / 助理。", "Once everyone listed is in the raid, arrange groups once (leader / assist).") })
    b.grp = R.TextButton(b, L("调小队…", "Groups…"), 70, 20); b.grp:SetPoint("RIGHT", b.auto, "LEFT", -6, 0)
    b.grp:SetScript("OnClick", function() if R.GR then R.GR.Open() end end)
    tipOn(b.grp, L("调小队", "Arrange groups"), { L("打开小队预览：按名单的建议小队，没写的自动排（坦克 1 队、近战集中 + 每队 1 个萨满、猎人同队、法系同队、治疗每队至少 1 个、名单外放最后）。可以点人 → 点别的队手动改，再点「执行调整」。", "Preview & apply subgroup layout.") })
end
function AI.BarRefresh(p)
    local b = rawget(p, "aiBar")
    if not b then return end
    local d = AI.DB()
    b.tog:SetText(L("密语进组：", "Auto-inv: ") .. (d.ai and L("|cff33ff99开|r", "|cff33ff99on|r") or L("|cff999999关|r", "|cff999999off|r")))
    b.open:SetText(d.aiOpen and L("|cff33ff99不限名单|r", "|cff33ff99Any|r") or L("|cff999999仅名单|r", "|cff999999List|r"))
    b.auto:SetText(L("到齐自动调：", "Auto-arrange: ") .. (d.grpAuto and L("|cff33ff99开|r", "|cff33ff99on|r") or L("|cff999999关|r", "|cff999999off|r")))
    local list, why = AI.List()
    local st, t = AI.stats, nil
    if d.aiOpen then
        t = string.format(L("不限名单 · 口令 %s · 已邀 %d", "Any · kw %s · invited %d"), table.concat(AI.Words(), "/"), st.inv)
        if d.ai and not J.CanLead() then t = t .. L(" · |cffff6060不是团长/助理|r", " · |cffff6060not lead|r") end
    elseif not list then t = why == "old" and L("|cffffd200名单过期，点「不限名单」直接用|r", "|cffffd200Stale; click Any|r") or L("|cff999999无名单，点「不限名单」直接用|r", "|cff999999No list; click Any|r")
    else
        t = string.format(L("口令 %s · 已邀 %d · 名单外 %d · 替补 %d", "kw %s · invited %d · not listed %d · subs %d"), table.concat(AI.Words(), "/"), st.inv, st.wait, st.bench)
        if d.ai and not J.CanLead() then t = t .. L(" · |cffff6060不是团长/助理|r", " · |cffff6060not lead|r") end
    end
    b.st:SetText(t)
end

-- ---------- 设置：追加进「团本」组（RaidCore.lua R.Init 调）----------
function AI.AppendSettings()
    local g = ns.SettingsGroup and ns.SettingsGroup("raid")
    if not (g and g.items) or g.aiOpts then return end
    g.aiOpts = true
    local items = ns._SettingsItems
    local function add(it) it.group = g; g.items[#g.items + 1] = it; if items then items[it.id] = it end end
    local function chk(id, k, ind, cn, en, kw)
        add({ type = "check", id = id, indent = ind, keys = kw, text = function() return L(cn, en) end,
            get = function() return AI.DB()[k] and true or false end, set = function(v) AI.Set(k, v and true or false) end })
    end
    chk("raid.ai", "ai", nil, "自动接密语进组（密口令直接拉；默认关；/gi zu 开关）", "Auto-invite by whisper keyword (/gi zu; off by default)", "自动 进组 邀请 密语 口令 名单 排团 拉人 zu invite")
    chk("raid.aiopen", "aiOpen", 18, "不限名单：不依赖排团名单，任何人密口令直接拉进组", "Open mode: invite anyone whispering the keyword", "进组 不限名单 直接 口令 zu")
    add({ type = "edit", id = "raid.aiwords", indent = 18, keys = "进组 口令 密语 zu keyword", w = 200,
        text = function() return L("进组口令：", "Keyword:") end,
        get = function() return AI.DB().aiWords end, set = function(v) AI.SetWords(v) end })
    chk("raid.aiany", "aiAny", 18, "名单里的人密任何话都拉（不用对口令）", "Listed players: any whisper counts", "进组 任何话 口令 名单 密语")
    chk("raid.aibench", "aiBench", 18, "替补也拉（默认不拉，回「请稍等」）", "Also invite subs (off: reply \"please wait\")", "进组 替补 候补 bench")
    chk("raid.aireply", "aiReply", 18, "自动回复：不在名单 / 替补回「请稍等」，团满回「团已满」（默认关；每人 1 分钟最多 1 条）", "Auto-reply to non-listed / subs / when full (off by default)", "进组 自动回复 请稍等 团已满 密语 回复")
    add({ type = "edit", id = "raid.aiwait", indent = 36, keys = "进组 请稍等 自动回复 文字", w = 240,
        text = function() return L("请稍等回复：", "Wait reply:") end,
        get = function() return AI.Text("wait") end, set = function(v) AI.SetText("wait", v) end })
    add({ type = "edit", id = "raid.aifull", indent = 36, keys = "进组 团已满 自动回复 文字", w = 240,
        text = function() return L("团满回复：", "Full reply:") end,
        get = function() return AI.Text("full") end, set = function(v) AI.SetText("full", v) end })
    chk("raid.grpauto", "grpAuto", nil, "名单全员到齐后自动调一次小队（要团长 / 助理；战斗中等脱战；默认关）", "Auto-arrange subgroups once everyone listed is in (off by default)", "调队 小队 分组 自动 到齐 subgroup")
    add({ type = "button", id = "raid.grpopen", indent = 18, w = 240, keys = "调队 小队 分组 预览 subgroup",
        text = function() return L("打开小队预览 / 一键调小队", "Open subgroup preview") end,
        click = function() if R.GR then R.GR.Open() end end })
end

function AI.Init()
    AI.DB()
    local fr = CreateFrame("Frame")
    AI.frame = fr
    API.regEvents(fr, { "CHAT_MSG_WHISPER", "CHAT_MSG_SYSTEM", "GROUP_ROSTER_UPDATE" })
    -- CHAT_MSG_WHISPER：msg, sender, lang, chan, target, flag(GM / AFK / DND) …
    fr:SetScript("OnEvent", function(_, e, msg, sender, _, _, _, flag)
        if e == "CHAT_MSG_WHISPER" then pcall(AI.OnWhisper, msg, sender, flag)
        elseif e == "CHAT_MSG_SYSTEM" then pcall(AI.OnSystem, msg)
        else pcall(AI.OnRoster) end
    end)
end
