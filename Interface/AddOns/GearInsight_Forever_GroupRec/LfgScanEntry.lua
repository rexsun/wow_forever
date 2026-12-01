-- 11-28 用户「这版没带、还在 HOLD 的…都加进去」→ 1.6.2：求组页并进集合石（LfgListScan.lua）搬进按需子插件 GearInsight_Forever_LfgScan
--   （放 _GroupUI 里 +41 KB，620 线放不下；用户选「拆按需加载」）。⛔ 集合石只许在玩家点击里搜（计时器里搜会被游戏拦）→
--   这里也只在点击里加载：点「求组」/「副本组队」，求组页看得见 → LoadAddOn（加载后右侧「组队」页签那一路由 LfgListScan 自己挂），再 Kick 一次（同一下点击里搜）
--   网易DD 合并包：子插件已并进来（ns.LfgScan 已在）→ 这里什么都不做
--   放在 _GroupRec：它在 ns.BuildDungeonPanel 半路就加载（那时「求组」按钮还没建）→ 按钮在第一次 DC.Render 时再挂
local _, ns = ...; ns = _G.GearInsightForever or ns
local DC, SO = ns and ns.DungeonChat, ns and ns.LfgSolo
if not (DC and SO and SO._api) or ns.LfgScan then return end
local AD, tried = "GearInsight_Forever_LfgScan", false
local function kick()
    if ns.LfgScan or tried then return end
    local P = DC.panel
    if DC.view ~= "seek" or not (P and P.IsVisible and P:IsVisible()) then return end
    tried = true
    pcall((C_AddOns and C_AddOns.LoadAddOn) or LoadAddOn, AD)
    local S = ns.LfgScan
    if not S then return end
    pcall(S.HookPanel); pcall(S.Kick)
    DC.dirty = false; pcall(DC.Render)
end
local function hookPanel()
    local P = DC.panel
    if not P or rawget(P, "_lfgsEntry") or not rawget(P, "vSeek") then return end
    rawset(P, "_lfgsEntry", true)
    local vs = rawget(P, "vSeek")
    if vs and vs.HookScript then vs:HookScript("OnClick", kick) end
    local d = ns.QM and ns.QM.drawer
    local mb = d and rawget(d, "modeBtns")
    local b = mb and mb.dungeon
    if b and b.HookScript then
        b:HookScript("OnClick", kick)
        if b.IsMouseOver and b:IsMouseOver() then kick() end   -- 第一次点「副本组队」时面板才建：这一下点击里也加载
    end
end
if hooksecurefunc then hooksecurefunc(DC, "Render", hookPanel) end
