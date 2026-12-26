-- 12-16 战场助手框体（HOLD）：敌方框体 / 扛旗条 / 据点·烧塔计时（+ 奥山信息行）
--   ⛔ 安全按钮规矩（战斗中暴雪锁住）：
--     · 容器是普通 Frame 贴 UIParent；里面的安全按钮 = 容器被连带保护 → 战斗中不 Show / Hide / 挪 / 改大小 / 改缩放
--     · M.Layout()（建按钮、写 macrotext、排位置、显示隐藏）只在战斗外跑（M.Apply 把关）；战斗中名单 / 持旗人变了 = M.pending，脱战 PLAYER_REGEN_ENABLED 再跑
--     · M.Draw()（每 0.2 秒）只改文字 / 颜色 / 血条值 / 透明度 / 普通子框体的显隐，战斗中也能跑
--   ⛔ 外观自己设计，不照搬任何现有插件
local _, ns = ...; ns = _G.GearInsightForever or ns
local M = ns.PvPBG
if not M or M.Layout then return end
local L = M.L
local WHITE = "Interface\\Buttons\\WHITE8X8"
local FLAG_TEX = { Alliance = "Interface\\WorldStateFrame\\AllianceFlag", Horde = "Interface\\WorldStateFrame\\HordeFlag", Neutral = "Interface\\WorldStateFrame\\NeutralFlag" }
local RW, RH = 172, 18          -- 敌方一行
local FW, FH = 236, 22          -- 扛旗一行
local TW, TH, GH = 276, 17, 16  -- 计时一行 / 据点分组标题（12-18 视觉升级：加宽不截断 + 兵力徽章 + 左色标）
local TL, TS, TC = 48, 56, 26   -- 计时列 / 归属列 / 我方兵力列宽
M.DEFPOS = { enemy = { "TOPRIGHT", 627, -170, "TOPLEFT" }, flag = { "TOP", 0, -110 }, timer = { "TOP", 430, -110 }, timerCenter = { "TOP", 0, -110 }, callout = { "BOTTOM", 0, 150 }, avmap = { "CENTER", 250, 160 }, log = { "CENTER", 250, -155 }, insignia = { "CENTER", 110, 160 } }

local function combat() return M.Combat() end
local function fs(parent, tmpl, layer)
    local s = parent:CreateFontString(nil, layer or "OVERLAY", tmpl or "GameFontHighlightSmall")
    s:SetJustifyH("LEFT")
    if s.SetWordWrap then s:SetWordWrap(false) end
    if s.SetShadowOffset then s:SetShadowOffset(1, -1); s:SetShadowColor(0, 0, 0, 1) end
    return s
end
local function tex(parent, layer, r, g, b, a)
    local t = parent:CreateTexture(nil, layer or "BACKGROUND")
    t:SetTexture(WHITE)
    t:SetVertexColor(r or 0, g or 0, b or 0, a or 1)
    return t
end
local function mmss(s)
    s = math.max(0, math.floor(s + 0.5))
    return string.format("%d:%02d", math.floor(s / 60), s % 60)
end
M.MMSS = mmss

-- ---------- 容器 + 标题把手（拖动 / 位置存档）----------
M.boxes = {}
M.mv = {}   -- 正在拖的框（不往框体上挂字段）
local function savePos(key)
    local f = M.boxes[key]
    if not f or not f.GetLeft then return end
    local x, y = f:GetLeft(), f:GetTop()
    local s = f.GetScale and f:GetScale() or 1
    if x and y then
        local o = M.Opt()
        o.pos = o.pos or {}
        o.pos[key] = { x = math.floor(x * (s or 1) + 0.5), y = math.floor(y * (s or 1) + 0.5) }
    end
end
-- 12-16 据点列表另有自己的大小（行多时缩小，别挡视野）= 框体大小 × 据点列表大小
local function boxScale(key) return (M.Get("scale") or 1) * (key == "timer" and (M.Get("tscale") or 1) or 1) end
M.BoxScale = boxScale
local function place(key)
    local f = M.boxes[key]
    local p = M.Opt().pos and M.Opt().pos[key]
    local s = boxScale(key)
    f:ClearAllPoints()
    if type(p) == "table" and p.x and p.y then f:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", p.x / s, p.y / s)
    else
        local d = M.DEFPOS[key]
        if key == "timer" and not (M.boxes.flag and M.boxes.flag:IsShown()) then d = M.DEFPOS.timerCenter end
        f:SetPoint(d[1], UIParent, d[4] or d[1], d[2] / s, d[3] / s)
    end
end
function M.UIStopMoving()
    for key, f in pairs(M.boxes) do
        if M.mv[key] then M.mv[key] = nil; f:StopMovingOrSizing(); savePos(key) end
    end
    if M.AV and M.AV._insDrag and M.AV.insigniaBtn then
        M.AV._insDrag = nil
        M.AV.insigniaBtn:StopMovingOrSizing()
    end
end
M.SETJUMP = { enemy = "pvpbg.enemy", flag = "pvpbg.flag", timer = "pvpbg.timer", callout = "pvpbg.callout", avmap = "pvpbg.avMap", insignia = "pvpbg.avInsignia" }
function M.OpenSettings(key)
    local id = M.SETJUMP[key] or "pvpbg"
    local ok, r = false, nil
    if ns.JumpToSetting then ok, r = pcall(ns.JumpToSetting, id) end
    if ok and r then M.openAfter = nil; return true end
    if combat() then
        M.openAfter = id
        M.Print(L("战斗中设置面板打不开，脱战后自动打开「PvP · 战场」", "Settings can't open in combat; they will open after combat"))
        return false
    end
    M.Print(L("没打开设置：试试 /gi set 战场", "Couldn't open settings: try /gi set battleground"))
    return false
end
local function box(key, title)
    if M.boxes[key] then return M.boxes[key] end
    local f = CreateFrame("Frame", "GIFvPvP_" .. key, UIParent)
    f:SetMovable(true)
    f:SetClampedToScreen(true)
    f:SetFrameStrata("MEDIUM")
    f:SetSize(10, 10)
    f:Hide()
    M.boxes[key] = f
    -- 12-18 视觉升级：深炭灰磨砂底板 + 1px 精致外框
    if key == "timer" or key == "callout" or key == "avmap" then
        local bd = tex(f, "BACKGROUND", 0.02, 0.03, 0.05, 0.88)
        bd:SetPoint("TOPLEFT", f, "TOPLEFT", -2, 2)
        bd:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", 2, -2)
        local bdt = tex(f, "BORDER", 0.28, 0.32, 0.40, 0.55)
        bdt:SetPoint("TOPLEFT", bd, "TOPLEFT", 0, 0); bdt:SetPoint("TOPRIGHT", bd, "TOPRIGHT", 0, 0); bdt:SetHeight(1)
        local bdb = tex(f, "BORDER", 0.28, 0.32, 0.40, 0.55)
        bdb:SetPoint("BOTTOMLEFT", bd, "BOTTOMLEFT", 0, 0); bdb:SetPoint("BOTTOMRIGHT", bd, "BOTTOMRIGHT", 0, 0); bdb:SetHeight(1)
        local bdl = tex(f, "BORDER", 0.28, 0.32, 0.40, 0.55)
        bdl:SetPoint("TOPLEFT", bd, "TOPLEFT", 0, 0); bdl:SetPoint("BOTTOMLEFT", bd, "BOTTOMLEFT", 0, 0); bdl:SetWidth(1)
        local bdr = tex(f, "BORDER", 0.28, 0.32, 0.40, 0.55)
        bdr:SetPoint("TOPRIGHT", bd, "TOPRIGHT", 0, 0); bdr:SetPoint("BOTTOMRIGHT", bd, "BOTTOMRIGHT", 0, 0); bdr:SetWidth(1)
    end
    local h = CreateFrame("Button", nil, f)
    h:SetHeight(18)
    h:SetPoint("BOTTOMLEFT", f, "TOPLEFT", -2, 2)
    h:SetPoint("BOTTOMRIGHT", f, "TOPRIGHT", 2, 2)
    local hb = tex(h, "BACKGROUND", 0.06, 0.07, 0.10, 0.94)
    hb:SetAllPoints(h)
    local hl = tex(h, "BORDER", 0.95, 0.78, 0.22, 0.55)
    hl:SetPoint("BOTTOMLEFT", h, "BOTTOMLEFT", 0, 0)
    hl:SetPoint("BOTTOMRIGHT", h, "BOTTOMRIGHT", 0, 0)
    hl:SetHeight(1)
    local ht = fs(h, "GameFontNormalSmall")
    ht:SetPoint("LEFT", h, "LEFT", 6, 0)
    ht:SetPoint("RIGHT", h, "RIGHT", key == "timer" and -120 or -24, 0)
    ht:SetText(title)
    h:RegisterForDrag("LeftButton")
    -- 12-16 用户「右键可以打开编辑页面」：标题栏右键 = 打开 GI 设置「PvP · 战场」对应那项（战斗中打不开就脱战后打开）
    h:RegisterForClicks("RightButtonUp")
    h:SetScript("OnClick", function(_, btn) if btn == "RightButton" then M.OpenSettings(key) end end)
    h:SetScript("OnDragStart", function()
        if combat() or M.Get("lock") then return end
        M.mv[key] = true
        f:StartMoving()
    end)
    h:SetScript("OnDragStop", function()
        if not M.mv[key] then return end
        M.mv[key] = nil
        f:StopMovingOrSizing()
        savePos(key)
        if not combat() then place(key) end
    end)
    h:SetScript("OnEnter", function(self)
        if not GameTooltip then return end
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:AddLine(title, 1, 0.82, 0)
        GameTooltip:AddLine((M.Get("lock") and L("位置已锁定（设置 → 战场 里解锁）", "Locked (unlock in Settings > Battlegrounds)") or L("拖这里移动（战斗中不能挪）", "Drag to move (not in combat)")) .. L(" · 右键：打开设置", " · Right-click: settings"), 0.7, 0.7, 0.7)
        GameTooltip:AddLine(L("设置 → 战场 · /gipvp 预览", "Settings > Battlegrounds · /gipvp preview"), 0.6, 0.6, 0.6)
        GameTooltip:Show()
    end)
    h:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
    f.head, f.headText = h, ht
    -- 12-21 用户「做一个快速关闭」：全部战场面板标题栏最右端统一加紧凑红色 [X] 快速关闭按钮
    local function miniBtn(rx, lb, tip, onClick, isClose)
        local b = CreateFrame("Button", nil, h)
        b:SetSize(17, 14)
        b:SetPoint("RIGHT", h, "RIGHT", rx, 0)
        local bg = tex(b, "BACKGROUND", isClose and 0.42 or 0.14, isClose and 0.12 or 0.16, isClose and 0.12 or 0.22, 0.90)
        bg:SetAllPoints(b)
        local t = fs(b, "GameFontHighlightSmall")
        t:SetJustifyH("CENTER"); t:SetAllPoints(b); t:SetText(lb)
        if isClose then t:SetTextColor(1, 0.72, 0.72) end
        b.bg, b.t = bg, t
        if isClose then b:RegisterForClicks("LeftButtonUp", "RightButtonUp") end
        b:SetScript("OnClick", onClick)
        b:SetScript("OnEnter", function(self)
            if not GameTooltip then return end
            GameTooltip:SetOwner(self, "ANCHOR_TOP")
            if type(tip) == "table" then
                GameTooltip:AddLine(tip[1], 1, 0.85, 0.3)
                if tip[2] then GameTooltip:AddLine(tip[2], 0.85, 0.88, 0.92, true) end
            else
                GameTooltip:AddLine(tip, 1, 0.85, 0.3)
            end
            GameTooltip:Show()
        end)
        b:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
        return b
    end
    local CLOSE_KEY = { enemy = "enemy", flag = "flag", timer = "timer", callout = "callout", avmap = "avMap", log = "eventLog" }
    local closeTip = (key == "timer")
        and { L("快速关闭战场助手", "Quick close Battleground Assistant"),
              L("左键：一键关闭全部战场面板（/gipvp on 重新打开）\n右键：仅关闭「据点 / 烧塔」面板", "Left-click: close all BG panels (/gipvp on to restore)\nRight-click: close only Bases / Towers") }
        or { L("关闭此面板", "Close this panel"),
             L("点击隐藏本面板（可在「设置 → 战场」或据点标题栏重新打开）", "Hide this panel (re-enable in Settings > Battlegrounds)") }
    f.bClose = miniBtn(-3, "X", closeTip, function(_, btn)
        if key == "timer" and btn ~= "RightButton" then
            M.Opt().on = false
            M.preview = nil
            M.HideNonSecure()
            M.Changed()
            M.Print(L("战场助手已快速关闭。重新打开：输入 /gipvp on 或 设置 → 战场", "Battleground Assistant closed. Re-enable: /gipvp on or Settings > Battlegrounds"))
        else
            local okk = CLOSE_KEY[key]
            if okk then M.Opt()[okk] = false end
            if key ~= "enemy" then pcall(f.Hide, f) end
            M.Changed()
            M.Print(string.format(L("已关闭「%s」，可在「设置 → 战场」或据点标题栏重新打开", "Closed \"%s\" (re-enable in Settings > Battlegrounds)"), title))
        end
    end, true)
    -- 12-18 据点面板标题栏快捷按钮：[发] [争] [图] [事] [设] [X]
    if key == "timer" then
        f.bSet = miniBtn(-22, L("设", "S"), L("打开「PvP · 战场」设置", "Open Battleground settings"), function() M.OpenSettings("timer") end)
        f.bLog = miniBtn(-41, L("事", "E"), L("切换「最近战况」事件视图", "Toggle Recent Events panel"), function()
            M.Opt().eventLog = not M.Get("eventLog"); M.Changed()
        end)
        f.bMap = miniBtn(-60, L("图", "M"), L("切换奥山纵版战术拓扑图", "Toggle AV tactical map"), function()
            M.Opt().avMap = not M.Get("avMap"); M.Changed()
        end)
        f.bHot = miniBtn(-79, L("争", "H"), L("一键切换：只显示争夺中 / 显示全部据点", "Toggle contested-only vs all bases"), function()
            M.Opt().timerHot = not M.Get("timerHot"); if M.DrawTimer then M.DrawTimer() end
        end)
        f.bSend = miniBtn(-98, L("发", "C"), L("一键发 AI 战局与胜率到战场频道（带 [Gearinsight战场] 前缀）", "Send AI battle status & win-rate to BG chat"), function()
            if M.AV and M.AV.ReportText then
                local msg = M.AV.ReportText()
                if msg then M.SendBG(msg); return end
            end
            if M.Util and M.Util.ABLine then
                local ab = M.Util.ABLine()
                if ab then M.SendBG((ab[1] or "") .. " " .. (ab[2] or "")); return end
            end
            M.Print(L("当前战场暂无可发送的战局摘要", "No battle summary available yet"))
        end)
        -- 零额外按钮开销的行内交互：鼠标悬停显示完整 GameTooltip（防省略看不到）；左键发战场频道；右键奥山地图导航
        f:EnableMouse(true)
        local function rowAtCursor(self)
            if not (GetCursorPosition and self.GetTop) then return nil end
            local _, cy = GetCursorPosition()
            local sc = self.GetEffectiveScale and self:GetEffectiveScale() or 1
            local top = self:GetTop()
            if not (cy and top) then return nil end
            local dy = top - (cy / sc)
            for idx = 1, #M.trows do
                local r = M.trows[idx]
                if r and r.y and r.bg and r.bg:IsShown() and dy >= r.y and dy <= r.y + TH then return idx end
            end
            return nil
        end
        M.UpdateTimerTip = function()
            if not (GameTooltip and f:IsShown() and f.IsMouseOver and f:IsMouseOver()) then
                if M._tipOwner == f and GameTooltip then M._tipOwner = nil; GameTooltip:Hide() end
                return
            end
            local idx = rowAtCursor(f)
            if not idx then
                if M._tipOwner == f then M._tipOwner = nil; GameTooltip:Hide() end
                return
            end
            M._tipOwner = f
            GameTooltip:SetOwner(f, "ANCHOR_LEFT")
            local b = M.trowBase and M.trowBase[idx]
            local sKind = M.trowSummary and M.trowSummary[idx]
            local act = M.trowAct and M.trowAct[idx]
            if b then
                GameTooltip:AddLine(b.name, 1, 0.85, 0.25)
                local tm = M.BaseTimer and M.BaseTimer(b)
                if tm then
                    GameTooltip:AddLine(string.format(L("剩余倒计时：%s（%s在点）", "Time left: %s (%s)"), mmss(math.max(0, tm.endAt - M.Now())), M.FName(tm.by)), 1, 0.9, 0.4)
                else
                    local r = M.trows[idx]
                    GameTooltip:AddLine(L("当前状态：", "Status: ") .. ((r and r.side and r.side:GetText()) or ""), 0.85, 0.9, 0.95)
                end
                local cnt = (M.AV and M.AV.forces and M.AV.forces[b.key]) or 0
                if cnt > 0 then GameTooltip:AddLine(string.format(L("附近我方兵力：%d 人", "Nearby allies: %d"), cnt), 0.4, 1, 0.55) end
                local hist = M.baseHist and M.baseHist[b.key]
                if hist and #hist > 0 then
                    GameTooltip:AddLine(L("本场变迁：", "History:"), 1, 0.82, 0.35)
                    for _, ev in ipairs(hist) do
                        GameTooltip:AddLine(string.format("  %s  %s", mmss(ev.sec or 0), ev.text or ""), 0.80, 0.85, 0.90)
                    end
                end
                GameTooltip:AddLine(L("左键：一键发送到战场频道 · 右键：地图打标导航", "Left: send to BG chat · Right: set map pin"), 0.65, 0.65, 0.65)
            elseif act and act.kind == "target" then
                GameTooltip:AddLine(L("AI 指挥 · 下一步最佳目标", "AI Commander · Next Best Target"), 1, 0.85, 0.25)
                GameTooltip:AddLine(M.trowFull and M.trowFull[idx] or act.name or "", 0.45, 1, 0.58, true)
                if act.tip then GameTooltip:AddLine(act.tip, 0.88, 0.92, 0.98, true) end
                GameTooltip:AddLine(L("左键：一键在地图打标导航 · 右键：复制指挥发战场频道", "Left: set map pin · Right: copy tactical callout"), 0.65, 0.65, 0.65)
            elseif act and act.kind == "race" then
                GameTooltip:AddLine(L("4 塔烧塔竞速时间轴", "4-Tower Burn Race Timeline"), 1, 0.85, 0.25)
                if act.detail then GameTooltip:AddLine(act.detail, 1, 1, 1, true) end
                GameTooltip:AddLine(L("左键：复制烧塔竞速战报到战场频道", "Left-click: copy burn race report"), 0.65, 0.65, 0.65)
            elseif act and act.kind == "rep" then
                GameTooltip:AddLine(string.format(L("声望刷崇拜规划 · %s（%s）", "Exalted Rep Planner · %s (%s)"), act.rname or "", act.stand or ""), 0.35, 1, 0.55)
                if (act.toEx or 0) == 0 then
                    GameTooltip:AddLine(L("恭喜！该阵营声望已达崇拜！", "Already Exalted!"), 0.4, 1, 0.45)
                else
                    local est = ""
                    if act.estGames then est = string.format(L(" · 预计还需约 %d 场", " · ~%d games"), act.estGames) end
                    if act.estHours then est = est .. string.format(L("（约 %.1f 小时）", " (~%.1f h)"), act.estHours) end
                    GameTooltip:AddLine(string.format(L("距离崇拜还差：%d%s", "Remaining to Exalted: %d%s"), act.toEx, est), 1, 0.92, 0.65)
                end
                if (act.bagRep or 0) > 0 then
                    GameTooltip:AddLine(string.format(L("包里可交物资折算声望：+%d", "Turn-in items in bags: +%d rep"), act.bagRep), 0.45, 0.95, 1)
                    if act.bagDet then
                        for k = 1, math.min(5, #act.bagDet) do
                            local it = act.bagDet[k]
                            GameTooltip:AddLine(string.format("  %s ×%d  →  +%d", it.name, it.count, it.rep), 0.82, 0.90, 0.95)
                        end
                    end
                elseif act.isAV then
                    GameTooltip:AddLine(L("背包暂无可折算声望的奥山物资", "No AV turn-in items in bags yet"), 0.68, 0.72, 0.78)
                end
                GameTooltip:AddLine(act.isAV and L("左键：地图标记交物资 NPC · 右键：复制声望进度", "Left: pin turn-in NPC · Right: copy rep progress")
                    or L("右键：复制声望进度", "Right: copy rep progress"), 0.65, 0.65, 0.65)
            elseif act and act.kind == "stats" then
                local d = act.d or {}
                local wr = (d.games or 0) > 0 and math.floor((d.wins or 0) * 100 / d.games + 0.5) or 0
                GameTooltip:AddLine(L("今日战场战绩统计", "Today's BG Statistics"), 1, 0.85, 0.35)
                GameTooltip:AddLine(string.format(L("战绩：%d 胜 %d 负（胜率 %d%%）", "Record: %dW-%dL (%d%%)"), d.wins or 0, d.losses or 0, wr), 1, 1, 1)
                GameTooltip:AddLine(string.format(L("荣誉：%d（%d/小时）· 战场声望：+%d", "Honor: %d (%d/hr) · BG Rep: +%d"), d.honor or 0, act.hph or 0, d.rep or 0), 0.85, 0.95, 0.85)
                if d.fastestWin then GameTooltip:AddLine(string.format(L("今日最快胜场：%s", "Fastest win today: %s"), mmss(d.fastestWin)), 0.45, 1, 0.65) end
                if (d.streak or 0) >= 2 then GameTooltip:AddLine(string.format(L("当前连胜：%d 场", "Current streak: %dW"), d.streak), 0.4, 1, 0.5) end
                GameTooltip:AddLine(L("左键：展开 / 收起今日战绩卡片 · 右键：复制今日战绩", "Left: toggle daily card · Right: copy recap"), 0.65, 0.65, 0.65)
            elseif sKind == "av" and M.AV and M.AV.Analyze then
                local ai = M.AV.Analyze()
                if ai then
                    GameTooltip:AddLine(string.format(L("AI 战局分析：%s（%s） · 胜率 %d%%", "AI Analysis: %s (%s) · Win %d%%"), ai.tier, ai.reason, ai.win), ai.r, ai.g, ai.b)
                    GameTooltip:AddLine(ai.tip, 1, 1, 1, true)
                end
                if M.AV.ReportText then
                    local rep = M.AV.ReportText()
                    if rep then GameTooltip:AddLine(rep, 0.78, 0.86, 0.95, true) end
                end
                local full = M.trowFull and M.trowFull[idx]
                if full and full ~= "" and not full:find("^AI") and (not ai or (full ~= ai.tip)) then
                    GameTooltip:AddLine(full, 0.85, 0.85, 0.85, true)
                end
                GameTooltip:AddLine(L("左键：弹出复制框（Ctrl+C 复制，回车粘贴发战场）", "Left-click: open copy box (Ctrl+C -> paste in BG chat)"), 0.65, 0.65, 0.65)
            else
                local full = M.trowFull and M.trowFull[idx]
                if full and full ~= "" then GameTooltip:AddLine(full, 1, 0.92, 0.6, true) end
                GameTooltip:AddLine(L("左键：弹出复制框发战场", "Left-click: open copy box for BG chat"), 0.65, 0.65, 0.65)
            end
            GameTooltip:Show()
        end
        f:SetScript("OnEnter", function() if M.UpdateTimerTip then M.UpdateTimerTip() end end)
        f:SetScript("OnLeave", function() if M._tipOwner == f and GameTooltip then M._tipOwner = nil; GameTooltip:Hide() end end)
        f:SetScript("OnMouseUp", function(self, btn)
            local idx = rowAtCursor(self)
            if not idx then return end
            local act = M.trowAct and M.trowAct[idx]
            if act then
                if act.kind == "target" then
                    if btn == "LeftButton" and M.AV and M.AV.PinCoord then M.AV.PinCoord(act.px, act.py, act.name); return
                    elseif btn == "RightButton" and act.callout then M.SendBG(act.callout); return end
                elseif act.kind == "race" then
                    if btn == "LeftButton" and act.callout then M.SendBG(act.callout); return end
                elseif act.kind == "rep" then
                    if btn == "LeftButton" and act.isAV and M.AV and M.AV.PinTurnInNPC then M.AV.PinTurnInNPC(); return
                    elseif btn == "RightButton" and act.callout then M.SendBG(act.callout); return end
                elseif act.kind == "stats" then
                    if btn == "LeftButton" and M.Util and M.Util.ShowDailyCard then M.Util.ShowDailyCard(); return
                    elseif btn == "RightButton" and act.callout then M.SendBG(act.callout); return end
                end
            end
            if btn == "LeftButton" and M.trowSummary and M.trowSummary[idx] then
                if M.trowSummary[idx] == "av" and M.AV and M.AV.ReportText then
                    local msg = M.AV.ReportText()
                    if msg then M.SendBG(msg); return end
                else
                    local full = M.trowFull and M.trowFull[idx]
                    if full and full ~= "" then M.SendBG(full); return end
                end
            end
            local b = M.trowBase and M.trowBase[idx]
            if not b then return end
            if btn == "RightButton" then
                if M.AV and M.AV.NODES and M.AV.PinCoord then
                    for _, nd in ipairs(M.AV.NODES) do
                        if nd[1] == b.key then M.AV.PinCoord(b.px or nd[6], b.py or nd[7], b.name); return end
                    end
                end
            elseif btn == "LeftButton" then
                local tm = M.BaseTimer and M.BaseTimer(b)
                local cnt = (M.AV and M.AV.forces and M.AV.forces[b.key]) or 0
                local tail = cnt > 0 and string.format(L("（附近我方 %d 人）", " (%d allies)"), cnt) or ""
                local msg = tm and string.format(L("%s 还有 %s%s，注意支援！", "%s %s left%s!"), b.name, mmss(math.max(0, tm.endAt - M.Now())), tail)
                    or string.format(L("%s 请求支援%s！", "%s needs help%s!"), b.name, tail)
                M.SendBG(msg)
            end
        end)
    end
    return f
end
M.Box = box
M.PlaceBox = place

-- ---------- 敌方框体 ----------
M.btns = {}
M.rowName = {}      -- [按钮序号] = 绑定的名字（macrotext 里的那个）
local function enemyTip(self)
    if not GameTooltip then return end
    local name = M.rowName[self.idx]
    local e = name and M.E[name]
    if not e then return end
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:AddLine(name, M.ClassRGB(e.cls))
    if e.dead then GameTooltip:AddLine(L("死亡（最后看到时）", "Dead (last seen)"), 0.6, 0.6, 0.6)
    elseif e.pct then GameTooltip:AddLine(string.format(L("生命 %d%%（%d 秒前看到）", "Health %d%% (seen %d s ago)"), math.floor(e.pct * 100 + 0.5), math.floor(M.Now() - (e.at or 0))), 0.8, 0.8, 0.8)
    else GameTooltip:AddLine(L("血量：没人看到他（姓名板 / 目标 / 队友的目标碰到才读得到）", "Health: unknown until someone sees him (plates / targets)"), 0.6, 0.6, 0.6) end
    if (e.tgt or 0) > 0 then GameTooltip:AddLine(string.format(L("我方 %d 人正选着他", "%d of my team target him"), e.tgt), 1, 0.6, 0.3) end
    if e.healer then GameTooltip:AddLine(L("+ 疑似敌方治疗（计分板治疗量识别）", "+ Likely enemy healer (from scoreboard healing)"), 0.3, 1, 0.45) end
    GameTooltip:AddLine(L("左键 = 选中 · 右键 = 设为焦点", "Left-click = target · Right-click = focus"), 0.6, 0.6, 0.6)
    GameTooltip:Show()
end
local function newRow(i)
    local f = M.boxes.enemy
    local b = CreateFrame("Button", "GIFvPvPEnemyBtn" .. i, f, "SecureActionButtonTemplate")
    b.idx = i
    b:RegisterForClicks("AnyUp", "AnyDown")
    b:SetSize(RW, RH)
    local edge = tex(b, "BACKGROUND", 0, 0, 0, 0.9)
    edge:SetPoint("TOPLEFT", b, "TOPLEFT", -1, 1)
    edge:SetPoint("BOTTOMRIGHT", b, "BOTTOMRIGHT", 1, -1)
    local bg = tex(b, "BORDER", 0.06, 0.06, 0.07, 0.9)
    bg:SetAllPoints(b)
    local hp = CreateFrame("StatusBar", nil, b)
    hp:SetAllPoints(b)
    hp:SetStatusBarTexture(WHITE)
    hp:SetMinMaxValues(0, 1)
    hp:SetValue(1)
    if hp.EnableMouse then hp:EnableMouse(false) end
    local name = fs(hp, "GameFontHighlightSmall")
    name:SetPoint("LEFT", hp, "LEFT", 16, 0)
    name:SetPoint("RIGHT", hp, "RIGHT", -52, 0)
    local info = fs(hp, "GameFontHighlightSmall")
    info:SetPoint("RIGHT", hp, "RIGHT", -3, 0)
    info:SetJustifyH("RIGHT")
    local mark = fs(hp, "GameFontNormalSmall")
    mark:SetPoint("LEFT", hp, "LEFT", 2, 0)
    local flag = hp:CreateTexture(nil, "OVERLAY")
    flag:SetSize(RH + 4, RH + 4)
    flag:SetPoint("RIGHT", b, "LEFT", -1, 0)
    flag:SetAlpha(0)
    b:SetScript("OnEnter", enemyTip)
    b:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
    b.edge, b.bg, b.hp, b.name, b.info, b.mark, b.flag = edge, bg, hp, name, info, mark, flag
    return b
end
local function layoutEnemy(show)
    local f = box("enemy", L("敌方", "Enemies"))
    if not show then f:Hide(); return end
    local list = (M.DisplayList and M.DisplayList()) or M.list or {}
    -- 预建按钮池：本场每边人数（10 / 15 / 40），名单比它多就按名单（封顶 40）
    local pool = math.min(40, math.max(M.Get("enemyNear") and not M.preview and 15 or (M.per or 15), #list))
    for i = #M.btns + 1, pool do M.btns[i] = newRow(i) end
    local n = math.min(#list, 40)
    -- 一列最多 20 行（奥山 40 人 = 两列），免得框体比屏幕还高
    local PER = (M.map == "AV" and n <= 16) and 8 or 20
    local cols = math.max(1, math.ceil(math.max(1, n) / PER))
    for i, b in ipairs(M.btns) do
        local name = list[i]
        if name and i <= n then
            b:SetAttribute("type", "macro")
            b:SetAttribute("macrotext", M.Macro(name))
            b:SetAttribute("type2", "macro")
            b:SetAttribute("macrotext2", M.FocusMacro and M.FocusMacro(name) or ("/focus " .. name))
            M.rowName[i] = name
            b:ClearAllPoints()
            local c, r = math.floor((i - 1) / PER), (i - 1) % PER
            b:SetPoint("TOPLEFT", f, "TOPLEFT", c * (RW + 26), -r * (RH + 2))
            b:Show()
        else
            b:SetAttribute("type", nil)
            b:SetAttribute("macrotext", nil)
            b:SetAttribute("type2", nil)
            b:SetAttribute("macrotext2", nil)
            M.rowName[i] = nil
            b:Hide()
        end
    end
    if not M.foot then
        M.foot = fs(f, "GameFontDisableSmall")
        M.foot:SetPoint("TOPLEFT", f, "BOTTOMLEFT", 0, -2)
        M.foot:SetWidth(RW + 20)
    end
    f:SetSize(cols * (RW + 26) - 26, math.max(1, math.min(n, PER)) * (RH + 2) - 2)
    f:SetScale(M.Get("scale") or 1)
    place("enemy")
    f:Show()
end

-- ---------- 扛旗条 ----------
M.flagRows = {}
M.flagBound = {}   -- [行] = 绑定的持旗人
local function flagTip(self)
    if not GameTooltip then return end
    GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
    local st, who = M.FlagLine(self.side)
    GameTooltip:AddLine(self.ours and L("我方旗", "Our flag") or (self.side == "Neutral" and L("旗子", "Flag") or L("敌方旗", "Enemy flag")), 1, 0.82, 0)
    if st == "carried" and who then
        GameTooltip:AddLine(string.format(L("在 %s 手上 · 点一下选中他", "Carried by %s · click to target"), who), 1, 1, 1)
        if M.flagBound[self.idx] ~= who then GameTooltip:AddLine(L("战斗中换了人：脱战后才能点（敌方框体里金边那一行可以直接点）", "Carrier changed in combat: clickable after combat (the gold row in Enemies works now)"), 1, 0.5, 0.3) end
    end
    GameTooltip:Show()
end
local function newFlagRow(i)
    local f = M.boxes.flag
    local b = CreateFrame("Button", "GIFvPvPFlagBtn" .. i, f, "SecureActionButtonTemplate")
    b.idx, b.side, b.ours = i, false, false
    b:RegisterForClicks("AnyUp", "AnyDown")
    b:SetSize(FW, FH)
    local bg = tex(b, "BACKGROUND", 0.04, 0.04, 0.05, 0.82)
    bg:SetAllPoints(b)
    local edge = tex(b, "BORDER", 1, 0.82, 0, 0)
    edge:SetPoint("BOTTOMLEFT", b, "BOTTOMLEFT", 0, 0)
    edge:SetPoint("BOTTOMRIGHT", b, "BOTTOMRIGHT", 0, 0)
    edge:SetHeight(2)
    local icon = b:CreateTexture(nil, "ARTWORK")
    icon:SetSize(FH + 4, FH + 4)
    icon:SetPoint("LEFT", b, "LEFT", -2, 0)
    local txt = fs(b, "GameFontHighlight")
    txt:SetPoint("LEFT", b, "LEFT", FH + 2, 0)
    txt:SetPoint("RIGHT", b, "RIGHT", -44, 0)
    local tm = fs(b, "GameFontNormal")
    tm:SetPoint("RIGHT", b, "RIGHT", -4, 0)
    tm:SetJustifyH("RIGHT")
    -- 挡板（普通按钮）：战斗中持旗人换了、安全按钮还绑着旧人 → 盖上它，点了只提示，免得选错人
    local blk = CreateFrame("Button", nil, b)
    blk:SetAllPoints(b)
    blk:SetFrameLevel((b.GetFrameLevel and b:GetFrameLevel() or 1) + 5)
    blk:SetScript("OnClick", function() M.Print(L("战斗中持旗人换了：扛旗条脱战后才能点；现在点敌方框体里金边那一行", "Carrier changed in combat: the flag bar works after combat; click the gold row in Enemies now")) end)
    blk:SetScript("OnEnter", function() flagTip(b) end)
    blk:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
    blk:Hide()
    b:SetScript("OnEnter", flagTip)
    b:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
    b.bg, b.edge, b.icon, b.txt, b.tm, b.blk = bg, edge, icon, txt, tm, blk
    return b
end
local FLAG_MAPS = { WSG = true, EOTS = true, TP = true, ["?"] = true }
function M.FlagSides()
    local mine = M.MyFaction()
    if M.map == "EOTS" then return { { "Neutral", false } } end
    return { { mine, true }, { M.FlagOther and M.FlagOther(mine) or ns.PvPBGText.Other(mine), false } }
end
local function layoutFlag(show)
    local f = box("flag", L("旗子", "Flags"))
    if not show then f:Hide(); return end
    local sides = M.FlagSides()
    for i = #M.flagRows + 1, 2 do M.flagRows[i] = newFlagRow(i) end
    for i, b in ipairs(M.flagRows) do
        local s = sides[i]
        if s then
            b.side, b.ours = s[1], s[2]
            local st, who = M.FlagLine(s[1])
            who = st == "carried" and who or nil
            b:SetAttribute("type", "macro")
            b:SetAttribute("macrotext", who and M.Macro(who) or "")
            M.flagBound[i] = who
            b:ClearAllPoints()
            b:SetPoint("TOPLEFT", f, "TOPLEFT", 0, -(i - 1) * (FH + 3))
            b:Show()
        else
            b.side, b.ours = false, false
            M.flagBound[i] = nil
            b:Hide()
        end
    end
    f:SetSize(FW, #sides * (FH + 3) - 3)
    f:SetScale(M.Get("scale") or 1)
    place("flag")
    f:Show()
end

-- ---------- 据点 / 烧塔计时（普通框体，战斗中也能显隐）----------
M.trows = {}
local function layoutTimer(show)
    local f = box("timer", L("据点 / 烧塔", "Bases / towers"))
    M.timerWant = show
    f:SetScale(boxScale("timer"))
    place("timer")
    if not show then f:Hide() end
end
local function trow(i)
    local f = M.boxes.timer
    local r = M.trows[i]
    if r then return r end
    r = {}
    r.bg = tex(f, "BACKGROUND", 0.05, 0.06, 0.08, 0.80)
    r.bg:SetSize(TW, TH)
    r.bar = CreateFrame("StatusBar", nil, f)
    r.bar:SetAllPoints(r.bg)
    r.bar:SetStatusBarTexture(WHITE)
    r.bar:SetMinMaxValues(0, 1)
    r.bar:SetValue(0)
    if r.bar.EnableMouse then r.bar:EnableMouse(false) end
    -- 左侧 3px 状态竖条色标（争夺中亮金、控制为阵营色、摧毁为暗灰）
    r.accent = tex(r.bar, "ARTWORK", 0.35, 0.35, 0.4, 0.8)
    r.accent:SetPoint("TOPLEFT", r.bg, "TOPLEFT", 0, 0)
    r.accent:SetPoint("BOTTOMLEFT", r.bg, "BOTTOMLEFT", 0, 0)
    r.accent:SetWidth(3)
    r.name = fs(r.bar, "GameFontHighlightSmall")
    r.name:SetPoint("LEFT", r.bg, "LEFT", 7, 0)
    r.name:SetPoint("RIGHT", r.bg, "RIGHT", -(TL + TS + TC + 4), 0)
    r.cnt = fs(r.bar, "GameFontHighlightSmall")
    r.cnt:SetPoint("RIGHT", r.bg, "RIGHT", -(TL + TS + 2), 0)
    r.cnt:SetJustifyH("RIGHT")
    r.side = fs(r.bar, "GameFontHighlightSmall")
    r.side:SetPoint("RIGHT", r.bg, "RIGHT", -(TL + 2), 0)
    r.side:SetJustifyH("RIGHT")
    r.left = fs(r.bar, "GameFontHighlightSmall")
    r.left:SetPoint("RIGHT", r.bg, "RIGHT", -4, 0)
    r.left:SetJustifyH("RIGHT")
    M.trows[i] = r
    return r
end
local function showRow(r, v)
    for _, k in ipairs({ "bg", "bar", "accent", "name", "cnt", "side", "left" }) do if v then r[k]:Show() else r[k]:Hide() end end
    if not v then r.bar:SetValue(0) end
end
local function setRowWide(r, mode)
    if r.wide == mode then return end
    r.wide = mode
    r.name:ClearAllPoints()
    r.name:SetPoint("LEFT", r.bg, "LEFT", 7, 0)
    -- mode: "full" = 右侧无字占满整行；true = 仅留右侧时间列；false = 据点全列
    local pad = (mode == "full") and -6 or (mode and -(TL + 6) or -(TL + TS + TC + 4))
    r.name:SetPoint("RIGHT", r.bg, "RIGHT", pad, 0)
end
-- 据点分组标题（普通按钮，战斗中也能点）：左键折叠 / 展开（折起来仍显示争夺中的那几行），右键打开设置
M.ghdr, M.ghy = {}, {}
local drawTimer
local function ghdr(g)
    local h = M.ghdr[g]
    if h then return h end
    local f = M.boxes.timer
    h = CreateFrame("Button", nil, f)
    h:SetSize(TW, GH)
    local bg = tex(h, "BACKGROUND", 0.11, 0.12, 0.16, 0.92)
    bg:SetAllPoints(h)
    local gl = tex(h, "BORDER", 0.95, 0.78, 0.22, 0.28)
    gl:SetPoint("BOTTOMLEFT", h, "BOTTOMLEFT", 0, 0); gl:SetPoint("BOTTOMRIGHT", h, "BOTTOMRIGHT", 0, 0); gl:SetHeight(1)
    local txt = fs(h, "GameFontNormalSmall")
    txt:SetPoint("LEFT", h, "LEFT", 5, 0)
    txt:SetPoint("RIGHT", h, "RIGHT", -5, 0)
    M.ghdr[g], M.ghdrText = h, M.ghdrText or {}
    M.ghdrText[g] = txt
    h:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    h:SetScript("OnClick", function(_, btn)
        if btn == "RightButton" then M.OpenSettings("timer"); return end
        local o = M.Opt()
        o.fold = o.fold or {}
        o.fold[g] = (not o.fold[g]) or nil
        drawTimer()
    end)
    h:SetScript("OnEnter", function(self)
        if not GameTooltip then return end
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:AddLine(L("左键：折叠 / 展开（折起来也显示争夺中的）· 右键：打开设置", "Left: fold / unfold (contested rows stay) · Right: settings"), 0.8, 0.8, 0.8)
        GameTooltip:Show()
    end)
    h:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
    return h
end

-- ---------- 最近战况事件视图（独立可拖动面板，最多 7 条最新事件，左键复制报点）----------
local LW, LH, LOG_MAX = 250, 16, 7
M.lrows = {}
local function lrow(i)
    if M.lrows[i] then return M.lrows[i] end
    local f = box("log", L("最近战况", "Recent Events"))
    local b = CreateFrame("Button", nil, f)
    b:SetSize(LW, LH)
    b:SetPoint("TOPLEFT", f, "TOPLEFT", 0, -(i - 1) * (LH + 1))
    local bg = tex(b, "BACKGROUND", 0.08, 0.09, 0.13, 0.88)
    bg:SetAllPoints(b)
    local hl = tex(b, "HIGHLIGHT", 1, 1, 1, 0.10)
    hl:SetAllPoints(b)
    local acc = tex(b, "ARTWORK", 0.8, 0.8, 0.8, 0.9)
    acc:SetPoint("TOPLEFT", b, "TOPLEFT", 0, 0); acc:SetPoint("BOTTOMLEFT", b, "BOTTOMLEFT", 0, 0); acc:SetWidth(3)
    local txt = fs(b, "GameFontHighlightSmall")
    txt:SetPoint("LEFT", b, "LEFT", 7, 0); txt:SetPoint("RIGHT", b, "RIGHT", -38, 0)
    local tm = fs(b, "GameFontDisableSmall")
    tm:SetJustifyH("RIGHT"); tm:SetPoint("RIGHT", b, "RIGHT", -4, 0); tm:SetWidth(34)
    b.bg, b.acc, b.txt, b.tm = bg, acc, txt, tm
    b:SetScript("OnClick", function(self) if self.evText and M.SendBG then M.SendBG(self.evText) end end)
    b:SetScript("OnEnter", function(self)
        if not (self.evText and GameTooltip) then return end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:AddLine(self.evText, 1, 0.9, 0.4, true)
        GameTooltip:AddLine(L("左键：弹出复制框发战场", "Left-click: open copy box for BG chat"), 0.65, 0.65, 0.65)
        GameTooltip:Show()
    end)
    b:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
    M.lrows[i] = b
    return b
end
local function sideRGB(sd)
    if sd == "Alliance" or sd == "b" then return M.FRGB("Alliance")
    elseif sd == "Horde" or sd == "r" then return M.FRGB("Horde")
    elseif sd == "g" then return 0.35, 0.95, 0.45
    elseif sd == "dead" then return 0.58, 0.58, 0.62
    else return 1, 0.82, 0.25 end
end
local function agoStr(sec)
    sec = math.max(0, math.floor(sec))
    if sec < 5 then return L("刚刚", "now")
    elseif sec < 60 then return sec .. "s"
    else return math.floor(sec / 60) .. "m" end
end
local function drawLog()
    local f = M.boxes.log
    if not (f and M.logWant) then return end
    local evs = M.events or {}
    local n = math.min(#evs, LOG_MAX)
    local t = M.Now()
    if n == 0 then
        local r = lrow(1)
        r.evText = nil
        r.acc:SetVertexColor(0.45, 0.5, 0.6, 0.6)
        r.txt:SetText(L("暂无新战况事件…", "Waiting for BG events..."))
        r.txt:SetTextColor(0.58, 0.62, 0.68)
        r.tm:SetText("")
        r:Show()
        for j = 2, #M.lrows do M.lrows[j]:Hide() end
        f:SetSize(LW, LH)
        f:Show()
        return
    end
    for i = 1, n do
        local e = evs[i]
        local r = lrow(i)
        local cr, cg, cb = sideRGB(e.side)
        r.evText = e.text
        r.acc:SetVertexColor(cr, cg, cb, 0.92)
        r.txt:SetText(e.text)
        r.txt:SetTextColor(cr, cg, cb)
        r.tm:SetText(agoStr(t - (e.at or t)))
        r:Show()
    end
    for j = n + 1, #M.lrows do M.lrows[j]:Hide() end
    f:SetSize(LW, n * (LH + 1) - 1)
    f:Show()
end
local function layoutLog(show)
    M.logWant = show and true or false
    local f = M.boxes.log
    if not show then if f then f:Hide() end; return end
    f = box("log", L("最近战况", "Recent Events"))
    place("log")
    drawLog()
end

function M.HideNonSecure()
    for _, k in ipairs({ "timer", "log", "callout", "avmap", "flag" }) do
        local f = M.boxes and M.boxes[k]
        if f and f.Hide then pcall(f.Hide, f) end
    end
end

function M.Layout()
    local on = (M.active or M.preview) and M.Get("on")
    layoutEnemy(on and M.Get("enemy"))
    layoutFlag(on and M.Get("flag") and (M.preview or FLAG_MAPS[M.map or "?"]) or false)
    layoutTimer(on and M.Get("timer") or false)
    layoutLog(on and M.Get("eventLog") or false)
    if M.Util and M.Util.LayoutCallout then M.Util.LayoutCallout(on and M.Get("callout") or false) end
    if M.AV and M.AV.LayoutMap then M.AV.LayoutMap(on and M.map == "AV" and M.Get("avMap") or false) end
    if M.AV and M.AV.LayoutInsignia then M.AV.LayoutInsignia(on and M.map == "AV" and M.Get("av") and M.Get("avInsignia") or false) end
    M.Draw()
end

-- ---------- 每 0.2 秒（战斗中也跑：只改文字 / 颜色 / 值 / 透明度）----------
local function drawEnemy()
    local f = M.boxes.enemy
    if not (f and f:IsShown()) then return end
    local t = M.Now()
    local tgt, foc = M.previewTarget or M.TargetName(), M.FocusName()
    local mine = M.MyFaction()
    local carrier = (M.flags[mine] and M.flags[mine].st == "carried") and M.flags[mine].who or nil
    local nE, bound = 0, {}
    for i, b in ipairs(M.btns) do
        local name = M.rowName[i]
        if name then
            bound[name] = true
            local e = M.E[name]
            if not e then
                -- 战斗中离开了战场：变灰，脱战重排
                b:SetAlpha(0.35)
                b.name:SetText(name)
                b.name:SetTextColor(0.5, 0.5, 0.5)
                b.info:SetText(L("离开", "left"))
                b.mark:SetText("")
                b.flag:SetAlpha(0)
                b.edge:SetVertexColor(0, 0, 0, 0.9)
            else
                local r, g, bl = M.ClassRGB(e.cls)
                b.name:SetText(name)
                b.name:SetTextColor(r, g, bl)
                local stale = not e.at or (t - e.at) > 15
                b.hp:SetStatusBarColor(r * 0.35, g * 0.35, bl * 0.35, 0.95)
                if e.dead then
                    b.hp:SetValue(0)
                    local ago = e.deadAt and (t - e.deadAt) or 99
                    b.info:SetText(ago < 60 and string.format(L("亡 %d", "dead %d"), ago) or L("亡", "dead"))
                    b.info:SetTextColor(0.6, 0.6, 0.6)
                    b:SetAlpha(0.55)
                elseif e.pct then
                    b.hp:SetMinMaxValues(0, 1)
                    b.hp:SetValue(e.pct)
                    b.info:SetText(stale and "?" or string.format("%d%%", math.floor(e.pct * 100 + 0.5)))
                    if e.pct < 0.3 then b.info:SetTextColor(1, 0.3, 0.25) else b.info:SetTextColor(0.9, 0.9, 0.9) end
                    b:SetAlpha(stale and 0.6 or 1)
                elseif e.raw ~= nil and e.rawMax ~= nil then
                    -- 保密值：不比较、不算百分比，原样交给血条
                    pcall(b.hp.SetMinMaxValues, b.hp, 0, e.rawMax)
                    pcall(b.hp.SetValue, b.hp, e.raw)
                    b.info:SetText(stale and "?" or "")
                    b:SetAlpha(stale and 0.6 or 1)
                else
                    b.hp:SetMinMaxValues(0, 1)
                    b.hp:SetValue(1)
                    b.info:SetText("?")
                    b.info:SetTextColor(0.6, 0.6, 0.6)
                    b:SetAlpha(0.75)
                end
                local m = ""
                if e.healer then m = "|cff44ff66+|r" end
                if name == tgt then m = m .. "|cffffffff>|r" end
                if name == foc then m = m .. "|cff66ccffF|r" end
                b.mark:SetText(m)
                if M.Get("enemyTgt") and (e.tgt or 0) > 0 then
                    b.info:SetText(string.format("|cffff9944x%d|r ", e.tgt) .. (b.info:GetText() or ""))
                end
                local isC = carrier and name == carrier
                b.flag:SetTexture(FLAG_TEX[mine])
                b.flag:SetAlpha(isC and 1 or 0)
                if isC then b.edge:SetVertexColor(1, 0.82, 0, 1)
                elseif name == tgt then b.edge:SetVertexColor(1, 1, 1, 0.9)
                elseif name == foc then b.edge:SetVertexColor(0.4, 0.8, 1, 0.9)
                else b.edge:SetVertexColor(0, 0, 0, 0.9) end
            end
        end
    end
    for name in pairs(M.E) do if not bound[name] then nE = nE + 1 end end
    local nShown = 0
    for i in pairs(M.rowName) do if M.rowName[i] then nShown = nShown + 1 end end
    local nTotal = 0
    for _ in pairs(M.E) do nTotal = nTotal + 1 end
    if M.Get("enemyNear") and not M.preview then
        f.headText:SetText(string.format(L("敌方 活跃%d / 共%d", "Near %d / %d"), nShown, nTotal))
    else
        f.headText:SetText(string.format(L("敌方 %d 人", "Enemies %d"), nTotal))
    end
    if M.foot then
        if nE > 0 and not M.Get("enemyNear") then M.foot:SetText(string.format(L("战斗中新来 %d 人：脱战后加入名单", "%d new enemies: added after combat"), nE))
        elseif nShown == 0 then M.foot:SetText(M.Get("enemyNear") and L("附近暂无活跃敌人（脱战自动刷新）", "No nearby enemies yet") or L("等计分板……（按 H 或开局后自动读）", "Waiting for the scoreboard..."))
        else M.foot:SetText("") end
    end
    M.queued = nE
end
local function drawFlag()
    local f = M.boxes.flag
    if not (f and f:IsShown()) then return end
    local t = M.Now()
    local mismatch = false
    for i, b in ipairs(M.flagRows) do
        if b.side then
            local st, who, at = M.FlagLine(b.side)
            b.icon:SetTexture(FLAG_TEX[b.side] or FLAG_TEX.Neutral)
            local label = b.ours and L("我方旗", "Our flag") or (b.side == "Neutral" and L("旗子", "Flag") or L("敌方旗", "Enemy flag"))
            if st == "carried" and who then
                -- 12-16 持旗人名字按他的阵营上色（联盟蓝 / 部落红）；若读到血量顺带显示百分比
                local mine = M.MyFaction()
                local cf = (b.ours or M.E[who]) and ns.PvPBGText.Other(mine) or mine
                local ce = M.E[who]
                local hpt = (ce and ce.pct and ce.at and (t - ce.at) <= 15) and string.format(" %d%%", math.floor(ce.pct * 100 + 0.5)) or ""
                b.txt:SetText(string.format(L("%s：%s%s|r%s", "%s: %s%s|r%s"), label, M.FHex(cf), who, hpt))
                b.tm:SetText(mmss(t - (at or t)))
                b.edge:SetVertexColor(1, 0.82, 0, b.ours and 1 or 0.5)
                b.txt:SetTextColor(0.85, 0.85, 0.85)
            elseif st == "dropped" then
                b.txt:SetText(string.format(L("%s：掉在地上", "%s: dropped"), label))
                b.tm:SetText(mmss(t - (at or t)))
                b.edge:SetVertexColor(1, 0.82, 0, 0.3)
                b.txt:SetTextColor(1, 0.85, 0.3)
            else
                local resp = M.flagRespawnAt and (M.flagRespawnAt - t) or 0
                if resp > 0 then
                    b.txt:SetText(string.format(L("%s：重刷中", "%s: respawning"), label))
                    b.tm:SetText(mmss(resp))
                    b.txt:SetTextColor(1, 0.85, 0.35)
                else
                    b.txt:SetText(string.format(L("%s：在基地", "%s: at base"), label))
                    b.tm:SetText("")
                    b.txt:SetTextColor(0.75, 0.75, 0.75)
                end
                b.edge:SetVertexColor(1, 0.82, 0, 0)
            end
            local cur = (st == "carried") and who or nil
            local stale = cur ~= M.flagBound[i]
            if stale then mismatch = true end
            if stale and cur then b.blk:Show(); b.tm:SetText(b.tm:GetText() .. L(" 脱战可点", " (after combat)")) else b.blk:Hide() end
        end
    end
    if mismatch and not combat() then M.Apply() end
end
-- 倒计时文字 + 进度条：剩 ≤30 秒加「!」，≤10 秒「!!」+ 闪烁；POI 跳变起表加「~」
local function timeText(r, left, t, tm, cr, cg, cb)
    local pre = (tm and tm.est) and "~" or ""
    if left <= 0 then r.left:SetText(L("完成", "done")); r.left:SetAlpha(0.6)
    elseif left <= 10 then
        r.left:SetText("!!" .. pre .. mmss(left))
        r.left:SetAlpha(0.35 + 0.65 * math.abs(math.sin(t * 4)))
    elseif left <= 30 then r.left:SetText("!" .. pre .. mmss(left))
    else r.left:SetText(pre .. mmss(left)) end
    if tm and tm.secs and tm.secs > 0 and left > 0 then
        r.bar:SetMinMaxValues(0, tm.secs)
        r.bar:SetValue(math.min(tm.secs, left))
        r.bar:SetStatusBarColor(cr or 0.8, cg or 0.8, cb or 0.8, left <= 30 and 0.42 or 0.28)
    else
        r.bar:SetValue(0)
    end
end
local function paint(r, cr, cg, cb, a)
    r.name:SetTextColor(cr, cg, cb); r.side:SetTextColor(cr, cg, cb); r.left:SetTextColor(cr, cg, cb)
    r.name:SetAlpha(a or 1); r.side:SetAlpha(a or 1); r.left:SetAlpha(a or 1)
    r.bar:SetValue(0)
end
-- 一行据点（12-18 视觉层级升级）：争夺中 = 100%高对比 + 亮金脉冲左条 + 阵营进度条；平稳控制 = 柔和阵营色退居二线 + 阵营左条；独立绿色兵力徽章 ×N
local DEAD = { 0.45, 0.45, 0.45 }
local function drawBase(r, b, tm, t)
    setRowWide(r, false)
    r.name:SetText(b.name)
    local cnt = (M.AV and M.AV.forces and M.AV.forces[b.key]) or 0
    if cnt > 0 then
        r.cnt:SetText("×" .. cnt)
        r.cnt:SetTextColor(0.38, 0.96, 0.52)
        r.cnt:SetAlpha(1)
    else
        r.cnt:SetText("")
    end
    local st = b.st
    local guess = b.src == "guess"
    if st == "A" or st == "H" then
        local f = st == "A" and "Alliance" or "Horde"
        local cr, cg, cb = M.FRGB(f)
        paint(r, cr, cg, cb, guess and 0.48 or 0.78)
        r.bg:SetVertexColor(0.05, 0.06, 0.08, 0.76)
        r.accent:SetVertexColor(cr, cg, cb, guess and 0.35 or 0.72)
        r.side:SetText(M.FName(f) .. (guess and "?" or ""))
        r.left:SetText("")
    elseif st == "Acap" or st == "Hcap" then
        local f = st == "Acap" and "Alliance" or "Horde"
        local cr, cg, cb = M.FRGB(f)
        paint(r, cr, cg, cb, 1)
        r.bg:SetVertexColor(cr * 0.16, cg * 0.16, cb * 0.16, 0.92)
        r.accent:SetVertexColor(1, 0.85, 0.18, 0.65 + 0.35 * math.abs(math.sin(t * 3.5)))
        r.side:SetText(string.format(L("%s在点", "%s cap"), M.FName(f)))
        if tm then timeText(r, tm.endAt - t, t, tm, cr, cg, cb) else r.left:SetText(L("争夺中", "contested")) end
    elseif st == "dead" then
        paint(r, DEAD[1], DEAD[2], DEAD[3], 0.7)
        r.bg:SetVertexColor(0.04, 0.04, 0.05, 0.68)
        r.accent:SetVertexColor(0.32, 0.32, 0.35, 0.55)
        r.side:SetText(L("已摧毁", "destroyed"))
        r.left:SetText("")
    else
        local cr, cg, cb = M.FRGB(nil)
        paint(r, cr, cg, cb, guess and 0.48 or 0.72)
        r.bg:SetVertexColor(0.05, 0.06, 0.08, 0.72)
        r.accent:SetVertexColor(0.48, 0.50, 0.54, 0.5)
        r.side:SetText((b.grp == "mine" and L("怪物", "mobs") or L("中立", "neutral")) .. (guess and "?" or ""))
        r.left:SetText("")
    end
end
-- 没对上据点表的倒计时（老样子一行）
local function drawLoose(r, tm, t)
    setRowWide(r, false)
    local cr, cg, cb = M.FRGB(tm.by)
    r.name:SetText(tm.place)
    r.cnt:SetText("")
    paint(r, cr, cg, cb, 1)
    r.bg:SetVertexColor(cr * 0.16, cg * 0.16, cb * 0.16, 0.92)
    r.accent:SetVertexColor(1, 0.85, 0.18, 0.95)
    r.side:SetText(M.FName(tm.by))
    timeText(r, tm.endAt - t, t, tm, cr, cg, cb)
end
local function groupTitle(g, cnt, folded)
    local n = M.GNAME[g]
    local parts = {}
    if cnt.A > 0 then parts[#parts + 1] = M.FHex("Alliance") .. string.format(L("联%d", "A%d"), cnt.A) .. "|r" end
    if cnt.H > 0 then parts[#parts + 1] = M.FHex("Horde") .. string.format(L("部%d", "H%d"), cnt.H) .. "|r" end
    if cnt.cap > 0 then parts[#parts + 1] = "|cffffd100" .. string.format(L("争夺%d", "cap %d"), cnt.cap) .. "|r" end
    if cnt.dead > 0 then parts[#parts + 1] = "|cff8c8c8c" .. string.format(L("毁%d", "lost %d"), cnt.dead) .. "|r" end
    return (folded and "+ " or "- ") .. L(n and n[1] or g, n and n[2] or g) .. "  " .. table.concat(parts, " ")
end
drawTimer = function()
    local f = M.boxes.timer
    if not f or not M.timerWant then return end
    local list, t = M.TimerList()
    local y, i = 0, 0
    M.trowBase, M.trowSummary, M.trowFull, M.trowAct = {}, {}, {}, {}
    if f.bHot then
        local hotOn = M.Get("timerHot")
        f.bHot.bg:SetVertexColor(hotOn and 0.72 or 0.14, hotOn and 0.52 or 0.16, hotOn and 0.08 or 0.22, 0.9)
        f.bHot.t:SetTextColor(hotOn and 1 or 0.75, hotOn and 0.95 or 0.78, hotOn and 0.45 or 0.85)
    end
    if f.bMap then
        local mapOn = M.Get("avMap") and M.map == "AV"
        f.bMap.bg:SetVertexColor(mapOn and 0.12 or 0.14, mapOn and 0.48 or 0.16, mapOn and 0.34 or 0.22, 0.9)
        f.bMap.t:SetTextColor(mapOn and 0.45 or 0.75, mapOn and 1 or 0.78, mapOn and 0.65 or 0.85)
    end
    if f.bLog then
        local logOn = M.Get("eventLog")
        f.bLog.bg:SetVertexColor(logOn and 0.18 or 0.14, logOn and 0.40 or 0.16, logOn and 0.68 or 0.22, 0.9)
        f.bLog.t:SetTextColor(logOn and 0.60 or 0.75, logOn and 0.88 or 0.78, logOn and 1 or 0.85)
    end
    local function line()
        i = i + 1
        local r = trow(i)
        showRow(r, true)
        if r.y ~= y then r.y = y; r.bg:ClearAllPoints(); r.bg:SetPoint("TOPLEFT", f, "TOPLEFT", 0, -y) end
        y = y + TH + 1
        return r
    end
    local lines = {}
    local st = M.StartLine()
    if st then lines[#lines + 1] = st end
    if M.Util and M.Util.ABLine then local ab = M.Util.ABLine(); if ab then lines[#lines + 1] = ab end end
    if M.AV and M.AV.HeaderLines then for _, ln in ipairs(M.AV.HeaderLines()) do lines[#lines + 1] = ln end end
    if M.AV and M.AV.Lines then for _, ln in ipairs(M.AV.Lines()) do lines[#lines + 1] = ln end end
    if M.Util and M.Util.StatsLines then local sl = M.Util.StatsLines(); if sl then for _, ln in ipairs(sl) do lines[#lines + 1] = ln end end end
    for _, ln in ipairs(lines) do
        local r = line()
        M.trowSummary[i] = (M.map == "AV") and "av" or "bg"
        M.trowAct[i] = ln[7]
        local lt, rt = ln[1] or "", ln[2] or ""
        M.trowFull[i] = rt ~= "" and (lt .. "  " .. rt) or lt
        setRowWide(r, rt == "" and "full" or true)
        if type(ln[6]) == "number" then
            r.bar:SetMinMaxValues(0, 1)
            r.bar:SetValue(math.max(0, math.min(1, ln[6])))
            r.bar:SetStatusBarColor(ln[3] or 0.3, ln[4] or 0.9, ln[5] or 0.4, 0.26)
        else
            r.bar:SetValue(0)
        end
        r.bg:SetVertexColor(0.08, 0.09, 0.13, 0.90)
        r.accent:SetVertexColor(ln[3] or 1, ln[4] or 0.82, ln[5] or 0.2, 0.88)
        r.name:SetText(ln[1] or "")
        r.name:SetTextColor(ln[3] or 1, ln[4] or 0.82, ln[5] or 0)
        r.name:SetAlpha(1); r.side:SetAlpha(1)
        r.cnt:SetText("")
        r.side:SetText("")
        r.left:SetText(ln[2] or "")
        r.left:SetTextColor(ln[3] or 0.9, ln[4] or 0.9, ln[5] or 0.9)
        r.left:SetAlpha(1)
    end
    -- 12-16 据点全状态：墓地 / 联盟塔 / 部落塔 / 矿洞（阿拉希 = 据点）分组
    local used, shownT = {}, {}
    local groups = M.BaseGroups and M.BaseGroups()
    if groups then
        local fold = M.Opt().fold or {}
        for _, G in ipairs(groups) do
            local h = ghdr(G.grp)
            used[G.grp] = true
            if M.ghy[G.grp] ~= y then M.ghy[G.grp] = y; h:ClearAllPoints(); h:SetPoint("TOPLEFT", f, "TOPLEFT", 0, -y) end
            h:Show()
            M.ghdrText[G.grp]:SetText(groupTitle(G.grp, G.cnt, fold[G.grp]))
            y = y + GH + 1
            for _, b in ipairs(G.rows) do
                local tm = M.BaseTimer(b)
                if tm then shownT[tm] = true end
                if not fold[G.grp] or b.st == "Acap" or b.st == "Hcap" then
                    local r = line()
                    M.trowBase[i] = b
                    drawBase(r, b, tm, t)
                end
            end
        end
    end
    for g, h in pairs(M.ghdr) do if not used[g] then h:Hide(); M.ghy[g] = nil end end
    for _, tm in ipairs(list) do if not shownT[tm] then drawLoose(line(), tm, t) end end
    for j = i + 1, #M.trows do showRow(M.trows[j], false) end
    if y == 0 then f:Hide()
    else
        f:SetSize(TW, y - 1)
        f:Show()
    end
end
M.DrawTimer = function() return drawTimer() end
function M.Draw()
    drawEnemy()
    drawFlag()
    drawTimer()
    drawLog()
    if M.UpdateTimerTip then M.UpdateTimerTip() end
    if M.AV and M.AV.DrawMap then M.AV.DrawMap() end
    if M.AV and M.AV.DrawInsignia then M.AV.DrawInsignia() end
    if M.pending and not combat() then M.Apply() end
end
