-- 12-07 用户截图（别人密「狂暴战要吗」「52级」，插件自动回「战士已满」）：「私聊可以显示等级和地点吗」
--   别人密我的那一行，正文前加灰字「(52级 战士·燃烧平原)」；查不到就在行尾挂一个可点的「[查等级地点]」，点了才 /who。
-- 来源（都是免费的，不发任何东西）：内核 GuildChatLevel 的 GL.Info（公会名单 → 同队 → 好友）→ 位面心跳 LY.peers（带 lv / 地图 m / 职业 cl）
--   → 集合石散人 ns.LfgSolo.all（lv / area）→ 本文件的 /who 缓存（10 分钟）；职业用私聊事件带的 GUID（GetPlayerInfoByGUID，陌生人也有）
-- 顺带：GL.Info 后面接上位面 / who 缓存（不含集合石） → 副本组队「来密我的人」的等级列（lvIl）/ 位置列（GroupRec DC.PosOf）一起补上
-- ⛔ SendWho 要硬件事件 → 只在点链接里发；搜的时候摘掉 FriendsFrame 的 WHO_LIST_UPDATE、SetWhoToUi(true)，结果回来恢复（同 Liminal.lua）
--   WHO_LIST_UPDATE 只认自己发起的（WI.pending），不抢 Camp / Liminal 的
-- ⛔ 只用 ChatFrame_AddMessageEventFilter（只挂 CHAT_MSG_WHISPER，我发出去的 WHISPER_INFORM 不改）；内核那个
--   「[52·地区]」密语过滤器换成这里的（不然一行两个前缀）；开关沿用设置页「公会」栏「密语消息前也显示对方等级」（GL.WhisperOn，默认开）
-- ⛔ 点击同 BisLinkFilter：EventRegistry「SetItemRef」+ hooksecurefunc SetItemRef，0.3 秒内只认一次；不给暴雪全局表赋值
local _, ns = ...; ns = _G.GearInsightForever or ns
if not ns then return end

local WI = { cache = {}, TTL = 600, WAIT = 6 }
ns.WhisperInfo = WI
local GL = ns.GuildChatLevel
local function L(cn, en) return ns.L(cn, en) end
local function sec(v) return ns.Secret and ns.Secret(v) end
local function now() return GetTime and GetTime() or 0 end
local function str(v) if type(v) == "string" and v ~= "" and not sec(v) then return v end end
local function lvl(v) if not sec(v) then v = tonumber(v); if v and v > 0 then return v end end end
local function short(n) n = str(n); return n and (n:match("^([^%-]+)") or n) end
local function mapName(m)
    if not (m and C_Map and C_Map.GetMapInfo) then return nil end
    local ok, mi = pcall(C_Map.GetMapInfo, m)
    return ok and type(mi) == "table" and str(mi.name) or nil
end

-- 位面心跳 / 集合石 / who 缓存 → 等级, 地区, 职业名（noLfg：给 GL.Info 用 —— 「来密我的人」自己会并集合石，且只在界面上不进存档）
function WI.Extra(author, noLfg)
    local s = short(author)
    if not s then return nil end
    local LY = ns.Layer
    local p = LY and LY.peers and LY.peers[s]
    if type(p) == "table" and lvl(p.lv) then
        local cl = str(p.cl)
        return lvl(p.lv), mapName(p.m), cl and LOCALIZED_CLASS_NAMES_MALE and LOCALIZED_CLASS_NAMES_MALE[cl] or nil
    end
    local S = not noLfg and ns.LfgSolo
    for _, e in ipairs(S and S.all or {}) do
        if type(e) == "table" and e.short == s and lvl(e.lv) then return lvl(e.lv), str(e.area), str(e.clsName) end
    end
    local c = WI.cache[s]
    if c and now() - c.at <= WI.TTL then return c.lv, c.zone, c.cls end
end

-- GL.Info（内核：公会 / 同队 / 好友）后面接上这里的来源；「来密我的人」的等级 / 位置列都走 GL.Info
if GL and GL.Info and not GL._wiInfo then
    local base = GL.Info
    GL._wiInfo = base
    GL.Info = function(author)
        local lv, z = base(author)
        if lv then return lv, z end
        local ok, l2, z2 = pcall(WI.Extra, author, true)
        if ok and l2 then return l2, z2 end
    end
end

function WI.On() return not (GL and GL.WhisperOn and not GL.WhisperOn()) end

-- 发言人（+ GUID）→ 等级, 地区, 职业名
function WI.Info(author, guid)
    local lv, z, cls
    local base = GL and (GL._wiInfo or GL.Info)   -- 内核原版（公会 / 同队 / 好友）；没有再走 Extra（带职业）
    if base then local ok, a, b = pcall(base, author); if ok then lv, z = a, b end end
    if not lv then lv, z, cls = WI.Extra(author) end
    guid = str(guid)
    if guid and GetPlayerInfoByGUID then
        local ok, c = pcall(GetPlayerInfoByGUID, guid)
        if ok and str(c) then cls = c end
    end
    return lvl(lv), str(z), str(cls)
end

function WI.Text(lv, zone, cls)
    local t = string.format(L("%d级", "Lv%d"), lv) .. (cls and (" " .. cls) or "")
    if zone and not (GL and GL.ZoneEnabled and not GL.ZoneEnabled()) then t = t .. "·" .. zone end
    return t
end

function WI.Filter(_, _, msg, author, ...)
    if not WI.On() or not str(msg) or not str(author) then return false end
    local me = UnitName and UnitName("player")
    if str(me) and short(author) == me then return false end
    local ok, lv, zone, cls = pcall(WI.Info, author, (select(10, ...)))
    if not ok then return false end
    if lv then
        if msg:find("^|cffc8b27a%[") then return false end   -- 内核过滤器没摘掉（老客户端没有 Remove）：它已经加过了
        return false, "|cff9a9a9a(" .. WI.Text(lv, zone, cls) .. ")|r " .. msg, author, ...
    end
    -- 12-07 用户截图「这个默认隐藏」「我本地打开」：行尾「[查等级地点]」默认不挂；12-08 用户「加设置项」：设置 → 公会 →「查不到的人，行尾挂可点的「[查等级地点]」」（项在内核 Settings.lua，存 ui.whoLink）
    if not (ns.db and ns.db.ui and ns.db.ui.whoLink) then return false end
    return false, msg .. " |cff33ff99|Haddon:GIWHO:" .. author .. "|h[" .. L("查等级地点", "Level & zone") .. "]|h|r", author, ...
end

-- ---------- 点链接 → /who ----------
local function friendsWho(mute)
    local f = FriendsFrame
    if not (f and f.UnregisterEvent) then return end
    pcall(function()
        if mute then
            WI.had = not f.IsEventRegistered or f:IsEventRegistered("WHO_LIST_UPDATE") and true or false
            f:UnregisterEvent("WHO_LIST_UPDATE")
        elseif WI.had then
            WI.had = nil
            f:RegisterEvent("WHO_LIST_UPDATE")
        end
    end)
end
local function whoToUi(on)
    if C_FriendList and C_FriendList.SetWhoToUi then pcall(C_FriendList.SetWhoToUi, on)
    elseif SetWhoToUI then pcall(SetWhoToUI, on and 1 or 0) end
end
local function done()
    WI.pending = nil
    friendsWho(false)
    whoToUi(false)
end

function WI.Say(name, lv, zone, cls)
    ns.Print(name .. L("：", ": ") .. WI.Text(lv, zone, cls):gsub("·", " · "))
end

-- 只在点击里调（硬件事件）→ true / false
function WI.Ask(name)
    local s = short(name)
    if not s then return false end
    local c = WI.cache[s]
    if c and now() - c.at < 60 then WI.Say(s, c.lv, c.zone, c.cls); return true end
    if WI.pending and now() - WI.pendAt < WI.WAIT then ns.Print(L("上一个还在查，稍等几秒再点", "Still looking up the last one, try again in a few seconds")); return false end
    local send = (C_FriendList and C_FriendList.SendWho) or SendWho
    if not send then return false end
    if not WI._ev then   -- 第一次点才建事件框（登录省内存）
        local ev = CreateFrame("Frame")
        WI._ev = ev
        pcall(ev.RegisterEvent, ev, "WHO_LIST_UPDATE")
        ev:SetScript("OnEvent", function() if WI.pending then pcall(WI.OnWho) end end)
    end
    WI.pending, WI.pendAt = s, now()
    friendsWho(true)
    whoToUi(true)
    if not pcall(send, 'n-"' .. s .. '"') then done(); return false end
    local at = WI.pendAt
    if C_Timer and C_Timer.After then
        C_Timer.After(WI.WAIT, function()
            if WI.pending == s and WI.pendAt == at then
                done()
                ns.Print(string.format(L("没查到 %s（可能下线了，或查询太频繁，过几秒再点）", "%s not found (offline, or /who throttled - try again shortly)"), s))
            end
        end)
    end
    return true
end

function WI.OnWho()
    local s = WI.pending
    if not s then return end
    local n = (C_FriendList and C_FriendList.GetNumWhoResults) or GetNumWhoResults
    n = n and tonumber((select(2, pcall(n)))) or 0
    local hit
    for i = 1, n do
        local name, lv, cls, zone
        if C_FriendList and C_FriendList.GetWhoInfo then
            local ok, t = pcall(C_FriendList.GetWhoInfo, i)
            if ok and type(t) == "table" then name, lv, cls, zone = t.fullName, t.level, t.classStr, t.area end
        elseif GetWhoInfo then
            local ok, a, _, c, _, e, f = pcall(GetWhoInfo, i)
            if ok then name, lv, cls, zone = a, c, e, f end
        end
        if short(name) == s and lvl(lv) then hit = { lv = lvl(lv), zone = str(zone), cls = str(cls), at = now() }; break end
    end
    done()
    if hit then
        WI.cache[s] = hit
        WI.Say(s, hit.lv, hit.zone, hit.cls)
        local DC = ns.DungeonChat
        if DC then DC.dirty = true end
    else
        ns.Print(string.format(L("没查到 %s（可能下线了）", "%s not found (offline?)"), s))
    end
end

local last = 0
function WI.Click(l)
    if type(l) ~= "string" then return false end
    local name = l:match("^addon:GIWHO:(.+)$")
    if not name then return false end
    local t = now()
    if t - last < 0.3 and t > 0 then return false end
    last = t
    WI.Ask(name)
    return true
end

if ChatFrame_AddMessageEventFilter then
    if GL and GL._whisperFilter and ChatFrame_RemoveMessageEventFilter then pcall(ChatFrame_RemoveMessageEventFilter, "CHAT_MSG_WHISPER", GL._whisperFilter) end
    pcall(ChatFrame_AddMessageEventFilter, "CHAT_MSG_WHISPER", WI.Filter)
end
if EventRegistry and EventRegistry.RegisterCallback then
    pcall(EventRegistry.RegisterCallback, EventRegistry, "SetItemRef", function(_, l) pcall(WI.Click, l) end, WI)
end
if hooksecurefunc and SetItemRef then pcall(hooksecurefunc, "SetItemRef", function(l) pcall(WI.Click, l) end) end
