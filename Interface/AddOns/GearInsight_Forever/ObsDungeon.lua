-- 11-17 用户「众包补首领位置，做」→ 副本首领击杀顺序众包（走 Obs 同一条通道：ns.Obs.Add → 掉落导出串 GIFD1 的 ob 字段 → 更新器上传，更新器不用发版）
-- 背景：《无限》副本里拿不到坐标（UnitPosition / 地图坐标全是 nil，GIDungeonProbe 11-15 实测），只有 ENCOUNTER_START / END 和子区域名可用。
-- 所以这里不记位置，只记「这一趟进本按什么顺序打掉了哪些首领」+「开战时所在的子区域」：
--   dk 击杀顺序  键「副本ID:进本时间」（进本时间 = 这一趟第一次进副本的 time()，同一趟重进 / 重载界面沿用）
--               值「第几个:encounterID:开打后第几秒:开战子区域」（子区域 = GetSubZoneText，在主区域里时为空串）
--   服务端（forever_beta.dk_order）按 (设备, 键) 拼回每一趟 → 两两比先后、按设备数多数票 → ≥2 台设备一致才采信，出「建议顺序 vs 现有顺序」对比；
--   子区域按 (副本, encounterID) 取 ≥2 台一致的众数，离线对到小地图子区域范围（沉没之城离线试过：ADT 区域号 → 小地图范围和攻略插图标注一致）。
-- 只记成功击杀（ENCOUNTER_END success = 1）；灭团不记；同一趟同一个首领只记一次（再死一次 = 重置后的新一趟，从那一下开新键）。
-- ⛔ 不记任何名字（角色 / 首领 / 队友都不记，首领用 encounterID）；保密值（ns.Secret）不记。
-- ⛔ 战斗中不做重活：开战只存一个子区域字符串，击杀时一条 Obs.Add；裁剪只在进出副本时做。dk 总共最多 MAX_REC 条。
-- ⛔ 在 HOLD 里，游戏内验收完才进发行包。探针：/gi dk（看记了多少 + 当前这一趟）
local _, ns = ...
-- 11-17 界面重构第 6a 期：功能开关「obs」—— 正文包成函数，读完存档关着就不跑（见 Features.lua 的 ns.FeatureDefer；正文没缩进是为了不动原有行）
local function body()

local K = {}
ns.ObsDungeon = K

K.MAX_REC = 150        -- dk 最多留这么多条（Obs 存档 800 条各类共用），超了删最旧的 dk
K.RUN_GAP = 1800       -- 离开副本不到 30 分钟又进同一个副本 = 同一趟（掉线 / 重载界面 / 跑尸）

local startSub = {}    -- encounterID → 开战时的子区域（只在内存里，进新的一趟清空）

local function clean(v)
    if v == nil or (ns.Secret and ns.Secret(v)) then return nil end
    return v
end

local function store()
    if not ns.db then return nil end
    ns.db.obsDkRun = ns.db.obsDkRun or {}
    return ns.db.obsDkRun
end

-- 当前在不在 5 人副本：返回 instanceID 或 nil
function K.PartyInstance()
    if not GetInstanceInfo then return nil end
    local ok, _, itype, _, _, _, _, _, iid = pcall(GetInstanceInfo)
    if not ok or clean(itype) ~= "party" then return nil end
    iid = tonumber(clean(iid))
    if not iid or iid <= 0 then return nil end
    return iid
end

local function subzone()
    local s = GetSubZoneText and clean(GetSubZoneText()) or ""
    if type(s) ~= "string" then return "" end
    s = s:gsub("[:|]", "")
    if #s <= 40 then return s end
    -- 按字节截到 40 再去掉最后一个（可能被截成半个的）汉字，免得上传串里出现坏的 UTF-8
    return (s:sub(1, 40):gsub("[\192-\255][\128-\191]*$", ""))
end

-- 进 / 出副本：同一副本 RUN_GAP 内回来沿用原来那一趟，否则开新的一趟
function K.Zone()
    local R = store()
    if not R then return end
    local iid = K.PartyInstance()
    local now = time()
    if not iid then
        if R.iid then R.left = R.left or now end
        return
    end
    if R.iid == iid and R.st and (not R.left or now - R.left <= K.RUN_GAP) then
        R.left = nil
        return
    end
    R.iid, R.st, R.n, R.seen, R.left = iid, now, 0, {}, nil
    startSub = {}
    K.Trim()
end

function K.EncounterStart(eid)
    eid = tonumber(clean(eid))
    if not eid then return end
    startSub[eid] = subzone()
end

function K.EncounterEnd(eid, _, _, _, success)
    eid, success = tonumber(clean(eid)), tonumber(clean(success))
    if not eid or success ~= 1 then return false end
    local R = store()
    local iid = K.PartyInstance()
    if not (R and iid) then return false end
    if R.iid ~= iid or not R.st then K.Zone() end        -- 没赶上进本事件（插件晚加载）：现在补开这一趟
    if R.iid ~= iid or not R.st then return false end
    R.seen = R.seen or {}
    if R.seen[eid] then
        -- 同一趟里同一个首领不会死两次 → 这是重置副本后又打了一趟（30 分钟内重进会沿用旧的那一趟）：从这一下开新的一趟
        R.st, R.n, R.seen = time(), 0, {}
    end
    R.seen[eid] = true
    R.n = (R.n or 0) + 1
    local sub = startSub[eid] or subzone()
    local sec = math.max(0, time() - R.st)
    return ns.Obs and ns.Obs.Add and ns.Obs.Add("dk", iid .. ":" .. R.st, R.n .. ":" .. eid .. ":" .. sec .. ":" .. sub) or false
end

-- dk 超过 MAX_REC 条：删最旧的，只删 dk
function K.Trim()
    local D = ns.db and ns.db.obs
    if not D then return 0 end
    local list = {}
    for id, r in pairs(D) do
        if r.k == "dk" then list[#list + 1] = { id = id, t = r.t or 0 } end
    end
    if #list <= K.MAX_REC then return 0 end
    table.sort(list, function(a, b) return a.t < b.t end)
    local n = #list - K.MAX_REC
    for i = 1, n do D[list[i].id] = nil end
    return n
end

function K.Probe()
    local n, runs = 0, {}
    for _, r in pairs((ns.db and ns.db.obs) or {}) do
        if r.k == "dk" then
            n = n + 1
            runs[r.key] = true
        end
    end
    local nr = 0
    for _ in pairs(runs) do nr = nr + 1 end
    ns.Print(string.format(ns.L("副本击杀顺序记录：%d 条 · %d 趟", "Dungeon kill order: %d kills · %d runs"), n, nr))
    local R = store() or {}
    local iid = K.PartyInstance()
    if iid and R.iid == iid then
        ns.Print(string.format(ns.L("当前这一趟：副本 %d · 已记 %d 个首领 · 子区域「%s」", "This run: instance %d · %d bosses · subzone \"%s\""),
            iid, R.n or 0, subzone()))
    elseif iid then
        ns.Print(string.format(ns.L("在副本 %d 里，但还没开始记（重进一次副本或打掉一个首领就会开始）", "In instance %d, run not started yet"), iid))
    else
        ns.Print(ns.L("不在 5 人副本里：进本打掉首领就会自动记", "Not in a 5-player dungeon"))
    end
end

ns.ExtraSlash = ns.ExtraSlash or {}
ns.ExtraSlash.dk = function() pcall(K.Probe) end

table.insert(ns.modules, function()
    local f = CreateFrame("Frame")
    -- ⛔ 事件一律容错注册：《无限》客户端没有的事件名会报错
    for _, e in ipairs({ "PLAYER_ENTERING_WORLD", "ZONE_CHANGED_NEW_AREA", "ENCOUNTER_START", "ENCOUNTER_END" }) do
        pcall(f.RegisterEvent, f, e)
    end
    ns._obsDungeonEvent = function(_, e, ...)
        if e == "ENCOUNTER_START" then pcall(K.EncounterStart, ...)
        elseif e == "ENCOUNTER_END" then pcall(K.EncounterEnd, ...)
        else pcall(K.Zone)
        end
    end
    f:SetScript("OnEvent", ns._obsDungeonEvent)
end)
end
if ns.FeatureDefer then ns.FeatureDefer("obs", body) else body() end
