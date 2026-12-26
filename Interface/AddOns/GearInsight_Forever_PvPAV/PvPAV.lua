-- 12-16 奥特兰克山谷提醒（HOLD）：用户「调研并集合所有实用的奥特兰克山谷的提醒能力进入PVP战场模块」
--   只在奥山加载：战场助手 _PvPBG 进战场时认出是奥山（实例 ID 30 / 地名）才 LoadAddOn 这个子插件；塔楼 / 碉堡 / 墓地计时在 _PvPBG 里（所有战场共用）
--   数据源（⛔ 不读战斗日志、⛔ 不读第三方插件）：
--     传令官 / 首领喊话 CHAT_MSG_MONSTER_YELL（将军被攻击 / 阵亡、队长阵亡、伊弗斯 / 洛克霍拉降临、空军指挥官、矿洞易主）
--     单位读取（目标 / 焦点 / 鼠标 / 姓名板 / 团队目标碰到首领时读血量）· 背包 GetItemCount（任务物品）
--     界面顶部计分部件 C_UIWidgetManager（增援数：经典奥山没有，《无限》界面上有才显示）
--   暴雪原文出处同 _PvPBG/PvPBGText.lua（AzerothCore broadcast_text 三语对照），未在《无限》客户端逐句实测 → 认不出的记进 PvPBGText.miss
--   ⛔ 提醒只在本地显示（屏幕中央 / 聊天框本地一行），不往任何频道发言；音效默认关（设置「奥山提醒音效」）
local _, ns = ...; ns = _G.GearInsightForever or ns
if ns.PvPAV then return end
local A = {}
ns.PvPAV = A
local T = ns.PvPBGText
local L = function(cn, en) return ns.L and ns.L(cn, en) or cn end
local function secret(v) return v ~= nil and issecretvalue ~= nil and issecretvalue(v) end
local function num(v) return type(v) == "number" and not secret(v) end
local function now() return GetTime and GetTime() or 0 end
local function get(k) return A.M and A.M.Get(k) end

-- ---------- 名字 / 关键词（简 / 繁 / 英）----------
A.BOSS = {
    vanndar = { side = "Alliance", gen = true, cn = "范达尔·雷矛", en = "Vanndar", keys = { "vanndar", "范达尔", "范達爾" } },
    drek = { side = "Horde", gen = true, cn = "德雷克塔尔", en = "Drek'Thar", keys = { "drek'thar", "drekthar", "德雷克塔尔", "德雷克塔爾" } },
    balinda = { side = "Alliance", cn = "巴琳达", en = "Balinda", keys = { "balinda", "巴琳" } },
    galvangar = { side = "Horde", cn = "加尔范", en = "Galvangar", keys = { "galvangar", "加尔范", "加爾凡", "加尔文" } },
    ivus = { side = "Alliance", sum = true, cn = "伊弗斯", en = "Ivus", keys = { "ivus", "伊弗斯", "伊沃斯" } },
    lok = { side = "Horde", sum = true, cn = "洛克霍拉", en = "Lokholar", keys = { "lokholar", "洛克霍拉" } },
}
A.BOSS_ORDER = { "vanndar", "drek", "balinda", "galvangar", "ivus", "lok" }
A.MINES = {
    irondeep = { cn = "深铁矿洞", en = "Irondeep Mine", keys = { "irondeep", "深铁", "深鐵" } },
    coldtooth = { cn = "冷齿矿洞", en = "Coldtooth Mine", keys = { "coldtooth", "冷齿", "冷齒" } },
}
-- 任务物品（wowhead classic 物品 ID）：n = 一次上交的数量；repBatch/repUnit = 对应雷矛/霜狼单次上交折算声望
A.ITEMS = {
    { id = 17422, cn = "护甲碎片", en = "Armor Scraps", n = 20, repBatch = 10 },
    { id = 17423, cn = "风暴水晶", en = "Storm Crystal", n = 5, repBatch = 10, repUnit = 1, side = "Alliance", why = { "交给伊弗斯召唤任务", "for the Ivus summon" } },
    { id = 17306, cn = "联盟士兵的血", en = "Stormpike Soldier's Blood", n = 5, repBatch = 10, repUnit = 1, side = "Horde", why = { "交给洛克霍拉召唤任务", "for the Lokholar summon" } },
    { id = 17502, cn = "部落士兵的勋章", en = "Frostwolf Soldier's Medal", repUnit = 1, side = "Alliance" },
    { id = 17503, cn = "部落士官的勋章", en = "Frostwolf Lieutenant's Medal", repUnit = 2, side = "Alliance" },
    { id = 17504, cn = "部落指挥官的勋章", en = "Frostwolf Commander's Medal", repUnit = 5, side = "Alliance" },
    { id = 17326, cn = "联盟士兵的食物", en = "Stormpike Soldier's Flesh", repUnit = 1, side = "Horde" },
    { id = 17327, cn = "联盟士官的食物", en = "Stormpike Lieutenant's Flesh", repUnit = 2, side = "Horde" },
    { id = 17328, cn = "联盟指挥官的食物", en = "Stormpike Commander's Flesh", repUnit = 5, side = "Horde" },
    { id = 17642, cn = "奥特兰克山羊皮", en = "Alterac Ram Hide", repUnit = 1, side = "Alliance" },
    { id = 17643, cn = "霜狼毛皮", en = "Frostwolf Hide", repUnit = 1, side = "Horde" },
    { id = 17522, cn = "深铁矿洞补给品", en = "Irondeep Supplies", n = 10, repBatch = 20, repUnit = 2 },
    { id = 17542, cn = "冷齿矿洞补给品", en = "Coldtooth Supplies", n = 10, repBatch = 20, repUnit = 2 },
}
local KEEP = { "in my keep", "在我的要塞", "在我的要塞" }
local GEN_ATTACK = { "your general is under attack", "将军受到攻击", "將軍受到攻擊", "将军正在受到攻击", "將軍正在受到攻擊" }
local GEN_DEAD = { "general is dead", "将军死了", "將軍死了", "将军已经死了", "將軍已經死了" }
local DEAD = { "is dead", "死了", "死啦", "阵亡", "陣亡", "被击败", "被擊敗" }
local AIR = { "wing commander", "空军指挥官", "空軍指揮官", "joining the battle", "加入战斗", "加入戰鬥", "coming for you", "来了，雷矛", "guse", "jeztor", "mulverick", "ichman", "slidore", "vipore",
    "古斯", "杰斯托", "穆维里克", "艾克曼", "斯里多尔", "维波里" }
local MINE_TAKE = { "has taken the", "taken the", "占领了", "佔領了", "夺取了", "奪取了", "重新占领", "重新佔領" }
local NPC_OWN = { "troggs", "kobolds", "穴居人", "狗头人", "狗頭人" }

local function has(low, list) return T.Has(low, list) end
local function sideOf(low)
    if has(low, { "霜狼", "frostwolf" }) and not has(low, { "雷矛", "stormpike" }) then return "Horde" end
    if has(low, { "雷矛", "stormpike" }) and not has(low, { "霜狼", "frostwolf" }) then return "Alliance" end
    return T.FactionIn(low)
end
A.SideOf = sideOf

-- ---------- 本地提醒（节流：同一件事 20 秒内只说一次）----------
A.said = {}
function A.Say(key, text, c, chat)
    local t = now()
    if A.said[key] and t - A.said[key] < 20 then return false end
    A.said[key] = t
    A.M.Center(text, c, get("avSound"))
    if chat then A.M.Print("|cffffd100[" .. L("奥山", "AV") .. "]|r " .. text) end
    A.log[#A.log + 1] = text
    if A.M and A.M.AddEvent then
        local sd = c == "b" and "Alliance" or (c == "r" and "Horde" or c)
        A.M.AddEvent(text, sd)
    end
    return true
end
local function mine() return A.M.MyFaction() end
local function fname(f) return A.M.FName(f) end

-- 雷矛/霜狼徽记（1~6级奥山回城饰品物品 ID，按等级升序）
A.INSIGNIA = {
    Alliance = { 17691, 17900, 17901, 17902, 17903, 17904 },
    Horde = { 17690, 17905, 17906, 17907, 17908, 17909 },
}
local function insigniaCD(id)
    local gcd = (C_Item and C_Item.GetItemCooldown) or GetItemCooldown
    if not gcd or not id then return 0 end
    local ok, st, dur = pcall(gcd, id)
    if ok and num(st) and num(dur) and st > 0 and dur > 1.5 then
        local left = (st + dur) - now()
        return left > 0 and left or 0
    end
    return 0
end
function A.BestInsignia()
    local ids = A.INSIGNIA[mine()]
    if not ids then return nil end
    local gc = (C_Item and C_Item.GetItemCount) or GetItemCount
    local gi = (C_Item and C_Item.GetItemIconByID) or GetItemIcon
    local best
    if gc then
        for i = #ids, 1, -1 do
            local ok, c = pcall(gc, ids[i])
            if ok and num(c) and c > 0 then best = ids[i]; break end
        end
    end
    if not best and A.M and A.M.preview then best = ids[#ids] end
    if not best then return nil end
    local icon = "Interface\\Icons\\INV_Jewelry_Necklace_21"
    if gi then local ok, tex = pcall(gi, best); if ok and tex and not secret(tex) then icon = tex end end
    return best, icon, insigniaCD(best)
end
function A.InsigniaAlert()
    local M = A.M
    if not M then return false end
    local my = mine()
    local t = now()
    if A.genAt and A.genAt[my] and (t - A.genAt[my]) < 30 then
        return true, L("我方将军遇袭", "Our general under attack")
    end
    local homeKey = my == "Alliance" and 1 or 7
    local oppOwn = my == "Alliance" and "H" or "A"
    local oppCap = oppOwn .. "cap"
    local hb = M.bases and M.bases[homeKey]
    if hb and (hb.st == oppOwn or hb.st == oppCap) then
        return true, string.format(L("%s告急", "%s in danger"), hb.name or L("基地墓地", "Base GY"))
    end
    return false
end
function A.CheckInsignia(why)
    if not get("avBoss") then return false end
    local id, _, cdLeft = A.BestInsignia()
    if not id then return false end
    if cdLeft <= 1.5 then
        A.Say("insignia", string.format(L("%s！奥山徽记已就绪，可点击回城按钮传送回防！", "%s! AV Insignia ready to recall!"), why or L("基地遇袭", "Base under attack")), "y", true)
        return true
    end
    return false
end
-- #5 奥山徽记一键回城安全按钮（独立挂 UIParent，战斗中绝不碰受保护属性）
local function placeInsignia(b)
    local M = A.M
    local s = (M and M.Get and M.Get("scale")) or 1
    local p = M and M.Opt and M.Opt().pos and M.Opt().pos.insignia
    b:ClearAllPoints()
    if type(p) == "table" and p.x and p.y then
        b:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", p.x / s, p.y / s)
    else
        local d = (M and M.DEFPOS and M.DEFPOS.insignia) or { "CENTER", 250, -55 }
        b:SetPoint(d[1], UIParent, d[1], d[2] / s, d[3] / s)
    end
    b:SetScale(s)
end
function A.LayoutInsignia(show)
    local M = A.M
    if not M then return end
    if M.Combat and M.Combat() then M.pending = true; return end
    if not show then
        if A.insigniaBtn then A.insigniaBtn:Hide() end
        return
    end
    local id, icon = A.BestInsignia()
    if not id then
        if A.insigniaBtn then A.insigniaBtn:Hide() end
        return
    end
    local b = A.insigniaBtn
    if not b then
        local W = "Interface\\Buttons\\WHITE8X8"
        b = CreateFrame("Button", "GIFvPvP_insignia", UIParent, "SecureActionButtonTemplate")
        b:SetSize(44, 44)
        b:SetFrameStrata("MEDIUM")
        b:SetMovable(true)
        b:SetClampedToScreen(true)
        b:RegisterForClicks("AnyUp", "AnyDown")
        b:RegisterForDrag("LeftButton")
        b:SetAttribute("shift-type1", "gimove")
        local edge = b:CreateTexture(nil, "BACKGROUND", nil, -1)
        edge:SetTexture(W); edge:SetAllPoints(b); edge:SetVertexColor(0.75, 0.65, 0.28, 0.9)
        local bg = b:CreateTexture(nil, "BACKGROUND", nil, 0)
        bg:SetTexture(W); bg:SetPoint("TOPLEFT", b, "TOPLEFT", 2, -2); bg:SetPoint("BOTTOMRIGHT", b, "BOTTOMRIGHT", -2, 2)
        bg:SetVertexColor(0.05, 0.06, 0.09, 0.95)
        local ico = b:CreateTexture(nil, "ARTWORK")
        ico:SetPoint("TOPLEFT", b, "TOPLEFT", 3, -3); ico:SetPoint("BOTTOMRIGHT", b, "BOTTOMRIGHT", -3, 3)
        if ico.SetTexCoord then ico:SetTexCoord(0.08, 0.92, 0.08, 0.92) end
        local hl = b:CreateTexture(nil, "HIGHLIGHT")
        hl:SetTexture(W); hl:SetAllPoints(ico); hl:SetVertexColor(1, 1, 1, 0.20)
        local tagBg = b:CreateTexture(nil, "OVERLAY", nil, 0)
        tagBg:SetTexture(W); tagBg:SetPoint("TOPLEFT", ico, "TOPLEFT", 0, 0); tagBg:SetPoint("TOPRIGHT", ico, "TOPRIGHT", 0, 0); tagBg:SetHeight(12)
        tagBg:SetVertexColor(0, 0, 0, 0.68)
        local tag = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        tag:SetPoint("CENTER", tagBg, "CENTER", 0, 0)
        if tag.SetShadowOffset then tag:SetShadowOffset(1, -1); tag:SetShadowColor(0, 0, 0, 1) end
        local cdBg = b:CreateTexture(nil, "OVERLAY", nil, 0)
        cdBg:SetTexture(W); cdBg:SetPoint("BOTTOMLEFT", ico, "BOTTOMLEFT", 0, 0); cdBg:SetPoint("BOTTOMRIGHT", ico, "BOTTOMRIGHT", 0, 0); cdBg:SetHeight(12)
        cdBg:SetVertexColor(0, 0, 0, 0.72)
        local cd = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        cd:SetPoint("CENTER", cdBg, "CENTER", 0, 0)
        if cd.SetShadowOffset then cd:SetShadowOffset(1, -1); cd:SetShadowColor(0, 0, 0, 1) end
        b.edge, b.icon, b.tag, b.cd = edge, ico, tag, cd
        b:SetScript("OnDragStart", function(self)
            if (A.M and A.M.Combat and A.M.Combat()) or (A.M and A.M.Get("lock")) then return end
            if not (IsShiftKeyDown and IsShiftKeyDown()) then return end
            A._insDrag = true
            self:StartMoving()
        end)
        b:SetScript("OnDragStop", function(self)
            if not A._insDrag then return end
            A._insDrag = nil
            self:StopMovingOrSizing()
            local x, y = self.GetLeft and self:GetLeft(), self.GetTop and self:GetTop()
            local s = self.GetScale and self:GetScale() or 1
            if x and y and A.M and A.M.Opt then
                local o = A.M.Opt()
                o.pos = o.pos or {}
                o.pos.insignia = { x = math.floor(x * s + 0.5), y = math.floor(y * s + 0.5) }
            end
        end)
        b:SetScript("PostClick", function(_, mouseBtn, down)
            if mouseBtn == "RightButton" and not down and A.M and A.M.OpenSettings then A.M.OpenSettings("insignia") end
        end)
        b:SetScript("OnEnter", function(self)
            if not GameTooltip then return end
            GameTooltip:SetOwner(self, "ANCHOR_LEFT")
            local nm = L("奥山徽记 · 一键回城", "AV Insignia · Recall")
            if A.insigniaId and C_Item and C_Item.GetItemNameByID then
                local ok, n = pcall(C_Item.GetItemNameByID, A.insigniaId)
                if ok and type(n) == "string" and not secret(n) and n ~= "" then nm = n end
            end
            GameTooltip:AddLine(nm, 1, 0.85, 0.25)
            local alert, why = A.InsigniaAlert()
            if alert then GameTooltip:AddLine(string.format(L("警告：%s，建议立刻回防！", "ALERT: %s - recall now!"), why or ""), 1, 0.28, 0.25) end
            local left = insigniaCD(A.insigniaId)
            if left > 1.5 then
                GameTooltip:AddLine(string.format(L("冷却中：%s", "Cooldown: %s"), (A.M and A.M.MMSS and A.M.MMSS(left)) or tostring(math.floor(left))), 1, 0.72, 0.28)
            else
                GameTooltip:AddLine(L("状态：已就绪（点击直接传送回基地）", "Status: Ready (click to recall to base)"), 0.35, 1, 0.45)
            end
            GameTooltip:AddLine(L("左键：使用回城 · Shift+左键：拖动位置 · 右键：设置", "Left: recall · Shift+drag: move · Right: settings"), 0.65, 0.65, 0.65)
            GameTooltip:Show()
        end)
        b:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
        A.insigniaBtn = b
    end
    if A.insigniaId ~= id then
        A.insigniaId = id
        b:SetAttribute("type1", "item")
        b:SetAttribute("item1", "item:" .. id)
    end
    b.icon:SetTexture(icon)
    placeInsignia(b)
    b:Show()
    A.DrawInsignia()
end
function A.DrawInsignia()
    local b = A.insigniaBtn
    if not (b and b:IsShown()) then return end
    local t = now()
    local alert = A.InsigniaAlert()
    local left = insigniaCD(A.insigniaId)
    if alert then
        local pulse = 0.50 + 0.50 * math.abs(math.sin(t * 6))
        b.edge:SetVertexColor(1, 0.14, 0.12, pulse)
        b.tag:SetText(L("回防!", "DEF!"))
        b.tag:SetTextColor(1, 0.30, 0.25)
    else
        b.edge:SetVertexColor(0.75, 0.65, 0.28, 0.85)
        b.tag:SetText(L("回城", "Home"))
        b.tag:SetTextColor(1, 0.92, 0.55)
    end
    if left > 1.5 then
        b.cd:SetText((A.M and A.M.MMSS and A.M.MMSS(left)) or tostring(math.floor(left)))
        b.cd:SetTextColor(1, 0.72, 0.28)
        b.icon:SetAlpha(0.50)
    else
        b.cd:SetText(L("就绪", "RDY"))
        b.cd:SetTextColor(0.35, 1, 0.45)
        b.icon:SetAlpha(1)
    end
end

-- ---------- 喊话 ----------
-- 返回 true = 这条是奥山专属消息、已处理（_PvPBG 不再往下认）
function A.OnMessage(ev, msg)
    if not A.M or not get("av") then return false end
    local orig = T.Clean(msg)
    if not orig or orig == "" then return false end
    local low = T.Low(orig)
    local my = mine()
    -- 将军被攻击（雷矛：「Soldiers of Stormpike, your General is under attack!」；霜狼要塞里德雷克塔尔：「Stormpike filth! In my keep?!」）
    if has(low, KEEP) or has(low, GEN_ATTACK) then
        local side = has(low, KEEP) and "Horde" or (sideOf(low) or "Alliance")
        if get("avBoss") then
            if side == my then
                A.Say("genatk" .. side, L("我方将军正被攻击！回防！", "Our general is under attack - defend!"), "r", true)
                A.CheckInsignia(L("我方将军遇袭", "Our general under attack"))
            else
                A.Say("genatk" .. side, L("敌方将军正被我方攻击", "The enemy general is under attack"), "g", false)
            end
        end
        A.genAt = A.genAt or {}
        A.genAt[side] = now()
        return true
    end
    if has(low, GEN_DEAD) then
        local side = sideOf(low)
        if get("avBoss") then
            if side == my then A.Say("gendead" .. tostring(side), L("我方将军阵亡", "Our general has died"), "r", true)
            else A.Say("gendead" .. tostring(side), L("敌方将军阵亡！", "The enemy general is dead!"), "g", true) end
        end
        return true
    end
    -- 队长阵亡（巴琳达 / 加尔范）
    for _, k in ipairs({ "balinda", "galvangar" }) do
        local b = A.BOSS[k]
        if has(low, b.keys) and has(low, DEAD) then
            if get("avCaptain") then
                A.Say("cap" .. k, string.format(L("%s（%s队长）阵亡", "%s (%s captain) is dead"), L(b.cn, b.en), fname(b.side)), b.side == my and "r" or "g", true)
            end
            A.dead = A.dead or {}
            A.dead[k] = now()
            return true
        end
    end
    -- 召唤：伊弗斯（联盟）/ 冰雪之王洛克霍拉（部落）
    for _, k in ipairs({ "ivus", "lok" }) do
        local b = A.BOSS[k]
        if has(low, b.keys) then
            A.summoned = A.summoned or {}
            A.summoned[k] = A.summoned[k] or now()
            if get("avSummon") then
                A.Say("sum" .. k, string.format(L("%s被召唤了（%s）", "%s has been summoned (%s)"), L(b.cn, b.en), fname(b.side)), b.side == my and "g" or "r", true)
            end
            return true
        end
    end
    -- 矿洞易主
    for k, m in pairs(A.MINES) do
        if has(low, m.keys) and has(low, MINE_TAKE) then
            local owner = has(low, NPC_OWN) and "NPC" or T.FactionIn(low:match("^(.-)has taken") or low:match("^(.-)占") or low:match("^(.-)佔") or low:match("^(.-)夺") or low:match("^(.-)奪") or low)
            A.mines[k] = { owner = owner, at = now() }
            -- 12-16 据点全状态：矿洞行也跟着换归属（怪物 = 中立灰）
            if A.M and A.M.BaseSet then A.M.BaseSet(L(m.cn, m.en), (owner == "Alliance" and "A") or (owner == "Horde" and "H") or "N") end
            if get("avMine") then
                local who = owner == "NPC" and L("怪物重新占回", "the mobs retook it") or fname(owner)
                A.Say("mine" .. k .. tostring(owner), string.format(L("%s：%s", "%s: %s"), L(m.cn, m.en), who), owner == my and "g" or "y", false)
            end
            return true
        end
    end
    -- 空军指挥官 / 空袭
    if ev == "CHAT_MSG_MONSTER_YELL" and has(low, AIR) then
        if get("avAir") then
            local s = orig
            if #s > 60 then s = s:sub(1, 60):gsub("[\128-\191]+$", ""):gsub("[\192-\255]$", "") .. "…" end
            A.Say("air" .. s, L("空军：", "Air: ") .. s, "y", true)
        end
        return true
    end
    return false
end

-- ---------- 首领血量（碰到谁读谁）----------
A.hp = {}
local function bossOf(u)
    local ok, ex = pcall(UnitExists, u)
    if not ok or secret(ex) or not ex then return nil end
    local okn, n = pcall(UnitName, u)
    if not okn or type(n) ~= "string" or secret(n) then return nil end
    local low = T.Low(n)
    for _, k in ipairs(A.BOSS_ORDER) do if has(low, A.BOSS[k].keys) then return k end end
end
function A.TouchBoss(u)
    local k = bossOf(u)
    if not k then return end
    local ok1, h = pcall(UnitHealth, u)
    local ok2, m = pcall(UnitHealthMax, u)
    if ok1 and ok2 and num(h) and num(m) and m > 0 then A.hp[k] = { pct = h / m, at = now() } end
end
function A.ScanBoss()
    for _, u in ipairs({ "target", "focus", "mouseover" }) do A.TouchBoss(u) end
    local get_ = C_NamePlate and C_NamePlate.GetNamePlates
    if get_ then
        local ok, plates = pcall(get_)
        if ok and type(plates) == "table" then
            for _, p in ipairs(plates) do local u = p.namePlateUnitToken; if type(u) == "string" then A.TouchBoss(u) end end
        end
    end
    local okN, n = pcall(GetNumGroupMembers)
    if okN and num(n) and IsInRaid and IsInRaid() then for i = 1, n do A.TouchBoss("raid" .. i .. "target") end end
end

-- ---------- 背包任务物品 ----------
A.cnt, A.told = {}, {}
local function itemName(it)
    local f = (C_Item and C_Item.GetItemNameByID) or nil
    if f then local ok, n = pcall(f, it.id); if ok and type(n) == "string" and n ~= "" then return n end end
    local g = (C_Item and C_Item.GetItemInfo) or GetItemInfo
    if g then local ok, n = pcall(g, it.id); if ok and type(n) == "string" and n ~= "" then return n end end
    return L(it.cn, it.en)
end
A.ItemName = itemName
function A.ScanItems()
    local gc = (C_Item and C_Item.GetItemCount) or GetItemCount
    if not gc then return end
    for _, it in ipairs(A.ITEMS) do
        local ok, c = pcall(gc, it.id)
        c = (ok and num(c)) and c or 0
        local old = A.cnt[it.id] or 0
        A.cnt[it.id] = c
        if it.n and c >= it.n and old < it.n and get("avItems") and not A.told[it.id] then
            A.told[it.id] = true
            local why = it.why and L(it.why[1], it.why[2]) or L("回基地交任务", "turn it in at base")
            A.Say("item" .. it.id, string.format(L("%s 已有 %d 个，够交一次了（%s）", "%s: %d - enough for a turn-in (%s)"), itemName(it), c, why), "y", true)
        elseif it.n and c < it.n then
            A.told[it.id] = nil
        end
    end
end
-- #6 背包可交奥山物资折算声望（自动按本阵营过滤，用于刷崇拜规划与一键标 NPC）
function A.BagRepValue()
    local my = mine()
    local total, details = 0, {}
    for _, it in ipairs(A.ITEMS) do
        if not it.side or it.side == my then
            local c = A.cnt[it.id] or 0
            if c > 0 then
                local rep = 0
                if it.n and it.repBatch then
                    rep = math.floor(c / it.n) * it.repBatch
                    if it.repUnit then rep = rep + (c % it.n) * it.repUnit end
                elseif it.repUnit then
                    rep = c * it.repUnit
                end
                if rep > 0 then
                    total = total + rep
                    details[#details + 1] = { id = it.id, name = itemName(it), count = c, rep = rep }
                end
            end
        end
    end
    table.sort(details, function(a, b) return a.rep > b.rep end)
    return total, details
end

-- ---------- 增援数（界面顶部计分部件；经典奥山没有）----------
A.REINF = { "reinforcement", "增援", "援軍", "援军" }
A.widgets = {}
local function wtexts(id, wtype)
    local W = C_UIWidgetManager
    local out = {}
    for _, fn in ipairs({ "GetIconAndTextWidgetVisualizationInfo", "GetDoubleStatusBarWidgetVisualizationInfo", "GetTextWithStateWidgetVisualizationInfo", "GetDoubleIconAndTextWidgetVisualizationInfo" }) do
        local f = W[fn]
        if f then
            local ok, info = pcall(f, id)
            if ok and type(info) == "table" then
                for _, k in ipairs({ "text", "leftBarTooltip", "rightBarTooltip", "label", "tooltip" }) do
                    local v = info[k]
                    if type(v) == "string" and not secret(v) and v ~= "" then out[#out + 1] = v end
                end
                if num(info.leftBarValue) and num(info.rightBarValue) then out.lr = { info.leftBarValue, info.rightBarValue } end
            end
        end
    end
    return out
end
function A.ReadReinf()
    local W = C_UIWidgetManager
    if not (W and W.GetTopCenterWidgetSetID and W.GetAllWidgetsBySetID) then return nil end
    local ok, set = pcall(W.GetTopCenterWidgetSetID)
    if not ok or not set then return nil end
    local ok2, list = pcall(W.GetAllWidgetsBySetID, set)
    if not ok2 or type(list) ~= "table" then return nil end
    local r = {}
    local probe = {}
    for _, w in ipairs(list) do
        local tx = wtexts(w.widgetID, w.widgetType)
        for _, s in ipairs(tx) do
            probe[#probe + 1] = s
            local low = T.Low(T.Clean(s) or "")
            if has(low, A.REINF) then
                local n = tonumber(low:match("(%d+)%s*/") or low:match("(%d+)%s*$") or low:match("(%d+)"))
                local side = T.FactionIn(low) or sideOf(low)
                if n and side then r[side] = n end
                if tx.lr and not side then r.Alliance, r.Horde = tx.lr[1], tx.lr[2] end
            end
        end
    end
    A.widgets = probe
    if r.Alliance or r.Horde then return r end
    return nil
end
-- 记下两边的数和时间，按最近 2 分钟的掉速估谁先归零
A.hist = {}
function A.TickReinf()
    local r = A.ReadReinf()
    if not r then A.reinf = nil; return end
    A.reinf = r
    local t = now()
    A.hist[#A.hist + 1] = { t = t, a = r.Alliance, h = r.Horde }
    while #A.hist > 2 and t - A.hist[1].t > 120 do table.remove(A.hist, 1) end
end
function A.Predict()
    local h = A.hist
    if #h < 2 then return nil end
    local a, b = h[1], h[#h]
    local dt = b.t - a.t
    if dt < 20 or not (a.a and a.h and b.a and b.h) then return nil end
    local ra, rh = (a.a - b.a) / dt, (a.h - b.h) / dt
    local ta = ra > 0 and b.a / ra or math.huge
    local th = rh > 0 and b.h / rh or math.huge
    if ta == math.huge and th == math.huge then return nil end
    if ta < th then return "Alliance", ta else return "Horde", th end
end

-- ---------- 将军 ↔ 4 塔元帅/督军联动战术栏 ----------
function A.TowerSummary()
    local my = mine()
    local eGrp = my == "Alliance" and "htower" or "atower"
    local mGrp = my == "Alliance" and "atower" or "htower"
    local eAlive, eBurn, mAlive, mBurn = 0, 0, 0, 0
    local eFast, mFast
    local t = now()
    for _, b in pairs(A.M and A.M.bases or {}) do
        if b.grp == eGrp then
            if b.st ~= "dead" then eAlive = eAlive + 1 end
            if b.st == "Acap" or b.st == "Hcap" then
                eBurn = eBurn + 1
                local tm = A.M.BaseTimer and A.M.BaseTimer(b)
                if tm then
                    local l = tm.endAt - t
                    if l > 0 and (not eFast or l < eFast) then eFast = l end
                end
            end
        elseif b.grp == mGrp then
            if b.st ~= "dead" then mAlive = mAlive + 1 end
            if b.st == "Acap" or b.st == "Hcap" then
                mBurn = mBurn + 1
                local tm = A.M.BaseTimer and A.M.BaseTimer(b)
                if tm then
                    local l = tm.endAt - t
                    if l > 0 and (not mFast or l < mFast) then mFast = l end
                end
            end
        end
    end
    return { eAlive = eAlive, eBurn = eBurn, eFast = eFast, mAlive = mAlive, mBurn = mBurn, mFast = mFast }
end

local function towerDots(grp)
    local dots = {}
    local rows = {}
    for _, b in pairs(A.M and A.M.bases or {}) do
        if b.grp == grp then rows[#rows + 1] = b end
    end
    table.sort(rows, function(a, b) return (a.ord or 0) < (b.ord or 0) end)
    local my = mine()
    local alive = 0
    for _, b in ipairs(rows) do
        if b.st == "dead" then
            dots[#dots + 1] = "|cff555555○|r"
        elseif b.st == "Acap" or b.st == "Hcap" then
            alive = alive + 1
            dots[#dots + 1] = "|cffffd200●|r"
        else
            alive = alive + 1
            local hex = (b.st == "A") and "|cff408cff" or "|cffff4040"
            dots[#dots + 1] = hex .. "●|r"
        end
    end
    if #dots == 0 then return "", 0 end
    return table.concat(dots, ""), alive
end

local function towerDetail(grp)
    local M = A.M
    local t = now()
    local cap = (M and M.CapSecs and M.CapSecs("AV")) or 300
    local dead, burn, alive, prog = 0, 0, 0, 0
    local burnTimes, intact = {}, {}
    local fastBase, fastLeft
    for _, b in pairs(M and M.bases or {}) do
        if b.grp == grp then
            if b.st == "dead" then
                dead = dead + 1
                prog = prog + 1.0
            elseif b.st == "Acap" or b.st == "Hcap" then
                alive = alive + 1
                burn = burn + 1
                local tm = M.BaseTimer and M.BaseTimer(b)
                local left = tm and math.max(0, tm.endAt - t) or (cap * 0.5)
                local frac = math.max(0, math.min(1, 1 - left / math.max(60, cap)))
                prog = prog + (0.35 + 0.55 * frac)
                burnTimes[#burnTimes + 1] = left
                if not fastLeft or left < fastLeft then fastBase, fastLeft = b, left end
            else
                alive = alive + 1
                intact[#intact + 1] = b
            end
        end
    end
    table.sort(burnTimes)
    table.sort(intact, function(a, b) return (a.ord or 0) < (b.ord or 0) end)
    -- 全部正在烧时，最慢那座的时间 = 清 4 塔剩余时间
    local clearAt = (alive == 0) and 0 or ((burn == alive and #burnTimes > 0) and burnTimes[#burnTimes] or nil)
    local fastAt = burnTimes[1]
    return { dead = dead, burn = burn, alive = alive, prog = prog, clearAt = clearAt, fastAt = fastAt, fastBase = fastBase, fastLeft = fastLeft, intact = intact }
end

local GEN_COORD = { vanndar = { 0.427, 0.130 }, drek = { 0.483, 0.875 } }
local function targetCoord(key)
    local M = A.M
    if GEN_COORD[key] then
        local g = A.BOSS[key]
        return GEN_COORD[key][1], GEN_COORD[key][2], g and L(g.cn, g.en) or key
    end
    local b = M and M.bases and M.bases[key]
    local px, py
    if b and b.px and b.py then px, py = b.px, b.py end
    if (not px or not py) and A.NODES then
        for _, nd in ipairs(A.NODES) do
            if nd[1] == key then px, py = nd[6], nd[7]; break end
        end
    end
    return px or 0.48, py or 0.50, (b and b.name) or tostring(key)
end

-- #2 烧塔竞速时间轴：对比我方清敌塔与敌方清我塔的倒计时差值，返回可视化拉锯进度条（0.5 = 持平，>0.5 = 我方领先）
function A.RaceSummary()
    local M = A.M
    if not (M and M.bases and next(M.bases)) then return nil end
    local my = mine()
    local eGrp = my == "Alliance" and "htower" or "atower"
    local mGrp = my == "Alliance" and "atower" or "htower"
    local eT, mT = towerDetail(eGrp), towerDetail(mGrp)
    if eT.burn == 0 and mT.burn == 0 then return nil end
    local mm = (M.MMSS) or function(v) return tostring(math.floor(v)) end
    local label, right, detail, callout, r, g, b, pct
    if eT.clearAt and mT.clearAt and eT.alive > 0 and mT.alive > 0 then
        local diff = mT.clearAt - eT.clearAt
        pct = math.max(0.08, math.min(0.92, 0.5 + diff / 240))
        if diff >= 8 then
            label = L("竞速：我方清塔更快", "Race: We clear faster")
            right = L("快", "+") .. mm(diff)
            r, g, b = 0.28, 0.98, 0.48
        elseif diff <= -8 then
            label = L("竞速：敌方清塔更快", "Race: Enemy clears faster")
            right = L("慢", "-") .. mm(-diff)
            r, g, b = 1, 0.36, 0.28
        else
            label = L("竞速：4塔清零几乎同步", "Race: 4-tower clear tied")
            right = L("持平", "Tied")
            r, g, b = 1, 0.85, 0.28
        end
        detail = string.format(L("我清敌塔剩 %s · 敌清我塔剩 %s", "Our clear %s · Enemy clear %s"), mm(eT.clearAt), mm(mT.clearAt))
        callout = string.format(L("烧塔竞速：%s（%s）！", "Tower race: %s (%s)!"), label, detail)
    elseif eT.clearAt and eT.alive > 0 then
        pct = 0.82
        label = L("竞速：敌塔全部在烧", "Race: All enemy towers burning")
        right = L("清塔", "Clr ") .. mm(eT.clearAt)
        r, g, b = 0.30, 0.98, 0.52
        detail = string.format(L("敌方剩余 %d 塔全部在烧，预计 %s 清零（0元帅）", "%d enemy towers burning, clear in %s"), eT.alive, mm(eT.clearAt))
        callout = string.format(L("敌方剩余 %d 塔全部在烧，预计 %s 清零准备开将军！", "All %d enemy towers burning, 0 marshals in %s!"), eT.alive, mm(eT.clearAt))
    elseif mT.clearAt and mT.alive > 0 then
        pct = 0.18
        label = L("竞速：我塔全部在烧！", "Race: All our towers burning!")
        right = L("危", "!") .. mm(mT.clearAt)
        r, g, b = 1, 0.32, 0.26
        detail = string.format(L("我方剩余 %d 塔全部在烧，%s 后清零！建议回救最短塔", "All %d our towers burning, clear in %s!"), mT.alive, mm(mT.clearAt))
        callout = string.format(L("警告：我方剩余 %d 塔全部在烧（%s后清零），急需小队回救！", "Warning: all %d our towers burning (clear in %s), recap!"), mT.alive, mm(mT.clearAt))
    else
        local diff = (eT.fastAt and mT.fastAt) and (mT.fastAt - eT.fastAt) or ((eT.burn - mT.burn) * 45)
        pct = math.max(0.12, math.min(0.88, 0.5 + diff / 240))
        if eT.burn > 0 and mT.burn > 0 then
            label = string.format(L("竞速：互烧 敌%d vs 我%d", "Race: Burn E%d vs O%d"), eT.burn, mT.burn)
            right = (diff >= 10 and (L("快", "+") .. mm(diff))) or (diff <= -10 and (L("慢", "-") .. mm(-diff))) or L("均势", "Even")
            r, g, b = diff >= 10 and 0.45 or (diff <= -10 and 1 or 1), diff >= 10 and 0.96 or (diff <= -10 and 0.55 or 0.85), diff >= 10 and 0.55 or (diff <= -10 and 0.25 or 0.3)
            detail = string.format(L("最快敌塔 %s · 最快我塔 %s", "Fastest enemy %s · ours %s"), eT.fastAt and mm(eT.fastAt) or "?", mT.fastAt and mm(mT.fastAt) or "?")
        elseif eT.burn > 0 then
            label = string.format(L("竞速：单方烧敌 %d 塔", "Race: Burning %d enemy tower(s)"), eT.burn)
            right = eT.fastAt and (L("敌-", "E-") .. mm(eT.fastAt)) or ""
            r, g, b = 0.35, 0.98, 0.55
            detail = string.format(L("我方正在烧 %d 座敌塔，己方塔楼安全", "Burning %d enemy towers, ours safe"), eT.burn)
        else
            label = string.format(L("竞速：我方 %d 塔在烧", "Race: %d our tower(s) burning"), mT.burn)
            right = mT.fastAt and (L("我-", "O-") .. mm(mT.fastAt)) or ""
            r, g, b = 1, 0.52, 0.25
            detail = string.format(L("敌方正在烧我方 %d 座塔，注意回防或对冲", "Enemy burning %d of our towers"), mT.burn)
        end
        callout = string.format(L("烧塔竞速：%s（%s）", "Tower race: %s (%s)"), label, detail)
    end
    return { text = label, right = right, pct = pct, detail = detail, callout = callout, r = r, g = g, b = b }
end

-- #1 下一步最佳目标（给出具体据点/将军 + 坐标，左键地图打标 / 右键复制指挥）
function A.NextTarget(ai)
    local M = A.M
    if not (M and M.bases and next(M.bases)) then return nil end
    local my = mine()
    local t = now()
    local mm = (M.MMSS) or function(v) return tostring(math.floor(v)) end
    local eGrp = my == "Alliance" and "htower" or "atower"
    local mGrp = my == "Alliance" and "atower" or "htower"
    local eT, mT = towerDetail(eGrp), towerDetail(mGrp)
    local myOwn, oppOwn = my == "Alliance" and "A" or "H", my == "Alliance" and "H" or "A"
    local myCap, oppCap = myOwn .. "cap", oppOwn .. "cap"
    local myHomeKey, oppHomeKey = my == "Alliance" and 1 or 7, my == "Alliance" and 7 or 1
    local myGenK, oppGenK = my == "Alliance" and "vanndar" or "drek", my == "Alliance" and "drek" or "vanndar"
    local myHome, oppHome = M.bases[myHomeKey], M.bases[oppHomeKey]
    local myGenAtk = A.genAt and A.genAt[my] and (t - A.genAt[my]) < 30
    local myHomeDanger = myHome and (myHome.st == oppOwn or myHome.st == oppCap)
    local oppHomeTaken = oppHome and (oppHome.st == myOwn or oppHome.st == myCap)

    local key, text, callout, r, g, b
    if myGenAtk then
        key = myGenK
        local _, _, nm = targetCoord(key)
        text = string.format(L("目标：火速回防 %s！", "Target: Defend %s NOW!"), nm)
        callout = string.format(L("我方将军 %s 正被攻击！立刻用徽记回防！", "Our General %s is under attack! Recall now!"), nm)
        r, g, b = 1, 0.28, 0.25
    elseif myHomeDanger then
        key = myHomeKey
        local _, _, nm = targetCoord(key)
        text = string.format(L("目标：优先回救 %s！", "Target: Defend %s!"), nm)
        callout = string.format(L("%s 告急！优先回防保住基地墓地！", "%s in danger! Defend base GY!"), nm)
        r, g, b = 1, 0.36, 0.26
    elseif eT.alive == 0 then
        key = oppGenK
        local _, _, nm = targetCoord(key)
        text = string.format(L("目标：0元帅 → 直冲 %s！", "Target: 0M -> Pull %s!"), nm)
        callout = string.format(L("敌塔已清（0元帅），全团直冲 %s！", "0 enemy towers left, rush %s!"), nm)
        r, g, b = 0.25, 1, 0.42
    elseif mT.burn > 0 and mT.fastBase and ((ai and ai.leadSec and ai.leadSec <= -15) or (ai and ai.win and ai.win <= 44)) then
        key = mT.fastBase.key
        local _, _, nm = targetCoord(key)
        local lt = mT.fastLeft and (" " .. mm(mT.fastLeft)) or ""
        text = string.format(L("目标：派人回救 %s%s", "Target: Recap %s%s"), nm, lt)
        callout = string.format(L("烧塔偏慢，派小队回救 %s（剩%s）拖时间！", "Behind on burn, recap %s (%s left)!"), nm, mT.fastLeft and mm(mT.fastLeft) or "?")
        r, g, b = 1, 0.65, 0.25
    elseif eT.burn >= 2 and not oppHomeTaken and oppHome then
        key = oppHomeKey
        local _, _, nm = targetCoord(key)
        text = string.format(L("目标：抢开 %s", "Target: Cap %s"), nm)
        callout = string.format(L("多座敌塔正在烧，大团速抢 %s 准备开将军！", "Enemy towers burning, push %s for General!"), nm)
        r, g, b = 0.42, 0.96, 0.62
    elseif #eT.intact > 0 then
        -- 联盟优先由北向南（12→13→14/15）；部落优先由南向北（11→10→9/8）
        local pick = (my == "Alliance") and eT.intact[1] or eT.intact[#eT.intact]
        key = pick.key
        local _, _, nm = targetCoord(key)
        text = string.format(L("目标：优先拆 %s", "Target: Burn %s"), nm)
        callout = string.format(L("下一步优先集火去点 %s，建立烧塔优势！", "Next target: assault %s to burn!"), nm)
        r, g, b = 0.55, 0.92, 1
    elseif eT.burn > 0 and eT.fastBase then
        key = eT.fastBase.key
        local _, _, nm = targetCoord(key)
        local lt = eT.fastLeft and (" " .. mm(eT.fastLeft)) or ""
        text = string.format(L("目标：守住 %s%s", "Target: Guard %s%s"), nm, lt)
        callout = string.format(L("守好正在烧的 %s（剩%s），别被反开！", "Guard burning %s (%s left)!"), nm, eT.fastLeft and mm(eT.fastLeft) or "?")
        r, g, b = 0.45, 0.98, 0.58
    else
        key = my == "Alliance" and 5 or 3
        local _, _, nm = targetCoord(key)
        text = string.format(L("目标：抢占前线 %s", "Target: Take %s"), nm)
        callout = string.format(L("大团前压抢占 %s！", "Push forward and take %s!"), nm)
        r, g, b = 0.85, 0.90, 0.98
    end
    local px, py, nm = targetCoord(key)
    return { key = key, name = nm, px = px, py = py, text = text, callout = callout, r = r, g = g, b = b }
end

-- 12-18 AI 智能战局分析：结合双方 4 塔烧塔进度/时间差、终极基地墓地、前线墓地、将军血量/遇袭、队长、召唤、矿洞、增援计算实时胜率与战术建议
function A.Analyze()
    local M = A.M
    if not (M and M.bases and next(M.bases)) then return nil end
    local my = mine()
    local opp = T.Other(my) or (my == "Alliance" and "Horde" or "Alliance")
    local t = now()
    local eGrp = my == "Alliance" and "htower" or "atower"
    local mGrp = my == "Alliance" and "atower" or "htower"
    local eT, mT = towerDetail(eGrp), towerDetail(mGrp)   -- eT = 我方拆敌塔进度；mT = 敌方拆我塔进度

    local score = 0
    -- 1. 塔楼进度与烧塔对冲时间差（核心权重）
    score = score + (eT.prog - mT.prog) * 1.15
    local leadSec
    if eT.clearAt and mT.clearAt then
        leadSec = mT.clearAt - eT.clearAt
        score = score + math.max(-1.6, math.min(1.6, leadSec / 180))
    elseif eT.alive == 0 and mT.alive > 0 then
        score = score + 1.2
    elseif mT.alive == 0 and eT.alive > 0 then
        score = score - 1.2
    elseif eT.fastAt and mT.fastAt and eT.burn >= 2 and mT.burn >= 2 and eT.burn == mT.burn then
        leadSec = mT.fastAt - eT.fastAt
        score = score + math.max(-0.8, math.min(0.8, leadSec / 240))
    end

    -- 2. 终极基地墓地（雷矛急救站 #1 / 霜狼救济所 #7）
    local myHomeKey = my == "Alliance" and 1 or 7
    local oppHomeKey = my == "Alliance" and 7 or 1
    local myOwn = my == "Alliance" and "A" or "H"
    local oppOwn = my == "Alliance" and "H" or "A"
    local myCap = myOwn .. "cap"
    local oppCap = oppOwn .. "cap"
    local myHome = M.bases[myHomeKey]
    local oppHome = M.bases[oppHomeKey]
    local myHomeDanger, oppHomeTaken = false, false
    if oppHome then
        if oppHome.st == myOwn then score = score + 0.85; oppHomeTaken = true
        elseif oppHome.st == myCap then score = score + 0.45 end
    end
    if myHome then
        if myHome.st == oppOwn then score = score - 0.85; myHomeDanger = true
        elseif myHome.st == oppCap then score = score - 0.45; myHomeDanger = true end
    end

    -- 3. 前线 5 座墓地 + 2 座矿洞
    local myGy, oppGy = 0, 0
    for k = 2, 6 do
        local b = M.bases[k]
        if b then
            if b.st == myOwn then myGy = myGy + 1 elseif b.st == myCap then myGy = myGy + 0.5
            elseif b.st == oppOwn then oppGy = oppGy + 1 elseif b.st == oppCap then oppGy = oppGy + 0.5 end
        end
    end
    score = score + (myGy - oppGy) * 0.14
    for _, k in ipairs({ 16, 17 }) do
        local b = M.bases[k]
        if b then
            if b.st == myOwn then score = score + 0.08 elseif b.st == oppOwn then score = score - 0.08 end
        end
    end

    -- 4. 将军血量/遇袭 + 队长 + 召唤 + 增援
    local myGenK = my == "Alliance" and "vanndar" or "drek"
    local oppGenK = my == "Alliance" and "drek" or "vanndar"
    local myGenHp = (A.hp[myGenK] and t - A.hp[myGenK].at < 30) and A.hp[myGenK].pct or nil
    local oppGenHp = (A.hp[oppGenK] and t - A.hp[oppGenK].at < 30) and A.hp[oppGenK].pct or nil
    local myGenAtk = A.genAt and A.genAt[my] and (t - A.genAt[my]) < 30
    local oppGenAtk = A.genAt and A.genAt[opp] and (t - A.genAt[opp]) < 30
    if myGenHp or oppGenHp then
        score = score + ((myGenHp or 1) - (oppGenHp or 1)) * 3.8
    else
        if oppGenAtk then score = score + 0.45 end
        if myGenAtk then score = score - 0.45 end
    end
    local myCapK = my == "Alliance" and "balinda" or "galvangar"
    local oppCapK = my == "Alliance" and "galvangar" or "balinda"
    if A.dead and A.dead[oppCapK] then score = score + 0.18 end
    if A.dead and A.dead[myCapK] then score = score - 0.18 end
    if A.summoned then
        local mySum = my == "Alliance" and "ivus" or "lok"
        local oppSum = my == "Alliance" and "lok" or "ivus"
        if A.summoned[mySum] then score = score + 0.35 end
        if A.summoned[oppSum] then score = score - 0.35 end
    end
    if A.reinf and A.reinf[my] and A.reinf[opp] then
        score = score + math.max(-1.5, math.min(1.5, (A.reinf[my] - A.reinf[opp]) / 120))
    end

    -- Sigmoid 映射到 5% ~ 95%
    local winPct = math.floor(100 / (1 + math.exp(-score)) + 0.5)
    winPct = math.max(5, math.min(95, winPct))
    if oppGenHp and oppGenHp <= 0.05 then winPct = 98 elseif myGenHp and myGenHp <= 0.05 then winPct = 2 end

    -- 领先阵营、状态词与核心原因
    local mm = M.MMSS or function(v) return tostring(math.floor(v)) end
    local tier, r, g, b
    if winPct >= 72 then tier, r, g, b = L("大优", "Strong lead"), 0.25, 0.96, 0.42
    elseif winPct >= 58 then tier, r, g, b = L("领先", "Ahead"), 0.52, 0.96, 0.55
    elseif winPct >= 43 then tier, r, g, b = L("均势", "Even"), 1, 0.85, 0.28
    elseif winPct >= 29 then tier, r, g, b = L("落后", "Behind"), 1, 0.56, 0.24
    else tier, r, g, b = L("危急", "Critical"), 1, 0.28, 0.25 end

    local reason
    if oppGenHp and oppGenHp < 0.95 then reason = string.format(L("敌将军 %d%%", "Enemy Gen %d%%"), math.floor(oppGenHp * 100 + 0.5))
    elseif myGenHp and myGenHp < 0.95 then reason = string.format(L("我将军 %d%%", "Our Gen %d%%"), math.floor(myGenHp * 100 + 0.5))
    elseif eT.alive == 0 and mT.alive > 0 then reason = L("敌塔全毁", "0 enemy towers")
    elseif mT.alive == 0 and eT.alive > 0 then reason = L("我塔全毁", "0 our towers")
    elseif winPct >= 58 then
        -- 领先/大优时只展示正向优势原因，绝不出现「领先（烧塔慢）」的反直觉矛盾
        if eT.dead > mT.dead then reason = string.format(L("多拆%d塔", "+%dT"), eT.dead - mT.dead)
        elseif eT.burn > mT.burn then reason = string.format(L("多烧%d塔", "+%d burn"), eT.burn - mT.burn)
        elseif leadSec and leadSec >= 15 then reason = L("烧塔快 ", "Burn +") .. mm(leadSec)
        elseif oppHomeTaken then reason = L("已控敌急救", "Enemy base GY")
        elseif myGy > oppGy then reason = L("墓地占优", "GY lead")
        else reason = L("综合占优", "Overall lead") end
    elseif winPct <= 42 then
        -- 落后/危急时只展示负向劣势原因，绝不出现「落后（烧塔快）」的矛盾
        if mT.dead > eT.dead then reason = string.format(L("少拆%d塔", "-%dT"), mT.dead - eT.dead)
        elseif mT.burn > eT.burn then reason = string.format(L("少烧%d塔", "-%d burn"), mT.burn - eT.burn)
        elseif leadSec and leadSec <= -15 then reason = L("烧塔慢 ", "Burn -") .. mm(-leadSec)
        elseif myHomeDanger then reason = L("基地告急", "Base GY danger")
        elseif oppGy > myGy then reason = L("墓地劣势", "GY behind")
        else reason = L("综合落后", "Overall behind") end
    else
        if leadSec and math.abs(leadSec) >= 15 then
            reason = leadSec > 0 and (L("烧塔快 ", "Burn +") .. mm(leadSec)) or (L("烧塔慢 ", "Burn -") .. mm(-leadSec))
        elseif eT.burn > 0 and mT.burn > 0 then reason = L("互烧对冲", "Base race")
        else reason = L("势均力敌", "Even fight") end
    end

    -- 一句话战术建议
    local tip
    if myGenAtk or myHomeDanger then
        tip = L("建议：基地告急！优先回防保急救站与将军", "Tip: Defend base GY / General now!")
    elseif eT.alive == 0 then
        tip = L("建议：敌塔已清（0元帅），集结速推敌方将军！", "Tip: 0 marshals left - pull enemy General!")
    elseif winPct >= 58 and mT.burn > 0 and eT.burn > mT.burn then
        tip = L("建议：多烧敌塔领先，保住己方完好塔稳推！", "Tip: Ahead on towers - guard ours & push!")
    elseif leadSec and leadSec <= -20 and winPct < 58 then
        tip = L("建议：对冲偏慢，派小队回救最短塔拖时间！", "Tip: Behind on burn - recap shortest tower!")
    elseif eT.burn >= 2 and leadSec and leadSec >= 15 then
        tip = L("建议：烧塔领先，守住敌塔与前线墓地稳推！", "Tip: Ahead on burn - guard towers & push!")
    elseif eT.burn > 0 and not oppHomeTaken then
        tip = string.format(L("建议：抢开%s，等敌塔烧完直接开将军", "Tip: Cap %s and prep General pull"), oppHome and oppHome.name or L("敌方急救站", "enemy base GY"))
    else
        tip = L("建议：先抢前线墓地与敌塔，建立烧塔优势", "Tip: Take forward GY & start burning towers")
    end

    return { win = winPct, tier = tier, reason = reason, tip = tip, leadSec = leadSec, r = r, g = g, b = b }
end

-- 生成发送到战场频道的 AI 战局精简战报（仅由玩家主动点击触发，M.SendBG 负责加前缀与去色码）
function A.ReportText()
    local ai = A.Analyze()
    if not ai then return nil end
    local s = A.TowerSummary()
    local mm = (A.M and A.M.MMSS) or function(v) return tostring(math.floor(v)) end
    local eInfo = s.eAlive == 0 and L("敌塔全毁", "0 enemy towers")
        or (s.eBurn > 0 and string.format(L("敌剩%d塔(%d在烧%s)", "Enemy %dT(%d burn%s)"), s.eAlive, s.eBurn, s.eFast and ("," .. mm(s.eFast)) or "")
        or string.format(L("敌剩%d塔", "Enemy %dT"), s.eAlive))
    local mInfo = s.mBurn > 0 and string.format(L("我剩%d塔(%d在烧)", "Ours %dT(%d burn)"), s.mAlive, s.mBurn) or string.format(L("我剩%d塔", "Ours %dT"), s.mAlive)
    return string.format(L("战局：%s（%s）· 胜率%d%%；%s，%s；%s", "Status: %s (%s) · Win %d%%; %s, %s; %s"),
        ai.tier, ai.reason, ai.win, mInfo, eInfo, ai.tip)
end

function A.HeaderLines()
    if not get("av") or not get("avBoss") then return {} end
    local s = A.TowerSummary()
    local my = mine()
    local eGrp = my == "Alliance" and "htower" or "atower"
    local mGrp = my == "Alliance" and "atower" or "htower"
    local eDots = towerDots(eGrp)
    local mDots = towerDots(mGrp)
    local out = {}
    local mm = A.M and A.M.MMSS or function(v) return tostring(math.floor(v)) end
    -- 1. AI 实时胜率与领先分析（带可视化胜率进度条 pct = 0..1）
    local ai = A.Analyze()
    if ai then
        out[#out + 1] = {
            string.format(L("AI战局：%s（%s）", "AI: %s (%s)"), ai.tier, ai.reason),
            string.format(L("胜率%d%%", "%d%%"), ai.win),
            ai.r, ai.g, ai.b,
            ai.win / 100
        }
        -- #1 下一步最佳目标（左键地图打标 / 右键复制战术指挥）
        local nt = A.NextTarget(ai)
        if nt then
            out[#out + 1] = {
                nt.text,
                L("标/报", "Pin"),
                nt.r, nt.g, nt.b,
                nil,
                { kind = "target", px = nt.px, py = nt.py, name = nt.name, callout = nt.callout, tip = ai.tip }
            }
        else
            out[#out + 1] = { ai.tip, "", 0.82, 0.88, 0.96 }
        end
    end
    -- 2. 4 塔点阵对战条 + #2 烧塔竞速时间轴
    if s.eAlive == 0 then
        out[#out + 1] = { L("敌塔已清（0 元帅）· 可开将军！", "0 enemy towers - PULL GENERAL!"), L("开怪!", "GO!"), 0.25, 1, 0.35 }
    else
        local leftTxt = string.format(L("我塔 %s  |cff777777vs|r  敌塔 %s", "Ours %s |cff777777vs|r Enemy %s"), mDots ~= "" and mDots or tostring(s.mAlive), eDots ~= "" and eDots or tostring(s.eAlive))
        local rightTxt
        if s.eBurn > 0 and s.eFast then
            rightTxt = L("敌-", "E-") .. mm(s.eFast)
        elseif s.mBurn > 0 and s.mFast then
            rightTxt = L("我-", "O-") .. mm(s.mFast)
        elseif s.eBurn > 0 then
            rightTxt = string.format(L("烧敌%d", "E-%d"), s.eBurn)
        elseif s.mBurn > 0 then
            rightTxt = string.format(L("我烧%d", "O-%d"), s.mBurn)
        else
            rightTxt = string.format(L("%d元帅", "%dM"), s.eAlive)
        end
        local cr, cg, cb = 0.92, 0.94, 0.98
        if s.eBurn > 0 then cr, cg, cb = 0.35, 1, 0.55
        elseif s.mBurn > 0 then cr, cg, cb = 1, 0.72, 0.25 end
        out[#out + 1] = { leftTxt, rightTxt, cr, cg, cb }
    end
    local race = A.RaceSummary()
    if race then
        out[#out + 1] = {
            race.text,
            race.right,
            race.r, race.g, race.b,
            race.pct,
            { kind = "race", detail = race.detail, callout = race.callout }
        }
    end
    -- 全团召唤 / 护甲升级进度（由 PvPAVTurnIn 对话自动解析）
    if A.progress then
        for _, p in pairs(A.progress) do
            if p.cur and p.tot then
                out[#out + 1] = { p.label, string.format("%d/%d", p.cur, p.tot), p.cur >= p.tot and 0.3 or 0.55, 0.95, 0.9 }
            end
        end
    end
    return out
end

-- ---------- 计时器面板里的奥山行 ----------
function A.Lines()
    local out = {}
    local t = now()
    local my = mine()
    if get("avReinf") and A.reinf then
        out[#out + 1] = { L("增援", "Reinforcements"), string.format("%s %s / %s %s", L("联", "A"), tostring(A.reinf.Alliance or "?"), L("部", "H"), tostring(A.reinf.Horde or "?")), 0.9, 0.9, 0.9 }
        local side, secs = A.Predict()
        if side then
            out[#out + 1] = { string.format(L("按掉速 %s先归零", "%s runs out first"), fname(side)), A.M.MMSS and A.M.MMSS(secs) or "", side == my and 1 or 0.4, side == my and 0.4 or 1, 0.4 }
        end
    end
    if get("avBoss") or get("avCaptain") or get("avSummon") then
        for _, k in ipairs(A.BOSS_ORDER) do
            local b, x = A.BOSS[k], A.hp[k]
            local want = (b.gen and get("avBoss")) or (b.sum and get("avSummon")) or (not b.gen and not b.sum and get("avCaptain"))
            if want and x and t - x.at < 30 then
                local r, g, bl = A.M.FRGB(b.side)
                out[#out + 1] = { L(b.cn, b.en), string.format("%d%%", math.floor(x.pct * 100 + 0.5)), r, g, bl }
            end
        end
    end
    if get("avSummon") and A.summoned then
        for k, at in pairs(A.summoned) do
            local b = A.BOSS[k]
            local r, g, bl = A.M.FRGB(b.side)
            out[#out + 1] = { string.format(L("%s已降临", "%s summoned"), L(b.cn, b.en)), A.M.MMSS and A.M.MMSS(t - at) or "", r, g, bl }
        end
    end
    if get("avMine") and not (A.M.Get("timer") and A.M.Get("timerAll")) then   -- 12-16 据点全状态开着时矿洞在「矿洞」组里，这里不重复
        for _, k in ipairs({ "irondeep", "coldtooth" }) do
            local m = A.mines[k]
            if m then local r, g, bl = A.M.FRGB(m.owner); out[#out + 1] = { L(A.MINES[k].cn, A.MINES[k].en), m.owner == "NPC" and L("怪物", "mobs") or fname(m.owner), r, g, bl } end
        end
    end
    if get("avItems") then
        for _, it in ipairs(A.ITEMS) do
            local c = A.cnt[it.id] or 0
            if c > 0 then
                local s = tostring(c)
                if it.n then s = s .. "/" .. it.n end
                out[#out + 1] = { itemName(it), s, (it.n and c >= it.n) and 0.3 or 0.85, (it.n and c >= it.n) and 1 or 0.85, (it.n and c >= it.n) and 0.4 or 0.85 }
            end
        end
    end
    return out
end

-- ---------- 进 / 出 / 每秒 ----------
local acc = 0
function A.Tick()
    if not get("av") then return end
    acc = acc + 1
    if get("avBoss") or get("avCaptain") or get("avSummon") then A.ScanBoss() end
    if acc % 2 == 0 and get("avReinf") then A.TickReinf() end
    if acc % 3 == 0 then
        A.ScanItems()
        if get("avInsignia") and A.LayoutInsignia then
            local nid = A.BestInsignia()
            if nid ~= A.insigniaId then
                if A.M and A.M.Combat and A.M.Combat() then A.M.pending = true
                else A.LayoutInsignia(true) end
            end
        end
    end
    if A.ScanForces and get("avMap") then A.ScanForces() end
    -- 检测我方大本营墓地（急救站/救济所）刚被敌方开点 → 提醒徽记回防
    local my = mine()
    local homeKey = my == "Alliance" and 1 or 7
    local hb = A.M and A.M.bases and A.M.bases[homeKey]
    local enemyCap = my == "Alliance" and "Hcap" or "Acap"
    if hb and hb.st == enemyCap then
        if not A._homeWarned then
            A._homeWarned = true
            A.CheckInsignia(string.format(L("%s被偷", "%s under attack"), hb.name))
        end
    else
        A._homeWarned = nil
    end
end
function A.Enter(M)
    A.M = M
    A.mines, A.hp, A.hist, A.said, A.log, A.progress = {}, {}, {}, {}, {}, {}
    A.summoned, A.dead, A.genAt, A.reinf, A._homeWarned = nil, nil, nil, nil, nil
    A.cnt, A.told = {}, {}
    A.ScanItems()
    -- 进场时已经够数的不提醒（只在跨过门槛那一刻提醒）
    for _, it in ipairs(A.ITEMS) do if it.n and (A.cnt[it.id] or 0) >= it.n then A.told[it.id] = true end end
    if A.TurnInEnter then A.TurnInEnter() end
    if A.ScanForces then A.ScanForces() end
end
function A.Leave()
    if A.TurnInLeave then A.TurnInLeave() end
    if A.LayoutMap then A.LayoutMap(false) end
    if A.LayoutInsignia then A.LayoutInsignia(false) end
    A.mines, A.hp, A.hist, A.said, A.log, A.progress = {}, {}, {}, {}, {}, {}
    A.summoned, A.dead, A.genAt, A.reinf, A._homeWarned = nil, nil, nil, nil, nil
    A.cnt, A.told = {}, {}
end
A.mines, A.hp, A.log, A.progress = {}, {}, {}, {}
