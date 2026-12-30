-- 12-30 散人求组侧「频道关键词雷达 + 弹窗一键密语申请」（GearInsight_Forever_AutoInv）
--   · 监听 CHAT_MSG_CHANNEL / CHAT_MSG_YELL / CHAT_MSG_GUILD（绝不碰暴雪聊天框、不建 OnUpdate、过滤 issecretvalue）
--   · 关键词命中 + 排除词过滤 + 可选只看缺我职责 → 弹出暗金玻璃雷达卡片（带可选音效 + 25 秒鼠标未悬停自动收起 + 「永久关闭」）
--   · ⛔ 100% 合规：绝不自动私聊陌生人！只在玩家点击「一键密语申请」或「附装备密语」按钮（硬件点击）时发出私聊，
--     同时登记 10 分钟内自动接受该队长的组队邀请（尊重 ns.Layer.TentHold 防丢帐篷），绝不带插件名。
local _, ns = ...; ns = _G.GearInsightForever or ns
local AI = ns.AutoInv
if not AI or AI.Radar then return end

local L = function(cn, en) return ns.L and ns.L(cn, en) or cn end
local CL = function(cn, en) return ns.ChatL and ns.ChatL(cn, en) or cn end
local clean, clock, trim, lowASCII, shortName, nameKey = AI._clean, AI._clock, AI._trim, AI._low, AI.Short, AI.Key

local RD = {
    APPLY_WIN = 600,     -- 10 分钟内自动接受你点过申请的队长邀请
    AUTHOR_CD = 45,      -- 同一喊话人 45 秒内只弹一次
    TOAST_SEC = 25,      -- 弹窗自动收起秒数
    MAX_HITS = 20,
    hits = {},           -- 最近命中历史
    applied = {},        -- [key] = { t, author, kw }
    ignored = {},        -- [key] = true（本次登录屏蔽刷屏者）
    seenAt = {},         -- [key] = clock
    curToast = nil,
}
AI.Radar = RD

RD.PRESETS = {
    { zh = "海加尔山", kw = "海山, 海加尔, hyjal" },
    { zh = "黑暗深穴", kw = "深穴, 黑暗深穴" },
    { zh = "奥妮克希亚", kw = "黑龙, 黑龙妹, 奥妮, 龙头" },
    { zh = "斯坦索姆", kw = "斯坦, stsm, 斯坦索姆" },
    { zh = "黑上", kw = "黑上, ubrs, 黑石塔上" },
    { zh = "通灵", kw = "通灵, scholo" },
    { zh = "血色", kw = "血色, 教堂, 武器库, 图书馆" },
    { zh = "世界BOSS", kw = "世界boss, 蓝龙, 卡扎克, 艾索雷葛斯" },
}

local RDEF = {
    on = false,
    keywords = "",
    excludes = "带刷, 老板, 收费, 飞机, 拉人, 卖",
    chChannel = true,
    chYell = true,
    chGuild = true,
    onlyMyRole = false,
    sound = true,
    toast = true,
    template = "",       -- 空 = 自动生成「60级 防护圣骑士（坦克）装等58.3 求组」
    toastPos = nil,
}
RD.DEFAULTS = RDEF

function RD.DB()
    local d = AI.DB()
    if type(d.radar) ~= "table" then d.radar = {} end
    local r = d.radar
    for k, v in pairs(RDEF) do
        if r[k] == nil then r[k] = v end
    end
    return r
end

local function splitWords(s)
    s = tostring(s or "")
    for _, x in ipairs({ "，", "、", "；" }) do s = s:gsub(x, ",") end
    s = s:gsub("[; \t\r\n]+", ",")
    local out, seen = {}, {}
    for w in s:gmatch("[^,]+") do
        local n = AI.Norm(w)
        if n ~= "" and not seen[n] then seen[n] = true; out[#out + 1] = n end
    end
    return out
end

function RD.Keywords() return splitWords(RD.DB().keywords) end
function RD.Excludes() return splitWords(RD.DB().excludes) end

function RD.AddPreset(kwStr)
    local r = RD.DB()
    local cur = trim(r.keywords)
    local exist = {}
    for _, w in ipairs(splitWords(cur)) do exist[w] = true end
    local add = {}
    for _, w in ipairs(splitWords(kwStr)) do
        if not exist[w] then exist[w] = true; add[#add + 1] = w end
    end
    if #add > 0 then
        r.keywords = cur ~= "" and (cur .. ", " .. table.concat(add, ", ")) or table.concat(add, ", ")
    end
    AI.NotifyUI()
end

-- ---------- 我的职业 / 专精 / 职责 / 装等（纯游戏原生数据）----------
local CAN_ROLE = {
    TANK = { WARRIOR = true, PALADIN = true, DRUID = true },
    HEALER = { PRIEST = true, PALADIN = true, DRUID = true, SHAMAN = true },
}
local ROLE_CN = { TANK = "坦克", HEALER = "治疗", DAMAGER = "输出" }
local ROLE_EN = { TANK = "Tank", HEALER = "Healer", DAMAGER = "DPS" }

function RD.MyInfo()
    local cls
    if UnitClass then local _, c = UnitClass("player"); cls = clean(c) end
    local lv = tonumber(clean(UnitLevel and UnitLevel("player"))) or 0
    local clsName = (cls and AI.CLASS_CN[cls]) or clean(UnitClass and UnitClass("player")) or ""
    local spec = ""
    if ns.MyMainTree and ns.TalentTrees and ns._ClassKey then
        local ok, ti = pcall(ns.MyMainTree)
        local ok2, trees = pcall(ns.TalentTrees, ns._ClassKey())
        local tr = ok and ok2 and ti and type(trees) == "table" and trees[ti]
        if tr then spec = CL(tr.c or tr.n or "", tr.n or tr.c or "") end
    end
    local role = "DAMAGER"
    local dc = ns.db and ns.db.dchat
    if dc and dc.role and (dc.role == "DAMAGER" or (CAN_ROLE[dc.role] and CAN_ROLE[dc.role][cls or ""])) then
        role = dc.role
    elseif spec ~= "" then
        if spec:find("防护", 1, true) or spec:find("Prot", 1, true) then role = "TANK"
        elseif spec:find("神圣", 1, true) or spec:find("恢复", 1, true) or spec:find("戒律", 1, true) or spec:find("Holy", 1, true) or spec:find("Resto", 1, true) then role = "HEALER" end
    end
    local ilvl = ns.ItemLevel and ns.ItemLevel.Avg and select(2, pcall(ns.ItemLevel.Avg)) or nil
    ilvl = tonumber(ilvl)
    return { cls = cls, clsName = clsName, lv = lv, spec = spec, role = role, ilvl = ilvl }
end

function RD.BuildApplyText(hit)
    local info = RD.MyInfo()
    local r = RD.DB()
    local tpl = trim(r.template)
    local roleTxt = CL(ROLE_CN[info.role] or "输出", ROLE_EN[info.role] or "DPS")
    local specCls = (info.spec ~= "" and (info.spec .. info.clsName)) or info.clsName
    local ilvlTxt = info.ilvl and string.format("%.1f", info.ilvl) or ""
    if tpl ~= "" then
        local s = tpl
            :gsub("{等级}", tostring(info.lv > 0 and info.lv or ""))
            :gsub("{职业}", info.clsName)
            :gsub("{专精}", specCls)
            :gsub("{职责}", roleTxt)
            :gsub("{装等}", ilvlTxt ~= "" and (CL("装等", "iLvl ") .. ilvlTxt) or "")
        return AI.CleanReply(s)
    end
    local parts = {}
    if info.lv > 0 then parts[#parts + 1] = string.format(CL("%d级", "Lv%d"), info.lv) end
    parts[#parts + 1] = string.format(CL("%s（%s）", "%s (%s)"), specCls, roleTxt)
    if ilvlTxt ~= "" and info.lv >= 58 then parts[#parts + 1] = CL("装等", "iLvl ") .. ilvlTxt end
    parts[#parts + 1] = CL("求组", "LFG")
    if hit and hit.kw and hit.kw ~= "" then parts[#parts + 1] = hit.kw end
    return AI.CleanReply(table.concat(parts, " "))
end

-- ---------- 频道匹配 ----------
local function msgFitsMyRole(norm, myRole)
    local tight = norm:gsub("[ \t\r\n]+", "")
    local wantT = tight:find("缺[0-9]*t") or tight:find("来[0-9]*t") or tight:find("=[0-9]*t")
        or tight:find("缺[0-9]*坦") or tight:find("来[0-9]*坦") or tight:find("tank")
        or tight:find("缺[0-9]*防") or tight:find("来[0-9]*防") or tight:find("缺[0-9]*熊")
    local wantH = tight:find("缺[0-9]*奶") or tight:find("来[0-9]*奶") or tight:find("=[0-9]*奶")
        or tight:find("缺[0-9]*治疗") or tight:find("来[0-9]*治疗")
        or tight:find("缺[0-9]*t?n") or tight:find("来[0-9]*t?n") or tight:find("=[0-9]*t?n") or tight:find("heal")
    local wantD = tight:find("缺[0-9]*dps") or tight:find("来[0-9]*dps") or tight:find("=[0-9]*dps")
        or tight:find("缺[0-9]*输出") or tight:find("来[0-9]*输出") or tight:find("缺[0-9]*远程") or tight:find("缺[0-9]*近战")
        or tight:find("来[0-9]*法") or tight:find("来[0-9]*猎") or tight:find("来[0-9]*术") or tight:find("来[0-9]*贼") or tight:find("来[0-9]*d")
    if not (wantT or wantH or wantD) then return true end   -- 没指明职责默认放行
    if myRole == "TANK" then return wantT and true or false end
    if myRole == "HEALER" then return wantH and true or false end
    return wantD and true or false
end

local function matchList(norm, words)
    for _, w in ipairs(words) do
        if w:find("^[a-z0-9]+$") then
            if norm:find("%f[a-z0-9]" .. w .. "%f[^a-z0-9]") then return w end
        elseif norm:find(w, 1, true) then
            return w
        end
    end
    return nil
end

function RD.OnChat(event, msg, author, channelName, guid)
    msg, author, channelName = clean(msg), clean(author), clean(channelName)
    if type(msg) ~= "string" or type(author) ~= "string" or author == "" then return false end
    local r = RD.DB()
    if not r.on then return false end
    if event == "CHAT_MSG_CHANNEL" and not r.chChannel then return false end
    if event == "CHAT_MSG_YELL" and not r.chYell then return false end
    if event == "CHAT_MSG_GUILD" and not r.chGuild then return false end
    local ak = nameKey(author)
    if ak == nameKey(AI.Me()) or RD.ignored[ak] then return false end

    local kws = RD.Keywords()
    if #kws == 0 then return false end
    local norm = AI.Norm(msg)
    local hitKw = matchList(norm, kws)
    if not hitKw then return false end
    if matchList(norm, RD.Excludes()) then return false end
    if r.onlyMyRole then
        local info = RD.MyInfo()
        if not msgFitsMyRole(norm, info.role) then return false end
    end

    local c = clock()
    if c - (RD.seenAt[ak] or -1e9) < RD.AUTHOR_CD then return false end
    RD.seenAt[ak] = c

    local cls = AI.ClassFromGUID(guid)
    local chanLabel = (event == "CHAT_MSG_GUILD" and L("公会", "Guild"))
        or (event == "CHAT_MSG_YELL" and L("大喊", "Yell"))
        or (type(channelName) == "string" and channelName:gsub("^[0-9]+%.[ \t]*", "") or L("频道", "Channel"))
    local item = {
        author = author,
        short = shortName(author),
        cls = cls,
        kw = hitKw,
        chan = chanLabel,
        msg = trim(msg:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")),
        at = c,
    }
    table.insert(RD.hits, 1, item)
    while #RD.hits > RD.MAX_HITS do table.remove(RD.hits) end

    if r.toast and not (ns.QuietToday and ns.QuietToday()) then
        if RD.ShowToast then pcall(RD.ShowToast, item) end
        if r.sound and PlaySound then
            local sid = (SOUNDKIT and (SOUNDKIT.TELL_MESSAGE or SOUNDKIT.IG_QUEST_LIST_OPEN)) or 3081
            pcall(PlaySound, sid)
        end
    end
    AI.NotifyUI()
    return true, item
end

-- ---------- 硬件点击申请 + 10 分钟自动接邀请 ----------
function RD.Apply(hit, withGear)
    if not (hit and hit.author) then return false end
    local ak = nameKey(hit.author)
    if withGear then
        local ld = (C_AddOns and C_AddOns.LoadAddOn) or LoadAddOn
        if not ns.GearApply and ld then pcall(ld, "GearInsight_Forever_GearApply") end
        if ns.GearApply and ns.GearApply.Send then
            local ok = ns.GearApply.Send(hit.author)
            if ok then
                RD.applied[ak] = { t = clock(), author = hit.short, kw = hit.kw }
                hit.applied = true
                AI.NotifyUI()
                return true
            end
        end
    end
    local send = (C_ChatInfo and C_ChatInfo.SendChatMessage) or SendChatMessage
    if not send then return false end
    local text = RD.BuildApplyText(hit)
    local ok = pcall(send, text, "WHISPER", nil, hit.author)
    if ok then
        RD.applied[ak] = { t = clock(), author = hit.short, kw = hit.kw }
        hit.applied = true
        AI.Print(string.format(L("求组雷达：已密 |cff33ff99%s|r（%s）—— 10 分钟内收到其邀请将自动进队", "Radar: whispered |cff33ff99%s|r (%s) - auto-accepting invite for 10 min"), hit.short, text))
        AI.NotifyUI()
    end
    return ok
end

function RD.IgnoreAuthor(hit)
    if not (hit and hit.author) then return end
    RD.ignored[nameKey(hit.author)] = true
    if RD.HideToast then RD.HideToast() end
    AI.NotifyUI()
end

function RD.OnPartyInvite(inviter)
    inviter = clean(inviter)
    if type(inviter) ~= "string" or inviter == "" then return false end
    local ak = nameKey(inviter)
    local a = RD.applied[ak]
    if not a or (clock() - a.t > RD.APPLY_WIN) then return false end
    -- 尊重帐篷防丢保护
    local LY = ns.Layer
    if LY and LY.TentHold and LY.TentHold(inviter) then return false end
    if not AcceptGroup then return false end
    local ok = pcall(AcceptGroup)
    if ok then
        RD.applied[ak] = nil
        if StaticPopup_Hide then pcall(StaticPopup_Hide, "PARTY_INVITE") end
        AI.Print(string.format(L("求组雷达：已自动接受 |cff33ff99%s|r 的组队邀请", "Radar: auto-accepted group invite from |cff33ff99%s|r"), shortName(inviter)))
    end
    return ok
end

function RD.Toggle(on)
    local r = RD.DB()
    if on == nil then on = not r.on end
    r.on = on and true or false
    if r.on then
        local kws = RD.Keywords()
        if #kws == 0 then
            AI.Print(L("求组雷达已开，但还没填关键词：请在面板里点选或输入想蹲的副本关键词", "Radar ON, please add keywords in the Auto-Invite panel"))
        else
            AI.Print(string.format(L("求组关键词雷达：|cff33ff99已开启|r（监控：%s）", "LFG Radar: |cff33ff99ON|r (%s)"), table.concat(kws, " / ")))
        end
    else
        if RD.HideToast then RD.HideToast() end
        AI.Print(L("求组关键词雷达：|cff999999已关闭|r", "LFG Radar: |cff999999OFF|r"))
    end
    AI.NotifyUI()
    return r.on
end

function RD.PermanentDisable()
    local r = RD.DB()
    r.on = false
    r.toast = false
    if RD.HideToast then RD.HideToast() end
    AI.Print(L("求组关键词雷达已永久关闭（随时可用 /gi 雷达 重新打开）", "LFG Radar permanently disabled (/gi radar to re-enable)"))
    AI.NotifyUI()
end

-- ---------- 事件绑定 ----------
local rev = CreateFrame("Frame")
RD.ev = rev
for _, e in ipairs({ "CHAT_MSG_CHANNEL", "CHAT_MSG_YELL", "CHAT_MSG_GUILD", "PARTY_INVITE_REQUEST" }) do
    pcall(rev.RegisterEvent, rev, e)
end
rev:SetScript("OnEvent", function(_, e, a1, a2, _, _, _, _, _, _, a9, _, _, a12)
    if e == "PARTY_INVITE_REQUEST" then
        pcall(RD.OnPartyInvite, a1)
    else
        pcall(RD.OnChat, e, a1, a2, a9, a12)
    end
end)
