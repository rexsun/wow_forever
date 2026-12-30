-- 12-16 用户「敌方框体和扛旗提示做进GI的PvP模块」「烧塔模块呢」「调研并集合所有实用的奥特兰克山谷的提醒能力进入PVP战场模块」：
--   战场助手 _PvPBG（敌方框体 / 扛旗提示 / 据点·烧塔计时）+ 奥山专属 _PvPAV 的开关 + 进战场触发（HOLD，和两个子插件一起解除；HOLD = 这个文件不进包 = 什么都不做）
--   ⛔ 只在战场里加载：进 pvp 实例（IsInInstance 第二个返回 = "pvp"）且至少一项开着才 LoadAddOn；出战场 = 收起框体、注销事件、丢掉名单（子插件已加载的代码留着，下次进战场直接用）
--   ⛔ 登录内存不涨：登录时只登记设置项 + 一个事件框（PLAYER_ENTERING_WORLD / ZONE_CHANGED_NEW_AREA），不在战场什么都不加载
--   ⛔ 不自动发言：所有提醒只在本地显示（屏幕中央 / 聊天框本地一行），音效默认关
--   存档 ns.db.pvpbg（新键，nil = 用下面的默认值；没有老存档要迁）
--   ⛔ 排在 LockoutHook.lua 后面（信标最后一个文件）
local _, ns = ...; ns = _G.GearInsightForever or ns
do local GAI = (C_AddOns and C_AddOns.GetAddOnInfo) or GetAddOnInfo
    if GAI then local ok, _, _, _, _, why = pcall(GAI, "GearInsight_Forever_PvPBG"); if ok and why == "MISSING" then return end end end
local function L(cn, en) return ns.L and ns.L(cn, en) or cn end
-- 默认值：实用的默认开，吵的（音效 / 到时中央提示 / 自动释放）与易挡屏的（40人敌方框体）默认关
local DEF = { on = true, enemy = false, enemyNear = true, enemyTgt = true, flag = true, flagCenter = true, flagSound = false,
    timer = true, timerAll = true, timerHot = false, timerWarn = false, timerSound = false,
    callout = true, eventLog = true, resTimer = true, autoRelease = false, safeQueue = true, queueSound = true, abPredict = true, stats = true, statsCard = true,
    av = true, avMap = true, avInsignia = true, avTurnIn = true, avReinf = true, avBoss = true, avCaptain = true, avSummon = true, avItems = true, avMine = true, avAir = true, avStart = true, avSound = false,
    lock = false }
ns.PvPBGDefaults = DEF
local function opt() if not ns.db then return {} end; ns.db.pvpbg = ns.db.pvpbg or {}; return ns.db.pvpbg end
local function get(k) local t = ns.db and ns.db.pvpbg; local v = t and t[k]; if v == nil then return DEF[k] end; return v end
ns.PvPBGGet = get
local function inBG()
    local ok, a, t = pcall(IsInInstance)
    return ok and a and t == "pvp" or false
end
ns.PvPBGInBG = inBG
local function anyOn() return get("on") and (get("enemy") or get("flag") or get("timer") or get("av") or get("callout") or get("resTimer") or get("stats")) end
local function load()
    if ns.PvPBG == nil then ns.PvPBG = false; pcall((C_AddOns and C_AddOns.LoadAddOn) or LoadAddOn, "GearInsight_Forever_PvPBG") end
    return ns.PvPBG
end
ns.PvPBGLoad = load
local function check()
    if inBG() and anyOn() then
        local M = load()
        if M then M.Enter() end
    elseif ns.PvPBG then
        ns.PvPBG.Leave()
    end
end
local function changed()
    if ns.PvPBG then ns.PvPBG.Changed() else check() end
end
if ns.RegisterSettings then
    local KEYS = "战场 PvP pvp 敌方 敌人 框体 扛旗 夺旗 旗帜 战歌 阿拉希 奥特兰克 奥山 据点 烧塔 碉堡 墓地 计时 battleground enemy flag carrier wsg ab av tower graveyard timer"
    local function c(k, cn, en, indent, keys)
        return { type = "check", id = "pvpbg." .. k, indent = indent, keys = KEYS .. " " .. (keys or ""), text = function() return L(cn, en) end,
            get = function() return get(k) and true or false end,
            set = function(v) opt()[k] = (v and true or false); changed() end }
    end
    local SC = { 0.8, 1, 1.2, 1.4 }
    ns.RegisterSettings({ key = "pvpbg", order = 47.85, data = "general",
        title = function() return L("PvP · 战场（敌方框体 · 扛旗提示 · 据点 / 烧塔计时 · 奥特兰克山谷）", "PvP · Battlegrounds (enemy frames / flag carriers / base timers / Alterac Valley)") end,
        short = function() return L("战场", "Battlegrounds") end,
        items = {
            c("on", "启用战场助手总开关（关掉后隐藏全部战场面板；也可点据点标题栏「X」或输 /gipvp off 秒关）", "Enable Battleground Assistant (uncheck to hide all BG frames; or click X / /gipvp off)", nil, "总开关 关闭 隐藏"),
            c("enemy", "敌方框体（默认关）：战场里列出敌方玩家（名字职业色、血量、治疗标记、左键选中、右键焦点）", "Enemy frames (off by default): class color, healer '+', left target / right focus", nil, "目标 焦点 血量 治疗"),
            c("enemyNear", "敌方框体只看附近/活跃敌人（最多 15 人，避免奥山 40 人挡屏）", "Only show nearby / active enemies (up to 15)", 18, "附近 活跃 紧凑"),
            c("enemyTgt", "敌方框体里显示我方有几个人正选着他（团队目标）", "Show how many of my team are targeting each enemy", 18, "团队目标 集火"),
            c("flag", "扛旗提示：我方旗 / 敌方旗在谁手上 + 持旗时间，点一下选中持旗人", "Flag carriers: who holds each flag and for how long; click to target", nil, "持旗 拔旗 夺旗"),
            c("flagCenter", "旗子被拔起 / 掉落 / 夺回 / 夺旗成功时屏幕中央短提示（只在本地显示）", "Short center-screen notice on flag events (local only)", 18, "中央 提示"),
            c("flagSound", "旗子事件音效（默认关）", "Sound on flag events (off by default)", 18, "音效 声音"),
            c("timer", "据点 / 烧塔计时：奥山塔楼碉堡墓地被点、阿拉希据点被占的倒计时（谁在点、剩几秒，联盟蓝 / 部落红，快完成时间前加「!」）", "Base / tower timers: Alterac towers & graveyards, Arathi bases (who is capping, seconds left; Alliance blue / Horde red)", nil, "倒计时 占领 摧毁"),
            c("timerAll", "常驻显示全部据点的当前归属（奥山：墓地 / 联盟塔 / 部落塔 / 矿洞；阿拉希 5 个据点），读地图图标，中途进场也是全的；分组标题左键折叠", "Always list every base with its owner (AV graveyards / towers / mines, AB bases) from the map icons; click a group title to fold", 18, "全部 归属 墓地 碉堡 哨塔 矿洞 折叠"),
            c("timerHot", "只显示争夺中的据点（行太多挡视野时开）", "Only show contested bases (if the list is too long)", 18, "争夺 只显示"),
            c("timerWarn", "快完成（剩 10 秒）时屏幕中央提示（默认关）", "Center-screen notice 10 s before a capture completes (off by default)", 18, "提醒 中央"),
            c("timerSound", "据点计时提醒音效（默认关）", "Sound for base timer notices (off by default)", 18, "音效 声音"),
            c("callout", "一键报点微条（纯手动点击发战场频道，绝不自动发言、不带插件名）", "Manual callout bar (click to post in BG chat, never auto)", nil, "报点 呼救 支援"),
            c("eventLog", "最近战况事件视图（按时间倒序列出突袭 / 摧毁 / 占领 / 矿洞 / 将军等最近事件，点击可快捷复制报点）", "Recent BG events timeline (assaults / destroys / captures / mines / generals; click to copy)", nil, "事件 战况 日志 历史 时间线"),
            c("resTimer", "墓地 30 秒复活波倒计时 + 墓地争夺预警", "30 s graveyard resurrection wave timer", nil, "复活 墓地 灵魂"),
            c("autoRelease", "战场死亡智能自动释放灵魂（默认关；有灵魂石/复生自动跳过）", "Auto-release spirit in BGs (off by default; skips with soulstone/ankh)", 18, "自动 释放 灵魂"),
            c("safeQueue", "排场防误点守护条（进场剩余秒数 + 提示音）", "Queue ready countdown bar (SafeQueue style)", nil, "排队 进场 倒计时"),
            c("queueSound", "排进战场提示音", "Sound when BG queue pops", 18, "排队 音效"),
            c("abPredict", "阿拉希盆地资源胜负预测与翻盘所需点数", "Arathi Basin win ETA & bases needed", nil, "阿拉希 预测 胜负"),
            c("stats", "荣誉 / 声望效率统计（战场面板显示今日胜率与每小时荣誉）", "Honor / rep efficiency stats in BG panel", nil, "荣誉 声望 效率 统计 复盘 赛后 战后 总结"),
            c("statsCard", "战后总结卡：战场结束时自动弹出本场与今日战绩总结（取消勾选 = 永久关闭）", "Post-match summary card: auto-show after each BG (uncheck to disable permanently)", 18, "复盘 赛后 战后 总结 弹窗 永久关闭 recap"),
            { type = "head", id = "pvpbg.avHead", text = function() return L("奥特兰克山谷（只在奥山加载）", "Alterac Valley (loaded only in AV)") end },
            c("av", "奥山提醒总开关", "Alterac Valley alerts", nil, "奥山 奥特兰克"),
            c("avMap", "奥山纵版战术拓扑图（17 据点状态 + 40 人我方兵力分布；左键报点 / 右键地图导航）", "AV tactical map (17 nodes + ally counts; left callout / right pin)", 18, "地图 拓扑 兵力 分布"),
            c("avInsignia", "奥山徽记一键回城按钮（将军 / 基地遇袭红框脉冲；左键传送回城，Shift+拖动移动）", "AV Insignia one-click recall button (red pulse on base/general attack; Shift+drag to move)", 18, "徽记 回城 传送 回防"),
            c("avTurnIn", "奥山自动交物资（护甲/水晶/血/勋章/毛皮；按住 Shift 跳过）+ 解析召唤进度", "Auto turn-in AV items (hold Shift to skip) + summon progress", 18, "自动交 护甲 水晶 血 召唤"),
            c("avReinf", "增援数（两边剩多少）+ 按掉速预测谁先归零（经典奥山没有增援；《无限》界面上有才显示）", "Reinforcements + projected winner (only if the client shows them; classic AV has none)", 18, "增援 援军 剩余"),
            c("avBoss", "将军被攻击 / 阵亡提醒 + 看到时的血量（范达尔·雷矛 / 德雷克塔尔）", "General under attack / killed + health when seen (Vanndar / Drek'Thar)", 18, "首领 范达尔 德雷克塔尔 将军 血量"),
            c("avCaptain", "队长阵亡提醒（巴琳达 / 加尔范）", "Captain killed (Balinda / Galvangar)", 18, "队长 巴琳达 加尔范 加尔文"),
            c("avSummon", "伊弗斯 / 冰雪之王洛克霍拉被召唤提醒 + 我背包里的召唤材料（风暴水晶 / 联盟士兵的血）", "Ivus / Lokholar summoned + my summon items", 18, "伊弗斯 伊沃斯 洛克霍拉 召唤 水晶 血"),
            c("avItems", "背包里的奥山任务物品（护甲碎片 / 勋章 / 食物 / 矿洞补给 / 毛皮）计数，攒够一次上交的量提醒（本地一行）", "Count AV quest items in my bags and remind when a turn-in is ready (local)", 18, "任务物品 上交 护甲碎片 勋章 食物 补给 毛皮"),
            c("avMine", "矿洞（深铁 / 冷齿）易主提醒", "Mine captured notices (Irondeep / Coldtooth)", 18, "矿洞 矿"),
            c("avAir", "空军指挥官 / 空袭提醒", "Wing commander / air strike notices", 18, "空军 空袭 指挥官"),
            c("avStart", "开局倒计时（所有战场：战斗还有几秒开始）", "Battle start countdown (all battlegrounds)", 18, "开局 倒计时 开始"),
            c("avSound", "奥山提醒音效（默认关）", "Sound for AV alerts (off by default)", 18, "音效 声音"),
            { type = "label", id = "pvpbg.scaleLabel", w = 80, text = function() return L("框体大小：", "Scale:") end },
            { type = "check", radio = true, inline = true, id = "pvpbg.sc1", minW = 40, gap = 8, keys = KEYS, text = "80%", get = function() return (get("scale") or 1) == SC[1] end, set = function() opt().scale = SC[1]; changed() end },
            { type = "check", radio = true, inline = true, id = "pvpbg.sc2", minW = 40, gap = 8, keys = KEYS, text = "100%", get = function() return (get("scale") or 1) == SC[2] end, set = function() opt().scale = nil; changed() end },
            { type = "check", radio = true, inline = true, id = "pvpbg.sc3", minW = 40, gap = 8, keys = KEYS, text = "120%", get = function() return (get("scale") or 1) == SC[3] end, set = function() opt().scale = SC[3]; changed() end },
            { type = "check", radio = true, inline = true, id = "pvpbg.sc4", minW = 40, gap = 8, keys = KEYS, text = "140%", get = function() return (get("scale") or 1) == SC[4] end, set = function() opt().scale = SC[4]; changed() end },
            { type = "label", id = "pvpbg.tscaleLabel", w = 110, text = function() return L("据点列表大小：", "Base list scale:") end },
            { type = "check", radio = true, inline = true, id = "pvpbg.ts1", minW = 40, gap = 8, keys = KEYS, text = "70%", get = function() return (get("tscale") or 1) == 0.7 end, set = function() opt().tscale = 0.7; changed() end },
            { type = "check", radio = true, inline = true, id = "pvpbg.ts2", minW = 40, gap = 8, keys = KEYS, text = "85%", get = function() return (get("tscale") or 1) == 0.85 end, set = function() opt().tscale = 0.85; changed() end },
            { type = "check", radio = true, inline = true, id = "pvpbg.ts3", minW = 40, gap = 8, keys = KEYS, text = "100%", get = function() return (get("tscale") or 1) == 1 end, set = function() opt().tscale = nil; changed() end },
            c("lock", "锁定框体位置（不锁时拖标题移动；战斗中不能挪）", "Lock frame positions (unlocked: drag the title; not in combat)", nil, "锁定 移动 拖动"),
            { type = "button", id = "pvpbg.reset", w = 120, keys = KEYS, text = function() return L("重置位置", "Reset positions") end,
              click = function() opt().pos = nil; if ns.PvPBG then ns.PvPBG.Changed() end end },
            { type = "button", id = "pvpbg.preview", inline = true, w = 200, keys = KEYS, text = function() return L("预览 / 摆位置（20 秒）", "Preview / place (20 s)") end,
              click = function() local M = load(); if M then M.Preview() end end },
            { type = "note", id = "pvpbg.note", text = function() return L("只在战场里加载和显示，不往任何频道发言。战斗中暴雪不让插件改点击按钮：新来的敌人、换了的持旗人要脱战后才能点选（框体里会标出来）。框体标题右键 = 打开这里。/gipvp 预览，/gipvp poi 打印地图据点图标（校准用）",
                "Loads and shows only in battlegrounds; never posts to chat. Right-click a frame title to open these settings. In combat the game locks click buttons: new enemies / a new flag carrier become clickable after combat. /gipvp previews") end },
        } })
end
SLASH_GIFVPVPBG1 = "/gipvp"
SlashCmdList["GIFVPVPBG"] = function(msg)
    local M = load()
    if not M then if ns.Print then ns.Print(L("没找到战场助手子插件 GearInsight_Forever_PvPBG（插件列表里要勾上，新装的要完全重启游戏）", "GearInsight_Forever_PvPBG is missing or disabled")) end; return end
    M.Slash(tostring(msg or ""))
end
local f = CreateFrame("Frame")
f:RegisterEvent("PLAYER_ENTERING_WORLD")
f:RegisterEvent("ZONE_CHANGED_NEW_AREA")
f:RegisterEvent("UPDATE_BATTLEFIELD_STATUS")
f:SetScript("OnEvent", function(_, ev)
    if not ns.db then return end
    if ev == "UPDATE_BATTLEFIELD_STATUS" then
        if get("safeQueue") and GetBattlefieldStatus then
            for i = 1, 3 do
                local ok, st = pcall(GetBattlefieldStatus, i)
                if ok and st == "confirm" then local M = load(); if M and M.Util then pcall(M.Util.CheckQueue) end; return end
            end
        end
        if ns.PvPBG and ns.PvPBG.Util then pcall(ns.PvPBG.Util.CheckQueue) end
        return
    end
    pcall(check)
end)
