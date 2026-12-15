-- 无限「团本」页签：首领技能 · 真菌感染自动通知 + 自动标记（12-09，HOLD）
-- 用户 12-09：「真菌感染，老2boss（海加尔山第二个首领），如果中了，就团队通知，自动的，然后自动标记」；追加「不要用红叉和方块」
--   ⛔ 机制 / 技能 ID 都查不到（外网没有资料）→ 按名字认（简 / 繁同字「真菌感染」、英文 Fungal Infection），第一次认出把 spellId 记进存档 ids，以后也按 ID 认
--   · 检测：团本副本里注册 UNIT_AURA，扫 player / raid1..40；外加 GI 插件消息（前缀 GIFFM1：中招者自己报 F / 好了报 E）
--   · 只让一个人干活（防刷屏、防抢标记）：装了 GI 的人进团本 / 有人进团时广播一次「P 我装了 GI + 开着」；
--     执行者 = 开着的团长；团长没装 / 没开 → 开着的助理按全名排序取第一个；各自按同一规则算，不来回协商
--     没有任何开着的团长 / 助理 → 中招者本人（装了 GI）在团队频道自报一次，不标记（没权限）
--   · 执行者：0.3 秒内新中的人合并成一条 RAID「真菌感染：{rt1}张三 {rt2}李四」（一个人 =「{rt1}张三 中了真菌感染」），名字是全名「名 姓」，不带插件名
--     + SetRaidTarget 打标记：⛔ 永远不用红叉 7 / 方块 6；默认 星星1 大饼2 菱形3 三角4 月亮5，骷髅8 默认不用（设置可勾）；
--     跳过团员 / 团员目标 / 首领身上已有的标记；对方身上已经有标记就不动（SetRaidTarget 同一个标记再打一次 = 取消）
--     debuff 没了 → 只清「我自己打的那个」（记 名字 → 标记，清之前确认对方身上还是这个；被团长改掉 / 挪走就不碰）
--     不是团长 / 助理不调 SetRaidTarget
--   · 本地提醒（所有装 GI 的人）：自己中了 → 屏幕中央绿字 + 音效；队友中了 → 上方小字列出（不响）
--   ⛔ 不注册 COMBAT_LOG_EVENT、不建 OnUpdate（显示用 C_Timer.NewTicker，只在有人中时跑）、界面第一次用到才建
-- 存档：ns.db.raidFungal = { on, say, mark, sound（nil = 默认开）, mk = { [标记号] = true / false }（nil = 默认 1~5 开、8 关）, ids = { [spellId] = 名字 } }
local _, ns = ...; ns = _G.GearInsightForever or ns
local R = ns.Raid
local API = R.API
local L = function(a, b) return ns.L(a, b) end

local FM = {}
R.FM = FM
FM.PREFIX = "GIFFM1"
FM.NAMES = { ["真菌感染"] = true, ["Fungal Infection"] = true }
FM.MARKS = { 1, 2, 3, 4, 5, 8 }          -- 可选的标记（顺序 = 优先顺序）；⛔ 6 方块 / 7 红叉 不在里面
FM.BANNED = { [6] = true, [7] = true }
FM.DUR = 20                               -- 拿不到到期时间时的显示时长（真实时长未知）
FM.MERGE = 0.3
local inf, peers, mine, pend = {}, {}, {}, {}
FM.inf, FM.peers, FM.mine = inf, peers, mine
local fr, ui, tick

function FM.DB() local d = ns.db.raidFungal; if type(d) ~= "table" then d = {}; ns.db.raidFungal = d end; return d end
local function opt(k) local v = FM.DB()[k]; if v == nil then return k ~= "say" end; return v and true or false end   -- 12-15 1.14.7 发版：自动团队通知默认关（涉及发言的功能默认关）
FM.Opt = opt
function FM.MarkOn(i)
    if FM.BANNED[i] then return false end
    local m = FM.DB().mk
    local v
    if type(m) == "table" then v = m[i] end
    if v == nil then return i >= 1 and i <= 5 end
    return v and true or false
end
local function now() return (GetTime and GetTime()) or API.now() end
local function call(f, ...) if type(f) ~= "function" then return nil end local ok, a = pcall(f, ...); if ok then return a end end
function FM.InRaid()
    if not GetInstanceInfo then return false end
    local ok, _, t = pcall(GetInstanceInfo)
    return ok and t == "raid"
end
local function uname(u)
    local ok, n = pcall(GetUnitName, u, true)
    if not ok or type(n) ~= "string" or n == "" or (ns.Secret and ns.Secret(n)) then return nil end
    return R.Short(n)
end
local function members() return math.min(tonumber(call(GetNumGroupMembers)) or 0, 40) end
function FM.UnitOf(n)
    if n == API.me() then return "player" end
    for i = 1, members() do local u = "raid" .. i; if uname(u) == n then return u end end
end

-- 认 debuff：名字对上（第一次把 spellId 记下）或 spellId 记过
local function hit(n, sid)
    local d = FM.DB()
    if sid and type(d.ids) == "table" and d.ids[sid] then return true end
    if type(n) == "string" and FM.NAMES[n] then
        if sid then d.ids = type(d.ids) == "table" and d.ids or {}; d.ids[sid] = d.ids[sid] or n end
        return true
    end
end
-- 某个单位身上有没有：有 → 到期时间（拿不到 = 现在 + DUR）
function FM.Scan(u)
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
            return ex > 0 and ex or now() + FM.DUR
        end
    end
end

-- ---------- 选执行者 ----------
-- 我自己能不能当执行者：总开关开 + 通知 / 标记至少开一样
function FM.Able() return opt("on") and (opt("say") or opt("mark")) end
function FM.CanMark() return (call(UnitIsGroupLeader, "player") or call(UnitIsGroupAssistant, "player") or call(IsEveryoneAssistant)) and true or false end
-- 执行者全名（没有 = nil）：开着的团长 > 开着的助理（全名排序第一个）；「开着」= 我自己看本地设置，别人看 P 消息
function FM.Exec()
    return R.Elect(function(n, isMe)
        if isMe then return FM.Able() end
        local p = peers[n]
        return p and p.ok
    end)
end
function FM.IsExec() local x = FM.Exec(); return x ~= nil and x == API.me() end

local function amsg(text)
    local CI = C_ChatInfo
    if CI and CI.SendAddonMessage and API.inRaid() then pcall(CI.SendAddonMessage, FM.PREFIX, text, "RAID") end
end
-- 宣告「我装了 GI + 开着没」（q = 1：刚进来，请别人也报一次）
function FM.Hello(q)
    FM.helloAt = now()
    amsg(string.format("P\t%d\t%d", FM.Able() and 1 or 0, q and 1 or 0))
end

-- ---------- 标记 ----------
local function rti(u) return tonumber(call(GetRaidTargetIndex, u)) or 0 end
-- 场上已经被占用的标记：团员 / 团员的目标 / 我的目标 / 焦点 / 首领
function FM.Used() return R.MarksUsed() end
function FM.Mark(n, used)
    if not (opt("mark") and FM.CanMark() and SetRaidTarget) then return nil end
    local u = FM.UnitOf(n)
    if not u then return nil end
    local cur = rti(u)
    if cur > 0 then return (not FM.BANNED[cur]) and cur or nil end   -- 已经有标记：不动（同一个标记再打 = 取消）
    for _, i in ipairs(FM.MARKS) do
        if FM.MarkOn(i) and not used[i] and not FM.BANNED[i] then
            if pcall(SetRaidTarget, u, i) then
                used[i] = true
                mine[n] = i
                return i
            end
            return nil
        end
    end
end
-- debuff 没了：只清我打的那个，且对方身上还是它
function FM.Unmark(n)
    local i = mine[n]
    mine[n] = nil
    if not i or not SetRaidTarget or not FM.CanMark() then return end
    local u = FM.UnitOf(n)
    if u and rti(u) == i then pcall(SetRaidTarget, u, 0) end
end

-- ---------- 执行者：合并 0.3 秒内新中的人 → 标记 + 一条团队通知 ----------
local function say(text)
    if SendChatMessage and API.inRaid() then pcall(SendChatMessage, text, "RAID") end
end
function FM.Flush()
    FM.flushing = nil
    local list = {}
    for _, n in ipairs(pend) do if inf[n] then list[#list + 1] = n end end
    for i = #pend, 1, -1 do pend[i] = nil end
    if #list == 0 or not FM.IsExec() then return end
    local used, parts = FM.Used(), {}
    for _, n in ipairs(list) do
        local m = FM.Mark(n, used)
        parts[#parts + 1] = (m and ("{rt" .. m .. "}") or "") .. n
    end
    if not opt("say") then return end
    if #parts == 1 then say(string.format(ns.ChatL("%s 中了真菌感染", "%s has Fungal Infection"), parts[1]))
    else say(ns.ChatL("真菌感染：", "Fungal Infection: ") .. table.concat(parts, " ")) end
end
local function queue(n)
    pend[#pend + 1] = n
    if not FM.flushing and C_Timer and C_Timer.After then
        FM.flushing = true
        C_Timer.After(FM.MERGE, function() pcall(FM.Flush) end)
    end
end

-- ---------- 新中 / 没了 ----------
function FM.Sound(id) if opt("sound") and PlaySound then pcall(PlaySound, id, "Master") end end
function FM.New(n, ex, u, aura)
    if type(n) ~= "string" or n == "" then return false end
    local m = inf[n]
    if m then
        if aura then m.ex, m.a = ex, true end
        m.u = u or m.u
        return false
    end
    inf[n] = { ex = ex, u = u, a = aura }
    local me = API.me()
    if n == me then
        amsg(string.format("F\t%.1f", math.max(0, ex - now())))
        FM.Sound((SOUNDKIT and SOUNDKIT.RAID_WARNING) or 8959)
        -- 没有执行者：自己在团队频道报一次（不标记）
        if not FM.Exec() and opt("say") then say(string.format(ns.ChatL("%s 中了真菌感染", "%s has Fungal Infection"), n)) end
    end
    if FM.IsExec() then queue(n) end
    FM.Run()
    return true
end
function FM.Gone(n)
    if not inf[n] then return end
    inf[n] = nil
    if n == API.me() then amsg("E") end
    if mine[n] then FM.Unmark(n) end
end

function FM.Aura(u)
    if type(u) ~= "string" then return end
    local n
    if u == "player" then n = API.me()
    elseif u:match("^raid%d+$") then n = uname(u)
    else return end
    if not n then return end
    local ex = FM.Scan(u)
    if ex then FM.New(n, ex, u, true)
    elseif inf[n] and (inf[n].a or n == API.me()) then FM.Gone(n) end
end

-- 插件消息："P\t开着\t请回报" · "F\t剩余秒"（发的人自己中了）· "E"（发的人好了）
function FM.Msg(text, sender)
    local n = R.Short(sender)
    if not n or n == "" or n == API.me() then return end
    text = tostring(text or "")
    local ok, q = text:match("^P\t(%d)\t(%d)")
    if ok then
        peers[n] = { ok = ok == "1", t = now() }
        if q == "1" and not FM.replying and C_Timer and C_Timer.After then
            FM.replying = true
            C_Timer.After(0.5 + math.random() * 2, function() FM.replying = nil; if FM.active then FM.Hello(false) end end)
        end
        return
    end
    local rem = text:match("^F\t([%d%.]+)")
    if rem then
        if not peers[n] then peers[n] = { ok = false, t = now() } end   -- 装了 GI（开没开不知道，不当执行者）
        FM.New(n, now() + math.min(tonumber(rem) or FM.DUR, 60), FM.UnitOf(n), false)
    elseif text == "E" then
        FM.Gone(n)
    end
end

-- 有人进团：人数变多就再宣告一次（新来的不知道我）；离团的人身上的标记记录丢掉
function FM.Roster()
    FM.rosterAt = nil
    if not FM.active then return end
    local k = members()
    if not API.inRaid() then FM.lastN = 0; return end
    if k > (FM.lastN or 0) then FM.Hello((FM.lastN or 0) == 0) end
    FM.lastN = k
    for n in pairs(mine) do if not FM.UnitOf(n) then mine[n] = nil end end
end

-- ---------- 显示 ----------
local ICON = "|TInterface\\TargetingFrame\\UI-RaidTargetingIcon_%d:0|t"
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
    ui.big = fs(80, 30, "CENTER")
    if ui.big.SetTextColor then ui.big:SetTextColor(0.4, 1, 0.3) end
    ui.top = fs(-220, 16, "TOP")
    FM._ui = ui
    return ui
end
local tst = {}   -- 「模拟一次」的假条目（和真的分开：不发消息、不碰标记）
FM.tst = tst
function FM.Tick()
    if not ui then return end
    local t, me = now(), API.me()
    local big, lines = "", {}
    local function show(n, m, isMe)
        local ic = m.u and rti(m.u) or 0
        ic = (ic > 0 and not FM.BANNED[ic]) and string.format(ICON, ic) or ""
        if isMe then big = L("你中了真菌感染！", "Fungal Infection on YOU!") .. ic
        else lines[#lines + 1] = ic .. string.format(L("%s 中了真菌感染", "%s has Fungal Infection"), n) end
    end
    for n, m in pairs(inf) do
        if m.ex <= t then
            -- 到时间：还挂着就续上（真实时长未知），没了 / 只靠插件消息的 → 收起
            local ex = m.u and m.a and FM.Scan(m.u)
            if ex then m.ex = math.max(ex, t + 1) else FM.Gone(n) end
        end
        if inf[n] then show(n, m, n == me) end
    end
    for n, m in pairs(tst) do
        if m.ex <= t then tst[n] = nil else show(n, m, m.me) end
    end
    table.sort(lines)
    ui.big:SetText(big)
    ui.top:SetText(#lines > 0 and ("|cff99ff66" .. table.concat(lines, "\n") .. "|r") or "")
    if next(inf) == nil and next(tst) == nil then FM.Stop() end
end
function FM.Run()
    build():Show()
    if not tick and C_Timer and C_Timer.NewTicker then tick = C_Timer.NewTicker(0.2, FM.Tick) end
    FM.Tick()
end
function FM.Stop()
    if tick then pcall(tick.Cancel, tick); tick = nil end
    if ui then ui:Hide() end
end
function FM.Shown() return ui ~= nil and ui:IsShown() and true or false end
function FM.Clear()
    for n in pairs(inf) do inf[n] = nil end
    for n in pairs(peers) do peers[n] = nil end
    for i = #pend, 1, -1 do pend[i] = nil end
    for n in pairs(tst) do tst[n] = nil end
    for n in pairs(mine) do mine[n] = nil end
    FM.lastN = nil
    FM.Stop()
end

-- 设置里的「模拟一次」：我中了 + 一个假队友，各 6 秒；只本地显示，不发言、不打标记、不发插件消息（不在团本也能看）
function FM.Test()
    local t = now()
    tst[API.me() or "?"] = { ex = t + 6, me = true }
    tst[L("测试 队友", "Test Mate")] = { ex = t + 6 }
    FM.Sound((SOUNDKIT and SOUNDKIT.RAID_WARNING) or 8959)
    FM.Run()
end

-- 进出团本 / 开关改了：团本里才注册事件；关掉时先告诉别人「我不干了」
function FM.Zone()
    if not fr then return end
    local on = opt("on") and FM.InRaid() and true or false
    if on == FM.active then
        if on then FM.Hello(false) end   -- 通知 / 标记开关改了：重新宣告
        return
    end
    if not on and FM.active and API.inRaid() then amsg("P\t0\t0") end
    FM.active = on
    local f = on and fr.RegisterEvent or fr.UnregisterEvent
    for _, e in ipairs({ "UNIT_AURA", "CHAT_MSG_ADDON", "GROUP_ROSTER_UPDATE" }) do pcall(f, fr, e) end
    if on then
        FM.lastN = API.inRaid() and members() or 0
        FM.Hello(true)
    else FM.Clear() end
end

function FM.Init()
    FM.DB()
    local CI = C_ChatInfo
    if CI and CI.RegisterAddonMessagePrefix then pcall(CI.RegisterAddonMessagePrefix, FM.PREFIX) end
    fr = CreateFrame("Frame")
    FM.frame = fr
    API.regEvents(fr, { "PLAYER_ENTERING_WORLD", "ZONE_CHANGED_NEW_AREA" })
    fr:SetScript("OnEvent", function(_, e, a, b, _, d)
        if e == "UNIT_AURA" then if FM.active then pcall(FM.Aura, a) end
        elseif e == "CHAT_MSG_ADDON" then if FM.active and a == FM.PREFIX then pcall(FM.Msg, b, d) end
        elseif e == "GROUP_ROSTER_UPDATE" then
            if FM.active and not FM.rosterAt and C_Timer and C_Timer.After then
                FM.rosterAt = true
                C_Timer.After(2, function() pcall(FM.Roster) end)
            end
        else FM.Zone() end
    end)
    FM.Zone()
end
