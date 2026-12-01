-- 11-29 用户「加一个角色面板耐久度百分比功能」：_Dura 子插件的触发钩子（HOLD，和 _Dura 一起解除；HOLD = 这个文件不进包 = 什么都不做）
--   ⛔ 内核只剩约 0.4 KB（一个带闭包的内核桩离线 +0.7 KB，放不下）→ 钩子挂在按需加载的 _Plan 里：
--     拆分包：打开角色面板时 BiS 角标（BisCorner.lua，默认开）会 ns.PlanLoad() 拉起 _Plan → 走到这里时面板正开着，当场 LoadAddOn _Dura；
--             以后每次打开面板走 OnShow 钩子。BiS 角标关了 = 要等第一次打开升级 / 装备 / 掉落等页（_Plan 加载）之后才有耐久
--     合并包（发版默认）：_Plan 的文件登录就跑，这里登录时挂上钩子，第一次打开角色面板才 LoadAddOn
--   关着也加载 _Dura（开关在 _Dura 里登记，要能再打开）；格子上的字 / 汇总 / 事件 / 开关全在 _Dura
--   ⛔ 排在 PlanInit.lua 前面（PlanInit 必须是 _Plan 最后一个文件）
local _, ns = ...; ns = _G.GearInsightForever or ns
local p = _G.PaperDollFrame
local function load()
    if ns.Dura == nil then ns.Dura = false; pcall((C_AddOns and C_AddOns.LoadAddOn) or LoadAddOn, "GearInsight_Forever_Dura") end
end
if p and p.HookScript then
    p:HookScript("OnShow", load)
    if p.IsShown and p:IsShown() then load() end
end
