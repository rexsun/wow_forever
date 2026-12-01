-- 11-28 任务物品「去哪刷」的内核桩（HOLD，和 _QuestFarm 子插件一起解除；HOLD = 这个文件不进包 = 什么都不做）
--   第一次 QUEST_DETAIL / QUEST_PROGRESS / 打开任务日志才 LoadAddOn 子插件；开关（升级指引组「任务要的物品去哪刷」，ns.db.qFarm）由子插件加载时登记、自己判
--   ⛔ 内核只剩几 KB（离线实测带设置项的桩 +2.4 KB、这样 +1.3 KB）：不建框体（借 BagStub.lua 的 ns._BagStubEv）、只一个函数；排在 BagStub.lua 后面
--   关着也加载（设置项在子插件里，要能再打开）：子插件的数据文件关着时直接 return，不占数据那 150 多 KB
local _, ns = ...
local ev = ns._BagStubEv
if not ev then return end
local function f(_, e)   -- 事件钩子 (框, 事件) / 任务日志 OnShow (框)
    if ns.QuestFarm == nil and (e == nil or e == "QUEST_DETAIL" or e == "QUEST_PROGRESS") then
        ns.QuestFarm = false; pcall((C_AddOns and C_AddOns.LoadAddOn) or LoadAddOn, "GearInsight_Forever_QuestFarm")
    end
end
ev:RegisterEvent("QUEST_DETAIL")
ev:RegisterEvent("QUEST_PROGRESS")
ev:HookScript("OnEvent", f)
if QuestLogFrame then QuestLogFrame:HookScript("OnShow", f) end
