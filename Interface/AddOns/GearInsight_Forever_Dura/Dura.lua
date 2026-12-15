-- 11-29 用户「加一个角色面板耐久度百分比功能」（HOLD，待游戏内验收）
--   ① 角色面板每个有耐久的装备格写这件的耐久百分比（GetInventoryItemDurability(格) → 当前 / 上限）：
--      ≥ 50% 绿 · 20–50% 黄 · < 20% 红 · 0 = 红字「坏」
--   ② 面板底边外右下角写「耐久 平均 X% · 最低 Y%」，各自按同一套颜色
--   11-29 用户实测截图（EllesmereUI 换皮）「这里是不是优化下UI」：每格大号 98% / 100% 压在图标正中、汇总和平均装等叠在一起 →
--      「平时干净，该修时显眼」：格子字和汇总默认只在 < 90% 时出（设置「一直显示耐久百分比」默认关，开了全显示）；
--      格子字缩到 9 号描边、放格子上方角落（默认左上；BiS 角标被挪到左上就放右上），不碰底部装等数字 / BiS 角标；
--      汇总不再放面板顶上（暴雪 / EllesmereUI 的平均装等、模型缩放按钮都在那一带），挪到角色窗口底边外右下（页签在左下）
--   12-15 用户截图（Rurutia 整合 UI = EllesmereUI 换皮）「UI」：83% / 82% / 88% 每格都亮，和外侧装等、里面装等、BiS 对勾挤在 40px 图标上 →
--      照 11-29 定的「平时干净，该修时显眼」再收一档：默认门槛 90% → 50%（D.WARN；50% 起字变黄，正是该修的时候）；
--      门槛做成设置三选一 ns.db.ui.duraWarn = 30 / 50（nil，默认）/ 90，「一直显示」照旧；位置 / 9 号描边 / 汇总在右下都不动
--   刷新：UPDATE_INVENTORY_DURABILITY / PLAYER_EQUIPMENT_CHANGED / 面板 OnShow；面板没开不算
--   开关 ns.db.ui.dura（nil = 开，false = 关）：设置 → 装备 →「装等」组（本文件加载时追加一项）/ /gi dura on|off
--   触发钩子在 _Plan 的 DuraHook.lua（内核放不下桩）：第一次打开角色面板才 LoadAddOn 这里（关着也加载，好在设置里再打开）
--   ⛔ 不碰暴雪全局、只 HookScript；字是我们自己建的子框（不吃鼠标，不是安全框）；这里的文件晚于主插件加载：ns = _G.GearInsightForever or ns
local _, ns = ...; ns = _G.GearInsightForever or ns
local D = {}
ns.Dura = D
local L = ns.L or function(zh) return zh end

D.SLOTS = { "HeadSlot", "NeckSlot", "ShoulderSlot", "BackSlot", "ChestSlot", "WristSlot", "HandsSlot", "WaistSlot", "LegsSlot", "FeetSlot",
    "Finger0Slot", "Finger1Slot", "Trinket0Slot", "Trinket1Slot", "MainHandSlot", "SecondaryHandSlot", "RangedSlot" }

function D.Enabled() return not (ns.db and ns.db.ui and ns.db.ui.dura == false) end
D.WARN = 50   -- 低于这个才显示（「一直显示」关着时）；12-15 起 90 → 50，可在设置里换 30 / 90
D.WARNS = { 30, 50, 90 }
function D.Warn()
    local v = ns.db and ns.db.ui and tonumber(ns.db.ui.duraWarn)
    return (v == 30 or v == 90) and v or D.WARN
end
function D.SetWarn(v)
    ns.db.ui = ns.db.ui or {}
    ns.db.ui.duraWarn = (v == 30 or v == 90) and v or nil
    D.Safe()
end
function D.All() return ns.db and ns.db.ui and ns.db.ui.duraAll == true end
local function want(pct) return pct and (pct < D.Warn() or D.All()) end

local function panel() return _G.PaperDollFrame or _G.CharacterFrame end
local function shown() local p = panel(); return p and p.IsShown and p:IsShown() end

local function slotId(inv)
    local BC = ns.BisCorner
    if BC and BC._SlotId then return BC._SlotId(inv) end
    if not GetInventorySlotInfo then return nil end
    local ok, id = pcall(GetInventorySlotInfo, inv)
    return ok and id or nil
end
local function slotButton(inv)
    local BC = ns.BisCorner
    if BC and BC._SlotButton then return BC._SlotButton(inv) end
    return _G["Character" .. inv]
end

-- 这一格的耐久：百分比（0–100 整数；有耐久但不到 1% 记 1，只有真的 0 才算坏）, 当前, 上限；没耐久 / 空格 → nil
function D.Slot(inv)
    local id = slotId(inv)
    if not (id and GetInventoryItemDurability) then return nil end
    local ok, cur, mx = pcall(GetInventoryItemDurability, id)
    cur, mx = ok and tonumber(cur), ok and tonumber(mx)
    if not (cur and mx and mx > 0) then return nil end
    if cur <= 0 then return 0, cur, mx end
    return math.max(1, math.min(100, math.floor(cur * 100 / mx))), cur, mx
end

function D.Color(pct)
    if pct >= 50 then return 0.2, 1, 0.2 end
    if pct >= 20 then return 1, 0.82, 0 end
    return 1, 0.2, 0.2
end
local function hex(pct)
    local r, g, b = D.Color(pct)
    return string.format("|cff%02x%02x%02x", r * 255, g * 255, b * 255)
end
function D.Text(pct) return pct <= 0 and L("坏", "Broken") or (pct .. "%") end

-- 整体：平均（各件百分比的平均，四舍五入）, 最低, 件数；一件有耐久的都没有 → nil
function D.Summary()
    local sum, n, lo = 0, 0, nil
    for _, inv in ipairs(D.SLOTS) do
        local _, cur, mx = D.Slot(inv)
        if mx then
            local r = cur / mx
            sum, n = sum + r, n + 1
            if not lo or r < lo then lo = r end
        end
    end
    if n == 0 then return nil end
    local function pc(r) if r <= 0 then return 0 end return math.max(1, math.min(100, math.floor(r * 100 + 0.5))) end
    return pc(sum / n), (lo <= 0 and 0 or math.max(1, math.floor(lo * 100))), n
end

-- ---------- 格子上的字 ----------
D.labels = {}   -- 测试用：[槽名] = 字（直接建在格子按钮上的 FontString，不另建子框，省内存）
local function where()
    -- 上方角落（底部中间是装等数字）：默认左上；BiS 角标在左上就放右上
    local BC = ns.BisCorner
    local pos = BC and BC.Enabled and BC.Enabled() and BC.Pos and BC.Pos() or ""
    if pos == "TOPLEFT" then return "TOPRIGHT", -1, -1 end
    return "TOPLEFT", 1, -1
end
D.Where = where

local function label(inv, b)
    local t = D.labels[inv]
    if t then return t end
    t = b:CreateFontString(nil, "OVERLAY", "NumberFontNormalSmall")   -- 只加一个字，不吃鼠标、不碰按钮脚本
    local font = t.GetFont and t:GetFont()
    if font then t:SetFont(font, 9, "OUTLINE") end   -- 小号描边：换皮（EllesmereUI）的模板字号偏大，压图标
    t.host = b
    D.labels[inv] = t
    return t
end

local sumText
local function hideAll()
    for _, t in pairs(D.labels) do t:Hide() end
    if sumText then sumText:Hide() end
end

function D.Refresh()
    if not shown() then return end
    if not D.Enabled() then hideAll(); return end
    local pt, x, y = where()
    for _, inv in ipairs(D.SLOTS) do
        local pct = D.Slot(inv)
        local b = want(pct) and slotButton(inv)
        if b then
            local t = label(inv, b)
            t:ClearAllPoints()
            t:SetPoint(pt, b, pt, x, y)
            t:SetText(D.Text(pct))
            t:SetTextColor(D.Color(pct))
            t.pct = pct
            t:Show()
        elseif D.labels[inv] then
            D.labels[inv].pct = nil
            D.labels[inv]:Hide()
        end
    end
    local avg, lo = D.Summary()
    local p = panel()
    if avg and p and want(lo) then
        if not sumText then
            -- 汇总用一个小子框托着（挂在纸娃娃页下，切到别的页签跟着藏）
            local f = CreateFrame("Frame", nil, p)
            f:SetSize(220, 16)
            if f.EnableMouse then f:EnableMouse(false) end
            sumText = f:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
            sumText:SetPoint("RIGHT")
            sumText.box = f
            D.sum = sumText
        end
        -- 角色窗口底边外、右下角（窗口里顶上一带有平均装等 / 模型缩放按钮，暴雪和 EllesmereUI 都是；页签在左下）
        local f, w = sumText.box, _G.CharacterFrame or p
        f:ClearAllPoints()
        f:SetPoint("TOPRIGHT", w, "BOTTOMRIGHT", -6, -2)
        sumText:SetText(L("耐久 平均 ", "Durability avg ") .. hex(avg) .. D.Text(avg) .. "|r" .. L(" · 最低 ", " - lowest ") .. hex(lo) .. D.Text(lo) .. "|r")
        sumText:Show()
        f:Show()
    elseif sumText then
        sumText:Hide()
    end
end
local function safe() local ok, err = pcall(D.Refresh); if not ok then D.lastErr = err end end
D.Safe = safe

function D.SetOn(v)
    ns.db.ui = ns.db.ui or {}
    ns.db.ui.dura = false
    if v then ns.db.ui.dura = nil end   -- ⛔ 别写 (not v) and false or nil：恒为 nil
    if D.Enabled() then safe() else hideAll() end
end

-- ---------- 钩子 / 事件 ----------
local p = panel()
if p and p.HookScript then
    p:HookScript("OnShow", function()
        safe()
        if C_Timer and C_Timer.After then C_Timer.After(0, safe) end   -- 等一帧：OnShow 时槽按钮 / 装备信息可能还没就绪
    end)
end
local ev = CreateFrame("Frame")
D.ev = ev
for _, e in ipairs({ "UPDATE_INVENTORY_DURABILITY", "PLAYER_EQUIPMENT_CHANGED" }) do pcall(ev.RegisterEvent, ev, e) end
ev:SetScript("OnEvent", function() if shown() then safe() end end)

-- ---------- 设置：装备 →「装等」组追加一项（内核不放设置项省内存）----------
local g = ns.SettingsGroup and ns.SettingsGroup("ilvl")
if g and g.items then
    local function gs(v)
        if v == nil then return D.Enabled() end
        D.SetOn(v)
    end
    local have = false
    for _, it in ipairs(g.items) do if it.id == "ilvl.dura" then have = true end end
    if not have then
        ns.AddSettingItem("ilvl", { type = "check", id = "ilvl.dura", get = gs, set = gs, keys = "耐久 耐久度 修理 durability repair",
            text = function() return string.format(L("角色面板显示耐久百分比（低于 %d%% 的格子 + 平均 / 最低）", "Show durability %% on the character panel (slots below %d%% + average / lowest)"), D.Warn()) end })
        -- 12-15 门槛三选一（默认 50%）
        ns.AddSettingItem("ilvl", { type = "label", id = "ilvl.duraWarnLabel", w = 90, avail = function() return D.Enabled() and not D.All() end,
            text = function() return L("耐久低于：", "Show below:") end })
        for _, w in ipairs(D.WARNS) do
            ns.AddSettingItem("ilvl", { type = "check", radio = true, inline = true, id = "ilvl.duraWarn" .. w, minW = 40, gap = 8,
                avail = function() return D.Enabled() and not D.All() end, keys = "耐久 门槛 durability threshold",
                text = function() return w .. "%" .. (w == D.WARN and L("（默认）", " (default)") or "") end,
                get = function() return D.Warn() == w end, set = function() D.SetWarn(w) end })
        end
        local function ga(v)
            if v == nil then return D.All() end
            ns.db.ui = ns.db.ui or {}
            ns.db.ui.duraAll = v and true or nil
            safe()
        end
        ns.AddSettingItem("ilvl", { type = "check", id = "ilvl.duraAll", get = ga, set = ga, avail = function() return D.Enabled() end, keys = "耐久 一直显示 durability always",
            text = function() return L("一直显示耐久百分比（满耐久也显示）", "Always show durability % (even when full)") end })
    end
end

-- /gi dura on|off（/gi 耐久）
ns.ExtraSlash = ns.ExtraSlash or {}
ns.ExtraSlash.dura = function(rest)
    local a = tostring(rest or ""):lower()
    if a == "on" or a == "off" then D.SetOn(a == "on") end
    local avg, lo = D.Summary()
    if ns.Print then
        ns.Print((D.Enabled() and L("角色面板耐久百分比开着（/gi dura off 关掉）", "Character panel durability % on (/gi dura off)")
            or L("角色面板耐久百分比关了（/gi dura on 打开）", "Character panel durability % off (/gi dura on)"))
            .. (avg and string.format(L("；现在平均 %d%%，最低 %d%%", "; now average %d%%, lowest %d%%"), avg, lo) or ""))
    end
end
ns.ExtraSlash["耐久"] = ns.ExtraSlash.dura

-- 第一次加载是在面板 OnShow 里（DuraHook LoadAddOn）：那一次 OnShow 已经过去了，自己补刷一次
safe()
if C_Timer and C_Timer.After then C_Timer.After(0, safe) end
