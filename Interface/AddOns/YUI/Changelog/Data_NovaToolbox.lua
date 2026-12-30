-- Generated from Docs/Products/YUI_NovaToolbox/CHANGELOG.md; do not edit. Latest 10 versions per client.
local CL = _G.YUI.Changelog
CL:Register("toolbox", {
-- YUI-Notes-Record: nova-152|forever|9291d9d16cee62df9504aae1032bd470020072b9f653609132201196dcef8fdc
    {
        version = "nova-152",
        date = "2026-12-30",
        clients = { "Forever" },
        content = {
            zhCN = {
                "新增：团队增益助手 可检查缺失增益、分配骑士祝福，进战场自动暂停。测试版默认关闭。",
                "新增：团队预览 可模拟 20 人团队，切换团长、团员和骑士视角检查分工。",
                "新增：鼠标增强 流光提示随装备内容调整宽度，简中客户端可简写并染色装备绿字。",
                "新增：专业助手 可设置炼金转化、月布、筛盐器和潜心研究的冷却提醒。",
                "新增：交易记录 右键对方姓名，可在交易记录和邮件记录间交叉查询。",
                "新增：贸易委托 可比较板条箱每点青睐的成本，估算升到下一声望阶段的采购费。",
                "新增：板条箱 输入目标青睐可按总花费比价，也可只算背包缺少的材料。",
                "新增：伤害统计 可筛选最近 20 场首领战，默认只看团本。",
                "新增：战斗提示 短弧聚合动画和「极简」「格斗」两款进出战字图。",
                "新增：插件助手 补充小游戏、战斗字体美化、拍卖和驱散标签。",
                "优化：购物助手 按已学专业和技能点推荐材料，支持右键加入自选清单。",
                "优化：伤害统计 自定义风格下，伤害和仇恨列表的图标、进度条跟随主题圆角。",
                "修复：商人 批购或自动补货时可能因物品延迟到账而重复下单。",
                "修复：信标集合石 国服装等为 64 时，密语模板改用全角数字以减少拦截。",
            },
            enUS = {
                "Added: Raid Buff Assistant checks buffs, assigns Paladin blessings and pauses in battlegrounds. The beta is off by default.",
                "Added: Raid Preview simulates a 20-player group so you can check assignments as a leader, member or Paladin.",
                "Added: Mouse Enhancement offers adaptive gear tooltips and optional shorter, color-coded bonuses on Simplified Chinese clients.",
                "Added: Profession Assistant tracks cooldowns for transmutations, Mooncloth, Salt Shaker and research.",
                "Added: Trade History and Mail History let you right-click a name to find the same player in the other log.",
                "Added: Trade compares crate costs per Favor and estimates the cost of your next reputation rank.",
                "Added: Crates compares total costs for a target Favor balance and can count only materials missing from your bags.",
                "Added: Damage Meter lets you filter the last 20 boss fights and defaults to raid bosses.",
                "Added: Combat Cue offers the Short Arc animation and Minimal and Brawl graphics for entering and leaving combat.",
                "Added: Addon Assistant has new tags for minigames, combat fonts, auctions and dispels.",
                "Improved: Shopping Assistant suggests materials by profession and skill level. Right-click to add them to a custom list.",
                "Improved: Damage Meter applies theme rounding to icons and bars in custom damage and threat lists.",
                "Fixed: Bulk buying and automatic restocking could place duplicate orders when items arrived late.",
                "Fixed: Beacon uses full-width digits for item level 64 to reduce whisper filtering on Chinese realms.",
            },
        },
    },
-- YUI-Notes-Record: nova-152|mainline|ad84cfb1a858c860283e3b8e8f643cbcb17e4feb0258f1f5868f1caa8c886446
    {
        version = "nova-152",
        date = "2026-12-30",
        clients = { "Retail" },
        content = {
            zhCN = {
                "新增：战斗提示 短弧聚合动画和「极简」「格斗」两款进出战字图。",
                "新增：插件助手 补充小游戏、战斗字体美化、拍卖和驱散标签。",
                "优化：伤害统计 自定义风格下，职业图标和进度条可跟随主题圆角。",
                "优化：购物助手 编辑清单时可预览物品标签的实际样式。",
                "优化：布局编辑器 顶部工具栏可下移，支持按分类筛选、查找框体和搜索锚定对象。",
                "修复：商人 连续批购时，物品延迟到账可能导致重复购买。",
                "修复：外观设置 材质选择未生效时，预览与实际效果不一致。",
            },
            enUS = {
                "Added: Combat Cue offers the Short Arc animation and Minimal and Brawl graphics for entering and leaving combat.",
                "Added: Addon Assistant has new tags for minigames, combat fonts, auctions and dispels.",
                "Improved: Damage Meter applies the theme's rounded corners to class icons and bars in custom mode.",
                "Improved: Shopping Assistant previews item labels as they appear on the shopping list.",
                "Improved: Layout Editor lets you lower the toolbar, filter by category and search frames and anchors.",
                "Fixed: Vendors could sell you duplicate batches when purchased items arrived late.",
                "Fixed: Appearance could preview a texture even when the selection did not take effect.",
            },
        },
    },
-- YUI-Notes-Record: nova-151|forever|9b37184e2feec3ee587fe1ac34bfb8fa20d162a20022d57cdc9bd474acfdda09
    {
        version = "nova-151",
        date = "2026-12-25",
        clients = { "Forever" },
        content = {
            zhCN = {
                "新增：升级经验条 四款新样式，支持练级增益监控和击杀数预估。",
                "新增：信标集合石 可收藏队长，按地区筛选玩家。",
                "新增：地图标记 湿地炼金材料商人吉克斯勒的位置。",
                "优化：角色界面 属性栏全面焕新，常显五项基础属性和移动速度。",
                "优化：属性面板 战斗中优先显示实时命中率。",
                "优化：装备观察 多属性附魔可自动换行。",
                "优化：交互光效 自动学习宝箱，减少采集和任务掉落误判。",
                "修复：专业助手 补全部分团本紫装的分解材料和估值。",
            },
            enUS = {
                "Added: XP Bar Four new styles, XP buff tracking and estimated kills to level up.",
                "Added: Beacon Save favorite leaders and filter players by zone.",
                "Added: Map Markers Find Kixxle, the alchemy vendor in the Wetlands.",
                "Improved: Character Window Redesigned stats panel with five base stats and movement speed.",
                "Improved: Stats Panel Live hit chance takes priority in combat.",
                "Improved: Inspect Enchants with multiple stats now wrap to fit.",
                "Improved: Interaction Glow Learns new chests with fewer false positives.",
                "Fixed: Profession Assistant Missing disenchant results and estimates for some raid epics.",
            },
        },
    },
-- YUI-Notes-Record: nova-151|mainline|fd41d771348a8ee6ddd81e599999c190ff0ce2476b1c599cf43941ca704017c5
    {
        version = "nova-151",
        date = "2026-12-25",
        clients = { "Retail" },
        content = {
            zhCN = {
                "新增：升级经验条 四款新样式，可预估升级所需击杀数。",
            },
            enUS = {
                "Added: XP Bar Four new styles and estimated kills to level up.",
            },
        },
    },
-- YUI-Notes-Record: nova-150|forever|39c6c98708f20024a29cf66e0f26f6e58051b8dfbda97808aca58a87e0178043
    {
        version = "nova-150",
        date = "2026-12-22",
        clients = { "Forever" },
        content = {
            zhCN = {
                "新增：信标集合石 支持快捷键和招募悬浮窗，发布按钮与备注框跟随主题圆角。",
                "新增：装备观察 可选部位显示方式，查看套装进度和装备提供的命中、暴击百分比。",
                "新增：社交增强 可设置公会和组队邀请过滤的等级上限，默认 10 级。",
                "新增：姓名板 可分别设置进城隐藏友方玩家和 NPC 姓名板，出城恢复。",
                "新增：鼠标增强 可在战斗中隐藏提示，默认仅隐藏跟随鼠标的提示。",
                "优化：分解助手 可对比本轮产出与预估价值，批量入队时跳过装备方案中的物品。",
                "优化：商人 精简配方名称，方便浏览商品。",
                "修复：聊天条 加入频道时可能干扰暴雪聊天窗口列表。",
            },
            enUS = {
                "Added: Beacon Hotkey, recruitment overlay and themed controls.",
                "Added: Inspect Slot styles, set progress and hit/crit bonuses from gear.",
                "Added: Social Guild and group invite level cap (default 10).",
                "Added: Nameplates Hide friendly player or NPC plates in cities only.",
                "Added: Mouse Hide combat tooltips, cursor only by default.",
                "Improved: Disenchanting Compare yields to estimates. Bulk selection skips gear sets.",
                "Improved: Vendors Shorter recipe names.",
                "Fixed: Chat Bar Joining channels could disrupt chat windows.",
            },
        },
    },
-- YUI-Notes-Record: nova-150|mainline|691a1115ffd10107579567428d0c5511d434dad222afdb13042a65b41881819c
    {
        version = "nova-150",
        date = "2026-12-22",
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
                "Added: Theme Rounded panels, buttons and bars (beta).",
                "Added: Mouse Hide combat tooltips, cursor only by default.",
                "Improved: About Copy the website URL.",
                "Fixed: Social Updates could re-enable disabled features.",
                "Fixed: Theme Refreshing bars could cause errors.",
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
})
