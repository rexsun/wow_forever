-- 无限「团本」页签：团长监控术士诅咒 DEBUFF 工具（R.CM，12-22）
-- 用户 12-22：「团长监控 SS诅咒的 DEBUFF是否上了的工具」
--   三层融合监测（适配《无限》16001 / 12.0 战斗光环加密）：
--   ① 直接扫描目标 / 首领（target / boss1）HARMFUL 光环：非机密时精准读取剩余时间、施法者、是否低级诅咒；
--   ② 监听全团 UNIT_SPELLCAST_SUCCEEDED（player / party1..4 / raid1..40）：捕捉四大诅咒施放并按时长倒计时，同术士施放新诅咒自动顶掉旧记录；
--   ③ 术士静默协作回传（C_ChatInfo.SendAddonMessage 前缀 GICurse 到 RAID / PARTY）：装了 GI 的术士施放诅咒时毫秒同步，不受 12.0 战斗加密限制；
--      若目标光环被加密且未收到施法/插件同步，如实显示「加密未同步」，绝不误报冤枉术士。
--   四大诅咒 ID 来源：services/dashboard/static/data/forever/spellbook.json（1.60.1）：
--     · 元素诅咒（含暗影）：440892 / 1311676 / 1311677 / 1311680（4级满，5 分钟）
--     · 鲁莽诅咒：704 / 7658 / 7659 / 11717（4级满，2 分钟）
--     · 虚弱诅咒：702 / 1108 / 6205 / 7646 / 11707 / 11708（6级满，2 分钟）
--     · 语言诅咒：1714 / 11719（2级满，30 秒）
--   ⛔ 绝不自动发聊天（[发分工] / [催] 必须团长手动点击才发，且不带插件名）；不建 OnUpdate（仅面板显示时用 C_Timer.NewTicker）；
--      不注册 COMBAT_LOG_EVENT_UNFILTERED；UI 首次显示才构建（省 _Raid 加载内存）；排在 RaidPage.lua 后面自己初始化。
local _, ns = ...; ns = _G.GearInsightForever or ns
local R = ns.Raid
if not (type(R) == "table" and R.API) then return end
if R.CM then return end
local API = R.API
local L = function(a, b) return ns.L(a, b) end
local CL = function(a, b) return ns.ChatL and ns.ChatL(a, b) or L(a, b) end

local CM = {}
R.CM = CM
CM.PREFIX = "GICurse"
CM.WARN = 15       -- 剩余 <=15 秒变黄「快断」
CM.GRACE = 6       -- 开战前 6 秒宽限，不报红「缺」
CM.TICK = 0.5      -- 刷新间隔（仅面板开着时跑）
CM.W = 292

-- 四大诅咒（已核对 spellbook.json）
CM.CURSES = {
    { k = "elem", cn = "元素诅咒", short = "元素", en = "Elements", maxRank = 4, dur = 300, defMin = 1,
      icon = "Interface\\Icons\\warlock_curse_shadow",
      ids = { [440892] = 1, [1311676] = 2, [1311677] = 3, [1311680] = 4 },
      names = { ["元素诅咒"] = true, ["元素詛咒"] = true, ["Curse of the Elements"] = true } },
    { k = "reck", cn = "鲁莽诅咒", short = "鲁莽", en = "Reckless", maxRank = 4, dur = 120, defMin = 2,
      icon = "Interface\\Icons\\Spell_Shadow_UnholyStrength",
      ids = { [704] = 1, [7658] = 2, [7659] = 3, [11717] = 4 },
      names = { ["鲁莽诅咒"] = true, ["魯莽詛咒"] = true, ["Curse of Recklessness"] = true } },
    { k = "weak", cn = "虚弱诅咒", short = "虚弱", en = "Weakness", maxRank = 6, dur = 120, defMin = 0,
      icon = "Interface\\Icons\\Spell_Shadow_CurseOfMannoroth",
      ids = { [702] = 1, [1108] = 2, [6205] = 3, [7646] = 4, [11707] = 5, [11708] = 6 },
      names = { ["虚弱诅咒"] = true, ["虛弱詛咒"] = true, ["Curse of Weakness"] = true } },
    { k = "tong", cn = "语言诅咒", short = "语言", en = "Tongues", maxRank = 2, dur = 30, defMin = 0,
      icon = "Interface\\Icons\\Spell_Shadow_CurseOfTongues",
      ids = { [1714] = 1, [11719] = 2 },
      names = { ["语言诅咒"] = true, ["語言詛咒"] = true, ["Curse of Tongues"] = true } },
}
CM.BY_K, CM.BY_ID, CM.BY_NAME = {}, {}, {}
for _, c in ipairs(CM.CURSES) do
    CM.BY_K[c.k] = c
    for id, rk in pairs(c.ids) do CM.BY_ID[id] = { c = c, rk = rk } end
    for nm in pairs(c.names) do CM.BY_NAME[nm] = c end
end

local fr, ui, tick
local casts = {}        -- [k] = { src="cast"|"sync", at, exp, dur, rk, low, who }
local warlocks = {}     -- { { name, unit } ... }
local alerted = {}      -- [k] = true（本轮缺咒已响过一次音）
local fightAt, lastTargetGUID, testState, showOpts

local function sec(v) return v ~= nil and ((ns.Secret and ns.Secret(v)) or (issecretvalue and issecretvalue(v))) end
local function sstr(v) if sec(v) or type(v) ~= "string" or v == "" then return nil end return v end
local function snum(v) if sec(v) then return nil end return tonumber(v) end
local function now() return (GetTime and GetTime()) or API.now() end
local function shortName(n) return type(n) == "string" and (n:match("^([^ ]+)") or n) or "" end

function CM.DB()
    local d = ns.db and ns.db.raidCurse
    if type(d) ~= "table" then d = {}; if ns.db then ns.db.raidCurse = d end end
    return d
end
function CM.On() return CM.DB().on ~= false end
function CM.SoundOn() return CM.DB().sound ~= false end
function CM.AutoShow() return CM.DB().autoShow ~= false end
function CM.InRaidInst()
    if not GetInstanceInfo then return false end
    local ok, _, t = pcall(GetInstanceInfo)
    return ok and t == "raid"
end
function CM.InHyjal()
    if not GetInstanceInfo then return false end
    local ok, nm, t, _, _, _, _, _, iid = pcall(GetInstanceInfo)
    if not ok then return false end
    if tonumber(iid) == 2981 then return true end
    if t == "raid" and type(nm) == "string" and (nm:find("海加尔", 1, true) or nm:find("海加爾", 1, true) or nm:lower():find("hyjal", 1, true)) then
        return true
    end
    return false
end
function CM.CanLead()
    if API.isLeader() then return true end
    if UnitIsGroupAssistant then
        local ok, a = pcall(UnitIsGroupAssistant, "player")
        if ok and a then return true end
    end
    return false
end

local function unitName(u)
    if not u then return nil end
    if GetUnitName then
        local ok, n = pcall(GetUnitName, u, true)
        n = ok and sstr(n) or nil
        if n then return R.Short(n) end
    end
    if UnitName then
        local ok, n = pcall(UnitName, u)
        n = ok and sstr(n) or nil
        if n then return R.Short(n) end
    end
    return nil
end

-- 扫描团里全部术士（排序稳定，供自动启用数量 & 指派轮换用）
function CM.ScanWarlocks()
    local out, seen = {}, {}
    local function add(u)
        if not (UnitExists and select(2, pcall(UnitExists, u))) then return end
        local ok, _, cls = pcall(UnitClass or error, u)
        cls = ok and sstr(cls) or nil
        if cls ~= "WARLOCK" then return end
        local n = unitName(u)
        if n and not seen[n] then seen[n] = true; out[#out + 1] = { name = n, unit = u } end
    end
    if API.inRaid() then
        local ok, cnt = pcall(GetNumGroupMembers or error)
        for i = 1, math.min(ok and snum(cnt) or 0, 40) do add("raid" .. i) end
    elseif API.inGroup() then
        add("player")
        for i = 1, 4 do add("party" .. i) end
    else
        add("player")
    end
    table.sort(out, function(a, b) return a.name < b.name end)
    warlocks = out
    CM.warlocks = out
    return out
end

-- 某个诅咒当前是否启用监控：用户显式勾过的优先，否则按团里术士数量（1 术士盯元素，2+ 盯元素+鲁莽）
function CM.Watch(k)
    local w = CM.DB().watch
    if type(w) == "table" and w[k] ~= nil then return w[k] and true or false end
    local c = CM.BY_K[k]
    if not c or c.defMin == 0 then return false end
    local n = #warlocks
    if n == 0 then return k == "elem" end
    return n >= c.defMin
end
function CM.SetWatch(k, v)
    local d = CM.DB()
    d.watch = type(d.watch) == "table" and d.watch or {}
    d.watch[k] = v and true or false
    CM.RefreshUI()
end
function CM.AssignOf(k)
    local a = CM.DB().assign
    return type(a) == "table" and a[k] or nil
end
function CM.SetAssign(k, who)
    local d = CM.DB()
    d.assign = type(d.assign) == "table" and d.assign or {}
    d.assign[k] = (type(who) == "string" and who ~= "") and who or nil
    CM.RefreshUI()
end
function CM.CycleAssign(k)
    CM.ScanWarlocks()
    if #warlocks == 0 then CM.SetAssign(k, nil); return nil end
    local cur = CM.AssignOf(k)
    if not cur then CM.SetAssign(k, warlocks[1].name); return warlocks[1].name end
    for i, w in ipairs(warlocks) do
        if w.name == cur then
            local nxt = warlocks[i + 1]
            CM.SetAssign(k, nxt and nxt.name or nil)
            return nxt and nxt.name or nil
        end
    end
    CM.SetAssign(k, warlocks[1].name)
    return warlocks[1].name
end

-- 找当前要监控的敌对目标（优先选中敌对 target，其次 boss1）
function CM.TargetUnit()
    local function hostile(u)
        if not UnitExists then return false end
        local okE, ex = pcall(UnitExists, u)
        if not (okE and ex) then return false end
        if UnitIsDead and select(2, pcall(UnitIsDead, u)) then return false end
        if UnitCanAttack then
            local okA, ca = pcall(UnitCanAttack, "player", u)
            if okA and not sec(ca) then return ca and true or false end
        end
        return true
    end
    if hostile("target") then return "target" end
    if hostile("boss1") then return "boss1" end
    return nil
end

-- ① 直接扫描目标 / BOSS HARMFUL 光环
function CM.ScanAuras(u)
    local found, sawSecret = {}, false
    if not u then return found, false end
    local CU = C_UnitAuras
    for i = 1, 40 do
        local sid, nm, dur, exp, srcU
        if CU and CU.GetAuraDataByIndex then
            local ok, a = pcall(CU.GetAuraDataByIndex, u, i, "HARMFUL")
            if not ok or a == nil then break end
            if sec(a) or type(a) ~= "table" then sawSecret = true
            else
                if sec(a.spellId) or sec(a.name) then sawSecret = true end
                sid, nm = snum(a.spellId), sstr(a.name)
                dur, exp, srcU = snum(a.duration), snum(a.expirationTime), sstr(a.sourceUnit)
            end
        else
            local f = UnitDebuff or UnitAura
            if not f then break end
            local ok, a1, _, _, _, a5, a6, a7, _, _, a10 = pcall(f, u, i, "HARMFUL")
            if not ok or a1 == nil then break end
            if sec(a1) or sec(a10) then sawSecret = true
            else nm, dur, exp, srcU, sid = sstr(a1), snum(a5), snum(a6), sstr(a7), snum(a10) end
        end
        local hit = (sid and CM.BY_ID[sid]) or nil
        local c = hit and hit.c or (nm and CM.BY_NAME[nm]) or nil
        if c then
            local rk = hit and hit.rk or nil
            local who = srcU and unitName(srcU) or nil
            local prev = found[c.k]
            if not prev or (exp or 0) > (prev.exp or 0) then
                found[c.k] = { src = "aura", exp = exp, dur = dur or c.dur, rk = rk, low = (rk ~= nil and rk < c.maxRank) or false, who = who }
            end
        end
    end
    return found, sawSecret
end

-- 记录一次施法 / 插件回传（同一术士改放另一种诅咒 → 自动清掉他之前的诅咒）
local function recordCast(k, sid, dur, who, src)
    local c = CM.BY_K[k]
    if not c then return end
    local T = now()
    local rk = sid and c.ids[sid] or nil
    if who then
        for ok, rec in pairs(casts) do
            if ok ~= k and rec.who == who then casts[ok] = nil end
        end
    end
    casts[k] = {
        src = src or "cast",
        at = T,
        exp = T + (tonumber(dur) or c.dur),
        dur = tonumber(dur) or c.dur,
        rk = rk,
        low = (rk ~= nil and rk < c.maxRank) or false,
        who = who,
    }
    alerted[k] = nil
end
CM.RecordCast = recordCast

-- 术士端静默回传：本机术士施放四大诅咒时同步给全团（纯插件消息，零聊天发言）
local function sendSync(k, sid, dur)
    local ch = API.inRaid() and "RAID" or (API.inGroup() and "PARTY" or nil)
    if not ch then return false end
    local fn = (C_ChatInfo and C_ChatInfo.SendAddonMessage) or SendAddonMessage
    if not fn then return false end
    return (pcall(fn, CM.PREFIX, "C|" .. k .. "|" .. tostring(sid or 0) .. "|" .. tostring(dur or 0), ch)) and true or false
end

function CM.OnCast(u, sid)
    if sec(u) or sec(sid) then return false end
    sid = snum(sid)
    local hit = sid and CM.BY_ID[sid] or nil
    if not hit then return false end
    local who = unitName(u)
    if u == "player" then who = who or API.me() end
    recordCast(hit.c.k, sid, hit.c.dur, who, "cast")
    if u == "player" then sendSync(hit.c.k, sid, hit.c.dur) end
    if ui and ui:IsShown() then CM.QueueRefresh() end
    return true
end

function CM.OnAddon(prefix, msg, _, sender)
    if sec(prefix) or prefix ~= CM.PREFIX or sec(msg) or type(msg) ~= "string" then return false end
    local who = sstr(sender) and R.Short(sender) or nil
    if who == API.me() then return false end
    local op, k, sid, dur = msg:match("^([^|]+)|([^|]+)|([^|]*)|?(.*)$")
    if op == "C" and CM.BY_K[k] then
        recordCast(k, tonumber(sid), tonumber(dur), who, "sync")
        if ui and ui:IsShown() then CM.QueueRefresh() end
        return true
    end
    return false
end

-- 评估当前每个监控诅咒的状态 → { unit, targetName, inFight, auraSecret, rows = { { c, st, left, who, rk, low, assign, src } ... } }
function CM.Eval()
    if testState then return testState end
    local T = now()
    local u = CM.TargetUnit()
    local tName = u and unitName(u) or nil
    if u and UnitGUID then
        local ok, g = pcall(UnitGUID, u)
        g = ok and sstr(g) or nil
        if g and lastTargetGUID and g ~= lastTargetGUID then casts = {}; alerted = {} end
        if g then lastTargetGUID = g end
    end
    local auras, auraSecret = CM.ScanAuras(u)
    local inFight = (fightAt ~= nil) or API.inCombat()
    if inFight and not fightAt then fightAt = T end
    local elapsed = fightAt and (T - fightAt) or 0
    local rows = {}
    for _, c in ipairs(CM.CURSES) do
        if CM.Watch(c.k) then
            local a = auras[c.k]
            local ca = casts[c.k]
            if ca and ca.exp <= T then casts[c.k] = nil; ca = nil end
            local rec = a or ca
            local assign = CM.AssignOf(c.k)
            local row = { c = c, assign = assign }
            if rec then
                local left = (rec.exp and rec.exp > 0) and math.max(0, rec.exp - T) or nil
                row.left, row.who, row.rk, row.low, row.src = left, rec.who, rec.rk, rec.low, rec.src
                if rec.low then row.st = "low"
                elseif left and left <= CM.WARN then row.st = "soon"
                else row.st = "ok" end
                alerted[c.k] = nil
            elseif not inFight or not u then
                row.st = "idle"
            elseif elapsed < CM.GRACE then
                row.st = "wait"
            elseif auraSecret then
                row.st = "secret"
            else
                row.st = "miss"
                if CM.SoundOn() and not alerted[c.k] then
                    alerted[c.k] = true
                    if PlaySound then pcall(PlaySound, (SOUNDKIT and SOUNDKIT.RAID_WARNING) or 8959, "Master") end
                end
            end
            rows[#rows + 1] = row
        end
    end
    return { unit = u, targetName = tName, inFight = inFight, auraSecret = auraSecret, rows = rows }
end

-- 手动点击发送（⛔ 绝不自动发，不带插件名）
local function canChat()
    if C_ChatInfo and C_ChatInfo.InChatMessagingLockdown then
        local ok, v = pcall(C_ChatInfo.InChatMessagingLockdown)
        if ok and v then return false end
    end
    return true
end
function CM.SendText(ch, text, to)
    if not canChat() then
        R.Print(L("当前聊天受限，无法发送消息", "Chat is currently restricted - nothing sent"))
        return false
    end
    local f = (C_ChatInfo and C_ChatInfo.SendChatMessage) or SendChatMessage
    if not f then return false end
    local ok = pcall(f, text, ch, nil, to)
    return ok and true or false
end

-- 手动点 [催]：有指派人且不是自己 → 密语他；否则发团队/小队频道
function CM.Nudge(k)
    local c = CM.BY_K[k]
    if not c then return false end
    local who = CM.AssignOf(k)
    local msg = string.format(CL("请补一下【%s】", "Please refresh %s"), CL(c.cn, c.en))
    if who and who ~= "" and who ~= API.me() then
        if CM.SendText("WHISPER", msg, who) then
            R.Print(L("已密语提醒 ", "Whispered ") .. shortName(who) .. L(" 补 ", " for ") .. L(c.cn, c.en))
            return true
        end
        return false
    end
    local ch = API.inRaid() and "RAID" or (API.inGroup() and "PARTY" or nil)
    if not ch then
        R.Print(L("当前不在队伍/团队中，未发送提醒", "Not in a group/raid - nothing sent"))
        return false
    end
    return CM.SendText(ch, msg)
end

-- 手动点 [发分工]：把已指派的诅咒发到团队/小队频道
function CM.PostAssign()
    local parts = {}
    for _, c in ipairs(CM.CURSES) do
        if CM.Watch(c.k) then
            local who = CM.AssignOf(c.k)
            if who and who ~= "" then parts[#parts + 1] = CL(c.short, c.en) .. "：" .. shortName(who) end
        end
    end
    if #parts == 0 then
        R.Print(L("还没给诅咒指派术士：先点行右边的「指派」再发分工", "No warlocks assigned yet - click Assign first"))
        return false
    end
    local ch = API.inRaid() and "RAID" or (API.inGroup() and "PARTY" or nil)
    if not ch then
        R.Print(L("当前不在队伍/团队中，未发分工", "Not in a group/raid - nothing sent"))
        return false
    end
    return CM.SendText(ch, CL("术士诅咒分工：", "Warlock curse assignments: ") .. table.concat(parts, " | "))
end

local function fmtTime(s)
    if not s then return "" end
    s = math.max(0, math.floor(s + 0.5))
    return string.format("%d:%02d", math.floor(s / 60), s % 60)
end

local function mkBtn(p, txt, w, h, fn)
    local b = CreateFrame("Button", nil, p)
    b:SetSize(w, h or 18)
    if b.RegisterForClicks then b:RegisterForClicks("LeftButtonUp") end
    local bg = b:CreateTexture(nil, "BACKGROUND"); bg:SetAllPoints(); bg:SetColorTexture(0.16, 0.14, 0.10, 0.9)
    local hl = b:CreateTexture(nil, "HIGHLIGHT"); hl:SetAllPoints(); hl:SetColorTexture(1, 0.82, 0, 0.2)
    local fs = b:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    fs:SetPoint("CENTER", 0, 0); fs:SetText(txt)
    b.fs, b.bg = fs, bg
    b:SetScript("OnClick", function() pcall(fn, b) end)
    return b
end

-- ---------- 悬浮 HUD（首次显示才建，战斗安全）----------
local function buildUI()
    if ui or not (CreateFrame and UIParent) then return ui end
    local f = CreateFrame("Frame", "GIFCurseMon", UIParent, BackdropTemplateMixin and "BackdropTemplate" or nil)
    f:SetSize(CM.W, 90)
    local pos = CM.DB().pos
    if type(pos) == "table" and pos[1] then f:SetPoint(pos[1], UIParent, pos[2] or pos[1], pos[3] or 0, pos[4] or 0)
    else f:SetPoint("TOP", UIParent, "TOP", 260, -140) end
    if f.SetFrameStrata then f:SetFrameStrata("MEDIUM") end
    f:SetMovable(true); f:EnableMouse(true); f:SetClampedToScreen(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", function(self) self:StartMoving() end)
    f:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        local a, _, b, x, y = self:GetPoint(1)
        if a then CM.DB().pos = { a, b, math.floor((x or 0) + 0.5), math.floor((y or 0) + 0.5) } end
    end)
    if f.SetBackdrop then
        f:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border", edgeSize = 10, insets = { left = 2, right = 2, top = 2, bottom = 2 } })
        f:SetBackdropColor(0.05, 0.04, 0.08, 0.88)
        f:SetBackdropBorderColor(0.65, 0.45, 0.95, 0.85)
    end

    f.title = f:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    f.title:SetPoint("TOPLEFT", 8, -7)
    f.title:SetText("|cffb088ffGI|r " .. L("术士诅咒监控", "Warlock Curses"))

    local xBtn = mkBtn(f, "|cffff6666X|r", 18, 16, function() testState = nil; CM.Hide() end)
    xBtn:SetPoint("TOPRIGHT", -6, -5)
    local colBtn = mkBtn(f, "-", 18, 16, function() CM.DB().collapsed = not CM.DB().collapsed; CM.RefreshUI() end)
    colBtn:SetPoint("RIGHT", xBtn, "LEFT", -2, 0)
    local tstBtn = mkBtn(f, L("测", "T"), 20, 16, function() if testState then testState = nil; CM.RefreshUI() else CM.Test() end end)
    tstBtn:SetPoint("RIGHT", colBtn, "LEFT", -2, 0)
    local postBtn = mkBtn(f, L("分工", "Post"), 32, 16, function() CM.PostAssign() end)
    postBtn:SetPoint("RIGHT", tstBtn, "LEFT", -2, 0)
    local optBtn = mkBtn(f, L("设", "Opt"), 22, 16, function() showOpts = not showOpts; CM.RefreshUI() end)
    optBtn:SetPoint("RIGHT", postBtn, "LEFT", -2, 0)
    f.colBtn, f.xBtn, f.postBtn, f.optBtn, f.tstBtn = colBtn, xBtn, postBtn, optBtn, tstBtn

    f.sub = f:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    f.sub:SetPoint("TOPLEFT", 8, -24); f.sub:SetWidth(CM.W - 16); f.sub:SetJustifyH("LEFT")

    f.rows = {}
    for i = 1, #CM.CURSES do
        local r = CreateFrame("Frame", nil, f)
        r:SetSize(CM.W - 12, 22)
        r.bg = r:CreateTexture(nil, "BACKGROUND"); r.bg:SetAllPoints(); r.bg:SetColorTexture(0.10, 0.09, 0.14, 0.65)
        r.ic = r:CreateTexture(nil, "ARTWORK"); r.ic:SetSize(16, 16); r.ic:SetPoint("LEFT", 3, 0)
        r.nm = r:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall"); r.nm:SetPoint("LEFT", r.ic, "RIGHT", 4, 0); r.nm:SetWidth(34); r.nm:SetJustifyH("LEFT")
        r.st = r:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall"); r.st:SetPoint("LEFT", r.nm, "RIGHT", 2, 0); r.st:SetWidth(134); r.st:SetJustifyH("LEFT")
        r.nudge = mkBtn(r, L("催", "!"), 22, 18, function() if r.key then CM.Nudge(r.key) end end)
        r.nudge:SetPoint("RIGHT", -2, 0)
        r.asg = mkBtn(r, L("指派", "Set"), 54, 18, function() if r.key then CM.CycleAssign(r.key) end end)
        r.asg:SetPoint("RIGHT", r.nudge, "LEFT", -2, 0)
        r:SetScript("OnEnter", function(self)
            if not (GameTooltip and self.row) then return end
            local row = self.row
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:AddLine(L(row.c.cn, row.c.en), 0.75, 0.55, 1)
            if row.st == "secret" then
                GameTooltip:AddLine(L("12.0 战斗中暴雪加密了目标 DEBUFF，且尚未收到术士施法同步。", "Target debuffs are encrypted in 12.0 combat and no Warlock sync was received."), 1, 0.82, 0, true)
                GameTooltip:AddLine(L("团里术士装上 GearInsight 后施放诅咒会静默实时同步。", "Warlocks with GearInsight automatically sync curse casts in real time."), 0.75, 0.75, 0.75, true)
            elseif row.who then
                local srcTxt = row.src == "aura" and L("实测光环", "live aura") or (row.src == "sync" and L("术士同步", "addon sync") or L("施法计时", "cast timer"))
                GameTooltip:AddLine(L("施法者：", "Caster: ") .. tostring(row.who) .. " (" .. srcTxt .. ")", 1, 1, 1)
            end
            GameTooltip:AddLine(L("点「指派」轮换负责术士 · 点「催」手动提醒补咒", "Click Assign to pick warlock · Click ! to remind"), 0.7, 0.7, 0.7, true)
            GameTooltip:Show()
        end)
        r:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
        f.rows[i] = r
    end

    -- 折叠设置行（点 [设] 展开勾选监控哪几个诅咒 + 音效）
    f.optBar = CreateFrame("Frame", nil, f)
    f.optBar:SetSize(CM.W - 12, 22)
    f.optBtns = {}
    local ox = 0
    for i, c in ipairs(CM.CURSES) do
        local k = c.k
        local b = mkBtn(f.optBar, L(c.short, c.en:sub(1, 4)), 44, 18, function() CM.SetWatch(k, not CM.Watch(k)) end)
        b:SetPoint("LEFT", ox, 0)
        b.key = k
        f.optBtns[i] = b
        ox = ox + 46
    end
    local sb = mkBtn(f.optBar, L("音效", "Snd"), 42, 18, function() CM.DB().sound = not CM.SoundOn(); CM.RefreshUI() end)
    sb:SetPoint("LEFT", ox + 2, 0)
    f.sndBtn = sb

    f:Hide()
    ui = f
    CM._ui = f
    return f
end

local function stopTick()
    if tick and tick.Cancel then pcall(tick.Cancel, tick) end
    tick = nil
end
local function startTick()
    if tick or not (C_Timer and C_Timer.NewTicker) then return end
    tick = C_Timer.NewTicker(CM.TICK, function()
        if ui and ui:IsShown() then pcall(CM.RefreshUI) else stopTick() end
    end)
end

function CM.RefreshUI()
    if not ui then return end
    local res = CM.Eval()
    local collapsed = CM.DB().collapsed and true or false
    ui.colBtn.fs:SetText(collapsed and "+" or "-")
    if collapsed then
        ui.sub:Hide()
        ui.optBar:Hide()
        for _, r in ipairs(ui.rows) do r:Hide() end
        ui:SetHeight(26)
        return
    end
    ui.sub:Show()
    local tTxt = res.targetName and (L("目标：", "Target: ") .. res.targetName) or L("未选首领", "No boss target")
    local wTxt = string.format(L(" · 术士 %d 人", " · %d locks"), #warlocks)
    if testState then tTxt = "|cffffd100" .. L("模拟预览", "Test preview") .. "|r" end
    ui.sub:SetText(tTxt .. wTxt)

    local y = -40
    for i, r in ipairs(ui.rows) do
        local row = res.rows[i]
        if row then
            r.key, r.row = row.c.k, row
            r:ClearAllPoints(); r:SetPoint("TOPLEFT", 6, y)
            r.ic:SetTexture(row.c.icon)
            r.nm:SetText(L(row.c.short, row.c.en:sub(1, 4)))
            local stTxt, bgR, bgG, bgB = "", 0.10, 0.09, 0.14
            local whoS = row.who and (" " .. shortName(row.who)) or ""
            if row.st == "ok" then
                stTxt = "|cff33ff99" .. L("已上 ", "Up ") .. fmtTime(row.left) .. "|r|cffcccccc" .. whoS .. "|r"
                bgR, bgG, bgB = 0.06, 0.16, 0.10
            elseif row.st == "soon" then
                stTxt = "|cffffd100" .. L("快断 ", "Low ") .. fmtTime(row.left) .. "|r|cffcccccc" .. whoS .. "|r"
                bgR, bgG, bgB = 0.22, 0.17, 0.05
            elseif row.st == "low" then
                stTxt = "|cffff9933" .. string.format(L("低级(%d) ", "Rk%d "), row.rk or 0) .. fmtTime(row.left) .. "|r|cffcccccc" .. whoS .. "|r"
                bgR, bgG, bgB = 0.24, 0.13, 0.05
            elseif row.st == "miss" then
                stTxt = "|cffff4444" .. L("缺！", "MISSING!") .. "|r" .. (row.assign and (" |cffffaaaa" .. shortName(row.assign) .. "|r") or "")
                bgR, bgG, bgB = 0.28, 0.06, 0.06
            elseif row.st == "secret" then
                stTxt = "|cffcc9966" .. L("加密未同步", "Encrypted") .. "|r"
            elseif row.st == "wait" then
                stTxt = "|cff99ccff" .. L("等待上咒...", "Waiting...") .. "|r"
            else
                stTxt = "|cff999999" .. L("未开战", "Idle") .. "|r"
            end
            r.bg:SetColorTexture(bgR, bgG, bgB, 0.72)
            r.st:SetText(stTxt)
            r.asg.fs:SetText(row.assign and shortName(row.assign):sub(1, 12) or L("指派", "Set"))
            r:Show()
            y = y - 24
        else
            r:Hide()
        end
    end
    if showOpts then
        ui.optBar:ClearAllPoints(); ui.optBar:SetPoint("TOPLEFT", 6, y - 2)
        for _, b in ipairs(ui.optBtns) do
            local on = CM.Watch(b.key)
            b.bg:SetColorTexture(on and 0.22 or 0.10, on and 0.14 or 0.09, on and 0.36 or 0.12, 0.95)
            b.fs:SetTextColor(on and 0.6 or 0.55, on and 1 or 0.55, on and 0.7 or 0.55)
        end
        local son = CM.SoundOn()
        ui.sndBtn.bg:SetColorTexture(son and 0.22 or 0.10, son and 0.18 or 0.09, son and 0.08 or 0.12, 0.95)
        ui.sndBtn.fs:SetTextColor(son and 1 or 0.55, son and 0.85 or 0.55, son and 0.3 or 0.55)
        ui.optBar:Show()
        y = y - 26
    else
        ui.optBar:Hide()
    end
    ui:SetHeight(math.max(54, -y + 6))
end

function CM.Show()
    CM.ScanWarlocks()
    local f = buildUI()
    if not f then return false end
    f:Show()
    CM.RefreshUI()
    startTick()
    return true
end
function CM.Hide()
    stopTick()
    if ui then ui:Hide() end
end
function CM.Toggle()
    if ui and ui:IsShown() then CM.Hide(); return false end
    return CM.Show()
end

function CM.Test()
    testState = {
        targetName = L("班达拉尔", "Bandalar"),
        inFight = true,
        auraSecret = false,
        rows = {
            { c = CM.BY_K.elem, st = "ok", left = 272, who = L("差生文具", "LockA"), rk = 4, low = false, assign = L("差生文具", "LockA"), src = "aura" },
            { c = CM.BY_K.reck, st = "miss", assign = L("近战术士", "LockB") },
            { c = CM.BY_K.weak, st = "soon", left = 11, who = L("暗影术", "LockC"), rk = 6, low = false, assign = L("暗影术", "LockC"), src = "sync" },
        },
    }
    CM.Show()
    return testState
end

function CM.Zone()
    CM.ScanWarlocks()
    local hyjal = CM.InHyjal()
    local hyjalAuto = true
    if R.Tools and R.Tools.HyjalAuto then hyjalAuto = R.Tools.HyjalAuto("cm") end
    local want = (hyjal and hyjalAuto) or ((not hyjal) and CM.AutoShow() and CM.InRaidInst() and (#warlocks > 0 or CM.CanLead()))
    if CM.On() and want then
        CM.Show()
    elseif ui and ui:IsShown() and not testState and not CM.InRaidInst() and not hyjal then
        CM.Hide()
    end
end

function CM.Slash(arg)
    local a = tostring(arg or ""):match("^[ \t]*(.-)[ \t]*$")
    local low = a:lower()
    if low == "test" or a == "测试" or a == "測試" then CM.Test(); return end
    if low == "off" or a == "关" or a == "关闭" or a == "關" then
        CM.DB().on = false; testState = nil; CM.Hide()
        R.Print(L("术士诅咒监控：已关闭（/gi 诅咒 开 可重新打开）", "Warlock curse monitor: off (/gi curse on to re-enable)"))
        return
    end
    if low == "on" or a == "开" or a == "开启" or a == "開" then
        CM.DB().on = true; testState = nil; CM.Show()
        R.Print(L("术士诅咒监控：已打开", "Warlock curse monitor: on"))
        return
    end
    testState = nil
    CM.Toggle()
end

function CM.AppendSettings()
    if CM.setAdded or not ns.AddSettingItem then return end
    CM.setAdded = true
    ns.AddSettingItem("raid", { type = "check", id = "raid.cm", keys = "术士 诅咒 元素 鲁莽 虚弱 语言 debuff warlock curse",
        text = function() return L("团长监控：术士诅咒 DEBUFF（元素 / 鲁莽 / 虚弱 / 语言，/gi 诅咒 开关）", "Raid leader: Warlock Curse monitor (/gi curse)") end,
        get = function() return CM.On() end,
        set = function(v) CM.DB().on = v and true or false; CM.Zone() end })
    ns.AddSettingItem("raid", { type = "check", id = "raid.cmsnd", indent = 18, keys = "术士 诅咒 音效 warlock curse sound",
        text = function() return L("术士诅咒缺咒音效提醒", "Missing curse warning sound") end,
        get = function() return CM.SoundOn() end,
        set = function(v) CM.DB().sound = v and true or false end })
    ns.AddSettingItem("raid", { type = "button", id = "raid.cmtest", indent = 18, w = 240, keys = "术士 诅咒 模拟 测试 warlock curse test",
        text = function() return L("模拟一次术士诅咒监控", "Test Warlock Curse monitor") end,
        click = function() CM.Test() end })
end

local uiQueued = false
function CM.QueueRefresh()
    if not (ui and ui:IsShown()) then return end
    if not (C_Timer and C_Timer.After) then pcall(CM.RefreshUI); return end
    if uiQueued then return end
    uiQueued = true
    C_Timer.After(0.2, function()
        uiQueued = false
        if ui and ui:IsShown() then pcall(CM.RefreshUI) end
    end)
end

local function onEvent(_, e, a1, a2, a3, a4)
    if e == "CHAT_MSG_ADDON" then CM.OnAddon(a1, a2, a3, a4); return end
    if e == "UNIT_SPELLCAST_SUCCEEDED" then CM.OnCast(a1, a3 or a2); return end
    if e == "PLAYER_ENTERING_WORLD" or e == "ZONE_CHANGED_NEW_AREA" then
        casts = {}; alerted = {}; fightAt = nil; lastTargetGUID = nil
        CM.Zone(); return
    end
    if e == "GROUP_ROSTER_UPDATE" then CM.ScanWarlocks(); if ui and ui:IsShown() then CM.QueueRefresh() end; return end
    if e == "ENCOUNTER_START" then casts = {}; alerted = {}; fightAt = now(); if ui and ui:IsShown() then CM.RefreshUI() end; return end
    if e == "ENCOUNTER_END" then fightAt = nil; alerted = {}; if ui and ui:IsShown() then CM.RefreshUI() end; return end
    if e == "PLAYER_REGEN_DISABLED" then if not fightAt then fightAt = now() end; if ui and ui:IsShown() then CM.RefreshUI() end; return end
    if e == "PLAYER_REGEN_ENABLED" then fightAt = nil; alerted = {}; if ui and ui:IsShown() then CM.RefreshUI() end; return end
    if e == "PLAYER_TARGET_CHANGED" or (e == "UNIT_AURA" and not sec(a1) and (a1 == "target" or a1 == "boss1")) then
        if ui and ui:IsShown() then CM.QueueRefresh() end
    end
end

function CM.Init()
    if CM.inited then return end
    if not ns.db then
        if type(ns.modules) == "table" then table.insert(ns.modules, function() CM.Init() end) end
        return
    end
    CM.inited = true
    local ci = C_ChatInfo
    if ci and ci.RegisterAddonMessagePrefix then pcall(ci.RegisterAddonMessagePrefix, CM.PREFIX)
    elseif RegisterAddonMessagePrefix then pcall(RegisterAddonMessagePrefix, CM.PREFIX) end
    fr = CreateFrame("Frame")
    CM.frame = fr
    API.regEvents(fr, { "PLAYER_ENTERING_WORLD", "ZONE_CHANGED_NEW_AREA", "GROUP_ROSTER_UPDATE",
        "ENCOUNTER_START", "ENCOUNTER_END", "PLAYER_REGEN_DISABLED", "PLAYER_REGEN_ENABLED",
        "PLAYER_TARGET_CHANGED", "UNIT_AURA", "UNIT_SPELLCAST_SUCCEEDED", "CHAT_MSG_ADDON" })
    fr:SetScript("OnEvent", function(self, e, a1, a2, a3, a4) pcall(onEvent, self, e, a1, a2, a3, a4) end)
    CM.AppendSettings()
    CM.Zone()
end

CM.Init()
