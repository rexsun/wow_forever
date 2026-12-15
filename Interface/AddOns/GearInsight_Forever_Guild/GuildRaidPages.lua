-- HOLD：12-15 「找团报名」右上角三个按钮点开 = 插件内页面（用户：「预计这里点了，是进入到一个页面，插件内，展示」）
--   「临时团」→ 本会临时团（开组时间 / 副本 / 团长 / 人数空位 / 我报没报）+ 全服其他公会的临时团（不带名字）
--   「固定团」→ 本会固定团卡片（团名 / 团长 / 开组时间 / 成员 / 模式「挂靠本会 / 要求入会」/ 缺什么 / 我在不在团）
--   「团长招人登记」（原「会员登记」，GuildMemReg.lua）→ 说明 + 我登没登记 + 码里带的本人角色 + 官员看本会登记率
--   二维码 + 网址保留：页面里「去网页开团 / 报名 / 审批」「扫码登记」按钮（GuildGroups.Show / GuildMemReg.Show，原样）
-- 数据（插件不联网）：更新器写进 GuildInsight/GuildSync.lua 的 GuildInsightSync.fvgroups（服务端 wow_guild_addon_groups.py；
--   同步包只发给本会花名册成员，GuildInsight 公会助手要装着并启用）。另外读「团本」页签自己导入过的 GIRP2 名单（ns.db.raidScan.imports[1]）当补充。
--   没有数据时页面写清楚怎么让数据进来，不是空白。
-- ⛔ 治理红线（11-25）：不显示装等 / 装备 / 评分，不排序打分（临时团按开组时间、固定团按会长摆的顺序）；只显示团本身 + 本人自己的状态；
--   别人的联系方式一律不显示；不联网、不发言、不上传。设置 → 公会 能关（存 ns.db.ui.raidPagesOff，关了 = 按钮直接弹二维码，旧行为）。
local _, ns = ...; ns = _G.GearInsightForever or ns
local L = ns.L

local RP = {}
ns.GuildRaidPages = RP

local function secret(v) return ns.Secret and ns.Secret(v) or false end
local function str(v) return (type(v) == "string" and not secret(v)) and v or "" end
local function num(v) return tonumber(v) or 0 end

-- ---------- 开关 ----------
function RP.Enabled()
    local ui = ns.db and ns.db.ui
    return not (ui and ui.raidPagesOff)
end
function RP.SetEnabled(v)
    if not ns.db then return end
    ns.db.ui = ns.db.ui or {}
    ns.db.ui.raidPagesOff = (not v) or nil
    if not v and RP.page then RP.page:Hide() end
end

-- ---------- 数据 ----------
local function myGuild()
    if not (IsInGuild and IsInGuild()) or not GetGuildInfo then return nil end
    local ok, n = pcall(GetGuildInfo, "player")
    if ok and type(n) == "string" and n ~= "" and not secret(n) then return n end
end

-- 返回 fvgroups, 原因：nosync（没有同步包）/ otherguild（同步包是别的公会的，附公会名）/ old（同步包里还没有组团数据）
function RP.Data()
    local s = rawget(_G, "GuildInsightSync")
    if type(s) ~= "table" then return nil, "nosync" end
    local sg = type(s.guild) == "table" and s.guild or {}
    if sg.game and sg.game ~= "forever" then return nil, "nosync" end
    local gn, mine = str(sg.name), myGuild()
    if gn ~= "" and mine and gn:lower() ~= mine:lower() then return nil, "otherguild", gn end
    local fv = s.fvgroups
    if type(fv) ~= "table" then return nil, "old" end
    return fv
end

function RP.Now()
    local t = GetServerTime and GetServerTime() or (time and time()) or 0
    return tonumber(t) or 0
end

local function bj(ts)   -- Unix 秒 → 北京时间 MM-DD HH:MM（主机时钟可能不是北京，别用本地 date）
    ts = num(ts)
    if ts <= 0 or not date then return "" end
    return date("!%m-%d %H:%M", ts + 8 * 3600)
end

local function myName()
    local n = GetUnitName and GetUnitName("player", true) or (UnitName and UnitName("player"))
    return str(n)
end
local function nkey(n) return (str(n):gsub("%-.*$", ""):gsub("%s+", ""):lower()) end

-- 「团本」页签导入过的名单（GIRP2 / GIRP1 / 手打），24 小时内的；没有 = nil
function RP.Imported()
    local rs = ns.db and ns.db.raidScan
    local imp = type(rs) == "table" and type(rs.imports) == "table" and rs.imports[1] or nil
    if type(imp) ~= "table" or type(imp.ppl) ~= "table" then return nil end
    if num(imp.at) > 0 and RP.Now() - num(imp.at) > 24 * 3600 then return nil end
    return imp
end

-- ---------- 文本 ----------
local CLS_CN = { WARRIOR = "战士", PALADIN = "圣骑士", HUNTER = "猎人", ROGUE = "潜行者", PRIEST = "牧师", SHAMAN = "萨满祭司",
    MAGE = "法师", WARLOCK = "术士", DRUID = "德鲁伊" }
local function clsName(tok)
    tok = str(tok):upper()
    local loc = (LOCALIZED_CLASS_NAMES_MALE and LOCALIZED_CLASS_NAMES_MALE[tok]) or nil
    return str(loc) ~= "" and loc or L(CLS_CN[tok] or tok, tok:sub(1, 1) .. tok:sub(2):lower())
end
local function colored(name, tok)
    local c = RAID_CLASS_COLORS and RAID_CLASS_COLORS[str(tok):upper()]
    if c and c.colorStr then return "|c" .. c.colorStr .. name .. "|r" end
    if c and c.r then return string.format("|cff%02x%02x%02x%s|r", c.r * 255, c.g * 255, c.b * 255, name) end
    return name
end
local GRP = function(k)
    if k == "tank" then return L("坦克", "Tank") elseif k == "heal" then return L("治疗", "Healer")
    elseif k == "dps" then return L("输出", "DPS") elseif k == "tbd" then return L("待定", "TBD") end
    return L("不限", "Any")
end
local GOLD, GRAY, GREEN, DIM = "|cffffd100", "|cff9d9d9d", "|cff40ff60", "|cffbbbbbb"

local function myTemp(s)
    if s == "lead" then return GREEN .. L("我是发起人", "You lead this") .. "|r"
    elseif s == "joined" then return GREEN .. L("已通过，在团里", "Approved - you're in") .. "|r"
    elseif s == "applied" then return GOLD .. L("已报名，等发起人审批", "Applied - waiting for approval") .. "|r" end
    return GRAY .. L("未报名", "Not signed up") .. "|r"
end

function RP.TempCard(g, showGuild)
    local out = {}
    local head = GOLD .. str(g.dn) .. " " .. num(g.size) .. L("人", "-man") .. "|r"
    if showGuild and str(g.guild) ~= "" then head = head .. "  " .. DIM .. "<" .. str(g.guild) .. ">|r" end
    local when = str(g.at) ~= "" and (str(g.at):sub(6) .. L("（北京时间）", " (Beijing)")) or str(g.label)
    if num(g.st) > 0 and RP.Now() >= num(g.st) then when = when .. "  " .. GREEN .. L("进行中", "in progress") .. "|r" end
    out[#out + 1] = head .. "   " .. when
    local lead = g.lead or {}
    local ln = str(lead.n)
    local lt = ln ~= "" and colored(ln, lead.cls)
        or ((str(lead.cls) ~= "" and colored(clsName(lead.cls), lead.cls) or "") .. GRAY .. L("（外会，名字不公开）", "(other guild - name hidden)") .. "|r")
    if ln ~= "" and str(lead.short) ~= "" then lt = lt .. " " .. DIM .. str(lead.short) .. "|r" end
    local total, filled = num(g.total), num(g.filled)
    out[#out + 1] = "  " .. L("团长：", "Leader: ") .. lt .. "    " .. L("人数 ", "Size ") .. filled .. "/" .. total
        .. (total > filled and ("，" .. L("空 ", "open ") .. (total - filled)) or ("  " .. GREEN .. L("已满", "full") .. "|r"))
    local comp = {}
    for _, k in ipairs({ "tank", "heal", "dps", "any" }) do
        local c = type(g.comp) == "table" and g.comp[k]
        if type(c) == "table" and num(c.n) > 0 then comp[#comp + 1] = GRP(k) .. " " .. num(c.have) .. "/" .. num(c.n) end
    end
    if #comp > 0 then out[#out + 1] = "  " .. table.concat(comp, "   ") end
    local lack = {}
    for _, x in ipairs(type(g.lack) == "table" and g.lack or {}) do
        local w = str(x.want) ~= "" and str(x.want) or GRP(x.grp)
        lack[#lack + 1] = w .. (num(x.n) > 1 and ("×" .. num(x.n)) or "")
    end
    if #lack > 0 then out[#out + 1] = "  " .. L("还缺：", "Needs: ") .. table.concat(lack, "、") end
    if str(g.note) ~= "" then out[#out + 1] = "  " .. DIM .. L("备注：", "Note: ") .. str(g.note) .. "|r" end
    out[#out + 1] = "  " .. L("我：", "Me: ") .. myTemp(str(g.my))
    return table.concat(out, "\n")
end

function RP.FixedCard(t)
    local out = {}
    local mode = str(t.mode) == "attach" and L("挂靠本会", "Attached (no guild join needed)") or L("要求入会", "Guild members only")
    local head = GOLD .. str(t.name) .. "|r  " .. DIM .. num(t.size) .. L("人", "-man") .. " · " .. mode .. "|r"
    if t.recruit == false then head = head .. "  " .. GRAY .. L("暂停招人", "not recruiting") .. "|r" end
    out[#out + 1] = head
    local when = str(t.sched) ~= "" and str(t.sched) or L("开组时间未定", "No schedule yet")
    if str(t.next) ~= "" then when = when .. "    " .. L("下一次：", "Next: ") .. str(t.next) end
    out[#out + 1] = "  " .. when
    local lead = t.lead or {}
    out[#out + 1] = "  " .. L("团长：", "Leader: ") .. (str(lead.n) ~= "" and colored(str(lead.n), lead.cls) or L("未定", "none")) .. "    "
        .. L("人数 ", "Size ") .. num(t.filled) .. "/" .. num(t.total)
    local by = { tank = {}, heal = {}, dps = {}, tbd = {} }
    for _, m in ipairs(type(t.mem) == "table" and t.mem or {}) do
        local n = str(m.n)
        if n ~= "" then
            local s = colored(n, m.cls)
            if m.lead then s = s .. GOLD .. L("(团长)", "(lead)") .. "|r" end
            if m.ext then s = s .. DIM .. L("(外会)", "(other guild)") .. "|r" end
            if m.me then s = s .. GREEN .. L("(我)", "(me)") .. "|r" end
            local r = by[str(m.role)] and str(m.role) or "dps"
            by[r][#by[r] + 1] = s
        end
    end
    for _, k in ipairs({ "tank", "heal", "dps", "tbd" }) do
        if #by[k] > 0 then out[#out + 1] = "  " .. GRP(k) .. "：" .. table.concat(by[k], "、") end
    end
    local lack = {}
    for _, x in ipairs(type(t.lack) == "table" and t.lack or {}) do lack[#lack + 1] = str(x.want) .. (num(x.n) > 1 and ("×" .. num(x.n)) or "") end
    if #lack > 0 then out[#out + 1] = "  " .. L("还缺：", "Needs: ") .. table.concat(lack, "、") end
    local my = str(t.my)
    out[#out + 1] = "  " .. L("我：", "Me: ") .. (my == "in" and (GREEN .. L("在这个团里", "You're on this team") .. "|r")
        or my == "applied" and (GOLD .. L("已申请，等团长审批", "Applied - waiting for the leader") .. "|r")
        or (GRAY .. L("不在这个团", "Not on this team") .. "|r"))
    return table.concat(out, "\n")
end

function RP.ImportCard(imp)
    local me, inList = nkey(myName()), false
    for _, p in ipairs(imp.ppl) do if type(p) == "table" and nkey(p.n) == me and me ~= "" then inList = true end end
    local s = GOLD .. L("「团本」页签导入的名单：", "Roster imported on the Raid tab: ") .. "|r" .. str(imp.title)
    local parts = {}
    if str(imp.startText) ~= "" then parts[#parts + 1] = str(imp.startText) end
    if str(imp.lead) ~= "" then parts[#parts + 1] = L("团长 ", "lead ") .. str(imp.lead) end
    parts[#parts + 1] = #imp.ppl .. L(" 人", " players")
    parts[#parts + 1] = inList and (GREEN .. L("名单里有你", "you're on it") .. "|r") or (GRAY .. L("名单里没有你", "you're not on it") .. "|r")
    return s .. "\n  " .. table.concat(parts, " · ")
end

-- 没数据时：怎么让数据进来
function RP.EmptyText(why, extra)
    if why == "otherguild" then
        return L("同步包是另一个公会的（", "The synced data belongs to another guild (") .. str(extra)
            .. L("），和你这个角色的公会对不上。换回那个角色，或在 GearInsight 更新器里刷新公会后重登。",
                "), not this character's guild. Switch back to that character, or refresh the guild in the GearInsight updater and log in again.")
    elseif why == "old" then
        return L("同步包里还没有组团数据：服务端这项还没开通，或更新器还没拉到最新的。等更新器下次同步后重登 / 重载再看；现在可以先点上面「去网页」。",
            "The synced data has no group info yet - the server side isn't on yet, or the updater hasn't fetched it. Log in again after the next sync; for now use \"Open website\" above.")
    end
    return L("还没有本会的同步数据。让数据进来：\n① 装上 GuildInsight 公会助手插件并启用\n② 打开 GearInsight 更新器，扫码登录\n③ 你在网站 / 小程序的本会花名册里\n④ 更新器在游戏没开时写入，退出游戏或重登后就能看到\n现在可以先点上面「去网页」看最新的。",
        "No synced guild data yet. To get it in:\n1. Install and enable the GuildInsight guild addon\n2. Open the GearInsight updater and log in by QR\n3. Be on your guild's roster on the website / mini program\n4. The updater writes while the game is closed - log out and back in\nFor the latest, use \"Open website\" above.")
end

-- ---------- 页面内容（三页）----------
function RP.Build(mode)
    local fv, why, extra = RP.Data()
    local blocks = {}
    local function add(s) blocks[#blocks + 1] = s end
    local foot = fv and num(fv.gen) > 0 and (L("数据：更新器同步包，", "Data: updater sync, written ") .. bj(fv.gen) .. L(" 写入（北京时间）；游戏开着时不更新，重登后刷新", " (Beijing); not updated while the game runs - log in again to refresh"))
        or L("数据：更新器同步包（GuildInsight 公会助手）", "Data: updater sync (GuildInsight guild addon)")
    if mode == "memreg" then
        local inG = myGuild()
        add(L("登记你的微信号：团长组临时团 / 固定团招人时，会长、官员和团长能联系到你。微信扫码打开 GearInsight 小程序，角色和公会自动带出，填微信号一键提交；不用审核，只有会长 / 官员 / 团长能看到，随时能改或隐藏。",
            "Leave your WeChat ID so raid leaders, officers and the guild leader can reach you when they recruit for pickup or static teams. Scan with WeChat to open the GearInsight mini program - your character and guild are filled in; enter your WeChat ID and submit. No approval; only officers and raid leaders see it and you can change or hide it any time."))
        local n = myName()
        local cls = UnitClass and select(2, UnitClass("player")) or nil
        local lvl = UnitLevel and UnitLevel("player")
        add(GOLD .. L("码里带的只有你自己：", "The QR code only carries you: ") .. "|r" .. (n ~= "" and colored(n, cls) or "?") .. "  " .. clsName(cls)
            .. "  " .. L("等级 ", "Lv ") .. num(lvl) .. "  " .. (inG and ("<" .. inG .. ">") or (GRAY .. L("没有公会", "no guild") .. "|r")))
        if not inG then
            add(GRAY .. L("你还没加入公会：进了公会再登记。", "You're not in a guild yet - join one first.") .. "|r")
        elseif fv and type(fv.memreg) == "table" then
            local m = fv.memreg
            if m.done then
                local ch = {}
                for _, c in ipairs(type(m.chars) == "table" and m.chars or {}) do ch[#ch + 1] = str(c) end
                add(GREEN .. L("已登记", "Registered") .. "|r  " .. table.concat(ch, "、") .. (num(m.at) > 0 and ("  " .. DIM .. bj(m.at) .. "|r") or "")
                    .. (str(m.wxMasked) ~= "" and ("\n  " .. L("微信：", "WeChat: ") .. str(m.wxMasked)) or ""))
            else
                add(GOLD .. L("你在本会还没登记。", "You haven't registered in this guild yet.") .. "|r" .. (str(m.wxMasked) ~= "" and ("  " .. L("已留过微信：", "WeChat on file: ") .. str(m.wxMasked)) or ""))
            end
            if m.activeN ~= nil then
                add(GOLD .. L("本会登记率（会长 / 官员可见）：", "Guild registration (officers only): ") .. "|r" .. num(m.regActiveN) .. "/" .. num(m.activeN)
                    .. L(" 名活跃成员（", " active members (") .. string.format("%.1f", num(m.rate)) .. "%）\n  "
                    .. L("谁登记了、微信号：网站 / 小程序花名册 →「名单对照」里看", "Who registered and their WeChat: website / mini program roster -> Roster match"))
            end
        else
            add(GRAY .. L("登记状态：插件读不到（", "Status: unknown (") .. (why == "old" and L("同步包里还没有这项", "not in the synced data yet") or L("没有同步数据", "no synced data"))
                .. L("）。扫码登记一次不会重复，登过的再扫可以改微信号。", "). Registering again is safe and lets you change your WeChat ID.") .. "|r")
        end
        return table.concat(blocks, "\n\n"), foot
    end
    if not fv then
        add(RP.EmptyText(why, extra))
    elseif mode == "fixed" then
        local list = type(fv.fx) == "table" and fv.fx or {}
        add(GOLD .. L("本会固定团", "Your guild's static teams") .. "|r  " .. DIM .. "(" .. #list .. ")|r")
        if #list == 0 then
            add(GRAY .. L("本会还没有固定团。成员可以在网页上申请成立，会长批准后出现在这里：点上面「去网页」。", "No static teams yet. Members can request one on the website; it shows up here once the guild leader approves - use \"Open website\" above.") .. "|r")
        end
        for _, t in ipairs(list) do if type(t) == "table" then add(RP.FixedCard(t)) end end
    else
        local now, ended = RP.Now(), 0
        local function live(g) if num(g.en) > 0 and now > num(g.en) then ended = ended + 1; return false end return true end
        local mine, all = {}, {}
        for _, g in ipairs(type(fv.tg) == "table" and fv.tg or {}) do if type(g) == "table" and live(g) then mine[#mine + 1] = g end end
        for _, g in ipairs(type(fv.tgAll) == "table" and fv.tgAll or {}) do if type(g) == "table" and live(g) then all[#all + 1] = g end end
        add(GOLD .. L("本会临时团", "Your guild's pickup groups") .. "|r  " .. DIM .. "(" .. #mine .. ")|r")
        if #mine == 0 then add(GRAY .. L("本会现在没有招人的临时团。想开一个：点上面「去网页」开团（本会成员都能开）。", "No open pickup groups in your guild right now. To start one, use \"Open website\" above (any guild member can).") .. "|r") end
        for _, g in ipairs(mine) do add(RP.TempCard(g, false)) end
        if #all > 0 then
            add(GOLD .. L("全服其他公会的临时团", "Pickup groups from other guilds") .. "|r  " .. DIM .. L("（外会不显示名字；报名去网页）", "(names hidden; sign up on the website)") .. "|r")
            for _, g in ipairs(all) do add(RP.TempCard(g, true)) end
        end
        if ended > 0 then add(GRAY .. ended .. L(" 个团已经结束，没显示（同步包是之前写入的）", " group(s) already ended and are hidden (the sync is older)") .. "|r") end
    end
    local imp = RP.Imported()
    if imp then add(RP.ImportCard(imp)) end
    return table.concat(blocks, "\n\n"), foot
end

-- ---------- 页面框（盖在「找团报名」面板上，「‹ 返回」回到报名）----------
local TITLE = {
    temp = function() return L("临时团", "Pickup groups") end,
    fixed = function() return L("固定团", "Static teams") end,
    memreg = function() return L("团长招人登记", "Raid-leader recruiting sign-up") end,
}
local WHEEL = 40

local function setOff(vp, off)
    local c = vp.content
    local max = math.max(0, num(c and c.GetHeight and c:GetHeight()) - num(vp.GetHeight and vp:GetHeight()))
    off = math.max(0, math.min(off or 0, max))
    vp._off = off
    if vp.SetVerticalScroll then vp:SetVerticalScroll(off) end
end

-- 12-15 用户截图：页面和底下「找团报名」重叠（报名按钮 / 配方行压在页面上面、说明字透出来）。
-- 原因：找团报名的子控件层级比 d+20 还高。→ 每次打开都按 d 全部后代的最高层级抬到最上面；另铺一层不透明底。
local function maxLevel(f, skip, depth)
    local m = num(f.GetFrameLevel and f:GetFrameLevel())
    if (depth or 0) > 8 or not f.GetChildren then return m end
    for _, c in ipairs({ f:GetChildren() }) do
        if c ~= skip then
            local x = maxLevel(c, skip, (depth or 0) + 1)
            if x > m then m = x end
        end
    end
    return m
end

local function shift(f, delta, depth)   -- 页面自己的子控件跟着一起抬（子控件层级不会自动跟父框走）
    if (depth or 0) > 8 or not f.GetChildren then return end
    for _, c in ipairs({ f:GetChildren() }) do
        if c.SetFrameLevel and c.GetFrameLevel then c:SetFrameLevel(math.min(num(c:GetFrameLevel()) + delta, 9900)) end
        shift(c, delta, (depth or 0) + 1)
    end
end

function RP.Raise(p, d)
    if not (p and d and p.SetFrameLevel and p.GetFrameLevel) then return end
    if p.SetFrameStrata and d.GetFrameStrata and p.GetFrameStrata and p:GetFrameStrata() ~= d:GetFrameStrata() then p:SetFrameStrata(d:GetFrameStrata()) end
    local want = math.min(maxLevel(d, p) + 5, 9000)
    local delta = want - num(p:GetFrameLevel())
    if delta <= 0 then return end
    p:SetFrameLevel(want)
    shift(p, delta)
end

local function build(d)
    local W = ns.W
    local p = CreateFrame("Frame", nil, d, BackdropTemplateMixin and "BackdropTemplate" or nil)
    p:SetAllPoints(d)
    if W and W.SkinPanel then W.SkinPanel(p) elseif p.SetBackdrop then
        p:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border", edgeSize = 12,
            insets = { left = 3, right = 3, top = 3, bottom = 3 } })
        p:SetBackdropColor(0.04, 0.05, 0.07, 0.98)
    end
    if p.CreateTexture then   -- 不透明底：底下页面的字一点都不透出来
        p.solid = p:CreateTexture(nil, "BACKGROUND", nil, -8)
        p.solid:SetPoint("TOPLEFT", 3, -3); p.solid:SetPoint("BOTTOMRIGHT", -3, 3)
        p.solid:SetColorTexture(0.04, 0.05, 0.07, 1)
    end
    RP.Raise(p, d)
    p:EnableMouse(true)
    p.back = ns.Button(p, L("‹ 返回", "< Back"), 64, 22, function() p:Hide() end)
    p.back:SetPoint("TOPLEFT", 10, -11)
    p.title = p:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    p.title:SetPoint("LEFT", p.back, "RIGHT", 8, 0); p.title:SetPoint("RIGHT", -40, 0); p.title:SetJustifyH("LEFT")
    local close = W and W.CloseButton and W.CloseButton(p) or nil
    if close then
        close:SetPoint("TOPRIGHT", -8, -8)
        close:SetScript("OnClick", function() p:Hide(); if ns.GuildHome then ns.GuildHome.Hide() else d:Hide() end end)
    end
    -- 网页 / 扫码按钮（二维码 + 网址原样保留，降级成页面里的按钮）
    p.web = ns.Button(p, "", 200, 24, function()
        if p.mode == "memreg" then if ns.GuildMemReg then ns.GuildMemReg.Show() end
        elseif ns.GuildGroups then ns.GuildGroups.Show(p.mode) end
    end)
    p.web:SetPoint("TOPLEFT", 14, -42)
    p.web:HookScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        if p.mode == "memreg" then
            GameTooltip:SetText(L("扫码登记", "Scan to register"))
            GameTooltip:AddLine(L("弹出二维码，微信扫一扫打开 GearInsight 小程序填微信号", "Shows a QR code - scan with WeChat to open the GearInsight mini program"), 1, 1, 1, true)
        else
            GameTooltip:SetText(L("去网页开团 / 报名 / 审批", "Create / join / approve on the website"))
            if ns.GuildGroups then
                GameTooltip:AddLine(ns.GuildGroups.LINE1(), 1, 1, 1, true)
                GameTooltip:AddLine(ns.GuildGroups.LINE2(), 0.8, 0.8, 0.8, true)
            end
        end
        GameTooltip:AddLine(L("码里只带你自己的角色；插件不联网、不替你说话", "The code only carries your own character; the addon doesn't go online or talk for you"), 0.6, 0.6, 0.6, true)
        GameTooltip:Show()
    end)
    p.web:HookScript("OnLeave", function() GameTooltip:Hide() end)
    p.refresh = ns.Button(p, L("重新读取", "Reload data"), 90, 24, function() RP.Fill() end)
    p.refresh:SetPoint("LEFT", p.web, "RIGHT", 6, 0)
    local vp = CreateFrame("ScrollFrame", nil, p)
    vp:SetPoint("TOPLEFT", 14, -76); vp:SetPoint("BOTTOMRIGHT", -14, 34)
    local c = CreateFrame("Frame", nil, vp)
    c:SetSize(400, 10)
    if vp.SetScrollChild then vp:SetScrollChild(c) end
    vp.content = c
    if vp.EnableMouseWheel then vp:EnableMouseWheel(true) end
    vp:SetScript("OnMouseWheel", function(self, delta) setOff(self, num(rawget(self, "_off")) - num(delta) * WHEEL) end)
    p.body = c:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    p.body:SetPoint("TOPLEFT", 0, 0); p.body:SetWidth(396)
    p.body:SetJustifyH("LEFT"); p.body:SetJustifyV("TOP"); p.body:SetWordWrap(true)
    if p.body.SetSpacing then p.body:SetSpacing(3) end
    p.vp = vp
    p.foot = p:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    p.foot:SetPoint("BOTTOMLEFT", 14, 12); p.foot:SetPoint("RIGHT", -14, 0)
    p.foot:SetJustifyH("LEFT"); p.foot:SetWordWrap(true)
    d:HookScript("OnHide", function() p:Hide() end)
    p:Hide()
    return p
end

function RP.Fill()
    local p = RP.page
    if not p then return end
    p.title:SetText((TITLE[p.mode] or TITLE.temp)())
    p.web:SetText(p.mode == "memreg" and L("扫码登记 / 修改", "Scan to register / edit")
        or p.mode == "fixed" and L("去网页看固定团 / 申请 / 审批", "Open website: teams / apply / approve")
        or L("去网页开团 / 报名 / 审批", "Open website: create / join / approve"))
    if p.mode == "memreg" and ns.GuildMemReg and not (IsInGuild and IsInGuild()) then p.web:Disable() else p.web:Enable() end
    local text, foot = RP.Build(p.mode)
    p.body:SetText(text)
    p.foot:SetText(foot or "")
    local h = num(p.body.GetStringHeight and p.body:GetStringHeight())
    p.vp.content:SetHeight(math.max(10, h + 8))
    setOff(p.vp, 0)
    RP.text = text
end

-- 点按钮：开这一页（再点同一页 = 收起）
function RP.Open(mode)
    mode = (mode == "fixed" or mode == "memreg") and mode or "temp"
    local d = RP.host
    if not d then return nil end
    RP.page = RP.page or build(d)
    local p = RP.page
    if p:IsShown() and p.mode == mode then p:Hide(); return p end
    p.mode = mode
    RP.Fill()
    RP.Raise(p, d)   -- 找团报名页的控件可能是后建的（层级更高）：每次打开重新抬一次
    p:Show()
    return p
end

-- 按钮点下去走这里：页面开着用页面，关了（设置）走原来的弹码
function RP.Click(mode)
    if RP.Enabled() and RP.host then return RP.Open(mode) end
    if mode == "memreg" then if ns.GuildMemReg then return ns.GuildMemReg.Show() end
    elseif ns.GuildGroups then return ns.GuildGroups.Show(mode) end
end

function RP.Attach(d)
    if not d then return end
    RP.host = d
    RP.AddSetting()
end

-- ---------- 设置 → 公会 ----------
function RP.AddSetting()
    if RP._setAdded or not ns.AddSettingItem then return RP._setAdded or false end
    local it = ns.AddSettingItem("guild", { type = "check", id = "guild.raidPages", keys = "临时团 固定团 团长招人登记 页面 pickup static recruit page",
        text = function() return L("点「临时团 / 固定团 / 团长招人登记」先在插件内打开页面（关掉 = 直接弹二维码）",
            "\"Pickup / Static / Recruiting sign-up\" open a page inside the addon first (off = show the QR code directly)") end,
        get = function() return RP.Enabled() end, set = function(v) RP.SetEnabled(v) end })
    if it or (ns._SettingsItems and ns._SettingsItems["guild.raidPages"]) then RP._setAdded = true end
    return RP._setAdded or false
end
if not RP.AddSetting() and type(ns.modules) == "table" then table.insert(ns.modules, RP.AddSetting) end
