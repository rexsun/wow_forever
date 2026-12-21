-- 12-09 用户「…做一个饰品小窗口，可以看到当前的两个饰品，点击可以使用，换的时候，有动画提示」：_TrinketWin 子插件的触发钩子（HOLD，和 _TrinketWin 一起解除；HOLD = 这个文件不进包 = 什么都不做）
--   ⛔ 内核（批 6155，实测 6152）/ _Mount（批 195，实测 191.7）都卡上限 → 钩子挂在组队信标里（信标默认登录就加载）：这里一跑就 LoadAddOn _TrinketWin
--     信标被设成「点了才加载」（功能中心关了「组队」）= 登录没有小窗，等信标加载（进队 / 点组队页签）才出来（已知限制）
--   关着也加载（开关在 _TrinketWin 里登记，要能再打开）；只试一次：没装 / 加载失败记成 false
--   ⛔ 不建框体、不往 BA 表里加东西；排在 WhisperInfo.lua 后面（信标最后一个文件）
local _, ns = ...; ns = _G.GearInsightForever or ns
-- 12-21 主触发已挪到内核 GroupHookStub.lua（这里留作兜底：若内核尚未拉起则由信标补拉，ns.TrinketWin 非空时零开销跳过）
if ns.TrinketWin == nil then ns.TrinketWin = false; pcall((C_AddOns and C_AddOns.LoadAddOn) or LoadAddOn, "GearInsight_Forever_TrinketWin") end
