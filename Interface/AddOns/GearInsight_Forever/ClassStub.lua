-- 职业子插件（GearInsight_Forever_Class）在主插件里的「占位」（11-13 重构第 4 期，docs/forever-ui-refactor-design.md 第 4.3 / 4.4 节）
-- 天赋模拟 / 天赋计划小窗 / 宏库 / 键位 / 手法钉板 / 决策 HUD / 冷却管理器键位 / 猎人宠物 / 弹药商 / 弹药提醒和它们的数据
--   （整份天赋树 DataClass.lua、宏库 MacroData.lua、默认加点、宠物数据……离线约 2.6 MB）登录不加载，第一次用到才 LoadAddOn。
--
-- ⛔ 这个子插件里有安全按钮 / 改键位动作条（天赋面板「去点」的 SecureActionButton、键位页 SetBinding……）→ 战斗中一律不加载：
--   战斗中点到入口 → 聊天框说一次「脱战后自动打开」，PLAYER_REGEN_ENABLED 后加载完再执行（ModStub.lua 的 noCombat）。
-- 登录时按存档条件加载（登录后 2 秒、脱战时）：玩家开着、登录就该出现 / 生效的功能 ——
--   天赋计划小窗开着 · 手法钉板开着 · 决策 HUD 开着 · 贡献施法频率开着 · 冷却管理器键位开着且客户端真有冷却管理器 · 猎人且弹药提醒开着
-- 内核里只留：天赋树骨架（TalentIndexData.lua）+ 配点码读法（TraitTalents.lua：ns.CurrentTalentCode / ParseTalentCode / MyMainTree）、
--   天赋面板上「GI 热门配点 / 发到手机」两个按钮（Card.lua）、小下拉菜单 ns.PopMenu（下面，公会子插件也用）。
local _, ns = ...

local M = ns.LazyModule({ key = "class", addon = "GearInsight_Forever_Class", zh = "职业", en = "Class", noCombat = true,
    what = "天赋 / 键位 / 手法 / 宏库 / 宠物页", whatEn = "the Talents / Keys / Rotation / Macros / Pets pages" })
ns._ClassMod = M   -- 测试用

local classKey = ns._ClassKey   -- TraitTalents.lua

-- 斜杠主命令（Core.lua 的 /gi keys … / probe keys）：处理函数在 _Class 里 → 先加载（战斗中排到脱战后再执行这条命令）
--   → true = 可以接着执行（已加载 / 没有子插件文件夹 = 合并包或没装）
function ns.ClassPrep(after)
    if ns._modReady.class or not M.installed then return true end
    return M:Load(after)
end
function ns.ClassLoad() return M:Load(nil, true) end

-- ---------- 占位页（⛔ 页名 / 顺序 / 图标要和各文件里真页的 ns.RegisterPage 一模一样）----------
M:Page({ key = "talent", order = 1, title = ns.L("天赋", "Talents"), file = "PageTalent.lua" })
-- 11-15 职业 → 攻略（PageClassGuide.lua，HOLD）：文章列表 + 阅读页
M:Page({ key = "cguide", order = 1.02, title = ns.L("攻略", "Guides"), tabTitle = ns.L("攻略", "Guides"),
    icon = "Interface\\Icons\\INV_Scroll_03", file = "PageClassGuide.lua" })
M:Page({ key = "ammo", order = 1.45, class = "Hunter", title = ns.L("弹药商", "Ammo vendors"), tabTitle = ns.L("弹药商", "Ammo"), file = "PageAmmo.lua" })
-- 11-14 圣骑士一键祝福（PallyBless.lua，HOLD）：⛔ visible 和真页同一个判断（设置里关掉「页」= 不出页签）
M:Page({ key = "pally", order = 1.46, class = "Paladin", title = ns.L("一键祝福", "Blessings"), file = "PallyBless.lua",
    visible = function() return not (ns.db and type(ns.db.pally) == "table" and ns.db.pally.page == false) end })
-- 11-16 GI-280 法师阈限传送：11-20 搬进法师专属子插件 GearInsight_Forever_ClassMage（用户「职业专属的只有这个职业才加载」）：
--   只有法师角色才放占位页 / 命令（打开才 LoadAddOn）；非法师什么都不放、子插件一个文件都不加载。子插件文件夹不在（HOLD 没进包）= 什么都不放、也不报「安装不完整」
do
    local _, tok = UnitClass("player")
    local gi = (C_AddOns and C_AddOns.GetAddOnInfo) or GetAddOnInfo
    local ok, n, _, _, _, why = pcall(gi or error, "GearInsight_Forever_ClassMage")
    if tok == "MAGE" and ok and n and why ~= "MISSING" then
        local CM = ns.LazyModule({ key = "cmage", addon = "GearInsight_Forever_ClassMage", zh = "法师专属", en = "Mage", noCombat = true,
            what = "阈限传送页", whatEn = "the Liminal teleport page" })
        CM:Page({ key = "liminal", order = 1.48, class = "Mage", title = ns.L("阈限传送", "Liminal teleport"), tabTitle = ns.L("阈限传送", "Liminal") })
        CM:Slash({ "liminal", "阈限" })
    end
    -- 11-20 猎人宠物众包（驯服结果 / 野兽施法 / 训练野兽）：猎人专属子插件 GearInsight_Forever_ClassHunter，
    --   只有猎人角色、文件夹在才在登录时加载（没有安全按钮，战斗中加载也没事）；非猎人一个文件都不加载
    --   11-21 里面多了野兽鼠标提示（BeastTip.lua，开关在它自己的功能项）→ 众包观测关着也加载，驯服 / 施法众包文件自己按「众包观测」开关挡
    -- 11-25 盗贼毒药提醒（群友「把贼的毒药单独做」）：盗贼专属子插件 GearInsight_Forever_ClassRogue 同理（只有盗贼、文件夹在才登录加载）
    -- 11-25 术士灵魂石追踪（用户「做个UI来展示灵魂石绑定到谁身上」）：术士专属子插件 GearInsight_Forever_ClassWarlock 同理
    local own = (tok == "HUNTER" and "GearInsight_Forever_ClassHunter") or (tok == "ROGUE" and "GearInsight_Forever_ClassRogue")
        or (tok == "WARLOCK" and "GearInsight_Forever_ClassWarlock")
    local ok2, n2, _, _, _, why2 = pcall(gi or error, own)
    if own and ok2 and n2 and why2 ~= "MISSING" then
        local ev = CreateFrame("Frame")
        ev:RegisterEvent("PLAYER_LOGIN")
        ev:SetScript("OnEvent", function(self)
            self:UnregisterAllEvents()
            pcall((C_AddOns and C_AddOns.LoadAddOn) or LoadAddOn, own)
        end)
    end
end
M:Page({ key = "macro", order = 1.5, title = ns.L("宏库", "Macros"), file = "PageMacro.lua" })
M:Page({ key = "keys", order = 1.6, title = ns.L("键位", "Keys"), tabTitle = ns.L("键位", "Keys"),
    icon = "Interface\\Icons\\INV_Misc_Key_03", file = "PageKeys.lua" })
M:Page({ key = "rot", order = 1.65, title = ns.L("手法", "Rotation"), tabTitle = ns.L("手法", "Rotation"),
    icon = "Interface\\Icons\\Ability_Warrior_BattleShout", file = "PageRot.lua" })
M:Page({ key = "pet", order = 3.6, class = "Hunter", title = ns.L("猎人宠物", "Hunter pets"), tabTitle = ns.L("猎人宠物", "Pets"),
    icon = "Interface\\Icons\\Ability_Hunter_BeastTaming", hold = true, file = "PagePet.lua" })

-- ---------- 斜杠命令（⛔ 名单要和各文件实际登记的 ns.ExtraSlash 键一致，gi_forever_split_p4_test.py 核对）----------
M:Slash({ "kb" }, "PageKeys.lua")
M:Slash({ "rot", "手法" }, "PageRot.lua")
M:Slash({ "talentprobe" }, "Talents.lua")
if M:Has("AmmoRemind.lua") then M:Slash({ "ammo", "弹药" }, "AmmoRemind.lua") else M:Slash({ "ammo", "弹药" }, "PageAmmo.lua") end
M:Slash({ "pb", "祝福" }, "PallyBless.lua")
M:Slash({ "aura", "光环" }, "AuraRemind.lua")
M:Slash({ "autobuff", "上buff" }, "AutoBuff.lua")   -- 11-18 GI-303 一键给路人上BUFF（HOLD）
M:Slash({ "ss", "灵魂石" }, "Soulstone.lua")         -- 11-18 术士进本绑石头提醒（HOLD）

-- ---------- 主插件 / 别的子插件会调到的函数 ----------
-- 打开窗口 / 改配点这类动作：战斗中排到脱战后（defer）
M:Shell("ImportTalentDialog", { file = "Talents.lua", defer = true })   -- /gi t、窗口与提醒「导入配点码」
M:Shell("ShowTalentPlan", { file = "Talents.lua", defer = true })       -- /gi talent plan、小地图菜单「打开天赋计划小窗」
M:Shell("ApplyTalentCode", { file = "Talents.lua", defer = true })      -- 天赋面板「GI 热门配点」的「套用」（Card.lua）、攻略页
M:Shell("LoadSimCode", { file = "PageTalent.lua", defer = true })       -- 攻略页「在模拟器里打开」
M:Shell("ImportMacro", { file = "PageMacro.lua", defer = true })        -- 升级规划「拿宏」
-- 升级规划（_Plan 的 PagePlan.lua）画天赋 / 宏行用的查询：战斗中拿不到就当「没有」（那一行这次不画）
for _, n in ipairs({ "ActivePlan", "PlanSpentStep", "PlanTalentSteps", "TalentGoFallback", "TalentOpenerHover" }) do M:Shell(n, { file = "Talents.lua" }) end
for _, n in ipairs({ "MacroBody", "MacroState", "MacrosOnBars", "SpellIcon" }) do M:Shell(n, { file = "PageMacro.lua" }) end
-- 数据表：升级规划读宏库（(ns.Macros or {})[职业]）、专业页读野兽所在地区（ns.PetTameData.zones）
M:Table("Macros", "MacroData.lua")
M:Table("PetTameData", "PetTameData.lua")
-- 整份天赋树 / 键位技能表：漏改的 ns.Data.talents / ns.Data.keys 读取一读就加载（内核正常读法走 ns.TalentTrees 骨架）
M:DataKeys({ "talents", "keys" })

-- 天赋计划小窗在不在（小地图菜单 / 窗口与提醒要问）：没加载 = 小窗没建（开着的话登录时就条件加载了）
if M:Active("Talents.lua") and rawget(ns, "TalentPlanState") == nil then
    function ns.TalentPlanState()
        local p = ns.TalentPlanGet()   -- 12-04 按角色存（TraitTalents.lua）；开服前（旧树）导入的计划在那里作废
        if not p then return "none" end
        if p.cls ~= classKey() then return "other" end
        return "hidden"
    end
end

-- ---------- 「窗口与提醒」占位（真模块用同一个 key 登记会顶替；标题 / 顺序和真的一样）----------
local function after(fn) return function() if M:Load(fn) then fn() end end end
M:Window({ key = "keysBoard", order = 50, title = function() return ns.L("手法钉板", "Rotation board") end,
    state = function() return ns.L("已关闭", "Closed") end,
    actions = function()
        return {
            { text = ns.L("打开", "Show"), fn = after(function() if ns.KeysRot then ns.KeysRot.Toggle(true) end end) },
            { text = ns.L("重置位置", "Reset position"), fn = function() if ns.db then ns.db.keysBoardPos = nil end end },
        }
    end }, "KeysRot.lua")
M:Window({ key = "keysHud", order = 51, title = function() return ns.L("决策 HUD（钉板下方）", "Decision HUD (below the board)") end,
    state = function() return ns.L("已关闭", "Closed") end,
    actions = function()
        return { { text = ns.L("打开", "Show"), fn = after(function() if ns.KeysHud then ns.KeysHud.Toggle(true) end end) } }
    end }, "KeysHud.lua")
M:Window({ key = "talentPlan", order = 40, title = function() return ns.L("天赋计划小窗", "Talent plan") end,
    state = function()
        local st = ns.TalentPlanState()
        if st == "shown" then return ns.L("显示中", "Shown") end
        if st == "hidden" then return ns.L("已关闭（计划还在）", "Closed (plan kept)") end
        return ns.L("还没有导入配点计划", "No plan imported")
    end,
    actions = function()
        local st = ns.TalentPlanState()
        if st == "none" or st == "other" then
            return { { text = ns.L("导入配点码", "Import build"), fn = function() ns.ImportTalentDialog() end } }
        end
        return {
            { text = st == "shown" and ns.L("关闭", "Hide") or ns.L("打开", "Show"), fn = function() ns.ShowTalentPlan(st ~= "shown") end },
            { text = ns.L("重置位置", "Reset position"), fn = after(function() if ns.ResetTalentPlanPos then ns.ResetTalentPlanPos() end end) },
        }
    end }, "Talents.lua")
-- 11-17 用户「这些弹出的功能都确保能永久关闭」：按需加载的子插件里会自己弹出来的东西，关掉后这个子插件登录时可能就不加载了，
--   真模块的「窗口与提醒」条目也就没了 → 这里放同 key 的占位：读存档显示状态，点「打开」写回存档再加载子插件（真模块加载后用同一个 key 顶替）
local function subDB(t)
    if not ns.db then return nil end
    if type(ns.db[t]) ~= "table" then ns.db[t] = {} end
    return ns.db[t]
end
local function classWin(key, order, zh, en, cls, tbl, fld, file, also, refresh)
    M:Window({ key = key, order = order, title = function() return ns.L(zh, en) end,
        avail = function() return ns.MyClass ~= nil and ns.MyClass() == cls end,
        state = function()
            local t = ns.db and ns.db[tbl]
            return (type(t) == "table" and (t[fld] == false or (also and t[also] == false))) and ns.L("已关闭", "Closed") or ns.L("开着", "On")
        end,
        actions = function()
            return { { text = ns.L("打开", "Turn on"), fn = function()
                local t = subDB(tbl)
                if not t then return end
                t[fld] = true
                if also then t[also] = true end
                after(function() pcall(refresh) end)()
            end } }
        end }, file)
end
classWin("auraRemind", 56, "光环没开提醒（圣骑士）", "Aura reminder (Paladin)", "Paladin", "auraRemind", "on", "AuraRemind.lua", nil,
    function() if ns.AuraRemind and ns.AuraRemind.SetOn then ns.AuraRemind.SetOn(true) end end)
classWin("pallyFloat", 57, "一键祝福悬浮框（圣骑士）", "Blessing floater (Paladin)", "Paladin", "pally", "float", "PallyBless.lua", nil,
    function() if ns.PallyBless and ns.PallyBless.SetFloat then ns.PallyBless.SetFloat(true) end end)
-- 11-18 GI-303 一键给路人上BUFF（AutoBuff.lua，HOLD）：新功能默认关（on == true 才开），和上面「默认开、关了存 false」的不一样 → 单独写
--   ⛔ 职业 / 存档键 / 标题 / 顺序和 AutoBuff.lua 里的 ns.RegisterWindow 一致（真模块加载后用同一个 key 顶替）
ns.AUTOBUFF_CLS = { Mage = true, Priest = true, Druid = true }
M:Window({ key = "autoBuff", order = 57.5, title = function() return ns.L("一键上BUFF悬浮框（法师 / 牧师 / 德鲁伊）", "One-key buff button (Mage / Priest / Druid)") end,
    avail = function() return ns.MyClass ~= nil and ns.AUTOBUFF_CLS[ns.MyClass()] == true end,
    state = function() local t = ns.db and ns.db.autoBuff; return (type(t) == "table" and t.on == true) and ns.L("开着", "On") or ns.L("已关闭", "Closed") end,
    actions = function()
        return { { text = ns.L("打开", "Turn on"), fn = function()
            local t = subDB("autoBuff")
            if not t then return end
            t.on = true
            after(function() if ns.AutoBuff and ns.AutoBuff.SetOn then pcall(ns.AutoBuff.SetOn, true) end end)()
        end } }
    end }, "AutoBuff.lua")
-- 11-18 术士灵魂石提醒（Soulstone.lua，HOLD）：默认开、关了存 soulstone.on = false
classWin("soulstone", 58, "灵魂石提醒（术士）", "Soulstone reminder (Warlock)", "Warlock", "soulstone", "on", "Soulstone.lua", nil,
    function() if ns.Soulstone and ns.Soulstone.SetOn then ns.Soulstone.SetOn(true) end end)
local function ammoUpd() if ns.AmmoRemind and ns.AmmoRemind.Update then ns.AmmoRemind.Update() end end
classWin("ammoOrb", 55, "弹药浮标（猎人）", "Ammo icon (Hunter)", "Hunter", "ammoRemind", "orb", "AmmoRemind.lua", "on", ammoUpd)
classWin("ammoNav", 55.1, "弹药商导航按钮（猎人）", "Ammo vendor button (Hunter)", "Hunter", "ammoRemind", "nav", "AmmoRemind.lua", "on", ammoUpd)
classWin("ammoCity", 55.2, "进主城补箭提醒（屏幕中间）", "City ammo reminder (screen center)", "Hunter", "ammoRemind", "city", "AmmoRemind.lua", "on", ammoUpd)

-- ---------- 登录时按存档条件加载 ----------
local VIEWERS = { "EssentialCooldownViewer", "UtilityCooldownViewer", "BuffIconCooldownViewer" }
-- → 要加载的原因（测试 / 诊断用），不用加载 = nil
function ns.ClassLoginWhy()
    local db = ns.db
    if not db or ns._modReady.class or not M.installed then return nil end
    local tp = ns.TalentPlanGet()   -- 12-04 按角色存；底条切回默认推荐（off）= 小窗不出
    if M:Has("Talents.lua") and tp and tp.cls == classKey() and not tp.hidden and not tp.off then return "talentPlan" end
    if M:Has("KeysRot.lua") and db.keysBoard then return "keysBoard" end
    if M:Has("KeysHud.lua") and db.keysHud then return "keysHud" end
    if M:Has("KeysCast.lua") and db.castCollect == true then return "castCollect" end
    if M:Has("KeysCdm.lua") and not (db.ui and db.ui.cdmKeys == false) then
        for _, n in ipairs(VIEWERS) do if _G[n] then return "cdmKeys" end end
    end
    if M:Has("AmmoRemind.lua") and ns.MyClass and ns.MyClass() == "Hunter" and not (type(db.ammoRemind) == "table" and db.ammoRemind.on == false) then return "ammo" end
    -- 11-14 圣骑士一键祝福：在队伍里、悬浮按钮开着（默认开）才加载；单刷不加载（进队时 GROUP_ROSTER_UPDATE 再看）
    if M:Has("PallyBless.lua") and ns.MyClass and ns.MyClass() == "Paladin" and IsInGroup and IsInGroup()
        and not (type(db.pally) == "table" and db.pally.float == false) then return "pally" end
    -- 11-15 圣骑士光环没开提醒（AuraRemind.lua，HOLD）：提醒开着（默认开）、学会了光环（任一条的 1 级）才加载 —— 单刷也要提醒
    if M:Has("AuraRemind.lua") and ns.MyClass and ns.MyClass() == "Paladin"
        and not (type(db.auraRemind) == "table" and db.auraRemind.on == false) and ns.KnowsPallyAura() then return "aura" end
    -- 11-18 GI-303 一键给路人上BUFF（AutoBuff.lua，HOLD）：法师 / 牧师 / 德鲁伊、开关开着（默认关）才加载 —— 单刷也要（给路人上）
    if M:Has("AutoBuff.lua") and ns.MyClass and ns.AUTOBUFF_CLS[ns.MyClass()] and type(db.autoBuff) == "table" and db.autoBuff.on == true then return "autobuff" end
    -- 11-18 术士灵魂石提醒（Soulstone.lua，HOLD）：术士、提醒开着（默认开）、在副本（5 人本 / 团本）里的队伍中才加载
    if M:Has("Soulstone.lua") and ns.MyClass and ns.MyClass() == "Warlock" and not (type(db.soulstone) == "table" and db.soulstone.on == false)
        and IsInGroup and IsInInstance then
        local ok, g = pcall(IsInGroup)
        local ok2, inst, typ = pcall(IsInInstance)
        if ok and ok2 and not ns.Secret(g) and not ns.Secret(inst) and not ns.Secret(typ) and g and inst and (typ == "party" or typ == "raid") then return "soulstone" end
    end
    return nil
end
-- 学会了任一条圣骑士光环（1 级 id；⛔ 和 AuraRemind.lua 的 AR.LINES 一致：虔诚 / 惩罚 / 专注 / 暗影 / 冰霜 / 火焰抗性）
local AURA_R1 = { 465, 7294, 19746, 19876, 19888, 19891 }
function ns.KnowsPallyAura()
    for _, id in ipairs(AURA_R1) do
        for _, f in ipairs({ IsPlayerSpell or false, IsSpellKnown or false }) do
            if f then
                local ok, v = pcall(f, id)
                if ok and not (issecretvalue and issecretvalue(v)) and v then return true end
            end
        end
    end
    return false
end
local function loginCheck()
    if ns.ClassLoginWhy() then M:Load(function() end, true) end   -- 战斗中：脱战后再加载（不提示）
end
do
    local ev = CreateFrame("Frame")
    ev:RegisterEvent("PLAYER_LOGIN")
    ev:RegisterEvent("ADDON_LOADED")
    pcall(ev.RegisterEvent, ev, "LEARNED_SPELL_IN_TAB")
    if M:Active("PallyBless.lua") or M:Active("Soulstone.lua") then pcall(ev.RegisterEvent, ev, "GROUP_ROSTER_UPDATE") end   -- 圣骑士进队 → 条件加载（一键祝福悬浮按钮）
    if M:Active("Soulstone.lua") then pcall(ev.RegisterEvent, ev, "PLAYER_ENTERING_WORLD") end   -- 11-18 术士进本 → 条件加载（灵魂石提醒）
    local TF_NAMES = { "PlayerTalentFrame", "TalentFrame", "ClassTalentFrame", "PlayerSpellsFrame", "TalentUIFrame", "EUI_ClassicTalents" }
    -- 天赋面板第一次打开：加载 _Class（天赋计划「下一点」的绿框在 Talents.lua，加载后它自己挂钩子），这一次的绿框补画上
    local function hl() if ns.HighlightTalentStep and C_Timer and C_Timer.After then C_Timer.After(0.1, ns.HighlightTalentStep) end end
    local hooked = setmetatable({}, { __mode = "k" })   -- 记在自己的表里，不往暴雪框体上写字段
    local function hookShow()
        if not M:Active("Talents.lua") then return end
        for _, n in ipairs(TF_NAMES) do
            local f = _G[n]
            if type(f) == "table" and type(f.HookScript) == "function" and not hooked[f] then
                hooked[f] = true
                f:HookScript("OnShow", function() if not ns._modReady.class and M:Load(hl, true) then hl() end end)
            end
        end
    end
    ev:SetScript("OnEvent", function(_, e, name)
        if e == "PLAYER_LOGIN" then
            pcall(hookShow)
            if C_Timer and C_Timer.After then C_Timer.After(2, loginCheck) else loginCheck() end
        elseif e == "ADDON_LOADED" then
            if type(name) == "string" and (name:find("Talent", 1, true) or name:find("PlayerSpells", 1, true)) then pcall(hookShow) end   -- 12-04 同 Talents.lua：《无限》面板在 Blizzard_PlayerSpells
            if name == "Blizzard_CooldownViewer" and ns.db and not ns._modReady.class then loginCheck() end
        elseif e == "GROUP_ROSTER_UPDATE" then
            local w = ns.db and not ns._modReady.class and ns.ClassLoginWhy()
            if w == "pally" or w == "soulstone" then M:Load(function() end, true) end   -- 战斗中：脱战后再加载（不提示）
        elseif e == "PLAYER_ENTERING_WORLD" then
            if ns.db and not ns._modReady.class and ns.ClassLoginWhy() == "soulstone" then M:Load(function() end, true) end
        elseif e == "LEARNED_SPELL_IN_TAB" then
            -- 11-15 圣骑士刚学会第一条光环：加载光环提醒（战斗中：脱战后再加载，不提示）
            if ns.db and not ns._modReady.class and ns.ClassLoginWhy() == "aura" then M:Load(function() end, true); return end
            -- 升级学会新技能、键位页用过（keysMode）：「该上条的技能不在条上」提醒在键位页文件里 → 加载后照常提醒
            if ns._modReady.class or not (ns.db and ns.db.keysMode) or not M:Active("PageKeys.lua") then return end
            local function tell() if ns._KeysLearned then ns._KeysLearned() end end
            if M:Load(tell, true) then tell() end
        end
    end)
    ns._ClassLoginEvent = ev:GetScript("OnEvent")   -- 测试用
end

-- ---------- 小下拉菜单（键位模板 / 公会会员名；不依赖 MenuUtil / EasyMenu，《无限》客户端没验过它们）----------
-- 11-13 第 4 期从 KeysKb.lua 挪来（KB.Menu 现在转调这里），公会子插件点会员名也用，不用为了它加载 _Class
local menu
function ns.PopMenu(anchor, title, items)
    if not menu then
        menu = CreateFrame("Frame", nil, UIParent, BackdropTemplateMixin and "BackdropTemplate" or nil)
        menu:SetFrameStrata("FULLSCREEN_DIALOG"); menu:SetClampedToScreen(true); menu:EnableMouse(true)
        if menu.SetBackdrop then
            menu:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border", edgeSize = 12, insets = { left = 3, right = 3, top = 3, bottom = 3 } })
            menu:SetBackdropColor(0.05, 0.05, 0.07, 0.98)
        end
        menu.t = menu:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall"); menu.t:SetPoint("TOPLEFT", 10, -8)
        menu.rows = {}
        local cl = CreateFrame("Button", nil, menu, "UIPanelCloseButton"); cl:SetSize(20, 20); cl:SetPoint("TOPRIGHT", 0, 0)
        cl:SetScript("OnClick", function() menu:Hide() end)   -- 10-18 战斗中关不掉：原生红叉走 HideUIPanel，战斗中被拦 → 直接 Hide
    end
    menu.t:SetText(title or "")
    for _, r in ipairs(menu.rows) do r:Hide() end
    local function strW(fs)
        local fn = fs and (fs.GetUnboundedStringWidth or fs.GetStringWidth)
        local ok, v = fn and pcall(fn, fs)
        return (ok and type(v) == "number") and v or 0
    end
    local maxW = strW(menu.t) + 20
    for i, it in ipairs(items) do
        local r = menu.rows[i]
        if not r then
            r = CreateFrame("Button", nil, menu)
            r:SetSize(200, 18)
            r.t = r:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall"); r.t:SetPoint("LEFT", 6, 0); r.t:SetJustifyH("LEFT")
            if r.t.SetWordWrap then r.t:SetWordWrap(false) end
            local hl = r:CreateTexture(nil, "HIGHLIGHT"); hl:SetAllPoints(); hl:SetColorTexture(1, 0.82, 0, 0.12)
            menu.rows[i] = r
        end
        r:ClearAllPoints(); r:SetPoint("TOPLEFT", 6, -24 - (i - 1) * 18)
        r.t:SetText(it.text)
        local rw = strW(r.t)
        if rw > maxW then maxW = rw end
        r:SetScript("OnClick", function() menu:Hide(); pcall(it.fn) end)
        r:Show()
    end
    local w = math.max(214, math.min(360, math.ceil(maxW) + 28))
    for i = 1, #items do
        local r = menu.rows[i]
        r:SetWidth(w - 12)
        if r.t then r.t:SetWidth(w - 20) end
    end
    menu:SetSize(w, 32 + #items * 18)
    menu:ClearAllPoints(); menu:SetPoint("TOPLEFT", anchor, "BOTTOMLEFT", 0, -2)
    menu:Show()
    ns._PopMenu = menu   -- 测试用
    return menu
end
