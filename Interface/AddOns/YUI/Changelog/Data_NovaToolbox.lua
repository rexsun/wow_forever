-- Generated from Docs/Products/YUI_NovaToolbox/CHANGELOG.md; do not edit. Latest 10 versions per client.
local CL = _G.YUI.Changelog
CL:Register("toolbox", {
-- YUI-Notes-Record: nova-150|forever|1bfebdf3882c9d5409d3405932a5139a3d1271af16548384c46e2860ba194994
    {
        version = "nova-150",
        date = "2026-12-18",
        clients = { "Forever" },
        content = {
            zhCN = {
                "新增：信标集合石 可用快捷键打开窗口，在悬浮窗查看招募进度。",
                "新增：社交增强 可设置公会和组队邀请过滤的角色等级上限，默认 10 级。",
                "新增：姓名板 可分别设置进城后隐藏友方玩家和 NPC 姓名板，出城后恢复。",
                "新增：鼠标增强 可在战斗中隐藏鼠标提示，默认只隐藏跟随鼠标的提示。",
                "优化：分解助手 可对比本轮产出与预估价值，批量入队时跳过装备方案中的物品。",
                "优化：商人 精简配方名称，方便浏览商品。",
            },
            enUS = {
                "Added: Beacon Open with a hotkey and track recruitment in a floating window.",
                "Added: Social Enhancement Set the character level limit for guild and group invite filtering, defaulting to 10.",
                "Added: Nameplates Hide friendly player and NPC nameplates separately in cities and restore them on exit.",
                "Added: Mouse Enhancement Hide tooltips in combat, limited to cursor tooltips by default.",
                "Improved: Disenchanting Compare each batch with its estimated value. Bulk selection skips items in equipment sets.",
                "Improved: Vendors Shorter recipe names make listings easier to scan.",
            },
        },
    },
-- YUI-Notes-Record: nova-150|mainline|671a6f8acd16fb7b68ae308f918af6907db944178e6fabcb2df0daa7f8d586c6
    {
        version = "nova-150",
        date = "2026-12-18",
        clients = { "Retail" },
        content = {
            zhCN = {
                "新增：主题外观 支持为面板、按钮和进度条启用圆角（测试版）。",
                "新增：鼠标增强 可在战斗中隐藏鼠标提示，默认只隐藏跟随鼠标的提示。",
                "优化：关于 可复制官网地址。",
                "修复：社交增强 升级时可能重新启用原本已关闭的社交功能。",
                "修复：主题外观 刷新进度条样式时可能报错。",
            },
            enUS = {
                "Added: Theme Rounded corners for panels, buttons and progress bars (beta).",
                "Added: Mouse Enhancement Hide tooltips in combat, limited to cursor tooltips by default.",
                "Improved: About Copy the website address from the About page.",
                "Fixed: Social Enhancement Upgrading could re-enable previously disabled social features.",
                "Fixed: Theme Refreshing progress bar styles could cause errors.",
            },
        },
    },
-- YUI-Notes-Record: nova-149|forever|45634015c66368bd026959ba7b93f172a02c9c3c02f9038108b30cbb515eb5ff
    {
        version = "nova-149",
        date = "2026-12-12",
        clients = { "Forever" },
        content = {
            zhCN = {
                "新增：地图标记 在冬泉谷和海加尔标出三处声望军需官。",
                "优化：交互光效 可标记鱼漂和锁箱，并淡化盖在角色身上的光效。",
                "修改：集合石 「寻求组队+」更名为「信标 · 集合石」，切换分类后会按新分类搜索。",
            },
            enUS = {
                "Added: Map Markers Three reputation quartermaster markers in Winterspring and Hyjal.",
                "Improved: Interaction Glow Highlights fishing bobbers and lockboxes and can dim effects over your character.",
                "Changed: Group Finder Group Finder+ is now Beacon and searches the selected category when you switch tabs.",
            },
        },
    },
-- YUI-Notes-Record: nova-149|mainline|23a20cb604cb801daf07378ee4bc896183386124ea8a878d157ea7b051a7a140
    {
        version = "nova-149",
        date = "2026-12-12",
        clients = { "Retail" },
        content = {
            zhCN = {
                "优化：鼠标增强 物品和法术 ID 可分别开关，减少重复显示。",
            },
            enUS = {
                "Improved: Mouse Enhancement Item and spell IDs have separate toggles and appear less often in duplicate.",
            },
        },
    },
-- YUI-Notes-Record: nova-148|forever|9b520c25ce788733c984fee9b6811240fe6c34b39e8f0ee6fd1945477a5a8ba9
    {
        version = "nova-148",
        date = "2026-12-10",
        clients = { "Forever" },
        content = {
            zhCN = {
                "新增：交易记录，可以从聊天条信封右键、小地图按钮打开",
                "新增：交互光效，测试版，默认关闭。在工具箱中打开",
                "优化：寻求组队+支持隐藏多项活动队伍，修复过滤规则，团本也增加了筛选",
            },
            enUS = {
                "New: Open Trade History by right-clicking the envelope on the chat bar or clicking the minimap button.",
                "New: Interaction Glow (beta) is off by default. Enable it in the Toolbox.",
                "Improved: Group Finder+ can hide multi-activity listings, fixes filter matching, and adds filters for raid groups.",
            },
        },
    },
-- YUI-Notes-Record: nova-147|forever|2242c629254b37f16bcdf900989c052197727a6e605ad1ebf2314385a6860d33
    {
        version = "nova-147",
        date = "2026-12-08",
        clients = { "Forever" },
        content = {
            zhCN = {
                "「寻求组队+」支持举报、隐藏招募，搜索显示倒计时，重开可接续。",
                "装备提示新增分解估值和材料预测，分解助手可按装等筛选。",
                "购物助手追踪配方材料，购买页可预填缺口数量。",
                "地图新增跨区通道、上坡路线和天裔传送门。",
                "进出战提示接入 YUI 声音选择器，可分别选音和试听。",
                "修复副本内点击 Polestar 任务路线标签无法恢复窗口的问题。",
            },
            enUS = {
                "Group Finder+ adds listing reports, hiding, search countdowns, and search resumption on reopen.",
                "Added disenchant value and material estimates, plus item-level filters in the assistant.",
                "Track recipe materials and prefill missing quantities on the purchase page.",
                "Added map markers for crossings, uphill routes, and the Skyborne portal.",
                "Pick and preview separate sounds for entering and leaving combat.",
                "Fixed the Polestar route tab failing to reopen the guide inside instances.",
            },
        },
    },
-- YUI-Notes-Record: nova-147|mainline|ee9c2a061c0daa7fe00ee7418242d9792b1c63c9cf27cedcc7dfc786d6ec50e2
    {
        version = "nova-147",
        date = "2026-12-08",
        clients = { "Retail" },
        content = {
            zhCN = {
                "进出战提示接入 YUI 声音选择器，可分别选音和试听。",
            },
            enUS = {
                "Pick and preview separate sounds for entering and leaving combat.",
            },
        },
    },
-- YUI-Notes-Record: nova-146|forever|245d51f2e1b256ec07f2e97f6140237e46492184d68a85913f5159152e78bfd8
    {
        version = "nova-146",
        date = "2026-12-06",
        clients = { "Forever" },
        content = {
            zhCN = {
                "「寻求组队+」可按名称查找活动并多选，推荐副本与筛选同步。",
                "小地图新增「寻求组队+」入口。",
                "新增双倍经验用完提醒。",
                "补齐四处飞行点及航线，小地图声望条显示当前值和目标值。",
                "修复焦点助手在冷却状态不可读时误报打断就绪的问题。",
            },
            enUS = {
                "Group Finder+ lets you find and select multiple activities by name, with dungeon recommendations synced to your filters.",
                "Added a minimap button for Group Finder+.",
                "Added a notification when rested XP runs out.",
                "Added four flight points and routes, and updated reputation bars to show current and target values.",
                "Fixed Focus Helper reporting interrupts as ready when their cooldown status could not be read.",
            },
        },
    },
-- YUI-Notes-Record: nova-146|mainline|543c6f51797a0cd2621057b11357ea7e466c0ef1db3817d83959341445c1dec0
    {
        version = "nova-146",
        date = "2026-12-06",
        clients = { "Retail" },
        content = {
            zhCN = {
                "新增双倍经验用完提醒。",
                "小地图声望条显示当前值和目标值。",
                "修复焦点助手在冷却状态不可读时误报打断就绪的问题。",
            },
            enUS = {
                "Added a notification when rested XP runs out.",
                "The minimap reputation bar now shows current progress and the target amount.",
                "Fixed Focus Helper reporting interrupts as ready when their cooldown status could not be read.",
            },
        },
    },
-- YUI-Notes-Record: nova-145|forever|4952726593afd202ca4fbf333620cb351fe1945f6039c1da7c04991dba1b86c8
    {
        version = "nova-145",
        date = "2026-12-04",
        clients = { "Forever" },
        content = {
            zhCN = {
                "新增「寻求组队+」测试版，支持筛选队伍与玩家、发布招募。",
                "掉落历史按副本场次分组，结算名单和点数更清晰。",
                "聊天条可右键加入或退出综合、交易频道。",
                "商人界面扩展自动避让 EUI 布局，并保留已学物品染色。",
            },
            enUS = {
                "Added the Group Finder+ beta with filters for groups and players, and tools to post listings.",
                "Loot history now groups drops by instance run, with clearer names and rolls.",
                "Right-click General or Trade on the Chat Bar to join or leave.",
                "Merchant enhancements defer to EUI’s layout while retaining coloring for known items.",
            },
        },
    },
-- YUI-Notes-Record: nova-145|mainline|0a419a04ae4004f65761621ed51a1b3dcf3a4cf8ecdbcc94039540242294e98f
    {
        version = "nova-145",
        date = "2026-12-04",
        clients = { "Retail" },
        content = {
            zhCN = {
                "聊天条可右键加入或退出综合、交易频道。",
                "商人界面扩展自动避让 EUI 布局，并保留已学物品染色。",
                "接管小地图时自动隐藏「活动」按钮。",
            },
            enUS = {
                "Right-click General or Trade on the Chat Bar to join or leave.",
                "Merchant enhancements defer to EUI’s layout while retaining coloring for known items.",
                "Hide the Activity button when Nova manages the minimap.",
            },
        },
    },
-- YUI-Notes-Record: nova-144|forever|974520cb13a5ae92a080afbf928810cb11cf52e404f30776d3df1b62c7862e8c
    {
        version = "nova-144",
        date = "2026-12-01",
        clients = { "Forever" },
        content = {
            zhCN = {
                "目标和焦点距离：现在支持更丝滑的单数字显示模式，可选单位样式。",
                "距离文字新增透明度调节。",
                "属性面板：重做右键详情面板，智能检测猫和熊。",
                "配装总览显示已穿戴装备和当前装等。",
                "配装总览可临时查看其他天赋的属性。",
                "配装总览补充法术伤害和五系抗性。",
                "猫熊手选可按天赋方案分别保存。",
                "Questie 的「仅当前详细」模式现在也适用于小地图。",
                "Nova 任务图钉跟随 Questie 的单任务显隐快捷操作。",
                "Nova 任务图钉跟随 Questie 的焦点任务筛选。",
                "探索新区域时补上刚露出的任务目标点。",
                "聊天条新增可选的综合和交易频道按钮。",
                "修复普通密语和战网密语中 Shift+Tab 退出频道的行为。",
                "修复商人补货工具条的遮挡问题。",
                "统一补货预计花费和收据的金银铜显示。",
                "购物助手：检测到 Polestar 购物清单时自动隐藏，清单关闭后恢复。",
            },
            enUS = {
                "Target and focus distance now support a smoother single-number display mode with adjustable unit styling.",
                "Distance text opacity is now adjustable.",
                "Reworked the stats panel’s right-click details and added automatic detection for Cat and Bear builds.",
                "Gear Overview shows equipped items and current item level.",
                "Gear Overview can preview stats for other talent trees.",
                "Gear Overview adds spell damage and all five school resistances.",
                "Manual Cat and Bear choices can be saved per talent loadout.",
                "Questie’s current-quest-only detail mode now also applies to the minimap.",
                "Nova quest pins follow Questie’s per-quest visibility shortcut.",
                "Nova quest pins follow Questie’s focused-quest filter.",
                "Exploring new areas reveals newly visible quest objective pins.",
                "Added optional General and Trade buttons to the chat bar.",
                "Fixed Shift+Tab when leaving character and Battle.net whispers.",
                "Fixed the merchant restock toolbar being covered.",
                "Standardized coin display in restock estimates and receipts.",
                "Auction Helper hides when it detects the Polestar shopping list and returns when the list closes.",
            },
        },
    },
-- YUI-Notes-Record: nova-144|mainline|d90a763693476e7e17b9da22bf4500f27b86aaabd580c774449a1f8f2eb4b5cb
    {
        version = "nova-144",
        date = "2026-12-01",
        clients = { "Retail" },
        content = {
            zhCN = {
                "目标和焦点距离：现在支持更丝滑的单数字显示模式，可选单位样式。",
                "距离文字新增透明度调节。",
                "聊天条新增可选的综合和交易频道按钮。",
                "修复普通密语和战网密语中 Shift+Tab 退出频道的行为。",
            },
            enUS = {
                "Target and focus distance now support a smoother single-number display mode with adjustable unit styling.",
                "Distance text opacity is now adjustable.",
                "Added optional General and Trade buttons to the chat bar.",
                "Fixed Shift+Tab when leaving character and Battle.net whispers.",
            },
        },
    },
-- YUI-Notes-Record: nova-143|mainline|a8a39eec6cca6e0b26dbe86e33ac9e102c623f77f11eced1db1e27444ea9a086
    {
        version = "nova-143",
        date = "2026-11-29",
        clients = { "Retail" },
        content = {
            zhCN = {
                "邮箱收发记录可收藏联系人、复制角色名。",
                "插件助手补充了更细的功能标签。",
                "经验条可标出交任务升级后的预计进度。",
            },
            enUS = {
                "You can favorite contacts and copy character names from mail history.",
                "Addon Assistant has more detailed feature tags.",
                "The XP bar now marks projected progress past the level-up point.",
            },
        },
    },
-- YUI-Notes-Record: nova-143|forever|fbf95a19fd72e0b25be22f23b48db0fe013a526dc2a6ae510c8f8eeaec2f3c80
    {
        version = "nova-143",
        date = "2026-11-29",
        clients = { "Forever" },
        content = {
            zhCN = {
                "新增商人自动补货。",
                "大地图新增 Questie 任务目标样式切换。",
                "邮箱收发记录可收藏联系人、复制角色名。",
                "插件助手补充了更细的功能标签。",
                "经验条可标出交任务升级后的预计进度。",
            },
            enUS = {
                "Added automatic restocking at merchants.",
                "Added a world map control for switching Questie objective styles.",
                "You can favorite contacts and copy character names from mail history.",
                "Addon Assistant has more detailed feature tags.",
                "The XP bar now marks projected progress past the level-up point.",
            },
        },
    },
-- YUI-Notes-Record: nova-142|mainline|2393d02911fd62c055c12f1a3a749500853729e72800e6182e469a6a1e40e811
    {
        version = "nova-142",
        date = "2026-11-24",
        clients = { "Retail" },
        content = {
            zhCN = {
                "新增「主题外观」，新配置默认启用插件助手。",
                "经验条可预览交付已完成任务后获得的经验。",
                "优化世界地图标记和装备附魔显示。",
            },
            enUS = {
                "Added Theme & Appearance. New configurations enable Addon Assistant by default.",
                "The XP bar previews XP from completed quest turn-ins.",
                "Improved world map markers and enchant text on gear.",
            },
        },
    },
-- YUI-Notes-Record: nova-142|forever|727dc2680685880a8f06efc2aea462f06c819b662e0e389291fb8aa91773421d
    {
        version = "nova-142",
        date = "2026-11-24",
        clients = { "Forever" },
        content = {
            zhCN = {
                "新增 Roll 点增强和掉落历史，可调整队列缩放和字体。",
                "新增「主题外观」和信息输出试播。",
                "经验条预览任务交付经验，重做装备加成统计和属性面板。",
                "物品提示显示装等，商人页标色已知物品。",
                "新配置默认启用插件助手，支持恢复符合条件的旧角色数据。",
            },
            enUS = {
                "Added enhanced loot rolls and loot history, with queue scaling and font settings.",
                "Added Theme & Appearance and Information Output previews.",
                "The XP bar previews quest turn-in XP. Reworked equipment bonus summaries and the stats panel.",
                "Item tooltips show item levels, and merchant lists highlight known items.",
                "New configurations enable Addon Assistant by default. Eligible older character data can be recovered.",
            },
        },
    },
-- YUI-Notes-Record: nova-141|mainline|7f73fd2cb579e1f1c49f1b2e0e6242eaf80de0c3b85c7ab6284986396581665f
    {
        version = "nova-141",
        date = "2026-11-14",
        clients = { "Retail" },
        content = {
            zhCN = {
                "插件助手支持清理方案中未安装插件的记录。",
                "修复插件助手“新”标记误判及分组启用状态显示。",
                "修复隐藏地图标记后，筛选按钮未同步灰显的问题。",
            },
            enUS = {
                "Addon Assistant can now remove uninstalled addon records from a profile.",
                "Fixed incorrect “New” markers and group-status displays in Addon Assistant.",
                "Fixed the filter button not turning gray when map markers are hidden.",
            },
        },
    },
-- YUI-Notes-Record: nova-141|forever|2a7ca41d8fb80e07e781f29621e219b2233e00de79948427f1c9e0e8d6ca8c64
    {
        version = "nova-141",
        date = "2026-11-14",
        clients = { "Forever" },
        content = {
            zhCN = {
                "购物助手调整为五页分类，并补充合剂、防护药水和功能药水。",
                "插件助手支持清理方案中未安装插件的记录。",
                "修复插件助手“新”标记误判及分组启用状态显示。",
                "修复隐藏地图标记后，筛选按钮未同步灰显的问题。",
            },
            enUS = {
                "Reorganized Auction Helper into five tabs and added flasks, protection potions, and utility potions.",
                "Addon Assistant can now remove uninstalled addon records from a profile.",
                "Fixed incorrect “New” markers and group-status displays in Addon Assistant.",
                "Fixed the filter button not turning gray when map markers are hidden.",
            },
        },
    },
-- YUI-Notes-Record: nova-140|mainline|3962d014bb9bab0af0084f796e0f4f08fc96a2f42119c178a624346452e42d7a
    {
        version = "nova-140",
        date = "2026-11-13",
        clients = { "Retail" },
        content = {
            zhCN = {
                "修复插件助手原生样式的标题装饰被裁剪。",
                "适配新版 YUI 系列插件。",
            },
            enUS = {
                "Fixed clipped title decorations in Addon Assistant's native style.",
                "Updated compatibility with newer YUI addons.",
            },
        },
    },
})
