-- 11-28 用户「设计并加入正式服那样的属性阈值设定，单独的TAB，统计高手的平均阈值」「就用前十名的吧」「各个专精」
--   「然后把前5名的各个专精的玩家，整套搬入进来」：「装备」大类里的「属性阈值」页的内核占位（HOLD，和子插件 _StatThr 一起解除；HOLD = 这页不出现）
--   页名 / 顺序和子插件里真页的 ns.RegisterPage 一样；第一次点开才 LoadAddOn GearInsight_Forever_StatThr，真页就地顶替（UI.lua 认 lazy）
--   ⛔ 内核只剩几 KB：不建框体、不往 ns 加键（页表里一张小表 + 一个函数）
local _, ns = ...
local f = (C_AddOns and C_AddOns.GetAddOnInfo) or GetAddOnInfo
local ok, n, _, _, _, why = pcall(f or error, "GearInsight_Forever_StatThr")
if not (ok and n and why ~= "MISSING" and ns.RegisterPage) then return end
local p = { key = "stat", order = 3.1, title = ns.L("阈值·高手配装", "Stats & top sets"), tabTitle = ns.L("阈值·配装", "Caps & sets"), lazy = "statthr" }
local mine
mine = function(fr)
    pcall((C_AddOns and C_AddOns.LoadAddOn) or LoadAddOn, "GearInsight_Forever_StatThr")
    if p.build ~= mine then return p.build(fr) end
    local fs = fr:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    fs:SetPoint("CENTER", 0, 20); fs:SetWidth(520)
    fs:SetText(ns.L("这一页在「GearInsight_Forever_StatThr」文件夹里，没能加载上：请重新安装插件，或在插件列表里把它勾上。",
        "This page lives in the GearInsight_Forever_StatThr folder, which couldn't be loaded. Reinstall or enable it in the AddOns list."))
end
p.build = mine
p = ns.RegisterPage(p) or p
