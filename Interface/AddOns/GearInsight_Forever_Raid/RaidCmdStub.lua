-- 无限「团本」页签：团长指挥 · 入口桩（12-11，HOLD）
-- 用户 12-11「团长指挥和协调」第 1 批（战前）：战术卡 / 我的任务卡 / 副本专属岗位 / 分配同步 / 就位检查 / 进本入口提示。
--   用户拍板「全部按需加载，一个副本一个模块」：
--     · 这里（_Raid 里）只有入口：「指挥」分段、设置开关、进团本副本时把引擎拉起来（引擎要在才收得到团长同步过来的分配）
--     · 引擎 GearInsight_Forever_RaidCmd（按需）：协议 / 任务卡 / 页面，不带任何副本数据
--     · 副本模块 GearInsight_Forever_RaidDeeps（按需）：只有数据和规则；进了那个副本或在「指挥」里选了它的首领才加载（引擎管）
--   ⛔ 不建逐帧刷新、不注册战斗日志事件；不打分不排名、不存不传队友的数据
-- 12-12 第 2 批（战斗中）：事件引擎 / 首领面板 / 个人提示 / 团长口令 / 演练，都在引擎里；这里只多了设置项和「出本关闭」。
--   用户拍板「进本或者点击加载，出本关闭加载」：这里是唯一一直留着的东西 —— 两个事件（进世界 / 换区）判断进出团本：
--     进团本副本 → 加载引擎（或把关着的引擎重新开起来）；出了团本副本 / 总开关关了 → RC.Leave：
--     引擎注销全部事件、停掉定时器、退订战斗日志、收起所有小窗、丢掉副本数据表（细节见 RaidCmd.lua 开头）。
local _, ns = ...; ns = _G.GearInsightForever or ns
local L = function(a, b) return ns.L(a, b) end
local R = ns.Raid
local API = R.API
local M = {}
R.CMD = M
M.ADDON = "GearInsight_Forever_RaidCmd"

-- on 总开关 · card 收到分配弹「我的任务卡」 · rep 就位上报（只报自己背包里指定药水的数量）
-- say 给没装的人发任务的按钮（对外发言，默认关）· tip 进本入口提示
-- 第 2 批：alert 个人提示 · snd 提示音 · panel 首领面板 · bars 通用倒计时条（nil = 自动：装了别的首领插件就不出）
--   strip 团长指挥条 · call 接收团长口令 · rw 口令同时发团队警告（对外发言，默认关）· drill 接受全团演练
--   另存：boss 选的首领 · tipAt 入口提示时间 · pos / barPos 面板和指挥条的位置。⛔ 存档里没有任何队友的数据
local DEF = { on = true, card = true, rep = true, say = false, tip = true, bosstip = true,
    alert = true, snd = true, panel = true, strip = false, call = true, rw = false, drill = true, lock = false,
    -- 12-12 第 3 批（协调）：指挥模式默认关（开了才有自动标记）；复盘发团队频道默认关
    mode = false, mark = true, rot = true, cdrep = true, slow = true, gap = true, late = true, recap = true, post = false }
function M.DB()
    local db = ns.db or {}
    db.raidCmd = type(db.raidCmd) == "table" and db.raidCmd or {}
    local d = db.raidCmd
    for k, v in pairs(DEF) do if d[k] == nil then d[k] = v end end
    if not db._raidStripOff then db._raidStripOff = true; d.strip = false end
    return d
end
function M.On() return M.DB().on and true or false end
-- 12-14 用户「可以移动」：指挥条位置按角色存（raidCmd.barPosC[名字-服务器]）；旧的 barPos（全账号）只当没存过的角色的初值
--   lock 锁定指挥条位置（设置里开关）；重置 = 删掉本角色这份，回默认位置（在屏幕上方报错黄字那一行的上面，不再压字）
function M.CharKey()
    local n = API.me() or "?"
    local ok, r = pcall(GetRealmName or error)
    return n .. "-" .. ((ok and type(r) == "string") and r or "")
end
function M.BarPos()
    local d = M.DB()
    local t = type(d.barPosC) == "table" and d.barPosC[M.CharKey()]
    if type(t) == "table" and t[1] then return t end
    return type(d.barPos) == "table" and d.barPos[1] and d.barPos or nil
end
function M.SetBarPos(p)
    local d = M.DB()
    d.barPosC = type(d.barPosC) == "table" and d.barPosC or {}
    d.barPosC[M.CharKey()] = p
    if p == nil then d.barPos = nil end
end
function M.ResetBarPos()
    M.SetBarPos(nil)
    local K = type(ns.RaidCmd) == "table" and ns.RaidCmd.Call
    if K and K.Place then pcall(K.Place) end
end
function M.Has(name)
    local ok, _, _, _, _, why = pcall((C_AddOns and C_AddOns.GetAddOnInfo) or GetAddOnInfo or error, name or M.ADDON)
    return ok and why ~= "MISSING"
end
-- 加载引擎（只试一次）：回 ns.RaidCmd 或 nil
function M.Load()
    if ns.RaidCmd == nil then
        ns.RaidCmd = false
        if M.Has() then pcall((C_AddOns and C_AddOns.LoadAddOn) or LoadAddOn, M.ADDON) end
    end
    return type(ns.RaidCmd) == "table" and ns.RaidCmd or nil
end
-- 装了别的首领计时插件（它们自己有倒计时条）：通用倒计时条默认让给它们；设置里手动改过就听设置的
M.OTHERS = { "DBM-Core", "BigWigs" }
function M.OtherBars()
    local f = (C_AddOns and C_AddOns.IsAddOnLoaded) or IsAddOnLoaded
    for _, n in ipairs(M.OTHERS) do
        local ok, v = pcall(f or error, n)
        if ok and v then return true end
    end
    return false
end
function M.BarsOn()
    local v = M.DB().bars
    if v == nil then return not M.OtherBars() end
    return v and true or false
end
-- 进世界 / 换区：在团本副本里 + 总开关开着 → 加载引擎，让它认副本（加载副本模块 / 入口提示 / 报一声「我装了」）
--   不在团本副本里 / 总开关关了 → 引擎要是加载过，让它关（RC.Leave；指挥页还开着 / 演练中它自己会等）
function M.Zone()
    if not (M.On() and GetInstanceInfo and select(2, GetInstanceInfo()) == "raid") then
        local RC = type(ns.RaidCmd) == "table" and ns.RaidCmd
        if RC and RC.Leave then pcall(RC.Leave, not M.On()) end
        return
    end
    local RC = M.Load()
    if RC and RC.Zone then pcall(RC.Zone) end
end
function M.Init()
    M.DB()
    if M.fr or not CreateFrame then return end
    M.fr = CreateFrame("Frame")
    API.regEvents(M.fr, { "PLAYER_ENTERING_WORLD", "ZONE_CHANGED_NEW_AREA" })
    M.fr:SetScript("OnEvent", function() pcall(M.Zone) end)
    pcall(M.Zone)
end

-- 「指挥」分段：点开才加载引擎，页面在引擎里（RaidCmdUI.lua）；引擎没装 = 一行说明
local miss
M.UI = {}
function M.UI.Show(host)
    local RC = M.Load()
    if RC and RC.UI and RC.UI.Show then
        if miss then miss:Hide() end
        local ok, err = pcall(RC.UI.Show, host)
        if not ok then RC.lastErr = err; R.Print("|cffff6060" .. L("指挥页出错：", "Command page error: ") .. tostring(err) .. "|r") end
        return
    end
    if not miss then
        miss = host:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
        miss:SetPoint("TOPLEFT", 4, -8); miss:SetWidth(640); miss:SetJustifyH("LEFT")
    end
    miss:SetText(L("|cffff6060没找到「团长指挥」模块（GearInsight_Forever_RaidCmd 文件夹）。重新安装插件后再试。|r", "|cffff6060Raid command module (GearInsight_Forever_RaidCmd) is missing. Reinstall the addon.|r"))
    miss:Show()
end
function M.UI.Hide()
    if miss then miss:Hide() end
    local RC = type(ns.RaidCmd) == "table" and ns.RaidCmd
    if RC and RC.UI and RC.UI.Hide then pcall(RC.UI.Hide) end
end

-- ---------- 设置（追加进「团本」组；_Raid 加载后出现）----------
local OPTS = {
    { id = "raid.cmd", k = "on", cn = "团长指挥（团本页签「指挥」：首领战术卡 / 我的任务卡 / 就位检查；进团本副本时加载，接收团长同步过来的分配）", en = "Raid command (Raids tab: boss tactics / my tasks / ready check; loads inside raid instances)", kw = "指挥 团长 战术 任务卡 就位 command" },
    { id = "raid.cmdcard", k = "card", ind = 18, cn = "团长指挥：收到团长 / 助理同步的分配时弹出「我的任务卡」", en = "Command: pop up \"My tasks\" when the leader syncs assignments", kw = "指挥 任务卡 弹出 同步" },
    { id = "raid.cmdrep", k = "rep", ind = 18, cn = "团长指挥：就位上报（只把我自己背包里指定药水的数量报给团队；关了 = 只回「已收到」）", en = "Command: ready report (only my own count of the listed potions; off = receipt only)", kw = "指挥 就位 上报 药水 背包" },
    { id = "raid.cmdsay", k = "say", ind = 18, cn = "团长指挥：「把任务发给没装插件的人」按钮（密语 / 团队频道，只在你点时发）", en = "Command: \"Send tasks to players without the addon\" buttons (only when clicked)", kw = "指挥 密语 团队频道 发任务 发言" },
    { id = "raid.cmdtip", k = "tip", ind = 18, cn = "团长指挥：进本入口提示（进深穴弹一次：两个入口先遇到哪个首领）", en = "Command: entrance tip when entering a raid (once)", kw = "指挥 入口 提示 深穴 进本" },
    { id = "raid.cmdalert", k = "alert", ind = 18, cn = "团长指挥：打首领时的个人提示（屏幕大字，只出和我的岗位有关的）", en = "Command: personal alerts during boss fights (only what concerns my role)", kw = "指挥 提示 大字 战斗 首领 岗位" },
    { id = "raid.cmdsnd", k = "snd", ind = 36, cn = "个人提示带提示音", en = "Play a sound with big alerts", kw = "指挥 提示音 声音 音效" },
    { id = "raid.cmdpanel", k = "panel", ind = 18, cn = "团长指挥：首领面板（打首领时的小窗：血量 / 战斗时间 / 层数 / 狂暴，可拖动）", en = "Command: boss panel (HP / fight time / stacks / berserk; draggable)", kw = "指挥 首领 面板 血量 层数 狂暴" },
    { id = "raid.cmdbars", k = "bars", ind = 36, cn = "首领面板里显示通用技能倒计时条（装了 DBM / BigWigs 时默认不显示）", en = "Show generic ability timers on the panel (off by default when DBM / BigWigs is loaded)", kw = "指挥 倒计时 计时条 DBM BigWigs 技能" },
    { id = "raid.cmdstrip", k = "strip", ind = 18, cn = "团长指挥：团长指挥条（团长 / 助理在团本里才有：集合 / 分散 / 开爆发 / 停手 / 喝药 + 首领专属口令；只发给装了的人）", en = "Command: leader's call strip (leader / assistant only; calls go to addon users)", kw = "指挥 指挥条 口令 集合 分散 爆发 停手 喝药" },
    { id = "raid.cmdstriplock", k = "lock", ind = 36, cn = "锁定指挥条位置（不锁时：按住 Shift 拖条，或拖条最左边的小把手）", en = "Lock the call strip (unlocked: Shift-drag it, or drag the grip on its left)", kw = "指挥条 锁定 移动 拖动 位置", reset = true },
    { id = "raid.cmdcall", k = "call", ind = 18, cn = "团长指挥：接收团长 / 助理的口令（屏幕大字）", en = "Command: show calls from the leader / assistants", kw = "指挥 口令 接收 大字" },
    { id = "raid.cmdrw", k = "rw", ind = 18, cn = "团长指挥：我发口令时同时发一条团队警告 / 团队频道（给没装的人看）", en = "Command: also post my calls as a raid warning / raid chat", kw = "指挥 口令 团队警告 团队频道 发言" },
    { id = "raid.cmddrill", k = "drill", ind = 18, cn = "团长指挥：全团演练（接受团长发起的演练；团长 / 助理的指挥页里出现「全团演练」按钮）", en = "Command: raid-wide drills (accept the leader's drills; shows the Raid drill button)", kw = "指挥 演练 全团 时间轴" },
    { id = "raid.cmdmode", k = "mode", ind = 18, cn = "团长指挥：指挥模式（团长 / 助理开；开了才由一位执行者自动打标记，指挥条上也能开关）", en = "Command: command mode (leader / assistant; enables auto marking by a single marker)", kw = "指挥 模式 标记 执行者 团长" },
    { id = "raid.cmdmark", k = "mark", ind = 36, cn = "指挥模式下自动标记（坦克 / 图腾 / 被水泡困住的人；打完清掉自己打的）", en = "Auto marking in command mode (tanks / totems / trapped players; cleared after the fight)", kw = "指挥 自动 标记 图腾 水泡 坦克 骷髅" },
    { id = "raid.cmdrot", k = "rot", ind = 18, cn = "团长指挥：减伤轮转（轮到我时提前出大字；首领面板显示「下一次：某某」）", en = "Command: cooldown rotation (alert when it is my turn; panel shows who is next)", kw = "指挥 减伤 轮转 恐惧穿刺 坦克" },
    { id = "raid.cmdcd", k = "cdrep", ind = 36, cn = "我在减伤轮转岗位里时，把自己的减伤「可用 / 冷却中」报给团队（只在打首领时，打完就丢）", en = "When I am in a cooldown rotation, report my cooldown ready / not ready to the raid (boss fights only)", kw = "指挥 减伤 自报 冷却 上报" },
    { id = "raid.cmdslow", k = "slow", ind = 18, cn = "团长指挥：减速监控（要减速的目标超过 2 秒没被减速 → 提示减速小组 + 面板红字）", en = "Command: slow watch (alert the slow team when the target is not slowed for 2s)", kw = "指挥 减速 监控 小蜘蛛 凝视" },
    { id = "raid.cmdgap", k = "gap", ind = 18, cn = "团长指挥：两个首领血量差提示（差 5% 以上提示「多打哪只」）", en = "Command: HP gap hint for twin bosses (which one to focus)", kw = "指挥 血量差 双蜘蛛 多打" },
    { id = "raid.cmdlate", k = "late", ind = 18, cn = "团长指挥：狂暴进度提示（预计超时时提示团长 / 助理，每场最多 2 次）", en = "Command: berserk pace hint for the leader (max twice per pull)", kw = "指挥 狂暴 进度 超时 爆发" },
    { id = "raid.cmdrecap", k = "recap", ind = 18, cn = "团长指挥：打完弹机制复盘卡（取消勾选 = 永久关闭；只讲机制、不出现任何人的名字；只留最近一场，出本就清）", en = "Command: mechanics recap card after each pull (uncheck to disable permanently; no player names)", kw = "指挥 复盘 赛后 战后 机制 打完 卡 永久关闭 弹窗 recap" },
    { id = "raid.cmdpost", k = "post", ind = 36, cn = "复盘卡上显示「发到团队频道」按钮（团长 / 助理；只在你点时发，最多 4 行）", en = "Show \"Post to raid chat\" on the recap card (leader / assistant; only when clicked)", kw = "指挥 复盘 团队频道 发送" },
    { id = "raid.cmdbosstip", k = "bosstip", ind = 18, cn = "团长指挥：打首领时弹出开荒经验卡（如深穴尾王·索尼娅；可拖动，打完自动收起）", en = "Command: pop up boss tips card on pull (e.g. Barrow Deeps Sonya; draggable, auto-hides)", kw = "指挥 攻略 经验 弹窗 索尼娅 深穴 尾王 首领", tipPreview = true },
}
M.OPTS = OPTS
function M.AppendSettings()
    local g = ns.SettingsGroup and ns.SettingsGroup("raid")
    if not (g and g.items) or g.cmdOpts then return end
    g.cmdOpts = true
    local items = ns._SettingsItems
    for _, o in ipairs(OPTS) do
        local it = { type = "check", id = o.id, indent = o.ind, keys = o.kw, text = function() return L(o.cn, o.en) end,
            get = function() if o.k == "bars" then return M.BarsOn() end return M.DB()[o.k] and true or false end,
            set = function(v) M.DB()[o.k] = v and true or false; pcall(R.OnSetting, o.id) end }
        it.group = g; g.items[#g.items + 1] = it
        if items then items[it.id] = it end
        if o.reset then     -- 12-14「重置位置」按钮跟在锁定开关下面
            local b = { type = "button", id = "raid.cmdstripreset", indent = 36, w = 110, group = g,
                text = function() return L("重置位置", "Reset position") end, click = function() M.ResetBarPos() end }
            g.items[#g.items + 1] = b
            if items then items[b.id] = b end
        end
        if o.tipPreview then
            local b = { type = "button", id = "raid.cmdbosstipprev", indent = 36, w = 240, group = g, keys = "索尼娅 深穴 尾王 攻略 预览 弹窗",
                text = function() return L("预览：深穴尾王·索尼娅开荒经验卡", "Preview: Barrow Deeps Sonya tips") end,
                click = function() local RC = M.Load(); if RC and RC.ShowBossTip then RC.ShowBossTip("deeps_sonya", "deeps", true) end end }
            g.items[#g.items + 1] = b
            if items then items[b.id] = b end
        end
    end
end
