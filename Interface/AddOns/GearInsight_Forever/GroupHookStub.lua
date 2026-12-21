-- 12-16 用户「设置里搜「驱散」搜不到「启用驱散面板」」：驱散面板 / 吃药转盘的总开关 + 登录触发从组队信标 _Group（DispelHook.lua / WheelHook.lua）挪到内核
--   根因：开关原来登记在 _Group 里，_Group 被设成「点了才加载」（设置 → 组队「登录就加载」关掉 / 功能中心关了「组队」）时，没点过组队页签 = 开关没登记，
--     「全部设置」「功能」页都搜不到；开着的人登录也拉不起面板 / 转盘（要等点组队才出来）
--   现在：内核登录就登记（ns.AddSettingItem 同 id 已有跳过 → 这里先登记，_Group 两个钩子开头认 ns._dispelStub / ns._wheelStub 直接返回，不会登记第二份）；
--     勾选 = 直接 LoadAddOn _Dispel / _Wheel（不经 _Group：两个子插件只依赖主插件）；登录时开关开着 = 这里 PLAYER_LOGIN 拉起，不再依赖 _Group 登录加载
--   ⛔ 读写和原钩子完全相同的存档键（ns.db.dispel.on / ns.db.wheel.on + v = 2 迁移），set / get / 文字 / 搜索关键词照抄；改这里要同步两个钩子（它们只在旧内核 + 新信标混装时才跑）
--   ⛔ 驱散职业专属：只有 牧师 / 骑士 / 萨满 / 德鲁伊 / 法师 且 _Dispel 不是 MISSING（网易DD 包不带）才登记、才加载；其它职业设置里没有这一项、零加载
--   ⛔ 排在主插件 toc 最后（Settings.lua 之后；设置 →「界面」组里排在内核自带项后面，同原来在信标里的位置）；功能中心的两条在 Features.lua（sw = dispel.on / wheel.on）
local _, ns = ...
ns._dispelStub, ns._wheelStub, ns._trinketWinStub = true, true, true
local function L(cn, en) return ns.L and ns.L(cn, en) or cn end
local loadAddOn = (C_AddOns and C_AddOns.LoadAddOn) or LoadAddOn
local items = {}

-- ---------- 饰品小窗口（12-21 从 _Group/TrinketWinHook.lua 挪到内核：关掉组队登录加载 / PerfGuard 暂停组队时饰品小窗不再消失）----------
local function trinketLoad()
    if ns.TrinketWin == nil then ns.TrinketWin = false; if loadAddOn then pcall(loadAddOn, "GearInsight_Forever_TrinketWin") end end
    return ns.TrinketWin
end

-- ---------- 快速吃药转盘（不分职业）----------
-- 12-15 用户拍板「吃药转盘默认开」：一次性迁移（存档 wheel.v = 2），说明见 _Group/WheelHook.lua 原注释；_Wheel 的 W.On 也调它（幂等）
--   ⛔ 网易DD 包里这里比 ADDON_LOADED 先跑（ns.db 还没有）→ 做成函数，读开关时先调
function ns.WheelMigrate()
    local db = ns.db
    if not db then return end
    local w = db.wheel
    if type(w) ~= "table" then db.wheel = { on = true, v = 2 }; return end
    if w.v == 2 then return end
    if w.on ~= true and next(w) == nil then w.on = true end
    w.v = 2
end
local function wheelOn() ns.WheelMigrate(); local w = ns.db and ns.db.wheel; return w ~= nil and w.on == true end
local function wheelLoad()
    if ns.Wheel == nil then ns.Wheel = false; if loadAddOn then pcall(loadAddOn, "GearInsight_Forever_Wheel") end end
    return ns.Wheel
end
items[#items + 1] = { type = "head", id = "wheel.head", text = function() return L("快速吃药转盘（测试中）", "Consumable wheel (testing)") end }
items[#items + 1] = { type = "check", id = "wheel.on", keys = "吃药 转盘 喝药 药水 消耗品 治疗石 合剂 食物 快捷键 wheel potion consumable ring",
    text = function() return L("启用快速吃药转盘：屏幕上常驻一圈背包里的消耗品，点哪格用哪格（战斗中可点；也可改成按快捷键弹出）",
        "Consumable wheel: a ring of your bag consumables stays on screen, click one to use it (works in combat; can also pop up on a key)") end,
    get = wheelOn,
    set = function(v)
        if not ns.db then return end
        if v then
            ns.db.wheel = ns.db.wheel or {}
            ns.db.wheel.on = true
            ns.db.wheel.dockHide = nil   -- 12-15 勾选 = 要它出来：清掉以前「藏起来」的状态
            local W = wheelLoad()
            if W then W.Enable() else ns.Print(L("没找到吃药转盘子插件 GearInsight_Forever_Wheel（插件列表里要勾上）", "GearInsight_Forever_Wheel is missing or disabled")) end
        else
            ns.db.wheel = ns.db.wheel or {}
            ns.db.wheel.on = false   -- 12-15 默认开以后：手动关写成 false
            ns.db.wheel.v = 2
            if ns.Wheel then ns.Wheel.Disable() end
        end
    end }

-- ---------- 驱散面板（职业专属）----------
local DISPEL_CLASS = { PRIEST = true, PALADIN = true, SHAMAN = true, DRUID = true, MAGE = true }
local dispelOk
do
    local _, cls = UnitClass("player")
    dispelOk = DISPEL_CLASS[cls or ""] == true
    local GAI = (C_AddOns and C_AddOns.GetAddOnInfo) or GetAddOnInfo
    if dispelOk and GAI then local ok, _, _, _, _, why = pcall(GAI, "GearInsight_Forever_Dispel"); if ok and why == "MISSING" then dispelOk = false end end
end
local function dispelOn() local d = ns.db and ns.db.dispel; return d ~= nil and d.on == true end
local function dispelLoad()
    if ns.Dispel == nil then ns.Dispel = false; if loadAddOn then pcall(loadAddOn, "GearInsight_Forever_Dispel") end end
    return ns.Dispel
end
if dispelOk then
    items[#items + 1] = { type = "head", id = "dispel.head", text = function() return L("驱散面板", "Dispel panel") end }
    items[#items + 1] = { type = "check", id = "dispel.on", keys = "驱散 驱魔 解除诅咒 消毒 祛病 清洁术 纯净术 减益 队伍框 dispel decurse cleanse curse poison disease magic",
        text = function() return L("启用驱散面板：小队伍框，有人中了我能驱的减益那一格才亮（颜色分魔法 / 诅咒 / 毒 / 疾病），点格子直接驱散，战斗中可用",
            "Dispel panel: a small group frame where a cell lights up when that member has a debuff you can remove; click it to dispel (works in combat)") end,
        get = dispelOn,
        set = function(v)
            if not ns.db then return end
            if v then
                ns.db.dispel = ns.db.dispel or {}
                ns.db.dispel.on = true
                local D = dispelLoad()
                if D then D.Enable() else ns.Print(L("没找到驱散面板子插件 GearInsight_Forever_Dispel（插件列表里要勾上，新装的要完全重启游戏）", "GearInsight_Forever_Dispel is missing or disabled")) end
            else
                if ns.db.dispel then ns.db.dispel.on = nil end
                if ns.Dispel then ns.Dispel.Disable() end
            end
        end }
end

if ns.AddSettingItem then for _, it in ipairs(items) do ns.AddSettingItem("ui", it) end end

-- 登录：开关开着就拉起（不管 _Group 有没有登录加载）；饰品小窗口关着也加载以便设置/窗口与提醒常驻找回
local function login()
    trinketLoad()
    if wheelOn() then wheelLoad() end
    if dispelOk and dispelOn() then dispelLoad() end
end
if ns.db and IsLoggedIn and IsLoggedIn() then
    login()
else
    local f = CreateFrame("Frame")
    f:RegisterEvent("PLAYER_LOGIN")
    f:SetScript("OnEvent", function(self) self:UnregisterAllEvents(); login() end)
end
