-- HOLD：术士「进本绑石头提醒」（11-18 用户「增加一个SS进本绑石头提醒，看好时间」），游戏内实测前不进发行包
--
-- 11-25 用户「同意」合并老灵魂石功能：本文件精简成只管两件事 ——
--   ① 进副本队伍时出一个小条，提醒绑石头（进本那一下喊一次）；② 一键给治疗绑石头的安全按钮（包里没石头 → 制造灵魂石）。
--   原来这里的「扫全队光环看我的石头在谁身上 / 剩 2 分钟提醒 / 没了提醒 / 冷却好了提醒 / 11-22 绑定计时兜底」全部删掉，
--   交给术士专属子插件 _ClassWarlock 的 SoulstoneTrack.lua（记账 + 浮标 + 快到期高亮 + 到期 / 用掉提醒）和组队子插件的队长视图，
--   ⛔ 这里不再自己判断石头没了 / 到期，也不再喊（不留两边各喊一次的可能）。
--   小条第一行（石头在谁身上 / 剩余 / 已使用 / 已失效）读 ns.SoulstoneTrack 的数据；第二行（冷却 · 包里）也读它；
--   它不在（没装 / HOLD 没进包 / 关了）→ 第一行只写「进本记得绑灵魂石」，第二行只写包里有没有石头。
--
-- ① 放在哪：职业子插件 GearInsight_Forever_Class（单独一个文件好按文件 HOLD）
--   · 里面有安全按钮，_Class 战斗中一律不加载（ModStub.lua noCombat）→ 按钮只在脱战时建、属性只在脱战时设
--   · 拆分包：术士在副本里的队伍中（提醒开着）时 ClassStub.lua 条件加载 _Class；合并包登录就在，非术士不注册事件、不建框
-- ② 数据：物品 初级 5232 / 次级 16892 / 灵魂石 16893 / 强效 16895 / 特效 16896（名字 + 物品等级 = 开服 DB2 ItemSparse_1.60.1.70532_zhCN.csv）；
--   灵魂碎片 6265；制造灵魂石 693 / 20752 / 20755 / 20756 / 20757（TrainNowData.lua）；灵魂石复活 20707 / 20762 / 20763 / 20764 / 20765
--   （DB2 1.60.1.70790 ItemXItemEffect 核对，只用来认「我刚绑了谁」给「密语告诉他」用）
-- ③ 什么时候出：术士 · 在副本（5 人本 / 团本）里的队伍中 · 提醒开着（默认开）· 学会了制造灵魂石或包里有石头
-- ④ 提醒（屏幕中间一行 + 本地聊天框一行 + 提示音，⛔ 只有自己看得到）：只剩「进本了：记得给 X 绑灵魂石 / 包里没石头先做一个」，
--   每次进本一次；追踪模块说已经有生效中的石头 → 不喊
-- ⑤ 按钮（SecureActionButton）：包里有石头 → type=item，左键用到默认目标（队里的治疗：职责标了治疗的 → 按职业猜 牧师 > 萨满 > 德鲁伊 > 圣骑士；
--   /gi 灵魂石 设 可以把当前目标设成默认），右键用到当前目标，Shift+右键用到焦点；包里没石头 → type=spell 制造灵魂石（学会的最高级）。
--   ⛔ 战斗中不改属性、不显示 / 隐藏 / 挪动小条，只改字（队伍变了目标要脱战后才换）
-- ⑥ 开关：ns.db.soulstone = { on（nil = 开，false = 关）, sound（nil = 开）, tell（true = 绑完出「密语告诉他」小按钮，默认关）, pos, pin }
--   命令 /gi 灵魂石（/gi ss）：检查 · 开 · 关 · 重置 · 设（当前目标设成默认）· 声音 · 密语 · 探针
--   「密语告诉他」：⛔ 只在用户点了那个小按钮时发一句密语，不带插件名；默认不出这个按钮
-- ⑦ 刷新：事件 + 小条显示着时 C_Timer 每秒走一下字（⛔ 不建 OnUpdate、不注册 UNIT_AURA —— 光环归追踪模块读）
local _, ns = ...; ns = _G.GearInsightForever or ns

local SS = {}
ns.Soulstone = SS
local function L(cn, en) return ns.L(cn, en) end

SS.BTN = "GearInsightForeverSoulstoneBtn"
SS.GRACE = 3        -- 进世界后这么多秒内不提醒（背包 / 追踪模块还没刷出来）
SS.SNOOZE = 600     -- 点 × 后这么久不显示
SS.REPEAT = 20      -- 同一种提醒至少隔这么久
SS.SHARD = 6265
SS.SHARD_COST = 1   -- 经典值，需核对
SS.ICON = "Interface\\Icons\\INV_Misc_Orb_04"

-- ---------- 数据（来源见文件头 ②）----------
SS.ITEMS = {   -- { 物品 id, 物品等级（= 制造等级）, 中文, 英文 }，高到低
    { 16896, 60, "特效灵魂石", "Major Soulstone" },
    { 16895, 50, "强效灵魂石", "Greater Soulstone" },
    { 16893, 40, "灵魂石", "Soulstone" },
    { 16892, 30, "次级灵魂石", "Lesser Soulstone" },
    { 5232, 18, "初级灵魂石", "Minor Soulstone" },
}
SS.CREATE = { { 20757, 60 }, { 20756, 50 }, { 20755, 40 }, { 20752, 30 }, { 693, 18 } }   -- 制造灵魂石，高到低
SS.BUFF_IDS = { [20707] = true, [20762] = true, [20763] = true, [20764] = true, [20765] = true }
SS.HEAL_ORDER = { PRIEST = 1, SHAMAN = 2, DRUID = 3, PALADIN = 4 }

-- ---------- 小工具 ----------
local function now() return GetTime and GetTime() or 0 end
local function combat() return InCombatLockdown and InCombatLockdown() and true or false end
local function sec(v) return issecretvalue ~= nil and issecretvalue(v) and true or false end
SS.IsSecret = sec
-- 调游戏接口 → 第一个返回值, 是不是 secret（接口不存在 / 出错 = nil, false）
local function ask(f, ...)
    if type(f) ~= "function" then return nil, false end
    local ok, v = pcall(f, ...)
    if not ok then return nil, false end
    if sec(v) then return nil, true end
    return v, false
end
local function mmss(s)
    s = math.max(0, math.floor((tonumber(s) or 0) + 0.5))
    return string.format("%d:%02d", math.floor(s / 60), s % 60)
end
SS.Fmt = mmss
local function center(msg)
    if RaidNotice_AddMessage and RaidWarningFrame and ChatTypeInfo and ChatTypeInfo["RAID_WARNING"] then
        if pcall(RaidNotice_AddMessage, RaidWarningFrame, msg, ChatTypeInfo["RAID_WARNING"]) then return end
    end
    if UIErrorsFrame and UIErrorsFrame.AddMessage then pcall(UIErrorsFrame.AddMessage, UIErrorsFrame, msg, 1, 0.82, 0.1) end
end
function SS.IsWarlock()
    if not UnitClass then return false end
    local ok, _, c = pcall(UnitClass, "player")
    if not ok or sec(c) then return false end
    return c == "WARLOCK"
end
local function unitName(u)
    local n = ask(UnitName, u)
    return type(n) == "string" and n or nil
end
local function isMe(u)
    if u == "player" then return true end
    local v, s = ask(UnitIsUnit, u, "player")
    return (not s) and v and true or false
end

-- ---------- 设置（ns.db.soulstone；nil = 默认）----------
function SS.DB()
    if not ns.db then return {} end
    if type(ns.db.soulstone) ~= "table" then ns.db.soulstone = {} end
    return ns.db.soulstone
end
function SS.On() return not (ns.db and type(ns.db.soulstone) == "table" and ns.db.soulstone.on == false) end
function SS.SoundOn() return not (ns.db and type(ns.db.soulstone) == "table" and ns.db.soulstone.sound == false) end
function SS.TellOn() return ns.db ~= nil and type(ns.db.soulstone) == "table" and ns.db.soulstone.tell == true end
function SS.SetOn(v)
    if v then SS.DB().on = nil; SS.snoozeUntil = 0 else SS.DB().on = false end
    SS.Refresh()
end

-- ---------- 队伍 ----------
function SS.InGroupInstance()
    local g, s = ask(IsInGroup)
    if s then return nil end
    if not g then return false end
    local ok, inst, typ = pcall(IsInInstance or function() return false end)
    if not ok or sec(inst) or sec(typ) then return nil end
    return (inst and (typ == "party" or typ == "raid")) and true or false
end
function SS.Units()
    local list = {}
    local raid = ask(IsInRaid)
    local n = tonumber((ask(GetNumGroupMembers))) or 0
    if raid then
        for i = 1, math.min(n, 40) do list[#list + 1] = "raid" .. i end
    else
        list[1] = "player"
        for i = 1, math.min(math.max(n - 1, 0), 4) do list[#list + 1] = "party" .. i end
    end
    local out = {}
    for _, u in ipairs(list) do
        if u == "player" or ask(UnitExists, u) then out[#out + 1] = u end
    end
    return out
end

-- 包里最好的一块 → 物品行, 数量, 读不读得到
function SS.BagStone()
    local f = (C_Item and C_Item.GetItemCount) or GetItemCount
    local anyKnown = false
    for _, it in ipairs(SS.ITEMS) do
        local n, s = ask(f, it[1])
        if not s and n ~= nil then anyKnown = true end
        n = tonumber(n) or 0
        if n > 0 then return it, n, true end
    end
    return nil, 0, anyKnown
end
function SS.Shards()
    local f = (C_Item and C_Item.GetItemCount) or GetItemCount
    local n = ask(f, SS.SHARD)
    return tonumber(n)
end
local function known(id)
    if C_SpellBook and C_SpellBook.IsSpellKnown and ask(C_SpellBook.IsSpellKnown, id) then return true end
    if IsPlayerSpell and ask(IsPlayerSpell, id) then return true end
    if IsSpellKnown and ask(IsSpellKnown, id) then return true end
    return false
end
function SS.CreateSpell()
    for _, c in ipairs(SS.CREATE) do if known(c[1]) then return c[1], c[2] end end
    return nil
end

-- 默认目标 → unit, 名字, 怎么挑的（"pin" 指定 / "healer" 职责 / "guess" 按职业猜）；队里没有 = nil
function SS.Target()
    local units = {}
    for _, u in ipairs(SS.Units()) do if not isMe(u) then units[#units + 1] = u end end
    local pin = SS.DB().pin
    if type(pin) == "string" and pin ~= "" then
        for _, u in ipairs(units) do if unitName(u) == pin then return u, pin, "pin" end end
    end
    for _, u in ipairs(units) do
        if ask(UnitGroupRolesAssigned, u) == "HEALER" then return u, unitName(u) or u, "healer" end
    end
    local best, bu
    for _, u in ipairs(units) do
        local ok, _, c = pcall(UnitClass, u)
        local o = ok and not sec(c) and SS.HEAL_ORDER[c]
        if o and (not best or o < best) then best, bu = o, u end
    end
    if bu then return bu, unitName(bu) or bu, "guess" end
    return nil
end

-- ---------- 追踪模块（_ClassWarlock 的 SoulstoneTrack.lua）的数据 ----------
-- → 追踪模块的 view（kind = none / aura / calc / away / used / expired / gone）| nil（模块不在 / 关着）
function SS.TrackView()
    local TR = ns.SoulstoneTrack
    if not (TR and TR.On and TR.On()) then return nil end
    local v = TR.view
    if not v and TR.Update then
        local ok, r = pcall(TR.Update, "bar")
        v = ok and r or nil
    end
    if type(v) ~= "table" or v.kind == "off" then return nil end
    return v
end
local ACTIVE = { aura = true, calc = true, away = true }
SS.ACTIVE = ACTIVE

-- ---------- 状态 ----------
SS.graceUntil, SS.snoozeUntil = 0, 0
SS.alerted, SS.log = {}, {}
-- 现在该不该显示 → 要不要显示, 原因, 状态表
function SS.Check()
    if not ns.db then return false, "nodb" end
    if not SS.IsWarlock() then return false, "class" end
    if not SS.On() then return false, "off" end
    local gi = SS.InGroupInstance()
    if gi == nil then return false, "unknown" end
    if not gi then return false, "notinst" end
    local st = {}
    st.stone, st.count, st.bagKnown = SS.BagStone()
    st.create = SS.CreateSpell()
    if not st.stone and not st.create then return false, "unlearned" end
    st.shards = SS.Shards()
    st.tv = SS.TrackView()
    st.tu, st.tname, st.thow = SS.Target()
    SS.st = st
    if now() < (SS.snoozeUntil or 0) then return false, "snooze", st end
    return true, "show", st
end
-- 现在缺什么 → "ok"（追踪模块说有生效中的石头）/ "make"（包里没石头）/ "bind" / "unknown"
function SS.Need(st)
    if not st then return "unknown" end
    if st.tv and ACTIVE[st.tv.kind] then return "ok" end
    if not st.stone then return st.bagKnown and "make" or "unknown" end
    return "bind"
end

-- ---------- 提醒（只有自己看得到；只剩进本那一下）----------
function SS.Alert(kind, msg)
    local t = now()
    if (SS.alerted[kind] or -1e9) + SS.REPEAT > t then return false end
    SS.alerted[kind] = t
    table.insert(SS.log, { kind = kind, msg = msg, t = t })
    if #SS.log > 20 then table.remove(SS.log, 1) end
    center(msg)
    if ns.Print then ns.Print(msg) end
    if SS.SoundOn() and PlaySound and SOUNDKIT and SOUNDKIT.RAID_WARNING then pcall(PlaySound, SOUNDKIT.RAID_WARNING) end
    return true
end
local function makeText(st)
    local sh = st.shards
    if sh ~= nil and sh < SS.SHARD_COST then
        return string.format(L("包里没有灵魂石，碎片也不够（%d 个），先吸几个碎片再做", "No soulstone in your bags and not enough shards (%d) - drain some first"), sh)
    end
    return L("包里没有灵魂石，先做一个", "No soulstone in your bags - make one first")
end
local function whoText(st)
    if st.tname then return st.tname end
    return L("治疗", "your healer")
end
-- 进本：这次进副本第一次读全状态时喊一次（已经有生效中的石头 = 不喊）
function SS.Alerts(st)
    if not st or not SS.entered or now() < (SS.graceUntil or 0) then return end
    local need = SS.Need(st)
    if need == "unknown" then return end
    SS.entered = false
    if need == "make" then SS.Alert("enter", L("进本了：", "In the dungeon: ") .. makeText(st))
    elseif need == "bind" then SS.Alert("enter", string.format(L("进本了：记得给 %s 绑灵魂石", "In the dungeon: soulstone %s"), whoText(st))) end
end

-- ---------- 安全按钮 ----------
SS.attrWrites = 0
local ATTR_KEYS = { "type", "item", "spell", "unit", "unit2", "shift-unit2" }
local function setAttrs(b, spec)
    if combat() then return false end   -- ⛔ 战斗中不改属性
    local cur = rawget(b, "_ssAttr")
    local same = cur ~= nil
    if same then for _, k in ipairs(ATTR_KEYS) do if cur[k] ~= spec[k] then same = false; break end end end
    if same then return true end
    for _, k in ipairs(ATTR_KEYS) do b:SetAttribute(k, spec[k]) end
    local copy = {}
    for _, k in ipairs(ATTR_KEYS) do copy[k] = spec[k] end
    rawset(b, "_ssAttr", copy)
    SS.attrWrites = SS.attrWrites + 1
    return true
end
SS.SetAttrs = setAttrs
-- 状态 → 按钮属性
function SS.Spec(st)
    if st.stone then
        return { type = "item", item = "item:" .. st.stone[1], unit = st.tu or "target", unit2 = "target", ["shift-unit2"] = "focus" }
    end
    if st.create then return { type = "spell", spell = st.create } end
    return {}
end

-- ---------- 小条 ----------
local function savePos()
    local f = SS.frame
    if not f then return end
    local p, _, _, x, y = f:GetPoint()
    SS.DB().pos = { p or "CENTER", x or 0, y or 0 }
end
local function place(f)
    f:ClearAllPoints()
    local pos = SS.DB().pos
    if type(pos) == "table" and pos[1] then f:SetPoint(pos[1], UIParent, pos[1], tonumber(pos[2]) or 0, tonumber(pos[3]) or 0)
    else f:SetPoint("CENTER", UIParent, "CENTER", 260, -40) end
end
local function tip(self, lines)
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    for i, l in ipairs(lines) do
        if i == 1 then GameTooltip:AddLine(l, 1, 0.82, 0) else GameTooltip:AddLine(l, 1, 1, 1, true) end
    end
    GameTooltip:Show()
end
function SS.Build()
    if SS.frame then return SS.frame end
    if combat() then return nil end
    local f = CreateFrame("Frame", "GearInsightForeverSoulstone", UIParent, BackdropTemplateMixin and "BackdropTemplate" or nil)
    f:SetSize(250, 74); f:SetFrameStrata("MEDIUM"); f:SetClampedToScreen(true)
    if f.SetBackdrop then
        f:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border", edgeSize = 12, insets = { left = 3, right = 3, top = 3, bottom = 3 } })
        f:SetBackdropColor(0.06, 0.03, 0.08, 0.88)
        if f.SetBackdropBorderColor then f:SetBackdropBorderColor(0.6, 0.35, 0.9, 0.9) end
    end
    place(f)
    f:SetMovable(true); f:EnableMouse(true)
    if f.RegisterForDrag then f:RegisterForDrag("LeftButton") end
    f:SetScript("OnDragStart", function(self) if not combat() then self:StartMoving() end end)   -- 里面有安全按钮：战斗中不能挪
    f:SetScript("OnDragStop", function(self) self:StopMovingOrSizing(); savePos() end)
    f.icon = f:CreateTexture(nil, "ARTWORK")
    f.icon:SetSize(16, 16); f.icon:SetPoint("TOPLEFT", 8, -6)
    if f.icon.SetTexture then f.icon:SetTexture(SS.ICON) end
    f.line = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    f.line:SetPoint("LEFT", f.icon, "RIGHT", 5, 0); f.line:SetPoint("RIGHT", f, "RIGHT", -22, 0); f.line:SetJustifyH("LEFT")
    f.sub = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    f.sub:SetPoint("TOPLEFT", 10, -25); f.sub:SetPoint("RIGHT", f, "RIGHT", -8, 0); f.sub:SetJustifyH("LEFT")
    local x = CreateFrame("Button", nil, f)
    x:SetSize(14, 14); x:SetPoint("TOPRIGHT", -5, -5)
    x:SetNormalTexture("Interface\\Buttons\\UI-StopButton")
    x:SetHighlightTexture("Interface\\Buttons\\UI-Common-MouseHilight", "ADD")
    if x.RegisterForClicks then x:RegisterForClicks("LeftButtonUp", "RightButtonUp") end
    x:SetScript("OnClick", function(_, mb) if mb == "RightButton" then SS.Never() else SS.Snooze() end end)
    x:SetScript("OnEnter", function(self)
        tip(self, { L("10 分钟内先别显示", "Not now (10 min)"),
            L("也能 /gi 灵魂石 关", "Also /gi ss off"),
            L("左键 10 分钟内先别显示  ·  右键永久关闭", "Left: not now (10 min)  ·  Right: close for good") })
    end)
    x:SetScript("OnLeave", function() GameTooltip:Hide() end)
    f.close = x
    local b = CreateFrame("Button", SS.BTN, f, "SecureActionButtonTemplate,UIPanelButtonTemplate")
    b:SetSize(234, 22); b:SetPoint("BOTTOM", f, "BOTTOM", 0, 7)
    if b.RegisterForClicks then b:RegisterForClicks("AnyUp", "AnyDown") end
    if ns.SkinButton then ns.SkinButton(b) end
    b:SetScript("OnEnter", function(self)
        local st = SS.st or {}
        if st.stone then
            tip(self, { string.format(L("左键：给 %s 用灵魂石", "Left: soulstone %s"), st.tname or L("当前目标", "your target")),
                L("右键：给当前目标  ·  Shift+右键：给焦点", "Right: your target  ·  Shift+Right: your focus"),
                L("默认目标是队里的治疗；/gi 灵魂石 设 = 把当前目标设成默认", "Default is your healer; /gi ss set = make your target the default"),
                L("战斗中按钮照样能点，但队伍变了目标要脱战后才换", "Works in combat, but the default target only updates out of combat") })
        else
            tip(self, { L("点一下制造灵魂石", "Click to create a soulstone"),
                string.format(L("要 %d 个灵魂碎片", "Needs %d soul shard(s)"), SS.SHARD_COST) })
        end
    end)
    b:SetScript("OnLeave", function() GameTooltip:Hide() end)
    f.btn = b
    -- 「密语告诉他」：默认不出（/gi 灵魂石 密语 打开）；⛔ 只有点了才发
    local t = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    t:SetSize(110, 20); t:SetPoint("TOP", f, "BOTTOM", 0, -2)
    t:SetText(L("密语告诉他", "Whisper them"))
    t:SetScript("OnClick", function() SS.Tell() end)
    t:Hide()
    f.tell = t
    f:Hide()
    SS.frame = f
    return f
end
function SS.Snooze()
    if combat() then return false end
    SS.snoozeUntil = now() + SS.SNOOZE
    if SS.frame then SS.frame:Hide() end
    return true
end
function SS.Never()
    if combat() then ns.Print(L("战斗中收不起这个提醒条，脱战后再右键", "Can't hide it in combat - right-click again after")); return false end
    SS.SetOn(false)
    if SS.frame then SS.frame:Hide() end
    if ns.CloseHint then
        ns.CloseHint("soulstone", L("灵魂石提醒已永久关闭。找回：GI 菜单 → 设置 → 窗口与提醒「灵魂石提醒」点「打开」，或 /gi 灵魂石 开",
            "Soulstone reminder closed for good. Bring it back: GI menu > Settings > Windows & alerts, or /gi ss on"))
    end
    return true
end
function SS.ResetPos()
    if combat() then return false end
    SS.DB().pos = nil
    if SS.frame then place(SS.frame) end
    return true
end

-- 「密语告诉他」（⛔ 只在点按钮时调用；不带插件名）
function SS.TellText()
    return ns.ChatL("给你绑了灵魂石，30 分钟内倒地可以原地复活", "Soulstoned you - if you die in the next 30 min you can resurrect on the spot")   -- 11-19 对外说话语言
end
function SS.Tell()
    local b = SS.lastBind
    if not (b and b.name and SS.TellOn()) then return false end
    local ok = pcall(SendChatMessage, SS.TellText(), "WHISPER", nil, b.name)
    SS.lastBind = nil
    if SS.frame and SS.frame.tell and not combat() then SS.frame.tell:Hide() end
    return ok
end

-- ---------- 文字（石头在谁身上 / 剩余：读追踪模块；不在 =「进本记得绑灵魂石」）----------
function SS.LineText(st)
    local v, TR = st.tv, ns.SoulstoneTrack
    if not v then return L("|cffffd100进本记得绑灵魂石|r", "|cffffd100Remember to soulstone someone|r") end
    local r = v.rec
    local who = (r and TR and TR.NameText) and TR.NameText(r) or (r and r.name) or "?"
    if ACTIVE[v.kind] then
        local look = TR and TR.Look and TR.Look(v)
        local col = (look == "crit" and "ff3322") or (look == "warn" and "ffd919") or "7fbf7f"
        local s = string.format(L("|cff%s灵魂石：|r在 %s 身上 |cff%s剩 %s|r", "|cff%sSoulstone:|r on %s |cff%s%s left|r"), col, who, col, mmss(v.left))
        if v.kind ~= "aura" then s = s .. L("（推算）", " (est.)") end
        return s
    end
    if v.kind == "none" then return L("|cffff9933没人身上有你的灵魂石|r", "|cffff9933Nobody has your soulstone|r") end
    local state = (TR and TR.StateText) and TR.StateText(v) or tostring(v.kind)
    return string.format(L("|cffff9933灵魂石：%s %s|r，再绑一块", "|cffff9933Soulstone: %s %s|r - bind another"), who, state)
end
function SS.SubText(st)
    local TR = ns.SoulstoneTrack
    if st.tv and TR and TR.CdText then
        local ok, s = pcall(TR.CdText)
        if ok and type(s) == "string" then return s end
    end
    if st.stone then return string.format(L("包里 %s", "in bags: %s"), L(st.stone[3], st.stone[4])) end
    if st.shards ~= nil and st.shards < SS.SHARD_COST then return string.format(L("|cffff9933没石头，碎片不够（%d）|r", "|cffff9933no stone, not enough shards (%d)|r"), st.shards) end
    return string.format(L("|cffff9933包里没石头|r（碎片 %s）", "|cffff9933no stone|r (shards %s)"), st.shards ~= nil and tostring(st.shards) or "?")
end
function SS.BtnText(st)
    if st.stone then
        if not st.tu then return L("绑石头 → 当前目标", "Soulstone -> target") end
        local how = st.thow == "healer" and L("治疗", "healer") or st.thow == "pin" and L("指定", "set") or L("按职业猜的治疗", "guessed healer")
        return string.format(L("绑石头 → %s（%s）", "Soulstone -> %s (%s)"), st.tname, how)
    end
    if st.shards ~= nil and st.shards < SS.SHARD_COST then return L("碎片不够，先吸碎片", "Not enough shards") end
    return string.format(L("做灵魂石（碎片 %s）", "Create soulstone (shards %s)"), st.shards ~= nil and tostring(st.shards) or "?")
end
-- 只改字（战斗中也能调）
function SS.Paint()
    local f, st = SS.frame, SS.st
    if not (f and st and f:IsShown()) then return end
    f.line:SetText(SS.LineText(st))
    f.sub:SetText(SS.SubText(st))
    if not combat() then f.btn:SetText(SS.BtnText(st)) end
end

-- ---------- 刷新 ----------
local ticking = false
local function loop()
    if not (SS.frame and SS.frame:IsShown()) then ticking = false; return end
    pcall(SS.Refresh)
    if C_Timer and C_Timer.After then C_Timer.After(1, loop) else ticking = false end
end
-- 小条显示着：每秒走一下字（剩余时间读追踪模块）；收起就停
function SS.Kick()
    if ticking or not (SS.frame and SS.frame:IsShown()) or not (C_Timer and C_Timer.After) then return false end
    ticking = true
    C_Timer.After(1, loop)
    return true
end
function SS.Ticking() return ticking end
function SS.Refresh()
    local want, why, st = SS.Check()
    SS.why = why
    if st and why == "show" then pcall(SS.Alerts, st) end   -- 点了 × 的 10 分钟里提醒也不喊
    local f = SS.frame
    if combat() then
        -- ⛔ 战斗中：不显示 / 不隐藏 / 不改属性，只改字；没显示着的等脱战（PLAYER_REGEN_ENABLED）再弹
        if f and f:IsShown() and st then SS.Paint() end
        SS.pending = want or nil
        return want, why
    end
    SS.pending = nil
    if want then
        f = f or SS.Build()
        if not f then return want, why end
        setAttrs(f.btn, SS.Spec(st))
        f:Show()
        SS.Paint()
        if f.tell then
            if SS.TellOn() and SS.lastBind and SS.lastBind.name and now() - SS.lastBind.t < 120 then f.tell:Show() else f.tell:Hide() end
        end
        SS.Kick()
    elseif f and f:IsShown() then
        f:Hide()
    end
    return want, why
end

local WHY = {
    show = { "提醒小条显示中", "Reminder bar is showing" },
    off = { "灵魂石提醒已关（/gi 灵魂石 开）", "Soulstone reminder is off (/gi ss on)" },
    class = { "灵魂石提醒只给术士用", "Soulstone reminder is for warlocks" },
    notinst = { "不在副本里的队伍中，不显示（进 5 人本 / 团本自动出）", "Not in a dungeon/raid group - shows up when you zone in" },
    unlearned = { "还没学会制造灵魂石，包里也没有", "No Create Soulstone learned and none in bags" },
    unknown = { "读不到队伍 / 副本状态，这次不显示", "Can't read group/instance state, skipped" },
    snooze = { "10 分钟内先不显示", "Snoozed for 10 minutes" },
    nodb = { "存档还没读好", "Settings not loaded yet" },
}
function SS.WhyText(why)
    local w = WHY[why or ""] or { tostring(why), tostring(why) }
    return L(w[1], w[2])
end

-- ---------- 事件 ----------
local ev = CreateFrame("Frame")
SS.ev = ev
function SS.Active() return ns.db ~= nil and SS.On() and SS.IsWarlock() end
function SS.OnEvent(e, a1, a2, a3, a4)
    if sec(a1) then return end
    if (e == "UNIT_SPELLCAST_SENT" or e == "UNIT_SPELLCAST_SUCCEEDED") and a1 ~= "player" then return end
    if e == "PLAYER_ENTERING_WORLD" or e == "ZONE_CHANGED_NEW_AREA" or e == "PLAYER_LOGIN" then
        SS.graceUntil = now() + SS.GRACE
        local gi = SS.InGroupInstance()
        if gi and not SS.inInst then SS.entered = true end
        SS.inInst = gi and true or false
        if C_Timer and C_Timer.After then C_Timer.After(SS.GRACE + 0.5, function() pcall(SS.Refresh) end) end   -- 宽限过了补看一次（进本提醒）
    elseif e == "GROUP_ROSTER_UPDATE" then
        local gi = SS.InGroupInstance()
        if gi and not SS.inInst then SS.entered = true end   -- 在本里进了队
        SS.inInst = gi and true or false
    elseif e == "UNIT_SPELLCAST_SENT" then
        -- (unit, 目标名, castGUID, spellID)：只为「密语告诉他」记下绑给了谁（剩余 / 没了归追踪模块）
        local id = (not sec(a4)) and tonumber(a4) or nil
        if id and SS.BUFF_IDS[id] and not sec(a2) and type(a2) == "string" and a2 ~= "" then SS.sentTarget = a2 end
        return
    elseif e == "UNIT_SPELLCAST_SUCCEEDED" then
        local id = (not sec(a3)) and tonumber(a3) or nil
        if not (id and SS.BUFF_IDS[id]) then return end
        SS.lastBind = { name = SS.sentTarget, t = now() }
        SS.sentTarget = nil
    end
    if not SS.Active() then
        if SS.frame and SS.frame:IsShown() and not combat() then SS.frame:Hide() end
        return
    end
    pcall(SS.Refresh)
end
SS.EVENTS = { "PLAYER_ENTERING_WORLD", "ZONE_CHANGED_NEW_AREA", "GROUP_ROSTER_UPDATE", "PLAYER_ROLES_ASSIGNED",
    "BAG_UPDATE_DELAYED", "UNIT_SPELLCAST_SENT", "UNIT_SPELLCAST_SUCCEEDED",
    "PLAYER_REGEN_ENABLED", "PLAYER_REGEN_DISABLED", "SPELLS_CHANGED", "LEARNED_SPELL_IN_TAB" }
-- ⛔ 非术士：只留一个 PLAYER_LOGIN，不注册别的事件、不建框（合并包里所有职业都会加载这个文件）
SS.armed = false
function SS.Arm()
    if SS.armed or not SS.IsWarlock() then return false end
    SS.armed = true
    for _, e in ipairs(SS.EVENTS) do pcall(ev.RegisterEvent, ev, e) end
    return true
end
pcall(ev.RegisterEvent, ev, "PLAYER_LOGIN")
ev:SetScript("OnEvent", function(_, e, ...)
    if e == "PLAYER_LOGIN" then
        if not SS.Arm() and not SS.armed then pcall(ev.UnregisterEvent, ev, "PLAYER_LOGIN"); return end
    end
    pcall(SS.OnEvent, e, ...)
end)
-- 拆分包里 _Class 晚于进世界才加载 → 补一次（同样先等几秒）；进本加载的那一下也算「刚进本」
ns.AddInit(function()
    if IsLoggedIn and IsLoggedIn() and SS.Arm() then
        SS.graceUntil = now() + SS.GRACE
        local gi = SS.InGroupInstance()
        if gi then SS.entered = true end
        SS.inInst = gi and true or false
        pcall(SS.Refresh)
        if C_Timer and C_Timer.After then C_Timer.After(SS.GRACE + 0.5, function() pcall(SS.Refresh) end) end
    end
end)

-- ---------- 探针：/gi 灵魂石 探针 ----------
function SS.Probe()
    local out = {}
    local function p(s) out[#out + 1] = s end
    local gi = SS.InGroupInstance()
    p(string.format("class=%s level=%s groupInstance=%s", tostring(SS.IsWarlock() and "WARLOCK" or "other"), tostring((ask(UnitLevel, "player"))), tostring(gi)))
    local cnt = (C_Item and C_Item.GetItemCount) or GetItemCount
    local gis = (C_Item and C_Item.GetItemSpell) or GetItemSpell
    for _, it in ipairs(SS.ITEMS) do
        local ok, n, id = pcall(gis or function() end, it[1])
        p(string.format("item %d %s x%s spell=%s/%s", it[1], it[3], tostring((ask(cnt, it[1]))), ok and not sec(n) and tostring(n) or "?", ok and not sec(id) and tostring(id) or "?"))
    end
    p(string.format("shards(6265)=%s create=%s", tostring(SS.Shards()), tostring(SS.CreateSpell())))
    local gsn = (C_Spell and C_Spell.GetSpellName) or GetSpellInfo
    for _, id in ipairs({ 20707, 20762, 20763, 20764, 20765 }) do p(string.format("buff %d = %s", id, tostring((ask(gsn, id))))) end
    local v = SS.TrackView()
    p(v and string.format("track: %s %s left=%s", tostring(v.kind), tostring(v.rec and v.rec.name), v.left and mmss(v.left) or "-") or "track: (SoulstoneTrack not loaded / off)")
    local tu, tn, th = SS.Target()
    p(string.format("target=%s %s %s", tostring(tu), tostring(tn), tostring(th)))
    return out
end

-- ---------- 命令 ----------
ns.ExtraSlash = ns.ExtraSlash or {}
ns.ExtraSlash["灵魂石"] = function(rest)
    rest = (rest or ""):gsub("^[ \t]+", ""):gsub("[ \t]+$", "")
    if not SS.IsWarlock() then ns.Print(SS.WhyText("class")); return end
    local db = SS.DB()
    if rest == "开" or rest == "on" then
        SS.SetOn(true); ns.Print(L("灵魂石提醒：开", "Soulstone reminder: on"))
    elseif rest == "关" or rest == "off" then
        SS.SetOn(false); ns.Print(L("灵魂石提醒：关", "Soulstone reminder: off"))
    elseif rest == "重置" or rest == "reset" then
        if SS.ResetPos() then ns.Print(L("灵魂石提醒小条：位置已重置", "Soulstone bar position reset"))
        else ns.Print(L("战斗中不能挪，脱战后再试", "Can't move it in combat")) end
    elseif rest == "设" or rest == "set" then
        local n = unitName("target")
        local inGrp = false
        for _, u in ipairs(SS.Units()) do if not isMe(u) and unitName(u) == n then inGrp = true end end
        if n and inGrp then db.pin = n; ns.Print(string.format(L("默认绑石头的目标：%s（脱战后按钮更新）", "Default soulstone target: %s (button updates out of combat)"), n))
        else db.pin = nil; ns.Print(L("已清掉指定目标，默认绑队里的治疗（要指定：先选中队友再 /gi 灵魂石 设）", "Cleared - defaults to your healer (target a party member, then /gi ss set)")) end
        pcall(SS.Refresh)
    elseif rest == "声音" or rest == "sound" then
        if db.sound == false then db.sound = nil else db.sound = false end
        ns.Print(SS.SoundOn() and L("灵魂石提醒提示音：开", "Soulstone alert sound: on") or L("灵魂石提醒提示音：关", "Soulstone alert sound: off"))
    elseif rest == "密语" or rest == "tell" then
        db.tell = (db.tell ~= true) or nil
        ns.Print(SS.TellOn() and L("绑完石头出「密语告诉他」小按钮：开（点了才发，不点不发）", "\"Whisper them\" button after a soulstone: on (sends only when you click it)")
            or L("「密语告诉他」小按钮：关", "\"Whisper them\" button: off"))
    elseif rest == "探针" or rest == "probe" then
        for _, l in ipairs(SS.Probe()) do ns.Print(l) end
    else
        SS.snoozeUntil, SS.graceUntil = 0, 0
        local _, why = SS.Refresh()
        local st = SS.st
        if st and why ~= "notinst" and why ~= "class" and why ~= "off" then ns.Print(SS.LineText(st) .. "  ·  " .. SS.SubText(st)) end
        ns.Print(SS.WhyText(why) .. L("　|cff9a9a9a/gi 灵魂石 开 | 关 | 重置 | 设 | 声音 | 密语 | 探针|r", "   |cff9a9a9a/gi ss on | off | reset | set | sound | tell | probe|r"))
    end
end
ns.ExtraSlash.ss = ns.ExtraSlash["灵魂石"]

-- 「窗口与提醒」：右键关掉的灵魂石提醒从这里找回（⛔ 关掉后 _Class 不再为它加载 → 主插件 ClassStub.lua 有同 key 占位）
if ns.RegisterWindow then
    ns.RegisterWindow({ key = "soulstone", order = 58, title = function() return L("灵魂石提醒（术士）", "Soulstone reminder (Warlock)") end,
        avail = function() return SS.IsWarlock() end,
        state = function() return SS.On() and L("进本自动出", "Shows in dungeons") or L("已关闭", "Closed") end,
        actions = function()
            local on = SS.On()
            return {
                { text = on and L("关闭", "Turn off") or L("打开", "Turn on"), fn = function() if on then SS.Never() else SS.SetOn(true) end end },
                { text = L("重置位置", "Reset position"), fn = function() SS.ResetPos() end },
            }
        end })
end
