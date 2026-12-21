-- 12-18 奥山纵版战术拓扑图（精简版 REPorter，0 外部依赖）：
--   · 南北纵版 17 个据点一目了然：阵营色块 + 争夺脉冲 + 剩余倒计时 + 我方 40 人实时兵力分布徽章（C_Map.GetPlayerMapPosition 读 raid1..40 合法坐标）
--   · 左键节点 = 手动往战场频道一键报点（绝不自动发言、不带插件名）；右键节点 = 原生地图打标导航（C_Map.SetUserWaypoint）
local _, ns = ...; ns = _G.GearInsightForever or ns
local A = ns.PvPAV
if not A or A.LayoutMap then return end
local L = function(cn, en) return ns.L and ns.L(cn, en) or cn end
local WHITE = "Interface\\Buttons\\WHITE8X8"
local function secret(v) return v ~= nil and issecretvalue ~= nil and issecretvalue(v) end
local function num(v) return type(v) == "number" and not secret(v) end

-- 17 个奥山据点（对应 M.BASEDEF.AV 序号 1..17）：
--   { key, shortCN, shortEN, col(1左/2中/3右), row(1..9南北层，绝对零重叠), mx(标准奥山地图 x), my(标准奥山地图 y) }
A.NODES = {
    { 1,  "雷矛急救", "Aid St",   2, 1, 0.435, 0.145 },
    { 8,  "北碉堡",   "N Bunk",   1, 2, 0.455, 0.165 },
    { 9,  "南碉堡",   "S Bunk",   3, 2, 0.440, 0.215 },
    { 16, "深铁矿洞", "Irondeep", 1, 3, 0.365, 0.125 },
    { 2,  "雷矛墓地", "SP GY",    2, 3, 0.442, 0.265 },
    { 10, "冰翼碉堡", "IW Bunk",  1, 4, 0.460, 0.355 },
    { 3,  "石炉墓地", "SH GY",    3, 4, 0.470, 0.385 },
    { 11, "石炉碉堡", "SH Bunk",  2, 5, 0.488, 0.425 },
    { 4,  "雪落墓地", "Snowfall", 1, 6, 0.448, 0.520 },
    { 5,  "冰血墓地", "IB GY",    3, 6, 0.495, 0.625 },
    { 12, "冰血哨塔", "IB Tow",   1, 7, 0.515, 0.655 },
    { 13, "哨塔高地", "Tow Pt",   3, 7, 0.530, 0.680 },
    { 6,  "霜狼墓地", "FW GY",    2, 8, 0.492, 0.785 },
    { 17, "冷齿矿洞", "Coldtth",  3, 8, 0.560, 0.875 },
    { 15, "西霜狼塔", "W FW",     1, 9, 0.482, 0.840 },
    { 7,  "霜狼救济", "FW Hut",   2, 9, 0.478, 0.885 },
    { 14, "东霜狼塔", "E FW",     3, 9, 0.505, 0.835 },
}

A.forces = {}      -- [baseKey] = 附近活着的我方人数
A.forceCls = {}    -- [baseKey] = { WARRIOR = n, MAGE = m, ... }
A.zones = { front = 0, mid = 0, back = 0, total = 0 } -- #3 前/中/后 兵力分布
A.forcesMode = nil -- "map" = 全图坐标有效；"local" = 12.0 战场封全图坐标，仅统计你当前点周围可见队友
A.myNodeKey = nil  -- 玩家当前所在的据点序号（1..17）

local CLS_CN = {
    WARRIOR = "战", PALADIN = "骑", HUNTER = "猎", ROGUE = "贼", PRIEST = "牧",
    SHAMAN = "萨", MAGE = "法", WARLOCK = "术", DRUID = "德",
}
local function addCls(key, u)
    if not (key and UnitClass) then return end
    local ok, _, cls = pcall(UnitClass, u)
    if not (ok and type(cls) == "string" and not secret(cls) and cls ~= "") then return end
    local t = A.forceCls[key]
    if not t then t = {}; A.forceCls[key] = t end
    t[cls] = (t[cls] or 0) + 1
end
local function fmtCls(key)
    local t = A.forceCls and A.forceCls[key]
    if not t then return nil end
    local arr = {}
    for cls, c in pairs(t) do arr[#arr + 1] = { cls = cls, c = c } end
    if #arr == 0 then return nil end
    table.sort(arr, function(a, b) return a.c > b.c end)
    local parts = {}
    for i = 1, math.min(4, #arr) do
        local lb = (ns.L and ns.L(CLS_CN[arr[i].cls] or arr[i].cls, arr[i].cls:sub(1, 3))) or (CLS_CN[arr[i].cls] or arr[i].cls)
        parts[#parts + 1] = lb .. "×" .. arr[i].c
    end
    return table.concat(parts, " ")
end

local function nodeXY(nd)
    local M = A.M
    local b = M and M.bases and M.bases[nd[1]]
    if b and b.px and b.py then return b.px, b.py end
    return nd[6], nd[7]
end

local function nearestKey(px, py, maxD2)
    local best, bd2
    for _, nd in ipairs(A.NODES) do
        local nx, ny = nodeXY(nd)
        local dx, dy = px - nx, py - ny
        local d2 = dx * dx + dy * dy
        if (not maxD2 or d2 <= maxD2) and (not bd2 or d2 < bd2) then best, bd2 = nd[1], d2 end
    end
    return best
end

function A.NearestBase()
    if A.myNodeKey and A.M and A.M.bases and A.M.bases[A.myNodeKey] then return A.M.bases[A.myNodeKey] end
    if not (C_Map and C_Map.GetBestMapForUnit and C_Map.GetPlayerMapPosition) then return nil end
    local okm, mid = pcall(C_Map.GetBestMapForUnit, "player")
    if not okm or not num(mid) then return nil end
    local okp, pos = pcall(C_Map.GetPlayerMapPosition, mid, "player")
    if not okp or not pos or not pos.GetXY then return nil end
    local ok2, px, py = pcall(pos.GetXY, pos)
    if not ok2 or not num(px) or not num(py) or (px == 0 and py == 0) then return nil end
    local k = nearestKey(px, py, 0.02)
    return k and A.M and A.M.bases and A.M.bases[k] or nil
end

-- 每秒扫描兵力：① 若客户端开放战场坐标，用 C_Map.GetPlayerMapPosition 统计全图 40 人；
-- ② 12.0 战场若封了坐标（返回 nil / 保密值），自动降级为：用 GetSubZoneText 认出你当前据点 + UnitIsVisible 统计你身边可见活队友（绝不显示误导性的假 0 人）
function A.ScanForces()
    A.forces = {}
    A.forceCls = {}
    A.zones = { front = 0, mid = 0, back = 0, total = 0 }
    A.forcesMode = nil
    A.myNodeKey = nil
    local okN, n = pcall(GetNumGroupMembers)
    local raid = IsInRaid and IsInRaid()
    local units = {}
    if okN and num(n) and n > 0 and raid then
        for i = 1, math.min(40, n) do units[i] = "raid" .. i end
    else
        units[1] = "player"
    end
    local myFac = A.M and A.M.MyFaction and A.M.MyFaction() or "Alliance"
    -- 先试全图坐标
    if C_Map and C_Map.GetBestMapForUnit and C_Map.GetPlayerMapPosition then
        local okm, mid = pcall(C_Map.GetBestMapForUnit, "player")
        if okm and num(mid) then
            local R2 = 0.11 * 0.11
            local gotAny = false
            for _, u in ipairs(units) do
                local okd, dead = pcall(UnitIsDeadOrGhost, u)
                if not (okd and dead and not secret(dead)) then
                    local okp, pos = pcall(C_Map.GetPlayerMapPosition, mid, u)
                    if okp and pos and not secret(pos) and pos.GetXY then
                        local ok2, px, py = pcall(pos.GetXY, pos)
                        if ok2 and num(px) and num(py) and not (px == 0 and py == 0) then
                            gotAny = true
                            -- #3 前/中/后分区：联盟北→南推（py>=0.63前 / 0.33..0.63中 / <0.33后），部落相反
                            local z
                            if py >= 0.63 then z = (myFac == "Alliance") and "front" or "back"
                            elseif py < 0.33 then z = (myFac == "Alliance") and "back" or "front"
                            else z = "mid" end
                            A.zones[z] = A.zones[z] + 1
                            A.zones.total = A.zones.total + 1
                            local k = nearestKey(px, py, R2)
                            if k then
                                A.forces[k] = (A.forces[k] or 0) + 1
                                addCls(k, u)
                                if u == "player" or (UnitIsUnit and select(2, pcall(UnitIsUnit, u, "player"))) then A.myNodeKey = k end
                            end
                        end
                    end
                end
            end
            if gotAny then A.forcesMode = "map"; return end
        end
    end
    -- 降级模式：12.0 战场内坐标被暴雪锁定 → 读你当前子区域 + 周围可见存活队友数
    local sz = (A.M and A.M.Util and A.M.Util.SubZone and A.M.Util.SubZone()) or ""
    if sz == "" and GetSubZoneText then local ok, s = pcall(GetSubZoneText); if ok and type(s) == "string" and not secret(s) then sz = s end end
    local myK = sz ~= "" and A.M and A.M.BaseKey and A.M.BaseKey(sz, "AV") or nil
    if myK then
        A.myNodeKey = myK
        local vis = 0
        for _, u in ipairs(units) do
            local okd, dead = pcall(UnitIsDeadOrGhost, u)
            if not (okd and dead and not secret(dead)) then
                if u == "player" then
                    vis = vis + 1
                    addCls(myK, u)
                elseif UnitIsVisible then
                    local okv, v = pcall(UnitIsVisible, u)
                    if okv and v and not secret(v) then vis = vis + 1; addCls(myK, u) end
                end
            end
        end
        if vis > 0 then A.forces[myK] = vis; A.forcesMode = "local" end
    end
end

-- 给某个奥山坐标打原生地图钉（右键导航）
function A.PinCoord(px, py, label)
    if not (C_Map and C_Map.GetBestMapForUnit and C_Map.SetUserWaypoint and UiMapPoint and UiMapPoint.CreateFromCoordinates) then
        if A.M then A.M.Print(string.format("%s (%.1f, %.1f)", label or "", (px or 0) * 100, (py or 0) * 100)) end
        return false
    end
    local okm, mid = pcall(C_Map.GetBestMapForUnit, "player")
    if not okm or not num(mid) then return false end
    local ok = pcall(C_Map.SetUserWaypoint, UiMapPoint.CreateFromCoordinates(mid, px, py))
    if ok and C_SuperTrack and C_SuperTrack.SetSuperTrackedUserWaypoint then pcall(C_SuperTrack.SetSuperTrackedUserWaypoint, true) end
    if ok and A.M then A.M.Print(string.format(L("已在地图标记：%s (%.1f, %.1f)", "Map pin set: %s (%.1f, %.1f)"), label or "", px * 100, py * 100)) end
    return ok
end

-- ---------- 拓扑图 UI（9 层 × 3 列绝对零重叠网格 + 精致空心 1px 细边框）----------
local NW, NH = 74, 31
local COL_X = { 6, 88, 170 }
local ROW_STEP = 35
local TOP_PAD, BOT_PAD = 22, 42
local MW = 250
local MH = TOP_PAD + 9 * ROW_STEP + BOT_PAD
A.mapBtns = {}

local function fs(parent)
    local s = parent:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    s:SetJustifyH("CENTER")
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

function A.LayoutMap(show)
    local M = A.M
    if not (M and M.Box) then return end
    local f = M.Box("avmap", L("奥山拓扑图", "AV Tactical Map"))
    if not show then f:Hide(); return end
    if not A.mapBg then
        local bg = tex(f, "BACKGROUND", 0.03, 0.04, 0.06, 0.88)
        bg:SetAllPoints(f)
        -- 中轴参考线（南北大路）
        local road = tex(f, "BORDER", 0.38, 0.42, 0.50, 0.30)
        road:SetPoint("TOP", f, "TOP", 0, -TOP_PAD)
        road:SetPoint("BOTTOM", f, "BOTTOM", 0, BOT_PAD)
        road:SetWidth(2)
        -- 顶部联盟将军横标 / 底部部落将军横标
        local topBar = tex(f, "ARTWORK", 0.09, 0.22, 0.48, 0.90)
        topBar:SetPoint("TOPLEFT", f, "TOPLEFT", 2, -2); topBar:SetPoint("TOPRIGHT", f, "TOPRIGHT", -2, -2); topBar:SetHeight(16)
        local topTxt = fs(f)
        topTxt:SetPoint("CENTER", topBar, "CENTER", 0, 0); topTxt:SetWidth(MW - 8)
        local botBar = tex(f, "ARTWORK", 0.46, 0.10, 0.10, 0.90)
        botBar:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", 2, 22); botBar:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -2, 22); botBar:SetHeight(16)
        local botTxt = fs(f)
        botTxt:SetPoint("CENTER", botBar, "CENTER", 0, 0); botTxt:SetWidth(MW - 8)
        -- #3 底部前/中/后兵力分布条（左键复制温和集结提醒，绝不点名个人）
        local zb = CreateFrame("Button", "GIFvPvPAVZoneBar", f)
        zb:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", 2, 2); zb:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -2, 2); zb:SetHeight(18)
        local zbg = tex(zb, "BACKGROUND", 0.07, 0.09, 0.13, 0.94)
        zbg:SetAllPoints(zb)
        local zhl = tex(zb, "HIGHLIGHT", 1, 1, 1, 0.10)
        zhl:SetAllPoints(zb)
        local ztxt = fs(zb)
        ztxt:SetPoint("CENTER", zb, "CENTER", 0, 0); ztxt:SetWidth(MW - 10)
        zb.bg, zb.txt = zbg, ztxt
        zb:SetScript("OnClick", function()
            local M_ = A.M
            if not (M_ and M_.SendBG) then return end
            local z = A.zones
            if z and (z.total or 0) > 0 then
                local tail = (z.back >= 8 and z.back > z.front) and L("，请后场队友注意前压或支援关键点！", " - please reinforce front/key objectives!") or L("，大团注意抱团推进！", " - stay grouped!")
                M_.SendBG(string.format(L("兵力分布：前线 %d · 中场 %d · 后场 %d%s", "Forces: Front %d · Mid %d · Back %d%s"), z.front, z.mid, z.back, tail))
            elseif A.forcesMode == "local" and A.myNodeKey and A.forces[A.myNodeKey] then
                local b = M_.bases and M_.bases[A.myNodeKey]
                M_.SendBG(string.format(L("%s 当前周边可见队友 %d 人", "%s has %d visible allies nearby"), b and b.name or L("当前据点", "Current base"), A.forces[A.myNodeKey]))
            end
        end)
        zb:SetScript("OnEnter", function(self)
            if not GameTooltip then return end
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:AddLine(L("前 / 中 / 后 兵力分布", "Front / Mid / Back Force Split"), 1, 0.85, 0.25)
            GameTooltip:AddLine(L("前线：敌方半场 · 中场：石炉/雪落/冰血 · 后场：我方大本营", "Front: enemy half · Mid: center · Back: home base"), 0.85, 0.9, 0.95, true)
            GameTooltip:AddLine(L("左键：复制兵力分布集结提醒到战场频道（不点名个人）", "Left-click: copy rally summary to BG chat"), 0.65, 0.65, 0.65)
            GameTooltip:Show()
        end)
        zb:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
        A.mapBg, A.topBar, A.topTxt, A.botBar, A.botTxt, A.zoneBtn = bg, topBar, topTxt, botBar, botTxt, zb
    end
    for idx, nd in ipairs(A.NODES) do
        local btn = A.mapBtns[idx]
        if not btn then
            btn = CreateFrame("Button", "GIFvPvPAVNode_" .. nd[1], f)
            btn:SetSize(NW, NH)
            btn:RegisterForClicks("LeftButtonUp", "RightButtonUp")
            local edge = btn:CreateTexture(nil, "BACKGROUND", nil, -1)
            edge:SetTexture(WHITE)
            edge:SetPoint("TOPLEFT", btn, "TOPLEFT", -1, 1)
            edge:SetPoint("BOTTOMRIGHT", btn, "BOTTOMRIGHT", 1, -1)
            local bg = btn:CreateTexture(nil, "BACKGROUND", nil, 0)
            bg:SetTexture(WHITE)
            bg:SetAllPoints(btn)
            local hl = tex(btn, "HIGHLIGHT", 1, 1, 1, 0.14)
            hl:SetAllPoints(btn)
            local t1 = fs(btn)
            t1:SetPoint("TOP", btn, "TOP", 0, -2)
            t1:SetWidth(NW - 4)
            local t2 = fs(btn)
            t2:SetPoint("BOTTOM", btn, "BOTTOM", 0, 2)
            t2:SetWidth(NW - 4)
            -- #10 右上角独立兵力角标（×N，不挤占倒计时文字）
            local badge = CreateFrame("Frame", nil, btn)
            badge:SetSize(24, 12)
            badge:SetPoint("TOPRIGHT", btn, "TOPRIGHT", 3, 3)
            badge:SetFrameLevel((btn.GetFrameLevel and btn:GetFrameLevel() or 1) + 2)
            local bbg = tex(badge, "BACKGROUND", 0.05, 0.30, 0.14, 0.95)
            bbg:SetAllPoints(badge)
            local btxt = fs(badge)
            btxt:SetAllPoints(badge)
            btxt:SetTextColor(0.45, 1, 0.58)
            badge:Hide()
            btn.bg, btn.edge, btn.t1, btn.t2, btn.nd, btn.badge, btn.cnt = bg, edge, t1, t2, nd, badge, btxt
            btn:SetScript("OnClick", function(self, mouseBtn)
                local M_ = A.M
                if not M_ then return end
                local key = self.nd[1]
                local b = M_.bases and M_.bases[key]
                local nm = b and b.name or L(self.nd[2], self.nd[3])
                if mouseBtn == "RightButton" then
                    local px, py = nodeXY(self.nd)
                    A.PinCoord(px, py, nm)
                elseif M_.SendBG then
                    local tm = b and M_.BaseTimer and M_.BaseTimer(b)
                    local cnt = A.forces[key] or 0
                    local tail = cnt > 0 and string.format(L("（附近我方 %d 人）", " (%d allies)"), cnt) or ""
                    local msg
                    if tm then
                        local left = math.max(0, tm.endAt - M_.Now())
                        msg = string.format(L("%s 还有 %s%s，注意支援！", "%s %s left%s!"), nm, M_.MMSS(left), tail)
                    else
                        msg = string.format(L("%s 请求支援%s！", "%s needs help%s!"), nm, tail)
                    end
                    M_.SendBG(msg)
                end
            end)
            btn:SetScript("OnEnter", function(self)
                if not GameTooltip or not A.M then return end
                local key = self.nd[1]
                local b = A.M.bases and A.M.bases[key]
                local nm = b and b.name or L(self.nd[2], self.nd[3])
                GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
                GameTooltip:AddLine(nm .. (A.myNodeKey == key and L("（你在此处）", " (You)") or ""), 1, 0.82, 0)
                local cnt = A.forces[key] or 0
                if A.forcesMode == "map" then
                    GameTooltip:AddLine(string.format(L("附近我方兵力：%d 人", "Nearby allies: %d"), cnt), 0.75, 0.9, 1)
                elseif cnt > 0 then
                    GameTooltip:AddLine(string.format(L("周围可见活队友：%d 人（12.0 战场封全图坐标，仅统计本点）", "Visible allies here: %d (12.0 hides remote coords)"), cnt), 0.45, 1, 0.55)
                end
                local clsStr = fmtCls(key)
                if clsStr then GameTooltip:AddLine(L("附近职业：", "Classes: ") .. clsStr, 0.82, 0.95, 0.82) end
                local tm = b and A.M.BaseTimer and A.M.BaseTimer(b)
                if tm then
                    GameTooltip:AddLine(string.format(L("剩余倒计时：%s", "Time left: %s"), A.M.MMSS(math.max(0, tm.endAt - A.M.Now()))), 1, 0.85, 0.3)
                end
                -- #10 节点本场变迁历史
                local hist = A.M.baseHist and A.M.baseHist[key]
                if hist and #hist > 0 then
                    GameTooltip:AddLine(L("本场变迁历史：", "Match history:"), 1, 0.82, 0.35)
                    for _, ev in ipairs(hist) do
                        local cr, cg, cb = 0.78, 0.82, 0.88
                        if ev.side == "Alliance" or ev.side == "Horde" then cr, cg, cb = A.M.FRGB(ev.side)
                        elseif ev.side == "dead" then cr, cg, cb = 0.58, 0.58, 0.60 end
                        local tmStr = A.M.MMSS and A.M.MMSS(ev.sec or 0) or "0:00"
                        GameTooltip:AddLine(string.format("  %s  %s", tmStr, ev.text or ""), cr, cg, cb)
                    end
                end
                GameTooltip:AddLine(L("左键：一键报点该据点 · 右键：地图打标导航", "Left: callout in BG chat · Right: set map pin"), 0.65, 0.65, 0.65)
                GameTooltip:Show()
            end)
            btn:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
            A.mapBtns[idx] = btn
        end
        local x = COL_X[nd[4]] or 84
        local y = TOP_PAD + (nd[5] - 1) * ROW_STEP
        btn:ClearAllPoints()
        btn:SetPoint("TOPLEFT", f, "TOPLEFT", x, -y)
        btn:Show()
    end
    f:SetSize(MW, MH)
    f:SetScale((M.Get("scale") or 1) * (M.Get("tscale") or 1))
    if M.PlaceBox then M.PlaceBox("avmap") end
    f:Show()
    A.DrawMap()
end

function A.DrawMap()
    local M = A.M
    local f = M and M.boxes and M.boxes.avmap
    if not (f and f:IsShown()) then return end
    local t = M.Now()
    -- 更新南北双将军横标（含实时血量与遇袭闪烁）
    if A.topTxt then
        local vh = A.hp and A.hp.vanndar
        local vAtk = A.genAt and A.genAt.Alliance and (t - A.genAt.Alliance) < 30
        local vTxt = L("▲ 范达尔·雷矛", "▲ Vanndar")
        if vh and (t - vh.at) < 30 then vTxt = vTxt .. string.format("  %d%%", math.floor(vh.pct * 100 + 0.5))
        elseif vAtk then vTxt = vTxt .. L("  遇袭!", "  ATK!") end
        A.topTxt:SetText(vTxt)
        A.topTxt:SetTextColor(vAtk and 1 or 0.82, vAtk and 0.9 or 0.92, vAtk and 0.3 or 1)
    end
    if A.botTxt then
        local dh = A.hp and A.hp.drek
        local dAtk = A.genAt and A.genAt.Horde and (t - A.genAt.Horde) < 30
        local dTxt = L("▼ 德雷克塔尔", "▼ Drek'Thar")
        if dh and (t - dh.at) < 30 then dTxt = dTxt .. string.format("  %d%%", math.floor(dh.pct * 100 + 0.5))
        elseif dAtk then dTxt = dTxt .. L("  遇袭!", "  ATK!") end
        A.botTxt:SetText(dTxt)
        A.botTxt:SetTextColor(1, dAtk and 0.92 or 0.84, dAtk and 0.3 or 0.84)
    end
    for idx, nd in ipairs(A.NODES) do
        local btn = A.mapBtns[idx]
        if btn then
            local key = nd[1]
            local b = M.bases and M.bases[key]
            local st = b and b.st or "N"
            local tm = b and M.BaseTimer and M.BaseTimer(b)
            local cnt = A.forces[key] or 0
            btn.t1:SetText((A.myNodeKey == key and "★" or "") .. L(nd[2], nd[3]))
            if st == "A" then
                btn.bg:SetVertexColor(0.06, 0.14, 0.30, 0.94)
                btn.edge:SetVertexColor(0.25, 0.55, 1, 0.92)
                btn.t1:SetTextColor(0.62, 0.82, 1)
            elseif st == "H" then
                btn.bg:SetVertexColor(0.28, 0.07, 0.07, 0.94)
                btn.edge:SetVertexColor(1, 0.28, 0.28, 0.92)
                btn.t1:SetTextColor(1, 0.65, 0.65)
            elseif st == "Acap" or st == "Hcap" then
                local cr, cg, cb = M.FRGB(st == "Acap" and "Alliance" or "Horde")
                local pulse = 0.60 + 0.40 * math.abs(math.sin(t * 3.5))
                btn.bg:SetVertexColor(cr * 0.24, cg * 0.24, cb * 0.24, 0.95)
                btn.edge:SetVertexColor(1, 0.85, 0.18, pulse)
                btn.t1:SetTextColor(1, 0.96, 0.78)
            elseif st == "dead" then
                btn.bg:SetVertexColor(0.08, 0.08, 0.09, 0.82)
                btn.edge:SetVertexColor(0.32, 0.32, 0.35, 0.60)
                btn.t1:SetTextColor(0.45, 0.45, 0.48)
            else
                btn.bg:SetVertexColor(0.11, 0.12, 0.14, 0.90)
                btn.edge:SetVertexColor(0.50, 0.52, 0.56, 0.70)
                btn.t1:SetTextColor(0.80, 0.82, 0.85)
            end
            local sub = ""
            if tm then
                local left = math.max(0, tm.endAt - t)
                sub = (tm.est and "~" or "") .. M.MMSS(left)
                btn.t2:SetTextColor(1, 0.88, 0.28)
            elseif st == "Acap" or st == "Hcap" then
                sub = L("争夺中", "Cap")
                btn.t2:SetTextColor(1, 0.85, 0.3)
            elseif st == "dead" then
                sub = L("已毁", "Dead")
                btn.t2:SetTextColor(0.48, 0.48, 0.50)
            else
                sub = (st == "A" and L("联盟", "A")) or (st == "H" and L("部落", "H")) or L("中立", "N")
                btn.t2:SetTextColor(0.58, 0.62, 0.68)
            end
            btn.t2:SetText(sub)
            -- #10 独立右上角兵力角标（×N），和倒计时彻底分离，永不截断
            if btn.badge and btn.cnt then
                if cnt > 0 then
                    btn.cnt:SetText("×" .. cnt)
                    btn.badge:Show()
                else
                    btn.badge:Hide()
                end
            end
        end
    end
    -- #3 更新底部前/中/后兵力分布条
    if A.zoneBtn and A.zoneBtn.txt then
        local z = A.zones
        if z and (z.total or 0) > 0 then
            local warn = (z.back >= 8 and z.back > z.front)
            local s = string.format(L("兵力  前%d · 中%d · 后%d%s", "Forces  F%d · M%d · B%d%s"), z.front, z.mid, z.back, warn and L("  后场偏多!", "  Back heavy!") or "")
            A.zoneBtn.txt:SetText(s)
            if warn then
                A.zoneBtn.txt:SetTextColor(1, 0.48, 0.25)
                A.zoneBtn.bg:SetVertexColor(0.24, 0.08, 0.06, 0.94)
            else
                A.zoneBtn.txt:SetTextColor(0.68, 0.94, 0.78)
                A.zoneBtn.bg:SetVertexColor(0.07, 0.09, 0.13, 0.94)
            end
        elseif A.forcesMode == "local" and A.myNodeKey and A.forces[A.myNodeKey] then
            A.zoneBtn.txt:SetText(string.format(L("本点可见活队友：%d 人（12.0锁远端坐标）", "Visible allies here: %d"), A.forces[A.myNodeKey]))
            A.zoneBtn.txt:SetTextColor(0.55, 0.95, 0.65)
            A.zoneBtn.bg:SetVertexColor(0.07, 0.09, 0.13, 0.94)
        else
            A.zoneBtn.txt:SetText(L("前 / 中 / 后 兵力分布（等待扫描）", "Front / Mid / Back forces"))
            A.zoneBtn.txt:SetTextColor(0.62, 0.66, 0.72)
            A.zoneBtn.bg:SetVertexColor(0.07, 0.09, 0.13, 0.94)
        end
    end
end
