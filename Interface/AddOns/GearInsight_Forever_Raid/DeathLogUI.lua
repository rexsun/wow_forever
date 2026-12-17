-- 无限「团本」页签：死亡记录 · 页面（12-09，HOLD）—— 逻辑在 DeathLog.lua
--   区域 650 × 432（RaidPage.lua 给 host），第一次点「死亡记录」段才建：
--     顶：说明（开 / 关、保留几场）+ 「模拟一次」「清空」（清空要再点一次确认）
--     左（250）：按场分组（新的在上）—— 场头「首领名 时间 击杀 / 团灭 · N 人」，下面每条「第几秒 名字（职业色） 致命技能 数值 [被雷劈]」；滚轮翻
--     右（388）：点中的那条 —— 死者 / 时间 / 致命一击 / 死前 10 秒承伤治疗，时间线（相对死亡秒数、伤害红 / 治疗绿 / DEBUFF 紫、血量%）；滚轮翻
--     右下：「复制成文本」框（点框自动全选，Ctrl+C 复制；⛔ 插件不发言）
local _, ns = ...; ns = _G.GearInsightForever or ns
local L = function(a, b) return ns.L(a, b) end
local R = ns.Raid
local DL = R.DL
local U = {}
DL.UI = U
U.off, U.toff = 0, 0

local page
local LROWS, TROWS = 17, 13

local function fs(parent, x, y, w, tmpl)
    local s = parent:CreateFontString(nil, "OVERLAY", tmpl or "GameFontHighlightSmall")
    s:SetPoint("TOPLEFT", x, y); s:SetWidth(w); s:SetJustifyH("LEFT")
    if s.SetWordWrap then s:SetWordWrap(false) end
    return s
end
local function btn(parent, w, text)
    local b = ns.Button and ns.Button(parent, text, w, 22) or CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
    if not ns.Button then b:SetSize(w, 22); b:SetText(text) end
    return b
end
local function clock(at) return (date and at) and date("%m-%d %H:%M", at) or "" end

-- 左边列表：场头 + 死亡行压平成一列
local function lines()
    local out = {}
    for _, f in ipairs(DL.fights) do
        out[#out + 1] = { f = f }
        for _, d in ipairs(f.d) do out[#out + 1] = { f = f, d = d } end
    end
    return out
end
local function headText(f)
    local st = f.ok == true and L("|cff33ff99击杀|r", "|cff33ff99kill|r") or f.ok == false and L("|cffff6060团灭|r", "|cffff6060wipe|r") or ""
    local more = f.more and string.format(L(" +%d 没记", " +%d not kept"), f.more) or ""
    return string.format("|cffffd200%s|r |cff999999%s|r %s |cff999999%d%s|r", tostring(f.b or ""), clock(f.at), st, #f.d, L(" 人", "") .. more)
end
local function rowText(d)
    local k = d.kb
    local sk = k and (tostring(k[2] or "?") .. " |cffff6060" .. tostring(k[3] or 0) .. "|r") or L("|cff999999没记到伤害|r", "|cff999999no damage|r")
    return string.format("|cff999999%ds|r %s  %s%s", tonumber(d.ft) or 0, DL.Colored(d.n, d.c), sk, d.wr and L(" |cffb36bff[被雷劈]|r", " |cffb36bff[Wrath]|r") or "")
end
local function evText(e)
    local k, t = e[2], string.format("|cff999999%5.1fs|r  ", tonumber(e[1]) or 0)
    local src = e[3] and e[3] ~= "" and ("|cff999999(" .. tostring(e[3]) .. ")|r") or ""
    local hp = e[9] and string.format("  |cffcccccc%d%%|r", e[9]) or ""
    if k == 1 then
        local x = "-" .. tostring(e[5] or 0)
        if e[6] then x = x .. string.format(L(" 超杀%s", " OK %s"), tostring(e[6])) end
        if e[7] then x = x .. L(" 暴击", " crit") end
        local sc = DL.School(e[8])
        return t .. "|cffff5050" .. x .. " " .. tostring(e[4] or "") .. (sc and e[8] ~= 1 and (" [" .. sc .. "]") or "") .. "|r " .. src .. hp
    elseif k == 2 then
        local x = "+" .. tostring(e[5] or 0)
        if e[6] then x = x .. string.format(L(" 过量%s", " over %s"), tostring(e[6])) end
        return t .. "|cff40ff40" .. x .. " " .. tostring(e[4] or "") .. "|r " .. src .. hp
    end
    return t .. "|cffb36bff" .. (k == 3 and L("中了 ", "+ ") or L("掉了 ", "- ")) .. tostring(e[4] or "") .. " (DEBUFF)|r " .. src .. hp
end

local function build(host)
    if page then return page end
    local p = CreateFrame("Frame", nil, host)
    p:SetSize(650, 432); p:SetPoint("TOPLEFT", 0, 0)
    p.head = fs(p, 4, -6, 450, "GameFontHighlightSmall")
    p.test = btn(p, 80, L("模拟一次", "Test")); p.test:SetPoint("TOPRIGHT", p, "TOPRIGHT", -88, -2)
    p.test:SetScript("OnClick", function() DL.Test() end)
    p.clr = btn(p, 80, L("清空", "Clear")); p.clr:SetPoint("TOPRIGHT", p, "TOPRIGHT", -2, -2)
    p.clr:SetScript("OnClick", function()
        if not U.confirm then U.confirm = true; U.Refresh(); return end
        U.confirm, U.sel = nil, nil
        DL.Clear(); U.Refresh()
    end)
    -- 左：列表
    p.list = CreateFrame("Frame", nil, p)
    p.list:SetSize(252, LROWS * 21); p.list:SetPoint("TOPLEFT", 0, -30)
    p.rows = {}
    for i = 1, LROWS do
        local r = CreateFrame("Button", nil, p.list)
        r:SetSize(250, 20); r:SetPoint("TOPLEFT", 0, -(i - 1) * 21)
        r.bg = r:CreateTexture(nil, "BACKGROUND"); r.bg:SetAllPoints()
        r.t = fs(r, 4, -4, 244)
        r:SetScript("OnClick", function(self) if self.d then U.sel = self.d; U.toff = 0; U.Refresh() end end)
        p.rows[i] = r
    end
    if p.list.EnableMouseWheel then p.list:EnableMouseWheel(true) end
    p.list:SetScript("OnMouseWheel", function(_, d) U.off = math.max(0, U.off + (d > 0 and -3 or 3)); U.Refresh() end)
    -- 右：详情 + 时间线
    p.det = CreateFrame("Frame", nil, p)
    p.det:SetSize(388, 330); p.det:SetPoint("TOPLEFT", 262, -30)
    p.d1 = fs(p.det, 0, 0, 388, "GameFontNormal")
    p.d2 = fs(p.det, 0, -18, 388)
    p.d3 = fs(p.det, 0, -34, 388)
    p.ev = {}
    for i = 1, TROWS do p.ev[i] = fs(p.det, 0, -56 - (i - 1) * 18, 388) end
    if p.det.EnableMouseWheel then p.det:EnableMouseWheel(true) end
    p.det:SetScript("OnMouseWheel", function(_, d) U.toff = math.max(0, U.toff + (d > 0 and -3 or 3)); U.Refresh() end)
    -- 复制成文本
    p.cl = fs(p, 262, -372, 388)
    p.cl:SetText(L("|cff999999复制成文本：点框（自动全选）→ Ctrl+C，自己贴到想贴的地方|r", "|cff999999Copy as text: click the box, then Ctrl+C|r"))
    p.box = CreateFrame("EditBox", nil, p, "InputBoxTemplate")
    p.box:SetSize(380, 20); p.box:SetPoint("TOPLEFT", 268, -390); p.box:SetAutoFocus(false)
    if p.box.SetMaxLetters then p.box:SetMaxLetters(0) end
    p.box:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
    p.box:SetScript("OnEditFocusGained", function(self) self:HighlightText() end)
    p.box:SetScript("OnTextChanged", function(self, user) if user then self:SetText(U.str or ""); self:HighlightText() end end)
    p.empty = fs(p, 4, -40, 640, "GameFontHighlight")
    if p.empty.SetWordWrap then p.empty:SetWordWrap(true) end
    page = p
    U._page = p
    return p
end

function U.Refresh()
    local p = page
    if not (p and p:IsShown()) then return end
    local on, inR = DL.On(), DL.InRaid()
    p.head:SetText((on and (inR and L("|cff33ff99正在记录|r", "|cff33ff99Recording|r") or L("|cff999999进团本副本才记录|r", "|cff999999Records in raid instances|r"))
        or L("|cffff6060已关（设置 → 通用「团本」打开）|r", "|cffff6060Off (Settings → Raids)|r"))
        .. string.format(L("|cff999999 · 存最近 %d 场首领战 · 不发言|r", "|cff999999 · keeps last %d boss fights · never posts to chat|r"), DL.Keep()))
    p.clr:SetText(U.confirm and L("再点清空", "Confirm") or L("清空", "Clear"))
    local ls = lines()
    p.empty:SetShown(#ls == 0)
    p.empty:SetText(L("还没有死亡记录。\n\n进团本副本后，团队里有人死了会记在这里：死前 10 秒挨了谁的什么技能、吃了多少治疗、中了哪些 DEBUFF。\n不想等？点右上角「模拟一次」看看样子。",
        "No deaths yet. In a raid instance, each raid member's death is logged here with the last 10 seconds of damage, healing and debuffs. Click \"Test\" to see a sample."))
    p.list:SetShown(#ls > 0); p.det:SetShown(#ls > 0); p.cl:SetShown(#ls > 0); p.box:SetShown(#ls > 0)
    U.off = math.max(0, math.min(U.off, #ls - LROWS))
    local selOk
    for _, x in ipairs(ls) do if x.d and x.d == U.sel then selOk = x end end
    if not selOk then
        for _, x in ipairs(ls) do if x.d then selOk = x; U.sel = x.d; break end end
    end
    for i, r in ipairs(p.rows) do
        local x = ls[i + U.off]
        r.d = x and x.d
        r:SetShown(x ~= nil)
        if x then
            r.t:SetText(x.d and rowText(x.d) or headText(x.f))
            if r.bg.SetColorTexture then
                if x.d and x.d == U.sel then r.bg:SetColorTexture(1, 0.82, 0, 0.18)
                elseif x.d then r.bg:SetColorTexture(1, 1, 1, 0.04)
                else r.bg:SetColorTexture(0.3, 0.3, 0.3, 0.35) end
            end
        end
    end
    local d, f = selOk and selOk.d, selOk and selOk.f
    U.str = d and DL.Text(d, f) or ""
    p.box:SetText(U.str)
    if not d then
        p.d1:SetText(""); p.d2:SetText(""); p.d3:SetText("")
        for _, s in ipairs(p.ev) do s:SetText("") end
        return
    end
    p.d1:SetText(DL.Colored(d.n, d.c) .. "  |cff999999" .. DL.ClassName(d.c) .. "|r" .. (d.wr and L("  |cffb36bff被雷劈（苍穹之怒）|r", "  |cffb36bffHeaven's Wrath|r") or ""))
    p.d2:SetText(string.format(L("%s · %s 第 %d 秒 · 致命：|cffff6060%s|r%s", "%s · %s @%ds · killing blow: |cffff6060%s|r%s"),
        clock(d.at), tostring(f.b or ""), tonumber(d.ft) or 0, DL.KB(d), d.kb and d.kb[1] and ("  |cff999999(" .. tostring(d.kb[1]) .. ")|r") or ""))
    p.d3:SetText(string.format(L("死前 10 秒：承伤 |cffff6060%d|r · 治疗 |cff40ff40%d|r · %d 条事件（滚轮翻）", "Last 10s: taken |cffff6060%d|r · healed |cff40ff40%d|r · %d events"), tonumber(d.dm) or 0, tonumber(d.hl) or 0, #d.ev))
    -- 时间线：新的在上（离死亡最近的先看）
    local n = #d.ev
    U.toff = math.max(0, math.min(U.toff, n - TROWS))
    for i, s in ipairs(p.ev) do
        local e = d.ev[n - U.toff - i + 1]
        s:SetText(e and evText(e) or "")
    end
end
-- 新记了一条 / 清空：页开着就重画
function U.OnNew() if page and page:IsShown() then U.Refresh() end end
function U.Show(host) build(host):Show(); U.confirm = nil; if DL.PullDM then pcall(DL.PullDM, "ui") end; U.Refresh() end
function U.Hide() if page then page:Hide() end end
U.EvText = evText
U.RowText = rowText
