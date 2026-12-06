-- 12-04 满级装备提升规划（设计稿 docs/forever/gear-plan-design.md §2 / §5；用户「固定到角色面板下方，然后可以导出，可以导入成BIS参考」「导入时也带上附魔」）：HOLD
-- 内核只放这一小块（内核内存 6,115 / 6,120 KB 卡上限，这块离线约 +3 KB）：
--   ns.GearPlanGet()（生效中的计划）· ns.BisRef(slot) → { id, e, src = "plan" | "wcl" } · GP.Load()（LoadAddOn _GearPlan）
--   角色面板「角色」页签（PaperDollFrame）打开 + 60 级 → LoadAddOn _GearPlan（底条整个在那，不依赖 BiS 角标开关 / _Plan；/gi gp 开关也在那）；
--   这个角色有生效中的计划 → 登录 2 秒后就加载（物品提示 / BiS 页 / 角标换件这些消费点要它）；没导入过、不到 60 = 一切和原来一样
-- 存档：ns.db.gearPlan["名-服务器"] = { name, cls, spec, specKey, at, off = true（切回默认 WCL，计划不删）, slots = { head = { id = , e = } … } }
-- 计划没设的格子 = 默认：BisCorner 当前算出的那件（_GearPlan 换件时把 WCL 那件记在 wcl）；默认附魔要 _Bis 的数据，这里不给
-- ⛔ 不碰暴雪全局，只 HookScript
local _, ns = ...
local GP = {}
ns.GearPlan = GP

function ns.GearPlanGet()
    local t = ns.db.gearPlan
    local p = t and t[UnitName("player") .. "-" .. (GetRealmName and GetRealmName() or "?")]
    if p and not p.off then return p end
end
function ns.BisRef(slot)
    local p = ns.GearPlanGet()
    local s = p and p.slots[slot]
    if s then return { id = s.id, e = s.e, src = "plan" } end
    local e = ns.BisCorner.list
    e = e and e[slot]
    if e then return { id = (e.wcl or e.it).id, src = "wcl" } end
end
function GP.Load()
    if not (GP.UI or GP.tried) then GP.tried = true; pcall(C_AddOns and C_AddOns.LoadAddOn or LoadAddOn, "GearInsight_Forever_GearPlan") end
    return GP.UI ~= nil
end
-- 12-05 用户「加测试开关」：/gi gptest 不到 60 级也按 60 级（底条 + 60 级 BiS 角标 + 计划换角标），只为走一遍 复制链接 → 网站 → 导入计划码；再输一次关
function GP.Lv() return ns.db.ui and ns.db.ui.gpTest and 60 or UnitLevel("player") end
-- 12-06 用户截图「有点丑，然后加个永久关闭的按钮，加个设置」：两条底条各一个开关（整个账号存 ns.db.ui.gearPlanBar / talentBar，false = 关）
--   关着 = 开面板不为底条加载 _GearPlan（天赋那条在 _Class 的 Talents.lua 判）；设置 → 通用「角色 / 天赋面板底条」· /gi gp · /gi tbar · 底条右上角 ×
--   ⛔ 内核卡上限（6,131.4 / 6,132）：这里只留「判开关」和三个命令的转发；开关读写 GP.Set、设置组、/gi gptest 的真身都在 _GearPlan（GearPlan.lua）
--   命令（gp / tbar / gptest）没加载时先 LoadAddOn _GearPlan 再转过去（加载后真身盖掉这里）；设置页第一次打开时也加载它（它登记「通用」里那组开关）
ns.ExtraSlash = ns.ExtraSlash or {}
for _, s in ipairs({ "gp", "tbar", "gptest" }) do
    local me
    me = function(...) if GP.Load() and ns.ExtraSlash[s] ~= me then return ns.ExtraSlash[s](...) end end
    ns.ExtraSlash[s] = me
end
ns._LateSettings = ns._LateSettings or {}
ns._LateSettings[#ns._LateSettings + 1] = GP.Load
table.insert(ns.modules, function()
    if ns.GearPlanGet() then C_Timer.After(2, GP.Load) end
    local f = PaperDollFrame
    if f then f:HookScript("OnShow", function() if GP.Lv() >= 10 and not (ns.db.ui and ns.db.ui.gearPlanBar == false) then GP.Load() end end) end   -- 12-05 用户「练级的角色…开始都可以看」：60 → 10 级；12-06 底条关了不加载
end)
