-- 键位手法 · 多轴手法仪表盘（12-15，HOLD；用户「仪表盘跟正式服一样，多轴，然后美观，可以自动隐藏其他的监控」）
-- 照正式服 GearInsight_Rotation/core/BloodHud.lua「方案 B 时间轴轨道」做：深色面板 + 金色细边 / 顶部金色微光、左侧固定轨道名列、
--   开方刻度 0 / 2 / 5 / 10 / 20 秒、金线 = 现在，图标按「还要几秒」落在轴上、越近越靠金线；图标 1 像素描边 + 冷却扇形 + 左上倒计时 +
--   右下金边键帽 + 右上层数；主推大图标金边外发光。
-- 屏幕上只留一套：它开着时代替旧钉板（KeysRot.lua 的 R.Toggle 转到这里）和旧决策 HUD（KeysHud.lua 的开关 = 这里的分轴显不显示）。
-- 数据全部来自现有手法引擎 KeysRot（规则表 KeysRotData / KeysRotPaladin / KeysRotHunter）：这里不另做推算，只画。
-- 12-16 猎人：持续轴加 守护 / 强击光环（读法跟 _ClassHunter 的两个提醒一致，提醒仍归它们）/ 宠物 / 毒蛇钉刺 / 照明弹 / 陷阱；决策区下面的细条 = 自动射击计时。
-- 同一个文件里还有：战后复盘小窗（只看自己）· 触发 BUFF 显示在玩家头像上 · 自动隐藏其他监控（可选，默认关）· 设置组。
-- 原 _Dash 子插件（12-15 第一期）撤掉，它的复盘 / 圣印舞 / 法力条 / 头像触发 / 挥击计时都并到这里。
-- ⛔ 没有安全按钮：战斗中显示 / 隐藏 / 刷新都安全。⛔ 不发任何聊天 / 频道消息。⛔ 不改别的插件的存档；隐藏别人的监控只改透明度、关掉立刻还原。
local _, ns = ...; ns = _G.GearInsightForever or ns
local R = ns.KeysRot
local K = ns.Keys
if not (R and K) then return end

local D = {}
ns.KeysDash = D

-- ---------- 设置 ----------
-- 待验证的默认关（swing）；自动隐藏其他监控默认只藏 EllesmereUI（hideEUI=true），暴雪右上角增益框（hideBuff）与玩家施法条（hideCast）和 WeakAuras（hideWA）一律默认关（GI-532：玩家加载插件后施法条和右上角 BUFF 消失），需要时在设置里手动勾
D.DEF = { on = true, fade = true, procs = true, swing = false, hide = true, hideBuff = false, hideCast = false, hideWA = false, hideEUI = true, totems = true, autoshot = true, flare = true, traps = true }
function D.DB()
    if not ns.db then return {} end
    if type(ns.db.rotDash) ~= "table" then ns.db.rotDash = {} end
    return ns.db.rotDash
end
function D.Opt(k)
    local v = D.DB()[k]
    if v == nil then return D.DEF[k] and true or false end
    return v and true or false
end
-- 12-15 复盘自动弹出档位（用户「不要老弹出，骚扰啊」）：boss = 只首领战（默认）/ all = 每场 ≥ RMIN 秒 / never = 从不；
--   不弹时 /gi rot last 或仪表盘顶栏「复盘」按钮看上一场。旧存档 review = false → 当「从不」
-- 12-16 GI-477（猎人玩家「战后复盘 团本开启就行 5人本不用开」）：加 raid = 只团本首领战，并设为默认；boss（含五人本首领）改成要手动选
D.RMODES = { "raid", "boss", "all", "never" }
D.RMIN = 30
function D.RMode()
    local db = D.DB()
    -- 12-28 一次性迁移：用户「除了团本BOSS不要弹出」，把早期旧存档里残留的 all / boss 统一收回到 raid（之后在设置里再手动改会带 rmodeV2，不再覆盖）
    if not db.rmodeV2 then
        db.rmodeV2 = true
        if db.rmode == "all" or db.rmode == "boss" then db.rmode = nil end
    end
    local m = db.rmode
    if m == "raid" or m == "boss" or m == "all" or m == "never" then return m end
    if db.review == false then return "never" end
    return "raid"
end
-- 12-16 用户截图「透明度默认最透明」：仪表盘背景透明度三档，默认最透明（只调底板 / 顶部光泽，图标、文字、资源条不变）
D.BGA = { lo = 0.25, mid = 0.6, hi = 1 }
function D.BgMode() local m = D.DB().bga; if D.BGA[m] then return m end return "lo" end
function D.SetBgMode(m) D.DB().bga = (m ~= "lo" and D.BGA[m]) and m or nil; D.ApplyBg() end
function D.ApplyBg()
    local f = D.f
    if not f then return end
    local k = D.BGA[D.BgMode()]
    if f.bg then f.bg:SetAlpha(k) end
    if f.sheen then f.sheen:SetAlpha(k) end
end
function D.SetRMode(m) local db = D.DB(); db.review = nil; db.rmodeV2 = true; db.rmode = (m ~= "raid") and m or nil end
local function inRaid()
    local ok, inside, kind = pcall(IsInInstance)
    if not (ok and inside and kind == "raid") then return false end
    if GetInstanceInfo then
        local ok2, _, itype, _, _, maxP = pcall(GetInstanceInfo)
        if ok2 and itype == "raid" and type(maxP) == "number" and maxP > 0 and maxP < 20 then return false end
    end
    return true
end
-- 战斗结束：按档位决定自动弹不弹（手动看不受影响）
function D.OnFightEnd(r)
    D._pending = nil
    if not r then return end
    local m = D.RMode()
    if m == "never" or r.thin then return end   -- 数据不足（施法事件没进来 / 只按了一两下）不当结果弹出来
    if m == "raid" and not inRaid() then return end   -- 12-16 GI-477：五人本 / 野外不弹（/gi rot last 照样能看）
    if m == "all" then
        if r.T >= D.RMIN then D.ShowReview(r) end
        return
    end
    if r.boss then D.ShowReview(r) else D._pending = r end   -- 首领战结束事件（ENCOUNTER_END）可能晚于脱战：先挂着，等它来
end
function D.SetOpt(k, v)
    local db = D.DB()
    if (v and true or false) == (D.DEF[k] and true or false) then db[k] = nil else db[k] = v and true or false end
    if k == "hide" or k == "hideEUI" then D.EuiRescan() end
    if k == "on" then
        if v then R.HideBoard(); if ns.KeysHud and ns.KeysHud.frame then ns.KeysHud.frame:Hide() end end
        if D.f then D.f:Hide() end
        if ns.db and ns.db.keysBoard then R.Toggle(true) end
        if ns.db and ns.db.keysHud and not v and ns.KeysHud then ns.KeysHud.Toggle(true) end
    end
    D.ApplyHide(); D.ApplyProcs(); D.Relayout()
end
function D.Active() return D.Opt("on") end
function D.Shown() return D.f ~= nil and D.f:IsShown() end

-- ---------- 外观（正式服 BloodHud 配色）----------
local C = {
    panel = { 0.055, 0.063, 0.086, 0.94 }, line = { 0.149, 0.165, 0.204, 1 }, line2 = { 0.204, 0.224, 0.278, 1 }, edge = { 0.227, 0.204, 0.141, 1 },
    ink = { 0.914, 0.902, 0.875 }, ink2 = { 0.663, 0.647, 0.608 }, ink3 = { 0.424, 0.416, 0.392 },
    gold = { 0.886, 0.722, 0.361 }, mana = { 0.247, 0.514, 0.902 }, rage = { 0.784, 0.196, 0.235 }, energy = { 0.949, 0.827, 0.306 },
    proc = { 0.949, 0.757, 0.306 }, short = { 0.541, 0.706, 1 }, ok = { 0.294, 0.827, 0.482 }, bad = { 1, 0.541, 0.298 }, red = { 0.95, 0.3, 0.3 },
}
D.C = C
local WHITE = "Interface\\Buttons\\WHITE8x8"
local FONT = STANDARD_TEXT_FONT or "Fonts\\ARKai_T.ttf"
local MONO = FONT
if NumberFontNormal and NumberFontNormal.GetFont then local p = NumberFontNormal:GetFont(); if p then MONO = p end end
local BW, LANE_L, SPAN, ICON, GAP = 460, 76, 20, 30, 36
local TICKS = { 0, 2, 5, 10, 20 }
local LANES = { { k = "maint", n = { "持续", "Upkeep" } }, { k = "cd", n = { "冷却", "Cooldowns" } }, { k = "proc", n = { "触发", "Procs" } } }
local LANE_H = 44
local TOP = 108   -- 决策区 + 资源行
local function now() return GetTime and GetTime() or 0 end
local function secret(v) return issecretvalue and v ~= nil and issecretvalue(v) end
local function num(v) if v == nil or secret(v) then return nil end return tonumber(v) end
local function L(t) if type(t) ~= "table" then return t end return ns.L(t[1], t[2]) end

local function fs(parent, size, mono, flags)
    local s = parent:CreateFontString(nil, "OVERLAY")
    if not s:SetFont(mono and MONO or FONT, size, flags or "") then s:SetFont(FONT, size, flags or "") end
    s:SetShadowColor(0, 0, 0, 0.9); s:SetShadowOffset(1, -1)
    s:SetJustifyH("LEFT"); s:SetJustifyV("MIDDLE"); s:SetWordWrap(false)
    return s
end
local function tex(parent, layer, c, a)
    local t = parent:CreateTexture(nil, layer or "ARTWORK"); t:SetTexture(WHITE)
    if c then t:SetVertexColor(c[1], c[2], c[3], a or c[4] or 1) end
    return t
end
local function color(s, c, a) s:SetTextColor(c[1], c[2], c[3], a or 1) end
local function hline(parent, y, w)
    local t = tex(parent, "BORDER", C.line); t:SetPoint("TOPLEFT", 0, y); t:SetSize(w, 1); return t
end
local function panelBg(f, w, h)
    f:SetSize(w, h)
    f.bg = tex(f, "BACKGROUND", C.panel); f.bg:SetAllPoints()
    f.sheen = f:CreateTexture(nil, "BACKGROUND", nil, 1); f.sheen:SetTexture(WHITE); f.sheen:SetPoint("TOPLEFT"); f.sheen:SetPoint("TOPRIGHT"); f.sheen:SetHeight(48)
    if f.sheen.SetGradient and CreateColor then
        pcall(f.sheen.SetGradient, f.sheen, "VERTICAL", CreateColor(C.gold[1], C.gold[2], C.gold[3], 0), CreateColor(C.gold[1], C.gold[2], C.gold[3], 0.06))
    else f.sheen:SetVertexColor(C.gold[1], C.gold[2], C.gold[3], 0.03) end
    for _, p in ipairs({ { "TOPLEFT", "TOPRIGHT", true }, { "BOTTOMLEFT", "BOTTOMRIGHT", true }, { "TOPLEFT", "BOTTOMLEFT" }, { "TOPRIGHT", "BOTTOMRIGHT" } }) do
        local t = tex(f, "BORDER", C.edge); t:SetPoint(p[1]); t:SetPoint(p[2]); if p[3] then t:SetHeight(1) else t:SetWidth(1) end
    end
end
local function fmtLeft(s)
    if not s or s <= 0 then return "" end
    if s >= 60 then return string.format("%d:%02d", math.floor(s / 60), math.floor(s % 60)) end
    if s >= 10 then return tostring(math.floor(s + 0.5)) end
    return string.format("%.1f", s)
end

-- 图标件（正式服 icon()）：图标 + 1 像素描边 + 外发光 + 冷却扇形 + 左上倒计时 + 右下金边键帽 + 右上层数
local function icon(parent, size)
    local b = CreateFrame("Frame", nil, parent); b:SetSize(size, size)
    b.bg = tex(b, "BACKGROUND", { 0, 0, 0, 0.6 }); b.bg:SetAllPoints()
    b.ic = b:CreateTexture(nil, "ARTWORK"); b.ic:SetPoint("TOPLEFT", 1, -1); b.ic:SetPoint("BOTTOMRIGHT", -1, 1); b.ic:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    b.edge = {}
    for i, p in ipairs({ { "TOPLEFT", "TOPRIGHT", 0, 1 }, { "BOTTOMLEFT", "BOTTOMRIGHT", 0, 1 }, { "TOPLEFT", "BOTTOMLEFT", 1, 0 }, { "TOPRIGHT", "BOTTOMRIGHT", 1, 0 } }) do
        local e = tex(b, "OVERLAY", C.line2); e:SetPoint(p[1]); e:SetPoint(p[2])
        if p[3] == 0 then e:SetHeight(1) else e:SetWidth(1) end
        b.edge[i] = e
    end
    b.glow = b:CreateTexture(nil, "BACKGROUND", nil, -1); b.glow:SetTexture("Interface\\SpellActivationOverlay\\IconAlert")
    b.glow:SetTexCoord(0.00781250, 0.50781250, 0.27734375, 0.52734375)
    b.glow:SetPoint("TOPLEFT", -size * 0.28, size * 0.28); b.glow:SetPoint("BOTTOMRIGHT", size * 0.28, -size * 0.28)
    if b.glow.SetBlendMode then b.glow:SetBlendMode("ADD") end
    b.glow:Hide()
    b.cd = CreateFrame("Cooldown", nil, b, "CooldownFrameTemplate"); b.cd:SetAllPoints(b.ic)
    if b.cd.SetHideCountdownNumbers then b.cd:SetHideCountdownNumbers(true) end
    if b.cd.SetDrawEdge then b.cd:SetDrawEdge(false) end
    b.cd.noCooldownCount = true; b.cd.noOCC = true
    local top = CreateFrame("Frame", nil, b); top:SetAllPoints()
    if top.SetFrameLevel and b.cd.GetFrameLevel then top:SetFrameLevel((b.cd:GetFrameLevel() or 1) + 2) end
    b.timer = fs(top, math.max(9, math.floor(size * 0.3)), true, "OUTLINE"); b.timer:SetPoint("TOPLEFT", 2, -2)
    b.count = fs(top, math.max(9, math.floor(size * 0.3)), true, "OUTLINE"); b.count:SetPoint("TOPRIGHT", -2, -2); b.count:SetJustifyH("RIGHT"); color(b.count, C.ink)
    local capH = math.max(13, math.floor(size * 0.42))
    local cap = CreateFrame("Frame", nil, top); cap:SetHeight(capH); cap:SetPoint("BOTTOMRIGHT", b, "BOTTOMRIGHT", 3, -3)
    cap.plate = tex(cap, "BACKGROUND", { 0.03, 0.03, 0.045, 0.96 }); cap.plate:SetAllPoints()
    for _, pt in ipairs({ { "TOPLEFT", "TOPRIGHT", true }, { "BOTTOMLEFT", "BOTTOMRIGHT", true }, { "TOPLEFT", "BOTTOMLEFT" }, { "TOPRIGHT", "BOTTOMRIGHT" } }) do
        local e = tex(cap, "ARTWORK", C.gold); e:SetPoint(pt[1]); e:SetPoint(pt[2]); if pt[3] then e:SetHeight(1) else e:SetWidth(1) end
    end
    cap.t = fs(cap, math.max(9, math.floor(size * 0.34)), true); cap.t:SetPoint("CENTER", 0, 0); cap.t:SetJustifyH("CENTER"); cap.t:SetTextColor(1, 0.86, 0.42)
    cap:Hide()
    b.cap = cap
    b.SetKey = function(self, txt, red)
        if not txt or txt == "" then cap:Hide(); return end
        if red then cap.t:SetTextColor(1, 0.35, 0.35) else cap.t:SetTextColor(1, 0.86, 0.42) end
        cap.t:SetText(txt)
        local w = cap.t.GetStringWidth and cap.t:GetStringWidth()
        cap:SetWidth(math.max(capH, math.ceil((type(w) == "number" and w) or 8) + 8)); cap:Show()
    end
    b:EnableMouse(true)
    b:SetScript("OnEnter", function(x)
        if not (x._tipT or x._spellID) then return end
        GameTooltip:SetOwner(x, "ANCHOR_TOP")
        local native = x._spellID and GameTooltip.SetSpellByID and pcall(GameTooltip.SetSpellByID, GameTooltip, x._spellID)
        if not native then GameTooltip:SetText(x._tipT or "", 1, 0.82, 0) else GameTooltip:AddLine(" ") end
        for _, l in ipairs(x._tipL or {}) do if l ~= "" then GameTooltip:AddLine(l, 1, 0.82, 0.3, true) end end
        GameTooltip:Show()
    end)
    b:SetScript("OnLeave", function() GameTooltip:Hide() end)
    return b
end
local function edgeColor(b, c, a) for _, e in ipairs(b.edge) do e:SetVertexColor(c[1], c[2], c[3], a or 1) end end
-- 状态：on（亮 + 色边 + 外发光）/ ready（亮 + 绿边）/ bad（亮 + 橙红边：该补了）/ cd（暗 + 扇形）/ off（暗）
local function state(b, st, c)
    b.glow:Hide()
    if st == "on" then
        c = c or C.proc
        b.ic:SetDesaturated(false); b:SetAlpha(1); edgeColor(b, c); b.glow:SetVertexColor(c[1], c[2], c[3], 0.85); b.glow:Show()
    elseif st == "ready" then b.ic:SetDesaturated(false); b:SetAlpha(1); edgeColor(b, C.ok)
    elseif st == "bad" then b.ic:SetDesaturated(false); b:SetAlpha(1); edgeColor(b, C.bad)
    elseif st == "cd" then b.ic:SetDesaturated(true); b:SetAlpha(0.9); edgeColor(b, C.line2)
    else b.ic:SetDesaturated(true); b:SetAlpha(0.38); edgeColor(b, C.line2) end
end
D._state = state   -- 测试用

-- ---------- 技能 / 图标 ----------
local spellCache = {}
local function spellOf(cls, name)
    local c = spellCache[name]
    if c == nil then
        c = false
        for _, e in ipairs((ns.Data.keys or {})[cls] or {}) do
            if e.n == name then
                local id, loc = K.Resolve(e)
                c = { id = id, name = loc or ns.L(e.n, e.nEn or e.n), cd = e.cd or 0, icon = "Interface\\Icons\\" .. ((e.i or "") ~= "" and e.i or "INV_Misc_QuestionMark"), known = id ~= nil }
                break
            end
        end
        spellCache[name] = c
    end
    return c or nil
end
function D.ClearCache() spellCache = {}; D._live = nil end
local function texOf(sp)
    if sp and sp.id then
        local t = C_Spell and C_Spell.GetSpellTexture and select(2, pcall(C_Spell.GetSpellTexture, sp.id))
        if not t and GetSpellTexture then t = select(2, pcall(GetSpellTexture, sp.id)) end
        if t and not secret(t) then return t end
    end
    return sp and sp.icon or "Interface\\Icons\\INV_Misc_QuestionMark"
end
local function keyOf(name)
    D._live = D._live or K.LiveMap()
    local l = name and D._live[name]
    if l and l.key then return ns.KeysShortKey(l.key) end
    return nil, l ~= nil
end
-- 冷却剩余：读得到用游戏的；保密 / 读不到按施法记账 + 学到的冷却
-- 12-16 用户截图「按了不走CD」：数据里的技能 id 是某一级（无限服每级 id 不同），按 id 查没学的那一级永远回 0 = 一直亮着。
--   → 先按技能名查（游戏自动对到你学会的最高级），再按 id；游戏回「没冷却」但自己记账（刚按过 + 已知冷却）还在冷却 → 以记账为准
local function apiCd(q)
    local ok, c = pcall(C_Spell.GetSpellCooldown, q)
    if ok and type(c) == "table" and num(c.startTime) and num(c.duration) then
        if c.startTime == 0 or c.duration <= 1.6 then return 0, c.duration end
        return math.max(0, c.startTime + c.duration - now()), c.duration
    end
end
local function cdLeft(cast, sp)
    local left, dur
    if C_Spell and C_Spell.GetSpellCooldown then
        if sp.name then left, dur = apiCd(sp.name) end
        if (not left or left == 0) and sp.id then
            local l2, d2 = apiCd(sp.id)
            if l2 and (not left or l2 > 0) then left, dur = l2, d2 end
        end
    end
    if left and left > 0 then return left, dur end
    local t = R.S.last[cast]
    local d = (R.S.cdLearn and R.S.cdLearn[cast]) or sp.cd or 0
    if t and d > 0 then
        local mine = math.max(0, t + d - now())
        if mine > 0 then return mine, d end
    end
    if left then return 0, dur end
    return 0, d
end

-- ---------- 建框 ----------
local function frac(left) return math.sqrt(math.min(SPAN, math.max(0, left or 0)) / SPAN) end
local function xOf(f, left) return LANE_L + f.tlW * frac(left) end

local function build()
    local f = CreateFrame("Frame", "GearInsightForeverRotDash", UIParent)
    panelBg(f, BW, 300)
    f:SetFrameStrata("MEDIUM"); f:SetClampedToScreen(true)
    f:EnableMouse(true); f:SetMovable(true); f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", function(self) if not D.DB().lock then self:StartMoving() end end)
    f:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        local p, _, rp, x, y = self:GetPoint()
        if p then D.DB().pos = { p, rp, math.floor(x or 0), math.floor(y or 0) } end
    end)
    -- 右键 = 永久关（同旧钉板：存档 keysBoard = false，登录不再出）
    f:SetScript("OnMouseUp", function(_, mb) if mb == "RightButton" then GameTooltip:Hide(); R.Never() end end)
    -- 顶栏
    f.title = fs(f, 10); f.title:SetPoint("TOPLEFT", 10, -6); f.title:SetSize(260, 12); color(f.title, C.ink3)
    f.acc = fs(f, 10, true); f.acc:SetPoint("TOPRIGHT", -138, -6); f.acc:SetSize(170, 12); f.acc:SetJustifyH("RIGHT"); color(f.acc, C.short)
    -- 12-15 顶栏小「复盘」按钮：看上一场（复盘默认只在首领战后自动弹）
    -- 12-16 用户「仪表盘有比较明显的设置按钮，可以随时关闭」：顶栏右上 [复盘] [⚙设置] [×] —— 设置直达「手法仪表盘」那组；× = 关掉（同右键：登录不再出，GI 菜单 / 手法页能找回）
    local function topBtn(w, x, label, c)
        local b = CreateFrame("Button", nil, f); b:SetSize(w, 16); b:SetPoint("TOPRIGHT", x, -4)
        b.bg = tex(b, "BACKGROUND", { 0.03, 0.03, 0.045, 0.9 }); b.bg:SetAllPoints()
        for _, pt in ipairs({ { "TOPLEFT", "TOPRIGHT", true }, { "BOTTOMLEFT", "BOTTOMRIGHT", true }, { "TOPLEFT", "BOTTOMLEFT" }, { "TOPRIGHT", "BOTTOMRIGHT" } }) do
            local e = tex(b, "BORDER", C.edge); e:SetPoint(pt[1]); e:SetPoint(pt[2]); if pt[3] then e:SetHeight(1) else e:SetWidth(1) end
        end
        b.hl = tex(b, "HIGHLIGHT", { 1, 0.82, 0, 0.18 }); b.hl:SetAllPoints()
        b.t = fs(b, 11); b.t:SetPoint("CENTER", 0, 0); b.t:SetJustifyH("CENTER"); b.t:SetText(label); color(b.t, c or C.gold)
        b:SetScript("OnLeave", function() GameTooltip:Hide() end)
        return b
    end
    local xb = topBtn(20, -6, "X", { 1, 0.45, 0.4 })
    xb:SetScript("OnClick", function() GameTooltip:Hide(); R.Never() end)
    xb:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:AddLine(ns.L("关闭手法仪表盘", "Close the rotation dashboard"), 1, 0.82, 0)
        GameTooltip:AddLine(ns.L("登录不再显示；找回：/gi 手法 页勾回，或设置里搜「仪表盘」", "Stays closed after login; bring it back on the Rotation page or search \"dashboard\" in Settings"), 0.8, 0.8, 0.8, true)
        GameTooltip:Show()
    end)
    f.closeBtn = xb
    local sb = topBtn(48, -30, ns.L("设置", "Settings"))
    sb.ic = sb:CreateTexture(nil, "ARTWORK"); sb.ic:SetSize(12, 12); sb.ic:SetPoint("LEFT", 4, 0); sb.ic:SetTexture("Interface\\Buttons\\UI-OptionsButton")
    sb.t:ClearAllPoints(); sb.t:SetPoint("LEFT", sb.ic, "RIGHT", 2, 0)
    sb:SetScript("OnClick", function() GameTooltip:Hide(); if ns.JumpToSetting then pcall(ns.JumpToSetting, "rotdash.on") end end)
    sb:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:AddLine(ns.L("手法仪表盘设置", "Rotation dashboard settings"), 1, 0.82, 0)
        GameTooltip:AddLine(ns.L("透明度 / 复盘弹出 / 自动隐藏其他监控 / 图腾等", "Opacity / review popup / auto-hide other monitors / totems"), 0.8, 0.8, 0.8, true)
        GameTooltip:Show()
    end)
    f.setBtn = sb
    local rb = CreateFrame("Button", nil, f); rb:SetSize(36, 16); rb:SetPoint("TOPRIGHT", -82, -4)
    rb.bg = tex(rb, "BACKGROUND", { 0.03, 0.03, 0.045, 0.9 }); rb.bg:SetAllPoints()
    for _, pt in ipairs({ { "TOPLEFT", "TOPRIGHT", true }, { "BOTTOMLEFT", "BOTTOMRIGHT", true }, { "TOPLEFT", "BOTTOMLEFT" }, { "TOPRIGHT", "BOTTOMRIGHT" } }) do
        local e = tex(rb, "BORDER", C.edge); e:SetPoint(pt[1]); e:SetPoint(pt[2]); if pt[3] then e:SetHeight(1) else e:SetWidth(1) end
    end
    rb.t = fs(rb, 10); rb.t:SetPoint("CENTER", 0, 0); rb.t:SetJustifyH("CENTER"); rb.t:SetText(ns.L("复盘", "Review")); color(rb.t, C.gold)
    rb:SetScript("OnClick", function() D.ShowReview(R.last) end)
    rb:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:AddLine(ns.L("看上一场战后复盘", "Show the last fight review"), 1, 0.82, 0)
        GameTooltip:AddLine(ns.L("默认只在首领战后自动弹；设置 → 手法仪表盘 可改", "Pops up after boss fights only by default; change in Settings"), 0.8, 0.8, 0.8, true)
        GameTooltip:Show()
    end)
    rb:SetScript("OnLeave", function() GameTooltip:Hide() end)
    f.revBtn = rb
    -- 决策区：主推大图标 + 技能名 + 理由（金）+ 依据
    f.main = icon(f, 56); f.main:SetPoint("TOPLEFT", 10, -22)
    f.name = fs(f, 18, false, ""); f.name:SetPoint("TOPLEFT", 78, -22); f.name:SetSize(BW - 88, 22); color(f.name, C.ink)
    f.why = fs(f, 13); f.why:SetPoint("TOPLEFT", 78, -46); f.why:SetSize(BW - 88, 16); color(f.why, C.gold)
    f.basis = fs(f, 11); f.basis:SetPoint("TOPLEFT", 78, -64); f.basis:SetSize(BW - 88, 14); color(f.basis, C.ink2)
    -- 挥击计时（待验证，默认关）：回响层数变化 = 一刀；换印窗口变绿
    f.swing = CreateFrame("StatusBar", nil, f); f.swing:SetStatusBarTexture(WHITE); f.swing:SetMinMaxValues(0, 1)
    f.swing:SetSize(BW - 88, 3); f.swing:SetPoint("TOPLEFT", 78, -80)
    f.swing.bg = tex(f.swing, "BACKGROUND", { 1, 1, 1, 0.06 }); f.swing.bg:SetAllPoints()
    -- 资源行
    f.resL = fs(f, 12); f.resL:SetPoint("TOPLEFT", 10, -88); f.resL:SetSize(60, 14); color(f.resL, C.ink2)
    f.res = CreateFrame("StatusBar", nil, f); f.res:SetStatusBarTexture(WHITE); f.res:SetSize(250, 12); f.res:SetPoint("TOPLEFT", LANE_L, -89)
    f.res:SetMinMaxValues(0, 1)
    f.res.bg = tex(f.res, "BACKGROUND", { 0.106, 0.118, 0.149, 1 }); f.res.bg:SetAllPoints()
    f.resV = fs(f, 12, true); f.resV:SetPoint("TOPLEFT", LANE_L + 258, -88); f.resV:SetSize(80, 14); color(f.resV, C.ink)
    -- 12-16 用户「各种资源条都要做进来」：德鲁伊变形（熊 / 猫）时下面再挂一条细的法力条，和 EllesmereUI 次资源条对齐
    f.res2 = CreateFrame("StatusBar", nil, f); f.res2:SetStatusBarTexture(WHITE); f.res2:SetSize(250, 3); f.res2:SetPoint("TOPLEFT", f.res, "BOTTOMLEFT", 0, -1)
    f.res2:SetMinMaxValues(0, 1); f.res2:SetStatusBarColor(0.25, 0.55, 1, 1); f.res2:Hide()
    f.res2.bg = tex(f.res2, "BACKGROUND", { 0.106, 0.118, 0.149, 1 }); f.res2.bg:SetAllPoints()
    f.pips = {}
    for i = 1, 5 do local p = tex(f, "ARTWORK", C.line2); p:SetSize(13, 13); p:SetPoint("TOPLEFT", LANE_L + 340 + (i - 1) * 15, -88); f.pips[i] = p end
    -- 刻度 + 轨道
    f.tlW = BW - LANE_L - 24
    f.axis = {}
    local y0 = -TOP
    f.axis[#f.axis + 1] = hline(f, y0, BW)
    for _, s in ipairs(TICKS) do
        local l = fs(f, 11, true); l:SetPoint("TOP", f, "TOPLEFT", LANE_L + f.tlW * frac(s), y0 - 2); l:SetText(s .. "s"); color(l, C.ink3); l:SetJustifyH("CENTER")
        f.axis[#f.axis + 1] = l
    end
    f.lanes = {}
    local y = y0 - 16
    for _, ln in ipairs(LANES) do
        local Ln = { y = y, icons = {} }
        Ln.line = hline(f, y, BW); f.axis[#f.axis + 1] = Ln.line
        Ln.label = fs(f, 13); Ln.label:SetPoint("TOPLEFT", 10, y - math.floor(LANE_H / 2) + 7); Ln.label:SetText(L(ln.n)); color(Ln.label, C.ink3)
        f.axis[#f.axis + 1] = Ln.label
        for _, s in ipairs(TICKS) do
            if s > 0 then local g = tex(f, "BACKGROUND", { 1, 1, 1, 0.04 }); g:SetPoint("TOPLEFT", LANE_L + f.tlW * frac(s), y); g:SetSize(1, LANE_H); f.axis[#f.axis + 1] = g end
        end
        f.lanes[ln.k] = Ln
        y = y - LANE_H
    end
    f.now = tex(f, "OVERLAY", C.gold); f.now:SetPoint("TOPLEFT", LANE_L - 1, y0 - 16); f.now:SetSize(2, LANE_H * #LANES)
    f.nowGlow = tex(f, "ARTWORK", C.gold, 0.12); f.nowGlow:SetPoint("TOPLEFT", LANE_L - 4, y0 - 16); f.nowGlow:SetSize(8, LANE_H * #LANES)
    f.axis[#f.axis + 1] = f.now; f.axis[#f.axis + 1] = f.nowGlow
    f.procEmpty = fs(f, 10); f.procEmpty:SetPoint("LEFT", f, "TOPLEFT", LANE_L + 12, f.lanes.proc.y - LANE_H / 2); f.procEmpty:SetWidth(BW - LANE_L - 24)
    color(f.procEmpty, C.ink3); f.procEmpty:SetText(ns.L("触发亮了站在金线上", "Procs light up on the gold line"))
    f.axis[#f.axis + 1] = f.procEmpty
    f.yLanes = y
    f.fbLine = hline(f, y, BW)
    f.fb = fs(f, 11); f.fb:SetPoint("TOPLEFT", 10, y - 4); f.fb:SetSize(BW - 20, 26); f.fb:SetJustifyH("CENTER"); f.fb:SetWordWrap(true)
    -- 悬停主推：依据被截 → 看全
    f.main:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:AddLine(ns.L("GI 手法 · 现在该按", "GI rotation - press now"), 1, 0.82, 0)
        GameTooltip:AddLine(f.name:GetText() or "", 1, 1, 1)
        GameTooltip:AddLine(f.why:GetText() or "", 0.9, 0.75, 0.4, true)
        GameTooltip:AddLine(f.basis:GetText() or "", 0.7, 0.7, 0.7, true)
        local T = R.Current()
        if T then GameTooltip:AddLine(ns.L("手法来源：", "Source: ") .. ns.L("GI 基础手法 · ", "GI basic - ") .. L(T.name) .. (T.ver and (" " .. T.ver) or ""), 0.6, 0.6, 0.6) end
        GameTooltip:AddLine(ns.L("左键拖动  ·  右键永久关闭（职业 → 手法页勾回来）", "Drag to move  ·  Right-click: close for good (re-enable on the Rotation page)"), 0.25, 0.9, 0.35, true)
        GameTooltip:Show()
    end)
    f.main:SetScript("OnLeave", function() GameTooltip:Hide() end)
    local acc = 0
    f:SetScript("OnUpdate", function(self, el)
        acc = acc + (el or 0)
        if acc < 0.1 then return end
        acc = 0
        pcall(D.Render, self)
    end)
    D.f = f
    D.ApplyBg()
    D.Place()
    D.Relayout()
    return f
end
D._build = function() return D.f or build() end   -- 测试用

function D.Place()
    local f = D.f
    if not f then return end
    f:ClearAllPoints()
    local p = D.DB().pos
    if type(p) == "table" and p[1] then f:SetPoint(p[1], UIParent, p[2] or p[1], p[3] or 0, p[4] or 0)
    else f:SetPoint("CENTER", UIParent, "CENTER", 0, -200) end
end
function D.ResetPos() D.DB().pos = nil; D.Place() end

-- 分轴显不显示 = 原「决策 HUD」开关（ns.db.keysHud）；关了只留决策区 + 资源行
function D.LanesOn() return ns.db and ns.db.keysHud and true or false end
function D.Relayout()
    local f = D.f
    if not f then return end
    local on = D.LanesOn()
    for _, o in ipairs(f.axis) do o:SetShown(on) end
    for _, Ln in pairs(f.lanes) do for _, b in ipairs(Ln.icons) do if not on then b:Hide() end end end
    local y = on and f.yLanes or -TOP
    f.fbLine:ClearAllPoints(); f.fbLine:SetPoint("TOPLEFT", 0, y)
    f.fb:ClearAllPoints(); f.fb:SetPoint("TOPLEFT", 10, y - 4)
    f:SetHeight(-y + 32)
end

-- ---------- 一排图标落位（正式服 placeCds）：按「还要几秒」排序；0 秒的从金线往右排；不重叠，压回框内 ----------
local function laneIcon(f, Ln, i)
    local b = Ln.icons[i]
    if not b then b = icon(f, ICON); Ln.icons[i] = b end
    return b
end
local function place(f, Ln, items)
    table.sort(items, function(a, b) if a.left ~= b.left then return a.left < b.left end return (a.order or 0) < (b.order or 0) end)
    local nextX, maxX = LANE_L + 3, BW - 8 - ICON
    local xs = {}
    for i, it in ipairs(items) do
        local x = (it.left <= 0) and nextX or math.max(xOf(f, it.left) - ICON / 2, nextX)
        xs[i] = x; nextX = x + GAP
    end
    for i = #items, 1, -1 do xs[i] = math.min(xs[i], maxX - (#items - i) * GAP) end
    for i = 2, #items do xs[i] = math.max(xs[i], xs[i - 1] + GAP) end
    for i, it in ipairs(items) do
        local b = laneIcon(f, Ln, i)
        b.ic:SetTexture(it.tex); b:SetKey(it.key, it.keyRed); b.count:SetText(it.count or "")
        b.timer:SetText(it.timer or (it.left > 0 and it.left < SPAN and fmtLeft(it.left)) or "")
        if it.swipe and it.dur and it.dur > 0 and it.left > 0 then pcall(b.cd.SetCooldown, b.cd, now() - (it.dur - it.left), it.dur)
        elseif b.cd.Clear then b.cd:Clear() end
        state(b, it.st, it.c)
        b:ClearAllPoints(); b:SetPoint("TOPLEFT", f, "TOPLEFT", xs[i], Ln.y - math.floor((LANE_H - ICON) / 2))
        b._spellID, b._tipT, b._tipL = it.id, it.name, it.tip
        b:Show()
    end
    for i = #items + 1, #Ln.icons do Ln.icons[i]:Hide() end
end

-- ---------- 各轴内容 ----------
-- 自己身上有没有圣骑士祝福：脱战才读（战斗中光环可能保密），战斗中沿用上次结论；读不到 nil
local BLESS = { 19740, 25782, 20217, 25898, 19742, 25894, 1038, 25895, 19977, 25890, 20911, 25899 }
local blessNames
local function blessed()
    if InCombatLockdown and InCombatLockdown() then return D._blessed end
    if not blessNames then
        blessNames = {}
        for _, id in ipairs(BLESS) do local n = K.SpellName(id); if n then blessNames[n] = true end end
    end
    local get = C_UnitAuras and C_UnitAuras.GetAuraDataByIndex
    if not get then return nil end
    local r = false
    for i = 1, 40 do
        local ok, a = pcall(get, "player", i, "HELPFUL")
        if not ok or secret(a) then r = nil; break end
        if type(a) ~= "table" then break end
        if secret(a.name) then r = nil; break end
        if a.name and blessNames[a.name] then r = true; break end
    end
    D._blessed = r
    return r
end
-- 光环（圣骑士光环在姿态条上）：开着的 → 图标 / 名字；没开 0；读不到 nil
local function paladinAura()
    if not GetShapeshiftForm then return nil end
    local ok, form = pcall(GetShapeshiftForm)
    if not ok or form == nil or secret(form) then return nil end
    if form == 0 then return 0 end
    local ok2, ic, _, _, sid = pcall(GetShapeshiftFormInfo, form)
    if not ok2 or secret(ic) then return 1 end
    return 1, ic, (sid and not secret(sid)) and sid or nil
end

-- ---------- 12-16 猎人 照明弹 / 陷阱计时（用户「猎人增加照明弹和陷阱计时到仪表盘」）----------
-- 数字全部来自《无限》客户端 DB2（1.60.1.71139 SpellMisc→SpellDuration / 71427 SpellEffect；SpellCooldowns / SpellCategories 取自 wago.tools 1.60.1.71427）：
--   照明弹 1543：照亮 30 秒、冷却 15 秒；魔化照明弹 1221404：30 秒、冷却 30 秒（两个同属「Flare」冷却类）
--   陷阱（施放 = 放下一个陷阱，武装 60 秒；四种同属「Hunter Traps」冷却类，共享 30 秒冷却；生存天赋缩短的冷却按游戏读到的为准）：
--   冰冻 1499 / 14310 / 14311 → 冰冻效果 3355 / 14308 / 14309 = 10 / 15 / 20 秒 · 献祭 13795 / 14302~14305 → 效果 13797 / 14298~14301 = 15 秒 ·
--   冰霜 13809 → 冰霜区域 13810 = 30 秒 · 爆炸 13813 / 14316 / 14317 → 效果 13812 / 14314 / 14315 = 20 秒（灵巧陷阱 +30% 只在读得到光环时体现）
-- 「触发了没有」：《无限》战斗日志对插件关闭 → 不注册战斗记录；改为扫 目标 / 焦点 / 姓名板 身上「我施放的」减益，读到陷阱效果就切到效果剩余；
--   读不到（保密）就按武装 60 秒显示，提示里写明。冷却按技能名查（对到已学最高级，别踩 1 级 ID 的坑）。
local FLARE = { { cast = "照明弹", ids = { 1543 }, dur = 30 }, { cast = "魔化照明弹", ids = { 1221404 }, dur = 30 } }
local TRAPS = {
    { cast = "冰冻陷阱", ids = { [1499] = 10, [14310] = 15, [14311] = 20 }, fx = { [3355] = true, [14308] = true, [14309] = true, [1324500] = true, [1324501] = true, [1324502] = true }, dur = 20 },   -- 1324500~2 = 《无限》新增同名冰冻（10 / 15 / 20 秒）
    { cast = "献祭陷阱", ids = { [13795] = 15, [14302] = 15, [14303] = 15, [14304] = 15, [14305] = 15 }, fx = { [13797] = true, [14298] = true, [14299] = true, [14300] = true, [14301] = true }, dur = 15 },
    { cast = "冰霜陷阱", ids = { [13809] = 30 }, fx = { [13810] = true }, dur = 30 },
    { cast = "爆炸陷阱", ids = { [13813] = 20, [14316] = 20, [14317] = 20 }, fx = { [13812] = true, [14314] = true, [14315] = true }, dur = 20 },
}
D.TRAP_ARM, D.FLARE, D.TRAPS = 60, FLARE, TRAPS
-- 这一种技能最近一次施放：按施法 ID（各等级）记的 + 按名字记的，取晚的 → 时间, 施放的 ID
local function lastCast(cls, cast, ids)
    local t, id = nil, nil
    local L = R.S.lastId or {}
    for k, v in pairs(ids) do
        local sid = type(k) == "number" and k or v
        local at = L[sid]
        if at and (not t or at > t) then t, id = at, sid end
    end
    local sp = spellOf(cls, cast)
    local byName = R.S.last[cast] or (sp and sp.name and R.S.last[sp.name])
    if byName and (not t or byName > t + 0.05) then t, id = byName, nil end
    return t, id
end
-- 陷阱效果在谁身上（我施放的）：读到 → 剩余秒；读不到 / 保密 → nil；读得到但没有 → false。0.5 秒扫一次
local fxScan = { at = -1 }
local function trapFx(fx)
    if now() - fxScan.at < 0.5 then return fxScan.r end
    fxScan.at = now()
    local get = C_UnitAuras and C_UnitAuras.GetAuraDataByIndex
    if not get then fxScan.r = nil; return nil end
    local units = { "target", "focus" }
    for i = 1, 20 do units[#units + 1] = "nameplate" .. i end
    local readable, best = false, nil
    for _, u in ipairs(units) do
        local okE, ex = pcall(UnitExists or error, u)
        if okE and ex == true then
            for i = 1, 40 do
                local ok, a = pcall(get, u, i, "HARMFUL|PLAYER")
                if not ok or secret(a) then break end
                if type(a) ~= "table" then readable = true; break end
                local sid = a.spellId
                if secret(sid) then break end
                readable = true
                if sid and fx[sid] then
                    local exp = num(a.expirationTime)
                    local left = (exp and exp > 0) and math.max(0, exp - now()) or 0
                    if not best or left > best then best = left end
                end
            end
        end
    end
    if best then fxScan.r = best elseif readable then fxScan.r = false else fxScan.r = nil end
    return fxScan.r
end
D._trapFxReset = function() fxScan.at = -1 end   -- 测试用
local function flareItem(i, cls)
    local best
    for _, fl in ipairs(FLARE) do
        local sp = spellOf(cls, fl.cast)
        if sp and sp.known then
            local t = lastCast(cls, fl.cast, fl.ids)
            local up = t and (t + fl.dur - now()) or 0
            local cdl, cdd = cdLeft(fl.cast, sp)
            local it = { order = i, tex = texOf(sp), name = sp.name, id = sp.id }
            if up > 0 then
                it.left, it.st, it.timer = math.min(up, SPAN), "on", fmtLeft(up)
                it.tip = { string.format(ns.L("照明弹还亮 %s 秒（施放时间 + 30 秒）", "Flare lit for %ss more (cast + 30s)"), fmtLeft(up)),
                    cdl > 0.05 and string.format(ns.L("冷却还要 %s 秒", "Cooldown %ss"), fmtLeft(cdl)) or ns.L("冷却好了", "Cooldown ready") }
            elseif cdl > 0.05 then
                it.left, it.dur, it.swipe, it.st = cdl, cdd, true, "cd"
                it.tip = { string.format(ns.L("照明弹冷却还要 %s 秒", "Flare ready in %ss"), fmtLeft(cdl)) }
            else
                it.left, it.st, it.timer = SPAN, "off", ""
                it.tip = { ns.L("照明弹就绪（照出潜行 / 隐形，照亮 30 秒）", "Flare ready (reveals stealth, 30s)") }
            end
            if not best or (best.st == "off" and it.st ~= "off") then best = it end
        end
    end
    return best
end
local function trapItem(i, cls)
    local known, cdl, cdd, last, lastT, lastId, icon = {}, 0, nil, nil, nil, nil, nil
    for _, tp in ipairs(TRAPS) do
        local sp = spellOf(cls, tp.cast)
        if sp and sp.known then
            known[#known + 1] = sp.name
            icon = icon or texOf(sp)
            local l, d = cdLeft(tp.cast, sp)   -- 共享冷却：哪个读到的长用哪个
            if l > cdl then cdl, cdd = l, d end
            local t, sid = lastCast(cls, tp.cast, tp.ids)
            if t and (not lastT or t > lastT) then last, lastT, lastId = { tp = tp, sp = sp }, t, sid end
        end
    end
    if #known == 0 then return nil end
    local it = { order = i, name = ns.L("陷阱", "Trap"), tex = icon }
    local armed = lastT and (lastT + D.TRAP_ARM - now()) or 0
    if last then
        local tp, sp = last.tp, last.sp
        local fxDur = (lastId and tp.ids[lastId]) or tp.dur
        local fx = nil   -- 别写成 a and trapFx() or nil：读到「没有」（false）会被吞成 nil
        if armed > -fxDur then fx = trapFx(tp.fx) end
        if fx and fx > 0 then
            it.left, it.st, it.timer, it.tex, it.name, it.c = math.min(fx, SPAN), "on", fmtLeft(fx), texOf(sp), sp.name, C.proc
            it.tip = { string.format(ns.L("%s已触发：效果还剩 %s 秒（读到的）", "%s triggered: %ss left (read)"), sp.name, fmtLeft(fx)) }
            fxScan.trig = lastT
        elseif fxScan.trig == lastT and fx == false then
            fxScan.done = lastT   -- 读得到、效果已经没了：这只陷阱用掉了（不再回到「武装」）
        elseif armed > 0 and fxScan.trig ~= lastT and fxScan.done ~= lastT then
            it.left, it.st, it.timer, it.tex, it.name = math.min(armed, SPAN), "ready", fmtLeft(armed), texOf(sp), sp.name
            it.tip = { string.format(ns.L("%s已放下：还能等 %s 秒（武装 60 秒，按施放时间算）", "%s armed: %ss left (60s, from your cast)"), sp.name, fmtLeft(armed)),
                fx == nil and ns.L("触发读不到（光环保密）：触发后仍按武装时间显示", "Trigger unreadable (secret auras): still shown as armed") or
                    string.format(ns.L("触发后显示效果剩余（%s 秒）", "Shows effect time once triggered (%ss)"), fxDur) }
        end
    end
    if not it.st then
        if cdl > 0.05 then
            it.left, it.dur, it.swipe, it.st = cdl, cdd, true, "cd"
            it.tip = { string.format(ns.L("陷阱共享冷却还要 %s 秒", "Traps ready in %ss (shared cooldown)"), fmtLeft(cdl)) }
        else
            it.left, it.st, it.timer = SPAN, "off", ""
            it.tip = { ns.L("陷阱就绪：", "Traps ready: ") .. table.concat(known, " / ") }
        end
    end
    return it
end
D._flareItem, D._trapItem = flareItem, trapItem   -- 测试用

local function maintItems(T, cls)
    local out = {}
    local tk
    do local ok, g = pcall(UnitGUID, "target"); tk = (ok and g and not secret(g)) and g or "t" end
    for i, m in ipairs(T.maint or {}) do
        if m.kind == "seal" then
            local k, left = R.Seal(T)
            local sp = k and spellOf(cls, k)
            out[#out + 1] = { order = i, left = k and left or 0, st = (not k) and "bad" or (left < 5 and "bad" or "ready"), tex = sp and texOf(sp) or "Interface\\Icons\\Spell_Holy_SealOfMight",
                name = k and (sp and sp.name or k) or ns.L("圣印", "Seal"), timer = k and fmtLeft(left) or "",
                tip = { k and string.format(ns.L("还剩 %s 秒（按施法记账）", "%ss left (from your casts)"), fmtLeft(left)) or ns.L("身上没有圣印", "No seal up") } }
        elseif m.kind == "aura" then
            local on, ic, sid = paladinAura()
            local it = { order = i, left = (on == 0) and 0 or SPAN, st = (on == 0) and "bad" or (on and "ready" or "off"), tex = ic or "Interface\\Icons\\Spell_Holy_DevotionAura",
                name = ns.L("光环", "Aura"), tip = { on == 0 and ns.L("光环没开", "No aura on") or (on and ns.L("光环开着", "Aura is on") or ns.L("读不到", "Unreadable")) } }
            -- 防骑：已有「防骑提醒开虔诚光环」（AuraRemindProt.lua）负责提醒；这里只把状态画出来，不另外提醒
            local P = ns.AuraRemind and ns.AuraRemind.Prot
            if P and P.On() and P.IsProt() and on == 1 and sid then
                local dev = K.SpellName(465)
                local cur = K.SpellName(sid)
                if dev and cur and cur ~= dev and not (P.OtherDevotion and P.OtherDevotion()) then
                    it.st = "bad"; it.tip = { ns.L("防骑建议开虔诚光环（提醒由「光环没开提醒 · 防骑虔诚」负责）", "Prot: Devotion Aura suggested (reminder handled by the aura reminder)") }
                end
            end
            out[#out + 1] = it
        elseif m.kind == "bless" then
            local b = blessed()
            out[#out + 1] = { order = i, left = (b == false) and 0 or SPAN, st = (b == false) and "bad" or (b and "ready" or "off"), tex = "Interface\\Icons\\Spell_Holy_GreaterBlessingofKings",
                name = ns.L("祝福", "Blessing"), tip = { b == false and ns.L("身上没有圣骑士祝福", "No paladin blessing on you") or (b and ns.L("祝福在身上", "Blessed") or ns.L("战斗中读不到，脱战再看", "Unreadable in combat")) } }
        elseif m.kind == "echo" then
            local k = R.Seal(T)
            local ids = k and T.echo and T.echo[k]
            if ids then
                local n, a = R.Aura(ids)
                local full = n and n >= 3
                local ic = a and not secret(a.icon) and a.icon or nil
                out[#out + 1] = { order = i, left = full and 0 or SPAN, st = full and "on" or (n and "ready" or "off"), c = C.proc, tex = ic or texOf({ id = ids[1], icon = (spellOf(cls, k) or {}).icon }),
                    name = ns.L("回响", "Echo"), count = n and tostring(n) or "?",
                    tip = { n and string.format(ns.L("回响 %d 层（满 3 层换圣印）", "Echo %d stacks (twist at 3)"), n) or ns.L("战斗中读不到层数，按平砍推算", "Stacks unreadable in combat: estimated from swings") } }
            end
        elseif m.kind == "aspect" then   -- 12-16 猎人守护：读法同 _ClassHunter 守护提醒（AspectRemind）；提醒 / 浮标仍归它，这里只画状态
            local A = ns.AspectRemind
            if A and A.Known and A.Known() then
                local k, ic = A.Aura()
                if k == nil then k = A.cur end
                local inC = InCombatLockdown and InCombatLockdown()
                local st, tip = "ready", ns.L("守护开着", "Aspect is on")
                if k == nil then st, tip = "off", ns.L("战斗中读不到守护", "Aspect unreadable in combat")
                elseif k == false then st, tip = "bad", ns.L("没开守护：开雄鹰守护（前排 44/44 场都开着雄鹰：快速射击触发每场都有）", "No aspect: Aspect of the Hawk (on in 44/44 top logs)")
                elseif k > 0 and inC then st, tip = "bad", ns.L("打怪还开着猎豹 / 豹群守护：挨打会眩晕，换雄鹰守护", "Cheetah / Pack in combat: you'll be dazed, switch to Hawk") end
                out[#out + 1] = { order = i, left = st == "bad" and 0 or SPAN, st = st, tex = (ic and not secret(ic)) and ic or (A.ICON or "Interface\\Icons\\Spell_Nature_RavenForm"),
                    name = ns.L("守护", "Aspect"), tip = { tip } }
            end
        elseif m.kind == "trueshot" then   -- 12-16 强击光环（30 分钟增益）：读法同 _ClassHunter 强击光环提醒；没点天赋不显示
            local TS = ns.TrueshotRemind
            if TS and TS.Known and TS.Known() then
                local has, exp = TS.Aura()
                if has == nil then
                    has, exp = TS.lastHas ~= false, TS.lastExp
                    if exp and exp <= now() then has = false end
                end
                local left = (has and exp) and math.max(0, exp - now()) or nil
                local low = left and left < 120
                local sp = spellOf(cls, "强击光环")
                out[#out + 1] = { order = i, left = has and ((left and left < SPAN) and left or SPAN) or 0, st = (not has or low) and "bad" or "ready",
                    tex = sp and texOf(sp) or (TS.ICON or "Interface\\Icons\\Ability_TrueShot"), name = sp and sp.name or ns.L("强击光环", "Trueshot Aura"),
                    timer = low and fmtLeft(left) or "", tip = { (not has) and ns.L("强击光环没开", "Trueshot Aura is off") or (low and ns.L("强击光环快到期了", "Trueshot Aura expiring") or ns.L("强击光环开着", "Trueshot Aura is on")) } }
            end
        elseif m.kind == "pet" then   -- 12-16 猎人宠物：在不在 / 血量 / 快乐度；兽王必须带（WCL 44/44 场），射击可不带（28/44 场独来独往）
            local ps = R.PetState and R.PetState()
            if ps ~= nil then
                local lone = m.mode == "opt"
                local it = { order = i, name = ns.L("宠物", "Pet"), tex = "Interface\\Icons\\Ability_Hunter_BeastCall", left = SPAN }
                if ps == "up" then
                    local okh, h = pcall(UnitHealth or error, "pet")
                    local okm, hm = pcall(UnitHealthMax or error, "pet")
                    h, hm = okh and num(h), okm and num(hm)
                    local pct = (h and hm and hm > 0) and (h / hm * 100) or nil
                    local okp, hap = pcall(GetPetHappiness or error)
                    hap = okp and num(hap) or nil
                    it.st = ((pct and pct < 35) or hap == 1) and "bad" or "ready"
                    it.timer = pct and string.format("%d%%", pct + 0.5) or ""
                    local t = { pct and string.format(ns.L("宠物血量 %d%%", "Pet health %d%%"), pct + 0.5) or ns.L("宠物在身边", "Pet is out") }
                    if hap == 1 then t[#t + 1] = ns.L("宠物不高兴：喂养宠物（伤害会降低）", "Pet is unhappy: Feed Pet (less damage)") end
                    if lone then t[#t + 1] = ns.L("射击带着宠物时独来独往不生效（前排 28/44 场不带宠物）", "MM: Lone Wolf is off while a pet is out (28/44 top logs go petless)") end
                    it.tip = t
                elseif lone then
                    it.st, it.tip = "off", { ns.L("没带宠物（射击前排 28/44 场不带，吃独来独往 +20%）", "No pet (28/44 top MM logs go petless for Lone Wolf +20%)") }
                else
                    it.st, it.left = "bad", 0
                    it.tip = { ps == "dead" and ns.L("宠物死了：复活宠物", "Pet is dead: Revive Pet") or ns.L("宠物没在身边：召唤宠物（兽王约 26% 伤害来自宠物）", "No pet: Call Pet (~26% of BM damage)") }
                end
                out[#out + 1] = it
            end
        elseif m.kind == "flare" then   -- 12-16 照明弹：照亮剩余 / 冷却
            if D.Opt("flare") then local it = flareItem(i, cls); if it then out[#out + 1] = it end end
        elseif m.kind == "trap" then    -- 12-16 陷阱：放下（武装）剩余 → 触发后效果剩余 → 共享冷却
            if D.Opt("traps") then local it = trapItem(i, cls); if it then out[#out + 1] = it end end
        elseif m.kind == "dot" then   -- 12-16 目标身上的持续伤害（毒蛇钉刺）：施法记账 + 规则里的 dur
            local sp = spellOf(cls, m.cast)
            if sp and sp.known then
                local exp = R.S.dots[tk] and R.S.dots[tk][m.cast]
                local left = exp and math.max(0, exp - now()) or 0
                out[#out + 1] = { order = i, left = left, st = (left < 3) and "bad" or "ready", tex = texOf(sp), name = sp.name, timer = left > 0 and fmtLeft(left) or "",
                    tip = { left > 0 and string.format(ns.L("还剩 %s 秒（按施法记账）", "%ss left (from your casts)"), fmtLeft(left)) or ns.L("没挂上", "Not up") } }
            end
        elseif m.kind == "buff" then
            if not m.opt or R.Opt(m.opt) then
                local sp = spellOf(cls, m.cast)
                if sp and sp.known then
                    local n, a = R.Aura(m.aura)
                    local left
                    if a and num(a.expirationTime) and num(a.expirationTime) > 0 then left = math.max(0, a.expirationTime - now())
                    elseif n == nil then left = math.max(0, (R.S.last[m.cast] or -1e9) + (m.dur or 1800) - now()) end
                    local up = (n and n > 0) or (left and left > 0)
                    out[#out + 1] = { order = i, left = up and (left or SPAN) or 0, st = up and "ready" or "bad", tex = texOf(sp), name = sp.name,
                        timer = left and left > 0 and left < SPAN and fmtLeft(left) or "", count = (n and n > 1) and tostring(n) or nil,
                        tip = { up and ns.L("在身上", "Active") or ns.L("没有：该补了", "Missing") } }
                end
            end
        end
    end
    -- 别的职业：目标身上的持续伤害 / 自己的增益（记账，同旧决策 HUD）
    if not T.maint then
        for i, r in ipairs(T.rules) do
            local w = table.concat(r.when or {}, " ")
            local sp = r.dur and spellOf(cls, r.cast)
            if sp and sp.known and (w:find("dot<") or w:find("buff<")) then
                local exp = w:find("dot<") and (R.S.dots[tk] and R.S.dots[tk][r.cast]) or R.S.buffs[r.cast]
                local left = exp and math.max(0, exp - now()) or 0
                out[#out + 1] = { order = i, left = left, st = left <= 0 and "bad" or (left < 3 and "bad" or "ready"), tex = texOf(sp), name = sp.name,
                    timer = fmtLeft(left), tip = { left > 0 and string.format(ns.L("还剩 %s 秒（推算）", "%ss left (estimated)"), fmtLeft(left)) or ns.L("没挂上", "Not up") } }
            end
        end
    end
    -- 12-16 用户「图腾也做进仪表盘」（仪表盘开着会藏掉 EllesmereUI 图腾条）：萨满插着的图腾进「持续」轴，图标 + 剩余时间 + 冷却转圈；读不到（保密值）的不画
    if D.Opt("totems") and ns.MyClass() == "Shaman" and GetTotemInfo then
        for slot = 1, 4 do
            local ok, have, tname, start, dur, icon = pcall(GetTotemInfo, slot)
            start, dur = ok and num(start), ok and num(dur)
            if ok and have and not secret(have) and start and dur and dur > 0 then
                local left = math.max(0, start + dur - now())
                if left > 0 then
                    local nm = (type(tname) == "string" and not secret(tname)) and tname or ns.L("图腾", "Totem")
                    out[#out + 1] = { order = 100 + slot, left = left, dur = dur, swipe = true, st = left < 5 and "bad" or "ready",
                        tex = (icon and not secret(icon)) and icon or "Interface\\Icons\\Spell_Nature_StoneSkinTotem", name = nm, timer = fmtLeft(left),
                        tip = { string.format(ns.L("图腾还剩 %s 秒", "Totem: %ss left"), fmtLeft(left)) } }
                end
            end
        end
    end
    return out
end

D._maint = maintItems   -- 测试用

local function cdItems(T, cls, rec)
    local out, seen = {}, {}
    local list = T.cds
    if not list then
        list = {}
        for _, r in ipairs(T.rules) do
            local sp = spellOf(cls, r.cast)
            if sp and (sp.cd or 0) >= 4 and not table.concat(r.when or {}, " "):find("proc") then list[#list + 1] = r.cast end
        end
    end
    for i, cast in ipairs(list) do
        local sp = spellOf(cls, cast)
        if sp and sp.known and not seen[cast] then
            seen[cast] = true
            local left, dur = cdLeft(cast, sp)
            local key, onBar = keyOf(sp.name)
            local isRec = rec and rec.cast == cast
            out[#out + 1] = { order = i, left = left, dur = dur, swipe = true, id = sp.id, tex = texOf(sp), name = sp.name, key = key or (onBar and "?" or nil), keyRed = not key,
                st = left > 0.05 and "cd" or (isRec and "on" or "ready"), c = C.gold,
                tip = { left > 0.05 and string.format(ns.L("还要约 %s 秒", "Ready in ~%ss"), fmtLeft(left)) or (isRec and ns.L("现在就该按", "Press it now") or ns.L("就绪", "Ready")) } }
        end
    end
    return out
end

local function procItems(T, cls, rec)
    local out = {}
    -- 触发技（规则里写 "proc"：愤怒之锤 / 压制 / 复仇 / 斩杀）：能按就亮在金线上
    local seen = {}
    for i, r in ipairs(T.rules) do
        if not seen[r.cast] and table.concat(r.when or {}, " "):find("proc") then
            seen[r.cast] = true
            local sp = spellOf(cls, r.cast)
            if sp and sp.known then
                local f2 = (C_Spell and C_Spell.IsSpellUsable) or IsUsableSpell
                local ok, u = pcall(f2 or error, sp.id)
                if ok and u == true then
                    local key = keyOf(sp.name)
                    out[#out + 1] = { order = i, left = 0, st = "on", c = C.proc, id = sp.id, tex = texOf(sp), name = sp.name, key = key, tip = { ns.L("亮了，能按", "Up - press it") } }
                end
            end
        end
    end
    -- 触发 BUFF（T.procs 光环 ID）：读得到的才画（战斗中保密的交给头像上方那一排，暴雪自己画）
    local get = C_UnitAuras and C_UnitAuras.GetPlayerAuraBySpellID
    if get and T.procs then
        local icons, echo = {}, {}
        for _, ids in pairs(T.echo or {}) do for _, id in ipairs(ids) do echo[id] = true end end   -- 回响层数在持续轴，这里不重复
        for i, id in ipairs(T.procs) do if not echo[id] then
            local ok, a = pcall(get, id)
            if ok and type(a) == "table" and not secret(a) and not secret(a.icon) and not icons[a.icon] then
                icons[a.icon] = true
                local n = num(a.applications)
                local exp = num(a.expirationTime)
                local left = exp and exp > 0 and math.max(0, exp - now()) or nil
                out[#out + 1] = { order = 100 + i, left = 0, st = "on", c = C.proc, id = id, tex = a.icon, name = (not secret(a.name)) and a.name or "",
                    count = (n and n > 1) and tostring(n) or nil, timer = left and fmtLeft(left) or "", tip = { ns.L("触发中", "Active proc") } }
            end
        end end
    end
    return out
end

-- ---------- 刷新 ----------
local POW = { [0] = { { "法力", "Mana" }, C.mana }, [1] = { { "怒气", "Rage" }, C.rage }, [3] = { { "能量", "Energy" }, C.energy } }
function D.Render(f)
    f = f or D.f
    if not f then return end
    local T, cls = R.Current()
    local rec = R.Next()
    R._sug, R._sugAt = rec, now()
    D.lastRec = rec
    -- 顶栏
    f.title:SetText(T and (ns.L("GI 手法 · ", "GI rotation - ") .. L(T.name) .. (T.ver and (" " .. T.ver) or "")) or ns.L("GI 手法", "GI rotation"))
    local S = R.S
    f.acc:SetText(S.fight.n > 0 and string.format(ns.L("本场一致 %d%%（%d 下）", "Matched %d%% (%d)"), math.floor(S.fight.hit / S.fight.n * 100 + 0.5), S.fight.n) or "")
    -- 决策区
    if rec then
        f.main.ic:SetTexture(texOf(spellOf(cls, rec.cast) or { id = rec.id }))
        f.main:SetKey(rec.key and ns.KeysShortKey(rec.key) or (rec.onBar and "?" or nil), not rec.key)
        state(f.main, "on", rec.twist and C.ok or C.gold)
        f.name:SetText(rec.name .. (rec.onBar and "" or ns.L("  |cffff5555不在条上|r", "  |cffff5555not on bars|r")))
        f.why:SetText(ns.L(rec.why[1], rec.why[2]) .. (rec.est and ns.L("（推算）", " (est.)") or ""))
        if rec.twist then color(f.why, C.ok) else color(f.why, C.gold) end
        local bs = {}
        for _, w in ipairs((rec.rule and rec.rule.when) or {}) do if ns.RotCondText then bs[#bs + 1] = ns.RotCondText(w) end end
        f.basis:SetText(#bs > 0 and (ns.L("依据：", "Because: ") .. table.concat(bs, " · ")) or "")
    else
        f.main.ic:SetTexture("Interface\\Icons\\INV_Misc_QuestionMark"); f.main:SetKey(nil); state(f.main, "off")
        f.name:SetText(T and ns.L("现在没有该按的", "Nothing to press right now") or (ns.RotMissingText and ns.RotMissingText() or ns.L("这个职业的手法还没做", "No rotation for this class yet")))
        f.why:SetText(T and ns.L("等冷却 / 平砍；选中敌人或进战斗后跟着变", "Waiting on cooldowns; follows your target and combat") or (ns.RotDoneText and ns.RotDoneText() or ""))
        color(f.why, C.ink2); f.basis:SetText("")
    end
    -- 12-16 猎人：同一根细条 = 自动射击计时（自动射击施法成功 → R.autoAt；速度读 UnitRangedDamage，读不到按最近两发的间隔）
    --   WCL：前排读条 / 瞬发技能在两发之间均匀分布、不卡节奏 → 这条只是显示，不改推荐；最近没在射就藏
    local hunt = T and T.autoshot and D.Opt("autoshot")
    if hunt then
        local at = R.autoAt
        if at and at ~= D._autoLast then
            if D._autoLast and at - D._autoLast > 0.5 and at - D._autoLast < 5 then D._autoGap = at - D._autoLast end
            D._autoLast = at
        end
        local okr, rs = pcall(UnitRangedDamage or error, "player")
        rs = okr and num(rs) or nil
        local spd = (rs and rs > 0.5) and rs or D._autoGap or 2.2
        local on = at ~= nil and (now() - at) < spd * 1.6
        f.swing:SetShown(on and true or false)
        if on then
            local p = math.min(1, (now() - at) / spd)
            f.swing:SetValue(p)
            local c = p >= 0.85 and C.ok or C.gold
            f.swing:SetStatusBarColor(c[1], c[2], c[3], 1)
        end
    end
    -- 挥击计时（待验证）
    local sw = D.Opt("swing") and T and T.echo
    if not hunt then f.swing:SetShown(sw and true or false) end
    if sw and not hunt then
        local at, spd = D.swingAt, R.Swing()
        if at and now() - at < spd * 3 then
            f.swing:SetValue(((now() - at) % spd) / spd)
            local c = (rec and rec.twist) and C.ok or C.ink2
            f.swing:SetStatusBarColor(c[1], c[2], c[3], 1)
        else f.swing:SetValue(0) end
    end
    -- 资源行（保密值只交给控件显示，不判断）
    local okT, pt = pcall(UnitPowerType or error, "player")
    pt = (okT and num(pt)) or 0
    local pw = POW[pt] or POW[0]
    f.resL:SetText(L(pw[1]))
    f.res:SetStatusBarColor(pw[2][1], pw[2][2], pw[2][3], 1)
    local okv, v = pcall(UnitPower, "player", pt)
    local okm, m = pcall(UnitPowerMax, "player", pt)
    if okm and m ~= nil then pcall(f.res.SetMinMaxValues, f.res, 0, m) end
    if okv and v ~= nil then pcall(f.res.SetValue, f.res, v) end
    v, m = okv and num(v), okm and num(m)
    f.resV:SetText((v and m and m > 0) and (pt == 0 and string.format("%d%%", v / m * 100 + 0.5) or tostring(v)) or "")
    local cls0 = ns.MyClass()
    local druid = cls0 == "Druid"
    if f.res2 then   -- 德鲁伊不在法力形态：细条显示法力
        local show2 = druid and pt ~= 0
        if show2 then
            local ok1, v2 = pcall(UnitPower, "player", 0)
            local ok2, m2 = pcall(UnitPowerMax, "player", 0)
            if ok2 and m2 ~= nil then pcall(f.res2.SetMinMaxValues, f.res2, 0, m2) end
            if ok1 and v2 ~= nil then pcall(f.res2.SetValue, f.res2, v2) end
        end
        if f.res2:IsShown() ~= show2 then f.res2:SetShown(show2) end
    end
    local rogue = cls0 == "Rogue" or (druid and pt == 3)   -- 12-16 猫形态也显示连击点
    local cp = 0
    if rogue then
        local okc, c = pcall(GetComboPoints or error, "player", "target")
        cp = (okc and num(c)) or S.cp or 0
    end
    for i, p in ipairs(f.pips) do
        p:SetShown(rogue)
        if i <= cp then p:SetVertexColor(C.energy[1], C.energy[2], C.energy[3], 1) else p:SetVertexColor(C.line2[1], C.line2[2], C.line2[3], 1) end
    end
    -- 分轴
    if T and D.LanesOn() then
        place(f, f.lanes.maint, maintItems(T, cls))
        place(f, f.lanes.cd, cdItems(T, cls, rec))
        local pr = procItems(T, cls, rec)
        place(f, f.lanes.proc, pr)
        f.procEmpty:SetShown(#pr == 0)
    elseif D.LanesOn() then
        for _, Ln in pairs(f.lanes) do for _, b in ipairs(Ln.icons) do b:Hide() end end
        f.procEmpty:Show()
    end
    -- 反馈行：刚才那一下对不对 → 圣印舞提示 → 手法来源
    local fb = R._fb
    if fb and now() - fb.at < 2.5 then
        if fb.ok then f.fb:SetText(string.format(ns.L("跟手法一致 · 连对 %d", "Matched - streak %d"), S.streak)); color(f.fb, C.ok)
        else f.fb:SetText(string.format(ns.L("你按了 %s，手法这里按 %s", "You pressed %s, rotation says %s"), fb.got or "?", fb.want or "?")); color(f.fb, C.bad) end
    elseif rec and rec.twist then
        f.fb:SetText(ns.L("圣印舞：回响满 3 层 → 换正义吃一刀 → 换回命令（两刀之间换就行）", "Seal twist: 3 echoes, swap for one swing, swap back (between swings)")); color(f.fb, C.ok)
    else
        f.fb:SetText(T and (ns.L("GI 基础手法 · ", "GI basic - ") .. L(T.name) .. (D.LanesOn() and ns.L("  ·  金线 = 现在，图标越靠左越快转好", "  ·  gold line = now; closer = sooner") or "")) or ""); color(f.fb, C.ink3)
    end
    -- 脱战淡出
    if D.Opt("fade") then
        local inC = InCombatLockdown and InCombatLockdown()
        local okA, atk = pcall(UnitCanAttack, "player", "target")
        local hostile = okA and (atk == true or secret(atk))
        f:SetAlpha((inC or hostile) and 1 or 0.45)
    else f:SetAlpha(1) end
end

function D.Toggle(on)
    if on then
        R.HideBoard()
        if ns.KeysHud and ns.KeysHud.frame then ns.KeysHud.frame:Hide() end
        local f = D.f or build()
        f:Show(); D.Relayout(); pcall(D.Render, f)
    elseif D.f then D.f:Hide() end
    D.ApplyHide(); D.ApplyProcs()
    if on then D.HintThirdParty() end
end

-- ---------- 战后复盘（只看自己）----------
local function fmtT(t) return string.format("%d:%02d", math.floor(t / 60), math.floor(t % 60)) end
-- 12-15 复盘行按这场开打时的专精出（r.kind：惩戒 dps / 防护 tank）；前排中位没有数据的写「—」
local NA = "—"
local function pct(v) return v and string.format("%d%%", v + 0.5) or NA end
function D.ReviewLines(r)
    local b = r.bench or {}
    local out = {}
    local cls = ns.MyClass()
    out[#out + 1] = { ns.L("战斗时长", "Fight length"), fmtT(r.T), "" }
    out[#out + 1] = { ns.L("空转（没在按技能的时间）", "Idle (no cast)"), pct(r.idle), pct(b.idle) }
    out[#out + 1] = { ns.L("跟手法一致", "Matched the rotation"), pct(r.match), NA }
    if r.seal then
        local sn = r.sealName and spellOf(cls, r.sealName)
        out[#out + 1] = { sn and string.format(ns.L("%s覆盖", "%s uptime"), sn.name) or ns.L("圣印覆盖", "Seal uptime"), pct(r.seal), pct(b.seal) }
    end
    for _, c in ipairs(r.cover or {}) do
        local sp = spellOf(cls, c.cast)
        out[#out + 1] = { string.format(ns.L("%s覆盖", "%s uptime"), sp and sp.name or c.cast), pct(c.pct), pct(c.bench) }
    end
    if r.kind == "tank" then
        out[#out + 1] = { ns.L("法力 开打 / 最低 / 结束", "Mana start / low / end"),
            (r.mana0 and r.manaMin and r.mana1) and string.format("%d / %d / %d%%", r.mana0 + 0.5, r.manaMin + 0.5, r.mana1 + 0.5) or NA, NA }
    end
    local shown = {}
    for cast, v in pairs(b.cpm or {}) do
        local sp = spellOf(cls, cast)
        if sp and (sp.known or r.cpm[cast]) then shown[#shown + 1] = { nm = sp.name, me = r.cpm[cast] or 0, top = v } end
    end
    table.sort(shown, function(x, y) return x.top > y.top end)
    for _, s in ipairs(shown) do out[#out + 1] = { string.format(ns.L("%s 每分钟", "%s per min"), s.nm), string.format("%.1f", s.me), string.format("%.1f", s.top) } end
    for _, u in ipairs(r.use or {}) do
        local sp = spellOf(cls, u.cast)
        out[#out + 1] = { string.format(ns.L("%s 转好就用", "%s used on cooldown"), sp and sp.name or u.cast), pct(u.pct), NA }
    end
    if r.tw and r.kind ~= "tank" then
        out[#out + 1] = { ns.L("圣印舞 成功 / 失败（推算）", "Seal twists ok / missed (est.)"), r.tw.ok .. " / " .. r.tw.bad, NA }
        out[#out + 1] = { ns.L("圣印舞成功率", "Seal twist success"), pct(r.tw.ok / (r.tw.ok + r.tw.bad) * 100), pct(b.twist) }
    end
    if r.thin then   -- 数据不足：只留时长 + 一句说明，不把 0% 当结果
        return { out[1], { ns.L("数据不足：这场只记到 ", "Not enough data: only ") .. tostring(r.casts or 0) .. ns.L(" 次施法", " casts recorded"), "", "" } }
    end
    return out
end
function D.ShowReview(r)
    r = r or R.last
    if not r then ns.Print(ns.L("还没有复盘：打一场 20 秒以上的战斗后再看", "No review yet: fight for 20s+ first")); return end
    local v = D.rv
    if not v then
        v = CreateFrame("Frame", "GearInsightForeverRotReview", UIParent)
        D.rv = v
        panelBg(v, 360, 60)
        v:SetFrameStrata("MEDIUM")
        local hln = tex(v, "ARTWORK", { 0.85, 0.68, 0.25, 0.38 }); hln:SetPoint("TOPLEFT", 8, -26); hln:SetPoint("TOPRIGHT", -8, -26); hln:SetHeight(1)
        v.title = fs(v, 13); v.title:SetPoint("TOPLEFT", 10, -7); color(v.title, C.gold)
        v.head = fs(v, 10); v.head:SetPoint("TOPRIGHT", -32, -9); v.head:SetJustifyH("RIGHT"); color(v.head, C.ink3)
        local x = CreateFrame("Button", nil, v); x:SetSize(18, 16); x:SetPoint("TOPRIGHT", -6, -5)
        tex(x, "BACKGROUND", { 0.04, 0.04, 0.06, 0.9 }):SetAllPoints()
        tex(x, "HIGHLIGHT", { 1, 0.82, 0, 0.18 }):SetAllPoints()
        local xt = fs(x, 11); xt:SetPoint("CENTER"); xt:SetText("X"); color(xt, { 1, 0.45, 0.4 })
        x:SetScript("OnClick", function() v:Hide() end)
        v.rows = {}
        v.note = fs(v, 9); color(v.note, C.ink3); v.note:SetWidth(272); v.note:SetWordWrap(true); v.note:SetJustifyV("TOP")
        local po = CreateFrame("Button", nil, v); po:SetSize(64, 18); po:SetPoint("BOTTOMRIGHT", -8, 8)
        tex(po, "BACKGROUND", { 0.18, 0.06, 0.06, 0.92 }):SetAllPoints()
        tex(po, "HIGHLIGHT", { 1, 0.35, 0.35, 0.25 }):SetAllPoints()
        local pot = fs(po, 10); pot:SetPoint("CENTER"); pot:SetText(ns.L("永久关闭", "Never show")); color(pot, { 1, 0.55, 0.5 })
        po:SetScript("OnClick", function()
            D.SetRMode("never")
            v:Hide()
            if ns.Print then ns.Print(ns.L("已永久关闭战后复盘自动弹出（可在 设置 → 手法仪表盘 重新打开，或输入 /gi rot last 手动看）",
                "Post-fight review auto-popup disabled permanently (re-enable in Settings > Rotation dashboard, or /gi rot last)")) end
        end)
        po:SetScript("OnEnter", function(self)
            GameTooltip:SetOwner(self, "ANCHOR_TOP")
            GameTooltip:AddLine(ns.L("永久关闭战后复盘自动弹出", "Disable post-fight review auto-popup"), 1, 0.45, 0.4)
            GameTooltip:AddLine(ns.L("点完以后打完不再自动弹；随时可在 设置 → 手法仪表盘 重新打开，或输入 /gi rot last 手动看上一场",
                "Will never pop up automatically again; re-enable anytime in Settings > Rotation dashboard, or type /gi rot last"), 0.85, 0.85, 0.85, true)
            GameTooltip:Show()
        end)
        po:SetScript("OnLeave", function() GameTooltip:Hide() end)
        v.permOff = po
        v:EnableMouse(true)
        v:SetScript("OnUpdate", function(self, el)
            self.left = (self.left or 0) - (el or 0)
            if self.left <= 0 and not (self.IsMouseOver and self:IsMouseOver()) then self:Hide() end
        end)
    end
    v:ClearAllPoints()
    if D.f and D.f:IsShown() then v:SetPoint("BOTTOM", D.f, "TOP", 0, 8) else v:SetPoint("CENTER", UIParent, "CENTER", 0, 60) end
    v.title:SetText(ns.L("战后复盘 · ", "Review · ") .. (r.spec and L(r.spec) or ns.L("未识别天赋系", "unknown tree")) .. (r.ver and (" " .. r.ver) or ""))
    v.head:SetText(ns.L("你 / 前排中位", "You / top median"))
    local lines = D.ReviewLines(r)
    for i, ln in ipairs(lines) do
        local row = v.rows[i]
        if not row then
            local rb = tex(v, "BACKGROUND", { 0.09, 0.09, 0.14, i % 2 == 1 and 0.45 or 0.22 })
            rb:SetPoint("TOPLEFT", 8, -14 - i * 17); rb:SetSize(344, 16)
            row = { bg = rb, a = fs(v, 11), b = fs(v, 11, true), c = fs(v, 11, true) }
            row.a:SetPoint("TOPLEFT", 12, -16 - i * 17); color(row.a, C.ink2)
            row.b:SetPoint("TOPRIGHT", -80, -16 - i * 17); row.b:SetWidth(70); row.b:SetJustifyH("RIGHT"); color(row.b, C.ink)
            row.c:SetPoint("TOPRIGHT", -12, -16 - i * 17); row.c:SetWidth(60); row.c:SetJustifyH("RIGHT"); color(row.c, C.short)
            v.rows[i] = row
        end
        row.a:SetText(ln[1]); row.b:SetText(ln[2]); row.c:SetText(ln[3])
        row.bg:Show(); row.a:Show(); row.b:Show(); row.c:Show()
    end
    for i = #lines + 1, #v.rows do v.rows[i].bg:Hide(); v.rows[i].a:Hide(); v.rows[i].b:Hide(); v.rows[i].c:Hide() end
    v.note:ClearAllPoints(); v.note:SetPoint("TOPLEFT", 10, -20 - (#lines + 1) * 17)
    local tail = ns.L("只看你自己，不发任何频道  ·  /gi rot last 再看", "Yourself only, never posted  ·  /gi rot last")
    v.note:SetText(r.bench and r.bench.src and (ns.L("基准：", "Benchmark: ") .. L(r.bench.src) .. "\n" .. tail) or tail)
    v.note:SetHeight(26)
    v:SetHeight(62 + (#lines + 1) * 17)
    v.left = 25
    v:Show()
end

-- ---------- 触发 BUFF 显示在玩家头像上方（红线 feedback-procs-on-player-portrait）----------
-- 先试暴雪 AuraContainer（白名单只放本专精触发，游戏自己画：战斗中光环保密也准），没有就退回自己读（只用非保密值）
local PROC_SIZE = 26
local function procAnchor(row)
    row:ClearAllPoints()
    local port, pf = _G.PlayerPortrait, _G.PlayerFrame
    local shown = pf and pf.IsShown and pf:IsShown()
    if port and shown then row:SetPoint("BOTTOMLEFT", port, "TOPLEFT", 0, 4)
    elseif pf and shown then row:SetPoint("BOTTOMLEFT", pf, "TOPLEFT", 20, 0)
    elseif D.f then row:SetPoint("BOTTOMLEFT", D.f, "TOPLEFT", 0, 4)
    else row:SetPoint("CENTER", UIParent, "CENTER", -200, -120) end
end
local function buildProcs(ids)
    local row = CreateFrame("Frame", "GearInsightForeverRotProcs", UIParent)
    row:SetSize(PROC_SIZE * 6, PROC_SIZE); row:SetFrameStrata("MEDIUM")
    if row.EnableMouse then row:EnableMouse(false) end
    procAnchor(row)
    local ok = pcall(function()
        if C_AddOns and C_AddOns.IsAddOnLoaded and not C_AddOns.IsAddOnLoaded("Blizzard_AuraContainer") then
            assert(C_AddOns.LoadAddOn("Blizzard_AuraContainer"), "no AuraContainer")
        end
        local c = CreateFrame("AuraContainer", nil, row, "CustomAuraContainerTemplate")
        assert(c and c.AddAuraGroup, "no AuraContainer")
        c:SetPoint("BOTTOMLEFT", row, "BOTTOMLEFT", 0, 0); c:SetSize(1, 1)
        local setAnchor = c.SetFlowLayoutAnchorPoint or c.SetAuraLayoutAnchorPoint
        local setGrowth = c.SetFlowLayoutGrowthDirection or c.SetAuraLayoutGrowthDirection
        if setAnchor then setAnchor(c, "BOTTOMLEFT") end
        if setGrowth then setGrowth(c, 1, 1) end
        c:AddAuraGroup("gi_fv_rot_procs", "HELPFUL", {
            maxFrameCount = 6,
            candidateFilters = { includeSpellIDs = ids },
            layout = { elementWidth = PROC_SIZE, elementHeight = PROC_SIZE, elementSpacing = 3, lineSpacing = 3 },
            initializeFrame = function(b)
                b:SetSize(PROC_SIZE, PROC_SIZE); b:EnableMouse(true); b:SetMouseClickEnabled(false)
                local ic = b:CreateTexture(nil, "ARTWORK"); ic:SetAllPoints(b); ic:SetTexCoord(0.08, 0.92, 0.08, 0.92)
                local cd = CreateFrame("Cooldown", nil, b, "CooldownFrameTemplate"); cd:SetAllPoints(b); cd:EnableMouse(false)
                local count = fs(b, 12, true, "OUTLINE"); count:SetPoint("BOTTOMRIGHT", -1, 1); count:SetTextColor(1, 0.82, 0.3)
                b:SetIcon(ic); b:SetDurationCooldown(cd); b:SetApplicationCount(count, {})
            end,
        })
        c:SetUnit("player"); c:UpdateAllAuras()
        row.container = c
    end)
    row.mode = ok and "container" or "fallback"
    if not ok then
        row.icons = {}
        for i = 1, 6 do
            local b = icon(row, PROC_SIZE); b:SetPoint("BOTTOMLEFT", (i - 1) * (PROC_SIZE + 3), 0); b:Hide()
            row.icons[i] = b
        end
    end
    row.ids = ids
    return row
end
function D.ApplyProcs()
    local T = R.Current()
    local ids = T and T.procs
    local on = ids and D.Opt("procs") and D.Shown()
    if not on then if D.procRow then D.procRow:Hide() end return end
    if D.procRow and D.procRow.ids ~= ids then D.procRow:Hide(); D.procRow = nil; D._procRows = (D._procRows or 0) + 1 end
    local row = D.procRow or buildProcs(ids)
    D.procRow = row
    if not row:IsShown() then procAnchor(row); row:Show() end
    if row.mode ~= "fallback" then return end
    local get = C_UnitAuras and C_UnitAuras.GetPlayerAuraBySpellID
    local i, seen = 0, {}
    for _, id in ipairs(ids) do
        local ok, a = pcall(get or error, id)
        if ok and type(a) == "table" and not secret(a) and not secret(a.icon) and not secret(a.applications) and not seen[a.icon] and i < #row.icons then
            seen[a.icon] = true; i = i + 1
            local b = row.icons[i]
            b.ic:SetTexture(a.icon); b.count:SetText((num(a.applications) or 0) > 1 and a.applications or "")
            state(b, "on", C.proc); b:Show()
        end
    end
    for j = i + 1, #row.icons do row.icons[j]:Hide() end
end

-- ---------- 自动隐藏其他监控（可选，默认关；正式服 HideBlizz 同法：只改透明度，暴雪再改透明度就钩子改回 0；关掉 / 仪表盘藏起来立刻还原）----------
-- 范围：暴雪自身增益 / 减益框、玩家施法条（和仪表盘重复显示）；WeakAuras 另勾（只改它根框体的透明度，⛔ 不碰它的存档 / 不调它的接口）。
-- 我们自己的旧钉板 / 旧决策 HUD：仪表盘开着时一律不出（不是设置项，屏幕上只留一套）。
-- ⛔ 受保护框体一律跳过（IsProtected）；⛔ 不 Hide / SetParent / 不给暴雪全局赋值；战斗中只改非保护框体的透明度。
D.HIDE = {
    buff = { "BuffFrame", "DebuffFrame", "TemporaryEnchantFrame" },
    cast = { "PlayerCastingBarFrame", "CastingBarFrame" },
    wa = { "WeakAurasFrame" },
    -- 12-16 EllesmereUI：资源条 / 施法条 / GCD / 挥击 + 玩家增益减益条 + 冷却管理器各条（ECME_CDMBar_*，名字带用户自建的键，见 euiNames 扫描）；
    --   ⛔ 头像框（EllesmereUIUnitFrames_Player / _Target 是安全单位按钮）受保护 → 下面统一跳过，不碰
    eui = { "EllesmereUIResourceBarsFrame", "ERB_SecondaryFrame", "ERB_CastBarFrame", "ERB_GCDBarFrame", "ERB_SwingTimerFrame",
        "ERB_TotemBarFrame", "ERB_CallTotemBarFrame",
        "EllesmereUIPlayerAuraBars_Buffs", "EllesmereUIPlayerAuraBars_Debuffs" },
}
-- 冷却管理器的条名是「ECME_CDMBar_ + 用户自建的键」：扫 _G 找前缀（只在要藏时扫，60 秒内复用结果，免得动作条事件频繁时反复扫）
local euiDyn, euiAt = nil, -1000
local function euiNames()
    local t = now()
    if euiDyn and t - euiAt < 60 then return euiDyn end
    euiDyn, euiAt = {}, t
    for k, v in pairs(_G) do
        if type(k) == "string" and type(v) == "table" and k:sub(1, 12) == "ECME_CDMBar_" then euiDyn[#euiDyn + 1] = k end
    end
    return euiDyn
end
function D.EuiRescan() euiDyn = nil end   -- 进世界 / 改隐藏设置时重扫（冷却管理器的条可能后建）
-- 识别到就提示的第三方监控（只提示；WeakAuras 可选隐藏）
D.THIRD = { "EllesmereUI", "WeakAuras", "TellMeWhen", "Quartz", "Gnosis", "NugRunning", "ClassicAuraDurations", "BigDebuffs" }
local hidden = {}   -- [frame] = 原透明度
D._hidden = hidden
local hooked = setmetatable({}, { __mode = "k" })
local setting = setmetatable({}, { __mode = "k" })   -- 我们自己在改透明度（⛔ 不往暴雪框体上挂字段）
local function wantHide(group)
    if not (D.Opt("hide") and D.Shown()) then return false end
    if group == "buff" then return D.Opt("hideBuff") end
    if group == "cast" then return D.Opt("hideCast") end
    if group == "wa" then return D.Opt("hideWA") end
    if group == "eui" then return D.Opt("hideEUI") end
end
D.paths = {}
function D.ApplyHide()
    for group, names0 in pairs(D.HIDE) do
        local want = wantHide(group)
        local names = names0
        if group == "eui" and (want or next(hidden) ~= nil) then
            names = {}
            for _, n in ipairs(names0) do names[#names + 1] = n end
            for _, n in ipairs(euiNames()) do names[#names + 1] = n end
        end
        for _, n in ipairs(names) do
            local fr = _G[n]
            if type(fr) == "table" and fr.SetAlpha then
                local okP, prot = pcall(fr.IsProtected or function() return false end, fr)
                if okP and prot and not secret(prot) then
                    D.paths[n] = "protected-skip"
                elseif want then
                    if hidden[fr] == nil then
                        local okA, a = pcall(fr.GetAlpha, fr)
                        hidden[fr] = (okA and num(a)) or 1
                        if not hooked[fr] and hooksecurefunc then
                            hooked[fr] = true
                            pcall(hooksecurefunc, fr, "SetAlpha", function(self, a2)
                                if hidden[self] ~= nil and not setting[self] and (num(a2) or 0) > 0 then
                                    hidden[self] = num(a2) or hidden[self]
                                    setting[self] = true; self:SetAlpha(0); setting[self] = nil
                                end
                            end)
                        end
                    end
                    setting[fr] = true; pcall(fr.SetAlpha, fr, 0); setting[fr] = nil
                    D.paths[n] = "alpha0"
                elseif hidden[fr] ~= nil then
                    local a = hidden[fr]
                    hidden[fr] = nil
                    setting[fr] = true; pcall(fr.SetAlpha, fr, a); setting[fr] = nil
                    D.paths[n] = "restored"
                end
            end
        end
    end
end
function D.ThirdParty()
    local out = {}
    local isLoaded = (C_AddOns and C_AddOns.IsAddOnLoaded) or IsAddOnLoaded
    for _, a in ipairs(D.THIRD) do
        local ok, l = pcall(isLoaded or error, a)
        if ok and l and not secret(l) then out[#out + 1] = a end
    end
    return out
end
-- 检测到就提示一次（第三方组合变了才再提示；本地提示，不发聊天）
function D.HintThirdParty()
    local list = D.ThirdParty()
    if #list == 0 then return end
    local sig = table.concat(list, ",")
    if D.DB().hinted == sig then return end
    D.DB().hinted = sig
    ns.Print(string.format(ns.L("检测到 %s 也在显示技能监控：和手法仪表盘重复的话，设置 → 手法仪表盘「仪表盘开着时自动隐藏其他监控」（WeakAuras 可一起藏，不改它的设置）",
        "Detected %s also showing ability monitors. To avoid duplicates: Settings > Rotation dashboard > auto-hide other monitors (WeakAuras optional; its settings stay untouched)"), sig))
end

-- ---------- 事件 ----------
local ev = CreateFrame("Frame")
for _, e in ipairs({ "SPELLS_CHANGED", "CHARACTER_POINTS_CHANGED", "TRAIT_CONFIG_UPDATED", "PLAYER_TALENT_UPDATE", "ACTIONBAR_SLOT_CHANGED", "UPDATE_BINDINGS",
    "PLAYER_REGEN_DISABLED", "PLAYER_REGEN_ENABLED", "PLAYER_ENTERING_WORLD" }) do pcall(ev.RegisterEvent, ev, e) end
pcall(ev.RegisterUnitEvent, ev, "UNIT_AURA", "player")
pcall(ev.RegisterEvent, ev, "ENCOUNTER_START"); pcall(ev.RegisterEvent, ev, "ENCOUNTER_END")
ev:SetScript("OnEvent", function(_, e)
    if e == "ENCOUNTER_START" or e == "ENCOUNTER_END" then   -- 首领战：标记这场；脱战先到、结束事件后到 → 补弹（10 秒内）
        R.MarkBoss()
        local r = D._pending
        if e == "ENCOUNTER_END" and r and (GetTime() - (r.at or 0)) < 10 then
            D._pending = nil; r.boss = true
            local m = D.RMode()
            if m ~= "never" and (m ~= "raid" or inRaid()) then D.ShowReview(r) end
        end
        return
    end
    if e == "UNIT_AURA" then
        -- 挥击信号：回响层数变了 = 刚挥了一刀（读不到光环就没有信号）
        local T = R.Current()
        if T and T.echo then
            local a, b = R.Aura(T.echo["命令圣印"]), R.Aura(T.echo["正义圣印"])
            if a ~= nil or b ~= nil then
                local sig = (a or 0) * 10 + (b or 0)
                if D.echoSig and sig ~= D.echoSig and sig ~= 0 then D.swingAt = now() end
                D.echoSig = sig
            end
        end
        if D.procRow and D.procRow.mode == "fallback" then D.ApplyProcs() end
        return
    end
    if e == "SPELLS_CHANGED" or e == "CHARACTER_POINTS_CHANGED" or e == "TRAIT_CONFIG_UPDATED" or e == "PLAYER_TALENT_UPDATE" then
        if K.MainTreeReset then K.MainTreeReset() end
        D.ClearCache(); D.ApplyProcs()
    elseif e == "ACTIONBAR_SLOT_CHANGED" or e == "UPDATE_BINDINGS" then D._live = nil end
    if e == "PLAYER_ENTERING_WORLD" or e == "PLAYER_REGEN_DISABLED" then D.EuiRescan() end
    D.ApplyHide()
end)

-- 命令：/gi 复盘 或 /gi rot last（战后复盘）
ns.ExtraSlash = ns.ExtraSlash or {}
ns.ExtraSlash.rotlast = function() D.ShowReview(R.last) end
ns.ExtraSlash["复盘"] = ns.ExtraSlash.rotlast
-- 12-15 /gi 手法探针（rotprobe）：天赋系怎么判的（来源 / 各系点数 / 判不出的原因）+ 现在用哪套规则；只打本地聊天框
ns.ExtraSlash.rotprobe = function()
    K.MainTreeReset()
    local tree, bp, info = K.MainTree()
    local T, cls = R.Current()
    local p = info.pts or {}
    ns.Print(string.format(ns.L("手法探针：天赋来源 %s · 各系点数 %s/%s/%s · 主系 %s", "Rotation probe: source %s - points %s/%s/%s - main tree %s"),
        tostring(info.src or "-"), tostring(p[1] or "-"), tostring(p[2] or "-"), tostring(p[3] or "-"), tostring(tree or "-")))
    local code = ns.CurrentTalentCode and select(2, pcall(ns.CurrentTalentCode))
    if type(code) == "string" then ns.Print(ns.L("配点码：", "Build code: ") .. code) end
    if T then ns.Print(ns.L("现在用：GI 基础手法 · ", "Using: GI basic - ") .. L(T.name) .. (T.ver and (" " .. T.ver) or ""))
    elseif R.unknown then ns.Print(R.UnknownText())
    else ns.Print(ns.RotMissingText and ns.RotMissingText() or "-") end
end
ns.ExtraSlash["手法探针"] = ns.ExtraSlash.rotprobe

-- ---------- 设置（手法页右上「本页设置」+ 设置页；中 / 英，繁体走 ZhTW）----------
local KEYS = "仪表盘 手法 多轴 钉板 决策 HUD 复盘 赛后 战后 永久关闭 弹窗 圣印舞 惩戒 防护 圣骑士 猎人 射击 兽王 野兽控制 自动射击 隐藏 监控 WeakAuras dashboard rotation twist review recap hide hunter"
local function pal() return ns.MyClass() == "Paladin" end
local function sham() return ns.MyClass() == "Shaman" end
local function hunt() return ns.MyClass() == "Hunter" end
local function chk(id, get, set, zh, en, indent, avail)
    return { type = "check", id = "rotdash." .. id, keys = KEYS, indent = indent, avail = avail, text = function() return ns.L(zh, en) end, get = get, set = set }
end
local function dOpt(k) return function() return D.Opt(k) end, function(v) D.SetOpt(k, v) end end
local function rOpt(k) return function() return R.Opt(k) end, function(v) R.SetOpt(k, v); if ns.KeysRotChanged then ns.KeysRotChanged() end end end
if ns.RegisterSettings then
    local items = {}
    local function add(it) items[#items + 1] = it end
    local g, s = dOpt("on"); add(chk("on", g, s, "多轴手法仪表盘代替旧钉板（资源 / 持续 / 冷却 / 触发分轴，金线 = 现在）", "Multi-lane rotation dashboard replaces the old board (resource / upkeep / cooldowns / procs, gold line = now)"))
    g, s = dOpt("fade"); add(chk("fade", g, s, "脱战、没有敌对目标时淡出", "Fade out of combat with no hostile target", 18))
    g, s = dOpt("procs"); add(chk("procs", g, s, "触发 BUFF 显示在玩家头像上方", "Show proc buffs above your portrait", 18))
    -- 12-15 复盘自动弹出：只首领战（默认）/ 每场战斗 ≥30 秒 / 从不（不弹时 /gi rot last 或顶栏「复盘」按钮看）
    add({ type = "label", id = "rotdash.bgaL", indent = 18, keys = KEYS .. " 透明度 透明 背景 opacity", text = function() return ns.L("背景透明度：", "Background opacity: ") end })
    for _, m in ipairs({ { "lo", "最透明", "Most transparent" }, { "mid", "半透明", "Half" }, { "hi", "不透明", "Opaque" } }) do
        add({ type = "check", radio = true, inline = true, id = "rotdash.bga." .. m[1], keys = KEYS .. " 透明度 透明 背景 opacity",
            text = function() return ns.L(m[2], m[3]) end, get = function() return D.BgMode() == m[1] end, set = function() D.SetBgMode(m[1]) end })
    end
    add({ type = "check", id = "rotdash.reviewOn", indent = 18, keys = KEYS,
        text = function() return ns.L("自动弹出战后复盘（取消勾选 = 永久关闭，不再自动弹出）", "Auto-show post-fight review (uncheck to disable permanently)") end,
        get = function() return D.RMode() ~= "never" end,
        set = function(v) D.SetRMode(v and "raid" or "never") end })
    add({ type = "label", id = "rotdash.rmodeL", indent = 36, keys = KEYS, text = function() return ns.L("触发范围：", "Popup scope: ") end })
    for i, m in ipairs({ { "raid", "只团本首领战", "Raid bosses only" }, { "boss", "所有首领战（含五人本）", "All boss fights (incl. dungeons)" }, { "all", "每场战斗 ≥30 秒", "Every fight 30s+" }, { "never", "永久关闭（从不弹出）", "Never (permanently off)" } }) do
        add({ type = "check", radio = true, inline = true, id = "rotdash.rmode." .. m[1], keys = KEYS,
            text = function() return ns.L(m[2], m[3]) end, get = function() return D.RMode() == m[1] end, set = function() D.SetRMode(m[1]) end })
    end
    add({ type = "note", id = "rotdash.rmodeN", indent = 18, keys = KEYS, text = function() return ns.L("默认只在团本首领战结束后自动弹复盘（只看自己）；五人本不弹，想看输入 /gi rot last 或点仪表盘顶栏「复盘」",
        "By default the review pops up only after raid boss fights (yourself only); otherwise type /gi rot last or click Review on the dashboard") end })
    g, s = dOpt("totems"); add(chk("totems", g, s, "萨满：插着的图腾显示在「持续」轴（图标 + 剩余时间）", "Shaman: active totems on the Upkeep lane (icon + time left)", 18, sham))
    g, s = dOpt("swing"); add(chk("swing", g, s, "挥击计时细条 + 换圣印窗口变绿（待验证：要读得到回响层数）", "Swing timer strip, green in the twist window (unverified: needs readable echo stacks)", 18, pal))
    g, s = rOpt("twist"); add(chk("twist", g, s, "惩戒：推荐里带圣印舞（命令回响 3 层换正义圣印吃一刀再换回；WCL 已验证）", "Ret: include seal twisting (WCL-verified)", 18, pal))
    g, s = rOpt("wspeed"); add(chk("wspeed", g, s, "惩戒：按武器速度换圣印舞节奏（2.6~3.2 秒武器正义存 2 层换命令；待验证）", "Ret: twist cadence by weapon speed (unverified)", 18, pal))
    g, s = rOpt("crusader"); add(chk("crusader", g, s, "惩戒：开场先审判十字军圣印（团里没别的骑士负责时；待验证）", "Ret: opener judges Seal of the Crusader (unverified)", 18, pal))
    g, s = rOpt("rfury"); add(chk("rfury", g, s, "防护：提醒开正义之怒（攻略要求，前排日志 29 场只有 3 场开；待验证）", "Prot: remind Righteous Fury (guides; only 3/29 top logs; unverified)", 18, pal))
    g, s = rOpt("pwisdom"); add(chk("pwisdom", g, s, "防护：开场先审判智慧圣印（回蓝减益归你挂时；待验证）", "Prot: opener judges Seal of Wisdom (unverified)", 18, pal))
    g, s = rOpt("tauntguard"); add(chk("tauntguard", g, s, "防护：读得到「不是你在坦」时不推审判（愤怒圣印的审判会嘲讽）", "Prot: no Judgement while off-tanking under Seal of Fury (it taunts)", 18, pal))
    -- 12-16 猎人（射击 / 野兽控制，WCL 团本前排 44 + 44 场）
    g, s = dOpt("autoshot"); add(chk("autoshot", g, s, "猎人：决策区下面的细条显示自动射击计时（快射出时变绿；只显示，不影响推荐）", "Hunter: Auto Shot timer strip under the suggestion (turns green just before the shot; display only)", 18, hunt))
    g, s = dOpt("flare"); add(chk("flare", g, s, "猎人：「持续」轴显示照明弹计时（照亮剩余 / 冷却）", "Hunter: Flare timer on the Upkeep lane (lit time / cooldown)", 18, hunt))
    g, s = dOpt("traps"); add(chk("traps", g, s, "猎人：「持续」轴显示陷阱计时（放下后武装剩余 → 触发后效果剩余 → 共享冷却）", "Hunter: trap timer on the Upkeep lane (armed time, then effect time, then shared cooldown)", 18, hunt))
    g, s = rOpt("hburst"); add(chk("hburst", g, s, "猎人：推荐里带急速射击 / 狂野怒火（前排开场第 6 秒前后开、之后转好就开）", "Hunter: suggest Rapid Fire / Bestial Wrath (top logs ~6s in, then on cooldown)", 18, hunt))
    g, s = rOpt("haoe"); add(chk("haoe", g, s, "猎人：三个以上敌人推乱射（目标数按姓名板数）", "Hunter: suggest Volley on 3+ enemies (counted from nameplates)", 18, hunt))
    g, s = rOpt("hmark"); add(chk("hmark", g, s, "猎人：猎人印记没挂时提醒补（团里别的猎人负责就关掉）", "Hunter: remind Hunter's Mark (turn off if another hunter keeps it up)", 18, hunt))
    g, s = rOpt("intim"); add(chk("intim", g, s, "兽王：推荐里带胁迫（前排 44 场只有 10 场用；默认关）", "BM: suggest Intimidation (only 10/44 top logs; off by default)", 18, hunt))
    g, s = dOpt("hide"); add(chk("hide", g, s, "仪表盘开着时自动隐藏其他监控（关掉 / 仪表盘藏起来立刻还原）", "Auto-hide other monitors while the dashboard is shown (restored when off)"))
    g, s = dOpt("hideBuff"); add(chk("hideBuff", g, s, "暴雪自身增益 / 减益框", "Blizzard player buff / debuff frames", 18))
    g, s = dOpt("hideCast"); add(chk("hideCast", g, s, "暴雪玩家施法条", "Blizzard player cast bar", 18))
    g, s = dOpt("hideWA"); add(chk("hideWA", g, s, "WeakAuras 一起隐藏（只改透明度，不改它的设置）", "Hide WeakAuras too (alpha only, its settings untouched)", 18))
    g, s = dOpt("hideEUI"); add(chk("hideEUI", g, s, "EllesmereUI 的资源条 / 冷却条 / 增益条（只改透明度，不改它的设置；头像框不动）", "EllesmereUI resource / cooldown / aura bars (alpha only, settings untouched; unit frames kept)", 18))
    add({ type = "note", id = "rotdash.third", indent = 18, keys = KEYS, text = function()
        local l = D.ThirdParty()
        return #l > 0 and string.format(ns.L("检测到的其他监控：%s（除 WeakAuras 外只提示，不动它们）", "Other monitors detected: %s (hint only, except WeakAuras)"), table.concat(l, " / "))
            or ns.L("没检测到其他技能监控插件", "No other ability-monitor addons detected")
    end })
    add({ type = "button", id = "rotdash.reset", w = 160, keys = KEYS, text = function() return ns.L("重置仪表盘位置", "Reset dashboard position") end, click = function() D.ResetPos() end })
    ns.RegisterSettings({ key = "rotdash", order = 58.6, data = "general", alsoPage = "rot",
        title = function() return ns.L("手法仪表盘", "Rotation dashboard") end, short = function() return ns.L("仪表盘", "Dashboard") end, items = items })
end

-- _Class 晚于进世界加载：钉板开着的话 KeysRot 的补跑会经 R.Toggle 转到这里
ns.AddInit(function()
    if IsLoggedIn and IsLoggedIn() and ns.db and ns.db.keysBoard and D.Active() then R.Toggle(true) end
end)
