-- 无限「团本」页签：金团账本 · 从 BGNext 导入（12-10，HOLD）
-- 用户 12-10（截图 = 金团账本段 开始一场 / << >> / 上传）：「可以读取bg next插件数据，选择上传，弹出链接，后面可以展示到小程序」
--   · 点「从 BGNext 导入」才读 BGNext 的存档全局 BiaoGe（玩家自己记的账）；⛔ 登录 / 进副本 / 打开页面都不读、不自动传
--     （页面刷新只看 rawget(_G, "BiaoGe") 是不是表，用来决定按钮亮不亮；不碰表里任何字段）
--   · 只读：⛔ 不改 BiaoGe 的任何字段、不调 BGNext 的任何函数
--   · 选一场 → 转成 GI 自己的一场（ns.db.goldRun，src = "bgn"）→ 弹出现有的「上传」框（导出串 + 网址）；⛔ 插件不联网
--   · BGNext 的代码 / 界面 / 文案是 All rights reserved：这里只按它存档里的字段名读数据，读取逻辑、界面、文字都是自己写的
-- BiaoGe 存档里一场账的形状（按字段读，读不懂的行跳过）：
--   BiaoGe[副本键] = { boss1 … bossN（各首领）, boss(N+1) 杂项, boss(N+2) 罚款, boss(N+3) 支出, boss(N+4) 总览, auctionLog = { 拍卖记录 } }
--   行 = zhuangbei<i>（物品链接 / 文字）· maijia<i>（买家）· jine<i>（金额，字符串或数字）；总览 jine4 = 分钱人数
--   → 成交（有物品链接 + 金额）= ~I；杂项 / 罚款里没物品的收入 = 其他收入（计入总收入，不进 ~I）；支出 = ~S；
--     分金名单 BGNext 没有 → 在队里 = 当前团队每人 1 份，不在队里 = 留空、按它记的分钱人数算每份
local _, ns = ...; ns = _G.GearInsightForever or ns
local API = ns.Raid.API
local L = function(a, b) return ns.L(a, b) end
local GR = ns.GoldRun

local B = {}
GR.BGN = B
B.MAXROW = 40     -- 每格最多读几行
B.MAXLIST = 12    -- 列表最多列几场（新的在前）
B.TXT = 40        -- 网站单个文字字段最多 40 字
-- 《无限》团本：副本键 → { instanceID, 首领数, 中文名 }（游戏数据；名字优先用 GetRealZoneText）
B.KNOWN = {
    UBRSforever = { 229, 9, "黑石塔上层", "Upper Blackrock Spire" },
    BDforever = { 3052, 8, "深穴", "Barrow Deeps" },
    HSforever = { 2981, 13, "海加尔峰", "Hyjal Summit" },
    ONYforever = { 249, 1, "奥妮克希亚的巢穴", "Onyxia's Lair" },
}

local short = ns.Raid.Short
local function pass(ok, ...) if ok then return ... end end
local function call(f, ...) if type(f) ~= "function" then return nil end return pass(pcall(f, ...)) end

-- 有没有 BGNext 的存档全局（只看类型，不读字段）
function B.Present() return type(rawget(_G, "BiaoGe")) == "table" end
function B.Allowed() return GR.On() and GR.Opt("bgn") and true or false end

-- 文字：去颜色码 / 超链接外壳 / 首尾空白；按 UTF-8 字符截到 n 个
local function plain(v)
    if type(v) == "number" then v = tostring(v) end
    if type(v) ~= "string" then return "" end
    v = v:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|cn[^:|]*:", ""):gsub("|r", ""):gsub("|H.-|h(.-)|h", "%1"):gsub("[\r\n\t]+", " ")
    return (v:gsub("^%s+", ""):gsub("%s+$", ""))
end
local function cut(s, n)
    n = n or B.TXT
    local out, k = {}, 0
    for ch in s:gmatch("[%z\1-\127\194-\244][\128-\191]*") do
        k = k + 1
        if k > n then break end
        out[k] = ch
    end
    return table.concat(out)
end
B.Plain, B.Cut = plain, cut
local function person(v) return cut(short(plain(v))) end
local function itemOf(v)
    if type(v) == "number" then return GR.ItemID(v), nil end
    if type(v) ~= "string" or not v:find("item:", 1, true) then return nil end
    local link = v:match("(|c[^|]*|Hitem:[^|]+|h[^|]*|h|r)") or v:match("(|Hitem:[^|]+|h[^|]*|h)")
    return GR.ItemID(v), link
end

-- 这一份账的格子布局：M = 罚款格号（1 … M-1 = 首领 + 杂项，M+1 = 支出，M+2 = 总览）
function B.Layout(fb)
    local k = B.KNOWN[fb]
    -- BGNext 运行时表里有这个副本的格子数就以它为准（它以后加首领也跟得上）；没有再用自己记的首领数；都没有 = 不列
    local bg = rawget(_G, "BG")
    local mb = type(bg) == "table" and type(bg.Maxb) == "table" and tonumber(bg.Maxb[fb]) or nil
    if mb and mb >= 2 and mb <= 60 then return { M = mb, z = k and k[1] or 0 } end
    if k then return { M = k[2] + 2, z = k[1] } end
    return nil
end

-- 读一份账 → bill = { fb, z, ts, items = { { id, b, gold, link } }, inc = { { n, gold } }, spend = { { n, gold } }, nfix, unsold }
function B.Read(fb, t, root, hist)
    local lay = B.Layout(fb)
    if not (lay and type(t) == "table") then return nil end
    local M = lay.M
    local bill = { fb = fb, z = lay.z, items = {}, inc = {}, spend = {}, unsold = 0, hist = hist }
    local t0
    local function tm(v) v = tonumber(v); if v and v > 1e9 and (not t0 or v < t0) then t0 = v end end
    -- 拍卖记录：买家空着的成交行按「同物品 + 同金额」补买家（一条记录只补一次）
    local pool = {}
    if type(t.auctionLog) == "table" then
        for _, a in ipairs(t.auctionLog) do
            if type(a) == "table" then
                tm(a.time)
                local id, g, b = (itemOf(a.zhuangbei)), GR.Gold(a.jine), person(a.maijia)
                if id and g and b ~= "" then pool[#pool + 1] = { id = id, g = g, b = b } end
            end
        end
    end
    local function take(id, g, b)
        for k, p in ipairs(pool) do
            if p.id == id and p.g == g and (b == nil or p.b == b) then table.remove(pool, k); return p.b end
        end
    end
    local rows = {}
    for b = 1, M - 1 do
        local x = t["boss" .. b]
        if type(x) == "table" then
            for i = 1, B.MAXROW do
                local lt = x["loot" .. i]
                if type(lt) == "table" then for _, l in ipairs(lt) do if type(l) == "table" then tm(l.time) end end end
                local z, jn = x["zhuangbei" .. i], x["jine" .. i]
                if z ~= nil or jn ~= nil then rows[#rows + 1] = { z = z, b = person(x["maijia" .. i]), g = GR.Gold(jn) } end
            end
        end
    end
    -- 先把有买家的成交从拍卖记录里划掉，剩下的再补给没买家的
    for _, r in ipairs(rows) do
        r.id, r.link = itemOf(r.z)
        if r.id and r.g and r.b ~= "" then take(r.id, r.g, r.b) end
    end
    for _, r in ipairs(rows) do
        if r.id then
            if r.g and r.b == "" then r.b = take(r.id, r.g) or "" end
            if r.g and (r.g > 0 or r.b ~= "") then
                bill.items[#bill.items + 1] = { id = r.id, b = r.b, gold = r.g, link = r.link }
            else
                bill.unsold = bill.unsold + 1
            end
        elseif r.g and r.g > 0 then
            local n = plain(r.z)
            bill.inc[#bill.inc + 1] = { n = cut(n ~= "" and n or L("杂项", "Misc")), gold = r.g }
        end
    end
    -- 罚款（收入）
    local f = t["boss" .. M]
    if type(f) == "table" then
        for i = 1, B.MAXROW do
            local g = GR.Gold(f["jine" .. i])
            if g and g > 0 then
                local why, who = plain(f["zhuangbei" .. i]), person(f["maijia" .. i])
                local n = L("罚款", "Fine") .. (why ~= "" and (" " .. why) or "") .. (who ~= "" and (" " .. who) or "")
                bill.inc[#bill.inc + 1] = { n = cut(n), gold = g }
            end
        end
    end
    local income = 0
    for _, x in ipairs(bill.items) do income = income + x.gold end
    for _, x in ipairs(bill.inc) do income = income + x.gold end
    bill.t = income
    -- 支出：金额空着、名目里写了「N%」的按总收入算
    local s = t["boss" .. (M + 1)]
    if type(s) == "table" then
        for i = 1, B.MAXROW do
            local n = plain(s["zhuangbei" .. i])
            local g = GR.Gold(s["jine" .. i])
            if not g then
                local pct = tonumber(n:match("(%d+%.?%d*)%%"))
                if pct then g = math.floor(income * pct / 100) end
            end
            if g and g > 0 then bill.spend[#bill.spend + 1] = { n = cut(n ~= "" and n or L("支出", "Cost")), gold = g } end
        end
    end
    local sum = t["boss" .. (M + 2)]
    local nf = type(sum) == "table" and GR.Shares(sum.jine4) or nil
    bill.nfix = nf and nf > 0 and nf or nil
    -- 时间：BGNext 当前结算的开始时间（同一个副本键）> 旧版历史键里的时间 > 账里最早的拾取 / 拍卖时间
    local st = type(root) == "table" and type(root.BGNext) == "table" and root.BGNext.currentSettlement
    if not hist and type(st) == "table" and st.sourceFb == fb and tonumber(st.startedAt) then bill.ts = tonumber(st.startedAt) end
    if not bill.ts and hist then
        local d = tostring(hist):match("^(%d+)")
        if d and #d >= 10 then
            bill.ts = call(time, { year = 2000 + tonumber(d:sub(1, 2)), month = tonumber(d:sub(3, 4)), day = tonumber(d:sub(5, 6)),
                hour = tonumber(d:sub(7, 8)), min = tonumber(d:sub(9, 10)) or 0 })
        end
    end
    bill.ts = bill.ts or t0
    return bill
end

function B.HasContent(b) return #b.items > 0 or #b.inc > 0 or #b.spend > 0 end

-- 列出 BGNext 里有内容的账（只在玩家点按钮后调）；返回 list 或 nil, "none"
function B.List()
    local root = rawget(_G, "BiaoGe")
    if type(root) ~= "table" then return nil, "none" end
    local out = {}
    local function add(fb, t, hist)
        if type(fb) == "string" and type(t) == "table" and type(t.boss1) == "table" then
            local ok, bill = pcall(B.Read, fb, t, root, hist)
            if ok and bill and B.HasContent(bill) then out[#out + 1] = bill end
        end
    end
    for fb, t in pairs(root) do add(fb, t) end
    -- 原版 BiaoGe 留下的历史账（BiaoGe.History[副本键][时间键] = 一整份账），有就一起列
    local h = root.History
    if type(h) == "table" then
        for fb, list in pairs(h) do
            if type(list) == "table" then for k, t in pairs(list) do add(fb, t, tostring(k)) end end
        end
    end
    table.sort(out, function(a, b)
        if (a.ts or 0) ~= (b.ts or 0) then return (a.ts or 0) > (b.ts or 0) end
        return tostring(a.fb) .. tostring(a.hist) < tostring(b.fb) .. tostring(b.hist)
    end)
    while #out > B.MAXLIST do table.remove(out) end
    return out
end

function B.ZoneName(bill)
    local k = B.KNOWN[bill.fb]
    local zn = bill.z and bill.z > 0 and call(GetRealZoneText, bill.z) or nil
    if type(zn) ~= "string" or zn == "" or (ns.Secret and ns.Secret(zn)) then zn = k and L(k[3], k[4]) or bill.fb end
    return cut(zn)
end
function B.Key(bill) return tostring(bill.fb) .. "@" .. tostring(bill.hist or bill.ts or "?") end

local function copy(list)
    local o = {}
    for i, x in ipairs(list) do local y = {}; for k, v in pairs(x) do y[k] = v end; o[i] = y end
    return o
end

-- 导入：转成 GI 的一场，放到最前面并选中；同一份账再导一次 = 覆盖上次导入的那场（不重复）
function B.Import(bill)
    if type(bill) ~= "table" then return nil end
    local d = GR.DB()
    local now = API.now()
    local key = B.Key(bill)
    local old
    for i, r in ipairs(d.runs) do
        if r.src == "bgn" and r.srcKey == key then old = r; table.remove(d.runs, i); break end
    end
    local ts = bill.ts or now
    local run = { id = old and old.id or now, at = ts, d = (date or os.date)("%Y%m%d", ts), z = bill.z or 0, zn = B.ZoneName(bill),
        g = cut(plain(call(GetGuildInfo, "player"))), r = cut(plain(call(GetRealmName))), l = API.me(),
        items = copy(bill.items), spend = copy(bill.spend), inc = copy(bill.inc), ppl = {}, pending = {}, nfix = bill.nfix, src = "bgn", srcKey = key }
    if not old then while GR.Find(run.id) do run.id = run.id + 1 end end
    if API.inGroup() then
        for _, n in ipairs((GR.GroupNames())) do run.ppl[#run.ppl + 1] = { n = n, s = 1 } end
        run.grp = true
    elseif old and #(old.ppl or {}) > 0 then
        run.ppl = old.ppl
    end
    table.insert(d.runs, 1, run)
    while #d.runs > GR.KEEP do table.remove(d.runs) end
    d.cur = run.id
    return run
end

-- 一行列表文字
function B.Line(bill)
    local when = bill.ts and (date or os.date)("%m-%d %H:%M", bill.ts) or L("时间不详", "no date")
    return string.format(L("%s  %s  · 成交 %d 件 · 总收入 %d 金 · 支出 %d 项%s", "%s  %s  · %d sales · income %dg · %d costs%s"),
        B.ZoneName(bill), when, #bill.items, bill.t or 0, #bill.spend, bill.hist and L("  |cff999999（旧版历史）|r", "  |cff999999(old history)|r") or "")
end

-- 导入后的提示（打在自己的聊天框，不发到任何频道）
function B.Note(run, bill)
    local inc = 0
    for _, x in ipairs(run.inc or {}) do inc = inc + (tonumber(x.gold) or 0) end
    local parts = { string.format(L("金团：已从 BGNext 导入 %s %s（成交 %d 件）", "Gold run: imported %s %s from BGNext (%d sales)"), run.zn, run.d, #run.items) }
    if bill and bill.unsold > 0 then parts[#parts + 1] = string.format(L("没成交的 %d 件没导", "%d unsold skipped"), bill.unsold) end
    if inc > 0 then parts[#parts + 1] = string.format(L("杂项 / 罚款等其他收入 %d 金已计入总收入", "other income %dg included"), inc) end
    if run.grp then
        parts[#parts + 1] = string.format(L("分金名单 = 当前队伍 %d 人每人 1 份（BGNext 记的分钱人数 %s），不对就在账本里改", "payouts = current group (%d), edit if needed (BGNext split count %s)"),
            #run.ppl, run.nfix and GR.FmtShares(run.nfix) or "?")
    elseif #run.ppl == 0 then
        parts[#parts + 1] = string.format(L("BGNext 没有逐人分金名单：按它记的分钱人数 %s 算每份；要逐人记，进团后点「刷新团员」", "no payout list in BGNext: per-share uses its split count %s"),
            run.nfix and GR.FmtShares(run.nfix) or "0")
    end
    return table.concat(parts, L("；", "; "))
end

-- ---------- 选一场的弹框 ----------
local W = function() return ns.W end
local dlg
local function fs(parent, x, y, w, tmpl)
    local s = parent:CreateFontString(nil, "OVERLAY", tmpl or "GameFontHighlightSmall")
    s:SetPoint("TOPLEFT", x, y); s:SetWidth(w); s:SetJustifyH("LEFT")
    return s
end
local function paint(r, on)
    if r.bg.SetColorTexture then r.bg:SetColorTexture(on and 0.2 or 1, on and 0.6 or 1, on and 1 or 1, on and 0.25 or ((r.k % 2 == 0) and 0.03 or 0.06)) end
end
function B.Refresh()
    if not dlg then return end
    local list = dlg.list or {}
    for i, r in ipairs(dlg.rows) do
        local b = list[i]
        r.bill = b
        if b then
            r.t:SetText((dlg.sel == i and "|cff66bbff> |r" or "") .. B.Line(b))
            paint(r, dlg.sel == i)
            r:Show()
        else r:Hide() end
    end
    local b = dlg.sel and list[dlg.sel]
    dlg.go:SetEnabled(b ~= nil)
    if #list == 0 then
        dlg.info:SetText(L("|cffff9900BGNext 里没找到有内容的账（成交 / 支出都是空的）。在 BGNext 里记完账再来导入。|r", "|cffff9900No ledger with content found in BGNext.|r"))
    elseif b then
        local inc = 0
        for _, x in ipairs(b.inc) do inc = inc + x.gold end
        dlg.info:SetText(string.format(L("选中：成交 %d 件（没成交 %d 件不导）· 其他收入 %d 金 · 支出 %d 项 · 分钱人数 %s。\n分金名单：%s",
            "Selected: %d sales (%d unsold skipped) · other income %dg · %d costs · split count %s.\nPayouts: %s"),
            #b.items, b.unsold, inc, #b.spend, b.nfix and GR.FmtShares(b.nfix) or "?",
            API.inGroup() and L("用当前队伍，每人 1 份（导入后能改）", "current group, 1 share each") or L("BGNext 没有逐人名单，按分钱人数算每份", "none in BGNext; per-share uses split count")))
    else
        dlg.info:SetText(L("|cff999999点一行选中这场，再点「导入并生成上传串」。|r", "|cff999999Click a row, then Import.|r"))
    end
end

function B.Open()
    if not B.Allowed() then return nil end
    if not B.Present() then ns.Raid.Print(L("金团：没检测到 BGNext", "Gold run: BGNext not detected")); return nil end
    local Wd = W()
    if not dlg then
        dlg = Wd.Panel("GearInsightForeverGoldBGN", UIParent, 600, 420, L("从 BGNext 导入金团账", "Import from BGNext"))
        if Wd.Draggable then Wd.Draggable(dlg) end
        dlg:SetPoint("CENTER", 0, 40); dlg:SetFrameStrata("DIALOG")
        local body = dlg.body
        dlg.t1 = fs(body, 0, 0, 572)
        if dlg.t1.SetWordWrap then dlg.t1:SetWordWrap(true) end
        dlg.t1:SetText(L("读你在 BGNext 里自己记的账（只读，不改它的数据）。选一场 → 存进 GI 金团账本，并给出上传用的导出串和网址。|cff999999插件不联网、不自动上传。|r",
            "Reads your own BGNext ledger (read-only). Pick one → saved to the GI ledger, then shows the export string and URL. |cff999999The addon never uploads.|r"))
        dlg.rows = {}
        for i = 1, B.MAXLIST do
            local r = CreateFrame("Button", nil, body)
            r:SetSize(572, 20); r:SetPoint("TOPLEFT", 0, -36 - (i - 1) * 21)
            r.k = i
            r.bg = r:CreateTexture(nil, "BACKGROUND"); r.bg:SetAllPoints()
            r.t = fs(r, 4, -4, 564)
            if r.t.SetWordWrap then r.t:SetWordWrap(false) end
            r:SetScript("OnClick", function(self) if self.bill then dlg.sel = self.k; B.Refresh() end end)
            dlg.rows[i] = r
        end
        dlg.info = fs(body, 0, -294, 572)
        if dlg.info.SetWordWrap then dlg.info:SetWordWrap(true) end
        dlg.go = ns.Button and ns.Button(body, L("导入并生成上传串", "Import"), 160, 22) or CreateFrame("Button", nil, body, "UIPanelButtonTemplate")
        if not ns.Button then dlg.go:SetSize(160, 22); dlg.go:SetText(L("导入并生成上传串", "Import")) end
        dlg.go:SetPoint("BOTTOMRIGHT", body, "BOTTOMRIGHT", 0, 0)
        dlg.go:SetScript("OnClick", function() B.Pick(dlg.sel) end)
    end
    -- ⛔ 只有这里（玩家点了按钮）才读 BiaoGe
    dlg.list = B.List() or {}
    dlg.sel = #dlg.list == 1 and 1 or nil
    B.Refresh()
    dlg:Show()
    return dlg
end

function B.Pick(i)
    local bill = dlg and dlg.list and dlg.list[i]
    if not bill then return nil end
    local run = B.Import(bill)
    if not run then return nil end
    dlg:Hide()
    ns.Raid.Print(B.Note(run, bill))
    if GR.UI then
        GR.UI.view = "items"; GR.UI.edit = nil
        if GR.UI.Refresh then pcall(GR.UI.Refresh) end
        if GR.UI.OpenUpload then GR.UI.OpenUpload() end
    end
    return run
end
B._dlg = function() return dlg end
