-- 12-03 采集点位（按需加载子插件 GearInsight_Forever_GatherPins，HOLD）：专业助手「采矿 / 草药学」推荐地图行点一下 →
--   打开世界地图切到这张图，把这张图推荐的矿 / 草的经典刷新点画成小方块（颜色同列表：红采不了 / 橙黄绿会涨 / 灰不涨）。
--   入口在 _Prof 的 PageProfAssist.lua（pinsClick：2 天内用过直接加载，否则先弹框问）；⛔ 登录不加载。
--   画法：世界地图画布（WorldMapFrame.ScrollContainer.Child / GetCanvas()）上挂一个不吃鼠标的框，贴图池复用；
--   只在地图开着、且当前图 = 目标图时显示；换图隐藏、切回来再显示；关地图清掉（下次再点行重新标）。
--   地图接口一律存在性判断 + pcall（《无限》1.60.1 是经典引擎新客户端，世界地图是 MapCanvas 那套）。
--   装了 TomTom：只给离玩家最近的一个点加路点（不在这张图 = 第一个点）。
-- 12-03 常驻小窗（用户截图「设计个窗口可以常驻，可以缩小，可以放大，现在关了就没了」）：点推荐地图行不再去开世界地图
--   （全屏挡操作，一关点就没了），改成自己的小窗（见下「常驻小窗」）；世界地图上的点留着，关了地图再开还在，点小窗「×」才清。
local _, ns = ...; ns = _G.GearInsightForever or ns

local GP = { pins = {}, cur = nil }

local B64 = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-_"
local DEC = {}
for i = 1, #B64 do DEC[B64:byte(i)] = i - 1 end

-- 一串 → {{x, y}, …}（0–100）
function GP.Decode(s)
    local out = {}
    if type(s) ~= "string" then return out end
    for i = 1, #s - 3, 4 do
        local a, b, c, d = s:byte(i, i + 3)
        out[#out + 1] = { (DEC[a] * 64 + DEC[b]) / 10, (DEC[c] * 64 + DEC[d]) / 10 }
    end
    return out
end

function GP.Points(ui, en)
    local m = ns.GatherPinsData and ns.GatherPinsData[ui]
    return GP.Decode(m and m[en])
end

-- 12-03 用户「而且看不出来是什么矿石」「能标记吗」：点不再是纯色方块，画成这种矿 / 草的物品图标，外圈一圈颜色 = 列表里的颜色
--   （红采不了 / 橙黄绿会涨 / 灰不涨）；小窗底下图例带图标 + 名字，鼠标移到小窗里的点上出名字和需要的技能。
--   图标按采出来的物品 ID 现取（GetItemIconByID 不用等缓存）；取不到 = 退回纯色方块。
local ICON = {
    ["Copper Vein"] = 2770, ["Tin Vein"] = 2771, ["Silver Vein"] = 2775, ["Iron Deposit"] = 2772, ["Gold Vein"] = 2776,
    ["Mithril Deposit"] = 3858, ["Truesilver Deposit"] = 7911, ["Ooze Covered Truesilver Deposit"] = 7911,
    ["Small Thorium Vein"] = 10620, ["Rich Thorium Vein"] = 10620, ["Ooze Covered Rich Thorium Vein"] = 10620, ["Dark Iron Deposit"] = 11370,
    ["Peacebloom"] = 2447, ["Silverleaf"] = 765, ["Earthroot"] = 2449, ["Mageroyal"] = 785, ["Briarthorn"] = 2450, ["Stranglekelp"] = 3820,
    ["Bruiseweed"] = 2453, ["Wild Steelbloom"] = 3355, ["Kingsblood"] = 3356, ["Liferoot"] = 3357, ["Fadeleaf"] = 3818, ["Goldthorn"] = 3821,
    ["Khadgar's Whisker"] = 3358, ["Firebloom"] = 4625, ["Purple Lotus"] = 8831, ["Sungrass"] = 8838, ["Ghost Mushroom"] = 8845,
    ["Dreamfoil"] = 13463, ["Golden Sansam"] = 13464,
}
GP.ICON = ICON
local function iconOf(en)
    local id = ICON[en]
    local fn = (C_Item and C_Item.GetItemIconByID) or GetItemIcon
    if not (id and fn) then return nil end
    local ok, tex = pcall(fn, id)
    return ok and tex or nil
end

local WHITE = "Interface\\Buttons\\WHITE8x8"
local rgb
-- pt = { x, y, 颜色, 名字, 图标, 需要技能 }
local function paint(p, pt)
    if pt[5] then
        p:SetTexture(pt[5]); p:SetTexCoord(0.08, 0.92, 0.08, 0.92); p:SetVertexColor(1, 1, 1, 1)
        p.edge:SetVertexColor(rgb(pt[3]))
    else
        p:SetTexture(WHITE); p:SetTexCoord(0, 1, 0, 1); p:SetVertexColor(rgb(pt[3]))
        p.edge:SetVertexColor(0, 0, 0, 0.85)
    end
    p.gpHex, p.gpIcon = pt[3], pt[5]   -- 测试用
end

function rgb(hex)
    hex = hex or "ffffff"
    return (tonumber(hex:sub(1, 2), 16) or 255) / 255, (tonumber(hex:sub(3, 4), 16) or 255) / 255, (tonumber(hex:sub(5, 6), 16) or 255) / 255
end

local function canvas()
    local W = _G.WorldMapFrame
    if not W then return nil end
    local c = W.ScrollContainer and W.ScrollContainer.Child
    if not c and W.GetCanvas then
        local ok, v = pcall(W.GetCanvas, W)
        if ok then c = v end
    end
    return c
end

local function curMap()
    local W = _G.WorldMapFrame
    if not (W and W.GetMapID) then return nil end
    local ok, id = pcall(W.GetMapID, W)
    return ok and id or nil
end

local holder, hooked
local function onHide()
    GP.Sync()   -- 12-03 关世界地图不再清目标（用户「现在关了就没了」）：再开还在，点小窗「×」才清
end

-- 12-03 用户实测截图「怎么没看到」：点画在了，但只有没探索过的羊皮纸区域看得见 —— 已探索区域的地图贴片（探索层 pin）
--   框体层级比画布 +50 高，把点盖住了。→ 层级放到探索层之上（MapCanvas 的层级管理器能查就按它 +1，查不到就画布 +2000）
function GP.Raise(h, c)
    if not (h and h.SetFrameLevel) then return end
    local lv
    local W = _G.WorldMapFrame
    local m = W and W.GetPinFrameLevelsManager and select(2, pcall(W.GetPinFrameLevelsManager, W))
    if type(m) == "table" and m.GetValidFrameLevel then
        local ok, v = pcall(m.GetValidFrameLevel, m, "PIN_FRAME_LEVEL_MAP_EXPLORATION")
        if ok and tonumber(v) then lv = tonumber(v) + 1 end
    end
    lv = lv or (((c and c.GetFrameLevel and c:GetFrameLevel()) or 1) + 2000)
    pcall(h.SetFrameLevel, h, math.min(lv, 9000))
end

local function getHolder()
    if holder then return holder end
    local c = canvas()
    if not c then return nil end
    local h = CreateFrame("Frame", nil, c)
    h:SetAllPoints(c)
    if h.EnableMouse then h:EnableMouse(false) end
    GP.Raise(h, c)
    -- 兜底：地图开着时每 0.25 秒看一眼当前图 / 画布大小（OnMapChanged 钩不上的客户端也能跟着换图）
    h.t = 0
    h:SetScript("OnUpdate", function(self, el)
        self.t = (self.t or 0) + (el or 0)
        if self.t < 0.25 then return end
        self.t = 0
        if GP.cur then GP.Sync() end
    end)
    holder = h
    if not hooked then
        hooked = true
        local W = _G.WorldMapFrame
        if W and W.HookScript then pcall(W.HookScript, W, "OnHide", onHide) end
        if W and type(W.OnMapChanged) == "function" and hooksecurefunc then
            pcall(hooksecurefunc, W, "OnMapChanged", function() GP.Sync() end)
        end
    end
    return h
end

local function pin(i)
    local p = GP.pins[i]
    if p then return p end
    local h = holder
    p = h:CreateTexture(nil, "OVERLAY")
    p.edge = h:CreateTexture(nil, "ARTWORK")
    p.edge:SetTexture(WHITE)
    GP.pins[i] = p
    return p
end

local function hideFrom(i)
    for j = i, #GP.pins do
        local p = GP.pins[j]
        p:Hide(); p.edge:Hide()
    end
end

-- 当前状态 → 贴图：地图开着且当前图 = 目标图才显示
function GP.Sync()
    local W = _G.WorldMapFrame
    local cur = GP.cur
    local show = cur and W and W.IsShown and W:IsShown() and curMap() == cur.map
    if not show then
        hideFrom(1)
        GP.shown = 0
        return 0
    end
    local h = getHolder()
    if not h then return 0 end
    if not cur.placed then GP.Raise(h, canvas()) end   -- 地图层级可能随打开重排：每次新画一套点都重抬一次
    local c = canvas()
    local w = (c and c.GetWidth and c:GetWidth()) or 0
    local ht = (c and c.GetHeight and c:GetHeight()) or 0
    if w <= 0 then w = 1002 end
    if ht <= 0 then ht = 668 end
    if not cur.placed or cur.w ~= w or cur.h ~= ht or GP.shown ~= #cur.pts then
        local sz = math.max(11, w * 0.016)   -- 12-03 画成图标后再大一圈（纯色方块时是 0.01）
        for i, pt in ipairs(cur.pts) do
            local p = pin(i)
            p:ClearAllPoints(); p:SetSize(sz, sz)
            p:SetPoint("CENTER", c, "TOPLEFT", pt[1] / 100 * w, -pt[2] / 100 * ht)
            p.edge:ClearAllPoints(); p.edge:SetSize(sz + 3, sz + 3); p.edge:SetPoint("CENTER", p, "CENTER", 0, 0)
            paint(p, pt)
            p.gpMap = cur.map   -- 测试用
            p:Show(); p.edge:Show()
        end
        hideFrom(#cur.pts + 1)
        cur.placed, cur.w, cur.h = true, w, ht
    end
    GP.shown = #cur.pts
    return GP.shown
end

-- 玩家在这张图上的位置（0–1）；不在这张图 = nil
local function playerPos(ui)
    local px, py
    if C_Map and C_Map.GetPlayerMapPosition then
        local ok, pos = pcall(C_Map.GetPlayerMapPosition, ui, "player")
        if ok and pos then
            if pos.GetXY then px, py = pos:GetXY() else px, py = pos.x, pos.y end
        end
    end
    if not (tonumber(px) and tonumber(py)) or (px == 0 and py == 0) then return nil end
    return px, py
end

-- ===== 常驻小窗 =====
--   这张图的底图 + 点位 + 玩家箭头 + 底下一行图例（矿 / 草名，颜色同列表）。
--   标题栏拖动；「-」「+」和右下角拖拽改大小（等比）；「_」折成只剩标题栏；「x」关掉并清点位。
--   位置 / 大小 / 折叠记在 ns.db.ui.pinsWin。⛔ 不建安全框体：战斗中也能拖 / 缩放 / 关。
--   底图：C_Map.GetMapArtLayers / GetMapArtLayerTextures 的贴片 + 已探索贴片（C_MapExplorationInfo，排法同暴雪 MapExplorationPin）；
--   取不到 = 深色底，点位照画。全部画在 1002×668 的画布上再整体 SetScale，改大小不用重排。
local MAPW, MAPH, BAR = 1002, 668, 22
GP.WMIN, GP.WMAX, GP.WSTEP, GP.WDEF = 220, 1000, 90, 400
GP.wpins = {}
local win

local function winDB()
    local ui = ns.db and ns.db.ui
    if type(ui) ~= "table" then return {} end
    if type(ui.pinsWin) ~= "table" then ui.pinsWin = {} end
    return ui.pinsWin
end

local function winSize(w)
    local f, d = win, winDB()
    w = math.max(GP.WMIN, math.min(GP.WMAX, math.floor(tonumber(w) or tonumber(d.w) or GP.WDEF)))
    d.w = w
    if not f then return w end
    local s = w / MAPW
    f:SetSize(w + 2, d.fold and (BAR + 1) or (BAR + 1 + w * MAPH / MAPW))
    f.cv:SetScale(s)
    if d.fold then f.body:Hide(); f.grip:Hide() else f.body:Show(); f.grip:Show() end
    local sz = math.max(9, w * 0.024) / s
    for _, p in ipairs(GP.wpins) do p:SetSize(sz, sz); p.edge:SetSize(sz + 3 / s, sz + 3 / s) end
    f.me:SetSize(26 / s, 26 / s)
    f.legend:SetWidth(w - 10)
    f.pinSz, f.s = sz, s
    return w
end

local function winPlace()
    local f, d = win, winDB()
    local x, y = tonumber(d.x), tonumber(d.y)
    if not (x and y) then
        x = (tonumber(UIParent:GetWidth()) or 1024) - (tonumber(d.w) or GP.WDEF) - 320
        y = (tonumber(UIParent:GetHeight()) or 768) - 150
    end
    f:ClearAllPoints()
    f:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", x, y)
end

local function cursorX()
    local x = GetCursorPosition and GetCursorPosition()
    local es = tonumber(UIParent:GetEffectiveScale()) or 1
    return tonumber(x) and x / (es > 0 and es or 1) or nil
end

-- 玩家箭头：0.1 秒跟一次；不在这张图 / 折叠着 = 不画
function GP.Me()
    local f, cur = win, GP.wcur
    if not (f and cur) or winDB().fold then return end
    local px, py = playerPos(cur.map)
    if not px then f.me:Hide(); return end
    f.me:ClearAllPoints()
    f.me:SetPoint("CENTER", f.cv, "TOPLEFT", px * MAPW, -py * MAPH)
    local fc = GetPlayerFacing and GetPlayerFacing()
    if fc and f.me.SetRotation then pcall(f.me.SetRotation, f.me, fc) end
    f.me:Show()
end

local function winBuild()
    if win then return win end
    local f = CreateFrame("Frame", nil, UIParent, BackdropTemplateMixin and "BackdropTemplate" or nil)
    win = f
    f:SetFrameStrata("MEDIUM")
    f:SetClampedToScreen(true)
    f:SetMovable(true)
    f:EnableMouse(true)
    if f.SetBackdrop then
        f:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\Buttons\\WHITE8x8", edgeSize = 1 })
        f:SetBackdropColor(0.04, 0.06, 0.1, 0.92); f:SetBackdropBorderColor(1, 0.82, 0.2, 0.7)
    end
    local bar = CreateFrame("Frame", nil, f)
    bar:SetPoint("TOPLEFT", 1, -1); bar:SetPoint("TOPRIGHT", -1, -1); bar:SetHeight(BAR - 1)
    bar:EnableMouse(true)
    bar:RegisterForDrag("LeftButton")
    bar:SetScript("OnDragStart", function() f:StartMoving() end)
    bar:SetScript("OnDragStop", function()
        f:StopMovingOrSizing()
        local d = winDB()
        d.x, d.y = tonumber(f:GetLeft()), tonumber(f:GetTop())
        winPlace()   -- 拖完锚点会被客户端改掉：重新锚回左上角，改大小才是往右下长
    end)
    f.bar = bar
    f.close = ns.Button(bar, "x", 20, 18, function() GP.Clear() end)
    f.close:SetPoint("RIGHT", bar, "RIGHT", -2, 0)
    f.plus = ns.Button(bar, "+", 20, 18, function() winSize((winDB().w or GP.WDEF) + GP.WSTEP) end)
    f.plus:SetPoint("RIGHT", f.close, "LEFT", -2, 0)
    f.minus = ns.Button(bar, "-", 20, 18, function() winSize((winDB().w or GP.WDEF) - GP.WSTEP) end)
    f.minus:SetPoint("RIGHT", f.plus, "LEFT", -2, 0)
    f.foldBtn = ns.Button(bar, "_", 20, 18, function()
        local d = winDB()
        d.fold = not d.fold or nil
        winSize()
        GP.Me()
    end)
    f.foldBtn:SetPoint("RIGHT", f.minus, "LEFT", -2, 0)
    f.title = bar:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    f.title:SetPoint("LEFT", bar, "LEFT", 6, 0); f.title:SetPoint("RIGHT", f.foldBtn, "LEFT", -4, 0)
    f.title:SetJustifyH("LEFT")
    if f.title.SetWordWrap then f.title:SetWordWrap(false) end

    local body = CreateFrame("Frame", nil, f)
    body:SetPoint("TOPLEFT", 1, -BAR); body:SetPoint("BOTTOMRIGHT", -1, 1)
    if body.SetClipsChildren then body:SetClipsChildren(true) end
    f.body = body
    local cv = CreateFrame("Frame", nil, body)
    cv:SetSize(MAPW, MAPH); cv:SetPoint("TOPLEFT", body, "TOPLEFT", 0, 0)
    f.cv = cv
    f.bg = cv:CreateTexture(nil, "BACKGROUND")
    f.bg:SetAllPoints(cv); f.bg:SetTexture("Interface\\Buttons\\WHITE8x8"); f.bg:SetVertexColor(0.07, 0.08, 0.1, 1)
    f.tiles = {}
    f.me = cv:CreateTexture(nil, "OVERLAY", nil, 7)
    f.me:SetTexture("Interface\\Minimap\\MinimapArrow"); f.me:Hide()
    local top = CreateFrame("Frame", nil, body)
    top:SetAllPoints(body)
    top:SetFrameLevel((tonumber(cv:GetFrameLevel()) or 1) + 5)
    f.legend = top:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    f.legend:SetPoint("BOTTOMLEFT", top, "BOTTOMLEFT", 5, 4); f.legend:SetJustifyH("LEFT")
    if f.legend.SetShadowOffset then f.legend:SetShadowOffset(1, -1) end

    local grip = CreateFrame("Button", nil, f)
    grip:SetSize(16, 16); grip:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -1, 1)
    grip:SetFrameLevel((tonumber(cv:GetFrameLevel()) or 1) + 10)
    grip:SetNormalTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Up")
    grip:SetHighlightTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Highlight")
    grip:SetScript("OnMouseDown", function()
        f.sizeX, f.sizeW = cursorX(), winDB().w or GP.WDEF
        f.sizing = f.sizeX ~= nil
    end)
    grip:SetScript("OnMouseUp", function() f.sizing = false end)
    f.grip = grip
    f.t, f.sizing, f.hov, f.tipOn = 0, false, false, false

    f:SetScript("OnUpdate", function(self, el)
        if self.sizing then
            local x = cursorX()
            if x then winSize(self.sizeW + (x - self.sizeX)) end
        end
        self.t = (self.t or 0) + (el or 0)
        if self.t < 0.1 then return end
        self.t = 0
        GP.Me()
        GP._hoverTick(self)
    end)
    winPlace()
    return f
end

-- 底图贴片：一张图只排一次（换图才重排）
local function winArt(f, ui)
    if f.artMap == ui then return end
    f.artMap, f.artN = ui, 0
    for _, t in ipairs(f.tiles) do t:Hide() end
    local n = 0
    local function tile(layer)
        n = n + 1
        local t = f.tiles[n]
        if not t then t = f.cv:CreateTexture(nil, layer); f.tiles[n] = t end
        t:SetDrawLayer(layer); t:ClearAllPoints(); t:SetTexCoord(0, 1, 0, 1); t:Show()
        return t
    end
    if not (C_Map and C_Map.GetMapArtLayers and C_Map.GetMapArtLayerTextures) then return end
    local okl, layers = pcall(C_Map.GetMapArtLayers, ui)
    local okt, tex = pcall(C_Map.GetMapArtLayerTextures, ui, 1)
    local L = okl and type(layers) == "table" and layers[1]
    if not (type(L) == "table" and okt and type(tex) == "table") then return end
    local lw, lh, tw, th = tonumber(L.layerWidth), tonumber(L.layerHeight), tonumber(L.tileWidth), tonumber(L.tileHeight)
    if not (lw and lh and tw and th and lw > 0 and lh > 0 and tw > 0 and th > 0) then return end
    local sx, sy = MAPW / lw, MAPH / lh
    local cols = math.ceil(lw / tw)
    for i, id in ipairs(tex) do
        local t = tile("BORDER")
        t:SetSize(tw * sx, th * sy)
        t:SetPoint("TOPLEFT", f.cv, "TOPLEFT", ((i - 1) % cols) * tw * sx, -math.floor((i - 1) / cols) * th * sy)
        t:SetTexture(id)
    end
    local E = C_MapExplorationInfo and C_MapExplorationInfo.GetExploredMapTextures
    if E then
        pcall(function()
            for _, info in ipairs(E(ui) or {}) do
                local wide, tall = math.ceil(info.textureWidth / tw), math.ceil(info.textureHeight / th)
                for j = 1, tall do
                    local ph, fh = th, th
                    if j == tall then
                        ph = info.textureHeight % th
                        if ph == 0 then ph = th end
                        fh = 16
                        while fh < ph do fh = fh * 2 end
                    end
                    for k = 1, wide do
                        local pw, fw = tw, tw
                        if k == wide then
                            pw = info.textureWidth % tw
                            if pw == 0 then pw = tw end
                            fw = 16
                            while fw < pw do fw = fw * 2 end
                        end
                        local t = tile("ARTWORK")
                        t:SetSize(pw * sx, ph * sy)
                        t:SetTexCoord(0, pw / fw, 0, ph / fh)
                        t:SetPoint("TOPLEFT", f.cv, "TOPLEFT", (info.offsetX + tw * (k - 1)) * sx, -(info.offsetY + th * (j - 1)) * sy)
                        t:SetTexture(info.fileDataIDs[(j - 1) * wide + k])
                    end
                end
            end
        end)
    end
    f.artN = n
end

local function winShow(ui, pts, nodes, title)
    local f = winBuild()
    GP.wcur = { map = ui, pts = pts }
    winArt(f, ui)
    winSize()
    local sz, s = f.pinSz, f.s
    for i, pt in ipairs(pts) do
        local p = GP.wpins[i]
        if not p then
            p = f.cv:CreateTexture(nil, "OVERLAY", nil, 2)
            p:SetTexture("Interface\\Buttons\\WHITE8x8")
            p.edge = f.cv:CreateTexture(nil, "OVERLAY", nil, 1)
            p.edge:SetTexture("Interface\\Buttons\\WHITE8x8")
            p.edge:SetVertexColor(0, 0, 0, 0.85)
            GP.wpins[i] = p
        end
        p:ClearAllPoints(); p:SetSize(sz, sz)
        p:SetPoint("CENTER", f.cv, "TOPLEFT", pt[1] / 100 * MAPW, -pt[2] / 100 * MAPH)
        p.edge:ClearAllPoints(); p.edge:SetSize(sz + 3 / s, sz + 3 / s); p.edge:SetPoint("CENTER", p, "CENTER", 0, 0)
        paint(p, pt)
        p.gpMap = ui   -- 测试用
        p:Show(); p.edge:Show()
    end
    for j = #pts + 1, #GP.wpins do
        GP.wpins[j]:Hide(); GP.wpins[j].edge:Hide()
    end
    f.title:SetText(string.format("%s · %d", title or "", #pts))
    local seen, parts = {}, {}
    for _, nd in ipairs(nodes or {}) do
        if nd.zh and not seen[nd.zh] then
            seen[nd.zh] = true
            local ic = iconOf(nd.en)
            parts[#parts + 1] = (ic and ("|T" .. ic .. ":13:13:0:0:64:64:5:59:5:59|t ") or "") .. "|cff" .. (nd.hex or "ffffff") .. nd.zh .. "|r"
        end
    end
    f.legend:SetText(table.concat(parts, "  "))
    f:Show()
    GP.Me()
end

local function winHide()
    GP.wcur = nil
    if win and win.tipOn and GameTooltip then win.tipOn, win.hov = false, false; GameTooltip:Hide() end
    if win then win:Hide() end
end

-- 鼠标在小窗地图上：离鼠标最近、且在一个图标大小以内的点 → 提示名字 + 需要的技能（不给每个点建框体，0.1 秒算一次）
function GP.Hover(cx, cy)
    local f, cur = win, GP.wcur
    if not (f and cur) or not GameTooltip then return nil end
    local best
    if cx and cy then
        local r = ((f.pinSz or 10) * 0.75) ^ 2
        local bd
        for _, pt in ipairs(cur.pts) do
            local d = (pt[1] / 100 * MAPW - cx) ^ 2 + (pt[2] / 100 * MAPH - cy) ^ 2
            if d <= r and (not bd or d < bd) then best, bd = pt, d end
        end
    end
    if (best or false) == f.hov then return best end
    f.hov = best or false
    if not best then
        if f.tipOn then f.tipOn = false; GameTooltip:Hide() end
        return nil
    end
    f.tipOn = true
    GameTooltip:SetOwner(f, "ANCHOR_CURSOR")
    GameTooltip:AddLine("|cff" .. (best[3] or "ffffff") .. (best[4] or "") .. "|r")
    if best[6] then GameTooltip:AddLine(string.format(ns.L("需要技能 %d", "Requires skill %d"), best[6]), 0.8, 0.8, 0.8) end
    GameTooltip:AddLine(string.format("%.1f, %.1f", best[1], best[2]), 0.6, 0.6, 0.6)
    GameTooltip:Show()
    return best
end

local function hoverTick(f)
    local cx, cy
    local d = winDB()
    if not d.fold and f.body.IsMouseOver and f.body:IsMouseOver() and GetCursorPosition then
        local x, y = GetCursorPosition()
        local es = tonumber(UIParent:GetEffectiveScale()) or 1
        local l, t = tonumber(f.body:GetLeft()), tonumber(f.body:GetTop())
        if tonumber(x) and tonumber(y) and l and t and es > 0 and (f.s or 0) > 0 then
            cx, cy = (x / es - l) / f.s, (t - y / es) / f.s
        end
    end
    GP.Hover(cx, cy)
end
GP._hoverTick = hoverTick

function GP.Win() return win end   -- 测试用
GP.WinSize = winSize

-- 离玩家最近的点（玩家不在这张图 = 第一个点）
local function nearest(ui, pts)
    local px, py = playerPos(ui)
    if not (px and py) then return pts[1] end
    px, py = px * 100, py * 100
    local best, bd
    for _, pt in ipairs(pts) do
        local d = (pt[1] - px) ^ 2 + (pt[2] - py) ^ 2
        if not bd or d < bd then best, bd = pt, d end
    end
    return best
end

local ttUid
local function tomtom(ui, pts, title)
    local TT = _G.TomTom
    if not (TT and TT.AddWaypoint and pts[1]) then return nil end
    if ttUid and TT.RemoveWaypoint then pcall(TT.RemoveWaypoint, TT, ttUid) end
    local p = nearest(ui, pts)
    local ok, uid = pcall(TT.AddWaypoint, TT, ui, p[1] / 100, p[2] / 100,
        { title = (title or "") .. " · " .. (p[4] or ""), persistent = false, minimap = true, world = true, from = "GearInsight" })
    ttUid = ok and uid or nil
    return ok and p or nil
end

-- nodes = {{ en = 英文名, zh = 显示名, hex = 颜色 }, …}；返回画了几个点
-- 12-03 用户「如果发现内存占用过高，自动取消加载这个模块」：插件加载了就卸不掉（客户端没有卸载接口），能做的是
--   画完量一次本模块的内存（UpdateAddOnMemoryUsage 只在点击时调一次，不放定时器），超过 GP.MAX_KB →
--   收起所有点、放掉点位数据（ns.GatherPinsData = nil，等垃圾回收）、本次登录不再画；清掉「2 天内用过」→ 下次点又先问
GP.ADDON, GP.MAX_KB = "GearInsight_Forever_GatherPins", 800   -- 12-03 300 → 800：加了常驻小窗（底图贴片 + 第二套点）；12-03 用户批「800KB可以」
function GP.MemKB()
    if not (UpdateAddOnMemoryUsage and GetAddOnMemoryUsage) then return nil end
    pcall(UpdateAddOnMemoryUsage)
    local ok, kb = pcall(GetAddOnMemoryUsage, GP.ADDON)
    return ok and tonumber(kb) or nil
end
function GP.Release(kb)
    GP.cur = nil
    GP.Sync()
    winHide()
    if holder and holder.Hide then holder:Hide() end
    GP.off = true
    ns.GatherPinsData = nil
    if ns.db and ns.db.ui then ns.db.ui.pinsUsedAt = nil end
    if collectgarbage then pcall(collectgarbage, "collect") end
    ns.Print(string.format(ns.L("采集点位模块占内存 %d KB，超过 %d KB：已收起点位、放掉数据，本次登录不再标（/reload 后可再用）",
        "Gathering-node module uses %d KB (over %d KB): pins cleared and data released for this session (/reload to use again)"), kb or 0, GP.MAX_KB))
end

function GP.Show(ui, nodes, title)
    if GP.off then
        ns.Print(ns.L("采集点位本次登录因内存过高已收起，/reload 后再用", "Gathering nodes were turned off this session (memory); /reload to use again"))
        return 0
    end
    local pts = {}
    for _, nd in ipairs(nodes or {}) do
        local ic = iconOf(nd.en)
        for _, p in ipairs(GP.Points(ui, nd.en)) do pts[#pts + 1] = { p[1], p[2], nd.hex, nd.zh, ic, nd.need } end
    end
    if #pts == 0 then GP.Clear(); return 0 end
    -- 12-03 不再去开世界地图：点位进常驻小窗；世界地图上也留着（玩家自己打开切到这张图就看得到）
    GP.cur = { map = ui, pts = pts }
    getHolder()
    GP.Sync()
    winShow(ui, pts, nodes, title)
    GP.tt = tomtom(ui, pts, title)
    local kb = GP.MemKB()
    if kb and kb > GP.MAX_KB then GP.Release(kb); return 0 end
    return #pts
end

function GP.Clear()
    GP.cur = nil
    GP.Sync()
    winHide()
end

ns.GatherPins = GP
