-- 无限「团本」页签：深穴 · 悲伤之井「腐化之泪」出现倒计时（12-16，HOLD）
-- 用户 12-16：「深穴团本首领『悲伤之井』战斗中『腐化之泪』小怪出现倒计时」
--   数据 = 用户 12-15 / 12-16 五次实战战斗记录（_forever_/Logs/WoWCombatLog-121526_073641.txt / -121626_081555.txt）：
--     ENCOUNTER_START 3483「悲伤之井」（深穴 3052，10 人，首领 NPC 259866）；首领施放「召唤眼泪」(1293400) 成功 → 「召唤堕落之泪」(1293401) 召出 3 只「腐化之泪」(NPC 264891)
--     施放成功时间（开打后秒）：30.7/71.3/112.4/153.4/195.7/236.8 · 30.3/71.4/112.4/153.5/195.7 · 30.1/71.2/112.4/153.5 · 30.4/71.1/112.2/152.2 · 30.1/70.5/111.7/152.1
--     → 第一波 ≈30.3 秒，之后每 41 秒一波（误差 ±1 秒），每波 3 只
--   · 显示：屏幕上方一根倒计时条「腐化之泪（3 只）还有 N 秒 · 第 K 波」；到点前 5 秒变红 + 中央大字（走 BossWarn 的通用提示 R.BW.Note）+ 音效（可关）；
--     出现后 3 秒内显示「腐化之泪（3 只）出现了」，然后按 41 秒滚到下一波；首领战结束 / 团灭 / 出团本隐藏
--   · 校准（看到真的出现就用实际时间重算下一波）：① 首领（boss1~5）UNIT_SPELLCAST_SUCCEEDED 召唤眼泪 1293400
--     ② 战斗日志订阅 R.DL.Sub（死亡记录那一处唯一的战斗日志监听；只在这场首领战期间订阅）：召唤堕落之泪 1293401 / 召出的 NPC 264891
--     ③ 姓名板 NAME_PLATE_UNIT_ADDED 出现 NPC 264891（姓名板可能晚出：只在预计时间 ±8 秒内才采信）
--     同一波 15 秒内只算一次；到点没看到 = 按 41 秒自己滚，滚完 15 秒内又看到了 = 用实际时间重算
--   · 只在团本副本 + 开关开着时注册 ENCOUNTER_START / END；只有 encounterID 3483 才开始；施法 / 姓名板事件只在这场首领战期间注册
--   ⛔ 不往任何频道发言、不发插件消息、不打团队标记、不建 OnUpdate（倒计时用 C_Timer.NewTicker，只在这场首领战里跑）、界面第一次用到才建、
--     不自己注册 COMBAT_LOG_EVENT（走 R.DL.Sub）
--   设置（内核桩 GearInsight_Forever/WosTearsStub.lua 常驻在「设置 → 团本」组，可搜「腐化之泪 / 悲伤之井 / 倒计时」）：总开关 / 音效 / 模拟一次
-- 存档：ns.db.raidTears = { on, sound（nil = 默认开）, pos = { 锚点, 相对锚点, x, y } }
-- ⛔ 这里的文件都晚于主插件加载：文件头一律 ns = _G.GearInsightForever or ns；排在 RaidPage.lua 后面，自己初始化（不改 RaidCore.lua 的 R.Init）
local _, ns = ...; ns = _G.GearInsightForever or ns
local R = ns.Raid
if not (type(R) == "table" and R.API) then return end
if R.WT then return end
local L = function(a, b) return ns.L(a, b) end

local WT = {}
R.WT = WT
WT.ENC = 3483          -- 悲伤之井
WT.BOSS = 259866
WT.NPC = 264891        -- 腐化之泪
WT.CAST = 1293400      -- 召唤眼泪（首领施放成功）
WT.SUMMON = 1293401    -- 召唤堕落之泪（召出小怪）
WT.FIRST = 30.3
WT.EVERY = 41
WT.N = 3
WT.WARN = 5            -- 提前几秒醒目提示
WT.SHOWN = 3           -- 出现后「出现了」显示几秒
WT.DEDUP = 15          -- 同一波多少秒内只算一次
WT.NPWIN = 8           -- 姓名板采信窗口（预计时间 ±秒）
WT.MAXLEN = 600        -- 一场最长（没收到结束事件的兜底）
WT.W, WT.H = 320, 24

local fr, ui, tick
local st                -- 这一场：{ t0, next, last, conf, wave, warned, test }

function WT.DB() local d = ns.db and ns.db.raidTears; if type(d) ~= "table" then d = {}; if ns.db then ns.db.raidTears = d end end; return d end
local function opt(k) local v = WT.DB()[k]; if v == nil then return true end; return v and true or false end
WT.Opt = opt
local function now() return (GetTime and GetTime()) or R.API.now() end
local function sec(v) return ns.Secret and ns.Secret(v) end
function WT.InRaid()
    if not GetInstanceInfo then return false end
    local ok, _, t = pcall(GetInstanceInfo)
    return ok and t == "raid"
end
local function npcOfGUID(g)
    if type(g) ~= "string" or sec(g) then return nil end
    return tonumber(g:match("^%a+%-%d+%-%d+%-%d+%-%d+%-(%d+)"))
end
function WT.NpcOf(u)
    local ok, g = pcall(UnitGUID, u)
    if not ok then return nil end
    return npcOfGUID(g)
end

-- ---------- 界面（第一次用到才建）----------
local function build()
    if ui or not (CreateFrame and UIParent) then return ui end
    local f = CreateFrame("Frame", nil, UIParent)
    f:SetSize(WT.W, WT.H)
    local pos = WT.DB().pos
    if type(pos) == "table" and pos[1] then f:SetPoint(pos[1], UIParent, pos[2] or pos[1], pos[3] or 0, pos[4] or 0)
    else f:SetPoint("TOP", UIParent, "TOP", 0, -200) end
    if f.SetFrameStrata then f:SetFrameStrata("HIGH") end
    f.bg = f:CreateTexture(nil, "BACKGROUND"); f.bg:SetAllPoints()
    if f.bg.SetColorTexture then f.bg:SetColorTexture(0.04, 0.04, 0.06, 0.85) end
    f.fill = f:CreateTexture(nil, "ARTWORK")
    f.fill:SetPoint("TOPLEFT", 0, 0); f.fill:SetHeight(WT.H)
    f.text = f:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    f.text:SetPoint("CENTER", 0, 0); f.text:SetWidth(WT.W - 8)
    if STANDARD_TEXT_FONT then pcall(f.text.SetFont, f.text, STANDARD_TEXT_FONT, 14, "OUTLINE") end
    if f.text.SetWordWrap then f.text:SetWordWrap(false) end
    -- 拖动挪位置（同团长指挥首领面板）：位置存档
    f:SetMovable(true); f:EnableMouse(true); f:SetClampedToScreen(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", function(self) self:StartMoving() end)
    f:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        local a, _, b, x, y = self:GetPoint(1)
        if a then WT.DB().pos = { a, b, math.floor((x or 0) + 0.5), math.floor((y or 0) + 0.5) } end
    end)
    f:Hide()
    ui = f
    WT._ui = f
    return f
end

function WT.Sound()
    if opt("sound") and PlaySound then pcall(PlaySound, (SOUNDKIT and SOUNDKIT.RAID_WARNING) or 8959, "Master") end
end

-- 文字（测试也读这个）
function WT.Text(t)
    t = t or now()
    if not st then return "" end
    if st.last and t - st.last < WT.SHOWN then
        return string.format(L("腐化之泪（%d 只）出现了！", "Corrupted Tears (%d) are up!"), WT.N)
    end
    local r = math.max(0, math.ceil(st.next - t - 0.05))
    return string.format(L("腐化之泪（%d 只）还有 %d 秒 · 第 %d 波", "Corrupted Tears (%d) in %ds · wave %d"), WT.N, r, st.wave + 1)
end

function WT.Tick()
    if not st then return WT.Stop() end
    local t = now()
    if t - st.t0 > WT.MAXLEN then return WT.Stop() end
    -- 到点没看到：按 41 秒自己滚（标「没确认」，15 秒内又看到了就用实际时间重算）
    if t >= st.next then
        st.wave = st.wave + 1
        st.last, st.conf, st.warned = st.next, false, false
        st.next = st.next + WT.EVERY
    end
    local r = st.next - t
    if r <= WT.WARN and not st.warned and not (st.last and t - st.last < WT.SHOWN) then
        st.warned = true
        WT.Sound()
        local BW = R.BW
        local msg = string.format(L("腐化之泪 %d 秒后出现（%d 只）", "Corrupted Tears in %ds (%d)"), math.max(1, math.ceil(r - 0.05)), WT.N)
        if BW and BW.Note then pcall(BW.Note, msg, WT.WARN, true) end
    end
    local f = ui or build()
    if not f then return end
    local span = (st.wave == 0) and (WT.FIRST) or WT.EVERY
    local frac = math.max(0, math.min(1, 1 - r / span))
    local up = st.last and t - st.last < WT.SHOWN
    if up then frac = 1 end
    f.fill:SetWidth(math.max(1, WT.W * frac))
    if f.fill.SetColorTexture then
        if up or r <= WT.WARN then f.fill:SetColorTexture(0.85, 0.12, 0.12, 0.9) else f.fill:SetColorTexture(0.55, 0.25, 0.75, 0.8) end
    end
    WT.flip = not WT.flip
    f.text:SetText(WT.Text(t))
    if f.text.SetTextColor then
        if up or r <= WT.WARN then f.text:SetTextColor(1, WT.flip and 0.2 or 0.9, 0.2) else f.text:SetTextColor(1, 1, 1) end
    end
    if not f:IsShown() then f:Show() end
end

-- 看到真的出现了（t = GetTime 口径；precise = 施法 / 战斗日志，false = 姓名板）
function WT.Seen(t, precise)
    if not st then return false end
    t = t or now()
    if st.last and t - st.last < WT.DEDUP and t >= st.last - 2 then
        if st.conf then return false end
        -- 到点自己滚过了（没确认）→ 用实际时间重算
        st.last, st.conf, st.next = t, true, t + WT.EVERY
        st.warned = false
        if ui and ui:IsShown() then WT.Tick() end
        return true
    end
    if not precise and math.abs(t - st.next) > WT.NPWIN then return false end
    st.wave = st.wave + 1
    st.last, st.conf, st.next, st.warned = t, true, t + WT.EVERY, false
    if ui and ui:IsShown() then WT.Tick() end
    return true
end

-- 战斗日志订阅（R.DL.Sub 分发 CombatLogGetCurrentEventInfo 的全部返回）
local function onLog(_, sub, _, sG, _, _, _, dG, _, _, _, sid)
    if not st or st.test then return end
    if sub == "SPELL_SUMMON" then
        if sid == WT.SUMMON or npcOfGUID(dG) == WT.NPC then WT.Seen(now(), true) end
    elseif sub == "SPELL_CAST_SUCCESS" then
        if sid == WT.CAST and npcOfGUID(sG) == WT.BOSS then WT.Seen(now(), true) end
    end
end
WT.OnLog = onLog

local FIGHT_EVS = { "UNIT_SPELLCAST_SUCCEEDED", "NAME_PLATE_UNIT_ADDED" }
function WT.Start(test)
    WT.Stop()
    local t = now()
    st = { t0 = t, next = t + (test and 8 or WT.FIRST), wave = 0, test = test and true or nil }
    WT.st = st
    if not test and fr then
        for _, e in ipairs(FIGHT_EVS) do pcall(fr.RegisterEvent, fr, e) end
        local DL = R.DL
        if DL and DL.Sub then pcall(DL.Sub, onLog); WT.subbed = true end
    end
    build()
    if not tick and C_Timer and C_Timer.NewTicker then tick = C_Timer.NewTicker(0.1, WT.Tick) end
    WT.Tick()
end
function WT.Stop()
    st = nil
    WT.st = nil
    if tick then pcall(tick.Cancel, tick); tick = nil end
    if fr then for _, e in ipairs(FIGHT_EVS) do pcall(fr.UnregisterEvent, fr, e) end end
    if WT.subbed then WT.subbed = nil; local DL = R.DL; if DL and DL.Unsub then pcall(DL.Unsub, onLog) end end
    if ui then ui:Hide() end
end
function WT.Shown() return ui ~= nil and ui:IsShown() and true or false end
function WT.Active() return st ~= nil end

-- 设置里的「模拟一次」：8 秒后「出现」一波，再滚一波后 20 秒自己收起；不在团本也能看
function WT.Test()
    WT.Start(true)
    local my = st
    if C_Timer and C_Timer.After then C_Timer.After(20, function() if st == my then WT.Stop() end end) end
end

-- 进出团本 / 开关改了：团本里才注册首领战开始 / 结束
function WT.Zone()
    if not fr then return end
    local on = opt("on") and WT.InRaid() and true or false
    if on == WT.active then return end
    WT.active = on
    local f = on and fr.RegisterEvent or fr.UnregisterEvent
    for _, e in ipairs({ "ENCOUNTER_START", "ENCOUNTER_END" }) do pcall(f, fr, e) end
    if not on and st and not st.test then WT.Stop() end
end

function WT.OnEvent(_, e, a, b)
    if e == "ENCOUNTER_START" then
        if WT.active and tonumber(a) == WT.ENC and not sec(a) then WT.Start()
        elseif st and not st.test then WT.Stop() end      -- 别的首领开打了（上一场没收到结束）：收起
    elseif e == "ENCOUNTER_END" then
        if st and not st.test then WT.Stop() end           -- 同一时间只有一场首领战：哪个结束都收起
    elseif e == "NAME_PLATE_UNIT_ADDED" then
        if st and not st.test and type(a) == "string" and WT.NpcOf(a) == WT.NPC then WT.Seen(now(), false) end
    else
        WT.Zone()
    end
end

function WT.Init()
    if fr or not CreateFrame then return end
    fr = CreateFrame("Frame")
    WT.frame = fr
    R.API.regEvents(fr, { "PLAYER_ENTERING_WORLD", "ZONE_CHANGED_NEW_AREA" })
    fr:SetScript("OnEvent", function(self, e, a, b, c)
        if e == "UNIT_SPELLCAST_SUCCEEDED" then   -- (单位, 施法 GUID, 技能 ID)：只认 boss1~5
            if st and not st.test and type(a) == "string" and a:match("^boss%d$") and not sec(c) and tonumber(c) == WT.CAST then WT.Seen(now(), true) end
            return
        end
        local ok, err = pcall(WT.OnEvent, self, e, a, b)
        if not ok then WT.lastErr = err end
    end)
    if ns.db then WT.Zone() end
end

-- 自己初始化（RaidBuild.lua 同款：网易DD 单文件夹包里 ns.db 没就绪 → 跟在 R.Init 后面跑）
if R.deferred and not R.inited and type(R.Init) == "function" then
    local init0 = R.Init
    R.Init = function(...)
        local r = init0(...)
        if R.inited then pcall(WT.Init) end
        return r
    end
else
    pcall(WT.Init)
end
