-- 10-22 自动卡顿检测（用户：「无限插件有人说卡，能不能有个自动检测帧率和卡顿生成日志，如果卡顿就关掉组队模块的功能」）
--   常驻一个很轻的 OnUpdate：只量帧间隔，每 10 秒结一个窗（平均帧数 / >100ms 的卡帧数 / 最卡一帧）。
--   最近 4 个窗里有 3 个「卡」→ 一次卡顿：
--     · 组队模块在跑 → 先把组队暂停 30 秒对照（事件和 OnUpdate 摘掉、抽屉收起、友方姓名板还原）：
--         暂停后明显变顺 → 判定是组队引起：保持暂停，下次登录也不自动加载（设置里「登录时加载组队模块」勾回来即恢复），聊天框说一句
--         没变顺 → 不是组队的事：原样恢复，20 分钟内不再对照
--       ⛔ 不直接一卡就关：10-18 实测卡顿元凶是第三方姓名板插件，组队代码每帧约 0.02ms；直接关会白白丢掉组队功能（开服主城人多谁都卡）
--     · 组队没加载 → 只记日志
--   每次卡顿记进 ns.db.perfLog（最多 30 条，/gi perf log 看）；并记一条观测 pf（Obs.lua，随掉落导出串由更新器上传，后台看全服卡顿）。
-- ⛔ 加载画面 / 刚进世界 20 秒内不算；手动 /gi perf 采样期间不动组队（两边都在换框体脚本）；暂停只换我们自己的框体脚本，暴雪框体一个都不碰
local _, ns = ...

local G = {}
ns.PerfGuard = G

local WIN = 10            -- 秒 / 窗
local HITCH = 100         -- 毫秒：超过算卡帧
local BAD_HITCHES = 4     -- 一窗里卡帧 ≥ 这么多 → 卡
local BAD_FPS = 15        -- 或平均帧数 < 这个（后台帧率上限一般 30，不会误判）
local TEST_WINS = 3       -- 暂停组队后对照几窗
local COOLDOWN = 20 * 60  -- 判定「不是组队」后多久不再对照
local QUIET = 10 * 60     -- 组队没加载 / 已暂停时，两条卡顿日志至少隔多久
local LOG_MAX = 30
G.WIN, G.HITCH, G.BAD_HITCHES, G.BAD_FPS, G.TEST_WINS = WIN, HITCH, BAD_HITCHES, BAD_FPS, TEST_WINS   -- 测试用

local clock = debugprofilestop or function() return (GetTime and GetTime() or 0) * 1000 end
local function now() return GetTime and GetTime() or 0 end

local function cfg()
    ns.db.perfGuard = ns.db.perfGuard or {}
    return ns.db.perfGuard
end
function G.On() return not (ns.db and ns.db.perfGuard and ns.db.perfGuard.off) end
-- 11-13 第 5 期（§2.6）：关掉检测 = 每帧量帧间隔的 OnUpdate 也摘掉（原来关了还在量）；对照到一半被关 → 组队立刻还回去
function G.Set(v)
    cfg().off = (not v) or nil
    if G.SyncMeter then G.SyncMeter() end
end

-- ---------- 组队暂停 / 恢复（只换组队子插件自己的框体脚本）----------
local susp            -- { [frame] = { onEvent, onUpdate } }
local function groupFrames()
    local out = {}
    local qm, lfg, dc, mw = ns.QM, ns.GroupLFG, ns.DungeonChat, ns.MageWater
    -- 11-13 第 5 期（§2.6）：副本组队（登录小核 + 面板）、法师吃喝的事件框也一起暂停
    --   ⛔ 中间有 nil（GroupLFG 在 HOLD、法师吃喝没加载）时 ipairs 会提前停 → 按下标走满
    local list = { qm and rawget(qm, "_ev"), qm and rawget(qm, "_thEv"), lfg and rawget(lfg, "_ev"),
        dc and rawget(dc, "coreEv"), dc and rawget(dc, "ev"), mw and rawget(mw, "ev") }
    for i = 1, 6 do
        local f = list[i]
        if type(f) == "table" and f.GetScript and f.SetScript then out[#out + 1] = f end
    end
    return out
end
function G.GroupLoaded() return ns.QM ~= nil and #groupFrames() > 0 end
function G.GroupSuspended() return susp ~= nil end

function G.SuspendGroup()
    if susp or not G.GroupLoaded() then return false end
    susp = {}
    for _, f in ipairs(groupFrames()) do
        susp[f] = { f:GetScript("OnEvent"), f:GetScript("OnUpdate") }
        f:SetScript("OnEvent", nil); f:SetScript("OnUpdate", nil)
    end
    local qm = ns.QM
    if qm.drawer and qm.drawer.IsShown and qm.drawer:IsShown() then pcall(qm.drawer.Hide, qm.drawer) end   -- OnHide 里还原友方姓名板
    if qm.PlatesOnClose then pcall(qm.PlatesOnClose) end
    return true
end

function G.ResumeGroup(why)
    if not susp then return false end
    for f, s in pairs(susp) do
        if s[1] then f:SetScript("OnEvent", s[1]) end
        if s[2] then f:SetScript("OnUpdate", s[2]) end
    end
    susp = nil
    local qm = ns.QM
    if qm then qm.dirty = true; qm.guildDirty = true end   -- 暂停期间漏掉的任务 / 队伍变化：下一轮重算
    if why == "user" then
        cfg().userKeep = true   -- 玩家自己又打开了组队 → 以后只记日志，不再替他暂停
        cfg().groupOff = nil
    end
    return true
end

-- ---------- 日志 ----------
local function top3()
    if not (C_AddOnProfiler and Enum and Enum.AddOnProfilerMetric and Enum.AddOnProfilerMetric.RecentAverageTime) then return nil end
    local l = {}
    local n = (C_AddOns and C_AddOns.GetNumAddOns and C_AddOns.GetNumAddOns()) or (GetNumAddOns and GetNumAddOns()) or 0
    local isLoaded = (C_AddOns and C_AddOns.IsAddOnLoaded) or IsAddOnLoaded
    for i = 1, n do
        local name = (C_AddOns and C_AddOns.GetAddOnInfo and C_AddOns.GetAddOnInfo(i)) or (GetAddOnInfo and GetAddOnInfo(i))
        if type(name) == "string" and isLoaded and isLoaded(name) then
            local ok, v = pcall(C_AddOnProfiler.GetAddOnMetric, name, Enum.AddOnProfilerMetric.RecentAverageTime)
            v = ok and tonumber(v)
            if v and v >= 0.05 then l[#l + 1] = { name, v } end
        end
    end
    table.sort(l, function(a, b) return a[2] > b[2] end)
    local out = {}
    for i = 1, math.min(3, #l) do out[i] = string.format("%s:%.2f", l[i][1], l[i][2]) end
    return #out > 0 and table.concat(out, ",") or nil
end

local function plates()
    if not (C_NamePlate and C_NamePlate.GetNamePlates) then return nil end
    local ok, l = pcall(C_NamePlate.GetNamePlates)
    return ok and type(l) == "table" and #l or nil
end

local function avg(ws, key)
    local s = 0
    for _, w in ipairs(ws) do s = s + (w[key] or 0) end
    return #ws > 0 and s / #ws or 0
end
local function sumup(ws)
    local worst = 0
    for _, w in ipairs(ws) do if w.worst > worst then worst = w.worst end end
    return { fps = math.floor(avg(ws, "fps") + 0.5), hitch = math.floor(avg(ws, "hitch") * 10 + 0.5) / 10, worst = math.floor(worst + 0.5) }
end

local VERDICT = {
    group = { "卡顿时暂停组队后明显变顺 → 已关掉组队", "Lag went away with Group paused - Group turned off" },
    other = { "暂停组队后照样卡 → 不是组队引起，已恢复", "Still laggy with Group paused - not Group, resumed" },
    nogroup = { "卡顿（组队没在运行）", "Lag (Group module not running)" },
    kept = { "卡顿（你自己打开过组队，不再自动暂停）", "Lag (you re-enabled Group, not pausing it)" },
    off = { "卡顿（组队已经关着）", "Lag (Group already off)" },
    cool = { "卡顿（刚查过不是组队引起）", "Lag (recently checked: not Group)" },
    probe = { "卡顿（手动性能采样中）", "Lag (manual perf sample running)" },
}
G.VERDICT = VERDICT

local function writeLog(verdict, before, after)
    local e = { at = date and date("%m-%d %H:%M") or "", v = verdict, zone = GetZoneText and GetZoneText() or nil,
        combat = (InCombatLockdown and InCombatLockdown()) and 1 or nil, before = before, after = after, plates = plates(), top = top3(),
        lv = UnitLevel and UnitLevel("player") or nil }
    ns.db.perfLog = ns.db.perfLog or {}
    table.insert(ns.db.perfLog, e)
    while #ns.db.perfLog > LOG_MAX do table.remove(ns.db.perfLog, 1) end
    -- 众包：pf 观测 = 判定 | 区域，值 = 前后帧数 / 卡帧 / 姓名板 / 最占时间的插件（不含角色名）
    if ns.Obs and ns.Obs.Add then
        local val = string.format("fps%d h%s w%d", before.fps, before.hitch, before.worst)
        if after then val = val .. string.format(">fps%d h%s w%d", after.fps, after.hitch, after.worst) end
        if e.plates then val = val .. " np" .. e.plates end
        if e.top then val = val .. " " .. e.top end
        pcall(ns.Obs.Add, "pf", verdict .. "|" .. tostring(e.zone or "?") .. "|" .. tostring(e.lv or "?"), val .. " #" .. e.at)
    end
    return e
end

-- ---------- 判定状态机 ----------
local recent = {}       -- 最近 4 个窗
local test              -- 暂停对照中：{ before = 摘要, wins = {} }
local coolUntil, quietUntil = 0, 0
local otherN = 0
local skipUntil = 0     -- 加载画面 / 进世界后不算

local function isBad(w) return w.hitch >= BAD_HITCHES or (w.frames > 0 and w.fps < BAD_FPS) end
G.IsBad = isBad

-- 一个窗结束（也给测试直接喂窗）
function G.OnWindow(w)
    if not G.On() then   -- 关了检测：对照中的组队立刻还回去
        recent = {}
        if test then test = nil; G.ResumeGroup("test") end
        return
    end
    if test then
        test.wins[#test.wins + 1] = w
        if #test.wins < TEST_WINS then return end
        local after = sumup(test.wins)
        local badN = 0
        for _, x in ipairs(test.wins) do if isBad(x) then badN = badN + 1 end end
        local before = test.before
        test = nil
        recent = {}
        -- 变顺 = 对照的 3 窗里最多 1 窗还卡，且卡帧数降到原来的 40% 以下
        if badN <= 1 and after.hitch <= before.hitch * 0.4 then
            local c = cfg()
            c.groupOff = { at = date and date("%m-%d %H:%M") or "", before = before, after = after }
            ns.db.ui = ns.db.ui or {}
            ns.db.ui.groupLazy = true   -- 下次登录也不自动加载组队
            writeLog("group", before, after)
            ns.Print(ns.L("检测到卡顿，暂停组队后明显变顺，已自动关掉组队功能（下次登录也不加载）。想用的话点右侧「组队」页签，或在设置里勾回「登录时加载组队模块」。",
                "Lag detected and it went away with Group paused, so Group has been turned off (also at next login). Click the Group tab or re-enable it in Settings to use it again."))
        else
            G.ResumeGroup("test")
            writeLog("other", before, after)
            otherN = otherN + 1
            coolUntil = now() + (otherN >= 2 and 1e9 or COOLDOWN)   -- 两次都不是组队 → 这次登录不再对照（低配机器一直卡，别每 20 分钟停一次组队）
        end
        if ns.RefreshPerfVerdict then pcall(ns.RefreshPerfVerdict) end
        return
    end
    recent[#recent + 1] = w
    if #recent > 4 then table.remove(recent, 1) end
    local badN = 0
    for _, x in ipairs(recent) do if isBad(x) then badN = badN + 1 end end
    if badN < 3 then return end
    local bads = {}
    for _, x in ipairs(recent) do if isBad(x) then bads[#bads + 1] = x end end
    local before = sumup(bads)
    recent = {}
    local t = now()
    local perfBusy = ns.Perf and ns.Perf.Busy and ns.Perf.Busy()
    if G.GroupLoaded() and not susp and not cfg().userKeep and not perfBusy and t >= coolUntil then
        if G.SuspendGroup() then test = { before = before, wins = {} } end
        return
    end
    if t < quietUntil then return end
    quietUntil = t + QUIET
    local v = "nogroup"
    if G.GroupLoaded() then v = susp and "off" or (cfg().userKeep and "kept") or (perfBusy and "probe") or "cool" end
    writeLog(v, before, nil)
end

-- 玩家自己点开组队页签 / 在设置里勾回「登录时加载」：恢复，以后不再替他暂停；我们替他关掉的自动加载也还回去
--   ⛔ 只有「我们暂停 / 关掉过」时才算他不要自动关；平时正常点组队页签不算，不然常用组队的人反而永远不受保护
function G.UserOpened()
    local c = cfg()
    if not (susp or c.groupOff) then return end
    test, recent = nil, {}   -- 对照做到一半被他打开：这次对照作废
    if c.groupOff then   -- ⛔ 先还登录加载，再 Resume（Resume 会清 groupOff）
        c.groupOff = nil
        if ns.db.ui then ns.db.ui.groupLazy = nil end
    end
    if susp then G.ResumeGroup("user") end
    c.userKeep = true
end

-- 测试用：清状态
function G._Reset() recent, test, coolUntil, quietUntil, skipUntil, otherN = {}, nil, 0, 0, 0, 0; if susp then G.ResumeGroup("test") end end
function G._Testing() return test ~= nil end

-- ---------- 量帧 ----------
do
    local f = CreateFrame("Frame")
    G.frame = f
    local winStart, last, frames, hitch, worst
    local function reset(t) winStart, last, frames, hitch, worst = t, t, 0, 0, 0 end
    local meter
    meter = function()
        local t = clock()
        if not winStart then reset(t); return end
        local dt = t - last
        last = t
        if now() < skipUntil or dt > 5000 then reset(t); return end   -- 加载画面 / 切出去冻住：整窗作废
        frames = frames + 1
        if dt > HITCH then hitch = hitch + 1 end
        if dt > worst then worst = dt end
        if t - winStart >= WIN * 1000 then
            local secs = (t - winStart) / 1000
            local w = { frames = frames, fps = frames / secs, hitch = hitch, worst = worst }
            reset(t)
            if ns.db then pcall(G.OnWindow, w) end
        end
    end
    G._meter = meter   -- 测试用
    -- 检测开着才挂 OnUpdate；关着摘掉（存档还没读到时先挂着，ADDON_LOADED 后 ns.modules 里再按开关同步一次）
    function G.SyncMeter()
        local on = not ns.db or G.On()
        if on then
            if f:GetScript("OnUpdate") ~= meter then winStart = nil; f:SetScript("OnUpdate", meter) end
        else
            if f:GetScript("OnUpdate") then f:SetScript("OnUpdate", nil) end
            recent = {}
            if test then test = nil; G.ResumeGroup("test") end
        end
        return on
    end
    G.SyncMeter()
    if ns.modules then table.insert(ns.modules, function() pcall(G.SyncMeter) end) end
    for _, e in ipairs({ "PLAYER_ENTERING_WORLD", "LOADING_SCREEN_ENABLED", "LOADING_SCREEN_DISABLED" }) do
        local valid = not (C_EventUtils and C_EventUtils.IsEventValid) or C_EventUtils.IsEventValid(e)
        if valid then pcall(f.RegisterEvent, f, e) end
    end
    f:SetScript("OnEvent", function()
        skipUntil = now() + 20
        recent = {}
        winStart = nil
    end)
end

-- 设置页 / 命令用：一行说明
function G.LastLine()
    local l = ns.db and ns.db.perfLog
    local e = l and l[#l]
    if not e then return nil end
    local v = VERDICT[e.v] or { e.v, e.v }
    return string.format("%s %s · %s", e.at or "", ns.L(v[1], v[2]), e.zone or "")
end

function G.PrintLog()
    local l = ns.db and ns.db.perfLog or {}
    if #l == 0 then ns.Print(ns.L("还没有记到卡顿", "No lag recorded yet")); return end
    ns.Print(string.format(ns.L("最近 %d 次卡顿（平均帧数 / 每 10 秒卡帧数 / 最卡一帧毫秒）：", "Last %d lag events (avg FPS / hitches per 10s / worst ms):"), math.min(10, #l)))
    for i = math.max(1, #l - 9), #l do
        local e = l[i]
        local v = VERDICT[e.v] or { e.v, e.v }
        local s = string.format("%s %s %s · %d帧 %s卡 %dms", e.at or "", e.zone or "", ns.L(v[1], v[2]), e.before.fps, e.before.hitch, e.before.worst)
        if e.after then s = s .. string.format(" → %d帧 %s卡 %dms", e.after.fps, e.after.hitch, e.after.worst) end
        if e.plates then s = s .. ns.L(" · 姓名板 ", " - plates ") .. e.plates end
        if e.top then s = s .. " · " .. e.top end
        ns.Print("|cff888888GIPERFLOG|r " .. s)
    end
end
