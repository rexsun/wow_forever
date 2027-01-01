-- Generated from Docs/Products/YUI_YHUD/CHANGELOG.md; do not edit. Latest 10 versions per client.
local CL = _G.YUI.Changelog
CL:Register("yhud", {
-- YUI-Notes-Record: halo-132|forever|dfff697b1c8a5f611111aef87e6e19d69638c9ddec80fb66af12f2334712cf6a
    {
        version = "halo-132",
        date = "2027-01-01",
        clients = { "Forever" },
        content = {
            zhCN = {
                "新增：语音选择器 「副本应对」新增 7 句可选口令，包括「全团移动」「抬团血」和「快防恐」。",
                "优化：副本监控 调整部分首领技能的倒计时和语音提醒。",
                "修改：副本设置 默认开启提前语音，可在副本设置底部关闭。",
                "修复：战场监控 开门后原生和 Halo 计分栏可能同时消失。",
            },
            enUS = {
                "Added: Voice Picker offers 7 new Encounter calls, including “Everyone, move”, “Heal the raid” and “Use fear protection now”.",
                "Improved: Raid Monitor adjusts countdowns and voice alerts for several boss abilities.",
                "Changed: Raid settings enable advance calls by default. You can turn them off at the bottom of Raid settings.",
                "Fixed: Battleground Monitor could hide both the default and Halo score bars after the gates opened.",
            },
        },
    },
-- YUI-Notes-Record: halo-132|mainline|6dec798ca1ad801ee4d1965048b7836276e54b92d74f025dd94d7b489e57b0cd
    {
        version = "halo-132",
        date = "2027-01-01",
        clients = { "Retail" },
        content = {
            zhCN = {
                "新增：语音选择器 「副本应对」新增 7 句可选口令，包括「全团移动」「抬团血」和「快防恐」。",
            },
            enUS = {
                "Added: Voice Picker offers 7 new Encounter calls, including “Everyone, move”, “Heal the raid” and “Use fear protection now”.",
            },
        },
    },
-- YUI-Notes-Record: halo-131|forever|a1588b72b401da9d3b52271b110bf90371b3f191fed82bb36149bbf33a1a522f
    {
        version = "halo-131",
        date = "2026-12-30",
        clients = { "Forever" },
        content = {
            zhCN = {
                "修改：默认语音包 全部 625 份录音换为言汐 2.0，保留原有选音。",
                "新增：语音选择器 可在「副本应对」中按走位、分摊、打断等八类查找口令。",
                "新增：战场监控 支持阿拉希、战歌、奥山和暗矛群岛，默认开启。",
                "新增：战场信息 可预览各战场的计分栏和目标状态，关闭美化后保留原生计分栏。",
                "新增：胜负预测 阿拉希和暗矛群岛可按当前比分和已控制据点估算胜负。",
                "新增：战场计时 可分别设置据点争夺、旗帜、复活、奥山召唤和开门倒计时。",
                "新增：计时条 首领时间轴和战场计时可选经典横条、满幅流光或分层细条。",
                "优化：监控台 可在同一行切换模块和控制各模块开关。",
                "优化：布局编辑器 可按分类查找框体和锚定对象，直接调整副本与战场监控位置。",
                "优化：首领时间轴 校准海加尔峰、深穴和奥妮克希亚的转阶段与多轮技能预警。",
                "优化：深穴 队友被水泡困住或结茧时，提醒输出职业及时救人。",
                "优化：首领时间轴 开启平滑排序后，技能插入或到期时其他计时条平滑移位。",
                "优化：施法点名 目标姓名两侧显示技能图标，点到自己时突出显示「点你！」。",
                "修改：奥妮克希亚 火球术确认点名自己时才播放一次短提示音。",
                "优化：副本语音 调整多条提醒同时触发时的播报顺序，优先提示紧急机制。",
                "修复：副本监控 部分首领技能的语音提醒可能漏报。",
            },
            enUS = {
                "Changed: Default Voice Pack replaces all 625 recordings with Yanxi 2.0 and keeps your voice selections.",
                "Added: Voice Picker groups encounter calls into eight categories, including movement, soaking, interrupts and tank swaps.",
                "Added: Battleground Monitor is on by default for Arathi Basin, Warsong Gulch, Alterac Valley and the Darkspear Islands.",
                "Added: Battleground Info previews scores and objectives for each map. Turn off styling to keep the default scoreboard.",
                "Added: Battleground predictions use current scores and controlled bases in Arathi Basin and the Darkspear Islands.",
                "Added: Battleground Timers offer separate controls for bases, flags, respawns, Alterac Valley summons and gate countdowns.",
                "Added: Timers offer classic, full-width gradient and slim stacked bars for boss timelines and battlegrounds.",
                "Improved: Halo groups module tabs and their on/off switches in one row.",
                "Improved: Layout Editor lets you find frames and anchors by category and move raid and battleground monitors.",
                "Improved: Boss Timeline refines phase and repeat warnings in Hyjal Summit, The Barrow Deeps and Onyxia’s Lair.",
                "Improved: DPS players get rescue calls when allies are trapped in bubbles or cocoons in The Barrow Deeps.",
                "Improved: Boss Timeline can slide existing bars into place as abilities appear or expire.",
                "Improved: Target alerts show spell icons beside the target’s name and highlight when you are targeted.",
                "Changed: Onyxia’s Fireball plays a single short alert only when you are the confirmed target.",
                "Improved: Raid voice alerts prioritize urgent mechanics when multiple warnings trigger together.",
                "Fixed: Raid Monitor could miss voice alerts for some boss abilities.",
            },
        },
    },
-- YUI-Notes-Record: halo-131|mainline|59e0e9ba14d5f9415f524c637fd73ef9b5193fd28b0970b4c496c44d68fda9ac
    {
        version = "halo-131",
        date = "2026-12-30",
        clients = { "Retail" },
        content = {
            zhCN = {
                "修改：默认语音包 全部 625 份录音换为言汐 2.0，保留原有选音。",
                "新增：语音选择器 可在「副本应对」中按走位、分摊、打断等八类查找口令。",
                "优化：监控台 可在同一行切换模块和控制各模块开关。",
                "优化：布局编辑器 顶部工具栏可下移，支持按分类筛选、查找框体和搜索锚定对象。",
                "修复：监控台 保存方案时可能覆盖未改动的暴雪冷却分类。",
                "修复：外观设置 材质选择未生效时，预览与实际效果不一致。",
            },
            enUS = {
                "Changed: Default Voice Pack replaces all 625 recordings with Yanxi 2.0 and keeps your voice selections.",
                "Added: Voice Picker groups encounter calls into eight categories, including movement, soaking, interrupts and tank swaps.",
                "Improved: Halo groups module tabs and their on/off switches in one row.",
                "Improved: Layout Editor lets you lower the toolbar, filter by category and search frames and anchors.",
                "Fixed: Halo could overwrite unchanged Blizzard cooldown categories when saving a profile.",
                "Fixed: Appearance could preview a texture even when the selection did not take effect.",
            },
        },
    },
-- YUI-Notes-Record: halo-130|forever|d2eac517bd08ad76b841aae84238e4a3b2452b9ea570c6709c851e253752253e
    {
        version = "halo-130",
        date = "2026-12-25",
        clients = { "Forever" },
        content = {
            zhCN = {
                "新增：海加尔峰 女猎手的「月神之怒」施法提醒。",
                "优化：首领时间轴 校准转阶段和连续施法的倒计时。",
                "优化：副本监控 倒地后仍可查看全团提醒，改善战复后的个人和换坦提醒。",
                "修复：副本监控 切换目标后可能遗漏施法目标提示。",
                "修复：深穴 索尼娅的「笼罩之影」偶尔误报。",
            },
            enUS = {
                "Added: Hyjal Summit Cast alerts for the huntresses’ Lunar Rage.",
                "Improved: Boss Timeline Adjusted timers for phase changes and consecutive casts.",
                "Improved: Raid Monitors Keep raid-wide alerts while dead and improve personal and tank swap alerts after a battle resurrection.",
                "Fixed: Raid Monitors Switching targets could hide the target of a cast.",
                "Fixed: The Barrow Deeps False alerts for Sonya’s Enveloping Shadows.",
            },
        },
    },
-- YUI-Notes-Record: halo-130|mainline|1edb9ad059296dedefaddb67515650903c9f974675194df3c5ab926dfb4f85e4
    {
        version = "halo-130",
        date = "2026-12-25",
        clients = { "Retail" },
        content = {
            zhCN = {
                "优化：监控台 改善与新版 Nova 工具箱的兼容性。",
            },
            enUS = {
                "Improved: Halo Better compatibility with the latest Nova Toolbox.",
            },
        },
    },
-- YUI-Notes-Record: halo-129|forever|78bf37d40708048f2850e6c103c7abb2528d6b9c54196451969ebb55d4a2843d
    {
        version = "halo-129",
        date = "2026-12-22",
        clients = { "Forever" },
        content = {
            zhCN = {
                "新增：副本监控 支持海加尔峰、奥妮克希亚的巢穴和深穴，含隐藏首领翁布里诺斯。测试版默认关闭。",
                "新增：机制提醒 可按机制选择大字、小字和语音，部分技能支持提前倒计时。",
                "新增：施法点名 可突出本人或只看本人，加载 DBM 或 BigWigs 时默认隐藏点名文字。",
                "新增：首领时间轴 可用进度条或竖轴查看技能计时，支持全屏预览。",
                "新增：副本反馈 输入 /yboss 查看战斗记录并扫码反馈。",
                "新增：监控台 可调整计时条和资源条的圆角位置与半径。",
                "修复：监控台 寒冰护体冷却结束后图标有时再次变灰。",
            },
            enUS = {
                "Added: Raid Monitors Hyjal Summit, Onyxia’s Lair and The Barrow Deeps, including Umbrinoth. Beta off by default.",
                "Added: Alerts Text size, voice cues and advance countdowns per mechanic.",
                "Added: Cast Targets Highlight or show only yourself. Names hidden by default with DBM or BigWigs.",
                "Added: Boss Timeline Preview bars or a vertical timeline in full screen.",
                "Added: Raid Feedback Review fights and scan a QR code via /yboss.",
                "Added: Halo Round timer and resource bar corners.",
                "Fixed: Halo Ice Barrier could gray out when ready.",
            },
        },
    },
-- YUI-Notes-Record: halo-129|mainline|603b1e02c3337c94b2c880785baf6a35c6b72972d5aead4408a36a686261021c
    {
        version = "halo-129",
        date = "2026-12-22",
        clients = { "Retail" },
        content = {
            zhCN = {
                "新增：监控台 可调整计时条和资源条的圆角半径，选择需要圆角的位置。",
                "修复：声音提醒 能量灌注在公共冷却期间就绪时偶尔漏播。",
                "修复：监控台 资源条变色时可能丢失圆角。",
                "修复：主题外观 刷新进度条样式时可能报错。",
            },
            enUS = {
                "Added: Halo Choose which timer and resource bar corners to round and by how much.",
                "Fixed: Voice Power Infusion alerts could be missed during the global cooldown.",
                "Fixed: Halo Resource bars could lose rounded corners on color changes.",
                "Fixed: Theme Refreshing bars could cause errors.",
            },
        },
    },
-- YUI-Notes-Record: halo-128|forever|96cf6c2759b40dc8c69fd40f8ad3f5fc6605cfc977cf9aba0658c258302bfa52
    {
        version = "halo-128",
        date = "2026-12-12",
        clients = { "Forever" },
        content = {
            zhCN = {
                "修复：增益监控 进出载具后增益发光有时无法恢复。",
            },
            enUS = {
                "Fixed: Buff Tracking Buff glows sometimes failed to return after entering or leaving a vehicle.",
            },
        },
    },
-- YUI-Notes-Record: halo-128|mainline|9e9b98546b2ad8263015652293a82afc1c8aafdc4406230a962a72d15ef17e6c
    {
        version = "halo-128",
        date = "2026-12-12",
        clients = { "Retail" },
        content = {
            zhCN = {
                "修复：增益监控 进出载具后增益发光有时无法恢复。",
            },
            enUS = {
                "Fixed: Buff Tracking Buff glows sometimes failed to return after entering or leaving a vehicle.",
            },
        },
    },
-- YUI-Notes-Record: halo-127|forever|ad6ca3210dadeb13c1778532fc69325d524c7f1b11ed34a90a49d3cfcc1fa955
    {
        version = "halo-127",
        date = "2026-12-08",
        clients = { "Forever" },
        content = {
            zhCN = {
                "自定义技能冷却默认跟随最高已学等级，也可固定等级。",
            },
            enUS = {
                "Custom spell cooldowns follow the highest learned rank by default, with an option to lock the rank.",
            },
        },
    },
-- YUI-Notes-Record: halo-126|forever|0ed8c2d2ffb174c65774fddcb435fcd08a66003a1e0b6b3cf9dcffd0ec968971
    {
        version = "halo-126",
        date = "2026-12-06",
        clients = { "Forever" },
        content = {
            zhCN = {
                "更新共用组件，改善与新版 YUI 和 Nova 同时启用时的兼容性。",
            },
            enUS = {
                "Updated shared components for compatibility when used with newer versions of YUI and Nova.",
            },
        },
    },
-- YUI-Notes-Record: halo-126|mainline|d73f14d01dd86c8ccb31c04744703629756d470609559f133a5fbe881a22d9aa
    {
        version = "halo-126",
        date = "2026-12-06",
        clients = { "Retail" },
        content = {
            zhCN = {
                "修复掷骰框调整位置失败后可能消失的问题。",
            },
            enUS = {
                "Fixed the roll window disappearing when a position update failed.",
            },
        },
    },
-- YUI-Notes-Record: halo-125|mainline|00363750cdf960553254e8e6029feb77d1188e4ccbb77f970cf2150443f92c4f
-- YUI-Notes-Record: halo-125|forever|765543e86813d73470abf69a7477cb925dd5492a48dab60868eb5217d1be7762
    {
        version = "halo-125",
        date = "2026-12-04",
        clients = { "Retail", "Forever" },
        content = {
            zhCN = {
                "更新共享组件，改善与新版 YUI 和 Nova 的共存兼容性。",
            },
            enUS = {
                "Updated shared components for compatibility with the new YUI and Nova releases.",
            },
        },
    },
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
})
