-- 12-15 一键把我的装备发给队长求组（HOLD，整个子插件）
--   玩家「这个插件为何看不了装等」→ 用户「装等旁边一个按钮，一键发给队长求组，带上装备，目的是提高进组率，特别是团本」
--   两个入口：① 角色面板「平均装等 X」旁「发给队长」：发给 当前目标（其他玩家）→ 否则最近一个跟你密语的人 → 都没有就提示
--             ② 副本组队「求组」列表每条组人消息「申请」旁「附装备」：发给那条消息的队长
--   发的内容（⛔ 用户拍板「只发官方数据」，11-25 无限团本招募治理公告）：
--     第 1 条「装等 58.3 · 防护战士（坦克）· 装备如下」= 平均装等数字 + 天赋点数最多那一系 + 职业 + 职责；
--     随后身上装备的物品链接（GetInventoryItemLink 原样，跳过衬衣 / 战袍 / 空格），按 255 字节打包成若干条，条与条间隔 0.5 秒
--   ⛔ 只在玩家自己点按钮时发（不自动、不定时）；不算 / 不发附魔率、评分、强度这类自定义指标；不排序 / 不筛人
--   ⛔ 发出去的话不带插件名；对外文字一律 ns.ChatL（服务器地区决定语言），界面文字 ns.L
--   ⛔ 同一个人 30 秒内重复点只提示、不重发
--   开关：设置 → 装备「装等」组「显示『发给队长』按钮」（登记在组队信标 GearApplyHook.lua，默认开；存档 ns.db.gearApply.off = true 为关）
--   ⛔ 这里的文件都晚于主插件加载：文件头一律 ns = _G.GearInsightForever or ns
local _, ns = ...; ns = _G.GearInsightForever or ns
local L = function(cn, en) return ns.L(cn, en) end
local CL = function(cn, en) return ns.ChatL(cn, en) end

local GA = { last = {}, CD = 30, GAP = 0.5, MAX = 255 }
ns.GearApply = GA

local function clean(v)
    if v == nil or (ns.Secret and ns.Secret(v)) then return nil end
    return v
end
local function now() return (GetTime and GetTime()) or 0 end

function GA.On() local g = ns.db and ns.db.gearApply; return not (g and g.off == true) end

-- ---------- 装备链接 ----------
-- 装备栏号：头 颈 肩 背 胸 腕 手 腰 腿 脚 戒指×2 饰品×2 主手 副手 远程；⛔ 4 衬衣 / 19 战袍 / 0 弹药不发
GA.SLOTS = { 1, 2, 3, 15, 5, 9, 10, 6, 7, 8, 11, 12, 13, 14, 16, 17, 18 }
GA.SKIP = { [0] = true, [4] = true, [19] = true }
function GA.Links()
    local out = {}
    if not GetInventoryItemLink then return out end
    for _, id in ipairs(GA.SLOTS) do
        if not GA.SKIP[id] then
            local ok, link = pcall(GetInventoryItemLink, "player", id)
            link = ok and clean(link)
            if type(link) == "string" and link ~= "" then out[#out + 1] = link end
        end
    end
    return out
end

-- 链接按字节上限打包：一条里放得下就空格接上，放不下另起一条；单个链接超长（不会出现）丢掉
function GA.Pack(links, limit)
    limit = limit or GA.MAX
    local msgs, cur = {}, ""
    for _, l in ipairs(links or {}) do
        if #l <= limit then
            if cur == "" then cur = l
            elseif #cur + 1 + #l <= limit then cur = cur .. " " .. l
            else msgs[#msgs + 1] = cur; cur = l end
        end
    end
    if cur ~= "" then msgs[#msgs + 1] = cur end
    return msgs
end

-- ---------- 职业 / 专精 / 职责（游戏原生：职业 + 天赋点数最多的系）----------
local CLS = { WARRIOR = { "战士", "Warrior" }, PALADIN = { "圣骑士", "Paladin" }, HUNTER = { "猎人", "Hunter" },
    ROGUE = { "盗贼", "Rogue" }, PRIEST = { "牧师", "Priest" }, SHAMAN = { "萨满祭司", "Shaman" },
    MAGE = { "法师", "Mage" }, WARLOCK = { "术士", "Warlock" }, DRUID = { "德鲁伊", "Druid" } }
-- 天赋系（按 GetTalentTabInfo 的序号 1 / 2 / 3）
GA.TREES = {
    WARRIOR = { { "武器", "Arms" }, { "狂怒", "Fury" }, { "防护", "Protection" } },
    PALADIN = { { "神圣", "Holy" }, { "防护", "Protection" }, { "惩戒", "Retribution" } },
    HUNTER = { { "野兽控制", "Beast Mastery" }, { "射击", "Marksmanship" }, { "生存", "Survival" } },
    ROGUE = { { "刺杀", "Assassination" }, { "战斗", "Combat" }, { "敏锐", "Subtlety" } },
    PRIEST = { { "戒律", "Discipline" }, { "神圣", "Holy" }, { "暗影", "Shadow" } },
    SHAMAN = { { "元素", "Elemental" }, { "增强", "Enhancement" }, { "恢复", "Restoration" } },
    MAGE = { { "奥术", "Arcane" }, { "火焰", "Fire" }, { "冰霜", "Frost" } },
    WARLOCK = { { "痛苦", "Affliction" }, { "恶魔学识", "Demonology" }, { "毁灭", "Destruction" } },
    DRUID = { { "平衡", "Balance" }, { "野性战斗", "Feral Combat" }, { "恢复", "Restoration" } },
}
-- 天赋系（英文名）→ 职责（没写 = 伤害输出；德鲁伊野性看副本组队里选的职责）
local TREE_ROLE = { WARRIOR = { Protection = "TANK" }, PALADIN = { Holy = "HEALER", Protection = "TANK" }, PRIEST = { Discipline = "HEALER", Holy = "HEALER" },
    SHAMAN = { Restoration = "HEALER" }, DRUID = { Restoration = "HEALER" } }
local CAN = { TANK = { WARRIOR = true, PALADIN = true, DRUID = true }, HEALER = { PRIEST = true, PALADIN = true, DRUID = true, SHAMAN = true } }
local ROLE = { TANK = { "坦克", "Tank" }, HEALER = { "治疗", "Healer" }, DAMAGER = { "伤害输出", "DPS" } }

function GA.MyClass()
    if not UnitClass then return nil end
    local _, c = UnitClass("player")
    return clean(c)
end
-- 点数最多的系（< 10 点 = 还没定，nil）；不同客户端返回位置不同，取第一个像投点数的整数（同 _Class Keys.MainTree）
function GA.MainTree()
    if not GetTalentTabInfo then return nil end
    local best, bp = nil, -1
    for i = 1, 3 do
        local ok, a, b, c, d, e = pcall(GetTalentTabInfo, i)
        if ok then
            local pts = 0
            for _, v in ipairs({ a, b, c, d, e }) do
                v = clean(v)
                if type(v) == "number" and v >= 0 and v <= 61 and v == math.floor(v) and v ~= i then pts = v; break end
            end
            if pts > bp then best, bp = i, pts end
        end
    end
    return (bp >= 10) and best or nil
end
-- 我的天赋系 → 中文名, 英文名：先用内核 ns.MyMainTree（配点码，《无限》天赋走 Trait 接口）+ 天赋树骨架的系名（和申请私聊同一来源）；
--   读不到再退回经典 GetTalentTabInfo（≥ 10 点才算）+ 上面的系名表
function GA.Spec(cls)
    local ok, ti = pcall(ns.MyMainTree or error)
    if ok and ti and ns.TalentTrees and ns._ClassKey then
        local ok2, trees = pcall(ns.TalentTrees, ns._ClassKey())
        local tr = ok2 and type(trees) == "table" and trees[ti]
        if tr and (tr.c or tr.n) then return tr.c or tr.n, tr.n or tr.c end
    end
    local i = GA.MainTree()
    local t = i and GA.TREES[cls or ""] and GA.TREES[cls][i]
    if t then return t[1], t[2] end
    return nil
end
function GA.Role(cls, specEn)
    -- 副本组队里自己选过职责（这个职业能打的）就用它：和申请私聊写的一致
    local dc = ns.db and ns.db.dchat
    local r = dc and dc.role
    if r == "DAMAGER" or (r and CAN[r] and CAN[r][cls or ""]) then return r end
    return (specEn and TREE_ROLE[cls or ""] and TREE_ROLE[cls][specEn]) or "DAMAGER"
end
-- 「防护战士（坦克）」/「Protection Warrior (Tank)」；还没点天赋 = 只写职业
function GA.WhoText()
    local cls = GA.MyClass()
    local c = CLS[cls or ""]
    local scn, sen = GA.Spec(cls)
    local name
    if c then
        name = scn and CL(scn .. c[1], (sen or scn) .. " " .. c[2]) or CL(c[1], c[2])
    else
        name = clean(UnitClass and UnitClass("player")) or "?"
    end
    local role = ROLE[GA.Role(cls, sen)]
    return string.format(CL("%s（%s）", "%s (%s)"), name, CL(role[1], role[2]))
end

-- 第 1 条：「装等 58.3 · 防护战士（坦克）· 装备如下」（平均装等 = 内核 ItemLevel.lua 那个数，和角色面板顶上一致）
function GA.Header()
    local IL = ns.ItemLevel
    local avg = IL and IL.Average and IL.Average()
    local who = GA.WhoText()
    if avg then
        return string.format(CL("装等 %.1f · %s · 装备如下", "iLvl %.1f · %s · gear below"), avg, who)
    end
    return string.format(CL("%s · 装备如下", "%s · gear below"), who)
end

function GA.Messages()
    local msgs = { GA.Header() }
    for _, m in ipairs(GA.Pack(GA.Links())) do msgs[#msgs + 1] = m end
    return msgs
end

-- ---------- 发给谁 ----------
-- 当前目标是其他（友方）玩家 → 目标；否则最近一个跟你密语的人；都没有 → nil
--   ⛔ 无限角色名是「名 姓」：GetUnitName(unit, true) 回全名（跨服带 -服务器），UnitName 只回名 = 密不到
function GA.PickTarget()
    local u = "target"
    if UnitExists and clean(UnitExists(u)) and UnitIsPlayer and clean(UnitIsPlayer(u)) and not (UnitIsUnit and clean(UnitIsUnit(u, "player"))) then
        local friend = true
        if UnitIsFriend then friend = clean(UnitIsFriend("player", u)) and true or false end
        if friend and GetUnitName then
            local ok, n = pcall(GetUnitName, u, true)
            n = ok and clean(n)
            if type(n) == "string" and n ~= "" then return n, "target" end
        end
    end
    local get = _G.ChatEdit_GetLastTellTarget
    if get then
        local ok, n = pcall(get)
        n = ok and clean(n)
        if type(n) == "string" and n ~= "" then return n, "tell" end
    end
    return nil
end

-- ---------- 发 ----------
local function short(n) return type(n) == "string" and (n:match("^[^-]+") or n) or "?" end
function GA.Send(target)
    target = clean(target)
    if type(target) ~= "string" or target == "" then
        ns.Print(L("先选中队长，或先跟他密语一句，再点「发给队长」", "Target the leader (or whisper them first), then click Send to leader"))
        return false, "none"
    end
    local t = GA.last[target]
    if t and now() - t < GA.CD then
        ns.Print(string.format(L("%d 秒内已经发给 %s 了，先别重发（%d 秒后可再发）", "Within %d s you already sent it to %s - try again in %d s"),
            GA.CD, short(target), math.ceil(GA.CD - (now() - t))))
        return false, "cd"
    end
    local send = (C_ChatInfo and C_ChatInfo.SendChatMessage) or SendChatMessage
    if not send then return false, "nosend" end
    local msgs = GA.Messages()
    GA.last[target] = now()
    pcall(send, msgs[1], "WHISPER", nil, target)
    for i = 2, #msgs do
        local m = msgs[i]
        if C_Timer and C_Timer.After then
            C_Timer.After(GA.GAP * (i - 1), function() pcall(send, m, "WHISPER", nil, target) end)
        else
            pcall(send, m, "WHISPER", nil, target)
        end
    end
    ns.Print(string.format(L("已把装等、职责和 %d 件装备密给 %s", "Sent your item level, role and %d items to %s"), #GA.Links(), short(target)))
    return true, #msgs
end

function GA.SendPicked()
    local n = GA.PickTarget()
    return GA.Send(n)
end

-- ---------- 按钮 ----------
local function tip(b, title, body)
    b:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:AddLine(title, 1, 0.82, 0)
        GameTooltip:AddLine(body, 1, 1, 1, true)
        GameTooltip:Show()
    end)
    b:SetScript("OnLeave", function() GameTooltip:Hide() end)
end
local TIP_BODY = function() return L("点一下把平均装等、职责专精和身上装备的物品链接密给对方（只发游戏里能看到的原始数据，30 秒内不重发）。发给谁：选中的玩家 → 最近跟你密语的人。设置 → 装备「装等」可关掉这个按钮",
    "Whispers your average item level, spec/role and equipped item links (game data only; not resent within 30 s). Goes to your target player, else the last person who whispered you. Hide it in Settings > Gear > Item level") end

-- 12-30 人物正上方「平均装等 + 发给队长」流光暗金磨砂玻璃一体化胶囊（v2：真渐变玻璃 + 羽化光束 + 零重叠对齐 CharacterLevelText）
local function avgTier(a)
    if a >= 65 then return "d678ff", 0.84, 0.47, 1.0
    elseif a >= 56 then return "52c0ff", 0.32, 0.75, 1.0
    elseif a >= 40 then return "45f7b0", 0.27, 0.97, 0.69
    else return "ffd24d", 1.0, 0.82, 0.30 end
end
local function mkTex(f, layer, sub, r, g, b, a)
    local t = f:CreateTexture(nil, layer, nil, sub)
    if t.SetColorTexture then t:SetColorTexture(r, g, b, a) end
    return t
end
-- WoW 12.x 渐变填充：先铺纯白再 SetGradient（VERTICAL: min=底, max=顶；HORIZONTAL: min=左, max=右）
local function setGrad(t, ori, r1, g1, b1, a1, r2, g2, b2, a2)
    if not t then return end
    if t.SetColorTexture then t:SetColorTexture(1, 1, 1, 1) end
    if t.SetGradient and CreateColor then
        pcall(t.SetGradient, t, ori, CreateColor(r1, g1, b1, a1), CreateColor(r2, g2, b2, a2))
    elseif t.SetColorTexture then
        t:SetColorTexture((r1 + r2) * 0.5, (g1 + g2) * 0.5, (b1 + b2) * 0.5, (a1 + a2) * 0.5)
    end
end
-- 双向羽化流光细线（中间最亮，左右渐变消隐，无生硬方框边）
local function mkBeam(f, layer, sub, point, y, h)
    local l = f:CreateTexture(nil, layer, nil, sub)
    local r = f:CreateTexture(nil, layer, nil, sub)
    l:SetPoint(point .. "RIGHT", f, point, 0, y); l:SetHeight(h)
    r:SetPoint(point .. "LEFT", f, point, 0, y); r:SetHeight(h)
    return l, r
end
local function colorBeam(l, r, cr, cg, cb, alpha, halfW)
    if l then l:SetWidth(halfW); setGrad(l, "HORIZONTAL", cr, cg, cb, 0, cr, cg, cb, alpha) end
    if r then r:SetWidth(halfW); setGrad(r, "HORIZONTAL", cr, cg, cb, alpha, cr, cg, cb, 0) end
end

local avgUi = setmetatable({}, { __mode = "k" })
local function skinAvgFrame(af, a)
    if not af then return end
    local u = avgUi[af]
    if not u then
        u = {}
        avgUi[af] = u
        local p = af.GetParent and af:GetParent()
        if p and p.GetFrameLevel and af.SetFrameLevel then af:SetFrameLevel((p:GetFrameLevel() or 1) + 12) end
        -- 1px 细腻香槟金描边 + 平滑垂直渐变曜石玻璃底板（无生硬双色横线）
        u.bdr = mkTex(af, "BACKGROUND", -3, 0.85, 0.70, 0.34, 0.45); u.bdr:SetAllPoints()
        u.bg = af:CreateTexture(nil, "BACKGROUND", nil, -2)
        u.bg:SetPoint("TOPLEFT", 1, -1); u.bg:SetPoint("BOTTOMRIGHT", -1, 1)
        setGrad(u.bg, "VERTICAL", 0.03, 0.04, 0.07, 0.94, 0.09, 0.11, 0.17, 0.92)
        -- 左侧柔光阶位晕染（横向羽化消隐，融入暗底，不显生硬）
        u.aura = af:CreateTexture(nil, "BACKGROUND", nil, -1)
        u.aura:SetPoint("TOPLEFT", 1, -1); u.aura:SetPoint("BOTTOMLEFT", 1, 1); u.aura:SetWidth(68)
        -- 顶部金色羽化能量光束 + 底部阶位色羽化流光
        u.tgL, u.tgR = mkBeam(af, "ARTWORK", 0, "TOP", 0, 1.5)
        u.btL, u.btR = mkBeam(af, "ARTWORK", 0, "BOTTOM", 0, 1.5)
        -- 左侧 2.5px 竖向渐变阶位光柱
        u.acc = af:CreateTexture(nil, "ARTWORK", nil, 1)
        u.acc:SetPoint("TOPLEFT", 1, -1); u.acc:SetPoint("BOTTOMLEFT", 1, 1); u.acc:SetWidth(2.5)
        -- 中间羽化竖分隔线（上下渐隐）
        u.divT = af:CreateTexture(nil, "ARTWORK", nil, 1); u.divT:SetSize(1, 9); u.divT:Hide()
        u.divB = af:CreateTexture(nil, "ARTWORK", nil, 1); u.divB:SetSize(1, 9); u.divB:Hide()
        setGrad(u.divT, "VERTICAL", 0.92, 0.76, 0.34, 0.45, 0.92, 0.76, 0.34, 0)
        setGrad(u.divB, "VERTICAL", 0.92, 0.76, 0.34, 0, 0.92, 0.76, 0.34, 0.45)
        -- 排版：清晰层级——柔银小标「平均装等」+ 醒目 14 号发光描边数字
        local font = af.t and af.t.GetFont and af.t:GetFont()
        if font and af.t.SetFont then pcall(af.t.SetFont, af.t, font, 10.5, "OUTLINE") end
        if af.t and af.t.SetShadowOffset then af.t:SetShadowOffset(1, -1) end
        u.num = af:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        local nfont = u.num.GetFont and u.num:GetFont()
        if nfont and u.num.SetFont then pcall(u.num.SetFont, u.num, nfont, 14, "OUTLINE") end
        if u.num.SetShadowOffset then u.num:SetShadowOffset(1, -1) end
        if af.EnableMouse then
            af:EnableMouse(true)
            af:SetScript("OnEnter", function(self)
                local avg = rawget(self, "_avg")
                if not (GameTooltip and avg) then return end
                GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
                GameTooltip:AddLine("|cff33ff99GearInsight|r · " .. string.format(L("平均装等 %.1f", "Avg iLvl %.1f"), avg), 1, 0.85, 0.30)
                GameTooltip:AddLine(L("按身上当前装备计算（双手武器且副手空时主手计两次）", "Calculated from equipped gear (2H with empty off-hand counts twice)"), 0.85, 0.88, 0.95, true)
                GameTooltip:Show()
            end)
            af:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
        end
    end
    a = a or rawget(af, "_avg")
    if a then
        local hex, r, g, b = avgTier(a)
        setGrad(u.acc, "VERTICAL", r * 0.55, g * 0.55, b * 0.55, 0.95, r, g, b, 1)
        setGrad(u.aura, "HORIZONTAL", r, g, b, 0.16, r, g, b, 0)
        if af.t then af.t:SetText("|cff9aa7bd" .. L("平均装等", "iLvl") .. "|r") end
        if u.num then u.num:SetText(string.format("|cff%s%.1f|r", hex, a)) end
        u._r, u._g, u._b = r, g, b
    end
    local has = GA.pb and GA.pb.IsShown and GA.pb:IsShown()
    local lw = (af.t and af.t.GetStringWidth and tonumber(af.t:GetStringWidth())) or 44
    local nw = (u.num and u.num.GetStringWidth and tonumber(u.num:GetStringWidth())) or 34
    local leftW = math.max(94, math.ceil(lw + nw) + 26)
    local btnW = 86
    local totalW = has and (leftW + btnW + 6) or (leftW + 4)
    af:SetSize(totalW, 27)
    colorBeam(u.tgL, u.tgR, 1, 0.85, 0.35, 0.92, math.floor(totalW * 0.42))
    colorBeam(u.btL, u.btR, u._r or 0.27, u._g or 0.97, u._b or 0.69, 0.72, math.floor(totalW * 0.36))
    if af.t then af.t:ClearAllPoints(); af.t:SetPoint("LEFT", af, "LEFT", 11, 0) end
    if u.num then u.num:ClearAllPoints(); u.num:SetPoint("LEFT", af.t, "RIGHT", 5, 0) end
    if u.divT and u.divB then
        u.divT:SetShown(has and true or false); u.divB:SetShown(has and true or false)
        if has then
            u.divT:ClearAllPoints(); u.divT:SetPoint("BOTTOMRIGHT", af, "RIGHT", -(btnW + 4), 0)
            u.divB:ClearAllPoints(); u.divB:SetPoint("TOPRIGHT", af, "RIGHT", -(btnW + 4), 0)
        end
    end
    if has then
        GA.pb:ClearAllPoints()
        GA.pb:SetPoint("TOPRIGHT", af, "TOPRIGHT", -1, -1)
        GA.pb:SetPoint("BOTTOMRIGHT", af, "BOTTOMRIGHT", -1, 1)
        GA.pb:SetWidth(btnW)
    end
    -- 定位：优先紧贴 CharacterLevelText（「等级51 圣骑士」）正下方 6px，确保 100% 居中于人物正上方且绝不重叠等级字
    local p = _G.PaperDollFrame or _G.CharacterFrame
    local lvl, h, ha = _G.CharacterLevelText, _G.CharacterHeadSlot, _G.CharacterHandsSlot
    af:ClearAllPoints()
    if lvl and lvl.IsShown and lvl:IsShown() then
        af:SetPoint("TOP", lvl, "BOTTOM", 0, -6)
    elseif p and h and ha and h.IsShown and h:IsShown() and ha.IsShown and ha:IsShown() then
        if not u.host then u.host = CreateFrame("Frame", nil, p); u.host:SetHeight(27) end
        u.host:ClearAllPoints(); u.host:SetPoint("TOPLEFT", h, "TOPRIGHT", 0, 10); u.host:SetPoint("TOPRIGHT", ha, "TOPLEFT", 0, 10)
        af:SetPoint("CENTER", u.host, "CENTER", 0, 0)
    elseif p then
        af:SetPoint("TOP", p, "TOP", 0, -56)
    end
end
if ns.ItemLevel then ns.ItemLevel.StyleAvg = skinAvgFrame end

-- 12-30 无缝一体化暗金流光「发给队长」按钮（无套娃边框、无生硬横缝：平滑琥珀金玻璃渐变 + 透明聊天矢量图标 + 悬停流光辉光）
local function makeLeaderBtn(parent)
    local b = CreateFrame("Button", nil, parent)
    b:SetSize(86, 25)
    local bg = b:CreateTexture(nil, "BACKGROUND", nil, -1); bg:SetAllPoints()
    local topLine = b:CreateTexture(nil, "ARTWORK", nil, 0); topLine:SetPoint("TOPLEFT", 4, 0); topLine:SetPoint("TOPRIGHT", -4, 0); topLine:SetHeight(1)
    local ic = b:CreateTexture(nil, "ARTWORK", nil, 1)
    ic:SetSize(13, 13); ic:SetPoint("LEFT", 8, 0)
    ic:SetTexture("Interface\\ChatFrame\\UI-ChatIcon-Chat-Up")
    if ic.SetVertexColor then ic:SetVertexColor(1, 0.88, 0.45) end
    local fs = b:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    local font = fs.GetFont and fs:GetFont()
    if font and fs.SetFont then pcall(fs.SetFont, fs, font, 11, "OUTLINE") end
    if fs.SetShadowOffset then fs:SetShadowOffset(1, -1) end
    fs:SetPoint("LEFT", 22, 0); fs:SetPoint("RIGHT", -5, 0); fs:SetJustifyH("CENTER")
    if b.SetFontString then b:SetFontString(fs) end
    b:SetText(L("发给队长", "Send to leader"))
    local function setHover(on)
        if on then
            setGrad(bg, "VERTICAL", 0.52, 0.34, 0.06, 0.45, 0.96, 0.72, 0.18, 0.38)
            if topLine.SetColorTexture then topLine:SetColorTexture(1, 0.92, 0.50, 0.95) end
            if fs.SetTextColor then fs:SetTextColor(1, 1, 1) end
            if ic.SetVertexColor then ic:SetVertexColor(1, 0.96, 0.72) end
        else
            setGrad(bg, "VERTICAL", 0.20, 0.14, 0.04, 0.30, 0.78, 0.56, 0.16, 0.20)
            if topLine.SetColorTexture then topLine:SetColorTexture(1, 0.84, 0.35, 0.45) end
            if fs.SetTextColor then fs:SetTextColor(1, 0.90, 0.55) end
            if ic.SetVertexColor then ic:SetVertexColor(1, 0.86, 0.42) end
        end
    end
    setHover(false)
    b:SetScript("OnEnter", function(self)
        setHover(true)
        if GameTooltip then
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:AddLine(L("发给队长", "Send to leader"), 1, 0.85, 0.25)
            GameTooltip:AddLine(TIP_BODY(), 1, 1, 1, true)
            GameTooltip:Show()
        end
    end)
    b:SetScript("OnLeave", function() setHover(false); if GameTooltip then GameTooltip:Hide() end end)
    b:SetScript("OnMouseDown", function() fs:SetPoint("LEFT", 22, -1); ic:SetPoint("LEFT", 8, -1) end)
    b:SetScript("OnMouseUp", function() fs:SetPoint("LEFT", 22, 0); ic:SetPoint("LEFT", 8, 0) end)
    return b
end

-- 角色面板「平均装等 X」一体化居中胶囊右侧（统一居中在人物模型正上方）
function GA.UpdatePanel()
    local p = _G.PaperDollFrame or _G.CharacterFrame
    if not p then return end
    local b = GA.pb
    local IL = ns.ItemLevel
    if IL then IL.StyleAvg = skinAvgFrame end
    local af = IL and rawget(IL, "avgFrame")
    if not GA.On() then
        if b then b:Hide() end
        if af then skinAvgFrame(af) end
        return
    end
    if not b then
        b = makeLeaderBtn(p)
        b:SetScript("OnClick", function() GA.SendPicked() end)
        GA.pb = b
    end
    b:Show()
    if af and af.IsShown and af:IsShown() then
        if b.SetParent then b:SetParent(af) end
        if b.SetFrameLevel and af.GetFrameLevel then b:SetFrameLevel((af:GetFrameLevel() or 1) + 2) end
        skinAvgFrame(af)
    else
        if b.SetParent then b:SetParent(p) end
        b:ClearAllPoints()
        local h, ha = _G.CharacterHeadSlot, _G.CharacterHandsSlot
        if h and ha and h.IsShown and h:IsShown() and ha.IsShown and ha:IsShown() then
            b:SetPoint("BOTTOM", h, "TOPRIGHT", 60, 8)
        else
            b:SetPoint("TOP", p, "TOP", 92, -55)
        end
        -- 装等行可能比本函数晚一帧画出来：下一帧再贴一次（只补一次）
        if not af and not GA._retry and C_Timer and C_Timer.After then
            GA._retry = true
            C_Timer.After(0, function() GA._retry = nil; if rawget(ns.ItemLevel or {}, "avgFrame") then pcall(GA.UpdatePanel) end end)
        end
    end
end

-- 副本组队「求组」列表一行（DungeonChat.lua 画完一行调 ns.GearApplyRow → 这里）：组人消息「申请」/「私聊」旁加「附装备」
local RIGHT_OFF, RIGHT_ON = -134, -190
function GA.DecorateRow(r, p)
    if not r then return end
    local b = rawget(r, "giGear")
    local show = GA.On() and p and not p.lfg and p.author and true or false
    if not show then
        if b then b:Hide(); r.t:SetPoint("RIGHT", RIGHT_OFF, 0); r.s:SetPoint("RIGHT", RIGHT_OFF, 0) end
        return
    end
    if not b then
        b = ns.Button(r, L("附装备", "+Gear"), 52, 22)
        b:SetPoint("RIGHT", r.w or r.b or r, (r.w or r.b) and "LEFT" or "RIGHT", -4, 0)
        tip(b, L("附装备", "+Gear"), L("把平均装等、职责专精和身上装备的物品链接密给这位队长（只发游戏原始数据，30 秒内不重发）。设置 → 装备「装等」可关掉",
            "Whisper this leader your average item level, spec/role and equipped item links (game data only; not resent within 30 s). Hide it in Settings > Gear > Item level"))
        rawset(r, "giGear", b)
    end
    local who = p.author
    b:SetScript("OnClick", function() GA.Send(who) end)
    r.t:SetPoint("RIGHT", RIGHT_ON, 0); r.s:SetPoint("RIGHT", RIGHT_ON, 0)
    b:Show()
end

-- 开关变了：面板按钮 + 副本组队列表重画
function GA.Refresh()
    pcall(GA.UpdatePanel)
    local DC = ns.DungeonChat
    if DC and DC.Render then pcall(DC.Render) end
end
