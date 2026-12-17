-- 12-16 战场助手框体（HOLD）：敌方框体 / 扛旗条 / 据点·烧塔计时（+ 奥山信息行）
--   ⛔ 安全按钮规矩（战斗中暴雪锁住）：
--     · 容器是普通 Frame 贴 UIParent；里面的安全按钮 = 容器被连带保护 → 战斗中不 Show / Hide / 挪 / 改大小 / 改缩放
--     · M.Layout()（建按钮、写 macrotext、排位置、显示隐藏）只在战斗外跑（M.Apply 把关）；战斗中名单 / 持旗人变了 = M.pending，脱战 PLAYER_REGEN_ENABLED 再跑
--     · M.Draw()（每 0.2 秒）只改文字 / 颜色 / 血条值 / 透明度 / 普通子框体的显隐，战斗中也能跑
--   ⛔ 外观自己设计，不照搬任何现有插件
local _, ns = ...; ns = _G.GearInsightForever or ns
local M = ns.PvPBG
if not M or M.Layout then return end
local L = M.L
local WHITE = "Interface\\Buttons\\WHITE8X8"
local FLAG_TEX = { Alliance = "Interface\\WorldStateFrame\\AllianceFlag", Horde = "Interface\\WorldStateFrame\\HordeFlag", Neutral = "Interface\\WorldStateFrame\\NeutralFlag" }
local RW, RH = 168, 18          -- 敌方一行
local FW, FH = 230, 22          -- 扛旗一行
local TW, TH, GH = 240, 15, 14  -- 计时一行 / 据点分组标题（12-16 据点全状态：加宽放「联盟在点」）
local TL, TS = 44, 66           -- 计时列 / 归属列宽
M.DEFPOS = { enemy = { "CENTER", -430, 160 }, flag = { "TOP", 0, -110 }, timer = { "CENTER", 430, 160 } }

local function combat() return M.Combat() end
local function fs(parent, tmpl, layer)
    local s = parent:CreateFontString(nil, layer or "OVERLAY", tmpl or "GameFontHighlightSmall")
    s:SetJustifyH("LEFT")
    if s.SetWordWrap then s:SetWordWrap(false) end
    if s.SetShadowOffset then s:SetShadowOffset(1, -1); s:SetShadowColor(0, 0, 0, 1) end
    return s
end
local function tex(parent, layer, r, g, b, a)
    local t = parent:CreateTexture(nil, layer or "BACKGROUND")
    t:SetTexture(WHITE)
    t:SetVertexColor(r or 0, g or 0, b or 0, a or 1)
    return t
end
local function mmss(s)
    s = math.max(0, math.floor(s + 0.5))
    return string.format("%d:%02d", math.floor(s / 60), s % 60)
end
M.MMSS = mmss

-- ---------- 容器 + 标题把手（拖动 / 位置存档）----------
M.boxes = {}
M.mv = {}   -- 正在拖的框（不往框体上挂字段）
local function savePos(key)
    local f = M.boxes[key]
    if not f or not f.GetLeft then return end
    local x, y = f:GetLeft(), f:GetTop()
    local s = f.GetScale and f:GetScale() or 1
    if x and y then
        local o = M.Opt()
        o.pos = o.pos or {}
        o.pos[key] = { x = math.floor(x * (s or 1) + 0.5), y = math.floor(y * (s or 1) + 0.5) }
    end
end
-- 12-16 据点列表另有自己的大小（行多时缩小，别挡视野）= 框体大小 × 据点列表大小
local function boxScale(key) return (M.Get("scale") or 1) * (key == "timer" and (M.Get("tscale") or 1) or 1) end
M.BoxScale = boxScale
local function place(key)
    local f = M.boxes[key]
    local p = M.Opt().pos and M.Opt().pos[key]
    local s = boxScale(key)
    f:ClearAllPoints()
    if type(p) == "table" and p.x and p.y then f:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", p.x / s, p.y / s)
    else local d = M.DEFPOS[key]; f:SetPoint(d[1], UIParent, d[1], d[2] / s, d[3] / s) end
end
function M.UIStopMoving()
    for key, f in pairs(M.boxes) do
        if M.mv[key] then M.mv[key] = nil; f:StopMovingOrSizing(); savePos(key) end
    end
end
M.SETJUMP = { enemy = "pvpbg.enemy", flag = "pvpbg.flag", timer = "pvpbg.timer" }
function M.OpenSettings(key)
    local id = M.SETJUMP[key] or "pvpbg"
    local ok, r = false, nil
    if ns.JumpToSetting then ok, r = pcall(ns.JumpToSetting, id) end
    if ok and r then M.openAfter = nil; return true end
    if combat() then
        M.openAfter = id
        M.Print(L("战斗中设置面板打不开，脱战后自动打开「PvP · 战场」", "Settings can't open in combat; they will open after combat"))
        return false
    end
    M.Print(L("没打开设置：试试 /gi set 战场", "Couldn't open settings: try /gi set battleground"))
    return false
end
local function box(key, title)
    if M.boxes[key] then return M.boxes[key] end
    local f = CreateFrame("Frame", "GIFvPvP_" .. key, UIParent)
    f:SetMovable(true)
    f:SetClampedToScreen(true)
    f:SetFrameStrata("MEDIUM")
    f:SetSize(10, 10)
    f:Hide()
    M.boxes[key] = f
    local h = CreateFrame("Button", nil, f)
    h:SetHeight(15)
    h:SetPoint("BOTTOMLEFT", f, "TOPLEFT", 0, 1)
    h:SetPoint("BOTTOMRIGHT", f, "TOPRIGHT", 0, 1)
    local hb = tex(h, "BACKGROUND", 0.04, 0.04, 0.05, 0.8)
    hb:SetAllPoints(h)
    local hl = tex(h, "BORDER", 1, 0.82, 0, 0.35)
    hl:SetPoint("BOTTOMLEFT", h, "BOTTOMLEFT", 0, 0)
    hl:SetPoint("BOTTOMRIGHT", h, "BOTTOMRIGHT", 0, 0)
    hl:SetHeight(1)
    local ht = fs(h, "GameFontNormalSmall")
    ht:SetPoint("LEFT", h, "LEFT", 4, 0)
    ht:SetPoint("RIGHT", h, "RIGHT", -4, 0)
    ht:SetText(title)
    h:RegisterForDrag("LeftButton")
    -- 12-16 用户「右键可以打开编辑页面」：标题栏右键 = 打开 GI 设置「PvP · 战场」对应那项（战斗中打不开就脱战后打开）
    h:RegisterForClicks("RightButtonUp")
    h:SetScript("OnClick", function(_, btn) if btn == "RightButton" then M.OpenSettings(key) end end)
    h:SetScript("OnDragStart", function()
        if combat() or M.Get("lock") then return end
        M.mv[key] = true
        f:StartMoving()
    end)
    h:SetScript("OnDragStop", function()
        if not M.mv[key] then return end
        M.mv[key] = nil
        f:StopMovingOrSizing()
        savePos(key)
        if not combat() then place(key) end
    end)
    h:SetScript("OnEnter", function(self)
        if not GameTooltip then return end
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:AddLine(title, 1, 0.82, 0)
        GameTooltip:AddLine((M.Get("lock") and L("位置已锁定（设置 → 战场 里解锁）", "Locked (unlock in Settings > Battlegrounds)") or L("拖这里移动（战斗中不能挪）", "Drag to move (not in combat)")) .. L(" · 右键：打开设置", " · Right-click: settings"), 0.7, 0.7, 0.7)
        GameTooltip:AddLine(L("设置 → 战场 · /gipvp 预览", "Settings > Battlegrounds · /gipvp preview"), 0.6, 0.6, 0.6)
        GameTooltip:Show()
    end)
    h:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
    f.head, f.headText = h, ht
    return f
end

-- ---------- 敌方框体 ----------
M.btns = {}
M.rowName = {}      -- [按钮序号] = 绑定的名字（macrotext 里的那个）
local function enemyTip(self)
    if not GameTooltip then return end
    local name = M.rowName[self.idx]
    local e = name and M.E[name]
    if not e then return end
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:AddLine(name, M.ClassRGB(e.cls))
    if e.dead then GameTooltip:AddLine(L("死亡（最后看到时）", "Dead (last seen)"), 0.6, 0.6, 0.6)
    elseif e.pct then GameTooltip:AddLine(string.format(L("生命 %d%%（%d 秒前看到）", "Health %d%% (seen %d s ago)"), math.floor(e.pct * 100 + 0.5), math.floor(M.Now() - (e.at or 0))), 0.8, 0.8, 0.8)
    else GameTooltip:AddLine(L("血量：没人看到他（姓名板 / 目标 / 队友的目标碰到才读得到）", "Health: unknown until someone sees him (plates / targets)"), 0.6, 0.6, 0.6) end
    if (e.tgt or 0) > 0 then GameTooltip:AddLine(string.format(L("我方 %d 人正选着他", "%d of my team target him"), e.tgt), 1, 0.6, 0.3) end
    GameTooltip:AddLine(L("点一下 = 选中他", "Click = target"), 0.6, 0.6, 0.6)
    GameTooltip:Show()
end
local function newRow(i)
    local f = M.boxes.enemy
    local b = CreateFrame("Button", "GIFvPvPEnemyBtn" .. i, f, "SecureActionButtonTemplate")
    b.idx = i
    b:RegisterForClicks("AnyUp")
    b:SetSize(RW, RH)
    local edge = tex(b, "BACKGROUND", 0, 0, 0, 0.9)
    edge:SetPoint("TOPLEFT", b, "TOPLEFT", -1, 1)
    edge:SetPoint("BOTTOMRIGHT", b, "BOTTOMRIGHT", 1, -1)
    local bg = tex(b, "BORDER", 0.06, 0.06, 0.07, 0.9)
    bg:SetAllPoints(b)
    local hp = CreateFrame("StatusBar", nil, b)
    hp:SetAllPoints(b)
    hp:SetStatusBarTexture(WHITE)
    hp:SetMinMaxValues(0, 1)
    hp:SetValue(1)
    if hp.EnableMouse then hp:EnableMouse(false) end
    local name = fs(hp, "GameFontHighlightSmall")
    name:SetPoint("LEFT", hp, "LEFT", 16, 0)
    name:SetPoint("RIGHT", hp, "RIGHT", -52, 0)
    local info = fs(hp, "GameFontHighlightSmall")
    info:SetPoint("RIGHT", hp, "RIGHT", -3, 0)
    info:SetJustifyH("RIGHT")
    local mark = fs(hp, "GameFontNormalSmall")
    mark:SetPoint("LEFT", hp, "LEFT", 2, 0)
    local flag = hp:CreateTexture(nil, "OVERLAY")
    flag:SetSize(RH + 4, RH + 4)
    flag:SetPoint("RIGHT", b, "LEFT", -1, 0)
    flag:SetAlpha(0)
    b:SetScript("OnEnter", enemyTip)
    b:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
    b.edge, b.bg, b.hp, b.name, b.info, b.mark, b.flag = edge, bg, hp, name, info, mark, flag
    return b
end
local function layoutEnemy(show)
    local f = box("enemy", L("敌方", "Enemies"))
    if not show then f:Hide(); return end
    local list = M.list or {}
    -- 预建按钮池：本场每边人数（10 / 15 / 40），名单比它多就按名单（封顶 40）
    local pool = math.min(40, math.max(M.per or 15, #list))
    for i = #M.btns + 1, pool do M.btns[i] = newRow(i) end
    local n = math.min(#list, 40)
    -- 一列最多 20 行（奥山 40 人 = 两列），免得框体比屏幕还高
    local PER = 20
    local cols = math.max(1, math.ceil(n / PER))
    for i, b in ipairs(M.btns) do
        local name = list[i]
        if name and i <= n then
            b:SetAttribute("type", "macro")
            b:SetAttribute("macrotext", M.Macro(name))
            M.rowName[i] = name
            b:ClearAllPoints()
            local c, r = math.floor((i - 1) / PER), (i - 1) % PER
            b:SetPoint("TOPLEFT", f, "TOPLEFT", c * (RW + 26), -r * (RH + 2))
            b:Show()
        else
            b:SetAttribute("type", nil)
            b:SetAttribute("macrotext", nil)
            M.rowName[i] = nil
            b:Hide()
        end
    end
    if not M.foot then
        M.foot = fs(f, "GameFontDisableSmall")
        M.foot:SetPoint("TOPLEFT", f, "BOTTOMLEFT", 0, -2)
        M.foot:SetWidth(RW + 20)
    end
    f:SetSize(cols * (RW + 26) - 26, math.max(1, math.min(n, PER)) * (RH + 2) - 2)
    f:SetScale(M.Get("scale") or 1)
    place("enemy")
    f:Show()
end

-- ---------- 扛旗条 ----------
M.flagRows = {}
M.flagBound = {}   -- [行] = 绑定的持旗人
local function flagTip(self)
    if not GameTooltip then return end
    GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
    local st, who = M.FlagLine(self.side)
    GameTooltip:AddLine(self.ours and L("我方旗", "Our flag") or (self.side == "Neutral" and L("旗子", "Flag") or L("敌方旗", "Enemy flag")), 1, 0.82, 0)
    if st == "carried" and who then
        GameTooltip:AddLine(string.format(L("在 %s 手上 · 点一下选中他", "Carried by %s · click to target"), who), 1, 1, 1)
        if M.flagBound[self.idx] ~= who then GameTooltip:AddLine(L("战斗中换了人：脱战后才能点（敌方框体里金边那一行可以直接点）", "Carrier changed in combat: clickable after combat (the gold row in Enemies works now)"), 1, 0.5, 0.3) end
    end
    GameTooltip:Show()
end
local function newFlagRow(i)
    local f = M.boxes.flag
    local b = CreateFrame("Button", "GIFvPvPFlagBtn" .. i, f, "SecureActionButtonTemplate")
    b.idx, b.side, b.ours = i, false, false
    b:RegisterForClicks("AnyUp")
    b:SetSize(FW, FH)
    local bg = tex(b, "BACKGROUND", 0.04, 0.04, 0.05, 0.82)
    bg:SetAllPoints(b)
    local edge = tex(b, "BORDER", 1, 0.82, 0, 0)
    edge:SetPoint("BOTTOMLEFT", b, "BOTTOMLEFT", 0, 0)
    edge:SetPoint("BOTTOMRIGHT", b, "BOTTOMRIGHT", 0, 0)
    edge:SetHeight(2)
    local icon = b:CreateTexture(nil, "ARTWORK")
    icon:SetSize(FH + 4, FH + 4)
    icon:SetPoint("LEFT", b, "LEFT", -2, 0)
    local txt = fs(b, "GameFontHighlight")
    txt:SetPoint("LEFT", b, "LEFT", FH + 2, 0)
    txt:SetPoint("RIGHT", b, "RIGHT", -44, 0)
    local tm = fs(b, "GameFontNormal")
    tm:SetPoint("RIGHT", b, "RIGHT", -4, 0)
    tm:SetJustifyH("RIGHT")
    -- 挡板（普通按钮）：战斗中持旗人换了、安全按钮还绑着旧人 → 盖上它，点了只提示，免得选错人
    local blk = CreateFrame("Button", nil, b)
    blk:SetAllPoints(b)
    blk:SetFrameLevel((b.GetFrameLevel and b:GetFrameLevel() or 1) + 5)
    blk:SetScript("OnClick", function() M.Print(L("战斗中持旗人换了：扛旗条脱战后才能点；现在点敌方框体里金边那一行", "Carrier changed in combat: the flag bar works after combat; click the gold row in Enemies now")) end)
    blk:SetScript("OnEnter", function() flagTip(b) end)
    blk:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
    blk:Hide()
    b:SetScript("OnEnter", flagTip)
    b:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
    b.bg, b.edge, b.icon, b.txt, b.tm, b.blk = bg, edge, icon, txt, tm, blk
    return b
end
local FLAG_MAPS = { WSG = true, EOTS = true, TP = true, ["?"] = true }
function M.FlagSides()
    local mine = M.MyFaction()
    if M.map == "EOTS" then return { { "Neutral", false } } end
    return { { mine, true }, { M.FlagOther and M.FlagOther(mine) or ns.PvPBGText.Other(mine), false } }
end
local function layoutFlag(show)
    local f = box("flag", L("旗子", "Flags"))
    if not show then f:Hide(); return end
    local sides = M.FlagSides()
    for i = #M.flagRows + 1, 2 do M.flagRows[i] = newFlagRow(i) end
    for i, b in ipairs(M.flagRows) do
        local s = sides[i]
        if s then
            b.side, b.ours = s[1], s[2]
            local st, who = M.FlagLine(s[1])
            who = st == "carried" and who or nil
            b:SetAttribute("type", "macro")
            b:SetAttribute("macrotext", who and M.Macro(who) or "")
            M.flagBound[i] = who
            b:ClearAllPoints()
            b:SetPoint("TOPLEFT", f, "TOPLEFT", 0, -(i - 1) * (FH + 3))
            b:Show()
        else
            b.side, b.ours = false, false
            M.flagBound[i] = nil
            b:Hide()
        end
    end
    f:SetSize(FW, #sides * (FH + 3) - 3)
    f:SetScale(M.Get("scale") or 1)
    place("flag")
    f:Show()
end

-- ---------- 据点 / 烧塔计时（普通框体，战斗中也能显隐）----------
M.trows = {}
local function layoutTimer(show)
    local f = box("timer", L("据点 / 烧塔", "Bases / towers"))
    M.timerWant = show
    f:SetScale(boxScale("timer"))
    place("timer")
    if not show then f:Hide() end
end
local function trow(i)
    local f = M.boxes.timer
    local r = M.trows[i]
    if r then return r end
    r = {}
    r.bg = tex(f, "BACKGROUND", 0.04, 0.04, 0.05, 0.75)
    r.bg:SetSize(TW, TH)
    r.name = fs(f, "GameFontHighlightSmall")
    r.name:SetPoint("LEFT", r.bg, "LEFT", 3, 0)
    r.name:SetPoint("RIGHT", r.bg, "RIGHT", -(TL + TS + 2), 0)
    r.side = fs(f, "GameFontHighlightSmall")
    r.side:SetPoint("RIGHT", r.bg, "RIGHT", -TL, 0)
    r.side:SetJustifyH("RIGHT")
    r.left = fs(f, "GameFontHighlightSmall")
    r.left:SetPoint("RIGHT", r.bg, "RIGHT", -3, 0)
    r.left:SetJustifyH("RIGHT")
    M.trows[i] = r
    return r
end
local function showRow(r, v)
    for _, k in ipairs({ "bg", "name", "side", "left" }) do if v then r[k]:Show() else r[k]:Hide() end end
end
-- 据点分组标题（普通按钮，战斗中也能点）：左键折叠 / 展开（折起来仍显示争夺中的那几行），右键打开设置
M.ghdr, M.ghy = {}, {}
local drawTimer
local function ghdr(g)
    local h = M.ghdr[g]
    if h then return h end
    local f = M.boxes.timer
    h = CreateFrame("Button", nil, f)
    h:SetSize(TW, GH)
    local bg = tex(h, "BACKGROUND", 0.14, 0.11, 0.02, 0.85)
    bg:SetAllPoints(h)
    local txt = fs(h, "GameFontNormalSmall")
    txt:SetPoint("LEFT", h, "LEFT", 3, 0)
    txt:SetPoint("RIGHT", h, "RIGHT", -3, 0)
    M.ghdr[g], M.ghdrText = h, M.ghdrText or {}
    M.ghdrText[g] = txt
    h:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    h:SetScript("OnClick", function(_, btn)
        if btn == "RightButton" then M.OpenSettings("timer"); return end
        local o = M.Opt()
        o.fold = o.fold or {}
        o.fold[g] = (not o.fold[g]) or nil
        drawTimer()
    end)
    h:SetScript("OnEnter", function(self)
        if not GameTooltip then return end
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:AddLine(L("左键：折叠 / 展开（折起来也显示争夺中的）· 右键：打开设置", "Left: fold / unfold (contested rows stay) · Right: settings"), 0.8, 0.8, 0.8)
        GameTooltip:Show()
    end)
    h:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
    return h
end

function M.Layout()
    local on = M.active or M.preview
    layoutEnemy(on and M.Get("enemy"))
    layoutFlag(on and M.Get("flag") and (M.preview or FLAG_MAPS[M.map or "?"]) or false)
    layoutTimer(on and (M.Get("timer") or M.Get("avStart") or (M.AV ~= nil)) or false)
    M.Draw()
end

-- ---------- 每 0.2 秒（战斗中也跑：只改文字 / 颜色 / 值 / 透明度）----------
local function drawEnemy()
    local f = M.boxes.enemy
    if not (f and f:IsShown()) then return end
    local t = M.Now()
    local tgt, foc = M.previewTarget or M.TargetName(), M.FocusName()
    local mine = M.MyFaction()
    local carrier = (M.flags[mine] and M.flags[mine].st == "carried") and M.flags[mine].who or nil
    local nE, bound = 0, {}
    for i, b in ipairs(M.btns) do
        local name = M.rowName[i]
        if name then
            bound[name] = true
            local e = M.E[name]
            if not e then
                -- 战斗中离开了战场：变灰，脱战重排
                b:SetAlpha(0.35)
                b.name:SetText(name)
                b.name:SetTextColor(0.5, 0.5, 0.5)
                b.info:SetText(L("离开", "left"))
                b.mark:SetText("")
                b.flag:SetAlpha(0)
                b.edge:SetVertexColor(0, 0, 0, 0.9)
            else
                local r, g, bl = M.ClassRGB(e.cls)
                b.name:SetText(name)
                b.name:SetTextColor(r, g, bl)
                local stale = not e.at or (t - e.at) > 15
                b.hp:SetStatusBarColor(r * 0.35, g * 0.35, bl * 0.35, 0.95)
                if e.dead then
                    b.hp:SetValue(0)
                    local ago = e.deadAt and (t - e.deadAt) or 99
                    b.info:SetText(ago < 60 and string.format(L("亡 %d", "dead %d"), ago) or L("亡", "dead"))
                    b.info:SetTextColor(0.6, 0.6, 0.6)
                    b:SetAlpha(0.55)
                elseif e.pct then
                    b.hp:SetMinMaxValues(0, 1)
                    b.hp:SetValue(e.pct)
                    b.info:SetText(stale and "?" or string.format("%d%%", math.floor(e.pct * 100 + 0.5)))
                    if e.pct < 0.3 then b.info:SetTextColor(1, 0.3, 0.25) else b.info:SetTextColor(0.9, 0.9, 0.9) end
                    b:SetAlpha(stale and 0.6 or 1)
                elseif e.raw ~= nil and e.rawMax ~= nil then
                    -- 保密值：不比较、不算百分比，原样交给血条
                    pcall(b.hp.SetMinMaxValues, b.hp, 0, e.rawMax)
                    pcall(b.hp.SetValue, b.hp, e.raw)
                    b.info:SetText(stale and "?" or "")
                    b:SetAlpha(stale and 0.6 or 1)
                else
                    b.hp:SetMinMaxValues(0, 1)
                    b.hp:SetValue(1)
                    b.info:SetText("?")
                    b.info:SetTextColor(0.6, 0.6, 0.6)
                    b:SetAlpha(0.75)
                end
                local m = ""
                if name == tgt then m = "|cffffffff>|r" end
                if name == foc then m = m .. "|cff66ccffF|r" end
                b.mark:SetText(m)
                if M.Get("enemyTgt") and (e.tgt or 0) > 0 then
                    b.info:SetText(string.format("|cffff9944x%d|r ", e.tgt) .. (b.info:GetText() or ""))
                end
                local isC = carrier and name == carrier
                b.flag:SetTexture(FLAG_TEX[mine])
                b.flag:SetAlpha(isC and 1 or 0)
                if isC then b.edge:SetVertexColor(1, 0.82, 0, 1)
                elseif name == tgt then b.edge:SetVertexColor(1, 1, 1, 0.9)
                elseif name == foc then b.edge:SetVertexColor(0.4, 0.8, 1, 0.9)
                else b.edge:SetVertexColor(0, 0, 0, 0.9) end
            end
        end
    end
    for name in pairs(M.E) do if not bound[name] then nE = nE + 1 end end
    local nShown = 0
    for i in pairs(M.rowName) do if M.rowName[i] then nShown = nShown + 1 end end
    f.headText:SetText(string.format(L("敌方 %d 人", "Enemies %d"), (function() local c = 0; for _ in pairs(M.E) do c = c + 1 end; return c end)()))
    if M.foot then
        if nE > 0 then M.foot:SetText(string.format(L("战斗中新来 %d 人：脱战后加入名单", "%d new enemies: added after combat"), nE))
        elseif nShown == 0 then M.foot:SetText(L("等计分板……（按 H 或开局后自动读）", "Waiting for the scoreboard..."))
        else M.foot:SetText("") end
    end
    M.queued = nE
end
local function drawFlag()
    local f = M.boxes.flag
    if not (f and f:IsShown()) then return end
    local t = M.Now()
    local mismatch = false
    for i, b in ipairs(M.flagRows) do
        if b.side then
            local st, who, at = M.FlagLine(b.side)
            b.icon:SetTexture(FLAG_TEX[b.side] or FLAG_TEX.Neutral)
            local label = b.ours and L("我方旗", "Our flag") or (b.side == "Neutral" and L("旗子", "Flag") or L("敌方旗", "Enemy flag"))
            if st == "carried" and who then
                -- 12-16 持旗人名字按他的阵营上色（联盟蓝 / 部落红）：我方旗在敌人手上 = 对面阵营；敌方旗在队友手上 = 我方阵营；中立旗看他在不在敌方名单
                local mine = M.MyFaction()
                local cf = (b.ours or M.E[who]) and ns.PvPBGText.Other(mine) or mine
                b.txt:SetText(string.format(L("%s：在 %s%s|r 手上", "%s: %s%s|r"), label, M.FHex(cf), who))
                b.tm:SetText(mmss(t - (at or t)))
                b.edge:SetVertexColor(1, 0.82, 0, b.ours and 1 or 0.5)
                b.txt:SetTextColor(0.85, 0.85, 0.85)
            elseif st == "dropped" then
                b.txt:SetText(string.format(L("%s：掉在地上", "%s: dropped"), label))
                b.tm:SetText(mmss(t - (at or t)))
                b.edge:SetVertexColor(1, 0.82, 0, 0.3)
                b.txt:SetTextColor(1, 0.85, 0.3)
            else
                b.txt:SetText(string.format(L("%s：在基地", "%s: at base"), label))
                b.tm:SetText("")
                b.edge:SetVertexColor(1, 0.82, 0, 0)
                b.txt:SetTextColor(0.75, 0.75, 0.75)
            end
            local cur = (st == "carried") and who or nil
            local stale = cur ~= M.flagBound[i]
            if stale then mismatch = true end
            if stale and cur then b.blk:Show(); b.tm:SetText(b.tm:GetText() .. L(" 脱战可点", " (after combat)")) else b.blk:Hide() end
        end
    end
    if mismatch and not combat() then M.Apply() end
end
-- 倒计时文字：快完成不改颜色（免得和部落红混）：剩 ≤30 秒前面加「!」，≤10 秒「!!」+ 闪烁
local function timeText(r, left, t)
    if left <= 0 then r.left:SetText(L("完成", "done")); r.left:SetAlpha(0.6)
    elseif left <= 10 then
        r.left:SetText("!!" .. mmss(left))
        r.left:SetAlpha(0.35 + 0.65 * math.abs(math.sin(t * 4)))
    elseif left <= 30 then r.left:SetText("!" .. mmss(left))
    else r.left:SetText(mmss(left)) end
end
local function paint(r, cr, cg, cb, a)
    r.name:SetTextColor(cr, cg, cb); r.side:SetTextColor(cr, cg, cb); r.left:SetTextColor(cr, cg, cb)
    r.name:SetAlpha(a or 1); r.side:SetAlpha(a or 1); r.left:SetAlpha(a or 1)
end
-- 一行据点（12-16 据点全状态）：控制 = 阵营色；在点 = 在点那方的阵营色 + 倒计时（没倒计时 = 「争夺中」）；摧毁 / 中立 = 灰；开局推测 = 半透明 +「?」
local DEAD = { 0.45, 0.45, 0.45 }
local function drawBase(r, b, tm, t)
    r.name:SetText(b.name)
    local st = b.st
    local guess = b.src == "guess"
    if st == "A" or st == "H" then
        local f = st == "A" and "Alliance" or "Horde"
        local cr, cg, cb = M.FRGB(f)
        paint(r, cr, cg, cb, guess and 0.55 or 1)
        r.side:SetText(M.FName(f) .. (guess and "?" or ""))
        r.left:SetText("")
    elseif st == "Acap" or st == "Hcap" then
        local f = st == "Acap" and "Alliance" or "Horde"
        local cr, cg, cb = M.FRGB(f)
        paint(r, cr, cg, cb)
        r.side:SetText(string.format(L("%s在点", "%s cap"), M.FName(f)))
        if tm then timeText(r, tm.endAt - t, t) else r.left:SetText(L("争夺中", "contested")) end
    elseif st == "dead" then
        paint(r, DEAD[1], DEAD[2], DEAD[3])
        r.side:SetText(L("已摧毁", "destroyed"))
        r.left:SetText("")
    else
        local cr, cg, cb = M.FRGB(nil)
        paint(r, cr, cg, cb, guess and 0.55 or 0.8)
        r.side:SetText((b.grp == "mine" and L("怪物", "mobs") or L("中立", "neutral")) .. (guess and "?" or ""))
        r.left:SetText("")
    end
end
-- 没对上据点表的倒计时（老样子一行）
local function drawLoose(r, tm, t)
    local cr, cg, cb = M.FRGB(tm.by)
    r.name:SetText(tm.place)
    paint(r, cr, cg, cb)
    r.side:SetText(M.FName(tm.by))
    timeText(r, tm.endAt - t, t)
end
local function groupTitle(g, cnt, folded)
    local n = M.GNAME[g]
    local parts = {}
    if cnt.A > 0 then parts[#parts + 1] = M.FHex("Alliance") .. string.format(L("联%d", "A%d"), cnt.A) .. "|r" end
    if cnt.H > 0 then parts[#parts + 1] = M.FHex("Horde") .. string.format(L("部%d", "H%d"), cnt.H) .. "|r" end
    if cnt.cap > 0 then parts[#parts + 1] = "|cffffd100" .. string.format(L("争夺%d", "cap %d"), cnt.cap) .. "|r" end
    if cnt.dead > 0 then parts[#parts + 1] = "|cff8c8c8c" .. string.format(L("毁%d", "lost %d"), cnt.dead) .. "|r" end
    return (folded and "+ " or "- ") .. L(n and n[1] or g, n and n[2] or g) .. "  " .. table.concat(parts, " ")
end
drawTimer = function()
    local f = M.boxes.timer
    if not f or not M.timerWant then return end
    local list, t = M.TimerList()
    local y, i = 0, 0
    local function line()
        i = i + 1
        local r = trow(i)
        showRow(r, true)
        if r.y ~= y then r.y = y; r.bg:ClearAllPoints(); r.bg:SetPoint("TOPLEFT", f, "TOPLEFT", 0, -y) end
        y = y + TH + 1
        return r
    end
    local lines = {}
    local st = M.StartLine()
    if st then lines[1] = st end
    if M.AV and M.AV.Lines then for _, ln in ipairs(M.AV.Lines()) do lines[#lines + 1] = ln end end
    for _, ln in ipairs(lines) do
        local r = line()
        r.name:SetText(ln[1] or "")
        r.name:SetTextColor(ln[3] or 1, ln[4] or 0.82, ln[5] or 0)
        r.name:SetAlpha(1); r.side:SetAlpha(1)
        r.side:SetText("")
        r.left:SetText(ln[2] or "")
        r.left:SetTextColor(ln[3] or 0.9, ln[4] or 0.9, ln[5] or 0.9)
        r.left:SetAlpha(1)
    end
    -- 12-16 据点全状态：墓地 / 联盟塔 / 部落塔 / 矿洞（阿拉希 = 据点）分组
    local used, shownT = {}, {}
    local groups = M.BaseGroups and M.BaseGroups()
    if groups then
        local fold = M.Opt().fold or {}
        for _, G in ipairs(groups) do
            local h = ghdr(G.grp)
            used[G.grp] = true
            if M.ghy[G.grp] ~= y then M.ghy[G.grp] = y; h:ClearAllPoints(); h:SetPoint("TOPLEFT", f, "TOPLEFT", 0, -y) end
            h:Show()
            M.ghdrText[G.grp]:SetText(groupTitle(G.grp, G.cnt, fold[G.grp]))
            y = y + GH + 1
            for _, b in ipairs(G.rows) do
                local tm = M.BaseTimer(b)
                if tm then shownT[tm] = true end
                if not fold[G.grp] or b.st == "Acap" or b.st == "Hcap" then drawBase(line(), b, tm, t) end
            end
        end
    end
    for g, h in pairs(M.ghdr) do if not used[g] then h:Hide(); M.ghy[g] = nil end end
    for _, tm in ipairs(list) do if not shownT[tm] then drawLoose(line(), tm, t) end end
    for j = i + 1, #M.trows do showRow(M.trows[j], false) end
    if y == 0 then f:Hide()
    else
        f:SetSize(TW, y - 1)
        f:Show()
    end
end
M.DrawTimer = function() return drawTimer() end
function M.Draw()
    drawEnemy()
    drawFlag()
    drawTimer()
    if M.pending and not combat() then M.Apply() end
end
