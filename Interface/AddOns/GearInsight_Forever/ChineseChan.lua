-- GI-329（11-21，看板需求，玩家 Rex）「外服增加自动加入 chinese 频道」（HOLD：没在外服游戏里实测前不进包）
--   外服（不是国服 / 台服）登录后自动加入公共频道 Chinese（外服华人交流用的自定义频道，名字不分大小写），并显示在默认聊天框。
--   · 只「加入」，⛔ 不在频道里说任何话；⛔ 不退、不重排玩家已有的频道；玩家已经在 Chinese 里 = 什么都不做（连聊天框也不碰）
--   · 走暴雪 /join 同一套：JoinPermanentChannel(名字, nil, 默认聊天框编号) + ChatFrame_AddChannel(默认聊天框, 名字)
--     （永久频道 = 客户端自己记住、下次登录自己加回来，插件实际上只加一次）
--   · 频道快满（玩家自己的频道已有 CC.LIMIT 个）不加，聊天框说一次；战斗中排到脱战
--   · 玩家自己 /leave Chinese → 当成「不要了」，开关自动关掉，不再加回来（GI-287 同款）
--   · 开关：设置 → 通用「Chinese 频道（外服）」/ 窗口与提醒 / /gi chinese on|off|join；国服 / 台服客户端整套不出现
--   · 默认：外服 + 简体客户端 = 开（装中文插件、用中文客户端玩外服的，就是要找华人频道的人，Rex 原话）；外服 + 其它语言客户端 = 关（可能根本不读中文）
--   · 登录后等 CC.WAIT 秒再加（GI-215：刚上线系统频道还在一个个加，插件早加会抢掉它们的编号、颜色跟着乱）；/reload 等 5 秒
local _, ns = ...
local L = function(cn, en) return ns.L(cn, en) end
local CC = { NAME = "Chinese", WAIT = 40, LIMIT = 8 }
ns.CnChan = CC
local function secret(v) return ns.Secret and ns.Secret(v) end
local function now() return GetTime and GetTime() or 0 end
local function loc() return GetLocale and GetLocale() or "enUS" end

-- 外服：地区不是 4 台服 / 5 国服，客户端不是繁体（11-19 统计：台服玩家地区读出来是 2 / 1，只能靠繁体客户端认）；地区读不到 = 不确定 → 不出
function CC.Eligible()
    if loc() == "zhTW" then return false end
    local ok, r = pcall(GetCurrentRegion or error)
    r = ok and not secret(r) and tonumber(r)
    if r then return r ~= 4 and r ~= 5 end
    ok, r = pcall(GetCurrentRegionName or error)
    r = ok and type(r) == "string" and not secret(r) and r:upper()
    return (r and r ~= "" and r ~= "CN" and r ~= "TW") and true or false
end
local function db()
    if not ns.db then return {} end
    if type(ns.db.cnChan) ~= "table" then ns.db.cnChan = {} end
    return ns.db.cnChan
end
function CC.Default() return loc() == "zhCN" end
function CC.On()
    if not CC.Eligible() then return false end
    local v = db().on
    if v == nil then return CC.Default() end
    return v == true
end

local function base(nm)   -- 「5. Chinese」/「Chinese - 暴风城」→「Chinese」
    nm = nm:gsub("^%d+%.%s*", "")
    return nm:match("^(.-)%s+%-%s+.+$") or nm
end
local function isMe(nm) return type(nm) == "string" and not secret(nm) and base(nm):lower() == CC.NAME:lower() end
local function isOurs(nm)   -- 插件自己的隐藏频道（位面 GIFM / GIFL / GIForeverLY、同任务 GIForeverQM）不算玩家的
    local b = base(nm)
    if b:sub(1, 3) == "GIF" then return true end
    return ns.Layer and ns.Layer.IsOurChannel and ns.Layer.IsOurChannel(nm) or false
end
-- 已加入的频道名（GetChannelList：编号, 名字, 是否禁用 三个一组；老客户端两个一组）
local function chanNames()
    local out = {}
    if not GetChannelList then return out end
    local t = { pcall(GetChannelList) }
    if not t[1] then return out end
    local step = (type(t[4]) == "boolean") and 3 or 2
    for i = 3, #t, step do
        local nm = t[i]
        if type(nm) == "string" and not secret(nm) then out[#out + 1] = nm end
    end
    return out
end
function CC.Joined()
    for _, nm in ipairs(chanNames()) do if isMe(nm) then return true end end
    if GetChannelName then
        local ok, id = pcall(GetChannelName, CC.NAME)
        id = ok and not secret(id) and tonumber(id)
        if id and id > 0 then return true end
    end
    return false
end
function CC.OwnCount()
    local n = 0
    for _, nm in ipairs(chanNames()) do if not isOurs(nm) then n = n + 1 end end
    return n
end
-- 默认聊天框已经显示这个频道没有（只读 channelList，不写暴雪的表）
local function inFrame(f)
    local ok, yes = pcall(function()
        for _, v in pairs(f.channelList or {}) do if isMe(v) then return true end end
        return false
    end)
    return ok and yes
end
local function addToFrame()
    local f = DEFAULT_CHAT_FRAME
    if not f or inFrame(f) then return end
    local add = ChatFrame_AddChannel or (ChatFrameUtil and ChatFrameUtil.AddChannel)
    if add then pcall(add, f, CC.NAME) end
end

-- 加入。manual = 玩家刚在设置 / 命令里点的（满了要再说一次）。返回 true = 已经在频道里（或刚发出加入）
function CC.Join(manual)
    if CC.Joined() then return true end   -- ⛔ 玩家自己已经加了：什么都不做
    if InCombatLockdown and InCombatLockdown() then CC.pend = true; return false end
    local n = CC.OwnCount()
    if n >= CC.LIMIT then
        if manual or not CC.noted then
            CC.noted = true
            ns.Print(string.format(L("你的聊天频道快满了（%d 个）：Chinese 频道这次没加，免得挤掉你自己的频道。腾出位置后输入 /join Chinese 或 %s chinese join",
                "You have %d chat channels already: Chinese channel not joined so yours aren't crowded out. Make room, then /join Chinese or %s chinese join"), n, ns.SlashHint or "/gi"))
        end
        return false
    end
    local fid = 1
    local f = DEFAULT_CHAT_FRAME
    if f and f.GetID then local ok, id = pcall(f.GetID, f); fid = ok and tonumber(id) or 1 end
    local join = JoinPermanentChannel or JoinChannelByName
    if not join then return false end
    CC.joinAt = now()
    if not pcall(join, CC.NAME, nil, fid) then return false end
    addToFrame()
    ns.CloseHint("cnChanJoin", string.format(L("已加入外服华人交流频道 Chinese（插件不会替你在里面说话）。不想要：输入 /leave Chinese，或 设置 → 通用 → Chinese 频道 关掉（%s chinese off）",
        "Joined the Chinese community channel (the addon never talks in it). Don't want it: /leave Chinese, or Settings > General > Chinese channel (%s chinese off)"), ns.SlashHint or "/gi"))
    return true
end
function CC.Auto() if CC.On() then CC.Join(false) end end
function CC.SetOn(v)
    db().on = v and true or false
    if v then
        if CC.Joined() then ns.Print(L("已打开：你已经在 Chinese 频道里了", "On: you're already in the Chinese channel"))
        else CC.Join(true) end
    else
        -- ⛔ 关掉只是不再自动加，不替玩家退频道
        ns.Print(L("已关闭：以后不再自动加入 Chinese 频道（已经在里面的话，要退出请输入 /leave Chinese）",
            "Off: won't auto-join the Chinese channel (to leave it now, type /leave Chinese)"))
    end
end
-- 玩家自己 /leave Chinese（YOU_LEFT）→ 关开关，不再加回来；说一次怎么找回
function CC.OnNotice(kind, chanStr, chanName)
    if kind ~= "YOU_LEFT" or not (isMe(chanName) or isMe(chanStr)) then return false end
    if not CC.Eligible() or db().on == false then return false end
    db().on = false
    ns.Print(string.format(L("你退出了 Chinese 频道：以后登录不再自动加入。想要回来：设置 → 通用 → Chinese 频道，或 GI 菜单 → 窗口与提醒，或 %s chinese on",
        "You left the Chinese channel: it won't be auto-joined again. To undo: Settings > General > Chinese channel, or %s chinese on"), ns.SlashHint or "/gi"))
    return true
end

local ev = CreateFrame("Frame")
for _, e in ipairs({ "PLAYER_ENTERING_WORLD", "PLAYER_REGEN_ENABLED", "CHAT_MSG_CHANNEL_NOTICE" }) do pcall(ev.RegisterEvent, ev, e) end
ev:SetScript("OnEvent", function(_, e, a1, a2, a3, a4, a5, a6, a7, a8, a9)
    if e == "PLAYER_ENTERING_WORLD" then
        if CC.armed then return end
        CC.armed = true
        C_Timer.After((a2 and not a1) and 5 or CC.WAIT, function() pcall(CC.Auto) end)
    elseif e == "PLAYER_REGEN_ENABLED" then
        if CC.pend then CC.pend = nil; pcall(CC.Auto) end
    elseif e == "CHAT_MSG_CHANNEL_NOTICE" then
        pcall(CC.OnNotice, a1, a4, a9)
    end
end)

-- 设置 → 通用（国服 / 台服客户端 avail 假 = 不出现）
if ns.RegisterSettings then ns.RegisterSettings({ key = "cnchan", order = 26, data = "general", avail = CC.Eligible,
    title = function() return L("Chinese 频道（外服）", "Chinese channel") end, short = function() return L("Chinese 频道", "Chinese chan") end,
    items = {
        { type = "check", id = "cnchan.on", keys = "chinese 中文 华人 频道 channel join",
          text = function() return L("登录时自动加入华人交流频道 Chinese（显示在默认聊天框）", "Auto-join the Chinese community channel at login (shown in the main chat tab)") end,
          get = CC.On, set = function(v) CC.SetOn(v) end },
        { type = "note", indent = 28, h = 34, text = function() return L("只加入、不替你说话；已经在里面就什么都不做，不动你其它频道。频道快满（8 个）不加。关掉不会替你退出，要退输入 /leave Chinese（退了开关自动关）",
              "Joins only - never talks for you; does nothing if you're already in it and never touches your other channels. Skipped when you have 8+ channels. Turning off doesn't leave; /leave Chinese does (and turns this off)") end },
    } }) end
-- 窗口与提醒（自动行为找得回）
if ns.RegisterWindow then ns.RegisterWindow({ key = "cnchan", order = 62, title = function() return L("自动加入 Chinese 频道", "Auto-join Chinese channel") end,
    avail = CC.Eligible,
    state = function()
        local j = CC.Joined() and L("已在频道里 · ", "In channel · ") or ""
        return j .. (CC.On() and L("登录时自动加入", "Auto-joins at login") or L("已关闭", "Off"))
    end,
    actions = function()
        local on = CC.On()
        local t = { { text = on and L("关闭", "Turn off") or L("打开", "Turn on"), fn = function() CC.SetOn(not on) end } }
        if not CC.Joined() then t[2] = { text = L("现在加入", "Join now"), fn = function() CC.Join(true) end } end
        return t
    end }) end
-- /gi chinese on | off | join（/gi 华人 同）
ns.ExtraSlash = ns.ExtraSlash or {}
ns.ExtraSlash.chinese = function(rest)
    rest = (rest or ""):lower():gsub("^%s+", ""):gsub("%s+$", "")
    if not CC.Eligible() then ns.Print(L("国服 / 台服不需要这个功能", "Not available on CN / TW realms")); return end
    if rest == "on" or rest == "开" then CC.SetOn(true)
    elseif rest == "off" or rest == "关" then CC.SetOn(false)
    elseif rest == "join" or rest == "加入" then if CC.Joined() then ns.Print(L("你已经在 Chinese 频道里了", "Already in the Chinese channel")) else CC.Join(true) end
    else ns.Print(string.format(L("Chinese 频道：%s%s。%s chinese on | off | join", "Chinese channel: %s%s. %s chinese on | off | join"),
        CC.On() and L("登录自动加入", "auto-join on") or L("不自动加入", "auto-join off"), CC.Joined() and L("，已在频道里", ", joined") or "", ns.SlashHint or "/gi")) end
end
ns.ExtraSlash["华人"] = ns.ExtraSlash.chinese
