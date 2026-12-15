-- 无限「团本」页签：金团账本 · 页面（12-09，HOLD）—— 逻辑 / 导出串在 GoldRun.lua
--   区域 650 × 432（RaidPage.lua 给 host）：
--     顶：这一场（副本 · 日期 · 团长）+ 按钮 开始一场 · ◀ ▶ 换场 · 刷新团员 · 删这场 · 上传 ·（设置打开时）发到团队
--     一行结算：总收入 · 支出 · 净 · 份数 · 每份（自动算）
--     分段：拍卖成交 / 支出 / 分金名单；列表每行「改」「删」（分金名单是「−」「+」改份数）；底下一行表单 添加 / 保存
--     拍卖成交时右边「待拍」：团队拾取消息里的紫色物品（设置开关，只列不定价），点一下填进表单
--   物品格：把背包里的物品拖进来 / 光标在格子里时 Shift 点物品 / 直接输物品 ID 都行
--   ⛔ 列表只按录入顺序，不按金额 / 花费排序（不出「谁花得最多」）；⛔ 不自动发言
local _, ns = ...; ns = _G.GearInsightForever or ns
local L = function(a, b) return ns.L(a, b) end
local GR = ns.GoldRun
local U = {}
GR.UI = U
U.view = "items"   -- items / spend / ppl
U.edit = nil       -- 正在改第几行

local page, upF, pickF
local ROWS = 12

local function btn(parent, w, text, h)
    local b = ns.Button and ns.Button(parent, text, w, h or 22) or CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
    if not ns.Button then b:SetSize(w, h or 22); b:SetText(text) end
    return b
end
local function fs(parent, x, y, w, tmpl)
    local s = parent:CreateFontString(nil, "OVERLAY", tmpl or "GameFontHighlightSmall")
    s:SetPoint("TOPLEFT", x, y); s:SetWidth(w); s:SetJustifyH("LEFT")
    if s.SetWordWrap then s:SetWordWrap(false) end
    return s
end
local function edit(parent, w, x, y)
    local e = CreateFrame("EditBox", nil, parent, "InputBoxTemplate")
    e:SetSize(w, 20); e:SetPoint("TOPLEFT", x, y); e:SetAutoFocus(false)
    e:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
    return e
end
local function tip(b, title, line)
    b:SetScript("OnEnter", function(self)
        if not GameTooltip then return end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:AddLine(title, 1, 0.82, 0)
        if line then GameTooltip:AddLine(line, 1, 1, 1, true) end
        GameTooltip:Show()
    end)
    b:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
end
local function itemName(id, link)
    if link then return link end
    local n = C_Item and C_Item.GetItemNameByID and select(2, pcall(C_Item.GetItemNameByID, id))
    if type(n) ~= "string" or n == "" then n = nil end
    return n and ("[" .. n .. "]") or ("item:" .. tostring(id))
end
local function gold(n) return tostring(n or 0) .. L(" 金", "g") end

-- 物品格：拖进来 / Shift 点（光标在格子里）/ 输 ID
local itemBox
local function takeCursor(self)
    if not GetCursorInfo then return end
    local kind, id, link = GetCursorInfo()
    if kind == "item" and id then
        self:SetText(link or tostring(id))
        if ClearCursor then ClearCursor() end
    end
end
local function hookShift()
    if U.hooked or not hooksecurefunc then return end
    U.hooked = true
    local function ins(link)
        if itemBox and itemBox.HasFocus and itemBox:HasFocus() and type(link) == "string" and link:find("item:", 1, true) then itemBox:SetText(link) end
    end
    if ChatEdit_InsertLink then pcall(hooksecurefunc, "ChatEdit_InsertLink", ins) end
    if type(ChatFrameUtil) == "table" and ChatFrameUtil.InsertLink then pcall(hooksecurefunc, ChatFrameUtil, "InsertLink", ins) end
end

local function rowText(run, i)
    if U.view == "items" then
        local x = run.items[i]
        return x and (i .. ". " .. itemName(x.id, x.link) .. "  →  |cffffffff" .. x.b .. "|r  |cffffd200" .. gold(x.gold) .. "|r")
    elseif U.view == "spend" then
        local x = run.spend[i]
        return x and (i .. ". " .. x.n .. "  |cffffd200" .. gold(x.gold) .. "|r")
    end
    local x = run.ppl[i]
    if not x then return nil end
    local pay = GR.Calc(run).pay[i]
    return i .. ". |cffffffff" .. x.n .. "|r  " .. GR.FmtShares(x.s) .. L(" 份", " sh") .. "  →  |cffffd200" .. gold(pay and pay.gold) .. "|r"
end
local function listOf(run) return U.view == "items" and run.items or U.view == "spend" and run.spend or run.ppl end

local function fillForm(i)
    local run, p = GR.Cur(), page
    if not (run and p) then return end
    U.edit = i
    if U.view == "items" then
        local x = run.items[i]
        p.f1:SetText(x and (x.link or tostring(x.id)) or ""); p.f2:SetText(x and x.b or ""); p.f3:SetText(x and tostring(x.gold) or "")
    elseif U.view == "spend" then
        local x = run.spend[i]
        p.f1:SetText(x and x.n or ""); p.f3:SetText(x and tostring(x.gold) or "")
    else
        local x = run.ppl[i]
        p.f1:SetText(x and x.n or ""); p.f3:SetText(x and GR.FmtShares(x.s) or "1")
    end
    U.Refresh()
end
local function clearForm() local p = page; U.edit = nil; p.f1:SetText(""); p.f2:SetText(""); p.f3:SetText(U.view == "ppl" and "1" or ""); p.msg:SetText("") end

local WHY = { item = { "物品没认出来：拖进来 / Shift 点 / 输物品 ID", "Item not recognized" }, buyer = { "买家没填", "Buyer missing" },
    gold = { "金额要填整数金", "Amount must be whole gold" }, name = { "名字 / 名目没填", "Name missing" }, shares = { "份数要填数字（可以 0.5）", "Shares must be a number" },
    norun = { "先点「开始一场」", "Start a run first" } }
local function save()
    local run, p = GR.Cur(), page
    local ok, why
    if U.view == "items" then ok, why = GR.SetItem(run, U.edit, p.f1:GetText(), p.f2:GetText(), p.f3:GetText())
    elseif U.view == "spend" then ok, why = GR.SetSpend(run, U.edit, p.f1:GetText(), p.f3:GetText())
    else
        if U.edit and run and run.ppl[U.edit] and run.ppl[U.edit].n ~= p.f1:GetText() then GR.DelPerson(run, U.edit) end
        ok, why = GR.SetPerson(run, p.f1:GetText(), p.f3:GetText())
    end
    if not ok then local w = WHY[why or ""]; p.msg:SetText("|cffff6060" .. (w and L(w[1], w[2]) or tostring(why)) .. "|r"); return end
    clearForm()
    U.Refresh()
end

-- 选买家 / 选人：分金名单里的人（没开场 = 队里的人）
local function openPick(target)
    local W = ns.W
    if not pickF then
        pickF = W.Panel("GearInsightForeverGoldPick", UIParent, 520, 300, L("选人", "Pick"))
        if W.Draggable then W.Draggable(pickF) end
        pickF:SetPoint("CENTER", 0, 40); pickF:SetFrameStrata("DIALOG")
        pickF.b = {}
        for i = 1, 40 do
            local b = ns.Raid.TextButton(pickF.body, "", 120, 20)
            b:SetPoint("TOPLEFT", ((i - 1) % 4) * 124, -math.floor((i - 1) / 4) * 23)
            b:SetScript("OnClick", function(self) if pickF.target and self.n then pickF.target:SetText(self.n) end; pickF:Hide() end)
            pickF.b[i] = b
        end
    end
    local run = GR.Cur()
    local names = {}
    if run then for _, p in ipairs(run.ppl) do names[#names + 1] = p.n end else names = GR.GroupNames() end
    pickF.target = target
    for i, b in ipairs(pickF.b) do b.n = names[i]; b:SetText(names[i] or ""); b:SetShown(names[i] ~= nil) end
    pickF:Show()
end

-- 上传：只出导出串 + 网址（⛔ 插件不联网、不走更新器）
function U.OpenUpload()
    local run = GR.Cur()
    if not run then ns.Raid.Print(L("先点「开始一场」", "Start a run first")); return end
    local W = ns.W
    if not upF then
        upF = W.Panel("GearInsightForeverGoldUpload", UIParent, 580, 270, L("上传金团记录", "Upload gold run"))
        if W.Draggable then W.Draggable(upF) end
        upF:SetPoint("CENTER", 0, 60); upF:SetFrameStrata("DIALOG")
        local b = upF.body
        upF.t1 = fs(b, 0, 0, 552)
        if upF.t1.SetWordWrap then upF.t1:SetWordWrap(true) end
        upF.t1:SetText(L("① 点下面的框，Ctrl+A 全选、Ctrl+C 复制这一串（插件不会自己上传）：", "1) Click the box, Ctrl+A then Ctrl+C to copy (the addon never uploads anything itself):"))
        upF.box = CreateFrame("EditBox", nil, b, "InputBoxTemplate")
        upF.box:SetSize(540, 22); upF.box:SetPoint("TOPLEFT", 6, -22); upF.box:SetAutoFocus(false)
        if upF.box.SetMaxLetters then upF.box:SetMaxLetters(0) end
        upF.box:SetScript("OnEscapePressed", function() upF:Hide() end)
        upF.box:SetScript("OnEditFocusGained", function(self) self:HighlightText() end)
        upF.box:SetScript("OnTextChanged", function(self, user) if user and upF.str then self:SetText(upF.str); self:HighlightText() end end)
        upF.t2 = fs(b, 0, -54, 552)
        if upF.t2.SetWordWrap then upF.t2:SetWordWrap(true) end
        upF.t2:SetText(L("② 浏览器打开这个网址，粘贴进去：", "2) Open this page in a browser and paste:"))
        upF.url = CreateFrame("EditBox", nil, b, "InputBoxTemplate")
        upF.url:SetSize(540, 22); upF.url:SetPoint("TOPLEFT", 6, -74); upF.url:SetAutoFocus(false)
        upF.url:SetScript("OnEscapePressed", function() upF:Hide() end)
        upF.url:SetScript("OnEditFocusGained", function(self) self:HighlightText() end)
        upF.url:SetScript("OnTextChanged", function(self, user) if user then self:SetText(GR.URL); self:HighlightText() end end)
        upF.t3 = fs(b, 0, -104, 552)
        if upF.t3.SetWordWrap then upF.t3:SetWordWrap(true) end
        upF.t3:SetText(L("③ 在网站上看清说明，勾选「知晓并同意」后提交：数据只供公会自己查询和统计，不用于任何商业目的。\n|cff999999打不开 .cn 时可以用 " .. GR.URL_APP .. "（同一个页面）。|r",
            "3) Read the notice on the website and tick \"I understand and agree\" before submitting: the data is only for your guild's own lookups and stats, never for any commercial use.\n|cff999999Backup: " .. GR.URL_APP .. "|r"))
        upF.t4 = fs(b, 0, -160, 552)
        if upF.t4.SetWordWrap then upF.t4:SetWordWrap(true) end
    end
    upF.str = GR.Export(run)
    upF.box:SetText(upF.str); upF.url:SetText(GR.URL)
    local r = GR.Calc(run)
    upF.t4:SetText(string.format(L("|cff999999这一场：%s %s · 成交 %d 件 · 支出 %d 项 · %d 人 %s 份 · 每份 %d 金 · 串长 %d 字节|r", "|cff999999%s %s · %d sales · %d costs · %d people %s shares · %dg/share · %d bytes|r"),
        run.zn or "", run.d or "", #run.items, #run.spend, #run.ppl, GR.FmtShares(r.n), r.p, #upF.str))
    upF:Show()
    upF.box:SetFocus(); upF.box:HighlightText()
    return upF
end

local function build(host)
    if page then return page end
    local p = CreateFrame("Frame", nil, host)
    p:SetSize(650, 432); p:SetPoint("TOPLEFT", 0, 0)
    p.head = fs(p, 4, -4, 644, "GameFontNormal")
    p.start = btn(p, 84, L("开始一场", "New run")); p.start:SetPoint("TOPLEFT", 0, -24)
    p.start:SetScript("OnClick", function() GR.Start(); clearForm(); U.Refresh() end)
    tip(p.start, L("开始一场", "New run"), L("按现在的副本 / 团队开一场新账：分金名单 = 队里每人 1 份（可改）。之前的场次留着，◀ ▶ 能切回去看。", "Starts a new ledger with everyone in the group at 1 share."))
    p.prev = ns.Raid.TextButton(p, "<<", 26, 22); p.prev:SetPoint("LEFT", p.start, "RIGHT", 4, 0)
    p.next = ns.Raid.TextButton(p, ">>", 26, 22); p.next:SetPoint("LEFT", p.prev, "RIGHT", 2, 0)
    local function step(d)
        local runs, cur = GR.Runs(), GR.Cur()
        for i, r in ipairs(runs) do if cur and r.id == cur.id and runs[i + d] then GR.Select(runs[i + d].id) break end end
        clearForm(); U.Refresh()
    end
    p.prev:SetScript("OnClick", function() step(1) end)    -- 新的在前：◀ = 更早的一场
    p.next:SetScript("OnClick", function() step(-1) end)
    p.sync = btn(p, 84, L("刷新团员", "Sync group")); p.sync:SetPoint("LEFT", p.next, "RIGHT", 6, 0)
    p.sync:SetScript("OnClick", function()
        local n = GR.SyncMembers()
        ns.Raid.Print(string.format(L("金团：补进分金名单 %d 人（已有的份数不动）", "Gold run: added %d to payouts"), n))
        U.Refresh()
    end)
    p.del = btn(p, 70, L("删这场", "Delete")); p.del:SetPoint("LEFT", p.sync, "RIGHT", 4, 0)
    p.del:SetScript("OnClick", function(self)
        local run = GR.Cur()
        if not run then return end
        if U.confirmDel ~= run.id then U.confirmDel = run.id; self:SetText(L("再点删除", "Confirm")); return end
        U.confirmDel = nil; GR.Delete(run.id); clearForm(); U.Refresh()
    end)
    p.up = btn(p, 80, L("上传", "Upload")); p.up:SetPoint("TOPRIGHT", p, "TOPRIGHT", -2, -24)
    p.up:SetScript("OnClick", function() U.OpenUpload() end)
    tip(p.up, L("上传到网站", "Upload"), L("生成导出串 + 网址，复制到网站粘贴，勾选「知晓并同意」后提交。插件本身不联网、不上传。", "Shows an export string to paste on the website. The addon never uploads by itself."))
    p.post = btn(p, 96, L("发到团队", "Post to raid")); p.post:SetPoint("RIGHT", p.up, "LEFT", -4, 0)
    p.post:SetScript("OnClick", function()
        local ok, why = GR.Post()
        if not ok then ns.Raid.Print(why == "cd" and L("金团：10 秒后再发", "Wait a moment") or why == "nogroup" and L("金团：不在队伍里", "Not in a group") or L("金团：没发", "Not posted")) end
    end)
    tip(p.post, L("发到团队", "Post to raid"), L("往团队频道发一条结算汇总（总收入 / 支出 / 份数 / 每份）。只在你点时发。", "Posts the totals to raid chat. Only when you click."))
    -- 12-10 从 BGNext 导入（GoldRunBGN.lua）：只在点的时候读它的存档；没装 / 没存档 = 灰掉
    p.bgn = btn(p, 116, L("从 BGNext 导入", "From BGNext"))
    p.bgn:SetScript("OnClick", function() if GR.BGN then GR.BGN.Open() end end)
    p.bgn:SetScript("OnEnter", function(self)
        if not GameTooltip then return end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:AddLine(L("从 BGNext 导入", "Import from BGNext"), 1, 0.82, 0)
        if GR.BGN and GR.BGN.Present() then
            GameTooltip:AddLine(L("读你在 BGNext 里自己记的账（只读），选一场存进这里，并弹出上传用的导出串和网址。插件不联网、不自动上传。", "Reads your own BGNext ledger (read-only), saves one here and shows the upload string. Never uploads by itself."), 1, 1, 1, true)
        else
            GameTooltip:AddLine(L("没检测到 BGNext", "BGNext not detected"), 1, 0.4, 0.4, true)
        end
        GameTooltip:Show()
    end)
    p.bgn:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
    p.sum = fs(p, 4, -52, 644, "GameFontHighlight")
    p.seg = {}
    local segs = { { "items", L("拍卖成交", "Sales") }, { "spend", L("支出", "Costs") }, { "ppl", L("分金名单", "Payouts") } }
    for i, s in ipairs(segs) do
        local b = ns.SegButton and ns.SegButton(p, s[2], 110, 22) or btn(p, 110, s[2])
        b:SetPoint("TOPLEFT", (i - 1) * 114, -72)
        b:SetScript("OnClick", function() U.view = s[1]; U.offset = 0; clearForm(); U.Refresh() end)
        b.key, b.label = s[1], s[2]
        p.seg[i] = b
    end
    p.rows = {}
    for i = 1, ROWS do
        local r = CreateFrame("Frame", nil, p)
        r:SetSize(420, 20); r:SetPoint("TOPLEFT", 0, -98 - (i - 1) * 21)
        local bg = r:CreateTexture(nil, "BACKGROUND"); if bg.SetColorTexture then bg:SetColorTexture(1, 1, 1, i % 2 == 0 and 0.03 or 0.06) end; bg:SetAllPoints()
        r.t = fs(r, 4, -4, 300)
        r.b1 = ns.Raid.TextButton(r, L("改", "Edit"), 40, 18); r.b1:SetPoint("RIGHT", -46, 0)
        r.b2 = ns.Raid.TextButton(r, L("删", "Del"), 40, 18); r.b2:SetPoint("RIGHT", -2, 0)
        r.b1:SetScript("OnClick", function()
            local run = GR.Cur()
            if not (run and r.i) then return end
            if U.view == "ppl" then
                local x = run.ppl[r.i]
                if x then GR.SetPerson(run, x.n, x.s + 0.5) end
                U.Refresh()
            else fillForm(r.i) end
        end)
        r.b2:SetScript("OnClick", function()
            local run = GR.Cur()
            if not (run and r.i) then return end
            if U.view == "ppl" then
                local x = run.ppl[r.i]
                if x and x.s > 0 then GR.SetPerson(run, x.n, x.s - 0.5) elseif x then GR.DelPerson(run, r.i) end
            elseif U.view == "items" then GR.DelItem(run, r.i)
            else GR.DelSpend(run, r.i) end
            U.edit = nil
            U.Refresh()
        end)
        p.rows[i] = r
    end
    -- 右边：待拍（拍卖成交时）
    p.penHead = fs(p, 432, -98, 216, "GameFontNormalSmall")
    p.pen = {}
    for i = 1, ROWS - 1 do
        local b = CreateFrame("Button", nil, p)
        b:SetSize(216, 20); b:SetPoint("TOPLEFT", 432, -118 - (i - 1) * 21)
        b.t = fs(b, 2, -4, 212)
        b:SetScript("OnClick", function(self)
            if not self.x then return end
            U.view = "items"; U.edit = nil
            page.f1:SetText(self.x.link or tostring(self.x.id))
            if page.f2.SetFocus then page.f2:SetFocus() end
            U.Refresh()
        end)
        b:SetScript("OnEnter", function(self)
            if not (self.x and GameTooltip) then return end
            GameTooltip:SetOwner(self, "ANCHOR_LEFT")
            if GameTooltip.SetHyperlink and self.x.link then pcall(GameTooltip.SetHyperlink, GameTooltip, self.x.link) else GameTooltip:AddLine(itemName(self.x.id)) end
            GameTooltip:Show()
        end)
        b:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
        p.pen[i] = b
    end
    -- 表单
    local fy = -356
    p.l1 = fs(p, 0, fy + 14, 200); p.l2 = fs(p, 210, fy + 14, 150); p.l3 = fs(p, 400, fy + 14, 80)
    p.f1 = edit(p, 196, 4, fy); p.f2 = edit(p, 140, 214, fy); p.f3 = edit(p, 76, 404, fy)
    itemBox = p.f1
    p.f1:SetScript("OnReceiveDrag", takeCursor)
    p.f1:SetScript("OnMouseDown", takeCursor)
    p.f1:SetScript("OnEditFocusGained", function() hookShift() end)
    p.pick = ns.Raid.TextButton(p, L("[选]", "[...]"), 36, 20); p.pick:SetPoint("TOPLEFT", 356, fy)
    p.pick:SetScript("OnClick", function() openPick(U.view == "items" and p.f2 or p.f1) end)
    p.save = btn(p, 70, L("添加", "Add"), 22); p.save:SetPoint("TOPLEFT", 488, fy + 1)
    p.save:SetScript("OnClick", save)
    p.clear = btn(p, 60, L("清空", "Clear"), 22); p.clear:SetPoint("LEFT", p.save, "RIGHT", 4, 0)
    p.clear:SetScript("OnClick", function() clearForm(); U.Refresh() end)
    p.f3:SetScript("OnEnterPressed", save)
    p.msg = fs(p, 4, fy - 26, 640)
    p.note = fs(p, 4, fy - 44, 640)
    if p.note.SetWordWrap then p.note:SetWordWrap(true) end
    p.empty = fs(p, 4, -110, 640, "GameFontHighlight")
    if p.empty.SetWordWrap then p.empty:SetWordWrap(true) end
    if p.EnableMouseWheel then p:EnableMouseWheel(true) end
    p:SetScript("OnMouseWheel", function(_, d) U.offset = math.max(0, (U.offset or 0) + (d > 0 and -3 or 3)); U.Refresh() end)
    page = p
    U._page = p
    return p
end

function U.Refresh()
    local p = page
    if not (p and p:IsShown()) then return end
    local run = GR.Cur()
    p.post:SetShown(GR.Opt("post") and true or false)
    p.up:SetEnabled(run ~= nil)
    -- 从 BGNext 导入：设置关了不出；BiaoGe 不是表（没装 BGNext）就灰掉（⛔ 这里只看类型，不读里面的字段）
    p.bgn:SetShown(GR.BGN and GR.Opt("bgn") and true or false)
    p.bgn:SetEnabled(GR.BGN and GR.BGN.Present() or false)
    p.bgn:ClearAllPoints()
    p.bgn:SetPoint("RIGHT", GR.Opt("post") and p.post or p.up, "LEFT", -4, 0)
    if U.confirmDel and not (run and run.id == U.confirmDel) then U.confirmDel = nil end
    p.del:SetText(U.confirmDel and L("再点删除", "Confirm") or L("删这场", "Delete"))
    local runs = GR.Runs()
    local idx = 0
    for i, r in ipairs(runs) do if run and r.id == run.id then idx = i end end
    p.prev:SetEnabled(idx > 0 and idx < #runs); p.next:SetEnabled(idx > 1)
    local has = run ~= nil
    for _, w in ipairs({ p.sum, p.f1, p.f2, p.f3, p.l1, p.l2, p.l3, p.save, p.clear, p.pick, p.sync, p.del, p.msg, p.note, p.penHead }) do w:SetShown(has) end
    for _, b in ipairs(p.seg) do b:SetShown(has) end
    p.empty:SetShown(not has)
    if not has then
        p.head:SetText(L("金团账本", "Gold-run ledger"))
        p.empty:SetText(L("|cff999999还没有记账。点「开始一场」：按现在的团队开一场，分金名单默认每人 1 份。\n拍卖成交、支出（补贴 / 团长工资…）一行一行加，总收入 / 每份分金自动算；打完点「上传」复制导出串到网站。|r",
            "|cff999999No ledger yet. Click \"New run\".|r"))
        for _, r in ipairs(p.rows) do r:Hide() end
        for _, b in ipairs(p.pen) do b:Hide() end
        return
    end
    p.head:SetText(string.format(L("%s  %s  · 团长 %s  |cff999999（第 %d / %d 场）|r", "%s  %s  · leader %s  |cff999999(%d / %d)|r"), run.zn ~= "" and run.zn or L("（野外）", "(world)"), run.d or "", run.l or "?", idx, #runs))
    local r = GR.Calc(run)
    p.sum:SetText(string.format(L("总收入 |cffffd200%d|r 金 · 支出 |cffff9900%d|r 金 · 净 %d 金 · %d 人 %s 份 · 每份 |cff33ff99%d|r 金",
        "Income |cffffd200%d|rg · costs |cffff9900%d|rg · net %dg · %d people %s shares · |cff33ff99%d|rg per share"), r.t, r.c, r.net, #run.ppl, GR.FmtShares(r.n), r.p)
        .. (run.src == "bgn" and L("  |cff999999（BGNext 导入，含罚款 / 其他收入）|r", "  |cff999999(from BGNext)|r") or ""))
    local counts = { items = #run.items, spend = #run.spend, ppl = #run.ppl }
    for _, b in ipairs(p.seg) do
        b:SetText(b.label .. " " .. counts[b.key])
        if ns.SegSelect and b.SetBackdrop then ns.SegSelect(b, b.key == U.view) end
    end
    local list = listOf(run)
    local maxOff = math.max(0, #list - ROWS)
    U.offset = math.min(U.offset or 0, maxOff)
    for i, row in ipairs(p.rows) do
        local k = (U.offset or 0) + i
        local t = rowText(run, k)
        row.i = t and k or nil
        if t then
            row.t:SetText((U.edit == k and "|cff66bbff> |r" or "") .. t)
            row.b1:SetText(U.view == "ppl" and "+" or L("改", "Edit")); row.b2:SetText(U.view == "ppl" and "-" or L("删", "Del"))
            row:Show()
        else row:Hide() end
    end
    -- 待拍
    local pend = run.pending or {}
    local showPen = U.view == "items" and GR.Opt("loot")
    p.penHead:SetShown(showPen)
    p.penHead:SetText(#pend > 0 and string.format(L("待拍 %d 件（点一下填进表单）", "To auction: %d (click to fill)"), #pend) or L("|cff999999待拍：团队里拾取的紫色物品会列在这里|r", "|cff999999Looted epics show up here|r"))
    for i, b in ipairs(p.pen) do
        local x = showPen and pend[i]
        b.x = x or nil
        if x then b.t:SetText(itemName(x.id, x.link)); b:Show() else b:Hide() end
    end
    -- 表单
    p.pick:SetShown(U.view ~= "spend")
    p.f2:SetShown(U.view == "items")
    if U.view == "items" then
        p.l1:SetText(L("物品（拖进来 / Shift 点 / 物品 ID）", "Item (drag / shift-click / ID)")); p.l2:SetText(L("买家（名 姓）", "Buyer")); p.l3:SetText(L("金额（金）", "Gold"))
        p.pick:ClearAllPoints(); p.pick:SetPoint("TOPLEFT", 356, -356)
    elseif U.view == "spend" then
        p.l1:SetText(L("名目（如 补贴 / 团长工资）", "What (e.g. leader cut)")); p.l2:SetText(""); p.l3:SetText(L("金额（金）", "Gold"))
    else
        p.l1:SetText(L("名字（名 姓）", "Name")); p.l2:SetText(""); p.l3:SetText(L("份数（可 0.5）", "Shares"))
        p.pick:ClearAllPoints(); p.pick:SetPoint("TOPLEFT", 204, -356)
    end
    p.save:SetText(U.edit and L("保存", "Save") or L("添加", "Add"))
    p.note:SetText(U.view == "ppl" and L("|cff999999「+」「-」每次改半份，减到 0 份再点「-」= 移出名单。每人分金 = 每份 × 份数（舍去零头）。|r", "|cff999999+ / - change by half a share.|r")
        or L("|cff999999金额只记整数金（银 / 铜舍去）。列表按录入顺序，不排名。|r", "|cff999999Whole gold only. Listed in entry order.|r"))
end

function U.Show(host)
    if not GR.On() then U.Hide(); return false end
    build(host)
    page:Show()
    U.Refresh()
    return true
end
function U.Hide() if page then page:Hide() end end
