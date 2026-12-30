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
-- 据点默认时长（消息里写了「1 分钟」就按消息）：奥山默认 5 分钟（经典 1.12 = 300s，部分版本 240s），首次实测完一整轮 start→done 后自动校准并记住
--   地图据点图标给得出剩余秒数（C_AreaPoiInfo.GetAreaPOISecondsLeft）时以图标为准
M.CAP_SECS = { AV = 300, AB = 60 }
function M.CapSecs(map)
    local k = map or M.map or "?"
    local o = M.Opt()
    local cal = o.capSecs and tonumber(o.capSecs[k])
    if cal and cal >= 30 and cal <= 600 then return cal end
    return M.CAP_SECS[k] or 60
end
function M.LearnCapSecs(map, dt)
    if map ~= "AV" or type(dt) ~= "number" then return end
    local cal = (dt >= 225 and dt <= 255) and 240 or ((dt >= 285 and dt <= 315) and 300 or nil)
    if not cal then return end
    local o = M.Opt()
    o.capSecs = o.capSecs or {}
    if o.capSecs.AV ~= cal then
        o.capSecs.AV = cal
        M.Print(string.format(L("已自动校准奥山烧塔/占点时长为 %d 分钟（%d 秒）", "Auto-calibrated AV capture timer to %d min (%d s)"), cal / 60, cal))
    end
end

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
-- 右键设为焦点宏（兼容「名 姓」与去服务器名）
function M.FocusMacro(name)
    if type(name) ~= "string" or name == "" then return "" end
    local b = base(name) or name
    return "/focus " .. b
end

-- ---------- 敌方名单（计分板）----------
M.E = {}          -- [名字] = { name, cls, hp, mx, raw, rawMax, pct, at, dead, deadAt, tgt, heal, dmg, healer }
M.list = {}       -- 排好序的名字
local CLASS_OK = {}
for k in pairs(M.CLASS_RGB) do CLASS_OK[k] = true end
local HEAL_CLS = { PRIEST = true, PALADIN = true, SHAMAN = true, DRUID = true, MONK = true, EVOKER = true }
-- 计分板一行 → 名字、阵营（0 部落 / 1 联盟）、职业 token、伤害、治疗；新旧接口返回值位置不同（12.0 战场内伤害/治疗是保密值，绝不比较）
function M.ScoreRow(i)
    local P = C_PvP and C_PvP.GetScoreInfo
    if P then
        local ok, t = pcall(P, i)
        if ok and type(t) == "table" and type(t.name) == "string" then
            local dmg = (type(t.damageDone) == "number" and not secret(t.damageDone)) and t.damageDone or 0
            local heal = (type(t.healingDone) == "number" and not secret(t.healingDone)) and t.healingDone or 0
            return t.name, t.faction, t.classToken, dmg, heal
        end
    end
    local f = G("GetBattlefieldScore")
    if not f then return nil end
    local r = { pcall(f, i) }
    if not r[1] then return nil end
    local name, fac = r[2], r[7]
    local cls, ci
    for j = 8, 14 do
        local v = r[j]
        if type(v) == "string" and not secret(v) and CLASS_OK[v] then cls, ci = v, j; break end
    end
    local dmg, heal = 0, 0
    if ci then
        local d, h = r[ci + 1], r[ci + 2]
        if type(d) == "number" and not secret(d) then dmg = d end
        if type(h) == "number" and not secret(h) then heal = h end
    end
    return name, fac, cls, dmg, heal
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
        local name, fac, cls, dmg, heal = M.ScoreRow(i)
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
            e.dmg = (type(dmg) == "number" and not secret(dmg)) and dmg or 0
            e.heal = (type(heal) == "number" and not secret(heal)) and heal or 0
            local isH = (HEAL_CLS[e.cls or ""] and e.heal >= 1500 and e.heal >= e.dmg * 0.5) and true or nil
            if e.healer ~= isH then e.healer = isH; changed = true end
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
-- 排序：治疗置顶 → 职业 → 名字；建「名字 → 行」「名 → 全名（唯一时）」索引
function M.Index()
    local t = {}
    for name in pairs(M.E) do t[#t + 1] = name end
    table.sort(t, function(a, b)
        local ea, eb = M.E[a], M.E[b]
        if (ea.healer and true or false) ~= (eb.healer and true or false) then return ea.healer and true or false end
        local ca, cb = ea.cls or "~", eb.cls or "~"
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
-- 展示名单：开启「仅看附近/活跃」时，只返回 20 秒内看到过 / 有人选着 / 持旗的敌人（最多 15 人，奥山极度清爽）
function M.DisplayList()
    if M.preview or not M.Get("enemyNear") then return M.list end
    local t = now()
    local mine = M.MyFaction()
    local carrier = (M.flags[mine] and M.flags[mine].st == "carried") and M.flags[mine].who or nil
    local out = {}
    for _, name in ipairs(M.list) do
        local e = M.E[name]
        if e and (name == carrier or (e.tgt or 0) > 0 or (e.at and (t - e.at) <= 20)) then
            out[#out + 1] = name
            if #out >= 15 then break end
        end
    end
    return out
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
        M.flagRespawnAt = nil
        if r.side then set(r.side, "base") else for _, s in ipairs({ "Alliance", "Horde", "Neutral" }) do if M.flags[s] then set(s, "base") end end end
    elseif r.kind == "pickup" then M.flagRespawnAt = nil; set(r.side or "Neutral", "carried", r.who)
    elseif r.kind == "drop" then set(r.side or "Neutral", "dropped", (M.flags[r.side or "Neutral"] or {}).who)
    elseif r.kind == "return" then set(r.side or "Neutral", "base")
    elseif r.kind == "capture" then
        set(r.side or "Neutral", "base"); M.flags[r.side or "Neutral"].capBy = r.who
        if M.map == "WSG" or M.map == "TP" then M.flagRespawnAt = t + 23 end
    end
    M.FlagNotice(r)
    M.flagDirty = true
end
M.events = {}   -- 最近战况事件（最新在前，最多 20 条）：{ at, text, side }
M.baseHist = {} -- [baseKey] = { { t = matchSec, text, side }, ... }（每据点最多保留 6 条变迁）
function M.AddEvent(text, side)
    if type(text) ~= "string" or text == "" then return end
    local t = now()
    local top = M.events[1]
    if top and top.text == text and (t - (top.at or 0)) < 4 then return end
    table.insert(M.events, 1, { at = t, text = text, side = side })
    if #M.events > 20 then M.events[21] = nil end
    M.logDirty = true
end
function M.AddBaseHist(key, text, side)
    if not key or type(text) ~= "string" or text == "" then return end
    local h = M.baseHist[key]
    if not h then h = {}; M.baseHist[key] = h end
    local t = now()
    local sec = math.max(0, math.floor(t - (M.enterAt or t)))
    local last = h[#h]
    if last and last.text == text and (t - (last.at or 0)) < 6 then return end
    h[#h + 1] = { at = t, sec = sec, text = text, side = side }
    if #h > 6 then table.remove(h, 1) end
end
-- 旗子事件的中央短提示（只本地显示）
function M.FlagNotice(r)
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
    if s then
        M.AddEvent(s, c)
        if M.Get("flag") and M.Get("flagCenter") then M.Center(s, c, M.Get("flagSound")) end
    end
end
function M.FlagLine(side)
    local f = M.flags[side]
    if not f then return "base" end
    return f.st or "base", f.who, f.at
end

-- ---------- 据点计时 ----------
local function fst(f, cap) if f == "Alliance" then return cap and "Acap" or "A" elseif f == "Horde" then return cap and "Hcap" or "H" end end
M.timers = {}   -- [地名] = { place, by, endAt, secs, destroy, warned, startedAt, est }
function M.BaseEvent(r, map)
    if not r or not r.place or r.place == "" then return end
    local t = now()
    local mp = map or M.map or "?"
    if r.kind == "start" then
        local secs = r.secs or M.CapSecs(mp)
        local bk = M.BaseKey(r.place, mp)
        -- 若已有同据点的 POI 跳变表，先清掉以精准消息为准
        if bk then
            for k, old in pairs(M.timers) do if old.bkey == bk then M.timers[k] = nil end end
        end
        M.timers[r.place] = { place = r.place, by = r.by, endAt = t + secs, secs = secs, destroy = r.destroy, bkey = bk, startedAt = t }
        M.BaseSet(r.place, fst(r.by, true))
        local fn = r.by and M.FName(r.by) or ""
        M.AddEvent(string.format(L("%s突袭 %s", "%s assaulted %s"), fn, r.place), r.by)
        if bk then M.AddBaseHist(bk, string.format(L("%s突袭", "%s assaulted"), fn), r.by) end
    else
        local bk = M.BaseKey(r.place, mp)
        -- 12-16 据点全状态：占下 = 归属换成占下的一方；守住 = 回到守方；塔被摧毁 = 灰（12-18：摧毁消息强制生效，绝不被其它据点的 POI 刷新挡住）
        if r.kind == "done" and r.destroy then
            M.BaseSet(r.place, "dead", true)
            M.AddEvent(string.format(L("%s 已被摧毁", "%s destroyed"), r.place), r.by or "dead")
            if bk then M.AddBaseHist(bk, L("已被摧毁", "Destroyed"), "dead") end
        else
            M.BaseSet(r.place, fst(r.by))
            local act = r.kind == "defend" and L("守住", " defended ") or L("占领", " captured ")
            local fn = r.by and M.FName(r.by) or ""
            M.AddEvent(string.format("%s%s %s", fn, act, r.place), r.by)
            if bk then M.AddBaseHist(bk, fn .. act, r.by) end
        end
        local matched
        if M.timers[r.place] then matched = M.timers[r.place]; M.timers[r.place] = nil
        else
            for k, old in pairs(M.timers) do
                if (bk and old.bkey == bk) or r.place:find(k, 1, true) or k:find(r.place, 1, true) then matched = old; M.timers[k] = nil end
            end
        end
        -- 完成时自动校准奥山真实时长（4 分钟 vs 5 分钟）
        if r.kind == "done" and matched and matched.startedAt and not matched.est and not matched.poi then
            M.LearnCapSecs(mp, t - matched.startedAt)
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
        { "htower", "H", "东侧霜狼哨塔", "East Frostwolf Tower", { "东侧霜狼", "東側霜狼", "东部霜狼", "東部霜狼", "东霜狼", "東霜狼", "east frostwolf" } },
        { "htower", "H", "西侧霜狼哨塔", "West Frostwolf Tower", { "西侧霜狼", "西側霜狼", "西部霜狼", "西部霜狼", "西霜狼", "west frostwolf" } },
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
        local f = (a:find("alliance") or a:find("blue")) and "A" or ((a:find("horde") or a:find("red")) and "H") or nil
        if a:find("destroy") or a:find("ruin") or a:find("burn") or a:find("broken") or a:find("rubble") then return "dead" end
        if f and (a:find("contest") or a:find("assault") or a:find("capt") or a:find("attack")) then return f .. "cap" end
        if f then return f end
        if a:find("neutral") or a:find("gray") or a:find("grey") then return "N" end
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
-- 消息来的状态（只按本据点自己的 b.poiAt 判断 3 秒内是否刚被图标扫到，绝不再用全局 M.poiAt 拦死已消失的烧毁塔！force/dead 一律生效）
function M.BaseSet(place, st, force)
    if not st or not M.Get("timerAll") then return end
    local b, k = baseFor(place)
    if not b and k then M.SeedBases(); b = M.bases[k] end
    if not b and M.map ~= "AV" and M.map ~= "WSG" and type(place) == "string" and place ~= "" then
        local ord = 50; for _ in pairs(M.bases) do ord = ord + 1 end
        b = { key = place, grp = "base", ord = ord, name = place, st = st, src = "msg" }
        M.bases[place] = b
    end
    if not b then return end
    if not force and st ~= "dead" and b.src == "poi" and b.poiAt and now() - b.poiAt <= 3 then return end
    if b.src == "guess" and type(place) == "string" and place ~= "" then b.name = place end
    b.st, b.src = st, "msg"
    if st == "dead" then b.deadAt = now() end
    M.timerDirty = true
end
-- 认不出的图标：奥山按名字归组（墓地 / 塔 / 矿）；其余非战歌战场（含深风峡谷、风暴之眼、无限服新资源战场）统一归进据点组
local function guessGroup(name, st)
    if M.map ~= "AV" then return (M.map ~= "WSG") and "base" or nil end
    local low = T.Low(name)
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
    local seenKeys = {}
    local tNow = now()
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
                    seenKeys[b.key] = true
                    -- 已通过系统消息确认烧毁的塔（15秒内），不让残留的旧在点图标倒退回争夺中
                    if b.st == "dead" and b.deadAt and (tNow - b.deadAt) < 15 and (st == "Acap" or st == "Hcap") then
                        b.poiAt = tNow
                        any = true
                    else
                        local prevSt, prevSrc = b.st, b.src
                        if prevSt ~= st then M.timerDirty = true end
                        b.name, b.st, b.src, b.tx, b.atlas, b.poiAt = info.name, st, "poi", tx, atlas, tNow
                        if info.position and info.position.GetXY then
                            local okp, px, py = pcall(info.position.GetXY, info.position)
                            if okp and num(px) and num(py) then b.px, b.py = px, py end
                        end
                        -- 12-18 倒计时兜底：① 由已知非争夺态跳变为争夺态且无计时器 → 立刻自动起表（标注 est=true 显示 ~）
                        -- ② 由争夺态变为非争夺态（占下 / 守住 / 摧毁）→ 立即清理残留计时器
                        local nowCap = (st == "Acap" or st == "Hcap")
                        local wasCap = (prevSt == "Acap" or prevSt == "Hcap")
                        if nowCap and not wasCap and prevSrc == "poi" and not left and not M.BaseTimer(b) then
                            local secs = M.CapSecs(M.map)
                            local isTow = (b.grp == "atower" or b.grp == "htower") or T.IsTower(info.name)
                            M.timers[info.name] = { place = info.name, by = (st == "Acap" and "Alliance" or "Horde"), endAt = tNow + secs, secs = secs,
                                destroy = isTow or nil, bkey = b.key, est = true, startedAt = tNow }
                            local sd = st == "Acap" and "Alliance" or "Horde"
                            M.AddEvent(string.format(L("%s突袭 %s", "%s assaulted %s"), M.FName(sd), info.name), sd)
                            M.AddBaseHist(b.key, string.format(L("%s突袭", "%s assaulted"), M.FName(sd)), sd)
                            M.timerDirty = true
                        elseif not nowCap and wasCap then
                            if st == "dead" then
                                M.AddEvent(string.format(L("%s 已被摧毁", "%s destroyed"), info.name), "dead")
                                M.AddBaseHist(b.key, L("已被摧毁", "Destroyed"), "dead")
                            elseif st == "A" or st == "H" then
                                local sd = st == "A" and "Alliance" or "Horde"
                                M.AddEvent(string.format(L("%s控制 %s", "%s took %s"), M.FName(sd), info.name), sd)
                                M.AddBaseHist(b.key, string.format(L("%s控制", "%s control"), M.FName(sd)), sd)
                            end
                            for tk, tm in pairs(M.timers) do
                                if (tm.bkey ~= nil and tm.bkey == b.key) or tk == info.name or tk == b.name then
                                    if st == "dead" and tm.startedAt and tm.est and not tm.poi then M.LearnCapSecs(M.map, tNow - tm.startedAt) end
                                    M.timers[tk] = nil
                                    M.timerDirty = true
                                end
                            end
                        end
                        any = true
                    end
                end
            end
            if left then
                local bk = M.BaseKey(info.name)
                local tm = M.timers[info.name]
                if not tm and bk then
                    for _, old in pairs(M.timers) do if old.bkey == bk then tm = old; break end end
                end
                if tm then tm.endAt = tNow + left; tm.poi = true; tm.est = nil
                else M.timers[info.name] = { place = info.name, endAt = tNow + left, secs = math.max(left, M.CapSecs(M.map)), poi = true, bkey = bk,
                    by = (st == "Acap" and "Alliance") or (st == "Hcap" and "Horde") or nil } end
                M.timerDirty = true
            end
        end
    end
    -- 12-18 烧塔消失检测：在奥山中，若某座原本在烧且曾由 POI 扫到的塔，从地图 POI 列表彻底消失超过 2 秒（其它据点仍正常存在）→ 自动标为「已摧毁」并消表
    if any and M.map == "AV" and M.Get("timerAll") then
        for _, b in pairs(M.bases) do
            if (b.grp == "atower" or b.grp == "htower") and (b.st == "Acap" or b.st == "Hcap") and b.src == "poi" and not seenKeys[b.key] and b.poiAt and (tNow - b.poiAt) >= 2 then
                b.st, b.src, b.deadAt = "dead", "poi", tNow
                M.AddEvent(string.format(L("%s 已被摧毁", "%s destroyed"), b.name or tostring(b.key)), "dead")
                M.AddBaseHist(b.key, L("已被摧毁", "Destroyed"), "dead")
                for tk, tm in pairs(M.timers) do
                    if (tm.bkey ~= nil and tm.bkey == b.key) or tk == b.name then
                        if tm.startedAt and tm.est and not tm.poi then M.LearnCapSecs(M.map, tNow - tm.startedAt) end
                        M.timers[tk] = nil
                    end
                end
                M.timerDirty = true
            end
        end
    end
    if any then M.poiAt = tNow end
end
-- 列表用：按组排好的据点（只显示争夺中 = 只留 Acap / Hcap）
function M.BaseGroups()
    local groups = M.GROUPS[M.map or "?"] or (next(M.bases) and { "base" } or nil)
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
        if left <= -5 then
            -- 若是烧塔倒计时走完，且该塔 POI 已经消失（超过 2 秒没再扫到存活态），兜底标为已摧毁，避免永远卡在「争夺中」
            if tm.destroy and tm.bkey and M.bases[tm.bkey] then
                local b = M.bases[tm.bkey]
                if (b.st == "Acap" or b.st == "Hcap") and (not b.poiAt or t - b.poiAt >= 2) then
                    b.st, b.src, b.deadAt = "dead", "msg", t
                end
            end
            M.timers[k] = nil
            M.timerDirty = true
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

-- 12-18 手动发战场频道（严格只在玩家主动点击按钮/行时调用；常规包带 [Gearinsight战场] 前缀，网易 DD 包按 X-GIF-Channel 自动去前缀）
do
    local get = (G("C_AddOns") and G("C_AddOns").GetAddOnMetadata) or G("GetAddOnMetadata")
    M.DD = get ~= nil and select(2, pcall(get, "GearInsight_Forever", "X-GIF-Channel")) == "dd"
end
-- 12-18 实测 12.0 战场内处于 InChatMessagingLockdown：
--   ① 直接调 SendChatMessage 会被 ADDON_ACTION_BLOCKED 拦截；
--   ② 调 ChatFrameUtil.OpenChat / ChatFrameEditBox:SetText 会污染暴雪聊天输入框，导致按回车依然触发 ADDON_ACTION_BLOCKED 且污染 ReplyTell！
--   改为「零污染独立复制框」（绝不碰暴雪 ChatFrameEditBox）：点按钮弹出并自动全选 `/bg ...`，按 Ctrl+C 复制后自动收起，回车 → Ctrl+V → 回车即 100% 无拦截发出。
local function ensureCopyBox()
    if M.copyBox then return M.copyBox end
    local f = CreateFrame("Frame", "GIFvPvP_copy", UIParent)
    f:SetSize(490, 62)
    f:SetPoint("CENTER", UIParent, "CENTER", 0, -140)
    f:SetFrameStrata("FULLSCREEN_DIALOG")
    f:SetMovable(true); f:EnableMouse(true); f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", function(self) self:StartMoving() end)
    f:SetScript("OnDragStop", function(self) self:StopMovingOrSizing() end)
    local W = "Interface\\Buttons\\WHITE8X8"
    local bdr = f:CreateTexture(nil, "BACKGROUND", nil, -1)
    bdr:SetTexture(W); bdr:SetAllPoints(f); bdr:SetVertexColor(0.95, 0.78, 0.22, 0.9)
    local bg = f:CreateTexture(nil, "BACKGROUND", nil, 0)
    bg:SetTexture(W); bg:SetPoint("TOPLEFT", f, "TOPLEFT", 1, -1); bg:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -1, 1)
    bg:SetVertexColor(0.05, 0.06, 0.09, 0.96)
    local hdr = f:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    hdr:SetPoint("TOPLEFT", f, "TOPLEFT", 10, -7); hdr:SetPoint("TOPRIGHT", f, "TOPRIGHT", -34, -7)
    hdr:SetJustifyH("LEFT")
    hdr:SetText(L("按 Ctrl+C 复制（自动关闭）→ 回车 Ctrl+V 回车发战场", "Press Ctrl+C to copy (auto-closes) -> Enter, Ctrl+V, Enter to send"))
    hdr:SetTextColor(1, 0.85, 0.35)
    local cls = CreateFrame("Button", nil, f)
    cls:SetSize(20, 18); cls:SetPoint("TOPRIGHT", f, "TOPRIGHT", -6, -4)
    local ct = cls:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    ct:SetAllPoints(cls); ct:SetText("×"); ct:SetTextColor(0.85, 0.85, 0.85)
    cls:SetScript("OnClick", function() f:Hide() end)
    local ebg = f:CreateTexture(nil, "ARTWORK")
    ebg:SetTexture(W); ebg:SetPoint("TOPLEFT", f, "TOPLEFT", 8, -26); ebg:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -8, 8)
    ebg:SetVertexColor(0.11, 0.13, 0.18, 1)
    local eb = CreateFrame("EditBox", "GIFvPvP_copyEdit", f)
    eb:SetPoint("TOPLEFT", ebg, "TOPLEFT", 6, -2); eb:SetPoint("BOTTOMRIGHT", ebg, "BOTTOMRIGHT", -6, 2)
    eb:SetFontObject("ChatFontNormal")
    eb:SetAutoFocus(false)
    if eb.SetAltArrowKeyMode then eb:SetAltArrowKeyMode(false) end
    eb:SetScript("OnEscapePressed", function(self) self:ClearFocus(); f:Hide() end)
    eb:SetScript("OnEnterPressed", function(self) self:ClearFocus(); f:Hide() end)
    eb:SetScript("OnKeyUp", function(self, key)
        if (key == "C" or key == "X") and IsControlKeyDown and IsControlKeyDown() then
            local done = function() self:ClearFocus(); f:Hide(); M.Print(L("已复制到剪贴板：按回车 → Ctrl+V → 回车即发到战场", "Copied: press Enter -> Ctrl+V -> Enter to send")) end
            if C_Timer and C_Timer.After then C_Timer.After(0.06, done) else done() end
        end
    end)
    f:Hide()
    f.eb = eb
    M.copyBox = f
    return f
end
function M.SendBG(text)
    if type(text) ~= "string" or text == "" then return false end
    local clean = (T and T.Clean and T.Clean(text)) or text:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
    clean = clean:gsub("|", "·"):gsub("[\r\n]+", " "):gsub("^%s+", ""):gsub("%s+$", "")
    if clean == "" then return false end
    local msg = M.DD and clean or ("[Gearinsight战场] " .. clean)
    M.lastManual = msg
    local line = "/bg " .. msg
    local f = ensureCopyBox()
    f:Show()
    f.eb:SetText(line)
    if f.eb.SetCursorPosition then pcall(f.eb.SetCursorPosition, f.eb, 0) end
    if f.eb.SetFocus then pcall(f.eb.SetFocus, f.eb) end
    if f.eb.HighlightText then pcall(f.eb.HighlightText, f.eb) end
    return true
end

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
        if M.Util and M.Util.Tick then M.Util.Tick() end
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
local ticker = ev
M.ticker = ticker

-- 可重入：战场里 ZONE_CHANGED_NEW_AREA / 设置变了都会再调，名单 / 旗子 / 计时 / 奥山状态都不清
function M.Enter()
    local again = M.active
    if not again then M.enterAt = now(); M.baseHist = {} end
    M.active = true
    M.map, M.per = M.Map()
    for _, e in ipairs(EVENTS) do ev:RegisterEvent(e) end
    ticker:SetScript("OnUpdate", function(_, el) local ok, err = pcall(tick, el or 0); if not ok then M.lastErr = err end end)
    local r = G("RequestBattlefieldScoreData")
    if r then pcall(r) end
    pcall(M.ReadScores)
    -- 12-16 据点全状态：先按开局归属摆上，马上扫一次地图图标（中途进场一进来就是真状态）
    if M.Get("timer") then pcall(M.SeedBases); pcall(M.ScanPOI) end
    if M.Util and M.Util.Enter then pcall(M.Util.Enter, M) end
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
    if M.Util and M.Util.Leave then M.Util.Leave() end
    M.E, M.list, M.byKey, M.byFirst, M.flags, M.timers, M.bases, M.events, M.baseHist = {}, {}, nil, nil, {}, {}, {}, {}, {}
    M.startAt, M.preview, M.poiAt, M.flagRespawnAt, M.enterAt = nil, nil, nil, nil, nil
    M.Apply()
end
-- 名单变了：战斗外当场重排按钮，战斗中排队
function M.RosterChanged()
    if combat() then M.pending = true; M.dirty = true; return end
    M.Apply()
end
-- 设置变了
function M.Changed()
    if not M.Get("on") then
        M.preview = nil
        if M.HideNonSecure then M.HideNonSecure() end
        if M.active then M.Leave(); return end
        M.Apply()
        return
    end
    if ns.PvPBGInBG and ns.PvPBGInBG() then
        local any = M.Get("enemy") or M.Get("flag") or M.Get("timer") or M.Get("av") or M.Get("callout") or M.Get("resTimer") or M.Get("stats")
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
        if ns.PvPAV == nil then ns.PvPAV = false; pcall((C_AddOns and C_AddOns.LoadAddOn) or LoadAddOn, "GearInsight_Forever_PvPAV") end
        if ns.PvPAV then
            M.AV = ns.PvPAV; M.AV.M = M
            M.AV.forces = { [4] = 12, [12] = 6, [1] = 4 }
            M.AV.forcesMode = "map"
            M.AV.zones = { front = 14, mid = 12, back = 6, total = 32 }
        end
    end
    M.Apply()
    ticker:SetScript("OnUpdate", function(_, el) local ok, err = pcall(tick, el or 0); if not ok then M.lastErr = err end end)
    M.Print(L("战场助手预览 20 秒：拖标题摆位置（设置里可锁定 / 调大小）", "Battleground preview for 20 s: drag the titles to place the frames"))
    C_Timer.After(20, function()
        if not M.preview then return end
        M.preview, M.previewTarget = nil, nil
        M.E, M.list, M.flags, M.timers = {}, {}, {}, {}
        if not M.active then M.map, M.bases, M.AV = nil, {}, nil end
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
        local posInfo = "no-api"
        if C_Map and C_Map.GetBestMapForUnit and C_Map.GetPlayerMapPosition then
            local okm, mid = pcall(C_Map.GetBestMapForUnit, "player")
            if okm and num(mid) then
                local okp, p = pcall(C_Map.GetPlayerMapPosition, mid, "player")
                if not okp or not p then posInfo = mid .. "/nil"
                elseif secret(p) then posInfo = mid .. "/secret"
                else
                    local ok2, px, py = pcall(p.GetXY, p)
                    posInfo = (ok2 and num(px) and num(py)) and string.format("%d/(%.3f,%.3f)", mid, px, py) or (mid .. "/secretXY")
                end
            end
        end
        M.Print(string.format("pvpbg: active=%s map=%s per=%s me=%s enemies=%d pool=%d pending=%s av=%s pos=%s fmode=%s err=%s", tostring(M.active), tostring(M.map), tostring(M.per),
            M.MyFaction(), n, M.btns and #M.btns or 0, tostring(M.pending), tostring(M.AV ~= nil), posInfo, tostring(M.AV and M.AV.forcesMode), tostring(M.lastErr)))
        for _, s in ipairs(T.miss) do M.Print("  ? " .. s) end
    elseif msg == "poi" then
        -- 12-16 校准用：打印当前地图所有据点图标 名字 / textureIndex / atlas / 剩余秒 / 认成什么（只在本地聊天框）
        M.ScanPOI(true)
    elseif msg:find("^pin") then
        if M.AV and M.AV.PinTurnInNPC then M.AV.PinTurnInNPC(msg:match("^pin%s+(%S+)"))
        else M.Print(L("仅在奥山里支持 /gipvp pin 导航交物资 NPC", "/gipvp pin works inside Alterac Valley")) end
    elseif msg == "stats" then
        if M.Util and M.Util.ShowDailyCard then M.Util.ShowDailyCard() end
    elseif msg == "off" or msg == "hide" or msg == "close" then
        M.Opt().on = false
        M.preview = nil
        if M.HideNonSecure then M.HideNonSecure() end
        M.Changed()
        M.Print(L("战场助手已关闭。重新打开：/gipvp on 或 设置 → 战场", "Battleground Assistant disabled. Re-enable with /gipvp on"))
    elseif msg == "on" or msg == "show" or msg == "open" then
        M.Opt().on = true
        M.Changed()
        M.Print(L("战场助手已开启", "Battleground Assistant enabled"))
    elseif msg == "toggle" then
        local nxt = not M.Get("on")
        M.Opt().on = nxt
        if not nxt then M.preview = nil; if M.HideNonSecure then M.HideNonSecure() end end
        M.Changed()
        M.Print(nxt and L("战场助手已开启", "Battleground Assistant enabled") or L("战场助手已关闭（/gipvp on 重新打开）", "Battleground Assistant disabled (/gipvp on to re-enable)"))
    else
        M.Preview()
    end
end
