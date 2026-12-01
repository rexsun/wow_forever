-- Generated from Docs/Products/YUI_YHUD/CHANGELOG.md; do not edit. Latest 10 versions per client.
local CL = _G.YUI.Changelog
CL:Register("yhud", {
-- YUI-Notes-Record: halo-124|forever|61e2edc45c44160a61d289bd59b3cf34bdc0f57a087d567c400e4ba466271544
    {
        version = "halo-124",
        date = "2026-12-01",
        clients = { "Forever" },
        content = {
            zhCN = {
                "支持在自身增益缺失时显示监控。",
                "「缺失显示」可限定在战斗或副本场景。",
                "技能图标可仅在冷却中或就绪时显示。",
                "自定义冷却图标以红色提示超出射程，蓝色提示资源不足。",
                "修复技能冷却结束后图标仍褪色的问题。",
                "修复冷却结束闪光未按分组设置生效的问题。",
                "新增法师「极寒之力」预设，施放寒冰护体后开始估算 60 秒倒计时。",
                "「极寒之力」图标可在到期前显示。",
                "「极寒之力」可按剩余时间触发发光。",
                "「极寒之力」新增剩余 10 秒、3 秒和消失时的声音提醒。",
                "「外部增益」预设默认关闭灵魂石复活监控。",
            },
            enUS = {
                "Supported player buff monitors can now appear when the buff is missing.",
                "Missing-buff monitors can be limited to combat or instances.",
                "Spell icons can appear only on cooldown or only when ready.",
                "Custom cooldown icons show red for out of range and blue for insufficient resources.",
                "Fixed spell icons staying faded after cooldown.",
                "Fixed cooldown completion flashes ignoring group settings.",
                "Added the Mage Cold Power preset, which starts an estimated 60-second countdown after casting Ice Barrier.",
                "The Cold Power icon can appear before it expires.",
                "Cold Power can glow at a configurable remaining time.",
                "Added Cold Power sound alerts at 10 seconds, 3 seconds, and when it expires.",
                "The External Buffs preset now leaves Soulstone resurrection tracking off by default.",
            },
        },
    },
-- YUI-Notes-Record: halo-124|mainline|f4770aa1b1a88ec81a1bfc817149e3c740f8276123f15a10033250d98dfc14f6
    {
        version = "halo-124",
        date = "2026-12-01",
        clients = { "Retail" },
        content = {
            zhCN = {
                "支持在自身增益缺失时显示监控。",
                "「缺失显示」可限定在战斗或副本场景。",
                "技能图标可仅在冷却中或就绪时显示。",
                "自定义冷却图标以红色提示超出射程，蓝色提示资源不足。",
                "修复技能冷却结束后图标仍褪色的问题。",
                "修复冷却结束闪光未按分组设置生效的问题。",
            },
            enUS = {
                "Supported player buff monitors can now appear when the buff is missing.",
                "Missing-buff monitors can be limited to combat or instances.",
                "Spell icons can appear only on cooldown or only when ready.",
                "Custom cooldown icons show red for out of range and blue for insufficient resources.",
                "Fixed spell icons staying faded after cooldown.",
                "Fixed cooldown completion flashes ignoring group settings.",
            },
        },
    },
-- YUI-Notes-Record: halo-123|mainline|5987325fe63a4eb92b67fe95bf8e00739b3f3987148969d00a9f3d9b2790e769
-- YUI-Notes-Record: halo-123|forever|6435cf8d60c98d6533b6e0c9191ea722936259bd84379696762b6d0597900e54
    {
        version = "halo-123",
        date = "2026-11-29",
        clients = { "Retail", "Forever" },
        content = {
            zhCN = {
                "更新共享组件，兼容新版 YUI 和 Flare 动作条。",
            },
            enUS = {
                "Updated shared components for compatibility with the new YUI and Flare releases.",
            },
        },
    },
-- YUI-Notes-Record: halo-122|mainline|d93d9b1c7e5708ac041cace93b7b08a7b038970603434e4565fa583a7a4b10bf
    {
        version = "halo-122",
        date = "2026-11-24",
        clients = { "Retail" },
        content = {
            zhCN = {
                "新增吃喝倒计时，可设置倒计时何时显示小数。",
                "新增「主题外观」，优化监控选择器。",
            },
            enUS = {
                "Added food and drink timers and a setting for when countdowns show decimals.",
                "Added Theme & Appearance and improved the monitor picker.",
            },
        },
    },
-- YUI-Notes-Record: halo-122|forever|dc3c4bb3998b1c482b9aed9554e7d9c466cd0d7d7306d9e19f3e08e16a635d58
    {
        version = "halo-122",
        date = "2026-11-24",
        clients = { "Forever" },
        content = {
            zhCN = {
                "新增技能可施放发光和排队攻击高亮。",
                "新增猎人双鹰、漩涡武器和五秒回蓝监控。",
                "恢复圣印预设，优化吃喝、图腾和增益混排与计时。",
                "新增「主题外观」，可设置倒计时何时显示小数。",
            },
            enUS = {
                "Added Spell Usable glow and queued attack highlights.",
                "Added tracking for Hunter hawks, Maelstrom Weapon, and the five-second mana rule.",
                "Restored Seal presets and improved mixed layouts and timers for food, drink, totems, and buffs.",
                "Added Theme & Appearance and a setting for when countdowns show decimals.",
            },
        },
    },
-- YUI-Notes-Record: halo-121|mainline|28f4dacfd4e05342432dbd7cccbdf99f0edade4d69ad7aa0e8a9083ab3b381d5
-- YUI-Notes-Record: halo-121|forever|589f3a87a9be828fb2988b1087a570a2a7fe430aee3231cb17215136d2a7f214
    {
        version = "halo-121",
        date = "2026-11-14",
        clients = { "Retail", "Forever" },
        content = {
            zhCN = {
                "适配新版 YUI 系列插件。",
            },
            enUS = {
                "Updated compatibility with newer YUI addons.",
            },
        },
    },
-- YUI-Notes-Record: halo-120|mainline|3537a178d10c43cae0fa254b98d7945f17ff906fa9499f1779106af8a27afe4c
    {
        version = "halo-120",
        date = "2026-11-13",
        clients = { "Retail" },
        content = {
            zhCN = {
                "光环监控支持按可读取的层数匹配发光规则。",
                "修复发光规则取色时选择器意外关闭。",
            },
            enUS = {
                "Aura monitors now match glow rules against readable stack counts.",
                "Fixed the color picker closing unexpectedly while editing glow rules.",
            },
        },
    },
-- YUI-Notes-Record: halo-120|forever|65f2cb7499898ce5b6c73ab203a623387f530a850d88b59cbe425b93e686412e
    {
        version = "halo-120",
        date = "2026-11-13",
        clients = { "Forever" },
        content = {
            zhCN = {
                "光环监控支持按可读取的层数匹配发光规则。",
                "修复奥术冲击增益监控的层数和倒计时显示。",
                "修复发光规则取色时选择器意外关闭。",
            },
            enUS = {
                "Aura monitors now match glow rules against readable stack counts.",
                "Fixed stack counts and countdowns for Arcane Blast buff monitoring.",
                "Fixed the color picker closing unexpectedly while editing glow rules.",
            },
        },
    },
-- YUI-Notes-Record: halo-119|mainline|ba2763fa2e5cb215c0c433457fd5ab1ac39476f782660fb0b3087b8bc3004702
-- YUI-Notes-Record: halo-119|forever|03e8ffe81800c063af0b1a9fbf6a232d2a6dfeb86e8ecae759eae2ddc29e929b
    {
        version = "halo-119",
        date = "2026-11-12",
        clients = { "Retail", "Forever" },
        content = {
            zhCN = {
                "适配新版 YUI 系列插件。",
            },
            enUS = {
                "Updated compatibility with newer YUI addons.",
            },
        },
    },
-- YUI-Notes-Record: halo-118|mainline|5fbcb22341877fc1e2a21ee9b2cdc222ec84217845edcb0a0a4fa44640c6c5b8
    {
        version = "halo-118",
        date = "2026-11-11",
        clients = { "Retail" },
        content = {
            zhCN = {
                "添加监控的入口改为“自身增益、目标减益、施法计时”。",
                "添加监控的选择面板会为长名称调整排列，避免文字重叠。",
                "修复首次登录时，部分已学技能监控不显示。",
                "修复计时条旁的图标套用皮肤后大小异常。",
                "修复切换形态后的监控遮挡顺序和发光异常。",
            },
            enUS = {
                "The monitor picker now shows Self Buff, Target Debuff, and Cast Timer.",
                "The monitor picker gives long labels more room to prevent overlaps.",
                "Fixed some learned-skill monitors not appearing after login.",
                "Fixed incorrect sizes for skinned icons next to bars.",
                "Fixed monitor stacking and glow issues after changing forms.",
            },
        },
    },
-- YUI-Notes-Record: halo-118|forever|ba732b7e54d46a007eb6dc7d2d50982e8a2905d10638b551a2804c69bfeb894a
    {
        version = "halo-118",
        date = "2026-11-11",
        clients = { "Forever" },
        content = {
            zhCN = {
                "添加监控的入口改为“自身增益、目标减益、施法计时”。",
                "添加监控的选择面板会为长名称调整排列，避免文字重叠。",
                "修复计时条旁的图标套用皮肤后大小异常。",
                "修复切换形态后的监控遮挡顺序和发光异常。",
            },
            enUS = {
                "The monitor picker now shows Self Buff, Target Debuff, and Cast Timer.",
                "The monitor picker gives long labels more room to prevent overlaps.",
                "Fixed incorrect sizes for skinned icons next to bars.",
                "Fixed monitor stacking and glow issues after changing forms.",
            },
        },
    },
-- YUI-Notes-Record: halo-117|mainline|9c7562bbfc3ba4af518cb2d5b55dd724b51e5904b7660cd8262e5aa225341a07
    {
        version = "halo-117",
        date = "2026-11-09",
        clients = { "Retail" },
        content = {
            zhCN = {
                "同步共享核心，兼容新版 YUI 系列插件。",
            },
            enUS = {
                "Updated the shared core for compatibility with newer YUI addons.",
            },
        },
    },
-- YUI-Notes-Record: halo-117|forever|ec41c9ec9dff972a5694df5f8ea1d3841f767d4e04caadf9f3ec1d6ff24f5fee
    {
        version = "halo-117",
        date = "2026-11-09",
        clients = { "Forever" },
        content = {
            zhCN = {
                "圣印预设扩展至七类圣印的各等级，图标与剩余时间跟随当前圣印。",
                "同步共享核心，兼容新版 YUI 系列插件。",
            },
            enUS = {
                "Expanded the Seals preset to all ranks of seven seal types, with icons and remaining time following the active seal.",
                "Updated the shared core for compatibility with newer YUI addons.",
            },
        },
    },
-- YUI-Notes-Record: halo-116|mainline|ddfaef78487e08a1539efc7e90b747a2fc083b5b4e5313285aa13c91487237ab
    {
        version = "halo-116",
        date = "2026-11-06",
        clients = { "Retail" },
        content = {
            zhCN = {
                "修复目标光环结束时监控可能报错的问题。",
            },
            enUS = {
                "Fixed possible monitor errors when a target aura expires.",
            },
        },
    },
-- YUI-Notes-Record: halo-116|forever|d923388196b3fecfc780a8cc6cb957c44a1825ba5ef65f65e022398177ea6d1e
    {
        version = "halo-116",
        date = "2026-11-06",
        clients = { "Forever" },
        content = {
            zhCN = {
                "补全无限服正义圣印 1–8 级监控，并保留已有的自定义图标和条目。",
                "修复目标光环结束时监控可能报错的问题。",
            },
            enUS = {
                "Added complete rank 1–8 Seal of Righteousness monitoring on Forever while preserving existing custom icons and entries.",
                "Fixed possible monitor errors when a target aura expires.",
            },
        },
    },
-- YUI-Notes-Record: halo-115|mainline|e35d071b93b9d1f81f9839b8cb87ec1f87929b61041a2c2d0562c02341efeb41
    {
        version = "halo-115",
        date = "2026-11-05",
        clients = { "Retail" },
        content = {
            zhCN = {
                "修复连击点重新显示时残留旧填充。",
            },
            enUS = {
                "Fixed stale combo-point fills when the display reappears.",
            },
        },
    },
-- YUI-Notes-Record: halo-115|forever|2e2c6ed14579e8526d4abbbcc6fb278980d427e3d962400252cdb64642e299c0
    {
        version = "halo-115",
        date = "2026-11-05",
        clients = { "Forever" },
        content = {
            zhCN = {
                "远程计时器新增射击停步提示。",
                "修复连击点重新显示时残留旧填充。",
            },
            enUS = {
                "Added a stop-moving cue to ranged swing timers.",
                "Fixed stale combo-point fills when the display reappears.",
            },
        },
    },
})
