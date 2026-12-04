-- Generated from Docs/Products/YUI/CHANGELOG.md; do not edit. Latest 10 versions per client.
local CL = _G.YUI.Changelog
CL:Register("suite", {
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
-- YUI-Notes-Record: v366|forever|7e0b07a52613b8a1cc655f8b31c0414080a47ccd71d579ee4e4e5f8b0dcc39db
    {
        version = "v366",
        date = "2026-11-24",
        clients = { "Forever" },
        content = {
            zhCN = {
                "好友和近期往来支持紧凑列表，角色与观察窗口可用底部标签。",
                "Roll 点队列可缩放，掉落历史可调字体。",
                "背包标出加经验的饮食，银行快捷存取可预览数量。",
                "安装向导可应用新版布局，并关闭技能自动上动作条。",
                "地图补齐船运站点，优化无缝地图缩放时的标记排列。",
                "Halo 优化吃喝、图腾和增益混排，修正图腾倒计时。",
                "Flare 改善任务物品显示，补上术士召唤夜魔。",
            },
            enUS = {
                "Added compact Friends and Recent Allies lists and bottom tabs for the Character and Inspect windows.",
                "The loot roll queue can be scaled, and loot history has font settings.",
                "Bags mark XP food and drink, and bank shortcuts preview transfer quantities.",
                "The installer can apply the updated layout and turn off automatic spell placement.",
                "Added missing boat stops and improved marker placement when zooming the seamless map.",
                "Halo improves mixed layouts for food, drink, totems, and buffs, and fixes totem timers.",
                "Flare improves quest item display and adds Summon Incubus to Warlock tools.",
            },
        },
    },
-- YUI-Notes-Record: v365|forever|876b26695ff742fc52f7600ba1983e47ff887706f6b06ddabc2d0a25ae5b17de
    {
        version = "v365",
        date = "2026-11-22",
        clients = { "Forever" },
        content = {
            zhCN = {
                "Halo 默认为压制、复仇、乘胜追击、斩杀、猫鼬撕咬、反击、还击和愤怒之锤启用「技能可施放」发光。",
                "英勇打击、顺劈斩、重殴和猛禽一击排队时高亮。",
                "Halo 支持设置倒计时小数阈值，恢复圣印预设，并修复屠戮监控与光环发光残留。",
                "Flare 职业工具加入磨刀石、平衡石、火焰石和法术石，并显示这些效果与毒药的剩余时间。",
                "满包整理更流畅，同布局实测最长一帧耗时降低约 39%。中断后可再次整理。",
                "背包设置新增使用帮助，优化最近物品与战斗交互，并修复首次开通个人银行的问题。",
                "恢复属性面板的移动速度显示，修复装备面板底部页签在战斗中消失的问题。",
            },
            enUS = {
                "Halo enables Spell Usable glow by default for Overpower, Revenge, Victory Rush, Execute, Mongoose Bite, Counterattack, Riposte and Hammer of Wrath.",
                "Heroic Strike, Cleave, Maul and Raptor Strike glow while queued.",
                "Halo lets you choose when countdowns show decimals, restores Seal presets and fixes Decimation tracking and lingering aura glows.",
                "Flare adds sharpening stones, weightstones, Firestones and Spellstones to class tools and shows their active durations alongside poisons.",
                "Full-bag sorting is smoother and can be restarted after an interruption. In same-layout tests, the longest frame was about 39% shorter.",
                "Added bag help, improved Recent Items and bag interactions in combat, and fixed unlocking the personal bank for the first time.",
                "Restored movement speed in the stats panel and fixed the equipment panel’s bottom tabs disappearing in combat.",
            },
        },
    },
})
