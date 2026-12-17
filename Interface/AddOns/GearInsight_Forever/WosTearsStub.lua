-- 12-16 深穴 · 悲伤之井「腐化之泪」出现倒计时的内核桩（HOLD，和 _Raid 的 WosTears.lua 一起解除）
--   ① 设置 → 通用「团本」组常驻 3 项（总开关 / 音效 / 模拟一次），没加载 _Raid 也能搜「腐化之泪 / 悲伤之井 / 倒计时」
--   ② 进团本副本 + 开关开着 → 加载 _Raid（WosTears.lua 自己按进出团本注册首领战开始 / 结束，只在悲伤之井这场跑）
--   默认：总开关开、音效开（同苍穹之怒监控 raid.bw / raid.bwsnd：只本地提示的默认开）；⛔ 不发言（这功能没有任何发言）
--   ⛔ 内核卡上限：不建框体（借 BagStub.lua 的 ns._BagStubEv）、不用 OnUpdate、不碰战斗日志事件；排在 RaidStub.lua 后面（往它的设置组里加）
local _, ns = ...
if not (ns.SettingsGroup and ns.SettingsGroup("raid") and ns.AddSettingItem) then return end   -- 「团本」组没登记 = _Raid 没装 / 被禁用，这功能也用不了
local A = "GearInsight_Forever_Raid"
local function load()
    if ns.Raid == nil then ns.Raid = false; pcall((C_AddOns and C_AddOns.LoadAddOn) or LoadAddOn, A) end
    return ns.Raid
end
local function T() local t = ns.db.raidTears; if type(t) ~= "table" then t = {}; ns.db.raidTears = t end; return t end
local function c(id, k, cn, en, kw, ind)
    local function f(v)
        local t = T()
        if v == nil then if t[k] == nil then return true end; return t[k] and true or false end
        t[k] = v and true or false
        local R = ns.Raid
        if R and R.WT and R.WT.Zone then pcall(R.WT.Zone) end
        if v and k == "on" and GetInstanceInfo and select(2, GetInstanceInfo()) == "raid" then load() end
    end
    ns.AddSettingItem("raid", { type = "check", id = id, indent = ind, keys = kw, get = f, set = f, text = function() return ns.L(cn, en) end })
end
c("raid.wt", "on", "腐化之泪倒计时（深穴 · 悲伤之井）：每波小怪出现前倒计时，到点前 5 秒醒目提示（看到真的出现就按实际时间校准；不发言）",
    "Corrupted Tears timer (Barrow Deeps · Well of Sorrow): countdown to each add wave, alert 5s before (calibrates on real spawns; never posts)",
    "腐化之泪 悲伤之井 倒计时 深穴 小怪 计时 首领 计时条 tears well of sorrow timer")
c("raid.wtsnd", "sound", "腐化之泪倒计时音效（到点前 5 秒响一声）", "Corrupted Tears timer sound (5s before)", "腐化之泪 悲伤之井 倒计时 音效 声音", 18)
ns.AddSettingItem("raid", { type = "button", id = "raid.wttest", indent = 18, w = 240, keys = "腐化之泪 悲伤之井 倒计时 模拟 测试",
    text = function() return ns.L("模拟一次（8 秒后出一波，看效果；倒计时条可拖动）", "Test (a wave in 8s; drag the bar to move it)") end,
    click = function() local R = load(); if R and R.WT then R.WT.Test() end end })
local ev = ns._BagStubEv
if not ev then return end
pcall(ev.RegisterEvent, ev, "PLAYER_ENTERING_WORLD")
pcall(ev.RegisterEvent, ev, "ZONE_CHANGED_NEW_AREA")
ev:HookScript("OnEvent", function(_, e)
    if (e ~= "PLAYER_ENTERING_WORLD" and e ~= "ZONE_CHANGED_NEW_AREA") or not ns.db then return end
    local t = ns.db.raidTears
    if t and t.on == false then return end
    if GetInstanceInfo and select(2, GetInstanceInfo()) == "raid" then load() end
end)
