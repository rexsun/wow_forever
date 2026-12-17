-- 12-06 GI-425 游泳自动戴海加尔邮政扣环 260308 的内核桩（HOLD，和 _Mount 的 MountSwim.lua 一起解除；HOLD = 这个文件不进包 = 什么都不做）
--   ① 设置 → 通用「上马自动换胡萝卜」组里加勾选（常驻可搜；子插件菜单同一个键 ns.db.mtOpt.sw）
--   ② 进世界 / 背包变了时「上马换饰品没关 + 这项开着 + 背包 / 身上有扣环」就加载 _Mount（德鲁伊水栖形态不算上马，MountStub.lua 不会加载）
--   ⛔ 内核每个函数约 0.3 KB：不建框体（借 BagStub.lua 的 ns._BagStubEv）、取值 / 设值共用一个函数；排在 MountCommStub.lua 后面（用同一个设置组）
local _, ns = ...
local ev, g = ns._BagStubEv, ns.SettingsGroup and ns.SettingsGroup("mounttrinket")
if not (ev and g) then return end
local function f(v)   -- 不带参数 = 取值；带 true / false = 设值（false = 关，nil = 默认开；和 MountTrinket.lua 的 MT.SetOpt 同一个键 ns.db.mtOpt.sw）
    local o = ns.db.mtOpt
    if v == nil then return not (o and o.sw == false) end
    o = o or {}
    o.sw = v and true or false
    ns.db.mtOpt = o
    local MT = ns.MountTrinket
    if MT then MT.wait = true; pcall(MT.Sync) end
end
ns.AddSettingItem("mounttrinket", { type = "check", id = "mounttrinket.sw", indent = 18, get = f, set = f, keys = "游泳 海加尔邮政扣环 swim buckle",
    text = ns.L("游泳时自动戴海加尔邮政扣环（游泳速度 +5%）", "Auto-equip Hyjal Postal Buckle while swimming") })
ev:RegisterEvent("PLAYER_ENTERING_WORLD")
local n = C_Item and C_Item.GetItemCount or GetItemCount
ev:HookScript("OnEvent", function(_, e)   -- 进世界 / 背包变了、总开关没关、这项开着、背包 / 身上有扣环 → 加载 _Mount
    if (e == "PLAYER_ENTERING_WORLD" or e == "BAG_UPDATE_DELAYED" or e == "PLAYER_REGEN_ENABLED") and ns.MountTrinket == nil and not (InCombatLockdown and InCombatLockdown()) and ns.db and ns.db.mountTrinket ~= false and f() and n and (n(260308) or 0) > 0 then
        ns.MountTrinket = false; pcall((C_AddOns and C_AddOns.LoadAddOn) or LoadAddOn, "GearInsight_Forever_Mount")
    end
end)
