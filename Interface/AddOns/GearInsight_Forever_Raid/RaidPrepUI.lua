-- 无限「团本」页签：团员 · 开团前一天备战自检 —— 界面（R.Prep.UI，12-20）
--   · 团本页第 8 段「备战」（区域 650 × 432），第一次点开才建，0 闲置开销
--   · 另含：① 24 小时登录温和提醒条（ShowBanner）② 开银行自动取货提醒条（RefreshBankStrip）③ 一键复制群报备弹窗（ShowCopy）
--   ⛔ 不建 OnUpdate、不自动发言、不改暴雪函数
local _, ns = ...; ns = _G.GearInsightForever or ns
local L = function(cn, en) return ns.L(cn, en) end
local R = ns.Raid
local P = R and R.Prep
if not P or P.UI then return end
local API = R.API

local U = {}
P.UI = U

local page, banner, bankStrip, copyBox
local ROWS = 14
U.offset = 0

local function call(o, m, ...) if o and o[m] then return pcall(o[m], o, ...) end end
local function fs(parent, x, y, w, tmpl, wrap)
    local s = parent:CreateFontString(nil, "OVERLAY", tmpl or "GameFontHighlightSmall")
    s:SetPoint("TOPLEFT", x, y); s:SetWidth(w); s:SetJustifyH("LEFT")
    if s.SetWordWrap then s:SetWordWrap(wrap and true or false) end
    return s
end
local function btn(parent, w, text, fn)
    local b = ns.Button and ns.Button(parent, text, w, 22) or CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
    if not ns.Button then b:SetSize(w, 22); b:SetText(text) end
    b:SetScript("OnClick", fn)
    return b
end
local function solid(parent, r, g, b, a)
    local t = parent:CreateTexture(nil, "BACKGROUND")
    if t.SetColorTexture then t:SetColorTexture(r, g, b, a) end
    return t
end
local function setTip(frame, title, fn)
    frame:SetScript("OnEnter", function(self)
        if not GameTooltip then return end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:AddLine(title, 1, 0.82, 0)
        local lines = type(fn) == "function" and fn(self) or fn
        for _, l in ipairs(lines or {}) do GameTooltip:AddLine(l, 1, 1, 1, true) end
        GameTooltip:Show()
    end)
    frame:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
end

-- ---------- 一键复制群报备窗 ----------
function U.ShowCopy(text)
    if not copyBox then
        local f = CreateFrame("Frame", nil, UIParent)
        f:SetSize(460, 88); f:SetPoint("CENTER", 0, 120)
        call(f, "SetFrameStrata", "DIALOG")
        local bg = solid(f, 0.08, 0.09, 0.12, 0.96); bg:SetAllPoints()
        local bd = f:CreateTexture(nil, "BORDER")
        if bd.SetColorTexture then bd:SetColorTexture(0.9, 0.72, 0.2, 0.75) end
        bd:SetPoint("TOPLEFT", 0, 0); bd:SetPoint("TOPRIGHT", 0, 0); bd:SetHeight(2)
        f.title = fs(f, 10, -10, 390, "GameFontNormal")
        f.title:SetText(L("按 Ctrl+C 复制发到微信 / QQ 群（自动关闭）", "Press Ctrl+C to copy for group chat"))
        f.cls = R.TextButton(f, "×", 22, 20); f.cls:SetPoint("TOPRIGHT", -6, -6)
        f.cls:SetScript("OnClick", function() f:Hide() end)
        local eb = CreateFrame("EditBox", nil, f, "InputBoxTemplate")
        eb:SetSize(436, 24); eb:SetPoint("TOPLEFT", 12, -36)
        call(eb, "SetAutoFocus", true)
        eb:SetScript("OnEscapePressed", function() f:Hide() end)
        eb:SetScript("OnKeyUp", function(self, key)
            if (key == "C" or key == "c") and IsControlKeyDown and IsControlKeyDown() then f:Hide() end
        end)
        f.eb = eb
        f.hint = fs(f, 12, -64, 436, "GameFontHighlightSmall")
        f.hint:SetText(L("|cff999999纯文本、不含插件名，复制后直接粘贴发群即可。|r", "|cff999999Plain text, no addon tag.|r"))
        copyBox = f
    end
    copyBox.eb:SetText(tostring(text or ""))
    copyBox:Show()
    call(copyBox.eb, "SetFocus")
    call(copyBox.eb, "HighlightText")
    return copyBox
end

-- ---------- 24 小时前登录温和提醒条 ----------
function U.ShowBanner(nr, ev)
    if not (nr and ev) then return end
    if not banner then
        local f = CreateFrame("Frame", nil, UIParent)
        f:SetSize(490, 56); f:SetPoint("TOP", 0, -110)
        call(f, "SetFrameStrata", "DIALOG")
        local bg = solid(f, 0.08, 0.10, 0.14, 0.94); bg:SetAllPoints()
        local top = f:CreateTexture(nil, "BORDER")
        if top.SetColorTexture then top:SetColorTexture(1, 0.82, 0.15, 0.9) end
        top:SetPoint("TOPLEFT", 0, 0); top:SetPoint("TOPRIGHT", 0, 0); top:SetHeight(2)
        f.t1 = fs(f, 10, -8, 320, "GameFontNormal")
        f.t2 = fs(f, 10, -28, 320, "GameFontHighlightSmall")
        f.open = btn(f, 76, L("立即核对", "Check"), function()
            f:Hide()
            if R.Page and R.Page.Open then R.Page.Open("prep") end
        end)
        f.open:SetPoint("RIGHT", -84, 0)
        f.no = btn(f, 74, L("今日不提", "Dismiss"), function() P.DismissToday() end)
        f.no:SetPoint("RIGHT", -6, 0)
        banner = f
    end
    local hrs = math.max(1, math.floor((nr.left or 0) / 3600 + 0.5))
    banner.t1:SetText(string.format(L("开团前备战提醒：%s（约 %d 小时后）", "Pre-raid prep: %s (~%dh left)"), nr.title or P.RaidName(nr.raid), hrs))
    local notes = {}
    if ev.missCnt > 0 then notes[#notes + 1] = string.format(L("|cffff6060缺买 %d 项|r", "|cffff6060%d missing|r"), ev.missCnt) end
    if #ev.bankPickup > 0 then notes[#notes + 1] = string.format(L("|cffffd200银行待取 %d 项|r", "|cffffd200%d in bank|r"), #ev.bankPickup) end
    if ev.totalCost > 0 then notes[#notes + 1] = L("预估 ", "est. ") .. P.MoneyText(ev.totalCost) end
    if ev.dur and ev.dur.st ~= "ok" then notes[#notes + 1] = string.format(L("耐久 %d%%", "dur %d%%"), ev.dur.minPct) end
    banner.t2:SetText(table.concat(notes, " · "))
    banner:Show()
    return banner
end
function U.HideBanner() if banner then banner:Hide() end end
function U.Banner() return banner end

-- ---------- 开银行自动取货提醒条 ----------
function U.RefreshBankStrip()
    if not P.DB().bankAlert then U.HideBankStrip(); return end
    local d = P.DB()
    local nr = P.NextRaid()
    local raid = (nr and nr.left <= P.BANK_WIN and nr.raid) or d.raid
    local ev = P.Evaluate(raid, d.tier, d.buf)
    if #(ev.bankPickup or {}) == 0 then
        U.HideBankStrip()
        return
    end
    if not bankStrip then
        local f = CreateFrame("Frame", nil, UIParent)
        f:SetSize(460, 52)
        call(f, "SetFrameStrata", "DIALOG")
        local bg = solid(f, 0.10, 0.11, 0.06, 0.94); bg:SetAllPoints()
        local top = f:CreateTexture(nil, "BORDER")
        if top.SetColorTexture then top:SetColorTexture(1, 0.78, 0.12, 0.95) end
        top:SetPoint("TOPLEFT", 0, 0); top:SetPoint("TOPRIGHT", 0, 0); top:SetHeight(2)
        f.t1 = fs(f, 10, -7, 412, "GameFontNormal")
        f.t2 = fs(f, 10, -25, 440, "GameFontHighlightSmall", true)
        f.cls = R.TextButton(f, "×", 20, 20); f.cls:SetPoint("TOPRIGHT", -4, -4)
        f.cls:SetScript("OnClick", function() f:Hide() end)
        bankStrip = f
    end
    bankStrip:ClearAllPoints()
    local bf = rawget(_G, "BankFrame")
    if bf and bf.IsShown and bf:IsShown() then
        bankStrip:SetPoint("BOTTOMLEFT", bf, "TOPLEFT", 0, 6)
    else
        bankStrip:SetPoint("TOP", UIParent, "TOP", 0, -64)
    end
    bankStrip.t1:SetText(string.format(L("团本银行取货提醒（%s）· 从银行取出以下 %d 项：", "Bank pickup (%s) · Take %d items:"), P.RaidName(raid), #ev.bankPickup))
    local parts = {}
    for i = 1, math.min(6, #ev.bankPickup) do
        local x = ev.bankPickup[i]
        parts[#parts + 1] = "|cffffd200" .. x.name .. "×" .. x.take .. "|r"
    end
    if #ev.bankPickup > 6 then parts[#parts + 1] = string.format(L("等 %d 项", "+%d"), #ev.bankPickup) end
    bankStrip.t2:SetText(table.concat(parts, "、"))
    bankStrip:Show()
    return bankStrip
end
function U.HideBankStrip() if bankStrip then bankStrip:Hide() end end
function U.BankStrip() return bankStrip end

-- ---------- 定时菜单 ----------
local function pickSchedule(anchor)
    local sc = P.DB().sched or {}
    local items = {}
    for _, day in ipairs(P.DAYS) do
        local label = day.k == 0 and L("关闭每周定时提醒", "Disable weekly schedule")
            or string.format(L("每%s 20:00 开团（提前 24h 提醒）", "Every %s 20:00 (24h alert)"), L(day.cn, day.en))
        local mark = (tonumber(sc.day) or 0) == day.k and "|cff33ff99[*]|r " or "    "
        items[#items + 1] = { text = mark .. label, fn = function() P.SetSchedule(day.k, 20, 0); U.Refresh() end }
    end
    if ns.PopMenu then ns.PopMenu(anchor, L("开团前 24 小时提醒时间", "Weekly 24h reminder"), items)
    else P.SetSchedule(((tonumber(sc.day) or 0) + 1) % 8, 20, 0); U.Refresh() end
end

-- ---------- 主页面（团本 → 备战，650 × 432）----------
local CHAN_TAG = {
    ah     = { "[AH]", "66bbff", "拍卖行可买" },
    vendor = { "[商]", "33ff99", "附近商人可买" },
    self   = { "[自]", "c080ff", "职业自备" },
}

local function rowTip(self)
    local it = self.item
    if not it then return {} end
    local ct = CHAN_TAG[it.buyWhere] or CHAN_TAG.ah
    local out = {
        string.format(L("渠道：%s", "Source: %s"), ct[3]),
        string.format(L("建议数量：%d ｜ 随身包：%d ｜ 银行：%d", "Need: %d | Bag: %d | Bank: %d"), it.need, it.bag, it.bank),
    }
    if it.st == "bank" then
        out[#out + 1] = string.format(L("|cffffd200已存银行：开团前记得从银行取出 %d 个！|r", "|cffffd200Stored in bank: take %d before raid!|r"), it.take)
    elseif it.st == "miss" then
        out[#out + 1] = string.format(L("|cffff6060还缺买：%d 个|r", "|cffff6060Need to buy: %d|r"), it.miss)
    else
        out[#out + 1] = L("|cff33ff99随身背包已齐备|r", "|cff33ff99Ready in bags|r")
    end
    if it.cost and it.cost > 0 then
        out[#out + 1] = L("预估补齐花费：", "Est. cost: ") .. P.MoneyText(it.cost)
    end
    if it.noteCN and it.noteCN ~= "" then
        out[#out + 1] = "|cff999999" .. L(it.noteCN, it.noteEN or it.noteCN) .. "|r"
    end
    return out
end

local function build(host)
    if page then return page end
    local p = CreateFrame("Frame", nil, host)
    p:SetSize(650, 432); p:SetPoint("TOPLEFT", 0, 0)
    page = p
    p.head = fs(p, 4, -2, 644, "GameFontNormal")

    -- Row 1 控制栏（y = -22）
    local ry = -22
    p.raidBtn = btn(p, 78, "", function()
        local d = P.DB()
        for i, r in ipairs(P.RAIDS) do
            if r.k == d.raid then d.raid = P.RAIDS[(i % #P.RAIDS) + 1].k; break end
        end
        U.offset = 0; U.Refresh()
    end)
    p.raidBtn:SetPoint("TOPLEFT", 0, ry)
    p.tierBtn = btn(p, 62, "", function()
        local d = P.DB(); d.tier = (d.tier % 3) + 1; U.offset = 0; U.Refresh()
    end)
    p.tierBtn:SetPoint("LEFT", p.raidBtn, "RIGHT", 3, 0)
    p.bufBtn = btn(p, 56, "", function()
        local d = P.DB(); d.buf = (d.buf % 3) + 1; U.offset = 0; U.Refresh()
    end)
    p.bufBtn:SetPoint("LEFT", p.tierBtn, "RIGHT", 3, 0)
    p.schedBtn = btn(p, 96, "", function(self) pickSchedule(self) end)
    p.schedBtn:SetPoint("LEFT", p.bufBtn, "RIGHT", 3, 0)
    setTip(p.schedBtn, L("开团前 24 小时提醒闹钟", "24h Pre-Raid Schedule"), {
        L("若导入了排团名单会自动按名单开打时间提醒；散人也可手动设每周固定开团日。", "Auto-uses roster start time if imported; or pick a weekly day."),
    })
    p.copyBtn = btn(p, 86, L("复制群报备", "Copy report"), function()
        U.ShowCopy(P.CopyText(P.last or P.Evaluate()))
    end)
    p.copyBtn:SetPoint("LEFT", p.schedBtn, "RIGHT", 3, 0)
    p.listBtn = btn(p, 78, L("购物清单", "Shop list"), function()
        local SP = ns.Supply
        if SP and SP.CanList and SP.CanList() and SP.MakeList and P.last then
            local ev = P.last
            local okR, rows = pcall(SP.Rows, ev.cls, ev.spec, ev.raid, ev.tier, P.TotalCount, SP.Price, ev.buf, true)
            if okR and type(rows) == "table" then
                local n = SP.MakeList(rows, false)
                R.Print(n and n > 0 and string.format(L("备战：已生成 Auctionator 缺口购物清单（%d 项）", "Prep: created Auctionator list (%d items)"), n)
                    or L("备战：拍卖行缺口已清空，无需生成清单", "Prep: no AH items missing"))
            end
        else
            R.Print(L("备战：安装 Auctionator 拍卖插件后可一键生成购物清单", "Prep: install Auctionator for shopping lists"))
        end
    end)
    p.listBtn:SetPoint("LEFT", p.copyBtn, "RIGHT", 3, 0)
    p.refBtn = btn(p, 52, L("刷新", "Refresh"), function() U.Refresh() end)
    p.refBtn:SetPoint("LEFT", p.listBtn, "RIGHT", 3, 0)
    p.syncBtn = btn(p, 82, "", function()
        local d = P.DB(); d.guildSync = not d.guildSync
        if d.guildSync then P.SyncGuild(P.last, true) end
        U.Refresh()
    end)
    p.syncBtn:SetPoint("LEFT", p.refBtn, "RIGHT", 3, 0)
    setTip(p.syncBtn, L("公会静默备战同步（默认关）", "Silent Guild Sync (off by default)"), function()
        local rd, tot = P.GuildReadyCount(P.DB().raid)
        return {
            L("开启后将你的备战进度以插件消息静默同步给公会在线成员/团长（不发聊天）。", "Silently shares your prep progress with online guildmates (no chat)."),
            string.format(L("已收到同公会备战回报：%d 人（全齐 %d 人）", "Guild prep reports received: %d (%d ready)"), tot, rd),
        }
    end)

    -- 五维体检概览
    p.h1 = fs(p, 4, -48, 644, "GameFontHighlightSmall")
    p.h2 = fs(p, 4, -66, 468, "GameFontHighlightSmall")
    p.remBtn = btn(p, 84, "", function()
        local d = P.DB(); d.remind = not d.remind; U.Refresh()
    end)
    p.remBtn:SetPoint("TOPLEFT", 476, -63)
    p.bkBtn = btn(p, 86, "", function()
        local d = P.DB(); d.bankAlert = not d.bankAlert; U.Refresh()
    end)
    p.bkBtn:SetPoint("TOPLEFT", 564, -63)

    -- 表头
    local thBg = solid(p, 1, 1, 1, 0.08)
    thBg:SetPoint("TOPLEFT", 0, -88); thBg:SetSize(650, 17)
    fs(p, 6, -90, 326, "GameFontNormalSmall"):SetText(L("物资名称（[AH]拍卖行 · [商]附近商人 · [自]职业自备）", "Item ([AH] / [Vendor] / [Self])"))
    fs(p, 336, -90, 66, "GameFontNormalSmall"):SetText(L("随身包", "In Bag"))
    fs(p, 404, -90, 64, "GameFontNormalSmall"):SetText(L("银行", "Bank"))
    fs(p, 472, -90, 174, "GameFontNormalSmall"):SetText(L("状态 / 操作", "Status / Action"))

    -- 14 行物资列表
    p.rows = {}
    for i = 1, ROWS do
        local r = CreateFrame("Frame", nil, p)
        r:SetSize(648, 20); r:SetPoint("TOPLEFT", 0, -106 - (i - 1) * 21)
        r.bg = solid(r, 1, 1, 1, (i % 2 == 0) and 0.03 or 0.06); r.bg:SetAllPoints()
        r.name = fs(r, 6, -3, 326)
        r.bag = fs(r, 336, -3, 66)
        r.bank = fs(r, 404, -3, 64)
        r.st = fs(r, 472, -3, 128)
        r.pin = R.TextButton(r, L("|cff33ff99指路|r", "|cff33ff99Pin|r"), 42, 18)
        r.pin:SetPoint("RIGHT", -4, 0)
        r.pin:SetScript("OnClick", function(self)
            local it = self.item
            if it and ns.Supply and ns.Supply.PinVendor then ns.Supply.PinVendor(it.id, it.vKind) end
        end)
        r.pin:Hide()
        r:EnableMouse(true)
        setTip(r, L("开团前备战物资明细", "Pre-Raid Supply Details"), rowTip)
        r:Hide()
        p.rows[i] = r
    end

    p.foot = fs(p, 4, -406, 644, "GameFontHighlightSmall")
    p.foot:SetText(L("|cff999999输入 /gi prep 随时核对；距开团 24 小时内登录主城温和提醒，开银行自动提示取货。|r",
        "|cff999999Type /gi prep anytime; 24h rest-area reminder & automatic bank pickup alert.|r"))

    if p.EnableMouseWheel then p:EnableMouseWheel(true) end
    p:SetScript("OnMouseWheel", function(_, delta)
        U.offset = math.max(0, (U.offset or 0) + (delta > 0 and -3 or 3))
        U.Refresh()
    end)
    return p
end

function U.Refresh()
    local p = page
    if not (p and p:IsShown()) then return end
    local d = P.DB()
    local ev = P.Evaluate(d.raid, d.tier, d.buf)
    if d.guildSync then pcall(P.SyncGuild, ev, false) end

    local cdTxt = ""
    if ev.nextRaid then
        local hrs = math.floor((ev.nextRaid.left or 0) / 3600 + 0.5)
        cdTxt = string.format(L("  ·  |cffffd200距 %s 约 %d 小时|r", "  ·  |cffffd200%s in ~%dh|r"), ev.nextRaid.title, hrs)
    else
        cdTxt = L("  ·  |cff999999手动备战自检|r", "  ·  |cff999999Manual prep check|r")
    end
    p.head:SetText(string.format(L("团员开团前备战自检 · %s（%s · %s）%s", "Pre-Raid Prep · %s (%s · %s)%s"),
        P.RaidName(ev.raid), P.TierName(ev.tier), P.BufName(ev.buf), cdTxt))
    p.raidBtn:SetText(P.RaidName(ev.raid))
    p.tierBtn:SetText(P.TierName(ev.tier) .. L("档", ""))
    p.bufBtn:SetText(P.BufName(ev.buf))
    local sDay = tonumber(d.sched and d.sched.day) or 0
    p.schedBtn:SetText(sDay > 0 and string.format(L("定时:%s%d点", "%s %d:00"), P.DayName(sDay), tonumber(d.sched.hour) or 20) or L("定时:关", "Sched:OFF"))
    p.syncBtn:SetText(d.guildSync and L("|cff33ff99公会同步:开|r", "|cff33ff99Sync:ON|r") or L("公会同步:关", "Sync:OFF"))
    p.remBtn:SetText(d.remind and L("|cff33ff9924h提醒:开|r", "|cff33ff9924h:ON|r") or L("24h提醒:关", "24h:OFF"))
    p.bkBtn:SetText(d.bankAlert and L("|cff33ff99银行取货:开|r", "|cff33ff99Bank:ON|r") or L("银行取货:关", "Bank:OFF"))

    -- 五维体检线 1
    local pCol = ev.missCnt == 0 and "33ff99" or (ev.pct >= 60 and "ffd200" or "ff6060")
    local dCol = ev.dur.st == "ok" and "33ff99" or (ev.dur.st == "warn" and "ffd200" or "ff6060")
    local sCol = ev.slots.st == "ok" and "33ff99" or (ev.slots.st == "warn" and "ffd200" or "ff6060")
    local kStr = ""
    if ev.keyItem then
        local kc = ev.keyItem.st == "ok" and ("|cff33ff99" .. ev.keyItem.name .. L("已随身|r", " OK|r"))
            or ev.keyItem.st == "bank" and ("|cffffd200" .. ev.keyItem.name .. L("在银行!|r", " IN BANK!|r"))
            or ("|cffff6060缺" .. ev.keyItem.name .. "!|r")
        kStr = L("  入场：", "  Key: ") .. kc
    end
    p.h1:SetText(string.format(L("物资：|cff%s%d/%d (%d%%)|r（缺买 %d · |cffffd200银行待取 %d|r）  耐久：|cff%s%d%%|r  空格：|cff%s%d格|r%s",
        "Supplies: |cff%s%d/%d (%d%%)|r (buy %d · |cffffd200bank %d|r)  Dur: |cff%s%d%%|r  Bag: |cff%s%d|r%s"),
        pCol, ev.readyCnt, ev.totalItems, ev.pct, ev.missCnt, #ev.bankPickup, dCol, ev.dur.minPct, sCol, ev.slots.free, kStr))

    -- 费用线 2
    local costStr
    if ev.missCnt == 0 then
        costStr = L("|cff33ff99所有备战物资已买齐（不需额外花钱）|r", "|cff33ff99All supplies owned!|r")
    else
        costStr = string.format(L("补齐预估：AH %s + 商店 %s（身上 %s · %s）", "Est.: AH %s + Vendor %s (Have %s · %s)"),
            P.MoneyText(ev.ahCost), P.MoneyText(ev.vendorCost), P.MoneyText(ev.money),
            ev.goldShort and L("|cffff6060金币不足!|r", "|cffff6060Short!|r") or L("|cff33ff99够用|r", "|cff33ff99OK|r"))
    end
    p.h2:SetText(costStr)

    -- 列表排序：缺买(红) → 存银行待取(黄) → 已齐(绿)
    local ORD = { miss = 1, bank = 2, ok = 3 }
    local sorted = {}
    for _, it in ipairs(ev.items) do sorted[#sorted + 1] = it end
    table.sort(sorted, function(a, b)
        if ORD[a.st] ~= ORD[b.st] then return ORD[a.st] < ORD[b.st] end
        return tostring(a.name) < tostring(b.name)
    end)
    local maxOff = math.max(0, #sorted - ROWS)
    U.offset = math.min(U.offset or 0, maxOff)
    for i = 1, ROWS do
        local r = p.rows[i]
        local it = sorted[U.offset + i]
        r.item = it; r.pin.item = it
        if it then
            local ct = CHAN_TAG[it.buyWhere] or CHAN_TAG.ah
            r.name:SetText("|cff" .. ct[2] .. ct[1] .. "|r " .. it.name)
            local bCol = it.bag >= it.need and "33ff99" or (it.bag > 0 and "ffd200" or "ff6060")
            r.bag:SetText("|cff" .. bCol .. it.bag .. "/" .. it.need .. "|r")
            r.bank:SetText(it.bank > 0 and ("|cffffd200" .. it.bank .. "|r") or "|cff6666660|r")
            if it.st == "ok" then
                if r.bg.SetColorTexture then r.bg:SetColorTexture(0.08, 0.32, 0.14, 0.22) end
                r.st:SetText(L("|cff33ff99已齐|r", "|cff33ff99Ready|r"))
            elseif it.st == "bank" then
                if r.bg.SetColorTexture then r.bg:SetColorTexture(0.45, 0.36, 0.05, 0.28) end
                r.st:SetText(string.format(L("|cffffd200银行待取 %d|r", "|cffffd200Bank: take %d|r"), it.take))
            else
                if r.bg.SetColorTexture then r.bg:SetColorTexture(0.45, 0.08, 0.08, 0.25) end
                r.st:SetText(string.format(L("|cffff6060还缺 %d|r", "|cffff6060Need %d|r"), it.miss))
            end
            r.pin:SetShown(it.buyWhere == "vendor" and it.st == "miss" and ns.Supply ~= nil and ns.Supply.PinVendor ~= nil)
            r:Show()
        else
            r:Hide()
        end
    end
end

function U.Show(host)
    local p = build(host)
    p:Show()
    U.Refresh()
end
function U.Hide() if page then page:Hide() end end
function U.IsShown() return page ~= nil and page:IsShown() or false end
function U.Page() return page end
