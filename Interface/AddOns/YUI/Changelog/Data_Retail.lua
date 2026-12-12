-- Generated from Docs/Products/YUI/CHANGELOG.md; do not edit. Latest 10 versions per client.
local CL = _G.YUI.Changelog
CL:Register("suite", {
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
-- YUI-Notes-Record: v372|mainline|91f98e50b8631e788fc09e909ebfcc221835ecf3c45a174dac545cf51a89cfd9
    {
        version = "v372",
        date = "2026-12-04",
        clients = { "Retail" },
        content = {
            zhCN = {
                "聊天条可右键加入或退出综合、交易频道。",
                "修复载具退出按钮显隐时，同组按钮未重新排列的问题。",
            },
            enUS = {
                "Right-click General or Trade on the Chat Bar to join or leave.",
                "Fixed grouped buttons failing to rearrange when the vehicle exit button appears or disappears.",
            },
        },
    },
-- YUI-Notes-Record: v371.2|mainline|5e721ca8513a25bdd9f492f0edcd51848eaa8ded04e32380289ca2230582d102
    {
        version = "v371.2",
        date = "2026-12-03",
        clients = { "Retail" },
        content = {
            zhCN = {
                "YUI 接管正式服小地图时，自动隐藏「活动」按钮。",
            },
            enUS = {
                "Hide the Activity button when YUI manages the Retail minimap.",
            },
        },
    },
-- YUI-Notes-Record: v371.1|mainline|d22e4506f9bd5bc3698bfff5b7a3720132a9a8880a909be0883eccedfa85be8e
    {
        version = "v371.1",
        date = "2026-12-03",
        clients = { "Retail" },
        content = {
            zhCN = {
                "启用 EllesmereUI 商人皮肤时，YUI 商人扩展自动退位，避免商品重叠。",
                "修复正式服快速安装完成后无法重载界面的问题。",
                "适配正式服 12.1.7。",
            },
            enUS = {
                "Fixed overlapping merchant items when the EllesmereUI merchant skin is enabled.",
                "Fixed the interface reload after completing Quick Install on Retail.",
                "Updated compatibility for Retail 12.1.7.",
            },
        },
    },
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
})
