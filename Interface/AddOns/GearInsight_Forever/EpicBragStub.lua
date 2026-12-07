-- 12-06 拿到紫装发公会炫耀的内核桩（HOLD，和按需子插件 GearInsight_Forever_EpicBrag 一起解除；HOLD = 这个文件不进包 = 什么都不做）
--   用户截图公会频道的升级播报：「这里增加一个拿到紫装可以发公会炫耀的选项」「一天最多3次」
--   ① 聊天里「拿到物品」那句带紫色物品链接（|cffa335ee / 新客户端 |cnIQ4:）且没关 → LoadAddOn 子插件，剩下的（是不是自己的 / 是不是装备 / 每天 3 次 / 弹框）全在子插件
--   ② 第一次打开设置页（ns._LateSettings）/ 公会设置弹层（ns.OpenSettingsPopup）前加载子插件：三档设置是它画进「公会设置」的
--   ⛔ 内核卡上限、每个函数约 0.3 KB：不建框体（借 BagStub.lua 的 ns._BagStubEv），只有这三个函数；排在 BagStub.lua / Settings.lua 后面
local _, ns = ...
local ev = ns._BagStubEv
if not ev then return end
local function load()
    if ns.EpicBrag == nil then ns.EpicBrag = false; pcall(C_AddOns and C_AddOns.LoadAddOn or LoadAddOn, "GearInsight_Forever_EpicBrag") end
    return ns.EpicBrag
end
pcall(ev.RegisterEvent, ev, "CHAT_MSG_LOOT")
ev:HookScript("OnEvent", function(_, e, msg, ...)
    if e == "CHAT_MSG_LOOT" and ns.db and ns.db.epicBrag ~= "off" and type(msg) == "string" and not ns.Secret(msg)
        and (msg:find("cffa335ee", 1, true) or msg:find("IQ4:", 1, true)) then
        local EB = load()
        if EB then pcall(EB.OnLoot, msg, ...) end
    end
end)
ns._LateSettings = ns._LateSettings or {}
ns._LateSettings[#ns._LateSettings + 1] = load
local open = ns.OpenSettingsPopup
if open then ns.OpenSettingsPopup = function(...) load(); return open(...) end end
