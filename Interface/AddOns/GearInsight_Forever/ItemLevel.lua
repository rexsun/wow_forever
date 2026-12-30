-- 11-10 共建看板 GI-213「需要装等插件」：《无限》客户端（经典旧世引擎）鼠标提示不写物品等级，角色面板也没有平均装等 →
--   ① 装备的鼠标提示加一行「物品等级 N」（提示里已经有就不加）
--   ② 角色面板：每个装备格底部写装等（品质色），面板顶上写「平均装等 X」（12-15 起：官方 GetAverageItemLevel 优先，兜底 16 格，见 IL.Average）
--   ③ 背包：装备格底部写装等（经典背包框 ContainerFrameN / ContainerFrameNItemM）
--   开关 ns.db.ui.ilvl（nil = 开）：设置页「界面」栏 / /gi ilvl on|off
--   12-15 用户截图（Rurutia 整合 UI = EllesmereUI 换皮）「UI」：每格装等画了两遍 —— 图标外侧品质色那个是 EllesmereUI 角色面板画的
--     （EllesmereUIDB.showItemLevel，它的「Show Item Level」，默认开），图标里底部那个是我们 →
--     角色面板「装备格装等」三档 ns.db.ui.ilvlSlot：nil = 自动（别的界面已经在格子上画装等就不画）/ "on" 总是显示 / "off" 不显示；
--     自动判据 IL.OtherUI：① EllesmereUI 无限版角色面板装等开着（换皮没被关）② 格子按钮上已有别人的字、内容就是这件的装等。
--     平均装等那一行、背包格、鼠标提示不受这一档影响；格子字缩到 10 号描边，只占底部中间（左上耐久 / 右上 BiS 角标）
-- ⛔ 不碰暴雪全局、只 HookScript / hooksecurefunc；字是我们自己建的子框（不吃鼠标，不是安全框）
local _, ns = ...
local L = function(cn, en) return ns.L(cn, en) end

local IL = {}
ns.ItemLevel = IL

function IL.Enabled() return not (ns.db and ns.db.ui and ns.db.ui.ilvl == false) end
function IL.SetOn(on)
    ns.db.ui = ns.db.ui or {}
    if on then ns.db.ui.ilvl = nil else ns.db.ui.ilvl = false end
    IL.RefreshAll()
end

local clean = ns._Clean   -- Obs.lua

-- 链接 / ID → 装等, 品质, 装备位（不是装备 → nil）
local NOT_GEAR = { [""] = true, INVTYPE_NON_EQUIP = true, INVTYPE_NON_EQUIP_IGNORE = true, INVTYPE_BAG = true, INVTYPE_QUIVER = true,
    INVTYPE_AMMO = true, INVTYPE_BODY = true, INVTYPE_TABARD = true }
function IL.Info(item)
    item = clean(item)
    if not item then return nil end
    local get = (C_Item and C_Item.GetItemInfo) or GetItemInfo
    if not get then return nil end
    local ok, _, _, q, lv, _, _, _, _, loc = pcall(get, item)
    if not ok then return nil end
    lv, q, loc = tonumber(clean(lv)), tonumber(clean(q)), clean(loc)
    if not lv or lv <= 0 or NOT_GEAR[loc or ""] then return nil end
    return lv, q or 1, loc
end

local function qcolor(q)
    local c = ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[q or 1]
    if c then return c.r, c.g, c.b end
    return 1, 1, 1
end

-- 给一个按钮挂装等字（我们自己的子框，不吃鼠标；GI-499：弱表记映射，不往暴雪格子写字段）
local ilvlLabels = setmetatable({}, { __mode = "k" })
local ilvlTip = setmetatable({}, { __mode = "k" })
IL._labels, IL._tipDone = ilvlLabels, ilvlTip
local function label(b)
    local f = ilvlLabels[b]
    if f then return f end
    f = CreateFrame("Frame", nil, b)
    f:SetAllPoints(b)
    if f.EnableMouse then f:EnableMouse(false) end
    f:SetFrameLevel((b.GetFrameLevel and b:GetFrameLevel() or 0) + 3)
    f.t = f:CreateFontString(nil, "OVERLAY", "NumberFontNormalSmall")
    local font = f.t.GetFont and f.t:GetFont()
    if font then f.t:SetFont(font, 10, "OUTLINE") end   -- 12-15 小号描边：换皮的模板字号偏大、压图标
    f.t:SetPoint("BOTTOM", 0, 2)
    ilvlLabels[b] = f
    return f
end
IL.Label = label

local function setLabel(b, item, skip)
    if not b then return end
    local lv, q = nil, nil
    if IL.Enabled() then lv, q = IL.Info(item) end
    if lv and skip and skip(b, lv) then lv = nil end
    local f = ilvlLabels[b]
    if not lv then if f then f:Hide() end return end
    f = label(b)
    f.t:SetText(lv)
    f.t:SetTextColor(qcolor(q))
    f:Show()
end
IL.SetLabel = setLabel

-- ---------- 角色面板 ----------
IL.SLOTS = { "HeadSlot", "NeckSlot", "ShoulderSlot", "BackSlot", "ChestSlot", "WristSlot", "HandsSlot", "WaistSlot", "LegsSlot", "FeetSlot",
    "Finger0Slot", "Finger1Slot", "Trinket0Slot", "Trinket1Slot", "MainHandSlot", "SecondaryHandSlot", "RangedSlot" }

local slotId = ns.BisCorner._SlotId   -- BisCorner.lua
local slotButton = ns.BisCorner._SlotButton
local function equipped(inv)
    local id = slotId(inv)
    local link = id and GetInventoryItemLink and clean(GetInventoryItemLink("player", id))
    return link
end

-- 平均装等（12-15 用户截图：46 级圣骑士我们写 37.6、EllesmereUI 写 40.00 —— 各格加起来 640，640/17=37.6、640/16=40.00，
--   圣物格空着被我们算进了分母。用户原则「只用官方数据」）→ 面板顶上 / 「发给队长」/ /gi ilvl 提示三处都只调这一个函数：
--   ① 优先暴雪官方 GetAverageItemLevel() 的第二个返回值 avgItemLevelEquipped（身上装备的平均；第一个返回值把背包里更好的也算进去，不用）。
--      函数存在且返回值 > 0 才用；pcall + 探测能不能做算术（正式服 12.0.5+ 污染链会返回 secret number，在入口洗掉）。
--      C_PaperDollInfo 里只有 GetInspectItemLevel(unit)（看别人的），没有比它更合适的「自己身上平均」接口。
--   ② 兜底公式与官方一致：16 格 = 头 项链 肩 披风 胸 腕 手 腰 腿 脚 戒指×2 饰品×2 主手 副手；空格算 0；
--      双手武器且副手空 → 主手算两次；衬衣、战袍不算。
--      远程 / 圣物 / 神像 / 图腾格（INVSLOT_RANGED = 18）不计入：现代引擎（经典旧世客户端同一套代码）的 GetAverageItemLevel
--      早已没有远程格的口径，查不到经典旧世专门的说明；以 12-15 实测为准 —— 同一角色官方 / EllesmereUI 给的就是 640/16 = 40.00。
IL.AVG_SLOTS = { "HeadSlot", "NeckSlot", "ShoulderSlot", "BackSlot", "ChestSlot", "WristSlot", "HandsSlot", "WaistSlot", "LegsSlot", "FeetSlot",
    "Finger0Slot", "Finger1Slot", "Trinket0Slot", "Trinket1Slot", "MainHandSlot", "SecondaryHandSlot" }

local function officialAvg()
    if type(GetAverageItemLevel) ~= "function" then return nil end
    local ok, _, eq = pcall(GetAverageItemLevel)
    if not ok then return nil end
    eq = tonumber(clean(eq))
    if not eq or not pcall(function() return eq + 0 end) then return nil end
    if eq > 0 then return eq end
end

function IL.CalcAverage()
    local sum, any = 0, false
    local mainLv, mainLoc, offEmpty
    for _, inv in ipairs(IL.AVG_SLOTS) do
        local lv, _, loc = IL.Info(equipped(inv))
        if lv then sum = sum + lv; any = true end
        if inv == "MainHandSlot" then mainLv, mainLoc = lv, loc end
        if inv == "SecondaryHandSlot" then offEmpty = (lv == nil) end
    end
    if not any then return nil end
    if offEmpty and mainLv and mainLoc == "INVTYPE_2HWEAPON" then sum = sum + mainLv end
    return sum / #IL.AVG_SLOTS
end

function IL.Average()
    return officialAvg() or IL.CalcAverage()
end

-- ---------- 装备格装等：自动 / 总是 / 不显示（12-15）----------
IL.SLOT_MODES = { "auto", "on", "off" }
function IL.SlotMode()
    local v = ns.db and ns.db.ui and ns.db.ui.ilvlSlot
    return (v == "on" or v == "off") and v or "auto"
end
function IL.SetSlotMode(v)
    ns.db.ui = ns.db.ui or {}
    ns.db.ui.ilvlSlot = (v == "on" or v == "off") and v or nil
    pcall(IL.UpdatePanel)
end
-- 别的界面在不在角色面板格子上画装等：EllesmereUI 无限版（Rurutia 整合 UI 就是它）→ "EllesmereUI"；不在 → nil
local function euiIlvl()
    local E, db = _G.EllesmereUI, _G.EllesmereUIDB
    if not (type(E) == "table" and E.IS_FOREVER and type(db) == "table") then return nil end
    if db.showItemLevel == false or db.themedCharacterSheet == false then return nil end
    local k = E.BlizzWindowSkinsKilled
    if type(k) == "function" then local ok, v = pcall(k); if ok and v then return nil end end
    return "EllesmereUI"
end
IL.EuiIlvl = euiIlvl
-- 格子按钮上（含子框）有没有别人的字正写着这件的装等（我们自己的子框 / BiS 角标跳过）
local function sameText(fs, want)
    if not (fs and fs.GetObjectType and fs:GetObjectType() == "FontString" and fs.IsShown and fs:IsShown()) then return false end
    local t = clean(fs:GetText())
    return type(t) == "string" and t:match("^%s*(%d+)%s*$") == want
end
function IL.OtherUI(b, lv)
    local who = euiIlvl()
    if who or not (b and b.GetRegions and lv) then return who end
    local want, mine = tostring(lv), ilvlLabels[b]
    local function scan(f)
        for _, r in ipairs({ f:GetRegions() }) do if sameText(r, want) then return true end end
    end
    if scan(b) then return "slot" end
    for _, k in ipairs(b.GetChildren and { b:GetChildren() } or {}) do
        if k ~= mine and k.host ~= b and k.GetRegions and scan(k) then return "slot" end
    end
end
local function skipSlot(b, lv)
    local m = IL.SlotMode()
    if m == "off" then return true end
    return m == "auto" and IL.OtherUI(b, lv) ~= nil
end
IL._SkipSlot = skipSlot

local avgFrame
local function panel() return _G.PaperDollFrame or _G.CharacterFrame end
function IL.UpdatePanel()
    local p = panel()
    if not (p and p.IsShown and p:IsShown()) then return end
    for _, inv in ipairs(IL.SLOTS) do setLabel(slotButton(inv), equipped(inv), skipSlot) end
    if not avgFrame then
        avgFrame = CreateFrame("Frame", nil, p); avgFrame:SetSize(160, 22)
        avgFrame:SetPoint("TOP", p, "TOP", 0, -56)
        avgFrame.t = avgFrame:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        avgFrame.t:SetPoint("CENTER")
        IL.avgFrame = avgFrame   -- 12-16「发给队长」按钮贴着这行文字放（GearApply.lua）
    end
    local a = IL.Enabled() and IL.Average()
    if a then
        avgFrame._avg = a
        if IL.StyleAvg then IL.StyleAvg(avgFrame, a) else avgFrame.t:SetText(string.format(L("平均装等 %.1f", "Avg iLvl %.1f"), a)) end
        avgFrame:Show()
    else
        avgFrame:Hide()
    end
end

-- ---------- 背包 ----------
local function containerLink(bag, slot)
    if C_Container and C_Container.GetContainerItemLink then return clean(C_Container.GetContainerItemLink(bag, slot)) end
    if GetContainerItemLink then return clean(GetContainerItemLink(bag, slot)) end
end
function IL.UpdateBags()
    for i = 1, (NUM_CONTAINER_FRAMES or 13) do
        local cf = _G["ContainerFrame" .. i]
        if cf and cf.IsShown and cf:IsShown() then
            local bag = cf.GetID and cf:GetID()
            local size = tonumber(rawget(cf, "size")) or 36
            for j = 1, size do
                local b = _G["ContainerFrame" .. i .. "Item" .. j]
                if b and b.GetID and bag then setLabel(b, containerLink(bag, b:GetID())) end
            end
        end
    end
end

function IL.RefreshAll()
    pcall(IL.UpdatePanel)
    pcall(IL.UpdateBags)
end

-- ---------- 鼠标提示 ----------
local function hasIlvlLine(tt)
    local name = tt.GetName and tt:GetName()
    if not name then return false end
    for i = 2, math.min(tt.NumLines and tt:NumLines() or 0, 8) do
        local fs = _G[name .. "TextLeft" .. i]
        local t = fs and clean(fs:GetText())
        if type(t) == "string" and (t:find("物品等级", 1, true) or t:find("Item Level", 1, true) or t:find("物品等級", 1, true)) then return true end
    end
    return false
end
function IL.AddToTooltip(tt, item)
    if not IL.Enabled() or not item or ilvlTip[tt] == item then return false end
    local lv = IL.Info(item)
    if not lv or hasIlvlLine(tt) then return false end
    ilvlTip[tt] = item
    tt:AddLine(string.format(L("物品等级 %d", "Item Level %d"), lv), 1, 0.82, 0)
    tt:Show()
    return true
end

local function hook()
    if TooltipDataProcessor and Enum and Enum.TooltipDataType and Enum.TooltipDataType.Item then
        TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Item, function(tt, d)
            local item = d and (clean(d.hyperlink) or clean(d.id))
            if item then pcall(IL.AddToTooltip, tt, item) end
        end)
    end
    for _, tt in ipairs({ GameTooltip, ItemRefTooltip }) do
        if tt then
            tt:HookScript("OnTooltipCleared", function(self) ilvlTip[self] = nil end)
            if not (TooltipDataProcessor and Enum and Enum.TooltipDataType) and tt:HasScript("OnTooltipSetItem") then
                tt:HookScript("OnTooltipSetItem", function(self)
                    local _, link = self:GetItem()
                    if link then pcall(IL.AddToTooltip, self, link) end
                end)
            end
        end
    end
    local p = panel()
    if p and p.HookScript then
        p:HookScript("OnShow", function()
            pcall(IL.UpdatePanel)
            if C_Timer and C_Timer.After then C_Timer.After(0, function() pcall(IL.UpdatePanel) end) end
        end)
    end
    for i = 1, (NUM_CONTAINER_FRAMES or 13) do
        local cf = _G["ContainerFrame" .. i]
        if cf and cf.HookScript then cf:HookScript("OnShow", function() pcall(IL.UpdateBags) end) end
    end
    if hooksecurefunc and type(_G.ContainerFrame_Update) == "function" then
        hooksecurefunc("ContainerFrame_Update", function() pcall(IL.UpdateBags) end)
    end
end
table.insert(ns.modules, function() pcall(hook) end)

local ev = CreateFrame("Frame")
IL.ev = ev
for _, e in ipairs({ "PLAYER_EQUIPMENT_CHANGED", "BAG_UPDATE_DELAYED", "GET_ITEM_INFO_RECEIVED" }) do pcall(ev.RegisterEvent, ev, e) end
local pending = false
ev:SetScript("OnEvent", function()
    if pending then return end
    pending = true
    local function run() pending = false; IL.RefreshAll() end
    if C_Timer and C_Timer.After then C_Timer.After(0.2, run) else run() end
end)
IL._event = ev:GetScript("OnEvent")   -- 测试用

ns.ExtraSlash = ns.ExtraSlash or {}
ns.ExtraSlash.ilvl = function(rest)
    local a = tostring(rest or ""):lower()
    if a == "on" or a == "off" then IL.SetOn(a == "on") end
    local avg = IL.Average()
    ns.Print((IL.Enabled() and L("装等显示开着（/gi ilvl off 关掉）", "Item level display on (/gi ilvl off)")
        or L("装等显示关了（/gi ilvl on 打开）", "Item level display off (/gi ilvl on)"))
        .. (avg and string.format(L("；你现在平均装等 %.1f", "; your average item level is %.1f"), avg) or ""))
end
ns.ExtraSlash["装等"] = ns.ExtraSlash.ilvl
