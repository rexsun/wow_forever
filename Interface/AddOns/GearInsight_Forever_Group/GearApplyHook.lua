-- 12-15 「发给队长」（一键把装等 + 职责专精 + 装备链接密给队长求组）_GearApply 子插件的开关 + 触发（HOLD，和 _GearApply 一起解除；HOLD = 这个文件不进包 = 什么都不做）
--   ⛔ 内核登录内存没余量 → 照 WheelHook.lua 挂在登录就加载的组队信标里，只放开关 + 两个触发点，逻辑全在按需加载的 _GearApply：
--     · 打开角色面板（开关开着）才 LoadAddOn _GearApply，画「平均装等」旁的「发给队长」按钮
--     · 副本组队「求组」列表画一行时 DungeonChat.lua 调 ns.GearApplyRow → 加载 _GearApply 画「附装备」
--   开关默认开，登记在设置 → 装备「装等」组（可搜「发给队长 / 附装备 / 求组」），子插件没加载也能关
--   ⛔ 排在 DispelHook.lua 后面（信标最后一个文件）
local _, ns = ...; ns = _G.GearInsightForever or ns
local function L(cn, en) return ns.L and ns.L(cn, en) or cn end
local function on() local g = ns.db and ns.db.gearApply; return not (g and g.off == true) end
local function load()
    if ns.GearApply == nil then ns.GearApply = false; pcall((C_AddOns and C_AddOns.LoadAddOn) or LoadAddOn, "GearInsight_Forever_GearApply") end
    return ns.GearApply
end
local function panelShown() local p = _G.PaperDollFrame; return p and p.IsShown and p:IsShown() end
function ns.GearApplyRow(r, p)
    if not on() and not ns.GearApply then return end
    local GA = load()
    if GA then pcall(GA.DecorateRow, r, p) end
end
local g = ns.SettingsGroup and ns.SettingsGroup("ilvl")
if g and g.items then
    local have
    for _, it in ipairs(g.items) do if it.id == "gearapply.on" then have = true end end
    if not have then
        local it = { type = "check", id = "gearapply.on", group = g, keys = "发给队长 附装备 求组 进组 团本 装备 装等 密语 队长 gear apply leader lfg",
            text = function() return L("显示「发给队长」按钮（角色面板 / 组队私聊旁）：点了才把平均装等、职责专精和身上装备链接密给队长",
                "Show the Send to leader button (character panel / group apply rows): whispers your item level, spec/role and gear links only when you click") end,
            get = on,
            set = function(v)
                if not ns.db then return end
                if v then ns.db.gearApply = nil else ns.db.gearApply = { off = true } end
                if v and panelShown() then load() end
                if ns.GearApply then ns.GearApply.Refresh() end
            end }
        g.items[#g.items + 1] = it
        if ns._SettingsItems then ns._SettingsItems[it.id] = it end
    end
end
local p = _G.PaperDollFrame
if p and p.HookScript then
    p:HookScript("OnShow", function()
        if not on() then return end
        local GA = load()
        if GA then pcall(GA.UpdatePanel) end
    end)
end
