-- 12-14 用户「做一个快速吃药桌面转盘」：_Wheel 子插件的开关 + 登录触发（HOLD，和 _Wheel 一起解除；HOLD = 这个文件不进包 = 什么都不做）
--   ⛔ 内核（批 6305，实测 6,303）卡上限 → 照饰品小窗口 TrinketWinHook.lua 挂在登录就加载的组队信标里
--   12-15 用户拍板「默认开」（见下面 ns.WheelMigrate）；关着 = 不 LoadAddOn _Wheel（登录内存 0 增量）；开关登记在这里（设置 → 通用「界面」组，可搜「吃药 / 转盘」），子插件没加载也能打开
--   12-14 默认「常驻显示」（Wheel.lua ④）：打开就出现在屏幕上，不用设快捷键
--   打开 = 当场 LoadAddOn（战斗中加载的话安全框体等脱战再建）；关掉 = 收起转盘 + 解除快捷键，下次登录不再加载
--   信标被设成「点了才加载」（功能中心关了「组队」）= 登录没有转盘，等信标加载才出来（同饰品小窗口，已知限制）
--   ⛔ 排在 TrinketWinHook.lua 后面（信标最后一个文件）
local _, ns = ...; ns = _G.GearInsightForever or ns
-- 12-16 用户「设置里搜「驱散」搜不到」：开关 + 登录触发已挪到内核 GroupHookStub.lua（_Group 点了才加载时也登记 / 拉起）→ 内核有桩就整个跳过；下面只在旧内核 + 新信标混装时才跑
if ns._wheelStub then return end
local function L(cn, en) return ns.L and ns.L(cn, en) or cn end
-- 12-15 用户拍板「吃药转盘默认开」：一次性迁移（存档 wheel.v = 2；参照自动发言改默认的做法，只迁一次，之后完全听存档）
--   · 没有 wheel 段（新账号 / 从没碰过）或者是空表 → 开
--   · on = true → 照旧开
--   · 有 wheel 段、on 不是 true、表里有东西（dockHide / dockPos / dockTold / mode / layout / cats / pin / hide …）→ 保持关：
--     DEF 从来没往存档写过 wheel（默认值都在代码里），所以有内容的 wheel 段只能是玩家开过（勾选会建表）后又关掉，
--     或网易DD 包 12-15 之前强制显示时玩家拖过 / 藏过 / 点过；12-15 之前「关」写的是 on = nil，分不出是不是手动关的 → 一律按手动关、不打扰
--   · 迁移之后「关」写 on = false（明确是玩家关的），默认开只认 v = 2 之前没设置过的
--   ⛔ 网易DD 包把组队信标和 _Wheel 并进主插件、文件比 ADDON_LOADED 先跑（ns.db 还没有）→ 迁移做成函数，开关读的时候（W.On / 这里的 on）先调一次，幂等
function ns.WheelMigrate()
    local db = ns.db
    if not db then return end
    local w = db.wheel
    if type(w) ~= "table" then db.wheel = { on = true, v = 2 }; return end
    if w.v == 2 then return end
    if w.on ~= true and next(w) == nil then w.on = true end
    w.v = 2
end
local function on() ns.WheelMigrate(); local w = ns.db and ns.db.wheel; return w ~= nil and w.on == true end
local function load()
    if ns.Wheel == nil then ns.Wheel = false; pcall((C_AddOns and C_AddOns.LoadAddOn) or LoadAddOn, "GearInsight_Forever_Wheel") end
    return ns.Wheel
end
if ns.AddSettingItem then   -- 12-14 走 ns.AddSettingItem：同时登记 ITEMS 索引（原来直接往 items 末尾塞，「前往」/ ns.SettingItem 找不到）；同 id 已有自动跳过
    do
        for _, it in ipairs({
            { type = "head", id = "wheel.head", text = function() return L("快速吃药转盘（测试中）", "Consumable wheel (testing)") end },
            { type = "check", id = "wheel.on", keys = "吃药 转盘 喝药 药水 消耗品 治疗石 合剂 食物 快捷键 wheel potion consumable ring",
              text = function() return L("启用快速吃药转盘：屏幕上常驻一圈背包里的消耗品，点哪格用哪格（战斗中可点；也可改成按快捷键弹出）",
                  "Consumable wheel: a ring of your bag consumables stays on screen, click one to use it (works in combat; can also pop up on a key)") end,
              get = on,
              set = function(v)
                  if not ns.db then return end
                  if v then
                      ns.db.wheel = ns.db.wheel or {}
                      ns.db.wheel.on = true
                      ns.db.wheel.dockHide = nil   -- 12-15 勾选 = 要它出来：清掉以前「藏起来」的状态（DD 包里没勾时可能被 /giwheel / 快捷键藏过）
                      local W = load()
                      if W then W.Enable() else ns.Print(L("没找到吃药转盘子插件 GearInsight_Forever_Wheel（插件列表里要勾上）", "GearInsight_Forever_Wheel is missing or disabled")) end
                  else
                      ns.db.wheel = ns.db.wheel or {}
                      ns.db.wheel.on = false   -- 12-15 默认开以后：手动关写成 false（v = 2 之后只有玩家自己会写它）
                      ns.db.wheel.v = 2
                      if ns.Wheel then ns.Wheel.Disable() end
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
