-- 12-14 驱散面板（1.14.7 解除 HOLD，职业专属，开关默认关）
--   来历：用户「做驱散面板」：屏幕上放一个小队伍框，只在有人中了你能驱的减益时，那个人的格子才亮；颜色区分魔法 / 诅咒 / 毒 / 疾病，
--     按职业只亮你能驱的类型；直接点亮起的格子 = 对他施放驱散（左键 / 右键各一种），战斗中可用；只剩一个人要驱时格子特别显眼；可选提示音。
--   12-15 用户截图「优化」（灰格子、名字截断、没血条、看不出谁中了什么）→ 改版：
--     · 格子 = 深底 + 职业色暗血条 + 职业色名字（太长自动缩字号，悬停看全名）；有能驱的减益：边框 + 底色染成类型色、第二行显示
--       减益图标 / 层数 / 类型 / 剩余秒数，右上角标「左 / 右」= 点哪个键；驱不了的类型只在「也标出驱不了的」打开时灰显
--     · 超出驱散距离（看不见 / 太远）整格变暗；可选「只显示有可驱散减益的人」（其它格子隐身但位置不动，战斗中不能挪安全按钮）
--     · 标题收成一行「驱散 · 左清洁 右纯净」，说明挪进鼠标提示；动效克制：只有「只剩一个人要驱」那一格呼吸，可关
--     · 每个新显示项都有设置开关（默认开的用 noXxx 存「关」）
--   ⛔ 通用驱散框机制，自己设计的外观 / 代码，不照搬任何现有插件
--   ① 框体：容器 GIFvDispelPanel（普通 Frame 贴 UIParent，有安全子按钮 = 被连带保护 → 战斗中不 Show / Hide / 挪 / 改大小）
--      每个队员一个 SecureActionButtonTemplate 按钮：unit = 队员单位、type1 / spell1 = 左键驱散、type2 / spell2 = 右键驱散
--      按钮只在战斗外按名单建 / 排（GROUP_ROSTER_UPDATE 节流 0.5 秒）；战斗中名单变了 = 记下、提示一句、脱战再重建
--   ② 亮 / 暗：只改贴图 / 文字 / 血条值 / 整格透明度（SetVertexColor / SetText / SetFont / SetValue / SetAlpha），
--      ⛔ 战斗中会跑的函数里没有 SetAttribute / Show / Hide / SetPoint / SetSize / ClearAllPoints / EnableMouse
--      文字 / 图标都挂在血条（普通 StatusBar 子框体）上：子框体画在按钮自己的贴图上面
--   ③ 读减益：UnitDebuff / UnitAura(HARMFUL)（名字、图标、层数、类型、时长、到期），没有就 C_UnitAuras；距离 IsSpellInRange，
--      技能对不上时退到 UnitInRange / UnitIsVisible（经典客户端没有「视野」接口，挡视线判断不了）
--   ④ 职业 → 驱散：按已学技能（IsSpellKnown / IsPlayerSpell，任一级都算；按名字施放 = 自动最高级），名字走 GetSpellInfo（客户端语言），查不到用下面中英表
--   触发：组队信标 _Group 的 DispelHook.lua（开关开着 + 能驱散的职业才 LoadAddOn；其它职业零加载）
--   ⛔ 不给暴雪全局赋值；这里的文件晚于主插件加载：ns = _G.GearInsightForever or ns
local _, ns = ...; ns = _G.GearInsightForever or ns
if ns.Dispel then return end
local D = {}
ns.Dispel = D
local L = function(cn, en) return ns.L and ns.L(cn, en) or cn end
-- 每个格子的状态放在表里（不往框体上挂字段）：U = 单位、S = 我能驱的类型（12.0 战斗中保密光环为 "Secret"）、O = 驱不了的类型、
--   I / C / X / AID = 显示的那个减益的图标 / 层数 / 到期时间 / auraInstanceID、F / R = 超出距离 / 保密距离布尔、N = 当前名字（缩字号用）
D.U, D.S, D.O = {}, {}, {}
D.I, D.C, D.X, D.F, D.N = {}, {}, {}, {}, {}
D.AID, D.R, D.KR, D.CD = {}, {}, {}, {}

local WHITE = "Interface\\Buttons\\WHITE8X8"
local GLOW = "Interface\\Buttons\\UI-ActionButton-Border"

-- 技能：id 列表（任一级学会就算）· 中英名（GetSpellInfo 拿不到时兜底）· 能驱的类型
D.SPELLS = {
    dispelMagic = { ids = { 527, 988 }, cn = "驱散魔法", en = "Dispel Magic", t = { Magic = true } },
    abolishDisease = { ids = { 552 }, cn = "驱除疾病", en = "Abolish Disease", t = { Disease = true } },
    cureDiseasePr = { ids = { 528 }, cn = "祛病术", en = "Cure Disease", t = { Disease = true } },
    cleanse = { ids = { 4987 }, cn = "清洁术", en = "Cleanse", t = { Magic = true, Poison = true, Disease = true } },
    purify = { ids = { 1152 }, cn = "纯净术", en = "Purify", t = { Poison = true, Disease = true } },
    curePoisonSh = { ids = { 526 }, cn = "消毒术", en = "Cure Poison", t = { Poison = true } },
    cureDiseaseSh = { ids = { 2870 }, cn = "祛病术", en = "Cure Disease", t = { Disease = true } },
    abolishPoison = { ids = { 2893 }, cn = "驱毒术", en = "Abolish Poison", t = { Poison = true } },
    curePoisonDr = { ids = { 8946 }, cn = "消毒术", en = "Cure Poison", t = { Poison = true } },
    removeCurse = { ids = { 2782 }, cn = "解除诅咒", en = "Remove Curse", t = { Curse = true } },
    removeLesserCurse = { ids = { 475 }, cn = "解除次级诅咒", en = "Remove Lesser Curse", t = { Curse = true } },
}
-- 职业 → 两个驱散槽（A 默认左键、B 默认右键），每槽按优先顺序取第一个学会的
D.CLASS = {
    PRIEST = { { "dispelMagic" }, { "abolishDisease", "cureDiseasePr" } },
    PALADIN = { { "cleanse", "purify" }, { "purify" } },
    SHAMAN = { { "curePoisonSh" }, { "cureDiseaseSh" } },
    DRUID = { { "abolishPoison", "curePoisonDr" }, { "removeCurse" } },
    MAGE = { { "removeLesserCurse" }, { "removeLesserCurse" } },
}
D.TYPES = { "Magic", "Curse", "Poison", "Disease" }
-- 类型色：魔法蓝 / 诅咒紫 / 毒绿 / 疾病棕
D.COLOR = { Magic = { 0.2, 0.6, 1 }, Curse = { 0.7, 0.3, 1 }, Poison = { 0.25, 0.85, 0.3 }, Disease = { 0.75, 0.5, 0.2 } }
local TYPE_NAME = { Magic = { "魔法", "Magic" }, Curse = { "诅咒", "Curse" }, Poison = { "毒", "Poison" }, Disease = { "疾病", "Disease" } }
-- 预览用的减益图标（没人中减益时看效果）
local PICON = { Magic = "Interface\\Icons\\Spell_Frost_FrostNova", Curse = "Interface\\Icons\\Spell_Shadow_CurseOfSargeras",
    Poison = "Interface\\Icons\\Ability_Creature_Poison_02", Disease = "Interface\\Icons\\Spell_Shadow_CallofBone" }
-- 大小：{ 宽, 高, 名字字号, 第二行字号 }（12-15 加宽：中号放得下 7 个汉字的名字）
D.SIZES = { s = { 84, 28, 10, 9 }, m = { 100, 34, 12, 10 }, l = { 124, 42, 14, 11 } }
-- 职业色（经典客户端 RAID_CLASS_COLORS 读不到时兜底）
local CLASS_RGB = { WARRIOR = { 0.78, 0.61, 0.43 }, PALADIN = { 0.96, 0.55, 0.73 }, HUNTER = { 0.67, 0.83, 0.45 }, ROGUE = { 1, 0.96, 0.41 },
    PRIEST = { 1, 1, 1 }, SHAMAN = { 0, 0.44, 0.87 }, MAGE = { 0.25, 0.78, 0.92 }, WARLOCK = { 0.53, 0.53, 0.93 }, DRUID = { 1, 0.49, 0.04 } }

local function combat() return InCombatLockdown and InCombatLockdown() and true or false end
local function G(name) return rawget(_G, name) end
local function secret(v) local f = G("issecretvalue"); return f ~= nil and f(v) and true or false end
function D.Class() local f = G("UnitClass"); if not f then return nil end; local _, c = f("player"); return c end
function D.Opt() ns.db.dispel = ns.db.dispel or {}; return ns.db.dispel end
function D.On() return ns.db ~= nil and ns.db.dispel ~= nil and ns.db.dispel.on == true end
function D.TypeName(t) local n = TYPE_NAME[t]; return n and L(n[1], n[2]) or tostring(t) end
-- 默认开的显示项：存的是「关」（noXxx = true）
local function want(k) local o = ns.db and ns.db.dispel; return not (o and o[k] == true) end

-- ---------- 技能 ----------
function D.Known(id)
    local k = G("IsSpellKnown")
    if k and k(id) then return true end
    local p = G("IsPlayerSpell")
    return p ~= nil and p(id) and true or false
end
function D.SpellName(key)
    local s = D.SPELLS[key]
    local gi = G("GetSpellInfo")
    local n = gi and gi(s.ids[1])
    if type(n) ~= "string" or n == "" then
        local cs = G("C_Spell")
        local info = type(cs) == "table" and cs.GetSpellInfo and cs.GetSpellInfo(s.ids[1])
        n = type(info) == "table" and info.name or nil
    end
    if type(n) ~= "string" or n == "" then n = L(s.cn, s.en) end
    return n
end
-- 标题用的短名：中文去掉末尾「术 / 術」（清洁术 → 清洁），别的原样
function D.ShortName(key)
    local n = D.SpellName(key)
    local s = n:gsub("术$", ""):gsub("術$", "")
    if s == "" then return n end
    return s
end
local function pick(list)
    for _, key in ipairs(list or {}) do
        for _, id in ipairs(D.SPELLS[key].ids) do if D.Known(id) then return key end end
    end
end
-- 算出左右键各施放哪个技能（key 或 nil）+ 能驱的类型表
function D.Resolve()
    local c = D.CLASS[D.Class() or ""] or {}
    local a, b = pick(c[1]), pick(c[2])
    if a == nil then a = b elseif b == nil then b = a end
    local can = {}
    for _, k in ipairs({ a, b }) do
        if k then for t in pairs(D.SPELLS[k].t) do can[t] = true end end
    end
    local swap = ns.db and ns.db.dispel and ns.db.dispel.swap == true
    D.left, D.right = swap and b or a, swap and a or b
    D.can = can
    return D.left, D.right, can
end
-- 这个类型用哪个键（"L" / "R" / nil）
function D.KeyFor(t)
    if D.left and D.SPELLS[D.left].t[t] then return "L" end
    if D.right and D.SPELLS[D.right].t[t] then return "R" end
end

-- ---------- 读减益（兼容 12.0 战斗中保密光环）----------
-- 返回 名字、图标、层数、类型、时长、到期时间、auraInstanceID
local SECRET_ERR = {}
local function debuff(u, i)
    local f = G("UnitDebuff")
    if f then local ok, n, ic, ct, dt, du, ex = pcall(f, u, i); if not ok then return SECRET_ERR end; return n, ic, ct, dt, du, ex end
    f = G("UnitAura")
    if f then local ok, n, ic, ct, dt, du, ex = pcall(f, u, i, "HARMFUL"); if not ok then return SECRET_ERR end; return n, ic, ct, dt, du, ex end
    local ca = G("C_UnitAuras")
    if type(ca) == "table" and ca.GetAuraDataByIndex then
        local ok, a = pcall(ca.GetAuraDataByIndex, u, i, "HARMFUL")
        if not ok then return SECRET_ERR end
        if type(a) == "table" then return a.name, a.icon, a.applications, a.dispelName, a.duration, a.expirationTime, a.auraInstanceID end
    end
end
local function gone(u)
    local ue, ud, uc = G("UnitExists"), G("UnitIsDeadOrGhost"), G("UnitIsConnected")
    if not u then return "none" end
    if ue then local v = ue(u); if not secret(v) and not v then return "none" end end
    if uc then local v = uc(u); if not secret(v) and not v then return "off" end end
    if ud then local v = ud(u); if not secret(v) and v then return "dead" end end
end
-- 返回：我能驱的类型（或 "Secret"）、我驱不了的类型、图标 / 层数 / 到期时间 / auraInstanceID
--   12.0 战斗中光环字段是保密值：改用暴雪原生 HARMFUL|RAID_PLAYER_DISPELLABLE 过滤，颜色/层数/倒计时走 C 侧保密安全接口
function D.Scan(u)
    if gone(u) then return nil, nil end
    local can, mine, other = D.can or {}, nil, nil
    local oi, oc, ox, oaid
    local hitSecret
    for i = 1, 40 do
        local n, ic, ct, dt, _, ex, aid = debuff(u, i)
        if n == SECRET_ERR then
            hitSecret = true
            break
        end
        if not secret(n) and not n then break end
        if secret(n) or secret(dt) then
            hitSecret = true
            break
        end
        if dt and D.COLOR[dt] then
            if can[dt] then return dt, other, ic, ct, ex, aid end
            if not other then other, oi, oc, ox, oaid = dt, ic, ct, ex, aid end
        end
    end
    if hitSecret then
        local ca = G("C_UnitAuras")
        local get = type(ca) == "table" and ca.GetAuraDataByIndex
        if get then
            local ok, a = pcall(get, u, 1, "HARMFUL|RAID_PLAYER_DISPELLABLE")
            if ok and type(a) == "table" then
                local dt = a.dispelName
                if not secret(dt) and dt and D.COLOR[dt] and can[dt] then
                    return dt, other, a.icon, a.applications, a.expirationTime, a.auraInstanceID
                end
                return "Secret", nil, a.icon, a.applications, a.expirationTime, a.auraInstanceID
            end
        end
    end
    return mine, other, oi, oc, ox, oaid
end

-- 12.0 驱散类型色曲线（C 侧按保密 dispelType 映射颜色：1=魔法 2=诅咒 3=疾病 4=毒）
local DISPEL_IDX = { { 1, "Magic" }, { 2, "Curse" }, { 3, "Disease" }, { 4, "Poison" } }
local function buildCurves()
    local cu, cc, en = G("C_CurveUtil"), G("CreateColor"), G("Enum")
    if type(cu) ~= "table" or not cu.CreateColorCurve or not cc then D.curves = nil; return end
    local step = type(en) == "table" and type(en.LuaCurveType) == "table" and en.LuaCurveType.Step
    local function mk(fn)
        local c = cu.CreateColorCurve()
        if step ~= nil and c.SetType then c:SetType(step) end
        fn(c)
        return c
    end
    D.curves = {
        edge = mk(function(c)
            c:AddPoint(0, cc(1, 0.82, 0.2, 1))
            for _, p in ipairs(DISPEL_IDX) do local rgb = D.COLOR[p[2]]; c:AddPoint(p[1], cc(rgb[1], rgb[2], rgb[3], 1)) end
        end),
        tint = mk(function(c)
            c:AddPoint(0, cc(1, 0.82, 0.2, 0.3))
            for _, p in ipairs(DISPEL_IDX) do local rgb = D.COLOR[p[2]]; c:AddPoint(p[1], cc(rgb[1], rgb[2], rgb[3], 0.3)) end
        end),
        info = mk(function(c)
            c:AddPoint(0, cc(1, 0.91, 0.6, 1))
            for _, p in ipairs(DISPEL_IDX) do local rgb = D.COLOR[p[2]]; c:AddPoint(p[1], cc(rgb[1] * 0.5 + 0.5, rgb[2] * 0.5 + 0.5, rgb[3] * 0.5 + 0.5, 1)) end
        end),
        keyL = mk(function(c)
            c:AddPoint(0, cc(1, 1, 1, 1))
            for _, p in ipairs(DISPEL_IDX) do c:AddPoint(p[1], cc(1, 1, 1, D.KeyFor(p[2]) == "L" and 1 or 0)) end
        end),
        keyR = mk(function(c)
            c:AddPoint(0, cc(1, 1, 1, 0))
            for _, p in ipairs(DISPEL_IDX) do c:AddPoint(p[1], cc(1, 1, 1, D.KeyFor(p[2]) == "R" and 1 or 0)) end
        end),
    }
end

-- ---------- 显示条件 ----------
local function inRaid() local f = G("IsInRaid"); if f then return f() and true or false end; return false end
local function inGroup()
    local f = G("IsInGroup"); if f then return f() and true or false end
    local n = G("GetNumGroupMembers"); return n ~= nil and n() > 0
end
function D.Want()
    if not D.On() then return false end
    local o = D.Opt()
    if inRaid() then return true end
    if inGroup() then return not o.raidOnly end
    if D.previewSolo then return true end
    return o.solo == true and not o.raidOnly
end
-- 名单：{ {unit, col}, ... }；小队 = 一列 5 人（自己在最上），团队 = 每个小队一列（只排有人的小队）
function D.Units()
    local out = {}
    if inRaid() then
        local n = G("GetNumGroupMembers") and G("GetNumGroupMembers")() or 0
        local info, groups, used = G("GetRaidRosterInfo"), {}, {}
        for i = 1, math.min(n, 40) do
            local sg = 1
            if info then local _, _, s = info(i); sg = tonumber(s) or 1 end
            groups[sg] = groups[sg] or {}
            table.insert(groups[sg], "raid" .. i)
        end
        for sg = 1, 8 do if groups[sg] then used[#used + 1] = sg end end
        for col, sg in ipairs(used) do
            for _, u in ipairs(groups[sg]) do out[#out + 1] = { u, col } end
        end
    else
        out[1] = { "player", 1 }
        local ue = G("UnitExists")
        for i = 1, 4 do
            local u = "party" .. i
            if ue and ue(u) then out[#out + 1] = { u, 1 } end
        end
    end
    return out
end

-- ---------- 小工具 ----------
local function shortName(u)
    local f = G("UnitName")
    local n = f and f(u)
    if secret(n) then return n end
    return type(n) == "string" and n or "?"
end
-- 全名（无限角色名是「名 姓」，UnitName 只回名）
local function fullName(u)
    local f = G("GetUnitName")
    local n = f and f(u, true)
    if secret(n) then return n end
    if type(n) == "string" and n ~= "" then return n end
    return shortName(u)
end
local function classRGB(u)
    local f = G("UnitClass")
    local c = f and select(2, f(u))
    if secret(c) then return 0.85, 0.85, 0.85 end
    local rc = G("RAID_CLASS_COLORS")
    local cc = c and type(rc) == "table" and rc[c]
    if type(cc) == "table" and cc.r then return cc.r, cc.g, cc.b end
    local t = c and CLASS_RGB[c]
    if t then return t[1], t[2], t[3] end
    return 0.85, 0.85, 0.85
end
local function hpFrac(u)
    local h, m = G("UnitHealth"), G("UnitHealthMax")
    if not h or not m then return 1 end
    local a, b = h(u), m(u)
    if secret(a) or secret(b) then return nil end
    if type(a) ~= "number" or type(b) ~= "number" or b <= 0 then return 1 end
    return a / b
end
local function now() local f = G("GetTime"); return f and f() or 0 end
local function left(ex)
    if type(ex) ~= "number" or secret(ex) or ex <= 0 then return nil end
    local s = ex - now()
    if s <= 0 then return nil end
    if s >= 60 then return string.format("%dm", math.floor(s / 60 + 0.5)) end
    return string.format("%d", math.ceil(s))
end

-- ---------- 框体（只在战斗外调用）----------
local function savePos()
    local f = D.box
    if not f or not f.GetLeft then return end
    local x, y = f:GetLeft(), f:GetTop()
    if x and y then D.Opt().pos = { x = math.floor(x + 0.5), y = math.floor(y + 0.5) } end
end
local function place()
    local f, p = D.box, ns.db and ns.db.dispel and ns.db.dispel.pos
    f:ClearAllPoints()
    if type(p) == "table" and p.x and p.y then f:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", p.x, p.y)
    else f:SetPoint("CENTER", UIParent, "CENTER", -320, 120) end
end
function D.StartMove()
    if combat() or D.Opt().lock or not D.box then return end
    D.moving = true
    D.box:StartMoving()
end
function D.StopMove()
    if not D.moving or not D.box then return end
    D.moving = nil
    D.box:StopMovingOrSizing()
    savePos()
    if not combat() then place() end
end
local function typesOf(key)
    local t = {}
    for _, ty in ipairs(D.TYPES) do if key and D.SPELLS[key].t[ty] then t[#t + 1] = D.TypeName(ty) end end
    return table.concat(t, " / ")
end
-- 标题的鼠标提示：左右键各驱什么 + 怎么挪 + 去哪设置
local function headTip(self)
    if not GameTooltip then return end
    GameTooltip:SetOwner(self, "ANCHOR_TOP")
    GameTooltip:AddLine(L("驱散面板", "Dispel panel"), 1, 0.82, 0)
    if D.left then
        GameTooltip:AddLine(string.format(L("左键：%s（%s）", "Left-click: %s (%s)"), D.SpellName(D.left), typesOf(D.left)), 1, 1, 1)
        GameTooltip:AddLine(string.format(L("右键：%s（%s）", "Right-click: %s (%s)"), D.SpellName(D.right or D.left), typesOf(D.right or D.left)), 1, 1, 1)
    else
        GameTooltip:AddLine(L("还没学会驱散技能", "No dispel spell learned yet"), 1, 0.4, 0.4)
    end
    GameTooltip:AddLine(L("拖标题移动面板 · Shift+拖动格子也能移动", "Drag the title to move · Shift-drag a cell also works"), 0.6, 0.6, 0.6)
    GameTooltip:AddLine(L("设置 → 界面 → 驱散面板 · /gidispel 预览", "Settings > Interface > Dispel panel · /gidispel to preview"), 0.6, 0.6, 0.6)
    GameTooltip:Show()
end
-- 格子的鼠标提示：全名（职业色）、血量、身上的减益（能驱的类型色，驱不了的灰）、左右键
local function tip(self)
    if not GameTooltip then return end
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    local u = D.U[self]
    if not u then return end
    local r, g, b = classRGB(u)
    GameTooltip:AddLine(fullName(u), r, g, b)
    local st = gone(u)
    if st == "dead" then GameTooltip:AddLine(L("死亡", "Dead"), 0.6, 0.6, 0.6)
    elseif st == "off" then GameTooltip:AddLine(L("离线", "Offline"), 0.6, 0.6, 0.6)
    else
        local hf = hpFrac(u)
        if hf then GameTooltip:AddLine(string.format(L("生命 %d%%", "Health %d%%"), math.floor(hf * 100 + 0.5)), 0.8, 0.8, 0.8) end
    end
    local can = D.can or {}
    for i = 1, 40 do
        local n, _, ct, dt, _, ex = debuff(u, i)
        if not secret(n) and not n then break end
        if secret(n) or secret(dt) then
            if D.S[self] == "Secret" then GameTooltip:AddLine(L("有可驱散减益（战斗中受暴雪保密限制）", "Dispellable debuff (details restricted in combat)"), 1, 0.82, 0.2) end
            break
        end
        if dt and D.COLOR[dt] then
            local c = D.COLOR[dt]
            local s = n .. "  " .. D.TypeName(dt)
            if type(ct) == "number" and not secret(ct) and ct > 1 then s = s .. "  x" .. ct end
            local t = left(ex)
            if t then s = s .. "  " .. t end
            if can[dt] then GameTooltip:AddLine(s, c[1], c[2], c[3])
            else GameTooltip:AddLine(s .. "  " .. L("（驱不了）", "(can't remove)"), 0.5, 0.5, 0.5) end
        end
    end
    if D.left then
        GameTooltip:AddLine(string.format(L("左键：%s · 右键：%s", "Left: %s · Right: %s"), D.SpellName(D.left), D.SpellName(D.right or D.left)), 0.6, 0.6, 0.6)
    end
    if not D.Opt().lock then GameTooltip:AddLine(L("Shift+拖动格子移动面板", "Shift-drag a cell to move"), 0.6, 0.6, 0.6) end
    GameTooltip:Show()
end
local function untip() if GameTooltip then GameTooltip:Hide() end end

function D.Box()
    if D.box then return D.box end
    local f = CreateFrame("Frame", "GIFvDispelPanel", UIParent)
    f:SetMovable(true)
    f:SetClampedToScreen(true)
    f:SetFrameStrata("MEDIUM")
    D.box = f
    -- 标题把手（普通按钮）：一行金字「驱散 · 左清洁 右纯净」，拖动 / 悬停说明；锁定后藏
    local h = CreateFrame("Button", nil, f)
    h:SetHeight(16)
    h:SetPoint("BOTTOMLEFT", f, "TOPLEFT", -1, 2)   -- 12-16 用户「对齐下」：和格子外描边（-1）左边对齐
    local hb = h:CreateTexture(nil, "BACKGROUND")
    hb:SetAllPoints(h)
    hb:SetTexture(WHITE)
    hb:SetVertexColor(0.04, 0.04, 0.05, 0.75)
    local hl = h:CreateTexture(nil, "BORDER")
    hl:SetPoint("BOTTOMLEFT", h, "BOTTOMLEFT", 0, 0)
    hl:SetPoint("BOTTOMRIGHT", h, "BOTTOMRIGHT", 0, 0)
    hl:SetHeight(1)
    hl:SetTexture(WHITE)
    hl:SetVertexColor(1, 0.82, 0, 0.35)
    local ht = h:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    ht:SetPoint("LEFT", h, "LEFT", 4, 0)
    ht:SetJustifyH("LEFT")
    ht:SetWordWrap(false)
    D.headText = ht
    h:RegisterForDrag("LeftButton")
    h:SetScript("OnDragStart", function() D.StartMove() end)
    h:SetScript("OnDragStop", function() D.StopMove() end)
    h:SetScript("OnEnter", headTip)
    h:SetScript("OnLeave", untip)
    D.handle = h
    -- 不建在容器上的计时框（普通框体，贴 UIParent）：刷新减益 / 距离 / 血量 / 呼吸灯
    local t = CreateFrame("Frame", nil, UIParent)
    t:SetScript("OnUpdate", function(_, el) D.Tick(el) end)
    D.ticker = t
    place()
    return f
end

local function fs(parent, tmpl, layer)
    local s = parent:CreateFontString(nil, layer or "OVERLAY", tmpl)
    s:SetJustifyH("LEFT")
    s:SetWordWrap(false)
    if s.SetShadowOffset then s:SetShadowOffset(1, -1); s:SetShadowColor(0, 0, 0, 1) end
    return s
end
local function newButton(i)
    local b = CreateFrame("Button", "GIFvDispelBtn" .. i, D.box, "SecureActionButtonTemplate")
    -- 12-18 修复「点击无效」：12.0 默认 ActionButtonUseKeyDown=1，仅注册 AnyUp 时 SecureActionButton_OnClick 因 down~=useOnKeyDown 直接忽略点击；同时注册 AnyUp/AnyDown 兼容开关两种设置，Shift+左键留给拖动不施法
    b:RegisterForClicks("AnyUp", "AnyDown")
    b:SetAttribute("shift-type1", "gimove")
    b:RegisterForDrag("LeftButton")
    b:SetScript("OnDragStart", function() if IsShiftKeyDown and IsShiftKeyDown() then D.StartMove() end end)
    b:SetScript("OnDragStop", function() D.StopMove() end)
    b:SetScript("OnEnter", tip)
    b:SetScript("OnLeave", untip)
    -- 外框 1px（平时近黑，有能驱的 = 类型色）+ 深底
    local edge = b:CreateTexture(nil, "BACKGROUND")
    edge:SetPoint("TOPLEFT", b, "TOPLEFT", -1, 1)
    edge:SetPoint("BOTTOMRIGHT", b, "BOTTOMRIGHT", 1, -1)
    edge:SetTexture(WHITE)
    local bg = b:CreateTexture(nil, "BORDER")
    bg:SetPoint("TOPLEFT", b, "TOPLEFT", 1, -1)
    bg:SetPoint("BOTTOMRIGHT", b, "BOTTOMRIGHT", -1, 1)
    bg:SetTexture(WHITE)
    bg:SetVertexColor(0.06, 0.06, 0.07, 0.92)
    -- 只剩一个人要驱时的外发光（呼吸）
    local glow = b:CreateTexture(nil, "OVERLAY")
    glow:SetTexture(GLOW)
    glow:SetBlendMode("ADD")
    glow:SetPoint("TOPLEFT", b, "TOPLEFT", -12, 12)
    glow:SetPoint("BOTTOMRIGHT", b, "BOTTOMRIGHT", 12, -12)
    glow:SetAlpha(0)
    -- 血条（普通子框体）：文字 / 图标都挂它上面（子框体画在按钮贴图之上）
    local hp = CreateFrame("StatusBar", nil, b)
    hp:SetPoint("TOPLEFT", b, "TOPLEFT", 1, -1)
    hp:SetPoint("BOTTOMRIGHT", b, "BOTTOMRIGHT", -1, 1)
    hp:SetStatusBarTexture(WHITE)
    hp:SetMinMaxValues(0, 1)
    hp:SetValue(1)
    if hp.EnableMouse then hp:EnableMouse(false) end
    local tint = hp:CreateTexture(nil, "ARTWORK", nil, 7)
    tint:SetAllPoints(hp)
    tint:SetTexture(WHITE)
    tint:SetVertexColor(0, 0, 0, 0)
    local name = fs(hp, "GameFontHighlightSmall")
    name:SetPoint("TOPLEFT", hp, "TOPLEFT", 3, -2)
    name:SetPoint("RIGHT", hp, "RIGHT", -14, 0)
    local key = fs(hp, "GameFontNormalSmall")
    key:SetPoint("TOPRIGHT", hp, "TOPRIGHT", -2, -2)
    key:SetJustifyH("RIGHT")
    local keyR
    if G("C_CurveUtil") then
        keyR = fs(hp, "GameFontNormalSmall")
        keyR:SetPoint("TOPRIGHT", hp, "TOPRIGHT", -2, -2)
        keyR:SetJustifyH("RIGHT")
    end
    local icon = hp:CreateTexture(nil, "OVERLAY", nil, -1)   -- 层数字（OVERLAY 0）压在图标上
    icon:SetPoint("BOTTOMLEFT", hp, "BOTTOMLEFT", 2, 2)
    icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    icon:SetAlpha(0)
    local cd
    local ca = G("C_UnitAuras")
    if type(ca) == "table" and ca.GetAuraDuration then
        local okCd, c = pcall(CreateFrame, "Cooldown", nil, hp, "CooldownFrameTemplate")
        if okCd and c then
            c:SetAllPoints(icon)
            if c.SetDrawEdge then c:SetDrawEdge(false) end
            if c.EnableMouse then c:EnableMouse(false) end
            cd = c
        end
    end
    local cnt = fs(hp, "NumberFontNormalSmall")
    cnt:SetPoint("BOTTOMRIGHT", icon, "BOTTOMRIGHT", 2, -1)
    cnt:SetJustifyH("RIGHT")
    local info = fs(hp, "GameFontHighlightSmall")
    info:SetPoint("LEFT", icon, "RIGHT", 3, 0)
    info:SetPoint("RIGHT", hp, "RIGHT", -2, 0)
    b.edge, b.bg, b.glow, b.name, b.key = edge, bg, glow, name, key
    b.hp, b.tint, b.icon, b.cnt, b.info = hp, tint, icon, cnt, info
    D.KR[b], D.CD[b] = keyR, cd
    return b
end

-- 左右键技能写进安全属性（只在战斗外）+ 标题一行字
function D.ApplySpells()
    if combat() then D.pending = true; return false end
    D.Resolve()
    buildCurves()
    local l = D.left and D.SpellName(D.left)
    local r = D.right and D.SpellName(D.right)
    for _, b in ipairs(D.btns or {}) do
        b:SetAttribute("type1", l and "spell" or nil)
        b:SetAttribute("spell1", l)
        b:SetAttribute("type2", r and "spell" or nil)
        b:SetAttribute("spell2", r)
    end
    if D.headText then
        -- 12-16 用户截图「对齐下」：标题条原来按文字撑宽（一列格子时比格子宽一截）→ 标题条宽 = 格子整体宽（含两边 1 像素描边），字放不下就缩字号（最小 8），再放不下截断
        local ht, bw = D.headText, (D.boxW or 0) + 2
        D.handle:SetWidth(bw)
        ht:SetText(D.Title())
        local font, _, flags = ht:GetFont()
        D.headSize = D.headSize or select(2, ht:GetFont()) or 10
        if font then ht:SetFont(font, D.headSize, flags) end
        local tw = ht:GetStringWidth()
        if font and type(tw) == "number" and tw > bw - 8 and tw > 0 then
            ht:SetFont(font, math.max(8, math.floor(D.headSize * (bw - 8) / tw)), flags)
        end
        ht:SetWidth(math.max(1, bw - 8))
    end
    return true
end
-- 标题：「驱散 · 左清洁 右纯净」；两键同一个技能 =「驱散 · 解除次级诅咒」；没学 =「驱散」
function D.Title()
    local head = L("驱散", "Dispel")
    if not D.left then return head end
    local a, b = D.ShortName(D.left), D.ShortName(D.right or D.left)
    if D.left == (D.right or D.left) then return head .. " · " .. a end
    return head .. " · " .. string.format(L("左%s 右%s", "L %s  R %s"), a, b)
end

-- 名字放不下就缩字号（最小 8），还放不下由 FontString 自己截断（悬停看全名）
local function fitName(b, n)
    if secret(n) then
        b.name:SetText(n)
        return
    end
    if D.N[b] == n then return end
    D.N[b] = n
    b.name:SetText(n)
    local font, _, flags = b.name:GetFont()
    if not font then return end
    local sz = D.SIZES[D.Opt().size or "m"] or D.SIZES.m
    local avail = sz[1] - 2 - 3 - 14
    local size = sz[3]
    b.name:SetFont(font, size, flags)
    local w = b.name:GetStringWidth()
    while type(w) == "number" and not secret(w) and w > avail and size > 8 do
        size = size - 1
        b.name:SetFont(font, size, flags)
        w = b.name:GetStringWidth()
    end
end

-- 按名单重建（只在战斗外）；战斗中 = 记下脱战再来
function D.Rebuild()
    if combat() then
        if not D.pending and D.box and D.box:IsShown() then ns.Print(L("队伍有变动：驱散面板脱战后更新", "Group changed: the dispel panel will update after combat")) end
        D.pending = true
        return false
    end
    D.pending = nil
    local f = D.Box()
    if not D.Want() then
        f:Hide()
        D.byUnit = {}
        return true
    end
    local sz = D.SIZES[D.Opt().size or "m"] or D.SIZES.m
    local w, hgt, gap = sz[1], sz[2], 3
    local isz = math.floor(hgt * 0.42 + 0.5)
    local list = D.Units()
    D.btns = D.btns or {}
    D.byUnit = {}
    local rows, cols = {}, 0
    for i, it in ipairs(list) do
        local b = D.btns[i] or newButton(i)
        D.btns[i] = b
        local u, col = it[1], it[2]
        rows[col] = (rows[col] or 0) + 1
        if col > cols then cols = col end
        b:SetAttribute("unit", u)
        D.U[b] = u
        b:SetSize(w, hgt)
        b:ClearAllPoints()
        b:SetPoint("TOPLEFT", f, "TOPLEFT", (col - 1) * (w + gap), -(rows[col] - 1) * (hgt + gap))
        b.icon:SetSize(isz, isz)
        for _, s in ipairs({ { b.key, sz[4] }, { D.KR[b], sz[4] }, { b.info, sz[4] }, { b.cnt, sz[4] } }) do
            if s[1] then
                local font, _, flags = s[1]:GetFont()
                if font then s[1]:SetFont(font, s[2], flags) end
            end
        end
        D.N[b] = nil
        b:Show()
        D.byUnit[u] = b
        D.S[b] = nil
    end
    for i = #list + 1, #D.btns do D.btns[i]:Hide(); D.U[D.btns[i]] = nil end
    local maxRows = 1
    for _, n in pairs(rows) do if n > maxRows then maxRows = n end end
    local bw = math.max(1, cols) * (w + gap) - gap
    f:SetSize(bw, maxRows * (hgt + gap) - gap)
    D.boxW = bw
    D.ApplySpells()
    if D.Opt().lock then D.handle:Hide() else D.handle:Show() end
    f:Show()
    D.dirtyAll = true
    D.quiet = true
    D.Refresh()
    D.Slow()
    D.quiet = nil
    return true
end

-- ---------- 亮 / 暗（战斗中也跑：只改贴图 / 文字 / 血条值 / 透明度）----------
local function hpUpdate(b)
    local u = D.U[b]
    if not u then return end
    if not want("noHp") then
        b.hp:SetStatusBarColor(0, 0, 0, 0)
        return
    end
    local st = gone(u)
    local r, g, bl = classRGB(u)
    b.hp:SetStatusBarColor(r * 0.32, g * 0.32, bl * 0.32, 0.95)
    if st then
        b.hp:SetMinMaxValues(0, 1)
        b.hp:SetValue(0)
        return
    end
    local h, m = G("UnitHealth"), G("UnitHealthMax")
    if not h or not m then
        b.hp:SetMinMaxValues(0, 1)
        b.hp:SetValue(1)
        return
    end
    local a, mx = h(u), m(u)
    if secret(a) or secret(mx) then
        b.hp:SetMinMaxValues(0, mx)
        b.hp:SetValue(a)
    elseif type(a) == "number" and type(mx) == "number" and mx > 0 then
        b.hp:SetMinMaxValues(0, 1)
        b.hp:SetValue(a / mx)
    else
        b.hp:SetMinMaxValues(0, 1)
        b.hp:SetValue(1)
    end
end
-- 整格透明度：超出距离变暗；「只显示有可驱散减益的人」时没有的格子隐身（位置不动）
local function fade(b)
    if D.Opt().onlyDebuffed and not D.S[b] and not D.O[b] then
        b:SetAlpha(0)
        return
    end
    if want("noRange") then
        local sr = D.R[b]
        if sr ~= nil and b.SetAlphaFromBoolean then
            b:SetAlphaFromBoolean(sr, 1, 0.4)
            return
        end
        if D.F[b] then
            b:SetAlpha(0.4)
            return
        end
    end
    b:SetAlpha(1)
end
local function paint(b, mine, other, solo)
    local u = D.U[b]
    fitName(b, shortName(u))
    local st = gone(u)
    if st then
        b.name:SetTextColor(0.5, 0.5, 0.5, 1)
    elseif want("noClassColor") then
        local r, g, bl = classRGB(u)
        b.name:SetTextColor(r, g, bl, 1)
    else
        b.name:SetTextColor(1, 1, 1, 1)
    end
    local showIcon = want("noIcon")
    if mine == "Secret" then
        local ca = G("C_UnitAuras")
        local aid = D.AID[b]
        local cv = D.curves
        local gc = type(ca) == "table" and ca.GetAuraDispelTypeColor
        local ic = D.I[b]
        local cd, keyR = D.CD[b], D.KR[b]
        b.info:SetText(L("可驱散", "Dispel"))
        if showIcon and ic ~= nil then
            b.icon:SetTexture(ic)
            b.icon:SetAlpha(1)
            if b.icon.SetDesaturated then b.icon:SetDesaturated(false) end
            if type(ca) == "table" and ca.GetAuraApplicationDisplayCount and aid ~= nil then
                local okCnt, sCnt = pcall(ca.GetAuraApplicationDisplayCount, u, aid, 2, 99)
                b.cnt:SetText(okCnt and sCnt or "")
            else
                b.cnt:SetText("")
            end
            if cd and type(ca) == "table" and ca.GetAuraDuration and aid ~= nil then
                local okDur, dur = pcall(ca.GetAuraDuration, u, aid)
                if okDur and dur and cd.SetCooldownFromDurationObject then cd:SetCooldownFromDurationObject(dur)
                elseif cd.Clear then cd:Clear() end
            end
        else
            b.icon:SetAlpha(0)
            b.cnt:SetText("")
            if cd and cd.Clear then cd:Clear() end
        end
        local ec = gc and cv and aid ~= nil and gc(u, aid, cv.edge)
        local tc = gc and cv and aid ~= nil and gc(u, aid, cv.tint)
        local fc = gc and cv and aid ~= nil and gc(u, aid, cv.info)
        if ec and ec.GetRGBA then b.edge:SetVertexColor(ec:GetRGBA()); b.glow:SetVertexColor(ec:GetRGBA())
        else b.edge:SetVertexColor(1, 0.82, 0.2, 1); b.glow:SetVertexColor(1, 0.82, 0.2) end
        if tc and tc.GetRGBA then b.tint:SetVertexColor(tc:GetRGBA())
        else b.tint:SetVertexColor(1, 0.82, 0.2, 0.3) end
        if fc and fc.GetRGBA then b.info:SetTextColor(fc:GetRGBA())
        else b.info:SetTextColor(1, 0.91, 0.6, 1) end
        if gc and cv and aid ~= nil and keyR then
            local cL, cR = gc(u, aid, cv.keyL), gc(u, aid, cv.keyR)
            b.key:SetText(L("左", "L"))
            keyR:SetText(L("右", "R"))
            if cL and cL.GetRGBA then b.key:SetTextColor(cL:GetRGBA()) else b.key:SetTextColor(1, 1, 1, 1) end
            if cR and cR.GetRGBA then keyR:SetTextColor(cR:GetRGBA()) else keyR:SetTextColor(1, 1, 1, 0) end
        else
            b.key:SetText(L("左", "L"))
            b.key:SetTextColor(1, 1, 1, 1)
            if keyR then keyR:SetText("") end
        end
        b.glow:SetAlpha((solo and want("noPulse")) and 0.8 or 0)
        return
    end
    if D.KR[b] then D.KR[b]:SetText("") end
    if D.CD[b] and D.CD[b].Clear then D.CD[b]:Clear() end
    local t = mine or other
    local c = D.COLOR[t or ""]
    if t then
        local ic = D.I[b] or PICON[t]
        local ct = D.C[b]
        local tl = left(D.X[b])
        local s = D.TypeName(t)
        if not showIcon and type(ct) == "number" and not secret(ct) and ct > 1 then s = s .. " x" .. ct end
        if tl then s = s .. " " .. tl end
        if not mine then s = s .. L("·驱不了", " · can't") end
        b.info:SetText(s)
        if showIcon and ic then
            b.icon:SetTexture(ic)
            b.icon:SetAlpha(1)
            if b.icon.SetDesaturated then b.icon:SetDesaturated(not mine) end
            b.cnt:SetText((type(ct) == "number" and not secret(ct) and ct > 1) and tostring(ct) or "")
        else
            b.icon:SetAlpha(0)
            b.cnt:SetText("")
        end
    else
        b.info:SetText(st == "dead" and L("死亡", "Dead") or st == "off" and L("离线", "Offline") or "")
        b.icon:SetAlpha(0)
        b.cnt:SetText("")
    end
    if mine then
        b.edge:SetVertexColor(c[1], c[2], c[3], 1)
        b.tint:SetVertexColor(c[1], c[2], c[3], 0.3)
        b.info:SetTextColor(c[1] * 0.5 + 0.5, c[2] * 0.5 + 0.5, c[3] * 0.5 + 0.5, 1)
        local k = D.KeyFor(mine)
        b.key:SetText(k == "L" and L("左", "L") or k == "R" and L("右", "R") or "")
        b.key:SetTextColor(1, 1, 1, 1)
        b.glow:SetVertexColor(c[1], c[2], c[3])
        b.glow:SetAlpha((solo and want("noPulse")) and 0.8 or 0)
    elseif other then
        -- 驱不了的类型：灰显，不高亮
        b.edge:SetVertexColor(0.35, 0.35, 0.35, 0.9)
        b.tint:SetVertexColor(0.5, 0.5, 0.5, 0.1)
        b.info:SetTextColor(0.55, 0.55, 0.55, 1)
        b.key:SetText("")
        b.glow:SetAlpha(0)
    else
        b.edge:SetVertexColor(0, 0, 0, 0.9)
        b.tint:SetVertexColor(0, 0, 0, 0)
        b.info:SetTextColor(0.55, 0.55, 0.55, 1)
        b.key:SetText("")
        b.glow:SetAlpha(0)
    end
end
-- 在不在驱散距离：先问技能（IsSpellInRange 0 = 太远 / 看不见），对不上再问 UnitInRange（约 40 码）/ UnitIsVisible；12.0 战斗中可返回保密布尔
local function inRange(u)
    if u == "player" then return true end
    local f, sp = G("IsSpellInRange"), D.left and D.SpellName(D.left)
    if f and sp then
        local r = f(sp, u)
        if not secret(r) then
            if r == 0 then return false end
            if r == 1 then return true end
        end
    else
        local cs = G("C_Spell")
        if type(cs) == "table" and cs.IsSpellInRange and sp then
            local ok, r = pcall(cs.IsSpellInRange, sp, u)
            if ok then
                if secret(r) then return r end
                if r == false then return false end
                if r == true then return true end
            end
        end
    end
    local ir = G("UnitInRange")
    if ir then
        local r, checked = ir(u)
        if secret(r) then return r end
        if not secret(checked) and checked and not r then return false end
    end
    local vis = G("UnitIsVisible")
    if vis then
        local v = vis(u)
        if not secret(v) and v == false then return false end
    end
    return true
end
local function ding()
    local t = now()
    if D.lastDing and t - D.lastDing < 1.5 then return end
    D.lastDing = t
    local sk = G("SOUNDKIT")
    pcall(PlaySound, type(sk) == "table" and sk.TELL_MESSAGE or 3081, "Master")
end
-- 全部格子重算减益（UNIT_AURA 之后 / 计时框里）；返回亮着的格子数
function D.Refresh()
    if not D.box or not D.btns then return 0 end
    local showOther = D.Opt().all == true
    local lit, newly = 0, false
    for _, b in ipairs(D.btns) do
        local u = D.U[b]
        if u then
            local mine, other, ic, ct, ex, aid = D.Scan(u)
            if D.preview and D.preview[u] then mine, other, ic, ct, ex, aid = D.preview[u], nil, PICON[D.preview[u]], 1, now() + 12, nil end
            if not showOther then other = nil end
            if not mine and not other then ic, ct, ex, aid = nil, nil, nil, nil end
            if mine then
                lit = lit + 1
                if D.S[b] ~= mine then newly = true end
            end
            D.S[b], D.O[b] = mine, other
            D.I[b], D.C[b], D.X[b], D.AID[b] = ic, ct, ex, aid
        end
    end
    D.lit = lit
    for _, b in ipairs(D.btns) do
        if D.U[b] then paint(b, D.S[b], D.O[b], lit == 1); fade(b) end
    end
    if newly and not D.quiet and D.Opt().sound then ding() end
    return lit
end
-- 慢刷新（每 0.5 秒，全部格子）：血量 + 距离
function D.Slow()
    if not D.btns then return end
    for _, b in ipairs(D.btns) do
        local u = D.U[b]
        if u then
            hpUpdate(b)
            local r = inRange(u)
            if secret(r) then
                D.R[b] = r
                D.F[b] = nil
            else
                D.R[b] = nil
                D.F[b] = not r
            end
            fade(b)
        end
    end
end
-- 计时框：有脏标记就重算，亮着时每 0.25 秒重算（剩余秒数）；每 0.5 秒血量 / 距离；只剩一个亮着 = 呼吸灯
function D.Tick(el)
    if not D.box or not D.box:IsShown() then return end
    D.acc = (D.acc or 0) + (el or 0)
    D.slowAcc = (D.slowAcc or 0) + (el or 0)
    if D.dirtyAll or (D.lit and D.lit > 0 and D.acc >= 0.25) then
        D.dirtyAll = nil
        D.acc = 0
        local ok, err = pcall(D.Refresh)
        if not ok then D.lastErr = err end
    end
    if D.slowAcc >= 0.5 then
        D.slowAcc = 0
        local ok, err = pcall(D.Slow)
        if not ok then D.lastErr = err end
    end
    if D.lit == 1 and want("noPulse") then
        D.phase = ((D.phase or 0) + (el or 0) * 2.5) % (math.pi * 2)
        local a = 0.35 + 0.65 * math.abs(math.sin(D.phase))
        for _, b in ipairs(D.btns) do if D.S[b] then b.glow:SetAlpha(a) end end
    end
end
-- 预览：随便点亮几格 8 秒（没人中减益时看效果用）；没进队时临时只显示自己一格（战斗外）
function D.Preview()
    if (not D.box or not D.box:IsShown()) then
        if combat() or not D.On() then
            ns.Print(L("驱散面板没显示：要在小队 / 团队里（或设置里打开单人也显示）", "The dispel panel is hidden: join a party / raid (or enable solo display)"))
            return
        end
        D.previewSolo = true
        D.Rebuild()
    end
    D.preview = {}
    local types, n = {}, 0
    for _, t in ipairs(D.TYPES) do if (D.can or {})[t] then types[#types + 1] = t end end
    if #types == 0 then types = { "Magic" } end
    for _, b in ipairs(D.btns or {}) do
        if D.U[b] and n < 2 then n = n + 1; D.preview[D.U[b]] = types[(n - 1) % #types + 1] end
    end
    D.dirtyAll = true
    D.Refresh()
    C_Timer.After(8, function()
        D.preview = nil
        D.dirtyAll = true
        if D.previewSolo then
            D.previewSolo = nil
            if combat() then D.pending = true else D.Rebuild() end
        end
    end)
end

-- ---------- 事件 ----------
local ev = CreateFrame("Frame")
D.ev = ev
local EVENTS = { "GROUP_ROSTER_UPDATE", "PLAYER_REGEN_ENABLED", "UNIT_AURA", "SPELLS_CHANGED", "PLAYER_ENTERING_WORLD", "UNIT_CONNECTION", "UNIT_HEALTH", "UNIT_MAXHEALTH" }
local function rosterSoon()
    if D.soon then return end
    D.soon = true
    C_Timer.After(0.5, function() D.soon = nil; D.Rebuild() end)
end
ev:SetScript("OnEvent", function(_, e, u)
    local ok, err = pcall(function()
        if e == "UNIT_HEALTH" or e == "UNIT_MAXHEALTH" then
            local b = not secret(u) and D.byUnit and D.byUnit[u]
            if b then hpUpdate(b) end
        elseif e == "UNIT_AURA" or e == "UNIT_CONNECTION" then
            if secret(u) or (D.byUnit and (D.byUnit[u] or u == "player")) then D.dirtyAll = true end
        elseif e == "PLAYER_REGEN_ENABLED" then
            if D.pending then D.Rebuild() else D.dirtyAll = true end
        elseif e == "SPELLS_CHANGED" then
            if combat() then D.pending = true else D.ApplySpells(); D.dirtyAll = true end
        else
            rosterSoon()
        end
    end)
    if not ok then D.lastErr = err end
end)

function D.Enable()
    for _, e in ipairs(EVENTS) do ev:RegisterEvent(e) end
    D.Rebuild()
end
function D.Disable()
    ev:UnregisterAllEvents()
    ev:RegisterEvent("PLAYER_REGEN_ENABLED")
    if D.box then
        if combat() then D.pending = true else D.box:Hide() end
    end
end
-- 设置变了（显示条件 / 大小 / 锁定 / 左右键 / 显示项）：战斗外当场重建；战斗中只重画（重建等脱战）
function D.Changed()
    if not D.On() then return end
    if combat() then D.pending = true; D.dirtyAll = true; return end
    D.Rebuild()
end
function D.ResetPos()
    D.Opt().pos = nil
    if D.box and not combat() then place() end
end

-- ---------- 斜杠 ----------
SLASH_GIFVDISPEL1 = "/gidispel"
SlashCmdList["GIFVDISPEL"] = function(msg)
    msg = tostring(msg or ""):gsub("^%s+", ""):gsub("%s+$", "")
    if msg == "diag" then
        local l, r = D.Resolve()
        local can = {}
        for _, t in ipairs(D.TYPES) do if D.can[t] then can[#can + 1] = t end end
        ns.Print(string.format("dispel: on=%s class=%s L=%s R=%s can=%s want=%s n=%d lit=%s pending=%s err=%s", tostring(D.On()), tostring(D.Class()),
            tostring(l), tostring(r), table.concat(can, ","), tostring(D.Want()), D.btns and #D.btns or 0, tostring(D.lit), tostring(D.pending), tostring(D.lastErr)))
    elseif msg == "reset" then D.ResetPos()
    else D.Preview() end
end

-- ---------- 设置 → 通用「界面」组：总开关（DispelHook.lua 登记）后面追加子项 ----------
local KEYS = "驱散 驱魔 解除诅咒 消毒 祛病 清洁术 纯净术 减益 队伍框 dispel decurse cleanse curse poison disease magic"
local function on() return D.On() end
local function setOpt(k, v) D.Opt()[k] = v; D.Changed() end
local function check(id, label, k, inv)
    return { type = "check", id = id, indent = 18, keys = KEYS, avail = on, text = label,
        get = function() local v = D.Opt()[k] == true; if inv then return not v end; return v end,
        set = function(v) if inv then v = not v end; setOpt(k, v and true or nil) end }
end
local function radio(id, label, k, v, def, w)
    return { type = "check", radio = true, inline = true, id = id, indent = 18, minW = w, gap = 8, keys = KEYS, avail = on, text = label,
        get = function() return (D.Opt()[k] or def) == v end, set = function() setOpt(k, v ~= def and v or nil) end }
end
local function pair(sw)
    local c = D.CLASS[D.Class() or ""] or {}
    local a, b = pick(c[1]) or (c[1] and c[1][1]), pick(c[2]) or (c[2] and c[2][1])
    if sw then a, b = b, a end
    return (a and D.SpellName(a) or "?"), (b and D.SpellName(b) or "?")
end
function D.SettingItems()
    return {
        check("dispel.raidOnly", function() return L("只在团队里显示（小队里不显示）", "Raid only (hide in a 5-man party)") end, "raidOnly"),
        check("dispel.solo", function() return L("单人时也显示（没进队也能看到自己）", "Also show when solo") end, "solo"),
        check("dispel.onlyDebuffed", function() return L("只显示有可驱散减益的人（其他格子隐身、位置不动，防点错）", "Only show members with a debuff I can remove (others turn invisible, cells don't move)") end, "onlyDebuffed"),
        check("dispel.mine", function() return L("只显示我能驱的减益（关掉 = 驱不了的也灰着标出来）", "Only show types I can dispel (off = also mark others in grey)") end, "all", true),
        check("dispel.classColor", function() return L("名字用职业色", "Class-colored names") end, "noClassColor", true),
        check("dispel.hp", function() return L("显示血条（职业色暗底）", "Show health bars (dim class color)") end, "noHp", true),
        check("dispel.icon", function() return L("显示减益图标 / 层数 / 剩余秒数", "Show debuff icon / stacks / time left") end, "noIcon", true),
        check("dispel.range", function() return L("超出驱散距离（太远 / 看不见）的格子变暗", "Dim members out of dispel range") end, "noRange", true),
        check("dispel.pulse", function() return L("只剩一个人要驱时那一格呼吸闪动", "Pulse the cell when only one member needs a dispel") end, "noPulse", true),
        check("dispel.sound", function() return L("有人新中了我能驱的减益时提示音", "Play a sound when someone gets a debuff I can dispel") end, "sound"),
        { type = "label", id = "dispel.keyLabel", indent = 18, w = 80, avail = on, text = function() return L("左右键：", "Mouse:") end },
        radio("dispel.key.a", function() local a, b = pair(false); return string.format(L("左 %s / 右 %s", "L %s / R %s"), a, b) end, "swap", false, false, 160),
        radio("dispel.key.b", function() local a, b = pair(true); return string.format(L("左 %s / 右 %s", "L %s / R %s"), a, b) end, "swap", true, false, 160),
        { type = "label", id = "dispel.sizeLabel", indent = 18, w = 80, avail = on, text = function() return L("面板大小：", "Size:") end },
        radio("dispel.size.s", function() return L("小", "Small") end, "size", "s", "m", 30),
        radio("dispel.size.m", function() return L("中", "Medium") end, "size", "m", "m", 30),
        radio("dispel.size.l", function() return L("大", "Large") end, "size", "l", "m", 30),
        check("dispel.lock", function() return L("锁定位置（不锁时 Shift+拖格子或拖标题移动）", "Lock position (unlocked: Shift-drag a cell or drag the tab)") end, "lock"),
        { type = "button", id = "dispel.reset", indent = 18, w = 120, keys = KEYS, avail = on, text = function() return L("重置位置", "Reset position") end,
          click = function() D.ResetPos() end },
        { type = "button", id = "dispel.preview", inline = true, w = 150, keys = KEYS, avail = on, text = function() return L("预览效果（8 秒）", "Preview (8 s)") end,
          click = function() D.Preview() end },
        { type = "note", id = "dispel.note", indent = 18, avail = on,
          text = function() return L("颜色：蓝 = 魔法 · 紫 = 诅咒 · 绿 = 毒 · 棕 = 疾病；格子右上角「左 / 右」= 点哪个键驱它；只剩一个人要驱时那一格会呼吸。战斗中队伍变动要脱战后才更新格子。/gidispel 预览",
              "Blue = Magic, purple = Curse, green = Poison, brown = Disease; L / R in the cell corner = which button removes it; the last one left pulses. Roster changes in combat apply after combat. /gidispel previews") end },
    }
end
do
    local g = ns.SettingsGroup and ns.SettingsGroup("ui")
    if g and g.items then
        local at, have
        for i, it in ipairs(g.items) do
            if it.id == "dispel.on" then at = i end
            if it.id == "dispel.raidOnly" then have = true end
        end
        if not have then
            for j, it in ipairs(D.SettingItems()) do
                it.group = g
                if at then table.insert(g.items, at + j, it) else g.items[#g.items + 1] = it end
            end
        end
    end
end

-- 加载时：开关开着就起（战斗中加载 = 脱战再建框体）
if ns.db and D.On() then
    if combat() then
        D.pending = true
        ev:RegisterEvent("PLAYER_REGEN_ENABLED")
        for _, e in ipairs(EVENTS) do ev:RegisterEvent(e) end
    else
        local ok, err = pcall(D.Enable)
        if not ok then D.lastErr = err end
    end
end
