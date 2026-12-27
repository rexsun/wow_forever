-- 无限 · 团长指挥 · 首领面板（12-12 第 2 批，HOLD）—— 打首领 / 演练时才出现的小窗，内容全部来自引擎的 F.View()
--   ┌ 首领名  血量%  战斗时间（演练时标「演练」）
--   ├ 下一个技能倒计时条 ×4（设置「通用倒计时条」关 / 装了别的首领插件 = 这几条不出）
--   └ 文字行 ×5：层数行（寒嚎两坦的刺骨寒冷、悲伤之井的力量压制）/ 狂暴倒计时 + 预计击杀 / 双蜘蛛血量差（+「多打 X」）
--              / 第 3 批：减伤轮转「下一次：某某」/ 减速监控（红字 = 没被减速）
--   可拖动，位置存档（raidCmd.pos）；设置「首领面板」关 = 不出。
-- ⛔ 不建逐帧刷新：引擎那个 0.2 秒定时器每跳一次调 P.Refresh；打完 / 出本隐藏。普通框体，不是受保护的，战斗中建也没事
-- ⛔ 这里只显示这一场的即时状态，不显示任何打分 / 排名 / 伤害
local _, ns = ...; ns = _G.GearInsightForever or ns
local L = function(a, b) return ns.L(a, b) end
local RC = ns.RaidCmd
if type(RC) ~= "table" then return end
local R = ns.Raid
local M = R.CMD
local P = {}
RC.Panel = P
P.W, P.BARS, P.LINES = 250, 4, 5

local fr
local function tex(p, l, sub, r, g, b, a)
    local t = p:CreateTexture(nil, l, nil, sub)
    if t.SetColorTexture then t:SetColorTexture(r, g, b, a) end
    return t
end
local function build()
    if fr or not (CreateFrame and UIParent) then return fr end
    local f = CreateFrame("Frame", "GIFRaidCmdPanel", UIParent)
    f:SetSize(P.W, 64)
    local pos = M.DB().pos
    if type(pos) == "table" and pos[1] then f:SetPoint(pos[1], UIParent, pos[2] or pos[1], pos[3] or 0, pos[4] or 0)
    else f:SetPoint("TOPLEFT", UIParent, "TOPLEFT", 260, -180) end
    f:SetFrameStrata("MEDIUM")
    -- 12-27 暗黑曜石 + 1px 淡金描边 + 独立标题栏
    tex(f, "BACKGROUND", -3, 0.85, 0.68, 0.25, 0.48):SetAllPoints()
    f.bg = tex(f, "BACKGROUND", -2, 0.04, 0.04, 0.07, 0.90)
    f.bg:SetPoint("TOPLEFT", 1, -1); f.bg:SetPoint("BOTTOMRIGHT", -1, 1)
    local hdr = tex(f, "BACKGROUND", -1, 0.10, 0.09, 0.15, 0.92)
    hdr:SetPoint("TOPLEFT", 1, -1); hdr:SetPoint("TOPRIGHT", -1, -1); hdr:SetHeight(24)
    f.acc = tex(f, "ARTWORK", 0, 0.85, 0.68, 0.25, 0.95)
    f.acc:SetPoint("TOPLEFT", 1, -1); f.acc:SetSize(3, 24)
    local hln = tex(f, "ARTWORK", 0, 0.85, 0.68, 0.25, 0.40)
    hln:SetPoint("TOPLEFT", 6, -25); hln:SetPoint("TOPRIGHT", -6, -25); hln:SetHeight(1)
    f:SetMovable(true); f:EnableMouse(true); f:SetClampedToScreen(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", function(self) self:StartMoving() end)
    f:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        local a, _, b, x, y = self:GetPoint(1)
        if a then M.DB().pos = { a, b, math.floor((x or 0) + 0.5), math.floor((y or 0) + 0.5) } end
    end)
    f.title = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    f.title:SetPoint("TOPLEFT", 10, -6); f.title:SetWidth(P.W - 18); f.title:SetJustifyH("LEFT")
    if f.title.SetWordWrap then f.title:SetWordWrap(false) end
    f.bars = {}
    for i = 1, P.BARS do
        local b = CreateFrame("Frame", nil, f)
        b:SetSize(P.W - 16, 18)
        tex(b, "BACKGROUND", -2, 0.25, 0.28, 0.36, 0.55):SetAllPoints()
        b.bg = tex(b, "BACKGROUND", -1, 0.08, 0.09, 0.13, 0.92)
        b.bg:SetPoint("TOPLEFT", 1, -1); b.bg:SetPoint("BOTTOMRIGHT", -1, 1)
        b.fill = b:CreateTexture(nil, "ARTWORK")
        b.fill:SetPoint("TOPLEFT", 1, -1); b.fill:SetHeight(16)
        local sheen = tex(b, "ARTWORK", 1, 1, 1, 1, 0.08)
        sheen:SetPoint("TOPLEFT", 1, -1); sheen:SetPoint("TOPRIGHT", -1, -1); sheen:SetHeight(2)
        b.edge = tex(b, "ARTWORK", 2, 0.85, 0.68, 0.25, 0.90)
        b.edge:SetPoint("TOPLEFT", 1, -1); b.edge:SetSize(2, 16)
        b.name = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        b.name:SetPoint("LEFT", 6, 0); b.name:SetWidth(P.W - 68); b.name:SetJustifyH("LEFT")
        if b.name.SetWordWrap then b.name:SetWordWrap(false) end
        b.time = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        b.time:SetPoint("RIGHT", -5, 0)
        f.bars[i] = b
    end
    f.lines = {}
    f.lbg = {}
    for i = 1, P.LINES do
        local lb = tex(f, "BACKGROUND", -1, 0.09, 0.09, 0.14, 0.52)
        lb:SetSize(P.W - 16, 16); lb:Hide()
        f.lbg[i] = lb
        local s = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        s:SetWidth(P.W - 22); s:SetJustifyH("LEFT")
        if s.SetWordWrap then s:SetWordWrap(false) end
        f.lines[i] = s
    end
    f:Hide()
    fr = f
    P.fr = f
    return f
end

-- 画一次（引擎的定时器调）；没在打 / 设置关了 = 隐藏
function P.Refresh()
    local F = RC.Fight
    local v = F and F.View and F.View()
    if not (v and M.DB().panel) then
        if fr and fr:IsShown() then fr:Hide() end
        P.shown = nil
        return
    end
    local f = build()
    if not f then return end
    if f.acc and f.acc.SetColorTexture then
        if v.drill then f.acc:SetColorTexture(0.35, 0.78, 1.0, 0.95) else f.acc:SetColorTexture(0.85, 0.68, 0.25, 0.95) end
    end
    f.title:SetText((v.drill and ("|cff60c0ff" .. L("[演练] ", "[Drill] ") .. "|r") or "") .. "|cffffd200" .. tostring(v.title) .. "|r"
        .. (v.hp and string.format("  |cffffffff%d%%|r", math.floor(v.hp + 0.5)) or "") .. "  |cff9aa3b2" .. F.mmss(v.time) .. "|r")
    local y = -30
    for i, b in ipairs(f.bars) do
        local x = v.bars[i]
        b:SetShown(x ~= nil)
        if x then
            b:ClearAllPoints(); b:SetPoint("TOPLEFT", 8, y)
            y = y - 20
            local soon = x.left <= 5
            b.fill:SetWidth(math.max(1, (P.W - 18) * math.min(1, x.left / 30)))
            if b.fill.SetColorTexture then
                if x.hot or soon then
                    b.fill:SetColorTexture(0.86, 0.24, 0.22, 0.80)
                    b.edge:SetColorTexture(1.0, 0.35, 0.30, 0.95)
                else
                    b.fill:SetColorTexture(0.22, 0.52, 0.86, 0.72)
                    b.edge:SetColorTexture(0.45, 0.78, 1.0, 0.95)
                end
            end
            b.name:SetText(tostring(x.n))
            b.time:SetText((soon and "|cffffd966" or "|cffffffff") .. (x.left < 10 and string.format("%.1f", x.left) or F.mmss(x.left)) .. "|r")
        end
    end
    for i, s in ipairs(f.lines) do
        local t, lb = v.lines[i], f.lbg[i]
        s:SetShown(t ~= nil)
        if lb then lb:SetShown(t ~= nil) end
        if t then
            if lb then lb:ClearAllPoints(); lb:SetPoint("TOPLEFT", 8, y - 1) end
            s:ClearAllPoints(); s:SetPoint("TOPLEFT", 11, y - 3)
            y = y - 18
            s:SetText(t)
        end
    end
    f:SetHeight(-y + 8)
    if not f:IsShown() then f:Show() end
    P.shown = true
end
P.Zone = P.Refresh
function P.IsShown() return fr and fr:IsShown() and true or false end
function P.Shutdown()
    if fr then fr:Hide() end
    P.shown = nil
end
