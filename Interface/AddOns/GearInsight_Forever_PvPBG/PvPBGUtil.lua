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
local function now() return M.Now() end
local function combat() return M.Combat() end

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

-- ---------- 1. 排场守护器（SafeQueue 独立浮条：精确倒计时 + 防误退提醒，不碰暴雪框体）----------
U.queuePlayed = {}
local function ensureQueueBar()
    if U.qbar then return U.qbar end
    local f = CreateFrame("Frame", "GIFvPvP_queue", UIParent)
    f:SetSize(316, 46)
    f:SetPoint("TOP", UIParent, "TOP", 0, -78)
    f:SetFrameStrata("DIALOG")
    f:SetMovable(true); f:EnableMouse(true); f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", function(self) self:StartMoving() end)
    f:SetScript("OnDragStop", function(self) self:StopMovingOrSizing() end)
    local bdr = f:CreateTexture(nil, "BACKGROUND", nil, -1)
    bdr:SetTexture(WHITE); bdr:SetAllPoints(f); bdr:SetVertexColor(0.95, 0.78, 0.22, 0.85)
    local bg = f:CreateTexture(nil, "BACKGROUND", nil, 0)
    bg:SetTexture(WHITE); bg:SetPoint("TOPLEFT", f, "TOPLEFT", 1, -1); bg:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -1, 1)
    bg:SetVertexColor(0.05, 0.06, 0.09, 0.94)
    local bar = CreateFrame("StatusBar", nil, f)
    bar:SetPoint("TOPLEFT", f, "TOPLEFT", 4, -1)
    bar:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -1, 1)
    bar:SetStatusBarTexture(WHITE)
    bar:SetStatusBarColor(0.14, 0.56, 0.28, 0.36)
    bar:SetMinMaxValues(0, 80)
    bar:SetValue(80)
    local acc = tex(f, "ARTWORK", 0.25, 0.88, 0.42, 0.95)
    acc:SetPoint("TOPLEFT", f, "TOPLEFT", 1, -1); acc:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", 1, 1); acc:SetWidth(3)
    local txt = fs(bar, "GameFontNormal")
    txt:SetPoint("TOPLEFT", bar, "TOPLEFT", 8, -6)
    txt:SetPoint("TOPRIGHT", bar, "TOPRIGHT", -8, -6)
    txt:SetHeight(16)
    local sub = fs(bar, "GameFontHighlightSmall")
    sub:SetPoint("BOTTOMLEFT", bar, "BOTTOMLEFT", 8, 6)
    sub:SetPoint("BOTTOMRIGHT", bar, "BOTTOMRIGHT", -8, 6)
    sub:SetHeight(14)
    sub:SetText(L("防误点「离开队列」，请直接点「进入」", "Avoid Leave Queue by mistake - click Enter"))
    sub:SetTextColor(0.95, 0.84, 0.45)
    f:Hide()
    f.bar, f.txt, f.sub, f.bdr, f.acc = bar, txt, sub, bdr, acc
    U.qbar = f
    return f
end
local qtick = CreateFrame("Frame")
function U.CheckQueue()
    if not M.Get("safeQueue") then
        if U.qbar then U.qbar:Hide() end
        qtick:SetScript("OnUpdate", nil)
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
        if not qtick:GetScript("OnUpdate") then
            local a = 0
            qtick:SetScript("OnUpdate", function(_, el) a = a + (el or 0); if a >= 0.25 then a = 0; pcall(U.CheckQueue) end end)
        end
        return true
    else
        if U.qbar then U.qbar:Hide() end
        qtick:SetScript("OnUpdate", nil)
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
    local f = CreateFrame("Frame", "GIFvPvP_res", UIParent)
    f:SetSize(284, 44)
    f:SetPoint("TOP", UIParent, "TOP", 0, -155)
    f:SetFrameStrata("MEDIUM")
    local bdr = f:CreateTexture(nil, "BACKGROUND", nil, -1)
    bdr:SetTexture(WHITE); bdr:SetAllPoints(f); bdr:SetVertexColor(0.35, 0.6, 1, 0.7)
    local bg = f:CreateTexture(nil, "BACKGROUND", nil, 0)
    bg:SetTexture(WHITE); bg:SetPoint("TOPLEFT", f, "TOPLEFT", 1, -1); bg:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -1, 1)
    bg:SetVertexColor(0.05, 0.05, 0.09, 0.92)
    local bar = CreateFrame("StatusBar", nil, f)
    bar:SetPoint("TOPLEFT", f, "TOPLEFT", 4, -1)
    bar:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -1, 1)
    bar:SetStatusBarTexture(WHITE)
    bar:SetStatusBarColor(0.32, 0.55, 0.95, 0.38)
    bar:SetMinMaxValues(0, 30)
    bar:SetValue(0)
    local acc = tex(f, "ARTWORK", 0.35, 0.65, 1, 0.95)
    acc:SetPoint("TOPLEFT", f, "TOPLEFT", 1, -1); acc:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", 1, 1); acc:SetWidth(3)
    local txt = fs(bar, "GameFontNormal")
    txt:SetPoint("TOPLEFT", bar, "TOPLEFT", 8, -6)
    txt:SetPoint("TOPRIGHT", bar, "TOPRIGHT", -8, -6)
    txt:SetHeight(16)
    local sub = fs(bar, "GameFontHighlightSmall")
    sub:SetPoint("BOTTOMLEFT", bar, "BOTTOMLEFT", 8, 5)
    sub:SetPoint("BOTTOMRIGHT", bar, "BOTTOMRIGHT", -8, 5)
    sub:SetHeight(14)
    sub:SetTextColor(1, 0.82, 0.28)
    f:Hide()
    f.bar, f.txt, f.sub = bar, txt, sub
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
    local sz = U.SubZone()
    if sz ~= "" then return sz end
    if M.AV and M.AV.NearestBase then
        local nb = M.AV.NearestBase()
        if nb then return nb.name end
    end
    return L("我当前位置", "my position")
end

function U.CalloutText(kind, place)
    local p = (type(place) == "string" and place ~= "") and place or U.CurrentPlace()
    if kind == "inc1" then return string.format(L("%s 来 1 人", "%s inc 1"), p)
    elseif kind == "inc2" then return string.format(L("%s 来 2 人，需支援", "%s inc 2, need help"), p)
    elseif kind == "inc3" then return string.format(L("%s 来 3+ 人，急需支援！", "%s inc 3+, need help!"), p)
    elseif kind == "zerg" then return string.format(L("%s 敌方大团来袭！快支援！", "%s enemy zerg incoming!"), p)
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

local CALL_BTNS = {
    { k = "inc1", cn = "来1", en = "1", c = { 0.95, 0.85, 0.4 } },
    { k = "inc2", cn = "来2", en = "2", c = { 1, 0.7, 0.25 } },
    { k = "inc3", cn = "来3+", en = "3+", c = { 1, 0.45, 0.25 } },
    { k = "zerg", cn = "大团", en = "Zerg", c = { 1, 0.25, 0.25 } },
    { k = "safe", cn = "安全", en = "Safe", c = { 0.35, 0.95, 0.45 } },
    { k = "save", cn = "救塔", en = "Def", c = { 0.4, 0.78, 1 } },
}
function U.LayoutCallout(show)
    if not M.Box then return end
    local f = M.Box("callout", L("一键报点", "Callouts"))
    if not show then f:Hide(); return end
    U.cbtns = U.cbtns or {}
    local bw, bh, gap = 38, 19, 2
    local x = 0
    for i, def in ipairs(CALL_BTNS) do
        local b = U.cbtns[i]
        if not b then
            b = CreateFrame("Button", "GIFvPvPCall_" .. def.k, f)
            b:SetSize(bw, bh)
            local bg = tex(b, "BACKGROUND", 0.09, 0.11, 0.15, 0.92)
            bg:SetAllPoints(b)
            local hl = tex(b, "HIGHLIGHT", 1, 1, 1, 0.18)
            hl:SetAllPoints(b)
            local lb = fs(b, "GameFontHighlightSmall")
            lb:SetJustifyH("CENTER")
            lb:SetAllPoints(b)
            b.lb, b.kind = lb, def.k
            b:SetScript("OnClick", function(self) U.ManualSend(U.CalloutText(self.kind)) end)
            b:SetScript("OnEnter", function(self)
                if not GameTooltip then return end
                GameTooltip:SetOwner(self, "ANCHOR_TOP")
                GameTooltip:AddLine(L("左键：弹出报点复制框（Ctrl+C 复制，回车粘贴发战场）", "Click: open copy box for BG chat (Ctrl+C -> paste)"), 1, 0.82, 0)
                GameTooltip:AddLine(U.CalloutText(self.kind), 0.9, 0.9, 0.9)
                GameTooltip:Show()
            end)
            b:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
            U.cbtns[i] = b
        end
        b.lb:SetText(L(def.cn, def.en))
        b.lb:SetTextColor(def.c[1], def.c[2], def.c[3])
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

-- ---------- 4. 阿拉希盆地资源胜负预测（Capping 经典算法）----------
local AB_RATE = { [0] = 0, [1] = 10 / 12, [2] = 10 / 9, [3] = 10 / 6, [4] = 10 / 3, [5] = 30 }
function U.ReadABScore()
    local W = C_UIWidgetManager
    if not (W and W.GetTopCenterWidgetSetID and W.GetAllWidgetsBySetID) then return nil end
    local ok, set = pcall(W.GetTopCenterWidgetSetID)
    if not ok or not set then return nil end
    local ok2, list = pcall(W.GetAllWidgetsBySetID, set)
    if not ok2 or type(list) ~= "table" then return nil end
    local a, h, goal
    for _, w in ipairs(list) do
        for _, fn in ipairs({ "GetDoubleStatusBarWidgetVisualizationInfo", "GetIconAndTextWidgetVisualizationInfo", "GetTextWithStateWidgetVisualizationInfo" }) do
            local f = W[fn]
            if f then
                local ok3, info = pcall(f, w.widgetID)
                if ok3 and type(info) == "table" then
                    if num(info.leftBarValue) and num(info.rightBarValue) and num(info.leftBarMax) and info.leftBarMax >= 1000 then
                        a, h, goal = info.leftBarValue, info.rightBarValue, info.leftBarMax
                    elseif type(info.text) == "string" and not secret(info.text) then
                        local v, mx = info.text:match("(%d+)%s*/%s*(%d+)")
                        if v and mx and tonumber(mx) >= 1000 then
                            local low = T.Low(T.Clean(info.text) or "")
                            local fside = T.FactionIn(low)
                            if fside == "Alliance" then a, goal = tonumber(v), tonumber(mx)
                            elseif fside == "Horde" then h, goal = tonumber(v), tonumber(mx) end
                        end
                    end
                end
            end
        end
    end
    if a and h then return a, h, goal or 2000 end
    return nil
end

function U.ABPredict(aScore, hScore, aBases, hBases, goal)
    goal = goal or 2000
    local ra, rh = AB_RATE[aBases or 0] or 0, AB_RATE[hBases or 0] or 0
    if ra == 0 and rh == 0 then return nil end
    local ta = ra > 0 and math.max(0, goal - aScore) / ra or math.huge
    local th = rh > 0 and math.max(0, goal - hScore) / rh or math.huge
    if ta == math.huge and th == math.huge then return nil end
    local winner = ta <= th and "Alliance" or "Horde"
    local eta = math.min(ta, th)
    -- 落后方需要至少占几个点才能在领先方之前到 goal
    local need
    if winner == "Alliance" and hScore < goal then
        for nb = 1, 5 do
            local tTry = math.max(0, goal - hScore) / AB_RATE[nb]
            local tOpp = AB_RATE[math.max(0, 5 - nb)] > 0 and (math.max(0, goal - aScore) / AB_RATE[math.max(0, 5 - nb)]) or math.huge
            if tTry < tOpp then need = nb; break end
        end
    elseif winner == "Horde" and aScore < goal then
        for nb = 1, 5 do
            local tTry = math.max(0, goal - aScore) / AB_RATE[nb]
            local tOpp = AB_RATE[math.max(0, 5 - nb)] > 0 and (math.max(0, goal - hScore) / AB_RATE[math.max(0, 5 - nb)]) or math.huge
            if tTry < tOpp then need = nb; break end
        end
    end
    return winner, eta, need
end

function U.ABLine()
    if M.map ~= "AB" or not M.Get("abPredict") then return nil end
    local a, h, goal = U.ReadABScore()
    if not a then return nil end
    local ca, ch = 0, 0
    for _, b in pairs(M.bases) do
        if b.st == "A" then ca = ca + 1 elseif b.st == "H" then ch = ch + 1 end
    end
    local win, eta, need = U.ABPredict(a, h, ca, ch, goal)
    if not win then return nil end
    local mine = M.MyFaction()
    local r, g, bl = M.FRGB(win)
    local extra = (win ~= mine and need) and string.format(L("（需%d点翻盘）", " (need %d)"), need) or ""
    local diff = (mine == "Alliance") and (a - h) or (h - a)
    local bdiff = (mine == "Alliance") and (ca - ch) or (ch - ca)
    local sc = (diff / 350) + (bdiff * 0.75) + (win == mine and 0.55 or -0.55)
    local wp = math.max(5, math.min(95, math.floor(100 / (1 + math.exp(-sc)) + 0.5)))
    return { string.format(L("AI战局：%s %s胜%s", "AI: %s wins in %s%s"), M.FName(win), mmss(eta), extra), string.format(L("胜率%d%%", "%d%%"), wp), r, g, bl, wp / 100 }
end

-- ---------- 5. 荣誉 & 奥山声望效率追踪 + 战后总结卡 ----------
local AV_FACTION = { Alliance = 730, Horde = 729 }   -- 雷矛卫队 / 霜狼氏族
local STANDINGS = { L("仇恨", "Hated"), L("敌对", "Hostile"), L("冷淡", "Unfriendly"), L("中立", "Neutral"),
    L("友善", "Friendly"), L("尊敬", "Honored"), L("崇敬", "Revered"), L("崇拜", "Exalted") }

local function todayKey()
    return date and date("%Y-%m-%d") or "today"
end
local function daily()
    local o = M.Opt()
    local dk = todayKey()
    if type(o.daily) ~= "table" or o.daily.day ~= dk then
        o.daily = { day = dk, games = 0, wins = 0, honor = 0, secs = 0 }
    end
    return o.daily
end
U.Daily = daily

function U.ReadAVRep()
    local fid = AV_FACTION[M.MyFaction()]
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
    local low = T.Low(s)
    if not T.Has(low, { "雷矛", "霜狼", "stormpike", "frostwolf" }) then return end
    local n = tonumber(s:match("提高了%s*(%d+)") or s:match("increased by%s*(%d+)") or s:match("(%d+)"))
    if n and n > 0 then U.mRep = (U.mRep or 0) + n end
end

local function ensureSumCard()
    if U.sumCard then return U.sumCard end
    local f = CreateFrame("Frame", "GIFvPvP_sum", UIParent)
    f:SetSize(286, 88)
    f:SetPoint("TOP", UIParent, "TOP", 0, -210)
    f:SetFrameStrata("DIALOG")
    local bdr = f:CreateTexture(nil, "BACKGROUND", nil, -1)
    bdr:SetTexture(WHITE); bdr:SetAllPoints(f); bdr:SetVertexColor(0.45, 0.42, 0.32, 0.8)
    local bg = f:CreateTexture(nil, "BACKGROUND", nil, 0)
    bg:SetTexture(WHITE); bg:SetPoint("TOPLEFT", f, "TOPLEFT", 1, -1); bg:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -1, 1)
    bg:SetVertexColor(0.05, 0.06, 0.08, 0.94)
    local top = tex(f, "ARTWORK", 1, 0.82, 0, 0.85)
    top:SetPoint("TOPLEFT", f, "TOPLEFT", 1, -1)
    top:SetPoint("TOPRIGHT", f, "TOPRIGHT", -1, -1)
    top:SetHeight(2)
    local title = fs(f, "GameFontNormal")
    title:SetPoint("TOPLEFT", f, "TOPLEFT", 10, -10)
    title:SetPoint("TOPRIGHT", f, "TOPRIGHT", -10, -10)
    title:SetHeight(16)
    local l1 = fs(f, "GameFontHighlightSmall")
    l1:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -6)
    l1:SetPoint("TOPRIGHT", title, "BOTTOMRIGHT", 0, -6)
    l1:SetHeight(14)
    local l2 = fs(f, "GameFontHighlightSmall")
    l2:SetPoint("TOPLEFT", l1, "BOTTOMLEFT", 0, -5)
    l2:SetPoint("TOPRIGHT", l1, "BOTTOMRIGHT", 0, -5)
    l2:SetHeight(14)
    local l3 = fs(f, "GameFontDisableSmall")
    l3:SetPoint("TOPLEFT", l2, "BOTTOMLEFT", 0, -6)
    l3:SetPoint("TOPRIGHT", l2, "BOTTOMRIGHT", 0, -6)
    l3:SetHeight(13)
    f:EnableMouse(true)
    f:SetScript("OnMouseUp", function(self) self:Hide() end)
    f:Hide()
    f.title, f.l1, f.l2, f.l3 = title, l1, l2, l3
    U.sumCard = f
    return f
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
    if won then d.wins = (d.wins or 0) + 1 end
    d.secs = (d.secs or 0) + math.floor(dur)
    if not M.Get("stats") then return end
    local f = ensureSumCard()
    f.title:SetText(string.format(L("战场结束：%s（用时 %s）", "Match Over: %s (%s)"), won and L("|cff44ff55胜利|r", "|cff44ff55Victory|r") or L("|cffff5544失败|r", "|cffff5544Defeat|r"), mmss(dur)))
    local repTxt = (M.map == "AV" and (U.mRep or 0) > 0) and string.format(L(" · 声望 +%d", " · Rep +%d"), U.mRep) or ""
    f.l1:SetText(string.format(L("本场：荣誉 +%d · 击杀 %d%s", "Match: Honor +%d · HK %d%s"), U.mHonor or 0, U.mHK or 0, repTxt))
    local hph = d.secs > 0 and math.floor((d.honor or 0) * 3600 / d.secs) or 0
    f.l2:SetText(string.format(L("今日：%d 胜 %d 场 · 荣誉 %d · %d/小时", "Today: %d/%d W · %d Honor · %d/hr"), d.wins or 0, d.games or 0, d.honor or 0, hph))
    f.l3:SetText(L("点击关闭（8 秒后自动收起）", "Click to close (auto-hides in 8 s)"))
    f:Show()
    if C_Timer and C_Timer.After then C_Timer.After(8, function() if U.sumCard then U.sumCard:Hide() end end) end
end

function U.StatsLines()
    if not M.Get("stats") then return nil end
    local out = {}
    local dur = math.max(1, now() - (U.mStart or now()))
    local d = daily()
    local totalSecs = (d.secs or 0) + dur
    local hph = totalSecs >= 60 and math.floor((d.honor or 0) * 3600 / totalSecs) or 0
    local right = hph > 0 and string.format("%d/h", hph) or mmss(dur)
    out[#out + 1] = { string.format(L("荣誉 +%d（今日 %d）", "Honor +%d (today %d)"), U.mHonor or 0, d.honor or 0), right, 1, 0.85, 0.35 }
    if M.map == "AV" then
        local rname, stand, bmin, bmax, val = U.ReadAVRep()
        if val then
            local gained = U.mRep0 and math.max(U.mRep or 0, val - U.mRep0) or (U.mRep or 0)
            local toEx = math.max(0, 42000 - val)
            local stName = STANDINGS[stand] or ""
            local left = toEx == 0 and L("已崇拜", "Exalted") or string.format(L("距崇拜 %d", "%d to Exalted"), toEx)
            if gained > 0 and toEx > 0 then
                left = string.format(L("差%d(约%d场)", "%d(~%dg)"), toEx, math.max(1, math.ceil(toEx / gained)))
            end
            out[#out + 1] = { string.format("%s %s +%d", rname or L("奥山声望", "AV Rep"), stName, gained), left, 0.35, 0.95, 0.55 }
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
    if U.rbar then U.rbar:Hide() end
    if U.cbtns and M.boxes and M.boxes.callout then M.boxes.callout:Hide() end
end
function U.Tick()
    U.TickRes()
    U.CheckWinner()
    U.UpdateCalloutTitle()
end
