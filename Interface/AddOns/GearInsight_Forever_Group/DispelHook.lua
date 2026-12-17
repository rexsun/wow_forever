-- 12-14 用户「做驱散面板」：_Dispel 子插件的开关 + 登录触发（HOLD，和 _Dispel 一起解除；HOLD = 这个文件不进包 = 什么都不做）
--   ⛔ 职业专属（用户硬规「职业专属的只有这个职业才加载」）：只有能驱散的职业（牧师 / 骑士 / 萨满 / 德鲁伊 / 法师）才登记开关、才 LoadAddOn；
--     其它职业这里第一行就返回 = 子插件零加载、设置里也没有这一项
--   ⛔ 内核卡上限 → 照 WheelHook.lua 挂在登录就加载的组队信标里；开关默认关：关着 = 不 LoadAddOn（登录内存 0 增量）
--   开关登记在这里（设置 → 通用「界面」组，可搜「驱散」），子插件没加载也能打开；打开 = 当场 LoadAddOn（战斗中加载的话框体等脱战再建）；
--   关掉 = 收起面板，下次登录不再加载。信标被设成「点了才加载」= 登录没有面板，等信标加载才出来（同吃药转盘，已知限制）
--   ⛔ 排在 WheelHook.lua 后面（信标最后一个文件）
local _, ns = ...; ns = _G.GearInsightForever or ns
-- 12-16 用户「设置里搜「驱散」搜不到」：开关 + 登录触发已挪到内核 GroupHookStub.lua（_Group 点了才加载时也登记 / 拉起）→ 内核有桩就整个跳过；下面只在旧内核 + 新信标混装时才跑
if ns._dispelStub then return end
local DISPEL_CLASS = { PRIEST = true, PALADIN = true, SHAMAN = true, DRUID = true, MAGE = true }
local _, cls = UnitClass("player")
if not DISPEL_CLASS[cls or ""] then return end
-- 12-15 1.14.9：网易DD 包不带职业专属子插件 _Dispel → 没装（MISSING）就不登记开关
do local GAI = (C_AddOns and C_AddOns.GetAddOnInfo) or GetAddOnInfo
    if GAI then local ok, _, _, _, _, why = pcall(GAI, "GearInsight_Forever_Dispel"); if ok and why == "MISSING" then return end end end
local function L(cn, en) return ns.L and ns.L(cn, en) or cn end
local function on() local d = ns.db and ns.db.dispel; return d ~= nil and d.on == true end
local function load()
    if ns.Dispel == nil then ns.Dispel = false; pcall((C_AddOns and C_AddOns.LoadAddOn) or LoadAddOn, "GearInsight_Forever_Dispel") end
    return ns.Dispel
end
if ns.AddSettingItem then   -- 12-15 1.14.7 合版：走 ns.AddSettingItem（同时进 ITEMS 索引，设置搜索 / 「前往」找得到；同 id 已有自动跳过）
    do
        for _, it in ipairs({
            { type = "head", id = "dispel.head", text = function() return L("驱散面板", "Dispel panel") end },
            { type = "check", id = "dispel.on", keys = "驱散 驱魔 解除诅咒 消毒 祛病 清洁术 纯净术 减益 队伍框 dispel decurse cleanse curse poison disease magic",
              text = function() return L("启用驱散面板：小队伍框，有人中了我能驱的减益那一格才亮（颜色分魔法 / 诅咒 / 毒 / 疾病），点格子直接驱散，战斗中可用",
                  "Dispel panel: a small group frame where a cell lights up when that member has a debuff you can remove; click it to dispel (works in combat)") end,
              get = on,
              set = function(v)
                  if not ns.db then return end
                  if v then
                      ns.db.dispel = ns.db.dispel or {}
                      ns.db.dispel.on = true
                      local D = load()
                      if D then D.Enable() else ns.Print(L("没找到驱散面板子插件 GearInsight_Forever_Dispel（插件列表里要勾上，新装的要完全重启游戏）", "GearInsight_Forever_Dispel is missing or disabled")) end
                  else
                      if ns.db.dispel then ns.db.dispel.on = nil end
                      if ns.Dispel then ns.Dispel.Disable() end
                  end
              end },
        }) do ns.AddSettingItem("ui", it) end
    end
end
if ns.db then
    if on() then load() end
else
    local f = CreateFrame("Frame")
    f:RegisterEvent("PLAYER_LOGIN")
    f:SetScript("OnEvent", function(self) self:UnregisterAllEvents(); if on() then load() end end)
end
