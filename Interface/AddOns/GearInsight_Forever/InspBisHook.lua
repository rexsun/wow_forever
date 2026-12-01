-- 11-29 用户截图观察窗「这里加入BIS视角」：_InspBis 子插件的触发钩子 + 设置项（HOLD，和 _InspBis 一起解除；HOLD = 这个文件不进包 = 什么都不做）
--   ⛔ 内核只剩约 0.4 KB → 钩子挂在按需加载的 _Plan 里（同 DuraHook.lua）：
--     合并包（发版默认）：_Plan 的文件登录就跑 → 这里登录时挂上；拆分包：_Plan 加载过（打开过角色面板 / 升级 / 装备页）之后才有
--   触发：暴雪 InspectUnit（右键「观察」/ 观察快捷键都走它：先加载 Blizzard_InspectUI 再 NotifyInspect，观察窗等 INSPECT_READY 才显示）后置钩子 →
--     LoadAddOn _InspBis（它自己挂观察窗 OnShow）；观察窗已经在（别的插件先打开过）→ 直接挂 OnShow。⛔ 不建事件框（合并包余量只剩几 KB）
--   关着也加载 _InspBis（开关读写两边都能用）；角标 / 提示 / 事件全在 _InspBis；设置项登记在这里（装备角标那组），没观察过也找得到
--   ⛔ 排在 PlanInit.lua 前面（PlanInit 必须是 _Plan 最后一个文件）
local _, ns = ...; ns = _G.GearInsightForever or ns
local function load()
    if ns.InspBis == nil then ns.InspBis = false; pcall((C_AddOns and C_AddOns.LoadAddOn) or LoadAddOn, "GearInsight_Forever_InspBis") end
end
if InspectFrame then InspectFrame:HookScript("OnShow", load) end
if InspectUnit then hooksecurefunc("InspectUnit", load) end
local g = ns.SettingsGroup and ns.SettingsGroup("bis")
if g then
    local function gs(v)
        local u = ns.db.ui
        if v == nil then return not (u and u.inspBis == false) end
        if ns.InspBis then return ns.InspBis.SetOn(v) end
        u = u or {}; ns.db.ui = u; u.inspBis = false
        if v then u.inspBis = nil end
    end
    local it = { type = "check", id = "bis.insp", group = g, get = gs, set = gs,
        text = function() return ns.L("观察别人时也显示（按对方天赋的 BiS）", "Also when inspecting others (their spec's BiS)") end }
    table.insert(g.items, 3, it)
    ns._SettingsItems[it.id] = it
end
