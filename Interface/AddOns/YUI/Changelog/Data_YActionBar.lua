-- Generated from Docs/Products/YUI_YActionBar/CHANGELOG.md; do not edit. Latest 10 versions per client.
local CL = _G.YUI.Changelog
CL:Register("yactionbar", {
-- YUI-Notes-Record: yactionbar-128|forever|3c65332a7380ab7b7d985b377c3aba4e38cb979da5247b6c5afd0582b45f404c
    {
        version = "yactionbar-128",
        date = "2026-12-30",
        clients = { "Forever" },
        content = {
            zhCN = {
                "新增：职业条 猎人可切换追踪，右键取消当前猎人追踪。",
                "新增：职业条 可为主副手选择武器油、磨刀石或平衡石，并查看强化剩余时间。",
                "新增：装备条 根据所在区域或当前目标提示更换饰品，可设为仅团本提醒。",
                "优化：消耗品条 显示药剂剩余时间，可隐藏职业条已显示的武器强化。",
                "新增：物品条 消耗品和装备可分别设置展开方向与按钮大小。",
                "新增：装备条 可分别设置装备方案名称和饰品装等的字体、位置和颜色。",
                "优化：布局编辑器 可按名称或分类查找动作条和锚定对象，工具栏可让出屏幕顶部。",
                "修复：职业条 未学会双持时可能显示不适用的副手强化。",
            },
            enUS = {
                "Added: Class Bar lets hunters switch tracking and right-click to cancel it.",
                "Added: Class Bar lets you select oils, sharpening stones or weightstones for each weapon and check buff timers.",
                "Added: Equipment Bar suggests trinket swaps for your location or target, with a raids-only option.",
                "Improved: Consumables Bar shows elixir timers and can hide weapon buffs already on the Class Bar.",
                "Added: Item Bars let you set flyout direction and button size separately for consumables and gear.",
                "Added: Equipment Bar lets you style and position gear set names and trinket item levels separately.",
                "Improved: Layout Editor lets you search bars and anchors by name or category and move the toolbar out of the way.",
                "Fixed: Class Bar could offer off-hand weapon buffs before you learned Dual Wield.",
            },
        },
    },
-- YUI-Notes-Record: yactionbar-128|mainline|b90c377cce65681d8202a6fd3ed7c9bc71feebffe052c4aef9135baae4b540b8
    {
        version = "yactionbar-128",
        date = "2026-12-30",
        clients = { "Retail" },
        content = {
            zhCN = {
                "优化：布局编辑器 可按名称或分类查找动作条和锚定对象，工具栏可让出屏幕顶部。",
                "修复：外观设置 材质选择未生效时，预览与实际效果不一致。",
            },
            enUS = {
                "Improved: Layout Editor lets you search bars and anchors by name or category and move the toolbar out of the way.",
                "Fixed: Appearance could preview a texture even when the selection did not take effect.",
            },
        },
    },
-- YUI-Notes-Record: yactionbar-127|forever|90263ccec106f7a402f8940826203f87bd95641930de9b66842c3be668631177
    {
        version = "yactionbar-127",
        date = "2026-12-25",
        clients = { "Forever" },
        content = {
            zhCN = {
                "新增：动作条 自动添加新学会的主动技能，跳过职业条已有技能。",
                "新增：任务与营火 「广阔天地」任务支持坐下按钮和操作提示。",
                "修复：姿态条 新学的姿态可能显示空白图标。",
            },
            enUS = {
                "Added: Action Bars New active spells fill empty slots unless on a class bar.",
                "Added: Quests & Campfire A Sit button and instructions for The Great Outdoors.",
                "Fixed: Stance Bar New stances could appear without icons.",
            },
        },
    },
-- YUI-Notes-Record: yactionbar-127|mainline|68186b03e2802858ed74a809de84754ea07acae12624829069f23a63ce31ce99
    {
        version = "yactionbar-127",
        date = "2026-12-25",
        clients = { "Retail" },
        content = {
            zhCN = {
                "修复：姿态条 新学的姿态可能显示空白图标。",
            },
            enUS = {
                "Fixed: Stance Bar New stances could appear without icons.",
            },
        },
    },
-- YUI-Notes-Record: yactionbar-126|forever|128958b00a5fe8a1f960abf6fba37dccc9254a04750ce2976a13887e4494f111
    {
        version = "yactionbar-126",
        date = "2026-12-22",
        clients = { "Forever" },
        content = {
            zhCN = {
                "新增：动作条 可用快捷键隐藏选中的动作条，再按恢复原有显示规则，战斗中也能切换。",
                "新增：动作条 猎豹形态使用潜行时可切换到第 8 页，默认关闭。",
                "新增：主题外观 支持为面板、按钮和进度条启用圆角（测试版）。",
                "优化：动作条 减少技能冷却和物品状态变化时的重复刷新。",
                "修复：动作条 拖放 GSE 序列后，按钮可正常点击。",
                "修复：主题外观 刷新进度条样式时可能报错。",
            },
            enUS = {
                "Added: Action Bars Toggle selected bars with a hotkey in combat. Press again to restore visibility rules.",
                "Added: Action Bars Optionally switch to page 8 when using Prowl in Cat Form. Off by default.",
                "Added: Theme Rounded panels, buttons and bars (beta).",
                "Improved: Action Bars Fewer updates on cooldown and item changes.",
                "Fixed: Action Bars GSE sequences can be dragged onto buttons, which remain clickable afterward.",
                "Fixed: Theme Refreshing bars could cause errors.",
            },
        },
    },
-- YUI-Notes-Record: yactionbar-126|mainline|b92c968dd3889ed8280013bd89abdf4db213e5507febffed40ece4cb60b94aec
    {
        version = "yactionbar-126",
        date = "2026-12-22",
        clients = { "Retail" },
        content = {
            zhCN = {
                "新增：动作条 可用快捷键隐藏选中的动作条，再按恢复原有显示规则，战斗中也能切换。",
                "新增：主题外观 支持为面板、按钮和进度条启用圆角（测试版）。",
                "优化：动作条 减少技能冷却和物品状态变化时的重复刷新。",
                "修复：主题外观 刷新进度条样式时可能报错。",
            },
            enUS = {
                "Added: Action Bars Toggle selected bars with a hotkey in combat. Press again to restore visibility rules.",
                "Added: Theme Rounded panels, buttons and bars (beta).",
                "Improved: Action Bars Fewer updates on cooldown and item changes.",
                "Fixed: Theme Refreshing bars could cause errors.",
            },
        },
    },
-- YUI-Notes-Record: yactionbar-125|forever|69958d64d5a8d9c007d19967f9870ae5a6f06b33fc29d7718df6496253fd72d4
    {
        version = "yactionbar-125",
        date = "2026-12-12",
        clients = { "Forever" },
        content = {
            zhCN = {
                "修复：任务物品 到达「救死扶伤」任务地点后，急救绷带有时不显示在动作条上。",
            },
            enUS = {
                "Fixed: Quest Items The Triage bandage sometimes failed to appear on the action bar at the quest location.",
            },
        },
    },
-- YUI-Notes-Record: yactionbar-124|forever|336368fd902e277241e3815a225be3f6bdbb84f3112ce722bb457aa6f3d526c9
    {
        version = "yactionbar-124",
        date = "2026-12-10",
        clients = { "Forever" },
        content = {
            zhCN = {
                "增强：任务与营火更多的设施按钮",
                "修复：切天赋时不再自动升级低级技能",
                "修复：物品条有时不折叠的问题",
            },
            enUS = {
                "Enhanced: Added more facility buttons to Quests & Campfire.",
                "Fixed: Switching talents no longer automatically upgrades lower-rank spells.",
                "Fixed: The item bar flyout sometimes stayed open.",
            },
        },
    },
-- YUI-Notes-Record: yactionbar-124|mainline|719d3f7c598804a8e32516c5a7c9cd0e969fb53d67191ef3609ea4d7383eef46
    {
        version = "yactionbar-124",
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
-- YUI-Notes-Record: yactionbar-123|forever|671da73e774703f18902302c5d966dd77448775e8714c2abad82c67b162d03fd
    {
        version = "yactionbar-123",
        date = "2026-12-06",
        clients = { "Forever" },
        content = {
            zhCN = {
                "修复部分任务道具到达指定地点后仍未出现在动作条的问题。",
                "修复物品展开列表被监控台挡住、无法点击的问题。",
            },
            enUS = {
                "Fixed some quest items failing to appear on the action bar upon reaching the required location.",
                "Fixed item flyouts becoming unclickable when covered by the monitor.",
            },
        },
    },
-- YUI-Notes-Record: yactionbar-123|mainline|10c92226d7652b73363b179708206ec31ac360d24bc662e23732c5a77c7e0cd7
    {
        version = "yactionbar-123",
        date = "2026-12-06",
        clients = { "Retail" },
        content = {
            zhCN = {
                "修复物品展开列表被监控台挡住、无法点击的问题。",
            },
            enUS = {
                "Fixed item flyouts becoming unclickable when covered by the monitor.",
            },
        },
    },
-- YUI-Notes-Record: yactionbar-122|forever|c1a5e497e7c7f6ce0fb725134c70b8694bfb7afd0fac0dea9af1707b8ee14a09
    {
        version = "yactionbar-122",
        date = "2026-12-04",
        clients = { "Forever" },
        content = {
            zhCN = {
                "优化物品候选和饰品提示，修复复活后消耗品条不显示。",
                "修复载具退出按钮显隐时，同组按钮未重新排列的问题。",
            },
            enUS = {
                "Improved item flyouts and trinket tooltips. Fixed the consumables bar after resurrection.",
                "Fixed grouped buttons failing to rearrange when the vehicle exit button appears or disappears.",
            },
        },
    },
-- YUI-Notes-Record: yactionbar-122|mainline|fb852dee84bf16fad4cd1ce2900b74a950c51f2f4ee9121b05646fbd34a173b3
    {
        version = "yactionbar-122",
        date = "2026-12-04",
        clients = { "Retail" },
        content = {
            zhCN = {
                "修复载具退出按钮显隐时，同组按钮未重新排列的问题。",
            },
            enUS = {
                "Fixed grouped buttons failing to rearrange when the vehicle exit button appears or disappears.",
            },
        },
    },
-- YUI-Notes-Record: yactionbar-121|forever|efb8572fca44e454697377a24b55e322d37ccfc4066b098770ae9e0e2bb889f2
    {
        version = "yactionbar-121",
        date = "2026-12-01",
        clients = { "Forever" },
        content = {
            zhCN = {
                "猎人职业条新增弹药余量和低弹药提醒，提醒阈值可调。",
                "猎人职业条设置可预览和排序未学的守护。",
                "弹药预览使用与实际动作条一致的像素警示。",
                "术士职业条新增灵魂链接按钮和状态提醒。",
                "消耗品条新增默认开启的绷带按钮。",
                "消耗品条新增可选的饮水按钮，右键可吃喝。",
                "修复空的饰品与装备管理条占用布局空间的问题。",
                "修复消耗品展开列表被其他动作条元素遮挡的问题。",
                "统一物品提示和职业工具中的「拥有」数量文案。",
                "战斗中锁定设置侧栏的 Flare 开关。",
            },
            enUS = {
                "The Hunter class bar now shows remaining ammo and warns at a configurable low-ammo threshold.",
                "Hunter class bar settings can preview and reorder unlearned Aspects.",
                "The ammo preview uses the same pixel glow as the live action bar.",
                "The Warlock class bar adds a Soul Link button and status alerts.",
                "Added a Bandage button to the Consumables bar, enabled by default.",
                "Added an optional Drink button to the Consumables bar. Right-click it to eat and drink.",
                "Fixed an empty Trinkets & Gear bar still taking up layout space.",
                "Fixed the consumables flyout being covered by other action bar elements.",
                "Standardized the owned quantity label in item and class tool tooltips.",
                "The Flare sidebar toggle is locked in combat.",
            },
        },
    },
-- YUI-Notes-Record: yactionbar-121|mainline|5ba99ef3e00b542ac10b2a13f622e627ea0cc48c8026cd71ec6f73f89dbafe93
    {
        version = "yactionbar-121",
        date = "2026-12-01",
        clients = { "Retail" },
        content = {
            zhCN = {
                "战斗中锁定设置侧栏的 Flare 开关。",
                "更新共享组件，改善与新版 YUI 和 Halo 的共存兼容性。",
            },
            enUS = {
                "The Flare sidebar toggle is locked in combat.",
                "Updated shared components for compatibility with the new YUI and Halo releases.",
            },
        },
    },
-- YUI-Notes-Record: yactionbar-120|mainline|c1396550c02188ca3b9e76e0862bed632d301abb0fe7c8155afdb8b0b3e5770a
    {
        version = "yactionbar-120",
        date = "2026-11-29",
        clients = { "Retail" },
        content = {
            zhCN = {
                "新增「主题外观」。",
                "键位设置移到设置顶栏。",
                "修复宠物条键位、姿态按钮和载具退出按钮异常。",
                "修复换角色后方案漏应用，以及停用动作条时的翻页状态清理。",
            },
            enUS = {
                "Added theme and appearance settings.",
                "Moved keybindings to the settings header.",
                "Fixed issues with pet bar keybindings, stance buttons, and the Leave Vehicle button.",
                "Fixed missing preset application after switching characters and paging state cleanup when disabling Flare.",
            },
        },
    },
-- YUI-Notes-Record: yactionbar-120|forever|9c07bccf3a821b4631c0267a6ae6d8a77adb9ae721d4e946c6763ebc74bb54e1
    {
        version = "yactionbar-120",
        date = "2026-11-29",
        clients = { "Forever" },
        content = {
            zhCN = {
                "新增消耗品条和饰品与装备管理条。",
                "职业工具覆盖九个职业，包含圣骑士团队祝福、猎人强击光环和术士夜魔召唤。",
                "新增「主题外观」，布局编辑可调整其他职业的工具条。",
                "键位设置移到设置顶栏。",
                "显示武器消耗品计时，并改善任务物品识别和职业技能等级判断。",
            },
            enUS = {
                "Added Consumables and Trinkets & Gear bars.",
                "Class tools cover all nine classes, including Paladin group blessings, Hunter Trueshot Aura, and Warlock Summon Incubus.",
                "Added theme and appearance settings. Layout editing can position other classes' toolbars.",
                "Moved keybindings to the settings header.",
                "Added weapon consumable timers and improved quest item detection and class spell rank selection.",
            },
        },
    },
-- YUI-Notes-Record: yactionbar-119|mainline|a58052a3318f749d2d1820babe4783cd81f1f928e741a1fd09ce691d32df2239
    {
        version = "yactionbar-119",
        date = "2026-11-14",
        clients = { "Retail" },
        content = {
            zhCN = {
                "适配新版 YUI 系列插件。",
            },
            enUS = {
                "Updated compatibility with newer YUI addons.",
            },
        },
    },
-- YUI-Notes-Record: yactionbar-119|forever|fdf0b12771bedb03b6d2a771db2105ef8288b0b469a02d2b68659843e53831cf
    {
        version = "yactionbar-119",
        date = "2026-11-14",
        clients = { "Forever" },
        content = {
            zhCN = {
                "修复法师智力与护甲增益图标在战斗中的彩色与灰色显示。",
                "修复营火限制图标在战斗中消失或移除后残留的问题。",
            },
            enUS = {
                "Fixed colored and grayscale displays of Mage Intellect and armor buff icons in combat.",
                "Fixed campfire-restriction icons disappearing in combat or lingering after removal.",
            },
        },
    },
-- YUI-Notes-Record: yactionbar-118|mainline|7a644f1dff492ea5df5b6674d93126401304c95d46cbd8539c6a786d9514769a
    {
        version = "yactionbar-118",
        date = "2026-11-13",
        clients = { "Retail" },
        content = {
            zhCN = {
                "修复动作条图标偶尔消失或残留旧图标的问题。",
                "修复技能变化后宏名称和冷却显示未及时同步的问题。",
            },
            enUS = {
                "Fixed action bar icons occasionally disappearing or displaying an outdated image.",
                "Fixed macro names and cooldown displays failing to update when actions change.",
            },
        },
    },
-- YUI-Notes-Record: yactionbar-101|wrath|042d100898b54863506af8fdca6054cf92e8f13e7932d1cb73290690a9d38df8
    {
        version = "yactionbar-101",
        date = "2026-10-06",
        clients = { "Wrath" },
        content = {
            zhCN = {
                "新增按钮形状阴影与背景颜色设置。",
                "预览显示实际动作槽，修复切换按钮形状后的尺寸问题。",
                "修复姿态冷却显示及冷却结束后的灰色残留。",
                "滚轮快捷键缩写统一为 MU、MD。",
                "新增跟随客户端语言的游戏内日志入口，更新插件图标并优化设置导航对齐。",
            },
            enUS = {
                "Added shape-matched button shadows and configurable background colors.",
                "Previews now show actual action slots; fixed sizing when switching button shapes.",
                "Fixed stance cooldown display and gray icons after cooldowns ended.",
                "Shortened mouse wheel binding labels to MU and MD.",
                "Added an in-game release notes entry that follows the client language; updated addon icons and settings navigation alignment.",
            },
        },
    },
-- YUI-Notes-Record: yactionbar-100|wrath|b178bb0e631b05475313c146b39e3c14d94c9401e5c105ed0dabfbb0ce3f68e0
    {
        version = "yactionbar-100",
        date = "2026-10-05",
        clients = { "Wrath" },
        content = {
            zhCN = {
                "完善通用设置按钮、下拉选项与字体显示。",
            },
            enUS = {
                "Improved shared settings buttons, dropdowns and font rendering.",
            },
        },
    },
})
