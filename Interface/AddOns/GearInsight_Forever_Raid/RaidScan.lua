-- 无限「团本」页签：团队扫描（12-09，HOLD）—— 从 GuildInsight 团队扫描第一批（addon-guild/GuildInsight/RaidScan.lua，b930f3c3c9）移植：
--   扫描 + BUFF 覆盖按职业归责 + 祝福分配 + 合剂药剂食物 + 人员状态 + 阵容缺口 + 灵魂石 + 团队设置 + 一键提醒
-- 用户 12-09：「gins插件，增加 团队扫描功能，看看BUFF全不全，合剂全不全，各种有必要的检查」→「Gearinsight增加团本页签，里面整和团队扫描功能」
--   · 读：团队 / 小队每个人身上的增益（C_UnitAuras / UnitAura）、名单信息（GetRaidRosterInfo）、拾取方式、主坦克标记
--   · 只列「缺什么」：⛔ 不打分、不排名、不查装等（官方团本招募治理公告，见 .claude/memory/reference/wow-forever-raid-recruit-governance-1125.md）
--   · 读不到的（不在视野 / 副本里的加密值 issecretvalue / 一个增益都读不到）一律当「未知」灰色，⛔ 不当「缺」，⛔ 不报错
--   · 刷新：打开时扫一次 + 「扫描」按钮 + UNIT_AURA 等事件合并 1.5 秒刷新一次（只在页面开着、不在战斗时）
--     ⛔ 不建高频 OnUpdate；⛔ 不注册 COMBAT_LOG_EVENT_UNFILTERED（12.0 引擎会被禁用）
--   · 一键提醒：⛔ 默认关（设置里打开才出按钮），⛔ 只在玩家点按钮那一下发；文案 ⛔ 不带插件名（11-13 网易 DD 下架教训）
--   · 和 GuildInsight 的区别只在外壳：ns = 无限的 ns、设置走 ns.RegisterSettings（内核 RaidStub.lua 的「团本」组 + RaidCore.lua 追加细项）、
--     存档 GearInsightForeverDB.raidScan、「同步包这场」= GuildInsight 装着时它的 RaidEv（没装 = 只有导入名单）；判定逻辑 ⛔ 两份一起改
-- 数据表见 RaidScanData.lua；页面见 RaidScanUI.lua；名单对照（J）见 RaidScanRoster.lua
local _, ns = ...; ns = _G.GearInsightForever or ns
local API = ns.Raid.API
local L = function(cn, en) return ns.L(cn, en) end
local C = function(cn, en) return ns.ChatL and ns.ChatL(cn, en) or cn end

local S = {}
ns.RaidScan = S
local D = ns.RaidScanData

S.REFRESH_GAP = 1.5      -- 秒：事件合并刷新
S.WHISPER_CD = 60        -- 秒：同一个人 60 秒内不重复密
S.GROUP_CD = 30          -- 秒：团队频道汇总 30 秒能发一次
S.WHISPER_MAX = 40       -- 一次点击最多密多少人
S.MAX_BYTES = 255

-- ---------- 设置（ns.db.raidScan = GearInsightForeverDB.raidScan，账号级）----------
-- 每项：k = 键；def = 默认；cn / en = 显示；kw = 搜索关键词（设置 → 全部设置 的搜索按 显示文字 + 关键词 匹配）
--   on / remind 两项内核 RaidStub.lua 常驻登记（没加载子插件也能搜、能关）；其余在 RaidCore.lua R.AppendSettings 加载时追加进同一组
S.OPTS = {
    { k = "on", def = true, cn = "团队扫描（团本页签「团队扫描」）", en = "Raid scan (Raids tab)", kw = "扫描 面板 团队 检查 scan raid check" },
    { k = "buffs", def = true, cn = "团队 BUFF 覆盖，按职业归责（缺智力 → 该法师补）", en = "Raid buff coverage with who should buff", kw = "BUFF 增益 耐力 智力 野性 精神 归责" },
    { k = "buff_fort", def = true, sub = "buffs", cn = "　· 耐力（真言术：韧 / 坚韧祷言）", en = "  · Fortitude", kw = "耐力 韧 牧师" },
    { k = "buff_int", def = true, sub = "buffs", cn = "　· 智力（奥术智慧 / 光辉）", en = "  · Intellect", kw = "智力 奥术 法师" },
    { k = "buff_motw", def = true, sub = "buffs", cn = "　· 野性印记 / 赐福", en = "  · Mark of the Wild", kw = "野性 印记 赐福 德鲁伊" },
    { k = "buff_spirit", def = true, sub = "buffs", cn = "　· 精神（神圣之灵 / 精神祷言，天赋）", en = "  · Divine Spirit", kw = "精神 神圣之灵 牧师" },
    { k = "buff_shadow", def = false, sub = "buffs", cn = "　· 暗影防护（默认不算缺，打本前需要再开）", en = "  · Shadow Protection", kw = "暗影 防护 牧师" },
    { k = "bless", def = true, cn = "圣骑士祝福分配（谁刷了哪种、哪个职业漏了）", en = "Paladin blessings", kw = "祝福 圣骑士 王者 力量 智慧" },
    { k = "cons", def = true, cn = "合剂 / 药剂 / 食物（谁没吃、谁快到期）", en = "Flasks / elixirs / food", kw = "合剂 药剂 食物 进食 消耗品 到期" },
    { k = "flaskOnly", def = false, sub = "cons", cn = "　· 必须有合剂（关 = 有合剂或任意一瓶药剂都算）", en = "  · Require a flask", kw = "合剂 药剂" },
    { k = "consWarn", def = 10, sub = "cons", num = { 5, 10, 15, 20, 30 }, cn = "　· 快到期提醒线（分钟）", en = "  · Expiring warning (min)", kw = "到期 分钟 提醒" },
    { k = "status", def = true, cn = "人员状态（离线 / 死亡 / 暂离 / 不在本图 / 不到 60 级）", en = "Member status", kw = "离线 死亡 暂离 地图 等级 状态" },
    { k = "comp", def = true, cn = "阵容缺口（坦克 / 治疗 / 输出人数 + 缺哪个职业）", en = "Composition", kw = "阵容 坦克 治疗 输出 职业 缺口" },
    { k = "ss", def = true, cn = "灵魂石（谁身上有、术士够不够）", en = "Soulstones", kw = "灵魂石 术士" },
    { k = "setup", def = true, cn = "团队设置（拾取方式 / 助理 / 主坦克标记）", en = "Raid setup (loot / assists / main tanks)", kw = "拾取 队长分配 助理 主坦克 设置" },
    { k = "remind", def = false, cn = "一键提醒按钮：密缺东西的人 / 团队频道发汇总（默认关，只在你点时发）", en = "Reminder buttons (off by default; only when you click)", kw = "提醒 密语 团队频道 汇总 发言" },
    { k = "roster", def = true, cn = "名单对照：排团名单 / 导入名单（报名没来 · 来了没报名 · 替补）", en = "Roster check vs raid plan", kw = "名单 排团 报名 替补 导入 对照" },
    { k = "rosterAlert", def = true, sub = "roster", cn = "　· 名单里的人上线时提示我（只在本地聊天框，不发言）", en = "  · Tell me when listed players log in (local only)", kw = "上线 提示 监控 在线" },
    { k = "rosterInvite", def = true, sub = "roster", cn = "　· 名单一键邀请 / 单个邀请按钮", en = "  · Invite buttons", kw = "邀请 一键 拉人" },
}

function S.DB()
    local db = ns.db or {}
    db.raidScan = type(db.raidScan) == "table" and db.raidScan or {}
    local s = db.raidScan
    for _, o in ipairs(S.OPTS) do if s[o.k] == nil then s[o.k] = o.def end end
    s.wsent = type(s.wsent) == "table" and s.wsent or {}
    return s
end
function S.Opt(k)
    local s = S.DB()
    if k ~= "on" and not s.on then return false end
    for _, o in ipairs(S.OPTS) do
        if o.k == k and o.sub and not s[o.sub] then return false end
    end
    return s[k]
end
function S.Set(k, v) S.DB()[k] = v end
function S.Available() return true end   -- 无限插件只跑在无限客户端
-- 设置搜索：显示文字 + 关键词里含 q（不分大小写，只改 ASCII）
local function low(s) return (tostring(s or ""):gsub("[A-Z]", function(ch) return string.char(ch:byte() + 32) end)) end
function S.SearchOpts(q)
    q = low(q):gsub("^[ \t]+", ""):gsub("[ \t]+$", "")
    local out = {}
    for _, o in ipairs(S.OPTS) do
        if q == "" or low(o.cn .. " " .. o.en .. " " .. (o.kw or "")):find(q, 1, true) then out[#out + 1] = o end
    end
    return out
end

-- ---------- 小工具 ----------
local function secret(v) return v ~= nil and issecretvalue ~= nil and issecretvalue(v) or false end
local function clean(v) if v == nil or secret(v) then return nil end return v end
local function ask(f, ...)
    if type(f) ~= "function" then return nil end
    local ok, a, b, c, d, e, g, h, i, j, k, l = pcall(f, ...)
    if not ok then return nil end
    return a, b, c, d, e, g, h, i, j, k, l
end
local function gt() return (GetTime and GetTime()) or 0 end
local function short(n) n = tostring(n or ""); return (n:gsub("%-[^%-]*$", "")) end
S.Short = short
-- 名字比对口径（同 RaidEvent.R.Key）：去「-服务器」、去空白、ASCII 小写（⛔ 别用 lower()，会改坏中文）
function S.Key(n) return low((short(n):gsub("[ \t]", ""))) end
-- 「名 姓」的名
function S.First(n) return (short(n):match("^([^ ]+)") or short(n)) end
function S.ClsName(file) return L(D.CLASS_CN[file or ""] or (file or "?"), D.CLASS_EN[file or ""] or (file or "?")) end
local function chatCls(file) return C(D.CLASS_CN[file or ""] or (file or "?"), D.CLASS_EN[file or ""] or (file or "?")) end
function S.Color(file) return D.CLASS_HEX[file or ""] or "cccccc" end
local function join(list, max, sep)
    sep = sep or L("、", ", ")
    max = max or 8
    local out = {}
    for i = 1, math.min(#list, max) do out[i] = list[i] end
    local s = table.concat(out, sep)
    if #list > max then s = s .. string.format(L(" 等 %d 人", " +%d"), #list) end
    return s
end
S.Join = join
function S.MMSS(sec)
    sec = math.max(0, math.floor((tonumber(sec) or 0) + 0.5))
    if sec >= 3600 then return string.format("%d:%02d:%02d", math.floor(sec / 3600), math.floor(sec % 3600 / 60), sec % 60) end
    return string.format("%d:%02d", math.floor(sec / 60), sec % 60)
end

-- ---------- 读队伍 ----------
-- 一个人：{ unit, name（显示用，去服务器）, full（密语 / 邀请用：GetUnitName(u, true)，「名 姓」）, key, cls, lv, group, online, dead, afk, zone, rank, mt, ml, me }
function S.Units()
    local out = {}
    local inRaid = API.inRaid()
    if inRaid and GetRaidRosterInfo then
        local n = tonumber(clean(ask(GetNumGroupMembers))) or 0
        for i = 1, math.min(n, 40) do
            local name, rank, subgroup, level, _, file, zone, online, dead, role, isML = ask(GetRaidRosterInfo, i)
            name = clean(name)
            if type(name) == "string" and name ~= "" then
                out[#out + 1] = { unit = "raid" .. i, index = i, rname = name, rank = tonumber(clean(rank)) or 0, group = tonumber(clean(subgroup)) or 1,
                    lv = tonumber(clean(level)) or 0, cls = clean(file), zone = clean(zone), online = clean(online) and true or false,
                    dead = clean(dead) and true or false, mt = clean(role) == "MAINTANK", ml = clean(isML) and true or false }
            end
        end
    else
        local list = { "player" }
        if API.inGroup() then for i = 1, 4 do list[#list + 1] = "party" .. i end end
        for _, u in ipairs(list) do
            if u == "player" or clean(ask(UnitExists, u)) then
                out[#out + 1] = { unit = u, group = 1, rank = (clean(ask(UnitIsGroupLeader, u)) and 2) or 0 }
            end
        end
    end
    for _, m in ipairs(out) do
        local u = m.unit
        local n = clean(ask(UnitName, u))
        local full = clean(ask(GetUnitName, u, true))
        m.name = short(type(n) == "string" and n ~= "" and n or m.rname or "?")
        -- 11-25 教训：《无限》角色名是「名 姓」，UnitName 只回名 → 密语 / 邀请用全名
        m.full = short(type(full) == "string" and full ~= "" and full or m.rname or m.name)
        if m.rname and #short(m.rname) > #m.full then m.full = short(m.rname) end
        m.key = S.Key(m.full)
        m.me = u == "player" or clean(ask(UnitIsUnit, u, "player")) and true or false
        if not m.cls then local _, f = ask(UnitClass, u); m.cls = clean(f) end
        if (m.lv or 0) <= 0 then m.lv = tonumber(clean(ask(UnitLevel, u))) or 0 end
        if m.online == nil then
            local c = clean(ask(UnitIsConnected, u))
            m.online = m.me or c ~= false   -- 读不到（nil / 加密）当在线，光环那边再判「未知」
        end
        if m.dead == nil or not m.dead then m.dead = m.dead or (clean(ask(UnitIsDeadOrGhost, u)) and true or false) end
        m.afk = clean(ask(UnitIsAFK, u)) and true or false
        if not m.mt and GetPartyAssignment then m.mt = clean(ask(GetPartyAssignment, "MAINTANK", u)) and true or false end
        m.role = clean(ask(UnitGroupRolesAssigned, u))
    end
    return out
end

-- 读一格光环：nil = 没了；"secret" = 加密 / 读不到；否则 { sid, name, exp, src }
local function auraAt(u, i)
    if C_UnitAuras and C_UnitAuras.GetAuraDataByIndex then
        local ok, a = pcall(C_UnitAuras.GetAuraDataByIndex, u, i, "HELPFUL")
        if not ok or a == nil then return nil end
        if secret(a) or type(a) ~= "table" then return "secret" end
        local name, sid = a.name, a.spellId
        if secret(name) or secret(sid) then return "secret" end
        if name == nil and sid == nil then return "secret" end
        local src = clean(a.sourceUnit)
        return { name = name, sid = tonumber(sid), exp = tonumber(clean(a.expirationTime)), src = src }
    end
    local f = UnitAura or UnitBuff
    if not f then return nil end
    local ok, name, _, _, _, _, exp, src, _, _, sid = pcall(f, u, i, UnitAura and "HELPFUL" or nil)
    if not ok then return nil end
    if secret(name) or secret(sid) then return "secret" end
    if name == nil then return nil end
    return { name = name, sid = tonumber(sid), exp = tonumber(clean(exp)), src = clean(src) }
end

-- 这个人身上认得的增益 → m.has = { buff = {k → a}, bless = { {k, a, by} }, flask, elixir = {}, food, ss }；读不到 → m.unknown = 原因
function S.ReadAuras(m)
    m.has = { buff = {}, bless = {}, elixir = {} }
    if not m.online then m.unknown = "offline"; return m end
    if m.dead then m.unknown = "dead"; return m end
    if not m.me then
        local vis = ask(UnitIsVisible, m.unit)
        if vis ~= nil and not secret(vis) and not vis then m.unknown = "far"; return m end
    end
    local now, any = gt(), false
    for i = 1, 40 do
        local a = auraAt(m.unit, i)
        if a == nil then break end
        if a == "secret" then m.unknown = "secret"; return m end
        any = true
        local c = D.Classify(a.sid, a.name)
        if c then
            a.left = (a.exp and a.exp > 0) and (a.exp - now) or nil
            if c.kind == "buff" then m.has.buff[c.k] = a
            elseif c.kind == "bless" then
                local by = a.src and clean(ask(UnitName, a.src)) or nil
                m.has.bless[#m.has.bless + 1] = { k = c.k, a = a, by = by and short(by) or nil }
            elseif c.kind == "flask" then m.has.flask = a
            elseif c.kind == "elixir" then m.has.elixir[#m.has.elixir + 1] = a
            elseif c.kind == "food" then m.has.food = a
            elseif c.kind == "ss" then m.has.ss = a end
        end
    end
    -- 11-25《无限》BuffCheck 实测：这个客户端别人身上的增益有时整张读成空表（刚进视野 / 战斗中）→ 一个都没有 = 读不到，不是「全缺」
    if not any then m.unknown = "empty" end
    return m
end

function S.Members()
    local list = S.Units()
    for _, m in ipairs(list) do S.ReadAuras(m) end
    return list
end

-- ---------- 判定（纯逻辑：拆出来方便离线测试）----------
local function needsBuff(t, m)
    if t.mana and D.NO_MANA[m.cls or ""] then return false end
    return true
end
local function blessUseful(k, m)
    if k == "wis" then return not D.NO_MANA[m.cls or ""] end
    if k == "might" then return D.MELEE[m.cls or ""] and true or false end
    return true
end
local function readable(m) return m.online and not m.dead and not m.unknown end

-- 职责：团队职责 → 报名名单的安排 → 主坦克标记 → 按职业粗分（标「估」）
local ROLE_MAP = { TANK = "tank", HEALER = "heal", DAMAGER = "dps" }
local CLASS_GUESS = { PRIEST = "heal", PALADIN = "heal", SHAMAN = "heal", DRUID = "heal", MAGE = "dps", WARLOCK = "dps", ROGUE = "dps", HUNTER = "dps", WARRIOR = "dps" }
function S.RoleOf(m, plan)
    if ROLE_MAP[m.role or ""] then return ROLE_MAP[m.role], false end
    local p = plan and plan[m.key]
    if p and (p == "tank" or p == "heal" or p == "dps") then return p, false end
    if m.mt then return "tank", false end
    return CLASS_GUESS[m.cls or ""] or "dps", true
end

-- 报名名单里的职责（同步包这场的 ppl）：key → r
local function planRoles()
    local R = ns.Raid.Ev()   -- GuildInsight 装着时它的排团 / 报名同步包
    if not (R and R.Pick) then return nil end
    local ok, ev = pcall(R.Pick)
    if not ok or type(ev) ~= "table" or type(ev.ppl) ~= "table" then return nil end
    local out = {}
    for _, p in ipairs(ev.ppl) do out[S.Key(p.n)] = p.r end
    return out, ev
end

-- 团队设置：拾取方式 / 队长分配是谁 / 品质门槛 / 团长 / 助理 / 主坦克
local LOOT_CN = { freeforall = { "自由拾取", "Free for all" }, roundrobin = { "轮流拾取", "Round robin" }, master = { "队长分配", "Master looter" },
    group = { "队伍拾取", "Group loot" }, needbeforegreed = { "需求优先", "Need before greed" }, personalloot = { "个人拾取", "Personal" } }
function S.Setup(members)
    local r = { assists = {}, mts = {} }
    local method, pm, rm = ask(GetLootMethod)
    if C_PartyInfo and C_PartyInfo.GetLootMethod and not method then method, pm, rm = ask(C_PartyInfo.GetLootMethod) end
    method = clean(method)
    if type(method) == "number" then method = ({ [0] = "freeforall", [1] = "roundrobin", [2] = "master", [3] = "group", [4] = "needbeforegreed", [5] = "personalloot" })[method] end
    r.method = method
    if method == "master" then
        local idx = tonumber(clean(rm))
        for _, m in ipairs(members) do
            if (idx and m.index == idx) or m.ml then r.ml = m.name end
        end
        if not r.ml and tonumber(clean(pm)) == 0 then r.ml = API.me and short(API.me()) or nil end
    end
    r.threshold = tonumber(clean(ask(GetLootThreshold)))
    for _, m in ipairs(members) do
        if m.rank == 2 then r.leader = m.name elseif m.rank == 1 then r.assists[#r.assists + 1] = m.name end
        if m.mt then r.mts[#r.mts + 1] = m.name end
    end
    return r
end
function S.LootName(method)
    local x = LOOT_CN[method or ""]
    return x and L(x[1], x[2]) or (method or L("未知", "unknown"))
end

-- 主判定：members → 报告（各子项按设置开关算；关掉的不出）
function S.Analyze(members, opt)
    opt = opt or S.Opt
    local rep = { members = members, lines = {}, n = #members, byKey = {} }
    local provider = {}   -- 职业 → 在线能给的人
    for _, m in ipairs(members) do
        rep.byKey[m.key] = m
        m.miss, m.warn, m.tags = {}, {}, {}
        if m.online and m.cls then provider[m.cls] = provider[m.cls] or {}; table.insert(provider[m.cls], m.name) end
    end
    rep.provider = provider
    local warnSec = (tonumber(opt("consWarn")) or 10) * 60

    -- E 人员状态
    if opt("status") then
        local st = { offline = {}, dead = {}, afk = {}, away = {}, low = {}, far = {} }
        local myZone = clean(ask(GetRealZoneText)) or API.zoneName()
        for _, m in ipairs(members) do
            if not m.online then st.offline[#st.offline + 1] = m.name; m.miss[#m.miss + 1] = L("离线", "offline")
            else
                if m.dead then st.dead[#st.dead + 1] = m.name; m.miss[#m.miss + 1] = L("死亡", "dead") end
                if m.afk then st.afk[#st.afk + 1] = m.name; m.warn[#m.warn + 1] = L("暂离", "AFK") end
                if m.zone and myZone and myZone ~= "" and m.zone ~= myZone and not m.me then
                    st.away[#st.away + 1] = m.name; m.warn[#m.warn + 1] = L("不在本图", "elsewhere")
                elseif m.unknown == "far" then
                    st.far[#st.far + 1] = m.name
                end
                if (m.lv or 0) > 0 and m.lv < 60 then st.low[#st.low + 1] = m.name .. "(" .. m.lv .. ")"; m.warn[#m.warn + 1] = string.format(L("%d 级", "lv %d"), m.lv) end
            end
        end
        rep.status = st
    end

    -- B 团队 BUFF 覆盖 + 按职业归责
    if opt("buffs") then
        rep.buffs = {}
        for _, t in ipairs(D.BUFFS) do
            if opt("buff_" .. t.k) then
                local miss, seen, unk = {}, false, 0
                for _, m in ipairs(members) do
                    if m.has and m.has.buff[t.k] then seen = true end
                end
                for _, m in ipairs(members) do
                    if needsBuff(t, m) then
                        if readable(m) then
                            if not m.has.buff[t.k] then miss[#miss + 1] = m end
                        elseif m.online and not m.dead then unk = unk + 1 end
                    end
                end
                local who = provider[t.cls] or {}
                local row = { t = t, miss = miss, who = who, unk = unk }
                if t.talent and not seen then
                    row.skip = true   -- 天赋法术：团里没人身上有 = 可能没人点这个天赋 → 只提示、不算缺
                else
                    for _, m in ipairs(miss) do m.miss[#m.miss + 1] = L(t.cn, t.en) end
                end
                rep.buffs[#rep.buffs + 1] = row
            end
        end
    end

    -- C 圣骑士祝福分配
    if opt("bless") then
        local pals = provider.PALADIN or {}
        local byPal, kingsSeen = {}, false
        for _, n in ipairs(pals) do byPal[n] = {} end
        for _, m in ipairs(members) do
            for _, b in ipairs(m.has and m.has.bless or {}) do
                if b.k == "kings" then kingsSeen = true end
                local by = b.by or L("未知", "?")
                byPal[by] = byPal[by] or {}
                byPal[by][b.k] = (byPal[by][b.k] or 0) + 1
            end
        end
        local byCls = {}
        local P = #pals
        for _, m in ipairs(members) do
            if readable(m) and P > 0 then
                local have = {}
                for _, b in ipairs(m.has.bless) do have[b.k] = true end
                local useful = {}
                for _, bt in ipairs(D.BLESS) do
                    if blessUseful(bt.k, m) and (bt.k ~= "kings" or kingsSeen) then useful[#useful + 1] = bt.k end
                end
                local cnt = 0
                for _ in pairs(have) do cnt = cnt + 1 end
                local want = math.min(P, #useful)
                if cnt < want then
                    local c = byCls[m.cls or "?"] or { n = 0, lack = {}, who = {} }
                    byCls[m.cls or "?"] = c
                    c.n = c.n + 1; c.who[#c.who + 1] = m.name
                    for _, k in ipairs(useful) do if not have[k] then c.lack[k] = (c.lack[k] or 0) + 1 end end
                    m.miss[#m.miss + 1] = L("祝福", "blessing")
                end
            end
        end
        rep.bless = { pals = pals, byPal = byPal, byCls = byCls, kings = kingsSeen }
    end

    -- D 合剂 / 药剂 / 食物
    if opt("cons") then
        local c = { noFood = {}, noFlask = {}, soon = {}, unk = 0 }
        local flaskOnly = opt("flaskOnly")
        for _, m in ipairs(members) do
            if readable(m) then
                local h = m.has
                if not h.food then c.noFood[#c.noFood + 1] = m.name; m.miss[#m.miss + 1] = L("食物", "food") end
                local ok = h.flask ~= nil or (not flaskOnly and #h.elixir > 0)
                if not ok then c.noFlask[#c.noFlask + 1] = m.name; m.miss[#m.miss + 1] = flaskOnly and L("合剂", "flask") or L("合剂/药剂", "flask/elixir") end
                local function chk(a, what)
                    if a and a.left and a.left > 0 and a.left < warnSec then
                        c.soon[#c.soon + 1] = { name = m.name, what = what, left = a.left }
                        m.warn[#m.warn + 1] = what .. " " .. S.MMSS(a.left)
                    end
                end
                chk(h.flask, L("合剂", "flask"))
                for _, e in ipairs(h.elixir) do chk(e, L("药剂", "elixir")) end
                chk(h.food, L("食物", "food"))
            elseif m.online and not m.dead then c.unk = c.unk + 1 end
        end
        table.sort(c.soon, function(a, b) return a.left < b.left end)
        rep.cons = c
    end

    -- F 阵容缺口
    if opt("comp") then
        local plan = planRoles()
        local cnt, est, classes = { tank = 0, heal = 0, dps = 0 }, false, {}
        for _, m in ipairs(members) do
            local r, e = S.RoleOf(m, plan)
            m.r = r
            cnt[r] = cnt[r] + 1
            if e then est = true; m.rEst = true end
            if m.cls then classes[m.cls] = (classes[m.cls] or 0) + 1 end
        end
        local noCls = {}
        for _, k in ipairs(D.KEY_CLASSES) do if not classes[k] then noCls[#noCls + 1] = k end end
        rep.comp = { cnt = cnt, est = est, classes = classes, noCls = noCls }
    end

    -- G 灵魂石
    if opt("ss") then
        local holders = {}
        for _, m in ipairs(members) do
            if m.has and m.has.ss then holders[#holders + 1] = { name = m.name, left = m.has.ss.left } end
        end
        rep.ss = { holders = holders, locks = provider.WARLOCK or {} }
    end

    -- H 团队设置
    if opt("setup") then rep.setup = S.Setup(members) end

    -- 每人颜色：红 = 缺东西 / 离线 / 死亡；黄 = 快到期 / 暂离 / 不在本图 / 不到 60；绿 = 齐了；灰 = 读不到
    for _, m in ipairs(members) do
        if #m.miss > 0 then m.color = "red"
        elseif m.unknown and m.online and not m.dead then m.color = "gray"
        elseif #m.warn > 0 then m.color = "yellow"
        else m.color = "green" end
    end
    S.BuildLines(rep)
    return rep
end

-- ---------- 报告文字（页面下半截 + 团队频道汇总共用）----------
local function provText(t, who, chat)
    local cls = chat and chatCls(t.cls) or S.ClsName(t.cls)
    if #who == 0 then return chat and C("团里没有" .. D.CLASS_CN[t.cls], "no " .. D.CLASS_EN[t.cls]) or string.format(L("团里没有%s", "no %s"), cls) end
    return string.format(chat and C("%s %s 补", "%s %s") or L("%s %s 补", "%s %s"), cls, table.concat(who, chat and C("、", ", ") or L("、", ", ")))
end
S.ProvText = provText

function S.BuildLines(rep)
    local out = {}
    local function add(t, kind) out[#out + 1] = { t, kind or "info" } end
    if rep.n == 0 then rep.lines = out; return out end
    if rep.buffs then
        for _, row in ipairs(rep.buffs) do
            local t = row.t
            if row.skip then
                add(string.format(L("|cff999999%s：团里没人身上有（天赋法术，可能没人点）|r", "|cff999999%s: nobody has it (talent)|r"), L(t.cn, t.en)), "buff")
            elseif #row.miss > 0 then
                local names = {}
                for _, m in ipairs(row.miss) do names[#names + 1] = m.name end
                add(string.format(L("|cffff6060缺%s %d 人|r → %s  |cff999999(%s)|r", "|cffff6060No %s: %d|r → %s  |cff999999(%s)|r"),
                    L(t.cn, t.en), #row.miss, provText(t, row.who), join(names, 6)), "buff")
            else
                add(string.format(L("|cff33ff99%s 齐了|r", "|cff33ff99%s: all set|r"), L(t.cn, t.en)) .. (row.unk > 0 and string.format(L("  |cff999999（%d 人读不到）|r", "  |cff999999(%d unknown)|r"), row.unk) or ""), "ok")
            end
        end
    end
    if rep.bless then
        local b = rep.bless
        if #b.pals == 0 then add(L("|cff999999祝福：团里没有圣骑士|r", "|cff999999Blessings: no paladin|r"), "bless")
        else
            local parts = {}
            for _, p in ipairs(b.pals) do
                local kinds = {}
                for _, bt in ipairs(D.BLESS) do
                    local n = b.byPal[p] and b.byPal[p][bt.k]
                    if n then kinds[#kinds + 1] = L(bt.cn, bt.en) .. "×" .. n end
                end
                parts[#parts + 1] = "|cff" .. S.Color("PALADIN") .. p .. "|r " .. (#kinds > 0 and table.concat(kinds, " ") or L("|cffff6060还没刷|r", "|cffff6060none yet|r"))
            end
            add(string.format(L("祝福：圣骑士 %d 人 · ", "Blessings: %d paladins · "), #b.pals) .. table.concat(parts, "   "), "bless")
            local cls = {}
            for c in pairs(b.byCls) do cls[#cls + 1] = c end
            table.sort(cls)
            for _, c in ipairs(cls) do
                local x = b.byCls[c]
                local lack = {}
                for _, bt in ipairs(D.BLESS) do if x.lack[bt.k] then lack[#lack + 1] = L(bt.cn, bt.en) .. "×" .. x.lack[bt.k] end end
                add(string.format(L("  |cff%s%s|r %d 人少祝福：缺 %s  |cff999999(%s)|r", "  |cff%s%s|r %d short: %s  |cff999999(%s)|r"),
                    S.Color(c), S.ClsName(c), x.n, table.concat(lack, " "), join(x.who, 5)), "bless")
            end
            if not b.kings then add(L("  |cff999999王者祝福：团里没人身上有（天赋，可能没人点）|r", "  |cff999999Kings: nobody has it (talent)|r"), "bless") end
        end
    end
    if rep.cons then
        local c = rep.cons
        if #c.noFlask > 0 then add(string.format(L("|cffff6060没合剂/药剂 %d 人|r  %s", "|cffff6060No flask/elixir: %d|r  %s"), #c.noFlask, join(c.noFlask, 10)), "cons") end
        if #c.noFood > 0 then add(string.format(L("|cffff6060没吃食物 %d 人|r  %s", "|cffff6060No food buff: %d|r  %s"), #c.noFood, join(c.noFood, 10)), "cons") end
        if #c.soon > 0 then
            local parts = {}
            for i = 1, math.min(8, #c.soon) do local x = c.soon[i]; parts[#parts + 1] = x.name .. " " .. x.what .. " " .. S.MMSS(x.left) end
            add(string.format(L("|cffffd200快到期 %d 项|r  %s", "|cffffd200Expiring: %d|r  %s"), #c.soon, table.concat(parts, "  ")), "cons")
        end
        if #c.noFlask == 0 and #c.noFood == 0 and #c.soon == 0 then add(L("|cff33ff99合剂 / 药剂 / 食物 齐了|r", "|cff33ff99Consumables all set|r"), "ok") end
    end
    if rep.ss then
        local s = rep.ss
        local hold = {}
        for _, h in ipairs(s.holders) do hold[#hold + 1] = h.name .. (h.left and (" " .. S.MMSS(h.left)) or "") end
        local t = string.format(L("灵魂石 %d 个%s · 术士 %d 人", "Soulstones %d%s · warlocks %d"), #s.holders, #hold > 0 and ("（" .. table.concat(hold, "、") .. "）") or "", #s.locks)
        if #s.locks == 0 then t = t .. L("  |cff999999团里没有术士|r", "  |cff999999no warlock|r")
        elseif #s.holders < #s.locks then t = t .. string.format(L("  |cffffd200还能再放 %d 个 → 术士 %s（建议放治疗身上）|r", "  |cffffd200%d more → %s|r"), #s.locks - #s.holders, table.concat(s.locks, "、")) end
        add(t, "ss")
    end
    if rep.comp then
        local c = rep.comp
        local t = string.format(L("阵容：坦克 %d · 治疗 %d · 输出 %d", "Comp: tank %d · heal %d · dps %d"), c.cnt.tank, c.cnt.heal, c.cnt.dps)
        if c.est then t = t .. L("  |cff999999（有人按职业估）|r", "  |cff999999(some guessed by class)|r") end
        if #c.noCls > 0 then
            local n = {}
            for _, k in ipairs(c.noCls) do n[#n + 1] = S.ClsName(k) end
            t = t .. L("   |cffff9900没有：", "   |cffff9900missing: ") .. table.concat(n, "、") .. "|r"
        end
        add(t, "comp")
    end
    if rep.status then
        local s = rep.status
        local parts = {}
        local function p(list, cn, en) if #list > 0 then parts[#parts + 1] = string.format("%s %d（%s）", L(cn, en), #list, join(list, 5)) end end
        p(s.offline, "离线", "offline"); p(s.dead, "死亡", "dead"); p(s.afk, "暂离", "AFK"); p(s.away, "不在本图", "elsewhere"); p(s.low, "不到 60 级", "below 60")
        if #s.far > 0 then parts[#parts + 1] = string.format(L("|cff999999太远读不到 %d|r", "|cff999999too far %d|r"), #s.far) end
        add(#parts > 0 and (L("人员：", "Members: ") .. table.concat(parts, "  ")) or L("|cff33ff99人员：都在线、都活着|r", "|cff33ff99Members: all here|r"), "status")
    end
    if rep.setup then
        local s = rep.setup
        local t = L("设置：拾取 ", "Setup: loot ") .. S.LootName(s.method)
        if s.method == "master" then t = t .. "（" .. (s.ml or L("分配人未知", "?")) .. "）" end
        if s.threshold then
            local q = _G and _G["ITEM_QUALITY" .. s.threshold .. "_DESC"]
            t = t .. L(" · 门槛 ", " · threshold ") .. (q or tostring(s.threshold))
        end
        t = t .. L(" · 团长 ", " · leader ") .. (s.leader or "-")
        t = t .. L(" · 助理 ", " · assists ") .. (#s.assists > 0 and join(s.assists, 6) or L("|cffffd200没有|r", "|cffffd200none|r"))
        t = t .. L(" · 主坦克 ", " · MT ") .. (#s.mts > 0 and join(s.mts, 4) or L("|cffffd200没标|r", "|cffffd200none|r"))
        add(t, "setup")
    end
    rep.lines = out
    return out
end

-- 顶部汇总一行
function S.Summary(rep)
    local n, red, yel, gray, green = rep.n, 0, 0, 0, 0
    for _, m in ipairs(rep.members) do
        if m.color == "red" then red = red + 1 elseif m.color == "yellow" then yel = yel + 1 elseif m.color == "gray" then gray = gray + 1 else green = green + 1 end
    end
    return string.format(L("%s %d 人：|cff33ff99齐 %d|r · |cffff6060缺 %d|r · |cffffd200注意 %d|r · |cff999999读不到 %d|r",
        "%s %d: |cff33ff99ok %d|r · |cffff6060missing %d|r · |cffffd200warn %d|r · |cff999999unknown %d|r"),
        API.inRaid() and L("团队", "Raid") or L("小队", "Party"), n, green, red, yel, gray)
end

-- ---------- 扫描 ----------
function S.Scan()
    if not API.inGroup() then S.last = { members = {}, n = 0, lines = {}, solo = true }; return S.last end
    S.last = S.Analyze(S.Members())
    S.last.at = gt()
    S.last.combat = API.inCombat()
    return S.last
end

-- ---------- I 一键提醒（⛔ 默认关；只在玩家点按钮的那一下调；文案不带插件名）----------
function S.WhisperText(m)
    local parts = {}
    for _, x in ipairs(m.miss or {}) do
        if x ~= L("离线", "offline") and x ~= L("死亡", "dead") then parts[#parts + 1] = x end
    end
    if #parts == 0 then return nil end
    -- 界面文字是 L()，对外说话要 ChatL：按同一份中文重新取
    local map = { [L("耐力", "Stamina")] = C("耐力", "Stamina"), [L("智力", "Intellect")] = C("智力", "Intellect"), [L("野性印记", "Mark of the Wild")] = C("野性印记", "Mark of the Wild"),
        [L("精神", "Spirit")] = C("精神", "Spirit"), [L("暗影防护", "Shadow Prot.")] = C("暗影防护", "Shadow Protection"), [L("祝福", "blessing")] = C("祝福", "blessing"),
        [L("食物", "food")] = C("食物", "food"), [L("合剂", "flask")] = C("合剂", "flask"), [L("合剂/药剂", "flask/elixir")] = C("合剂/药剂", "flask/elixir") }
    for i, x in ipairs(parts) do parts[i] = map[x] or x end
    return C("你缺：", "You're missing: ") .. table.concat(parts, C("、", ", "))
end

function S.WhisperMissing(rep)
    local res = { sent = 0, skipped = 0 }
    if not S.Opt("remind") then res.why = "off"; return res end
    rep = rep or S.last
    if not rep then res.why = "noscan"; return res end
    local d, now = S.DB(), API.now()
    for _, m in ipairs(rep.members or {}) do
        if res.sent >= S.WHISPER_MAX then break end
        local txt = (m.online and not m.me) and S.WhisperText(m) or nil
        if txt then
            if now - (tonumber(d.wsent[m.key]) or 0) < S.WHISPER_CD then res.skipped = res.skipped + 1
            elseif API.whisper(m.full, txt) then res.sent = res.sent + 1; d.wsent[m.key] = now end
        end
    end
    return res
end

-- 团队频道汇总：「缺智力 6 人 → 法师 甲 补；没合剂 3 人；…」（按 255 字节切段）
function S.GroupText(rep)
    rep = rep or S.last
    local parts = {}
    if rep and rep.buffs then
        for _, row in ipairs(rep.buffs) do
            if not row.skip and #row.miss > 0 then
                parts[#parts + 1] = string.format(C("缺%s %d 人 → %s", "No %s: %d → %s"), C(row.t.cn, row.t.en), #row.miss, provText(row.t, row.who, true))
            end
        end
    end
    if rep and rep.bless then
        for c, x in pairs(rep.bless.byCls) do
            parts[#parts + 1] = string.format(C("%s %d 人少祝福", "%s: %d short on blessings"), chatCls(c), x.n)
        end
    end
    if rep and rep.cons then
        if #rep.cons.noFlask > 0 then parts[#parts + 1] = string.format(C("没合剂/药剂 %d 人", "No flask/elixir: %d"), #rep.cons.noFlask) end
        if #rep.cons.noFood > 0 then parts[#parts + 1] = string.format(C("没吃食物 %d 人", "No food buff: %d"), #rep.cons.noFood) end
    end
    if #parts == 0 then return {} end
    local out, cur = {}, ""
    local sep = C("；", "; ")
    for _, p in ipairs(parts) do
        local nxt = cur == "" and p or (cur .. sep .. p)
        if #nxt > S.MAX_BYTES then if cur ~= "" then out[#out + 1] = cur end; cur = p else cur = nxt end
    end
    if cur ~= "" then out[#out + 1] = cur end
    return out
end

function S.PostGroup(rep)
    if not S.Opt("remind") then return false, "off" end
    if not API.inGroup() then return false, "nogroup" end
    local d, now = S.DB(), API.now()
    if now - (tonumber(d.gsent) or 0) < S.GROUP_CD then return false, "cd", S.GROUP_CD - (now - (tonumber(d.gsent) or 0)) end
    local msgs = S.GroupText(rep)
    if #msgs == 0 then return false, "nothing" end
    local ch = API.inRaid() and "RAID" or "PARTY"
    for _, msg in ipairs(msgs) do pcall(SendChatMessage, msg, ch) end
    d.gsent = now
    return true, #msgs
end

-- ---------- 刷新调度（事件合并；⛔ 不建 OnUpdate；⛔ 不注册战斗日志）----------
local pending = false
function S.RefreshSoon()
    if not (S.UI and S.UI.IsShown and S.UI.IsShown()) then S.dirty = true; return end
    if API.inCombat() then S.dirty = true; return end   -- 战斗中不读（别人的增益多半是加密值），脱战再刷
    if pending then return end
    pending = true
    local function run() pending = false; S.Scan(); if S.UI and S.UI.Refresh then S.UI.Refresh() end end
    if C_Timer and C_Timer.After then C_Timer.After(S.REFRESH_GAP, run) else run() end
end

local EVENTS = { "GROUP_ROSTER_UPDATE", "UNIT_AURA", "PLAYER_REGEN_ENABLED", "PLAYER_FLAGS_CHANGED", "UNIT_CONNECTION", "PARTY_LOOT_METHOD_CHANGED", "ZONE_CHANGED_NEW_AREA", "PARTY_LEADER_CHANGED" }
S.EVENTS = EVENTS
function S.OnEvent(ev, unit)
    if ev == "UNIT_AURA" and type(unit) == "string" and not (unit == "player" or unit:find("^raid") or unit:find("^party")) then return end
    if ev == "PLAYER_REGEN_ENABLED" and not S.dirty then return end
    S.RefreshSoon()
end

function S.Init()
    if not S.Available() then return end
    S.DB()
    local fr = CreateFrame("Frame")
    S.frame = fr
    API.regEvents(fr, EVENTS)
    fr:SetScript("OnEvent", function(_, ev, a) pcall(S.OnEvent, ev, a) end)
end
