-- HOLD：12-16 用户截图「固定团」页（只写「同步包里还没有组团数据」）：「这里把我当前的团写上」
--   「临时团 / 固定团」页面顶部加一块「我当前的团」：我在 / 我申请 / 我带的固定团（含外会挂靠团）+ 临时团（任何公会）：
--   团名、公会、团长、我的职责、成员名单、下次活动时间、状态（已通过 / 申请中 / 我是团长）。
-- 数据（插件不联网）：更新器写进 GuildInsight/GuildSync.lua 的 GuildInsightSync.fvgroups.mine（服务端 wow_guild_addon_groups.mine，
--   账号 = 更新器扫码登录的账号，和网页「组团」绑定角色的是同一个账号）。mine.chars = 账号绑定的角色 → 判断当前角色绑没绑。
-- ⛔ 治理红线（11-25）：不显示装等 / 装备 / 评分，不排序打分；别人的联系方式一律不显示；外会团没通过不显示成员名单（服务端就不下发）。
-- 只包一层 GuildRaidPages 的 RP.Build（不改那个已发版文件）；本文件剔掉（HOLD）= 页面原样。设置 → 公会 能关（ns.db.ui.myGroupsOff）。
local _, ns = ...; ns = _G.GearInsightForever or ns
local L = ns.L
local RP = ns.GuildRaidPages

local MG = {}
ns.GuildMyGroups = MG

local function secret(v) return ns.Secret and ns.Secret(v) or false end
local function str(v) return (type(v) == "string" and not secret(v)) and v or "" end
local function num(v) return tonumber(v) or 0 end
local GOLD, GRAY, GREEN, DIM, ORANGE = "|cffffd100", "|cff9d9d9d", "|cff40ff60", "|cffbbbbbb", "|cffff9933"

-- ---------- 开关 ----------
function MG.Enabled()
    local ui = ns.db and ns.db.ui
    return not (ui and ui.myGroupsOff)
end
function MG.SetEnabled(v)
    if not ns.db then return end
    ns.db.ui = ns.db.ui or {}
    ns.db.ui.myGroupsOff = (not v) or nil
    if RP and RP.page and RP.page.IsShown and RP.page:IsShown() and RP.Fill then RP.Fill() end
end

-- ---------- 小工具 ----------
local function myName()
    local n = GetUnitName and GetUnitName("player", true) or (UnitName and UnitName("player"))
    return str(n)
end
local function nkey(n) return (str(n):gsub("%-.*$", ""):gsub("%s+", ""):lower()) end

local function colored(name, tok)
    local c = RAID_CLASS_COLORS and RAID_CLASS_COLORS[str(tok):upper()]
    if c and c.colorStr then return "|c" .. c.colorStr .. name .. "|r" end
    if c and c.r then return string.format("|cff%02x%02x%02x%s|r", c.r * 255, c.g * 255, c.b * 255, name) end
    return name
end
local function roleName(k)
    if k == "tank" then return L("坦克", "Tank") elseif k == "heal" then return L("治疗", "Healer")
    elseif k == "dps" then return L("输出", "DPS") elseif k == "tbd" then return L("待定", "TBD") end
    return L("不限", "Any")
end

-- 当前角色绑没绑：chars 空 = 账号一个角色都没绑；不在里面 = 这个角色没绑（下面列的是账号下别的角色所在的团）
function MG.BindState(m)
    local chars = type(m) == "table" and type(m.chars) == "table" and m.chars or {}
    if #chars == 0 then return "none" end
    local me = nkey(myName())
    for _, c in ipairs(chars) do if me ~= "" and nkey(c) == me then return "ok" end end
    return "other"
end

local function status(my)
    if my == "lead" then return GREEN .. L("我是团长", "You lead") .. "|r"
    elseif my == "in" or my == "joined" then return GREEN .. L("已通过", "Approved") .. "|r"
    elseif my == "applied" then return ORANGE .. L("申请中", "Applied") .. "|r" end
    return GRAY .. my .. "|r"
end

local function meLine(me)
    if type(me) ~= "table" then return nil end
    local r, sp, w = str(me.role), str(me.spec), str(me.want)
    if r == "" and sp == "" and w == "" then return nil end
    local s = r ~= "" and roleName(r) or ""
    local extra = sp ~= "" and sp or w
    if extra ~= "" then s = s ~= "" and (s .. "（" .. extra .. "）") or extra end
    return "  " .. L("我的职责：", "My role: ") .. s
end

local function memLines(mem, out)
    local by, order = {}, { "tank", "heal", "dps", "any", "tbd" }
    for _, k in ipairs(order) do by[k] = {} end
    local n = 0
    for _, x in ipairs(type(mem) == "table" and mem or {}) do
        local nm = str(x.n)
        if type(x) == "table" and nm ~= "" then
            local s = colored(nm, x.cls)
            if str(x.spec) ~= "" then s = s .. DIM .. " " .. str(x.spec) .. "|r" end
            if x.lead then s = s .. GOLD .. L("(团长)", "(lead)") .. "|r" end
            if x.ext then s = s .. DIM .. L("(外会)", "(other guild)") .. "|r" end
            if x.me then s = s .. GREEN .. L("(我)", "(me)") .. "|r" end
            local r = by[str(x.role)] and str(x.role) or "dps"
            by[r][#by[r] + 1] = s
            n = n + 1
        end
    end
    for _, k in ipairs(order) do
        if #by[k] > 0 then out[#out + 1] = "    " .. roleName(k) .. "：" .. table.concat(by[k], "、") end
    end
    return n
end

-- ---------- 卡片 ----------
function MG.FixedCard(t)
    local out = {}
    local head = GOLD .. L("[固定团] ", "[Static] ") .. str(t.name) .. "|r  " .. status(str(t.my))
    if str(t.guild) ~= "" then head = head .. "  " .. DIM .. "<" .. str(t.guild) .. ">" .. (t.ext and L(" 外会挂靠", " other guild") or "") .. "|r" end
    out[#out + 1] = head
    local lead = type(t.lead) == "table" and t.lead or {}
    out[#out + 1] = "  " .. L("团长：", "Leader: ") .. (str(lead.n) ~= "" and colored(str(lead.n), lead.cls) or L("未定", "none"))
        .. "    " .. L("人数 ", "Size ") .. num(t.filled) .. "/" .. num(t.total)
    local ml = meLine(t.me)
    if ml then out[#out + 1] = ml end
    local when = str(t.next) ~= "" and (L("下次活动：", "Next: ") .. str(t.next) .. L("（北京时间）", " (Beijing)"))
        or (str(t.sched) ~= "" and (L("开组时间：", "Schedule: ") .. str(t.sched)) or L("下次活动：还没定", "Next: not set"))
    if str(t.next) ~= "" and str(t.sched) ~= "" then when = when .. "  " .. DIM .. str(t.sched) .. "|r" end
    out[#out + 1] = "  " .. when
    if t.hidden then
        out[#out + 1] = "  " .. GRAY .. L("成员名单：外会的团通过后才看得到", "Members: visible once you're approved (other guild)") .. "|r"
    else
        out[#out + 1] = "  " .. L("成员：", "Members:")
        if memLines(t.mem, out) == 0 then out[#out] = "  " .. L("成员：还没有人", "Members: none yet") end
    end
    return table.concat(out, "\n")
end

function MG.TempCard(g)
    local out = {}
    local head = GOLD .. L("[临时团] ", "[Pickup] ") .. str(g.dn) .. " " .. num(g.size) .. L("人", "-man") .. "|r  " .. status(str(g.my))
    if str(g.guild) ~= "" then head = head .. "  " .. DIM .. "<" .. str(g.guild) .. ">" .. (g.ext and L(" 外会", " other guild") or "") .. "|r" end
    out[#out + 1] = head
    local lead = type(g.lead) == "table" and g.lead or {}
    local ln = str(lead.n)
    out[#out + 1] = "  " .. L("团长：", "Leader: ") .. (ln ~= "" and colored(ln, lead.cls) or (GRAY .. L("（外会，通过后可见）", "(other guild - shown once approved)") .. "|r"))
        .. "    " .. L("人数 ", "Size ") .. num(g.filled) .. "/" .. num(g.total)
    local ml = meLine(g.me)
    if ml then out[#out + 1] = ml end
    local when = str(g.at) ~= "" and (str(g.at):sub(6) .. L("（北京时间）", " (Beijing)")) or str(g.label)
    local now = RP and RP.Now and RP.Now() or 0
    if num(g.st) > 0 and now >= num(g.st) then when = when .. "  " .. GREEN .. L("进行中", "in progress") .. "|r" end
    out[#out + 1] = "  " .. L("开组时间：", "Starts: ") .. when
    if type(g.mem) == "table" then
        out[#out + 1] = "  " .. L("成员：", "Members:")
        if memLines(g.mem, out) == 0 then out[#out] = "  " .. L("成员：还没有人", "Members: none yet") end
    elseif str(g.my) == "applied" then
        out[#out + 1] = "  " .. GRAY .. L("成员名单：通过后才看得到", "Members: visible once you're approved") .. "|r"
    end
    return table.concat(out, "\n")
end

local function live(g)
    local now = RP and RP.Now and RP.Now() or 0
    return not (num(g.en) > 0 and now > num(g.en))
end

-- 「我当前的团」整块文字；没数据 / 关了 / 团长招人登记页 = nil（页面原样）
function MG.Block(fv, mode)
    if not MG.Enabled() or mode == "memreg" or type(fv) ~= "table" then return nil end
    local blocks = {}
    local m = fv.mine
    if type(m) ~= "table" then
        return GOLD .. L("我当前的团", "My teams") .. "|r\n" .. GRAY
            .. L("同步包里还没有这项：退出游戏，等 GearInsight 更新器同步一次（游戏开着时它不写文件）再登录。现在可以先点上面「去网页」看。",
                "Not in the synced data yet: log out, let the GearInsight updater sync once (it doesn't write while the game runs), then log in. For now use \"Open website\" above.") .. "|r"
    end
    local fx, tg = {}, {}
    for _, t in ipairs(type(m.fx) == "table" and m.fx or {}) do if type(t) == "table" then fx[#fx + 1] = t end end
    for _, g in ipairs(type(m.tg) == "table" and m.tg or {}) do if type(g) == "table" and live(g) then tg[#tg + 1] = g end end
    blocks[#blocks + 1] = GOLD .. L("我当前的团", "My teams") .. "|r  " .. DIM .. "(" .. (#fx + #tg) .. ")|r"
    local bs = MG.BindState(m)
    if bs == "none" then
        blocks[#blocks + 1] = ORANGE .. L("你的账号还没绑定游戏角色：先点上面「去网页」登记并绑定（码里只带你自己的角色），之后你进的团会显示在这里。",
            "No character is linked to your account yet: use \"Open website\" above to sign up and link this character; your teams will show here.") .. "|r"
    elseif bs == "other" then
        blocks[#blocks + 1] = ORANGE .. L("当前角色「", "This character (") .. myName() .. L("」还没绑定到你的账号：先点上面「去网页」登记并绑定。", ") isn't linked to your account yet: use \"Open website\" above to link it.")
            .. "|r" .. ((#fx + #tg) > 0 and ("\n" .. DIM .. L("下面是账号下其他角色所在的团。", "Below are teams of your other linked characters.") .. "|r") or "")
    end
    if #fx + #tg == 0 then
        if bs == "ok" then
            blocks[#blocks + 1] = GRAY .. L("你现在不在任何固定团 / 临时团里，也没有申请中的。想进团：点上面「去网页」申请。",
                "You're not on any static or pickup team and have no pending applications. To join one, use \"Open website\" above.") .. "|r"
        end
        return table.concat(blocks, "\n")
    end
    local first, second = fx, tg
    local fc, sc = MG.FixedCard, MG.TempCard
    if mode == "temp" then first, second, fc, sc = tg, fx, MG.TempCard, MG.FixedCard end
    for _, x in ipairs(first) do blocks[#blocks + 1] = fc(x) end
    for _, x in ipairs(second) do blocks[#blocks + 1] = sc(x) end
    return table.concat(blocks, "\n\n")
end

-- ---------- 挂到 GuildRaidPages：只包一层 RP.Build ----------
if RP and RP.Build and not RP._mgWrapped then
    RP._mgWrapped = true
    local orig = RP.Build
    RP.Build = function(mode)
        local text, foot = orig(mode)
        local ok, b = pcall(function()
            local fv = RP.Data()
            return MG.Block(fv, mode)
        end)
        if ok and b and b ~= "" then
            text = b .. "\n\n" .. GOLD .. "——————————|r\n\n" .. (text or "")
        end
        return text, foot
    end
end

-- ---------- 设置 → 公会 ----------
function MG.AddSetting()
    if MG._setAdded or not ns.AddSettingItem then return MG._setAdded or false end
    local it = ns.AddSettingItem("guild", { type = "check", id = "guild.myGroups", keys = "我当前的团 我的团 固定团 临时团 my teams static pickup",
        text = function() return L("「临时团 / 固定团」页面顶部显示「我当前的团」（团长 / 我的职责 / 成员 / 下次活动 / 申请状态）",
            "Show \"My teams\" at the top of the Pickup / Static pages (leader / my role / members / next run / status)") end,
        get = function() return MG.Enabled() end, set = function(v) MG.SetEnabled(v) end })
    if it or (ns._SettingsItems and ns._SettingsItems["guild.myGroups"]) then MG._setAdded = true end
    return MG._setAdded or false
end
if not MG.AddSetting() and type(ns.modules) == "table" then table.insert(ns.modules, MG.AddSetting) end
