-- 副本配置助手 · 窗口（11-28）：组队页「配置」按钮（_GroupUI/RcEntry.lua）点了才加载这个子插件，RC.Toggle(副本名, 模式)
--   ① 人数位置：坦 / 奶 / 输出 各几个（已有 / 建议），已有队员填进去（猜的职责标「？」），空位「？」
--   ② 覆盖表：团队 BUFF 一行、功能一行，每项 ✔ / ✗ / ？（准备确认图标），悬停 = 为什么要 / 谁提供 / 还可以找哪些职业；按阵营（部落没有圣骑士祝福…）
--   ③ 配置分 0-100 +「下一个最该招」前 3
--   ④ 招人话术：「填进会发」（组队页输入框，DC.SaveCustom）/「复制」（高亮，Ctrl+C）/「带有钥匙」；开了 G 团（DC.GdkpText）拼在副本名后面
--   ⑤ 求组模式：我能补的缺口 + 复制
--   ⛔ 不自动发言；不建 OnUpdate（队伍变化 GROUP_ROSTER_UPDATE 时窗口开着才刷新）；不给暴雪全局重新赋值
local _, ns = ...; ns = _G.GearInsightForever or ns
local RC = ns and ns.RaidComp
if not RC or RC.Toggle then return end
local function L(zh, en) return ns.L and ns.L(zh, en) or zh end
local function ask(f, ...) if type(f) ~= "function" then return nil end local ok, a, b = pcall(f, ...); if ok then return a, b end end

local ICON = { y = "|TInterface\\RaidFrame\\ReadyCheck-Ready:14:14|t", n = "|TInterface\\RaidFrame\\ReadyCheck-NotReady:14:14|t", q = "|TInterface\\RaidFrame\\ReadyCheck-Waiting:14:14|t" }
RC.ICON = ICON
local ROLE_LABEL = { T = { "坦克", "Tank" }, H = { "治疗", "Healer" }, D = { "输出", "DPS" } }
local W, PAD = 440, 12
local win

local function fs(parent, font, x, y, w)
    local t = parent:CreateFontString(nil, "OVERLAY", font or "GameFontHighlightSmall")
    t:SetPoint("TOPLEFT", x, y)
    if w then t:SetWidth(w) end
    t:SetJustifyH("LEFT")
    return t
end
local function clsColor(c)
    local cc = _G.RAID_CLASS_COLORS and _G.RAID_CLASS_COLORS[c]
    return cc and string.format("|cff%02x%02x%02x", cc.r * 255, cc.g * 255, cc.b * 255) or "|cffffffff"
end

-- 当前状态：成员 / 结果（窗口和测试共用）
--   seek = 求组模式：覆盖表 / 缺口按「不算我」算（我能补的才显示得出来）
function RC.State(name, seek)
    local dg = RC.Dg(name)
    if not dg then return nil end
    local faction = ask(UnitFactionGroup, "player")
    local members = RC.GuessRoles(RC.Members(), dg)
    local key = RC.HaveKey(dg)
    local needs = RC.Needs(dg, name)
    local others = members
    if seek then others = {}; for i = 2, #members do others[#others + 1] = members[i] end end
    local res = RC.Eval(dg, others, faction, { key = key and not seek, needs = needs })
    return { dg = dg, name = name, faction = faction, members = members, key = key, res = res, me = members[1], needs = needs }
end

function RC.CurrentShout(st)
    local db = RC.DB()
    local withKey = st.key and db.key ~= false
    return RC.ShoutText(st.dg, st.res, { key = withKey, gdkp = RC.Gdkp(st.dg, st.name), needs = st.needs })
end
function RC.DB()
    local db = ns.db
    if type(db) ~= "table" then RC._db = RC._db or {}; return RC._db end
    db.raidComp = type(db.raidComp) == "table" and db.raidComp or {}
    return db.raidComp
end

local function capTip(self)
    local row = rawget(self, "row")
    if not row or not GameTooltip then return end
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:AddLine(ICON[row.st] .. " " .. RC.CapName(row.cap) .. string.format(L("（权重 %d）", " (weight %d)"), row.w), 1, 0.82, 0)
    if row.why[1] and row.why[1] ~= "" then GameTooltip:AddLine(L(row.why[1], row.why[2]), 1, 1, 1, true) end
    local bs = {}
    local dg = rawget(win, "st") and win.st.dg
    for _, k in ipairs(row.boss or {}) do
        local b = RC.Boss(dg, k)
        if b then bs[#bs + 1] = L(b[2], b[3]) .. (b.opt and L("（可选）", " (optional)") or "") end
    end
    if #bs > 0 then GameTooltip:AddLine(L("相关首领：", "Bosses: ") .. table.concat(bs, L("、", ", ")), 0.8, 0.8, 1, true) end
    if row.kind == "key" then
        GameTooltip:AddLine(row.st == "y" and L("你背包里有，不卡人", "You have it - nobody is stuck")
            or L("你没有；队友有没有插件看不到（？）—— 进本前问一句，或者招人话术里写「要钥匙」", "You don't have one; can't see teammates' bags (?) - ask before going in"), 0.6, 1, 0.6, true)
    else
        GameTooltip:AddLine(L("谁提供：", "Provided by: ") .. (#row.who > 0 and table.concat(row.who, L("、", ", ")) or L("没人", "nobody")), 0.6, 1, 0.6, true)
        local cs = {}
        for _, c in ipairs(row.can) do cs[#cs + 1] = clsColor(c) .. RC.ClsName(c) .. "|r" end
        if #cs > 0 then GameTooltip:AddLine(L("还可以找：", "Can also bring: ") .. table.concat(cs, L("、", ", ")), 1, 1, 1, true) end
        if row.who[1] and row.who[1]:find("?", 1, true) then GameTooltip:AddLine(L("带「?」= 要特定天赋，看不到对方天赋", "\"?\" = needs a talent we can't see"), 0.7, 0.7, 0.7, true) end
    end
    GameTooltip:Show()
end

local function capCell(parent, i)
    local cells = rawget(parent, "cells") or {}
    rawset(parent, "cells", cells)
    local b = cells[i]
    if not b then
        b = CreateFrame("Button", nil, parent)
        b:SetSize(96, 18)
        b.t = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        b.t:SetPoint("LEFT", 0, 0)
        b:SetScript("OnEnter", capTip)
        b:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
        cells[i] = b
    end
    return b
end

function RC.Render()
    local f = win
    if not f or not f:IsShown() then return end
    local seek = rawget(f, "mode") == "seek"
    local st = RC.State(rawget(f, "dgName"), seek)
    if not st then f:Hide(); return end
    rawset(f, "st", st)
    if ns.SegSelect then ns.SegSelect(f.mRec, not seek); ns.SegSelect(f.mSeek, seek) end
    f.title:SetText("|cff33ff99GI|r · " .. L("团本配置助手", "Raid comp helper") .. " · |cffffd100" .. L(st.dg.zh, st.dg.en) .. "|r" .. string.format(L(" %d人", " %d-man"), st.dg.n)
        .. (ns.RCData and ns.RCData.sample and ("  |cffff7f00" .. L("[示例数据]", "[sample data]") .. "|r") or ""))
    local smp = RC.SampleText(st.dg)
    f.sample:SetText(smp and ("|cff9a9a9a" .. smp .. "|r") or "")
    -- ① 人数位置
    for i, r in ipairs(RC.ROLES) do
        local s = st.res.slots[r]
        local p = {}
        for _, m in ipairs(s.names) do p[#p + 1] = clsColor(m.cls) .. m.name .. "|r" .. (m.guess and "|cffffd100?|r" or "") end
        for _ = s.have + 1, s.rec do p[#p + 1] = "|cff808080?|r" end
        local col = s.have < s.min and "|cffff5050" or s.have < s.rec and "|cffffd100" or "|cff33ff66"
        f.slot[i]:SetText(string.format("%s%s %d/%d|r  ", col, L(ROLE_LABEL[r][1], ROLE_LABEL[r][2]), s.have, s.rec) .. table.concat(p, "  "))
    end
    f.slotHint:SetText(string.format(L("空位 %d · 名字后「?」= 没分配职责，按职业猜的", "%d open · \"?\" after a name = role guessed from class"), st.res.free))
    -- ② 覆盖表：BUFF 一行，其他一行（放不下换行）
    local nb, nu = 0, 0
    for _, row in ipairs(st.res.cover) do
        local box = row.kind == "buff" and f.buffBox or f.utilBox
        local i
        if row.kind == "buff" then nb = nb + 1; i = nb else nu = nu + 1; i = nu end
        local b = capCell(box, i)
        rawset(b, "row", row)
        b.t:SetText(ICON[row.st] .. RC.CapName(row.cap, nil, true))
        b:ClearAllPoints(); b:SetPoint("TOPLEFT", ((i - 1) % 4) * 100, -math.floor((i - 1) / 4) * 18); b:Show()
    end
    for _, box in ipairs({ f.buffBox, f.utilBox }) do
        local n = box == f.buffBox and nb or nu
        local cells = rawget(box, "cells") or {}
        for i = n + 1, #cells do cells[i]:Hide() end
        box:SetHeight(math.max(1, math.ceil(n / 4)) * 18)
    end
    -- ③ 配置分 + 下一个该招
    local sc = st.res.score
    f.score:SetText(string.format(L("配置分 %s%d|r / 100", "Comp score %s%d|r / 100"), sc >= 80 and "|cff33ff66" or sc >= 50 and "|cffffd100" or "|cffff5050", sc))
    local lines = {}
    for i = 1, math.min(3, #st.res.recs) do
        local r = st.res.recs[i]
        local cn = {}
        for _, k in ipairs(r.caps) do cn[#cn + 1] = RC.CapName(k, nil, true) end
        lines[#lines + 1] = string.format("%d. %s%s|r（%s%s）", i, clsColor(r.cls), RC.ClsName(r.cls), L(ROLE_LABEL[r.role][1], ROLE_LABEL[r.role][2]),
            #cn > 0 and (L("；补 ", "; adds ") .. table.concat(cn, L("、", ", "))) or "") .. (r.lead and (" |cffffd100" .. L("团长要", "leader wants") .. "|r") or "")
    end
    f.recs:SetText(#lines > 0 and (L("下一个最该招：", "Recruit next: ") .. "\n" .. table.concat(lines, "\n"))
        or (st.res.free <= 0 and L("队伍满了", "Group is full") or L("不缺什么了，招谁都行", "Nothing missing - anyone works")))
    -- 钥匙 + G 团
    local pre = (st.dg.key or 0) > 0 and st.dg.pre and st.dg.pre[1]
    f.keyLine:SetText(pre and ((st.key and ICON.y or ICON.q) .. " " .. L("钥匙", "Key") .. "（" .. L(pre[1], pre[2]) .. "）："
        .. (st.key and L("你有，不卡人", "you have it") or L("你没有；队友看不到（？），进本前问一句", "you don't; teammates unknown (?)"))) or "")
    local g = RC.Gdkp(st.dg, st.name)
    local nt = RC.NeedsText(st.needs)
    f.gdkp:SetText(((g and ("|cffffd100" .. L("G团：", "GDKP: ") .. "|r" .. (g:gsub("^[Gg]团%s*", ""):gsub("^GDKP%s*", "")))) or "")
        .. ((g and nt) and "   " or "") .. (nt and ("|cffffd100" .. L("团长设定：", "Leader wants: ") .. "|r" .. nt) or ""))
    f.setNeeds:SetShown(not seek and RC.CanSetNeeds() and st.res.free > 0)
    -- ④ / ⑤ 话术
    local text
    if seek then
        text = RC.SeekText(st.res, st.me and st.me.cls, st.faction, st.key) or ""
        f.outLabel:SetText(L("你能补的缺口（贴在求组 / 申请话术后面）：", "What you bring (append to your LFG post):"))
    else
        text = RC.CurrentShout(st) or ""
        f.outLabel:SetText(L("招人话术：", "Recruit post:"))
    end
    rawset(f, "text", text)
    if not f.edit:HasFocus() then f.edit:SetText(text); f.edit:SetCursorPosition(0) end
    f.fill:SetShown(not seek)
    f.fill:SetEnabled(text ~= "")
    f.keyBtn:SetShown(st.key and not seek)
    if ns.SegSelect then ns.SegSelect(f.keyBtn, RC.DB().key ~= false) end
end

local function build()
    local f = CreateFrame("Frame", "GearInsightForeverRaidComp", UIParent, BackdropTemplateMixin and "BackdropTemplate" or nil)
    f:SetSize(W, 520); f:SetPoint("CENTER", 240, 0); f:SetFrameStrata("DIALOG")
    f:EnableMouse(true); f:SetMovable(true); f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", f.StartMoving); f:SetScript("OnDragStop", f.StopMovingOrSizing)
    if f.SetBackdrop then
        f:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\Buttons\\WHITE8x8", edgeSize = 1 })
        f:SetBackdropColor(0.04, 0.045, 0.06, 0.97); f:SetBackdropBorderColor(0.6, 0.5, 0.2, 1)
    end
    f.title = fs(f, "GameFontNormal", PAD, -10, W - 60)
    f.sample = f:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall"); f.sample:SetPoint("BOTTOMLEFT", PAD, 132)   -- 「WCL 590 场通关 · 11-18~11-26」
    local x = ns.Button(f, "×", 22, 20, function() f:Hide() end); x:SetPoint("TOPRIGHT", -8, -6)
    local seg = ns.SegButton or ns.Button
    f.mRec = seg(f, L("我在招人", "Recruiting"), 90, 20, function() rawset(f, "mode", "rec"); RC.Render() end); f.mRec:SetPoint("TOPLEFT", PAD, -32)
    f.mSeek = seg(f, L("我在求组", "Looking"), 90, 20, function() rawset(f, "mode", "seek"); RC.Render() end); f.mSeek:SetPoint("LEFT", f.mRec, "RIGHT", 6, 0)
    local re = ns.Button(f, L("刷新", "Refresh"), 60, 20, function() RC.Render() end); re:SetPoint("TOPRIGHT", -PAD, -32)
    fs(f, "GameFontNormal", PAD, -60):SetText(L("人数位置", "Roles"))
    f.slot = {}
    for i = 1, 3 do f.slot[i] = fs(f, nil, PAD + 8, -60 - i * 18, W - PAD * 2 - 8) end
    f.slotHint = fs(f, "GameFontDisableSmall", PAD + 8, -60 - 4 * 18 - 2, W - PAD * 2 - 8)
    fs(f, "GameFontNormal", PAD, -150):SetText(L("团队BUFF", "Buffs"))
    f.buffBox = CreateFrame("Frame", nil, f); f.buffBox:SetPoint("TOPLEFT", PAD + 8, -168); f.buffBox:SetSize(W - PAD * 2 - 8, 18)
    f.utilHead = fs(f, "GameFontNormal", 0, 0); f.utilHead:ClearAllPoints(); f.utilHead:SetPoint("TOPLEFT", f.buffBox, "BOTTOMLEFT", -8, -6)
    f.utilHead:SetText(L("功能", "Utility"))
    f.utilBox = CreateFrame("Frame", nil, f); f.utilBox:SetPoint("TOPLEFT", f.utilHead, "BOTTOMLEFT", 8, -4); f.utilBox:SetSize(W - PAD * 2 - 8, 18)
    f.score = f:CreateFontString(nil, "OVERLAY", "GameFontNormal"); f.score:SetPoint("TOPLEFT", f.utilBox, "BOTTOMLEFT", -8, -10)
    f.recs = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall"); f.recs:SetPoint("TOPLEFT", f.score, "BOTTOMLEFT", 8, -4)
    f.recs:SetWidth(W - PAD * 2 - 8); f.recs:SetJustifyH("LEFT")
    f.keyLine = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall"); f.keyLine:SetPoint("BOTTOMLEFT", PAD, 112)
    f.keyLine:SetWidth(W - PAD * 2); f.keyLine:SetJustifyH("LEFT")
    f.gdkp = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall"); f.gdkp:SetPoint("BOTTOMLEFT", PAD, 94)
    f.gdkp:SetWidth(W - PAD * 2); f.gdkp:SetJustifyH("LEFT")
    f.outLabel = f:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall"); f.outLabel:SetPoint("BOTTOMLEFT", PAD, 74)
    local bg = CreateFrame("Frame", nil, f, BackdropTemplateMixin and "BackdropTemplate" or nil)
    bg:SetPoint("BOTTOMLEFT", PAD, 46); bg:SetSize(W - PAD * 2, 22)
    if bg.SetBackdrop then
        bg:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\Buttons\\WHITE8x8", edgeSize = 1 })
        bg:SetBackdropColor(0, 0, 0, 0.6); bg:SetBackdropBorderColor(0.3, 0.3, 0.32, 1)
    end
    local e = CreateFrame("EditBox", nil, bg)
    e:SetPoint("TOPLEFT", 4, 0); e:SetPoint("BOTTOMRIGHT", -4, 0)
    e:SetAutoFocus(false); e:SetFontObject(GameFontHighlightSmall); e:SetMaxLetters(255)
    e:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
    e:SetScript("OnTextChanged", function(self, user) if user then self:SetText(rawget(f, "text") or ""); self:HighlightText() end end)   -- 只给复制
    e:SetScript("OnEditFocusGained", function(self) self:HighlightText() end)
    f.edit = e
    f.fill = ns.Button(f, L("填进「会发」", "Put in post box"), 120, 24, function()
        local ok, why = RC.Fill(rawget(f, "text"), rawget(f, "dgName"))
        if ns.Print then
            ns.Print(ok and L("已填进组队页「会发」框，自己点「一键发到勾选的频道」才会发；点「默认」还原", "Filled into the post box - you still click Send yourself")
                or why == "dungeon" and L("组队页现在选的不是这个副本，先在组队页选回来", "The group page has another dungeon selected")
                or L("组队页没打开", "Open the group page first"))
        end
    end)
    f.fill:SetPoint("BOTTOMLEFT", PAD, 12)
    local cp = ns.Button(f, L("复制", "Copy"), 70, 24, function()
        e:SetText(rawget(f, "text") or ""); e:SetFocus(); e:HighlightText()
        if ns.Print then ns.Print(L("已选中，按 Ctrl+C 复制", "Selected - press Ctrl+C")) end
    end)
    cp:SetPoint("LEFT", f.fill, "RIGHT", 6, 0)
    f.keyBtn = seg(f, L("带「有钥匙」", "Say key ready"), 100, 24, function() local db = RC.DB(); db.key = (db.key == false) and nil or false; RC.Render() end)
    f.keyBtn:SetPoint("LEFT", cp, "RIGHT", 6, 0)
    local close = ns.Button(f, L("关闭", "Close"), 70, 24, function() f:Hide() end); close:SetPoint("BOTTOMRIGHT", -PAD, 12)
    -- 团长设定（组队页「要什么职业、几个」，DC.SetNeeds 有才显示）：把推荐的职责数量 + 前 3 职业写回去
    f.setNeeds = ns.Button(f, L("按推荐填入设定", "Use as leader needs"), 130, 20, function()
        local st = rawget(f, "st")
        if st and RC.ApplyNeeds(st.dg, st.name, st.res) then RC.Render() end
    end)
    f.setNeeds:SetPoint("TOPRIGHT", -PAD - 66, -32)
    f:SetScript("OnEvent", function() RC.Render() end)
    f:SetScript("OnShow", function(self) pcall(self.RegisterEvent, self, "GROUP_ROSTER_UPDATE") end)
    f:SetScript("OnHide", function(self) pcall(self.UnregisterEvent, self, "GROUP_ROSTER_UPDATE") end)
    if type(UISpecialFrames) == "table" then table.insert(UISpecialFrames, "GearInsightForeverRaidComp") end
    return f
end

-- 打开 / 关闭（再点同一个副本 = 关）；mode = "rec"（招人，默认）/ "seek"（求组）
function RC.Toggle(name, mode)
    if not RC.Has(name) then return nil end
    if win and win:IsShown() and rawget(win, "dgName") == name and (not mode or rawget(win, "mode") == mode) then win:Hide(); return win end
    win = win or build()
    RC.win = win
    rawset(win, "dgName", name)
    rawset(win, "mode", mode or "rec")
    win:Show()
    RC.Render()
    return win
end
