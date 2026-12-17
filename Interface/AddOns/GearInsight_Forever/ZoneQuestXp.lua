-- 11-24 升级规划两样（用户「都做」；玩家原话「我58才来，那些够至少3级」）：
--   A. 地图行标「建议 N 级来 · 任务经验约够升 X 级」：数据 ZoneQuestXpData.lua ← scripts/gi_forever_zone_quest_xp.py 离线算好（网站 route.json 的 questXp 同一份）
--   B. 攒任务提醒：任务日志里「已完成未交」的任务 → 「手上 12 个任务已完成未交，交掉约 +1.6 级（到 57.4）」，点开列清单（任务名 / 经验 / 交给谁·在哪图）
--      经验优先 GetQuestLogRewardXP（要先 SelectQuestLogEntry 选中 → 读完立刻选回原来的；战斗中 / 任务日志开着不读；同一任务同一等级只读一次）；
--      拿不到就用 ZoneQXQuest 的基础经验 × 经典衰减。
--   HOLD（和 ZoneQuestXpData.lua 一起）：没在游戏里实测前不进包；不加载 = 地图行 / 规划页顶部照旧（PagePlan 判 ns.ZoneQXLine / ns.TurnInSummary 在不在）。
--   ⛔ 衰减公式 ns.ZoneQXDecay 和生成脚本 decay() 是同一条（经典服务端 Quest::XPValue），改一边必须改另一边。
local _, ns = ...; ns = _G.GearInsightForever or ns
local L = ns.L
local MAX_LV = 60

-- 经典任务经验衰减（vmangos / cmangos-classic Quest::XPValue）：玩家比任务高 ≤5 级满额，+6/+7/+8/+9 = 80/60/40/20%，≥+10 = 10%，向上取整
function ns.ZoneQXDecay(xp, qlv, plv)
    xp = tonumber(xp) or 0
    if xp <= 0 then return 0 end
    qlv, plv = tonumber(qlv) or 0, tonumber(plv) or 0
    if qlv <= 0 or plv <= qlv + 5 then return xp end
    local f = ({ [6] = 0.8, [7] = 0.6, [8] = 0.4, [9] = 0.2 })[plv - qlv] or 0.1
    return math.ceil(xp * f - 1e-9)
end

-- lv 级、本级已有 cur 经验（本级要 curMax，nil 用表），再拿 gain → 小数等级（封顶 60）
function ns.ZoneQXLevelAfter(lv, cur, gain, curMax)
    local need = ns.ZoneQX and ns.ZoneQX.need or {}
    lv, cur, gain = tonumber(lv) or 1, tonumber(cur) or 0, tonumber(gain) or 0
    local first = true
    while lv < MAX_LV do
        local n = (first and tonumber(curMax) and curMax > 0) and curMax or need[lv]
        if not n or n <= 0 then return lv end
        if cur + gain < n then return lv + (cur + gain) / n end
        gain = gain - (n - cur)
        cur, lv, first = 0, lv + 1, false
    end
    return MAX_LV
end

local function side(fac)
    fac = fac or (UnitFactionGroup and UnitFactionGroup("player"))
    return (fac == "Alliance" and "A") or (fac == "Horde" and "H") or nil
end

local function fmt1(v) return string.format("%.1f", v) end

-- ---------- A. 地图行 ----------
-- z.at = ";30=2.1,44;31=2.0,43;"（到达等级=约升几级,能做几个任务）→ 级数, 任务数；没这个等级 → nil
function ns.ZoneQXAt(z, lv)
    if not (z and type(z.at) == "string" and tonumber(lv)) then return nil end
    local g, c = z.at:match(";" .. tonumber(lv) .. "=([%d.]+),(%d+);")
    if not g then return nil end
    return tonumber(g), tonumber(c)
end

-- e = ns.RouteZones 的条目（zone.m / lo / hi / primary）；返回（副标题, 悬停说明行表）或 nil（没数据 / 新任务太多不准）
function ns.ZoneQXLine(e, cur, fac)
    local D, s = ns.ZoneQX, side(fac)
    if not (D and s and e and e.zone and e.zone.m) then return nil end
    local z = D[s] and D[s][e.zone.m]
    if not z then return nil end
    local lo = tonumber(e.lo) or 1
    if z.low == 1 then
        if (z.unk or 0) <= 0 then return nil end
        local t = string.format(L("建议 %d 级来 · 这张图 %d 个《无限》新任务经验待实测", "Suggested from lv %d · %d new Forever quests, XP not measured yet"), lo, z.unk)
        return t, { L("这张图大部分是《无限》新任务，经验还没有数据，先不估级数（不拿猜的凑）。", "Most quests here are new in Forever with no XP data yet, so no estimate.") }
    end
    local g, c = ns.ZoneQXAt(z, lo)
    if not g then return nil end
    local t = string.format(L("建议 %d 级来 · 任务经验约够升 %s 级（%d 个任务）", "From lv %d · quests worth about %s levels (%d quests)"), lo, fmt1(g), c)
    cur = tonumber(cur)
    local mine, mc
    if cur and cur ~= lo then mine, mc = ns.ZoneQXAt(z, cur) end
    if mine then t = t .. string.format(L(" · 你 %d 级来约 %s 级", " · at %d: ~%s"), cur, fmt1(mine)) end
    local tip = {
        string.format(L("%d 级到这张图，把本阵营（含中立）%d 个野外 / 精英任务做完，约升 %s 级。", "Arriving at %d and doing its %d field / elite quests gets you about %s levels."),
            lo, c, fmt1(g)),
    }
    if mine then tip[#tip + 1] = string.format(L("你现在 %d 级来：约 %s 级（%d 个任务）", "At your level %d: about %s levels (%d quests)"), cur, fmt1(mine), mc) end
    tip[#tip + 1] = string.format(L("任务基础经验合计 %d；比任务高 6 级起经验按经典规则递减（80/60/40/20/10%%），高 10 级的当灰色不算。", "Base quest XP %d; Classic decay from 6 levels above (80/60/40/20/10%%), grey quests skipped."), z.xp or 0)
    if (z.unk or 0) > 0 then tip[#tip + 1] = string.format(L("另有 %d 个《无限》新任务经验待实测，没算进去。", "%d new Forever quests have no XP data yet and are not counted."), z.unk) end
    tip[#tip + 1] = L("只算任务：不含杀怪、经验加成、职业 / 副本任务，实际只会更多。", "Quests only: no kill XP, bonuses, class or dungeon quests - real gains are higher.")
    return t, tip
end

-- ---------- B. 攒任务 ----------
local cache = {}        -- [questID] = { lv = 读的时候的玩家等级, xp = 经验, src = "api" / "data" }
local state = { list = nil, at = 0, dirty = true, collapsed = false }
local THROTTLE = 2      -- 秒：两次扫描任务日志至少隔这么久

local function now() return (GetTime and GetTime()) or 0 end
local function inCombat() return InCombatLockdown and InCombatLockdown() and true or false end
local function safe(v) if v == nil or (ns.Secret and ns.Secret(v)) then return nil end return v end

-- 兜底数据：ZoneQXQuest 里查任务基础经验 + 交任务 NPC 序号
function ns.ZoneQXQuestData(qid)
    local s = ns.ZoneQXQuest
    if not (s and qid) then return nil end
    local xp, k = s:match(";" .. tonumber(qid) .. ",(%d+),(%d+);")
    if not xp then return nil end
    return tonumber(xp), tonumber(k)
end
function ns.ZoneQXNpcInfo(k)
    local s = ns.ZoneQXNpc
    k = tonumber(k)
    if not (s and k and k > 0) then return nil end
    local i = 0
    for line in s:gmatch("([^\n]*)\n") do
        i = i + 1
        if i == k then
            local zh, en, m = line:match("^([^|]*)|([^|]*)|(%d+)$")
            return zh, en, tonumber(m)
        end
    end
end

local function mapName(m)
    if not m or m == 0 then return nil end
    if C_Map and C_Map.GetMapInfo then
        local ok, info = pcall(C_Map.GetMapInfo, m)
        if ok and type(info) == "table" and safe(info.name) then return info.name end
    end
    return nil
end

-- 选中 / 读选中（经典 API 优先，没有再走 C_QuestLog）
local function getSel()
    if GetQuestLogSelection then local ok, v = pcall(GetQuestLogSelection); return ok and v or 0 end
    if C_QuestLog and C_QuestLog.GetSelectedQuest then local ok, v = pcall(C_QuestLog.GetSelectedQuest); return ok and v or 0 end
    return nil
end
local function setSel(i, qid)
    if SelectQuestLogEntry then return pcall(SelectQuestLogEntry, i) end
    if C_QuestLog and C_QuestLog.SetSelectedQuest then return pcall(C_QuestLog.SetSelectedQuest, qid) end
    return false
end
local function restoreSel(v)
    if SelectQuestLogEntry then pcall(SelectQuestLogEntry, v or 0)
    elseif C_QuestLog and C_QuestLog.SetSelectedQuest then pcall(C_QuestLog.SetSelectedQuest, v or 0) end
end
local function logShown() return QuestLogFrame and QuestLogFrame.IsShown and QuestLogFrame:IsShown() and true or false end

-- 任务日志里「已完成未交」的任务（折叠的分组读不到 → state.collapsed）
local function readLog()
    local out, header = {}, nil
    local n = 0
    if C_QuestLog and C_QuestLog.GetNumQuestLogEntries then n = select(1, C_QuestLog.GetNumQuestLogEntries()) or 0
    elseif GetNumQuestLogEntries then n = select(1, GetNumQuestLogEntries()) or 0 end
    state.collapsed = false
    for i = 1, tonumber(n) or 0 do
        local title, lvl, isHeader, collapsed, isComplete, qid
        if C_QuestLog and C_QuestLog.GetInfo then
            local ok, info = pcall(C_QuestLog.GetInfo, i)
            if ok and type(info) == "table" then
                title, lvl, isHeader, collapsed, qid = safe(info.title), safe(info.level), info.isHeader, info.isCollapsed, safe(info.questID)
                if qid and not isHeader and C_QuestLog.IsComplete then local okc, c = pcall(C_QuestLog.IsComplete, qid); isComplete = okc and c == true end
            end
        elseif GetQuestLogTitle then
            local ok, t1, t2, _, t4, t5, t6, _, t8 = pcall(GetQuestLogTitle, i)   -- 经典：title, level, group, isHeader, collapsed, isComplete(1 / -1 失败), freq, questID
            if ok then title, lvl, isHeader, collapsed, isComplete, qid = safe(t1), safe(t2), t4, t5, (t6 == 1 or t6 == true), safe(t8) end
        end
        if isHeader then
            header = title
            if collapsed then state.collapsed = true end
        else
            qid = tonumber(qid)
            if qid and qid > 0 and isComplete then
                out[#out + 1] = { i = i, id = qid, title = title or ("#" .. qid), qlv = tonumber(lvl) or 0, logZone = header }
            end
        end
    end
    return out
end

-- 扫一遍（节流）：返回清单；force 忽略节流（任务日志变了）
function ns.TurnInScan(force)
    local t = now()
    if state.list and not force and (not state.dirty or t - state.at < THROTTLE) then return state.list end
    local plv = (UnitLevel and tonumber(UnitLevel("player"))) or 1
    local list = readLog()
    -- 要读 API 的：没缓存或缓存时的等级不是现在的。战斗中 / 任务日志开着（选中会改右边详情）不读，用兜底数据
    local canApi = GetQuestLogRewardXP and not inCombat() and not logShown()
    local need = {}
    for _, q in ipairs(list) do
        local c = cache[q.id]
        if not (c and c.lv == plv and c.src == "api") then need[#need + 1] = q end
    end
    if canApi and #need > 0 then
        local sel = getSel()
        for _, q in ipairs(need) do
            if setSel(q.i, q.id) then
                local ok, xp = pcall(GetQuestLogRewardXP)
                xp = ok and tonumber(safe(xp)) or nil
                if xp and xp > 0 then cache[q.id] = { lv = plv, xp = xp, src = "api" } end
            end
        end
        restoreSel(sel)   -- ⛔ 一定选回玩家原来选中的那条
    end
    local total = 0
    for _, q in ipairs(list) do
        local c = cache[q.id]
        local base, npc = ns.ZoneQXQuestData(q.id)
        q.npc = npc
        if c and c.lv == plv then q.xp, q.src = c.xp, c.src
        elseif base then q.xp, q.src = ns.ZoneQXDecay(base, q.qlv, plv), "data"
        else q.xp, q.src = 0, nil end
        total = total + (q.xp or 0)
    end
    table.sort(list, function(a, b) if (a.xp or 0) ~= (b.xp or 0) then return (a.xp or 0) > (b.xp or 0) end return a.id < b.id end)
    state.list, state.at, state.dirty, state.total, state.plv = list, t, false, total, plv
    if not canApi and #need > 0 then state.dirty = true end   -- 战斗 / 日志开着时用的兜底：脱战后下次再读一遍
    return list, total
end

-- 顶部一行文字（没有已完成未交 / 60 级 → nil）；返回 文字, 个数, 经验, 到几级
function ns.TurnInSummary(cur)
    local plv = tonumber(cur) or (UnitLevel and tonumber(UnitLevel("player"))) or 1
    if plv >= MAX_LV then return nil end
    local list = ns.TurnInScan()
    if not list or #list == 0 then return nil end
    local total = state.total or 0
    local xp0 = (UnitXP and tonumber(UnitXP("player"))) or 0
    local max0 = UnitXPMax and tonumber(UnitXPMax("player")) or nil
    local from = ns.ZoneQXLevelAfter(plv, xp0, 0, max0)
    local to = ns.ZoneQXLevelAfter(plv, xp0, total, max0)
    local unknown = 0
    for _, q in ipairs(list) do if not q.src then unknown = unknown + 1 end end
    local txt
    if total > 0 then
        txt = string.format(L("手上 %d 个任务已完成未交，交掉约 +%s 级（到 %s）", "%d finished quests not turned in: about +%s levels (to %s)"),
            #list, fmt1(to - from), fmt1(to))
    else
        txt = string.format(L("手上 %d 个任务已完成未交", "%d finished quests not turned in"), #list)
    end
    if unknown > 0 and total > 0 then txt = txt .. string.format(L("（%d 个经验未知）", " (%d unknown)"), unknown) end
    return txt, #list, total, to
end

function ns.TurnInDirty() state.dirty = true end

-- 事件：任务日志变了 → 标脏（下次画规划页 / 开清单时重扫）；清单开着就跟着刷
local ev = CreateFrame and CreateFrame("Frame")
if ev then
    ev:RegisterEvent("QUEST_LOG_UPDATE"); ev:RegisterEvent("PLAYER_LEVEL_UP"); ev:RegisterEvent("PLAYER_REGEN_ENABLED")
    ev:SetScript("OnEvent", function(_, e)
        if e ~= "PLAYER_REGEN_ENABLED" then state.dirty = true end
        if ns.TurnInBox and ns.TurnInBox:IsShown() and not inCombat() and C_Timer and C_Timer.After then
            C_Timer.After(THROTTLE, function() if ns.TurnInBox and ns.TurnInBox:IsShown() then ns.TurnInListShow() end end)
        end
    end)
end

-- ---------- 清单弹框 ----------
local box
local function build()
    local f = CreateFrame("Frame", "GearInsightForeverTurnIn", UIParent, BackdropTemplateMixin and "BackdropTemplate" or nil)
    f:SetSize(520, 400); f:SetPoint("CENTER", 0, 30); f:SetFrameStrata("DIALOG")
    if f.SetBackdrop then
        f:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border", edgeSize = 12,
            insets = { left = 3, right = 3, top = 3, bottom = 3 } })
        f:SetBackdropColor(0.04, 0.045, 0.06, 0.97); f:SetBackdropBorderColor(0.2, 1, 0.6, 1)
    end
    f:EnableMouse(true); f:SetMovable(true); f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", f.StartMoving); f:SetScript("OnDragStop", f.StopMovingOrSizing)
    if UISpecialFrames then table.insert(UISpecialFrames, "GearInsightForeverTurnIn") end
    f.title = f:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge"); f.title:SetPoint("TOPLEFT", 14, -12); f.title:SetPoint("RIGHT", -30, 0)
    f.title:SetJustifyH("LEFT")
    local close = CreateFrame("Button", nil, f, "UIPanelCloseButton"); close:SetPoint("TOPRIGHT", -2, -2)
    close:SetScript("OnClick", function() f:Hide() end)
    f.foot = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall"); f.foot:SetPoint("BOTTOMLEFT", 14, 10); f.foot:SetPoint("RIGHT", -14, 0)
    f.foot:SetJustifyH("LEFT")
    local sf, c = ns.Scroll(f, 8, -40, 504, 400 - 48 - 30)
    f.sf, f.child, f.rows = sf, c, {}
    f:Hide()
    return f
end

local function row(i)
    local r = box.rows[i]
    if r then return r end
    r = CreateFrame("Frame", nil, box.child)
    r:SetHeight(36)
    r.bg = r:CreateTexture(nil, "BACKGROUND"); r.bg:SetAllPoints(); r.bg:SetColorTexture(1, 1, 1, 0.04)
    r.t = r:CreateFontString(nil, "OVERLAY", "GameFontNormal"); r.t:SetPoint("TOPLEFT", 8, -4); r.t:SetPoint("RIGHT", -96, 0); r.t:SetJustifyH("LEFT")
    r.s = r:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall"); r.s:SetPoint("TOPLEFT", r.t, "BOTTOMLEFT", 0, -2); r.s:SetPoint("RIGHT", -96, 0); r.s:SetJustifyH("LEFT")
    r.xp = r:CreateFontString(nil, "OVERLAY", "GameFontHighlight"); r.xp:SetPoint("RIGHT", -8, 0); r.xp:SetJustifyH("RIGHT")
    box.rows[i] = r
    return r
end

-- 清单一行的「交给谁 · 在哪图」：有数据用交任务 NPC + 它所在地图；没有就写任务日志里的分组名
function ns.TurnInWhere(q)
    local zh, en, m = ns.ZoneQXNpcInfo(q.npc)
    local who = zh and L(zh, (en ~= "" and en) or zh) or nil
    local where = mapName(m) or q.logZone
    if who and where then return string.format(L("交给 %s · %s", "Turn in: %s · %s"), who, where) end
    if who then return string.format(L("交给 %s", "Turn in: %s"), who) end
    if where then return string.format(L("任务日志分组：%s", "Quest log: %s"), where) end
    return L("交任务的人待补", "Turn-in NPC unknown")
end

function ns.TurnInListShow()
    box = box or build()
    ns.TurnInBox = box
    local list = ns.TurnInScan(true) or {}
    local txt = ns.TurnInSummary() or L("手上没有已完成未交的任务", "No finished quests waiting")
    box.title:SetText("|cff33ff99" .. L("攒着的任务", "Quests to turn in") .. "|r  |cffcccccc" .. txt .. "|r")
    for _, r in ipairs(box.rows) do r:Hide() end
    local y = 0
    for i, q in ipairs(list) do
        local r = row(i)
        r.t:SetText("|cffffd100" .. q.title .. "|r" .. (q.qlv > 0 and ("  |cff888888[" .. q.qlv .. "]|r") or ""))
        r.s:SetText(ns.TurnInWhere(q))
        r.xp:SetText(q.src and ((q.src == "data" and "|cffc8c8c8~" or "|cff33ff99") .. q.xp .. "|r " .. L("经验", "XP")) or ("|cff808080" .. L("经验未知", "XP ?") .. "|r"))
        r:ClearAllPoints(); r:SetPoint("TOPLEFT", 0, y); r:SetPoint("RIGHT", box.child, "RIGHT", 0, 0); r:Show()
        y = y - 40
    end
    box.child:SetHeight(-y + 4)
    local foot = L("绿色 = 游戏里读到的奖励经验；「~」= 按任务数据和你的等级估算（战斗中 / 任务日志开着时不读游戏）。不含经验加成。",
        "Green = reward XP read from the game; \"~\" = estimated from our data and your level. Bonuses not included.")
    if state.collapsed then foot = foot .. L(" 任务日志里有折叠的分组，里面的任务没读到。", " Some quest log headers are collapsed and were not read.") end
    box.foot:SetText("|cff888888" .. foot .. "|r")
    box:Show()
end

-- 规划页顶部那一行（PagePlan 建好 / 摆好行后交给这里填）：图标 + 汇总文字 + 「清单」按钮，点整行或按钮 = 清单弹框
function ns.TurnInFill(r, txt)
    r.ic:SetTexture("Interface\\Icons\\INV_Scroll_03"); r.ic:SetDesaturated(false); r.ic:Show()
    r.t:SetText("|cff33ff99" .. txt .. "|r")
    r.s:SetText("|cff888888" .. L("点击看清单：任务名 / 经验 / 交给谁·在哪图", "Click for the list: quest / XP / where to turn in") .. "|r")
    r:SetScript("OnClick", function() ns.TurnInListShow() end)
    r.btn:SetText(L("清单", "List")); r.btn:Show(); r.btn:SetScript("OnClick", function() ns.TurnInListShow() end)
    r:Show()
end
