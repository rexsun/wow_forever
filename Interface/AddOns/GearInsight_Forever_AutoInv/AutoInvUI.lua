-- 12-30 密语自动组队 · 统一暗金玻璃控制台 + 迷你悬浮条 + 求组雷达弹窗（GearInsight_Forever_AutoInv）
--   三大视图：
--     1.「密语自动拉人」：总开关 / 4 种组队模式 / 4 种范围 / 口令编辑 / 职责缺口(T·N·D)与副本一键同步 / 合规自动回复 / 待拉队列一键秒拉 / 最近日志
--     2.「求组雷达」：总开关 / 快捷副本标签一键加词 / 关键词与排除词 / 自定义申请话术预览 / 最近命中列表（一键密语 / 附装备密语 / 屏蔽）
--     3.「团本联动」：一站式直连现有 RaidAutoInv（排团名单自动进组）与 RaidBuildRecruit（8 队缺口招人），一键开关或跳转
--   迷你悬浮条（GIFAutoInvBar）：可拖动暗金玻璃浮条，实时显示拉人状态 + 待拉 N 人金光按钮 + 雷达快捷开关
--   雷达弹窗（GIFAutoInvRadarToast）：命中时弹出，含「一键密语」「附装备密语」「忽略」「永久关闭」，鼠标悬停不自动消失
local _, ns = ...; ns = _G.GearInsightForever or ns
local AI = ns.AutoInv
if not AI or AI.UI then return end
local RD = AI.Radar

local L = function(cn, en) return ns.L and ns.L(cn, en) or cn end
local UI = {}
AI.UI = UI

-- ---------- 公共暗金曜石玻璃皮肤工具（与新版装等胶囊视觉一脉相承）----------
local function setGrad(t, ori, r1, g1, b1, a1, r2, g2, b2, a2)
    if not t then return end
    if t.SetColorTexture then t:SetColorTexture(1, 1, 1, 1) end
    if t.SetGradient and CreateColor then
        pcall(t.SetGradient, t, ori, CreateColor(r1, g1, b1, a1), CreateColor(r2, g2, b2, a2))
    elseif t.SetColorTexture then
        t:SetColorTexture((r1 + r2) * 0.5, (g1 + g2) * 0.5, (b1 + b2) * 0.5, (a1 + a2) * 0.5)
    end
end
local function styleGlass(f, borderAlpha)
    local bdr = f:CreateTexture(nil, "BACKGROUND", nil, -3)
    if bdr.SetColorTexture then bdr:SetColorTexture(0.88, 0.72, 0.34, borderAlpha or 0.55) end
    bdr:SetAllPoints()
    local bg = f:CreateTexture(nil, "BACKGROUND", nil, -2)
    bg:SetPoint("TOPLEFT", 1, -1); bg:SetPoint("BOTTOMRIGHT", -1, 1)
    setGrad(bg, "VERTICAL", 0.03, 0.04, 0.07, 0.96, 0.08, 0.10, 0.16, 0.95)
    local topL = f:CreateTexture(nil, "ARTWORK", nil, 0)
    local topR = f:CreateTexture(nil, "ARTWORK", nil, 0)
    topL:SetPoint("TOPRIGHT", f, "TOP", 0, 0); topL:SetHeight(1.5)
    topR:SetPoint("TOPLEFT", f, "TOP", 0, 0); topR:SetHeight(1.5)
    setGrad(topL, "HORIZONTAL", 1, 0.85, 0.35, 0, 1, 0.85, 0.35, 0.85)
    setGrad(topR, "HORIZONTAL", 1, 0.85, 0.35, 0.85, 1, 0.85, 0.35, 0)
    f._topL, f._topR = topL, topR
    return bg, bdr
end
local function sizeBeam(f, w)
    local hw = math.floor((w or f:GetWidth() or 300) * 0.44)
    local tl, tr = rawget(f, "_topL"), rawget(f, "_topR")
    if tl then tl:SetWidth(hw) end
    if tr then tr:SetWidth(hw) end
end
local function makeDraggable(f, saveFn)
    f:EnableMouse(true)
    f:SetMovable(true)
    f:SetClampedToScreen(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", function(self) if self.StartMoving then self:StartMoving() end end)
    f:SetScript("OnDragStop", function(self)
        if self.StopMovingOrSizing then self:StopMovingOrSizing() end
        if saveFn and self.GetPoint then
            local ok, pt, _, rel, x, y = pcall(self.GetPoint, self, 1)
            if ok and pt then saveFn({ pt, rel or pt, math.floor((x or 0) + 0.5), math.floor((y or 0) + 0.5) }) end
        end
    end)
end
local function restorePos(f, pos, defPt, defX, defY)
    f:ClearAllPoints()
    if type(pos) == "table" and pos[1] then
        f:SetPoint(pos[1], UIParent, pos[2] or pos[1], tonumber(pos[3]) or 0, tonumber(pos[4]) or 0)
    else
        f:SetPoint(defPt, UIParent, defPt, defX or 0, defY or 0)
    end
end
local function pillBtn(parent, text, w, h, onClick)
    local b = CreateFrame("Button", nil, parent)
    b:SetSize(w, h)
    b._bdr = b:CreateTexture(nil, "BACKGROUND", nil, -2)
    b._bdr:SetAllPoints()
    b._bg = b:CreateTexture(nil, "BACKGROUND", nil, -1)
    b._bg:SetPoint("TOPLEFT", 1, -1); b._bg:SetPoint("BOTTOMRIGHT", -1, 1)
    b._fs = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    b._fs:SetPoint("CENTER", 0, 0)
    b._fs:SetText(text or "")
    local function paint(active, hover)
        if active then
            if b._bdr.SetColorTexture then b._bdr:SetColorTexture(1, 0.82, 0.30, 0.90) end
            setGrad(b._bg, "VERTICAL", 0.30, 0.21, 0.05, 0.95, hover and 0.58 or 0.48, hover and 0.42 or 0.34, 0.10, 0.95)
            b._fs:SetTextColor(1, 0.95, 0.72)
        else
            if b._bdr.SetColorTexture then b._bdr:SetColorTexture(0.45, 0.48, 0.58, hover and 0.75 or 0.40) end
            setGrad(b._bg, "VERTICAL", 0.07, 0.08, 0.12, 0.92, hover and 0.16 or 0.11, hover and 0.18 or 0.13, hover and 0.26 or 0.20, 0.92)
            b._fs:SetTextColor(0.84, 0.88, 0.95)
        end
    end
    b._active = false
    b.SetActive = function(self, on) self._active = on and true or false; paint(self._active, false) end
    b.SetLabel = function(self, t) self._fs:SetText(t or "") end
    paint(false, false)
    b:SetScript("OnEnter", function(self)
        paint(self._active, true)
        local tp = rawget(self, "_tip")
        if tp and GameTooltip then
            GameTooltip:SetOwner(self, "ANCHOR_TOP")
            GameTooltip:AddLine(tp[1], 1, 0.84, 0.30)
            if tp[2] then GameTooltip:AddLine(tp[2], 0.90, 0.92, 0.96, true) end
            GameTooltip:Show()
        end
    end)
    b:SetScript("OnLeave", function(self)
        paint(self._active, false)
        if GameTooltip then GameTooltip:Hide() end
    end)
    if onClick then b:SetScript("OnClick", onClick) end
    return b
end
local function mkEdit(parent, w, h, onCommit)
    local box = CreateFrame("Frame", nil, parent)
    box:SetSize(w, h)
    local bdr = box:CreateTexture(nil, "BACKGROUND", nil, -2); bdr:SetAllPoints()
    if bdr.SetColorTexture then bdr:SetColorTexture(0.45, 0.48, 0.58, 0.55) end
    local bg = box:CreateTexture(nil, "BACKGROUND", nil, -1)
    bg:SetPoint("TOPLEFT", 1, -1); bg:SetPoint("BOTTOMRIGHT", -1, 1)
    if bg.SetColorTexture then bg:SetColorTexture(0.02, 0.03, 0.05, 0.92) end
    local e = CreateFrame("EditBox", nil, box)
    e:SetPoint("TOPLEFT", 6, 0); e:SetPoint("BOTTOMRIGHT", -6, 0)
    e:SetAutoFocus(false)
    if e.SetFontObject then e:SetFontObject("GameFontHighlightSmall") end
    if e.SetMaxLetters then e:SetMaxLetters(200) end
    e:SetScript("OnEnterPressed", function(self) self:ClearFocus(); if onCommit then onCommit(self:GetText()) end end)
    e:SetScript("OnEditFocusLost", function(self) if bdr.SetColorTexture then bdr:SetColorTexture(0.45, 0.48, 0.58, 0.55) end; if onCommit then onCommit(self:GetText()) end end)
    e:SetScript("OnEditFocusGained", function() if bdr.SetColorTexture then bdr:SetColorTexture(0.95, 0.78, 0.30, 0.95) end end)
    e:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
    box.edit = e
    return box, e
end

-- ============================================================================
-- 1. 桌面迷你悬浮状态条（GIFAutoInvBar）
-- ============================================================================
local bar
function AI.BuildBar()
    if bar then return bar end
    local f = CreateFrame("Frame", "GIFAutoInvBar", UIParent)
    f:SetSize(356, 30)
    f:SetFrameStrata("MEDIUM")
    styleGlass(f, 0.65)
    sizeBeam(f, 356)
    makeDraggable(f, function(pos) AI.DB().barPos = pos end)
    restorePos(f, AI.DB().barPos, "TOP", 0, -135)

    -- 左侧状态指示光柱
    f.acc = f:CreateTexture(nil, "ARTWORK", nil, 1)
    f.acc:SetPoint("TOPLEFT", 1, -1); f.acc:SetPoint("BOTTOMLEFT", 1, 1); f.acc:SetWidth(3)

    f.tog = pillBtn(f, "", 96, 22, function() AI.Toggle() end)
    f.tog:SetPoint("LEFT", 7, 0)
    f.tog._tip = { L("密语自动拉人", "Auto-invite"), L("点一下开启 / 关闭密语自动拉人", "Click to toggle whisper auto-invite") }

    f.info = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    f.info:SetPoint("LEFT", f.tog, "RIGHT", 6, 0)
    f.info:SetWidth(104); f.info:SetJustifyH("LEFT")
    if f.info.SetWordWrap then f.info:SetWordWrap(false) end

    f.qbtn = pillBtn(f, "", 62, 22, function() AI.InviteNextQueued() end)
    f.qbtn:SetPoint("RIGHT", -84, 0)
    f.qbtn._tip = { L("待拉队列", "Quick Invite Queue"), L("点击一键邀请下一位符合条件但被硬件锁暂存的玩家", "Click to invite the next queued player") }

    f.rdBtn = pillBtn(f, L("雷达", "Radar"), 42, 22, function() RD.Toggle() end)
    f.rdBtn:SetPoint("RIGHT", -38, 0)
    f.rdBtn._tip = { L("求组关键词雷达", "LFG Radar"), L("左键一键开/关求组频道关键词监控", "Toggle LFG channel keyword radar") }

    f.cfg = pillBtn(f, "≡", 20, 22, function() AI.Open() end)
    f.cfg:SetPoint("RIGHT", -16, 0)
    f.cfg._tip = { L("打开密语组队控制台", "Open Auto-Invite Panel") }

    f.x = CreateFrame("Button", nil, f)
    f.x:SetSize(14, 22); f.x:SetPoint("RIGHT", -2, 0)
    f.x.fs = f.x:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall"); f.x.fs:SetPoint("CENTER"); f.x.fs:SetText("×")
    f.x:SetScript("OnClick", function() AI.DB().bar = false; f:Hide(); AI.NotifyUI() end)

    f:Hide()
    bar = f
    AI.bar = f
    return f
end

function AI.RefreshBar()
    local d = AI.DB()
    local r = RD.DB()
    if not (d.bar or d.on or r.on or #AI.queue > 0) then
        if bar then bar:Hide() end
        return
    end
    local f = AI.BuildBar()
    if d.bar or d.on or #AI.queue > 0 then f:Show() else f:Hide(); return end
    local m = AI.ModeInfo()
    local active = d.on and true or false
    if active then
        setGrad(f.acc, "VERTICAL", 0.14, 0.65, 0.42, 1, 0.27, 0.97, 0.69, 1)
    elseif r.on then
        setGrad(f.acc, "VERTICAL", 0.65, 0.45, 0.10, 1, 1.0, 0.82, 0.30, 1)
    else
        setGrad(f.acc, "VERTICAL", 0.25, 0.28, 0.35, 0.8, 0.40, 0.44, 0.52, 0.8)
    end
    f.tog:SetActive(active)
    f.tog:SetLabel(active and L("|cff45f7b0● 拉人中|r", "|cff45f7b0● ON|r") or L("○ 密语拉人", "○ Auto-Inv"))
    f.info:SetText(string.format("%s %d/%d · %s", L(m.zh, m.en), AI.GroupSize(), m.cap, AI.Words()[1] or "1"))
    if #AI.queue > 0 then
        f.qbtn:Show()
        f.qbtn:SetActive(true)
        f.qbtn:SetLabel(string.format(L("待拉 %d", "Inv %d"), #AI.queue))
    else
        f.qbtn:Hide()
    end
    f.rdBtn:SetActive(r.on and true or false)
    f.rdBtn:SetLabel(r.on and L("雷达●", "Rad●") or L("雷达", "Rad"))
end

-- ============================================================================
-- 2. 求组雷达通知弹窗（GIFAutoInvRadarToast）
-- ============================================================================
local toast, toastTok = nil, 0
local function buildToast()
    if toast then return toast end
    local f = CreateFrame("Frame", "GIFAutoInvRadarToast", UIParent)
    f:SetSize(348, 108)
    f:SetFrameStrata("DIALOG")
    styleGlass(f, 0.80)
    sizeBeam(f, 348)
    makeDraggable(f, function(pos) RD.DB().toastPos = pos end)
    restorePos(f, RD.DB().toastPos, "TOPRIGHT", -24, -180)

    local acc = f:CreateTexture(nil, "ARTWORK", nil, 1)
    acc:SetPoint("TOPLEFT", 1, -1); acc:SetPoint("BOTTOMLEFT", 1, 1); acc:SetWidth(3)
    setGrad(acc, "VERTICAL", 0.72, 0.46, 0.08, 1, 1.0, 0.85, 0.35, 1)

    f.head = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    f.head:SetPoint("TOPLEFT", 12, -9); f.head:SetWidth(295); f.head:SetJustifyH("LEFT")
    if f.head.SetWordWrap then f.head:SetWordWrap(false) end

    f.close = CreateFrame("Button", nil, f)
    f.close:SetSize(20, 20); f.close:SetPoint("TOPRIGHT", -4, -4)
    f.close.fs = f.close:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall"); f.close.fs:SetPoint("CENTER"); f.close.fs:SetText("×")
    f.close:SetScript("OnClick", function() f:Hide() end)

    f.body = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    f.body:SetPoint("TOPLEFT", 12, -29); f.body:SetPoint("RIGHT", -10, 0); f.body:SetHeight(38)
    f.body:SetJustifyH("LEFT"); f.body:SetJustifyV("TOP")
    if f.body.SetWordWrap then f.body:SetWordWrap(true) end

    f.bApply = pillBtn(f, L("一键密语申请", "Whisper Apply"), 102, 24, function()
        if RD.curToast then RD.Apply(RD.curToast, false); f:Hide() end
    end)
    f.bApply:SetActive(true)
    f.bApply:SetPoint("BOTTOMLEFT", 12, 8)

    f.bGear = pillBtn(f, L("附装备密语", "Send Gear"), 84, 24, function()
        if RD.curToast then RD.Apply(RD.curToast, true); f:Hide() end
    end)
    f.bGear:SetPoint("LEFT", f.bApply, "RIGHT", 6, 0)

    f.bIgn = pillBtn(f, L("屏蔽此人", "Ignore"), 64, 24, function()
        if RD.curToast then RD.IgnoreAuthor(RD.curToast) end
    end)
    f.bIgn:SetPoint("LEFT", f.bGear, "RIGHT", 6, 0)

    f.bOff = pillBtn(f, L("永久关闭", "Never"), 62, 24, function() RD.PermanentDisable() end)
    f.bOff:SetPoint("BOTTOMRIGHT", -10, 8)

    f:Hide()
    toast = f
    RD.toastFrame = f
    return f
end

function RD.ShowToast(item)
    local f = buildToast()
    RD.curToast = item
    local hex = (item.cls and AI.CLASS_HEX[item.cls]) or "ffd24d"
    f.head:SetText(string.format("|cffffd24d[%s]|r  |cff%s%s|r  |cff45f7b0#%s|r", item.chan or "", hex, item.short or "", item.kw or ""))
    f.body:SetText(item.msg or "")
    f:Show()
    toastTok = toastTok + 1
    local my = toastTok
    if C_Timer and C_Timer.After then
        local function autoHide()
            if toastTok ~= my or not f:IsShown() then return end
            if f.IsMouseOver and f:IsMouseOver() then C_Timer.After(4, autoHide); return end
            f:Hide()
        end
        C_Timer.After(RD.TOAST_SEC, autoHide)
    end
end
function RD.HideToast() if toast then toast:Hide() end end

-- ============================================================================
-- 3. 统一主控制台（GIFAutoInvPanel，3 个分段页签）
-- ============================================================================
local panel
UI.tab = "invite"   -- invite / radar / raid

local function buildPanel()
    if panel then return panel end
    local W, H = 560, 474
    local f = CreateFrame("Frame", "GIFAutoInvPanel", UIParent)
    f:SetSize(W, H)
    f:SetFrameStrata("HIGH")
    f:SetToplevel(true)
    styleGlass(f, 0.72)
    sizeBeam(f, W)
    makeDraggable(f)
    f:SetPoint("CENTER", 0, 20)
    if UISpecialFrames then table.insert(UISpecialFrames, "GIFAutoInvPanel") end

    -- 顶栏
    local hd = f:CreateTexture(nil, "BACKGROUND", nil, -1)
    hd:SetPoint("TOPLEFT", 1, -1); hd:SetPoint("TOPRIGHT", -1, -1); hd:SetHeight(38)
    setGrad(hd, "VERTICAL", 0.08, 0.09, 0.14, 0.98, 0.15, 0.13, 0.08, 0.98)

    local title = f:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    title:SetPoint("TOPLEFT", 14, -10)
    title:SetText("|cffffd24d" .. L("密语自动组队中心", "Auto Whisper Group Hub") .. "|r")

    local close = pillBtn(f, "×", 24, 22, function() f:Hide() end)
    close:SetPoint("TOPRIGHT", -8, -8)

    f.barBtn = pillBtn(f, L("迷你浮条", "Mini Bar"), 72, 22, function()
        local d = AI.DB(); d.bar = not d.bar; AI.NotifyUI()
    end)
    f.barBtn:SetPoint("RIGHT", close, "LEFT", -6, 0)

    -- 3 个主分段页签
    f.tabs = {}
    local tabDefs = {
        { key = "invite", zh = "密语自动拉人", en = "Auto-Invite", w = 112 },
        { key = "radar",  zh = "求组关键词雷达", en = "LFG Radar", w = 118 },
        { key = "raid",   zh = "团本联动", en = "Raid Link", w = 88 },
    }
    local tx = 14
    for _, td in ipairs(tabDefs) do
        local b = pillBtn(f, L(td.zh, td.en), td.w, 24, function() UI.tab = td.key; AI.RefreshUI() end)
        b:SetPoint("TOPLEFT", tx, -44); tx = tx + td.w + 6
        f.tabs[td.key] = b
    end
    local sep = f:CreateTexture(nil, "ARTWORK"); sep:SetHeight(1)
    sep:SetPoint("TOPLEFT", 12, -72); sep:SetPoint("TOPRIGHT", -12, -72)
    if sep.SetColorTexture then sep:SetColorTexture(0.85, 0.70, 0.34, 0.30) end

    -- ---------- 页签 1：密语自动拉人 ----------
    local pInv = CreateFrame("Frame", nil, f); pInv:SetPoint("TOPLEFT", 14, -78); pInv:SetPoint("BOTTOMRIGHT", -14, 12)
    f.pInv = pInv

    pInv.tog = pillBtn(pInv, "", 148, 26, function() AI.Toggle() end)
    pInv.tog:SetPoint("TOPLEFT", 0, 0)
    pInv.stat = pInv:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    pInv.stat:SetPoint("LEFT", pInv.tog, "RIGHT", 10, 0); pInv.stat:SetWidth(240); pInv.stat:SetJustifyH("LEFT")
    pInv.qBtn = pillBtn(pInv, "", 118, 26, function() AI.InviteNextQueued() end)
    pInv.qBtn:SetPoint("TOPRIGHT", 0, 0)

    -- 模式行
    local lMode = pInv:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall"); lMode:SetPoint("TOPLEFT", 0, -36); lMode:SetText(L("组队模式：", "Mode:"))
    pInv.modeBtns = {}
    local mx = 66
    for _, m in ipairs(AI.MODES) do
        local b = pillBtn(pInv, L(m.zh, m.en), 86, 22, function() AI.DB().mode = m.key; AI.NotifyUI() end)
        b:SetPoint("TOPLEFT", mx, -32); mx = mx + 92
        b._tip = { L(m.zh, m.en), L(m.descZh, m.descEn) }
        pInv.modeBtns[m.key] = b
    end

    -- 范围行
    local lScope = pInv:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall"); lScope:SetPoint("TOPLEFT", 0, -64); lScope:SetText(L("允许范围：", "Scope:"))
    pInv.scopeBtns = {}
    local sx = 66
    for _, s in ipairs(AI.SCOPES) do
        local b = pillBtn(pInv, L(s.zh, s.en), 86, 22, function() AI.DB().scope = s.key; AI.NotifyUI() end)
        b:SetPoint("TOPLEFT", sx, -60); sx = sx + 92
        pInv.scopeBtns[s.key] = b
    end

    -- 口令编辑行
    local lKw = pInv:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall"); lKw:SetPoint("TOPLEFT", 0, -94); lKw:SetText(L("触发口令：", "Keywords:"))
    local kwBox, kwEd = mkEdit(pInv, 270, 22, function(txt) AI.SetWords(txt) end)
    kwBox:SetPoint("TOPLEFT", 66, -90)
    pInv.kwEdit = kwEd
    pInv.containsBtn = pillBtn(pInv, L("包含即拉", "Contains"), 84, 22, function()
        local d = AI.DB(); d.contains = not d.contains; AI.NotifyUI()
    end)
    pInv.containsBtn:SetPoint("LEFT", kwBox, "RIGHT", 6, 0)
    pInv.containsBtn._tip = { L("匹配方式", "Match Mode"), L("亮起 = 密语包含口令即可；暗 = 整句等于口令（防聊天误拉）", "On = contains keyword; Off = exact match") }
    pInv.stopBtn = pillBtn(pInv, L("满员自停", "Auto-Stop"), 84, 22, function()
        local d = AI.DB(); d.autoStop = not d.autoStop; AI.NotifyUI()
    end)
    pInv.stopBtn:SetPoint("LEFT", pInv.containsBtn, "RIGHT", 6, 0)

    -- 职责缺口行
    pInv.roleBtn = pillBtn(pInv, L("职责缺口过滤", "Role Cap"), 96, 22, function()
        local d = AI.DB(); d.roleFilter = not d.roleFilter; AI.NotifyUI()
    end)
    pInv.roleBtn:SetPoint("TOPLEFT", 0, -120)
    pInv.roleBtn._tip = { L("按职责名额自动收人", "Role Quota Filter"), L("开启后自动扣减队内已有与 60 秒在途邀请人数，防止拉爆同一职责", "Subtracts current party + 60s pending invites") }

    pInv.roleStep = {}
    local rx = 104
    for _, def in ipairs({ { "needT", "T", 0.44, 0.66, 1 }, { "needH", "奶", 0.27, 0.97, 0.69 }, { "needD", "输", 1, 0.82, 0.30 } }) do
        local k, lbl = def[1], def[2]
        local b = pillBtn(pInv, "", 74, 22, function(_, mb)
            local d = AI.DB()
            local delta = (mb == "RightButton") and -1 or 1
            d[k] = math.max(0, math.min(25, (tonumber(d[k]) or 0) + delta))
            AI.NotifyUI()
        end)
        if b.RegisterForClicks then b:RegisterForClicks("LeftButtonUp", "RightButtonUp") end
        b:SetPoint("TOPLEFT", rx, -120); rx = rx + 80
        b._tip = { lbl .. L("名额", " spots"), L("左键 +1，右键 -1", "Left +1 / Right -1") }
        pInv.roleStep[k] = b
    end
    pInv.syncDcBtn = pillBtn(pInv, L("同步副本缺口", "Sync LFG"), 102, 22, function()
        if AI.SyncFromDungeonChat() then AI.Print(L("已从「副本组队」同步目标人数与职责缺口", "Synced slots from Dungeon Group")) end
    end)
    pInv.syncDcBtn:SetPoint("TOPRIGHT", 0, -120)

    -- 自动回复行（默认关，合规）
    pInv.replyBtn = pillBtn(pInv, L("满员/受限自动回复", "Auto-Reply"), 128, 22, function()
        local d = AI.DB(); d.reply = not d.reply; AI.NotifyUI()
    end)
    pInv.replyBtn:SetPoint("TOPLEFT", 0, -150)
    pInv.replyBtn._tip = { L("自动回复（默认关）", "Auto-reply (off by default)"), L("仅回复密了口令的人；满员 / 不在范围 / 职责满 / 在别队时温和回一句，绝不带插件名，每人 60 秒限 1 条", "Only replies to keyword whispers; never includes addon name; 60s CD") }
    local rfBox, rfEd = mkEdit(pInv, 392, 22, function(txt) AI.DB().replyFull = AI.CleanReply(txt) end)
    rfBox:SetPoint("LEFT", pInv.replyBtn, "RIGHT", 8, 0)
    pInv.replyEdit = rfEd

    -- 日志区标题 + 清空
    local logHead = pInv:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    logHead:SetPoint("TOPLEFT", 0, -182); logHead:SetText(L("最近密语进组记录（点行尾可手动补拉）：", "Recent whisper log:"))
    local clrBtn = pillBtn(pInv, L("清空", "Clear"), 52, 18, function() AI.log = {}; AI.ClearQueue(); AI.NotifyUI() end)
    clrBtn:SetPoint("TOPRIGHT", 0, -179)

    pInv.rows = {}
    for i = 1, 9 do
        local row = CreateFrame("Frame", nil, pInv)
        row:SetSize(530, 20); row:SetPoint("TOPLEFT", 0, -200 - (i - 1) * 21)
        local rbg = row:CreateTexture(nil, "BACKGROUND"); rbg:SetAllPoints()
        if rbg.SetColorTexture then rbg:SetColorTexture(1, 1, 1, i % 2 == 0 and 0.04 or 0.02) end
        row.txt = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        row.txt:SetPoint("LEFT", 6, 0); row.txt:SetWidth(452); row.txt:SetJustifyH("LEFT")
        if row.txt.SetWordWrap then row.txt:SetWordWrap(false) end
        row.inv = pillBtn(row, L("邀请", "Inv"), 54, 18, function(self)
            local w = rawget(self, "_who")
            if w then AI.InviteNow(w, rawget(self, "_cls"), rawget(self, "_role"), "", true) end
        end)
        row.inv:SetPoint("RIGHT", -2, 0)
        row:Hide()
        pInv.rows[i] = row
    end

    -- ---------- 页签 2：求组关键词雷达 ----------
    local pRad = CreateFrame("Frame", nil, f); pRad:SetPoint("TOPLEFT", 14, -78); pRad:SetPoint("BOTTOMRIGHT", -14, 12)
    f.pRad = pRad

    pRad.tog = pillBtn(pRad, "", 148, 26, function() RD.Toggle() end)
    pRad.tog:SetPoint("TOPLEFT", 0, 0)
    pRad.toastBtn = pillBtn(pRad, L("弹窗提醒", "Popup"), 76, 26, function() local r = RD.DB(); r.toast = not r.toast; AI.NotifyUI() end)
    pRad.toastBtn:SetPoint("LEFT", pRad.tog, "RIGHT", 6, 0)
    pRad.sndBtn = pillBtn(pRad, L("提示音", "Sound"), 64, 26, function() local r = RD.DB(); r.sound = not r.sound; AI.NotifyUI() end)
    pRad.sndBtn:SetPoint("LEFT", pRad.toastBtn, "RIGHT", 6, 0)
    pRad.roleBtn = pillBtn(pRad, L("只看缺我职责", "My Role Only"), 98, 26, function() local r = RD.DB(); r.onlyMyRole = not r.onlyMyRole; AI.NotifyUI() end)
    pRad.roleBtn:SetPoint("LEFT", pRad.sndBtn, "RIGHT", 6, 0)
    pRad.testBtn = pillBtn(pRad, L("测试弹窗", "Test"), 76, 26, function()
        RD.ShowToast({ author = "测试团长", short = "测试团长", cls = "WARRIOR", kw = RD.Keywords()[1] or "海山", chan = L("世界", "World"), msg = L("海山20人团 缺1奶1DPS 速来 M我带职责专精", "Hyjal 20m LF 1H 1DPS whisper spec"), at = AI._clock() })
    end)
    pRad.testBtn:SetPoint("TOPRIGHT", 0, 0)

    -- 快捷预设标签
    local lPre = pRad:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall"); lPre:SetPoint("TOPLEFT", 0, -34); lPre:SetText(L("快捷加词：", "Presets:"))
    local px = 64
    for i, pr in ipairs(RD.PRESETS) do
        local rowIdx = i <= 4 and 0 or 1
        if i == 5 then px = 64 end
        local b = pillBtn(pRad, pr.zh, 108, 20, function() RD.AddPreset(pr.kw) end)
        b:SetPoint("TOPLEFT", px, -31 - rowIdx * 23); px = px + 114
    end

    local lIn = pRad:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall"); lIn:SetPoint("TOPLEFT", 0, -83); lIn:SetText(L("监控词：", "Watch:"))
    local inBox, inEd = mkEdit(pRad, 464, 22, function(txt) RD.DB().keywords = AI._trim(txt); AI.NotifyUI() end)
    inBox:SetPoint("TOPLEFT", 64, -79)
    pRad.kwEdit = inEd

    local lEx = pRad:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall"); lEx:SetPoint("TOPLEFT", 0, -110); lEx:SetText(L("排除词：", "Exclude:"))
    local exBox, exEd = mkEdit(pRad, 464, 22, function(txt) RD.DB().excludes = AI._trim(txt); AI.NotifyUI() end)
    exBox:SetPoint("TOPLEFT", 64, -106)
    pRad.exEdit = exEd

    local lTpl = pRad:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall"); lTpl:SetPoint("TOPLEFT", 0, -138); lTpl:SetText(L("申请话术：", "Whisper:"))
    local tpBox, tpEd = mkEdit(pRad, 464, 22, function(txt) RD.DB().template = AI._trim(txt); AI.NotifyUI() end)
    tpBox:SetPoint("TOPLEFT", 64, -134)
    pRad.tplEdit = tpEd

    pRad.preview = pRad:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    pRad.preview:SetPoint("TOPLEFT", 64, -160); pRad.preview:SetWidth(464); pRad.preview:SetJustifyH("LEFT")

    local hHead = pRad:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    hHead:SetPoint("TOPLEFT", 0, -180); hHead:SetText(L("最近命中的喊话（点按钮立即密语，10 分钟内自动接对方邀请）：", "Recent matches (click to whisper & auto-accept):"))
    local hClr = pillBtn(pRad, L("清空", "Clear"), 52, 18, function() RD.hits = {}; AI.NotifyUI() end)
    hClr:SetPoint("TOPRIGHT", 0, -177)

    pRad.rows = {}
    for i = 1, 9 do
        local row = CreateFrame("Frame", nil, pRad)
        row:SetSize(530, 21); row:SetPoint("TOPLEFT", 0, -198 - (i - 1) * 21)
        local rbg = row:CreateTexture(nil, "BACKGROUND"); rbg:SetAllPoints()
        if rbg.SetColorTexture then rbg:SetColorTexture(1, 1, 1, i % 2 == 0 and 0.04 or 0.02) end
        row.txt = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        row.txt:SetPoint("LEFT", 4, 0); row.txt:SetWidth(382); row.txt:SetJustifyH("LEFT")
        if row.txt.SetWordWrap then row.txt:SetWordWrap(false) end
        row.b1 = pillBtn(row, L("密语", "Apply"), 52, 18, function(self) local h = rawget(self, "_hit"); if h then RD.Apply(h, false) end end)
        row.b1:SetPoint("RIGHT", -80, 0)
        row.b2 = pillBtn(row, L("附装备", "+Gear"), 56, 18, function(self) local h = rawget(self, "_hit"); if h then RD.Apply(h, true) end end)
        row.b2:SetPoint("RIGHT", -22, 0)
        row.bx = pillBtn(row, "×", 18, 18, function(self) local h = rawget(self, "_hit"); if h then RD.IgnoreAuthor(h) end end)
        row.bx:SetPoint("RIGHT", -2, 0)
        row:Hide()
        pRad.rows[i] = row
    end

    -- ---------- 页签 3：团本联动 ----------
    local pRaid = CreateFrame("Frame", nil, f); pRaid:SetPoint("TOPLEFT", 14, -78); pRaid:SetPoint("BOTTOMRIGHT", -14, 12)
    f.pRaid = pRaid

    local function raidCard(y, titleTxt, descTxt)
        local c = CreateFrame("Frame", nil, pRaid)
        c:SetSize(532, 92); c:SetPoint("TOPLEFT", 0, y)
        styleGlass(c, 0.45); sizeBeam(c, 532)
        c.t = c:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        c.t:SetPoint("TOPLEFT", 12, -10); c.t:SetText(titleTxt)
        c.d = c:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        c.d:SetPoint("TOPLEFT", 12, -30); c.d:SetWidth(360); c.d:SetJustifyH("LEFT")
        if c.d.SetWordWrap then c.d:SetWordWrap(true) end
        c.d:SetText(descTxt)
        c.st = c:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
        c.st:SetPoint("BOTTOMLEFT", 12, 10); c.st:SetWidth(360); c.st:SetJustifyH("LEFT")
        return c
    end

    pRaid.c1 = raidCard(-4, "|cffffd24d" .. L("① 团本排团名单自动进组（RaidAutoInv）", "1. Raid Roster Auto-Invite") .. "|r",
        L("对照导入的排团名单（GIRP / GuildInsight 同步包）：名单正式成员密口令直接拉进团，替补/名单外按设置回复，全员到齐自动调小队。",
          "Invites formal players from your raid roster on whisper keyword; auto-arranges subgroups when full."))
    pRaid.c1Tog = pillBtn(pRaid.c1, "", 126, 24, function()
        local R = AI.EnsureRaidLoaded()
        if R and R.AI and R.AI.Toggle then R.AI.Toggle(); AI.RefreshUI() end
    end)
    pRaid.c1Tog:SetPoint("TOPRIGHT", -12, -14)
    pRaid.c1Go = pillBtn(pRaid.c1, L("打开名单页 ›", "Open Roster ›"), 126, 24, function()
        local R = AI.EnsureRaidLoaded()
        if R and R.Page and R.Page.Open then
            if ns.RaidScan and ns.RaidScan.UI then ns.RaidScan.UI.view = "roster" end
            R.Page.Open("scan")
        end
    end)
    pRaid.c1Go:SetPoint("BOTTOMRIGHT", -12, 12)

    pRaid.c2 = raidCard(-108, "|cffffd24d" .. L("② 团本 8 队模板按缺口招人（RaidBuildRecruit）", "2. 8-Group Template Gap Recruiting") .. "|r",
        L("根据 20/40 人模板实时缺口生成喊话，收到密语后按 GUID 职业与专精自动匹配空坑，扣减在途占位防拉爆，支持硬件锁待拉队列。",
          "Generates gap shouts from your raid template and auto-matches whispers to open slots."))
    pRaid.c2Tog = pillBtn(pRaid.c2, "", 126, 24, function()
        local R = AI.EnsureRaidLoaded()
        if R and R.RB and R.RB.Rec then R.RB.Rec.SetOn(not R.RB.Rec.On()); AI.RefreshUI() end
    end)
    pRaid.c2Tog:SetPoint("TOPRIGHT", -12, -14)
    pRaid.c2Go = pillBtn(pRaid.c2, L("打开开团模板 ›", "Open Builder ›"), 126, 24, function()
        local R = AI.EnsureRaidLoaded()
        if R and R.Page and R.Page.Open then R.Page.Open("build") end
    end)
    pRaid.c2Go:SetPoint("BOTTOMRIGHT", -12, 12)

    pRaid.c3 = raidCard(-212, "|cffffd24d" .. L("③ 副本组队抽屉联动（5人本 / 集合石散人）", "3. Dungeon Group Drawer Link") .. "|r",
        L("需要给 5 人本喊话、查看集合石散人、或手动筛选来密我的人时，可直接打开组队抽屉；也可一键同步副本缺口到本面板。",
          "Open the Dungeon Group drawer for channel shouts, LFG solo players, or sync slots here."))
    pRaid.c3Go = pillBtn(pRaid.c3, L("打开副本组队 ›", "Open Group ›"), 126, 24, function()
        if ns.OpenGroupDrawer then ns.OpenGroupDrawer("dungeon") end
    end)
    pRaid.c3Go:SetPoint("TOPRIGHT", -12, -14)
    pRaid.c3Sync = pillBtn(pRaid.c3, L("同步缺口并切到拉人", "Sync & Switch"), 126, 24, function()
        AI.SyncFromDungeonChat(); UI.tab = "invite"; AI.RefreshUI()
    end)
    pRaid.c3Sync:SetPoint("BOTTOMRIGHT", -12, 12)

    f:Hide()
    panel = f
    AI.panel = f
    return f
end

local ST_LABEL = {
    invited = "|cff45f7b0" .. L("已邀", "Invited") .. "|r",
    queued  = "|cffffd24d" .. L("待拉", "Queued") .. "|r",
    full    = "|cffaaaaaa" .. L("满员", "Full") .. "|r",
    busy    = "|cffff9c40" .. L("在别队", "Busy") .. "|r",
    rolefull = "|cffff7070" .. L("职责满", "Role full") .. "|r",
    guild   = "|cffff7070" .. L("非公会", "Not guild") .. "|r",
    friend  = "|cffff7070" .. L("非好友", "Not friend") .. "|r",
    notlisted = "|cffff7070" .. L("非名单", "Not listed") .. "|r",
    bench   = "|cffffd24d" .. L("替补", "Bench") .. "|r",
}

function AI.RefreshUI()
    if not (panel and panel:IsShown()) then return end
    local d = AI.DB()
    local r = RD.DB()
    panel.barBtn:SetActive(d.bar and true or false)
    for k, b in pairs(panel.tabs) do b:SetActive(UI.tab == k) end
    panel.pInv:SetShown(UI.tab == "invite")
    panel.pRad:SetShown(UI.tab == "radar")
    panel.pRaid:SetShown(UI.tab == "raid")

    if UI.tab == "invite" then
        local p = panel.pInv
        local m = AI.ModeInfo()
        p.tog:SetActive(d.on and true or false)
        p.tog:SetLabel(d.on and L("|cff45f7b0● 密语自动拉人：开|r", "|cff45f7b0● Auto-Invite: ON|r") or L("○ 密语自动拉人：关", "○ Auto-Invite: OFF"))
        p.stat:SetText(string.format(L("当前 %d/%d · 本次已邀 %d · 拦截 %d", "Group %d/%d · Invited %d · Blocked %d"), AI.GroupSize(), m.cap, AI.stats.inv, AI.stats.blocked))
        if #AI.queue > 0 then
            p.qBtn:Show(); p.qBtn:SetActive(true)
            p.qBtn:SetLabel(string.format(L("一键拉待拉(%d)", "Quick Inv (%d)"), #AI.queue))
        else
            p.qBtn:Hide()
        end
        for k, b in pairs(p.modeBtns) do b:SetActive(d.mode == k) end
        for k, b in pairs(p.scopeBtns) do b:SetActive(d.scope == k) end
        if not (p.kwEdit.HasFocus and p.kwEdit:HasFocus()) then p.kwEdit:SetText(d.words or AI.DEF_WORDS) end
        p.containsBtn:SetActive(d.contains and true or false)
        p.stopBtn:SetActive(d.autoStop and true or false)
        p.roleBtn:SetActive(d.roleFilter and true or false)
        local _, _, need = AI.RoleCounts()
        p.roleStep.needT:SetActive(d.roleFilter and need.TANK > 0); p.roleStep.needT:SetLabel(string.format("T %d(缺%d)", d.needT or 0, need.TANK))
        p.roleStep.needH:SetActive(d.roleFilter and need.HEALER > 0); p.roleStep.needH:SetLabel(string.format("奶 %d(缺%d)", d.needH or 0, need.HEALER))
        p.roleStep.needD:SetActive(d.roleFilter and need.DAMAGER > 0); p.roleStep.needD:SetLabel(string.format("输 %d(缺%d)", d.needD or 0, need.DAMAGER))
        p.replyBtn:SetActive(d.reply and true or false)
        if not (p.replyEdit.HasFocus and p.replyEdit:HasFocus()) then
            p.replyEdit:SetText(d.replyFull ~= "" and d.replyFull or AI.DefaultReply("full"))
        end
        for i, row in ipairs(p.rows) do
            local it = AI.log[i]
            if it then
                local hex = (it.cls and AI.CLASS_HEX[it.cls]) or "e0e6f0"
                local rTag = it.role and (({ TANK = "[T]", HEALER = "[奶]", DAMAGER = "[输]" })[it.role]) or ""
                row.txt:SetText(string.format("%s  |cff%s%s|r%s  |cff9aa7bd%s|r", ST_LABEL[it.status] or tostring(it.status), hex, it.short, rTag, it.msg or ""))
                row.inv._who, row.inv._cls, row.inv._role = it.sender, it.cls, it.role
                row:Show()
            else
                row:Hide()
            end
        end
    elseif UI.tab == "radar" then
        local p = panel.pRad
        p.tog:SetActive(r.on and true or false)
        p.tog:SetLabel(r.on and L("|cff45f7b0● 关键词雷达：开|r", "|cff45f7b0● LFG Radar: ON|r") or L("○ 关键词雷达：关", "○ LFG Radar: OFF"))
        p.toastBtn:SetActive(r.toast and true or false)
        p.sndBtn:SetActive(r.sound and true or false)
        p.roleBtn:SetActive(r.onlyMyRole and true or false)
        if not (p.kwEdit.HasFocus and p.kwEdit:HasFocus()) then p.kwEdit:SetText(r.keywords or "") end
        if not (p.exEdit.HasFocus and p.exEdit:HasFocus()) then p.exEdit:SetText(r.excludes or "") end
        if not (p.tplEdit.HasFocus and p.tplEdit:HasFocus()) then p.tplEdit:SetText(r.template or "") end
        p.preview:SetText(L("当前密语预览：", "Preview: ") .. RD.BuildApplyText({ kw = RD.Keywords()[1] or "" }))
        for i, row in ipairs(p.rows) do
            local hit = RD.hits[i]
            if hit then
                local hex = (hit.cls and AI.CLASS_HEX[hit.cls]) or "ffd24d"
                local tag = hit.applied and "|cff45f7b0[已密]|r " or ""
                row.txt:SetText(string.format("%s|cffffd24d[%s]|r |cff%s%s|r: %s", tag, hit.chan or "", hex, hit.short or "", hit.msg or ""))
                row.b1._hit, row.b2._hit, row.bx._hit = hit, hit, hit
                row:Show()
            else
                row:Hide()
            end
        end
    else
        local p = panel.pRaid
        local R = ns.Raid
        local rOn = R and R.AI and R.AI.DB and R.AI.DB().ai and true or false
        p.c1Tog:SetActive(rOn)
        p.c1Tog:SetLabel(rOn and L("名单自动拉：开", "Roster Inv: ON") or L("名单自动拉：关", "Roster Inv: OFF"))
        p.c1.st:SetText(R and R.AI and string.format(L("口令：%s · 已邀 %d 人", "Keyword: %s · Invited %d"), table.concat(R.AI.Words(), "/"), R.AI.stats.inv or 0) or L("点击右侧按钮加载并控制团本排团进组", "Click to load Raid Roster Auto-Invite"))

        local bOn = R and R.RB and R.RB.Rec and R.RB.Rec.On and R.RB.Rec.On() and true or false
        p.c2Tog:SetActive(bOn)
        p.c2Tog:SetLabel(bOn and L("缺口招人：开", "Gap Recruit: ON") or L("缺口招人：关", "Gap Recruit: OFF"))
        p.c2.st:SetText(R and R.RB and R.RB.Rec and string.format(L("本次已邀 %d 人 · 待拉队列 %d 人", "Invited %d · Queued %d"), R.RB.Rec.invited or 0, #(R.RB.Rec.queue or {})) or L("点击右侧按钮加载并控制团本 8 队模板招人", "Click to load 8-Group Gap Recruiting"))
        p.c3.st:SetText(L("支持同步 5人本/10人本 职责缺口设置", "Syncs 5/10-man role slots from Dungeon Group"))
    end
end

function AI.Open(tab)
    if tab == "invite" or tab == "radar" or tab == "raid" then UI.tab = tab end
    local f = buildPanel()
    f:Show()
    AI.RefreshUI()
    AI.RefreshBar()
end

function AI.TogglePanel(tab)
    local f = buildPanel()
    if f:IsShown() and (not tab or UI.tab == tab) then f:Hide(); return end
    AI.Open(tab)
end

function AI.Slash(cmd)
    cmd = AI._low(AI._trim(cmd or ""))
    if cmd == "radar" or cmd == "雷达" or cmd == "雷達" then
        AI.Open("radar")
    elseif cmd == "bar" or cmd == "浮条" then
        local d = AI.DB(); d.bar = not d.bar; AI.RefreshBar()
    elseif cmd == "on" or cmd == "开" then
        AI.Toggle(true)
    elseif cmd == "off" or cmd == "关" then
        AI.Toggle(false)
    else
        AI.TogglePanel("invite")
    end
end

-- 登记「窗口与提醒」，永不丢找回入口
if ns.RegisterWindow then
    ns.RegisterWindow({
        key = "autoInv",
        order = 63,
        title = function() return L("密语自动组队 & 求组雷达", "Auto Whisper Group & Radar") end,
        state = function()
            local d, r = AI.DB(), RD.DB()
            return string.format(L("自动拉人：%s · 关键词雷达：%s", "Auto-Inv: %s · Radar: %s"),
                d.on and L("开", "ON") or L("关", "OFF"), r.on and L("开", "ON") or L("关", "OFF"))
        end,
        actions = function()
            return {
                { text = L("打开控制台", "Open Hub"), fn = function() AI.Open("invite") end },
                { text = AI.DB().bar and L("隐藏浮条", "Hide Bar") or L("显示浮条", "Show Bar"), fn = function() AI.DB().bar = not AI.DB().bar; AI.NotifyUI() end },
            }
        end,
    })
end

-- 加载时如上次开着浮条/拉人，自动恢复浮条
AI.RefreshBar()
