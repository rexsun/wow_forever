-- HOLD：金团物价鼠标提示（12-16 用户「把时光服的上传账单功能做过来，在数据足够后，展示平均价格」）
--   数据：GearInsight 更新器每 6 小时下载的数据包 GIF_PACK.gp（网站 forever_gprice.pack_block，和 https://gearinsight.cn/wow/forever/gprice 同一份）
--     gp = { n = 近 d 天公开场次, d = 天数, ok = 数据够不够, i = { [物品ID] = { 均价, 中位价, 团数, 1 = 样本少 } } }
--     来源 = 玩家在「团本 → 金团账本」（可从 BGNext 导入）导出、到网站上传时**另外勾了「匿名计入全服物价」**的账单；网站按时光服 G团同一套门槛出价
--     （单件 ≥2 团且 ≥2 个上传者、或两人互证；剔除离群；总样本 ≥5 场 / ≥2 人才算「数据够」）。ok ~= true 或没有这件 = 不显示。
--   显示：任意物品鼠标提示（包括掉落页 / 金团账本 / 聊天链接）加一行「GI 金团均价 X 金（中位 Y · N 团）」，样本少的标出来
--   设置：设置 → 通用「团本」组「物品鼠标提示显示金团均价」，默认开；存 ns.db.goldRun.tip（nil = 开，false = 关）
--   ⛔ 插件不联网、不上传：只读数据包；价格功能免费，不认会员（国服插件治理 09-24）；不发言
--   放主插件单独一个文件：鼠标提示要常驻；HOLD 时发行包一个字节不多。排在 RaidStub.lua 后面（往它登记的「团本」设置组里加一项）
local _, ns = ...
local L = ns.L

local GP = {}
ns.GoldPrice = GP

local function db()
    if not ns.db then return nil end
    local d = ns.db.goldRun
    if type(d) ~= "table" then d = {}; ns.db.goldRun = d end
    return d
end
function GP.On()
    local d = db()
    return not (d and d.tip == false)
end
function GP.Data()
    local P = rawget(_G, "GIF_PACK")
    local g = type(P) == "table" and P.gp or nil
    return type(g) == "table" and g or nil
end
-- 物品 → 均价, 中位价, 团数, 样本少（数据不够 / 没这件 = nil）
function GP.Get(id)
    local g = GP.Data()
    if not (g and g.ok == true and type(g.i) == "table" and id) then return nil end
    local v = g.i[id]
    if type(v) ~= "table" or type(v[1]) ~= "number" or v[1] <= 0 then return nil end
    return v[1], v[2], v[3], v[4] == 1
end

-- 1234567 → 「1,234,567」
function GP.Fmt(n)
    local s = tostring(math.floor((tonumber(n) or 0) + 0.5))
    local out = s:reverse():gsub("(%d%d%d)", "%1,"):reverse()
    return (out:gsub("^,", ""))
end

function GP.Line(id)
    local avg, med, runs, low = GP.Get(id)
    if not avg then return nil end
    local s = "|cff33ff99GI|r " .. L("金团均价 ", "Gold-run avg ") .. "|cffffd100" .. GP.Fmt(avg) .. L(" 金", "g") .. "|r"
        .. L("（中位 ", " (median ") .. GP.Fmt(med or avg) .. L(" · ", " · ") .. tostring(runs or 0) .. L(" 团", " runs")
    if low then s = s .. L(" · 样本少", " · small sample") end
    return s .. L("）", ")")
end

local gpTip = setmetatable({}, { __mode = "k" })   -- GI-499：弱表记提示去重，不往暴雪 GameTooltip 写字段
GP._tip = gpTip
local function add(tt, id)
    if not id or gpTip[tt] == id or not GP.On() then return end
    local line = GP.Line(id)
    if not line then return end
    gpTip[tt] = id
    tt:AddLine(line, 1, 0.82, 0.4)
    tt:Show()
end
GP._Add = add   -- 测试用

local function hook()
    if TooltipDataProcessor and Enum and Enum.TooltipDataType and Enum.TooltipDataType.Item then
        TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Item, function(tt, data)
            local id = data and data.id
            if not id or (ns.Secret and ns.Secret(id)) then return end
            pcall(add, tt, id)
        end)
    end
    for _, tt in ipairs({ GameTooltip, ItemRefTooltip }) do
        if tt then
            tt:HookScript("OnTooltipCleared", function(self) gpTip[self] = nil end)
            if not (TooltipDataProcessor and Enum and Enum.TooltipDataType) and tt:HasScript("OnTooltipSetItem") then
                tt:HookScript("OnTooltipSetItem", function(self)
                    local _, link = self:GetItem()
                    if not link or (ns.Secret and ns.Secret(link)) then return end
                    pcall(add, self, tonumber(link:match("item:(%d+)")))
                end)
            end
        end
    end
end

-- 设置项：「团本」组里（RaidStub.lua 登记的组）；文字带上当前数据状态
local function status()
    local g = GP.Data()
    if not g then return L("（要装 GearInsight 更新器才有数据）", " (needs the GearInsight updater for data)") end
    if g.ok ~= true then
        return L("（全服已收集 ", " (") .. tostring(tonumber(g.n) or 0) .. L(" 场，攒够后显示）", " runs collected so far; shows once there are enough)")
    end
    local n = 0
    if type(g.i) == "table" then for _ in pairs(g.i) do n = n + 1 end end
    return L("（近 ", " (last ") .. tostring(g.d or 30) .. L(" 天 ", " days: ") .. tostring(g.n or 0) .. L(" 场，", " runs, ") .. n .. L(" 件有价）", " items priced)")
end
local ITEM = { type = "check", id = "raid.gprice", keys = "金团 物价 均价 价格 鼠标提示 G团 gdkp price tooltip 账单",
    text = function() return L("物品鼠标提示显示金团均价（网站玩家上传的金团账单统计）", "Show gold-run average prices in item tooltips (from uploaded ledgers)") .. status() end,
    get = function() return GP.On() end,
    set = function(v) local d = db(); if d then if v then d.tip = nil else d.tip = false end end end }
if ns.SettingsGroup and ns.SettingsGroup("raid") and ns.AddSettingItem then
    ns.AddSettingItem("raid", ITEM)
elseif ns.RegisterSettings then      -- 「团本」组没登记（_Raid 子插件被禁用 / 缺失时 RaidStub.lua 提前返回）→ 自己单独一组，开关照样找得到
    ns.RegisterSettings({ key = "gprice", order = 47.9, data = "general",
        title = function() return L("金团物价", "Gold-run prices") end, short = function() return L("金团物价", "Gold prices") end,
        items = { ITEM } })
end

table.insert(ns.modules, function() pcall(hook) end)
