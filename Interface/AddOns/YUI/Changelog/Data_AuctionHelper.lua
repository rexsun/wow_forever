-- Generated from Docs/Products/YUI_AuctionHelper/CHANGELOG.md; do not edit. Latest 10 versions per client.
local CL = _G.YUI.Changelog
CL:Register("auction_helper", {
-- YUI-Notes-Record: yah-141|forever|fd16a452cf3cec42b52a8638c3b252bb20d614baba8b5ac9bd3ec75f68e9607b
    {
        version = "yah-141",
        date = "2026-12-30",
        clients = { "Forever" },
        content = {
            zhCN = {
                "新增：专业材料 按已学专业和技能点推荐材料。",
                "新增：贸易委托 可按交付地区查看文书，估算升到下一声望阶段的最低采购费。",
                "新增：自选清单 右键推荐物品可将其加入自定义清单。",
                "新增：板条箱 输入目标青睐可按总花费比价，也可只算背包缺少的材料。",
                "优化：购物助手 编辑清单时可预览物品标签的实际样式。",
                "优化：配方追踪 调整配方和合计区域的排版，滚动时更容易查看材料。",
                "修复：购物助手 拍卖行分批加载挂单时，预填数量可能少于目标数量。",
            },
            enUS = {
                "Added: Profession Materials suggests items based on your professions and skill levels.",
                "Added: Trade groups writs by destination and estimates the lowest purchase cost for your next reputation rank.",
                "Added: Shopping Lists let you right-click a recommended item to add it to a custom list.",
                "Added: Crates compares total costs for a target Favor balance and can count only materials missing from your bags.",
                "Improved: Shopping Assistant previews item labels as they appear on the shopping list.",
                "Improved: Recipe Tracking separates recipe and total rows from the footer for easier scrolling.",
                "Fixed: Shopping Assistant could fill in too small a quantity when auctions loaded in batches.",
            },
        },
    },
-- YUI-Notes-Record: yah-141|mainline|170d8964aa72040999f8c5a7df9c9ec25f14a793903338203a6508ede45b2fa7
    {
        version = "yah-141",
        date = "2026-12-30",
        clients = { "Retail" },
        content = {
            zhCN = {
                "优化：购物助手 编辑清单时可预览物品标签的实际样式。",
            },
            enUS = {
                "Improved: Shopping Assistant previews item labels as they appear on the shopping list.",
            },
        },
    },
-- YUI-Notes-Record: yah-140|mainline|de6e30ba92e485b3044c6c1321194cd1a4c400450ca6d0eec2d851689fc991ae
-- YUI-Notes-Record: yah-140|forever|b909700c0442ec7d42f1683ebd2e8d3e917ea2b1bebfbf4f02c4668266babd75
    {
        version = "yah-140",
        date = "2026-12-25",
        clients = { "Retail", "Forever" },
        content = {
            zhCN = {
                "优化：购物助手 改善与新版信标集合石的兼容性。",
            },
            enUS = {
                "Improved: Shopping Assistant Better compatibility with the latest Beacon.",
            },
        },
    },
-- YUI-Notes-Record: yah-139|forever|5a8cc369750c9db01e6ed3dc62fd3126bf51868d10125b2e413923c52bb38f6d
    {
        version = "yah-139",
        date = "2026-12-22",
        clients = { "Forever" },
        content = {
            zhCN = {
                "优化：购物助手 改善与新版 Halo、Flare 等插件同时使用时的兼容性。",
            },
            enUS = {
                "Improved: Shopping Assistant Improved compatibility with the latest versions of Halo, Flare and other YUI addons.",
            },
        },
    },
-- YUI-Notes-Record: yah-139|mainline|b9a58d8869790fe1f2d5a5d4ee2ad701b1d442f06c86d040b1d5be1694fda13d
    {
        version = "yah-139",
        date = "2026-12-22",
        clients = { "Retail" },
        content = {
            zhCN = {
                "优化：购物助手 改善与新版 Halo、Flare 等插件同时使用时的兼容性。",
            },
            enUS = {
                "Improved: Shopping Assistant Improved compatibility with the latest versions of Halo, Flare and other YUI addons.",
            },
        },
    },
-- YUI-Notes-Record: yah-138|forever|4c8a967fff937fafdbb8472f5146ea7a3b355de57eae7d0a8adacab48f00bb71
    {
        version = "yah-138",
        date = "2026-12-08",
        clients = { "Forever" },
        content = {
            zhCN = {
                "购物助手追踪配方材料，购买页可预填缺口数量。",
            },
            enUS = {
                "Track recipe materials and prefill missing quantities on the purchase page.",
            },
        },
    },
-- YUI-Notes-Record: yah-137|mainline|092e720e9c44e49b1993bc8d6dd31a644859c98e93b190f81c54645076d71f70
-- YUI-Notes-Record: yah-137|forever|6116def875197734b7563f549dfc6d7d306673f21a57156b80f149dbcb928487
    {
        version = "yah-137",
        date = "2026-12-04",
        clients = { "Retail", "Forever" },
        content = {
            zhCN = {
                "更新共享组件，改善与新版 YUI 和 Flare 的共存兼容性。",
            },
            enUS = {
                "Updated shared components for compatibility with the new YUI and Flare releases.",
            },
        },
    },
-- YUI-Notes-Record: yah-136|forever|3e620adf3efb8336d379bd6710f058ba511e54502c310142cf60e161cbbb4998
    {
        version = "yah-136",
        date = "2026-12-01",
        clients = { "Forever" },
        content = {
            zhCN = {
                "购物助手：检测到 Polestar 购物清单时自动隐藏，清单关闭后恢复。",
                "统一物品提示中的「拥有」数量文案。",
            },
            enUS = {
                "Auction Helper hides when it detects the Polestar shopping list and returns when the list closes.",
                "Standardized the owned quantity label in item tooltips.",
            },
        },
    },
-- YUI-Notes-Record: yah-136|mainline|aec1fdcefc1532752b3d865188fd3ff712be9ceeed426ffacda08c99fa54dfd6
    {
        version = "yah-136",
        date = "2026-12-01",
        clients = { "Retail" },
        content = {
            zhCN = {
                "统一物品提示中的「拥有」数量文案。",
                "更新共享组件，改善与新版 YUI 和 Halo 的共存兼容性。",
            },
            enUS = {
                "Standardized the owned quantity label in item tooltips.",
                "Updated shared components for compatibility with the new YUI and Halo releases.",
            },
        },
    },
-- YUI-Notes-Record: yah-135|mainline|84865f94b8f454e94108e54b43754fcbcb7cd97fbff54906fbe16805389ff1f4
-- YUI-Notes-Record: yah-135|forever|0aa92621c3ea2a7f8f222460111c431165f17a21295cc3a70dc629eca5e14767
    {
        version = "yah-135",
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
-- YUI-Notes-Record: yah-134|mainline|4123d3450b1cdbb4ea0da8f7ea6f67f6c0c42e0e81c54bb58a00aaa2dca0a105
    {
        version = "yah-134",
        date = "2026-11-24",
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
-- YUI-Notes-Record: yah-134|forever|4674397bcdcf35f804932c0cfe6e3ca6699ea270cf0a71319bfa6f410979c857
    {
        version = "yah-134",
        date = "2026-11-24",
        clients = { "Forever" },
        content = {
            zhCN = {
                "银锭归入「矿石与金属」。",
                "支持恢复符合条件的旧角色数据。",
            },
            enUS = {
                "Moved Silver Bars to Ores & Metals.",
                "Added recovery for eligible older character data.",
            },
        },
    },
-- YUI-Notes-Record: yah-133|mainline|ff2968f257eb0f7e1573578579f43216c0fdf4eec9d0db38f40d79adeb608d25
    {
        version = "yah-133",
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
-- YUI-Notes-Record: yah-133|forever|f2b0fba23414cfb19b03679216d04d45d674004a16b6d3e7b1dfcdc839619d3e
    {
        version = "yah-133",
        date = "2026-11-14",
        clients = { "Forever" },
        content = {
            zhCN = {
                "推荐清单调整为五页分类，新增药剂与防护页签。",
                "补充合剂、防护与功能药水，并细化绷带标签。",
            },
            enUS = {
                "Reorganized the recommended list into five tabs, including a new Elixirs and Protection tab.",
                "Added flasks, protection and utility potions, and more specific bandage labels.",
            },
        },
    },
-- YUI-Notes-Record: yah-132|mainline|b5461db827121e22be1d7587e6f47fb09dcc6f6159f007333ac36f888692526f
-- YUI-Notes-Record: yah-132|forever|df176f150d3c2f253a9b7f2eb7dda596639a82417b24e292ef60576f03839e40
    {
        version = "yah-132",
        date = "2026-11-13",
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
-- YUI-Notes-Record: yah-131|mainline|aa3881a2d2fff7a75c1db92c8207da23fd7ab566c5386bc68c35d4baa67b3f3d
    {
        version = "yah-131",
        date = "2026-11-12",
        clients = { "Retail" },
        content = {
            zhCN = {
                "优化原生样式的边框和标题按钮位置。",
                "适配新版 YUI 系列插件。",
            },
            enUS = {
                "Improved native-style borders and header button placement.",
                "Updated compatibility with newer YUI addons.",
            },
        },
    },
})
