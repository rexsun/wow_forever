-- 无限「团本」页签：团队扫描 · 页面（12-09，HOLD）—— 从 GuildInsight addon-guild/GuildInsight/RaidScanUI.lua（b930f3c3c9）移植
--   团本页签顶上分段按钮「团队扫描」那一块（区域 650 × 432，RaidPage.lua 给 host）：
--     顶：汇总（齐 / 缺 / 注意 / 读不到）+ 按钮 扫描 · 名单对照 · 设置 ·（一键提醒打开时）密缺的人 · 发团队汇总
--     中：按小队每人一格，红 = 缺东西 / 离线 / 死亡，黄 = 快到期 / 暂离 / 不在本图 / 不到 60，绿 = 齐了，灰 = 读不到（太远 / 加密值）；悬停看明细
--     下：逐条报告（BUFF 归责 / 祝福 / 合剂食物 / 灵魂石 / 阵容 / 人员 / 设置），滚轮翻
--   名单页（J）：来源（同步包这场 / 导入的名单）+ 导入 + 一键邀请；每人一行 状态（已在团 / 在线 / 离线 / 未知）+ 邀请
--   和 GuildInsight 版的区别：设置不另开窗，走团本页「本页设置」（= 设置 → 通用「团本」组，带搜索）；颜色 / 按钮用无限的控件
local _, ns = ...; ns = _G.GearInsightForever or ns
local API = ns.Raid.API
local L = function(cn, en) return ns.L(cn, en) end

local S = ns.RaidScan
local J = ns.RaidScanRoster
local D = ns.RaidScanData
local U = {}
S.UI = U
U.view = "scan"   -- scan / roster

local page, impF
local LINES = 11
local RROWS = 14   -- 12-10 底下留一行给「自动接密语进组 / 调小队」（RaidAutoInv.lua AI.Bar）
local BROWS = 15   -- 12-20 团队背包药剂检查列表行数
local COLORS = { red = { 0.55, 0.08, 0.08, 0.60 }, yellow = { 0.55, 0.45, 0.05, 0.55 }, green = { 0.08, 0.40, 0.14, 0.50 }, gray = { 0.25, 0.25, 0.25, 0.50 } }

local function btn(parent, w, text)
    local b = ns.Button and ns.Button(parent, text, w, 22) or CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
    if not ns.Button then b:SetSize(w, 22); b:SetText(text) end
    return b
end
local function fs(parent, x, y, w, tmpl)
    local s = parent:CreateFontString(nil, "OVERLAY", tmpl or "GameFontHighlightSmall")
    s:SetPoint("TOPLEFT", x, y); s:SetWidth(w); s:SetJustifyH("LEFT")
    if s.SetWordWrap then s:SetWordWrap(false) end
    return s
end
local function tip(b, title, lines)
    b:SetScript("OnEnter", function(self)
        if not GameTooltip then return end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:AddLine(title, 1, 0.82, 0)
        for _, l in ipairs(lines or {}) do GameTooltip:AddLine(l, 1, 1, 1, true) end
        GameTooltip:Show()
    end)
    b:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
end
local function solid(parent, r, g, b, a)
    local t = parent:CreateTexture(nil, "BACKGROUND")
    if t.SetColorTexture then t:SetColorTexture(r, g, b, a) end
    return t
end
local function pageRefresh() if ns.Raid.Page and ns.Raid.Page.Refresh then pcall(ns.Raid.Page.Refresh) end end
-- 同步包里的职业是中文名（「战士」）→ 颜色
local CN2FILE
local function cnColor(c)
    if not CN2FILE then CN2FILE = {}; for f, n in pairs(D.CLASS_CN) do CN2FILE[n] = f end end
    return D.CLASS_HEX[CN2FILE[c or ""] or (c or "")] or "ffffff"
end

function U.IsShown() return page ~= nil and page:IsShown() and true or false end

-- ---------- 页面 ----------
local function cellTip(cell)
    local m = cell.m
    if not (m and GameTooltip) then return end
    GameTooltip:SetOwner(cell, "ANCHOR_RIGHT")
    GameTooltip:AddLine("|cff" .. S.Color(m.cls) .. m.full .. "|r  " .. S.ClsName(m.cls) .. ((m.lv or 0) > 0 and ("  " .. m.lv) or ""), 1, 1, 1)
    if #m.miss > 0 then GameTooltip:AddLine(L("缺：", "Missing: ") .. table.concat(m.miss, L("、", ", ")), 1, 0.4, 0.4, true) end
    if #m.warn > 0 then GameTooltip:AddLine(L("注意：", "Note: ") .. table.concat(m.warn, L("、", ", ")), 1, 0.82, 0, true) end
    if m.unknown and m.online and not m.dead then
        local why = ({ far = L("太远 / 不在视野，读不到增益", "too far to read buffs"), secret = L("增益是加密值（副本里 / 战斗中），读不到", "buffs are secret values"),
            empty = L("一个增益都读不到（刚进视野？）", "no buffs readable") })[m.unknown] or m.unknown
        GameTooltip:AddLine(why, 0.6, 0.6, 0.6, true)
    end
    local h = m.has or {}
    local got = {}
    if h.flask then got[#got + 1] = L("合剂", "flask") .. (h.flask.left and (" " .. S.MMSS(h.flask.left)) or "") end
    for _, e in ipairs(h.elixir or {}) do got[#got + 1] = L("药剂", "elixir") .. (e.left and (" " .. S.MMSS(e.left)) or "") end
    if h.food then got[#got + 1] = L("食物", "food") .. (h.food.left and (" " .. S.MMSS(h.food.left)) or "") end
    for _, b in ipairs(h.bless or {}) do
        local bt = D.Bless(b.k)
        got[#got + 1] = L(bt.cn, bt.en) .. (b.by and ("(" .. b.by .. ")") or "")
    end
    if h.ss then got[#got + 1] = L("灵魂石", "soulstone") end
    if #got > 0 then GameTooltip:AddLine(L("有：", "Has: ") .. table.concat(got, "  "), 0.6, 0.9, 0.6, true) end
    if m.r then GameTooltip:AddLine(L("职责：", "Role: ") .. ({ tank = L("坦克", "Tank"), heal = L("治疗", "Healer"), dps = L("输出", "DPS") })[m.r] .. (m.rEst and L("（按职业估）", " (guessed)") or ""), 0.7, 0.7, 0.7) end
    GameTooltip:Show()
end

-- 名单页那一半：第一次切到「名单对照」才建（不看名单的人不占这十几行的内存）
local function buildRoster(p)
    if rawget(p, "rrows") then return end
    p.rhead = fs(p, 4, -52, 644)
    p.rsum = fs(p, 4, -68, 644)
    if p.rsum.SetWordWrap then p.rsum:SetWordWrap(true) end
    p.src = btn(p, 110, ""); p.src:SetPoint("TOPRIGHT", p, "TOPRIGHT", -196, -24)
    p.src:SetScript("OnClick", function()
        local cur = J.Current()
        J.SetSource(cur and cur.src == "import" and "event" or "import"); U.Refresh()
    end)
    tip(p.src, L("名单来源", "Source"), { L("同步包这场 = 装了 GuildInsight 公会插件时，更新器同步来的排团 / 报名名单（它团本页签选中的那场）；导入的 = 你粘贴的导入串。", "Synced raid sign-ups (needs GuildInsight) or the list you pasted.") })
    p.imp = btn(p, 60, L("导入", "Import")); p.imp:SetPoint("LEFT", p.src, "RIGHT", 4, 0)
    p.imp:SetScript("OnClick", function() U.OpenImport() end)
    p.invAll = btn(p, 120, ""); p.invAll:SetPoint("LEFT", p.imp, "RIGHT", 4, 0)
    if p.invAll.RegisterForClicks then p.invAll:RegisterForClicks("LeftButtonUp", "RightButtonUp") end
    p.invAll:SetScript("OnClick", function(_, mb)
        local incUnk = (mb == "RightButton")
        local r = J.InviteAll(incUnk)
        if r.sent > 0 then ns.Raid.Print(string.format(L("名单：已邀请 %d 人%s", "Invited %d%s"), r.sent, (r.left or 0) > 0 and string.format(L("，还剩 %d 人（第一个人进队转团后再点一次）", ", %d left"), r.left) or ""))
        elseif r.why == "notlead" then ns.Raid.Print(L("名单：你不是团长 / 助理，不能邀请", "Not leader / assist"))
        elseif r.errs and #r.errs > 0 then ns.Raid.Print(L("名单：邀请失败 ", "Invite failed ") .. r.errs[1])
        else ns.Raid.Print(incUnk and L("名单：没有可邀请的在线或未知成员", "No online or unknown players to invite") or L("名单：没有确认在线的正式成员（右键本按钮可试邀非公会/非好友的「未知」成员）", "No online members (right-click to try unknown members)")) end
        U.Refresh()
    end)
    tip(p.invAll, L("一键邀请", "Invite all"), {
        L("左键：邀请名单里确认在线（公会 / 角色好友 / 战网好友 / 最近密语或频道发言）、还没进团的正式成员，用全名。", "Left-click: invite confirmed online formal members."),
        L("右键：顺便试邀非公会 / 非好友的「未知」正式成员一次（未在线的系统反馈后自动标为离线）。", "Right-click: also try inviting unknown non-guild formal members once."),
        L("没组队时先拉 4 个，有人进队后自动转团队，再点一次拉剩下的；60 秒内不重复邀同一个人；替补可在行尾单点邀请。", "Auto-converts to raid after first join. 60s cooldown per player.") })
    p.rrows = {}
    for i = 1, RROWS do
        local r = CreateFrame("Frame", nil, p)
        r:SetSize(648, 20); r:SetPoint("TOPLEFT", 0, -116 - (i - 1) * 21)
        r.bg = solid(r, 1, 1, 1, 0.04); r.bg:SetAllPoints()
        r.t = fs(r, 4, -4, 560)
        r.inv = ns.Raid.TextButton(r, L("邀请", "Invite"), 58, 20); r.inv:SetPoint("RIGHT", -2, 0)
        r.inv:SetScript("OnClick", function(self)
            if not self.row then return end
            local ok, why = J.InviteRow(self.row)
            ns.Raid.Print(ok and (L("已邀请 ", "Invited ") .. (self.row.name or self.row.p.n)) or (L("没邀请：", "Not invited: ") .. tostring(why)))
            U.Refresh()
        end)
        r:Hide()   -- 默认藏：刷新填了内容才显示（出错时别留一列空「邀请」）
        p.rrows[i] = r
    end
    if ns.Raid.AI then pcall(ns.Raid.AI.Bar, p) end
end

-- 12-20 背包药剂检查页（第一次点「查药剂」才建，不看的人 0 框体开销）
local function bagRowTip(self)
    local row = self.row
    local BC = ns.Raid and ns.Raid.BagChk
    if not (row and BC and GameTooltip) then return end
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    local specTxt = ""
    if row.res and row.res.spec and row.res.spec ~= "" then
        local spn = (ns.Supply and ns.Supply.SpecName and ns.Supply.SpecName(row.res.spec)) or row.res.spec
        specTxt = " · " .. spn
    end
    GameTooltip:AddLine("|cff" .. S.Color(row.cls) .. row.name .. "|r  " .. S.ClsName(row.cls) .. specTxt, 1, 1, 1)
    if not row.res then
        GameTooltip:AddLine(L("未收到插件回传（可能未安装 GearInsight、正在战斗中、或已离线）",
            "No addon response (addon not installed, in combat, or offline)"), 0.7, 0.7, 0.7, true)
        GameTooltip:Show()
        return
    end
    GameTooltip:AddLine(string.format(L("齐备项：%d / %d（仅计背包与弹药栏，不含银行）", "Ready: %d / %d (bags only, excl. bank)"),
        row.res.okCnt or 0, row.res.totCnt or 0), 1, 0.82, 0)
    if #(row.res.miss or {}) > 0 then
        GameTooltip:AddLine(L("缺少物资：", "Missing:"), 1, 0.4, 0.4)
        for _, m in ipairs(row.res.miss) do
            GameTooltip:AddLine(string.format("  · %s：%d / %d", BC.ItemName(m.id), m.have, m.need), 1, 0.55, 0.55)
        end
    else
        GameTooltip:AddLine(L("当前档位物资全部齐备！", "All supplies ready for this tier!"), 0.2, 1, 0.6)
    end
    if #(row.res.have or {}) > 0 then
        GameTooltip:AddLine(L("包内已有：", "In bags:"), 0.6, 0.9, 0.6)
        for _, h in ipairs(row.res.have) do
            GameTooltip:AddLine(string.format("  · %s ×%d", BC.ItemName(h.id), h.have), 0.75, 0.95, 0.75)
        end
    end
    GameTooltip:Show()
end

local function buildBag(p)
    if rawget(p, "brows") then return end
    local BC = ns.Raid and ns.Raid.BagChk
    p.bhead = fs(p, 4, -52, 644)
    p.bsum = fs(p, 4, -68, 644)
    p.bPost = btn(p, 78, L("通报缺药", "Post miss")); p.bPost:SetPoint("TOPRIGHT", p, "TOPRIGHT", 0, -24)
    p.bPost:SetScript("OnClick", function()
        local b = ns.Raid and ns.Raid.BagChk
        if b then b.PostMissing() end
    end)
    tip(p.bPost, L("通报缺药（仅点击发送）", "Post missing (manual)"), { L("往团队/小队频道发一条缺药汇总，不带插件名，20 秒防连点；绝不自动发言。", "Posts missing summary to raid/party chat. Manual only.") })
    p.bAsk = btn(p, 78, L("发起检查", "Check")); p.bAsk:SetPoint("RIGHT", p.bPost, "LEFT", -3, 0)
    p.bAsk:SetScript("OnClick", function()
        local b = ns.Raid and ns.Raid.BagChk
        if b then b.Request(); U.Refresh() end
    end)
    tip(p.bAsk, L("发起全团背包药剂检查", "Query raid bags"), { L("通过静默插件通信让装了插件的团员自动回报背包内合剂/药剂/食物/药水与职业材料库存（不占聊天频道，10 秒冷却）。", "Silently asks addon users in raid to report their bag consumables.") })
    p.bTier = btn(p, 72, L("标准档", "Std")); p.bTier:SetPoint("RIGHT", p.bAsk, "LEFT", -3, 0)
    p.bTier:SetScript("OnClick", function()
        local b = ns.Raid and ns.Raid.BagChk
        if b then b.CycleTier(); U.Refresh() end
    end)
    tip(p.bTier, L("切换检查档位", "Switch tier"), { L("必备（核心必带）/ 标准（必备+推荐，默认）/ 冲榜（含按首领药水）。切完点「发起检查」生效。", "Core / Std / Parse tier. Click Check after switching.") })
    p.bRaid = btn(p, 82, BC and BC.RaidName(BC.raid) or L("海加尔峰", "Hyjal")); p.bRaid:SetPoint("RIGHT", p.bTier, "LEFT", -3, 0)
    p.bRaid:SetScript("OnClick", function()
        local b = ns.Raid and ns.Raid.BagChk
        if b then b.CycleRaid(); U.Refresh() end
    end)
    tip(p.bRaid, L("切换目标团本", "Switch raid"), { L("按 海加尔峰 → 深穴 → 奥妮克希亚 轮换对照清单。切完点「发起检查」生效。", "Cycle Hyjal / Deeps / Onyxia checklist.") })
    p.brows = {}
    for i = 1, BROWS do
        local r = CreateFrame("Frame", nil, p)
        r:SetSize(648, 21); r:SetPoint("TOPLEFT", 0, -88 - (i - 1) * 22)
        r.bg = solid(r, 1, 1, 1, 0.04); r.bg:SetAllPoints()
        r.t = fs(r, 6, -4, 636)
        r:EnableMouse(true)
        r:SetScript("OnEnter", bagRowTip)
        r:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
        r:Hide()
        p.brows[i] = r
    end
end

local function build(host)
    if page then return page end
    local p = CreateFrame("Frame", nil, host)
    p:SetSize(650, 432); p:SetPoint("TOPLEFT", 0, 0)
    p.head = fs(p, 4, -4, 644, "GameFontNormal")
    local y = -24
    p.scan = btn(p, 60, L("扫描", "Scan")); p.scan:SetPoint("TOPLEFT", 0, y)
    p.scan:SetScript("OnClick", function() S.Scan(); U.Refresh() end)
    tip(p.scan, L("扫描", "Scan"), { L("重新读一遍全团的增益 / 状态。页面开着时有变化会自动刷新（合并 1.5 秒一次，战斗中暂停）。", "Re-read everyone's buffs. Auto-refreshes while open (paused in combat).") })
    p.view = btn(p, 84, L("名单对照", "Roster")); p.view:SetPoint("LEFT", p.scan, "RIGHT", 4, 0)
    p.view:SetScript("OnClick", function() U.view = U.view == "roster" and "scan" or "roster"; U.offset = 0; U.Refresh() end)
    p.bagBtn = btn(p, 76, L("查药剂", "Bags")); p.bagBtn:SetPoint("LEFT", p.view, "RIGHT", 4, 0)
    p.bagBtn:SetScript("OnClick", function()
        if U.view == "bag" then U.view = "scan"
        else
            U.view = "bag"
            local b = ns.Raid and ns.Raid.BagChk
            if b and (b.askedAt or 0) == 0 then b.Request() end
        end
        U.offset = 0
        U.Refresh()
    end)
    tip(p.bagBtn, L("团队背包药剂检查", "Raid Bag Check"), { L("通过团队内静默插件通信，一键检查装了插件的团员背包里是否带齐合剂/药剂/食物/药水与职业特有材料。", "Silently check raid members' bag consumables & class reagents via addon messages.") })
    p.set = btn(p, 54, L("设置", "Settings")); p.set:SetPoint("LEFT", p.bagBtn, "RIGHT", 4, 0)
    p.set:SetScript("OnClick", function() if ns.TogglePageSettings then pcall(ns.TogglePageSettings, "raid", true) end end)
    tip(p.set, L("设置", "Settings"), { L("团队扫描各项开关（也在 设置 → 通用「团本」里，能搜）", "Raid scan options (also under Settings → General → Raids)") })
    -- 一键提醒（⛔ 默认关：设置里打开才显示；只在点的那一下发）
    p.wsp = btn(p, 96, L("密缺的人", "Whisper")); p.wsp:SetPoint("LEFT", p.set, "RIGHT", 10, 0)
    p.wsp:SetScript("OnClick", function()
        local r = S.WhisperMissing(S.Scan())
        ns.Raid.Print(string.format(L("团队扫描：密了 %d 人%s", "Whispered %d%s"), r.sent, r.skipped > 0 and string.format(L("（%d 人 60 秒内密过，没再密）", " (%d skipped)"), r.skipped) or ""))
    end)
    tip(p.wsp, L("密缺东西的人", "Whisper who's missing"), { L("给缺 BUFF / 合剂 / 食物的人各密一句「你缺：智力、合剂」。只在你点的时候发；同一个人 60 秒内不重复；一次最多 40 人。", "One whisper each: \"You're missing: ...\". Only when you click.") })
    p.post = btn(p, 110, L("发团队汇总", "Post summary")); p.post:SetPoint("LEFT", p.wsp, "RIGHT", 4, 0)
    p.post:SetScript("OnClick", function()
        S.Scan()
        local ok, why, n = S.PostGroup()
        if not ok then ns.Raid.Print(why == "cd" and string.format(L("团队扫描：%d 秒后再发", "Wait %ds"), n or 0) or L("团队扫描：没有要发的", "Nothing to post")) end
    end)
    tip(p.post, L("发团队汇总", "Post summary"), { L("往团队（小队）频道发一条「缺智力 6 人 → 法师 XX 补；没合剂 3 人…」。30 秒能发一次。", "Posts the summary to raid/party chat. 30s cooldown.") })

    -- 扫描页：小队格子（4 列 × 2 行，每队 5 格）
    p.grid = CreateFrame("Frame", nil, p); p.grid:SetSize(650, 220); p.grid:SetPoint("TOPLEFT", 0, -50)
    p.cells, p.gtitle = {}, {}
    for g = 1, 8 do
        local col, row = (g - 1) % 4, math.floor((g - 1) / 4)
        local gx, gy = col * 162, -row * 110
        p.gtitle[g] = fs(p.grid, gx + 2, gy, 158, "GameFontNormalSmall")
        p.cells[g] = {}
        for i = 1, 5 do
            local c = CreateFrame("Frame", nil, p.grid)
            c:SetSize(158, 18); c:SetPoint("TOPLEFT", gx, gy - 14 - (i - 1) * 19)
            c.bg = solid(c, 0.2, 0.2, 0.2, 0.3); c.bg:SetAllPoints()
            c.t = fs(c, 4, -3, 150)
            c:EnableMouse(true)
            c:SetScript("OnEnter", cellTip)
            c:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
            p.cells[g][i] = c
        end
    end
    p.lines = {}
    for i = 1, LINES do p.lines[i] = fs(p, 4, -274 - (i - 1) * 14, 644) end
    p.empty = fs(p, 4, -70, 644, "GameFontHighlight")
    if p.empty.SetWordWrap then p.empty:SetWordWrap(true) end

    if p.EnableMouseWheel then p:EnableMouseWheel(true) end
    p:SetScript("OnMouseWheel", function(_, delta) U.offset = math.max(0, (U.offset or 0) + (delta > 0 and -3 or 3)); U.Refresh() end)
    page = p
    U._page = p
    return p
end

local function showScanParts(on)
    local p = page
    p.grid:SetShown(on)
    for _, l in ipairs(p.lines) do l:SetShown(on) end
end
local function showRosterParts(on)
    local p = page
    if not rawget(p, "rrows") then if not on then return end; buildRoster(p) end
    p.rhead:SetShown(on); p.rsum:SetShown(on); p.src:SetShown(on); p.imp:SetShown(on); p.invAll:SetShown(on)
    for _, r in ipairs(p.rrows) do if not on then r:Hide() end end
    if rawget(p, "aiBar") then p.aiBar:SetShown(on) end
end
local function showBagParts(on)
    local p = page
    if not rawget(p, "brows") then if not on then return end; buildBag(p) end
    p.bhead:SetShown(on); p.bsum:SetShown(on); p.bRaid:SetShown(on); p.bTier:SetShown(on); p.bAsk:SetShown(on); p.bPost:SetShown(on)
    for _, r in ipairs(p.brows) do if not on then r:Hide() end end
end

local function cellText(m)
    local t = "|cff" .. S.Color(m.cls) .. m.name .. "|r"
    local tag = m.miss[1] or m.warn[1]
    if m.color == "gray" then tag = L("读不到", "?") end
    if tag then t = t .. " |cffdddddd" .. tag .. (#m.miss > 1 and ("+" .. (#m.miss - 1)) or "") .. "|r" end
    return t
end

function U.RefreshScan()
    local p = page
    local rep = S.last or S.Scan()
    p.empty:SetShown(rep.solo == true)
    if rep.solo then
        p.head:SetText(L("团队扫描", "Raid scan"))
        p.empty:SetText(L("|cff999999不在队伍里。进了团队 / 小队才有内容（BUFF、合剂、食物、灵魂石、阵容、拾取设置）。\n「名单对照」不用组队也能看、能邀请。|r", "|cff999999Not in a group. Join a raid or party first.|r"))
        p.grid:Hide()
        for _, l in ipairs(p.lines) do l:Hide() end
        return
    end
    p.head:SetText(S.Summary(rep) .. (rep.combat and L("  |cffff9900战斗中：增益读不准，脱战自动重扫|r", "  |cffff9900in combat|r") or ""))
    local byG = {}
    for _, m in ipairs(rep.members) do
        local g = math.max(1, math.min(8, m.group or 1))
        byG[g] = byG[g] or {}
        table.insert(byG[g], m)
    end
    local maxG = API.inRaid() and 8 or 1
    for g = 1, 8 do
        local list = byG[g] or {}
        p.gtitle[g]:SetText((g <= maxG) and string.format(L("%d 队", "Group %d"), g) or "")
        for i = 1, 5 do
            local c = p.cells[g][i]
            local m = list[i]
            c.m = m
            if m and g <= maxG then
                local col = COLORS[m.color] or COLORS.gray
                if c.bg.SetColorTexture then c.bg:SetColorTexture(col[1], col[2], col[3], col[4]) end
                c.t:SetText(cellText(m)); c:Show()
            elseif g <= maxG then
                if c.bg.SetColorTexture then c.bg:SetColorTexture(0.2, 0.2, 0.2, 0.15) end
                c.t:SetText(""); c:Show()
            else c:Hide() end
        end
    end
    local lines = rep.lines or {}
    local maxOff = math.max(0, #lines - LINES)
    U.offset = math.min(U.offset or 0, maxOff)
    for i = 1, LINES do
        local l = lines[U.offset + i]
        p.lines[i]:SetText(l and l[1] or (i == 1 and L("|cff999999所有检查都关了（设置里打开）|r", "|cff999999All checks are off|r") or ""))
    end
end

local ST_TXT = function(st)
    return ({ group = L("|cff33ff99已在团|r", "|cff33ff99in group|r"), online = L("|cff66bbff在线|r", "|cff66bbffonline|r"),
        offline = L("|cff777777离线|r", "|cff777777offline|r"), unknown = L("|cff999999未知|r", "|cff999999unknown|r") })[st] or st
end
local ROLE_TXT = function(r) return ({ tank = L("坦", "T"), heal = L("治", "H"), dps = L("输出", "D") })[r or ""] or "" end

function U.RefreshRoster()
    local p = page
    local list = J.Current()
    p.empty:SetShown(list == nil)
    p.src:SetText(list and list.src == "import" and L("来源：导入的", "Src: imported") or L("来源：同步包", "Src: synced"))
    p.src:SetShown(ns.Raid.Ev() ~= nil)   -- 没装 GuildInsight = 没有同步包，只有导入
    if not list then
        p.head:SetText(L("名单对照", "Roster check"))
        p.empty:SetText(L("|cff999999还没有名单。\n· 点「导入」粘贴名单：每行一个「名 姓 坦/治疗/输出 替补」，或网站排团页复制的导入串（GIRP2|… / GIRP1|…）；\n· 装了 GuildInsight 公会插件时，会长在网站 / 小程序排好的那场会自动出现在这里。|r",
            "|cff999999No list yet. Paste one with Import (or install GuildInsight for synced raid plans).|r"))
        p.rhead:SetText(""); p.rsum:SetText(""); p.invAll:SetText(L("一键邀请", "Invite all"))
        for _, r in ipairs(p.rrows) do r:Hide() end
        return
    end
    local cmp = J.Compare(list)
    local q = J.Queue(cmp)
    local qAll = J.Queue(cmp, true)
    local unkQ = #qAll - #q
    p.head:SetText(string.format(L("名单对照：%s", "Roster: %s"), list.title ~= "" and list.title or L("（没标题）", "(untitled)")))
    p.rhead:SetText(string.format(L("正式 %d 人" .. ((cmp.race or 0) > 0 and (" + |cffff9933同时邀请中 " .. cmp.race .. "|r") or "") .. " + |cffffd200替补 %d|r · |cff33ff99已在团 %d|r · |cff66bbff在线 %d|r · |cff777777离线 %d|r · |cff999999未知 %d|r（公会 / 角色与战网好友 / 密语可识别；未知可直接点「试邀」或右键一键邀请）",
        "%d main + %d subs · in group %d · online %d · offline %d · unknown %d"), cmp.main or 0, cmp.bench or 0, cmp.inGroup, cmp.online, cmp.offline, cmp.unknown))
    local parts = {}
    local noShow = {}
    for _, r in ipairs(cmp.noShow) do noShow[#noShow + 1] = r.p.n end
    if #noShow > 0 then parts[#parts + 1] = string.format(L("|cffff6060报名了没来 %d|r：%s", "|cffff6060Signed, not here %d|r: %s"), #noShow, S.Join(noShow, 6)) end
    if API.inGroup() and #cmp.extra > 0 then parts[#parts + 1] = string.format(L("|cffffd200来了没报名 %d|r：%s", "|cffffd200Here, not signed %d|r: %s"), #cmp.extra, S.Join(cmp.extra, 6)) end
    if #cmp.subs > 0 then
        local s = {}
        for _, x in ipairs(cmp.subs) do s[#s + 1] = x.sub .. L(" 顶 ", " for ") .. x.out end
        parts[#parts + 1] = L("|cff66bbff替补能顶|r：", "|cff66bbffSubs|r: ") .. table.concat(s, L("、", ", "))
    end
    if list.src == "event" and ns.Raid.GIScanOn() then parts[#parts + 1] = L("|cff999999这份是 GuildInsight 同步来的名单：上线提示由 GuildInsight 发，这里不重复|r", "|cff999999Synced list: GuildInsight sends the login alerts|r") end
    p.rsum:SetText(#parts > 0 and table.concat(parts, "\n") or L("|cff33ff99名单里的人都到了|r", "|cff33ff99Everyone listed is here|r"))
    local canInv = S.Opt("rosterInvite") and J.CanLead()
    p.invAll:SetText((#q == 0 and unkQ > 0) and string.format(L("右键试邀 %d", "R-try %d"), unkQ) or string.format(L("一键邀请 %d", "Invite all %d"), #q))
    p.invAll:SetShown(S.Opt("rosterInvite") and true or false)
    if p.invAll.SetEnabled then p.invAll:SetEnabled(canInv and (#q > 0 or unkQ > 0)) end
    -- 没进团的排前面（在线 → 未知 → 离线），已在团的放后面（⛔ 只按状态排，不按任何「分」）
    local ORDER = { online = 1, unknown = 2, offline = 3, group = 4 }
    local rows = {}
    for _, r in ipairs(cmp.rows) do rows[#rows + 1] = r end
    table.sort(rows, function(a, b)
        if ORDER[a.st] ~= ORDER[b.st] then return ORDER[a.st] < ORDER[b.st] end
        if (a.p.st == "bench") ~= (b.p.st == "bench") then return a.p.st ~= "bench" end
        return tostring(a.p.n) < tostring(b.p.n)
    end)
    local maxOff = math.max(0, #rows - RROWS)
    U.offset = math.min(U.offset or 0, maxOff)
    local recent = J.DB().invited
    for i = 1, RROWS do
        local r = p.rrows[i]
        local row = rows[U.offset + i]
        r.row = row; r.inv.row = row
        if row then
            local pp = row.p
            local t = (pp.c and ("|cff" .. cnColor(pp.c) .. pp.n .. "|r") or ("|cffffffff" .. pp.n .. "|r"))
            t = t .. "  " .. ROLE_TXT(pp.r) .. (pp.state == "r" and L(" |cffff9933同时邀请中|r", " |cffff9933racing|r") or pp.st == "bench" and L(" |cffffd200替补|r", " |cffffd200bench|r") or "") .. "   " .. ST_TXT(row.st)
            local viaTag = ({ friend = L(" (好友)", " (friend)"), bnet = L(" (战网)", " (BNet)"),
                whisper = L(" (密语)", " (whisper)"), chat = L(" (频道)", " (chat)"), inv = L(" (试邀未在线)", " (offline)") })[row.via or ""]
            if viaTag then t = t .. "|cff999999" .. viaTag .. "|r" end
            if row.me then t = t .. L(" |cff66bbff(我)|r", " |cff66bbff(me)|r") end
            local inv = recent[row.key] and API.now() - recent[row.key] < J.REINVITE
            if inv then t = t .. L("  |cff999999刚邀请过|r", "  |cff999999invited|r") end
            r.t:SetText(t)
            if r.inv.SetText then r.inv:SetText(row.st == "unknown" and L("试邀", "Try") or L("邀请", "Invite")) end
            r.inv:SetShown(canInv and (row.st == "online" or row.st == "unknown") and not row.me and not inv)
            r:Show()
        else r:Hide() end
    end
end

function U.RefreshBag()
    local p = page
    local BC = ns.Raid and ns.Raid.BagChk
    if not BC then
        p.head:SetText(L("背包药剂检查", "Bag check"))
        p.empty:SetText(L("|cff999999背包检查模块未加载|r", "|cff999999Bag check module missing|r"))
        p.empty:Show()
        return
    end
    p.empty:Hide()
    local rep = BC.Report()
    p.bRaid:SetText(BC.RaidName(BC.raid))
    p.bTier:SetText(BC.TierName(BC.tier) .. L("档", ""))
    p.head:SetText(string.format(L("背包药剂检查 · %s（%s档）", "Bag check · %s (%s)"), BC.RaidName(rep.raid), BC.TierName(rep.tier)))
    p.bhead:SetText(string.format(L("已回应 %d/%d · |cff33ff99齐备 %d|r · |cffff6060缺药 %d|r · |cff999999未回应 %d|r（仅装本插件团员静默回传）",
        "Responded %d/%d · |cff33ff99Ready %d|r · |cffff6060Missing %d|r · |cff999999No reply %d|r"),
        rep.responded, rep.total, rep.ok, rep.miss, rep.none))
    p.bsum:SetText(L("|cff999999悬停任意一行看包内详细库存与职业材料（不含银行）；未回应可能是未装插件、战斗中或离线。|r",
        "|cff999999Hover any row for bag details (excl. bank); no reply = no addon, in combat, or offline.|r"))
    local rows = rep.rows or {}
    local maxOff = math.max(0, #rows - BROWS)
    U.offset = math.min(U.offset or 0, maxOff)
    for i = 1, BROWS do
        local r = p.brows[i]
        local row = rows[U.offset + i]
        r.row = row
        if row then
            local spn = ""
            if row.res and row.res.spec and row.res.spec ~= "" then
                spn = " |cff999999[" .. ((ns.Supply and ns.Supply.SpecName and ns.Supply.SpecName(row.res.spec)) or row.res.spec) .. "]|r"
            end
            local nameStr = "|cff" .. S.Color(row.cls) .. row.name .. "|r" .. spn
            local tail
            if row.st == "ok" then
                if r.bg.SetColorTexture then r.bg:SetColorTexture(0.08, 0.35, 0.14, 0.25) end
                tail = string.format(L("  |cff33ff99[齐备] (%d/%d)|r", "  |cff33ff99[Ready] (%d/%d)|r"), row.res.okCnt, row.res.totCnt)
            elseif row.st == "miss" then
                if r.bg.SetColorTexture then r.bg:SetColorTexture(0.45, 0.08, 0.08, 0.28) end
                local items = {}
                for k = 1, math.min(3, #row.res.miss) do
                    local m = row.res.miss[k]
                    items[#items + 1] = BC.ItemName(m.id) .. "(" .. m.have .. "/" .. m.need .. ")"
                end
                if #row.res.miss > 3 then items[#items + 1] = string.format(L("等%d项", "+%d"), #row.res.miss) end
                tail = string.format(L("  |cffff6060缺 %d 项：|r%s", "  |cffff6060Miss %d: |r%s"), #row.res.miss, table.concat(items, "、"))
            else
                if r.bg.SetColorTexture then r.bg:SetColorTexture(1, 1, 1, (i % 2 == 0) and 0.03 or 0.06) end
                tail = row.online == false and L("  |cff777777离线|r", "  |cff777777Offline|r")
                    or L("  |cff777777未回应（未装插件/战斗中）|r", "  |cff777777No reply (no addon / in combat)|r")
            end
            r.t:SetText(nameStr .. tail)
            r:Show()
        else
            r:Hide()
        end
    end
end

function U.Refresh()
    if not (page and page:IsShown()) then return end
    local p = page
    local remind = S.Opt("remind") and true or false
    p.wsp:SetShown(remind and U.view == "scan"); p.post:SetShown(remind and U.view == "scan")
    p.scan:SetShown(U.view == "scan")
    p.view:SetText(U.view == "roster" and L("回扫描", "Back") or L("名单对照", "Roster"))
    p.view:SetShown(S.Opt("roster") and true or false)
    if p.bagBtn then
        p.bagBtn:SetText(U.view == "bag" and L("回扫描", "Back") or L("查药剂", "Bags"))
    end
    if U.view == "roster" and not S.Opt("roster") then U.view = "scan" end
    showScanParts(U.view == "scan"); showRosterParts(U.view == "roster"); showBagParts(U.view == "bag")
    local fn = U.view == "scan" and U.RefreshScan or (U.view == "roster" and U.RefreshRoster or U.RefreshBag)
    local ok, err = pcall(fn)
    U.lastErr = (not ok) and tostring(err) or nil
    if not ok then U.ShowError(U.view, err) end
    if U.view == "roster" and rawget(p, "aiBar") then pcall(ns.Raid.AI.BarRefresh, p) end
end

-- 刷新出错：页面上留一行灰字说明，别留空白 / 一列空「邀请」
function U.ShowError(view, err)
    local p = page
    if not p then return end
    local msg = tostring(err or ""):gsub("^.-([%w_%-]+%.lua:%d+:)", "%1")   -- 只留「文件.lua:行:」+ 原因
    if view == "roster" then
        p.head:SetText(L("名单对照", "Roster check"))
        if rawget(p, "rrows") then
            p.rhead:SetText(""); p.rsum:SetText("")
            for _, r in ipairs(p.rrows) do r:Hide() end
        end
    else
        p.head:SetText(L("团队扫描", "Raid scan"))
        p.grid:Hide()
        for _, l in ipairs(p.lines) do l:Hide() end
    end
    p.empty:SetText("|cff999999" .. (view == "roster" and L("名单读取出错：", "Roster error: ") or L("扫描出错：", "Scan error: ")) .. msg .. "|r")
    p.empty:Show()
end

-- RaidPage.lua 切到「团队扫描」时调：host = 页签内容区；返回 false = 关着（不显示）
function U.Show(host)
    if not S.Opt("on") then U.Hide(); return false end
    build(host)
    page:Show()
    if S.dirty or not S.last then S.dirty = false; S.Scan() end
    U.Refresh()
    return true
end
function U.Hide() if page then page:Hide() end end
function U.Open(view)
    U.view = view or U.view
    S.Scan()
    pageRefresh()
end

-- ---------- 导入窗 ----------
function U.OpenImport()
    if not impF then
        local W = ns.W
        impF = W.Panel("GearInsightForeverRaidImport", UIParent, 520, 360, L("导入排团名单", "Import roster"))
        if W.Draggable then W.Draggable(impF) end
        impF:SetPoint("CENTER", 0, 60); impF:SetFrameStrata("DIALOG")
        local b = impF.body
        local hint = fs(b, 0, 0, 496)
        if hint.SetWordWrap then hint:SetWordWrap(true) end
        hint:SetText(L("|cff999999粘贴名单：每行一个「名 姓 坦/治疗/输出 替补」（职责、替补可省），第一行可写「#标题」；或网站排团页「复制插件导入串」（GIRP2|… / GIRP1|…）。名字要带姓，邀请用全名。|r",
            "|cff999999One per line: \"First Last [tank/heal/dps] [bench]\"; optional first line \"#Title\"; or a GIRP2| / GIRP1| string.|r"))
        local box = CreateFrame("ScrollFrame", nil, b, "UIPanelScrollFrameTemplate")
        box:SetPoint("TOPLEFT", 0, -40); box:SetSize(474, 220)
        impF.eb = CreateFrame("EditBox", nil, box)
        impF.eb:SetMultiLine(true); impF.eb:SetAutoFocus(false); impF.eb:SetFontObject(ChatFontNormal or "GameFontHighlight")
        impF.eb:SetWidth(470); impF.eb:SetHeight(220)
        impF.eb:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
        if box.SetScrollChild then box:SetScrollChild(impF.eb) end
        impF.msg = fs(b, 0, -270, 300)
        impF.ok = btn(b, 100, L("导入", "Import")); impF.ok:SetPoint("BOTTOMRIGHT", 0, 0)
        impF.ok:SetScript("OnClick", function()
            local p = J.Import(impF.eb:GetText() or "")
            if not p then impF.msg:SetText(L("|cffff6060没读到名字|r", "|cffff6060No names found|r")); return end
            ns.Raid.Print(string.format(L("名单：导入 %d 人%s", "Imported %d%s"), #p.ppl, p.title and p.title ~= "" and ("（" .. p.title .. "）") or ""))
            impF:Hide()
            U.view = "roster"
            pageRefresh()
        end)
        impF.cancel = btn(b, 80, L("取消", "Cancel")); impF.cancel:SetPoint("RIGHT", impF.ok, "LEFT", -6, 0)
        impF.cancel:SetScript("OnClick", function() impF:Hide() end)
    end
    impF.msg:SetText("")
    impF:Show()
    return impF
end
