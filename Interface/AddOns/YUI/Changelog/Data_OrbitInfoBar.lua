-- Generated from Docs/Products/YUI_OrbitInfoBar/CHANGELOG.md; do not edit. Latest 10 versions per client.
local CL = _G.YUI.Changelog
CL:Register("ybar", {
-- YUI-Notes-Record: orbit-147|forever|0a0e3cfc3f3f26ef079912f57791cf65ab241d7da11fe1701b5d180cd865f623
    {
        version = "orbit-147",
        date = "2027-01-01",
        clients = { "Forever" },
        content = {
            zhCN = {
                "新增：爆本统计 仅一张挑战券冷却时，信息条也会显示恢复倒计时。",
            },
            enUS = {
                "Added: Dungeon Lockout shows a countdown on the info bar when just one ticket is on cooldown.",
            },
        },
    },
-- YUI-Notes-Record: orbit-146|forever|7c048245b2188d641d97888ac98996d912cbc496a3bfd9f1e1ad1d7e3153b168
    {
        version = "orbit-146",
        date = "2026-12-30",
        clients = { "Forever" },
        content = {
            zhCN = {
                "新增：信息条 可固定模块宽度，在设计器中预览不同队伍人数下的标记条。",
                "新增：传送 可固定使用背包中的某颗炉石，也可随机选择。",
                "新增：专业 启用专业助手后，可查看就绪数量、剩余时间和缺少的材料。",
                "新增：专业冷却 可从专业菜单选择提醒项目，共享冷却的炼金配方合并计数。",
                "优化：布局编辑器 顶部工具栏可下移，支持按分类筛选、查找框体和搜索锚定对象。",
            },
            enUS = {
                "Added: Info Bar supports fixed module widths and marker bar previews for different group sizes.",
                "Added: Teleports lets you pin a Hearthstone from your bags or choose one at random.",
                "Added: Professions shows ready counts, time remaining and missing materials with Profession Assistant enabled.",
                "Added: Profession Cooldowns let you choose reminders from the menu and count shared transmutation cooldowns once.",
                "Improved: Layout Editor lets you lower the toolbar, filter by category and search frames and anchors.",
            },
        },
    },
-- YUI-Notes-Record: orbit-146|mainline|89858a46f680e08f8820dcc952802c50fa8445f6bf4de66adcb41347af937282
    {
        version = "orbit-146",
        date = "2026-12-30",
        clients = { "Retail" },
        content = {
            zhCN = {
                "新增：信息条 可固定模块宽度，在设计器中预览不同队伍人数下的标记条。",
                "优化：传送 补充可选炉石，未携带普通炉石时也能随机使用已收藏的炉石玩具。",
                "优化：布局编辑器 顶部工具栏可下移，支持按分类筛选、查找框体和搜索锚定对象。",
            },
            enUS = {
                "Added: Info Bar supports fixed module widths and marker bar previews for different group sizes.",
                "Improved: Teleports supports more Hearthstones and can randomize collected toys without a regular Hearthstone.",
                "Improved: Layout Editor lets you lower the toolbar, filter by category and search frames and anchors.",
            },
        },
    },
-- YUI-Notes-Record: orbit-145|mainline|86ad3d8a3eb56e948c84502006d0fe2036def7699e30cbfad2308ceb0aeb825a
-- YUI-Notes-Record: orbit-145|forever|98ed7f6cfd6e2ed06112edeb356b2a017a7dd8eb85d1f7ae62e0cb111f5a38b1
    {
        version = "orbit-145",
        date = "2026-12-25",
        clients = { "Retail", "Forever" },
        content = {
            zhCN = {
                "优化：信息条 改善与新版 Nova 工具箱和信标集合石的兼容性。",
            },
            enUS = {
                "Improved: Orbit Better compatibility with the latest Nova Toolbox and Beacon.",
            },
        },
    },
-- YUI-Notes-Record: orbit-144|forever|8ab814e5cf7260fa4f988d416b66c756f1df8ee390b6fac28c6b5fd51cfea591
    {
        version = "orbit-144",
        date = "2026-12-22",
        clients = { "Forever" },
        content = {
            zhCN = {
                "新增：时钟 深穴常规首领全部击败后，脱战可查看隐藏首领进度。",
                "优化：爆本统计 显示两张挑战券的剩余次数和恢复倒计时，支持自动向小队播报。",
                "修复：爆本统计 重进相同进度不再重复扣券，恢复时间从最后一次正常离本开始计算。",
                "修复：时钟 副本进度提示有时会报错，或在主城出现三列错位。",
                "修复：标记条 战斗中可点击信息条上的标记条按钮展开或收起。",
                "修复：微菜单 点击法术书有时会打开天赋页。",
            },
            enUS = {
                "Added: Clock After clearing all eight regular bosses in The Barrow Deeps, check hidden boss progress out of combat.",
                "Improved: Dungeon Lockout View both tickets and their recovery timers, with optional automatic party announcements.",
                "Fixed: Dungeon Lockout Re-entry no longer costs a second ticket. Recovery starts at the last normal exit.",
                "Fixed: Clock Lockout tooltips could trigger errors or show misaligned columns in cities.",
                "Fixed: Raid Markers The info bar button now toggles the marker bar in combat.",
                "Fixed: Micro Menu Clicking the spellbook could open talents instead.",
            },
        },
    },
-- YUI-Notes-Record: orbit-144|mainline|ebbb60779df0ff1e56825c5779e4d901a688da342bf36f651e03930c2f41e314
    {
        version = "orbit-144",
        date = "2026-12-22",
        clients = { "Retail" },
        content = {
            zhCN = {
                "优化：信息条 鼠标悬停时只高亮当前项目，移开后恢复原有配色。",
                "修复：标记条 战斗中可点击信息条上的标记条按钮展开或收起。",
                "修复：微菜单 点击法术书有时会打开天赋页。",
                "修复：主题外观 刷新进度条样式时可能报错。",
            },
            enUS = {
                "Improved: Info Bar Only the hovered item lights up.",
                "Fixed: Raid Markers Toggle the marker bar in combat.",
                "Fixed: Micro Menu Spellbook could open talents.",
                "Fixed: Theme Refreshing bars could cause errors.",
            },
        },
    },
-- YUI-Notes-Record: orbit-143|forever|e9da6d7e07bbbca259abcacbff53cc89c2273a9ee39f710c48a2fab828e704ac
    {
        version = "orbit-143",
        date = "2026-12-12",
        clients = { "Forever" },
        content = {
            zhCN = {
                "优化：时钟 首领击杀进度单列显示，并用颜色区分完成状态。",
                "优化：集合石 按钮提示会说明点击后打开哪个组队界面。",
            },
            enUS = {
                "Improved: Clock Boss kill progress has its own column and is color-coded by completion status.",
                "Improved: Group Finder The button tooltip shows which group finder opens on click.",
            },
        },
    },
-- YUI-Notes-Record: orbit-143|mainline|aec56dca07b23d2a29b6c831cc59ec4a7fb9878ddfe37caa3080f80fbcc53518
    {
        version = "orbit-143",
        date = "2026-12-12",
        clients = { "Retail" },
        content = {
            zhCN = {
                "优化：时钟 首领击杀进度单列显示，并用颜色区分完成状态。",
                "优化：集合石 按钮提示会说明点击后打开哪个组队界面。",
            },
            enUS = {
                "Improved: Clock Boss kill progress has its own column and is color-coded by completion status.",
                "Improved: Group Finder The button tooltip shows which group finder opens on click.",
            },
        },
    },
-- YUI-Notes-Record: orbit-142|forever|a60362eb739045975dffba71620032b9c4c4e45704d7658322dd0494a66a397a
    {
        version = "orbit-142",
        date = "2026-12-10",
        clients = { "Forever" },
        content = {
            zhCN = {
                "「爆本统计」的小队播报新增 [YUI] 前缀。",
            },
            enUS = {
                "Dungeon Lockout announcements in party chat now start with [YUI].",
            },
        },
    },
-- YUI-Notes-Record: orbit-141|forever|5e2b3ab1046a13203d550a73a2b4b10f8d0e3266547874c01730470bfe7c8a61
    {
        version = "orbit-141",
        date = "2026-12-08",
        clients = { "Forever" },
        content = {
            zhCN = {
                "修复信息条预览绿块，改为展示「爆本统计」。",
            },
            enUS = {
                "Fixed green blocks in the info bar preview and added a Dungeon Lockout example.",
            },
        },
    },
-- YUI-Notes-Record: orbit-140|forever|78086dde7dfca8a258abb380ad78193b2162c02e4b7a702e678cb9491c052eff
    {
        version = "orbit-140",
        date = "2026-12-06",
        clients = { "Forever" },
        content = {
            zhCN = {
                "信息条新增「爆本统计」，显示五人副本的预计剩余次数。",
            },
            enUS = {
                "Added Dungeon Lockout to the info bar to show estimated remaining entries for five-player dungeons.",
            },
        },
    },
-- YUI-Notes-Record: orbit-140|mainline|f2973693753df4bbe2b332c467949487967f4bfedd6ca2b1f55e75df3a8dfe8a
    {
        version = "orbit-140",
        date = "2026-12-06",
        clients = { "Retail" },
        content = {
            zhCN = {
                "更新共用组件，改善与新版 YUI 和 Nova 同时启用时的兼容性。",
            },
            enUS = {
                "Updated shared components for compatibility when used with newer versions of YUI and Nova.",
            },
        },
    },
-- YUI-Notes-Record: orbit-139|forever|65ada4a0b29b2a23d81a5e0eadc1291e877d010f97f2aba026f0136a1013eb1f
    {
        version = "orbit-139",
        date = "2026-12-04",
        clients = { "Forever" },
        content = {
            zhCN = {
                "启用「寻求组队+」后，左键集合石打开组队+，右键打开暴雪组队窗口。",
                "点击传送菜单外即可关闭，达拉然传送仅在学会后显示。",
            },
            enUS = {
                "With Group Finder+ enabled, left-click the group finder button to open Group Finder+ or right-click it to open Blizzard’s group finder.",
                "Click outside to close the teleport menu. Dalaran appears once learned.",
            },
        },
    },
-- YUI-Notes-Record: orbit-139|mainline|3298377669532e05ffa105df6c000a0bcda47c3e45ba33c60f2d950b90a09ceb
    {
        version = "orbit-139",
        date = "2026-12-04",
        clients = { "Retail" },
        content = {
            zhCN = {
                "更新共享组件，改善与新版 YUI 和 Nova 的共存兼容性。",
            },
            enUS = {
                "Updated shared components for compatibility with the new YUI and Nova releases.",
            },
        },
    },
-- YUI-Notes-Record: orbit-138|forever|3fc0fba3414e46d654577c4cafff031167a887c8a1e653044ba65d02eab8a25e
    {
        version = "orbit-138",
        date = "2026-12-01",
        clients = { "Forever" },
        content = {
            zhCN = {
                "好友和公会提示窗重新打开时从顶部显示。",
                "统一营火数量提示中的「拥有」文案。",
            },
            enUS = {
                "Friends and Guild popups start at the top when reopened.",
                "Standardized the owned quantity label for campfire kits.",
            },
        },
    },
-- YUI-Notes-Record: orbit-138|mainline|72c69d416aff3e797161cf8e031b1d957abe28e8fdce90b45a4710e4bca88fc4
    {
        version = "orbit-138",
        date = "2026-12-01",
        clients = { "Retail" },
        content = {
            zhCN = {
                "好友和公会提示窗重新打开时从顶部显示。",
                "统一货币追踪中的「拥有」数量文案。",
            },
            enUS = {
                "Friends and Guild popups start at the top when reopened.",
                "Standardized the owned quantity label in currency tracking.",
            },
        },
    },
-- YUI-Notes-Record: orbit-137|mainline|9627497ce6ebf0c6100f3f75d51c52e905db8465cce4569b6a5cd39c4b6c809d
    {
        version = "orbit-137",
        date = "2026-11-29",
        clients = { "Retail" },
        content = {
            zhCN = {
                "修复鼠标悬停图标时的层级异常。",
            },
            enUS = {
                "Fixed icon layering when hovering.",
            },
        },
    },
-- YUI-Notes-Record: orbit-134|mainline|a1bc0c04e35731231842fb24af74129a723cc86f506aaaf01d107d96e8342751
    {
        version = "orbit-134",
        date = "2026-11-24",
        clients = { "Retail" },
        content = {
            zhCN = {
                "新增「主题外观」，金币提示汇总互通服务器角色。",
                "好友提示显示魔兽角色等级，好友和公会弹层不再遮挡中文选字框。",
            },
            enUS = {
                "Added Theme & Appearance. Gold tooltips include characters on connected realms.",
                "Friends tooltips show WoW character levels, and friends and guild popups stay clear of Chinese input suggestions.",
            },
        },
    },
-- YUI-Notes-Record: orbit-133|mainline|33618eaf52035c40b88cc18257d364c4e0c076d870542f1f2e7b98698f040f2f
    {
        version = "orbit-133",
        date = "2026-11-14",
        clients = { "Retail" },
        content = {
            zhCN = {
                "优化专业等级配色，未满级不再显示为错误色。",
            },
            enUS = {
                "Improved profession-rank colors so ranks below the cap no longer use an error color.",
            },
        },
    },
-- YUI-Notes-Record: orbit-111|wrath|2b300f14fd1614183daf8ae1c3bf98d0830799b283535bb16716d1a8a31da9a4
    {
        version = "orbit-111",
        date = "2026-10-06",
        clients = { "Wrath" },
        content = {
            zhCN = {
                "新增跟随客户端语言的游戏内日志入口。",
                "更新插件图标，优化设置导航对齐。",
            },
            enUS = {
                "Added an in-game release notes entry that follows the client language.",
                "Updated addon icons and improved settings navigation alignment.",
            },
        },
    },
-- YUI-Notes-Record: orbit-110|wrath|9909cc695e2f87a4c927b36c8a327158cddf5fb63088db140f7b7cd8cbfbecad
    {
        version = "orbit-110",
        date = "2026-09-28",
        clients = { "Wrath" },
        content = {
            zhCN = {
                "新增颜色选择器，支持收藏、最近颜色与恢复默认。",
                "完善设置按钮、下拉选项与字体显示，修复按钮文字截断问题。",
            },
            enUS = {
                "Added a color picker with favorites, recent colors and default color restore.",
                "Improved settings buttons, dropdowns and fonts; fixed clipped button text.",
            },
        },
    },
-- YUI-Notes-Record: orbit-109|wrath|19274813081f8ce3452671f68535f6756b2f7d553f4c20a86cb91c7e3a6b45ec
    {
        version = "orbit-109",
        date = "2026-09-23",
        clients = { "Wrath" },
        content = {
            zhCN = {
                "新增设置搜索与主设置窗口缩放。",
                "修复配置方案滚动条和弹窗层级。",
                "同步共享核心与布局编辑修复。",
            },
            enUS = {
                "Added settings search and main settings window scaling.",
                "Fixed configuration scheme scrollbars and dialog layering.",
                "Updated shared Core and layout editing fixes.",
            },
        },
    },
-- YUI-Notes-Record: orbit-108|wrath|be07038562ae4f3635fc207023f9d2de66236a64ee84dee5dd7e1810b02e7b6f
    {
        version = "orbit-108",
        date = "2026-09-19",
        clients = { "Wrath" },
        content = {
            zhCN = {
                "修复耐久、字体与外观设置问题。",
                "优化音频同步，默认关闭，保留已有设置。",
                "更新共享 Core，请同步更新已安装的 YUI 插件。",
            },
            enUS = {
                "Fixed durability, fonts and appearance settings.",
                "Improved audio sync; now off by default, preserving existing settings.",
                "Updated shared Core. Please update all installed YUI addons together.",
            },
        },
    },
-- YUI-Notes-Record: orbit-107|wrath|b623e05ca013775ca1a1756fa3fe15ae04d2247fb499d3cc8e80b2b6d9e4b664
    {
        version = "orbit-107",
        date = "2026-09-19",
        clients = { "Wrath" },
        content = {
            zhCN = {
                "改善配置导入稳定性。",
                "修复配置导入弹窗被设置窗口遮挡的问题。",
            },
            enUS = {
                "Improved configuration import stability.",
                "Fixed import dialogs appearing behind the settings window.",
            },
        },
    },
-- YUI-Notes-Record: orbit-106|wrath|d38d8bcfb30ac42501f8e1ebb7aa2ba7d4c9fd298f7616e089c4e52cac087cff
    {
        version = "orbit-106",
        date = "2026-09-18",
        clients = { "Wrath" },
        content = {
            zhCN = {
                "耐久坐骑：接入统一自动修理服务。",
                "传送助手：使用统一的传送喊话设置与发送逻辑；与 Nova 同时启用时由 Orbit 保存设置，避免重复喊话。",
                "内嵌运行时更新至 YUI Core 13，请同步更新所有已安装的 YUI 插件。",
            },
            enUS = {
                "Durability & Mount: use the shared automatic repair service.",
                "Teleports: use shared announcement settings and sending logic; when used with Nova, Orbit owns the settings and announcements are sent only once.",
                "Updated the embedded runtime to YUI Core 13. Update all installed YUI addons together.",
            },
        },
    },
-- YUI-Notes-Record: orbit-103|wrath|ee89f96f1666914f021b7769eb9d2107a97c826df504be030eeede1ddecd8003
    {
        version = "orbit-103",
        date = "2026-09-04",
        clients = { "Wrath" },
        content = {
            zhCN = {
                "新增【BugSack】模块。",
                "耐久坐骑新增鼠标中键召唤坐骑，默认为【霜壳行者】，可自定义。",
                "天赋专精精简拾取专精文本。",
            },
            enUS = {
                "Added a BugSack module.",
                "Added middle-click mount summoning to Durability & Mount, defaulting to Frostshell Walker and supporting customization.",
                "Simplified the loot-specialization text in Talents.",
            },
        },
    },
-- YUI-Notes-Record: orbit-102|wrath|2faed05642eb6f3702103326299956f81aa4876fba2c007d211aaf418ca4b095
    {
        version = "orbit-102",
        date = "2026-08-29",
        clients = { "Wrath" },
        content = {
            zhCN = {
                "要求 YUI Core 6，避免与携带旧 Core 的其他 YUI 单体插件形成新旧运行时混用。",
                "旧 Core 先加载时会停止 Orbit 并提示更新所有 YUI 插件，不再因缺少新版设置接口而产生 Lua 错误。",
                "与更新后的 Auction Helper 单体同时启用时，共享 Core 6 并正常打开 Orbit 设置页。",
            },
            enUS = {
                "Now requires YUI Core 6 to prevent mixed runtimes when another YUI standalone addon provides an older Core.",
                "When an older Core loads first, Orbit now stops and asks the user to update all YUI addons instead of raising a Lua error from a missing Settings API.",
                "Restored Core 6 sharing and Orbit Settings access when used with the updated standalone Auction Helper.",
            },
        },
    },
-- YUI-Notes-Record: orbit-101|wrath|1110ae9f1064c90bbcdf973a43cd42b6fc9b56d7e01be41b6b155f5bdab0971b
    {
        version = "orbit-101",
        date = "2026-08-23",
        clients = { "Wrath" },
        content = {
            zhCN = {
                "提供可独立安装的顶部与底部信息条，支持模块排序、居中和分组悬停显示。",
                "包含微型菜单、经验声望、专业技能、天赋专精、时间、系统信息、传送助手、货币信息、耐久坐骑、集合石和团队标记 11 个模块。",
                "提供独立设置、配置方案、导入导出、迷你地图按钮和 /ybar 设置命令。",
                "支持 ElvUI、NDui 与集合石相关入口；与完整 YUI 同时启用时由完整 YUI 提供信息条。",
                "Orbit 单体不包含独立角色属性面板。",
            },
            enUS = {
                "Added standalone top and bottom info bars with module ordering, fixed centering, and grouped mouseover visibility.",
                "Included 11 modules: Micro Menu, Experience & Reputation, Professions, Talents, Time, System, Teleports, Currency, Durability & Mount, Meeting Stone, and Raid Markers.",
                "Added standalone settings, profiles, import/export, a minimap button, and the /ybar settings command.",
                "Added integration entry points for ElvUI, NDui, and Meeting Stone; the full YUI suite takes priority when both are enabled.",
                "The standalone Orbit package does not include the separate character stat panel.",
            },
        },
    },
})
