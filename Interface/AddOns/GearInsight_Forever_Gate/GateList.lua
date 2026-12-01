-- 门任务清单弹框 + 升级规划顶部汇总条（11-23 用户「下一步在升级规划加入重要的门任务必做的任务，点击可以打开悬浮窗，任务追踪，跟睡袋一样」）。
--   HOLD（和 GateChainsData.lua 一起）：没在游戏里实测前不进包；不加载 = 规划页没有门任务汇总条 / 门任务行，睡袋照旧。
--   ns.GateSummary(cur)  → 汇总条文字（本阵营门任务 已开 n / 共 m · 下一个：…），当前等级还不到最低门槛 → nil
--   ns.GateListShow()    → 清单弹框：本阵营所有门任务一屏列出（进度 + 「路线」+「钉追踪」）
--   ns.GateOpensText(c)  → 「团本 12-10 开放，可以先做」
local _, ns = ...; ns = _G.GearInsightForever or ns
local SC = ns.SideChains
if not SC then return end
local L = ns.L

function ns.GateOpensText(c)
    if not c.opens then return nil end
    local today = date and date("%Y-%m-%d") or ""
    local m, d = c.opens:match("%d+%-(%d+)%-(%d+)")
    if today < c.opens then
        return string.format(L("团本 %d-%d 开放，现在可以先做", "Raids open %d-%d - you can do it now"), tonumber(m) or 0, tonumber(d) or 0)
    end
    return nil
end

-- 本阵营的门任务（不含提示行）+ 各自进度
local function mine()
    local fac = SC.Faction()
    local out = {}
    for _, c in ipairs(ns.GateChainsData or {}) do
        if c.rec and c.rec[fac] then
            local _, n, total = SC.Progress(c, fac)
            local done
            if c.hint then done = (SC.ItemCount(c.item) or 0) > 0 else done = total > 0 and n >= total end
            out[#out + 1] = { c = c, n = n, total = total, done = done, rec = c.rec[fac] }
        end
    end
    table.sort(out, function(a, b) if a.rec ~= b.rec then return a.rec < b.rec end return a.c.key < b.c.key end)
    return out
end
ns._GateMine = mine   -- 测试用

function ns.GateSummary(cur)
    local list = mine()
    local lo, nOpen, nAll, nextC = 999, 0, 0, nil
    for _, e in ipairs(list) do
        if not e.c.hint and not (e.c.optFac and e.c.optFac[SC.Faction()]) then
            nAll = nAll + 1
            if e.c.minLv < lo then lo = e.c.minLv end
            if e.done then nOpen = nOpen + 1 elseif not nextC then nextC = e.c end
        end
    end
    if nAll == 0 or (cur or 0) < lo then return nil end
    return string.format(L("门任务 %d/%d 已开", "Gate quests: %d/%d unlocked"), nOpen, nAll)
        .. (nextC and ("  ·  " .. L("下一个：", "Next: ") .. L(nextC.t, nextC.tEn)) or ("  ·  " .. L("全部开门", "All unlocked"))), nOpen, nAll, nextC
end

-- ---------- 清单弹框 ----------
local box
local function build()
    local f = CreateFrame("Frame", "GearInsightForeverGateList", UIParent, BackdropTemplateMixin and "BackdropTemplate" or nil)
    f:SetSize(560, 440); f:SetPoint("CENTER", 0, 30); f:SetFrameStrata("DIALOG")
    if f.SetBackdrop then
        f:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border", edgeSize = 12,
            insets = { left = 3, right = 3, top = 3, bottom = 3 } })
        f:SetBackdropColor(0.04, 0.045, 0.06, 0.97); f:SetBackdropBorderColor(1, 0.6, 0.2, 1)
    end
    f:EnableMouse(true); f:SetMovable(true); f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", f.StartMoving); f:SetScript("OnDragStop", f.StopMovingOrSizing)
    if UISpecialFrames then table.insert(UISpecialFrames, "GearInsightForeverGateList") end
    f.title = f:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge"); f.title:SetPoint("TOPLEFT", 14, -12)
    local close = CreateFrame("Button", nil, f, "UIPanelCloseButton"); close:SetPoint("TOPRIGHT", -2, -2)
    close:SetScript("OnClick", function() f:Hide() end)
    local sf, c = ns.Scroll(f, 8, -40, 504, 420 - 48)
    f.sf, f.child, f.rows = sf, c, {}
    f:Hide()
    return f
end

local function row(i)
    local r = box.rows[i]
    if r then return r end
    r = CreateFrame("Frame", nil, box.child)
    r:SetHeight(40)
    r.bg = r:CreateTexture(nil, "BACKGROUND"); r.bg:SetAllPoints(); r.bg:SetColorTexture(1, 1, 1, 0.04)
    r.ic = r:CreateTexture(nil, "ARTWORK"); r.ic:SetSize(26, 26); r.ic:SetPoint("LEFT", 6, 0)
    r.t = r:CreateFontString(nil, "OVERLAY", "GameFontNormal"); r.t:SetPoint("TOPLEFT", 38, -5); r.t:SetPoint("RIGHT", -150, 0); r.t:SetJustifyH("LEFT")
    r.s = r:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall"); r.s:SetPoint("TOPLEFT", r.t, "BOTTOMLEFT", 0, -2); r.s:SetPoint("RIGHT", -150, 0); r.s:SetJustifyH("LEFT")
    r.route = ns.Button(r, L("路线", "Route"), 60, 22); r.route:SetPoint("RIGHT", -78, 0)
    r.pin = ns.Button(r, L("钉追踪", "Pin"), 70, 22); r.pin:SetPoint("RIGHT", -4, 0)
    box.rows[i] = r
    return r
end

function ns.GateListShow()
    box = box or build()
    ns.GateList = box
    local list = mine()
    local txt = ns.GateSummary(999)
    box.title:SetText("|cffff9933" .. L("门任务", "Gate quests") .. "|r  |cffcccccc" .. (txt or "") .. "|r")
    for _, r in ipairs(box.rows) do r:Hide() end
    local y = 0
    for i, e in ipairs(list) do
        local c, r = e.c, row(i)
        r.ic:SetTexture("Interface\\Icons\\" .. (c.icon or "INV_Misc_Key_14")); r.ic:SetDesaturated(e.done)
        r.t:SetText((e.done and "|cff808080" or "|cffffd100") .. L(c.t, c.tEn) .. "|r"
            .. (c.hint and "" or ("  |cff888888" .. e.n .. "/" .. e.total .. "|r")) .. (e.done and ("  |cff33ff99" .. L("已开", "unlocked") .. "|r") or ""))
        r.s:SetText(ns.EnSafe(L("开 ", "Opens ") .. L(c.door, c.doorEn) .. " · " .. string.format(L("%d 级", "lv %d"), e.rec)
            .. ((c.optFac and c.optFac[SC.Faction()]) and L(" · 可选", " · optional") or "") .. (ns.GateOpensText(c) and (" · " .. ns.GateOpensText(c)) or "")))
        r.route:SetScript("OnClick", function() SC.Show(c) end)
        if c.hint or e.done then r.pin:Hide() else
            r.pin:Show()
            r.pin:SetText(SC.Tracking(c) and SC.TrackerEnabled() and L("取消钉", "Unpin") or L("钉追踪", "Pin"))
            r.pin:SetScript("OnClick", function() SC.TogglePin(c); ns.GateListShow() end)
        end
        r:ClearAllPoints(); r:SetPoint("TOPLEFT", 0, y); r:SetPoint("RIGHT", box.child, "RIGHT", 0, 0); r:Show()
        local h = math.max(40, r.t:GetStringHeight() + r.s:GetStringHeight() + 14)   -- 11-26 说明折两行：行高跟着长
        r:SetHeight(h); y = y - h - 4
    end
    box.child:SetHeight(-y + 4)
    box:Show()
end
