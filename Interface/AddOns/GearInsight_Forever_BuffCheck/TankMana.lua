-- 12-19 坦克副本团队蓝量监控（用户「做个功能如果是T在副本可以看到团队有蓝职业总的现在有蓝百分比」）：
--   · 挂载在按需子插件 GearInsight_Forever_BuffCheck 里（进队自动加载，登录内存 0 增量）
--   · 仅当玩家是坦克（职责=TANK / 主坦 / 防御姿态 / 正义之怒 / 熊形态 / 防护专精）且在 5/10/40 人副本中自动显示
--   · 统计全部在线存活有蓝职业总蓝量百分比（sum(cur)/sum(max)）、治疗总蓝量%、正在喝水人数与阵亡人数；悬停按蓝量从低到高列出全员
--   · 12.0 保密值安全：UnitPower/UnitPowerMax 为保密值时不比较不算术不报错；战斗中保留上次读数并在脱战瞬间立刻刷新
--   · 纯展示框体，零安全按钮、零 OnUpdate、零自动发言
local _, ns = ...; ns = _G.GearInsightForever or ns
if not ns or ns.TankMana then return end

local TM = {}
ns.TankMana = TM

local function L(zh, en) return ns.L and ns.L(zh, en) or zh end
local function secret(v) return v ~= nil and ((ns.Secret and ns.Secret(v)) or (issecretvalue and issecretvalue(v))) or false end
local function clean(v) if v == nil or secret(v) then return nil end; return v end
local function num(v) v = clean(v); return type(v) == "number" and v or nil end
local function ask(f, ...)
    if type(f) ~= "function" then return nil end
    local ok, v = pcall(f, ...)
    if not ok then return nil end
    return clean(v)
end
local function ask2(f, ...)
    if type(f) ~= "function" then return nil, nil end
    local ok, a, b = pcall(f, ...)
    if not ok then return nil, nil end
    return clean(a), clean(b)
end
local function inCombat() return ask(InCombatLockdown) and true or false end

local WHITE = "Interface\\Buttons\\WHITE8X8"
local NO_MANA = { WARRIOR = true, ROGUE = true, DEATHKNIGHT = true }
local SECRET_CLS_PRI = { PRIEST = 2, SHAMAN = 3, PALADIN = 3, DRUID = 3, MAGE = 4, WARLOCK = 5, HUNTER = 6 }
local MAX_SECRET_BARS = 8
local SECRET_ROW_H = 16
local SECRET_ROW_GAP = 1
local CLASS_RGB = {
    WARRIOR = { 0.78, 0.61, 0.43 }, PALADIN = { 0.96, 0.55, 0.73 }, HUNTER = { 0.67, 0.83, 0.45 },
    ROGUE = { 1, 0.96, 0.41 }, PRIEST = { 1, 1, 1 }, SHAMAN = { 0, 0.44, 0.87 },
    MAGE = { 0.25, 0.78, 0.92 }, WARLOCK = { 0.53, 0.53, 0.93 }, DRUID = { 1, 0.49, 0.04 },
    DEATHKNIGHT = { 0.77, 0.12, 0.23 },
}
local function clsRGB(cls)
    local c = cls and RAID_CLASS_COLORS and RAID_CLASS_COLORS[cls]
    if type(c) == "table" and c.r then return c.r, c.g, c.b end
    c = CLASS_RGB[cls or ""] or { 0.82, 0.85, 0.90 }
    return c[1], c[2], c[3]
end
local function pctRGB(pct)
    if pct >= 70 then return 0.28, 0.95, 0.50 end
    if pct >= 40 then return 1.00, 0.82, 0.24 end
    return 1.00, 0.30, 0.25
end

-- ---------- 设置（ns.db.tankMana：off / allRole / lock / pos）----------
function TM.DB()
    if type(ns.db) ~= "table" then return {} end
    if type(ns.db.tankMana) ~= "table" then ns.db.tankMana = {} end
    return ns.db.tankMana
end
function TM.On() return ns.db ~= nil and TM.DB().off ~= true end

-- ---------- 坦克与副本判定 ----------
local function hasPlayerBuff(ids, keys)
    if C_UnitAuras and C_UnitAuras.GetBuffDataByIndex then
        for i = 1, 40 do
            local ok, a = pcall(C_UnitAuras.GetBuffDataByIndex, "player", i)
            if not ok or type(a) ~= "table" then break end
            local sid = num(a.spellId)
            if sid and ids[sid] then return true end
            local nm = clean(a.name)
            if type(nm) == "string" and keys then
                local low = nm:lower()
                for _, k in ipairs(keys) do if low:find(k, 1, true) then return true end end
            end
        end
    elseif UnitBuff then
        for i = 1, 40 do
            local ok, nm, _, _, _, _, _, _, _, _, sid = pcall(UnitBuff, "player", i)
            if not ok or nm == nil then break end
            sid = num(sid)
            if sid and ids[sid] then return true end
            nm = clean(nm)
            if type(nm) == "string" and keys then
                local low = nm:lower()
                for _, k in ipairs(keys) do if low:find(k, 1, true) then return true end end
            end
        end
    end
    return false
end

function TM.IsTank()
    local role = ask(UnitGroupRolesAssigned, "player")
    if role == "TANK" then return true end
    if ask(GetPartyAssignment, "MAINTANK", "player") then return true end
    if role == "HEALER" or role == "DAMAGER" then return false end
    -- 未分配职责时按经典 60 坦克姿态 / 光环 / 天赋专精兜底
    local _, cls = ask2(UnitClass, "player")
    if cls == "WARRIOR" then
        if ask(GetShapeshiftForm) == 2 then return true end
        if hasPlayerBuff({ [71] = true }, { "防御姿态", "防禦姿態", "defensive stance" }) then return true end
    elseif cls == "PALADIN" then
        if hasPlayerBuff({ [25780] = true }, { "正义之怒", "正義之怒", "righteous fury" }) then return true end
    elseif cls == "DRUID" then
        if ask(GetShapeshiftForm) == 1 then return true end
        if hasPlayerBuff({ [5487] = true, [9634] = true }, { "熊形态", "熊形態", "bear form" }) then return true end
    end
    if ns.GetSpec then
        local sp = ask(ns.GetSpec)
        if type(sp) == "string" then
            local low = sp:lower()
            if low:find("prot") or low:find("tank") or low:find("bear") or low:find("防护") or low:find("防御") or low:find("防骑") or low:find("熊") then
                return true
            end
        end
    end
    return false
end

function TM.InDungeonOrRaid()
    if type(IsInInstance) ~= "function" then return false end
    local ok, inInst, kind = pcall(IsInInstance)
    if not ok or secret(inInst) or not inInst then return false end
    kind = clean(kind)
    return kind == "party" or kind == "raid"
end

function TM.ShouldShow()
    if TM.manual == true then return true end
    if TM.manual == false then return false end
    if not TM.On() then return false end
    if not ask(IsInGroup) then return false end
    if not TM.InDungeonOrRaid() then return false end
    if TM.DB().allRole == true then return true end
    return TM.IsTank()
end

-- ---------- 喝水检测与全队有蓝职业扫描 ----------
local DRINK_KEYS = { "喝水", "饮水", "飲水", "drink", "refreshment", "进食饮水", "恢復法力" }
local function isDrinking(u)
    if C_UnitAuras and C_UnitAuras.GetBuffDataByIndex then
        for i = 1, 32 do
            local ok, a = pcall(C_UnitAuras.GetBuffDataByIndex, u, i)
            if not ok or type(a) ~= "table" then break end
            local nm = clean(a.name)
            if type(nm) == "string" then
                local low = nm:lower()
                for _, k in ipairs(DRINK_KEYS) do if low:find(k, 1, true) then return true end end
            end
            local ico = clean(a.icon)
            if type(ico) == "string" and ico:lower():find("inv_drink", 1, true) then return true end
        end
    elseif UnitBuff then
        for i = 1, 32 do
            local ok, nm, ico = pcall(UnitBuff, u, i)
            if not ok or nm == nil then break end
            nm = clean(nm)
            if type(nm) == "string" then
                local low = nm:lower()
                for _, k in ipairs(DRINK_KEYS) do if low:find(k, 1, true) then return true end end
            end
            ico = clean(ico)
            if type(ico) == "string" and ico:lower():find("inv_drink", 1, true) then return true end
        end
    end
    return false
end

local function groupUnits()
    local out = {}
    local n = num(ask(GetNumGroupMembers)) or 0
    if ask(IsInRaid) and n > 0 then
        for i = 1, math.min(n, 40) do out[#out + 1] = "raid" .. i end
    elseif n > 0 then
        out[1] = "player"
        for i = 1, math.min(n - 1, 4) do out[#out + 1] = "party" .. i end
    else
        out[1] = "player"
    end
    return out
end

function TM.Scan()
    local units = groupUnits()
    local totCur, totMax, manaCount = 0, 0, 0
    local healCur, healMax, healCount = 0, 0, 0
    local drinkCount, deadCount, secretCount, healSecretCount = 0, 0, 0, 0
    local members, secretUnits = {}, {}
    for _, u in ipairs(units) do
        if ask(UnitExists, u) and ask(UnitIsConnected, u) ~= false then
            local _, cls = ask2(UnitClass, u)
            if cls and not NO_MANA[cls] then
                local dead = ask(UnitIsDeadOrGhost, u) and true or false
                local role = ask(UnitGroupRolesAssigned, u)
                local nm = ask(UnitName, u) or u
                if dead then
                    deadCount = deadCount + 1
                    members[#members + 1] = { name = nm, cls = cls, role = role, pct = -1, dead = true }
                else
                    local ok1, rawCur = pcall(UnitPower, u, 0)
                    local ok2, rawMax = pcall(UnitPowerMax, u, 0)
                    local cur = (ok1 and num(rawCur)) or nil
                    local mx = (ok2 and num(rawMax)) or nil
                    if cur and mx and mx > 0 then
                        local pct = math.max(0, math.min(100, math.floor(cur * 100 / mx + 0.5)))
                        local drk = isDrinking(u)
                        totCur = totCur + cur
                        totMax = totMax + mx
                        manaCount = manaCount + 1
                        if role == "HEALER" then
                            healCur = healCur + cur
                            healMax = healMax + mx
                            healCount = healCount + 1
                        end
                        if drk then drinkCount = drinkCount + 1 end
                        members[#members + 1] = { name = nm, cls = cls, role = role, pct = pct, cur = cur, mx = mx, drinking = drk }
                    elseif (ok1 and secret(rawCur)) or (ok2 and secret(rawMax)) then
                        -- 12.0 保密值：先试 UnitPowerPercent 能否拿明文，若也保密则交给 12.0 原生 StatusBar 实时直显
                        local pp
                        if UnitPowerPercent then
                            local okp, v = pcall(UnitPowerPercent, u, 0)
                            if okp and num(v) then pp = (v <= 1) and math.floor(v * 100 + 0.5) or math.floor(v + 0.5) end
                        end
                        local drk = isDrinking(u)
                        if drk then drinkCount = drinkCount + 1 end
                        if pp then
                            pp = math.max(0, math.min(100, pp))
                            totCur = totCur + pp
                            totMax = totMax + 100
                            manaCount = manaCount + 1
                            if role == "HEALER" then
                                healCur = healCur + pp
                                healMax = healMax + 100
                                healCount = healCount + 1
                            end
                            members[#members + 1] = { name = nm, cls = cls, role = role, pct = pp, drinking = drk }
                        else
                            secretCount = secretCount + 1
                            if role == "HEALER" then healSecretCount = healSecretCount + 1 end
                            secretUnits[#secretUnits + 1] = { unit = u, name = nm, cls = cls, role = role, drinking = drk }
                        end
                    end
                end
            end
        end
    end
    table.sort(members, function(a, b)
        if a.dead ~= b.dead then return not a.dead end
        if a.pct ~= b.pct then return a.pct < b.pct end
        return (a.name or "") < (b.name or "")
    end)
    table.sort(secretUnits, function(a, b)
        local pa = (a.role == "HEALER") and 1 or (SECRET_CLS_PRI[a.cls or ""] or 7)
        local pb = (b.role == "HEALER") and 1 or (SECRET_CLS_PRI[b.cls or ""] or 7)
        if pa ~= pb then return pa < pb end
        return (a.name or "") < (b.name or "")
    end)
    local res = {
        manaCount = manaCount,
        totCur = totCur,
        totMax = totMax,
        totalPct = totMax > 0 and math.max(0, math.min(100, math.floor(totCur * 100 / totMax + 0.5))) or nil,
        healCount = healCount,
        healPct = healMax > 0 and math.max(0, math.min(100, math.floor(healCur * 100 / healMax + 0.5))) or nil,
        drinkCount = drinkCount,
        deadCount = deadCount,
        secretCount = secretCount,
        healSecretCount = healSecretCount,
        secretUnits = secretUnits,
        members = members,
    }
    if res.totalPct == nil and secretCount > 0 and inCombat() and TM.last and TM.last.totalPct ~= nil then
        res.totalPct = TM.last.totalPct
        res.healPct = TM.last.healPct
        res.manaCount = TM.last.manaCount
        res.healCount = TM.last.healCount
        res.stale = true
    elseif res.totalPct ~= nil then
        TM.last = res
    end
    TM.state = res
    return res
end

-- ---------- 悬浮小窗 UI（纯普通框体，战斗中安全刷新与显隐）----------
local W, H = 190, 42
local function fs(parent, tmpl)
    local s = parent:CreateFontString(nil, "OVERLAY", tmpl or "GameFontHighlightSmall")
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

local function place(f)
    local p = TM.DB().pos
    f:ClearAllPoints()
    if type(p) == "table" and p.x and p.y then
        f:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", p.x, p.y)
    else
        f:SetPoint("TOP", UIParent, "TOP", 0, -180)
    end
end

local function ensureWin()
    if TM.win then return TM.win end
    local f = CreateFrame("Frame", "GIFvTankMana", UIParent)
    f:SetSize(W, H)
    f:SetFrameStrata("MEDIUM")
    f:SetMovable(true)
    f:SetClampedToScreen(true)
    f:EnableMouse(true)
    f:RegisterForDrag("LeftButton")
    place(f)

    -- 外框 + 深炭底板
    local bdr = tex(f, "BACKGROUND", 0.30, 0.36, 0.46, 0.72)
    bdr:SetAllPoints(f)
    local bg = f:CreateTexture(nil, "BACKGROUND", nil, 1)
    bg:SetTexture(WHITE)
    bg:SetPoint("TOPLEFT", f, "TOPLEFT", 1, -1)
    bg:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -1, 1)
    bg:SetVertexColor(0.04, 0.05, 0.08, 0.92)

    -- 蓝量横向进度条
    local bar = CreateFrame("StatusBar", nil, f)
    bar:SetPoint("TOPLEFT", f, "TOPLEFT", 4, -1)
    bar:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -1, 1)
    bar:SetStatusBarTexture(WHITE)
    bar:SetMinMaxValues(0, 100)
    bar:SetValue(0)
    bar:SetStatusBarColor(0.18, 0.56, 0.96, 0.28)
    if bar.EnableMouse then bar:EnableMouse(false) end

    -- 左侧 3px 状态竖条色标
    local acc = tex(f, "ARTWORK", 0.28, 0.95, 0.50, 0.95)
    acc:SetPoint("TOPLEFT", f, "TOPLEFT", 1, -1)
    acc:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", 1, 1)
    acc:SetWidth(3)

    -- 上行：标题（人数） + 总蓝量百分比
    local lbl = fs(bar, "GameFontNormalSmall")
    lbl:SetPoint("TOPLEFT", f, "TOPLEFT", 9, -6)
    lbl:SetPoint("TOPRIGHT", f, "TOPRIGHT", -56, -6)
    lbl:SetJustifyH("LEFT")

    local pct = fs(bar, "GameFontNormalLarge")
    pct:SetPoint("TOPRIGHT", f, "TOPRIGHT", -8, -4)
    pct:SetJustifyH("RIGHT")

    -- 下行：治疗蓝量 / 最低蓝量 + 喝水 / 阵亡提示
    local subL = fs(bar, "GameFontHighlightSmall")
    subL:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", 9, 6)
    subL:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -68, 6)
    subL:SetJustifyH("LEFT")

    local subR = fs(bar, "GameFontHighlightSmall")
    subR:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -8, 6)
    subR:SetJustifyH("RIGHT")

    f.bar, f.acc, f.lbl, f.pct, f.subL, f.subR = bar, acc, lbl, pct, subL, subR
    f.srows = {}

    f:SetScript("OnDragStart", function(self)
        if TM.DB().lock then return end
        self:StartMoving()
    end)
    f:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        local x, y = self.GetLeft and self:GetLeft(), self.GetTop and self:GetTop()
        if x and y then
            TM.DB().pos = { x = math.floor(x + 0.5), y = math.floor(y + 0.5) }
        end
    end)
    f:SetScript("OnMouseUp", function(_, btn)
        if btn ~= "RightButton" then return end
        if IsShiftKeyDown and IsShiftKeyDown() then
            local d = TM.DB()
            d.lock = (not d.lock) or nil
            if ns.Print then ns.Print(d.lock and L("团队蓝量条：已锁定位置", "Team Mana Bar: locked") or L("团队蓝量条：已解锁拖动", "Team Mana Bar: unlocked")) end
            return
        end
        if ns.JumpToSetting then pcall(ns.JumpToSetting, "buffcheck.tankMana") end
    end)
    f:SetScript("OnEnter", function(self)
        if not GameTooltip then return end
        local st = TM.state or TM.Scan()
        GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
        GameTooltip:AddLine(L("团队有蓝职业蓝量监控", "Team Mana Monitor"), 0.40, 0.82, 1)
        if st.totalPct ~= nil then
            local r, g, b = pctRGB(st.totalPct)
            local tail = st.stale and L("（战斗中保密，显示战前读数）", " (secret in combat, pre-combat value)") or ""
            GameTooltip:AddLine(string.format(L("总蓝量：%d%%（%d 名有蓝队友）%s", "Total mana: %d%% (%d mana players)%s"), st.totalPct, st.manaCount, tail), r, g, b)
            if st.healPct ~= nil then
                local hr, hg, hb = pctRGB(st.healPct)
                GameTooltip:AddLine(string.format(L("治疗蓝量：%d%%（%d 名治疗）", "Healer mana: %d%% (%d healers)"), st.healPct, st.healCount), hr, hg, hb)
            end
            if st.drinkCount > 0 then
                GameTooltip:AddLine(string.format(L("正在喝水：%d 人", "Drinking: %d"), st.drinkCount), 0.35, 0.90, 1)
            end
            if st.deadCount > 0 then
                GameTooltip:AddLine(string.format(L("有蓝队友阵亡：%d 人", "Dead mana players: %d"), st.deadCount), 1, 0.42, 0.42)
            end
            if st.members and #st.members > 0 then
                GameTooltip:AddLine(" ", 1, 1, 1)
                for i = 1, math.min(12, #st.members) do
                    local m = st.members[i]
                    local cr, cg, cb = clsRGB(m.cls)
                    local tag = m.role == "HEALER" and L("[治] ", "[H] ") or ""
                    local right
                    if m.dead then
                        right = L("阵亡", "Dead")
                    else
                        right = string.format("%d%%", m.pct) .. (m.drinking and L(" 喝水", " Drink") or "")
                    end
                    local rr, rg, rb = m.dead and 0.6 or select(1, pctRGB(m.pct)), m.dead and 0.6 or select(2, pctRGB(m.pct)), m.dead and 0.6 or select(3, pctRGB(m.pct))
                    if GameTooltip.AddDoubleLine then
                        GameTooltip:AddDoubleLine(tag .. (m.name or ""), right, cr, cg, cb, rr, rg, rb)
                    else
                        GameTooltip:AddLine(tag .. (m.name or "") .. "  " .. right, cr, cg, cb)
                    end
                end
            end
        elseif st.secretCount and st.secretCount > 0 then
            GameTooltip:AddLine(string.format(L("12.0 副本实时蓝条模式（%d 名有蓝队友）", "12.0 Live Mana Bars (%d mana players)"), st.secretCount), 0.40, 0.85, 1)
            GameTooltip:AddLine(L("12.0 引擎副本内法力为保密值，无法求和统计总%，已改用原生进度条实时直显每位治疗 / 法系蓝量。", "In 12.0 instances mana is a secret value and cannot be summed; showing live per-unit mana bars instead."), 0.78, 0.82, 0.88, true)
            if st.drinkCount > 0 then
                GameTooltip:AddLine(string.format(L("正在喝水：%d 人", "Drinking: %d"), st.drinkCount), 0.35, 0.90, 1)
            end
            if st.deadCount > 0 then
                GameTooltip:AddLine(string.format(L("有蓝队友阵亡：%d 人", "Dead mana players: %d"), st.deadCount), 1, 0.42, 0.42)
            end
        else
            GameTooltip:AddLine(L("当前队伍中暂无可读取的有蓝职业", "No readable mana players in group"), 0.72, 0.75, 0.80)
        end
        GameTooltip:AddLine(" ", 1, 1, 1)
        GameTooltip:AddLine(L("左键拖动 · Shift+右键锁定 · 右键设置 · /gi mana 显隐", "Drag to move · Shift+Right: lock · Right: settings · /gi mana"), 0.62, 0.65, 0.70)
        GameTooltip:Show()
    end)
    f:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
    f:Hide()
    TM.win = f
    return f
end

local function getSecretRow(f, i)
    local r = f.srows[i]
    if r then return r end
    local sb = CreateFrame("StatusBar", nil, f)
    sb:SetHeight(SECRET_ROW_H)
    sb:SetStatusBarTexture(WHITE)
    sb:SetMinMaxValues(0, 1)
    sb:SetValue(0)
    if sb.EnableMouse then sb:EnableMouse(false) end
    local trk = sb:CreateTexture(nil, "BACKGROUND")
    trk:SetTexture(WHITE)
    trk:SetAllPoints(sb)
    trk:SetVertexColor(0.08, 0.10, 0.15, 0.88)
    local nm = fs(sb, "GameFontHighlightSmall")
    nm:SetPoint("LEFT", sb, "LEFT", 4, 0)
    nm:SetPoint("RIGHT", sb, "RIGHT", -42, 0)
    nm:SetJustifyH("LEFT")
    local pv = fs(sb, "GameFontHighlightSmall")
    pv:SetPoint("RIGHT", sb, "RIGHT", -3, 0)
    pv:SetJustifyH("RIGHT")
    sb:Hide()
    r = { bar = sb, nm = nm, pct = pv }
    f.srows[i] = r
    return r
end

local function hideSecretRows(f)
    for _, r in ipairs(f.srows or {}) do r.bar:Hide() end
end

local function feedSecretBar(r, su)
    local u = su.unit
    local cr, cg, cb = clsRGB(su.cls)
    local tag = su.role == "HEALER" and L("[治]", "[H]") or ""
    local drk = su.drinking and L("·水", " D") or ""
    r.nm:SetText(tag .. (su.name or "") .. drk)
    r.nm:SetTextColor(cr, cg, cb)
    r.bar:SetStatusBarColor(cr * 0.65 + 0.08, cg * 0.65 + 0.16, cb * 0.65 + 0.28, 0.68)

    local okM, rawMax = pcall(UnitPowerMax, u, 0)
    local okC, rawCur = pcall(UnitPower, u, 0)
    local fed = false
    if okM and okC and rawMax ~= nil and rawCur ~= nil then
        local m1 = pcall(r.bar.SetMinMaxValues, r.bar, 0, rawMax)
        local m2 = m1 and pcall(r.bar.SetValue, r.bar, rawCur)
        fed = m2 and true or false
    end
    if not fed then
        r.bar:SetMinMaxValues(0, 1)
        r.bar:SetValue(0)
    end

    local okP = false
    if UnitPowerPercent then
        if CurveConstants and CurveConstants.ScaleTo100 then
            local ok1, v1 = pcall(UnitPowerPercent, u, 0, false, CurveConstants.ScaleTo100)
            if ok1 and v1 ~= nil then okP = pcall(r.pct.SetFormattedText, r.pct, "%d%%", v1) end
            if not okP then
                local ok2, v2 = pcall(UnitPowerPercent, u, 0, true, CurveConstants.ScaleTo100)
                if ok2 and v2 ~= nil then okP = pcall(r.pct.SetFormattedText, r.pct, "%d%%", v2) end
            end
        end
        if not okP then
            local ok3, v3 = pcall(UnitPowerPercent, u, 0)
            if ok3 and v3 ~= nil then okP = pcall(r.pct.SetFormattedText, r.pct, "%.0f%%", v3) end
        end
    end
    if not okP then
        r.pct:SetText(su.drinking and L("喝水", "Drk") or "")
    end
    r.pct:SetTextColor(0.92, 0.96, 1)
end

function TM.Update()
    if not TM.ShouldShow() then
        if TM.win then TM.win:Hide() end
        return
    end
    local f = ensureWin()
    local st = TM.Scan()
    if st.totalPct == nil then
        local sus = st.secretUnits or {}
        if st.secretCount > 0 and #sus > 0 then
            -- 12.0 实时蓝条模式：副本中 UnitPower 为保密值，直接用原生 StatusBar + UnitPowerPercent 实时显示每位治疗 / 法系蓝量
            local showN = math.min(MAX_SECRET_BARS, #sus)
            local extra = #sus - showN
            local hdr = st.healSecretCount > 0
                and string.format(L("团队蓝量 · %d人%s", "Team Mana · %d%s"), #sus, extra > 0 and ("+" .. extra) or "")
                or string.format(L("团队蓝量 · %d人", "Team Mana · %d"), #sus)
            f.lbl:SetText(hdr)
            f.lbl:SetTextColor(0.45, 0.86, 1)
            local statusTxt, sr, sg, sb = L("实时", "Live"), 0.35, 0.95, 0.55
            if inCombat() then statusTxt, sr, sg, sb = L("战斗中", "Combat"), 1, 0.82, 0.24
            elseif st.drinkCount > 0 then statusTxt, sr, sg, sb = string.format(L("喝水%d", "Drk%d"), st.drinkCount), 0.40, 0.92, 1
            elseif st.deadCount > 0 then statusTxt, sr, sg, sb = string.format(L("%d亡", "%dD"), st.deadCount), 1, 0.42, 0.42 end
            f.pct:SetText(statusTxt)
            f.pct:SetTextColor(sr, sg, sb)
            f.pct:SetAlpha(1)
            f.bar:SetValue(0)
            f.acc:SetVertexColor(0.24, 0.72, 1, 0.95)
            f.subL:SetText("")
            f.subR:SetText("")
            local y = -23
            for i = 1, showN do
                local r = getSecretRow(f, i)
                r.bar:ClearAllPoints()
                r.bar:SetPoint("TOPLEFT", f, "TOPLEFT", 6, y)
                r.bar:SetPoint("TOPRIGHT", f, "TOPRIGHT", -5, y)
                feedSecretBar(r, sus[i])
                r.bar:Show()
                y = y - (SECRET_ROW_H + SECRET_ROW_GAP)
            end
            for i = showN + 1, #(f.srows or {}) do f.srows[i].bar:Hide() end
            f:SetHeight(math.max(H, -y + 4))
            f:Show()
            return
        end
        hideSecretRows(f)
        f:SetHeight(H)
        f.lbl:SetText(L("团队蓝量", "Team Mana"))
        f.pct:SetText("--")
        f.pct:SetTextColor(0.65, 0.68, 0.72)
        f.bar:SetValue(0)
        f.acc:SetVertexColor(0.45, 0.48, 0.55, 0.8)
        f.subL:SetText(st.secretCount > 0 and L("蓝量保密", "Mana secret") or L("队内暂无有蓝职业", "No mana players"))
        f.subL:SetTextColor(0.68, 0.72, 0.78)
        f.subR:SetText("")
        f:Show()
        return
    end

    hideSecretRows(f)
    f:SetHeight(H)

    local r, g, b = pctRGB(st.totalPct)
    f.lbl:SetText(string.format(L("团队蓝量 · %d人", "Team Mana · %d"), st.manaCount))
    f.lbl:SetTextColor(0.85, 0.90, 0.98)
    f.pct:SetText(string.format("%d%%", st.totalPct))
    f.pct:SetTextColor(r, g, b)
    f.pct:SetAlpha(st.stale and 0.60 or 1)
    f.bar:SetValue(st.totalPct)
    f.bar:SetStatusBarColor(0.16, 0.52, 0.95, st.stale and 0.16 or 0.30)
    f.acc:SetVertexColor(r, g, b, st.stale and 0.45 or 0.95)

    -- 下行左侧：优先显示治疗蓝量；无治疗职责标记时显示最低蓝队友
    if st.healPct ~= nil then
        local hr, hg, hb = pctRGB(st.healPct)
        f.subL:SetText(string.format(L("治疗 %d%%", "Heal %d%%"), st.healPct))
        f.subL:SetTextColor(hr, hg, hb)
    elseif st.members and st.members[1] and not st.members[1].dead then
        local lowM = st.members[1]
        local lr, lg, lb = pctRGB(lowM.pct)
        f.subL:SetText(string.format(L("最低 %s %d%%", "Low %s %d%%"), lowM.name, lowM.pct))
        f.subL:SetTextColor(lr, lg, lb)
    else
        f.subL:SetText("")
    end

    -- 下行右侧：战斗保密 / 喝水 / 阵亡 / 可开怪状态
    if st.stale then
        f.subR:SetText(L("战斗中", "Combat"))
        f.subR:SetTextColor(0.75, 0.78, 0.85)
    elseif st.drinkCount > 0 and st.deadCount > 0 then
        f.subR:SetText(string.format(L("喝水%d %d亡", "Drk%d %dD"), st.drinkCount, st.deadCount))
        f.subR:SetTextColor(0.40, 0.92, 1)
    elseif st.drinkCount > 0 then
        f.subR:SetText(string.format(L("喝水 %d", "Drink %d"), st.drinkCount))
        f.subR:SetTextColor(0.40, 0.92, 1)
    elseif st.deadCount > 0 then
        f.subR:SetText(string.format(L("%d人阵亡", "%d Dead"), st.deadCount))
        f.subR:SetTextColor(1, 0.42, 0.42)
    elseif st.totalPct >= 75 and (st.healPct == nil or st.healPct >= 70) then
        f.subR:SetText(L("可开怪", "Ready"))
        f.subR:SetTextColor(0.35, 0.95, 0.55)
    else
        f.subR:SetText("")
    end
    f:Show()
end

-- ---------- 事件节流驱动（零 OnUpdate）----------
local queued = false
function TM.Queue()
    if queued then return end
    queued = true
    if C_Timer and C_Timer.After then
        C_Timer.After(0.25, function() queued = false; pcall(TM.Update) end)
    else
        queued = false
        pcall(TM.Update)
    end
end

local function isGroupUnit(u)
    return type(u) == "string" and (u == "player" or u:find("^party%d") ~= nil or u:find("^raid%d") ~= nil)
end

local ev = CreateFrame("Frame")
TM.ev = ev
for _, e in ipairs({
    "UNIT_POWER_UPDATE", "UNIT_MAXPOWER", "UNIT_AURA", "UNIT_CONNECTION", "UNIT_HEALTH",
    "GROUP_ROSTER_UPDATE", "PLAYER_ROLES_ASSIGNED", "UPDATE_SHAPESHIFT_FORM",
    "PLAYER_ENTERING_WORLD", "ZONE_CHANGED_NEW_AREA", "PLAYER_REGEN_ENABLED", "PLAYER_REGEN_DISABLED",
    "ENCOUNTER_START", "ENCOUNTER_END",
}) do
    pcall(ev.RegisterEvent, ev, e)
end
ev:SetScript("OnEvent", function(_, e, a1, a2)
    if secret(a1) then return end
    if e == "UNIT_POWER_UPDATE" or e == "UNIT_MAXPOWER" then
        if isGroupUnit(a1) and (a2 == nil or secret(a2) or a2 == "MANA") then TM.Queue() end
    elseif e == "UNIT_AURA" or e == "UNIT_CONNECTION" or e == "UNIT_HEALTH" then
        if isGroupUnit(a1) then TM.Queue() end
    elseif e == "PLAYER_REGEN_ENABLED" or e == "ENCOUNTER_END" then
        pcall(TM.Update)
        if C_Timer and C_Timer.After then C_Timer.After(0.6, function() pcall(TM.Update) end) end
    else
        if e == "GROUP_ROSTER_UPDATE" and not ask(IsInGroup) then TM.last, TM.manual = nil, nil end
        TM.Queue()
    end
end)

-- ---------- 命令：/gi mana · /gi 蓝量 ----------
function TM.Slash(rest)
    rest = type(rest) == "string" and rest:gsub("^%s+", ""):gsub("%s+$", "") or ""
    local d = TM.DB()
    if rest == "reset" or rest == "重置" then
        d.pos = nil
        if TM.win then place(TM.win) end
        if ns.Print then ns.Print(L("团队蓝量条：位置已重置", "Team Mana Bar: position reset")) end
        return
    elseif rest == "lock" or rest == "锁定" then
        d.lock = (not d.lock) or nil
        if ns.Print then ns.Print(d.lock and L("团队蓝量条：已锁定位置", "Team Mana Bar: locked") or L("团队蓝量条：已解锁拖动", "Team Mana Bar: unlocked")) end
        return
    elseif rest == "all" or rest == "全部" then
        d.allRole = (not d.allRole) or nil
        if ns.Print then ns.Print(d.allRole and L("团队蓝量条：非坦克职业在副本也会显示", "Team Mana Bar: show for all roles in instances") or L("团队蓝量条：仅坦克在副本显示", "Team Mana Bar: Tank only in instances")) end
        TM.Update()
        return
    end
    if TM.win and TM.win:IsShown() then
        TM.manual = false
    else
        if d.off then d.off = nil end
        TM.manual = true
    end
    TM.Update()
end

if ns.ExtraSlash then
    ns.ExtraSlash.mana = TM.Slash
    ns.ExtraSlash["蓝量"] = TM.Slash
end

-- ---------- 挂进设置面板「要 BUFF / 团队状态」组 ----------
do
    local g, all = ns.SettingsGroup and ns.SettingsGroup("buffask"), ns._SettingsItems
    if g and all then
        if not all["buffcheck.tankMana"] then
            local it1 = {
                type = "check", id = "buffcheck.tankMana", indent = 18, group = g,
                keys = "团队 蓝量 坦克 T 法力 治疗 喝水 副本 tank mana healer",
                text = L("坦克副本团队蓝量条（自动显示有蓝职业总蓝量% / 治疗蓝量% / 喝水人数，/gi mana）", "Tank instance team mana bar (total mana% / healer% / drinking, /gi mana)"),
                get = function() return TM.On() end,
                set = function(v)
                    TM.DB().off = (not v) or nil
                    TM.manual = nil
                    TM.Update()
                end,
            }
            g.items[#g.items + 1] = it1
            all[it1.id] = it1
        end
        if not all["buffcheck.tankManaAll"] then
            local it2 = {
                type = "check", id = "buffcheck.tankManaAll", indent = 36, group = g,
                keys = "团队 蓝量 非坦克 所有职业 法力 副本 tank mana",
                text = L("非坦克职业在副本中也显示团队蓝量条", "Show team mana bar for non-tank roles too"),
                get = function() return TM.DB().allRole == true end,
                set = function(v)
                    TM.DB().allRole = (v and true) or nil
                    TM.manual = nil
                    TM.Update()
                end,
            }
            g.items[#g.items + 1] = it2
            all[it2.id] = it2
        end
    end
end

if ns.db or (IsLoggedIn and IsLoggedIn()) then pcall(TM.Update) end
