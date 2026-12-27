-- 射击猎「独来独往（孤狼）」进团本解散宠物提醒（2026-12-26）
-- 《无限》射击系第 3 行第 4 格「独来独往（Lone Wolf）」：没有激活的宠物时，所有攻击造成的伤害提高 20%。
-- 进团本前带宝宝清野 / 跑路很常见，进了团本忘了解散就白丢 20% 全伤。
--   · 点了「独来独往（孤狼）」天赋才启用（没点 = 完全静默）
--   · 仅在团本内（IsInInstance 返回 raid）且当前带着存活宠物时出浮标（解散野兽图标 +「点此解散宠物」，闪）
--   · 脱战左键点浮标 = 施放「解散野兽」（法术 ID 2641）；按住拖动挪位置（位置记住）；右键关掉提醒
--   · 进团本带着宠物 / 团本里带着宠物进战斗 → 屏幕上方提示一句 + 响一声（进战斗 60 秒内不重复）
--   · 宠物解散后立刻收起；只有猎人加载（GearInsight_Forever_ClassHunter）；文件头再挡一次。
-- 浮标 / 安全按钮的做法同 TrueshotRemind.lua / TrackRemind.lua：浮标是普通框，施法靠盖在上面的安全按钮，
-- 只在脱战时动它，进战斗由状态驱动 [combat] 1; 0 自己藏；RegisterForClicks("AnyUp", "AnyDown") + useOnKeyDown = false。
-- ⛔ 不注册战斗记录事件；不建每帧脚本；每个 API 都 pcall / 判空；不给暴雪全局赋值；不自动发言。
local _, ns = ...; ns = _G.GearInsightForever or ns
if not ns or select(2, UnitClass("player")) ~= "HUNTER" then return end

local W = { DISMISS_ID = 2641, GAP = 60 }
ns.LoneWolfRemind = W
W.TALENT = { ["独来独往"] = true, ["獨來獨往"] = true, ["Lone Wolf"] = true }
W.ICON = "Interface\\Icons\\Spell_Nature_SpiritWolf"
W.KEYS = "孤狼 独来独往 解散宠物 解散野兽 宠物 团本 射击 提醒 lonewolf lone wolf dismiss pet 猎人 hunter"
local function L(zh, en) return ns.L and ns.L(zh, en) or zh end
local function clean(v) if v == nil or (ns.Secret and ns.Secret(v)) then return nil end return v end
local function now() return (GetTime and GetTime()) or 0 end
local function call(f, ...)
    if not f then return nil end
    local ok, a, b = pcall(f, ...)
    if ok then return clean(a), clean(b) end
    return nil
end
local function yes(f, ...) return call(f, ...) and true or false end
local function inCombat() return yes(InCombatLockdown) end
local function dismissName()
    return call(C_Spell and C_Spell.GetSpellName, W.DISMISS_ID) or call(GetSpellInfo, W.DISMISS_ID) or L("解散野兽", "Dismiss Pet")
end
local function dismissIcon()
    return call(GetSpellTexture, W.DISMISS_ID) or call(C_Spell and C_Spell.GetSpellTexture, W.DISMISS_ID) or W.ICON
end

-- ---------- 设置（存档 ns.db.lwRemind）----------
function W.DB()
    if type(ns.db) ~= "table" then return {} end
    if type(ns.db.lwRemind) ~= "table" then ns.db.lwRemind = {} end
    return ns.db.lwRemind
end
function W.On() return ns.db ~= nil and W.DB().on ~= false end
function W.Sound() return W.DB().snd ~= false end
function W.Msg() return W.DB().msg ~= false end

-- ---------- 点没点「独来独往（孤狼）」----------
-- 天赋格读点数（射击系第 3 行第 4 格）；团本 / 重载首帧 C_Traits 可能返回空表 → 返回 nil 沿用上次确认结果
function W.ReadTalent()
    if ns.TraitCells and ns.TalentTrees then
        local ok1, cells = pcall(ns.TraitCells)
        local ok2, trees = pcall(ns.TalentTrees, "Hunter")
        if ok1 and ok2 and type(cells) == "table" and type(trees) == "table" then
            local hasAny = false
            for ti = 1, 3 do if type(cells[ti]) == "table" and next(cells[ti]) ~= nil then hasAny = true; break end end
            if hasAny then
                for ti, tr in ipairs(trees) do
                    for _, c in ipairs(type(tr) == "table" and tr.t or {}) do
                        if W.TALENT[c.c or ""] or W.TALENT[c.n or ""] then
                            local cell = (cells[ti] or {})[tostring(c.r) .. ":" .. tostring(c.col)]
                            local r = type(cell) == "table" and tonumber(clean(cell.rank)) or nil
                            if r and r > 0 then return true end
                            if r then return false end
                        end
                    end
                end
            end
        end
    end
    -- 兜底：部分客户端 / 离线测试按法术名查被动技能
    for n in pairs(W.TALENT) do
        local got = call(GetSpellInfo, n)
        if type(got) == "string" then return true end
    end
    return nil
end
function W.Known(force)
    if not force and W.kn ~= nil and now() - (W.knAt or 0) < 30 then return W.kn end
    local v = W.ReadTalent()
    if v ~= nil then
        W.kn, W.knSure, W.knAt = v, v, now()
        if ns.db then W.DB().kn = v end
        return v
    end
    if W.knSure == nil and ns.db and type(W.DB().kn) == "boolean" then W.knSure = W.DB().kn end
    W.kn = W.knSure or false
    W.knAt = now() - 25   -- 读不到只缓存 5 秒，尽快复查
    return W.kn
end

-- ---------- 在不在团本 / 宠物在不在 ----------
function W.InRaid()
    local inInst, kind = call(IsInInstance)
    return (inInst and kind == "raid") and true or false
end
function W.HasPet()
    if not yes(UnitExists, "pet") then return false end
    if yes(UnitIsDead, "pet") then return false end
    return true
end
function W.Quiet()
    return yes(UnitIsDeadOrGhost, "player") or yes(UnitInVehicle, "player")
end
-- → "off"（不提醒）/ "dismiss"（团本内点了孤狼还带着活宠物）
function W.State()
    if not W.On() or W.Quiet() or not W.InRaid() or not W.Known() then return "off" end
    if W.HasPet() then return "dismiss" end
    return "off"
end

-- ---------- 浮标 ----------
local ui = {}
local win, sec
W.ui = ui
local function savePos()
    if not win then return end
    local p, _, _, x, y = win:GetPoint()
    W.DB().pos = { p or "CENTER", x or 0, y or 0 }
end
local function place(f)
    local pos = W.DB().pos
    f:ClearAllPoints()
    if type(pos) == "table" and pos[1] then f:SetPoint(pos[1], UIParent, pos[1], tonumber(pos[2]) or 0, tonumber(pos[3]) or 0)
    else f:SetPoint("CENTER", UIParent, "CENTER", 60, -210) end   -- 守护 -210、强击 -120、追踪 -30，往右顺排不叠
end
local function tip(self)
    if not (GameTooltip and GameTooltip.SetOwner) then return end
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:AddLine("|cff33ff99GI|r " .. L("孤狼解散宠物提醒", "Lone Wolf dismiss pet reminder"))
    GameTooltip:AddLine(L("你点了「独来独往（孤狼）」，团本内带着宠物无法享受 +20% 伤害加成", "You have Lone Wolf: having an active pet disables the +20% damage bonus"), 1, 0.82, 0, true)
    GameTooltip:AddLine(inCombat() and L("战斗中点浮标不施法，请手动施放「解散野兽」", "In combat the icon can't cast - use Dismiss Pet manually")
        or L("左键：施放「解散野兽」（5 秒读条）", "Left-click: cast Dismiss Pet (5s cast)"), 1, 1, 1)
    GameTooltip:AddLine(L("按住拖动：挪位置    右键：关掉提醒", "Drag: move    Right-click: turn off"), 0.6, 0.6, 0.6)
    GameTooltip:Show()
end
local function untip() if GameTooltip then GameTooltip:Hide() end end
local function dragOn() if win then win:StartMoving() end end
local function dragOff()
    if not win then return end
    win:StopMovingOrSizing()
    savePos()
    W.Sync()
end
local function click(_, mb, down)
    if mb ~= "RightButton" or down then return end
    untip()
    W.SetOn(false)
    ns.Print(L("孤狼解散宠物提醒已关。找回：设置里搜「孤狼」，或 /gi 孤狼 on", "Lone Wolf pet reminder turned off. Bring it back: search \"lone wolf\" in Settings, or /gi lonewolf on"))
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
    local f = CreateFrame("Button", "GearInsightForeverLoneWolfOrb", UIParent)
    f:SetSize(40, 40); f:SetFrameStrata("MEDIUM"); f:SetClampedToScreen(true); f:SetMovable(true)
    place(f)
    if f.RegisterForClicks then f:RegisterForClicks("LeftButtonUp", "RightButtonUp") end
    ui.tag = f:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    ui.tag:SetPoint("BOTTOM", f, "TOP", 0, 0)
    ui.tag:SetText("|cff33ff99GI|r " .. L("孤狼", "Lone Wolf"))
    ui.disc = f:CreateTexture(nil, "BACKGROUND", nil, 1)
    ui.disc:SetSize(36, 36); ui.disc:SetPoint("CENTER", f, "CENTER", 0, 0); ui.disc:SetColorTexture(0.06, 0.05, 0.04, 0.95)
    circle(f, ui.disc)
    ui.ic = f:CreateTexture(nil, "ARTWORK")
    ui.ic:SetSize(30, 30); ui.ic:SetPoint("CENTER", ui.disc, "CENTER", 0, 0); ui.ic:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    ui.ic:SetTexture(dismissIcon())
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
local function buildSec()
    local ok, b = pcall(CreateFrame, "Button", "GearInsightForeverLoneWolfCast", UIParent, "SecureActionButtonTemplate")
    if not ok or not b or not b.SetAttribute then return nil end
    b:SetSize(40, 40); b:SetFrameStrata("MEDIUM")
    if b.SetFrameLevel and win.GetFrameLevel then b:SetFrameLevel((tonumber(win:GetFrameLevel()) or 1) + 5) end
    if b.RegisterForClicks then b:RegisterForClicks("AnyUp", "AnyDown") end
    b:SetAttribute("useOnKeyDown", false)
    b:SetAttribute("type1", "spell")
    b:SetAttribute("shift-type1", "gimove")
    if RegisterStateDriver then
        b:SetAttribute("_onstate-gilw", [[ if newstate == "1" then self:Hide() end ]])
        RegisterStateDriver(b, "gilw", "[combat] 1; 0")
    end
    wire(b)
    b:SetScript("PostClick", click)
    b:Hide()
    return b
end
function W.Sync()
    if inCombat() then W.dirty = true; return false end
    W.dirty = nil
    local want = (win ~= nil and win:IsShown()) and dismissName() or false
    if not sec then
        if not want then W.secOn = false; return true end
        sec = buildSec()
        W.sec = sec
        if not sec then W.secOn = false; return true end
    end
    if want then
        local p, _, _, x, y = win:GetPoint()
        sec:ClearAllPoints()
        sec:SetPoint(p or "CENTER", UIParent, p or "CENTER", x or 0, y or 0)
        if W.secSpell ~= want then sec:SetAttribute("spell1", want); W.secSpell = want end
        sec:Show()
    else
        sec:Hide()
    end
    W.secOn = want and true or false
    return true
end
function W.Draw(st)
    local show = st == "dismiss"
    if not win then
        if not show then return end
        win = buildWin()
        ui.win = win
    end
    if show then
        ui.txt:SetText("|cffff4433" .. (inCombat() and L("请解散宠物", "Dismiss pet!") or L("点此解散宠物", "Dismiss pet")) .. "|r")
        if ui.blink then pcall(ui.blink.Play, ui.blink) end
    elseif ui.blink then
        pcall(ui.blink.Stop, ui.blink); win:SetAlpha(1)
    end
    if win:IsShown() ~= show then win:SetShown(show) end
    W.shown = show
    if (W.secOn or false) ~= show or W.dirty then W.Sync() end
end
function W.Warn(fromCombat)
    if W.st ~= "dismiss" then return false end
    local t = now()
    if fromCombat then
        if W.combatWarned and t - W.combatWarned < W.GAP then return false end
        W.combatWarned = t
    else
        if W.raidWarned then return false end
        W.raidWarned = true
    end
    if W.Msg() and UIErrorsFrame and UIErrorsFrame.AddMessage then
        pcall(UIErrorsFrame.AddMessage, UIErrorsFrame,
            L("孤狼天赋生效需无宠物：团本内请解散宠物（+20% 伤害）！", "Lone Wolf active: dismiss your pet in raid (+20% damage)!"), 1, 0.25, 0.1)
    end
    if W.Sound() and PlaySound then pcall(PlaySound, 8959) end
    return true
end
function W.Check(why)
    local prev = W.st
    local st = W.State()
    W.st = st
    if st ~= "dismiss" then W.raidWarned = nil end
    W.Draw(st)
    if st == "dismiss" and prev ~= "dismiss" and not inCombat() then W.Warn(false) end
    return st
end
function W.SetOn(v) W.DB().on = v and true or false; W.Check("set") end
function W.ResetPos()
    W.DB().pos = nil
    if win then place(win); W.Sync() end
end

local ev = CreateFrame("Frame")
W.ev = ev
if ev.RegisterUnitEvent then pcall(ev.RegisterUnitEvent, ev, "UNIT_PET", "player") else pcall(ev.RegisterEvent, ev, "UNIT_PET") end
for _, e in ipairs({ "PLAYER_ENTERING_WORLD", "ZONE_CHANGED_NEW_AREA", "PLAYER_REGEN_DISABLED", "PLAYER_REGEN_ENABLED",
    "PLAYER_DEAD", "PLAYER_ALIVE", "PLAYER_UNGHOST", "SPELLS_CHANGED", "TRAIT_CONFIG_UPDATED", "ACTIVE_TALENT_GROUP_CHANGED", "PLAYER_TALENT_UPDATE" }) do
    local valid = not (C_EventUtils and C_EventUtils.IsEventValid) or C_EventUtils.IsEventValid(e)
    if valid then pcall(ev.RegisterEvent, ev, e) end
end
function W.OnEvent(e, unit)
    if e == "UNIT_PET" and unit ~= nil and unit ~= "player" then return end
    if e == "SPELLS_CHANGED" or e == "TRAIT_CONFIG_UPDATED" or e == "ACTIVE_TALENT_GROUP_CHANGED" or e == "PLAYER_TALENT_UPDATE" then
        W.kn = nil
    elseif e == "PLAYER_ENTERING_WORLD" then
        W.kn = nil
        W.raidWarned = nil
        if C_Timer and C_Timer.After then
            C_Timer.After(1.5, function() pcall(W.Check, "enter_delay") end)
        end
    end
    W.Check(e)
    if e == "PLAYER_REGEN_DISABLED" then
        if sec and not RegisterStateDriver then pcall(sec.Hide, sec) end
        W.Warn(true)
    elseif e == "PLAYER_REGEN_ENABLED" then
        W.Sync()
    end
end
ev:SetScript("OnEvent", function(_, e, a1) pcall(W.OnEvent, e, a1) end)

-- ---------- /gi 孤狼 ----------
ns.ExtraSlash = ns.ExtraSlash or {}
local function slash(rest)
    rest = tostring(rest or ""):lower()
    if rest:find("off") or rest:find("关") then W.SetOn(false)
    elseif rest:find("on") or rest:find("开") then W.SetOn(true)
    elseif rest:find("reset") or rest:find("重置") then W.ResetPos() end
    local st = W.Check("slash")
    if rest:find("diag") or rest:find("诊断") then
        ns.Print("孤狼诊断 天赋=" .. tostring(W.Known(true)) .. " 团本=" .. tostring(W.InRaid()) .. " 宠物=" .. tostring(W.HasPet()) .. " 状态=" .. tostring(st))
    end
    local say = not W.On() and L("已关", "off")
        or not W.Known() and L("没点独来独往（孤狼）天赋，不提醒", "Lone Wolf talent not learned - silent")
        or not W.InRaid() and L("开着（仅进入团本后提醒）", "on (raid instances only)")
        or st == "dismiss" and L("团本内带着宠物，请解散宠物", "pet is out in raid - dismiss pet")
        or L("团本内无宠物，孤狼已生效", "no active pet in raid - Lone Wolf active")
    ns.Print(L("孤狼解散宠物提醒：", "Lone Wolf pet reminder: ") .. say .. L("  |cff9a9a9a/gi 孤狼 on|off|重置|r", "  |cff9a9a9a/gi lonewolf on|off|reset|r"))
end
ns.ExtraSlash.lonewolf = slash
ns.ExtraSlash["孤狼"] = slash

-- ---------- 开关（设置可搜「孤狼」；功能中心「职业」；窗口与提醒）----------
if ns.RegisterSettings then
    ns.RegisterSettings({ key = "lwremind", order = 58.29, data = "general", avail = function() return ns.LoneWolfRemind ~= nil end,
        title = function() return L("射击猎孤狼解散宠物提醒", "MM Hunter Lone Wolf pet reminder") end, short = function() return L("孤狼解散宠物", "Lone Wolf pet") end,
        items = {
            { type = "check", id = "lwremind.on", keys = W.KEYS,
              text = function() return L("点了「独来独往（孤狼）」天赋，进入团本后仍带着宠物时出浮标提醒，脱战点浮标直接解散宠物",
                  "With Lone Wolf learned, show a clickable Dismiss Pet icon if your pet is still out inside a raid") end,
              get = function() return W.On() end, set = function(v) W.SetOn(v) end },
            { type = "check", id = "lwremind.msg", keys = W.KEYS,
              text = function() return L("团本内仍带着宠物（进本 / 进战斗）：屏幕上方提示一句", "Pet out in raid (on entry / combat): show a screen alert") end,
              get = function() return W.Msg() end, set = function(v) W.DB().msg = v and true or false end },
            { type = "check", id = "lwremind.snd", keys = W.KEYS,
              text = function() return L("团本内仍带着宠物（进本 / 进战斗）：响一声", "Pet out in raid (on entry / combat): play a sound") end,
              get = function() return W.Sound() end, set = function(v) W.DB().snd = v and true or false end },
        } })
end
if ns.Feature then
    ns.Feature({ key = "lonewolfremind", cat = "class", zh = "射击猎孤狼解散宠物提醒", en = "Lone Wolf dismiss pet reminder", class = "Hunter", sw = "lwremind.on", def = true,
        files = { "LoneWolfRemind.lua" },
        dzh = "点了独来独往（孤狼）进入团本后仍带着宠物时出浮标，脱战点一下直接解散宠物", den = "Shows a Dismiss Pet icon in raids when Lone Wolf is learned and your pet is still out" })
end
if ns.RegisterWindow then
    ns.RegisterWindow({ key = "loneWolfOrb", order = 55.8, title = function() return L("孤狼解散宠物浮标（猎人）", "Lone Wolf pet icon (Hunter)") end,
        avail = function() return ns.LoneWolfRemind ~= nil end,
        state = function()
            if not W.On() then return L("已关闭", "Closed") end
            return W.Known() and L("开着（进团本带宠物时出来）", "On (shows in raids with pet out)") or L("开着（没点独来独往天赋，不出来）", "On (Lone Wolf not learned)")
        end,
        actions = function()
            local on = W.On()
            return {
                { text = on and L("关闭", "Hide") or L("打开", "Show"), fn = function() W.SetOn(not on) end },
                { text = L("重置位置", "Reset position"), fn = function() W.ResetPos() end },
            }
        end })
end

if IsLoggedIn and IsLoggedIn() then pcall(W.Check, "load") end
