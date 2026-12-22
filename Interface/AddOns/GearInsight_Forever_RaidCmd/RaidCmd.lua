-- 无限 · 团长指挥引擎（12-11，HOLD）—— 逻辑；页面见 RaidCmdUI.lua。入口桩在 _Raid/RaidCmdStub.lua（R.CMD）
-- 第 1 批（战前）：战术卡 / 我的任务卡 / 副本专属岗位并进任务分配 / 分配同步 / 就位检查 / 给没装的人发任务 / 进本入口提示。
--   引擎不带任何副本数据：副本模块（按需子插件，只有数据）加载时调 RC.RegisterRaid{…}：
--     { key, zh, en, size, names = { 副本名… }, instanceIds = {…}, entry = { zh, en }, pots = { { k, zh, en, ids = { 物品 ID… } } },
--       bosses = { { key = "<副本 key>_<首领>", enc, zh, en, hp, tanks, todo = 还没数据,
--           sum = { 中, 英 }, plan = { { 中, 英, "guide"? } }, mech = { { id = 技能 ID, zh, en, who, t = { 中, 英, "guide"? } } },
--           posts = { 专属岗位，字段见 _Raid/RaidAssign.lua }, full = { 驱散类… }, dl = { 驱散类 = { 中, 英 } },
--           tasks = { ["p:<岗位>"] / mt / ot / heal / ["disp:<类>"] / dps / all = { { 中, 英, 条件? } } }, needs = { { k = 药水, n, role? } } } } }
--     任务文案里 {岗位 key} = 那个岗位的数值，{#} = 我在那个岗位排第几；条件 "x" / "!x" = 岗位 x 的数值 >0 / =0 才出这条
--   「哪个副本在哪个子插件里」的目录 = RaidCmdIndex.lua（生成的）；进了那个副本或用到它的首领才 LoadAddOn。
--   同步（前缀 GIFRC1，只走 RAID 插件通道，队友看不到）：
--     H \t 版本 \t q          我装了（q = 1：请大家回一声）
--     A \t 编号 \t i \t n \t 片   分配同步，分片（一条 ≤ 255 字节）；⛔ 只认团长 / 助理发来的
--     R \t 编号 \t 药水=数量,…   就位上报：收到了哪一份分配 + 我自己背包里指定药水的数量（设置里关了上报 = 只回执）
--     C \t 首领 key 或 - \t 口令 key \t 参数   团长口令（12-12 第 2 批，RaidCmdCall.lua）；文案各端按 key 自己查，⛔ 只认团长 / 助理发来的
--     P \t 首领 key \t 倍速  /  P \t -          全团演练开始 / 停（RaidCmdFight.lua）；⛔ 只认团长 / 助理发来的
--     M \t 1 | 0                          「指挥模式」开 / 关（12-12 第 3 批，RaidCmdCoord.lua：选自动标记的执行者用）；⛔ 只认团长 / 助理发来的
--     D \t 1  /  D \t 0 \t 剩余秒  /  D \t -   自报「我的减伤可用 / 冷却中 / 我没有这类技能」（第 3 批）：谁都能发，只代表发的人自己；
--                                         只在打首领时显示，打完就丢（⛔ 不存档、不上传、不统计）
--   ⛔ 不建逐帧刷新（延时一律 C_Timer）、不注册战斗日志事件；不打分不排名；别人的上报只留在内存里，不存档不上传；
--     对外发言（密语 / 团队频道）只在点按钮时、默认关、文案不带插件名
-- 第 2 批（战斗中，12-12）：事件引擎 RaidCmdFight.lua / 首领面板 RaidCmdPanel.lua / 团长口令条 RaidCmdCall.lua，规则在副本模块每个首领的 fight 里。
-- 用户 12-12「进本或者点击加载，出本关闭加载」（魔兽不能真卸载子插件，做到实质等价）：
--   · 副本模块交的是「构建函数」：RC.RegisterRaid(key, function() return {…} end)。用到才 RC.Build（建表 + 并进任务分配首领表），
--     不用了 RC.Release（整张表丢掉，任务分配首领表里那几张剥回只剩名字的占位，下次用到再建）。
--   · 「谁还要引擎开着」= RC.holds：zone（人在团本副本里）/ page（「指挥」页开着，关页 30 秒后才撤）/ drill（演练中）/ use（刚有人用到数据，60 秒）。
--     有人要 → RC.Start（这时才注册事件）；一个都没有 → RC.Shutdown：事件全部注销、延时全部取消、战斗引擎停（它自己的事件 / 定时器 /
--     战斗日志订阅一起撤）、面板 / 口令条 / 提示 / 任务卡收起、队友状态表清空、副本数据全部释放。文件加载时不注册任何事件。
--   · 出本后还留着的：入口桩（_Raid/RaidCmdStub.lua，两个进出本事件）、目录 RaidCmdIndex、这些文件的函数本身、设置和存档、
--     RC.recv（团长同步来的那一份分配：团灭跑尸出本再进不用重发）。数据只留当前副本 / 正在看 / 正在演练的那个副本的（RC.Gc）。
local _, ns = ...; ns = _G.GearInsightForever or ns
local L = function(a, b) return ns.L(a, b) end
local C = function(a, b) return ns.ChatL and ns.ChatL(a, b) or a end
local R = ns.Raid
if not (type(R) == "table" and R.ASG and R.CMD) then return end
local API, A, M = R.API, R.ASG, R.CMD
local S = ns.RaidScan
local RC = {}
ns.RaidCmd = RC

RC.PREFIX = "GIFRC1"
RC.MAXB = 255
RC.SAYMAX = 40      -- 一次最多发几条（给没装的人）
RC.SAYCD = 30       -- 两次之间至少隔几秒
RC.SAYGAP = 0.4     -- 每条间隔
RC.TIPGAP = 7200    -- 入口提示：同一个副本 2 小时内不重复
RC.USEGAP = 60      -- 刚用到副本数据：多少秒内别关
RC.PAGEGAP = 30     -- 「指挥」页关掉后多少秒才关（来回切页别反复建表）
RC.raids = {}       -- 已经建好的副本数据：key → 定义（RC.Release 丢掉）
RC.builders = {}    -- 副本模块交来的构建函数：key → function() return 定义 end
RC.holds = {}       -- 谁还要引擎开着：zone / page / drill / use
RC.used = {}        -- 刚用到数据的副本 key
RC.peers = {}       -- 这次登录里听到的队友：名字 key → { n, ver, got = 收到的分配编号, pots = { k = 数量 } }（只在内存）
RC.INDEX = type(ns.RaidCmdIndex) == "table" and ns.RaidCmdIndex or {}

local function now() return API.now() end
local function after(s, fn) if C_Timer and C_Timer.After then C_Timer.After(s, fn) else fn() end end
local function tx(chat, a, b) if chat then return C(a, b) end return L(a, b) end

-- ---------- 副本模块 ----------
function RC.IndexOf(bossKey)
    for _, x in ipairs(RC.INDEX) do
        for _, b in ipairs(x.bosses or {}) do if b[1] == bossKey then return x end end
    end
end
-- 副本模块登记：给构建函数（老写法直接给表也收，那种释放不掉）。登记完马上建一次（模块就是因为要用才被加载的）
function RC.RegisterRaid(key, fn)
    if type(key) == "table" then local def = key; key, fn = def.key, function() return def end end
    if type(key) ~= "string" or type(fn) ~= "function" then return false end
    RC.builders[key] = fn
    return RC.Build(key) ~= nil
end
function RC.Build(key)
    local fn = RC.builders[key]
    if not fn then return nil end
    local ok, def = pcall(fn)
    if not (ok and type(def) == "table" and def.key == key and type(def.bosses) == "table") then return nil end
    RC.raids[key] = def
    RC.builds = (RC.builds or 0) + 1
    def.byKey = {}
    for i, b in ipairs(def.bosses) do
        b.raid, b.gzh, b.gen, b.lazy = def.key, def.zh, def.en, nil
        if type(b.full) == "table" and #b.full > 0 then
            local set = {}
            for _, k in ipairs(b.full) do set[k] = true end
            b.full = set
        end
        if not b.todo then
            b = A.AddBoss(b) or b       -- 任务分配的首领表里已经有占位的 → 并进那张表（⛔ 只增不改）
            b.lazy = nil
            def.bosses[i] = b
        end
        def.byKey[b.key] = b
    end
    RC.Touch(key)
    return def
end
-- 丢掉一个副本的数据：整张表断开；并进任务分配首领表的那几张剥回只剩名字的占位（下次用到 A.Boss → A.Lazy 再建）
local KEEP = { key = true, zh = true, en = true, gzh = true, gen = true }
function RC.Release(key)
    local def = RC.raids[key]
    if not def then return end
    RC.raids[key] = nil
    for _, b in ipairs(def.bosses) do
        if not b.todo then
            for k in pairs(b) do if not KEEP[k] then b[k] = nil end end
            b.lazy = key
        end
    end
    def.bosses, def.byKey = nil, nil
end
-- 要某个副本的数据：建过的直接给；有构建函数就再建；都没有 = 模块还没加载，LoadAddOn（只试一次）
function RC.LoadRaid(key)
    if RC.raids[key] then return RC.raids[key] end
    if RC.builders[key] then return RC.Build(key) end
    RC.tried = RC.tried or {}
    if RC.tried[key] then return nil end
    RC.tried[key] = true
    for _, x in ipairs(RC.INDEX) do
        if x.key == key and M.Has(x.addon) then pcall((C_AddOns and C_AddOns.LoadAddOn) or LoadAddOn, x.addon) end
    end
    return RC.raids[key]
end

-- ---------- 开 / 关（见文件头「进本或者点击加载，出本关闭加载」）----------
local EVS = { "CHAT_MSG_ADDON", "GROUP_ROSTER_UPDATE", "ENCOUNTER_START", "ENCOUNTER_END", "PLAYER_REGEN_DISABLED", "PLAYER_REGEN_ENABLED" }
RC.EVS = EVS
local laters = {}
RC.laters = laters
-- 可取消的延时：同名的顶掉旧的
function RC.Cancel(name)
    local h = laters[name]
    laters[name] = nil
    if type(h) == "table" and h.Cancel then pcall(h.Cancel, h) end
end
function RC.Later(name, s, fn)
    RC.Cancel(name)
    local tk
    local function run() if laters[name] == tk then laters[name] = nil; pcall(fn) end end
    if C_Timer and C_Timer.NewTimer then
        tk = C_Timer.NewTimer(s, function() run() end)
        if type(tk) ~= "table" then tk = {} end
    else
        tk = {}
        after(s, run)
    end
    laters[name] = tk
end
function RC.Start()
    if RC.live or not RC.fr then return end
    RC.live = true
    API.regEvents(RC.fr, EVS)
end
function RC.Parts() return { RC.Fight, RC.Coord, RC.Panel, RC.Call } end
function RC.Shutdown()
    if next(RC.holds) then return false end
    if RC.fr then for _, e in ipairs(EVS) do pcall(RC.fr.UnregisterEvent, RC.fr, e) end end
    RC.live = nil
    for _, x in pairs(RC.Parts()) do if x.Shutdown then pcall(x.Shutdown) end end
    if RC.UI and RC.UI.HideCard then pcall(RC.UI.HideCard) end
    if RC.UI and RC.UI.HideTip then pcall(RC.UI.HideTip) end
    if R.BW and R.BW.NoteClear then pcall(R.BW.NoteClear) end
    local names = {}
    for k in pairs(laters) do names[#names + 1] = k end
    for _, k in ipairs(names) do RC.Cancel(k) end
    for k in pairs(RC.peers) do RC.peers[k] = nil end
    if RC.inbox then for k in pairs(RC.inbox) do RC.inbox[k] = nil end end
    names = {}
    for k in pairs(RC.raids) do names[#names + 1] = k end
    for _, k in ipairs(names) do RC.Release(k) end
    RC.used, RC.tipped, RC.helloAt = {}, nil, nil
    RC.downs = (RC.downs or 0) + 1
    return true
end
-- 现在还要留着哪些副本的数据：人在的那个副本 / 页面上选着的首领 / 正在打或演练的首领 / 刚用到的
function RC.Gc()
    local keep = {}
    if RC.holds.zone then local x = RC.HereRaid(); if x then keep[x.key] = true end end
    if RC.holds.page or RC.PageUp() then local x = RC.IndexOf(M.DB().boss); if x then keep[x.key] = true end end
    local st = RC.Fight and RC.Fight.st
    if st then local x = RC.IndexOf(st.key); if x then keep[x.key] = true end end
    if RC.holds.use then for k in pairs(RC.used) do keep[k] = true end end
    local names = {}
    for k in pairs(RC.raids) do if not keep[k] then names[#names + 1] = k end end
    for _, k in ipairs(names) do RC.Release(k) end
end
-- 「任务分配」页开着也算在用（它直接拿着首领表画岗位行）
function RC.PageUp()
    local U = A.UI
    if U and U.IsShown then local ok, v = pcall(U.IsShown); return ok and v and true or false end
    return false
end
-- why 还要不要引擎开着；都不要了 → delay 秒后（0 = 马上）关
function RC.Hold(why, on, delay)
    RC.holds[why] = on and true or nil
    if next(RC.holds) then
        RC.Cancel("down")
        RC.Start()
        if not on then RC.Gc() end
    elseif (tonumber(delay) or 0) > 0 then
        RC.Later("down", delay, RC.Shutdown)
    else
        RC.Cancel("down")
        RC.Shutdown()
    end
end
-- 刚用到某个副本的数据（RC.Build）：USEGAP 秒内别关；到点时「任务分配」页还开着就再续
function RC.Touch(key)
    RC.used[key] = true
    RC.holds.use = true
    RC.Cancel("down")
    RC.Start()
    local function done()
        if RC.PageUp() then RC.Later("use", RC.USEGAP, done) return end
        RC.used = {}
        RC.Hold("use", false, 0)
    end
    RC.Later("use", RC.USEGAP, done)
end
-- 出了团本副本（入口桩调）；off = 总开关关了：什么都不留
function RC.Leave(off)
    if not (RC.live or next(RC.raids) or next(RC.holds)) then return end      -- 早就关干净了
    if off then
        if RC.Fight and RC.Fight.Stop then pcall(RC.Fight.Stop) end
        for k in pairs(RC.holds) do RC.holds[k] = nil end
    end
    if off or not (RC.holds.use and RC.PageUp()) then      -- 「任务分配」页还开着、正用着数据 → 等它那边到点再关
        RC.holds.use = nil
        RC.used = {}
        RC.Cancel("use")
    end
    RC.Hold("zone", false, 0)
end
-- 首领定义（要的话先把它的副本模块加载进来）；没有 = nil
function RC.Boss(key)
    local x = RC.IndexOf(key)
    local def = x and RC.LoadRaid(x.key)
    return def and def.byKey[key] or nil, def
end
-- 手动弹出 / 切换指定首领的开荒经验卡（如 /gi 索尼娅 或设置预览按钮）
function RC.ShowBossTip(bossKey, raidKey, preview)
    local U = RC.UI
    if not (U and U.TipCard) then return false end
    if U.TipShown and U.TipShown() and U.tipKey == bossKey then U.HideTip(); return false end
    local def = RC.LoadRaid(raidKey or "deeps")
    local b = def and def.byKey and def.byKey[bossKey]
    return b and U.TipCard(b, preview ~= false) or false
end
-- 目录里所有首领：{ { key, 中, 英, 副本目录项 } }
function RC.BossList()
    local out = {}
    for _, x in ipairs(RC.INDEX) do
        for _, b in ipairs(x.bosses or {}) do out[#out + 1] = { key = b[1], zh = b[2], en = b[3], raid = x } end
    end
    return out
end
function RC.CurBoss()
    local d = M.DB()
    if not (d.boss and RC.IndexOf(d.boss)) then
        local k = A.DB().boss
        d.boss = (k and RC.IndexOf(k)) and k or (RC.BossList()[1] or {}).key
    end
    return d.boss
end
-- 选首领：指挥页和任务分配页用同一个（岗位来自任务分配）
function RC.SetBoss(key)
    if not RC.IndexOf(key) then return end
    M.DB().boss = key
    RC.Boss(key)
    pcall(A.Select, key)
end
-- 把目录里的首领先占位进任务分配的首领表（只有名字；第一次用到才加载副本模块）
local function seed()
    for _, x in ipairs(RC.INDEX) do
        for _, b in ipairs(x.bosses or {}) do
            A.AddBoss({ key = b[1], zh = b[2], en = b[3], gzh = x.zh, gen = x.en, lazy = x.key })
        end
    end
    A.Lazy = function(_, raidKey) RC.LoadRaid(raidKey) end
end

-- 现在在哪个有模块的副本里（按副本 ID / 副本名认）：目录项或 nil
function RC.HereRaid()
    if not GetInstanceInfo then return nil end
    local name, typ, _, _, _, _, _, iid = GetInstanceInfo()
    if typ ~= "raid" then return nil end
    for _, x in ipairs(RC.INDEX) do
        for _, id in ipairs(x.ids or {}) do if id == iid then return x end end
        if type(name) == "string" then
            for _, n in ipairs(x.names or {}) do if name:find(n, 1, true) then return x end end
        end
    end
end
function RC.Zone()
    local fresh = not RC.holds.zone
    RC.Hold("zone", true)
    RC.Gc()
    RC.Hello(fresh and 2 or 0)      -- 刚进本：请大家回一声（团长那边会把最近同步过的分配补发给我）
    for _, x in pairs(RC.Parts()) do if x.Zone then pcall(x.Zone) end end
    local x = RC.HereRaid()
    if not x then return end
    local def = RC.LoadRaid(x.key)
    if not (def and def.entry and M.DB().tip) then return end
    local d = M.DB()
    d.tipAt = type(d.tipAt) == "table" and d.tipAt or {}
    if RC.tipped == x.key or now() - (tonumber(d.tipAt[x.key]) or 0) < RC.TIPGAP then return end
    RC.tipped = x.key
    d.tipAt[x.key] = now()
    local msg = L(def.entry.zh, def.entry.en)
    R.Print("|cffffd200" .. L(def.zh, def.en) .. L(" · 入口提示：", " - entrance: ") .. "|r" .. msg)
    if RC.UI and RC.UI.Card then
        pcall(RC.UI.Card, L(def.zh, def.en) .. L(" · 入口提示", " - entrance"),
            { msg, "|cff999999" .. L("战术卡 / 任务分配：团本页签 →「指挥」。这条提示可以在 设置 → 团本 里关。", "Tactics and assignments: Raids tab > Command. Turn this tip off in Settings > Raids.") .. "|r" })
    end
end

-- ---------- 技能 / 药水 ----------
-- 简中官方名查不到：数据里是我们自己的叫法；游戏里按 ID 取得到官方名就用官方名
function RC.SpellName(m)
    local id = tonumber(m and m.id)
    local n
    if id then
        local ok, v
        if C_Spell and C_Spell.GetSpellName then ok, v = pcall(C_Spell.GetSpellName, id) elseif GetSpellInfo then ok, v = pcall(GetSpellInfo, id) end
        if ok and type(v) == "string" and v ~= "" and not (ns.Secret and ns.Secret(v)) then n = v end
    end
    return n or L(m.zh, m.en), n ~= nil
end
function RC.Pot(def, k) for _, p in ipairs(def and def.pots or {}) do if p.k == k then return p end end end
-- 我自己背包里这种药水有几瓶（同一种的强效 / 普通加在一起）。⛔ 只读自己的背包
function RC.PotCount(def, k)
    local p = RC.Pot(def, k)
    local n = 0
    for _, id in ipairs(p and p.ids or {}) do
        local ok, v = pcall(GetItemCount, id)
        n = n + ((ok and tonumber(v)) or 0)
    end
    return n
end
function RC.MyPots(def)
    local t = {}
    for _, p in ipairs(def and def.pots or {}) do t[p.k] = RC.PotCount(def, p.k) end
    return t
end

-- ---------- 我的任务卡 ----------
local function has(list, key) for i, n in ipairs(type(list) == "table" and list or {}) do if S.Key(n) == key then return i end end end
-- 某岗位的数值（分配里那一行的；没有那行 = 模块默认）
function RC.Num(a, B, pk)
    for _, r in ipairs(a and a.rows or {}) do if r.k == "post" and r.pk == pk and r.v ~= nil then return tonumber(r.v) end end
    for _, P in ipairs(B and B.posts or {}) do if P.k == pk and P.num then return tonumber(P.num.def) end end
end
-- 这个人在这份分配里的岗位：{ { key = 任务文案的 key, i = 排第几 } }（专属岗位 → 坦克 → 治疗 → 驱散 → 输出），第二个返回 = 是不是坦克
function RC.Roles(name, a)
    local key = S.Key(name)
    local out, main, tank = {}, nil, false
    local rows = a and a.rows or {}
    for _, r in ipairs(rows) do
        if r.k == "post" then local i = has(r.who, key); if i then out[#out + 1] = { key = "p:" .. tostring(r.pk), i = i } end end
    end
    for _, r in ipairs(rows) do
        if (r.k == "mt" or r.k == "ot") and has(r.who, key) and not main then main = r.k; tank = true end
    end
    for _, r in ipairs(rows) do if r.k == "heal" and has(r.who, key) and not main then main = "heal" end end
    if main then out[#out + 1] = { key = main } end
    for _, r in ipairs(rows) do
        if r.k == "disp" then local i = has(r.who, key); if i then out[#out + 1] = { key = "disp:" .. tostring(r.dt), i = i } end end
    end
    if not main then out[#out + 1] = { key = "dps" } end
    out[#out + 1] = { key = "all" }
    return out, tank, main
end
-- → { 任务文字… }（最多 3 条：每个岗位先各出一条，再按顺序补）, 药水那一行或 nil, 是不是有专属岗位 / 分配
function RC.TasksFor(name, a, chat)
    local B, def = RC.Boss(a and a.boss)
    if not B then return {}, nil end
    local roles, tank, main = RC.Roles(name, a)
    local lists = {}
    for _, ro in ipairs(roles) do
        local l = {}
        -- 副坦在这个首领没有（或只有一条）自己的活：单坦首领先说一句「这场单坦」，再按输出位补
        if ro.key == "ot1" then l[1] = tx(chat, "这场单坦：你打输出，主坦倒了立刻嘲讽接手", "Single-tank fight: do damage, taunt at once if the main tank dies") end
        for _, t in ipairs(B.tasks and B.tasks[ro.key] or {}) do
            local okc = true
            if t[3] then
                local neg = t[3]:sub(1, 1) == "!"
                local v = RC.Num(a, B, neg and t[3]:sub(2) or t[3]) or 0
                okc = (neg and v == 0) or (not neg and v > 0)
            end
            if okc then
                local s = tx(chat, t[1], t[2])
                s = s:gsub("{#}", tostring(ro.i or 1)):gsub("{([%a_]+)}", function(pk) local v = RC.Num(a, B, pk); return v and tostring(v) or "?" end)
                l[#l + 1] = s
            end
        end
        if #l > 0 then lists[#lists + 1] = l end
        if ro.key == "ot" and main == "ot" and #l < 2 and not ro.fill then
            ro.fill = true
            local at
            for i, x in ipairs(roles) do if x == ro then at = i end end
            if #l == 0 and (tonumber(B.tanks) or 2) == 1 then table.insert(roles, at + 1, { key = "ot1" }); at = at + 1 end
            table.insert(roles, at + 1, { key = "dps" })
        end
    end
    local out = {}
    for round = 1, 3 do
        for _, l in ipairs(lists) do if l[round] and #out < 3 then out[#out + 1] = l[round] end end
    end
    local pots = {}
    for _, x in ipairs(B.needs or {}) do
        if not x.role or (x.role == "tank" and tank) then
            local p = RC.Pot(def, x.k)
            if p then pots[#pots + 1] = tx(chat, p.zh, p.en) .. " ×" .. tostring(x.n) end
        end
    end
    return out, #pots > 0 and (tx(chat, "带上：", "Bring: ") .. table.concat(pots, tx(chat, "、", ", "))) or nil
end

-- ---------- 分配 ↔ 文字（同步用）----------
local function esc(s) return (tostring(s or ""):gsub("[%%,;|\t\n\r]", function(c) return string.format("%%%02X", c:byte()) end)) end
local function unesc(s) return (tostring(s or ""):gsub("%%(%x%x)", function(h) return string.char(tonumber(h, 16)) end)) end
local KS = { mt = "m", ot = "o", heal = "h", disp = "d", int = "i", cust = "c", post = "p" }
local SK = { m = "mt", o = "ot", h = "heal", d = "disp", i = "int", c = "cust", p = "post" }
-- 一行 → "种类,附加…,人…"；提示行不同步（各人的任务卡自己从副本模块生成）
function RC.Encode(a)
    local out = { "1", esc(a.boss) }
    for _, r in ipairs(a.rows or {}) do
        local k = KS[r.k]
        if k then
            local f = { k }
            if k == "m" or k == "o" then f[2] = tostring(tonumber(r.mk) or 0)
            elseif k == "h" then f[2] = esc(r.tgt or "all")
            elseif k == "d" then f[2] = esc(r.dt)
            elseif k == "c" then f[2] = esc(r.t)
            elseif k == "p" then f[2] = esc(r.pk); f[3] = r.v ~= nil and tostring(r.v) or ""; f[4] = esc(r.t); f[5] = esc(r.en or "") end
            for _, n in ipairs(type(r.who) == "table" and r.who or {}) do f[#f + 1] = esc(n) end
            out[#out + 1] = table.concat(f, ",")
        end
    end
    return table.concat(out, ";")
end
local function split(s, sep)
    local out = {}
    for x in (s .. sep):gmatch("(.-)" .. sep) do out[#out + 1] = x end
    return out
end
function RC.Decode(s)
    if type(s) ~= "string" then return nil end
    local parts = split(s, ";")
    if parts[1] ~= "1" or not parts[2] or parts[2] == "" then return nil end
    local a = { boss = unesc(parts[2]), rows = {} }
    for i = 3, #parts do
        local f = split(parts[i], ",")
        local k = SK[f[1] or ""]
        if k then
            local r = { k = k, who = {} }
            local from = 2
            if k == "mt" or k == "ot" then local m = tonumber(f[2]) or 0; r.mk = m > 0 and m or nil; from = 3
            elseif k == "heal" then r.tgt = unesc(f[2]); from = 3
            elseif k == "disp" then r.dt = unesc(f[2]); from = 3
            elseif k == "cust" then r.t = unesc(f[2]); from = 3
            elseif k == "post" then r.pk = unesc(f[2]); r.v = tonumber(f[3]); r.t = unesc(f[4]); r.en = unesc(f[5]); if r.en == "" then r.en = nil end; from = 6 end
            for j = from, #f do if f[j] ~= "" then r.who[#r.who + 1] = unesc(f[j]) end end
            a.rows[#a.rows + 1] = r
        end
    end
    return a
end
-- 切成一条条插件消息（每条 ≤ RC.MAXB 字节；转义后全是 ASCII 之外的也只有名字里的中文，按 UTF-8 边界切）
function RC.Chunks(payload, id)
    local room = RC.MAXB - #("A\t" .. id .. "\t99\t99\t")
    local parts = {}
    local rest = payload
    while rest and rest ~= "" do
        local h, t = A.Cut(rest, room)
        parts[#parts + 1] = h
        rest = t
    end
    local out = {}
    for i, p in ipairs(parts) do out[i] = table.concat({ "A", id, tostring(i), tostring(#parts), p }, "\t") end
    return out
end

-- ---------- 收发 ----------
local function send(text)
    local CI = C_ChatInfo
    if CI and CI.SendAddonMessage and API.inRaid() then return (pcall(CI.SendAddonMessage, RC.PREFIX, text, "RAID")) end
    return false
end
RC.Send = send
function RC.Ver()
    local f = (C_AddOns and C_AddOns.GetAddOnMetadata) or GetAddOnMetadata
    local ok, v = pcall(f or error, "GearInsight_Forever", "Version")
    return ok and type(v) == "string" and v or "?"
end
-- 我装了（q = 1：请大家也回一声；2 = 自动的那种也请大家回一声）；自动的那种 30 秒内不重复
function RC.Hello(q)
    if q ~= 1 then
        if now() - (RC.helloAt or -99) < 30 then return end
        RC.helloAt = now()
    end
    send("H\t" .. RC.Ver() .. "\t" .. ((q == 1 or q == 2) and "1" or "0"))
end
-- 团里这个名字的人是不是团长 / 助理（名字 = 「名 姓」全名，可带「-服务器」）
function RC.IsOfficer(sender)
    local key = S.Key(R.Short(sender))
    for _, m in ipairs(S.Units()) do
        if m.key == key then
            local ok1, l = pcall(UnitIsGroupLeader, m.unit)
            local ok2, s = pcall(UnitIsGroupAssistant or error, m.unit)
            return ((ok1 and l) or (ok2 and s) or (m.rank or 0) >= 1) and true or false
        end
    end
    return false
end
local function peer(sender)
    local n = R.Short(sender)
    local k = S.Key(n)
    RC.peers[k] = RC.peers[k] or { n = n }
    return RC.peers[k]
end
-- 就位上报：收到了哪一份 + 我自己背包里指定药水的数量（设置里关了 = 只回执）
function RC.Report()
    local r = RC.recv
    local id = r and r.id or "-"
    local list = {}
    if M.DB().rep then
        local _, def = RC.Boss(r and r.boss or RC.CurBoss())
        for _, p in ipairs(def and def.pots or {}) do list[#list + 1] = p.k .. "=" .. RC.PotCount(def, p.k) end
    end
    send("R\t" .. id .. "\t" .. (#list > 0 and table.concat(list, ",") or "-"))
end
-- 收到一份完整的分配（已经确认是团长 / 助理发的）
function RC.OnAssign(a, sender, id)
    if RC.recv and RC.recv.id == id and RC.recv.boss == a.boss and RC.recv.from == R.Short(sender) then   -- 团长给刚进本的人补发的同一份：我已经有了，只回执
        after(0.3 + math.random() * 1.7, function() pcall(RC.Report) end)
        return
    end
    a.from, a.id, a.at = R.Short(sender), id, now()
    RC.recv = a
    RC.Boss(a.boss)
    if RC.IndexOf(a.boss) then M.DB().boss = a.boss end
    after(0.3 + math.random() * 1.7, function() pcall(RC.Report) end)
    if M.DB().card then
        local tasks, pots = RC.TasksFor(API.me(), a, false)
        if #tasks > 0 and RC.UI and RC.UI.TaskCard then pcall(RC.UI.TaskCard, a, tasks, pots) end
    end
    if RC.UI and RC.UI.Refresh then pcall(RC.UI.Refresh) end
end
local inbox = {}
RC.inbox = inbox
-- 有人刚进本喊了一声：我是团长 / 助理、半小时内同步过 → 用同一个编号把那一份再发一遍（已经有的人只回执不弹卡）；20 秒内只补一次
function RC.Resend()
    if not (RC.live and API.inRaid() and A.CanAssist()) then return false end
    local key = RC.lastSync or M.DB().boss
    local a = key and A.Saves(key)[1]
    if not (a and a.syncId and now() - (tonumber(a.syncAt) or 0) < 1800) then return false end
    if now() - (RC.resendAt or -99) < 20 then return false end
    RC.resendAt = now()
    local list = RC.Chunks(RC.Encode(a), a.syncId)
    for i, s in ipairs(list) do after((i - 1) * 0.2, function() send(s) end) end
    return true
end
function RC.OnMsg(text, sender)
    if type(text) ~= "string" or type(sender) ~= "string" or sender == "" then return end
    if S.Key(R.Short(sender)) == S.Key(API.me()) then return end
    local f = split(text, "\t")
    local t = f[1]
    if t == "H" then
        local p = peer(sender)
        p.ver = f[2] or "?"
        if f[3] == "1" then
            after(0.5 + math.random() * 2, function()
                if not RC.live then return end
                RC.helloAt = now(); send("H\t" .. RC.Ver() .. "\t0")
                if RC.recv then pcall(RC.Report) end
                if RC.Coord and RC.Coord.Announce then pcall(RC.Coord.Announce, true) end
                pcall(RC.Resend)
            end)
        end
    elseif t == "R" then
        local p = peer(sender)
        p.ver = p.ver or "?"
        p.got = f[2] ~= "-" and f[2] or nil
        p.pots = nil
        if f[3] and f[3] ~= "-" then
            p.pots = {}
            for k, v in f[3]:gmatch("([%a_]+)=(%d+)") do p.pots[k] = tonumber(v) end
        end
    elseif t == "A" then
        peer(sender).ver = peer(sender).ver or "?"
        if not RC.IsOfficer(sender) then RC.dropped = (RC.dropped or 0) + 1; return end   -- ⛔ 只认团长 / 助理
        local id, i, n = f[2], tonumber(f[3]), tonumber(f[4])
        if not (id and i and n and i >= 1 and i <= n and n <= 40) then return end
        local sk = S.Key(R.Short(sender))
        local box = inbox[sk]
        if not box or box.id ~= id or box.n ~= n then box = { id = id, n = n, parts = {} }; inbox[sk] = box end
        box.parts[i] = table.concat(f, "\t", 5)
        for j = 1, n do if not box.parts[j] then return end end
        inbox[sk] = nil
        local a = RC.Decode(table.concat(box.parts))
        if a then RC.OnAssign(a, sender, id) end
        return
    elseif t == "D" then        -- 自报：只记在发的人自己名下
        local p = peer(sender)
        p.ver = p.ver or "?"
        if RC.Coord and RC.Coord.OnCd then RC.Coord.OnCd(p, f) end
        return
    elseif t == "C" or t == "P" or t == "M" then
        peer(sender).ver = peer(sender).ver or "?"
        if not RC.IsOfficer(sender) then RC.dropped = (RC.dropped or 0) + 1; return end   -- ⛔ 只认团长 / 助理
        if t == "M" then
            peer(sender).mode = f[2] == "1" or nil
            if RC.Call and RC.Call.Update then pcall(RC.Call.Update) end
        elseif t == "C" then
            if RC.Call and RC.Call.OnMsg then RC.Call.OnMsg(f, sender) end
        elseif RC.Fight and RC.Fight.OnDrillMsg then
            RC.Fight.OnDrillMsg(f, sender)
        end
        return
    else
        return
    end
    if RC.UI and RC.UI.Refresh then pcall(RC.UI.Refresh) end
end

-- 现在用哪一份分配：团长 / 助理同步过来的（同一个首领）优先，没有就用我自己任务分配页里存的
function RC.Asg(key)
    key = key or RC.CurBoss()
    if RC.recv and RC.recv.boss == key then return RC.recv, "sync" end
    local s = key and (A.Pick and A.Pick(key) or A.Saves(key)[1])   -- 12-15 最近一场对不上当前团、存档里另一场对得上 → 用那一场（不删）
    return s, s and "local" or nil
end
-- 把我任务分配页里这个首领的分配同步给全团（只在点按钮时；要团长 / 助理）
function RC.Sync(key)
    key = key or RC.CurBoss()
    if not API.inRaid() then return false, "noraid" end
    if not A.CanAssist() then return false, "notlead" end
    local a = key and (A.Pick and A.Pick(key) or A.Saves(key)[1])   -- 12-15 同步的 = 战术卡上看到的那一份
    if not a then return false, "noasg" end
    if now() - (RC.syncAt or -99) < 3 then return false, "busy" end
    RC.syncAt = now()
    RC.seq = (RC.seq or 0) + 1
    local id = string.format("%x%x", now() % 65536, RC.seq % 16)
    local list = RC.Chunks(RC.Encode(a), id)
    for i, s in ipairs(list) do after((i - 1) * 0.2, function() send(s) end) end
    if RC.recv and RC.recv.boss == key then RC.recv = nil end
    a.syncId, a.syncAt = id, now()
    RC.lastSync = key
    for _, p in pairs(RC.peers) do p.got = nil end
    return true, #list
end

-- ---------- 就位检查 ----------
-- { { n, cls, me, gi = 装了, ver, got = 收到了这一份, pots = { k = 数量 } | nil, posts = "岗位…" } }
function RC.Ready(key)
    key = key or RC.CurBoss()
    local a = RC.Asg(key)
    local B, def = RC.Boss(key)
    local sid = a and (a.syncId or a.id)
    local out = {}
    for _, m in ipairs(API.inGroup() and S.Units() or {}) do
        local p = RC.peers[m.key]
        local x = { n = m.full, cls = m.cls, me = m.me, key = m.key }
        if m.me then
            x.gi, x.ver, x.got, x.pots = true, RC.Ver(), a ~= nil, RC.MyPots(def)
        elseif p then
            x.gi, x.ver, x.pots = true, p.ver, p.pots
            x.got = sid ~= nil and p.got == sid
        end
        local names = {}
        if a and B then
            for _, ro in ipairs(RC.Roles(m.full, a)) do
                local k = ro.key
                if k == "mt" then names[#names + 1] = L("主坦", "MT") elseif k == "ot" then names[#names + 1] = L("副坦", "OT")
                elseif k == "heal" then names[#names + 1] = L("治疗", "Heal")
                elseif k:sub(1, 5) == "disp:" then names[#names + 1] = L("驱散", "Dispel")
                elseif k:sub(1, 2) == "p:" then
                    for _, P in ipairs(B.posts or {}) do if P.k == k:sub(3) then names[#names + 1] = L(P.zh, P.en):gsub("（.*", "") .. "" end end
                end
            end
        end
        x.posts = table.concat(names, L("、", ", "))
        out[#out + 1] = x
    end
    return out, def
end

-- ---------- 给没装的人发任务（只在点按钮时；设置里默认关）----------
local Q, busy = {}, false
local function pump()
    local m = table.remove(Q, 1)
    if not m then busy = false; if RC.UI and RC.UI.Refresh then pcall(RC.UI.Refresh) end; return end
    if m[2] then API.whisper(m[2], m[1]) else pcall(SendChatMessage, m[1], "RAID") end
    after(RC.SAYGAP, pump)
end
function RC.Busy() return busy end
-- how = "whisper"（逐人密语）| "raid"（团队频道一人一行）。回 ok, 条数 | false, 原因
function RC.SayTasks(how, key)
    key = key or RC.CurBoss()
    if not M.DB().say then return false, "off" end
    if not API.inRaid() then return false, "noraid" end
    if how == "raid" and not A.CanAssist() then return false, "notlead" end
    if busy then return false, "busy" end
    local left = RC.SAYCD - (now() - (RC.sayAt or -999))
    if left > 0 then return false, "cd", left end
    local a = RC.Asg(key)
    if not (a and RC.Boss(key)) then return false, "noasg" end
    local boss = A.BossName(key, true)
    local list = {}
    for _, x in ipairs(RC.Ready(key)) do
        if not x.gi and #list < RC.SAYMAX then
            local tasks, pots = RC.TasksFor(x.n, a, true)
            if pots then tasks[#tasks + 1] = pots end
            if #tasks > 0 then
                -- 一条装不下就按任务拆成几条（不从句子中间断；单条任务自己超长才硬切）
                local cur = how == "raid" and (x.n .. C("：", ": ")) or string.format(C("%s 你的任务：", "%s - your job: "), boss)
                local tgt = how ~= "raid" and x.n or nil
                local function flush() if cur ~= "" and #list < RC.SAYMAX then list[#list + 1] = { cur, tgt } end; cur = "" end
                for i, s in ipairs(tasks) do
                    local piece = i .. ". " .. s
                    if cur ~= "" and #cur + 1 + #piece > RC.MAXB then flush() end
                    cur = cur == "" and piece or (cur .. (cur:sub(-1) == " " and "" or " ") .. piece)
                    while #cur > RC.MAXB do local h, t = A.Cut(cur, RC.MAXB); cur = h; flush(); cur = t or "" end
                end
                flush()
            end
        end
    end
    if #list == 0 then return false, "nothing" end
    RC.sayAt = now()
    Q, busy = list, true
    pump()
    return true, #list
end

-- ---------- 初始化（加载时）：⛔ 这里不注册任何事件，RC.Start 才注册 ----------
seed()
function RC.OnEvent(e, a1, a2, a3, a4, a5)
    if e == "CHAT_MSG_ADDON" then
        if a1 == RC.PREFIX then RC.OnMsg(a2, a4) end
        return
    end
    for _, x in pairs(RC.Parts()) do if x.OnEvent then pcall(x.OnEvent, e, a1, a2, a3, a4, a5) end end
end
do
    local CI = C_ChatInfo
    if CI and CI.RegisterAddonMessagePrefix then pcall(CI.RegisterAddonMessagePrefix, RC.PREFIX) end
    if CreateFrame then
        local fr = CreateFrame("Frame")
        fr:SetScript("OnEvent", function(_, e, a1, a2, a3, a4, a5)
            if not (RC.live and M.On()) then return end
            local ok, err = pcall(RC.OnEvent, e, a1, a2, a3, a4, a5)
            if not ok then RC.lastErr = err end
        end)
        RC.fr = fr
    end
end
