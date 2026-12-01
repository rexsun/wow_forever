-- Generated from Docs/Products/YUI/CHANGELOG.md; do not edit. Latest 10 versions per client.
local CL = _G.YUI.Changelog
CL:Register("suite", {
-- YUI-Notes-Record: v371|mainline|13f3da9283bcd76754323cd34288ae2e5026de9b3b757e213841ee71e7275c7b
    {
        version = "v371",
        date = "2026-12-01",
        clients = { "Retail" },
        content = {
            zhCN = {
                "目标和焦点距离：现在支持更丝滑的单数字显示模式。",
                "距离文字新增透明度调节。",
                "Halo 支持在自身增益缺失时显示监控，可限定战斗或副本。",
                "Halo 技能图标可仅在冷却中或就绪时显示。",
                "Halo 自定义冷却图标以红色提示超出射程，蓝色提示资源不足。",
                "修复 Halo 技能冷却结束后图标仍褪色的问题。",
                "修复 Halo 冷却结束闪光未按分组设置生效的问题。",
                "聊天条新增可选的综合和交易频道按钮。",
                "修复普通密语和战网密语中 Shift+Tab 退出频道的行为。",
                "恢复随身背包开启和关闭时的音效。",
                "好友和公会提示窗重新打开时从顶部显示。",
                "战斗中锁定设置侧栏的模块开关。",
            },
            enUS = {
                "Target and focus distance now support a smoother single-number display mode.",
                "Distance text opacity is now adjustable.",
                "Halo can show supported player buff monitors when a buff is missing, with optional combat or instance conditions.",
                "Halo spell icons can appear only on cooldown or only when ready.",
                "Halo custom cooldown icons show red for out of range and blue for insufficient resources.",
                "Fixed Halo spell icons staying faded after cooldown.",
                "Fixed Halo cooldown completion flashes ignoring group settings.",
                "Added optional General and Trade buttons to the chat bar.",
                "Fixed Shift+Tab when leaving character and Battle.net whispers.",
                "Restored the sounds for opening and closing the backpack.",
                "Friends and Guild popups start at the top when reopened.",
                "Settings sidebar module toggles are locked in combat.",
            },
        },
    },
-- YUI-Notes-Record: v370|mainline|8a1b2dd831c3dc8b97b8fcdaed9a3144a5edfcc16b0015eb7dcccd1c591d1b33
    {
        version = "v370",
        date = "2026-11-29",
        clients = { "Retail" },
        content = {
            zhCN = {
                "邮箱收发记录可收藏联系人、复制角色名。",
                "插件助手补充了更细的功能标签。",
                "Flare 键位设置移到设置顶栏。",
                "经验条可标出交任务升级后的预计进度。",
                "修复 Orbit 悬停图标时的层级异常。",
            },
            enUS = {
                "You can favorite contacts and copy character names from mail history.",
                "Addon Assistant has more detailed feature tags.",
                "Flare keybindings are now in the settings header.",
                "The XP bar now marks projected progress past the level-up point.",
                "Fixed Orbit icon layering when hovering.",
            },
        },
    },
-- YUI-Notes-Record: v366|mainline|8a4778a810356834d8c4915228d1396403a02a915856f01b59661914371eafa4
    {
        version = "v366",
        date = "2026-11-24",
        clients = { "Retail" },
        content = {
            zhCN = {
                "Orbit 好友提示显示魔兽角色等级，好友和公会弹层不再遮挡中文选字框。",
                "修复 Flare 载具退出按钮偏离设定位置。",
            },
            enUS = {
                "Orbit’s friends tooltip shows WoW character levels. Friends and guild popups stay clear of Chinese input suggestions.",
                "Fixed Flare’s Leave Vehicle button moving away from its set position.",
            },
        },
    },
-- YUI-Notes-Record: v365|mainline|7416ed90c82e5fa7cbadebede05719da405243cc5af0584c8d785704540b7712
    {
        version = "v365",
        date = "2026-11-22",
        clients = { "Retail" },
        content = {
            zhCN = {
                "Halo 支持设置倒计时从几秒开始显示小数。",
                "修复 Halo 部分光环结束后仍然发光的问题。",
            },
            enUS = {
                "Halo lets you choose when countdowns start showing decimals.",
                "Fixed lingering Halo glows after some auras ended.",
            },
        },
    },
-- YUI-Notes-Record: v364|mainline|381f0d3cc8b0a37b858fb8e0ee7bf7d8672e53d228ba401efc7d2b9e2df6d4c6
    {
        version = "v364",
        date = "2026-11-22",
        clients = { "Retail" },
        content = {
            zhCN = {
                "修复战斗中地图标记消失。",
                "修复 Halo 常驻减益图标不亮。",
            },
            enUS = {
                "Fixed map markers disappearing in combat.",
                "Fixed Halo’s always-visible debuff icons staying dim.",
            },
        },
    },
-- YUI-Notes-Record: v363|mainline|769ca756513c5592e0031b1bbca3e66c08e9bc09cc9d2af74793cdf9abfe7aed
    {
        version = "v363",
        date = "2026-11-21",
        clients = { "Retail" },
        content = {
            zhCN = {
                "暂停 YUI 背包，恢复游戏原生背包。",
            },
            enUS = {
                "Temporarily restored the default bag interface.",
            },
        },
    },
-- YUI-Notes-Record: v362|mainline|ec50b3b1da1f9a700e8dae768f090dc293c975696e1aea8b0bb0e1e0bb22b59a
    {
        version = "v362",
        date = "2026-11-21",
        clients = { "Retail" },
        content = {
            zhCN = {
                "修复物品补入已有堆叠后，背包满时无法拖动该堆物品的问题。",
                "修复背包装备升级箭头误提示角色当前无法穿戴的装备。",
                "修复分类布局下配方染色偶尔未更新的问题。",
                "修复 Halo 部分增益计时条刷新时的报错。",
            },
            enUS = {
                "Fixed stacks becoming undraggable after receiving more items when bags are full.",
                "Fixed upgrade arrows appearing on gear your character cannot currently equip.",
                "Fixed recipe colors sometimes failing to refresh in the category layout.",
                "Fixed an error when refreshing some Halo buff timers.",
            },
        },
    },
-- YUI-Notes-Record: v361|mainline|4babaa83f56ea54d7a5748c833824c7b127261fbf7f9e92c5b05f007356c680c
    {
        version = "v361",
        date = "2026-11-20",
        clients = { "Retail" },
        content = {
            zhCN = {
                "新增 YUI 背包（分类整理、跨角色离线库存）。",
                "Halo 新增吃喝倒计时。",
                "修复宠物条键位裁切、换角色方案漏应用和长报错复制。",
                "减少地图标记重复刷新。",
            },
            enUS = {
                "Added YUI Bags with item categories and offline inventory across characters.",
                "Halo now tracks eating and drinking timers.",
                "Fixed clipped pet bar keybinds, profiles failing to apply after switching characters, and copying long error reports.",
                "Reduced duplicate map marker refreshes.",
            },
        },
    },
-- YUI-Notes-Record: v360|mainline|802709cb8ab85bcf325574067aee959393ddc5b01954d12e41fb453b12e76258
    {
        version = "v360",
        date = "2026-11-14",
        clients = { "Retail" },
        content = {
            zhCN = {
                "插件助手支持清理未安装记录，并修复“新”标记和分组状态显示。",
                "优化信息条专业等级配色，未满级不再显示为错误色。",
                "修复隐藏地图标记后，筛选按钮未同步灰显的问题。",
            },
            enUS = {
                "Addon Assistant can now remove uninstalled addon records, with fixes to “New” markers and group-status displays.",
                "Improved profession-rank colors so ranks below the cap no longer use an error color.",
                "Fixed the filter button not turning gray when map markers are hidden.",
            },
        },
    },
-- YUI-Notes-Record: v359|mainline|bc7a896bfc5bf783e7db2d6841830e314bda051d3b63c2c3955529060eb1abe3
    {
        version = "v359",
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
})
