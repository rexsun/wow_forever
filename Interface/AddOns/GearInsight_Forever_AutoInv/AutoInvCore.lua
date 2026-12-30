-- 12-30 通用「密语自动组队」核心引擎（GearInsight_Forever_AutoInv，按需加载，登录 0 内存增长）
--   三大核心能力（本文件负责 1 + 3 团本联动接口；AutoInvRadar.lua 负责 2 求组关键词雷达；AutoInvUI.lua 负责统一面板与迷你悬浮条）：
--   · 4 种组队模式：party5（5人小队不转团）/ party10（10人本自动转团）/ raid20（20人团本自动转团）/ raid40（40人团/世界Boss自动转团）
--   · 4 种权限范围：all（所有人）/ guild（仅公会）/ friend（仅好友含战网）/ roster（排团名单联动 ns.RaidScanRoster）
--   · 口令匹配：默认「1, zu, 进组, 组, inv」，全半角/大小写/颜色码容错，支持「精确口令」或「包含口令」
--   · 职责缺口防拉爆（可选）：设定 T / N / D 目标数，自动扣减队内已有 + 60 秒在途已邀名额；GUID 原生职业 + 专精词识别
--   · 无限服专属防坑：
--       ①「名 姓-服务器」找不到自动换写法重邀（CHAT_MSG_SYSTEM 5 秒窗口）
--       ②「已在别的队伍」自动清 10 秒冷却并提醒队长，自动回复开着才温和回一句（默认关，绝不带插件名）
--       ③ 12.0 硬件事件保护拦截后台邀请 → 自动降级入「待拉队列」，悬浮条/面板一键秒拉
--       ④ 合规限流：同人 10 秒 CD、全局 ≤30 次/分；自动回复默认关、剥离插件名、同人 60 秒 CD、全局 ≤10 条/分
--   ⛔ 不建 OnUpdate、不碰暴雪聊天框、不注册 CLEU、全面过滤 issecretvalue
local _, ns = ...; ns = _G.GearInsightForever or ns
if ns.AutoInv then return end

local L = function(cn, en) return ns.L and ns.L(cn, en) or cn end
local CL = function(cn, en) return ns.ChatL and ns.ChatL(cn, en) or cn end

local AI = {
    DEF_WORDS = "1, zu, 进组, 组, inv",
    INV_CD = 10,
    INV_MIN = 30,
    REPLY_CD = 60,
    REPLY_MIN = 10,
    NOTE_CD = 20,
    PEND_TTL = 60,
    WAIT_SYS = 5,
    MAX_BYTES = 255,
    MAX_LOG = 24,
    stats = { inv = 0, queued = 0, full = 0, blocked = 0, busy = 0, replied = 0 },
    pendSys = {},     -- [key] = { tried = {...}, alt, at, role, cls }
    inFlight = {},    -- [key] = { at, role, cls } 60s 在途占位，防拉爆同职责
    queue = {},       -- { { key, sender, short, cls, role, spec, msg, at } } 12.0 硬件锁兜底队列
    log = {},         -- 最近 24 条处理记录
    ignore = {},      -- 本次登录拒绝/黑名单 key
}
ns.AutoInv = AI

-- 模式定义：上限 + 是否自动转团
AI.MODES = {
    { key = "party5",  cap = 5,  raid = false, zh = "5人本",   en = "5-man",   descZh = "满5人自动停拉，绝不转团队", descEn = "Stops at 5, never converts to raid" },
    { key = "party10", cap = 10, raid = true,  zh = "10人本",  en = "10-man",  descZh = "黑上等10人本，自动转团、满10人停拉", descEn = "10-man (UBRS), auto-raid, stops at 10" },
    { key = "raid20",  cap = 20, raid = true,  zh = "20人团",  en = "20-raid", descZh = "海山/深穴等20人团，自动转团、满20人停拉", descEn = "20-man raid, auto-raid, stops at 20" },
    { key = "raid40",  cap = 40, raid = true,  zh = "40人/野外", en = "40/World", descZh = "40人团/世界Boss/集合，自动转团", descEn = "40-man / World boss, auto-raid" },
}
AI.MODE_MAP = {}
for _, m in ipairs(AI.MODES) do AI.MODE_MAP[m.key] = m end

AI.SCOPES = {
    { key = "all",    zh = "所有人",   en = "Everyone" },
    { key = "guild",  zh = "仅公会",   en = "Guild only" },
    { key = "friend", zh = "仅好友",   en = "Friends only" },
    { key = "roster", zh = "排团名单", en = "Raid roster" },
}
AI.SCOPE_MAP = {}
for _, s in ipairs(AI.SCOPES) do AI.SCOPE_MAP[s.key] = s end

local DEF = {
    on = false,
    mode = "party5",
    scope = "all",
    words = "1, zu, 进组, 组, inv",
    contains = false,       -- false = 整句等于口令（防误触发）；true = 句子包含口令或报职业职责即拉
    roleFilter = false,     -- 按 T/N/D 缺口过滤（默认关 = 只要对口令且未满就拉）
    needT = 1,
    needH = 1,
    needD = 3,
    autoStop = true,        -- 满员自动关闭拉人开关
    reply = false,          -- 自动回复（默认关，严守合规）
    replyFull = "",
    replyScope = "",
    replyRole = "",
    bar = false,            -- 桌面迷你悬浮条
    barPos = nil,
}
AI.DEFAULTS = DEF

local function clean(v)
    if v == nil or (ns.Secret and ns.Secret(v)) or (issecretvalue and issecretvalue(v)) then return nil end
    return v
end
local function call(f, ...)
    if type(f) ~= "function" then return nil end
    local ok, a, b, c, d, e = pcall(f, ...)
    if not ok then return nil end
    return a, b, c, d, e
end
local function clock() return (GetTime and GetTime()) or (time and time()) or 0 end
local function trim(s) return (tostring(s or ""):gsub("^[ \t\r\n]+", ""):gsub("[ \t\r\n]+$", "")) end
local function lowASCII(s) return (tostring(s or ""):gsub("[A-Z]", function(c) return string.char(c:byte() + 32) end)) end
local function shortName(s) return type(s) == "string" and (s:gsub("%-[^%-]*$", "")) or "" end
local function nameKey(s) return lowASCII(shortName(trim(s)):gsub("[ \t\r\n]+", "")) end
AI._clean, AI._clock, AI._trim, AI._low, AI.Short, AI.Key = clean, clock, trim, lowASCII, shortName, nameKey

function AI.DB()
    local root = ns.db
    if type(root) ~= "table" then root = {}; ns.db = root end
    if type(root.autoInv) ~= "table" then root.autoInv = {} end
    local d = root.autoInv
    for k, v in pairs(DEF) do
        if d[k] == nil then d[k] = v end
    end
    return d
end

function AI.ModeInfo(key) return AI.MODE_MAP[key or AI.DB().mode] or AI.MODES[1] end
function AI.ScopeInfo(key) return AI.SCOPE_MAP[key or AI.DB().scope] or AI.SCOPES[1] end

function AI.Print(msg)
    if ns.Print then ns.Print(msg)
    elseif DEFAULT_CHAT_FRAME and DEFAULT_CHAT_FRAME.AddMessage then DEFAULT_CHAT_FRAME:AddMessage("|cff33ff99GearInsight|r " .. tostring(msg)) end
end

-- ---------- 全半角 / 口令 / 合规清洗 ----------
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
    return lowASCII(trim(s))
end
local function seps(s)
    s = tostring(s or "")
    for _, x in ipairs({ "，", "、", "；" }) do s = s:gsub(x, ",") end
    return (s:gsub("[; \t\r\n]+", ","))
end
function AI.Words()
    local out, seen = {}, {}
    for w in seps(AI.DB().words):gmatch("[^,]+") do
        local n = AI.Norm(w)
        if n ~= "" and not seen[n] then seen[n] = true; out[#out + 1] = n end
    end
    if #out == 0 then out[1] = "1"; out[2] = "zu" end
    return out
end
function AI.SetWords(s)
    s = trim(s)
    AI.DB().words = (s ~= "" and seps(s):gsub(",", "") ~= "") and s or AI.DEF_WORDS
    AI.NotifyUI()
end

-- ⛔ 绝对不带插件名（网易反广告红线）
local BAN = { "[Gg][Ee][Aa][Rr] *[Ii][Nn][Ss][Ii][Gg][Hh][Tt]", "[Gg][Uu][Ii][Ll][Dd] *[Ii][Nn][Ss][Ii][Gg][Hh][Tt]", "%f[a-zA-Z][Gg][Ii][Nn][Ss]%f[^a-zA-Z]", "%[GI[^%]]*%]" }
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
function AI.CleanReply(t)
    t = tostring(t or ""):gsub("[\r\n|]+", " ")
    for _, p in ipairs(BAN) do t = t:gsub(p, "") end
    t = t:gsub("  +", " "):gsub("^ +", ""):gsub(" +$", "")
    return cutBytes(t, AI.MAX_BYTES)
end
AI.CutBytes = cutBytes

-- ---------- 职业 / 专精 / 职责识别（原生 GUID + 中文/英文关键词）----------
AI.CLASS_HEX = {
    WARRIOR = "c79c6e", PALADIN = "f58cba", HUNTER = "abd473", ROGUE = "fff569",
    PRIEST = "ffffff", SHAMAN = "0070de", MAGE = "69ccf0", WARLOCK = "9482c9", DRUID = "ff7d0a",
}
AI.CLASS_CN = {
    WARRIOR = "战士", PALADIN = "圣骑士", HUNTER = "猎人", ROGUE = "盗贼",
    PRIEST = "牧师", SHAMAN = "萨满", MAGE = "法师", WARLOCK = "术士", DRUID = "德鲁伊",
}
local PURE_DPS = { HUNTER = true, MAGE = true, WARLOCK = true, ROGUE = true }
local CLS_WORDS = {
    { "WARRIOR", { "防战", "狂暴战", "武器战", "战士", "战t", "战坦", "kbz", "fz", "warr" } },
    { "PALADIN", { "防骑", "奶骑", "惩戒骑", "圣骑", "骑士", "fq", "nq", "cjq", "pala" } },
    { "SHAMAN",  { "奶萨", "增强萨", "元素萨", "萨满", "ns", "zqs", "yss", "sham" } },
    { "HUNTER",  { "射击猎", "兽王猎", "生存猎", "猎人", "lr", "hunt" } },
    { "ROGUE",   { "盗贼", "贼", "dz", "rogue" } },
    { "MAGE",    { "冰法", "火法", "奥法", "法师", "fs", "mage" } },
    { "WARLOCK", { "术士", "ss", "lock" } },
    { "PRIEST",  { "暗牧", "戒律牧", "神牧", "奶牧", "牧师", "am", "ms", "priest" } },
    { "DRUID",   { "熊t", "熊德", "熊坦", "猫德", "奶德", "鸟德", "咕咕", "德鲁伊", "小德", "xd", "nd", "druid" } },
}
local TANK_W = { "防战", "防骑", "防护", "熊t", "熊坦", "熊德", "坦克", "主坦", "副坦", "mt", "ot", "tank", "fz", "fq", "拉怪" }
local HEAL_W = { "奶骑", "奶萨", "奶牧", "奶德", "治疗", "神牧", "戒律", "恢复", "奶妈", "奶", "nq", "ns", "nd", "heal", "healer" }
local DPS_W  = { "输出", "dps", "dd", "狂暴", "武器", "惩戒", "增强", "元素", "暗牧", "猫德", "鸟德", "咕咕", "cjq", "kbz", "zqs", "yss", "am" }

local function hasWord(s, list)
    for _, w in ipairs(list) do
        if w:find("^[a-z0-9]+$") then
            if s:find("%f[a-z0-9]" .. w .. "%f[^a-z0-9]") then return true end
        else
            if s:find(w, 1, true) then return true end
        end
    end
    return false
end

function AI.ClassFromGUID(guid)
    guid = clean(guid)
    if type(guid) ~= "string" or guid == "" then return nil end
    if C_PlayerInfo and C_PlayerInfo.GetClass and PlayerLocation and PlayerLocation.CreateFromGUID then
        local ok, loc = pcall(PlayerLocation.CreateFromGUID, PlayerLocation, guid)
        if ok and loc then
            local ok2, _, file = pcall(C_PlayerInfo.GetClass, loc)
            file = ok2 and clean(file) or nil
            if type(file) == "string" and AI.CLASS_CN[file] then return file end
        end
    end
    if GetPlayerInfoByGUID then
        local ok, _, file = pcall(GetPlayerInfoByGUID, guid)
        file = ok and clean(file) or nil
        if type(file) == "string" and AI.CLASS_CN[file] then return file end
    end
    return nil
end

function AI.ParseApplicant(msg, guid)
    local norm = AI.Norm(msg)
    local cls = AI.ClassFromGUID(guid)
    if not cls and norm ~= "" then
        for _, row in ipairs(CLS_WORDS) do
            if hasWord(norm, row[2]) then cls = row[1]; break end
        end
    end
    local role
    if norm ~= "" then
        if hasWord(norm, TANK_W) or norm:find("%f[a-z0-9]t%f[^a-z0-9]") then role = "TANK"
        elseif hasWord(norm, HEAL_W) or norm:find("%f[a-z0-9]n%f[^a-z0-9]") then role = "HEALER"
        elseif hasWord(norm, DPS_W) then role = "DAMAGER" end
    end
    if not role and cls and PURE_DPS[cls] then role = "DAMAGER" end
    if not role and cls == "PRIEST" and norm ~= "" and not hasWord(norm, DPS_W) then role = "HEALER" end
    return cls, role
end

function AI.MatchWhisper(msg, cls, role)
    local m = AI.Norm(msg)
    if m == "" then return false end
    local d = AI.DB()
    for _, w in ipairs(AI.Words()) do
        if m == w then return true end
        if d.contains then
            if w:find("^[a-z0-9]+$") then
                if m:find("%f[a-z0-9]" .. w .. "%f[^a-z0-9]") then return true end
            elseif m:find(w, 1, true) then
                return true
            end
        end
    end
    -- 开启职责过滤 + 包含模式时：直接密「60防骑」「奶牧求组」也认
    if d.contains and d.roleFilter and role and (m:find("求组", 1, true) or m:find("组", 1, true) or m:find("进", 1, true) or m:find("lfg", 1, true) or #m <= 18) then
        return true
    end
    return false
end

-- ---------- 当前队伍状态 & 缺口计算 ----------
function AI.Me()
    local n = call(GetUnitName, "player", true)
    n = clean(n)
    if type(n) ~= "string" or n == "" then n = clean(call(UnitName, "player")) or "" end
    return shortName(n)
end
function AI.InRaid() return clean(call(IsInRaid)) and true or false end
function AI.InGroup() return (clean(call(IsInGroup)) or AI.InRaid()) and true or false end
function AI.IsLeader() return clean(call(UnitIsGroupLeader, "player")) and true or false end
function AI.IsAssist() return clean(call(UnitIsGroupAssistant, "player")) and true or false end
function AI.CanInvite()
    if not AI.InGroup() then return true end
    if AI.IsLeader() then return true end
    return AI.InRaid() and AI.IsAssist()
end
function AI.GroupSize()
    if not AI.InGroup() then return 1 end
    local n = tonumber(clean(call(GetNumGroupMembers))) or 0
    if n > 0 then return n end
    local c = 1
    for i = 1, 4 do if clean(call(UnitExists, "party" .. i)) then c = c + 1 end end
    return c
end
function AI.InMyGroup(sender)
    if not AI.InGroup() then return false end
    local sh = shortName(sender)
    if clean(call(UnitInRaid, sender)) or clean(call(UnitInRaid, sh)) or clean(call(UnitInParty, sender)) or clean(call(UnitInParty, sh)) then
        return true
    end
    local k = nameKey(sender)
    local isR = AI.InRaid()
    local cnt = isR and AI.GroupSize() or 4
    for i = 1, cnt do
        local u = (isR and "raid" or "party") .. i
        local un = clean(call(GetUnitName, u, true)) or clean(call(UnitName, u))
        if type(un) == "string" and nameKey(un) == k then return true end
    end
    return false
end

local function pruneInFlight()
    local c = clock()
    for k, x in pairs(AI.inFlight) do
        if c - (x.at or 0) > AI.PEND_TTL or AI.InMyGroup(x.name or k) then
            AI.inFlight[k] = nil
        end
    end
end

function AI.RoleCounts()
    pruneInFlight()
    local have = { TANK = 0, HEALER = 0, DAMAGER = 0 }
    local units = { "player" }
    if AI.InRaid() then
        units = {}
        for i = 1, AI.GroupSize() do units[#units + 1] = "raid" .. i end
    elseif AI.InGroup() then
        for i = 1, 4 do units[#units + 1] = "party" .. i end
    end
    for _, u in ipairs(units) do
        if u == "player" or clean(call(UnitExists, u)) then
            local ro = clean(call(UnitGroupRolesAssigned, u))
            if ro == "TANK" or ro == "HEALER" or ro == "DAMAGER" then
                have[ro] = have[ro] + 1
            else
                local _, cls = call(UnitClass, u)
                cls = clean(cls)
                if cls and PURE_DPS[cls] then have.DAMAGER = have.DAMAGER + 1
                elseif cls == "PRIEST" then have.HEALER = have.HEALER + 1 end
            end
        end
    end
    local pend = { TANK = 0, HEALER = 0, DAMAGER = 0 }
    for _, x in pairs(AI.inFlight) do
        if x.role and pend[x.role] ~= nil then pend[x.role] = pend[x.role] + 1 end
    end
    local d = AI.DB()
    local need = {
        TANK = math.max(0, (tonumber(d.needT) or 0) - have.TANK - pend.TANK),
        HEALER = math.max(0, (tonumber(d.needH) or 0) - have.HEALER - pend.HEALER),
        DAMAGER = math.max(0, (tonumber(d.needD) or 0) - have.DAMAGER - pend.DAMAGER),
    }
    return have, pend, need
end

-- 一键从副本组队（DungeonChat / GroupRec）同步缺口设置
function AI.SyncFromDungeonChat()
    local DC = ns.DungeonChat
    if not DC then return false end
    local d = AI.DB()
    local maxN = (DC.GroupMax and DC.GroupMax()) or 5
    d.mode = maxN >= 10 and "party10" or "party5"
    if DC.NeedSet then
        local nsSet = DC.NeedSet()
        local ro = nsSet and nsSet.role or {}
        d.needT = type(ro.tank) == "number" and ro.tank or (ro.tank and 1 or 0)
        d.needH = type(ro.heal) == "number" and ro.heal or (ro.heal and 1 or 0)
        d.needD = type(ro.dps) == "number" and ro.dps or (ro.dps and math.max(0, maxN - d.needT - d.needH) or 0)
        d.roleFilter = (d.needT + d.needH + d.needD) > 0
    end
    AI.NotifyUI()
    return true
end

-- ---------- 权限范围判定 ----------
local guildCache, guildAt = {}, -999
local function isGuildMember(sender)
    if not clean(call(IsInGuild)) then return false end
    local c = clock()
    if c - guildAt > 15 then
        guildCache, guildAt = {}, c
        local n = tonumber((clean(call(GetNumGuildMembers)))) or 0
        for i = 1, math.min(n, 1000) do
            local nm = clean(call(GetGuildRosterInfo, i))
            if type(nm) == "string" and nm ~= "" then
                guildCache[nameKey(nm)] = true
            end
        end
    end
    return guildCache[nameKey(sender)] == true
end

local function isFriend(sender)
    local k = nameKey(sender)
    if C_FriendList and C_FriendList.GetNumFriends and C_FriendList.GetFriendInfoByIndex then
        local n = tonumber(clean(call(C_FriendList.GetNumFriends))) or 0
        for i = 1, math.min(n, 200) do
            local info = clean(call(C_FriendList.GetFriendInfoByIndex, i))
            if type(info) == "table" and type(info.name) == "string" and nameKey(info.name) == k then return true end
        end
    elseif GetNumFriends and GetFriendInfo then
        local n = tonumber(clean(call(GetNumFriends))) or 0
        for i = 1, math.min(n, 200) do
            local nm = clean(call(GetFriendInfo, i))
            if type(nm) == "string" and nameKey(nm) == k then return true end
        end
    end
    if C_BattleNet and C_BattleNet.GetFriendAccountInfo and BNGetNumFriends then
        local n = tonumber((clean(call(BNGetNumFriends)))) or 0
        for i = 1, math.min(n, 200) do
            local acc = clean(call(C_BattleNet.GetFriendAccountInfo, i))
            local ga = type(acc) == "table" and acc.gameAccountInfo
            if type(ga) == "table" and type(ga.characterName) == "string" and nameKey(ga.characterName) == k then return true end
        end
    end
    return false
end

local function inRaidRoster(sender)
    local J = ns.RaidScanRoster
    if not (J and J.Current) then return false, "nolist" end
    local ok, list = pcall(J.Current)
    if not ok or type(list) ~= "table" or type(list.ppl) ~= "table" or #list.ppl == 0 then return false, "nolist" end
    local k = nameKey(sender)
    for _, p in ipairs(list.ppl) do
        if type(p) == "table" and type(p.n) == "string" and nameKey(p.n) == k then
            return p.st ~= "bench", p.st == "bench" and "bench" or nil
        end
    end
    return false, "notlisted"
end

function AI.CheckScope(sender)
    local sc = AI.DB().scope
    if sc == "all" then return true end
    if sc == "guild" then return isGuildMember(sender), "guild" end
    if sc == "friend" then return isFriend(sender), "friend" end
    if sc == "roster" then return inRaidRoster(sender) end
    return true
end

-- ---------- 合规自动回复（默认关）& 限流 ----------
local lastInv, invLog, lastReply, replyLog, lastNote = {}, {}, {}, {}, {}
local function underRate(log, lim)
    local c, cnt = clock(), 0
    for i = #log, 1, -1 do
        if c - log[i] < 60 then cnt = cnt + 1 else table.remove(log, i) end
    end
    return cnt < lim
end
local function sendWhisper(target, text)
    local fn = (C_ChatInfo and C_ChatInfo.SendChatMessage) or SendChatMessage
    if not fn or type(target) ~= "string" or target == "" then return false end
    text = AI.CleanReply(text)
    if text == "" then return false end
    return (pcall(fn, text, "WHISPER", nil, target))
end
function AI.DefaultReply(kind, extra)
    if kind == "full" then return CL("抱歉，队伍已经满员啦", "Sorry, the group is already full") end
    if kind == "scope" then return CL("抱歉，本次仅限指定范围成员进组，请稍等", "Sorry, this group is currently restricted") end
    if kind == "role" then return string.format(CL("抱歉，%s位已满，谢谢！", "Sorry, %s spots are full, thanks!"), tostring(extra or "")) end
    if kind == "busy" then return string.format(CL("你现在还在别的队伍里，先退队再密我 %s", "You are in another group - leave and whisper %s again"), AI.Words()[1]) end
    return CL("请稍等一下", "Please wait a moment")
end
function AI.AutoReply(sender, kind, extra)
    local d = AI.DB()
    if not d.reply then return false, "off" end
    local k, c = nameKey(sender), clock()
    if c - (lastReply[k] or -1e9) < AI.REPLY_CD then return false, "cd" end
    if not underRate(replyLog, AI.REPLY_MIN) then return false, "rate" end
    local custom = (kind == "full" and d.replyFull) or (kind == "scope" and d.replyScope) or (kind == "role" and d.replyRole) or ""
    local text = AI.CleanReply(custom)
    if text == "" then text = AI.DefaultReply(kind, extra) end
    lastReply[k] = c
    replyLog[#replyLog + 1] = c
    AI.stats.replied = AI.stats.replied + 1
    return sendWhisper(sender, text)
end
local function noteOnce(sender, text)
    local k, c = nameKey(sender), clock()
    if c - (lastNote[k] or -1e9) < AI.NOTE_CD then return end
    lastNote[k] = c
    AI.Print(text)
end

-- ---------- 日志记录 ----------
local function pushLog(sender, cls, role, status, msg)
    table.insert(AI.log, 1, {
        sender = sender,
        short = shortName(sender),
        cls = cls,
        role = role,
        status = status,
        msg = tostring(msg or ""):sub(1, 60),
        at = clock(),
    })
    while #AI.log > AI.MAX_LOG do table.remove(AI.log) end
end

-- ---------- 邀请执行（含自动转团、双写法重试、硬件锁入队兜底）----------
local function altName(n)
    if n:find("-", 1, true) then return shortName(n) end
    local r = clean(call(GetNormalizedRealmName)) or clean(call(GetRealmName)) or ""
    return r ~= "" and (n .. "-" .. r) or nil
end
local function doConvertRaid()
    local f = (C_PartyInfo and C_PartyInfo.ConvertToRaid) or ConvertToRaid
    if f then pcall(f) end
end
local function doRawInvite(name)
    local f = (C_PartyInfo and C_PartyInfo.InviteUnit) or InviteUnit
    if not f then return false, "noapi" end
    return pcall(f, name)
end

function AI.Enqueue(sender, cls, role, msg)
    local k = nameKey(sender)
    for _, q in ipairs(AI.queue) do
        if q.key == k then q.at = clock(); return false end
    end
    AI.queue[#AI.queue + 1] = { key = k, sender = sender, short = shortName(sender), cls = cls, role = role, msg = msg or "", at = clock() }
    AI.stats.queued = AI.stats.queued + 1
    AI.NotifyUI()
    return true
end

function AI.InviteNow(sender, cls, role, msg, fromQueue)
    local m = AI.ModeInfo()
    local k, c = nameKey(sender), clock()
    -- 需要转团的模式：已在小队且是队长 → 先转团再邀；未组队 → 标记 pendingRaid（进队后自动转）
    if m.raid then
        if AI.InGroup() and not AI.InRaid() and AI.IsLeader() then
            doConvertRaid()
        elseif not AI.InGroup() then
            AI.pendingRaid = true
        end
    else
        AI.pendingRaid = nil
    end
    AI.pendSys[k] = { tried = { sender }, alt = altName(sender), at = c, cls = cls, role = role }
    local ok, err = doRawInvite(sender)
    if ok then
        lastInv[k] = c
        invLog[#invLog + 1] = c
        AI.inFlight[k] = { name = sender, at = c, cls = cls, role = role }
        AI.stats.inv = AI.stats.inv + 1
        pushLog(sender, cls, role, "invited", msg)
        local rTag = role and (({ TANK = L("坦", "T"), HEALER = L("奶", "H"), DAMAGER = L("输出", "D") })[role]) or nil
        AI.Print(string.format(L("密语组队：已邀请 |cff33ff99%s|r%s（%d/%d）", "Auto-invite: invited |cff33ff99%s|r%s (%d/%d)"),
            shortName(sender), rTag and (" · " .. rTag) or "", math.min(m.cap, AI.GroupSize() + 1), m.cap))
        AI.NotifyUI()
        return true, "invited"
    end
    AI.pendSys[k] = nil
    if not fromQueue then
        AI.Enqueue(sender, cls, role, msg)
        pushLog(sender, cls, role, "queued", msg)
        noteOnce(sender, string.format(L("密语组队：|cffffd200%s|r 已进入待拉队列（点悬浮条「待拉 %d」一键秒拉）", "Auto-invite: |cffffd200%s|r queued (click Quick Invite: %d)"), shortName(sender), #AI.queue))
    end
    return false, "queued", err
end

function AI.InviteNextQueued()
    local q = table.remove(AI.queue, 1)
    if not q then AI.NotifyUI(); return false end
    local ok = AI.InviteNow(q.sender, q.cls, q.role, q.msg, true)
    AI.NotifyUI()
    return ok
end

function AI.ClearQueue()
    AI.queue = {}
    AI.NotifyUI()
end

-- ---------- 收到密语核心入口 ----------
local ROLE_CN = { TANK = L("坦克", "Tank"), HEALER = L("治疗", "Healer"), DAMAGER = L("输出", "DPS") }
function AI.OnWhisper(msg, sender, flag, guid)
    msg, sender, flag = clean(msg), clean(sender), clean(flag)
    if type(msg) ~= "string" or type(sender) ~= "string" or sender == "" then return "ignore" end
    local d = AI.DB()
    if not d.on or flag == "GM" then return "ignore" end
    local k = nameKey(sender)
    if k == nameKey(AI.Me()) then return "self" end
    if AI.ignore[k] then return "blocked" end

    local cls, role = AI.ParseApplicant(msg, guid)
    if not AI.MatchWhisper(msg, cls, role) then return "ignore" end
    if AI.InMyGroup(sender) then return "ingroup" end

    -- 1. 权限范围
    local okScope, whyScope = AI.CheckScope(sender)
    if not okScope then
        AI.stats.blocked = AI.stats.blocked + 1
        pushLog(sender, cls, role, whyScope or "scope", msg)
        AI.AutoReply(sender, "scope")
        noteOnce(sender, string.format(L("密语组队：|cffffd200%s|r 不在当前范围（%s），未拉", "Auto-invite: %s outside scope (%s)"), shortName(sender), L(AI.ScopeInfo().zh, AI.ScopeInfo().en)))
        AI.NotifyUI()
        return "scope"
    end

    -- 2. 权限检查
    if not AI.CanInvite() then
        noteOnce(sender, string.format(L("密语组队：|cffffd200%s|r 密口令求组，但你不是队长/助理", "Auto-invite: %s wants in, but you are not leader/assist"), shortName(sender)))
        return "notlead"
    end

    -- 3. 人数上限检查
    local m = AI.ModeInfo()
    local cur = AI.GroupSize()
    if cur >= m.cap then
        AI.stats.full = AI.stats.full + 1
        pushLog(sender, cls, role, "full", msg)
        AI.AutoReply(sender, "full")
        if d.autoStop then
            d.on = false
            AI.Print(string.format(L("密语组队：队伍已满（%d/%d），已自动关闭密语拉人", "Auto-invite: group full (%d/%d), auto-stopped"), cur, m.cap))
        end
        AI.NotifyUI()
        return "full"
    end

    -- 4. 职责缺口过滤（可选）
    if d.roleFilter then
        local _, _, need = AI.RoleCounts()
        local anyNeed = (need.TANK + need.HEALER + need.DAMAGER) > 0
        if not anyNeed then
            AI.stats.full = AI.stats.full + 1
            pushLog(sender, cls, role, "full", msg)
            AI.AutoReply(sender, "full")
            AI.NotifyUI()
            return "full"
        end
        if role and need[role] <= 0 then
            AI.stats.blocked = AI.stats.blocked + 1
            pushLog(sender, cls, role, "rolefull", msg)
            AI.AutoReply(sender, "role", ROLE_CN[role])
            noteOnce(sender, string.format(L("密语组队：|cffffd200%s|r（%s）但该职责已满，未拉", "Auto-invite: %s (%s) role full"), shortName(sender), ROLE_CN[role] or "?"))
            AI.NotifyUI()
            return "rolefull"
        end
    end

    -- 5. 限流
    local c = clock()
    if c - (lastInv[k] or -1e9) < AI.INV_CD then return "cd" end
    if not underRate(invLog, AI.INV_MIN) then return "rate" end

    local _, res = AI.InviteNow(sender, cls, role, msg, false)
    return res
end

-- ---------- 系统消息：双写法重邀 + 已在别队 ----------
local function toPat(f)
    return "^" .. f:gsub("[%^%$%(%)%%%.%[%]%*%+%-%?]", "%%%0"):gsub("%%%%%d?%%?%$?s", "(.-)") .. "$"
end
local function matchNotFound(msg)
    for _, g in ipairs({ "ERR_CHAT_PLAYER_NOT_FOUND_S", "ERR_BAD_PLAYER_NAME_S" }) do
        local f = _G[g]
        if type(f) == "string" and f ~= "" then
            local who = msg:match(toPat(f))
            if who then return who end
        end
    end
    return msg:find("未找到名为", 1, true) and true or nil
end
local function matchBusy(msg)
    local f = _G.ERR_ALREADY_IN_GROUP_S
    if type(f) == "string" and f ~= "" then
        local who = msg:match(toPat(f))
        if who and who ~= "" then return who end
    end
    local who = msg:match("^(.-)已经加入了别的队伍") or msg:match("^(.-) is already in a group")
    return who ~= "" and who or nil
end

function AI.OnSystem(msg)
    msg = clean(msg)
    if type(msg) ~= "string" or not next(AI.pendSys) then return end
    local c = clock()
    local busy = matchBusy(msg)
    if busy then
        local bk = nameKey(busy)
        for kk, x in pairs(AI.pendSys) do
            if c - x.at > AI.WAIT_SYS then AI.pendSys[kk] = nil
            elseif kk == bk or nameKey(x.tried[#x.tried]) == bk then
                AI.pendSys[kk] = nil
                AI.inFlight[kk] = nil
                lastInv[kk] = nil
                AI.stats.busy = AI.stats.busy + 1
                pushLog(x.tried[1], x.cls, x.role, "busy", L("在别的队伍里", "In another group"))
                AI.AutoReply(x.tried[1], "busy")
                AI.Print(string.format(L("密语组队：|cffffd200%s|r 还在别的队伍里，请对方先退队再密「%s」", "Auto-invite: %s is in another group - ask them to leave and re-whisper %s"), shortName(x.tried[1]), AI.Words()[1]))
                AI.NotifyUI()
                return
            end
        end
        return
    end
    local nf = matchNotFound(msg)
    if not nf then return end
    local hit, cnt = nil, 0
    for kk, x in pairs(AI.pendSys) do
        if c - x.at > AI.WAIT_SYS then AI.pendSys[kk] = nil
        else
            cnt = cnt + 1
            if type(nf) == "string" and (kk == nameKey(nf) or nameKey(x.tried[#x.tried]) == nameKey(nf)) then hit = kk end
        end
    end
    if not hit and cnt == 1 then hit = next(AI.pendSys) end
    local x = hit and AI.pendSys[hit]
    if not x then return end
    AI.pendSys[hit] = nil
    if x.alt then
        local a = x.alt
        x.alt, x.at, x.tried[#x.tried + 1] = nil, c, a
        AI.pendSys[nameKey(a)] = x
        doRawInvite(a)
    end
end

function AI.OnRoster()
    pruneInFlight()
    local m = AI.ModeInfo()
    -- 团本模式：第一个人进队后自动转团队
    if AI.pendingRaid and m.raid and AI.InGroup() and not AI.InRaid() and AI.IsLeader() then
        AI.pendingRaid = nil
        doConvertRaid()
    end
    -- 满员自动停
    local d = AI.DB()
    if d.on and d.autoStop and AI.GroupSize() >= m.cap then
        d.on = false
        AI.Print(string.format(L("密语组队：队伍已满（%d/%d），已自动停止接密语拉人", "Auto-invite: group full (%d/%d), auto-stopped"), AI.GroupSize(), m.cap))
    end
    AI.NotifyUI()
end

-- ---------- 开关 & 团本联动 ----------
function AI.Toggle(on)
    local d = AI.DB()
    if on == nil then on = not d.on end
    d.on = on and true or false
    if d.on then
        local m = AI.ModeInfo()
        AI.Print(string.format(L("密语自动拉人：|cff33ff99已开启|r（%s · %s · 口令 %s）", "Auto-invite: |cff33ff99ON|r (%s · %s · kw %s)"),
            L(m.zh, m.en), L(AI.ScopeInfo().zh, AI.ScopeInfo().en), table.concat(AI.Words(), "/")))
        -- 防与团本旧版 RaidAutoInv 同时双发邀请
        if ns.Raid and ns.Raid.AI and ns.Raid.AI.DB and ns.Raid.AI.DB().ai then
            AI.Print(L("|cffffd200提示：团本页「名单自动进组」也处于开启状态，如需避免重复邀请可在「团本联动」页签关闭其一|r", "|cffffd200Note: Raid roster auto-invite is also ON; manage both in Raid Link tab|r"))
        end
    else
        AI.Print(L("密语自动拉人：|cff999999已关闭|r", "Auto-invite: |cff999999OFF|r"))
    end
    AI.NotifyUI()
    return d.on
end

function AI.EnsureRaidLoaded()
    if ns.Raid then return ns.Raid end
    local ld = (C_AddOns and C_AddOns.LoadAddOn) or LoadAddOn
    if ld then pcall(ld, "GearInsight_Forever_Raid") end
    return ns.Raid
end

function AI.NotifyUI()
    if AI.RefreshUI then pcall(AI.RefreshUI) end
    if AI.RefreshBar then pcall(AI.RefreshBar) end
end

-- ---------- 事件绑定 ----------
local ev = CreateFrame("Frame")
AI.ev = ev
for _, e in ipairs({ "CHAT_MSG_WHISPER", "CHAT_MSG_SYSTEM", "GROUP_ROSTER_UPDATE" }) do
    pcall(ev.RegisterEvent, ev, e)
end
ev:SetScript("OnEvent", function(_, e, a1, a2, _, _, _, a6, _, _, _, _, _, a12)
    if e == "CHAT_MSG_WHISPER" then pcall(AI.OnWhisper, a1, a2, a6, a12)
    elseif e == "CHAT_MSG_SYSTEM" then pcall(AI.OnSystem, a1)
    elseif e == "GROUP_ROSTER_UPDATE" then pcall(AI.OnRoster) end
end)
