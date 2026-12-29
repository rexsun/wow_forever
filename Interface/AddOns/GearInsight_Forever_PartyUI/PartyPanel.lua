-- HOLD：队长分配 · 大面板 v2（2026 暗黑磨砂玻璃 + 图标 + 职业色 + 分类筛选 + 滚轮无限行 + 模板 + 精准催补）
--   按需子插件 GearInsight_Forever_PartyUI：点小面板「分配」/ /gi ps 才加载
--   队长（团队：团长 / 助理；5 人队：谁都行）：
--     ① 顶栏：实时发布状态胶囊 + [方案 ▼]（保存/读取团本方案模板）+ 关闭；
--     ② Bento 筛选与覆盖率条：[全部 / 常规 / 祝福 / 光环 / 术士] 分类切换 + 实时覆盖 KPI；
--     ③ 无限行滚轮列表（不再 14 行截断）：状态色条 + 法术图标 + 服务名 + 职业色负责人▼ + 目标▼（支持职责/小队/职业/人名）+ 实时状态（含光环开错/未开）+ 删；
--     ④ 底栏：[出建议] [加一条] [下发] [发到队伍] [检查] [密每个人] [催补缺口]（只私聊当前真有缺口的负责人）。
-- ⛔ 普通框体（没有安全按钮），不建 OnUpdate；下发 = 插件消息；说话只在 PartyPost.lua 的按钮回调里
local _, ns = ...; ns = _G.GearInsightForever or ns
local PP = ns and ns.PartyPlan
local B = ns and ns.BuffCheck
if not (PP and B and PP.Set) or ns.PartyUI then return end

local UI = { ROWS = 12, rows = {}, cat = "all", scroll = 0 }
ns.PartyUI = UI
local function L(zh, en) return ns.L and ns.L(zh, en) or zh end
local FONT = STANDARD_TEXT_FONT or "Fonts\\ARKai_T.ttf"
local PW, ROW_H = 620, 23
local SS_IDS = { [20707] = true, [20762] = true, [20763] = true, [20764] = true, [20765] = true, [27239] = true }
local win
function UI.Roster() return PP.Roster(B.members) end
function UI.CanEdit() return PP.MayEdit(UI.Roster()) end

-- ---------- 草稿 ----------
function UI.Load()
    local r = UI.Roster()
    if PP.cur then UI.draft, UI.state = PP.Copy(PP.cur), "pub"
    elseif PP.MayEdit(r) and PP.Opt("suggest") then UI.draft, UI.state = { v = PP.V, rev = 0, a = PP.Suggest(r) }, "sug"
    else UI.draft, UI.state = { v = PP.V, rev = 0, a = {} }, "none" end
    UI.post, UI.scroll = nil, 0
end
function UI.Dirty() UI.state, UI.post = "dirty", nil; UI.Refresh() end
function UI.Suggest()
    if not UI.CanEdit() then return end
    UI.draft = PP.Resuggest(UI.draft, UI.Roster())
    UI.scroll = 0
    UI.Dirty()
end
function UI.Publish()
    if not UI.CanEdit() then return end
    if PP.Publish(UI.draft) then
        UI.draft, UI.state = PP.Copy(PP.cur), "pub"
        ns.Print(string.format(L("分配已下发（第 %d 版，%d 条）", "Assignments sent (rev %d, %d entries)"), PP.cur.rev, #PP.cur.a))
    end
    UI.Refresh()
end
-- 负责人走了：按建议改派（⛔ 点了才改；改完当场下发）
function UI.Reassign()
    if not UI.CanEdit() then return end
    local d = UI.draft
    for n in pairs(PP.gone or {}) do d = PP.Reassign(n, d, UI.Roster()) end
    UI.draft = d
    UI.Publish()
end
function UI.OnPlan(why)
    if UI.state ~= "dirty" or why == "mine" then UI.Load() end
    UI.Refresh()
end

-- ---------- 一条现在怎么样 → 显示文案, 状态键(ok/miss/soon/info/draft), 悬停详情 ----------
function UI.Status(e)
    local s = PP.BYK[e.s]
    if not s then return "|cffff9933" .. L("？（需要更新）", "? (update needed)") .. "|r", "soon" end
    local g = PP.gone and PP.gone[e.who]
    if g or not PP.Find(UI.Roster(), e.who) then
        return "|cfffb7185" .. L("没人负责", "uncovered") .. (g == "off" and L("（掉线）", " (offline)") or L("（离队）", " (left)")) .. "|r", "miss"
    end
    if UI.state ~= "pub" then return "|cff94a3b8" .. L("未下发", "not sent") .. "|r", "draft" end
    if s.t then
        for _, row in ipairs(B.rows or {}) do
            if row.t == s.t then
                local w = row.who and row.who[e.who]
                if w and #w.miss > 0 then
                    local sn = {}
                    for i = 1, math.min(#w.miss, 2) do sn[#sn + 1] = PP.Short(w.miss[i]) end
                    local tail = ": " .. table.concat(sn, L("、", ",")) .. (#w.miss > 2 and "…" or "")
                    return "|cfffb7185" .. string.format(L("缺%d", "m%d"), #w.miss) .. tail .. "|r", "miss", L("缺少：", "Missing: ") .. table.concat(w.miss, L("、", ", "))
                end
                if w and #w.soon > 0 then
                    local sn = {}
                    for _, x in ipairs(w.soon) do sn[#sn + 1] = PP.Short(x.name) end
                    return "|cfffbbf24" .. string.format(L("快到期 %d", "expiring %d"), #w.soon) .. "|r", "soon", L("快到期：", "Expiring: ") .. table.concat(sn, L("、", ", "))
                end
                return "|cff4ade80" .. L("都有", "ok") .. "|r", "ok"
            end
        end
        return "|cff94a3b8-|r", "draft"
    elseif s.auraKey then
        for _, row in ipairs(B.rows or {}) do
            if row.t and row.t.k == "aura" and row.qs then
                for _, q in ipairs(row.qs) do
                    if q.n == e.who then
                        if q.st == "on" and q.s and q.s.k == s.auraKey then
                            return "|cff4ade80" .. L("已开", "active") .. "|r", "ok"
                        elseif q.st == "on" and q.s then
                            local wn = L(q.s.cn, q.s.en)
                            return "|cfffbbf24" .. L("开错(", "wrong(") .. wn .. ")|r", "soon", string.format(L("应开 %s，当前开了 %s", "Assigned %s, running %s"), PP.SvcName(e.s), wn)
                        elseif q.st == "off" then
                            return "|cfffb7185" .. L("未开", "off") .. "|r", "miss", L("该圣骑士当前未开光环", "Paladin has no aura active")
                        end
                    end
                end
            end
        end
        return "|cff94a3b8" .. L("待检", "wait") .. "|r", "info"
    elseif s.ss then
        local tgt = tostring(e.to or ""):match("^n:([^,]+)")
        if tgt then
            for _, m in ipairs(B.members or {}) do
                if PP.Short(m.name) == tgt and m.auras then
                    for _, a in ipairs(m.auras) do
                        if a.sid and SS_IDS[a.sid] then return "|cffc084fc" .. L("已绑", "bound") .. "|r", "ok" end
                    end
                end
            end
            return "|cfffbbf24" .. L("待绑", "pending") .. "|r", "info", string.format(L("灵魂石目标：%s", "Soulstone target: %s"), tgt)
        end
        return "|cffc084fc" .. L("灵魂石", "SS") .. "|r", "info"
    elseif s.boss then
        return "|cffc084fc" .. L("全程", "boss") .. "|r", "info"
    end
    return "|cff94a3b8-|r", "draft"
end

-- ---------- 暗黑磨砂玻璃组件 ----------
local function border1px(f, r, g, b, a)
    local t1 = f:CreateTexture(nil, "BORDER"); t1:SetColorTexture(r, g, b, a); t1:SetHeight(1); t1:SetPoint("TOPLEFT"); t1:SetPoint("TOPRIGHT")
    local t2 = f:CreateTexture(nil, "BORDER"); t2:SetColorTexture(r, g, b, a); t2:SetHeight(1); t2:SetPoint("BOTTOMLEFT"); t2:SetPoint("BOTTOMRIGHT")
    local t3 = f:CreateTexture(nil, "BORDER"); t3:SetColorTexture(r, g, b, a); t3:SetWidth(1); t3:SetPoint("TOPLEFT"); t3:SetPoint("BOTTOMLEFT")
    local t4 = f:CreateTexture(nil, "BORDER"); t4:SetColorTexture(r, g, b, a); t4:SetWidth(1); t4:SetPoint("TOPRIGHT"); t4:SetPoint("BOTTOMRIGHT")
    return { t1, t2, t3, t4 }
end
local function setBorder(bd, r, g, b, a)
    for _, t in ipairs(bd) do t:SetColorTexture(r, g, b, a) end
end
local function button(parent, w, fn, h)
    local b = CreateFrame("Button", nil, parent)
    b:SetSize(w, h or 20); b.w = w
    b.bg = b:CreateTexture(nil, "BACKGROUND"); b.bg:SetAllPoints(b); b.bg:SetColorTexture(0.10, 0.13, 0.20, 0.92)
    b.bd = border1px(b, 0.58, 0.66, 0.78, 0.18)
    b.hl = b:CreateTexture(nil, "HIGHLIGHT"); b.hl:SetAllPoints(b); b.hl:SetColorTexture(0.45, 0.70, 0.98, 0.16)
    b.fs = b:CreateFontString(nil, "OVERLAY"); b.fs:SetFont(FONT, 11, "")
    b.fs:SetPoint("LEFT", 5, 0); b.fs:SetPoint("RIGHT", -5, 0); b.fs:SetJustifyH("LEFT")
    b.fs:SetTextColor(0.88, 0.92, 0.98)
    if b.fs.SetWordWrap then b.fs:SetWordWrap(false) end
    b:SetScript("OnClick", fn)
    return b
end
UI.Button = button
local function text(parent, sz, outline)
    local f = parent:CreateFontString(nil, "OVERLAY"); f:SetFont(FONT, sz or 11, outline or "")
    f:SetJustifyH("LEFT"); f:SetTextColor(0.86, 0.90, 0.96)
    if f.SetWordWrap then f:SetWordWrap(false) end
    return f
end
UI.CLS_HEX = { WARRIOR = "c79c6e", PALADIN = "f58cba", HUNTER = "abd473", ROGUE = "fff569", PRIEST = "f1f5f9",
    SHAMAN = "2494f8", MAGE = "40c7eb", WARLOCK = "a68cf0", DRUID = "ff7d0a" }
local function clsColor(c, s)
    local h = c and UI.CLS_HEX[c]
    return h and ("|cff" .. h .. s .. "|r") or s
end
local function spellTex(sid)
    if not sid then return "Interface\\Icons\\INV_Misc_QuestionMark" end
    local ok, tex = pcall((C_Spell and C_Spell.GetSpellTexture) or GetSpellTexture, sid)
    return (ok and tex) or "Interface\\Icons\\INV_Misc_QuestionMark"
end

local CATS = {
    { "all",     "全部", "All" },
    { "miss",    "未刷", "Miss" },
    { "buff",    "常规", "Buffs" },
    { "bless",   "祝福", "Bless" },
    { "aura",    "光环", "Auras" },
    { "warlock", "术士", "Lock" },
}
local ST_RGB = {
    ok    = { 0.29, 0.87, 0.50 },
    miss  = { 0.98, 0.44, 0.52 },
    soon  = { 0.98, 0.75, 0.15 },
    info  = { 0.75, 0.52, 0.99 },
    draft = { 0.45, 0.52, 0.64 },
}

local function row(i)
    local r = CreateFrame("Frame", nil, win)
    r:SetSize(PW - 20, ROW_H - 1)
    r:SetPoint("TOPLEFT", 10, -104 - (i - 1) * ROW_H)
    r:EnableMouse(true)
    r.bg = r:CreateTexture(nil, "BACKGROUND"); r.bg:SetAllPoints(r)
    r.bg:SetColorTexture(0.068, 0.088, 0.138, i % 2 == 1 and 0.64 or 0.34)
    r.acc = r:CreateTexture(nil, "OVERLAY"); r.acc:SetWidth(3); r.acc:SetPoint("TOPLEFT", 0, -1); r.acc:SetPoint("BOTTOMLEFT", 0, 1)
    r.ic = r:CreateTexture(nil, "OVERLAY"); r.ic:SetSize(16, 16); r.ic:SetPoint("LEFT", 8, 0)
    if r.ic.SetTexCoord then r.ic:SetTexCoord(0.08, 0.92, 0.08, 0.92) end
    r.svc = text(r, 11, "OUTLINE"); r.svc:SetPoint("LEFT", 28, 0); r.svc:SetWidth(72)
    r.who = button(r, 110, function(self) if UI.PickWho then UI.PickWho(self, rawget(r, "entryIdx") or i) end end, 19); r.who:SetPoint("LEFT", 102, 0)
    r.to = button(r, 204, function(self) if UI.PickTo then UI.PickTo(self, rawget(r, "entryIdx") or i) end end, 19); r.to:SetPoint("LEFT", 216, 0)
    r.st = text(r, 11, "OUTLINE"); r.st:SetPoint("LEFT", 424, 0); r.st:SetWidth(148)
    r.del = button(r, 20, function()
        local idx = rawget(r, "entryIdx")
        if UI.CanEdit() and idx and UI.draft.a[idx] then table.remove(UI.draft.a, idx); UI.Dirty() end
    end, 19); r.del:SetPoint("RIGHT", -4, 0)
    r.del.fs:SetJustifyH("CENTER"); r.del.fs:SetText("|cfffb7185x|r")
    r:SetScript("OnEnter", function(self)
        local tip = rawget(self, "tipTxt")
        local e = rawget(self, "entryObj")
        if not (e and GameTooltip) then return end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:ClearLines()
        GameTooltip:AddLine(PP.SvcName(e.s) .. " · " .. tostring(e.who or ""), 0.95, 0.97, 1)
        GameTooltip:AddLine(L("负责对象：", "Targets: ") .. PP.ToText(e.to, false, e.s), 0.72, 0.80, 0.90, true)
        if tip and tip ~= "" then GameTooltip:AddLine(tip, 0.98, 0.75, 0.30, true) end
        GameTooltip:Show()
    end)
    r:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
    UI.rows[i] = r
    return r
end

local function build()
    win = CreateFrame("Frame", "GearInsightForeverPartyPlan", UIParent, BackdropTemplateMixin and "BackdropTemplate" or nil)
    win:SetSize(PW, 320); win:SetFrameStrata("HIGH"); win:SetClampedToScreen(true); win:SetMovable(true); win:EnableMouse(true)
    if win.EnableMouseWheel then
        win:EnableMouseWheel(true)
        win:SetScript("OnMouseWheel", function(_, delta)
            local tot = rawget(UI, "filteredN") or 0
            local maxS = math.max(0, tot - UI.ROWS)
            if maxS == 0 then return end
            UI.scroll = math.max(0, math.min(maxS, (UI.scroll or 0) - (delta > 0 and 1 or -1)))
            UI.Refresh()
        end)
    end
    win.bg = win:CreateTexture(nil, "BACKGROUND"); win.bg:SetAllPoints(win); win.bg:SetColorTexture(0.043, 0.055, 0.086, 0.96)
    border1px(win, 0.58, 0.66, 0.78, 0.24)
    local acc = win:CreateTexture(nil, "OVERLAY"); acc:SetPoint("TOPLEFT", 1, -1); acc:SetPoint("TOPRIGHT", -1, -1); acc:SetHeight(2)
    acc:SetColorTexture(0.29, 0.87, 0.50, 0.88)
    win:SetPoint("CENTER", UIParent, "CENTER", 0, 70)
    if win.RegisterForDrag then win:RegisterForDrag("LeftButton") end
    win:SetScript("OnDragStart", function(self) self:StartMoving() end)
    win:SetScript("OnDragStop", function(self) self:StopMovingOrSizing() end)

    -- 顶栏：标题 + 状态 + 方案模板按钮 + 关闭
    UI.title = text(win, 13, "OUTLINE"); UI.title:SetPoint("TOPLEFT", 12, -10)
    UI.info = text(win, 11); UI.info:SetPoint("LEFT", UI.title, "RIGHT", 12, 0); UI.info:SetWidth(280)
    UI.close = button(win, 22, function() win:Hide() end, 20); UI.close:SetPoint("TOPRIGHT", -10, -8)
    UI.close.fs:SetJustifyH("CENTER"); UI.close.fs:SetText("|cfffb7185x|r")
    UI.tplBtn = button(win, 68, function(self) if UI.TplMenu then UI.TplMenu(self) end end, 20)
    UI.tplBtn:SetPoint("RIGHT", UI.close, "LEFT", -6, 0)
    UI.tplBtn.fs:SetJustifyH("CENTER"); UI.tplBtn.fs:SetText(L("方案 ▼", "Tpl ▼"))

    local div1 = win:CreateTexture(nil, "ARTWORK"); div1:SetPoint("TOPLEFT", 10, -34); div1:SetPoint("TOPRIGHT", -10, -34); div1:SetHeight(1)
    div1:SetColorTexture(0.58, 0.66, 0.78, 0.14)

    -- Bento 分类筛选条 + 实时覆盖 KPI
    UI.tabs = {}
    local tx = 10
    for i, c in ipairs(CATS) do
        local b = button(win, 54, function() UI.cat = c[1]; UI.scroll = 0; UI.Refresh() end, 20)
        b:SetPoint("TOPLEFT", tx, -40)
        b.fs:SetJustifyH("CENTER"); b.catKey = c[1]
        UI.tabs[i] = b
        tx = tx + 57
    end
    UI.kpi = text(win, 11, "OUTLINE"); UI.kpi:SetPoint("TOPRIGHT", -12, -44); UI.kpi:SetJustifyH("RIGHT"); UI.kpi:SetWidth(240)

    -- 负责人离队警告条 + 按建议改派
    UI.warn = text(win, 11); UI.warn:SetPoint("TOPLEFT", 12, -66); UI.warn:SetWidth(480)
    UI.fix = button(win, 96, function() UI.Reassign() end, 19); UI.fix:SetPoint("TOPRIGHT", -10, -64)
    UI.fix.fs:SetJustifyH("CENTER"); UI.fix.fs:SetText("|cfffbbf24" .. L("按建议改派", "Reassign") .. "|r")

    -- 表头
    local hdrBg = win:CreateTexture(nil, "ARTWORK"); hdrBg:SetPoint("TOPLEFT", 10, -84); hdrBg:SetPoint("TOPRIGHT", -10, -84); hdrBg:SetHeight(18)
    hdrBg:SetColorTexture(0.08, 0.11, 0.17, 0.90)
    for _, h in ipairs({ { 16, L("项目", "Buff") }, { 108, L("负责人", "Assignee") }, { 222, L("负责对象（点选修改）", "Targets (click)") }, { 430, L("实时状态 / 缺人", "Live Status") } }) do
        local fs = text(win, 10); fs:SetPoint("TOPLEFT", h[1], -88); fs:SetTextColor(0.58, 0.66, 0.78); fs:SetText(h[2])
    end
    UI.scrollTx = text(win, 10); UI.scrollTx:SetPoint("TOPRIGHT", -14, -88); UI.scrollTx:SetJustifyH("RIGHT"); UI.scrollTx:SetTextColor(0.58, 0.66, 0.78)

    for i = 1, UI.ROWS do row(i) end
    UI.empty = text(win, 11); UI.empty:SetPoint("TOPLEFT", 14, -112); UI.empty:SetWidth(PW - 28); UI.empty:SetTextColor(0.64, 0.70, 0.80)

    -- 底栏 7 键（保留 bar[1..6] 原索引兼容离线测试，bar[7] = 催补缺口）
    UI.bar = {}
    for i, x in ipairs({
        { 62,  L("出建议", "Suggest"),      function() UI.Suggest() end },
        { 62,  L("加一条", "Add"),          function(self) if UI.AddEntry then UI.AddEntry(self) end end },
        { 58,  L("下发", "Send"),           function() UI.Publish() end },
        { 126, L("发到队伍", "Post"),       function() if UI.PostClick then UI.PostClick() end end },
        { 54,  L("检查", "Check"),          function() PP.Slash("检查"); UI.Refresh() end },
        { 78,  L("密每个人", "Whisper"),    function() if UI.TellClick then UI.TellClick() end end },
        { 84,  L("催补缺口", "Nudge"),      function() if UI.NudgeClick then UI.NudgeClick() end end },
    }) do
        local b = button(win, x[1], x[3], 22)
        b.fs:SetJustifyH("CENTER"); b.fs:SetText(x[2]); b.label = x[2]
        UI.bar[i] = b
    end
    UI.pre = text(win, 11); UI.pre:SetWidth(PW - 24); UI.pre:SetJustifyV("TOP")
    if UI.pre.SetWordWrap then UI.pre:SetWordWrap(true) end
    if type(UISpecialFrames) == "table" then table.insert(UISpecialFrames, "GearInsightForeverPartyPlan") end
    win:Hide()
    UI.win = win
end

local STATE = { sug = { "建议，未下发", "suggestion, not sent" }, dirty = { "已改动，未下发", "edited, not sent" }, none = { "还没有分配表", "no assignments yet" } }
function UI.Refresh()
    if not win or not win:IsShown() then return end
    local d, edit, me = UI.draft, UI.CanEdit(), PP.Me()
    local roster = UI.Roster()
    local clsByName = {}
    for _, m in ipairs(roster) do clsByName[m.name] = m.cls end

    UI.title:SetText("|cff33ff99GI|r · " .. L("团队任务分配", "Raid Assignments"))
    local st = STATE[UI.state]
    local tplTag = (d.tpl and d.tpl ~= "") and (" |cff94a3b8[" .. d.tpl .. "]|r") or ""
    if UI.state == "pub" then
        UI.info:SetText(string.format(L("|cff4ade80已下发|r #%d · %s", "|cff4ade80sent|r #%d · %s"), d.rev or 0, d.by or "?") .. tplTag)
    else
        UI.info:SetText("|cfffbbf24" .. L(st[1], st[2]) .. "|r" .. tplTag .. (edit and "" or L("（仅团长/助理可改）", " (leader/asst only)")))
    end
    UI.tplBtn:SetShown(edit)

    -- 分类计数 + 过滤 + 覆盖率 KPI
    local counts = { all = 0, miss = 0, buff = 0, bless = 0, aura = 0, warlock = 0 }
    local filtered, okN, missN = {}, 0, 0
    for idx, e in ipairs(d.a or {}) do
        local s = PP.BYK[e.s]
        local ck = (s and s.cat) or "buff"
        counts.all = counts.all + 1
        counts[ck] = (counts[ck] or 0) + 1
        local _, sk = UI.Status(e)
        local isGap = (sk == "miss" or sk == "soon")
        if sk == "ok" or sk == "info" then okN = okN + 1
        elseif isGap then missN = missN + 1; counts.miss = counts.miss + 1 end
        if UI.cat == "all" or (UI.cat == "miss" and isGap) or UI.cat == ck then
            filtered[#filtered + 1] = { idx = idx, e = e }
        end
    end
    rawset(UI, "filteredN", #filtered)
    for _, b in ipairs(UI.tabs) do
        local k = b.catKey
        local active = (UI.cat == k)
        local lbl
        for _, c in ipairs(CATS) do if c[1] == k then lbl = L(c[2], c[3]); break end end
        b.fs:SetText(lbl .. (counts[k] and counts[k] > 0 and (" " .. counts[k]) or ""))
        if active then
            if k == "miss" and counts.miss > 0 then
                b.bg:SetColorTexture(0.28, 0.10, 0.13, 0.96); setBorder(b.bd, 0.98, 0.44, 0.52, 0.78); b.fs:SetTextColor(1, 0.92, 0.94)
            else
                b.bg:SetColorTexture(0.08, 0.22, 0.18, 0.96); setBorder(b.bd, 0.29, 0.87, 0.50, 0.65); b.fs:SetTextColor(0.95, 0.99, 0.97)
            end
        elseif k == "miss" and counts.miss > 0 then
            b.bg:SetColorTexture(0.20, 0.08, 0.10, 0.90); setBorder(b.bd, 0.98, 0.44, 0.52, 0.48); b.fs:SetTextColor(1, 0.62, 0.66)
        else
            b.bg:SetColorTexture(0.08, 0.10, 0.16, 0.88); setBorder(b.bd, 0.58, 0.66, 0.78, 0.16); b.fs:SetTextColor(0.72, 0.78, 0.88)
        end
    end
    if counts.all == 0 then
        UI.kpi:SetText("|cff94a3b8" .. L("等待分配", "No entries") .. "|r")
    elseif UI.state ~= "pub" then
        UI.kpi:SetText(string.format("|cfffbbf24%s %d %s|r", L("草稿共", "Draft"), counts.all, L("条 · 点下发生效", "entries")))
    elseif missN > 0 then
        UI.kpi:SetText(string.format("|cff4ade80%d/%d|r · |cfffb7185%s %d %s|r", okN, counts.all, L("待补", "gaps"), missN, L("项", "")))
    else
        UI.kpi:SetText(string.format("|cff4ade80%s %d/%d|r", L("全部就绪", "All ready"), okN, counts.all))
    end

    local gone = {}
    for n, k in pairs(PP.gone or {}) do gone[#gone + 1] = n .. (k == "off" and L(" 掉线", " offline") or L(" 走了", " left")) end
    table.sort(gone)
    if #gone > 0 then UI.warn:SetText("|cfffb7185" .. table.concat(gone, L("、", ", ")) .. L("：他负责的没人管了", ": their assignments are uncovered") .. "|r"); UI.warn:Show()
    else UI.warn:SetText(""); UI.warn:Hide() end
    if #gone > 0 and edit then UI.fix:Show() else UI.fix:Hide() end

    -- 滚轮裁切
    local maxS = math.max(0, #filtered - UI.ROWS)
    UI.scroll = math.max(0, math.min(maxS, UI.scroll or 0))
    local shown = math.min(#filtered - UI.scroll, UI.ROWS)
    if maxS > 0 then
        UI.scrollTx:SetText(string.format(L("滚轮翻页 %d-%d/%d", "Scroll %d-%d/%d"), UI.scroll + 1, UI.scroll + shown, #filtered))
    else
        UI.scrollTx:SetText("")
    end

    for i = 1, UI.ROWS do
        local r = UI.rows[i]
        local item = filtered[UI.scroll + i]
        if item and i <= shown then
            local e = item.e
            local s = PP.BYK[e.s]
            local mine = e.who == me
            local stTxt, stKey, tipTxt = UI.Status(e)
            local rgb = ST_RGB[stKey] or ST_RGB.draft
            rawset(r, "entryIdx", item.idx)
            rawset(r, "entryObj", e)
            rawset(r, "tipTxt", tipTxt)
            r.acc:SetColorTexture(rgb[1], rgb[2], rgb[3], 0.92)
            r.ic:SetTexture(spellTex(s and s.sid))
            r.svc:SetText((mine and "|cff38bdf8" or "|cffe2e8f0") .. PP.SvcName(e.s) .. "|r")
            r.who.fs:SetText(clsColor(clsByName[e.who] or (s and s.cls), e.who) .. (edit and " |cff94a3b8▼|r" or ""))
            r.to.fs:SetText(PP.ToText(e.to, false, e.s) .. (edit and " |cff94a3b8▼|r" or "") .. (e.m and " |cff64748b" .. L("(改)", "(ed)") .. "|r" or ""))
            r.st:SetText(stTxt)
            if edit then r.del:Show() else r.del:Hide() end
            r:Show()
        else
            r:Hide()
        end
    end

    if #filtered == 0 then
        UI.empty:SetText(counts.all == 0
            and (edit and L("还没有条目：点「出建议」按队伍自动分（含祝福/光环/术士诅咒/灵魂石），或点「加一条」手动加", "Nothing yet: click Suggest to auto-assign, or Add manually")
                or L("队长还没下发分配", "No assignments from the leader yet"))
            or (UI.cat == "miss" and L("|cff4ade80当前全员已刷齐，暂无未刷缺口 √|r", "|cff4ade80All assigned buffs are covered √|r")
                or L("当前分类下暂无条目，可切回「全部」查看", "No entries in this category")))
        UI.empty:Show()
    else
        UI.empty:SetText(""); UI.empty:Hide()
    end

    local y = -110 - math.max(shown, 1) * ROW_H
    local x = 10
    for i, b in ipairs(UI.bar) do
        b:ClearAllPoints(); b:SetPoint("TOPLEFT", x, y)
        x = x + b.w + 6
        if edit or i == 5 then b:Show() else b:Hide() end
        -- 高亮关键下一步：未下发高亮「下发」，有缺口高亮「催补缺口」
        if i == 3 and UI.state ~= "pub" and counts.all > 0 then
            b.bg:SetColorTexture(0.08, 0.26, 0.18, 0.96); setBorder(b.bd, 0.29, 0.87, 0.50, 0.72); b.fs:SetTextColor(0.92, 1, 0.95)
        elseif i == 7 and UI.state == "pub" and missN > 0 then
            b.bg:SetColorTexture(0.28, 0.10, 0.12, 0.96); setBorder(b.bd, 0.98, 0.44, 0.52, 0.72); b.fs:SetTextColor(1, 0.88, 0.90)
        else
            b.bg:SetColorTexture(0.10, 0.13, 0.20, 0.92); setBorder(b.bd, 0.58, 0.66, 0.78, 0.18); b.fs:SetTextColor(0.88, 0.92, 0.98)
        end
    end
    if UI.PostLabel then UI.bar[4].fs:SetText(UI.PostLabel()) end
    local pre = UI.PostText and UI.PostText() or nil
    UI.pre:ClearAllPoints(); UI.pre:SetPoint("TOPLEFT", 12, y - 28)
    UI.pre:SetText(pre or "")
    local lines = 0
    if pre then for _ in pre:gmatch("\n") do lines = lines + 1 end; lines = lines + 2 end
    win:SetHeight(-y + 34 + lines * 20)
end

function UI.OnTick()
    if win and win:IsShown() and UI.state == "pub" then UI.Refresh() end
end
function UI.OpenMiss()
    if not win then build() end
    pcall(B.Update, "panel")
    UI.Load()
    UI.cat, UI.scroll = "miss", 0
    win:Show()
    UI.Refresh()
    return true
end
function UI.Toggle()
    if not win then build() end
    if win:IsShown() then win:Hide(); return false end
    pcall(B.Update, "panel")
    UI.Load()
    win:Show()
    UI.Refresh()
    return true
end
