-- 无限「交易助手」：交易 + 邮件自动记录、防骗/大额金币提醒、搜索与一键通告（ns.TradeLog，12-23）
-- ⛔ 红线：不建 OnUpdate；不注册 CLEU；不锚定暴雪受保护框体；所有字符串/数字先判 secret 再比较；保持 CRLF
local _, ns = ...; ns = _G.GearInsightForever or ns
if not ns or ns.TradeLog then return end

local L = function(a, b) return ns.L and ns.L(a, b) or a end
local CL = function(a, b) return ns.ChatL and ns.ChatL(a, b) or L(a, b) end

local TL = { SLOTS = 6, ENCH_SLOT = 7, MAX_KEEP = 300, MAX_BYTES = 255, inboxSnap = {} }
ns.TradeLog = TL

local function sec(v) return v ~= nil and ((ns.Secret and ns.Secret(v)) or (issecretvalue and issecretvalue(v))) or false end
local function sstr(v) if sec(v) or type(v) ~= "string" or v == "" then return nil end return v end
local function snum(v) if sec(v) then return nil end return tonumber(v) end
local function call(f, ...) if type(f) ~= "function" then return nil end local ok, a, b, c, d, e, g, h, k = pcall(f, ...); if ok then return a, b, c, d, e, g, h, k end end
local function after(secT, fn) if C_Timer and C_Timer.After then C_Timer.After(secT, function() pcall(fn) end) else pcall(fn) end end
local function stripRealm(name)
    name = sstr(name)
    if not name then return nil end
    local s = (name:match("^([^%-]+)") or name):gsub("^[ \t]+", ""):gsub("[ \t]+$", "")
    return s ~= "" and s or nil
end
local function lowAscii(s) return type(s) == "string" and (s:gsub("[A-Z]", function(c) return string.char(c:byte() + 32) end)) or "" end

function TL.DB()
    local db = type(ns.db) == "table" and ns.db or (TL._tmp or {})
    if db ~= ns.db then TL._tmp = db end
    if type(db.tradeLog) ~= "table" then db.tradeLog = {} end
    local d = db.tradeLog
    if type(d.list) ~= "table" then d.list = {} end
    if d.on == nil then d.on = true end
    if d.mail == nil then d.mail = true end
    if d.guard == nil then d.guard = true end
    if d.sound == nil then d.sound = true end
    if type(d.bigGold) ~= "number" or d.bigGold < 0 then d.bigGold = 100 end
    if type(d.keep) ~= "number" or d.keep < 50 then d.keep = TL.MAX_KEEP end
    return d
end
function TL.On() return TL.DB().on ~= false end
function TL.MailOn() return TL.DB().mail ~= false end
function TL.GuardOn() return TL.DB().guard ~= false end
function TL.SoundOn() return TL.DB().sound ~= false end

function TL.MoneyText(copper, forChat)
    copper = math.floor(tonumber(copper) or 0)
    local neg = copper < 0
    if neg then copper = -copper end
    if copper <= 0 then return forChat and nil or "0" end
    local g, s, c, tr = math.floor(copper / 10000), math.floor(copper / 100) % 100, copper % 100, forChat and CL or L
    local out = ""
    if g > 0 then out = out .. g .. tr("金", "g") end
    if s > 0 then out = out .. (out ~= "" and tr("", " ") or "") .. s .. tr("银", "s") end
    if c > 0 then out = out .. (out ~= "" and tr("", " ") or "") .. c .. tr("铜", "c") end
    return (neg and "-" or "") .. out
end

function TL.MoneyColor(copper)
    copper = math.floor(tonumber(copper) or 0)
    if copper == 0 then return "|cff8888880|r" end
    local neg = copper < 0
    local a = neg and -copper or copper
    local g, s, c, p = math.floor(a / 10000), math.floor(a / 100) % 100, a % 100, {}
    if g > 0 then p[#p + 1] = "|cffffd700" .. g .. L("金", "g") .. "|r" end
    if s > 0 then p[#p + 1] = "|cffc7c7cf" .. s .. L("银", "s") .. "|r" end
    if c > 0 or #p == 0 then p[#p + 1] = "|cffeda55f" .. c .. L("铜", "c") .. "|r" end
    return (neg and "|cffff5555-|r" or "|cff44ee88+|r") .. table.concat(p, "")
end

function TL.TimeText(ts)
    ts = tonumber(ts) or 0
    if ts <= 0 then return "--:--" end
    local s = date and call(date, "%m-%d %H:%M", ts)
    return type(s) == "string" and s or tostring(ts)
end

local function sideSummary(items, money, maxLinks)
    local parts, n = {}, type(items) == "table" and #items or 0
    if n > 0 then
        local show = math.min(maxLinks or 3, n)
        if show <= 0 then
            parts[1] = string.format(CL("%d件物品", "%d item(s)"), n)
        else
            local seg = {}
            for i = 1, show do
                local it = items[i]
                seg[i] = (it.l or ("[" .. (it.n or "?") .. "]")) .. ((tonumber(it.c) or 1) > 1 and ("x" .. it.c) or "")
            end
            parts[1] = table.concat(seg, CL("、", ", ")) .. (n > show and string.format(CL(" 等%d件", " +%d"), n) or "")
        end
    end
    local m = TL.MoneyText(money, true)
    if m then parts[#parts + 1] = m end
    return #parts > 0 and table.concat(parts, CL("，", ", ")) or nil
end

function TL.FormatChat(rec)
    if type(rec) ~= "table" then return nil end
    local who = rec.who or "?"
    local gs, rs = math.min(3, #(rec.give or {})), math.min(2, #(rec.got or {}))
    while true do
        local g, r, s = sideSummary(rec.give, rec.gm, gs), sideSummary(rec.got, rec.rm, rs), nil
        if rec.kind == "mail_out" then
            local cod = (tonumber(rec.cod) or 0) > 0 and (CL("（COD ", " (COD ") .. TL.MoneyText(rec.cod, true) .. CL("）", ")")) or ""
            s = string.format(CL("已寄出邮件给<%s>：%s%s。", "Mailed <%s>: %s%s."), who, g or CL("空邮件", "empty"), cod)
        elseif rec.kind == "mail_in" then
            local cod = (tonumber(rec.cod) or 0) > 0 and (CL("（已付COD ", " (COD ") .. TL.MoneyText(rec.cod, true) .. CL("）", ")")) or ""
            s = string.format(CL("收到来自<%s>的邮件：%s%s。", "Mail from <%s>: %s%s."), who, r or CL("空邮件", "empty"), cod)
        else
            s = string.format(CL("与<%s>的交易%s。", "Trade with <%s> %s. "), who, rec.res == "ok" and CL("成功", "complete") or CL("未完成", "cancelled"))
            if g then s = s .. CL("给予", "Gave ") .. g end
            if r then s = s .. (g and CL("；收到", "; got ") or CL("收到", "Got ")) .. r end
            if rec.ge then s = s .. CL("；第7格[", "; slot7 [") .. rec.ge .. "]" end
            if rec.re then s = s .. CL("；对方第7格[", "; partner slot7 [") .. rec.re .. "]" end
            s = s .. CL("。", ".")
        end
        if #s <= TL.MAX_BYTES then return s end
        if rs > 1 then rs = rs - 1
        elseif gs > 1 then gs = gs - 1
        elseif rs > 0 then rs = 0
        elseif gs > 0 then gs = 0
        else
            local i = TL.MAX_BYTES
            while i > 0 do local b = s:byte(i + 1); if not b or b < 0x80 or b >= 0xC0 then break end; i = i - 1 end
            return s:sub(1, i)
        end
    end
end

function TL.SendRecord(rec, chan)
    if type(rec) ~= "table" then return false, "norec" end
    if (InCombatLockdown and call(InCombatLockdown)) or (C_ChatInfo and C_ChatInfo.InChatMessagingLockdown and call(C_ChatInfo.InChatMessagingLockdown)) then
        return false, "lockdown"
    end
    local text = TL.FormatChat(rec)
    local send = (C_ChatInfo and C_ChatInfo.SendChatMessage) or SendChatMessage
    if not (text and text ~= "" and send) then return false, "empty" end
    chan = chan or "WHISPER"
    if chan == "WHISPER" then
        if not sstr(rec.who) then return false, "nowho" end
        return (pcall(send, text, "WHISPER", nil, rec.who)) and true or false, text
    end
    return (pcall(send, text, chan)) and true or false, text
end

local nextSeq = 1
function TL.AddRecord(rec)
    if type(rec) ~= "table" then return nil end
    local d = TL.DB()
    local now = snum(call(time)) or math.floor(snum(call(GetTime)) or 0)
    rec.id = rec.id or (tostring(now) .. "_" .. tostring(nextSeq)); nextSeq = nextSeq + 1
    rec.at = tonumber(rec.at) or now
    if not rec.zone then
        local z, sub = sstr(call(GetRealZoneText)) or sstr(call(GetZoneText)), sstr(call(GetSubZoneText))
        rec.zone = (z and sub and sub ~= z) and (z .. "-" .. sub) or (z or "")
    end
    rec.gm, rec.rm = math.floor(tonumber(rec.gm) or 0), math.floor(tonumber(rec.rm) or 0)
    rec.give, rec.got = type(rec.give) == "table" and rec.give or {}, type(rec.got) == "table" and rec.got or {}
    table.insert(d.list, 1, rec)
    local cap = math.max(50, tonumber(d.keep) or TL.MAX_KEEP)
    while #d.list > cap do table.remove(d.list) end
    if TL.UI and TL.UI.IsShown and TL.UI.IsShown() and TL.UI.Refresh then pcall(TL.UI.Refresh) end
    return rec
end

function TL.DeleteById(id)
    local list = TL.DB().list
    for i = #list, 1, -1 do
        if list[i] and list[i].id == id then
            table.remove(list, i)
            if TL.UI and TL.UI.IsShown and TL.UI.IsShown() and TL.UI.Refresh then pcall(TL.UI.Refresh) end
            return true
        end
    end
    return false
end

function TL.Purge(mode)
    local list, removed = TL.DB().list, 0
    local cutoff = (snum(call(time)) or 0) - 30 * 86400
    for i = #list, 1, -1 do
        local r = list[i]
        if mode == "all" or (mode == "cancel" and r.kind == "trade" and r.res ~= "ok") or (mode == "old30" and (tonumber(r.at) or 0) < cutoff) then
            table.remove(list, i); removed = removed + 1
        end
    end
    if TL.UI and TL.UI.IsShown and TL.UI.IsShown() and TL.UI.Refresh then pcall(TL.UI.Refresh) end
    return removed
end

function TL.Filter(kind, query, days)
    local list, out = TL.DB().list, {}
    local cut = (tonumber(days) and tonumber(days) > 0) and ((snum(call(time)) or 0) - tonumber(days) * 86400) or 0
    local lq = (type(query) == "string" and query ~= "") and lowAscii(query) or nil
    for _, r in ipairs(list) do
        local okK = (not kind or kind == "all") or (kind == "trade" and r.kind == "trade")
            or (kind == "mail" and (r.kind == "mail_in" or r.kind == "mail_out"))
            or (kind == "gold" and ((tonumber(r.gm) or 0) > 0 or (tonumber(r.rm) or 0) > 0))
        if okK and (cut == 0 or (tonumber(r.at) or 0) >= cut) then
            local hit = not lq
            if not hit then
                for _, s in ipairs({ r.who, r.zone, r.sub, r.ge, r.re }) do
                    if type(s) == "string" and lowAscii(s):find(lq, 1, true) then hit = true; break end
                end
                if not hit then
                    for _, it in ipairs(r.give or {}) do if type(it.n) == "string" and lowAscii(it.n):find(lq, 1, true) then hit = true; break end end
                end
                if not hit then
                    for _, it in ipairs(r.got or {}) do if type(it.n) == "string" and lowAscii(it.n):find(lq, 1, true) then hit = true; break end end
                end
            end
            if hit then out[#out + 1] = r end
        end
    end
    return out
end

function TL.Stats(rows)
    rows = rows or TL.DB().list
    local tot, okN, inM, outM = #rows, 0, 0, 0
    for _, r in ipairs(rows) do
        if r.res == "ok" or r.kind == "mail_in" or r.kind == "mail_out" then
            okN = okN + 1; inM = inM + (tonumber(r.rm) or 0); outM = outM + (tonumber(r.gm) or 0)
        end
    end
    return { count = tot, okCount = okN, inMoney = inM, outMoney = outM, netMoney = inM - outM }
end

function TL.Alert(level, msg)
    if not TL.GuardOn() or not sstr(msg) then return false end
    TL.lastAlert = { level = level, msg = msg, at = snum(call(GetTime)) or 0 }
    if TL.UI and TL.UI.ShowAlert then pcall(TL.UI.ShowAlert, level, msg) end
    if ns.Print then ns.Print((level == "scam" and "|cffff4444" or "|cffffd200") .. L("交易安全提醒：", "Trade Guard: ") .. msg .. "|r") end
    if level == "scam" and TL.SoundOn() and PlaySound then pcall(PlaySound, (SOUNDKIT and SOUNDKIT.RAID_WARNING) or 8959, "Master") end
    return true
end

local FAIL_KEYS = { "ERR_TRADE_BAG_FULL", "ERR_TRADE_TARGET_BAG_FULL", "ERR_TRADE_CANCELLED", "ERR_TRADE_MAX_COUNT_EXCEEDED",
    "ERR_TRADE_TARGET_MAX_COUNT_EXCEEDED", "ERR_TRADE_TARGET_DEAD", "ERR_TRADE_TOO_FAR", "ERR_TRADE_WRONG_REALM", "ERR_TRADE_QUEST_ITEM" }
local TRADE_EVENTS = { "TRADE_PLAYER_ITEM_CHANGED", "TRADE_TARGET_ITEM_CHANGED", "TRADE_MONEY_CHANGED",
    "TRADE_ACCEPT_UPDATE", "TRADE_CLOSED", "UI_INFO_MESSAGE", "UI_ERROR_MESSAGE", "CHAT_MSG_SYSTEM" }

local function readTradeSide(infoF, linkF)
    local list, sig = {}, {}
    for i = 1, TL.SLOTS do
        local name, _, count = call(infoF, i)
        name, count = sstr(name), snum(count)
        if name then
            local link = sstr(call(linkF, i))
            if link and not link:find("|H", 1, true) then link = nil end
            local cnt = (count and count > 0) and math.floor(count) or 1
            list[#list + 1] = { n = name, l = link, c = cnt }
            sig[#sig + 1] = name .. "#" .. cnt
        end
    end
    return list, table.concat(sig, "|")
end

function TL.SnapTrade(checkGuard)
    local c = TL.ctx
    if not c or c.closed then return end
    local prevM, prevSig, prevN = c.gotMoney or 0, c.gotSig or "", #(c.got or {})
    local give = readTradeSide(GetTradePlayerItemInfo, GetTradePlayerItemLink)
    local got, gotSig = readTradeSide(GetTradeTargetItemInfo, GetTradeTargetItemLink)
    local gm, rm = math.floor(snum(call(GetPlayerTradeMoney)) or 0), math.floor(snum(call(GetTargetTradeMoney)) or 0)
    local ge, re = sstr(call(GetTradePlayerItemInfo, TL.ENCH_SLOT)), sstr(call(GetTradeTargetItemInfo, TL.ENCH_SLOT))
    c.give, c.got, c.gotSig, c.giveMoney, c.gotMoney, c.giveEnch, c.gotEnch = give, got, gotSig, gm, rm, ge, re
    if checkGuard and TL.GuardOn() then
        if prevM > 0 and rm < prevM and (c.playerAcceptedOnce or prevM >= 10000) then
            TL.Alert("scam", string.format(L("注意！<%s> 把金币从 %s 改成了 %s！", "ALERT! <%s> lowered gold %s -> %s!"),
                c.who, TL.MoneyText(prevM, true) or "0", TL.MoneyText(rm, true) or "0"))
        elseif c.playerAcceptedOnce and prevN > 0 and gotSig ~= prevSig then
            TL.Alert("scam", string.format(L("注意！你确认后 <%s> 改动了交易栏物品！", "ALERT! <%s> changed items after accept!"), c.who))
        end
        local bigC = (tonumber(TL.DB().bigGold) or 100) * 10000
        if bigC > 0 and gm >= bigC and not c.bigAlerted then
            c.bigAlerted = true
            TL.Alert("warn", string.format(L("大额金币提示：你将给出 %s 给 <%s>，请核对。", "High gold: giving %s to <%s>."), TL.MoneyText(gm, true) or "0", c.who))
        end
        if (ge or re) and not c.enchAlerted then
            c.enchAlerted = true
            TL.Alert("warn", string.format(L("第 7 格「不会被交易」：%s（请核对对象 <%s>）", "Slot 7: %s (verify <%s>)"), ge or re, c.who))
        end
    end
end

function TL.FinishTrade(c, res)
    if not c or c.finished then return false end
    c.finished = true
    if TL.ctx == c then TL.ctx = nil; TL.SyncTradeEvents() end
    if TL.UI and TL.UI.HideAlert then pcall(TL.UI.HideAlert) end
    if not TL.On() then return false end
    if #(c.give or {}) == 0 and #(c.got or {}) == 0 and (c.giveMoney or 0) == 0 and (c.gotMoney or 0) == 0 and not c.giveEnch and not c.gotEnch and res ~= "err" then return false end
    return TL.AddRecord({ kind = "trade", res = res or "cancel", why = c.err, who = c.who or "?",
        give = c.give, got = c.got, gm = c.giveMoney or 0, rm = c.gotMoney or 0, ge = c.giveEnch, re = c.gotEnch })
end

function TL.OnTradeShow()
    local tf = rawget(_G, "TradeFrameRecipientNameText")
    local who = stripRealm(call(GetUnitName, "NPC", true)) or stripRealm(call(UnitName, "NPC")) or (tf and tf.GetText and stripRealm(call(tf.GetText, tf)))
    if not who then TL.ctx = nil; TL.SyncTradeEvents(); return false end
    TL.ctx = { who = who, give = {}, got = {}, gotSig = "", giveMoney = 0, gotMoney = 0 }
    TL.SyncTradeEvents(); TL.SnapTrade(false)
    return true
end

function TL.SnapInbox()
    local snap, n = {}, snum(call(GetInboxNumItems)) or 0
    for i = 1, n do
        local _, _, sender, subject, money, cod, _, cnt = call(GetInboxHeaderInfo, i)
        local items = {}
        if (snum(cnt) or 0) > 0 and GetInboxItem then
            for s = 1, 12 do
                local nm, _, _, ic = call(GetInboxItem, i, s)
                nm = sstr(nm)
                if nm then
                    local lk = GetInboxItemLink and sstr(call(GetInboxItemLink, i, s)) or nil
                    if lk and not lk:find("|H", 1, true) then lk = nil end
                    items[s] = { n = nm, l = lk, c = math.max(1, math.floor(snum(ic) or 1)) }
                end
            end
        end
        snap[i] = { who = stripRealm(sender) or L("未知发件人", "Unknown"), sub = sstr(subject) or "",
            money = math.floor(snum(money) or 0), cod = math.floor(snum(cod) or 0), items = items }
    end
    TL.inboxSnap = snap
    return snap
end
TL.OnMailShow = TL.SnapInbox

local function recordMailIn(idx, money, cod, item)
    if not (TL.On() and TL.MailOn()) then return nil end
    local info = TL.inboxSnap[idx]
    if not info then return nil end
    money, cod = math.floor(tonumber(money) or 0), math.floor(tonumber(cod) or 0)
    if money <= 0 and not item then return nil end
    local now, cur = snum(call(GetTime)) or 0, TL._mailMerge
    if cur and cur.idx == idx and cur.who == info.who and (now - cur.atClock) <= 2.5 then
        local r = cur.rec
        r.rm, r.gm, r.cod = (r.rm or 0) + money, (r.gm or 0) + cod, (r.cod or 0) + cod
        if item then r.got[#r.got + 1] = item end
        cur.atClock = now
        if TL.UI and TL.UI.IsShown and TL.UI.IsShown() and TL.UI.Refresh then pcall(TL.UI.Refresh) end
        return r
    end
    local rec = TL.AddRecord({ kind = "mail_in", res = "ok", who = info.who, sub = info.sub,
        rm = money, gm = cod, cod = cod, got = item and { item } or {}, give = {} })
    TL._mailMerge = { idx = idx, who = info.who, atClock = now, rec = rec }
    return rec
end

function TL.OnSendMail(recipient, subject)
    if not (TL.On() and TL.MailOn()) then return nil end
    local who = stripRealm(recipient)
    if not who then return nil end
    local gm, cod, items = math.floor(snum(call(GetSendMailMoney)) or 0), math.floor(snum(call(GetSendMailCOD)) or 0), {}
    if GetSendMailItem then
        for i = 1, 12 do
            local nm, _, _, cnt = call(GetSendMailItem, i)
            nm = sstr(nm)
            if nm then
                local lk = GetSendMailItemLink and sstr(call(GetSendMailItemLink, i)) or nil
                if lk and not lk:find("|H", 1, true) then lk = nil end
                items[#items + 1] = { n = nm, l = lk, c = math.max(1, math.floor(snum(cnt) or 1)) }
            end
        end
    end
    if gm <= 0 and cod <= 0 and #items == 0 then return nil end
    return TL.AddRecord({ kind = "mail_out", res = "ok", who = who, sub = sstr(subject) or "", gm = gm, rm = 0, cod = cod, give = items, got = {} })
end

local function onTakeInbox(mode, idx, slot)
    idx = snum(idx)
    local info = idx and TL.inboxSnap[idx]
    if not info then return nil end
    if mode == "m" then
        if (info.money or 0) <= 0 then return nil end
        local m = info.money; info.money = 0
        return recordMailIn(idx, m, 0, nil)
    elseif mode == "i" then
        slot = snum(slot)
        local it = slot and info.items[slot]
        if not it then for s, v in pairs(info.items) do slot = s; it = v; break end end
        if not it then return nil end
        info.items[slot] = nil
        local cod = info.cod or 0; info.cod = 0
        return recordMailIn(idx, 0, cod, it)
    end
    local rec
    if (info.money or 0) > 0 then local m = info.money; info.money = 0; rec = recordMailIn(idx, m, 0, nil) end
    local cod = info.cod or 0; info.cod = 0
    for s = 1, 12 do
        local it = info.items[s]
        if it then info.items[s] = nil; rec = recordMailIn(idx, 0, cod, it); cod = 0 end
    end
    return rec
end

if type(hooksecurefunc) == "function" then
    if type(_G.SendMail) == "function" then pcall(hooksecurefunc, "SendMail", function(r, s) pcall(TL.OnSendMail, r, s) end) end
    if type(_G.TakeInboxMoney) == "function" then pcall(hooksecurefunc, "TakeInboxMoney", function(i) pcall(onTakeInbox, "m", i) end) end
    if type(_G.TakeInboxItem) == "function" then pcall(hooksecurefunc, "TakeInboxItem", function(i, s) pcall(onTakeInbox, "i", i, s) end) end
    if type(_G.AutoLootMailItem) == "function" then pcall(hooksecurefunc, "AutoLootMailItem", function(i) pcall(onTakeInbox, "a", i) end) end
end

local ev = CreateFrame("Frame")
TL.ev = ev
function TL.SyncTradeEvents()
    local busy = TL.ctx ~= nil
    for _, e in ipairs(TRADE_EVENTS) do
        if busy then pcall(ev.RegisterEvent, ev, e) else pcall(ev.UnregisterEvent, ev, e) end
    end
end
for _, e in ipairs({ "TRADE_SHOW", "MAIL_SHOW", "MAIL_INBOX_UPDATE" }) do pcall(ev.RegisterEvent, ev, e) end
ev:SetScript("OnEvent", function(_, e, a1, a2)
    pcall(function()
        if e == "TRADE_SHOW" then TL.OnTradeShow(); return
        elseif e == "MAIL_SHOW" or e == "MAIL_INBOX_UPDATE" then TL.SnapInbox(); return end
        local c = TL.ctx
        if not c then return end
        if e == "TRADE_PLAYER_ITEM_CHANGED" or e == "TRADE_TARGET_ITEM_CHANGED" or e == "TRADE_MONEY_CHANGED" then
            if not c.both then TL.SnapTrade(true) end
        elseif e == "TRADE_ACCEPT_UPDATE" then
            local p, t = snum(a1), snum(a2)
            if p == 1 then c.playerAcceptedOnce = true end
            TL.SnapTrade(true); c.both = (p == 1 and t == 1) or nil
        elseif e == "UI_INFO_MESSAGE" or e == "CHAT_MSG_SYSTEM" or e == "UI_ERROR_MESSAGE" then
            local msg = sstr((e == "CHAT_MSG_SYSTEM") and a1 or a2)
            if not msg then return end
            if e ~= "UI_ERROR_MESSAGE" and type(_G.ERR_TRADE_COMPLETE) == "string" and msg == _G.ERR_TRADE_COMPLETE then
                TL.FinishTrade(c, "ok")
            else
                for _, k in ipairs(FAIL_KEYS) do if type(_G[k]) == "string" and msg == _G[k] then c.err = msg; break end end
            end
        elseif e == "TRADE_CLOSED" then
            if c.closed then return end
            c.closed = true
            after(c.both and not c.err and 0.5 or 0.8, function()
                if TL.ctx == c then TL.FinishTrade(c, c.err and "err" or (c.both and "ok" or "cancel")) end
            end)
        end
    end)
end)

ns.ExtraSlash = ns.ExtraSlash or {}
local function onSlash(rest, rawRest)
    local a = tostring(rawRest or rest or ""):gsub("^[ \t]+", ""):gsub("[ \t]+$", "")
    local low = lowAscii(a)
    if low == "off" or a == "关" or a == "关闭" then TL.DB().on = false; if ns.Print then ns.Print(L("交易助手：已暂停记录", "Trade Helper: paused")) end; return
    elseif low == "on" or a == "开" or a == "开启" then TL.DB().on = true; if ns.Print then ns.Print(L("交易助手：已开启记录", "Trade Helper: on")) end; return
    elseif low == "test" or a == "测试" or a == "模拟" then
        TL.AddRecord({ kind = "trade", res = "ok", who = L("铁壁 战士", "Ironwall Tank"), give = { { n = L("强效石盾药水", "Greater Stoneshield Potion"), c = 5 } }, got = {}, gm = 0, rm = 250000 })
        if TL.UI and TL.UI.Show then TL.UI.Show() end; return
    end
    if TL.UI and TL.UI.Toggle then TL.UI.Toggle() end
end
for _, cmd in ipairs({ "交易", "交易助手", "交易记录", "trade", "tradelog" }) do ns.ExtraSlash[cmd] = onSlash end
