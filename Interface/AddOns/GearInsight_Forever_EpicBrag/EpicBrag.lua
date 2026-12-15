-- HOLD：拿到紫装发公会炫耀（12-06 用户截图公会频道的升级播报：「这里增加一个拿到紫装可以发公会炫耀的选项」「一天最多3次」）
-- 自己拿到史诗（品质 4）的武器 / 护甲时，往公会频道发一句「[Gearinsight插件] 我在<地点>，拿到了紫装：[物品链接]」。
--   · 三档（存档 ns.db.epicBrag）：nil / "ask" = 每次弹框问，点了才发（默认）· "auto" = 直接发 · "off" = 关
--     ⛔ 默认必须是弹框问：不经玩家同意不往公会频道发任何话
--   · 每个角色一天最多 EB.MAX_PER_DAY（3）次，按本机日期算（存档 ns.db.epicBragN[cid] = { d = "20261206", n = 已发次数 }）；
--     到上限 = 不弹框、不发；弹了没点「发送」不算次数
--   · 只认自己「获得 / 拾取 / 制造」那几句（CHAT_MSG_LOOT；掷骰「选择了需求」「赢得了」那些也走这个事件，不算拿到）
--   · 只认武器 / 护甲（classID 2 / 4，有装备位置；衬衣 / 战袍不算）：材料、任务物品、图纸、坐骑都不发
--   · 不在公会不弹不发；战斗中不弹框，脱战后再弹；别的通报框（升级 / 击杀）开着就等它关了再弹
-- 内核只有 EpicBragStub.lua（聊天里出现紫色物品才 LoadAddOn 这里；打开设置时也加载，好把三档画进「公会设置」）
-- 弹框借 PvPShout.lua 的 PS.OfferMsg（和升级播报同一个框）；全部 pcall；不建 OnUpdate
local _, ns = ...; ns = _G.GearInsightForever or ns

local EB = {}
ns.EpicBrag = EB
EB.MAX_PER_DAY = 3
local MODES = { ask = true, auto = true, off = true }
local L = function(cn, en) return ns.L(cn, en) end

function EB.Mode()
    local m = ns.db and ns.db.epicBrag
    return MODES[m] and m or "ask"
end
function EB.SetMode(m)
    if not MODES[m] then return false end
    if m == "ask" then ns.db.epicBrag = nil else ns.db.epicBrag = m end   -- 默认档不落存档
    if m == "off" then EB.queue = {} end
    if ns.RefreshSettings then pcall(ns.RefreshSettings) end
    return true
end

-- ---------- 每天 3 次（按角色）----------
function EB.Today()
    local f = date or (os and os.date)
    local ok, d = pcall(f, "%Y%m%d")
    return ok and tostring(d) or "?"
end
local function rec()
    local c = ns.CurrentChar and ns.CurrentChar()
    local id = (c and c.cid) or ((UnitName and UnitName("player")) or "?")
    ns.db.epicBragN = ns.db.epicBragN or {}
    local r = ns.db.epicBragN[id]
    local today = EB.Today()
    if not r or r.d ~= today then
        r = { d = today, n = 0 }
        ns.db.epicBragN[id] = r
    end
    return r
end
function EB.Left() return math.max(0, EB.MAX_PER_DAY - (rec().n or 0)) end
local function count() local r = rec(); r.n = (r.n or 0) + 1 end

-- ---------- 认物品 ----------
-- 聊天那句里的物品链接：|cffa335ee|Hitem:…|h[名字]|h|r（新客户端颜色段是 |cnIQ4:）
function EB.Link(msg)
    if type(msg) ~= "string" then return nil end
    return msg:match("(|c[^|]+|Hitem:.-|h.-|h|r)")
end
-- 品质：先看链接颜色（当场就有），游戏接口读得到就以接口为准
function EB.Quality(link)
    local q
    if link:find("|cffa335ee", 1, true) then q = 4 else q = tonumber(link:match("|cnIQ(%d+):")) end
    local f = (C_Item and C_Item.GetItemInfo) or GetItemInfo
    if f then
        local ok, _, _, v = pcall(f, link)
        if ok and type(v) == "number" and not ns.Secret(v) then q = v end
    end
    return q
end
-- 是不是能穿的装备：武器 / 护甲，有装备位置（接口没有 / 读不到 → 不算，宁缺不错）
local SKIP_LOC = { [""] = true, INVTYPE_NON_EQUIP_IGNORE = true, INVTYPE_NON_EQUIP = true, INVTYPE_TABARD = true, INVTYPE_BODY = true, INVTYPE_BAG = true }
function EB.IsGear(link)
    local f = (C_Item and C_Item.GetItemInfoInstant) or GetItemInfoInstant
    if not f then return false end
    local ok, _, _, _, loc, _, cls = pcall(f, link)
    if not ok or type(loc) ~= "string" or SKIP_LOC[loc] then return false end
    return cls == 2 or cls == 4
end
-- 是不是自己「拿到」的那几句（游戏自带的句式；%s → 任意，其他符号原样比）
local SELF_KEYS = { "LOOT_ITEM_SELF", "LOOT_ITEM_SELF_MULTIPLE", "LOOT_ITEM_PUSHED_SELF", "LOOT_ITEM_PUSHED_SELF_MULTIPLE",
    "LOOT_ITEM_CREATED_SELF", "LOOT_ITEM_CREATED_SELF_MULTIPLE", "LOOT_ITEM_BONUS_ROLL_SELF", "LOOT_ITEM_BONUS_ROLL_SELF_MULTIPLE" }
local SELF_FALLBACK = { "你获得了物品：%s", "你获得了战利品：%s", "你制造了：%s", "你拾取了物品：%s", "你獲得物品:%s", "你獲得戰利品:%s", "你製造了:%s",
    "You receive loot: %s", "You receive item: %s", "You create: %s" }
local selfPats
local function pats()
    if selfPats then return selfPats end
    selfPats = {}
    local function add(s)
        if type(s) ~= "string" or s == "" then return end
        s = s:gsub("%%(%d+%$)", "%%")                       -- %1$s → %s
        s = s:gsub("[%^%$%(%)%.%[%]%*%+%-%?]", "%%%0")      -- 转义（% 留给下面两句）
        s = s:gsub("%%s", "(.+)"):gsub("%%d", "(%%d+)")
        selfPats[#selfPats + 1] = "^" .. s
    end
    for _, k in ipairs(SELF_KEYS) do add(_G[k]) end
    for _, s in ipairs(SELF_FALLBACK) do add(s) end
    return selfPats
end
function EB.IsMine(msg, guid)
    -- 事件带了拿到的人：不是自己就不用往下看
    if type(guid) == "string" and guid ~= "" and not ns.Secret(guid) and UnitGUID then
        local ok, me = pcall(UnitGUID, "player")
        if ok and type(me) == "string" and not ns.Secret(me) and me ~= guid then return false end
    end
    for _, p in ipairs(pats()) do
        if msg:find(p) then return true end
    end
    return false
end

-- ---------- 话 ----------
-- 12-06 用户定稿：「[Gearinsight插件] 我在xxxx，拿到了紫装：[链接]」；地点 = 拿到那一刻所在的副本 / 地区（拾取时就拼好）
function EB.Where()
    local z = GetRealZoneText and GetRealZoneText() or ""
    if z == "" and GetZoneText then z = GetZoneText() or "" end
    return z ~= "" and z or nil
end
-- 12-15 用户「自动发言改成默认关，去掉插件名」：auto = 「直接发」档（自动发言）不带插件名；弹框点了才发的照旧带
function EB.Message(link, auto)
    local z, P = EB.Where(), auto and "" or (ns.ChatTag() .. " ")
    if z then return P .. string.format(ns.ChatL("我在%s，拿到了紫装：%s", "got an epic in %s: %s"), z, link) end
    return P .. string.format(ns.ChatL("拿到了紫装：%s", "got an epic: %s"), link)
end

local function inGuild() return (IsInGuild and IsInGuild()) and true or false end
local function inCombat()
    return ((InCombatLockdown and InCombatLockdown()) or (UnitAffectingCombat and UnitAffectingCombat("player"))) and true or false
end
local function send(msg)
    if not inGuild() then return false end
    local PS = ns.PvPShout
    if PS and PS.chatSend then return PS.chatSend(msg, "GUILD") and true or false end
    local f = (C_ChatInfo and C_ChatInfo.SendChatMessage) or SendChatMessage
    if not f then return false end
    return (pcall(f, msg, "GUILD")) and true or false
end

-- ---------- 弹框（排队：战斗中 / 别的通报框开着就等）----------
EB.queue = {}
local RETRY, MAX_TRY = 5, 36   -- 别的框开着：5 秒后再看，最多等 3 分钟
local function busy()
    local PS = ns.PvPShout
    if not (PS and PS.Showing) then return false end
    for k in pairs(PS.TITLES or {}) do if PS.Showing(k) then return true end end
    return PS.Showing("tent") and true or false
end
local function later(q)
    q.try = (q.try or 0) + 1
    if q.try > MAX_TRY or not (C_Timer and C_Timer.After) then table.remove(EB.queue, 1); return end
    C_Timer.After(RETRY, function() pcall(EB.Flush) end)
end
function EB.Flush()
    local q = EB.queue[1]
    if not q then return false end
    if EB.Mode() ~= "ask" or not inGuild() or EB.Left() <= 0 then EB.queue = {}; return false end
    if inCombat() then return false end           -- 脱战（PLAYER_REGEN_ENABLED）再来
    if busy() then later(q); return false end
    table.remove(EB.queue, 1)
    local PS = ns.PvPShout
    local shown = PS and PS.OfferMsg and PS.OfferMsg("epic", q.msg, count) and true or false   -- 点了「发送」才发、才算一次
    if EB.queue[1] then later(EB.queue[1]) end
    return shown
end

-- ---------- 入口：聊天里出现「拿到物品」那句（内核桩转过来；参数 = CHAT_MSG_LOOT 的参数，第 12 个是拿到的人的 GUID）----------
EB.seen = {}
function EB.OnLoot(msg, _, _, _, _, _, _, _, _, _, _, guid)
    if type(msg) ~= "string" or ns.Secret(msg) or not ns.db then return false, "arg" end
    local mode = EB.Mode()
    if mode == "off" then return false, "off" end
    if not inGuild() then return false, "noguild" end
    local link = EB.Link(msg)
    if not link then return false, "nolink" end
    if EB.Quality(link) ~= 4 then return false, "quality" end
    if not EB.IsGear(link) then return false, "notgear" end
    if not EB.IsMine(msg, guid) then return false, "notmine" end
    if EB.Left() <= 0 then return false, "limit" end
    local id = link:match("|Hitem:(%d+)") or link
    if EB.seen[id] then return false, "dup" end   -- 同一件这次登录只问一次（拆开再合、重复提示）
    EB.seen[id] = true
    local text = EB.Message(link, mode == "auto")
    if mode == "auto" then
        if send(text) then count(); return true, "sent" end
        return false, "send"
    end
    if #EB.queue >= EB.MAX_PER_DAY then return false, "queue" end
    EB.queue[#EB.queue + 1] = { msg = text }
    if #EB.queue == 1 then EB.Flush() end
    return true, "ask"
end

local f = CreateFrame("Frame")
pcall(f.RegisterEvent, f, "PLAYER_REGEN_ENABLED")
f:SetScript("OnEvent", function() pcall(EB.Flush) end)

-- ---------- 弹框标题 + 设置（公会设置里，排在升级播报那几档后面）----------
local PS0 = ns.PvPShout
if PS0 and PS0.TITLES then PS0.TITLES.epic = { "拿到紫装了！发到公会炫耀一下？", "Epic loot! Show it off in guild chat?" } end

-- 试一下：拿身上第一件装备的链接弹一次框（不算次数；点「发送」会真的发出去）
function EB.Test()
    local PS = ns.PvPShout
    if not (PS and PS.OfferMsg) then return false end
    local link
    if GetInventoryItemLink then
        for slot = 1, 18 do
            local ok, v = pcall(GetInventoryItemLink, "player", slot)
            if ok and type(v) == "string" and not ns.Secret(v) then link = v; break end
        end
    end
    local shown = PS.OfferMsg("epic", EB.Message(link or L("[示例装备]", "[Sample item]")))
    if not shown and ns.Print then ns.Print(L("没弹出来：你现在没有公会 / 队伍，或者今天选了「今天不弹」", "Not shown: no guild / group, or popups are muted for today")) end
    return shown and true or false
end

local g = ns.SettingsGroup and ns.SettingsGroup("guild")
if g and g.items and not EB.itemsAdded then
    EB.itemsAdded = true
    local at = #g.items + 1
    for i, it in ipairs(g.items) do if it.id == "guild.mute" then at = i; break end end
    local add = {
        { type = "head", id = "guild.headEpic", text = function() return L("拿到紫装炫耀（发到公会频道，每天最多 3 次）", "Epic loot shout (guild chat, up to 3 a day)") end },
    }
    for i, m in ipairs({ { "off", "关", "Off" }, { "ask", "每次弹框问", "Ask each time" }, { "auto", "直接发（不带插件名）", "Send automatically (no addon name)" } }) do
        local key = m[1]
        add[#add + 1] = { type = "check", radio = true, inline = i > 1, id = "guild.epic." .. key, keys = "紫装 史诗 炫耀 epic",
            text = function() return L(m[2], m[3]) end,
            get = function() return EB.Mode() == key end, set = function() EB.SetMode(key) end }
    end
    add[#add + 1] = { type = "button", id = "guild.epic.test", text = function() return L("试一下弹框", "Preview the prompt") end, w = 110, click = function() EB.Test() end }
    for i, it in ipairs(add) do
        it.group = g
        table.insert(g.items, at + i - 1, it)
    end
end
