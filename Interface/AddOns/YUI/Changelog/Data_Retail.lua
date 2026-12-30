-- Generated from Docs/Products/YUI/CHANGELOG.md; do not edit. Latest 10 versions per client.
local CL = _G.YUI.Changelog
CL:Register("suite", {
-- YUI-Notes-Record: v384|mainline|b6a412499f6e388d99297df29dea71631a9c3d6881b3cbb40a501e24e27babd4
    {
        version = "v384",
        date = "2026-12-30",
        clients = { "Retail" },
        content = {
            zhCN = {
                "修改：默认语音包 全部 625 份录音换为言汐 2.0，保留原有选音。",
                "新增：语音选择器 可在「副本应对」中按走位、分摊、打断等八类查找口令。",
                "新增：信息条 可固定模块宽度，在设计器中预览不同队伍人数下的标记条。",
                "新增：战斗提示 短弧聚合动画和「极简」「格斗」两款进出战字图。",
                "新增：插件助手 补充小游戏、战斗字体美化、拍卖和驱散标签。",
                "优化：布局编辑器 顶部工具栏可下移，支持按分类筛选、查找框体和搜索锚定对象。",
                "优化：传送 补充可选炉石，未携带普通炉石时也能随机使用已收藏的炉石玩具。",
                "优化：伤害统计 自定义风格下，职业图标和进度条可跟随主题圆角。",
                "优化：购物助手 编辑清单时可预览物品标签的实际样式。",
                "修复：监控台 保存方案时可能覆盖未改动的暴雪冷却分类。",
                "修复：商人 连续批购时，物品延迟到账可能导致重复购买。",
                "修复：外观设置 材质选择未生效时，预览与实际效果不一致。",
            },
            enUS = {
                "Changed: Default Voice Pack replaces all 625 recordings with Yanxi 2.0 and keeps your voice selections.",
                "Added: Voice Picker groups encounter calls into eight categories, including movement, soaking, interrupts and tank swaps.",
                "Added: Info Bar supports fixed module widths and marker bar previews for different group sizes.",
                "Added: Combat Cue offers the Short Arc animation and Minimal and Brawl graphics for entering and leaving combat.",
                "Added: Addon Assistant has new tags for minigames, combat fonts, auctions and dispels.",
                "Improved: Layout Editor lets you lower the toolbar, filter by category and search frames and anchors.",
                "Improved: Teleports supports more Hearthstones and can randomize collected toys without a regular Hearthstone.",
                "Improved: Damage Meter applies the theme's rounded corners to class icons and bars in custom mode.",
                "Improved: Shopping Assistant previews item labels as they appear on the shopping list.",
                "Fixed: Halo could overwrite unchanged Blizzard cooldown categories when saving a profile.",
                "Fixed: Vendors could sell you duplicate batches when purchased items arrived late.",
                "Fixed: Appearance could preview a texture even when the selection did not take effect.",
            },
        },
    },
-- YUI-Notes-Record: v383|mainline|7accec767c6d8bc5222b66baf74873b231ff1973e86dab861e6e99f7b6d1d0f0
    {
        version = "v383",
        date = "2026-12-25",
        clients = { "Retail" },
        content = {
            zhCN = {
                "新增：升级经验条 四款新样式，可预估升级所需击杀数。",
                "修改：玩家光环 增益和减益图标默认使用中等边框。",
                "修复：玩家光环 即将到期时的闪烁提示异常。",
                "修复：姿态条 新学的姿态可能显示空白图标。",
            },
            enUS = {
                "Added: XP Bar Four new styles and estimated kills to level up.",
                "Changed: Player Auras Buffs and debuffs default to medium borders.",
                "Fixed: Player Auras Incorrect expiry flashes.",
                "Fixed: Stance Bar New stances could appear without icons.",
            },
        },
    },
-- YUI-Notes-Record: v382|mainline|6dba2fe0e61ecc08a5a527b4e564f2797c0750a8ee1218423ffc31b2d3321e83
    {
        version = "v382",
        date = "2026-12-22",
        clients = { "Retail" },
        content = {
            zhCN = {
                "新增：玩家光环 可分别调整增益和减益的位置与外观，默认关闭。",
                "优化：布局调整 微调窗口会自动避开主面板。",
                "修复：聊天 鼠标移出聊天框后，工具栏有时仍留在屏幕上。",
                "修复：监控台 资源条变色时可能丢失圆角。",
            },
            enUS = {
                "Added: Player Auras Style and position buffs and debuffs separately. Off by default.",
                "Improved: Layout Fine-tuning controls move clear of the main panel.",
                "Fixed: Chat The toolbar could linger after mouseout.",
                "Fixed: Halo Resource bars could lose rounded corners on color changes.",
            },
        },
    },
-- YUI-Notes-Record: v380|mainline|c1b9f4530c6df7f9e1f25ab233946a60bc8bfab54b143a9a0ab5a745b4d659b5
    {
        version = "v380",
        date = "2026-12-18",
        clients = { "Retail" },
        content = {
            zhCN = {
                "优化：动作条 减少技能冷却和物品状态变化时的重复刷新。",
                "优化：小地图 减少不必要的布局和任务定位刷新。",
                "优化：鼠标增强 减少无关物品变化引起的提示刷新。",
                "修复：社交增强 升级时可能重新启用原本已关闭的社交功能。",
            },
            enUS = {
                "Improved: Action Bars Reduced redundant updates when cooldowns and item states change.",
                "Improved: Minimap Reduced unnecessary layout and quest location updates.",
                "Improved: Mouse Enhancement Reduced tooltip refreshes caused by unrelated item changes.",
                "Fixed: Social Enhancement Upgrading could re-enable previously disabled social features.",
            },
        },
    },
-- YUI-Notes-Record: v379|mainline|c7b4ff81e299f86b4362b9d876309181b60e923cb18d9744c53d09d580b450ab
    {
        version = "v379",
        date = "2026-12-17",
        clients = { "Retail" },
        content = {
            zhCN = {
                "修复：主题外观 刷新进度条样式时可能报错。",
            },
            enUS = {
                "Fixed: Theme Refreshing progress bar styles could cause errors.",
            },
        },
    },
-- YUI-Notes-Record: v378|mainline|0c3c5c8c3a21e2455c082d33ab7857839aa78b5430ca093d95c26c44c906aae0
    {
        version = "v378",
        date = "2026-12-17",
        clients = { "Retail" },
        content = {
            zhCN = {
                "新增：主题外观 支持为面板、按钮和进度条启用圆角（测试版）。",
                "新增：动作条 可用快捷键隐藏选中的动作条，再按恢复原有显示规则。",
                "新增：聊天增强 按住 Alt 左键点击角色名或战网好友昵称即可邀请组队。",
                "新增：鼠标增强 可在战斗中隐藏鼠标提示，默认只隐藏跟随鼠标的提示。",
                "优化：购物助手 开启背包库存提示后，悬停购物清单物品或配方材料可查看库存。",
                "修复：声音提醒 能量灌注在公共冷却期间就绪时偶尔漏播。",
            },
            enUS = {
                "Added: Theme Rounded corners for panels, buttons and bars (beta).",
                "Added: Action Bars Hide selected bars with a hotkey. Press again to restore their visibility rules.",
                "Added: Chat Alt-click a player or Battle.net friend to invite them to your group.",
                "Added: Mouse Enhancement Hide tooltips in combat, limited to cursor tooltips by default.",
                "Improved: Shopping Assistant Bag stock tooltips now cover shopping lists and recipe materials.",
                "Fixed: Voice Alerts Power Infusion ready alerts could be missed during the global cooldown.",
            },
        },
    },
-- YUI-Notes-Record: v377|mainline|58dcdbf8cc80ee86f941fa32ec4368ebf8cd46f95a32650466a87d025fc60ad7
    {
        version = "v377",
        date = "2026-12-12",
        clients = { "Retail" },
        content = {
            zhCN = {
                "优化：鼠标增强 物品和法术 ID 可分别开关，减少重复显示。",
                "优化：时钟 首领击杀进度单列显示，并用颜色区分完成状态。",
                "修复：监控台 进出载具后增益发光有时无法恢复。",
            },
            enUS = {
                "Improved: Mouse Enhancement Item and spell IDs have separate toggles and appear less often in duplicate.",
                "Improved: Clock Boss kill progress has its own column and is color-coded by completion status.",
                "Fixed: Halo Buff glows sometimes failed to return after entering or leaving a vehicle.",
            },
        },
    },
-- YUI-Notes-Record: v375|mainline|3aeb9638ff3eeae0a9dceca6cec942d7067f48daa992a814ec3dabdeb1930f7d
    {
        version = "v375",
        date = "2026-12-10",
        clients = { "Retail" },
        content = {
            zhCN = {
                "修复：物品条有时不折叠的问题",
            },
            enUS = {
                "Fixed: The item bar flyout sometimes stayed open.",
            },
        },
    },
-- YUI-Notes-Record: v374|mainline|d40162701dca247ab37809fb84dfab975663a3c25b64686e7239cdeed4c34ae1
    {
        version = "v374",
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
-- YUI-Notes-Record: v373|mainline|19e1e8d2a35019307b7bd41b9bd084ab47374d2856b7c0d528b7ace59a38fc26
    {
        version = "v373",
        date = "2026-12-06",
        clients = { "Retail" },
        content = {
            zhCN = {
                "新增双倍经验用完提醒。",
                "小地图声望条显示当前值和目标值。",
                "修复焦点助手在冷却状态不可读时误报打断就绪的问题。",
                "修复伤害统计职业图标换肤在受限状态下可能报错的问题。",
                "修复掷骰框调整位置失败后可能消失的问题。",
            },
            enUS = {
                "Added a notification when rested XP runs out.",
                "The minimap reputation bar now shows current progress and the target amount.",
                "Fixed Focus Helper reporting interrupts as ready when their cooldown status could not be read.",
                "Fixed a possible error when applying class icon skins to damage meters in restricted states.",
                "Fixed the roll window disappearing when a position update failed.",
            },
        },
    },
})
