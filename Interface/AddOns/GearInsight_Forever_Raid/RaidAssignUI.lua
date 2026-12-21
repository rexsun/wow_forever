-- 无限「团本」页签：任务分配 · 页面（12-10，HOLD）—— 逻辑在 RaidAssign.lua
--   区域 650 × 432（RaidPage.lua 给 host），第一次点「任务分配」段才建：
--     顶：[首领：XX ▼] [按名单自动分配] [标记坦克] [空白表]；下面一行 = 人从哪来（当前团队 / 名单）· 坦 / 治 / 输出人数 · 红名提示
--     中：一行一个任务 —— 左边任务名，右边人（点名字 = 下拉换人 / 移除；「＋」= 加人）；治疗行第二格 = 治谁（主坦 / 副坦 / 第 N 队 / 全团）；
--         坦克行第二格 = 团队标记；自定义 / 提示 / 治疗行右边「删」；滚轮翻
--     底：自定义行输入框 + 「加一行」；[发到团队频道] [频道：团队 / 团队警告] [逐人密语任务] + 发送进度
--   ⛔ 发言只在点按钮时（逐行间隔见 RaidAssign.lua），文案不带插件名
local _, ns = ...; ns = _G.GearInsightForever or ns
local L = function(a, b) return ns.L(a, b) end
local R = ns.Raid
local A = R.ASG
local U = {}
A.UI = U
U.off = 0

local page
local ROWS, RH, SW = 14, 22, 88

local function fs(parent, x, y, w, tmpl)
    local s = parent:CreateFontString(nil, "OVERLAY", tmpl or "GameFontHighlightSmall")
    s:SetPoint("TOPLEFT", x, y); s:SetWidth(w); s:SetJustifyH("LEFT")
    if s.SetWordWrap then s:SetWordWrap(false) end
    return s
end
local function btn(parent, w, text, x, y)
    local b = ns.Button(parent, text, w, 22)
    b:SetPoint("TOPLEFT", x, y)
    return b
end
local function menu(anchor, title, items)
    if ns.PopMenu then return ns.PopMenu(anchor, title, items) end
    if items[1] then pcall(items[1].fn) end
end
local function icon(i) i = tonumber(i); return (i and i >= 1 and i <= 8) and ("|TInterface\\TargetingFrame\\UI-RaidTargetingIcon_" .. i .. ":14|t") or "" end
local ROLE = { tank = { "坦", "T" }, heal = { "治", "H" }, dps = { "输出", "D" } }
local function nameText(n, miss)
    if miss and miss[n] then return (U.fit and "|cff808080" or "|cffff4040") .. n .. "|r" end   -- 12-15 在团里核对时：不在团的灰掉（格子窄，「不在团」写在上面那行）
    local p = U.pool and A.Find(U.pool, n)
    return "|cff" .. ns.RaidScan.Color(p and p.cls) .. n .. "|r"
end

-- ---------- 下拉 ----------
function U.PickBoss(anchor)
    local items = {}
    -- 12-11 团长指挥：副本模块（深穴…）的首领由指挥引擎登记进 A.BOSSES；点开下拉时才把引擎加载进来（引擎不带副本数据）
    if R.CMD and R.CMD.On() and R.CMD.Load then pcall(R.CMD.Load) end
    for _, b in ipairs(A.BOSSES) do
        items[#items + 1] = { text = (b.gzh and (L(b.gzh, b.gen or b.gzh) .. " · ") or "") .. L(b.zh, b.en), fn = function() A.Select(b.key); U.off = 0; U.Refresh() end }
    end
    menu(anchor, L("选首领", "Boss"), items)
end
function U.PickWho(anchor, row, i)
    local a = A.Cur()
    local items = {}
    if row.who and row.who[i] then items[1] = { text = L("|cffff6060（移除）|r", "|cffff6060(remove)|r"), fn = function() A.SetWho(a, row, i, nil); U.Refresh() end } end
    for _, p in ipairs(A.Cands(row, U.pool or A.Pool())) do
        local r = ROLE[p.r] or ROLE.dps
        items[#items + 1] = { text = nameText(p.n) .. " |cff999999" .. L(r[1], r[2]) .. (p.guess and L("（估）", "?") or "") .. (p.grp and (" " .. p.grp .. L("队", "")) or "") .. "|r",
            fn = function() A.SetWho(a, row, i, p.n); U.Refresh() end }
    end
    if #items == 0 then items[1] = { text = L("|cff999999没有能选的人|r", "|cff999999Nobody eligible|r"), fn = function() end } end
    menu(anchor, A.RowLabel(row, a), items)
end
function U.PickTgt(anchor, row)
    local a = A.Cur()
    local items = {}
    local function add(t) items[#items + 1] = { text = A.TgtText(t, a), fn = function() A.SetTgt(a, row, t); U.Refresh() end } end
    add("mt"); add("ot")
    for _, g in ipairs(A.Groups(U.pool or A.Pool())) do add("g" .. g) end
    add("all")
    menu(anchor, L("治谁", "Heal target"), items)
end
function U.PickMark(anchor, row)
    local a = A.Cur()
    local items = {}
    for i = 1, 8 do items[#items + 1] = { text = icon(i) .. " " .. A.MarkName(i), fn = function() A.SetMark(a, row, i); U.Refresh() end } end
    items[#items + 1] = { text = A.MarkName(nil), fn = function() A.SetMark(a, row, nil); U.Refresh() end }
    menu(anchor, L("团队标记", "Raid mark"), items)
end

function U.Click(b, btnName)
    local a = A.Cur()
    local row = a and a.rows[b.ri]
    if not row then return end
    if btnName == "RightButton" and b.kind == "who" then
        if not U.swapSrc then
            if row.who and row.who[b.si] then
                U.swapSrc = { ri = b.ri, si = b.si }
                say(string.format(L("已选中 %s，再右键另一人名即可互换岗位（再右键自己取消）", "Selected %s - right-click another slot to swap"), row.who[b.si]))
            end
        elseif U.swapSrc.ri == b.ri and U.swapSrc.si == b.si then
            U.swapSrc = nil
            say(L("已取消互换", "Swap cancelled"))
        else
            local okS, n1, n2 = A.SwapSlots(a, U.swapSrc.ri, U.swapSrc.si, b.ri, b.si)
            U.swapSrc = nil
            if okS then say(string.format(L("已互换：%s <-> %s", "Swapped: %s <-> %s"), tostring(n1 or "空"), tostring(n2 or "空")))
            else U.Refresh() end
        end
        return
    end
    U.swapSrc = nil
    if b.kind == "tgt" then U.PickTgt(b, row) elseif b.kind == "mk" then U.PickMark(b, row)
    elseif b.kind == "num" then A.NextNum(a, row); U.Refresh() else U.PickWho(b, row, b.si) end
end

-- 12-20 全本换人（选 A 再选 B，把两人全本所有 BOSS 的任务一键互换，或用替补顶替）
function U.PickSwapAll(anchor)
    local pool = U.pool or A.Pool()
    local names, seen = {}, {}
    local function add(n) if type(n) == "string" and n ~= "" and not seen[n] then seen[n] = true; names[#names + 1] = n end end
    local a = A.Cur()
    for _, r in ipairs(a and a.rows or {}) do
        for _, n in ipairs(type(r.who) == "table" and r.who or {}) do add(n) end
    end
    for _, p in ipairs(pool.ppl or {}) do add(p.n) end
    if #names < 2 then say(L("|cffff6060需要至少 2 个人才能互换任务|r", "|cffff6060Need at least 2 players to swap|r")); return end
    local items = {}
    for _, nA in ipairs(names) do
        items[#items + 1] = { text = nameText(nA), fn = function()
            local itemsB = {}
            for _, nB in ipairs(names) do
                if nB ~= nA then
                    itemsB[#itemsB + 1] = { text = nameText(nB), fn = function()
                        local nBoss = A.SwapPlayers(nA, nB, true)
                        say(string.format(L("全本已互换 %s <-> %s（更新 %d 个 BOSS）", "Swapped %s <-> %s across %d boss(es)"), nA, nB, nBoss))
                    end }
                end
            end
            menu(anchor, string.format(L("把 %s 换成谁（全本互换）", "Swap %s with (all bosses)"), nA), itemsB)
        end }
    end
    menu(anchor, L("全本换人：先选要换出的人", "Swap across all bosses: pick player A"), items)
end

local function say(msg) U.msg = msg; U.Refresh() end
local WHY = {
    nogroup = { "不在队伍里，发不了", "Not in a group" }, busy = { "上一批还在发，等发完", "Still sending" },
    nothing = { "没有要发的内容", "Nothing to send" }, off = { "设置里关了", "Disabled in settings" },
    notlead = { "要团长 / 助理才能标记", "Need leader / assistant" }, api = { "游戏里没有标记接口", "No API" },
}
local function why(w) local x = WHY[w or ""]; return x and L(x[1], x[2]) or tostring(w) end

local function build(host)
    if page then return page end
    local p = CreateFrame("Frame", nil, host)
    p:SetSize(650, 432); p:SetPoint("TOPLEFT", 0, 0)
    p.prevB = btn(p, 24, "<", 0, -2)
    p.prevB:SetScript("OnClick", function() U.swapSrc = nil; A.StepBoss(-1); U.off = 0; U.Refresh() end)
    p.boss = btn(p, 166, "", 26, -2)
    p.boss:SetScript("OnClick", function(self) U.PickBoss(self) end)
    p.nextB = btn(p, 24, ">", 194, -2)
    p.nextB:SetScript("OnClick", function() U.swapSrc = nil; A.StepBoss(1); U.off = 0; U.Refresh() end)
    p.auto = btn(p, 96, L("填当前BOSS", "Auto boss"), 222, -2)
    p.auto:SetScript("OnClick", function()
        local pool = A.Pool()
        if #pool.ppl == 0 then say(L("|cffff6060没有人：先进团，或在「团队扫描 → 名单对照」导入名单|r", "|cffff6060Nobody: join a raid or import a roster first|r")); return end
        A.cur = A.Auto(A.Boss().key, pool); U.confirm = nil; U.swapSrc = nil
        say(string.format(L("已按%s自动分配当前 BOSS（上一版留在存档里）", "Auto-assigned from %s"), pool.src == "group" and L("当前团队", "the raid") or L("名单", "the roster")))
    end)
    p.autoAll = btn(p, 88, L("一键填全本", "Fill all"), 322, -2)
    p.autoAll:SetScript("OnClick", function()
        local pool = A.Pool()
        local nb, np = A.AutoAll(pool)
        if nb == 0 then say(L("|cffff6060没有人：先进团，或在「开团 / 名单对照」导入人物名单|r", "|cffff6060Nobody: join a raid or import a roster first|r")); return end
        U.confirm = nil; U.swapSrc = nil
        say(string.format(L("已读入 %d 个角色 ID，一键填满全部 %d 个 BOSS！可用 < > 切换微调", "Filled all %d bosses with %d players!"), np, nb))
    end)
    p.swapBtn = btn(p, 74, L("全本换人", "Swap all"), 414, -2)
    p.swapBtn:SetScript("OnClick", function(self) U.PickSwapAll(self) end)
    p.mark = btn(p, 68, L("标坦克", "Marks"), 492, -2)
    p.mark:SetScript("OnClick", function()
        local ok, n = A.MarkTanks()
        say(ok and string.format(L("已给 %d 个坦克打标记", "Marked %d tank(s)"), n) or ("|cffff6060" .. (n == 0 and L("坦克不在团里", "Tanks not in group") or why(n)) .. "|r"))
    end)
    p.blank = btn(p, 64, "", 564, -2)
    p.blank:SetScript("OnClick", function()
        if A.Cur() and not U.confirm then U.confirm = true; U.Refresh(); return end
        U.confirm = nil; U.swapSrc = nil; A.Blank(A.Boss().key); U.off = 0; say(L("空白表：点「＋」自己选人", "Blank sheet"))
    end)
    p.info = fs(p, 4, -30, 640)
    -- 任务行
    p.list = CreateFrame("Frame", nil, p)
    p.list:SetSize(650, ROWS * RH); p.list:SetPoint("TOPLEFT", 0, -48)
    p.rows = {}
    for i = 1, ROWS do
        local r = CreateFrame("Frame", nil, p.list)
        r:SetSize(650, RH - 2); r:SetPoint("TOPLEFT", 0, -(i - 1) * RH)
        r.bg = r:CreateTexture(nil, "BACKGROUND"); r.bg:SetAllPoints()
        if r.bg.SetColorTexture then r.bg:SetColorTexture(1, 1, 1, i % 2 == 0 and 0.03 or 0.06) end
        r.lb = fs(r, 4, -5, 150)
        r.s = {}
        for j = 1, A.SLOTS do
            local b = R.TextButton(r, "", SW, RH - 2)
            b:SetPoint("TOPLEFT", 156 + (j - 1) * (SW + 4), 0)
            b.si = j
            if b.RegisterForClicks then pcall(b.RegisterForClicks, b, "LeftButtonUp", "RightButtonUp") end
            b:SetScript("OnClick", function(self, btnName) U.Click(self, btnName) end)
            r.s[j] = b
        end
        r.del = R.TextButton(r, L("删", "Del"), 26, RH - 2); r.del:SetPoint("TOPLEFT", 620, 0)
        r.del:SetScript("OnClick", function(self) A.DelRow(A.Cur(), self.ri); U.Refresh() end)
        p.rows[i] = r
    end
    if p.list.EnableMouseWheel then p.list:EnableMouseWheel(true) end
    p.list:SetScript("OnMouseWheel", function(_, d) U.off = math.max(0, U.off + (d > 0 and -3 or 3)); U.Refresh() end)
    p.empty = fs(p, 4, -60, 640, "GameFontHighlight")
    if p.empty.SetWordWrap then p.empty:SetWordWrap(true) end
    -- 自定义行
    p.edit = CreateFrame("EditBox", nil, p, "InputBoxTemplate")
    p.edit:SetSize(300, 20); p.edit:SetPoint("TOPLEFT", 8, -372); p.edit:SetAutoFocus(false)
    if p.edit.SetMaxLetters then p.edit:SetMaxLetters(60) end
    local function addRow()
        local a = A.Cur() or A.Blank(A.Boss().key)
        local t = p.edit:GetText()
        if A.AddCustom(a, t) then p.edit:SetText(""); U.off = 999; say(L("加了一行：点「＋」选人", "Row added")) end
        p.edit:ClearFocus()
    end
    p.edit:SetScript("OnEnterPressed", addRow)
    p.edit:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
    p.add = btn(p, 130, L("加自定义行", "Add custom row"), 316, -371)
    p.add:SetScript("OnClick", addRow)
    p.ehint = fs(p, 452, -376, 196)
    p.ehint:SetText(L("|cff999999右键两人名互换岗位；点全本换人跨BOSS换|r", "|cff999999Right-click 2 names to swap slots|r"))
    -- 发布
    p.post = btn(p, 96, "", 0, -402)
    p.post:SetScript("OnClick", function()
        local ok, n = A.Post()
        say(ok and string.format(L("开始发到%s：%d 行", "Posting %d line(s)"), A.Channel() == "RAID_WARNING" and L("团队警告", "raid warning") or L("团队", "raid"), n) or ("|cffff6060" .. why(n) .. "|r"))
    end)
    p.ch = btn(p, 104, "", 100, -402)
    p.ch:SetScript("OnClick", function() local d = A.DB(); d.rw = not d.rw; U.Refresh() end)
    p.wsp = btn(p, 94, L("密当前BOSS", "Whisper boss"), 208, -402)
    p.wsp:SetScript("OnClick", function()
        local ok, n = A.WhisperAll()
        say(ok and string.format(L("开始逐人密语当前 BOSS：%d 条", "Whispering boss: %d message(s)"), n) or ("|cffff6060" .. why(n) .. "|r"))
    end)
    p.wspAll = btn(p, 96, L("批量发全本", "Whisper all"), 306, -402)
    p.wspAll:SetScript("OnClick", function()
        local ok, n, pplN, bN = A.WhisperAllBosses()
        say(ok and string.format(L("开始批量密语全本（%d BOSS · %d 人 · %d 条）", "Whispering all (%d bosses · %d ppl · %d msgs)"), bN or 0, pplN or 0, n or 0)
            or ("|cffff6060" .. why(n) .. "|r"))
    end)
    p.st = fs(p, 408, -407, 240)
    page = p
    U._page = p
    return p
end

local function drawRow(r, row, idx, a, miss)
    r.ri = idx; r.del.ri = idx
    for _, b in ipairs(r.s) do b.ri = idx; b.kind = "who"; b:Hide() end
    r.lb:SetWidth(150)
    local k = row.k
    r.del:SetShown(k == "heal" or k == "cust" or k == "note")
    if k == "note" then
        r.lb:SetWidth(610)
        r.lb:SetText("|cffffd200" .. A.RowLabel(row, a) .. "|r")
        return
    end
    r.lb:SetText((k == "cust" and "|cff80c0ff" or k == "post" and "|cffff9a40" or "|cffffd200") .. A.RowLabel(row, a) .. "|r")
    local who = type(row.who) == "table" and row.who or {}
    -- 12-11 首领专属岗位：只有数值的（换嘲层数 / 消层层数）= 一个点了换值的格子；有人的照常画人（有先后的带序号）
    local P = k == "post" and A.PostDef(row, a) or nil
    if k == "post" and row.v ~= nil and #who == 0 and not (P and (tonumber(P.n) or 0) > 0) then
        local b = r.s[1]
        b.kind = "num"; b:SetText("|cffffffff" .. A.NumText(row, a) .. "|r |cff999999" .. L("（点我改）", "(click)") .. "|r"); b:Show()
        return
    end
    local s1, s2 = r.s[1], r.s[2]
    local function markSel(ri, si) return (U.swapSrc and U.swapSrc.ri == ri and U.swapSrc.si == si) and "|cffffd200>|r" or "" end
    if k == "mt" or k == "ot" or k == "heal" then
        s1:SetText(who[1] and (markSel(idx, 1) .. nameText(who[1], miss)) or L("|cff999999＋选人|r", "|cff999999+ pick|r")); s1:Show()
        if k == "heal" then s2.kind = "tgt"; s2:SetText("→ " .. A.TgtText(row.tgt or "all", a))
        else s2.kind = "mk"; s2:SetText(icon(row.mk) .. " " .. A.MarkName(row.mk)) end
        s2:Show()
        return
    end
    for j = 1, A.SLOTS do
        local b = r.s[j]
        if who[j] then b:SetText(markSel(idx, j) .. ((k == "int" or (P and P.ord)) and (j .. ".") or "") .. nameText(who[j], miss)); b:Show()
        elseif j == #who + 1 then
            -- 12-15 专属岗位一个人没排：写明「没排人」（点开下拉 = 当前团能上的人）
            b:SetText((k == "post" and j == 1 and A.DB().rc) and ("|cffff9a40" .. L("＋没排人", "+ empty") .. "|r") or ("|cff999999" .. L("＋", "+") .. "|r")); b:Show()
        end
    end
end

function U.Refresh()
    local p = page
    if not (p and p:IsShown()) then return end
    local d = A.DB()
    local pool = A.Pool()
    U.pool = pool
    local a = A.Cur()
    p.boss:SetText(L("首领：", "Boss: ") .. A.BossName() .. " ▼")
    p.blank:SetText(U.confirm and L("再点清空", "Confirm") or L("空白表", "Blank"))
    p.mark:SetShown(d.mark and true or false)
    -- 人从哪来 + 人数 + 红名
    local n = { tank = 0, heal = 0, dps = 0 }
    local gu = 0
    for _, x in ipairs(pool.ppl) do n[x.r] = (n[x.r] or 0) + 1; if x.guess then gu = gu + 1 end end
    local src = pool.src == "group" and string.format(L("当前团队 %d 人", "Raid: %d"), #pool.ppl)
        or pool.src == "list" and string.format(L("名单「%s」%d 人（不在团里）", "Roster \"%s\": %d"), tostring(pool.title or ""), #pool.ppl)
        or L("|cffff6060没有人（不在团里、也没导入名单）|r", "|cffff6060Nobody (not in a raid, no roster)|r")
    local miss = A.Missing(a, pool)
    local nm = 0
    for _ in pairs(miss) do nm = nm + 1 end
    -- 12-15 在团里：按当前团核对（灰名 = 不在团；上一场 / 别的团留下的 → 「按名单自动分配」变成「按当前团重新分配」，上一版留在存档里）
    local fit = A.Fit(a, pool)
    U.fit = fit
    p.auto:SetText(fit and fit.stale and L("|cffffd200按当前团重新分配|r", "|cffffd200Re-assign for this raid|r") or L("按名单自动分配", "Auto-assign"))
    local mtxt = fit and (fit.stale and string.format(L("　|cffff9a40上次的分配：%d 人不在团（灰名），点「按当前团重新分配」|r", "  |cffff9a40Old assignment: %d not in the raid (grey) - click Re-assign|r"), fit.nmiss)
            or string.format(L("　|cff999999%d 人不在团（灰名），点名字换人|r", "  |cff999999%d not in the raid (grey) - click to replace|r"), nm))
        or string.format(L("　|cffff4040%d 人不在现在的名单里（红名），点名字换人|r", "  |cffff4040%d not in roster (red) — click to replace|r"), nm)
    p.info:SetText(src .. (#pool.ppl > 0 and string.format(L("　坦 %d · 治 %d · 输出 %d", "  T %d · H %d · D %d"), n.tank, n.heal, n.dps) or "")
        .. (gu > 0 and string.format(L("|cff999999（%d 人职责按职业估）|r", "|cff999999 (%d guessed)|r"), gu) or "")
        .. (nm > 0 and mtxt or "")
        .. (a and a.at and date and ("　|cff999999" .. L("存档 ", "saved ") .. date("%m-%d %H:%M", a.at) .. "|r") or ""))
    local rows = a and a.rows or {}
    p.empty:SetShown(a == nil)
    p.empty:SetText(L("还没有分配。\n\n进团后（或在「团队扫描 → 名单对照」导入名单后）点「按名单自动分配」，坦克 / 治疗 / 驱散 / 打断一次排好，再点名字改。\n不想等名单：点「空白表」自己排。",
        "No assignments yet. Join a raid (or import a roster) and click Auto-assign, or click Blank to fill in by hand."))
    U.off = math.max(0, math.min(U.off, #rows - ROWS))
    for i, r in ipairs(p.rows) do
        local row = rows[i + U.off]
        r:SetShown(row ~= nil)
        if row then drawRow(r, row, i + U.off, a, miss) end
    end
    -- 发布区
    local can = A.CanAssist()
    p.post:SetText(A.Busy() and string.format(L("发送中 %d/%d", "Sending %d/%d"), A.sent or 0, A.total or 0) or L("发到团队频道", "Post to raid"))
    p.ch:SetText(d.rw and (can and L("频道：团队警告", "Channel: warning") or L("频道：团队警告（不是助理）", "Warning (not assist)")) or L("频道：团队", "Channel: raid"))
    if p.wspAll then p.wspAll:SetShown(d.wsp and true or false) end
    p.wsp:SetShown(d.wsp and true or false)
    p.st:SetText(U.msg or L("|cff999999只在你点按钮时发，每行间隔一下|r", "|cff999999Only sent when you click|r"))
end

function U.Show(host)
    local p = build(host)
    p:Show()
    U.Refresh()
end
function U.Hide() if page then page:Hide() end end
function U.IsShown() return page and page:IsShown() or false end
