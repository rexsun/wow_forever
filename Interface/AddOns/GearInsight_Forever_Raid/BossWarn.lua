-- 无限「团本」页签：首领技能监控 · 苍穹之怒（12-09，HOLD）
-- 用户 12-09：「苍穹之怒的DEBUFF监控，海加尔山老1（班达拉尔，巅峰守卫），团本，出了以后直接M语」；追加「如果是gi插件接收端，可以直接高亮加音效提醒」
--   机制（外网攻略，未经实战确认）：班达拉尔给 3 名玩家上「苍穹之怒」（Heaven's Wrath），不可驱散，约 6 秒后在每个目标身上 10 码落雷 → 散开、别叠
--   · 我中了：UNIT_AURA player 新出现（同一次只一回）→ 按设置频道发「{rt8}苍穹之怒点我！离我10码！{rt8}」（默认 /说；团本副本里说 / 大喊不要硬件事件）
--     + 屏幕中央大红字倒计时 + 屏幕边缘红闪 + 音效 + 插件消息（RAID）告诉装了 GI 的队友
--   · 队友中了：① GI 插件消息 ② 自己扫 raid1..40 的 UNIT_AURA（对方没装 GI 也行）；按名字去重 → 屏幕上方黄字「XXX 中了苍穹之怒，离他10码」+ 倒计时
--     + 另一种音效 + 团队框（暴雪默认团队框）本地红框；拿得到距离时（UnitDistanceSquared / 脱战 CheckInteractDistance）10 码内变红字
--   · 只在团本副本（GetInstanceInfo 第 2 个返回 == "raid"）+ 总开关开着时注册 UNIT_AURA / CHAT_MSG_ADDON；进团本由内核桩 RaidStub.lua 加载本子插件
--   ⛔ 用户明确要求的自动发言（只此一处例外，RaidCore 头注释的「没有自动发言」不变）：不带插件名；频道能在设置里改成「关闭」
--   ⛔ 技能 ID 未知 → 按名字认（简 / 繁 / 英两种写法），第一次认出把 spellId 记进存档 ns.db.raidWarn.ids（调试用），以后也按 ID 认
--   ⛔ 不打团队标记（会和团长冲突）、不注册 COMBAT_LOG_EVENT、不建 OnUpdate（倒计时用 C_Timer.NewTicker，只在有人中时跑）；界面第一次报警才建
-- 存档：ns.db.raidWarn = { on, ch（"SAY" / "YELL" / "RAID" / "OFF"）, mates, sound（nil = 默认开 / 说）, ids = { [spellId] = 名字 } }
local _, ns = ...; ns = _G.GearInsightForever or ns
local R = ns.Raid
local API = R.API
local L = function(a, b) return ns.L(a, b) end

local BW = {}
R.BW = BW
BW.PREFIX = "GIFBW1"
BW.NAMES = { ["苍穹之怒"] = true, ["蒼穹之怒"] = true, ["Heaven's Wrath"] = true, ["Wrath of the Heavens"] = true }
BW.CH = { "SAY", "YELL", "RAID", "OFF" }
BW.DUR = 6
local mates, fr, ui, tick = {}, nil, nil, nil
BW.mates = mates
-- 12-12 通用提示（团长指挥的个人提示 / 团长口令也用这套大字，不另建一套）：BW.Note(文字, 秒, big)
--   big = 屏幕中央大字（同时只留一条，新的顶旧的）；不是 big = 上方小字，最多 4 条；到时间自己消失。苍穹之怒点我时中央大字让给它。
local notes = {}
BW.notes = notes

function BW.DB() local d = ns.db.raidWarn; if type(d) ~= "table" then d = {}; ns.db.raidWarn = d end; return d end
local function opt(k) local v = BW.DB()[k]; if v == nil then return true end; return v and true or false end
BW.Opt = opt
function BW.Ch() local c = BW.DB().ch; for _, x in ipairs(BW.CH) do if x == c then return c end end; return "OFF" end   -- 12-15 1.14.7 发版：自动发言默认关（11-13 网易DD 规矩：涉及发言的功能默认关、玩家自己开）
local function now() return (GetTime and GetTime()) or API.now() end
function BW.InRaid()
    if not GetInstanceInfo then return false end
    local ok, _, t = pcall(GetInstanceInfo)
    return ok and t == "raid"
end
local function uname(u)
    local ok, n = pcall(GetUnitName, u, true)
    if not ok or type(n) ~= "string" or n == "" or (ns.Secret and ns.Secret(n)) then return nil end
    return R.Short(n)
end

-- 认 debuff：名字对上（第一次把 spellId 记下）或 spellId 记过
local function hit(n, sid)
    local d = BW.DB()
    if sid and type(d.ids) == "table" and d.ids[sid] then return true end
    if type(n) == "string" and BW.NAMES[n] then
        if sid then d.ids = type(d.ids) == "table" and d.ids or {}; d.ids[sid] = d.ids[sid] or n end
        return true
    end
end
-- 某个单位身上有没有：有 → 到期时间（GetTime 口径；拿不到到期时间 = 现在 + 6 秒）
function BW.Scan(u)
    local CU = C_UnitAuras
    for i = 1, 40 do
        local n, ex, sid
        if CU and CU.GetAuraDataByIndex then
            local ok, a = pcall(CU.GetAuraDataByIndex, u, i, "HARMFUL")
            if not ok or type(a) ~= "table" then return nil end
            n, ex, sid = a.name, a.expirationTime, a.spellId
        else
            local f = UnitDebuff or UnitAura
            if not f then return nil end
            local ok, a1, _, _, _, _, e, _, _, _, s = pcall(f, u, i, "HARMFUL")
            if not ok or not a1 then return nil end
            n, ex, sid = a1, e, s
        end
        if hit(n, tonumber(sid)) then
            ex = tonumber(ex) or 0
            return ex > 0 and ex or now() + BW.DUR
        end
    end
end

function BW.Sound(id) if opt("sound") and PlaySound then pcall(PlaySound, id, "Master") end end

-- 我中了：发言（设置频道）+ 插件消息 + 本地大字 / 红闪 / 音效；test = 设置里的「模拟」，只看本地效果、什么都不发
function BW.Me(ex, test)
    BW.meExp = ex
    if not test then
        local c = BW.Ch()
        if c ~= "OFF" and SendChatMessage and (c ~= "RAID" or API.inRaid()) then
            pcall(SendChatMessage, ns.ChatL("{rt8}苍穹之怒点我！离我10码！{rt8}", "{rt8}Heaven's Wrath on me! Stay 10 yards away!{rt8}"), c)
        end
        local CI = C_ChatInfo
        if CI and CI.SendAddonMessage and API.inRaid() then
            pcall(CI.SendAddonMessage, BW.PREFIX, string.format("H\t%.1f\t%s", math.max(0, ex - now()), API.me() or ""), "RAID")
        end
    end
    BW.Sound((SOUNDKIT and SOUNDKIT.RAID_WARNING) or 8959)
    BW.Run()
end

-- 队友中了（两条来源按名字去重；aura = 自己扫到的）→ true = 新出现（报警）
function BW.Mate(n, ex, u, aura)
    if type(n) ~= "string" or n == "" or n == API.me() or not opt("mates") then return false end
    local m = mates[n]
    if m and m.ex > now() then
        if aura then m.ex, m.a = ex, true end
        m.u = u or m.u
        return false
    end
    mates[n] = { ex = ex, u = u, a = aura }
    BW.Sound((SOUNDKIT and SOUNDKIT.READY_CHECK) or 8960)
    BW.Run()
    return true
end

function BW.Aura(u)
    if u == "player" then
        local ex = BW.Scan("player")
        if ex and (not BW.meHas or ex > BW.meHas + 1.5) then BW.Me(ex) end
        BW.meHas = ex
    elseif type(u) == "string" and u:match("^raid%d+$") then
        local n = uname(u)
        if not n or n == API.me() then return end
        local ex = BW.Scan(u)
        if ex then BW.Mate(n, ex, u, true)
        elseif mates[n] and mates[n].a then mates[n] = nil end
    end
end

-- 插件消息 "H\t剩余秒\t全名"（发的人自己的 GetTime 和我的不同，只传剩余秒）
function BW.Msg(text, sender)
    local rem, n = tostring(text or ""):match("^H\t([%d%.]+)\t(.*)$")
    rem = tonumber(rem)
    if not rem then return end
    if n == "" then n = R.Short(sender) end
    BW.Mate(n, now() + math.min(rem, 15), nil, false)
end

function BW.UnitOf(n)
    for i = 1, 40 do local u = "raid" .. i; if uname(u) == n then return u end end
end
-- 10 码内：拿不到距离 = nil（副本里 UnitDistanceSquared 可能不给；CheckInteractDistance 只在脱战时用）
function BW.Near(u)
    if UnitDistanceSquared then
        local ok, d, chk = pcall(UnitDistanceSquared, u)
        if ok and chk and type(d) == "number" then return d <= 100 end
    end
    if CheckInteractDistance and not (InCombatLockdown and InCombatLockdown()) and not API.inCombat() then
        local ok, r = pcall(CheckInteractDistance, u, 3)
        if ok and r ~= nil then return r and true or false end
    end
end
-- 暴雪默认团队框里这个人的那一格（第三方团队框不管）
local function rframe(u)
    local function same(f)
        local fu = f and f.IsVisible and f:IsVisible() and rawget(f, "unit")
        if not fu then return false end
        local ok, r = pcall(UnitIsUnit, fu, u)
        return ok and r
    end
    for i = 1, 40 do
        local f = _G["CompactRaidFrame" .. i]
        if not f then break end
        if same(f) then return f end
    end
    for g = 1, 8 do for i = 1, 5 do
        local f = _G["CompactRaidGroup" .. g .. "Member" .. i]
        if same(f) then return f end
    end end
end

local function edges(p, w, r, g, b, a)
    local t = {}
    for i, s in ipairs({ { "TOPLEFT", "TOPRIGHT", 0, w }, { "BOTTOMLEFT", "BOTTOMRIGHT", 0, w }, { "TOPLEFT", "BOTTOMLEFT", w, 0 }, { "TOPRIGHT", "BOTTOMRIGHT", w, 0 } }) do
        local x = p:CreateTexture(nil, "OVERLAY")
        if x.SetColorTexture then x:SetColorTexture(r, g, b, a) end
        x:SetPoint(s[1]); x:SetPoint(s[2])
        if i <= 2 then x:SetHeight(s[4]) else x:SetWidth(s[3]) end
        t[i] = x
    end
    return t
end
local function build()
    if ui then return ui end
    ui = CreateFrame("Frame", nil, UIParent)
    ui:SetAllPoints(UIParent)
    if ui.SetFrameStrata then ui:SetFrameStrata("HIGH") end
    local function fs(y, size, anchor)
        local s = ui:CreateFontString(nil, "OVERLAY", "GameFontNormalHuge")
        s:SetPoint(anchor, 0, y)
        if STANDARD_TEXT_FONT then pcall(s.SetFont, s, STANDARD_TEXT_FONT, size, "THICKOUTLINE") end
        if s.SetJustifyH then s:SetJustifyH("CENTER") end
        return s
    end
    ui.big = fs(140, 34, "CENTER")
    if ui.big.SetTextColor then ui.big:SetTextColor(1, 0.15, 0.15) end
    ui.top = fs(-140, 22, "TOP")
    ui.edge = edges(ui, 40, 1, 0, 0, 0.6)
    ui.hl = {}
    BW._ui = ui
    return ui
end
local function mark(i, u)
    local f = u and rframe(u)
    local h = ui.hl[i]
    if not f then if h then h:Hide() end return end
    if not h then
        h = CreateFrame("Frame", nil, UIParent)
        if h.SetFrameStrata then h:SetFrameStrata("HIGH") end
        edges(h, 3, 1, 0.1, 0.1, 1)
        ui.hl[i] = h
    end
    h:ClearAllPoints(); h:SetAllPoints(f); h:Show()
end

function BW.Tick()
    if not ui then return end
    local t = now()
    local me = BW.meExp and BW.meExp - t
    if me and me <= 0 then BW.meExp, me = nil, nil end
    local bigNote
    for i = #notes, 1, -1 do
        if notes[i].ex <= t then table.remove(notes, i) elseif notes[i].big and not bigNote then bigNote = notes[i].t end
    end
    ui.big:SetText(me and (L("苍穹之怒在你身上！散开！", "Heaven's Wrath on YOU! Spread out!") .. string.format(" %.1f", me)) or bigNote or "")
    BW.flip = not BW.flip
    for _, x in ipairs(ui.edge) do
        if me then x:Show(); if x.SetAlpha then x:SetAlpha(BW.flip and 1 or 0.35) end else x:Hide() end
    end
    local lines, k = {}, 0
    for n, m in pairs(mates) do
        local r = m.ex - t
        if r <= 0 then mates[n] = nil
        else
            k = k + 1
            if not (m.u and uname(m.u) == n) then m.u = BW.UnitOf(n) end
            if m.u and BW.Near(m.u) then
                lines[k] = "|cffff3030" .. string.format(L("你在 %s 10码内！快离开！", "You're within 10 yd of %s! Move!"), n) .. string.format(" %.1f", r) .. "|r"
            else
                lines[k] = "|cffffd200" .. string.format(L("%s 中了苍穹之怒，离他10码", "%s has Heaven's Wrath, stay 10 yd away"), n) .. string.format(" %.1f", r) .. "|r"
            end
            if k <= 6 then mark(k, m.u) end
        end
    end
    for i = k + 1, #ui.hl do ui.hl[i]:Hide() end
    table.sort(lines)
    for _, x in ipairs(notes) do if not x.big or (me and x.t == bigNote) then lines[#lines + 1] = "|cffffd200" .. x.t .. "|r" end end
    ui.top:SetText(table.concat(lines, "\n"))
    if not me and k == 0 and #notes == 0 then BW.Stop() end
end
function BW.Note(text, dur, big)
    if type(text) ~= "string" or text == "" or not CreateFrame then return false end
    for i = #notes, 1, -1 do if notes[i].t == text or (big and notes[i].big) then table.remove(notes, i) end end
    notes[#notes + 1] = { t = text, ex = now() + (tonumber(dur) or 4), big = big and true or nil }
    while #notes > 4 do table.remove(notes, 1) end
    BW.Run()
    return true
end
function BW.NoteClear()
    for i = #notes, 1, -1 do notes[i] = nil end
    if ui and ui:IsShown() then BW.Tick() end
end
function BW.Run()
    build():Show()
    if not tick and C_Timer and C_Timer.NewTicker then tick = C_Timer.NewTicker(0.1, BW.Tick) end
    BW.Tick()
end
function BW.Stop()
    if tick then pcall(tick.Cancel, tick); tick = nil end
    if ui then ui:Hide(); for _, h in ipairs(ui.hl) do h:Hide() end end
end
function BW.Shown() return ui ~= nil and ui:IsShown() and true or false end
function BW.Clear()
    for n in pairs(mates) do mates[n] = nil end
    BW.meExp, BW.meHas = nil, nil
    if #notes > 0 then BW.Tick() else BW.Stop() end
end

-- 设置里的「模拟一次」：我中了 + 一个假队友，各 6 秒；不发言、不发插件消息（不在团本也能看效果）
function BW.Test()
    local t = now()
    BW.Me(t + BW.DUR, true)
    mates[L("测试 队友", "Test Mate")] = { ex = t + BW.DUR }
    BW.Sound((SOUNDKIT and SOUNDKIT.READY_CHECK) or 8960)
    BW.Run()
end

-- 进出团本 / 开关改了：团本里才注册 UNIT_AURA / CHAT_MSG_ADDON
function BW.Zone()
    if not fr then return end
    local on = opt("on") and BW.InRaid() and true or false
    if on == BW.active then return end
    BW.active = on
    local f = on and fr.RegisterEvent or fr.UnregisterEvent
    for _, e in ipairs({ "UNIT_AURA", "CHAT_MSG_ADDON" }) do pcall(f, fr, e) end
    if not on then BW.Clear() end
end

function BW.Init()
    BW.DB()
    local CI = C_ChatInfo
    if CI and CI.RegisterAddonMessagePrefix then pcall(CI.RegisterAddonMessagePrefix, BW.PREFIX) end
    fr = CreateFrame("Frame")
    BW.frame = fr
    API.regEvents(fr, { "PLAYER_ENTERING_WORLD", "ZONE_CHANGED_NEW_AREA" })
    fr:SetScript("OnEvent", function(_, e, a, b, _, d)
        if e == "UNIT_AURA" then if BW.active then pcall(BW.Aura, a) end
        elseif e == "CHAT_MSG_ADDON" then if BW.active and a == BW.PREFIX then pcall(BW.Msg, b, d) end
        else BW.Zone() end
    end)
    BW.Zone()
end
