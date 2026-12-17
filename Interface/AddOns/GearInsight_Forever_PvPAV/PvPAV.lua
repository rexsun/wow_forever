-- 12-16 奥特兰克山谷提醒（HOLD）：用户「调研并集合所有实用的奥特兰克山谷的提醒能力进入PVP战场模块」
--   只在奥山加载：战场助手 _PvPBG 进战场时认出是奥山（实例 ID 30 / 地名）才 LoadAddOn 这个子插件；塔楼 / 碉堡 / 墓地计时在 _PvPBG 里（所有战场共用）
--   数据源（⛔ 不读战斗日志、⛔ 不读第三方插件）：
--     传令官 / 首领喊话 CHAT_MSG_MONSTER_YELL（将军被攻击 / 阵亡、队长阵亡、伊弗斯 / 洛克霍拉降临、空军指挥官、矿洞易主）
--     单位读取（目标 / 焦点 / 鼠标 / 姓名板 / 团队目标碰到首领时读血量）· 背包 GetItemCount（任务物品）
--     界面顶部计分部件 C_UIWidgetManager（增援数：经典奥山没有，《无限》界面上有才显示）
--   暴雪原文出处同 _PvPBG/PvPBGText.lua（AzerothCore broadcast_text 三语对照），未在《无限》客户端逐句实测 → 认不出的记进 PvPBGText.miss
--   ⛔ 提醒只在本地显示（屏幕中央 / 聊天框本地一行），不往任何频道发言；音效默认关（设置「奥山提醒音效」）
local _, ns = ...; ns = _G.GearInsightForever or ns
if ns.PvPAV then return end
local A = {}
ns.PvPAV = A
local T = ns.PvPBGText
local L = function(cn, en) return ns.L and ns.L(cn, en) or cn end
local function secret(v) return v ~= nil and issecretvalue ~= nil and issecretvalue(v) end
local function num(v) return type(v) == "number" and not secret(v) end
local function now() return GetTime and GetTime() or 0 end
local function get(k) return A.M and A.M.Get(k) end

-- ---------- 名字 / 关键词（简 / 繁 / 英）----------
A.BOSS = {
    vanndar = { side = "Alliance", gen = true, cn = "范达尔·雷矛", en = "Vanndar", keys = { "vanndar", "范达尔", "范達爾" } },
    drek = { side = "Horde", gen = true, cn = "德雷克塔尔", en = "Drek'Thar", keys = { "drek'thar", "drekthar", "德雷克塔尔", "德雷克塔爾" } },
    balinda = { side = "Alliance", cn = "巴琳达", en = "Balinda", keys = { "balinda", "巴琳" } },
    galvangar = { side = "Horde", cn = "加尔范", en = "Galvangar", keys = { "galvangar", "加尔范", "加爾凡", "加尔文" } },
    ivus = { side = "Alliance", sum = true, cn = "伊弗斯", en = "Ivus", keys = { "ivus", "伊弗斯", "伊沃斯" } },
    lok = { side = "Horde", sum = true, cn = "洛克霍拉", en = "Lokholar", keys = { "lokholar", "洛克霍拉" } },
}
A.BOSS_ORDER = { "vanndar", "drek", "balinda", "galvangar", "ivus", "lok" }
A.MINES = {
    irondeep = { cn = "深铁矿洞", en = "Irondeep Mine", keys = { "irondeep", "深铁", "深鐵" } },
    coldtooth = { cn = "冷齿矿洞", en = "Coldtooth Mine", keys = { "coldtooth", "冷齿", "冷齒" } },
}
-- 任务物品（wowhead classic 物品 ID）：n = 一次上交的数量（调研核实过的才填，没填 = 只显示数量）
A.ITEMS = {
    { id = 17422, cn = "护甲碎片", en = "Armor Scraps", n = 20 },
    { id = 17423, cn = "风暴水晶", en = "Storm Crystal", n = 5, side = "Alliance", why = { "交给伊弗斯召唤任务", "for the Ivus summon" } },
    { id = 17306, cn = "联盟士兵的血", en = "Stormpike Soldier's Blood", n = 5, side = "Horde", why = { "交给洛克霍拉召唤任务", "for the Lokholar summon" } },
    { id = 17502, cn = "部落士兵的勋章", en = "Frostwolf Soldier's Medal", side = "Alliance" },
    { id = 17503, cn = "部落士官的勋章", en = "Frostwolf Lieutenant's Medal", side = "Alliance" },
    { id = 17504, cn = "部落指挥官的勋章", en = "Frostwolf Commander's Medal", side = "Alliance" },
    { id = 17326, cn = "联盟士兵的食物", en = "Stormpike Soldier's Flesh", side = "Horde" },
    { id = 17327, cn = "联盟士官的食物", en = "Stormpike Lieutenant's Flesh", side = "Horde" },
    { id = 17328, cn = "联盟指挥官的食物", en = "Stormpike Commander's Flesh", side = "Horde" },
    { id = 17642, cn = "奥特兰克山羊皮", en = "Alterac Ram Hide", side = "Alliance" },
    { id = 17643, cn = "霜狼毛皮", en = "Frostwolf Hide", side = "Horde" },
    { id = 17522, cn = "深铁矿洞补给品", en = "Irondeep Supplies" },
    { id = 17542, cn = "冷齿矿洞补给品", en = "Coldtooth Supplies" },
}
local KEEP = { "in my keep", "在我的要塞", "在我的要塞" }
local GEN_ATTACK = { "your general is under attack", "将军受到攻击", "將軍受到攻擊", "将军正在受到攻击", "將軍正在受到攻擊" }
local GEN_DEAD = { "general is dead", "将军死了", "將軍死了", "将军已经死了", "將軍已經死了" }
local DEAD = { "is dead", "死了", "死啦", "阵亡", "陣亡", "被击败", "被擊敗" }
local AIR = { "wing commander", "空军指挥官", "空軍指揮官", "joining the battle", "加入战斗", "加入戰鬥", "coming for you", "来了，雷矛", "guse", "jeztor", "mulverick", "ichman", "slidore", "vipore",
    "古斯", "杰斯托", "穆维里克", "艾克曼", "斯里多尔", "维波里" }
local MINE_TAKE = { "has taken the", "taken the", "占领了", "佔領了", "夺取了", "奪取了", "重新占领", "重新佔領" }
local NPC_OWN = { "troggs", "kobolds", "穴居人", "狗头人", "狗頭人" }

local function has(low, list) return T.Has(low, list) end
local function sideOf(low)
    if has(low, { "霜狼", "frostwolf" }) and not has(low, { "雷矛", "stormpike" }) then return "Horde" end
    if has(low, { "雷矛", "stormpike" }) and not has(low, { "霜狼", "frostwolf" }) then return "Alliance" end
    return T.FactionIn(low)
end
A.SideOf = sideOf

-- ---------- 本地提醒（节流：同一件事 20 秒内只说一次）----------
A.said = {}
function A.Say(key, text, c, chat)
    local t = now()
    if A.said[key] and t - A.said[key] < 20 then return false end
    A.said[key] = t
    A.M.Center(text, c, get("avSound"))
    if chat then A.M.Print("|cffffd100[" .. L("奥山", "AV") .. "]|r " .. text) end
    A.log[#A.log + 1] = text
    return true
end
local function mine() return A.M.MyFaction() end
local function fname(f) return A.M.FName(f) end

-- ---------- 喊话 ----------
-- 返回 true = 这条是奥山专属消息、已处理（_PvPBG 不再往下认）
function A.OnMessage(ev, msg)
    if not A.M or not get("av") then return false end
    local orig = T.Clean(msg)
    if not orig or orig == "" then return false end
    local low = T.Low(orig)
    local my = mine()
    -- 将军被攻击（雷矛：「Soldiers of Stormpike, your General is under attack!」；霜狼要塞里德雷克塔尔：「Stormpike filth! In my keep?!」）
    if has(low, KEEP) or has(low, GEN_ATTACK) then
        local side = has(low, KEEP) and "Horde" or (sideOf(low) or "Alliance")
        if get("avBoss") then
            if side == my then A.Say("genatk" .. side, L("我方将军正被攻击！回防！", "Our general is under attack - defend!"), "r", true)
            else A.Say("genatk" .. side, L("敌方将军正被我方攻击", "The enemy general is under attack"), "g", false) end
        end
        A.genAt = A.genAt or {}
        A.genAt[side] = now()
        return true
    end
    if has(low, GEN_DEAD) then
        local side = sideOf(low)
        if get("avBoss") then
            if side == my then A.Say("gendead" .. tostring(side), L("我方将军阵亡", "Our general has died"), "r", true)
            else A.Say("gendead" .. tostring(side), L("敌方将军阵亡！", "The enemy general is dead!"), "g", true) end
        end
        return true
    end
    -- 队长阵亡（巴琳达 / 加尔范）
    for _, k in ipairs({ "balinda", "galvangar" }) do
        local b = A.BOSS[k]
        if has(low, b.keys) and has(low, DEAD) then
            if get("avCaptain") then
                A.Say("cap" .. k, string.format(L("%s（%s队长）阵亡", "%s (%s captain) is dead"), L(b.cn, b.en), fname(b.side)), b.side == my and "r" or "g", true)
            end
            A.dead = A.dead or {}
            A.dead[k] = now()
            return true
        end
    end
    -- 召唤：伊弗斯（联盟）/ 冰雪之王洛克霍拉（部落）
    for _, k in ipairs({ "ivus", "lok" }) do
        local b = A.BOSS[k]
        if has(low, b.keys) then
            A.summoned = A.summoned or {}
            A.summoned[k] = A.summoned[k] or now()
            if get("avSummon") then
                A.Say("sum" .. k, string.format(L("%s被召唤了（%s）", "%s has been summoned (%s)"), L(b.cn, b.en), fname(b.side)), b.side == my and "g" or "r", true)
            end
            return true
        end
    end
    -- 矿洞易主
    for k, m in pairs(A.MINES) do
        if has(low, m.keys) and has(low, MINE_TAKE) then
            local owner = has(low, NPC_OWN) and "NPC" or T.FactionIn(low:match("^(.-)has taken") or low:match("^(.-)占") or low:match("^(.-)佔") or low:match("^(.-)夺") or low:match("^(.-)奪") or low)
            A.mines[k] = { owner = owner, at = now() }
            -- 12-16 据点全状态：矿洞行也跟着换归属（怪物 = 中立灰）
            if A.M and A.M.BaseSet then A.M.BaseSet(L(m.cn, m.en), (owner == "Alliance" and "A") or (owner == "Horde" and "H") or "N") end
            if get("avMine") then
                local who = owner == "NPC" and L("怪物重新占回", "the mobs retook it") or fname(owner)
                A.Say("mine" .. k .. tostring(owner), string.format(L("%s：%s", "%s: %s"), L(m.cn, m.en), who), owner == my and "g" or "y", false)
            end
            return true
        end
    end
    -- 空军指挥官 / 空袭
    if ev == "CHAT_MSG_MONSTER_YELL" and has(low, AIR) then
        if get("avAir") then
            local s = orig
            if #s > 60 then s = s:sub(1, 60):gsub("[\128-\191]+$", ""):gsub("[\192-\255]$", "") .. "…" end
            A.Say("air" .. s, L("空军：", "Air: ") .. s, "y", true)
        end
        return true
    end
    return false
end

-- ---------- 首领血量（碰到谁读谁）----------
A.hp = {}
local function bossOf(u)
    local ok, ex = pcall(UnitExists, u)
    if not ok or secret(ex) or not ex then return nil end
    local okn, n = pcall(UnitName, u)
    if not okn or type(n) ~= "string" or secret(n) then return nil end
    local low = T.Low(n)
    for _, k in ipairs(A.BOSS_ORDER) do if has(low, A.BOSS[k].keys) then return k end end
end
function A.TouchBoss(u)
    local k = bossOf(u)
    if not k then return end
    local ok1, h = pcall(UnitHealth, u)
    local ok2, m = pcall(UnitHealthMax, u)
    if ok1 and ok2 and num(h) and num(m) and m > 0 then A.hp[k] = { pct = h / m, at = now() } end
end
function A.ScanBoss()
    for _, u in ipairs({ "target", "focus", "mouseover" }) do A.TouchBoss(u) end
    local get_ = C_NamePlate and C_NamePlate.GetNamePlates
    if get_ then
        local ok, plates = pcall(get_)
        if ok and type(plates) == "table" then
            for _, p in ipairs(plates) do local u = p.namePlateUnitToken; if type(u) == "string" then A.TouchBoss(u) end end
        end
    end
    local okN, n = pcall(GetNumGroupMembers)
    if okN and num(n) and IsInRaid and IsInRaid() then for i = 1, n do A.TouchBoss("raid" .. i .. "target") end end
end

-- ---------- 背包任务物品 ----------
A.cnt, A.told = {}, {}
local function itemName(it)
    local f = (C_Item and C_Item.GetItemNameByID) or nil
    if f then local ok, n = pcall(f, it.id); if ok and type(n) == "string" and n ~= "" then return n end end
    local g = (C_Item and C_Item.GetItemInfo) or GetItemInfo
    if g then local ok, n = pcall(g, it.id); if ok and type(n) == "string" and n ~= "" then return n end end
    return L(it.cn, it.en)
end
A.ItemName = itemName
function A.ScanItems()
    local gc = (C_Item and C_Item.GetItemCount) or GetItemCount
    if not gc then return end
    for _, it in ipairs(A.ITEMS) do
        local ok, c = pcall(gc, it.id)
        c = (ok and num(c)) and c or 0
        local old = A.cnt[it.id] or 0
        A.cnt[it.id] = c
        if it.n and c >= it.n and old < it.n and get("avItems") and not A.told[it.id] then
            A.told[it.id] = true
            local why = it.why and L(it.why[1], it.why[2]) or L("回基地交任务", "turn it in at base")
            A.Say("item" .. it.id, string.format(L("%s 已有 %d 个，够交一次了（%s）", "%s: %d - enough for a turn-in (%s)"), itemName(it), c, why), "y", true)
        elseif it.n and c < it.n then
            A.told[it.id] = nil
        end
    end
end

-- ---------- 增援数（界面顶部计分部件；经典奥山没有）----------
A.REINF = { "reinforcement", "增援", "援軍", "援军" }
A.widgets = {}
local function wtexts(id, wtype)
    local W = C_UIWidgetManager
    local out = {}
    for _, fn in ipairs({ "GetIconAndTextWidgetVisualizationInfo", "GetDoubleStatusBarWidgetVisualizationInfo", "GetTextWithStateWidgetVisualizationInfo", "GetDoubleIconAndTextWidgetVisualizationInfo" }) do
        local f = W[fn]
        if f then
            local ok, info = pcall(f, id)
            if ok and type(info) == "table" then
                for _, k in ipairs({ "text", "leftBarTooltip", "rightBarTooltip", "label", "tooltip" }) do
                    local v = info[k]
                    if type(v) == "string" and not secret(v) and v ~= "" then out[#out + 1] = v end
                end
                if num(info.leftBarValue) and num(info.rightBarValue) then out.lr = { info.leftBarValue, info.rightBarValue } end
            end
        end
    end
    return out
end
function A.ReadReinf()
    local W = C_UIWidgetManager
    if not (W and W.GetTopCenterWidgetSetID and W.GetAllWidgetsBySetID) then return nil end
    local ok, set = pcall(W.GetTopCenterWidgetSetID)
    if not ok or not set then return nil end
    local ok2, list = pcall(W.GetAllWidgetsBySetID, set)
    if not ok2 or type(list) ~= "table" then return nil end
    local r = {}
    local probe = {}
    for _, w in ipairs(list) do
        local tx = wtexts(w.widgetID, w.widgetType)
        for _, s in ipairs(tx) do
            probe[#probe + 1] = s
            local low = T.Low(T.Clean(s) or "")
            if has(low, A.REINF) then
                local n = tonumber(low:match("(%d+)%s*/") or low:match("(%d+)%s*$") or low:match("(%d+)"))
                local side = T.FactionIn(low) or sideOf(low)
                if n and side then r[side] = n end
                if tx.lr and not side then r.Alliance, r.Horde = tx.lr[1], tx.lr[2] end
            end
        end
    end
    A.widgets = probe
    if r.Alliance or r.Horde then return r end
    return nil
end
-- 记下两边的数和时间，按最近 2 分钟的掉速估谁先归零
A.hist = {}
function A.TickReinf()
    local r = A.ReadReinf()
    if not r then A.reinf = nil; return end
    A.reinf = r
    local t = now()
    A.hist[#A.hist + 1] = { t = t, a = r.Alliance, h = r.Horde }
    while #A.hist > 2 and t - A.hist[1].t > 120 do table.remove(A.hist, 1) end
end
function A.Predict()
    local h = A.hist
    if #h < 2 then return nil end
    local a, b = h[1], h[#h]
    local dt = b.t - a.t
    if dt < 20 or not (a.a and a.h and b.a and b.h) then return nil end
    local ra, rh = (a.a - b.a) / dt, (a.h - b.h) / dt
    local ta = ra > 0 and b.a / ra or math.huge
    local th = rh > 0 and b.h / rh or math.huge
    if ta == math.huge and th == math.huge then return nil end
    if ta < th then return "Alliance", ta else return "Horde", th end
end

-- ---------- 计时器面板里的奥山行 ----------
function A.Lines()
    local out = {}
    local t = now()
    local my = mine()
    if get("avReinf") and A.reinf then
        out[#out + 1] = { L("增援", "Reinforcements"), string.format("%s %s / %s %s", L("联", "A"), tostring(A.reinf.Alliance or "?"), L("部", "H"), tostring(A.reinf.Horde or "?")), 0.9, 0.9, 0.9 }
        local side, secs = A.Predict()
        if side then
            out[#out + 1] = { string.format(L("按掉速 %s先归零", "%s runs out first"), fname(side)), A.M.MMSS and A.M.MMSS(secs) or "", side == my and 1 or 0.4, side == my and 0.4 or 1, 0.4 }
        end
    end
    if get("avBoss") or get("avCaptain") or get("avSummon") then
        for _, k in ipairs(A.BOSS_ORDER) do
            local b, x = A.BOSS[k], A.hp[k]
            local want = (b.gen and get("avBoss")) or (b.sum and get("avSummon")) or (not b.gen and not b.sum and get("avCaptain"))
            if want and x and t - x.at < 30 then
                local r, g, bl = A.M.FRGB(b.side)
                out[#out + 1] = { L(b.cn, b.en), string.format("%d%%", math.floor(x.pct * 100 + 0.5)), r, g, bl }
            end
        end
    end
    if get("avSummon") and A.summoned then
        for k, at in pairs(A.summoned) do
            local b = A.BOSS[k]
            local r, g, bl = A.M.FRGB(b.side)
            out[#out + 1] = { string.format(L("%s已降临", "%s summoned"), L(b.cn, b.en)), A.M.MMSS and A.M.MMSS(t - at) or "", r, g, bl }
        end
    end
    if get("avMine") and not (A.M.Get("timer") and A.M.Get("timerAll")) then   -- 12-16 据点全状态开着时矿洞在「矿洞」组里，这里不重复
        for _, k in ipairs({ "irondeep", "coldtooth" }) do
            local m = A.mines[k]
            if m then local r, g, bl = A.M.FRGB(m.owner); out[#out + 1] = { L(A.MINES[k].cn, A.MINES[k].en), m.owner == "NPC" and L("怪物", "mobs") or fname(m.owner), r, g, bl } end
        end
    end
    if get("avItems") then
        for _, it in ipairs(A.ITEMS) do
            local c = A.cnt[it.id] or 0
            if c > 0 then
                local s = tostring(c)
                if it.n then s = s .. "/" .. it.n end
                out[#out + 1] = { itemName(it), s, (it.n and c >= it.n) and 0.3 or 0.85, (it.n and c >= it.n) and 1 or 0.85, (it.n and c >= it.n) and 0.4 or 0.85 }
            end
        end
    end
    return out
end

-- ---------- 进 / 出 / 每秒 ----------
local acc = 0
function A.Tick()
    if not get("av") then return end
    acc = acc + 1
    if get("avBoss") or get("avCaptain") or get("avSummon") then A.ScanBoss() end
    if acc % 2 == 0 and get("avReinf") then A.TickReinf() end
    if acc % 3 == 0 then A.ScanItems() end
end
function A.Enter(M)
    A.M = M
    A.mines, A.hp, A.hist, A.said, A.log = {}, {}, {}, {}, {}
    A.summoned, A.dead, A.genAt, A.reinf = nil, nil, nil, nil
    A.cnt, A.told = {}, {}
    A.ScanItems()
    -- 进场时已经够数的不提醒（只在跨过门槛那一刻提醒）
    for _, it in ipairs(A.ITEMS) do if it.n and (A.cnt[it.id] or 0) >= it.n then A.told[it.id] = true end end
end
function A.Leave()
    A.mines, A.hp, A.hist, A.said, A.log = {}, {}, {}, {}, {}
    A.summoned, A.dead, A.genAt, A.reinf = nil, nil, nil, nil
    A.cnt, A.told = {}, {}
end
A.mines, A.hp, A.log = {}, {}, {}
