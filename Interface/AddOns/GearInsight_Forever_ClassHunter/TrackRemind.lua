-- 猎人「强化追踪」开追踪提醒（2026-11-26 用户截图天赋「强化追踪 5/5」：「这个天赋亮的时候提醒」「开追踪」）
-- 强化追踪：追踪野兽 / 恶魔 / 龙类 / 元素生物 / 巨人 / 人型生物 / 亡灵时，对被追踪的那一类伤害提高。追踪没对上 = 白丢这截伤害。
--   · 点了强化追踪天赋才启用（没点 = 完全静默）；目标是能打的活物、类型在这 7 类里、自己会对应的追踪技能时才看
--   · 现在追踪的不是目标这一类 → 浮标出来（追踪技能图标 + 「开追踪野兽」，闪）；对上了 / 换了别的目标 → 收起
--   · 11-27 用户截图（阿拉希盆地开局等待、没目标：「这里怎么没有 GI 猎人追踪」）：战场 / 竞技场里对手都是玩家 = 人型生物，
--     不用选目标，没开追踪人型生物就提醒（等待区 / 倒计时也提醒，脱战点浮标就开）；目标是读得到类型的 NPC（奥山）仍按目标类型，读不到类型按人型
--   · 天赋在战场里读不到（保密）时沿用进战场前读到的；/gi 追踪 的状态行会说清「没点强化追踪天赋，不提醒」
--   · 追踪没对就进战斗 → 屏幕上方说一句 + 响一声（60 秒内不重复）
--   · 脱战时左键点浮标 = 开对应的追踪；按住拖动挪位置（位置记住）；右键关掉提醒
-- 现在追踪的是哪个：小地图追踪列表（C_Minimap.GetTrackingInfo）→ 追踪图标（GetTrackingTexture）→ 身上的追踪光环；
--   都读不到时（战场 / 副本保密）沿用「最后一次读到的 / 自己最后放的那个追踪」，还不知道就不提醒（宁可不说，不乱报）。/gi 追踪 诊断 看走的哪条路。
-- 浮标 / 安全按钮的做法同 TrueshotRemind.lua：浮标是普通框，施法靠盖在上面的安全按钮，只在脱战时动它，进战斗由状态驱动自己藏。
-- 追踪技能 ID 核对开服技能表 TrainNowData.lua（1494 / 19883 / 19884 / 19880 / 19878 / 19882 / 19879）；天赋 5 级 = 24293，其余等级按天赋格读点数。
-- 12-15 共建看板 GI-470「进本或者进战斗没点对应的类型追踪，痛失5%伤害加成…类似雄鹰守护、强击光环的提醒」：
--   机制核对：开服客户端天赋表（Data.lua，Forever launch client 1.60.1.70790）强化追踪 = 生存系第 1 行第 2 格，5 级，
--     「在追踪野兽、恶魔、龙类、元素生物、巨人、人型生物或亡灵时，你对该被追踪生物类型造成的所有伤害提高5%」（每级 1%；追踪隐藏生物不算）；
--     WCL 60 级地下城 51 点猎人 13.5% 点了这个天赋（data/forever_talents_wcl.json）。没点天赋的猎人开追踪没有加伤 → 照旧静默。
--   · 进地下城 / 团本时一个追踪都没开、也没选目标 → 浮标「没开追踪」（点了开上次用的追踪，没用过就人型生物）
--   · 同一情况只提醒一次（不再按 60 秒重复）：同一个「该开的追踪」说过就不说；开对了 / 换进新地方 / 目标换成别的类型才重新算；
--     进副本说一次、追踪没对就进战斗说一次、战斗中切到另一类目标说一次
-- 只有猎人加载（GearInsight_Forever_ClassHunter）；文件头再挡一次。
-- ⛔ 不注册战斗记录事件；不建每帧脚本；每个 API 都 pcall / 判空；不给暴雪全局赋值；不自动发言。
local _, ns = ...; ns = _G.GearInsightForever or ns
if not ns or select(2, UnitClass("player")) ~= "HUNTER" then return end

local K = { TALENT_ID = 24293, HUMAN = 19883, BEAST = 1494 }
ns.TrackRemind = K
K.TALENT = { ["强化追踪"] = true, ["Improved Tracking"] = true }
-- 目标类型（UnitCreatureType 给的是本地化文字：简中 / 英文 / 繁中）→ 追踪技能
K.TYPES = {
    ["野兽"] = 1494, ["野獸"] = 1494, Beast = 1494,
    ["人型生物"] = 19883, ["人形生物"] = 19883, Humanoid = 19883,
    ["亡灵"] = 19884, ["不死族"] = 19884, Undead = 19884,
    ["元素生物"] = 19880, ["元素"] = 19880, Elemental = 19880,
    ["恶魔"] = 19878, ["惡魔"] = 19878, Demon = 19878,
    ["巨人"] = 19882, Giant = 19882,
    ["龙类"] = 19879, ["龍類"] = 19879, Dragonkin = 19879,
}
K.IDS = { 1494, 19883, 19884, 19880, 19878, 19882, 19879 }
K.ZH = { [1494] = "追踪野兽", [19883] = "追踪人型生物", [19884] = "追踪亡灵", [19880] = "追踪元素生物", [19878] = "追踪恶魔", [19882] = "追踪巨人", [19879] = "追踪龙类" }
K.ICON = "Interface\\Icons\\Ability_Tracking"
K.KEYS = "强化追踪 追踪 追踪没开 追踪不对 野兽 人型 亡灵 提醒 track tracking 猎人 hunter"   -- 设置搜索词
local IS = {}
for _, id in ipairs(K.IDS) do IS[id] = true end
local function L(zh, en) return ns.L and ns.L(zh, en) or zh end
local function clean(v) if v == nil or (ns.Secret and ns.Secret(v)) then return nil end return v end
local function now() return (GetTime and GetTime()) or 0 end
local function call(f, ...)
    if not f then return nil end
    local ok, a = pcall(f, ...)
    if ok then return clean(a) end
    return nil
end
local function yes(f, ...) return call(f, ...) and true or false end
local function inCombat() return yes(InCombatLockdown) end
local function spellName(id) return call(C_Spell and C_Spell.GetSpellName, id) or call(GetSpellInfo, id) or K.ZH[id] end
local function spellIcon(id)
    return call(GetSpellTexture, id) or call(C_Spell and C_Spell.GetSpellTexture, id) or K.ICON
end

-- ---------- 设置（存档 ns.db.trkRemind）----------
function K.DB()
    if type(ns.db) ~= "table" then return {} end
    if type(ns.db.trkRemind) ~= "table" then ns.db.trkRemind = {} end
    return ns.db.trkRemind
end
function K.On() return ns.db ~= nil and K.DB().on ~= false end
function K.Sound() return K.DB().snd ~= false end
function K.Msg() return K.DB().msg ~= false end

-- ---------- 点没点强化追踪 ----------
-- 5 级的法术 ID 直接认；其余等级去天赋格里按名字找到位置读点数 → true / false / nil（读不到：保密 / 报错 / 天赋格读不出）
function K.ReadTalent()
    local ok, v = false, nil
    if IsPlayerSpell then ok, v = pcall(IsPlayerSpell, K.TALENT_ID) end
    local spellOk = ok and v ~= nil and not (ns.Secret and ns.Secret(v))
    if spellOk and v then return true end
    if not (ns.TraitCells and ns.TalentTrees) then
        if spellOk then return false end
        return nil
    end
    local ok1, cells = pcall(ns.TraitCells)
    local ok2, trees = pcall(ns.TalentTrees, "Hunter")
    if not (ok1 and ok2 and type(cells) == "table" and type(trees) == "table") then
        if spellOk then return false, true end   -- 5 级法术说没有、天赋格读不出：「软」的没点（之前读到过点了就沿用，1~4 级在战场 / 团本里不丢）
        return nil
    end
    -- 12-17 团本 / 重载首帧 C_Traits 可能返回空表（3 系都空 = 未就绪），绝不当成没点
    local hasAny = false
    for ti = 1, 3 do if type(cells[ti]) == "table" and next(cells[ti]) ~= nil then hasAny = true; break end end
    if not hasAny then
        if spellOk then return false, true end
        return nil
    end
    local found = nil
    for ti, tr in ipairs(trees) do
        for _, c in ipairs(type(tr) == "table" and tr.t or {}) do
            if K.TALENT[c.c or ""] or K.TALENT[c.n or ""] then
                local cell = (cells[ti] or {})[tostring(c.r) .. ":" .. tostring(c.col)]
                local r = type(cell) == "table" and tonumber(clean(cell.rank)) or nil
                if r and r > 0 then return true end
                if r then found = false end
            end
        end
    end
    if found == nil and spellOk then return false, true end
    return found
end
-- 结果记 30 秒（技能 / 天赋变了立刻重查）。读不到时沿用最后一次读到的（K.knSure；12-17 同步存 K.DB().kn 跨团本 /reload 不丢），从没读到过 = 当没点
function K.Known(force)
    local t = now()
    if K.kn ~= nil and not force and K.knAt and t - K.knAt < 30 then return K.kn end
    if K.knSure == nil and ns.db ~= nil and K.DB().kn == true then K.knSure = true end
    local got, soft = K.ReadTalent()
    -- 软的没点只在战场 / 副本 / 团本里让位给之前读到的（野外照常认，洗天赋能跟上）
    if got == nil or (soft and K.knSure and (K.PvP() or K.InstPvE() or yes(IsInInstance))) then
        got, K.knVia = K.knSure, "keep"
    else
        K.knSure, K.knVia = got, "read"
        if ns.db ~= nil then K.DB().kn = got and true or false end
    end
    got = got and true or false
    K.kn, K.knAt = got, t
    return got
end

-- ---------- 该追踪哪个 / 现在追踪的是哪个 ----------
-- 在不在战场 / 竞技场（IsInInstance 第二个返回值 pvp / arena，或 C_PvP 问）
function K.PvP()
    if IsInInstance then
        local ok, _, kind = pcall(IsInInstance)
        kind = ok and clean(kind) or nil
        if kind == "pvp" or kind == "arena" then return true end
    end
    local p = C_PvP
    if type(p) ~= "table" then return false end
    return yes(p.IsBattleground) or yes(p.IsArena)
end
local function learned(id)
    return yes(IsPlayerSpell, id) or yes(IsSpellKnown, id) or yes(C_SpellBook and C_SpellBook.IsSpellKnown, id)
end
-- 在不在地下城 / 团本（GI-470：进本没开追踪也提醒）
function K.InstPvE()
    if not IsInInstance then return false end
    local ok, _, kind = pcall(IsInInstance)
    kind = ok and clean(kind) or nil
    return kind == "party" or kind == "raid"
end
-- 一个追踪都没开时该开哪个：上次用的（存档 pref）→ 追踪人型生物 → 追踪野兽
function K.Pref()
    local p = tonumber(K.DB().pref)
    if p and IS[p] and learned(p) then return p end
    if learned(K.HUMAN) then return K.HUMAN end
    if learned(K.BEAST) then return K.BEAST end
    return nil
end
local function remember(id)
    if id and IS[id] and ns.db ~= nil then K.DB().pref = id end
end
-- 该开哪个追踪 → 技能 ID；不用管 → nil。K.why = "target"（按目标类型）/ "pvp"（战场默认人型）
--   野外：只看目标（没目标 / 打不了 / 死的 / 不在 7 类里 / 还没学那个追踪 → nil）
--   战场 / 竞技场：目标读得到类型、自己会那个追踪 → 按目标；其余（没目标 / 读不到类型 / 友方 / 别的类型）→ 追踪人型生物（对手都是玩家）
function K.Want()
    K.why = nil
    local pvp = K.PvP()
    if yes(UnitExists, "target") and yes(UnitCanAttack, "player", "target") and not yes(UnitIsDeadOrGhost, "target") then
        local id = K.TYPES[call(UnitCreatureType, "target") or ""]
        if id and learned(id) then K.why = "target"; return id end
    end
    if pvp and learned(K.HUMAN) then K.why = "pvp"; return K.HUMAN end
    return nil
end
-- 现在追踪的 → 7 个追踪技能之一的 ID / false（没开追踪，或开的是别的，比如找矿）/ nil（读不到）
-- 12-17 团本修复：单条追踪项保密只跳过该条、不整表放弃；若列表遇到保密且未命中，继续往下走 GetTrackingTexture → C_UnitAuras 兜底
function K.Cur()
    local cm = C_Minimap
    local nf = (cm and cm.GetNumTrackingTypes) or GetNumTrackingTypes
    local inf = (cm and cm.GetTrackingInfo) or GetTrackingInfo
    local n = nf and inf and tonumber(call(nf) or nil)
    if n and n > 0 then
        K.via = "list"
        local sawSecret, listErr = false, false
        for i = 1, n do
            local r = { pcall(inf, i) }
            if not r[1] then
                listErr = true; break
            end
            local name, tex, active, sid = r[2], r[3], r[4], r[7]
            if type(r[2]) == "table" then
                if ns.Secret and ns.Secret(r[2]) then sawSecret = true; active = nil
                else name, tex, active, sid = r[2].name, r[2].texture, r[2].active, r[2].spellID end
            end
            if active ~= nil then
                if ns.Secret and (ns.Secret(active) or ns.Secret(name) or ns.Secret(sid) or ns.Secret(tex)) then
                    sawSecret = true
                elseif active then
                    if sid and IS[sid] then return sid end
                    for _, id in ipairs(K.IDS) do
                        if (name ~= nil and name == spellName(id)) or (tex ~= nil and tex == spellIcon(id)) then return id end
                    end
                end
            end
        end
        if not listErr and not sawSecret then return false end
    end
    if GetTrackingTexture then
        K.via = "tex"
        local ok, tex = pcall(GetTrackingTexture)
        if ok and not (ns.Secret and ns.Secret(tex)) then
            if tex == nil then return false end
            for _, id in ipairs(K.IDS) do
                if spellIcon(id) == tex then return id end
            end
            return false
        end
    end
    local get = C_UnitAuras and C_UnitAuras.GetPlayerAuraBySpellID
    K.via = get and "aura" or "none"
    if get then
        for _, id in ipairs(K.IDS) do
            local ok, a = pcall(get, id)
            if ok and type(a) == "table" and not (ns.Secret and ns.Secret(a)) then return id end
        end
    end
    return nil
end
function K.Quiet()
    return yes(UnitIsDeadOrGhost, "player") or yes(UnitOnTaxi, "player") or yes(UnitInVehicle, "player")
end
-- → "off"（不管）/ "miss"（追踪没对）/ "ok", 该开的追踪技能 ID
function K.State()
    if not K.On() or not K.Known() or K.Quiet() then return "off" end
    -- 11-27 用户截图（奥山里追踪浮标没了）：战场 / 副本里追踪读不到时，原来只认「本次登录自己放过的追踪」，没放过就整局不提醒。
    --   现在读得到时也记一笔（K.last）：进战场前读到的追踪会带进去（追踪换图 / 死亡都不掉），之后自己再放的追踪覆盖它
    local cur = K.Cur()
    if cur == nil then
        if K.last == nil and ns.db ~= nil and K.DB().last ~= nil then K.last = K.DB().last end
        cur = K.last
    else
        K.last = cur
        if ns.db ~= nil then K.DB().last = cur end
        remember(cur)
    end
    local want = K.Want()
    -- GI-470：地下城 / 团本里没选目标（或目标不在 7 类）、一个追踪都没开 → 提醒开上次用的追踪
    if not want and cur == false and K.InstPvE() then
        want = K.Pref()
        if want then K.why = "inst" end
    end
    if not want or cur == nil then return "off" end
    if cur == want then return "ok", want end
    return "miss", want
end

-- ---------- 浮标 ----------
local ui = {}
local win, sec
K.ui = ui
local function savePos()
    if not win then return end
    local p, _, _, x, y = win:GetPoint()
    K.DB().pos = { p or "CENTER", x or 0, y or 0 }
end
local function place(f)
    local pos = K.DB().pos
    f:ClearAllPoints()
    if type(pos) == "table" and pos[1] then f:SetPoint(pos[1], UIParent, pos[1], tonumber(pos[2]) or 0, tonumber(pos[3]) or 0)
    else f:SetPoint("CENTER", UIParent, "CENTER", -30, -210) end   -- 强击光环浮标 -120、守护浮标 -210：并排不叠
end
local function tip(self)
    if not (GameTooltip and GameTooltip.SetOwner) then return end
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:AddLine("|cff33ff99GI|r " .. L("强化追踪提醒", "Improved Tracking reminder"))
    GameTooltip:AddLine(inCombat() and L("战斗中点浮标不施法，请按自己的技能键", "In combat the icon can't cast - use your own keybind")
        or (K.why == "inst" and K.want and (L("左键：开", "Left-click: cast ") .. tostring(spellName(K.want)) .. L("（上次用的）", " (last used)")))
        or L("左键：开这个追踪", "Left-click: switch tracking"), 1, 1, 1)
    GameTooltip:AddLine(L("按住拖动：挪位置    右键：关掉提醒", "Drag: move    Right-click: turn off"), 0.6, 0.6, 0.6)
    GameTooltip:Show()
end
local function untip() if GameTooltip then GameTooltip:Hide() end end
local function dragOn() if win then win:StartMoving() end end
local function dragOff()
    if not win then return end
    win:StopMovingOrSizing()
    savePos()
    K.Sync()
end
local function click(_, mb)
    if mb ~= "RightButton" then return end
    untip()
    K.SetOn(false)
    ns.Print(L("强化追踪提醒已关。找回：设置里搜「追踪」，或 /gi 追踪 on", "Improved Tracking reminder turned off. Bring it back: search \"tracking\" in Settings, or /gi track on"))
end
local function wire(f)
    if f.RegisterForDrag then f:RegisterForDrag("LeftButton") end
    f:SetScript("OnEnter", tip)
    f:SetScript("OnLeave", untip)
    f:SetScript("OnDragStart", dragOn)
    f:SetScript("OnDragStop", dragOff)
end
local function circle(owner, tex)
    if not (tex.AddMaskTexture and owner.CreateMaskTexture) then return end
    local m = owner:CreateMaskTexture()
    if not m then return end
    m:SetTexture("Interface\\CharacterFrame\\TempPortraitAlphaMask", "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
    m:SetAllPoints(tex)
    tex:AddMaskTexture(m)
end
local function buildWin()
    local f = CreateFrame("Button", "GearInsightForeverTrackOrb", UIParent)
    f:SetSize(40, 40); f:SetFrameStrata("MEDIUM"); f:SetClampedToScreen(true); f:SetMovable(true)
    place(f)
    if f.RegisterForClicks then f:RegisterForClicks("LeftButtonUp", "RightButtonUp") end
    ui.tag = f:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    ui.tag:SetPoint("BOTTOM", f, "TOP", 0, 0)
    ui.tag:SetText("|cff33ff99GI|r " .. L("追踪", "Tracking"))
    ui.disc = f:CreateTexture(nil, "BACKGROUND", nil, 1)
    ui.disc:SetSize(36, 36); ui.disc:SetPoint("CENTER", f, "CENTER", 0, 0); ui.disc:SetColorTexture(0.06, 0.05, 0.04, 0.95)
    circle(f, ui.disc)
    ui.ic = f:CreateTexture(nil, "ARTWORK")
    ui.ic:SetSize(30, 30); ui.ic:SetPoint("CENTER", ui.disc, "CENTER", 0, 0); ui.ic:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    circle(f, ui.ic)
    ui.ring = f:CreateTexture(nil, "OVERLAY", nil, 1)
    ui.ring:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")
    ui.ring:SetSize(68, 68); ui.ring:SetPoint("TOPLEFT", ui.disc, "TOPLEFT", -5, 5)
    ui.txt = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    ui.txt:SetPoint("TOP", ui.disc, "BOTTOM", 0, -1)
    local font, sz = ui.txt:GetFont()
    if font then pcall(ui.txt.SetFont, ui.txt, font, math.max(11, tonumber(sz) or 11), "OUTLINE") end
    if f.CreateAnimationGroup then
        local ok, g = pcall(f.CreateAnimationGroup, f)
        local a = ok and g and g.CreateAnimation and g:CreateAnimation("Alpha")
        if a and a.SetFromAlpha then
            a:SetFromAlpha(1); a:SetToAlpha(0.35); a:SetDuration(0.6)
            if g.SetLooping then g:SetLooping("BOUNCE") end
            ui.blink = g
        end
    end
    wire(f)
    f:SetScript("OnClick", click)
    f:SetScript("OnHide", function(self) pcall(self.StopMovingOrSizing, self) end)
    f:Hide()
    return f
end
-- 安全按钮：左键 = 开对应的追踪。挂在 UIParent 上、不锚浮标（锚上去浮标就跟着受保护）
local function buildSec()
    local ok, b = pcall(CreateFrame, "Button", "GearInsightForeverTrackCast", UIParent, "SecureActionButtonTemplate")
    if not ok or not b or not b.SetAttribute then return nil end
    b:SetSize(40, 40); b:SetFrameStrata("MEDIUM")
    if b.SetFrameLevel and win.GetFrameLevel then b:SetFrameLevel((tonumber(win:GetFrameLevel()) or 1) + 5) end
    if b.RegisterForClicks then b:RegisterForClicks("AnyUp", "AnyDown") end
    b:SetAttribute("useOnKeyDown", false)
    b:SetAttribute("type1", "spell")
    b:SetAttribute("shift-type1", "gimove")
    if RegisterStateDriver then
        b:SetAttribute("_onstate-gitk", [[ if newstate == "1" then self:Hide() end ]])   -- 进战斗自己藏起来
        RegisterStateDriver(b, "gitk", "[combat] 1; 0")
    end
    wire(b)
    b:SetScript("PostClick", click)
    b:Hide()
    return b
end
-- 把安全按钮对到浮标上、换成要开的那个追踪（只在脱战时动它；战斗中记一笔，脱战补）
function K.Sync()
    if inCombat() then K.dirty = true; return false end
    K.dirty = nil
    local want = win ~= nil and win:IsShown() and K.want and spellName(K.want) or false
    if not sec then
        if not want then K.secOn = false; return true end
        sec = buildSec()
        K.sec = sec
        if not sec then K.secOn = false; return true end
    end
    if want then
        local p, _, _, x, y = win:GetPoint()
        sec:ClearAllPoints()
        sec:SetPoint(p or "CENTER", UIParent, p or "CENTER", x or 0, y or 0)
        if K.secSpell ~= want then sec:SetAttribute("spell1", want); K.secSpell = want end
        sec:Show()
    else
        sec:Hide()
    end
    K.secOn = want and true or false
    return true
end
function K.Draw(st, want)
    local show = st == "miss"
    if not win then
        if not show then return end
        win = buildWin()
        ui.win = win
    end
    local changed = show and K.want ~= want
    if show then
        K.want = want
        ui.ic:SetTexture(spellIcon(want))
        ui.txt:SetText("|cffff4433" .. (K.why == "inst" and L("没开追踪", "No tracking") or (L("开", "Use ") .. tostring(spellName(want)))) .. "|r")
        if ui.blink then pcall(ui.blink.Play, ui.blink) end
    end
    if win:IsShown() ~= show then win:SetShown(show) end
    K.shown = show
    if (K.secOn or false) ~= show or changed or K.dirty then K.Sync() end
end
function K.Check(why)
    local st, want = K.State()
    K.st = st
    if st == "ok" then K.warned = nil end   -- 开对了：下次再没对重新提醒
    K.Draw(st, want)
    return st
end
-- 追踪没对 / 没开：屏幕上方说一句 + 响一声。GI-470：同一情况只说一次（K.warned 记说过的「该开的追踪」），
--   开对了（Check 清）/ 换进新地方（PLAYER_ENTERING_WORLD 清）后才重新说；目标换成另一类 = 新情况，再说一次
function K.Warn()
    if K.st ~= "miss" or not K.want then return false end
    K.warned = K.warned or {}
    local key = tostring(K.want) .. (K.why == "inst" and ":inst" or "")
    if K.warned[key] then return false end
    K.warned[key] = now()
    if K.Msg() and UIErrorsFrame and UIErrorsFrame.AddMessage then
        local m = K.why == "inst" and (L("没开追踪：开", "No tracking: use ") .. tostring(spellName(K.want)))
            or (L("追踪没对：开", "Wrong tracking: use ") .. tostring(spellName(K.want)))
        pcall(UIErrorsFrame.AddMessage, UIErrorsFrame, m, 1, 0.25, 0.1)
    end
    if K.Sound() and PlaySound then pcall(PlaySound, 8959) end
    return true
end
function K.SetOn(v) K.DB().on = v and true or false; K.Check("set") end
function K.ResetPos()
    K.DB().pos = nil
    if win then place(win); K.Sync() end
end

local ev = CreateFrame("Frame")
K.ev = ev
if ev.RegisterUnitEvent then
    pcall(ev.RegisterUnitEvent, ev, "UNIT_SPELLCAST_SUCCEEDED", "player")
    pcall(ev.RegisterUnitEvent, ev, "UNIT_AURA", "player")
end
for _, e in ipairs({ "PLAYER_ENTERING_WORLD", "PLAYER_TARGET_CHANGED", "MINIMAP_UPDATE_TRACKING", "PLAYER_REGEN_DISABLED", "PLAYER_REGEN_ENABLED",
    "PLAYER_DEAD", "PLAYER_ALIVE", "PLAYER_UNGHOST", "PLAYER_CONTROL_GAINED", "PLAYER_CONTROL_LOST", "SPELLS_CHANGED", "TRAIT_CONFIG_UPDATED", "ZONE_CHANGED_NEW_AREA" }) do
    pcall(ev.RegisterEvent, ev, e)
end
function K.OnEvent(e, unit, _, spell)
    if e == "SPELLS_CHANGED" or e == "PLAYER_ENTERING_WORLD" or e == "TRAIT_CONFIG_UPDATED" then K.kn = nil end
    if e == "PLAYER_ENTERING_WORLD" then K.warned = nil end   -- 换进新地方 = 新情况
    if e == "UNIT_SPELLCAST_SUCCEEDED" then   -- 读不到当前追踪的客户端靠这个跟：自己放了哪个追踪
        if unit ~= "player" then return end
        local sid = clean(spell)
        if not (sid and IS[sid]) then return end
        K.last = sid
        if ns.db ~= nil then K.DB().last = sid end
        remember(sid)
    end
    K.Check(e)
    if e == "PLAYER_REGEN_DISABLED" then
        if sec and not RegisterStateDriver then pcall(sec.Hide, sec) end
        K.Warn()
    elseif e == "PLAYER_REGEN_ENABLED" then K.Sync()
    elseif e == "PLAYER_TARGET_CHANGED" and inCombat() then K.Warn()   -- 战斗中切到另一类目标：新情况说一次
    elseif e == "PLAYER_ENTERING_WORLD" and (K.InstPvE() or K.PvP()) then
        -- 进副本 / 战场：读条刚完说了看不见，等 3 秒再看一次再说
        local function later() pcall(K.Check, "enter"); pcall(K.Warn) end
        if C_Timer and C_Timer.After then pcall(C_Timer.After, 3, later) else later() end
    end
end
ev:SetScript("OnEvent", function(_, e, unit, a2, a3) pcall(K.OnEvent, e, unit, a2, a3) end)

-- ---------- /gi 追踪 ----------
ns.ExtraSlash = ns.ExtraSlash or {}
local function slash(rest)
    rest = tostring(rest or ""):lower()
    if rest:find("off") or rest:find("关") then K.SetOn(false)
    elseif rest:find("on") or rest:find("开") then K.SetOn(true)
    elseif rest:find("reset") or rest:find("重置") then K.ResetPos() end
    local st = K.Check("slash")
    if rest:find("diag") or rest:find("诊断") then
        local cur = K.Cur()
        local wt = K.Want()
        ns.Print("追踪诊断 天赋=" .. tostring(K.Known(true)) .. "(" .. tostring(K.knVia) .. ") 副本=" .. tostring(K.InstPvE()) .. " 战场=" .. tostring(K.PvP())
            .. " 目标=" .. tostring(call(UnitCreatureType, "target")) .. "/打=" .. tostring(yes(UnitCanAttack, "player", "target"))
            .. " 该开=" .. tostring(wt) .. "(" .. tostring(K.why) .. ") 现在=" .. tostring(cur) .. " 途径=" .. tostring(K.via) .. " 沿用=" .. tostring(K.last) .. " 状态=" .. tostring(st))
    end
    local pvp, say = K.PvP(), nil
    if not K.On() then say = L("已关", "off")
    elseif not K.Known() then
        if K.knVia == "keep" and K.knSure == nil then
            say = L("读不到天赋（战场 / 副本里保密），进来前也没读到过，先不提醒；出去后会重读", "can't read talents here (hidden in battlegrounds / instances) and none read before - silent for now")
        else
            say = L("没点强化追踪天赋，不提醒（这个提醒只给点了强化追踪的猎人，点上后自动启用）", "Improved Tracking not learned - silent (turns on by itself once you take the talent)")
        end
    elseif st == "miss" then
        say = L("该开", "use ") .. tostring(spellName(K.want)) .. (K.why == "pvp" and L("（战场里对手都是玩家 = 人型生物）", " (battleground: enemies are players = humanoids)") or "")
    elseif st == "ok" then
        say = K.why == "pvp" and L("战场里追踪人型生物开着", "tracking humanoids in the battleground") or L("追踪对着", "tracking matches the target")
    elseif pvp and not learned(K.HUMAN) then
        say = L("战场里该开追踪人型生物，但你还没学这个技能", "battleground wants Track Humanoids, which you haven't learned")
    elseif pvp then
        say = L("战场里读不到现在开的追踪、也没记录；自己放一次追踪后就能跟上", "can't read your tracking in this battleground yet - cast a tracking once and it follows")
    else
        say = L("开着（选中能打的野兽 / 人型 / 亡灵等目标时才看；战场 / 竞技场里不用选目标）", "on (checks when you target an attackable beast / humanoid / undead ...; no target needed in battlegrounds / arenas)")
    end
    if K.On() and K.Known() and K.knVia == "keep" then say = say .. L("（天赋按进战场前读到的算）", " (talent as read before entering)") end
    ns.Print(L("强化追踪提醒：", "Improved Tracking reminder: ") .. say .. L("  |cff9a9a9a/gi 追踪 on|off|重置|r", "  |cff9a9a9a/gi track on|off|reset|r"))
end
ns.ExtraSlash.track = slash
ns.ExtraSlash["追踪"] = slash

-- ---------- 开关（设置可搜「追踪」；功能中心「职业」；窗口与提醒）----------
if ns.RegisterSettings then
    ns.RegisterSettings({ key = "trkremind", order = 58.28, data = "general", avail = function() return ns.TrackRemind ~= nil end,
        title = function() return L("猎人追踪没开 / 不对时提醒", "Hunter: remind when tracking is off / wrong") end, short = function() return L("追踪提醒", "Tracking reminder") end,
        items = {
            { type = "check", id = "trkremind.on", keys = K.KEYS,
              text = function() return L("追踪没开 / 不对时提醒：选中的目标和现在开的追踪对不上、进副本没开追踪时出浮标；战场 / 竞技场里不用选目标，没开追踪人型生物就提醒；脱战点浮标直接换（点了强化追踪天赋才有，对被追踪类型加伤 5%）",
                  "Remind when tracking is off / wrong: icon when your tracking doesn't match the target's type or no tracking is on in a dungeon / raid; in battlegrounds / arenas it asks for Track Humanoids without a target; click it out of combat to switch (Improved Tracking talent required: +5% damage to the tracked type)") end,
              get = function() return K.On() end, set = function(v) K.SetOn(v) end },
            { type = "check", id = "trkremind.msg", keys = K.KEYS,
              text = function() return L("追踪没开 / 不对：进副本、进战斗时屏幕上方提示一句（同一情况只说一次）", "Tracking off / wrong when entering a dungeon or combat: show a message (once per situation)") end,
              get = function() return K.Msg() end, set = function(v) K.DB().msg = v and true or false end },
            { type = "check", id = "trkremind.snd", keys = K.KEYS,
              text = function() return L("追踪没开 / 不对：进副本、进战斗时响一声（同一情况只响一次）", "Tracking off / wrong when entering a dungeon or combat: play a sound (once per situation)") end,
              get = function() return K.Sound() end, set = function(v) K.DB().snd = v and true or false end },
        } })
end
if ns.Feature then
    ns.Feature({ key = "trackremind", cat = "class", zh = "猎人追踪没开 / 不对时提醒", en = "Hunter: tracking off / wrong reminder", class = "Hunter", sw = "trkremind.on", def = true,
        files = { "TrackRemind.lua" },
        dzh = "点了强化追踪天赋：目标类型和现在开的追踪对不上、进副本没开追踪时出浮标（战场里不用选目标，提醒开追踪人型生物），脱战点一下就换；同一情况只提醒一次", den = "With Improved Tracking: shows an icon when your tracking doesn't match the target or no tracking is on in a dungeon / raid (in battlegrounds: Track Humanoids, no target needed); click it out of combat to switch; once per situation" })
end
if ns.RegisterWindow then
    ns.RegisterWindow({ key = "trackOrb", order = 55.7, title = function() return L("强化追踪浮标（猎人）", "Improved Tracking icon (Hunter)") end,
        avail = function() return ns.TrackRemind ~= nil end,
        state = function()
            if not K.On() then return L("已关闭", "Closed") end
            return K.Known() and L("开着（追踪没对时出来）", "On (shows when tracking is wrong)") or L("开着（没点强化追踪天赋，不出来）", "On (talent not learned)")
        end,
        actions = function()
            local on = K.On()
            return {
                { text = on and L("关闭", "Hide") or L("打开", "Show"), fn = function() K.SetOn(not on) end },
                { text = L("重置位置", "Reset position"), fn = function() K.ResetPos() end },
            }
        end })
end

if IsLoggedIn and IsLoggedIn() then pcall(K.Check, "load") end
