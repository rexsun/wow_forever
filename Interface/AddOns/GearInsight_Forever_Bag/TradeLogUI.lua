-- 无限「交易助手」界面（TL.UI，12-23）：纯 UIParent 独立弹窗 + 防骗浮条（⛔ 不碰暴雪交易/邮箱框体，不建 OnUpdate）
local _, ns = ...; ns = _G.GearInsightForever or ns
local TL = ns and ns.TradeLog
if not TL or TL.UI then return end

local L = function(a, b) return ns.L and ns.L(a, b) or a end
local U = { ROWS = 12 }
TL.UI = U

local win, alertBar, copyBox
local curKind, curDays, curQuery, curOffset, purgeAt = "all", 0, "", 0, 0

local function mkBtn(p, txt, w, h, fn)
    local b = (ns.Button and ns.Button(p, txt, w, h)) or CreateFrame("Button", nil, p, "UIPanelButtonTemplate")
    b:SetSize(w, h); b:SetText(txt)
    if b.RegisterForClicks then pcall(b.RegisterForClicks, b, "LeftButtonUp") end
    if fn then b:SetScript("OnClick", fn) end
    return b
end

local function solid(p, r, g, b, a)
    local t = p:CreateTexture(nil, "BACKGROUND")
    if t.SetColorTexture then t:SetColorTexture(r, g, b, a or 1) end
    return t
end

local function drag(f)
    f:EnableMouse(true); f:SetMovable(true); f:SetClampedToScreen(true); f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", f.StartMoving); f:SetScript("OnDragStop", f.StopMovingOrSizing)
end

-- ---------- 安全提醒浮条（锚定 UIParent）----------
function U.ShowAlert(level, msg)
    if not alertBar then
        local f = CreateFrame("Frame", "GIFTradeGuardAlert", UIParent)
        f:SetSize(460, 36); f:SetPoint("TOP", UIParent, "TOP", 0, -110); f:SetFrameStrata("DIALOG")
        f.bg = solid(f, 0.2, 0.04, 0.04, 0.94); f.bg:SetAllPoints()
        f.bar = f:CreateTexture(nil, "BORDER"); f.bar:SetPoint("TOPLEFT"); f.bar:SetPoint("TOPRIGHT"); f.bar:SetHeight(2)
        f.txt = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        f.txt:SetPoint("LEFT", 10, 0); f.txt:SetPoint("RIGHT", -28, 0); f.txt:SetJustifyH("LEFT")
        mkBtn(f, "X", 20, 20, function() f:Hide() end):SetPoint("RIGHT", -6, 0)
        f:Hide(); alertBar = f
    end
    local scam = level == "scam"
    if alertBar.bg.SetColorTexture then alertBar.bg:SetColorTexture(scam and 0.28 or 0.16, scam and 0.04 or 0.12, 0.04, 0.95) end
    if alertBar.bar.SetColorTexture then alertBar.bar:SetColorTexture(1, scam and 0.25 or 0.78, scam and 0.25 or 0.15, 1) end
    alertBar.txt:SetText((scam and "|cffff5555" or "|cffffd200") .. tostring(msg or "") .. "|r")
    alertBar:Show()
    return alertBar
end
function U.HideAlert() if alertBar then alertBar:Hide() end end
function U.AlertBar() return alertBar end

-- ---------- 复制弹窗 ----------
function U.ShowCopy(text)
    if not copyBox then
        local f = CreateFrame("Frame", "GIFTradeCopyBox", UIParent)
        f:SetSize(430, 114); f:SetPoint("CENTER", UIParent, "CENTER", 0, 60); f:SetFrameStrata("FULLSCREEN_DIALOG"); drag(f)
        if ns.W and ns.W.SkinPanel then ns.W.SkinPanel(f) else solid(f, 0.06, 0.07, 0.10, 0.96):SetAllPoints() end
        f:CreateFontString(nil, "OVERLAY", "GameFontNormal"):SetPoint("TOPLEFT", 12, -10)
        mkBtn(f, "X", 20, 20, function() f:Hide() end):SetPoint("TOPRIGHT", -6, -6)
        local eb = CreateFrame("EditBox", nil, f, "InputBoxTemplate")
        eb:SetSize(400, 24); eb:SetPoint("TOPLEFT", 14, -36); eb:SetAutoFocus(true)
        eb:SetScript("OnEscapePressed", function() f:Hide() end)
        f.eb = eb
        mkBtn(f, L("关闭", "Close"), 70, 22, function() f:Hide() end):SetPoint("BOTTOMRIGHT", -12, 10)
        if type(UISpecialFrames) == "table" then table.insert(UISpecialFrames, "GIFTradeCopyBox") end
        copyBox = f
    end
    copyBox.eb:SetText(tostring(text or "")); copyBox:Show()
    if copyBox.eb.HighlightText then copyBox.eb:HighlightText() end
    if copyBox.eb.SetFocus then copyBox.eb:SetFocus() end
    return copyBox
end

local function kindTag(rec)
    if rec.kind == "mail_in" then return "|cff66ccff[" .. L("收邮", "In") .. "]|r"
    elseif rec.kind == "mail_out" then return "|cffcc99ff[" .. L("发邮", "Out") .. "]|r"
    elseif rec.res ~= "ok" then return "|cffff6666[" .. L("取消", "Fail") .. "]|r"
    end
    return "|cff33ff99[" .. L("交易", "Trd") .. "]|r"
end

local function brief(rec)
    local p = {}
    local g, r = rec.give or {}, rec.got or {}
    if #g > 0 then p[#p + 1] = "|cffffaa66" .. L("给", "O:") .. (g[1].n or "?") .. ((g[1].c or 1) > 1 and ("x" .. g[1].c) or "") .. (#g > 1 and ("+" .. (#g - 1)) or "") .. "|r" end
    if #r > 0 then p[#p + 1] = "|cff66ee99" .. L("收", "I:") .. (r[1].n or "?") .. ((r[1].c or 1) > 1 and ("x" .. r[1].c) or "") .. (#r > 1 and ("+" .. (#r - 1)) or "") .. "|r" end
    if rec.ge or rec.re then p[#p + 1] = "|cffccbbff7:" .. (rec.ge or rec.re) .. "|r" end
    if #p == 0 and rec.sub and rec.sub ~= "" then return "|cffaaaaaa" .. rec.sub .. "|r" end
    if #p == 0 then return (rec.gm > 0 or rec.rm > 0) and ("|cffcccccc" .. L("纯金币", "Gold") .. "|r") or "|cff777777--|r" end
    return table.concat(p, " ")
end

local function onRowEnter(self)
    local rec = rawget(self, "rec")
    if not (rec and GameTooltip) then return end
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:AddLine(kindTag(rec) .. " " .. (rec.who or "?") .. "  |cff999999" .. TL.TimeText(rec.at) .. "|r", 1, 1, 1)
    if rec.zone and rec.zone ~= "" then GameTooltip:AddLine(rec.zone, 0.72, 0.76, 0.82) end
    if rec.sub and rec.sub ~= "" then GameTooltip:AddLine(rec.sub, 0.85, 0.85, 0.95) end
    if rec.why and rec.why ~= "" then GameTooltip:AddLine(rec.why, 1, 0.45, 0.45) end
    if (rec.gm or 0) > 0 or #(rec.give or {}) > 0 then
        GameTooltip:AddLine(L("给出：", "Gave:"), 1, 0.75, 0.4)
        if (rec.gm or 0) > 0 then GameTooltip:AddLine("  " .. TL.MoneyColor(-rec.gm), 1, 1, 1) end
        for _, it in ipairs(rec.give or {}) do GameTooltip:AddLine("  " .. (it.l or ("[" .. (it.n or "?") .. "]")) .. ((it.c or 1) > 1 and (" x" .. it.c) or ""), 1, 1, 1) end
    end
    if (rec.rm or 0) > 0 or #(rec.got or {}) > 0 then
        GameTooltip:AddLine(L("收到：", "Got:"), 0.4, 0.95, 0.6)
        if (rec.rm or 0) > 0 then GameTooltip:AddLine("  " .. TL.MoneyColor(rec.rm), 1, 1, 1) end
        for _, it in ipairs(rec.got or {}) do GameTooltip:AddLine("  " .. (it.l or ("[" .. (it.n or "?") .. "]")) .. ((it.c or 1) > 1 and (" x" .. it.c) or ""), 1, 1, 1) end
    end
    if rec.ge or rec.re then GameTooltip:AddLine(L("第7格：", "Slot 7: ") .. (rec.ge or rec.re), 0.8, 0.75, 1) end
    GameTooltip:Show()
end
local function onRowLeave() if GameTooltip then GameTooltip:Hide() end end

local function onRowAct(self)
    local rec = rawget(self:GetParent(), "rec")
    if not rec then return end
    local act = self._act
    if act == "w" then
        local ok, res = TL.SendRecord(rec, "WHISPER")
        if ns.Print then ns.Print(ok and (L("已发回执给 ", "Sent to ") .. (rec.who or "?")) or (L("发送失败：", "Failed: ") .. tostring(res))) end
    elseif act == "c" then
        U.ShowCopy(TL.FormatChat(rec) or "")
    elseif act == "d" then
        TL.DeleteById(rec.id)
    end
end

local function onFilterClick(self)
    if self._days ~= nil then curDays = self._days else curKind = self._kind end
    curOffset = 0; U.Refresh()
end

local function onPurgeClick(self)
    local mode = self._mode
    if mode == "all" then
        local t = (GetTime and GetTime()) or 0
        if t - purgeAt > 4 then
            purgeAt = t
            if ns.Print then ns.Print(L("4 秒内再点一次「清空全部」确认", "Click again within 4s to confirm")) end
            return
        end
        purgeAt = 0
    end
    local n = TL.Purge(mode)
    if ns.Print then ns.Print(string.format(L("已清理 %d 条记录", "Removed %d records"), n)) end
end

local function build()
    if win then return win end
    local f = CreateFrame("Frame", "GIFTradeLogFrame", UIParent, BackdropTemplateMixin and "BackdropTemplate" or nil)
    f:SetSize(670, 440); f:SetPoint("CENTER", UIParent, "CENTER", 0, 20); f:SetFrameStrata("HIGH"); drag(f)
    if ns.W and ns.W.SkinPanel then ns.W.SkinPanel(f) else solid(f, 0.05, 0.06, 0.09, 0.96):SetAllPoints() end

    local ttl = f:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    ttl:SetPoint("TOPLEFT", 14, -10); ttl:SetText("|cff33ff99GI|r " .. L("交易助手（交易 + 邮件记录）", "Trade Helper"))
    mkBtn(f, "X", 22, 22, function() f:Hide() end):SetPoint("TOPRIGHT", -8, -8)

    local sumBg = CreateFrame("Frame", nil, f)
    sumBg:SetPoint("TOPLEFT", 10, -34); sumBg:SetSize(650, 26)
    solid(sumBg, 0.09, 0.11, 0.16, 0.85):SetAllPoints()
    f.sumTxt = sumBg:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    f.sumTxt:SetPoint("LEFT", 8, 0); f.sumTxt:SetWidth(470); f.sumTxt:SetJustifyH("LEFT")

    f.dayBtns = {}
    for i, opt in ipairs({ { 7, L("近7天", "7d") }, { 1, L("今天", "1d") }, { 0, L("全部", "All") } }) do
        local b = mkBtn(sumBg, opt[2], 48, 20, onFilterClick)
        b._days = opt[1]; b:SetPoint("RIGHT", -6 - (i - 1) * 52, 0)
        f.dayBtns[i] = b
    end

    f.kindBtns = {}
    for i, kd in ipairs({ { "all", L("全部", "All") }, { "trade", L("交易", "Trade") }, { "mail", L("邮件", "Mail") }, { "gold", L("金币", "Gold") } }) do
        local b = mkBtn(f, kd[2], 54, 22, onFilterClick)
        b._kind = kd[1]; b:SetPoint("TOPLEFT", 10 + (i - 1) * 58, -65)
        f.kindBtns[i] = b
    end

    local sb = CreateFrame("EditBox", nil, f, "InputBoxTemplate")
    sb:SetSize(195, 20); sb:SetPoint("TOPLEFT", 252, -66); sb:SetAutoFocus(false)
    sb:SetScript("OnTextChanged", function(self) curQuery = self:GetText() or ""; curOffset = 0; U.Refresh() end)
    sb:SetScript("OnEscapePressed", sb.ClearFocus)
    f.search = sb
    mkBtn(f, L("清空", "Clr"), 44, 20, function() sb:SetText(""); curQuery = ""; curOffset = 0; U.Refresh() end):SetPoint("LEFT", sb, "RIGHT", 4, 0)

    f.rows = {}
    for i = 1, U.ROWS do
        local r = CreateFrame("Frame", nil, f)
        r:SetSize(650, 24); r:SetPoint("TOPLEFT", 10, -93 - (i - 1) * 25); r:EnableMouse(true)
        solid(r, 0.08, 0.09, 0.13, (i % 2 == 0) and 0.65 or 0.42):SetAllPoints()
        r:SetScript("OnEnter", onRowEnter); r:SetScript("OnLeave", onRowLeave)
        r.tm = r:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall"); r.tm:SetPoint("LEFT", 4, 0); r.tm:SetWidth(68); r.tm:SetJustifyH("LEFT")
        r.tag = r:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall"); r.tag:SetPoint("LEFT", 72, 0); r.tag:SetWidth(42); r.tag:SetJustifyH("LEFT")
        r.who = r:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall"); r.who:SetPoint("LEFT", 116, 0); r.who:SetWidth(114); r.who:SetJustifyH("LEFT")
        r.items = r:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall"); r.items:SetPoint("LEFT", 232, 0); r.items:SetWidth(214); r.items:SetJustifyH("LEFT")
        r.gold = r:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall"); r.gold:SetPoint("LEFT", 448, 0); r.gold:SetWidth(98); r.gold:SetJustifyH("RIGHT")
        if r.who.SetWordWrap then r.who:SetWordWrap(false); r.items:SetWordWrap(false) end
        r.bWh = mkBtn(r, L("密", "W"), 26, 20, onRowAct); r.bWh._act = "w"; r.bWh:SetPoint("RIGHT", -68, 0)
        local bCp = mkBtn(r, L("复", "C"), 26, 20, onRowAct); bCp._act = "c"; bCp:SetPoint("RIGHT", -38, 0)
        local bDl = mkBtn(r, L("删", "X"), 26, 20, onRowAct); bDl._act = "d"; bDl:SetPoint("RIGHT", -8, 0)
        f.rows[i] = r
    end

    f.empty = f:CreateFontString(nil, "OVERLAY", "GameFontDisable")
    f.empty:SetPoint("CENTER", f, "CENTER", 0, 10); f.empty:SetText(L("暂无交易或邮件记录", "No records yet"))

    f:EnableMouseWheel(true)
    f:SetScript("OnMouseWheel", function(_, d) curOffset = math.max(0, curOffset - (d > 0 and 3 or -3)); U.Refresh() end)

    local pb = mkBtn(f, "<", 24, 20, function() curOffset = math.max(0, curOffset - U.ROWS); U.Refresh() end)
    pb:SetPoint("BOTTOMLEFT", 10, 36)
    f.pageTxt = f:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall"); f.pageTxt:SetPoint("LEFT", pb, "RIGHT", 6, 0); f.pageTxt:SetWidth(86)
    mkBtn(f, ">", 24, 20, function() curOffset = curOffset + U.ROWS; U.Refresh() end):SetPoint("LEFT", f.pageTxt, "RIGHT", 2, 0)

    f.guardBtn = mkBtn(f, "", 88, 20, function() TL.DB().guard = not TL.GuardOn(); U.Refresh() end); f.guardBtn:SetPoint("BOTTOMLEFT", 10, 10)
    f.mailBtn = mkBtn(f, "", 88, 20, function() TL.DB().mail = not TL.MailOn(); U.Refresh() end); f.mailBtn:SetPoint("LEFT", f.guardBtn, "RIGHT", 6, 0)
    f.rcptBtn = mkBtn(f, "", 104, 20, function() if ns.TradeReceipt then ns.TradeReceipt.SetOn(not ns.TradeReceipt.On()) end; U.Refresh() end); f.rcptBtn:SetPoint("LEFT", f.mailBtn, "RIGHT", 6, 0)

    local po = mkBtn(f, L("清30天", "30d"), 64, 20, onPurgeClick); po._mode = "old30"; po:SetPoint("BOTTOMRIGHT", -160, 10)
    local pc = mkBtn(f, L("清取消", "Fail"), 64, 20, onPurgeClick); pc._mode = "cancel"; pc:SetPoint("BOTTOMRIGHT", -90, 10)
    local pa = mkBtn(f, L("清空全部", "Clear"), 74, 20, onPurgeClick); pa._mode = "all"; pa:SetPoint("BOTTOMRIGHT", -10, 10)

    if type(UISpecialFrames) == "table" then table.insert(UISpecialFrames, "GIFTradeLogFrame") end
    f:Hide(); win = f; U.frame = f
    return f
end

function U.Refresh()
    if not win then return end
    local rows = TL.Filter(curKind, curQuery, curDays)
    local st = TL.Stats(rows)
    curOffset = math.min(curOffset, math.max(0, #rows - U.ROWS))
    win.sumTxt:SetText(string.format(L("共 %d 笔 · 收 %s · 支 %s · 净 %s", "%d · +%s / %s / %s"),
        st.count, TL.MoneyColor(st.inMoney), TL.MoneyColor(-st.outMoney), TL.MoneyColor(st.netMoney)))
    for _, b in ipairs(win.kindBtns) do b:SetAlpha(b._kind == curKind and 1 or 0.6) end
    for _, b in ipairs(win.dayBtns) do b:SetAlpha(b._days == curDays and 1 or 0.6) end
    win.empty:SetShown(#rows == 0)
    for i = 1, U.ROWS do
        local r, rec = win.rows[i], rows[curOffset + i]
        r.rec = rec
        if rec then
            r.tm:SetText(TL.TimeText(rec.at)); r.tag:SetText(kindTag(rec)); r.who:SetText(rec.who or "?"); r.items:SetText(brief(rec))
            local net = (tonumber(rec.rm) or 0) - (tonumber(rec.gm) or 0)
            r.gold:SetText(net ~= 0 and TL.MoneyColor(net) or "|cff666666--|r")
            r.bWh:SetShown(rec.kind == "trade" and rec.res == "ok")
            r:Show()
        else
            r:Hide()
        end
    end
    win.pageTxt:SetText(string.format("%d/%d (%d)", math.floor(curOffset / U.ROWS) + 1, math.max(1, math.ceil(#rows / U.ROWS)), #rows))
    win.guardBtn:SetText(TL.GuardOn() and ("|cff33ff99" .. L("防骗:开", "Guard:ON") .. "|r") or ("|cff888888" .. L("防骗:关", "Guard:OFF") .. "|r"))
    win.mailBtn:SetText(TL.MailOn() and ("|cff33ff99" .. L("邮件:开", "Mail:ON") .. "|r") or ("|cff888888" .. L("邮件:关", "Mail:OFF") .. "|r"))
    local trOn = ns.TradeReceipt and ns.TradeReceipt.On and ns.TradeReceipt.On() or false
    win.rcptBtn:SetText(trOn and ("|cff33ff99" .. L("自动回执:开", "AutoW:ON") .. "|r") or ("|cff888888" .. L("自动回执:关", "AutoW:OFF") .. "|r"))
end

function U.Show() local f = build(); f:Show(); U.Refresh(); return f end
function U.Hide() if win then win:Hide() end end
function U.IsShown() return win and win:IsShown() and true or false end
function U.Toggle() if U.IsShown() then U.Hide(); return false end; U.Show(); return true end
