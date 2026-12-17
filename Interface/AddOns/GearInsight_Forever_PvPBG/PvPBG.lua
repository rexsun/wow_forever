-- 12-16 战场助手核心（HOLD）：敌方名单 / 血量 / 旗子状态 / 据点计时；框体在 PvPBGUI.lua，消息解析在 PvPBGText.lua
--   触发：组队信标 _Group 的 PvPBGHook.lua —— 进 pvp 实例 + 至少一项开着才 LoadAddOn → M.Enter()；出战场 M.Leave()
--   ① 敌方名单：只用计分板 GetNumBattlefieldScores / GetBattlefieldScore（新客户端有 C_PvP.GetScoreInfo 先用它）拿 名字 / 阵营 / 职业；
--      阵营 0 = 部落、1 = 联盟；我方 = GetBattlefieldArenaFaction()（没有就按 UnitFactionGroup("player")）
--   ② 血量：没有战斗日志可读（《无限》不给），只能「碰到谁读谁」：姓名板 nameplateN、目标、焦点、鼠标指向、团队成员的目标 raidNtarget
--      → 记下 血量 / 时刻；超过 15 秒没碰到 = 显示「?」变暗。12.x 战斗中读到的可能是保密值：保密值不比较不算百分比，只原样交给血条（pcall）
--   ③ 名字：《无限》角色名是「名 姓」，UnitName 只回「名」→ 单位一律 GetUnitName(u, true)，去掉「-服务器」后对名单；对不上再按「名」唯一匹配
--   ④ 点击选中：SecureActionButtonTemplate（type = macro，macrotext = /targetexact 全名）。战斗中暴雪不许新建 / 改安全按钮属性 / 显示隐藏
--      → 进战场（战斗外）按本场人数预建按钮池（10 / 15 / 40），脱战时按名单重排；战斗中名单变了 = 排队，脱战才更新，框体底下标「战斗中新来 N 人」
--   ⛔ 不自动发言（只本地显示）；⛔ 不给暴雪全局赋值；⛔ 这里的文件晚于主插件加载：ns = _G.GearInsightForever or ns
local _, ns = ...; ns = _G.GearInsightForever or ns
if ns.PvPBG then return end
local M = {}
ns.PvPBG = M
local T = ns.PvPBGText
local L = function(cn, en) return ns.L and ns.L(cn, en) or cn end
M.L = L

local function G(n) return _G[n] end
local function secret(v) return v ~= nil and issecretvalue ~= nil and issecretvalue(v) end
M.Secret = secret
local function combat() return InCombatLockdown and InCombatLockdown() and true or false end
M.Combat = combat
local function now() return GetTime and GetTime() or 0 end
M.Now = now
function M.Get(k) if ns.PvPBGGet then return ns.PvPBGGet(k) end; local d = ns.PvPBGDefaults; return d and d[k] end
function M.Opt() if not ns.db then return {} end; ns.db.pvpbg = ns.db.pvpbg or {}; return ns.db.pvpbg end

-- 职业色（经典客户端 RAID_CLASS_COLORS 读不到时兜底）
M.CLASS_RGB = { WARRIOR = { 0.78, 0.61, 0.43 }, PALADIN = { 0.96, 0.55, 0.73 }, HUNTER = { 0.67, 0.83, 0.45 }, ROGUE = { 1, 0.96, 0.41 },
    PRIEST = { 1, 1, 1 }, SHAMAN = { 0, 0.44, 0.87 }, MAGE = { 0.25, 0.78, 0.92 }, WARLOCK = { 0.53, 0.53, 0.93 }, DRUID = { 1, 0.49, 0.04 },
    DEATHKNIGHT = { 0.77, 0.12, 0.23 }, MONK = { 0, 1, 0.6 }, DEMONHUNTER = { 0.64, 0.19, 0.79 }, EVOKER = { 0.2, 0.58, 0.5 } }
function M.ClassRGB(cls)
    local c = cls and RAID_CLASS_COLORS and RAID_CLASS_COLORS[cls]
    if type(c) == "table" and c.r then return c.r, c.g, c.b end
    c = M.CLASS_RGB[cls or ""] or { 0.7, 0.7, 0.7 }
    return c[1], c[2], c[3]
end
-- 12-16 用户「联盟蓝色，部落红色」：阵营色（据点整行 / 持旗人名字 / 奥山行都用它）；中立 / 不知道 = 灰白 M.FGRAY
M.FCOLOR = { Alliance = { 0.25, 0.55, 1 }, Horde = { 1, 0.25, 0.25 }, Neutral = { 1, 0.82, 0 } }
M.FGRAY = { 0.85, 0.85, 0.85 }
function M.FRGB(f) local c = (f == "Alliance" or f == "Horde") and M.FCOLOR[f] or M.FGRAY; return c[1], c[2], c[3] end
function M.FHex(f) local r, g, b = M.FRGB(f); return string.format("|cff%02x%02x%02x", math.floor(r * 255 + 0.5), math.floor(g * 255 + 0.5), math.floor(b * 255 + 0.5)) end
function M.FName(f)
    if f == "Alliance" then return L("联盟", "Alliance") elseif f == "Horde" then return L("部落", "Horde") end
    return "?"
end

-- ---------- 我方阵营 / 战场是哪张 ----------
function M.MyFaction()
    local f = G("GetBattlefieldArenaFaction")
    if f then
        local ok, v = pcall(f)
        if ok and not secret(v) then if v == 0 then return "Horde" elseif v == 1 then return "Alliance" end end
    end
    local ok, v = pcall(UnitFactionGroup, "player")
    if ok and (v == "Horde" or v == "Alliance") then return v end
    return "Horde"
end
-- 战场：AV / WSG / AB / EOTS / 其它（实例 ID：经典 30 / 489 / 529 / 566；名字兜底）
M.MAPS = { [30] = "AV", [489] = "WSG", [529] = "AB", [566] = "EOTS", [968] = "EOTS", [2107] = "AB", [2245] = "DWG", [726] = "TP" }
function M.Map()
    local ok, name, _, _, _, maxP, _, _, id = pcall(GetInstanceInfo)
    if not ok then return "?", 15 end
    local k = M.MAPS[tonumber(id) or -1]
    if not k and type(name) == "string" then
        local low = T.Low(name)
        if T.Has(low, { "奥特兰克", "奧特蘭克", "alterac" }) then k = "AV"
        elseif T.Has(low, { "战歌", "戰歌", "warsong" }) then k = "WSG"
        elseif T.Has(low, { "阿拉希", "arathi" }) then k = "AB"
        elseif T.Has(low, { "风暴之眼", "風暴之眼", "eye of the storm" }) then k = "EOTS" end
    end
    local per = ({ AV = 40, WSG = 10, AB = 15, EOTS = 15 })[k or ""]
    if not per then per = tonumber(maxP) and maxP > 0 and math.min(40, maxP) or 15 end
    return k or "?", per
end
-- 据点默认时长（消息里写了「1 分钟」就按消息）：奥山塔楼 / 墓地 5 分钟（经典 1.12 数值，2.3.0 才改成 4 分钟；未在《无限》实测）、阿拉希 1 分钟（消息原文写着）
--   地图据点图标给得出剩余秒数（C_AreaPoiInfo.GetAreaPOISecondsLeft）时以图标为准
M.CAP_SECS = { AV = 300, AB = 60 }

-- ---------- 名字 ----------
local function base(n)
    if type(n) ~= "string" or secret(n) then return nil end
    n = n:gsub("%-[^%-]*$", "")
    n = n:gsub("^%s+", ""):gsub("%s+$", "")
    if n == "" then return nil end
    return n
end
M.Base = base
local function first(n) return n and (n:match("^(%S+)%s") or n) end
M.First = first
-- 点击宏：先按全名精确选中；选不到再试不带服务器 / 只用「名」（《无限》UnitName 只回「名」）。都选不到 = 目标被清掉（汇报里写了）
function M.Macro(name)
    if type(name) ~= "string" or name == "" then return "" end
    local b, f = base(name) or name, first(base(name) or name)
    local t = { "/cleartarget", "/targetexact " .. name }
    if b ~= name then t[#t + 1] = "/targetexact [noexists] " .. b end
    if f and f ~= b then t[#t + 1] = "/targetexact [noexists] " .. f end
    if #t == 2 then return "/targetexact " .. name end
    return table.concat(t, "\n")
end

-- ---------- 敌方名单（计分板）----------
M.E = {}          -- [名字] = { name, cls, hp, mx, raw, rawMax, pct, at, dead, deadAt, tgt }
M.list = {}       -- 排好序的名字
local CLASS_OK = {}
for k in pairs(M.CLASS_RGB) do CLASS_OK[k] = true end
-- 计分板一行 → 名字、阵营（0 部落 / 1 联盟）、职业 token；新旧接口返回值位置不同：职业 token 在第 7~13 个返回值里找（是职业 token 的那个）
function M.ScoreRow(i)
    local P = C_PvP and C_PvP.GetScoreInfo
    if P then
        local ok, t = pcall(P, i)
        if ok and type(t) == "table" and type(t.name) == "string" then return t.name, t.faction, t.classToken end
    end
    local f = G("GetBattlefieldScore")
    if not f then return nil end
    local r = { pcall(f, i) }
    if not r[1] then return nil end
    local name, fac = r[2], r[7]
    local cls
    for j = 8, 14 do
        local v = r[j]
        if type(v) == "string" and not secret(v) and CLASS_OK[v] then cls = v; break end
    end
    return name, fac, cls
end
-- 读整张计分板 → 敌方名单有变化返回 true
function M.ReadScores()
    local f = G("GetNumBattlefieldScores")
    if not f then return false end
    local ok, n = pcall(f)
    if not ok or secret(n) or type(n) ~= "number" then return false end
    local mine = M.MyFaction() == "Alliance" and 1 or 0
    local seen, changed, nEnemy = {}, false, 0
    for i = 1, n do
        local name, fac, cls = M.ScoreRow(i)
        if type(name) == "string" and not secret(name) and name ~= "" and fac ~= nil and not secret(fac) and tonumber(fac) ~= mine then
            seen[name] = true
            nEnemy = nEnemy + 1
            local e = M.E[name]
            if not e then
                e = { name = name, key = base(name) }
                M.E[name] = e
                changed = true
            end
            if cls and e.cls ~= cls then e.cls = cls; changed = true end
        end
    end
    -- 计分板被玩家切到「只看我方」时一个敌人都读不到：这时不删名单（只在读到过敌人的那一轮里删走了的）
    if nEnemy > 0 then
        for name in pairs(M.E) do
            if not seen[name] then M.E[name] = nil; changed = true end
        end
    end
    if changed then M.Index() end
    return changed
end
-- 排序：职业 → 名字；建「名字 → 行」「名 → 全名（唯一时）」索引
function M.Index()
    local t = {}
    for name in pairs(M.E) do t[#t + 1] = name end
    table.sort(t, function(a, b)
        local ca, cb = M.E[a].cls or "~", M.E[b].cls or "~"
        if ca ~= cb then return ca < cb end
        return a < b
    end)
    M.list = t
    local byKey, byFirst = {}, {}
    for _, name in ipairs(t) do
        local k = M.E[name].key or name
        byKey[k] = name
        local fk = first(k)
        if byFirst[fk] == nil then byFirst[fk] = name else byFirst[fk] = false end
    end
    M.byKey, M.byFirst = byKey, byFirst
end
-- 单位 → 名单里的名字（不是敌方名单里的人 = nil）
function M.Who(u)
    local gn = G("GetUnitName")
    local n
    if gn then local ok, v = pcall(gn, u, true); if ok then n = base(v) end end
    if not n then local ok, v = pcall(UnitName, u); if ok then n = base(v) end end
    if not n or not M.byKey then return nil end
    if M.byKey[n] then return M.byKey[n] end
    local f = M.byFirst[first(n)]
    if f then return f end
    return nil
end
local function num(v) return type(v) == "number" and not secret(v) end
-- 碰到一个单位：记血量 / 死活
function M.Touch(u)
    local ok, ex = pcall(UnitExists, u)
    if not ok or secret(ex) or not ex then return nil end
    local name = M.Who(u)
    local e = name and M.E[name]
    if not e then return nil end
    local ok1, hp = pcall(UnitHealth, u)
    local ok2, mx = pcall(UnitHealthMax, u)
    e.at = now()
    if ok1 and ok2 then
        e.raw, e.rawMax = hp, mx
        if num(hp) and num(mx) and mx > 0 then e.pct = hp / mx else e.pct = nil end
    end
    local okd, dead = pcall(UnitIsDeadOrGhost, u)
    if okd and dead ~= nil and not secret(dead) then
        if dead and not e.dead then e.deadAt = now() end
        e.dead = dead and true or nil
    elseif e.pct == 0 then
        if not e.dead then e.deadAt = now() end
        e.dead = true
    end
    if e.pct and e.pct > 0 then e.dead = nil end
    M.dirty = true
    return name
end
-- 团队成员的目标：数每个敌人有几个人选着 + 顺手读血量
function M.ScanRaid()
    for _, e in pairs(M.E) do e.tgt = 0 end
    local okN, n = pcall(GetNumGroupMembers)
    n = (okN and num(n)) and n or 0
    local raid = IsInRaid and IsInRaid()
    for i = 1, n do
        local u = raid and ("raid" .. i .. "target") or (i == 1 and "target" or ("party" .. (i - 1) .. "target"))
        local name = M.Touch(u)
        if name then M.E[name].tgt = (M.E[name].tgt or 0) + 1 end
    end
    M.dirty = true
end
function M.ScanPlates()
    local get = C_NamePlate and C_NamePlate.GetNamePlates
    if not get then return end
    local ok, plates = pcall(get)
    if not ok or type(plates) ~= "table" then return end
    for _, p in ipairs(plates) do
        local u = p.namePlateUnitToken or (p.UnitFrame and p.UnitFrame.unit)
        if type(u) == "string" then M.Touch(u) end
    end
end
function M.Unit(name)   -- 目标 / 焦点是谁（敌方名单里的名字）
    return M.Who(name)
end
function M.TargetName() return M.Who("target") end
function M.FocusName() return M.Who("focus") end

-- ---------- 旗子 ----------
M.flags = {}   -- [Alliance / Horde / Neutral] = { st = base / carried / dropped, who, at }
function M.FlagEvent(r)
    if not r then return end
    local t = now()
    local function set(side, st, who)
        local f = M.flags[side] or {}
        M.flags[side] = f
        if st == "carried" then
            if f.st ~= "carried" or f.who ~= who then f.at = t end
        else
            f.at = t
        end
        f.st, f.who = st, who
    end
    if r.kind == "reset" then
        if r.side then set(r.side, "base") else for _, s in ipairs({ "Alliance", "Horde", "Neutral" }) do if M.flags[s] then set(s, "base") end end end
    elseif r.kind == "pickup" then set(r.side or "Neutral", "carried", r.who)
    elseif r.kind == "drop" then set(r.side or "Neutral", "dropped", (M.flags[r.side or "Neutral"] or {}).who)
    elseif r.kind == "return" then set(r.side or "Neutral", "base")
    elseif r.kind == "capture" then set(r.side or "Neutral", "base"); M.flags[r.side or "Neutral"].capBy = r.who
    end
    M.FlagNotice(r)
    M.flagDirty = true
end
-- 旗子事件的中央短提示（只本地显示）
function M.FlagNotice(r)
    if not M.Get("flag") or not M.Get("flagCenter") then return end
    local mine = M.MyFaction()
    local ours = r.side == mine
    local who = r.who or "?"
    local s, c
    if r.kind == "pickup" then
        if r.side == "Neutral" then s, c = string.format(L("%s 拿到了旗子", "%s has the flag"), who), "y"
        elseif ours then s, c = string.format(L("敌人 %s 拔起了我方旗！", "Enemy %s picked up our flag!"), who), "r"
        else s, c = string.format(L("%s 拿到了敌方旗", "%s picked up the enemy flag"), who), "g" end
    elseif r.kind == "drop" then
        if ours then s, c = L("我方旗被扔在地上了，快去夺回！", "Our flag was dropped - return it!"), "y"
        else s, c = L("敌方旗掉了", "The enemy flag was dropped"), "y" end
    elseif r.kind == "return" then
        if ours then s, c = L("我方旗已夺回", "Our flag was returned"), "g" else s, c = L("敌方旗被他们夺回", "The enemy returned their flag"), "y" end
    elseif r.kind == "capture" then
        if r.side == "Neutral" then s, c = L("旗子被夺下", "Flag captured"), "y"
        elseif ours then s, c = L("敌方夺旗成功", "The enemy captured our flag"), "r"
        else s, c = string.format(L("我方夺旗成功！（%s）", "We captured the flag! (%s)"), who), "g" end
    end
    if s then M.Center(s, c, M.Get("flagSound")) end
end
function M.FlagLine(side)
    local f = M.flags[side]
    if not f then return "base" end
    return f.st or "base", f.who, f.at
end

-- ---------- 据点计时 ----------
local function fst(f, cap) if f == "Alliance" then return cap and "Acap" or "A" elseif f == "Horde" then return cap and "Hcap" or "H" end end
M.timers = {}   -- [地名] = { place, by, endAt, secs, destroy, warned }
function M.BaseEvent(r, map)
    if not r or not r.place or r.place == "" then return end
    local t = now()
    if r.kind == "start" then
        local secs = r.secs or M.CAP_SECS[map or M.map or "?"] or 60
        M.timers[r.place] = { place = r.place, by = r.by, endAt = t + secs, secs = secs, destroy = r.destroy, bkey = M.BaseKey(r.place, map) }
        M.BaseSet(r.place, fst(r.by, true))
    else
        -- 12-16 据点全状态：占下 = 归属换成占下的一方；守住 = 回到守方；塔被摧毁 = 灰
        if r.kind == "done" and r.destroy then M.BaseSet(r.place, "dead") else M.BaseSet(r.place, fst(r.by)) end
        -- 占下 / 守住：去掉同名计时；消息地名和开始时不完全一样（带不带「the」）→ 互相包含也算
        if M.timers[r.place] then M.timers[r.place] = nil
        else
            for k in pairs(M.timers) do
                if r.place:find(k, 1, true) or k:find(r.place, 1, true) then M.timers[k] = nil end
            end
        end
    end
    M.timerDirty = true
end
-- ---------- 12-16 据点全状态（用户奥山实测「不全啊，墓地，还有联盟部落所有的塔」）----------
--   列表常驻显示本战场全部据点：墓地 / 联盟塔 / 部落塔 / 矿洞（阿拉希 5 个据点），每行 名字 + 归属（联盟蓝 / 部落红 / 谁在点 + 倒计时 / 已摧毁灰 / 中立灰）
--   数据源：① 地图据点图标 C_AreaPoiInfo.GetAreaPOIForMap / GetAreaPOIInfo（名字 + textureIndex / atlasName → 状态），每秒扫，中途进场一进来就全有；
--          ② 系统消息补充（谁在点、倒计时、占下 / 摧毁）；③ 两样都没有 = 按开局归属先摆上，标「?」（不当真）
--   ⛔ textureIndex → 状态 先按经典已知映射（M.TEX），未在《无限》实测：/gipvp poi 打印当前地图所有图标 名字 / textureIndex / atlas 用来校准
--   key = 下面表里的序号（三语关键词认同一个据点，客户端显示的真名以图标 / 消息里的为准）；认不出的图标按名字自己归组
M.BASEDEF = {
    AV = {
        { "gy", "A", "雷矛急救站", "Stormpike Aid Station", { "雷矛急救", "aid station" } },
        { "gy", "A", "雷矛墓地", "Stormpike Graveyard", { "雷矛墓地", "stormpike graveyard" } },
        { "gy", "A", "石炉墓地", "Stonehearth Graveyard", { "石炉墓地", "石爐墓地", "stonehearth graveyard" } },
        { "gy", "N", "雪落墓地", "Snowfall Graveyard", { "雪落", "snowfall" } },
        { "gy", "H", "冰血墓地", "Iceblood Graveyard", { "冰血墓地", "iceblood graveyard" } },
        { "gy", "H", "霜狼墓地", "Frostwolf Graveyard", { "霜狼墓地", "frostwolf graveyard" } },
        { "gy", "H", "霜狼救济所", "Frostwolf Relief Hut", { "救济所", "救濟所", "relief hut" } },
        { "atower", "A", "丹巴达尔北部碉堡", "Dun Baldar North Bunker", { "丹巴达尔北", "丹巴達爾北", "north bunker" } },
        { "atower", "A", "丹巴达尔南部碉堡", "Dun Baldar South Bunker", { "丹巴达尔南", "丹巴達爾南", "south bunker" } },
        { "atower", "A", "冰翼碉堡", "Icewing Bunker", { "冰翼", "icewing" } },
        { "atower", "A", "石炉碉堡", "Stonehearth Bunker", { "石炉碉堡", "石爐碉堡", "stonehearth bunker" } },
        { "htower", "H", "冰血哨塔", "Iceblood Tower", { "冰血哨塔", "冰血塔", "iceblood tower" } },
        { "htower", "H", "哨塔高地", "Tower Point", { "哨塔高地", "tower point" } },
        { "htower", "H", "东部霜狼哨塔", "East Frostwolf Tower", { "东部霜狼", "東部霜狼", "东霜狼", "east frostwolf" } },
        { "htower", "H", "西部霜狼哨塔", "West Frostwolf Tower", { "西部霜狼", "西霜狼", "west frostwolf" } },
        { "mine", "N", "深铁矿洞", "Irondeep Mine", { "深铁", "深鐵", "irondeep" } },
        { "mine", "N", "冷齿矿洞", "Coldtooth Mine", { "冷齿", "冷齒", "coldtooth" } },
    },
    AB = {
        { "base", "N", "金矿", "Gold Mine", { "金矿", "金礦", "gold mine", "mine" } },
        { "base", "N", "伐木场", "Lumber Mill", { "伐木", "lumber" } },
        { "base", "N", "铁匠铺", "Blacksmith", { "铁匠", "鐵匠", "blacksmith" } },
        { "base", "N", "农场", "Farm", { "农场", "農場", "farm" } },
        { "base", "N", "兽栏", "Stables", { "兽栏", "獸欄", "马厩", "馬廄", "stable" } },
    },
}
M.GROUPS = { AV = { "gy", "atower", "htower", "mine" }, AB = { "base" } }
M.GNAME = { gy = { "墓地", "Graveyards" }, atower = { "联盟塔 / 碉堡", "Alliance towers" }, htower = { "部落塔", "Horde towers" }, mine = { "矿洞", "Mines" }, base = { "据点", "Bases" } }
-- 状态：A / H = 联盟 / 部落控制；Acap / Hcap = 联盟 / 部落在点（争夺中）；dead = 已摧毁；N = 中立（矿洞 = 怪物占着）
--   经典 POIIcons 序号（未在《无限》实测，/gipvp poi 校准）：墓地 15 联 / 13 部 / 4 联点 / 14 部点；塔 11 联 / 10 部 / 9 联点 / 12 部点 / 6 摧毁；矿 1 中立 / 2 部 / 3 联；
--   阿拉希 16 起每个据点 5 格：中立 / 联点 / 联 / 部点 / 部（金矿 16-20、伐木场 21-25、铁匠铺 26-30、农场 31-35、兽栏 36-40）
M.TEX = { [15] = "A", [13] = "H", [4] = "Acap", [14] = "Hcap", [11] = "A", [10] = "H", [9] = "Acap", [12] = "Hcap", [6] = "dead", [1] = "N", [2] = "H", [3] = "A", [7] = "N", [8] = "N" }
for b = 16, 36, 5 do M.TEX[b], M.TEX[b + 1], M.TEX[b + 2], M.TEX[b + 3], M.TEX[b + 4] = "N", "Acap", "A", "Hcap", "H" end
function M.TexState(tx, atlas)
    if type(atlas) == "string" and not secret(atlas) and atlas ~= "" then
        local a = atlas:lower()
        local f = a:find("alliance") and "A" or (a:find("horde") and "H") or nil
        if a:find("destroy") or a:find("ruin") then return "dead" end
        if f and (a:find("contest") or a:find("assault") or a:find("capt") or a:find("attack")) then return f .. "cap" end
        if f then return f end
        if a:find("neutral") then return "N" end
    end
    if num(tx) then return M.TEX[tx] end
    return nil
end
M.bases = {}    -- [key] = { key, grp, ord, name, st, src = poi / msg / guess, tx, atlas }
-- 地名 → 本战场表里的序号（三语关键词；认不出 = nil）
function M.BaseKey(place, map)
    local defs = M.BASEDEF[map or M.map or "?"]
    if not defs or type(place) ~= "string" then return nil end
    local low = T.Low(place)
    for k, d in ipairs(defs) do if T.Has(low, d[5]) then return k end end
    return nil
end
-- 进场先按开局归属摆上（src = guess，显示「?」）：图标一扫到 / 消息一来就换成真的
function M.SeedBases()
    local defs = M.BASEDEF[M.map or "?"]
    if not defs or not M.Get("timerAll") then return end
    for k, d in ipairs(defs) do
        if not M.bases[k] then M.bases[k] = { key = k, grp = d[1], ord = k, name = L(d[3], d[4]), st = d[2], src = "guess" } end
    end
end
local function baseFor(place)
    local k = M.BaseKey(place)
    if k then return M.bases[k] or nil, k end
    for key, b in pairs(M.bases) do if b.name == place then return b, key end end
    return nil, nil
end
-- 消息来的状态（图标 3 秒内扫到过就以图标为准）
function M.BaseSet(place, st)
    if not st or not M.Get("timerAll") then return end
    local b, k = baseFor(place)
    if not b and k then M.SeedBases(); b = M.bases[k] end
    if not b then return end
    if b.src == "poi" and M.poiAt and now() - M.poiAt <= 3 then return end
    if b.src == "guess" and type(place) == "string" and place ~= "" then b.name = place end
    b.st, b.src = st, "msg"
    M.timerDirty = true
end
-- 认不出的图标：按名字归组（墓地 / 塔 / 矿），塔按现在归属分到联盟塔 / 部落塔
local function guessGroup(name, st)
    local low = T.Low(name)
    if M.map ~= "AV" then return nil end   -- 阿拉希 5 个据点表里都有；别的战场不认生图标
    if T.Has(low, { "墓地", "graveyard", "救济", "救濟", "急救", "aid station", "relief" }) then return "gy" end
    if T.Has(low, { "矿", "礦", "mine" }) then return "mine" end
    if T.IsTower(name) then return (st == "H" or st == "Hcap") and "htower" or "atower" end
    return nil
end
-- 地图据点图标：名字 + 状态（textureIndex / atlas），给得出「还剩几秒」就顺带校正倒计时；dump = /gipvp poi 打印
function M.ScanPOI(dump)
    if not M.active and not dump then return end
    local A = C_AreaPoiInfo
    if not (A and A.GetAreaPOIForMap and A.GetAreaPOIInfo and C_Map and C_Map.GetBestMapForUnit) then
        if dump then M.Print("pvpbg poi: C_AreaPoiInfo / C_Map 不可用（只能靠系统消息）") end
        return
    end
    local okm, mapID = pcall(C_Map.GetBestMapForUnit, "player")
    if not okm or not num(mapID) then if dump then M.Print("pvpbg poi: 读不到当前地图 ID") end; return end
    local ok, ids = pcall(A.GetAreaPOIForMap, mapID)
    if not ok or type(ids) ~= "table" then if dump then M.Print("pvpbg poi: map " .. mapID .. " GetAreaPOIForMap 没给列表") end; return end
    if dump then M.Print(string.format("pvpbg poi: map=%d 战场=%s 图标 %d 个（名字 | textureIndex | atlas | 剩余秒 → 认成）", mapID, tostring(M.map), #ids)) end
    local any = false
    for _, id in ipairs(ids) do
        local ok2, info = pcall(A.GetAreaPOIInfo, mapID, id)
        local left
        if A.GetAreaPOISecondsLeft then local ok3, l = pcall(A.GetAreaPOISecondsLeft, id); if ok3 and num(l) and l > 0 then left = l end end
        if ok2 and type(info) == "table" and type(info.name) == "string" and not secret(info.name) and info.name ~= "" then
            local tx, atlas = info.textureIndex, info.atlasName
            local st = M.TexState(tx, atlas)
            if dump then M.Print(string.format("  #%s %s | tex=%s | atlas=%s | left=%s → %s", tostring(id), info.name, tostring(tx), tostring(atlas), tostring(left), tostring(st))) end
            if st and M.Get("timerAll") then
                local b, k = baseFor(info.name)
                if not b and k then M.SeedBases(); b = M.bases[k] end
                if not b then
                    local g = guessGroup(info.name, st)
                    if g then b = { key = info.name, grp = g, ord = 100 + (tonumber(id) or 0) % 1000 }; M.bases[info.name] = b end
                end
                if b then
                    if b.st ~= st then M.timerDirty = true end
                    b.name, b.st, b.src, b.tx, b.atlas = info.name, st, "poi", tx, atlas
                    any = true
                end
            end
            if left then
                local tm = M.timers[info.name]
                if tm then tm.endAt = now() + left; tm.poi = true
                else M.timers[info.name] = { place = info.name, endAt = now() + left, secs = left, poi = true, bkey = M.BaseKey(info.name),
                    by = (st == "Acap" and "Alliance") or (st == "Hcap" and "Horde") or nil } end
                M.timerDirty = true
            end
        end
    end
    if any then M.poiAt = now() end
end
-- 列表用：按组排好的据点（只显示争夺中 = 只留 Acap / Hcap）
function M.BaseGroups()
    local groups = M.GROUPS[M.map or "?"]
    if not groups or not M.Get("timerAll") then return nil end
    local hot = M.Get("timerHot")
    local out = {}
    for _, g in ipairs(groups) do
        local rows, cnt = {}, { A = 0, H = 0, cap = 0, dead = 0 }
        for _, b in pairs(M.bases) do
            if b.grp == g then
                local cap = b.st == "Acap" or b.st == "Hcap"
                if b.st == "A" then cnt.A = cnt.A + 1 elseif b.st == "H" then cnt.H = cnt.H + 1 elseif cap then cnt.cap = cnt.cap + 1 elseif b.st == "dead" then cnt.dead = cnt.dead + 1 end
                if not hot or cap then rows[#rows + 1] = b end
            end
        end
        table.sort(rows, function(a, b) return a.ord < b.ord end)
        if #rows > 0 then out[#out + 1] = { grp = g, rows = rows, cnt = cnt } end
    end
    return out
end
-- 这个据点挂着的倒计时（消息 / 图标开的）
function M.BaseTimer(b)
    for k, tm in pairs(M.timers) do
        if (tm.bkey ~= nil and tm.bkey == b.key) or k == b.name then return tm end
    end
    return nil
end
-- 每秒：到点的去掉（多留 5 秒显示「应已完成」），剩 10 秒提醒一次
function M.TickTimers()
    local t = now()
    for k, tm in pairs(M.timers) do
        local left = tm.endAt - t
        if left <= -5 then M.timers[k] = nil; M.timerDirty = true
        elseif left <= 10 and not tm.warned then
            tm.warned = true
            if M.Get("timerWarn") then
                local mine = M.MyFaction()
                local verb = tm.destroy and L("烧毁", "burns") or L("被占", "falls")
                M.Center(string.format(L("%s 还有 10 秒%s（%s）", "%s %s in 10 s (%s)"), tm.place, verb, M.FName(tm.by)), tm.by == mine and "g" or "r", M.Get("timerSound"))
            end
        end
    end
end
-- 开局倒计时行（所有战场；设置「开局倒计时」）
function M.StartLine()
    if not M.startAt or not M.Get("avStart") then return nil end
    local left = M.startAt - now()
    if left <= 0 then if left < -3 then M.startAt = nil end; return nil end
    return { L("距离开战", "Battle starts in"), M.MMSS and M.MMSS(left) or tostring(math.floor(left)), 1, 0.82, 0 }
end
function M.TimerList()
    local t, out = now(), {}
    for _, tm in pairs(M.timers) do out[#out + 1] = tm end
    table.sort(out, function(a, b) return a.endAt < b.endAt end)
    return out, t
end

-- ---------- 本地提示 ----------
local CC = { r = { 1, 0.3, 0.25 }, g = { 0.3, 1, 0.4 }, y = { 1, 0.85, 0.2 }, b = { 0.4, 0.7, 1 } }
function M.Center(text, c, sound)
    local col = CC[c or "y"] or CC.y
    local done = false
    local f = G("RaidNotice_AddMessage")
    local rw = G("RaidWarningFrame")
    if f and rw then done = pcall(f, rw, text, { r = col[1], g = col[2], b = col[3] }) end
    if not done then
        local ue = G("UIErrorsFrame")
        if ue and ue.AddMessage then pcall(ue.AddMessage, ue, text, col[1], col[2], col[3]) end
    end
    M.lastCenter = text
    if sound then M.Sound() end
end
function M.Sound()
    local sk = SOUNDKIT and SOUNDKIT.RAID_WARNING or 8959
    if PlaySound then pcall(PlaySound, sk, "Master") end
end
function M.Print(s) if ns.Print then ns.Print(s) end end

-- ---------- 消息 ----------
function M.OnMessage(ev, msg)
    if type(msg) ~= "string" or secret(msg) then return end
    if M.AV and M.AV.OnMessage and M.AV.OnMessage(ev, msg) then return end
    local fr = T.Flag(msg, ev)
    if fr then M.FlagEvent(fr); return end
    local br = T.Base(msg, ev)
    if br then if M.Get("timer") then M.BaseEvent(br) end; return end
    local st = T.Start(msg)
    if st then M.startAt = now() + st; return end
    T.Miss(ev, msg)
end

-- ---------- 进 / 出战场 ----------
local ev = CreateFrame("Frame")
M.ev = ev
local EVENTS = { "UPDATE_BATTLEFIELD_SCORE", "CHAT_MSG_BG_SYSTEM_ALLIANCE", "CHAT_MSG_BG_SYSTEM_HORDE", "CHAT_MSG_BG_SYSTEM_NEUTRAL", "CHAT_MSG_MONSTER_YELL",
    "PLAYER_TARGET_CHANGED", "PLAYER_FOCUS_CHANGED", "NAME_PLATE_UNIT_ADDED", "UPDATE_MOUSEOVER_UNIT", "UNIT_HEALTH", "PLAYER_REGEN_ENABLED", "PLAYER_REGEN_DISABLED" }
M.EVENTS = EVENTS
local TRACK = { target = true, focus = true, mouseover = true }
ev:SetScript("OnEvent", function(_, e, a1)
    local ok, err = pcall(function()
        if e == "UPDATE_BATTLEFIELD_SCORE" then
            if M.ReadScores() then M.RosterChanged() end
        elseif e == "UNIT_HEALTH" then
            if type(a1) == "string" and (TRACK[a1] or a1:find("^nameplate")) then M.Touch(a1) end
        elseif e == "NAME_PLATE_UNIT_ADDED" then M.Touch(a1)
        elseif e == "PLAYER_TARGET_CHANGED" then M.Touch("target"); M.dirty = true
        elseif e == "PLAYER_FOCUS_CHANGED" then M.Touch("focus"); M.dirty = true
        elseif e == "UPDATE_MOUSEOVER_UNIT" then M.Touch("mouseover")
        elseif e == "PLAYER_REGEN_ENABLED" then
            if M.pending then M.Apply() end
            if M.openAfter and M.OpenSettings then local id = M.openAfter; M.openAfter = nil; M.OpenSettings((id:match("^pvpbg%.(.+)$"))) end
        elseif e == "PLAYER_REGEN_DISABLED" then
            if M.UIStopMoving then M.UIStopMoving() end
        elseif e:find("^CHAT_MSG_") then
            M.OnMessage(e, a1)
        end
    end)
    if not ok then M.lastErr = err end
end)
-- 计时：0.2 秒刷新文字、1 秒扫团队目标 + 计时器 + 地图据点（12-16 据点全状态：2 秒 → 1 秒）、3 秒（战斗中 6 秒）要一次计分板
local acc, acc1, acc2, acc3 = 0, 0, 0, 0
local function tick(el)
    acc, acc1, acc2, acc3 = acc + el, acc1 + el, acc2 + el, acc3 + el
    if acc1 >= 1 then
        acc1 = 0
        if M.Get("enemy") then M.ScanRaid(); M.ScanPlates() end
        M.TickTimers()
        if M.AV and M.AV.Tick then M.AV.Tick() end
    end
    if acc2 >= 1 then acc2 = 0; if M.Get("timer") then M.ScanPOI() end end
    if acc3 >= (combat() and 6 or 3) then
        acc3 = 0
        local r = G("RequestBattlefieldScoreData")
        if r then pcall(r) end
    end
    if acc >= 0.2 then
        acc = 0
        if M.Draw then M.Draw() end
    end
end
M.TickFn = tick
local ticker = CreateFrame("Frame")
M.ticker = ticker

-- 可重入：战场里 ZONE_CHANGED_NEW_AREA / 设置变了都会再调，名单 / 旗子 / 计时 / 奥山状态都不清
function M.Enter()
    local again = M.active
    M.active = true
    M.map, M.per = M.Map()
    for _, e in ipairs(EVENTS) do ev:RegisterEvent(e) end
    ticker:SetScript("OnUpdate", function(_, el) local ok, err = pcall(tick, el or 0); if not ok then M.lastErr = err end end)
    local r = G("RequestBattlefieldScoreData")
    if r then pcall(r) end
    M.ReadScores()
    -- 12-16 据点全状态：先按开局归属摆上，马上扫一次地图图标（中途进场一进来就是真状态）
    if M.Get("timer") then M.SeedBases(); M.ScanPOI() end
    -- 奥山专属：只在奥山 LoadAddOn _PvPAV
    if M.map == "AV" and M.Get("av") then
        if ns.PvPAV == nil then ns.PvPAV = false; pcall((C_AddOns and C_AddOns.LoadAddOn) or LoadAddOn, "GearInsight_Forever_PvPAV") end
        local fresh = not (again and M.AV)
        M.AV = ns.PvPAV or nil
        if M.AV and fresh then M.AV.Enter(M) end
    else
        if M.AV then M.AV.Leave() end
        M.AV = nil
    end
    M.Apply()
end
function M.Leave()
    if not M.active then return end
    M.active = nil
    ev:UnregisterAllEvents()
    ev:RegisterEvent("PLAYER_REGEN_ENABLED")
    ticker:SetScript("OnUpdate", nil)
    if M.AV then M.AV.Leave() end
    M.AV = nil
    M.E, M.list, M.byKey, M.byFirst, M.flags, M.timers, M.bases = {}, {}, nil, nil, {}, {}, {}
    M.startAt, M.preview, M.poiAt = nil, nil, nil
    M.Apply()
end
-- 名单变了：战斗外当场重排按钮，战斗中排队
function M.RosterChanged()
    if combat() then M.pending = true; M.dirty = true; return end
    M.Apply()
end
-- 设置变了
function M.Changed()
    if ns.PvPBGInBG and ns.PvPBGInBG() then
        local any = M.Get("enemy") or M.Get("flag") or M.Get("timer") or M.Get("av")
        if any and not M.active then M.Enter(); return end
        if not any and M.active then M.Leave(); return end
        if M.active then M.Enter(); return end
    end
    M.Apply()
end
-- 战斗外把框体 / 安全按钮对上现在的状态（UI 在 PvPBGUI.lua）
function M.Apply()
    if combat() then M.pending = true; return false end
    M.pending = nil
    if M.Layout then
        local ok, err = pcall(M.Layout)
        if not ok then M.lastErr = err end
    end
    return true
end

-- ---------- 预览（战场外摆位置用，20 秒）----------
function M.Preview()
    if combat() then M.Print(L("战斗中不能预览（战斗中不许摆安全按钮）", "Can't preview in combat")); return end
    local mine = M.MyFaction()
    M.preview = true
    M.E = {}
    local demo = { { "暗影 刺客", "ROGUE", 0.62 }, { "铁壁 守卫", "WARRIOR", 0.95 }, { "圣光 之愿", "PRIEST", 0.4 }, { "寒冰 法师", "MAGE", 1 }, { "荒野 猎手", "HUNTER", 0.15 }, { "月影 德鲁伊", "DRUID", 0 } }
    for i, d in ipairs(demo) do
        M.E[d[1]] = { name = d[1], key = d[1], cls = d[2], pct = d[3], raw = d[3] * 100, rawMax = 100, at = now(), dead = d[3] == 0 or nil, deadAt = now(), tgt = i == 1 and 3 or (i == 3 and 1 or 0) }
    end
    M.Index()
    M.previewTarget = "暗影 刺客"
    local okn, me = pcall(UnitName, "player")
    if not okn or type(me) ~= "string" or secret(me) then me = L("我", "me") end
    M.flags = { [mine] = { st = "carried", who = "暗影 刺客", at = now() - 42 }, [T.Other(mine)] = { st = "carried", who = me, at = now() - 15 } }
    M.timers = { [L("冰血哨塔", "Iceblood Tower")] = { place = L("冰血哨塔", "Iceblood Tower"), by = T.Other(mine), endAt = now() + 187, secs = 240, destroy = true },
        [L("雪落墓地", "Snowfall Graveyard")] = { place = L("雪落墓地", "Snowfall Graveyard"), by = mine, endAt = now() + 8, secs = 240, warned = true } }
    -- 12-16 据点全状态预览：战场外按奥山摆一份（几座塔换手 / 在点 / 摧毁），结束还原
    if not M.active then
        M.map, M.bases = "AV", {}
        M.SeedBases()
        local function set(k, st) if M.bases[k] then M.bases[k].st, M.bases[k].src = st, "msg" end end
        set(4, mine == "Alliance" and "Acap" or "Hcap"); set(12, fst(T.Other(mine), true)); set(11, "dead"); set(16, "H"); set(17, "A")
    end
    M.Apply()
    ticker:SetScript("OnUpdate", function(_, el) local ok, err = pcall(tick, el or 0); if not ok then M.lastErr = err end end)
    M.Print(L("战场助手预览 20 秒：拖标题摆位置（设置里可锁定 / 调大小）", "Battleground preview for 20 s: drag the titles to place the frames"))
    C_Timer.After(20, function()
        if not M.preview then return end
        M.preview, M.previewTarget = nil, nil
        M.E, M.list, M.flags, M.timers = {}, {}, {}, {}
        if not M.active then M.map, M.bases = nil, {} end
        M.Index()
        if not M.active then ticker:SetScript("OnUpdate", nil) end
        if combat() then M.pending = true else M.Apply() end
    end)
end

function M.Slash(msg)
    msg = msg:gsub("^%s+", ""):gsub("%s+$", "")
    if msg == "diag" then
        local n = 0
        for _ in pairs(M.E) do n = n + 1 end
        M.Print(string.format("pvpbg: active=%s map=%s per=%s me=%s enemies=%d pool=%d pending=%s av=%s err=%s", tostring(M.active), tostring(M.map), tostring(M.per),
            M.MyFaction(), n, M.btns and #M.btns or 0, tostring(M.pending), tostring(M.AV ~= nil), tostring(M.lastErr)))
        for _, s in ipairs(T.miss) do M.Print("  ? " .. s) end
    elseif msg == "poi" then
        -- 12-16 校准用：打印当前地图所有据点图标 名字 / textureIndex / atlas / 剩余秒 / 认成什么（只在本地聊天框）
        M.ScanPOI(true)
    else
        M.Preview()
    end
end
