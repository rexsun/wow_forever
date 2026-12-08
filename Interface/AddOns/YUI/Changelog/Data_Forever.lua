-- Generated from Docs/Products/YUI/CHANGELOG.md; do not edit. Latest 10 versions per client.
local CL = _G.YUI.Changelog
CL:Register("suite", {
-- YUI-Notes-Record: v374|forever|0d322577de86d779653e6827e5b00b64c7eca02fd8da819916c49c8d0f7d5b81
    {
        version = "v374",
        date = "2026-12-08",
        clients = { "Forever" },
        content = {
            zhCN = {
                "「寻求组队+」支持举报、隐藏招募，搜索显示倒计时，重开可接续。",
                "装备提示新增分解估值和材料预测，分解助手可按装等筛选。",
                "购物助手追踪配方材料，购买页可预填缺口数量。",
                "地图新增跨区通道、上坡路线和天裔传送门。",
                "自定义技能冷却默认跟随最高已学等级，也可固定等级。",
                "进出战提示接入 YUI 声音选择器，可分别选音和试听。",
                "修复副本内点击 Polestar 任务路线标签无法恢复窗口的问题。",
            },
            enUS = {
                "Group Finder+ adds listing reports, hiding, search countdowns, and search resumption on reopen.",
                "Added disenchant value and material estimates, plus item-level filters in the assistant.",
                "Track recipe materials and prefill missing quantities on the purchase page.",
                "Added map markers for crossings, uphill routes, and the Skyborne portal.",
                "Custom spell cooldowns follow the highest learned rank by default, with an option to lock the rank.",
                "Pick and preview separate sounds for entering and leaving combat.",
                "Fixed the Polestar route tab failing to reopen the guide inside instances.",
            },
        },
    },
-- YUI-Notes-Record: v373|forever|de8938fa22f0785a7fcdb4e56d878fea472daf920271cf5e4546b5251f29497a
    {
        version = "v373",
        date = "2026-12-06",
        clients = { "Forever" },
        content = {
            zhCN = {
                "「寻求组队+」可按名称查找活动并多选，推荐副本与筛选同步。",
                "小地图新增「寻求组队+」入口。",
                "信息条新增「爆本统计」，显示五人副本的预计剩余次数。",
                "新增双倍经验用完提醒。",
                "优化任务完成提示、限时倒计时和悬停任务道具后的滚动恢复。",
                "任务物品清理显示声望交付和军需官兑换用途，专业物品提示显示库存。",
                "补齐四处飞行点及航线，小地图声望条显示当前值和目标值。",
                "修复部分任务道具到达指定地点后仍未出现在动作条的问题。",
            },
            enUS = {
                "Group Finder+ lets you find and select multiple activities by name, with dungeon recommendations synced to your filters.",
                "Added a minimap button for Group Finder+.",
                "Added Dungeon Lockout to the info bar to show estimated remaining entries for five-player dungeons.",
                "Added a notification when rested XP runs out.",
                "Improved quest completion notices, timers, and hover scroll restoration.",
                "Quest cleanup shows reputation turn-ins and vendor uses, and profession tooltips show stock.",
                "Added four flight points and routes, and reputation bars now show current and target values.",
                "Fixed quest items missing from the action bar in some areas.",
            },
        },
    },
-- YUI-Notes-Record: v372|forever|704f6b640d973598e6cdd60d0f9518197f93a8421f39c0d3c314486175efdef0
    {
        version = "v372",
        date = "2026-12-04",
        clients = { "Forever" },
        content = {
            zhCN = {
                "新增「寻求组队+」测试版，支持筛选队伍与玩家、发布招募。",
                "任务追踪新增极简模式和平滑滚动，修正跨区和副本任务归组。",
                "右键可共享任务、启动 Polestar 指南。战斗中可用外侧栏已绑定的普通任务道具。",
                "背包新增任务物品清理，修正物品次数与分类，板条箱选材时显示实际堆叠。",
                "掉落历史按副本场次分组，结算名单和点数更清晰。",
                "优化物品候选和饰品提示，修复复活后消耗品条不显示。",
                "聊天条可右键加入或退出综合、交易频道。",
                "点击传送菜单外即可关闭，达拉然传送仅在学会后显示。",
            },
            enUS = {
                "Added the Group Finder+ beta with filters for groups and players, and tools to post listings.",
                "Added Minimal mode and smooth scrolling to the quest tracker. Fixed cross-zone and dungeon quest grouping.",
                "Right-click to share quests or start Polestar guides. Regular quest items already bound to the side bar remain usable in combat.",
                "Added Quest Item Cleanup, fixed item charges and categories, and showed actual stacks when filling crates.",
                "Loot history now groups drops by instance run, with clearer names and rolls.",
                "Improved item flyouts and trinket tooltips. Fixed the consumables bar after resurrection.",
                "Right-click General or Trade on the Chat Bar to join or leave.",
                "Click outside to close the teleport menu. Dalaran appears once learned.",
            },
        },
    },
-- YUI-Notes-Record: v371|forever|27387cc54115f78614dd80ba2cbadbe65f73b0f7ea6e384214be5885a1644b3d
    {
        version = "v371",
        date = "2026-12-01",
        clients = { "Forever" },
        content = {
            zhCN = {
                "目标距离：现在支持更丝滑的单数字显示模式。",
                "猎人职业条新增弹药余量和低弹药提醒。",
                "术士职业条新增灵魂链接按钮和状态提醒。",
                "任务追踪：修复并补齐未显示的内容。",
                "任务追踪：进战场自动折叠。",
                "右键任务可打开对应的 Polestar 指南。",
                "Halo 支持在自身增益缺失时显示监控。",
                "Halo 新增法师「极寒之力」预设。",
                "属性面板：重做右键详情面板，智能检测猫和熊。",
                "消耗品条新增绷带按钮。",
                "消耗品条新增可选的饮水按钮，右键可吃喝。",
                "Questie 的「仅当前详细」模式现在也适用于小地图。",
                "聊天条新增可选的综合和交易频道按钮。",
                "购物助手：检测到 Polestar 购物清单时自动隐藏，清单关闭后恢复。",
            },
            enUS = {
                "Target distance now supports a smoother single-number display mode.",
                "The Hunter class bar now shows remaining ammo and warns when ammo is low.",
                "The Warlock class bar now has a Soul Link button and status alerts.",
                "Fixed missing entries in the quest tracker and filled in missing details.",
                "The quest tracker now collapses automatically when you enter a battleground.",
                "Right-click a quest to open its Polestar guide.",
                "Halo can now show a monitor when a buff is missing from your character.",
                "Halo adds the Mage Cold Power preset.",
                "Reworked the stats panel’s right-click details and added automatic detection for Cat and Bear builds.",
                "Added a Bandage button to the Consumables bar.",
                "The Consumables bar has an optional Drink button. Right-click it to eat and drink.",
                "Questie’s current-quest-only detail mode now also applies to the minimap.",
                "The Chat Bar now has optional General and Trade buttons.",
                "Auction Helper hides when it detects the Polestar shopping list and returns when the list closes.",
            },
        },
    },
-- YUI-Notes-Record: v370.2|forever|1d4992dd66e3350db7038cbf97158c64aefb1b3e82ca04ac220106255dc4a650
    {
        version = "v370.2",
        date = "2026-11-29",
        clients = { "Forever" },
        content = {
            zhCN = {
                "修复饰品与装备管理条为空时仍占用布局宽度的问题。",
            },
            enUS = {
                "Fixed an issue where the Trinkets and Equipment bar still took up horizontal space when empty.",
            },
        },
    },
-- YUI-Notes-Record: v370.1|forever|0af6d82c890b56c8091211f1062cb67347d0b442e0f9e60d2dd68509832fa2b0
    {
        version = "v370.1",
        date = "2026-11-29",
        clients = { "Forever" },
        content = {
            zhCN = {
                "修复启用 YUI 任务追踪后，原生任务列表仍可能重叠显示的问题。",
            },
            enUS = {
                "Fixed an issue where Blizzard’s quest tracker could overlap the YUI quest tracker.",
            },
        },
    },
-- YUI-Notes-Record: v370|forever|1c228b58dd103fd4474a81b77fcb54b2a2269e672fc9d312db35e3d030cb8bcd
    {
        version = "v370",
        date = "2026-11-29",
        clients = { "Forever" },
        content = {
            zhCN = {
                "新增任务追踪。",
                "Flare 新增消耗品条和饰品与装备管理条。",
                "新增商人自动补货。",
                "背包角标支持自定义和预览。",
                "自定义分类可组合多个条件，并预览匹配的物品。",
                "「最近物品」分类可以关闭。",
                "整理背包后，可以自动把最近物品放回对应分类。",
                "整合布局中，灰色物品另起一行。",
                "可阅读的灰色物品恢复右键阅读。",
                "背包设置可在 YUI 的统一入口导入和导出。",
                "Flare 键位设置移到设置顶栏。",
                "经验条可标出交任务升级后的预计进度。",
                "快速安装前会自动下马。",
                "登录时提示插件冲突并提供处理选项。",
                "邮箱收发记录可收藏联系人、复制角色名。",
            },
            enUS = {
                "Added a quest tracker.",
                "Flare adds Consumables and Trinkets & Gear bars.",
                "Added automatic restocking at merchants.",
                "Bag badges can be customized and previewed.",
                "Custom category rules can combine multiple conditions and preview matching items.",
                "The Recent Items category can be turned off.",
                "Sorting bags can automatically file recent items into their categories.",
                "Junk items get their own row in the combined bag layout.",
                "Readable junk items can be opened with a right-click again.",
                "Bag settings can be imported and exported through YUI’s shared settings interface.",
                "Moved Flare’s keybinding controls to the top of Settings.",
                "The XP bar shows projected progress past the level-up point when turning in quests.",
                "Quick Setup now dismounts you before applying settings.",
                "Login checks flag addon conflicts and offer ways to resolve them.",
                "You can favorite contacts and copy character names from mail history.",
            },
        },
    },
-- YUI-Notes-Record: v369|forever|5346fc8437982f0b262902817e7052ff9026b58897ec81a9162f407fc2fdc557
    {
        version = "v369",
        date = "2026-11-26",
        clients = { "Forever" },
        content = {
            zhCN = {
                "大地图新增 Questie 任务目标样式切换按钮。",
                "猎人职业条新增强击光环。",
                "交易时自动打开关闭背包。",
                "银行整理速度提升数倍。",
                "修复图纸错误染红色。",
                "修复其他插件污染导致背包右键失效的问题。",
                "修复角色金币未计入统计的问题。",
            },
            enUS = {
                "Added a button to switch Questie objective styles on the world map.",
                "Added Trueshot Aura to the Hunter class bar.",
                "Bags open automatically when a trade starts and close when it ends.",
                "Bank sorting is now several times faster.",
                "Fixed recipes being incorrectly tinted red.",
                "Fixed bag right-click actions failing due to taint from other addons.",
                "Fixed character gold missing from the totals.",
            },
        },
    },
-- YUI-Notes-Record: v368|forever|cc8376bba59d6d133f4cdbc53ba61febf98dc7952f39488bd2e063591b43ba0e
    {
        version = "v368",
        date = "2026-11-25",
        clients = { "Forever" },
        content = {
            zhCN = {
                "背包：修复了一个导致右键无效的问题",
                "微菜单：修复角色按钮可能打不开的问题",
            },
            enUS = {
                "Bags: Fixed an issue that could prevent right-click actions.",
                "Micro Menu: Fixed an issue that could prevent the Character button from opening the Character panel.",
            },
        },
    },
-- YUI-Notes-Record: v367|forever|76d5cce2bd1c0af48c2da9b861c1fa60026756a7a74d849fa575e7f68af65c84
    {
        version = "v367",
        date = "2026-11-24",
        clients = { "Forever" },
        content = {
            zhCN = {
                "修复好友分组折叠异常，关闭紧凑列表后仍可使用「当前游戏优先」排序。",
            },
            enUS = {
                "Fixed friend group collapse behavior. Current Game First now works with the compact list turned off.",
            },
        },
    },
})
