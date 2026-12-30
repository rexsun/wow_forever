-- 12-30 军衔 PvP 装备升级预览（GearInsight_Forever_PvPUp，按需加载，登录 0 内存增长）
--   · 鼠标移到 8 种「精锐无畏XX印记」（275229, 275238-275244）或 239 件 60 级蓝装精锐 PvP 部件上：
--       ① 在主鼠标提示底部加一行「GI 升级后成品：...」提示
--       ② 在主鼠标提示旁（自动避开屏幕右缘，空间不够放左侧）实时弹出专用预览提示框，直接由游戏客户端渲染最新实时紫装属性与套装效果
--       ③ 混合职业同一部位有 2~3 套专精紫装（如骑士/牧师/德鲁伊/萨满）时，并排全部展开预览，无需翻查数据库
--   · ⛔ 绝不往暴雪 GameTooltip / ItemRefTooltip 写字段（全走弱表），不碰 ShoppingTooltip，不建 OnUpdate，过滤 issecretvalue
local _, ns = ...; ns = _G.GearInsightForever or ns
if ns.PvPUp then return end

local L = function(cn, en) return ns.L and ns.L(cn, en) or cn end
local D = ns.PvPUpData or {}
local PU = { tips = {}, pending = {} }
ns.PvPUp = PU

local seenTip = setmetatable({}, { __mode = "k" })   -- 弱表：记录每个主提示框当前处理过的物品 ID，防重复加行
local hookedTip = setmetatable({}, { __mode = "k" }) -- 弱表：记录已挂 OnHide/OnTooltipCleared 的主提示框
local activeHost, activeId = nil, nil

local function clean(v)
    if v == nil or (ns.Secret and ns.Secret(v)) or (issecretvalue and issecretvalue(v)) then return nil end
    return v
end

function PU.MyFaction()
    local f = UnitFactionGroup and select(2, pcall(UnitFactionGroup, "player"))
    f = clean(f)
    if f == "Horde" then return "H" end
    return "A"
end

function PU.MyClass()
    if not UnitClass then return nil end
    local ok, _, c = pcall(UnitClass, "player")
    return ok and clean(c) or nil
end

-- 查询 itemID 对应的升级后史诗紫装 ID 列表（印记 → 当前阵营+职业该部位的全部紫装；60蓝装 → 唯一对应紫装）
function PU.Targets(id)
    if type(id) ~= "number" then return nil end
    local epic = D.BLUE and D.BLUE[id]
    if epic then return { epic }, "blue" end
    local slot = D.SEALS and D.SEALS[id]
    if slot then
        local fac, cls = PU.MyFaction(), PU.MyClass()
        local list = D.EPIC and D.EPIC[fac] and cls and D.EPIC[fac][cls] and D.EPIC[fac][cls][slot]
        if type(list) == "table" and #list > 0 then return list, "seal" end
    end
    return nil
end

local function ensurePreviewTip(idx)
    local t = PU.tips[idx]
    if t then return t end
    t = CreateFrame("GameTooltip", "GIFPvPUpTip" .. idx, UIParent, "GameTooltipTemplate")
    if t.SetFrameStrata then t:SetFrameStrata("TOOLTIP") end
    if t.SetClampedToScreen then t:SetClampedToScreen(true) end
    -- 顶部淡金装饰线（暗金质感，不改暴雪全局模板）
    local bar = t:CreateTexture(nil, "OVERLAY")
    if bar.SetColorTexture then bar:SetColorTexture(0.95, 0.78, 0.30, 0.85) end
    bar:SetPoint("TOPLEFT", 3, -2); bar:SetPoint("TOPRIGHT", -3, -2); bar:SetHeight(2)
    t:Hide()
    PU.tips[idx] = t
    return t
end

function PU.HidePreviews()
    for _, t in ipairs(PU.tips) do
        if t and t.Hide then t:Hide() end
    end
    activeHost, activeId = nil, nil
end

local function hookHost(tt)
    if not tt or hookedTip[tt] or not tt.HookScript then return end
    hookedTip[tt] = true
    tt:HookScript("OnHide", function(self)
        seenTip[self] = nil
        if activeHost == self then PU.HidePreviews() end
    end)
    if tt.HasScript and tt:HasScript("OnTooltipCleared") then
        tt:HookScript("OnTooltipCleared", function(self)
            seenTip[self] = nil
            if activeHost == self then PU.HidePreviews() end
        end)
    end
end

local function itemName(id)
    if C_Item and C_Item.GetItemInfo then
        local ok, n, link = pcall(C_Item.GetItemInfo, id)
        if ok and type(n) == "string" and n ~= "" then return n, link end
    end
    if GetItemInfo then
        local ok, n, link = pcall(GetItemInfo, id)
        if ok and type(n) == "string" and n ~= "" then return n, link end
    end
    return nil, nil
end

local function requestItem(id)
    if C_Item and C_Item.RequestLoadItemDataByID then pcall(C_Item.RequestLoadItemDataByID, id) end
    PU.pending[id] = true
end

local function placeSideTips(host, count)
    if count <= 0 or not host then return end
    local uiW = (UIParent and UIParent.GetWidth and tonumber(UIParent:GetWidth())) or 1600
    local right = (host.GetRight and tonumber(host:GetRight())) or 0
    local left = (host.GetLeft and tonumber(host:GetLeft())) or 0
    -- 计算预览框总宽，右侧空间足够放右边，否则放左边
    local totalW = 0
    for i = 1, count do
        local tw = (PU.tips[i] and PU.tips[i].GetWidth and tonumber(PU.tips[i]:GetWidth())) or 260
        totalW = totalW + math.max(tw, 220) + 4
    end
    local goLeft = (right > 0 and (uiW - right) < totalW and left > totalW * 0.6)
    local anchor = host
    for i = 1, count do
        local tip = PU.tips[i]
        tip:ClearAllPoints()
        if goLeft then
            tip:SetPoint("TOPRIGHT", anchor, "TOPLEFT", -4, 0)
        else
            tip:SetPoint("TOPLEFT", anchor, "TOPRIGHT", 4, 0)
        end
        anchor = tip
    end
end

local function renderPreviews(host, ids, kind)
    if not host then return end
    for i = #ids + 1, #PU.tips do
        if PU.tips[i] then PU.tips[i]:Hide() end
    end
    local shown = 0
    for i, eid in ipairs(ids) do
        if i > 3 then break end
        local tip = ensurePreviewTip(i)
        tip:SetOwner(host, "ANCHOR_NONE")
        local nm = itemName(eid)
        if not nm then requestItem(eid) end
        local ok = false
        if tip.SetItemByID then
            ok = pcall(tip.SetItemByID, tip, eid)
        elseif tip.SetHyperlink then
            ok = pcall(tip.SetHyperlink, tip, "item:" .. eid)
        end
        if ok then
            local badge = (kind == "seal" and #ids > 1)
                and string.format(L("|cff33ff99GI|r |cffffd24d升级后成品预览 (%d/%d)|r", "|cff33ff99GI|r |cffffd24dUpgraded Preview (%d/%d)|r"), i, math.min(3, #ids))
                or L("|cff33ff99GI|r |cffffd24d升级后史诗成品预览|r", "|cff33ff99GI|r |cffffd24dUpgraded Epic Preview|r")
            -- 在预览框底部加清晰来源说明（不破坏顶部物品名行号）
            tip:AddLine(" ")
            tip:AddLine(badge, 1, 0.85, 0.30)
            tip:Show()
            shown = shown + 1
        end
    end
    placeSideTips(host, shown)
end

-- 主入口：由 GoldPrice.lua 的物品提示钩子在命中 272460~275250 时调用
function PU.OnTip(tt, id)
    if not tt or type(id) ~= "number" then return end
    -- 绝不递归处理我们自己的预览提示框
    for _, pt in ipairs(PU.tips) do if tt == pt then return end end
    local ids, kind = PU.Targets(id)
    if not ids then
        if activeHost == tt then PU.HidePreviews() end
        return
    end
    hookHost(tt)
    if seenTip[tt] ~= id then
        seenTip[tt] = id
        local names = {}
        for _, eid in ipairs(ids) do
            local nm = itemName(eid)
            if nm then
                names[#names + 1] = "|cffa335ee[" .. nm .. "]|r"
            else
                requestItem(eid)
                names[#names + 1] = "|cffa335ee[#" .. eid .. "]|r"
            end
        end
        tt:AddLine("|cff33ff99GI|r " .. L("升级成品：", "Upgrades to: ") .. table.concat(names, " / "), 1, 0.85, 0.35, true)
        tt:Show()
    end
    activeHost, activeId = tt, id
    renderPreviews(tt, ids, kind)
end

-- 未缓存的紫装从服务器拉回后，若鼠标仍停在该印记/蓝装上，立刻自动刷新预览框
local ev = CreateFrame("Frame")
PU.ev = ev
pcall(ev.RegisterEvent, ev, "GET_ITEM_INFO_RECEIVED")
ev:SetScript("OnEvent", function(_, _, itemId, success)
    if not (itemId and PU.pending[itemId]) then return end
    PU.pending[itemId] = nil
    if success and activeHost and activeId and activeHost.IsShown and activeHost:IsShown() then
        local ids, kind = PU.Targets(activeId)
        if ids then pcall(renderPreviews, activeHost, ids, kind) end
    end
end)
