-- 12-28 角色面板 / 观察窗「GI 装备洞察」侧边栏 _GearSide 触发钩子 + 设置项（挂在 _Plan 里，内核 0 增长）
--   第一次打开角色面板（PaperDollFrame）或观察窗（InspectFrame / InspectUnit）时按需 LoadAddOn("GearInsight_Forever_GearSide")
--   ⛔ 排在 PlanInit.lua 前面（PlanInit 必须是 _Plan 最后一个文件）
local _, ns = ...; ns = _G.GearInsightForever or ns
local function load()
    if ns.GearSide == nil then
        ns.GearSide = false
        pcall((C_AddOns and C_AddOns.LoadAddOn) or LoadAddOn, "GearInsight_Forever_GearSide")
    elseif ns.GearSide and ns.GearSide.HookFrames then
        ns.GearSide.HookFrames()
        ns.GearSide.RefreshAll()
    end
end
local pf = _G.PaperDollFrame
if pf and pf.HookScript then
    pf:HookScript("OnShow", load)
    if pf.IsShown and pf:IsShown() then load() end
end
if _G.InspectFrame and _G.InspectFrame.HookScript then
    _G.InspectFrame:HookScript("OnShow", load)
    if _G.InspectFrame.IsShown and _G.InspectFrame:IsShown() then load() end
end
if InspectUnit then hooksecurefunc("InspectUnit", load) end
local g = ns.SettingsGroup and ns.SettingsGroup("bis")
if g then
    local function gs(v)
        local u = ns.db and ns.db.ui
        if v == nil then return not (u and u.gearSide == false) end
        if ns.GearSide and ns.GearSide.SetEnabled then return ns.GearSide.SetEnabled(v) end
        ns.db.ui = ns.db.ui or {}
        if v then ns.db.ui.gearSide = nil else ns.db.ui.gearSide = false end
    end
    local it = { type = "check", id = "bis.gearside", group = g, get = gs, set = gs,
        text = function() return ns.L("角色 / 观察窗口右侧显示 GI 装备洞察面板（海山前20排名与附魔诊断）", "Show GI Gear Insight side panel on Character & Inspect frames") end }
    table.insert(g.items, it)
    if ns._SettingsItems then ns._SettingsItems[it.id] = it end
end
