-- 12-18 战场助手通用实战套件（排场防误点守护 / 墓地30秒复活波与智能释放 / 纯手动一键报点微条 / 阿拉希资源胜负预测 / 荣誉与声望效率 + 战后总结卡）
--   ⛔ 只在战场或排场确认时加载（登录 0 KB 增量）
--   ⛔ 绝不自动发言：一键报点严格只由玩家手动点击按钮触发，且绝不带任何插件名前缀
--   ⛔ 绝不读战斗日志；绝不写暴雪框体字段（排场守护为独立浮条，零污染）
local _, ns = ...; ns = _G.GearInsightForever or ns
local M = ns.PvPBG
if not M or M.Util then return end
local U = {}
M.Util = U
local T = ns.PvPBGText
local L = M.L
local WHITE = "Interface\\Buttons\\WHITE8X8"

local function G(n) return _G[n] end
local function secret(v) return M.Secret and M.Secret(v) end
local function num(v) return type(v) == "number" and not secret(v) end
local now, combat = M.Now, M.Combat

local function fs(parent, tmpl)
    local s = parent:CreateFontString(nil, "OVERLAY", tmpl or "GameFontHighlightSmall")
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
    return M.MMSS and M.MMSS(s) or string.format("%d:%02d", math.floor(math.max(0, s) / 60), math.floor(math.max(0, s)) % 60)
end

local function mkBar(name, w, h, y, strata, b1, b2, b3, b4, s1, s2, s3, s4, a1, a2, a3, mx, val)
    local f = CreateFrame("Frame", name, UIParent)
    f:SetSize(w, h); f:SetPoint("TOP", UIParent, "TOP", 0, y); f:SetFrameStrata(strata)
    local bdr = tex(f, "BACKGROUND", b1, b2, b3, b4); bdr:SetAllPoints(f)
    local bg = tex(f, "BORDER", 0.05, 0.06, 0.09, 0.94); bg:SetPoint("TOPLEFT", 1, -1); bg:SetPoint("BOTTOMRIGHT", -1, 1)
    local bar = CreateFrame("StatusBar", nil, f)
    bar:SetPoint("TOPLEFT", 4, -1); bar:SetPoint("BOTTOMRIGHT", -1, 1)
    bar:SetStatusBarTexture(WHITE); bar:SetStatusBarColor(s1, s2, s3, s4); bar:SetMinMaxValues(0, mx); bar:SetValue(val)
    local acc = tex(f, "ARTWORK", a1, a2, a3, 0.95); acc:SetPoint("TOPLEFT", 1, -1); acc:SetPoint("BOTTOMLEFT", 1, 1); acc:SetWidth(3)
    local txt = fs(bar, "GameFontNormal"); txt:SetPoint("TOPLEFT", 8, -6); txt:SetPoint("TOPRIGHT", -8, -6); txt:SetHeight(16)
    local sub = fs(bar); sub:SetPoint("BOTTOMLEFT", 8, 5); sub:SetPoint("BOTTOMRIGHT", -8, 5); sub:SetHeight(14)
    f:Hide(); f.bar, f.txt, f.sub, f.bdr, f.acc = bar, txt, sub, bdr, acc
    return f
end

-- ---------- 1. 排场守护器（SafeQueue 独立浮条：精确倒计时 + 防误退提醒，不碰暴雪框体）----------
U.queuePlayed = {}
local function ensureQueueBar()
    if U.qbar then return U.qbar end
    local f = mkBar("GIFvPvP_queue", 316, 46, -78, "DIALOG", 0.95, 0.78, 0.22, 0.85, 0.14, 0.56, 0.28, 0.36, 0.25, 0.88, 0.42, 80, 80)
    f:SetMovable(true); f:EnableMouse(true); f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", f.StartMoving); f:SetScript("OnDragStop", f.StopMovingOrSizing)
    f.sub:SetText(L("防误点「离开队列」，请直接点「进入」", "Avoid Leave Queue by mistake - click Enter"))
    f.sub:SetTextColor(0.95, 0.84, 0.45)
    U.qbar = f
    return f
end
local qtick
function U.CheckQueue()
    if not M.Get("safeQueue") then
        if U.qbar then U.qbar:Hide() end
        if qtick then qtick:SetScript("OnUpdate", nil) end
        return false
    end
    local gbs = G("GetBattlefieldStatus")
    local gexp = G("GetBattlefieldPortExpiration")
    local maxQ = (G("GetMaxBattlefieldID") and select(2, pcall(G("GetMaxBattlefieldID")))) or 3
    if not num(maxQ) then maxQ = 3 end
    local found, mapName, left
    if gbs then
        for i = 1, maxQ do
            local ok, st, m = pcall(gbs, i)
            if ok and st == "confirm" then
                found = i
                mapName = (type(m) == "string" and not secret(m) and m ~= "") and m or L("战场", "Battleground")
                if gexp then
                    local ok2, sec = pcall(gexp, i)
                    if ok2 and num(sec) then left = sec end
                end
                break
            else
                U.queuePlayed[i] = nil
            end
        end
    end
    if found then
        local f = ensureQueueBar()
        local urgent = left and left <= 20
        local tcol = urgent and "|cffff5555" or "|cff55ee77"
        f.txt:SetText(string.format(L("战场就绪：%s   %s剩余 %s|r", "BG Ready: %s   %s%s left|r"), mapName, tcol, left and mmss(left) or "?"))
        if left then
            local mx = math.max(80, left)
            f.bar:SetMinMaxValues(0, mx)
            f.bar:SetValue(math.max(0, left))
            if urgent then
                f.bar:SetStatusBarColor(0.85, 0.22, 0.2, 0.48)
                if f.bdr then f.bdr:SetVertexColor(1, 0.32, 0.28, 0.9) end
                if f.acc then f.acc:SetVertexColor(1, 0.32, 0.28, 0.95) end
            else
                f.bar:SetStatusBarColor(0.14, 0.56, 0.28, 0.36)
                if f.bdr then f.bdr:SetVertexColor(0.95, 0.78, 0.22, 0.85) end
                if f.acc then f.acc:SetVertexColor(0.25, 0.88, 0.42, 0.95) end
            end
        end
        f:Show()
        if not U.queuePlayed[found] then
            U.queuePlayed[found] = true
            if M.Get("queueSound") then M.Sound() end
        end
        qtick = qtick or CreateFrame("Frame")
        if not qtick:GetScript("OnUpdate") then
            local a = 0
            qtick:SetScript("OnUpdate", function(_, el) a = a + (el or 0); if a >= 0.25 then a = 0; pcall(U.CheckQueue) end end)
        end
        return true
    else
        if U.qbar then U.qbar:Hide() end
        if qtick then qtick:SetScript("OnUpdate", nil) end
        return false
    end
end

-- ---------- 2. 墓地 30 秒复活波倒计时 + 智能自动释放灵魂 ----------
local function hasSelfRes()
    if C_DeathInfo and C_DeathInfo.GetSelfResurrectOptions then
        local ok, opts = pcall(C_DeathInfo.GetSelfResurrectOptions)
        if ok and type(opts) == "table" and #opts > 0 then return true end
    end
    local hs = G("HasSoulstone")
    if hs then
        local ok, v = pcall(hs)
        if ok and v and not secret(v) then return true end
    end
    return false
end
U.HasSelfRes = hasSelfRes

local function ensureResBar()
    if U.rbar then return U.rbar end
    local f = mkBar("GIFvPvP_res", 284, 44, -155, "MEDIUM", 0.35, 0.6, 1, 0.7, 0.32, 0.55, 0.95, 0.38, 0.35, 0.65, 1, 30, 0)
    f.sub:SetTextColor(1, 0.82, 0.28)
    U.rbar = f
    return f
end

function U.OnPlayerDead()
    if not M.active then return end
    U.deadAt = now()
    U.TickRes()
    if M.Get("autoRelease") then
        local c = C_Timer and C_Timer.After
        local fn = function()
            if not M.active then return end
            local okd, dead = pcall(UnitIsDead, "player")
            local okg, ghost = pcall(UnitIsGhost, "player")
            if not (okd and dead and not (okg and ghost)) then return end
            if hasSelfRes() then
                M.Print(L("检测到可用灵魂石/复生，已跳过自动释放灵魂", "Self-res available; skipped auto-release"))
                return
            end
            local rm = G("RepopMe")
            if rm then pcall(rm) end
        end
        if c then c(0.6, fn) else fn() end
    end
end

function U.TickRes()
    if not M.active or not M.Get("resTimer") then
        if U.rbar then U.rbar:Hide() end
        return
    end
    local okd, dead = pcall(UnitIsDeadOrGhost, "player")
    if not (okd and dead and not secret(dead)) then
        U.resWarn = nil
        if U.rbar then U.rbar:Hide() end
        return
    end
    local f = ensureResBar()
    local gsh = G("GetAreaSpiritHealerTime")
    local sec = 0
    if gsh then
        local ok, v = pcall(gsh)
        if ok and num(v) and v > 0 then sec = v end
    end
    local okg, ghost = pcall(UnitIsGhost, "player")
    if sec > 0 then
        f.bar:SetMinMaxValues(0, math.max(30, sec))
        f.bar:SetValue(sec)
        f.txt:SetText(string.format(L("墓地复活波：%s", "Graveyard wave: %s"), mmss(sec)))
        if sec <= 5 then f.bar:SetStatusBarColor(0.25, 0.8, 0.35, 0.65) else f.bar:SetStatusBarColor(0.35, 0.55, 0.95, 0.45) end
    elseif okg and ghost then
        f.bar:SetValue(0)
        f.txt:SetText(L("等待墓地灵魂医者复活…", "Waiting for Spirit Guide..."))
    else
        f.bar:SetValue(0)
        f.txt:SetText(L("已阵亡 · 释放灵魂以赶上复活波", "Dead · Release spirit for the next wave"))
    end
    -- 检查当前所在墓地是否正被敌方争夺
    local warn = ""
    local sz = U.SubZone()
    if sz ~= "" then
        local bk = M.BaseKey and M.BaseKey(sz)
        local b = bk and M.bases and M.bases[bk]
        local mine = M.MyFaction()
        local enemyCap = mine == "Alliance" and "Hcap" or "Acap"
        if b and b.grp == "gy" and b.st == enemyCap then
            warn = string.format(L("⚠ %s 争夺中，可能被推回后方墓地", "⚠ %s contested - may push back"), b.name)
        end
    end
    f.sub:SetText(warn)
    if warn == "" then
        f:SetHeight(28)
        f.txt:ClearAllPoints(); f.txt:SetPoint("LEFT", f.bar, "LEFT", 8, 0); f.txt:SetPoint("RIGHT", f.bar, "RIGHT", -8, 0)
        f.sub:Hide()
    else
        f:SetHeight(44)
        f.txt:ClearAllPoints(); f.txt:SetPoint("TOPLEFT", f.bar, "TOPLEFT", 8, -6); f.txt:SetPoint("TOPRIGHT", f.bar, "TOPRIGHT", -8, -6)
        f.sub:Show()
    end
    f:Show()
end

-- ---------- 3. 纯手动一键战术报点微条（绝不自动发言，绝不带插件名）----------
local BG_WHOLE = "|奥特兰克山谷|奧特蘭克山谷|Alterac Valley|阿拉希盆地|Arathi Basin|战歌峡谷|戰歌峽谷|Warsong Gulch|"
function U.SubZone()
    local g = G("GetSubZoneText")
    if g then
        local ok, s = pcall(g)
        if ok and type(s) == "string" and not secret(s) and s ~= "" then return s end
    end
    local gm = G("GetMinimapZoneText")
    if gm then
        local ok, s = pcall(gm)
        if ok and type(s) == "string" and not secret(s) and s ~= "" then return s end
    end
    return ""
end

-- 仅由玩家主动点击按钮调用，统一走 M.SendBG（常规包带 [Gearinsight战场] 前缀，DD 包自动去前缀）
function U.ManualSend(text)
    local ok = M.SendBG and M.SendBG(text) or false
    U.lastManual = M.lastManual
    return ok
end

function U.CurrentPlace()
    local g = G("GetSubZoneText")
    if g then
        local ok, s = pcall(g)
        if ok and type(s) == "string" and not secret(s) and s ~= "" and not BG_WHOLE:find("|" .. s .. "|", 1, true) then return s end
    end
    if M.AV and M.AV.NearestBase then
        local nb = M.AV.NearestBase()
        if nb and nb.name then return nb.name end
    end
    local sz = U.SubZone()
    if sz ~= "" then return sz end
    return L("我当前位置", "my position")
end

-- 敌方阵营名（我方联盟 → 部落，我方部落 → 联盟；未知 → 敌方）
local function enemyFactionName()
    local mine = M.MyFaction and M.MyFaction()
    local ef = mine and T and T.Other and T.Other(mine)
    if ef and M.FName then return M.FName(ef) end
    return L("敌方", "enemy")
end
-- 当前选中 / 鼠标指向的敌方玩家职业（12.0 保密值安全；无敌方玩家目标返回 nil）
local function enemyTargetClass()
    local up, ue, uc = G("UnitIsPlayer"), G("UnitIsEnemy"), G("UnitClass")
    if not (up and ue and uc) then return nil end
    for _, u in ipairs({ "target", "mouseover" }) do
        local okP, isP = pcall(up, u)
        local okE, isE = pcall(ue, "player", u)
        if okP and not secret(isP) and isP and okE and not secret(isE) and isE then
            local okC, loc, tok = pcall(uc, u)
            if okC then
                local cn = not secret(tok) and type(tok) == "string" and ns.Data and ns.Data.classCn and ns.Data.classCn[tok:sub(1, 1) .. tok:sub(2):lower()]
                if cn then
                    return L(cn, (not secret(loc) and type(loc) == "string" and loc ~= "") and loc or tok)
                elseif not secret(loc) and type(loc) == "string" and loc ~= "" then
                    return loc
                end
            end
        end
    end
    return nil
end

function U.CalloutText(kind, place)
    local p = (type(place) == "string" and place ~= "") and place or U.CurrentPlace()
    local ef = enemyFactionName()
    local cls = (kind == "inc1" or kind == "inc2" or kind == "inc3" or kind == "home") and enemyTargetClass() or nil
    if kind == "efc" or kind == "escort" or kind == "gy" or kind == "tun" or kind == "ramp" then
        local mine = M.MyFaction and M.MyFaction()
        local side = (kind == "escort") and (mine and T and T.Other and T.Other(mine)) or mine
        local st, who
        if side and M.FlagLine then st, who = M.FlagLine(side) end
        local tag = (st == "carried" and type(who) == "string" and who ~= "") and ("【" .. who .. "】") or ""
        if kind == "efc" then return string.format(L("敌方持旗手%s在 %s，快拦截！", "EFC%s at %s!"), tag, p) end
        if kind == "escort" then
            return tag ~= "" and string.format(L("我方持旗手%s在 %s，快来护旗！", "FC%s at %s, escort!"), tag, p)
                or string.format(L("%s 需要护旗支援！", "Escort at %s!"), p)
        end
        return string.format(L("敌旗%s走%s，快拦截！", "EFC%s %s!"), tag,
            (kind == "gy" and L("墓地", "GY")) or (kind == "tun" and L("通道", "Tun")) or L("斜坡", "Ramp"))
    elseif kind == "home" then
        return string.format(L("%s 来人抢旗%s，快回防！", "%s flag inc%s, def!"), p, cls and ("（" .. cls .. "）") or "")
    elseif kind == "inc1" then
        if cls then return string.format(L("%s 来了 1 个%s%s", "%s: 1 %s %s inc"), p, ef, cls) end
        return string.format(L("%s 来了 1 个%s", "%s: 1 %s inc"), p, ef)
    elseif kind == "inc2" then
        if cls then return string.format(L("%s 来了 2 个%s（含%s），需支援", "%s: 2 %s (incl. %s) inc, need help"), p, ef, cls) end
        return string.format(L("%s 来了 2 个%s，需支援", "%s: 2 %s inc, need help"), p, ef)
    elseif kind == "inc3" then
        if cls then return string.format(L("%s 来了 3+ 个%s（含%s），急需支援！", "%s: 3+ %s (incl. %s) inc, need help!"), p, ef, cls) end
        return string.format(L("%s 来了 3+ 个%s，急需支援！", "%s: 3+ %s inc, need help!"), p, ef)
    elseif kind == "zerg" then return string.format(L("%s %s大团来袭！快支援！", "%s: %s zerg incoming!"), p, ef)
    elseif kind == "safe" then return string.format(L("%s 安全", "%s clear / safe"), p)
    elseif kind == "save" then
        -- 找我方正在被烧且剩余时间最短的塔/据点
        local mine = M.MyFaction()
        local enemy = T.Other(mine)
        local best, bestLeft
        local t = now()
        for _, tm in pairs(M.timers) do
            if tm.by == enemy then
                local l = tm.endAt - t
                if l > 0 and (not bestLeft or l < bestLeft) then best, bestLeft = tm, l end
            end
        end
        if best then
            return string.format(L("%s 还有 %s，快回救！", "%s %s left, defend now!"), best.place, mmss(bestLeft))
        end
        return string.format(L("%s 急需回防！", "%s needs defense!"), p)
    end
    return p
end

-- 按战场模式切换一键报点：战歌/双子峰 = 夺旗 6 键；奥山 = 救塔；阿拉希/风暴/深风 = 救点
local CALL_C = { 0.95, 0.85, 0.4, 1, 0.7, 0.25, 1, 0.45, 0.25, 1, 0.25, 0.25, 0.35, 0.95, 0.45, 0.4, 0.78, 1 }
local CALL_BASE = "inc1:来1:1:1,inc2:来2:2:2,inc3:来3+:3+:3,zerg:大团:Zerg:4,safe:安全:Safe:5,save:救点:Def:6"
local CALL_WSG = "efc:敌旗:EFC:4,escort:护旗:FC:5,home:回防:Def:2,gy:墓地:GY:1,tun:通道:Tun:6,ramp:斜坡:Ramp:3"
local function callClick(self) U.ManualSend(U.CalloutText(self.kind)) end
local function callEnter(self)
    if not GameTooltip then return end
    GameTooltip:SetOwner(self, "ANCHOR_TOP")
    GameTooltip:AddLine(L("左键：弹出报点复制框（Ctrl+C 复制，回车粘贴发战场）", "Click: open copy box for BG chat (Ctrl+C -> paste)"), 1, 0.82, 0)
    GameTooltip:AddLine(U.CalloutText(self.kind), 0.9, 0.9, 0.9)
    GameTooltip:Show()
end
local function callLeave() if GameTooltip then GameTooltip:Hide() end end
function U.LayoutCallout(show)
    if not M.Box then return end
    local f = M.Box("callout", L("一键报点", "Callouts"))
    if not show then f:Hide(); return end
    U.cbtns = U.cbtns or {}
    local mp = M.map
    local spec = (mp == "WSG" or mp == "TP") and CALL_WSG or CALL_BASE
    local bw, bh, gap, x, i = 38, 19, 2, 0, 0
    for k, cn, en, ci in spec:gmatch("([^:,]+):([^:,]+):([^:,]+):(%d+)") do
        i = i + 1
        local b = U.cbtns[i]
        if not b then
            b = CreateFrame("Button", "GIFvPvPCall_" .. k, f)
            b:SetSize(bw, bh)
            local bg = tex(b, "BACKGROUND", 0.09, 0.11, 0.15, 0.92)
            bg:SetAllPoints(b)
            local hl = tex(b, "HIGHLIGHT", 1, 1, 1, 0.18)
            hl:SetAllPoints(b)
            local lb = fs(b, "GameFontHighlightSmall")
            lb:SetJustifyH("CENTER")
            lb:SetAllPoints(b)
            b.lb = lb
            b:SetScript("OnClick", callClick)
            b:SetScript("OnEnter", callEnter)
            b:SetScript("OnLeave", callLeave)
            U.cbtns[i] = b
        end
        b.kind = k
        if k == "save" and mp == "AV" then cn = "救塔" end
        local o = (tonumber(ci) - 1) * 3
        b.lb:SetText(L(cn, en))
        b.lb:SetTextColor(CALL_C[o + 1], CALL_C[o + 2], CALL_C[o + 3])
        b:ClearAllPoints()
        b:SetPoint("TOPLEFT", f, "TOPLEFT", x, 0)
        b:Show()
        x = x + bw + gap
    end
    f:SetSize(x - gap, bh)
    f:SetScale(M.Get("scale") or 1)
    if M.PlaceBox then M.PlaceBox("callout") end
    f:Show()
    U.UpdateCalloutTitle()
end
function U.UpdateCalloutTitle()
    local f = M.boxes and M.boxes.callout
    if not (f and f:IsShown() and f.headText) then return end
    local p = U.CurrentPlace()
    f.headText:SetText(string.format(L("报点 · %s", "Call · %s"), p))
end

-- ---------- 4. 通用资源战场胜负倒计时（实测滑动窗口速率 + 经典阿拉希速率兜底，适配阿拉希/深风/风暴/无限服新战场）----------
local AB_RATE = { [0] = 0, [1] = 10 / 12, [2] = 10 / 9, [3] = 10 / 6, [4] = 10 / 3, [5] = 30 }
local scoreHist = {}
function U.ReadABScore()
    local W = C_UIWidgetManager
    if not (W and W.GetTopCenterWidgetSetID and W.GetAllWidgetsBySetID) then return nil end
    local ok, set = pcall(W.GetTopCenterWidgetSetID)
    if not ok or not set then return nil end
    local ok2, list = pcall(W.GetAllWidgetsBySetID, set)
    if not ok2 or type(list) ~= "table" then return nil end
    local a, h, goal, wa, wh, unl = nil, nil, nil, nil, nil, {}
    for _, w in ipairs(list) do
        for _, fn in ipairs({ "GetDoubleStatusBarWidgetVisualizationInfo", "GetStatusBarWidgetVisualizationInfo", "GetIconAndTextWidgetVisualizationInfo", "GetTextWithStateWidgetVisualizationInfo" }) do
            local f = W[fn]
            if f then
                local ok3, info = pcall(f, w.widgetID)
                if ok3 and type(info) == "table" then
                    if num(info.leftBarValue) and num(info.rightBarValue) and num(info.leftBarMax) and info.leftBarMax >= 500 then
                        a, h, goal = info.leftBarValue, info.rightBarValue, info.leftBarMax
                    elseif num(info.barValue) and num(info.barMax) and info.barMax >= 500 then
                        unl[#unl + 1] = { info.barValue, info.barMax }
                    elseif type(info.text) == "string" and not secret(info.text) then
                        local v, mx = info.text:match("([0-9]+)[ \t]*/[ \t]*([0-9]+)")
                        if v and mx and tonumber(mx) >= 500 then
                            local fside = T.FactionIn(T.Low(T.Clean(info.text) or ""))
                            if fside == "Alliance" then a, goal = tonumber(v), tonumber(mx)
                            elseif fside == "Horde" then h, goal = tonumber(v), tonumber(mx)
                            else unl[#unl + 1] = { tonumber(v), tonumber(mx) } end
                        end
                    end
                end
            end
        end
        if W.GetDoubleStateIconRowVisualizationInfo then
            local ok4, di = pcall(W.GetDoubleStateIconRowVisualizationInfo, w.widgetID)
            if ok4 and type(di) == "table" then
                local la, lh = 0, 0
                for _, ic in ipairs(type(di.leftIcons) == "table" and di.leftIcons or {}) do if ic and ic.iconState == 1 then la = la + 1 end end
                for _, ic in ipairs(type(di.rightIcons) == "table" and di.rightIcons or {}) do if ic and ic.iconState == 1 then lh = lh + 1 end end
                if la + lh > 0 then wa, wh = la, lh end
            end
        end
    end
    if not (a and h) and #unl >= 2 then a, h, goal = unl[1][1], unl[2][1], unl[1][2] end
    if a and h then return a, h, goal or 2000, wa, wh end
    return nil
end

function U.ABPredict(aScore, hScore, aBases, hBases, goal, raIn, rhIn)
    goal = goal or 2000
    local ra = raIn or (AB_RATE[aBases or 0] or 0)
    local rh = rhIn or (AB_RATE[hBases or 0] or 0)
    if ra <= 0 and rh <= 0 then return nil end
    local ta = ra > 0 and math.max(0, goal - aScore) / ra or math.huge
    local th = rh > 0 and math.max(0, goal - hScore) / rh or math.huge
    if ta == math.huge and th == math.huge then return nil end
    local winner = ta <= th and "Alliance" or "Horde"
    local eta = math.min(ta, th)
    local need
    if not raIn and not rhIn then
        local losScore = winner == "Alliance" and hScore or aScore
        local winScore = winner == "Alliance" and aScore or hScore
        if losScore < goal then
            for nb = 1, 5 do
                local tTry = math.max(0, goal - losScore) / AB_RATE[nb]
                local rOpp = AB_RATE[math.max(0, 5 - nb)]
                local tOpp = rOpp > 0 and (math.max(0, goal - winScore) / rOpp) or math.huge
                if tTry < tOpp then need = nb; break end
            end
        end
    end
    return winner, eta, need, math.min(goal, math.floor(aScore + ra * eta + 0.5)), math.min(goal, math.floor(hScore + rh * eta + 0.5))
end

local function sampleScore(a, h, ca, ch)
    local t = now()
    local last = scoreHist[#scoreHist]
    if last and (a < last.a or h < last.h or (ca + ch > 0 and (last.ca ~= ca or last.ch ~= ch))) then
        scoreHist = {}
        last = nil
    end
    if not last or last.a ~= a or last.h ~= h then
        scoreHist[#scoreHist + 1] = { t = t, a = a, h = h, ca = ca, ch = ch }
        while #scoreHist > 12 do table.remove(scoreHist, 1) end
    end
    while #scoreHist > 2 and (t - scoreHist[1].t) > 25 do table.remove(scoreHist, 1) end
    if #scoreHist >= 2 then
        local f, l = scoreHist[1], scoreHist[#scoreHist]
        local dt = l.t - f.t
        if dt >= 2 then
            local ra, rh = (l.a - f.a) / dt, (l.h - f.h) / dt
            if ra > 0 or rh > 0 then return ra, rh, math.max(0, t - l.t) end
        end
    end
    return nil
end

function U.ABLine()
    if M.map == "AV" or M.map == "WSG" or not M.Get("abPredict") then return nil end
    local a, h, goal, wa, wh = U.ReadABScore()
    if not a then return nil end
    local ca, ch = 0, 0
    for _, b in pairs(M.bases) do
        if b.st == "A" then ca = ca + 1 elseif b.st == "H" then ch = ch + 1 end
    end
    if ca == 0 and ch == 0 and wa and wh then ca, ch = wa, wh end
    local ra, rh, lag = sampleScore(a, h, ca, ch)
    local win, eta, need, fa, fh = U.ABPredict(a, h, ca, ch, goal, ra, rh)
    if not win then return nil end
    if lag then eta = math.max(0, eta - lag) end
    local mine = M.MyFaction()
    local r, g, bl = M.FRGB(win)
    local extra = (win ~= mine and need) and string.format(L("（需%d点翻盘）", " (need %d)"), need) or ""
    local prog = math.max(0.05, math.min(1, math.max(a, h) / (goal > 0 and goal or 2000)))
    local right = (fa and fh) and string.format("%d:%d", fa, fh) or mmss(eta)
    return { string.format(L("胜负倒计时：%s %s胜%s", "Win ETA: %s %s%s"), M.FName(win), mmss(eta), extra), right, r, g, bl, prog }
end

-- ---------- 5. 荣誉 & 战场声望效率追踪（奥山 / 战歌 / 阿拉希）+ 战后总结卡 ----------
local BG_FID = { AVA = 730, AVH = 729, WSGA = 890, WSGH = 889, ABA = 509, ABH = 510 }
local STANDINGS

local function todayKey()
    return date and date("%Y-%m-%d") or "today"
end
local function daily()
    local o = M.Opt()
    local dk = todayKey()
    if type(o.daily) ~= "table" or o.daily.day ~= dk then
        o.daily = { day = dk, games = 0, wins = 0, losses = 0, honor = 0, rep = 0, secs = 0, fastestWin = nil, streak = 0 }
    else
        local d = o.daily
        d.games = d.games or 0
        d.wins = d.wins or 0
        d.losses = d.losses or math.max(0, d.games - d.wins)
        d.honor = d.honor or 0
        d.rep = d.rep or 0
        d.secs = d.secs or 0
        d.streak = d.streak or 0
    end
    return o.daily
end
U.Daily = daily

function U.ReadAVRep(map)
    local fid = BG_FID[(map or M.map or "") .. (M.MyFaction() == "Alliance" and "A" or "H")]
    if not fid then return nil end
    if C_Reputation and C_Reputation.GetFactionDataByID then
        local ok, d = pcall(C_Reputation.GetFactionDataByID, fid)
        if ok and type(d) == "table" and num(d.currentStanding) then
            return d.name, d.reaction or 4, d.currentReactionThreshold or 0, d.nextReactionThreshold or 42000, d.currentStanding
        end
    end
    local gf = G("GetFactionInfoByID")
    if gf then
        local ok, name, _, stand, bmin, bmax, val = pcall(gf, fid)
        if ok and num(val) then return name, stand or 4, bmin or 0, bmax or 42000, val end
    end
    return nil
end

function U.ResetMatch()
    U.mStart = now()
    scoreHist = {}
    U.mHonor, U.mRep, U.mHK = 0, 0, 0
    U.mEnded = nil
    local _, _, _, _, val = U.ReadAVRep()
    U.mRep0 = val
end

function U.OnHonorMsg(msg)
    if not M.active or type(msg) ~= "string" or secret(msg) then return end
    local s = T.Clean(msg) or ""
    local n = tonumber(s:match("(%d+)%s*点?荣誉") or s:match("(%d+)%s*點?榮譽") or s:match("(%d+)%s*honor") or s:match("Honor Points:%s*(%d+)"))
    if n and n > 0 then
        U.mHonor = (U.mHonor or 0) + n
        daily().honor = (daily().honor or 0) + n
    end
    if T.Has(T.Low(s), { "荣誉击杀", "榮譽擊殺", "honorable kill", "dies, honorable" }) then
        U.mHK = (U.mHK or 0) + 1
    end
end

function U.OnRepMsg(msg)
    if not M.active or type(msg) ~= "string" or secret(msg) then return end
    local s = T.Clean(msg) or ""
    local rname = U.ReadAVRep()
    if not (rname and s:find(rname, 1, true)) and not T.Has(T.Low(s), { "雷矛", "霜狼", "stormpike", "frostwolf" }) then return end
    local n = tonumber(s:match("提高了%s*(%d+)") or s:match("increased by%s*(%d+)") or s:match("(%d+)"))
    if n and n > 0 then
        U.mRep = (U.mRep or 0) + n
        local d = daily()
        d.rep = (d.rep or 0) + n
    end
end

function U.DailyRecapText()
    local d = daily()
    local dur = M.active and math.max(1, now() - (U.mStart or now())) or 0
    local totalSecs = (d.secs or 0) + dur
    local hph = totalSecs >= 60 and math.floor((d.honor or 0) * 3600 / totalSecs) or 0
    local wr = d.games > 0 and math.floor((d.wins or 0) * 100 / d.games + 0.5) or 0
    local parts = {
        string.format(L("今日战场：%d胜%d负", "Today BG: %dW-%dL"), d.wins or 0, d.losses or 0)
            .. (d.games > 0 and string.format("(%d%%)", wr) or ""),
        string.format(L("荣誉 %d", "Honor %d"), d.honor or 0)
            .. (hph > 0 and string.format("(%d/h)", hph) or ""),
    }
    if (d.rep or 0) > 0 then parts[#parts + 1] = string.format(L("战场声望 +%d", "BG Rep +%d"), d.rep) end
    if d.fastestWin then parts[#parts + 1] = string.format(L("最快胜场 %s", "Fastest %s"), mmss(d.fastestWin)) end
    if (d.streak or 0) >= 2 then parts[#parts + 1] = string.format(L("%d连胜", "%d streak"), d.streak) end
    return table.concat(parts, " · ")
end

local function ensureSumCard()
    if U.sumCard then return U.sumCard end
    local f = CreateFrame("Frame", "GIFvPvP_sum", UIParent)
    f:SetSize(316, 112); f:SetPoint("TOP", 0, -210); f:SetFrameStrata("DIALOG")
    tex(f, "BACKGROUND", 0.55, 0.48, 0.30, 0.9):SetAllPoints(f)
    local bg = tex(f, "BORDER", 0.05, 0.06, 0.09, 0.95); bg:SetPoint("TOPLEFT", 1, -1); bg:SetPoint("BOTTOMRIGHT", -1, 1)
    local top = tex(f, "ARTWORK", 1, 0.82, 0, 0.9); top:SetPoint("TOPLEFT", 1, -1); top:SetPoint("TOPRIGHT", -1, -1); top:SetHeight(2)
    local title = fs(f, "GameFontNormal"); title:SetPoint("TOPLEFT", 10, -10); title:SetPoint("TOPRIGHT", -76, -10); title:SetHeight(16)
    local po = CreateFrame("Button", nil, f); po:SetSize(62, 16); po:SetPoint("TOPRIGHT", -6, -8)
    tex(po, "BACKGROUND", 0.2, 0.06, 0.06, 0.92):SetAllPoints()
    local pot = fs(po); pot:SetPoint("CENTER"); pot:SetJustifyH("CENTER"); pot:SetText("|cffff8888" .. L("永久关闭", "Never") .. "|r")
    po:SetScript("OnClick", function()
        M.Opt().statsCard = false; f:Hide()
        if ns.Print then ns.Print(L("已永久关闭战场战后总结卡（设置 → 战场 可重开）", "BG summary card disabled (Settings > Battlegrounds)")) end
    end)
    f.permOff, f.title = po, title
    for i = 1, 4 do
        local s = fs(f, i == 4 and "GameFontDisableSmall" or nil)
        local y = i == 4 and -91 or (-13 - i * 19)
        s:SetPoint("TOPLEFT", 10, y); s:SetPoint("TOPRIGHT", -10, y); s:SetHeight(i == 4 and 13 or 14)
        f["l" .. i] = s
    end
    f:EnableMouse(true)
    f:SetScript("OnMouseUp", function(self, btn)
        if btn == "LeftButton" and M.SendBG then M.SendBG(U.DailyRecapText()) end
        self:Hide()
    end)
    f:Hide(); U.sumCard = f; return f
end

function U.ShowDailyCard(matchEnd)
    local f = ensureSumCard()
    if not matchEnd and f:IsShown() then f:Hide(); return end
    local d = daily()
    local dur = M.active and math.max(1, now() - (U.mStart or now())) or 0
    local totalSecs = (d.secs or 0) + (matchEnd and 0 or dur)
    local hph = totalSecs >= 60 and math.floor((d.honor or 0) * 3600 / totalSecs) or 0
    local wr = d.games > 0 and math.floor((d.wins or 0) * 100 / d.games + 0.5) or 0
    if matchEnd then
        f.title:SetText(string.format(L("战场结束：%s（用时 %s）", "Match Over: %s (%s)"), matchEnd.won and L("|cff44ff55胜利|r", "|cff44ff55Victory|r") or L("|cffff5544失败|r", "|cffff5544Defeat|r"), mmss(matchEnd.dur or 0)))
        local repTxt = (U.mRep or 0) > 0 and string.format(L(" · 声望 +%d", " · Rep +%d"), U.mRep) or ""
        f.l1:SetText(string.format(L("本场：荣誉 +%d · 击杀 %d%s", "Match: Honor +%d · HK %d%s"), U.mHonor or 0, U.mHK or 0, repTxt))
    else
        f.title:SetText(string.format(L("今日战场战绩统计（%s）", "Today's BG Stats (%s)"), d.day or ""))
        local repTxt = (U.mRep or 0) > 0 and string.format(L(" · 声望 +%d", " · Rep +%d"), U.mRep) or ""
        f.l1:SetText(string.format(L("当前场：已打 %s · 荣誉 +%d · 击杀 %d%s", "Current: %s · Honor +%d · HK %d%s"), mmss(dur), U.mHonor or 0, U.mHK or 0, repTxt))
    end
    f.l2:SetText(string.format(L("今日战绩：%d胜 %d负（胜率 %d%%）· 荣誉 %d（%d/h）", "Today: %dW-%dL (%d%%) · %d Honor (%d/h)"), d.wins or 0, d.losses or 0, wr, d.honor or 0, hph))
    local stStr = (d.streak or 0) >= 2 and string.format(L(" · %d连胜", " · %dW streak"), d.streak)
        or ((d.streak or 0) <= -2 and string.format(L(" · %d连败", " · %dL streak"), -d.streak) or "")
    local fastStr = d.fastestWin and string.format(L(" · 最快胜场 %s", " · Fastest %s"), mmss(d.fastestWin)) or ""
    f.l3:SetText(string.format(L("战场声望：+%d%s%s", "BG Rep: +%d%s%s"), d.rep or 0, fastStr, stStr))
    f.l3:SetTextColor(0.45, 0.96, 0.62)
    f.l4:SetText(matchEnd and L("左键复制战绩发群/战场 · 右键关闭（10秒自动收起）", "Left: copy recap · Right: close (auto-hides in 10 s)")
        or L("左键复制今日战绩发群/战场 · 右键关闭", "Left: copy daily recap · Right: close"))
    f:Show()
    if matchEnd and C_Timer and C_Timer.After then
        C_Timer.After(10, function() if U.sumCard then U.sumCard:Hide() end end)
    end
end

function U.CheckWinner()
    if not M.active or U.mEnded then return end
    local gw = G("GetBattlefieldWinner")
    if not gw then return end
    local ok, w = pcall(gw)
    if not ok or w == nil or secret(w) then return end
    U.mEnded = true
    local dur = math.max(1, now() - (U.mStart or now()))
    local mine = M.MyFaction() == "Alliance" and 1 or 0
    local won = (tonumber(w) == mine)
    local d = daily()
    d.games = (d.games or 0) + 1
    if won then
        d.wins = (d.wins or 0) + 1
        if not d.fastestWin or dur < d.fastestWin then d.fastestWin = math.floor(dur) end
        d.streak = (d.streak or 0) >= 0 and ((d.streak or 0) + 1) or 1
    else
        d.losses = (d.losses or 0) + 1
        d.streak = (d.streak or 0) <= 0 and ((d.streak or 0) - 1) or -1
    end
    d.secs = (d.secs or 0) + math.floor(dur)
    -- 同步未捕获的结算战场声望差值（奥山 / 战歌 / 阿拉希）
    if U.mRep0 and (M.map == "AV" or M.map == "WSG" or M.map == "AB") then
        local _, _, _, _, val = U.ReadAVRep()
        if val and (val - U.mRep0) > (U.mRep or 0) then
            local extra = (val - U.mRep0) - (U.mRep or 0)
            U.mRep = val - U.mRep0
            d.rep = (d.rep or 0) + extra
        end
    end
    if not (M.Get("stats") and M.Get("statsCard")) then return end
    U.ShowDailyCard({ won = won, dur = dur })
end

function U.StatsLines()
    if not M.Get("stats") then return nil end
    local out = {}
    local dur = math.max(1, now() - (U.mStart or now()))
    local d = daily()
    local totalSecs = (d.secs or 0) + dur
    local hph = totalSecs >= 60 and math.floor((d.honor or 0) * 3600 / totalSecs) or 0
    local right = hph > 0 and string.format("%d/h", hph) or mmss(dur)
    local wl = d.games > 0 and string.format(L(" · %d胜%d负", " · %dW%dL"), d.wins or 0, d.losses or 0) or ""
    out[#out + 1] = {
        string.format(L("荣誉 +%d（今日 %d%s）", "Honor +%d (today %d%s)"), U.mHonor or 0, d.honor or 0, wl),
        right, 1, 0.85, 0.35, nil,
        { kind = "stats", callout = U.DailyRecapText(), d = d, hph = hph }
    }
    if M.map == "AV" or M.map == "WSG" or M.map == "AB" then
        local rname, stand, bmin, bmax, val = U.ReadAVRep()
        if val then
            local isAV = (M.map == "AV")
            local gained = U.mRep0 and math.max(U.mRep or 0, val - U.mRep0) or (U.mRep or 0)
            local toEx = math.max(0, 42000 - val)
            if not STANDINGS then STANDINGS = { L("仇恨", "Hated"), L("敌对", "Hostile"), L("冷淡", "Unfriendly"), L("中立", "Neutral"), L("友善", "Friendly"), L("尊敬", "Honored"), L("崇敬", "Revered"), L("崇拜", "Exalted") } end
            local stName = STANDINGS[stand] or ""
            local bagRep, bagDet = 0, nil
            if isAV and M.AV and M.AV.BagRepValue then bagRep, bagDet = M.AV.BagRepValue() end
            local afterBag = math.max(0, toEx - bagRep)
            local avgPerGame = (d.games > 0 and (d.rep or 0) > 0) and (d.rep / d.games) or (gained >= 35 and gained or nil)
            local estGames = (afterBag > 0 and avgPerGame and avgPerGame > 0) and math.max(1, math.ceil(afterBag / avgPerGame)) or nil
            local totRepToday = (d.rep or 0) + (U.mRep0 and math.max(0, (val - U.mRep0) - (U.mRep or 0)) or 0)
            local rph = (totalSecs >= 180 and totRepToday > 0) and (totRepToday * 3600 / totalSecs) or nil
            local estHours = (afterBag > 0 and rph and rph > 0) and (afterBag / rph) or nil
            local leftStr
            if toEx == 0 then
                leftStr = L("已崇拜", "Exalted")
            elseif estGames then
                leftStr = string.format(L("差%d(约%d场)", "%d(~%dg)"), toEx, estGames)
            else
                leftStr = string.format(L("差%d", "%d left"), toEx)
            end
            local bagTag = bagRep > 0 and string.format(L(" 包+%d", " Bag+%d"), bagRep) or ""
            local repTitle = rname or L("战场声望", "BG Rep")
            local repCall = string.format(L("%s %s：距崇拜差 %d%s", "%s %s: %d to Exalted%s"),
                repTitle, stName, toEx,
                bagRep > 0 and string.format(L("（包里可交 +%d）", " (bags +%d)"), bagRep) or "")
            out[#out + 1] = {
                string.format("%s %s +%d%s", repTitle, stName, gained, bagTag),
                leftStr, 0.35, 0.95, 0.55,
                math.max(0, math.min(1, val / 42000)),
                { kind = "rep", isAV = isAV, rname = repTitle, stand = stName, val = val, toEx = toEx, bagRep = bagRep, bagDet = bagDet, estGames = estGames, estHours = estHours, callout = repCall }
            }
        end
    end
    return out
end

-- ---------- 事件与生命周期 ----------
local uev = CreateFrame("Frame")
U.ev = uev
uev:SetScript("OnEvent", function(_, e, a1)
    pcall(function()
        if e == "PLAYER_DEAD" then U.OnPlayerDead()
        elseif e == "PLAYER_ALIVE" or e == "PLAYER_UNGHOST" then U.TickRes()
        elseif e == "CHAT_MSG_COMBAT_HONOR_GAIN" then U.OnHonorMsg(a1)
        elseif e == "CHAT_MSG_COMBAT_FACTION_CHANGE" then U.OnRepMsg(a1)
        elseif e == "UPDATE_BATTLEFIELD_STATUS" then U.CheckQueue(); U.CheckWinner()
        end
    end)
end)

function U.Enter()
    U.ResetMatch()
    for _, e in ipairs({ "PLAYER_DEAD", "PLAYER_ALIVE", "PLAYER_UNGHOST", "CHAT_MSG_COMBAT_HONOR_GAIN", "CHAT_MSG_COMBAT_FACTION_CHANGE", "UPDATE_BATTLEFIELD_STATUS" }) do
        uev:RegisterEvent(e)
    end
    U.CheckQueue()
    U.TickRes()
end
function U.Leave()
    uev:UnregisterAllEvents()
    scoreHist = {}
    if U.rbar then U.rbar:Hide() end
    if U.cbtns and M.boxes and M.boxes.callout then M.boxes.callout:Hide() end
end
function U.Tick()
    U.TickRes()
    U.CheckWinner()
    U.UpdateCalloutTitle()
end
