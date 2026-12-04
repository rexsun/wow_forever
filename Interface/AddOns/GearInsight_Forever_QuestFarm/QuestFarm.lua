-- 任务要的物品「去哪刷」（11-28 用户截图：NPC 任务对话框「狩猎换药膏 → 需要物品：被污染的灵魂碎片 ×6」「这个界面帮忙定位下去哪里刷」）
--   ① 交物品页（QUEST_PROGRESS）每个「需要物品」格：鼠标悬停在物品提示后面接「去哪刷」（掉落的怪 / 物件 / 商人、地区、等级、特殊条件），
--      直接左键点物品格 = 在世界地图上打标（12-03 起自己画星标 QF.Pin，见下；不再走 ns.ShowOnMap / TomTom）。Shift / Ctrl 点照旧走暴雪的链接 / 试穿
--   ② 任务对话框（接任务页 / 交物品页）和任务日志右上角放一个「去哪刷」小按钮：悬停列出这个任务所有要的物品，点一下标第 1 个，再点换下一个
--   数据在 QuestFarmData.lua（scripts/gi_forever_quest_farm_build.py 从 QuestieDB Forever 生成，一行一条，用到才拆）
--   内核桩 QuestFarmStub.lua：第一次打开任务对话框 / 任务日志才 LoadAddOn 这里（关着也加载）；
--   设置开关（升级 → 升级指引组，ns.db.qFarm：false = 关，nil = 默认开）在本文件末尾登记；关着时数据文件 QuestFarmData.lua 直接 return 不占内存
--   ⛔ 不给暴雪全局表重新赋值、不碰聊天框；钩暴雪框体只用 hooksecurefunc / HookScript；这里的文件都晚于主插件加载：ns = _G.GearInsightForever or ns
local _, ns = ...; ns = _G.GearInsightForever or ns
local QF = {}
ns.QuestFarm = QF
local L = ns.L or function(zh) return zh end
local find, sub, fmt = string.find, string.sub, string.format
local D = (ns.QuestFarmData and ns.QuestFarmData.d) or ""

local function on() return ns.db == nil or ns.db.qFarm ~= false end
QF.On = on

-- ---------- 数据：「\n<键>=」明文找一行 ----------
local function row(prefix, id)
    local k = "\n" .. prefix .. id .. "="
    local p = find(D, k, 1, true)
    if not p then return nil end
    local s = p + #k
    local q = find(D, "\n", s, true) or (#D + 1)
    return sub(D, s, q - 1)
end
local function fields(s)
    local t, i = {}, 1
    while true do
        local j = find(s, "|", i, true)
        if not j then t[#t + 1] = sub(s, i); return t end
        t[#t + 1] = sub(s, i, j - 1)
        i = j + 1
    end
end
local function ids(s)
    local t = {}
    for x in (s or ""):gmatch("%d+") do t[#t + 1] = tonumber(x) end
    return t
end

local cache = {}
function QF.Get(iid)
    iid = tonumber(iid)
    if not iid then return nil end
    local c = cache[iid]
    if c ~= nil then return c or nil end
    local s = row("i", iid)
    if not s then cache[iid] = false; return nil end
    local f = fields(s)
    local n, nt = (f[1] or ""):match("^([^:]*):(%d+)$")
    local o, ot = (f[2] or ""):match("^([^:]*):(%d+)$")
    local r = { id = iid, npc = {}, rate = {}, nTot = tonumber(nt) or 0, obj = ids(o), oTot = tonumber(ot) or 0, ven = ids(f[3]), maps = {},
        cond = (f[5] or "") ~= "" and f[5] or nil }
    for x, p in (n or ""):gmatch("(%d+)/?(%d*)") do   -- 怪 id[/掉率%]
        x = tonumber(x)
        r.npc[#r.npc + 1] = x
        r.rate[x] = tonumber(p)
    end
    for seg in (f[4] or ""):gmatch("%S+") do
        local key, pts = seg:match("^([^:]+):?(.*)$")
        local m = { key = key, ui = tonumber(key), pts = {} }
        for x, y in pts:gmatch("(%d+),(%d+)") do m.pts[#m.pts + 1] = { tonumber(x) / 10, tonumber(y) / 10 } end
        r.maps[#r.maps + 1] = m
    end
    cache[iid] = r
    return r
end

function QF.Npc(id)
    local s = row("n", id)
    if not s then return nil end
    local f = fields(s)
    local ui, x, y = (f[3] or ""):match("^(%d+):(%d+),(%d+)$")
    return { id = id, name = f[1], lvl = f[2] ~= "" and f[2] or nil, ui = tonumber(ui), x = x and tonumber(x) / 10, y = y and tonumber(y) / 10,
        akey = (f[3] or ""):match("^(a%d+)$"), fac = f[4] or "" }
end
function QF.ObjName(id) return row("o", id) end
function QF.MapName(key)
    local s = row("m", key)
    if s then return s end
    local ui = tonumber(key)
    local info = ui and C_Map and C_Map.GetMapInfo and C_Map.GetMapInfo(ui)
    return info and info.name or nil
end
function QF.QuestItems(qid)
    local out = {}
    for _, iid in ipairs(ids(qid and row("q", qid))) do
        if QF.Get(iid) then out[#out + 1] = iid end
    end
    return out
end

local function myFac()
    local f = UnitFactionGroup and UnitFactionGroup("player")
    return (f == "Alliance" and "A") or (f == "Horde" and "H") or nil
end
-- 商人：只要对我友好的（阵营标记里有我这边；没标的当中立）
local function vendors(r)
    local me, out = myFac(), {}
    for _, id in ipairs(r.ven) do
        local v = QF.Npc(id)
        if v and (not me or v.fac == "" or find(v.fac, me, 1, true)) then out[#out + 1] = v end
    end
    return out
end

local function itemName(iid)
    local n = (C_Item and C_Item.GetItemNameByID and C_Item.GetItemNameByID(iid)) or (ns.ItemInfo and ns.ItemInfo(iid))
    return n or L("物品 #", "Item #") .. iid
end
QF.ItemName = itemName

local GREY, GOLD, WARN, GREEN = "|cff9d9d9d", "|cffffd100", "|cffff8040", "|cff33ff99"
-- 12-01 共建看板 GI-394「繁體客戶端『去哪刷』顯示簡體」：数据里的中文（怪 / 采集物 / 地区 / 商人名、条件）不经过 ns.L → 显示前过 ns.TD（繁体模式才转）
local function TD(s) return (ns.TD and type(s) == "string") and ns.TD(s) or s end

-- 提示行：{ 文字, … }（不含标题）
function QF.Lines(r)
    local t = {}
    if r.cond then t[#t + 1] = WARN .. "! " .. TD(r.cond) .. "|r" end
    if #r.npc > 0 then
        local names = {}
        for _, id in ipairs(r.npc) do
            local n = QF.Npc(id)
            if n then
                local p, x = r.rate[id], {}
                if n.lvl then x[#x + 1] = n.lvl .. L(" 级", "") end
                if p then x[#x + 1] = (p > 0 and p .. "%") or "<1%" end
                names[#names + 1] = TD(n.name) .. (#x > 0 and (GREY .. "（" .. table.concat(x, "，") .. "）|r") or "")
            end
        end
        local more = r.nTot > #names and fmt(L(" 等共 %d 种", " (%d kinds)"), r.nTot) or ""
        t[#t + 1] = GOLD .. L("掉落：", "Drops: ") .. "|r" .. table.concat(names, "、") .. more
    end
    if #r.obj > 0 then
        local names = {}
        for _, id in ipairs(r.obj) do names[#names + 1] = TD(QF.ObjName(id)) or ("#" .. id) end
        local more = r.oTot > #names and fmt(L(" 等共 %d 种", " (%d kinds)"), r.oTot) or ""
        t[#t + 1] = GOLD .. L("采集 / 拾取：", "Gather: ") .. "|r" .. table.concat(names, "、") .. more
    end
    if #r.maps > 0 then
        local z = {}
        for _, m in ipairs(r.maps) do
            local nm = TD(QF.MapName(m.key) or m.key)
            if m.ui then z[#z + 1] = nm .. GREY .. fmt(L("（%d 处）", " (%d)"), #m.pts) .. "|r"
            else z[#z + 1] = nm .. GREY .. L("（地下城，没有坐标）", " (dungeon)") .. "|r" end
        end
        t[#t + 1] = GOLD .. L("地区：", "Zone: ") .. "|r" .. table.concat(z, "、")
    end
    local vs = vendors(r)
    for i = 1, math.min(2, #vs) do
        local v = vs[i]
        local where = TD(v.ui and fmt("%s %.0f, %.0f", QF.MapName(v.ui) or "", v.x, v.y) or (v.akey and QF.MapName(v.akey)) or "")
        t[#t + 1] = GOLD .. L("商人：", "Vendor: ") .. "|r" .. TD(v.name) .. (where ~= "" and (GREY .. "（" .. where .. "）|r") or "")
    end
    if QF.Target(r) then
        t[#t + 1] = GREY .. L("点击：在世界地图上用星标出刷新最密的几处", "Click: star the densest spots on the world map") .. "|r"
    end
    return t
end

-- 插旗目标：第 mi 张有坐标的图；都没有坐标 → 我这边商人的位置
function QF.Target(r, mi)
    local list = {}
    for _, m in ipairs(r.maps) do if m.ui and m.pts[1] then list[#list + 1] = m end end
    if #list > 0 then
        local m = list[((mi or 1) - 1) % #list + 1]
        return m.ui, m.pts, #list
    end
    local by = {}
    for _, v in ipairs(vendors(r)) do
        if v.ui then
            if not by.ui then by.ui, by.pts = v.ui, {} end
            if v.ui == by.ui then by.pts[#by.pts + 1] = { v.x, v.y } end
        end
    end
    if by.ui then return by.ui, by.pts, 1 end
    return nil
end

-- ---------- 自己在世界地图上打标（12-03 用户截图「点了咋没反应」「不要说 TomTom」「用无限服自己的打标」）----------
--   原来走 ns.ShowOnMap（游戏自带标记 + TomTom）：《无限》客户端经典地图上游戏标记放不上去时什么都看不到。
--   现在：世界地图画布上自己画金色星标（每处一个，不吃鼠标）+ 打开世界地图切到那张图 + 聊天框本地一行写地区和坐标。
--   只在地图开着且当前图 = 目标图时显示；关地图再开还在；点别的物品换成新的；右键点「去哪刷」按钮清掉。
local PIN = { tex = {}, shown = 0 }
QF.Pin = PIN
local STAR = "Interface\\TargetingFrame\\UI-RaidTargetingIcon_1"
local function canvas()
    local W = _G.WorldMapFrame
    if not W then return nil end
    local c = W.ScrollContainer and W.ScrollContainer.Child
    if type(c) ~= "table" and W.GetCanvas then
        local ok, v = pcall(W.GetCanvas, W)
        c = ok and v or nil
    end
    return type(c) == "table" and c or nil
end
local function curMap()
    local W = _G.WorldMapFrame
    if not (W and W.GetMapID) then return nil end
    local ok, id = pcall(W.GetMapID, W)
    return ok and id or nil
end
function PIN.Sync()
    local W, cur = _G.WorldMapFrame, PIN.cur
    local c = cur and W and W.IsShown and W:IsShown() and curMap() == cur.ui and canvas() or nil
    local n = 0
    if c and PIN.h then
        local w = (c.GetWidth and c:GetWidth()) or 0
        local ht = (c.GetHeight and c:GetHeight()) or 0
        if w <= 0 then w = 1002 end
        if ht <= 0 then ht = 668 end
        local sz = math.max(18, w * 0.024)
        for i, pt in ipairs(cur.pts) do
            local t = PIN.tex[i]
            if not t then
                t = PIN.h:CreateTexture(nil, "OVERLAY")
                t:SetTexture(STAR)
                PIN.tex[i] = t
            end
            t:ClearAllPoints(); t:SetSize(sz, sz)
            t:SetPoint("CENTER", c, "TOPLEFT", pt[1] / 100 * w, -pt[2] / 100 * ht)
            t:Show()
        end
        n = #cur.pts
    end
    for i = n + 1, #PIN.tex do PIN.tex[i]:Hide() end
    PIN.shown = n
    return n
end
local function holder()
    if PIN.h then return PIN.h end
    local c = canvas()
    if not (c and CreateFrame) then return nil end
    local h = CreateFrame("Frame", nil, c)
    h:SetAllPoints(c)
    if h.EnableMouse then h:EnableMouse(false) end
    -- 已探索区域的地图贴片层级比画布高（12-03 采集点位踩过）：抬到探索层之上
    local W, lv = _G.WorldMapFrame, nil
    local m = W.GetPinFrameLevelsManager and select(2, pcall(W.GetPinFrameLevelsManager, W))
    if type(m) == "table" and m.GetValidFrameLevel then
        local ok, v = pcall(m.GetValidFrameLevel, m, "PIN_FRAME_LEVEL_MAP_EXPLORATION")
        if ok and tonumber(v) then lv = tonumber(v) + 1 end
    end
    pcall(h.SetFrameLevel, h, math.min(lv or (((c.GetFrameLevel and c:GetFrameLevel()) or 1) + 2000), 9000))
    h.t = 0
    h:SetScript("OnUpdate", function(self, el)   -- 画布的子框：地图开着才跑；跟着换图 / 缩放
        self.t = (self.t or 0) + (el or 0)
        if self.t < 0.25 then return end
        self.t = 0
        if PIN.cur or PIN.shown > 0 then PIN.Sync() end
    end)
    PIN.h = h
    return h
end
-- 打开世界地图切到 ui；战斗中不弹。返回：地图开着且就是这张图
local function openMap(ui)
    local W = _G.WorldMapFrame
    if not W or (InCombatLockdown and InCombatLockdown()) then return false end
    if OpenWorldMap then pcall(OpenWorldMap, ui) end
    if not W:IsShown() and ToggleWorldMap then pcall(ToggleWorldMap) end
    if not W:IsShown() and W.Show then pcall(W.Show, W) end
    if curMap() ~= ui and W.SetMapID then pcall(W.SetMapID, W, ui) end
    return W:IsShown() and curMap() == ui
end
function PIN.Clear()
    PIN.cur = nil
    PIN.Sync()
end
-- 返回：这张图上画出了几个星（地图没开成 = 0，标记留着，玩家自己开地图切过去就有）
function PIN.Set(ui, pts, name)
    PIN.cur = { ui = ui, pts = pts }
    local open = openMap(ui)
    holder()
    local n = PIN.Sync()
    if ns.Print then
        local zone = TD(QF.MapName(ui) or "")
        local how = (open and n > 0 and L("已打开世界地图，看金色星标", "world map opened, look for the gold stars"))
            or ((InCombatLockdown and InCombatLockdown()) and L("战斗中不弹地图，脱战后打开世界地图看金色星标", "in combat: open the world map afterwards for the gold stars"))
            or fmt(L("打开世界地图切到%s看金色星标", "open the world map on %s for the gold stars"), zone)
        ns.Print(fmt(L("%s 去哪刷：%s %.0f, %.0f%s —— %s", "%s: %s %.0f, %.0f%s - %s"), name, zone, pts[1][1], pts[1][2],
            #pts > 1 and fmt(L(" 等 %d 处", " +%d more"), #pts) or "", how))
    end
    return n
end

local lastId, lastMap = nil, 0
function QF.Show(iid)
    local r = QF.Get(iid)
    if not r then return false end
    lastMap = (lastId == r.id) and lastMap + 1 or 1
    lastId = r.id
    local ui, pts = QF.Target(r, lastMap)
    if not ui then
        if ns.Print then ns.Print(L("这件物品没有野外坐标（只在地下城里掉 / 只有对面阵营的商人卖）：", "No map coordinates (dungeon drop / other faction's vendor): ") .. itemName(r.id)) end
        return false
    end
    PIN.Set(ui, pts, itemName(r.id))
    return true, ui, pts
end

function QF.AddTooltip(tt, iid, head)
    local r = on() and QF.Get(iid)
    if not (r and tt and tt.AddLine) then return false end
    tt:AddLine(head or (GREEN .. L("GearInsight · 去哪刷", "GearInsight · Where to farm") .. "|r"))
    for _, s in ipairs(QF.Lines(r)) do tt:AddLine(s, 1, 1, 1, true) end
    if tt.Show then tt:Show() end
    return true
end

local function linkId(link) return link and tonumber(link:match("item:(%d+)")) end

-- ---------- ① 交物品页的「需要物品」格 ----------
local function progId(b)
    return linkId(GetQuestItemLink and GetQuestItemLink(b.type or "required", b.GetID and b:GetID() or 0))
end
QF.ProgId = progId
local function progEnter(b) QF.AddTooltip(GameTooltip, progId(b)) end
local function progClick(b)
    if not on() or (IsModifiedClick and IsModifiedClick()) then return end
    local iid = progId(b)
    if iid and QF.Get(iid) then QF.Show(iid) end
end
local hooked = {}
function QF.HookProgress()
    for i = 1, (MAX_REQUIRED_ITEMS or 6) do
        local b = _G["QuestProgressItem" .. i]
        if b and not hooked[b] and b.HookScript then
            hooked[b] = true
            b:HookScript("OnEnter", progEnter)
            b:HookScript("OnClick", progClick)
        end
    end
end

-- ---------- ② 任务对话框 / 任务日志的「去哪刷」按钮 ----------
local BI, BX = {}, {}   -- 按钮 → 这一页要的物品 / 点到第几件（不往暴雪框体上挂字段）
function QF.BtnItems(b) return BI[b] end   -- 测试用
local function btnEnter(b)
    if not BI[b] then return end
    GameTooltip:SetOwner(b, "ANCHOR_RIGHT")
    GameTooltip:SetText(GREEN .. L("GearInsight · 去哪刷", "GearInsight · Where to farm") .. "|r")
    for i, iid in ipairs(BI[b]) do
        GameTooltip:AddLine((i == (BX[b] or 0) % #BI[b] + 1 and "> " or "") .. itemName(iid), 1, 0.82, 0)   -- 12-01 GI-394 截图：原来的实心三角符号（U+25B6）繁体客户端字体里没有，显示成方框
        for _, s in ipairs(QF.Lines(QF.Get(iid))) do GameTooltip:AddLine("  " .. s, 1, 1, 1, true) end
    end
    if #BI[b] > 1 then GameTooltip:AddLine(GREY .. L("点一下标下一件", "Click again for the next item") .. "|r") end
    if PIN.cur then GameTooltip:AddLine(GREY .. L("右键：清掉地图上的星标", "Right-click: clear the stars") .. "|r") end
    GameTooltip:Show()
end
local function btnClick(b, mb)
    if mb == "RightButton" then PIN.Clear(); if GameTooltip.IsOwned and GameTooltip:IsOwned(b) then btnEnter(b) end; return end
    if not BI[b] or not BI[b][1] then return end
    BX[b] = (BX[b] or 0) % #BI[b] + 1
    QF.Show(BI[b][BX[b]])
    if GameTooltip.IsOwned and GameTooltip:IsOwned(b) then btnEnter(b) end
end
local function mkBtn(parent)
    local b = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
    b:SetSize(64, 20)
    b:SetText(L("去哪刷", "Farm"))
    b:SetFrameLevel((parent.GetFrameLevel and parent:GetFrameLevel() or 1) + 10)
    b:SetScript("OnEnter", btnEnter)
    b:SetScript("OnLeave", function() GameTooltip:Hide() end)
    b:SetScript("OnClick", btnClick)
    if b.RegisterForClicks then b:RegisterForClicks("LeftButtonUp", "RightButtonUp") end
    b:Hide()
    return b
end
local function setItems(b, items, anchor, parent)
    if not b then return end
    if not on() or #items == 0 then BI[b] = nil; b:Hide(); return end
    local same = BI[b] and #BI[b] == #items and BI[b][1] == items[1]
    BI[b] = items
    if not same then BX[b] = 0 end
    b:ClearAllPoints()
    if anchor then b:SetPoint("TOPRIGHT", anchor, "TOPRIGHT", -2, -2) else b:SetPoint("TOPRIGHT", parent, "TOPRIGHT", -50, -70) end
    b:Show()
end

local function shown(f) return f and f.IsShown and f:IsShown() end
function QF.FrameItems()
    if shown(_G.QuestFrameProgressPanel) then
        local out = {}
        for i = 1, (GetNumQuestItems and GetNumQuestItems() or 0) do
            local iid = linkId(GetQuestItemLink and GetQuestItemLink("required", i))
            if iid and QF.Get(iid) then out[#out + 1] = iid end
        end
        return out, _G.QuestProgressScrollFrame
    end
    if shown(_G.QuestFrameDetailPanel) then
        return QF.QuestItems(GetQuestID and GetQuestID()), _G.QuestDetailScrollFrame
    end
    return {}
end
function QF.LogItems()
    local sel = GetQuestLogSelection and GetQuestLogSelection()
    if not sel or sel == 0 or not GetQuestLogTitle then return {} end
    local qid = select(8, GetQuestLogTitle(sel))
    return QF.QuestItems(qid)
end

function QF.Refresh()
    QF.HookProgress()
    local qf = _G.QuestFrame
    if shown(qf) then
        QF.qBtn = QF.qBtn or mkBtn(qf)
        local items, anchor = QF.FrameItems()
        setItems(QF.qBtn, items, anchor, qf)
    elseif QF.qBtn then QF.qBtn:Hide() end
    local lf = _G.QuestLogFrame
    if shown(lf) then
        QF.lBtn = QF.lBtn or mkBtn(lf)
        setItems(QF.lBtn, QF.LogItems(), _G.QuestLogDetailScrollFrame, lf)
    elseif QF.lBtn then QF.lBtn:Hide() end
end
-- 暴雪先把面板内容填好再刷新（同一帧里事件处理顺序不定）
local pend = false
local function later()
    if pend then return end
    pend = true
    local function go() pend = false; pcall(QF.Refresh) end
    if C_Timer and C_Timer.After then C_Timer.After(0, go) else go() end
end
QF.Later = later

local ev = CreateFrame("Frame")
for _, e in ipairs({ "QUEST_DETAIL", "QUEST_PROGRESS", "QUEST_COMPLETE", "QUEST_FINISHED", "QUEST_LOG_UPDATE" }) do ev:RegisterEvent(e) end
ev:SetScript("OnEvent", function(_, e)
    if e == "QUEST_LOG_UPDATE" and not shown(_G.QuestLogFrame) then return end
    later()
end)
for _, n in ipairs({ "QuestFrameDetailPanel", "QuestFrameProgressPanel", "QuestLogFrame" }) do
    local f = _G[n]
    if f and f.HookScript then f:HookScript("OnShow", later) end
end
if hooksecurefunc then
    if _G.QuestLog_Update then hooksecurefunc("QuestLog_Update", later) end
    if _G.SelectQuestLogEntry then hooksecurefunc("SelectQuestLogEntry", later) end
end
-- 设置里关掉：按钮当场收起
function QF.Sync() pcall(QF.Refresh) end
-- 设置开关：升级 → 升级指引组（内核桩不放设置项省内存，第一次打开任务对话框 / 任务日志加载这里时才登记；关着也会加载这里，好再打开）
local g = ns.SettingsGroup and ns.SettingsGroup("plan")
if g and g.items then
    local function gs(v)
        if v == nil then return on() end
        ns.db.qFarm = false
        if v then ns.db.qFarm = nil end
        if v and D == "" and ns.Print then ns.Print(L("任务物品「去哪刷」已打开，重载界面（/reload）后生效", "Quest item farm spots: on after /reload")) end
        QF.Sync()
    end
    local have = false
    for _, it in ipairs(g.items) do if it.id == "plan.qfarm" then have = true end end
    if not have then
        g.items[#g.items + 1] = { type = "check", id = "plan.qfarm", group = g, get = gs, set = gs, keys = "去哪刷 任务物品 掉落 刷 quest farm",
            text = function() return L("任务要的物品「去哪刷」（任务对话框 / 任务日志里悬停看掉落的怪和地区，点了在地图上插旗）", "Quest items: where to farm (hover in the quest dialog / log, click to mark the map)") end }
    end
    QF.SetOn = gs
end
-- 第一次加载是在任务事件里（桩 LoadAddOn）：那一次事件已经过去了，自己补刷一次
later()
