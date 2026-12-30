-- Generated from Docs/Products/YUI_GroupFinder/CHANGELOG.md; do not edit. Latest 10 versions per client.
local CL = _G.YUI.Changelog
CL:Register("group_finder", {
-- YUI-Notes-Record: ygf-5|forever|97544b31fe4ae3a572affbc0a7a9df1eaa9d73b511335e1107cdb319865e7d79
    {
        version = "ygf-5",
        date = "2026-12-30",
        clients = { "Forever" },
        content = {
            zhCN = {
                "修复：密语模板 国服装等为 64 时改用全角数字，降低密语被拦截的风险。",
            },
            enUS = {
                "Fixed: Whisper Templates use full-width digits for item level 64 on Chinese realms to reduce the risk of filtering.",
            },
        },
    },
-- YUI-Notes-Record: ygf-4|forever|de3b41381b91c90e351fea8ca7b6ad74bf2ef2ee771bbebc003a77fc0fc123d0
    {
        version = "ygf-4",
        date = "2026-12-25",
        clients = { "Forever" },
        content = {
            zhCN = {
                "新增：队长收藏 支持标签、备注和优先显示。",
                "新增：玩家列表 可按地区筛选，优先显示附近玩家。",
                "优化：发布招募 按等级推荐副本，支持简称搜索。",
            },
            enUS = {
                "Added: Favorite Leaders Tag leaders, add notes and show favorites first.",
                "Added: Player List Filter by zone and show nearby players first.",
                "Improved: Listings Get dungeon suggestions for your level and search by abbreviation.",
            },
        },
    },
-- YUI-Notes-Record: ygf-3|forever|b19212f3ad43766c296ac9446aa94bf37c6c2ae7308aec7d9366291d0e658d41
    {
        version = "ygf-3",
        date = "2026-12-22",
        clients = { "Forever" },
        content = {
            zhCN = {
                "新增：信标集合石 可设置开关窗口的快捷键，并在绑定时查看按键冲突。",
                "新增：招募悬浮窗 可在可拖动的悬浮窗中查看求组状态和队伍人数。",
                "新增：搜索 可选择打开窗口时自动搜索。",
                "优化：密语模板 可点击插入专精和天赋点数，实时预览密语内容。",
                "优化：信标集合石 列表、发布按钮和备注框的圆角跟随主题设置。",
            },
            enUS = {
                "Added: Beacon Set a hotkey to toggle the window and check for conflicts when binding it.",
                "Added: Recruitment Track your listing and group size in a movable window.",
                "Added: Search Choose whether to search automatically when opening the window.",
                "Improved: Whisper Templates Click to insert specialization and talent points and preview the message as you type.",
                "Improved: Beacon List rows, the listing button and the comment box follow the theme’s corner style.",
            },
        },
    },
-- YUI-Notes-Record: ygf-2|forever|91f19abd494b7d0de9e4872462daa8d2892759a843c7e2a477b753bf3d35019f
    {
        version = "ygf-2",
        date = "2026-12-12",
        clients = { "Forever" },
        content = {
            zhCN = {
                "修改：集合石 更名为「信标集合石」，切换分类后会按新分类搜索。",
            },
            enUS = {
                "Changed: Group Finder The add-on is now called Beacon and searches the selected category when you switch tabs.",
            },
        },
    },
-- YUI-Notes-Record: ygf-1|forever|a5472110801635913884d6e207bc80fe179deee92c8d6ac3a5ef807d6deb99f7
    {
        version = "ygf-1",
        date = "2026-12-10",
        clients = { "Forever" },
        content = {
            zhCN = {
                "可在同一个窗口查找和筛选招募、密语或邀请玩家，以及发布和管理自己的招募。",
                "地下城和团本队伍可按职业、护甲和职责筛选，也可隐藏多活动招募。",
                "可从小地图打开，并支持导入和导出设置。",
            },
            enUS = {
                "Browse and filter listings, whisper or invite players, and post and manage your own listings in one window.",
                "Filter dungeon and raid groups by class, armor, and role, or hide multi-activity listings.",
                "Open it from the minimap and import or export your settings.",
            },
        },
    },
})
