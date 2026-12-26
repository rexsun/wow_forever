-- Generated from Docs/Products/YUI/CHANGELOG.md; do not edit. Latest 10 versions per client.
local CL = _G.YUI.Changelog
CL:Register("suite", {
-- YUI-Notes-Record: v383|forever|138c558a0da85019a3189708601f9d0994aa0ac602eeee3f7e58fd4f067176b5
    {
        version = "v383",
        date = "2026-12-25",
        clients = { "Forever" },
        content = {
            zhCN = {
                "新增：升级经验条 四款新样式，支持练级增益监控和击杀数预估。",
                "新增：动作条 自动添加新学会的主动技能，跳过职业条已有技能。",
                "新增：信标集合石 可收藏队长，按地区筛选玩家。",
                "优化：角色界面 属性栏全面焕新，常显五项基础属性和移动速度。",
                "优化：交互光效 自动学习宝箱，减少采集和任务掉落误判。",
                "优化：副本监控 校准首领技能倒计时，改善换坦和战复后的提醒。",
                "修复：任务追踪 副本及入口地区的「本区」筛选不准确。",
                "修复：玩家光环 临期闪烁异常及右键误取消其他武器效果的问题。",
            },
            enUS = {
                "Added: XP Bar Four new styles, XP buff tracking and estimated kills to level up.",
                "Added: Action Bars New active spells fill empty slots unless on a class bar.",
                "Added: Beacon Save favorite leaders and filter players by zone.",
                "Improved: Character Window Redesigned stats panel with five base stats and movement speed.",
                "Improved: Interaction Glow Learns new chests with fewer false positives.",
                "Improved: Raid Monitors Updated boss timers and tank swap and battle rez alerts.",
                "Fixed: Quest Tracker Incorrect local quests in and near instances.",
                "Fixed: Player Auras Incorrect expiry flashes and weapon buff removal.",
            },
        },
    },
-- YUI-Notes-Record: v382|forever|64c95aa540b8fed7fb1e12cbd372d061068987a2463d478356551b8490ab3c3a
    {
        version = "v382",
        date = "2026-12-22",
        clients = { "Forever" },
        content = {
            zhCN = {
                "新增：安装向导 可预览圆角和直角风格，并按当前配置应用。",
                "新增：副本监控 支持深穴隐藏首领翁布里诺斯的机制提醒和时间轴。",
                "新增：施法点名 可突出本人或只显示点到自己的技能。",
                "新增：背包 任务物品分为「任务在用」「按需保留」「建议清理」三类。",
                "新增：库存提示 可设置显示角色数量，按住 Shift 展开全部。",
                "优化：广告过滤 寻求组队频道可过滤商业广告，保留重复招募。",
                "修复：背包 灰色玩具可正常右键使用，并受自动出售和清理保护。",
            },
            enUS = {
                "Added: Setup Preview and apply rounded or square corners per profile.",
                "Added: Raid Monitors Added Umbrinoth alerts and a timeline.",
                "Added: Cast Targets Highlight or show only your name.",
                "Added: Bags Quest items are grouped by active use, optional use and suggested cleanup.",
                "Added: Inventory Choose how many characters to show. Hold Shift to see all.",
                "Improved: Ad Filter Hide ads in Looking For Group without merging recruitment posts.",
                "Fixed: Bags Poor-quality toys work on right-click and are safe from auto-sell and cleanup.",
            },
        },
    },
-- YUI-Notes-Record: v381|forever|60dc10a2bbf4b7a47b086df0a8e60a982d22734ae7fd863cdbaafa85f9751094
    {
        version = "v381",
        date = "2026-12-19",
        clients = { "Forever" },
        content = {
            zhCN = {
                "新增：副本监控 三个团本的 22 位首领均可开启时间轴，共 74 条计时。",
                "优化：机制提醒 每项可选大字或小字，提前提醒显示一位小数倒计时。",
                "优化：副本减益 改进本人和另一名坦克的减益显示，减少重复图标。",
                "优化：副本语音 改进部分技能编号隐藏时的识别，减少重复播报。",
                "新增：玩家光环 可分别调整增益和减益的位置与外观，默认关闭。",
                "优化：界面外观 角色属性面板和信标窗口的圆角跟随主题设置。",
            },
            enUS = {
                "Added: Raid Monitors Timelines now cover all 22 bosses across three raids with 74 timers.",
                "Improved: Mechanic Alerts Choose large or small text for each alert. Advance warnings show tenths of a second.",
                "Improved: Raid Debuffs Refined debuff displays for you and your co-tank and reduced duplicate icons.",
                "Improved: Raid Voice Alerts Improved detection when spell IDs are hidden and reduced repeated calls.",
                "Added: Player Auras Adjust the position and appearance of buffs and debuffs separately. Off by default.",
                "Improved: Interface The character stats panel and Group Finder now follow the theme’s corner settings.",
            },
        },
    },
-- YUI-Notes-Record: v380|forever|ea73e30672ce642a3102d96be03560546e184c8736d20739fe80f0b5a4417b86
    {
        version = "v380",
        date = "2026-12-18",
        clients = { "Forever" },
        content = {
            zhCN = {
                "优化：副本监控 完善海加尔峰、奥妮克希亚的巢穴和深穴的机制提醒与语音播报。",
                "新增：副本反馈 输入 /yboss 可查看战斗记录并扫码反馈。",
                "优化：聊天 广告过滤扩展至所有地图，重复消息合并时间延长至 90 秒。",
                "新增：社交增强 可设置公会和组队邀请过滤的角色等级上限，默认 10 级。",
                "优化：爆本统计 可查看两张挑战券的恢复倒计时，重新进入相同进度不重复扣券。",
                "优化：界面性能 减少脱战时背包、动作条、小地图和任务追踪的重复刷新。",
            },
            enUS = {
                "Improved: Raid Monitors Refined mechanic and voice alerts for Hyjal Summit, Onyxia’s Lair and The Barrow Deeps.",
                "Added: Raid Feedback Type /yboss to review encounters and scan a QR code to submit feedback.",
                "Improved: Chat Ad filtering now covers all maps, and duplicate messages are merged for 90 seconds.",
                "Added: Social Enhancement Set the character level limit for guild and group invite filtering, defaulting to 10.",
                "Improved: Dungeon Lockout View both ticket recovery timers and reuse a ticket when returning to the same instance progress.",
                "Improved: Performance Reduced redundant bag, action bar, minimap and quest tracker updates after combat.",
            },
        },
    },
-- YUI-Notes-Record: v379|forever|85cd831ba1d95be1d929468e5de8a98192979d6c3761dcc09c482509f8b64075
    {
        version = "v379",
        date = "2026-12-17",
        clients = { "Forever" },
        content = {
            zhCN = {
                "新增：副本监控 补充深穴德利纳尔·歌木、拉弗斯与达莉莎的机制提醒。",
                "优化：首领时间轴 改善图标排列，减少重叠和跳动。",
                "优化：背包 减少脱离战斗时不必要的布局刷新。",
                "修改：社交增强 公会和组队邀请过滤仅对 1～10 级角色生效。",
                "修复：主题外观 刷新进度条样式时可能报错。",
            },
            enUS = {
                "Added: Raid Monitors Alerts for Delinar Songwood and Ravus and Darlissa in The Barrow Deeps.",
                "Improved: Boss Timeline Reduced icon overlap and sudden movement.",
                "Improved: Bags Reduced unnecessary layout refreshes when leaving combat.",
                "Changed: Social Enhancement Guild and group invite filtering now applies only to characters at levels 1–10.",
                "Fixed: Theme Refreshing progress bar styles could cause errors.",
            },
        },
    },
-- YUI-Notes-Record: v378|forever|2c64a3c0461e8754c495326a36e91a95256715103b80521e0a987b6c65cc8de7
    {
        version = "v378",
        date = "2026-12-17",
        clients = { "Forever" },
        content = {
            zhCN = {
                "新增：副本监控 测试版提供团本机制提醒、语音和首领时间轴，默认关闭，需在监控台开启。",
                "新增：信标集合石 可用快捷键打开窗口，在悬浮窗查看招募进度。",
                "新增：聊天增强 可过滤主城广告和求增益消息，并可搜索近期广告。",
                "新增：社交增强 可分别过滤公会和组队邀请，1～10 级可静音被拦截的陌生人邀请。",
                "新增：动作条 可用快捷键隐藏选中的动作条，再按恢复原有显示规则。",
                "优化：爆本统计 用挑战券显示剩余次数，按离本时间估算恢复时间，可自动向小队播报。",
            },
            enUS = {
                "Added: Raid Monitors Enable beta boss alerts, voice cues and timelines in Halo.",
                "Added: Beacon Open with a hotkey and track recruitment in a floating window.",
                "Added: Chat Filter city ads and buff requests, and search recent ads.",
                "Added: Social Enhancement Filter guild and group invites separately. Mute blocked invites from strangers at levels 1–10.",
                "Added: Action Bars Hide selected bars with a hotkey. Press again to restore their visibility rules.",
                "Improved: Dungeon Lockout View entries as tickets, estimate recovery from exit times and notify your party automatically.",
            },
        },
    },
-- YUI-Notes-Record: v377|forever|31fa77037222cd881da0264e4304dd342adb5dd4944fef16544de9c28bfca894
    {
        version = "v377",
        date = "2026-12-12",
        clients = { "Forever" },
        content = {
            zhCN = {
                "新增：鼠标增强 紧凑玩家资料可显示专精、天赋点数和装等，目标名称与血量可分别开关。",
                "新增：地图标记 在冬泉谷和海加尔标出三处声望军需官。",
                "优化：交互光效 可标记鱼漂和锁箱，并淡化盖在角色身上的光效。",
                "修改：集合石 「寻求组队+」更名为「信标 · 集合石」，切换分类后会按新分类搜索。",
                "优化：时钟 首领击杀进度单列显示，并用颜色区分完成状态。",
                "修复：背包 交易时沿用平时的布局逐摞显示，取走一摞后其余物品保持原位。",
            },
            enUS = {
                "Added: Mouse Enhancement A compact player profile shows specialization, talent points, and item level, with separate toggles for target name and health.",
                "Added: Map Markers Three reputation quartermaster markers in Winterspring and Hyjal.",
                "Improved: Interaction Glow Highlights fishing bobbers and lockboxes and can dim effects over your character.",
                "Changed: Group Finder Group Finder+ is now Beacon and searches the selected category when you switch tabs.",
                "Improved: Clock Boss kill progress has its own column and is color-coded by completion status.",
                "Fixed: Bags Trades show individual stacks in the usual bag layout, and removing a stack leaves the other items in place.",
            },
        },
    },
-- YUI-Notes-Record: v376|forever|7d65215ab27eb11e32216a676465b554a9a390f2f0bf27de3e33701341173acc
    {
        version = "v376",
        date = "2026-12-10",
        clients = { "Forever" },
        content = {
            zhCN = {
                "优化：寻求组队+团本也增加了筛选",
                "修复：切天赋时不再自动升级低级技能",
            },
            enUS = {
                "Improved: Added filters for raid groups in Group Finder+.",
                "Fixed: Switching talents no longer automatically upgrades lower-rank spells.",
            },
        },
    },
-- YUI-Notes-Record: v375|forever|24d851cc71335d58d19815b5e3e7e637e6a361a8c8f2b9371f219131fe60d35e
    {
        version = "v375",
        date = "2026-12-10",
        clients = { "Forever" },
        content = {
            zhCN = {
                "新增：交易记录，可以从聊天条信封右键、小地图按钮、背包内按钮打开",
                "新增：交互光效，测试版，默认关闭。在工具箱中打开",
                "增强：任务与营火更多的设施按钮",
                "优化：寻求组队+支持隐藏多项活动队伍，过滤规则修复",
                "修复：物品条有时不折叠的问题",
            },
            enUS = {
                "New: Open Trade History by right-clicking the envelope on the chat bar, clicking the minimap button, or using the button in your bags.",
                "New: Interaction Glow (beta) is off by default. Enable it in the Toolbox.",
                "Enhanced: Added more facility buttons to Quests & Campfire.",
                "Improved: Group Finder+ can hide groups listed for multiple activities, and its filtering rules have been fixed.",
                "Fixed: The item bar flyout sometimes stayed open.",
            },
        },
    },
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
})
