-- HOLD：防骑提醒开虔诚光环（12-09 用户截图技能条上的虔诚光环 1032：「天赋是FQ的情况下，提醒开这个光环」），游戏内实测前不进发行包
--
-- ① 挂在已发的 AuraRemind.lua 上（同在 _Class，toc 紧跟其后）：只包 AR.Pick / AR.Check / AR.Refresh / AR.WhyText / AR.Build 这几个字段
--   （AuraRemind.lua 内部都是 AR.xxx() 这样按字段调的），AuraRemind.lua 本身一行没改 → 这个文件没加载（HOLD 不进包）时行为完全不变
-- ② 防骑 = 天赋点数最多的是第 2 系（圣骑士三系 神圣 / 防护 / 惩戒，Data.lua / DataClass.lua Paladin 顺序），≥ 10 点且比另两系都多
--   （读点数同 Keys.lua 的 K.MainTree：GetTalentTabInfo 不同客户端返回位置不同，取第一个像投点数的整数）；读到 secret = 不知道 = 不当防骑
-- ③ 防骑时：
--   · 没开光环 → 按钮默认「开 虔诚光环」（压过「上一次开过的光环」），小条写「防骑建议开虔诚光环」
--   · 开着别的光环（惩罚 / 专注 / 抗性）→ 也出小条「防骑建议开虔诚光环」+ 安全按钮切虔诚
--   · 队里另一个圣骑士的虔诚光环已经在我身上（buff 来源不是我；光环不叠加）→ 不提醒、按钮也不硬改成虔诚
--   · × 左键 = 10 分钟内不提醒（同原来）；提醒「切虔诚」时 × 右键 = 这次登录不再提醒切虔诚（⛔ 这时不是永久关整个光环提醒）
--   不是防骑：行为完全不变
-- ④ 开关 ns.db.auraRemind.prot（nil = 开，false = 关）：设置「职业 → 一键祝福」组「光环没开提醒」下面一项（内核不放设置项省内存，从这里追加）
-- ⑤ 战斗中沿用 AuraRemind.lua 的规矩：不改按钮属性、不显示 / 隐藏 / 挪动小条，只改字；脱战再处理。⛔ 不发任何聊天消息
local _, ns = ...; ns = _G.GearInsightForever or ns
local AR = ns.AuraRemind
if not AR or AR.Prot then return end
local P = {}
AR.Prot = P
local function L(cn, en) return ns.L(cn, en) end
local sec = AR.IsSecret
local function now() return GetTime and GetTime() or 0 end
local function combat() return InCombatLockdown and InCombatLockdown() and true or false end

P.TREE, P.MIN = 2, 10
P.mode = nil      -- 小条这次是因为什么出的："off" = 防骑没开光环，"swap" = 防骑开着别的光环；nil = 跟防骑无关
P.muted = false   -- 这次登录不再提醒切虔诚（不存档）

function P.On() return not (ns.db and type(ns.db.auraRemind) == "table" and ns.db.auraRemind.prot == false) end
-- ⛔ 别写成 (not v) and false or nil（恒为 nil）
function P.SetOn(v)
    if not ns.db then return end
    if v then AR.DB().prot = nil; P.muted = false else AR.DB().prot = false end
    AR.Refresh()
end

-- 每系投了几点（secret → nil）
local function treePts(i)
    local r = { pcall(GetTalentTabInfo, i) }
    if not r[1] then return 0 end
    for k = 2, 6 do
        local v = r[k]
        if sec(v) then return nil end
        if type(v) == "number" and v >= 0 and v <= 61 and v == math.floor(v) and v ~= i then return v end
    end
    return 0
end
function P.IsProt()
    if type(GetTalentTabInfo) ~= "function" then return false end
    local pts = {}
    for i = 1, 3 do
        pts[i] = treePts(i)
        if pts[i] == nil then return false end
    end
    local p = pts[P.TREE]
    if p < P.MIN then return false end
    for i = 1, 3 do
        if i ~= P.TREE and pts[i] >= p then return false end
    end
    return true
end

-- 我身上有没有「别的圣骑士」的虔诚光环（来源读不到 = 当成我的，不算；来源判不出是不是我 = 当成别人的，不提醒）
function P.OtherDevotion()
    for i = 1, 40 do
        local name, src, sid
        if C_UnitAuras and C_UnitAuras.GetAuraDataByIndex then
            local ok, a = pcall(C_UnitAuras.GetAuraDataByIndex, "player", i, "HELPFUL")
            if not ok or a == nil then break end
            if type(a) == "table" and not sec(a) then name, src, sid = a.name, a.sourceUnit, a.spellId end
        else
            local f = UnitAura or UnitBuff
            if not f then break end
            local ok, n, _, _, _, _, _, s, _, _, id = pcall(f, "player", i, UnitAura and "HELPFUL" or nil)
            if not ok then break end
            if not sec(n) and n == nil then break end
            name, src, sid = n, s, id
        end
        if sec(name) then name = nil end
        if sec(src) then src = nil end
        if sec(sid) then sid = nil end
        local line = (tonumber(sid) and AR.BY_ID[tonumber(sid)]) or (name and AR.BY_NAME[name])
        if line and line.key == "devotion" and src ~= nil and src ~= "player" then
            local ok, me = pcall(UnitIsUnit or error, src, "player")
            if not ok or sec(me) or not me then return true end
        end
    end
    return false
end

-- 防骑要用的虔诚光环 → line, 法术 id；不该管 → nil
function P.Want()
    if not (ns.db and P.On() and AR.IsPaladin() and P.IsProt()) then return nil end
    local line = AR.LINE.devotion
    local id = line and AR.BestRank(line)
    if not id or P.OtherDevotion() then return nil end
    return line, id
end

-- ---------- 包 AuraRemind 的字段 ----------
local pick0, check0, refresh0, why0, build0 = AR.Pick, AR.Check, AR.Refresh, AR.WhyText, AR.Build

function AR.Pick()
    local line, id = P.Want()
    if line then return line, id end
    return pick0()
end

function AR.Check()
    P.mode = nil
    local want, why, line, id = check0()
    if want then
        if line and line.key == "devotion" and P.Want() then P.mode = "off" end
        return want, why, line, id
    end
    if why ~= "on" or P.muted then return want, why end
    local _, key = AR.Status()
    if not key or key == "devotion" then return want, why end
    local dl, did = P.Want()
    if not dl then return want, why end
    local b = AR.Blocked()
    if b then return false, b end
    if now() < (AR.graceUntil or 0) then return false, "grace" end
    if now() < (AR.snoozeUntil or 0) then return false, "snooze" end
    P.mode = "swap"
    return true, "prot", dl, did
end

local function protText() return L("|cffff9933防骑建议开虔诚光环|r", "|cffff9933Prot: use Devotion Aura|r") end
function AR.Refresh()
    local want, why = refresh0()
    local f = AR.frame
    if want and P.mode and f and f:IsShown() then f.line:SetText(protText()) end
    return want, why
end

function AR.WhyText(why)
    if why == "prot" then
        return L("防骑开着别的光环：建议切虔诚光环（小条 × 右键 = 这次登录不再提醒切虔诚）", "Prot paladin with another aura on: switch to Devotion (right-click × = not again this session)")
    end
    return why0(why)
end

-- × 右键：提醒「切虔诚」时 = 这次登录不再提醒切虔诚；其余照旧（右键永久关）
function P.Mute()
    if combat() then ns.Print(L("战斗中收不起这个提醒条，脱战后再右键", "Can't hide it in combat - right-click again after")); return false end
    P.muted, P.mode = true, nil
    if AR.frame then AR.frame:Hide() end
    ns.Print(L("这次登录不再提醒切虔诚光环（长期关：设置 → 一键祝福「防骑时提醒开虔诚光环」）",
        "Won't ask to switch to Devotion again this session (turn off for good: Settings > Blessings)"))
    return true
end
function AR.Build()
    local f = build0()
    local x = f and f.close
    if x and not rawget(x, "_protHook") then
        rawset(x, "_protHook", true)
        local click0, enter0 = x:GetScript("OnClick"), x:GetScript("OnEnter")
        x:SetScript("OnClick", function(self, mb)
            if mb == "RightButton" and P.mode == "swap" then P.Mute(); return end
            if click0 then click0(self, mb) end
        end)
        x:SetScript("OnEnter", function(self)
            if P.mode ~= "swap" then if enter0 then enter0(self) end; return end
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:AddLine(L("防骑建议开虔诚光环", "Prot paladin: Devotion Aura"), 1, 0.82, 0)
            GameTooltip:AddLine(L("打火焰 / 冰霜 / 暗影抗性的 BOSS 要开抗性光环时，可以先关掉这次提醒", "Need a resistance aura for this boss? Dismiss it here"), 1, 1, 1, true)
            GameTooltip:AddLine(L("左键 10 分钟内先别提醒  ·  右键这次登录不再提醒切虔诚", "Left: not now (10 min)  ·  Right: not again this session"), 0.25, 0.9, 0.35, true)
            GameTooltip:Show()
        end)
    end
    return f
end

-- 天赋点变了 → 重看一次
local ev = CreateFrame("Frame")
P.ev = ev
for _, e in ipairs({ "CHARACTER_POINTS_CHANGED", "PLAYER_TALENT_UPDATE", "ACTIVE_TALENT_GROUP_CHANGED" }) do pcall(ev.RegisterEvent, ev, e) end
ev:SetScript("OnEvent", function() if AR.Dirty then AR.Dirty() end end)

-- ---------- 设置：「职业 → 一键祝福」组「光环没开提醒」下面追加一项（内核不放设置项省内存）----------
local g, all = ns.SettingsGroup and ns.SettingsGroup("pally"), ns._SettingsItems
if g and g.items and all and not all["pally.auraProt"] then
    local it = { type = "check", id = "pally.auraProt", group = g, indent = 18, keys = "虔诚 防骑 光环 FQ 防护 坦克 devotion prot tank aura",
        avail = function() return AR.On() end,
        text = function() return L("防骑时提醒开虔诚光环（防护天赋点数最多：没开 / 开着别的光环都提醒切虔诚）", "Prot paladin: remind me to use Devotion Aura (no aura or another aura on)") end,
        get = function() return P.On() end, set = function(v) P.SetOn(v) end }
    local pos = #g.items + 1
    for i, x in ipairs(g.items) do if x.id == "pally.aura" then pos = i + 1 end end
    table.insert(g.items, pos, it)
    all[it.id] = it
end
