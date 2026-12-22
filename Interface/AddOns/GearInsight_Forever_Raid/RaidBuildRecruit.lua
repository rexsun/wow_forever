-- 无限「团本」页签 · 开团按缺口喊话 & 私聊自动匹配进组（RB.Rec，12-18）
--   · 按当前 8 队模板实时缺口动态生成喊话词（不带插件名、不提装等，完全合规）
--   · 一键喊话：严格只在玩家点击按钮时发送（硬件事件，绝不定时自动刷屏）；默认勾选世界 / 大脚世界 / 寻求组队 / 公会
--   · 私聊自动进组：开关默认关，团长点「开始招人」开启；收到 CHAT_MSG_WHISPER 时用暴雪原生职业（GUID）+ 关键词识别职责，
--     对照 RB.NeedFit（扣减在途已邀人数防止拉爆同坑）符合即直接 API.invite + 自动转团 + 预记职责；
--     若 12.0 硬件锁拦截邀请，自动降级放入「待拉队列」供团长一键秒拉；绝不自动密陌生人骚扰
local _, ns = ...; ns = _G.GearInsightForever or ns
local L = function(cn, en) return ns.L(cn, en) end
local R = ns.Raid
local RB = R and R.RB
if not RB or RB.Rec then return end
local API = R.API
local S = ns.RaidScan

local Rec = {}
RB.Rec = Rec
Rec.SHOUT_CD = 45    -- 秒：防手滑连点刷屏提示
Rec.INV_CD = 15      -- 秒：同一人 15 秒内只邀一次
Rec.PEND_TTL = 60    -- 秒：已发出邀请在途占位 60 秒（防 5 个坦克同时密进来全拉进组）
Rec.LIST_INV_CD = 60 -- 秒：名单拉人同一人 60 秒内不重复邀请（防离线刷屏）
Rec.LIST_TICK = 30   -- 秒：侦测模式开启时每 30 秒请求一次公会名册（C_Timer.NewTicker，不建 OnUpdate）
Rec.pending = {}     -- [key] = { key, name, cls, kind, spec, at }
Rec.queue = {}       -- { { key, sender, cls, kind, spec, slot, at, fromList } } 12.0 硬件锁兜底待点队列
Rec.invCD = {}       -- [key] = clock
Rec.listInvCD = {}   -- [key] = clock（名单拉人冷却）
Rec.listPending = {} -- [key] = { key, name, alt, at, p }（名单邀请在途，用于系统消息换名重邀/防刷屏）
Rec.invited = 0
Rec.listInvited = 0
Rec.lastShout = 0
Rec.lastLeadNote = 0

local function clock() return (GetTime and GetTime()) or API.now() end
local function trim(s) return (tostring(s or ""):gsub("^[ \t\r\n]+", ""):gsub("[ \t\r\n]+$", "")) end
local function lowASCII(s) return (tostring(s or ""):gsub("[A-Z]", function(c) return c:lower() end)) end

-- 存档存进 RB.DB()：recOn（默认关）、listDetect（名单侦测自动组，默认关）、recNote（喊话备注）、recCh（频道勾选表）
function Rec.DB()
    local d = RB.DB()
    if type(d.recOn) ~= "boolean" then d.recOn = false end
    if type(d.listDetect) ~= "boolean" then d.listDetect = false end
    if type(d.recNote) ~= "string" then d.recNote = "" end
    if type(d.recCh) ~= "table" then d.recCh = {} end
    return d
end
function Rec.On() return Rec.DB().recOn and true or false end
function Rec.SetOn(v)
    Rec.DB().recOn = v and true or false
    if v then Rec.invited = 0 end
    if RB.UI and RB.UI.Refresh then pcall(RB.UI.Refresh) end
end
function Rec.ListDetectOn() return Rec.DB().listDetect and true or false end

-- ---------- 1. 按缺口动态生成喊话文案（绝不带插件名、绝不提装等）----------
local SHORT_CLS = { WARRIOR = "战", PALADIN = "骑", SHAMAN = "萨", HUNTER = "猎", ROGUE = "贼", MAGE = "法", WARLOCK = "术", PRIEST = "牧", DRUID = "德" }
local SHORT_KIND = { tank = "坦", heal = "治", melee = "近战", ranged = "远程", dps = "输出" }

function Rec.ShoutText()
    local tpl = RB.Template()
    local ppl = RB.People()
    local st = RB.Stats(tpl.slots, ppl)
    local title = trim(tpl.title or "")
    if title == "" then title = L("团本", "Raid") end
    if #st.miss == 0 then
        return nil, "full"
    end
    local parts = {}
    for _, m in ipairs(st.miss) do
        local sub = {}
        for _, c in ipairs(RB.CLASSES) do
            local n = m.cls[c]
            if n then sub[#sub + 1] = (SHORT_CLS[c] or S.ClsName(c)) .. (n > 1 and tostring(n) or "") end
        end
        local s = tostring(m.n) .. (SHORT_KIND[m.kind] or m.kind)
        if #sub > 0 and #sub <= 4 then s = s .. "(" .. table.concat(sub, "/") .. ")" end
        parts[#parts + 1] = s
    end
    local note = trim(Rec.DB().recNote)
    local msg = string.format("%s 缺%s", title, table.concat(parts, " "))
    if note ~= "" then msg = msg .. "，" .. note end
    msg = msg .. "，M我带职业专精"
    if #msg > 240 then msg = msg:sub(1, 240) end
    return msg
end

-- ---------- 2. 频道列表 & 一键手动喊话（硬件点击事件调用）----------
local DEF_CH_KEYS = { "大脚", "世界", "寻求组队", "組隊", "world", "lookingforgroup", "lfg" }
local function isDefaultCh(name)
    local lw = lowASCII(name)
    for _, k in ipairs(DEF_CH_KEYS) do if lw:find(k, 1, true) then return true end end
    return false
end

function Rec.Channels()
    local out = {}
    if GetChannelList then
        local t = { GetChannelList() }
        for i = 1, #t, 3 do
            local id, name = tonumber(t[i]), t[i + 1]
            if id and type(name) == "string" and name ~= "" then
                local ours = ns.Layer and ns.Layer.IsOurChannel and ns.Layer.IsOurChannel(name)
                if not ours then out[#out + 1] = { id = id, name = name, def = isDefaultCh(name) } end
            end
        end
    end
    if IsInGuild and select(2, pcall(IsInGuild)) then
        out[#out + 1] = { guild = true, name = L("公会", "Guild"), def = true }
    end
    return out
end

function Rec.ChanOn(name, def)
    local v = Rec.DB().recCh[name]
    if v == nil then return def and true or false end
    return v and true or false
end
function Rec.ToggleChan(name, def)
    Rec.DB().recCh[name] = not Rec.ChanOn(name, def)
end

-- 仅由玩家点击【一键喊话】按钮调用
function Rec.Shout()
    local text, why = Rec.ShoutText()
    if not text then
        R.Print(L("开团招人：当前模板坑位已满（或还没设置坑位），无需喊话", "Recruit: template is full or empty"))
        return false, why
    end
    local now = clock()
    local left = Rec.SHOUT_CD - (now - (Rec.lastShout or 0))
    if Rec.lastShout > 0 and left > 0 then
        R.Print(string.format(L("开团招人：距上次喊话还差 %d 秒（防刷屏）", "Recruit: wait %d s before shouting again"), math.ceil(left)))
        return false, "cd"
    end
    local send = (C_ChatInfo and C_ChatInfo.SendChatMessage) or SendChatMessage
    if not send then return false, "nosend" end
    local sent = 0
    for _, c in ipairs(Rec.Channels()) do
        if Rec.ChanOn(c.name, c.def) then
            local ok
            if c.guild then ok = pcall(send, text, "GUILD")
            else ok = pcall(send, text, "CHANNEL", nil, c.id) end
            if ok then sent = sent + 1 end
        end
    end
    if sent > 0 then
        Rec.lastShout = now
        R.Print(string.format(L("开团招人：已发往 %d 个频道：%s", "Recruit: shouted to %d channels: %s"), sent, text))
        return true, sent
    end
    R.Print(L("开团招人：未勾选任何可用频道，请点「频道 ▼」勾选", "Recruit: no channels selected"))
    return false, "nochan"
end

-- ---------- 3. 私聊解析（原生职业 GUID + 职责/专精关键词）----------
local PURE_KIND = { HUNTER = "ranged", MAGE = "ranged", WARLOCK = "ranged", ROGUE = "melee" }
local CLS_WORDS = {
    { "WARRIOR", { "防战", "狂暴战", "武器战", "战士", "战t", "战坦", "kbz", "fz", "warr" } },
    { "PALADIN", { "防骑", "奶骑", "惩戒骑", "圣骑", "骑士", "fq", "nq", "cjq", "pala" } },
    { "SHAMAN", { "奶萨", "增强萨", "元素萨", "萨满", "ns", "zqs", "yss", "sham" } },
    { "HUNTER", { "射击猎", "兽王猎", "生存猎", "猎人", "lr", "hunt" } },
    { "ROGUE", { "盗贼", "贼", "dz", "rogue" } },
    { "MAGE", { "冰法", "火法", "奥法", "法师", "fs", "mage" } },
    { "WARLOCK", { "术士", "ss", "lock" } },
    { "PRIEST", { "暗牧", "戒律牧", "神牧", "奶牧", "牧师", "am", "ms", "priest" } },
    { "DRUID", { "熊t", "熊德", "熊坦", "猫德", "奶德", "鸟德", "咕咕", "德鲁伊", "小德", "xd", "nd", "druid" } },
}
local function hasAny(s, list)
    for _, w in ipairs(list) do if s:find(w, 1, true) then return true end end
    return false
end

function Rec.ClassFromGUID(guid)
    if type(guid) ~= "string" or guid == "" then return nil end
    if C_PlayerInfo and C_PlayerInfo.GetClass and PlayerLocation and PlayerLocation.CreateFromGUID then
        local ok, loc = pcall(PlayerLocation.CreateFromGUID, PlayerLocation, guid)
        if ok and loc then
            local ok2, _, file = pcall(C_PlayerInfo.GetClass, loc)
            if ok2 and type(file) == "string" and file ~= "" then return file end
        end
    end
    if GetPlayerInfoByGUID then
        local ok, _, file = pcall(GetPlayerInfoByGUID, guid)
        if ok and type(file) == "string" and file ~= "" then return file end
    end
    return nil
end

-- 解析私聊：(msg, guid) → cls, kind, spec（只用原生职业与对方自报职责）
function Rec.ParseWhisper(msg, guid)
    local s = lowASCII(trim(msg):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""))
    if s == "" then return nil end
    local cls = Rec.ClassFromGUID(guid)
    if not cls then
        for _, row in ipairs(CLS_WORDS) do
            if hasAny(s, row[2]) then cls = row[1]; break end
        end
    end
    local kind, spec
    if hasAny(s, { "防战", "防护", "防骑", "熊t", "熊坦", "熊德", "主坦", "副坦", "坦克", "拉怪", "mt", "ot", "tank", "fz", "fq" }) then
        kind = "tank"
        if cls == "DRUID" then spec = "野性" elseif cls == "WARRIOR" or cls == "PALADIN" then spec = "防护" end
    elseif hasAny(s, { "治疗", "奶骑", "奶萨", "奶德", "奶牧", "神牧", "戒律", "神圣", "恢复", "奶", "nq", "ns", "nd", "heal" }) then
        kind = "heal"
        if hasAny(s, { "戒律" }) then spec = "戒律" elseif hasAny(s, { "恢复" }) then spec = "恢复" elseif hasAny(s, { "神圣", "神牧", "奶骑" }) then spec = "神圣" end
    elseif hasAny(s, { "暗牧", "元素", "鸟德", "咕咕", "平衡", "am", "yss", "远程", "ranged" }) then
        kind = "ranged"
        if hasAny(s, { "暗牧", "am" }) then spec = "暗影" elseif hasAny(s, { "元素", "yss" }) then spec = "元素" elseif hasAny(s, { "鸟", "咕咕", "平衡" }) then spec = "平衡" end
    elseif hasAny(s, { "惩戒", "狂暴", "武器", "增强", "猫德", "近战", "cjq", "kbz", "zqs", "melee" }) then
        kind = "melee"
        if hasAny(s, { "惩戒", "cjq" }) then spec = "惩戒" elseif hasAny(s, { "增强", "zqs" }) then spec = "增强" elseif hasAny(s, { "猫" }) then spec = "野性" end
    end
    if not kind and cls and PURE_KIND[cls] then kind = PURE_KIND[cls] end
    return cls, kind, spec
end

-- ---------- 4. 在途占位 + 自动邀请 / 12.0 硬件锁待拉队列 ----------
local function prunePending()
    local now = clock()
    local inTeam = {}
    for _, p in ipairs(RB.People()) do if p.key then inTeam[p.key] = true end end
    local extra = {}
    for k, x in pairs(Rec.pending) do
        if inTeam[k] or now - x.at > Rec.PEND_TTL then Rec.pending[k] = nil
        else extra[#extra + 1] = x end
    end
    return extra, inTeam
end

local function canInvite()
    if not API.inGroup() then return true end
    if API.isLeader() then return true end
    if API.inRaid() and UnitIsGroupAssistant and select(2, pcall(UnitIsGroupAssistant, "player")) then return true end
    return false
end

function Rec.DoInvite(sender, cls, kind, spec, slotIdx)
    local key = S.Key(sender)
    if not canInvite() then
        R.Print(string.format(L("开团招人：%s 符合缺口，但你不是团长/助理无法邀请", "Recruit: %s fits but you lack invite permission"), sender))
        return false, "notlead"
    end
    -- 预记他的职责，进团瞬间自动对坑位
    if kind then RB.SetOverride(key, kind) end
    if API.inGroup() and not API.inRaid() and API.isLeader() then
        API.convertToRaid()
    elseif not API.inGroup() then
        R.pendingRaid = true
    end
    local ok = pcall(API.invite, sender)
    if ok then
        Rec.invCD[key] = clock()
        Rec.pending[key] = { key = key, name = sender, cls = cls, kind = kind, spec = spec, at = clock() }
        Rec.invited = (Rec.invited or 0) + 1
        R.Print(string.format(L("开团招人：已邀请 %s（%s · 坑位 #%d）", "Recruit: invited %s (%s · slot #%d)"), sender, cls and S.ClsName(cls) or "?", slotIdx or 0))
        -- 若邀完之后所有缺口已满，提示团长
        if not Rec.ShoutText() then
            R.Print(L("开团招人：模板缺口已全部邀满，可停止招人！", "Recruit: all template slots filled!"))
        end
        if RB.UI and RB.UI.Refresh then pcall(RB.UI.Refresh) end
        return true
    end
    -- 12.0 若因硬件事件保护拦截无点击邀请，放进「待拉队列」供团长点按钮秒拉
    for _, q in ipairs(Rec.queue) do if q.key == key then return false, "queued" end end
    Rec.queue[#Rec.queue + 1] = { key = key, sender = sender, cls = cls, kind = kind, spec = spec, slot = slotIdx, at = clock() }
    R.Print(string.format(L("开团招人：%s 符合缺口（请点「待拉 %d」按钮一键邀请）", "Recruit: %s fits - click Quick Invite (%d)"), sender, #Rec.queue))
    if RB.UI and RB.UI.Refresh then pcall(RB.UI.Refresh) end
    return false, "queued"
end

function Rec.InviteNext()
    local q = table.remove(Rec.queue, 1)
    if not q then return false end
    if q.fromList then
        return Rec.InviteListOne(q.sender, q.key, q.p)
    end
    return Rec.DoInvite(q.sender, q.cls, q.kind, q.spec, q.slot)
end

-- ---------- 5. 按排团名单一键组人 & 侦测在线自动组人开关（12-20）----------
local function rosterMod() return ns.RaidScanRoster end

local function groupRoom()
    local n = 0
    if GetNumGroupMembers then
        local ok, v = pcall(GetNumGroupMembers)
        if ok and tonumber(v) then n = tonumber(v) end
    end
    if API.inRaid() then return math.max(0, 40 - n) end
    if API.inGroup() then return math.max(0, 5 - math.max(1, n)) end
    return 4
end

local function altName(n)
    if type(n) ~= "string" or n == "" then return nil end
    if n:find("-", 1, true) then return R.Short(n) end
    local fn = GetNormalizedRealmName or GetRealmName
    if fn then
        local ok, r = pcall(fn)
        if ok and type(r) == "string" and r ~= "" then return n .. "-" .. r end
    end
    return nil
end

local function pruneListPending(cmp)
    local now = clock()
    local inTeam = {}
    if cmp and type(cmp.rows) == "table" then
        for _, row in ipairs(cmp.rows) do
            if row.st == "group" then inTeam[row.key] = true end
        end
    end
    for k, x in pairs(Rec.listPending) do
        if inTeam[k] or now - (x.at or 0) > Rec.LIST_INV_CD then
            Rec.listPending[k] = nil
        end
    end
end

function Rec.ListSummary()
    local J = rosterMod()
    local list = J and select(2, pcall(J.Current)) or nil
    if type(list) ~= "table" or type(list.ppl) ~= "table" or #list.ppl == 0 then
        return { hasList = false, total = 0, main = 0, inGroup = 0, online = 0, ready = 0, offline = 0, unknown = 0, readyNames = {}, unknownNames = {}, offlineNames = {} }
    end
    local cmp = J.Compare(list)
    pruneListPending(cmp)
    local now = clock()
    local ready, readyNames, unknownNames, offlineNames = 0, {}, {}, {}
    local mainOnline, mainOffline, mainUnknown, mainInGroup, mainTotal = 0, 0, 0, 0, 0
    for _, row in ipairs(cmp.rows) do
        if row.p.st ~= "bench" and row.p.state ~= "r" then
            mainTotal = mainTotal + 1
            if row.st == "group" then
                mainInGroup = mainInGroup + 1
            elseif row.st == "online" then
                mainOnline = mainOnline + 1
                if not row.me then
                    local onCD = (Rec.listInvCD[row.key] and now - Rec.listInvCD[row.key] < Rec.LIST_INV_CD) or Rec.listPending[row.key] ~= nil
                    if not onCD then ready = ready + 1 end
                    readyNames[#readyNames + 1] = row.p.n .. (onCD and L("(已邀)", "(inv)") or "")
                end
            elseif row.st == "offline" then
                mainOffline = mainOffline + 1
                offlineNames[#offlineNames + 1] = row.p.n
            else
                mainUnknown = mainUnknown + 1
                unknownNames[#unknownNames + 1] = row.p.n
            end
        end
    end
    return {
        hasList = true, list = list, cmp = cmp,
        title = list.title or L("排团名单", "Roster"),
        total = #cmp.rows, main = mainTotal, inGroup = mainInGroup,
        online = mainOnline, ready = ready, offline = mainOffline, unknown = mainUnknown,
        noShow = #(cmp.noShow or {}),
        readyNames = readyNames, unknownNames = unknownNames, offlineNames = offlineNames,
    }
end

function Rec.InviteListOne(targetName, key, p)
    key = key or S.Key(targetName)
    if not canInvite() then return false, "notlead" end
    if API.inGroup() and not API.inRaid() and API.isLeader() and groupRoom() <= 0 then
        API.convertToRaid()
    elseif not API.inGroup() then
        R.pendingRaid = true
    end
    local now = clock()
    local ok = pcall(API.invite, targetName)
    if ok then
        Rec.listInvCD[key] = now
        Rec.listPending[key] = { key = key, name = targetName, alt = altName(targetName), at = now, p = p }
        local J = rosterMod()
        if J and J.DB then J.DB().invited[key] = API.now() end
        Rec.listInvited = (Rec.listInvited or 0) + 1
        return true, "invited"
    end
    -- 12.0 硬件事件保护拦截后台邀请 → 兜底放进「待拉队列」供团长一键点击拉人
    for _, q in ipairs(Rec.queue) do if q.key == key then return false, "queued" end end
    Rec.queue[#Rec.queue + 1] = { key = key, sender = targetName, p = p, fromList = true, at = now }
    return false, "queued"
end

-- 核心扫描并邀请名单成员：manual=true 为团长手动点击「名单一键组」，manual=false 为「侦测模式」自动触发（关闭时绝不执行）
function Rec.ListSweep(opts)
    opts = opts or {}
    local manual = opts.manual and true or false
    local includeUnknown = manual and opts.includeUnknown and true or false
    local res = { sent = 0, queued = 0, left = 0, names = {} }
    if not manual and not Rec.ListDetectOn() then res.why = "off"; return res end
    local J = rosterMod()
    local list = J and select(2, pcall(J.Current)) or nil
    if type(list) ~= "table" or type(list.ppl) ~= "table" or #list.ppl == 0 then
        res.why = "nolist"
        return res
    end
    local cmp = J.Compare(list)
    pruneListPending(cmp)
    res.inGroup, res.online, res.offline, res.unknown = cmp.inGroup or 0, cmp.online or 0, cmp.offline or 0, cmp.unknown or 0
    res.noShow = #(cmp.noShow or {})
    if not manual and Rec.ListDetectOn() and #cmp.rows > 0 and res.noShow == 0 and res.inGroup > 0 then
        Rec.SetListDetect(false)
        R.Print(L("名单侦测：名单正式团员已全部到齐，已自动关闭侦测模式", "Roster detect: all formal members are in raid, auto-stopped"))
        res.why = "allin"
        return res
    end
    if not canInvite() then
        res.why = "notlead"
        local now = clock()
        if manual or (now - (Rec.lastLeadNote or 0) >= 30) then
            Rec.lastLeadNote = now
            R.Print(L("名单组人：你不是团长 / 助理，无法邀请", "Roster invite: you are not leader / assist"))
        end
        return res
    end
    local now = clock()
    local targets = {}
    for _, row in ipairs(cmp.rows) do
        if not row.me and row.p.st ~= "bench" and row.p.state ~= "r" and row.st ~= "group" then
            local okSt = (row.st == "online") or (includeUnknown and row.st == "unknown")
            local onCD = (Rec.listInvCD[row.key] and now - Rec.listInvCD[row.key] < Rec.LIST_INV_CD) or Rec.listPending[row.key] ~= nil
            if okSt and not onCD then
                targets[#targets + 1] = row
            end
        end
    end
    if #targets == 0 then
        res.why = "none"
        return res
    end
    local cap = groupRoom()
    if API.inGroup() and not API.inRaid() and API.isLeader() and #targets > cap then
        API.convertToRaid()
        res.converted = true
        cap = math.max(cap, 40 - ((GetNumGroupMembers and tonumber((select(2, pcall(GetNumGroupMembers))))) or 1))
    elseif not API.inGroup() and #targets > cap then
        R.pendingRaid = true
    end
    local nTry = math.min(cap, #targets)
    for i = 1, nTry do
        local row = targets[i]
        local nm = row.name or row.p.n
        local ok, st = Rec.InviteListOne(nm, row.key, row.p)
        if ok then
            res.sent = res.sent + 1
            res.names[#res.names + 1] = R.Short(nm)
        elseif st == "queued" then
            res.queued = res.queued + 1
        end
    end
    res.left = math.max(0, #targets - nTry)
    if res.sent > 0 then
        local tail = res.left > 0 and string.format(L("（待转团后补拉 %d 人）", " (%d waiting for raid convert)"), res.left) or ""
        R.Print(string.format(L("%s：已邀请 %d 人（%s）%s", "%s: invited %d (%s)%s"),
            manual and L("名单组人", "Roster invite") or L("名单侦测", "Roster detect"),
            res.sent, table.concat(res.names, "、"), tail))
    elseif res.queued > 0 then
        R.Print(string.format(L("名单侦测：%d 位名单成员在线（12.0 硬件保护已转入「待拉 %d」按钮，点一下即可拉人）", "Roster detect: %d online (queued in Quick Invite %d)"),
            res.queued, #Rec.queue))
    end
    if RB.UI and RB.UI.Refresh then pcall(RB.UI.Refresh) end
    return res
end

-- 手动点击「名单一键组」：左键只拉确认在线；右键(includeUnknown=true)对未知非公会非好友试拉一次（60秒冷却不刷屏）
function Rec.InviteListNow(includeUnknown)
    if not API.inCombat() then pcall(API.requestRoster) end
    local res = Rec.ListSweep({ manual = true, includeUnknown = includeUnknown and true or false, reason = "click" })
    if res.why == "nolist" then
        R.Print(L("名单组人：当前没有导入名单（可在下方输入框直接粘贴 GIRP2/人名导入，或在「团队扫描 → 名单对照」导入）", "Roster invite: no roster imported yet"))
    elseif res.why == "none" then
        local sm = Rec.ListSummary()
        if sm.hasList then
            if sm.noShow == 0 and sm.inGroup > 0 then
                R.Print(L("名单组人：名单里的正式团员已经全部在团里了", "Roster invite: all formal members are already in the raid"))
            elseif sm.unknown > 0 and not includeUnknown then
                R.Print(string.format(L("名单组人：当前无可拉的在线成员（已在团 %d · 在线冷却/已邀 %d · 离线 %d · 未知 %d 人非公会非好友，可右键本按钮试拉一次或开「侦测组人」等他们密你）",
                    "Roster invite: 0 ready online (%d in raid, %d offline, %d unknown; right-click to try unknown once)"),
                    sm.inGroup, math.max(0, sm.online - sm.ready), sm.offline, sm.unknown))
            else
                R.Print(string.format(L("名单组人：当前无可拉成员（已在团 %d · 离线 %d · 未知 %d，刚邀过的 60 秒内不重复拉）",
                    "Roster invite: none ready (%d in raid, %d offline, %d unknown; 60s cooldown)"),
                    sm.inGroup, sm.offline, sm.unknown))
            end
        end
    end
    if RB.UI and RB.UI.Refresh then pcall(RB.UI.Refresh) end
    return res
end

-- 侦测模式总开关：默认关；打开立刻侦测在线并自动组人；关闭立刻停止一切自动侦测与自动组人
function Rec.SetListDetect(v)
    local on = v and true or false
    Rec.DB().listDetect = on
    if on then
        Rec.listInvited = 0
        if not API.inCombat() then pcall(API.requestRoster) end
        local sm = Rec.ListSummary()
        if not sm.hasList then
            R.Print(L("名单侦测：|cff33ff99已开启|r（当前未导入名单，粘贴导入名单后会自动侦测在线并拉进组）", "Roster detect: ON (no roster yet)"))
        else
            R.Print(string.format(L("名单侦测：|cff33ff99已开启|r「%s」（在团 %d/%d · 在线 %d · 离线 %d · 未知 %d；监听上线与名单密语自动拉进团）",
                "Roster detect: ON (%s: %d/%d in raid, %d online, %d offline, %d unknown)"),
                sm.title, sm.inGroup, sm.main, sm.online, sm.offline, sm.unknown))
            Rec.ListSweep({ manual = false, reason = "toggle" })
        end
    else
        Rec.listPending = {}
        for i = #Rec.queue, 1, -1 do
            if Rec.queue[i] and Rec.queue[i].fromList then table.remove(Rec.queue, i) end
        end
        R.Print(L("名单侦测：|cff999999已关闭|r（已停止自动侦测与自动组人）", "Roster detect: OFF (auto-invite stopped)"))
    end
    if RB.UI and RB.UI.Refresh then pcall(RB.UI.Refresh) end
    return on
end

-- 在开团页输入框直接粘贴排团名单（GIRP2 / GIRP1 / 多行或逗号人名）
function Rec.ImportRoster(text)
    local J = rosterMod()
    if not (J and J.Import) then return nil end
    local p = J.Import(text)
    if not p then return nil end
    local sm = Rec.ListSummary()
    R.Print(string.format(L("开团名单已导入：%s（共 %d 人，确认在线 %d · 离线 %d · 未知 %d）",
        "Roster imported: %s (%d total, %d online, %d offline, %d unknown)"),
        sm.title, sm.total, sm.online, sm.offline, sm.unknown))
    if Rec.ListDetectOn() then
        Rec.ListSweep({ manual = false, reason = "import" })
    end
    if RB.UI and RB.UI.Refresh then pcall(RB.UI.Refresh) end
    return p
end

-- 侦测模式开启时，收到名单内成员密语（特别是既不同公会也不是好友的「未知」成员）自动拉进团，绝不自动回复陌生人
function Rec.OnListWhisper(msg, sender)
    if not Rec.ListDetectOn() then return false, "off" end
    if type(sender) ~= "string" or sender == "" then return false, "nosender" end
    if issecretvalue and (issecretvalue(sender) or issecretvalue(msg)) then return false, "secret" end
    local J = rosterMod()
    local list = J and select(2, pcall(J.Current)) or nil
    if type(list) ~= "table" or type(list.ppl) ~= "table" or #list.ppl == 0 then return false, "nolist" end
    local full, first = {}, {}
    for _, p in ipairs(list.ppl) do
        if type(p) == "table" and type(p.n) == "string" and p.n ~= "" then
            full[S.Key(p.n)] = p
            local fk = S.Key(S.First(p.n))
            first[fk] = first[fk] == nil and p or false
        end
    end
    local key = S.Key(sender)
    local p = full[key]
    if not p and not R.Short(sender):find(" ", 1, true) then p = first[key] or nil end
    if not p or p.st == "bench" or p.state == "r" then return false, "notlisted" end
    local cmp = J.Compare(list)
    for _, row in ipairs(cmp.rows) do
        if row.key == S.Key(p.n) and row.st == "group" then return false, "inteam" end
    end
    local pKey = S.Key(p.n)
    local now = clock()
    if Rec.listInvCD[pKey] and now - Rec.listInvCD[pKey] < Rec.LIST_INV_CD then return false, "cd" end
    local ok, st = Rec.InviteListOne(sender, pKey, p)
    if ok then
        R.Print(string.format(L("名单侦测：收到名单成员 %s 密语，已自动邀请", "Roster detect: whispered by listed %s, invited"), R.Short(sender)))
        if RB.UI and RB.UI.Refresh then pcall(RB.UI.Refresh) end
        return true, "invited"
    end
    if st == "queued" then
        R.Print(string.format(L("名单侦测：名单成员 %s 密语求组（请点「待拉 %d」一键邀请）", "Roster detect: listed %s whispered - click Quick Invite (%d)"), R.Short(sender), #Rec.queue))
        if RB.UI and RB.UI.Refresh then pcall(RB.UI.Refresh) end
        return true, "queued"
    end
    return false, st
end

-- 系统消息守卫：名单邀请若返回「未找到名为 X 的在线玩家」，仅换一次写法重试，绝不循环刷屏（防 GI-490）
function Rec.OnSystemMsg(msg)
    if type(msg) ~= "string" or (issecretvalue and issecretvalue(msg)) or not next(Rec.listPending) then return false end
    local busy = (R.AI and R.AI.Busy and R.AI.Busy(msg)) or msg:match("^(.-)已经加入了别的队伍") or msg:match("^(.-) is already in a group")
    if busy and busy ~= "" then
        local k = S.Key(busy)
        for kk, x in pairs(Rec.listPending) do
            if kk == k or S.Key(x.name) == k or S.Key(S.First(x.name)) == k then
                Rec.listPending[kk] = nil
                R.Print(string.format(L("名单组人：%s 还在别的队伍里，请让他退队后再邀", "Roster invite: %s is already in another group"), R.Short(x.name)))
                return true
            end
        end
        return false
    end
    local who = (R.AI and R.AI.NotFound and R.AI.NotFound(msg)) or nil
    if type(who) ~= "string" or who == "" then
        who = msg:match("未找到名为“([^”]+)”") or msg:match('未找到名为"([^"]+)"') or msg:match("No player named '([^']+)'") or who
    end
    if not who and msg:find("未找到名为", 1, true) then who = true end
    if not who then return false end
    local now, hit, cnt = clock(), nil, 0
    for kk, x in pairs(Rec.listPending) do
        if now - (x.at or 0) > 10 then Rec.listPending[kk] = nil
        else
            cnt = cnt + 1
            if type(who) == "string" and (kk == S.Key(who) or S.Key(x.name) == S.Key(who)) then hit = kk end
        end
    end
    if not hit and cnt == 1 then hit = next(Rec.listPending) end
    local x = hit and Rec.listPending[hit]
    if not x then return false end
    Rec.listPending[hit] = nil
    if x.alt then
        local a = x.alt
        x.alt, x.at, x.name = nil, now, a
        Rec.listPending[hit] = x
        pcall(API.invite, a)
        return true
    end
    Rec.listInvCD[hit] = now
    R.Print(string.format(L("名单组人：%s 未在线或未找到（60 秒内不再重试）", "Roster invite: %s not found/online (60s cooldown)"), R.Short(x.name)))
    return true
end

-- 私聊入口：只筛选符合缺口的，绝不自动回复陌生人
function Rec.OnWhisper(msg, sender, guid)
    if not Rec.On() then return false, "off" end
    if type(sender) ~= "string" or sender == "" then return false, "nosender" end
    local key = S.Key(sender)
    local now = clock()
    if Rec.invCD[key] and now - Rec.invCD[key] < Rec.INV_CD then return false, "cd" end
    local extra, inTeam = prunePending()
    if inTeam[key] then return false, "inteam" end
    local cls, kind, spec = Rec.ParseWhisper(msg, guid)
    if not (cls or kind) then return false, "nomatch" end
    -- 混合职业没写明职责时，只在明确写出「111/zu/进组/带/申请」且该职业有任意缺口时才尝试匹配
    if not kind and cls then
        local lw = lowASCII(trim(msg))
        if not hasAny(lw, { "111", "11", "zu", "组", "进团", "进组", "申请", "报", "来" }) then return false, "norole" end
        local bestF, bestI, bestK = 0, nil, nil
        for _, tryK in ipairs(RB.KINDS) do
            local f, idx = RB.NeedFit(cls, tryK, nil, extra)
            if f > bestF then bestF, bestI, bestK = f, idx, tryK end
        end
        if bestF > 0 then return Rec.DoInvite(sender, cls, bestK, nil, bestI) end
        R.Print(string.format(L("开团招人：忽略 %s（%s 缺口已满）", "Recruit: skipped %s (%s full)"), sender, S.ClsName(cls)))
        return false, "full"
    end
    local f, slotIdx = RB.NeedFit(cls, kind, spec, extra)
    if f > 0 then
        return Rec.DoInvite(sender, cls, kind, spec, slotIdx)
    end
    R.Print(string.format(L("开团招人：忽略 %s（%s 不在当前缺口内）", "Recruit: skipped %s (not needed)"), sender, cls and S.ClsName(cls) or kind))
    return false, "full"
end

-- 事件框（只监听私聊、队伍更新、公会/好友上线、系统消息，不建 OnUpdate）
local rf = CreateFrame("Frame")
Rec.frame = rf
API.regEvents(rf, { "CHAT_MSG_WHISPER", "GROUP_ROSTER_UPDATE", "GUILD_ROSTER_UPDATE", "FRIENDLIST_UPDATE", "CHAT_MSG_SYSTEM" })
rf:SetScript("OnEvent", function(_, e, a1, a2, _, _, _, _, _, _, _, _, _, a12)
    if e == "CHAT_MSG_WHISPER" then
        local ok, handled = pcall(Rec.OnListWhisper, a1, a2)
        if not (ok and handled) then
            pcall(Rec.OnWhisper, a1, a2, a12)
        end
    elseif e == "GUILD_ROSTER_UPDATE" or e == "FRIENDLIST_UPDATE" then
        if Rec.ListDetectOn() then
            pcall(Rec.ListSweep, { manual = false, reason = e })
        elseif RB.UI and RB.UI.IsShown and RB.UI.IsShown() then
            RB.RefreshSoon()
        end
    elseif e == "CHAT_MSG_SYSTEM" then
        pcall(Rec.OnSystemMsg, a1)
    elseif e == "GROUP_ROSTER_UPDATE" then
        prunePending()
        if R.pendingRaid and API.inGroup() and not API.inRaid() and API.isLeader() and not API.inCombat() then
            R.pendingRaid = false
            API.convertToRaid()
        end
        if Rec.ListDetectOn() then
            if C_Timer and C_Timer.After then
                C_Timer.After(0.4, function()
                    if Rec.ListDetectOn() then pcall(Rec.ListSweep, { manual = false, reason = "roster" }) end
                end)
            else
                pcall(Rec.ListSweep, { manual = false, reason = "roster" })
            end
        end
        if Rec.On() and not Rec.ShoutText() then
            Rec.SetOn(false)
            R.Print(L("开团招人：模板坑位已全部就位，已自动停止招人", "Recruit: all slots filled, auto-stopped"))
        end
    end
end)

-- 侦测模式开启时每 30 秒刷新一次公会名册（关闭时零操作，不建 OnUpdate）
if C_Timer and C_Timer.NewTicker then
    Rec.listTicker = C_Timer.NewTicker(Rec.LIST_TICK, function()
        if Rec.ListDetectOn() and not API.inCombat() then
            pcall(API.requestRoster)
        end
    end)
end

-- 12-21 BOSS 一键切队：显式点击「通知双修」后私聊带 @双修 或 :任务 的团员（默认不自动发）
function Rec.WhisperBossSpecs(name)
    name = name or RB.activeBoss
    local e = RB.BossGroup and RB.BossGroup(name)
    if not e or not (e.spec or e.note) then
        R.Print(L("当前 BOSS 没有设置双修或个人任务提醒", "No dual-spec or note entries for this boss"))
        return 0
    end
    local units = API.inRaid() and S.Units() or {}
    local used, sent = {}, 0
    for g = 1, 5 do
        for _, nm in ipairs(e.g[g] or {}) do
            local sp = e.spec and e.spec[nm]
            local nt = e.note and e.note[nm]
            if sp or nt then
                local m = RB._MatchUnit and RB._MatchUnit(nm, units, used)
                local target = m and m.name or nm
                if m then used[m.key] = true end
                local msg = string.format(L("打 %s", "For %s"), name)
                if sp then msg = msg .. string.format(L("，请切【%s】", ", switch to [%s]"), sp) end
                if nt then msg = msg .. " · " .. nt end
                if SendChatMessage then pcall(SendChatMessage, msg, "WHISPER", nil, target) end
                sent = sent + 1
            end
        end
    end
    R.Print(string.format(L("【%s】已私聊通知 %d 位团员（双修/任务）", "[%s] whispered %d member(s)"), name, sent))
    return sent
end
