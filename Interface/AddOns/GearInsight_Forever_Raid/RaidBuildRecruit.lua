-- 无限「团本」页签 · 开团按缺口喊话 & 私聊自动匹配进组（RB.Rec，12-18）
--   · 按当前 8 队模板实时缺口动态生成喊话词（不带插件名、不提装等，完全合规）
--   · 一键喊话：严格只在玩家点击按钮时发送（硬件事件，绝不定时自动刷屏）；默认勾选世界 / 大脚世界 / 寻求组队 / 公会
--   · 私聊自动进组：开关默认关，团长点「开始招人」开启；收到 CHAT_MSG_WHISPER 时用暴雪原生职业（GUID）+ 关键词识别职责，
--     对照 RB.NeedFit（扣减在途已邀人数防止拉爆同坑）符合即直接 API.invite + 自动转团 + 预记职责；
--     若 12.0 硬件锁拦截邀请，自动降级放入「待拉队列」供团长一键秒拉；绝不自动密陌生人骚扰
local _, ns = ...; ns = _G.GearInsightForever or ns
local L = function(cn, en) return ns.L(cn, en) end
local R = ns.Raid
local RB = R and R.RB
if not RB or RB.Rec then return end
local API = R.API
local S = ns.RaidScan

local Rec = {}
RB.Rec = Rec
Rec.SHOUT_CD = 45    -- 秒：防手滑连点刷屏提示
Rec.INV_CD = 15      -- 秒：同一人 15 秒内只邀一次
Rec.PEND_TTL = 60    -- 秒：已发出邀请在途占位 60 秒（防 5 个坦克同时密进来全拉进组）
Rec.pending = {}     -- [key] = { key, name, cls, kind, spec, at }
Rec.queue = {}       -- { { key, sender, cls, kind, spec, slot, at } } 12.0 硬件锁兜底待点队列
Rec.invCD = {}       -- [key] = clock
Rec.invited = 0
Rec.lastShout = 0

local function clock() return (GetTime and GetTime()) or API.now() end
local function trim(s) return (tostring(s or ""):gsub("^[ \t\r\n]+", ""):gsub("[ \t\r\n]+$", "")) end
local function lowASCII(s) return (tostring(s or ""):gsub("[A-Z]", function(c) return c:lower() end)) end

-- 存档存进 RB.DB()：recOn（默认关）、recNote（喊话备注）、recCh（频道勾选表）
function Rec.DB()
    local d = RB.DB()
    if type(d.recOn) ~= "boolean" then d.recOn = false end
    if type(d.recNote) ~= "string" then d.recNote = "" end
    if type(d.recCh) ~= "table" then d.recCh = {} end
    return d
end
function Rec.On() return Rec.DB().recOn and true or false end
function Rec.SetOn(v)
    Rec.DB().recOn = v and true or false
    if v then Rec.invited = 0 end
    if RB.UI and RB.UI.Refresh then pcall(RB.UI.Refresh) end
end

-- ---------- 1. 按缺口动态生成喊话文案（绝不带插件名、绝不提装等）----------
local SHORT_CLS = { WARRIOR = "战", PALADIN = "骑", SHAMAN = "萨", HUNTER = "猎", ROGUE = "贼", MAGE = "法", WARLOCK = "术", PRIEST = "牧", DRUID = "德" }
local SHORT_KIND = { tank = "坦", heal = "治", melee = "近战", ranged = "远程", dps = "输出" }

function Rec.ShoutText()
    local tpl = RB.Template()
    local ppl = RB.People()
    local st = RB.Stats(tpl.slots, ppl)
    local title = trim(tpl.title or "")
    if title == "" then title = L("团本", "Raid") end
    if #st.miss == 0 then
        return nil, "full"
    end
    local parts = {}
    for _, m in ipairs(st.miss) do
        local sub = {}
        for _, c in ipairs(RB.CLASSES) do
            local n = m.cls[c]
            if n then sub[#sub + 1] = (SHORT_CLS[c] or S.ClsName(c)) .. (n > 1 and tostring(n) or "") end
        end
        local s = tostring(m.n) .. (SHORT_KIND[m.kind] or m.kind)
        if #sub > 0 and #sub <= 4 then s = s .. "(" .. table.concat(sub, "/") .. ")" end
        parts[#parts + 1] = s
    end
    local note = trim(Rec.DB().recNote)
    local msg = string.format("%s 缺%s", title, table.concat(parts, " "))
    if note ~= "" then msg = msg .. "，" .. note end
    msg = msg .. "，M我带职业专精"
    if #msg > 240 then msg = msg:sub(1, 240) end
    return msg
end

-- ---------- 2. 频道列表 & 一键手动喊话（硬件点击事件调用）----------
local DEF_CH_KEYS = { "大脚", "世界", "寻求组队", "組隊", "world", "lookingforgroup", "lfg" }
local function isDefaultCh(name)
    local lw = lowASCII(name)
    for _, k in ipairs(DEF_CH_KEYS) do if lw:find(k, 1, true) then return true end end
    return false
end

function Rec.Channels()
    local out = {}
    if GetChannelList then
        local t = { GetChannelList() }
        for i = 1, #t, 3 do
            local id, name = tonumber(t[i]), t[i + 1]
            if id and type(name) == "string" and name ~= "" then
                local ours = ns.Layer and ns.Layer.IsOurChannel and ns.Layer.IsOurChannel(name)
                if not ours then out[#out + 1] = { id = id, name = name, def = isDefaultCh(name) } end
            end
        end
    end
    if IsInGuild and select(2, pcall(IsInGuild)) then
        out[#out + 1] = { guild = true, name = L("公会", "Guild"), def = true }
    end
    return out
end

function Rec.ChanOn(name, def)
    local v = Rec.DB().recCh[name]
    if v == nil then return def and true or false end
    return v and true or false
end
function Rec.ToggleChan(name, def)
    Rec.DB().recCh[name] = not Rec.ChanOn(name, def)
end

-- 仅由玩家点击【一键喊话】按钮调用
function Rec.Shout()
    local text, why = Rec.ShoutText()
    if not text then
        R.Print(L("开团招人：当前模板坑位已满（或还没设置坑位），无需喊话", "Recruit: template is full or empty"))
        return false, why
    end
    local now = clock()
    local left = Rec.SHOUT_CD - (now - (Rec.lastShout or 0))
    if Rec.lastShout > 0 and left > 0 then
        R.Print(string.format(L("开团招人：距上次喊话还差 %d 秒（防刷屏）", "Recruit: wait %d s before shouting again"), math.ceil(left)))
        return false, "cd"
    end
    local send = (C_ChatInfo and C_ChatInfo.SendChatMessage) or SendChatMessage
    if not send then return false, "nosend" end
    local sent = 0
    for _, c in ipairs(Rec.Channels()) do
        if Rec.ChanOn(c.name, c.def) then
            local ok
            if c.guild then ok = pcall(send, text, "GUILD")
            else ok = pcall(send, text, "CHANNEL", nil, c.id) end
            if ok then sent = sent + 1 end
        end
    end
    if sent > 0 then
        Rec.lastShout = now
        R.Print(string.format(L("开团招人：已发往 %d 个频道：%s", "Recruit: shouted to %d channels: %s"), sent, text))
        return true, sent
    end
    R.Print(L("开团招人：未勾选任何可用频道，请点「频道 ▼」勾选", "Recruit: no channels selected"))
    return false, "nochan"
end

-- ---------- 3. 私聊解析（原生职业 GUID + 职责/专精关键词）----------
local PURE_KIND = { HUNTER = "ranged", MAGE = "ranged", WARLOCK = "ranged", ROGUE = "melee" }
local CLS_WORDS = {
    { "WARRIOR", { "防战", "狂暴战", "武器战", "战士", "战t", "战坦", "kbz", "fz", "warr" } },
    { "PALADIN", { "防骑", "奶骑", "惩戒骑", "圣骑", "骑士", "fq", "nq", "cjq", "pala" } },
    { "SHAMAN", { "奶萨", "增强萨", "元素萨", "萨满", "ns", "zqs", "yss", "sham" } },
    { "HUNTER", { "射击猎", "兽王猎", "生存猎", "猎人", "lr", "hunt" } },
    { "ROGUE", { "盗贼", "贼", "dz", "rogue" } },
    { "MAGE", { "冰法", "火法", "奥法", "法师", "fs", "mage" } },
    { "WARLOCK", { "术士", "ss", "lock" } },
    { "PRIEST", { "暗牧", "戒律牧", "神牧", "奶牧", "牧师", "am", "ms", "priest" } },
    { "DRUID", { "熊t", "熊德", "熊坦", "猫德", "奶德", "鸟德", "咕咕", "德鲁伊", "小德", "xd", "nd", "druid" } },
}
local function hasAny(s, list)
    for _, w in ipairs(list) do if s:find(w, 1, true) then return true end end
    return false
end

function Rec.ClassFromGUID(guid)
    if type(guid) ~= "string" or guid == "" then return nil end
    if C_PlayerInfo and C_PlayerInfo.GetClass and PlayerLocation and PlayerLocation.CreateFromGUID then
        local ok, loc = pcall(PlayerLocation.CreateFromGUID, PlayerLocation, guid)
        if ok and loc then
            local ok2, _, file = pcall(C_PlayerInfo.GetClass, loc)
            if ok2 and type(file) == "string" and file ~= "" then return file end
        end
    end
    if GetPlayerInfoByGUID then
        local ok, _, file = pcall(GetPlayerInfoByGUID, guid)
        if ok and type(file) == "string" and file ~= "" then return file end
    end
    return nil
end

-- 解析私聊：(msg, guid) → cls, kind, spec（只用原生职业与对方自报职责）
function Rec.ParseWhisper(msg, guid)
    local s = lowASCII(trim(msg):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""))
    if s == "" then return nil end
    local cls = Rec.ClassFromGUID(guid)
    if not cls then
        for _, row in ipairs(CLS_WORDS) do
            if hasAny(s, row[2]) then cls = row[1]; break end
        end
    end
    local kind, spec
    if hasAny(s, { "防战", "防护", "防骑", "熊t", "熊坦", "熊德", "主坦", "副坦", "坦克", "拉怪", "mt", "ot", "tank", "fz", "fq" }) then
        kind = "tank"
        if cls == "DRUID" then spec = "野性" elseif cls == "WARRIOR" or cls == "PALADIN" then spec = "防护" end
    elseif hasAny(s, { "治疗", "奶骑", "奶萨", "奶德", "奶牧", "神牧", "戒律", "神圣", "恢复", "奶", "nq", "ns", "nd", "heal" }) then
        kind = "heal"
        if hasAny(s, { "戒律" }) then spec = "戒律" elseif hasAny(s, { "恢复" }) then spec = "恢复" elseif hasAny(s, { "神圣", "神牧", "奶骑" }) then spec = "神圣" end
    elseif hasAny(s, { "暗牧", "元素", "鸟德", "咕咕", "平衡", "am", "yss", "远程", "ranged" }) then
        kind = "ranged"
        if hasAny(s, { "暗牧", "am" }) then spec = "暗影" elseif hasAny(s, { "元素", "yss" }) then spec = "元素" elseif hasAny(s, { "鸟", "咕咕", "平衡" }) then spec = "平衡" end
    elseif hasAny(s, { "惩戒", "狂暴", "武器", "增强", "猫德", "近战", "cjq", "kbz", "zqs", "melee" }) then
        kind = "melee"
        if hasAny(s, { "惩戒", "cjq" }) then spec = "惩戒" elseif hasAny(s, { "增强", "zqs" }) then spec = "增强" elseif hasAny(s, { "猫" }) then spec = "野性" end
    end
    if not kind and cls and PURE_KIND[cls] then kind = PURE_KIND[cls] end
    return cls, kind, spec
end

-- ---------- 4. 在途占位 + 自动邀请 / 12.0 硬件锁待拉队列 ----------
local function prunePending()
    local now = clock()
    local inTeam = {}
    for _, p in ipairs(RB.People()) do if p.key then inTeam[p.key] = true end end
    local extra = {}
    for k, x in pairs(Rec.pending) do
        if inTeam[k] or now - x.at > Rec.PEND_TTL then Rec.pending[k] = nil
        else extra[#extra + 1] = x end
    end
    return extra, inTeam
end

local function canInvite()
    if not API.inGroup() then return true end
    if API.isLeader() then return true end
    if API.inRaid() and UnitIsGroupAssistant and select(2, pcall(UnitIsGroupAssistant, "player")) then return true end
    return false
end

function Rec.DoInvite(sender, cls, kind, spec, slotIdx)
    local key = S.Key(sender)
    if not canInvite() then
        R.Print(string.format(L("开团招人：%s 符合缺口，但你不是团长/助理无法邀请", "Recruit: %s fits but you lack invite permission"), sender))
        return false, "notlead"
    end
    -- 预记他的职责，进团瞬间自动对坑位
    if kind then RB.SetOverride(key, kind) end
    if API.inGroup() and not API.inRaid() and API.isLeader() then
        API.convertToRaid()
    elseif not API.inGroup() then
        R.pendingRaid = true
    end
    local ok = pcall(API.invite, sender)
    if ok then
        Rec.invCD[key] = clock()
        Rec.pending[key] = { key = key, name = sender, cls = cls, kind = kind, spec = spec, at = clock() }
        Rec.invited = (Rec.invited or 0) + 1
        R.Print(string.format(L("开团招人：已邀请 %s（%s · 坑位 #%d）", "Recruit: invited %s (%s · slot #%d)"), sender, cls and S.ClsName(cls) or "?", slotIdx or 0))
        -- 若邀完之后所有缺口已满，提示团长
        if not Rec.ShoutText() then
            R.Print(L("开团招人：模板缺口已全部邀满，可停止招人！", "Recruit: all template slots filled!"))
        end
        if RB.UI and RB.UI.Refresh then pcall(RB.UI.Refresh) end
        return true
    end
    -- 12.0 若因硬件事件保护拦截无点击邀请，放进「待拉队列」供团长点按钮秒拉
    for _, q in ipairs(Rec.queue) do if q.key == key then return false, "queued" end end
    Rec.queue[#Rec.queue + 1] = { key = key, sender = sender, cls = cls, kind = kind, spec = spec, slot = slotIdx, at = clock() }
    R.Print(string.format(L("开团招人：%s 符合缺口（请点「待拉 %d」按钮一键邀请）", "Recruit: %s fits - click Quick Invite (%d)"), sender, #Rec.queue))
    if RB.UI and RB.UI.Refresh then pcall(RB.UI.Refresh) end
    return false, "queued"
end

function Rec.InviteNext()
    local q = table.remove(Rec.queue, 1)
    if not q then return false end
    return Rec.DoInvite(q.sender, q.cls, q.kind, q.spec, q.slot)
end

-- 私聊入口：只筛选符合缺口的，绝不自动回复陌生人
function Rec.OnWhisper(msg, sender, guid)
    if not Rec.On() then return false, "off" end
    if type(sender) ~= "string" or sender == "" then return false, "nosender" end
    local key = S.Key(sender)
    local now = clock()
    if Rec.invCD[key] and now - Rec.invCD[key] < Rec.INV_CD then return false, "cd" end
    local extra, inTeam = prunePending()
    if inTeam[key] then return false, "inteam" end
    local cls, kind, spec = Rec.ParseWhisper(msg, guid)
    if not (cls or kind) then return false, "nomatch" end
    -- 混合职业没写明职责时，只在明确写出「111/zu/进组/带/申请」且该职业有任意缺口时才尝试匹配
    if not kind and cls then
        local lw = lowASCII(trim(msg))
        if not hasAny(lw, { "111", "11", "zu", "组", "进团", "进组", "申请", "报", "来" }) then return false, "norole" end
        local bestF, bestI, bestK = 0, nil, nil
        for _, tryK in ipairs(RB.KINDS) do
            local f, idx = RB.NeedFit(cls, tryK, nil, extra)
            if f > bestF then bestF, bestI, bestK = f, idx, tryK end
        end
        if bestF > 0 then return Rec.DoInvite(sender, cls, bestK, nil, bestI) end
        R.Print(string.format(L("开团招人：忽略 %s（%s 缺口已满）", "Recruit: skipped %s (%s full)"), sender, S.ClsName(cls)))
        return false, "full"
    end
    local f, slotIdx = RB.NeedFit(cls, kind, spec, extra)
    if f > 0 then
        return Rec.DoInvite(sender, cls, kind, spec, slotIdx)
    end
    R.Print(string.format(L("开团招人：忽略 %s（%s 不在当前缺口内）", "Recruit: skipped %s (not needed)"), sender, cls and S.ClsName(cls) or kind))
    return false, "full"
end

-- 事件框（只监听私聊和队伍更新，不建 OnUpdate）
local rf = CreateFrame("Frame")
Rec.frame = rf
API.regEvents(rf, { "CHAT_MSG_WHISPER", "GROUP_ROSTER_UPDATE" })
rf:SetScript("OnEvent", function(_, e, a1, a2, _, _, _, _, _, _, _, _, _, a12)
    if e == "CHAT_MSG_WHISPER" then
        pcall(Rec.OnWhisper, a1, a2, a12)
    elseif e == "GROUP_ROSTER_UPDATE" then
        prunePending()
        if Rec.On() and not Rec.ShoutText() then
            Rec.SetOn(false)
            R.Print(L("开团招人：模板坑位已全部就位，已自动停止招人", "Recruit: all slots filled, auto-stopped"))
        end
    end
end)
