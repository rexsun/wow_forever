-- 11-28 1.6.2 从 _GroupUI 搬到 _GroupRec（打开副本组队面板才加载；_GroupUI 620 KB 线放不下）
-- 副本配置助手入口（11-28 用户「做，框架通用，数据先黑上」，HOLD）：⛔ 不改 DungeonChat.lua，只 hooksecurefunc(DC, "Render") 挂按钮
--   组队页选的副本有配置数据（子插件 toc「## X-GIF-RC:」，GetAddOnMetadata 读，不用加载）→「职业」那排最后出「配置」；
--   求组页副本筛选只选了一个有数据的副本 →「适合我等级」左边出「配置」（求组模式）。点了才 C_AddOns.LoadAddOn 子插件 GearInsight_Forever_RaidComp
--   （网易DD 包并进主文件夹 = 已加载，直接用 ns.RaidComp）
local _, ns = ...; ns = _G.GearInsightForever or ns
local DC = ns and ns.DungeonChat
if not (DC and DC.Render and hooksecurefunc) or DC.rcEntry then return end
local AD, E = "GearInsight_Forever_RaidComp", {}
DC.rcEntry = E
function E.Has(n)
    if not n then return false end
    if ns.RaidComp then return ns.RaidComp.Has(n) end
    local ok, v = pcall((C_AddOns and C_AddOns.GetAddOnMetadata) or GetAddOnMetadata, AD, "X-GIF-RC")
    return ok and type(v) == "string" and ("," .. v .. ","):find("," .. n .. ",", 1, true) ~= nil
end
function E.Open(n, mode)
    if not ns.RaidComp then pcall((C_AddOns and C_AddOns.LoadAddOn) or LoadAddOn, AD) end
    local RC = ns.RaidComp
    if RC and RC.Toggle then return RC.Toggle(n, mode) end
    if ns.Print then ns.Print(ns.L("团本配置助手没装上（GearInsight_Forever_RaidComp）", "Comp helper is not installed")) end
end
local function tip(self)
    GameTooltip:SetOwner(self, "ANCHOR_TOP")
    GameTooltip:AddLine(ns.L("团本配置助手", "Raid comp helper"), 1, 0.82, 0)
    GameTooltip:AddLine(ns.L("职责位置 / 团队BUFF和功能覆盖 / 下一个最该招谁 / 生成招人话术", "Roles / buff & utility coverage / who to recruit next / recruit post"), 1, 1, 1, true)
    GameTooltip:Show()
end
local function btn(host, mode, n, show, anchor, pt, rel, x)
    local b = rawget(host, "rcBtn")
    if not b then
        b = (ns.SegButton or ns.Button)(host, ns.L("配置", "Comp"), 48, 22, function(self) E.Open(rawget(self, "dg"), rawget(self, "mode")) end)
        b:SetScript("OnEnter", tip)
        b:SetScript("OnLeave", function() GameTooltip:Hide() end)
        rawset(host, "rcBtn", b)
    end
    b:ClearAllPoints()
    if anchor then b:SetPoint(pt, anchor, rel, x, 0) else b:SetPoint("TOPRIGHT", 0, -110) end
    rawset(b, "dg", n); rawset(b, "mode", mode)
    b:SetShown(show and E.Has(n))
end
hooksecurefunc(DC, "Render", function()
    local P = DC.panel
    if not P then return end
    local R, S, seek = rawget(P, "rec"), rawget(P, "seek"), DC.view == "seek"
    if R then
        local d = DC.RecDungeon and DC.RecDungeon()
        local cb = rawget(R, "clsBtns")
        btn(R, "rec", d and d.n, not seek, cb and DC.CLS_ORDER and cb[DC.CLS_ORDER[#DC.CLS_ORDER]], "LEFT", "RIGHT", 6)
    end
    if S then
        local f = DC.DgFilter and DC.DgFilter()
        btn(S, "seek", f and DC.DgCount() == 1 and next(f) or nil, seek, rawget(S, "fit"), "RIGHT", "LEFT", -4)
    end
end)
