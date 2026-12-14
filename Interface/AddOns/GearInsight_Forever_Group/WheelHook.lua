-- 12-14 用户「做一个快速吃药桌面转盘」：_Wheel 子插件的开关 + 登录触发（HOLD，和 _Wheel 一起解除；HOLD = 这个文件不进包 = 什么都不做）
--   ⛔ 内核（批 6305，实测 6,303）卡上限 → 照饰品小窗口 TrinketWinHook.lua 挂在登录就加载的组队信标里
--   开关默认关：关着 = 不 LoadAddOn _Wheel（登录内存 0 增量）；开关登记在这里（设置 → 通用「界面」组，可搜「吃药 / 转盘」），子插件没加载也能打开
--   打开 = 当场 LoadAddOn（战斗中加载的话安全框体等脱战再建）；关掉 = 收起转盘 + 解除快捷键，下次登录不再加载
--   信标被设成「点了才加载」（功能中心关了「组队」）= 登录没有转盘，等信标加载才出来（同饰品小窗口，已知限制）
--   ⛔ 排在 TrinketWinHook.lua 后面（信标最后一个文件）
local _, ns = ...; ns = _G.GearInsightForever or ns
local function L(cn, en) return ns.L and ns.L(cn, en) or cn end
local function on() local w = ns.db and ns.db.wheel; return w ~= nil and w.on == true end
local function load()
    if ns.Wheel == nil then ns.Wheel = false; pcall((C_AddOns and C_AddOns.LoadAddOn) or LoadAddOn, "GearInsight_Forever_Wheel") end
    return ns.Wheel
end
local g = ns.SettingsGroup and ns.SettingsGroup("ui")
if g and g.items then
    local have
    for _, it in ipairs(g.items) do if it.id == "wheel.on" then have = true end end
    if not have then
        for _, it in ipairs({
            { type = "head", id = "wheel.head", text = function() return L("快速吃药转盘（测试中）", "Consumable wheel (testing)") end },
            { type = "check", id = "wheel.on", keys = "吃药 转盘 喝药 药水 消耗品 治疗石 合剂 食物 快捷键 wheel potion consumable ring",
              text = function() return L("启用快速吃药转盘：按住快捷键弹出一圈背包里的消耗品，移向一格松开就用（战斗中可用，快捷键要自己设）",
                  "Consumable wheel: hold a key to pop up your bag consumables, point and release to use (works in combat; set the key yourself)") end,
              get = on,
              set = function(v)
                  if not ns.db then return end
                  if v then
                      ns.db.wheel = ns.db.wheel or {}
                      ns.db.wheel.on = true
                      local W = load()
                      if W then W.Enable() else ns.Print(L("没找到吃药转盘子插件 GearInsight_Forever_Wheel（插件列表里要勾上）", "GearInsight_Forever_Wheel is missing or disabled")) end
                  else
                      if ns.db.wheel then ns.db.wheel.on = nil end
                      if ns.Wheel then ns.Wheel.Disable() end
                  end
              end },
        }) do it.group = g; g.items[#g.items + 1] = it end
    end
end
if ns.db then
    if on() then load() end
else
    local f = CreateFrame("Frame")
    f:RegisterEvent("PLAYER_LOGIN")
    f:SetScript("OnEvent", function(self) self:UnregisterAllEvents(); if on() then load() end end)
end
