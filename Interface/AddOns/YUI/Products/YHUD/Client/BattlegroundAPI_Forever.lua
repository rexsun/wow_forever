local YUI = _G.YUI
local HUD = YUI and YUI.YHUD
if not (HUD and YUI.IsForever == true) or HUD.BattlegroundAPI then return end

local API = {}
HUD.BattlegroundAPI = API

local security = YUI.API and YUI.API.Security
local secret = security and security.IsSecretValue or _G.issecretvalue
local accessible = security and security.CanAccessTable or _G.canaccesstable
local function Public(v)
    if secret and secret(v) then return nil end
    return v
end

local function Readable(t)
    if type(Public(t)) ~= "table" then return false end
    -- 无 canaccesstable 的客户端上，公共适配层返回 nil。
    if not accessible then return true end
    local ok = accessible(t)
    return ok == true or (ok == nil and not _G.canaccesstable)
end

local function Number(v)
    if type(Public(v)) == "number" and v >= 0 and v < math.huge then return v end
end

local function Read(fn, ...)
    if type(fn) ~= "function" then return nil end
    local ok, value = pcall(fn, ...)
    if ok then return Public(value) end
end

function API:Now()
    return Number(GetTime())
end

local maps = { [529] = "ab", [489] = "ws", [30] = "av", [2997] = "ds" }
function API:Context()
    local system = YUI.API and YUI.API.System
    local kind, id
    if system and system.GetCombatLogContext then
        local area, _, instance = system.GetCombatLogContext()
        kind, id = Public(area), Number(instance)
    elseif _G.GetInstanceInfo then
        local _, area, _, _, _, _, _, instance = GetInstanceInfo()
        kind, id = Public(area), Number(instance)
    end
    -- 只对已明确是战场、尚无有效编号的首帧补查，未知的正数编号不属于支持范围。
    if kind == "pvp" then return maps[id], true, not id or id == 0 end
    return nil, kind == "arena" or kind == nil
end

function API:Team()
    local faction = Read(_G.UnitFactionGroup, "player")
    if faction == "Alliance" then return "A" end
    if faction == "Horde" then return "H" end
end

function API:Phase()
    local value = Read(C_PvP and C_PvP.GetActiveMatchState)
    local winner = Number(Read(_G.GetBattlefieldWinner))
    if value == 5 then return "end" end
    if winner and winner <= 2 then return "end", value == 3 end
    if value == 3 then return "battle" end
    -- 仅 Engaged 可确认开战。缺少阶段接口时，运行时仍可接受明确的开战事件。
    if value ~= nil then return "ready", false, value == 1 or value == 2 end
end

function API:Invite()
    if not (_G.GetBattlefieldStatus and _G.GetBattlefieldPortExpiration) then return end
    local count = Number(Read(_G.GetMaxBattlefieldID)) or Number(MAX_BATTLEFIELD_QUEUES) or 3
    for i = 1, math.min(count, 16) do
        local ok, status, name, _, _, _, queue = pcall(GetBattlefieldStatus, i)
        if secret and secret(queue) then return end
        name, queue = Public(name), Public(queue)
        if ok and Public(status) == "confirm" and type(name) == "string" and name ~= ""
            and (not queue or queue == "BATTLEGROUND") then
            local left = Number(Read(_G.GetBattlefieldPortExpiration, i))
            if left and left > 0 and left <= 180 then
                for id, map in pairs(maps) do
                    local zone = Read(_G.GetRealZoneText, id)
                    if name == zone or name == HUD.BattlegroundModel:MapName(map) then
                        return map, left, i
                    end
                end
            end
        end
    end
end

function API:Spirit()
    local left = Number(Read(_G.GetAreaSpiritHealerTime))
    if left and left > 0 and left <= 60 then return left end
end

function API:Gate(timerType, left, total)
    local timer = Enum and Enum.StartTimerType
    if Public(timerType) ~= (timer and timer.PvPBeginTimer or 0) then return end
    left, total = Number(left), Number(total)
    if left and left > 0 and left <= 180 then
        return left, total and total >= left and total <= 180 and total or math.max(left, 120)
    end
    if left == 0 then return 0 end
end

-- 只识别可见的战场开门计时，忽略复用池中的空闲条和队伍倒数。
local function GateTimerVisible()
    local tracker = _G.TimerTracker
    local list = Readable(tracker) and tracker.timerList
    if not Readable(list) then return false end
    local kind = Enum and Enum.StartTimerType and Enum.StartTimerType.PvPBeginTimer or 0
    for i = 1, #list do
        local bar = list[i]
        if Readable(bar) and Public(bar.type) == kind and Public(bar.isFree) == false
            and Public(bar:IsVisible()) == true and (Number(bar:GetEffectiveAlpha()) or 0) > 0 then
            return true
        end
    end
    return false
end

function API:HasGateTimer()
    return Read(GateTimerVisible) == true
end

-- 71619 的顶部集合。其余同类型控件可能属于野外地图，不能按外观认领。
local objective = { ab = 1645, ds = 7860, ws = 1640 }
function API:Widget(map, widget)
    if not Readable(widget) then return end
    local id = Number(widget.widgetID)
    if not id then return end
    if id == objective[map] then return map == "ws" and "score" or "points" end
    if map == "ws" and (id == 1891 or id == 1892)
        or map == "ab" and (id == 1893 or id == 1894 or id == 7467)
        or map == "ds" and id == 7467 then return "score" end
end

local function Shown(info)
    return Readable(info) and Public(info.shownState) == 1
end

local function Fraction(id)
    local info = Read(C_UIWidgetManager.GetIconAndTextWidgetVisualizationInfo, id)
    -- 图文比分用 state，0 隐藏、1–3 可见。双进度条和旗帜行才用 shownState。
    if not Readable(info) then return end
    local state = Number(info.state)
    if state ~= 1 and state ~= 2 and state ~= 3 then return end
    local text = Public(info.text)
    if type(text) ~= "string" then return end
    local score, maximum = text:match("(%d+)%s*/%s*(%d+)%s*$")
    if not score or text:find("%d[,.]%d") then return end
    return tonumber(score), tonumber(maximum), state
end

function API:Score(map)
    if not C_UIWidgetManager then return end
    if map == "ab" or map == "ds" then
        local info = Read(C_UIWidgetManager.GetDoubleStatusBarWidgetVisualizationInfo, 7467)
        if Shown(info) then
            local limit = Number(info.leftBarMax)
            local a, h = Number(info.leftBarValue), Number(info.rightBarValue)
            if a and h and limit and limit > 0 and limit == Number(info.rightBarMax) then
                return a, h, limit, 7467
            end
            return
        end
    end
    local id = map == "ws" and 1891 or map == "ab" and 1893
    if not id then return end
    local a, maxA, stateA = Fraction(id)
    local h, maxH, stateH = Fraction(id + 1)
    if a and h and maxA == maxH then
        -- 战歌 1891 是联盟比分配部落旗，1892 反之。状态 2 是原生闪烁提示。
        return a, h, maxA, id, stateA, stateH
    end
end

-- UiWidgetStringSource：左右两排顺序不同。下标映射到模型点位，不解析本地化提示。
local rows = {
    ab = { left = { 5, 4, 3, 2, 1 }, right = { 1, 2, 3, 4, 5 } },
    ds = { left = { 5, 2, 1, 3, 4 }, right = { 5, 4, 3, 1, 2 } },
}
local function Icons(icons, order, result)
    if not Readable(icons) then return false end
    for i = 1, #order do
        local icon = icons[i]
        if not Readable(icon) then return false end
        local state = Number(icon.iconState)
        if state ~= 0 and state ~= 1 and state ~= 2 then return false end
        result[order[i]] = state
    end
    return true
end

function API:Icons(map, left, right)
    local order = rows[map]
    if not (order and C_UIWidgetManager) then return end
    local id = objective[map]
    local info = Read(C_UIWidgetManager.GetDoubleStateIconRowVisualizationInfo, id)
    if not Shown(info) or not Icons(info.leftIcons, order.left, left)
        or not Icons(info.rightIcons, order.right, right) then return end
    for i = 1, 5 do
        if left[i] > 0 and right[i] > 0 then return end
    end
    if map == "ds" and (left[5] == 2 or right[5] == 2) then return end
    return id
end

-- AreaPOI 的不同归属各有独立 ID。按模型顺序列出联盟、部落、联盟争夺、
-- 部落争夺、中立或已毁。奥山两座矿洞不计作墓地或塔。
local pois = {
    ab = {
        {1610,1611,1612,1613,1609}, {1625,1626,1627,1628,1624}, {1615,1616,1617,1618,1614},
        {1620,1621,1622,1623,1619}, {1630,1631,1632,1633,1629},
    },
    av = {
        {1250,nil,1353,1354,1352}, {1249,nil,1356,1357,1355}, {1208,1398,1399,1400},
        {1251,nil,1381,1382,1380}, {1350,1392,1393,1394}, {1347,nil,1390,1391,1389},
        {1386,1209,1388,1387,1682}, {nil,1252,1379,1378,1377}, {1374,1349,1375,1376},
        {nil,1254,1407,1406,1405}, {1368,1210,1369,1370}, {nil,1527,1530,1529,1528},
        {nil,1255,1363,1364,1362}, {1348,1395,1396,1397}, {1371,1351,1373,1372},
    },
}
local lookup = {}
for map, list in pairs(pois) do
    lookup[map] = {}
    for point, variants in ipairs(list) do
        for code, id in pairs(variants) do lookup[map][id] = point * 10 + code end
    end
end

function API:POIs(map, codes, seconds)
    local list = pois[map]
    if not list then return end
    local zone = map == "ab" and 1461 or 1459
    local api = C_AreaPoiInfo
    for i = 1, #list do codes[i], seconds[i] = nil, nil end
    local ids = Read(api and api.GetAreaPOIForMap, zone)
    if not Readable(ids) then return end
    for i = 1, math.min(#ids, 96) do
        local id = Number(ids[i])
        local value = lookup[map][id]
        if value then
            local point, code = math.floor(value / 10), value % 10
            if codes[point] and codes[point] ~= code then
                -- 切换过程中同时出现两种归属，等下一次快照。
                codes[point], seconds[point] = false, nil
            elseif codes[point] ~= false then
                codes[point] = code
                if code == 3 or code == 4 then
                    seconds[point] = Number(Read(api.GetAreaPOISecondsLeft, id))
                end
            end
        end
    end
end

-- 输入取决于客户端发送的系统语句，和界面语言覆盖无关。只返回动作，不保留玩家文本。
function API:Notice(map, event, text)
    text = Public(text)
    if type(text) ~= "string" or #text > 1024 then return end
    if event == "CHAT_MSG_MONSTER_YELL" then
        if map ~= "av" then return end
        if text:find("WHO DARES SUMMON LOKHOLAR", 1, true) or text:find("胆敢召唤洛克霍拉", 1, true)
            or text:find("膽敢召喚洛克霍拉", 1, true) then return "boss", "H" end
        if text:find("Ivus must purge", 1, true) or text:find("伊弗斯必须将你们", 1, true)
            or text:find("伊弗斯必須將你們", 1, true) then return "boss", "A" end
        return
    end
    if event == "CHAT_MSG_BG_SYSTEM_NEUTRAL" then
        local n = text:match("距离战斗开始还有(%d+)") or text:match("战斗将在(%d+)")
            or text:match("距離戰鬥開始還有(%d+)") or text:match("戰鬥將在(%d+)")
            or text:match("[Bb]attle.-begin.-in (%d+)") or text:match("^(%d+) .-until the [Bb]attle")
        if n == "30" and (text:find("秒") or text:find("seconds")) then return "start", 30 end
        if (n == "1" or n == "2") and (text:find("分") or text:find("minute")) then
            return "start", tonumber(n) * 60
        end
    end
    if map ~= "ws" then return end
    if text:find("flags are now placed", 1, true) or text:find("flags are now at their bases", 1, true)
        or text:find("旗帜被重新放置", 1, true)
        or text:find("旗幟已重置", 1, true) then return "reset" end
    local compact = text:gsub("%s+", "")
    local id
    if compact:find("Alliance[Ff]lag") or compact:find("联盟的旗帜") or compact:find("聯盟的旗幟")
        or compact:find("联盟军旗") or compact:find("聯盟軍旗") then id = 1
    elseif compact:find("Horde[Ff]lag") or compact:find("部落的旗帜") or compact:find("部落的旗幟")
        or compact:find("部落军旗") or compact:find("部落軍旗") then id = 2 end
    if not id then return end
    if compact:find("waspickedup") or compact:find("拔起") or compact:find("拔掉") then return "take", id end
    if compact:find("wasdropped") or compact:find("扔掉") or compact:find("丢下") or compact:find("丢掉")
        or compact:find("掉落") or compact:find("丟下") then return "drop", id end
    if compact:find("wasreturned") or compact:find("还到") or compact:find("還到") then return "home", id end
    if compact:find("capturedthe") or compact:find("夺取了") or compact:find("佔據了") then return "capture", id end
end
