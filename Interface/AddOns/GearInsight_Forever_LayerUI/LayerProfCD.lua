-- GI-496：专业 CD 工作台位面共享（炼金实验室 / 大师级熔炉 / 奥术熔炉 / 工程工作台 / 织布机等 1 小时 CD 互助）
--   挂在按需加载的 GearInsight_Forever_LayerUI（零额外登录模块），复用 Layer.lua 的 GIFLY1 静默网络（公会 + 同图公共频道）：
--     · S 广播：S|id=法术ID|m=地图ID|x=0..100|y=0..100|z=层码|l=剩余秒（l=0 撤回）
--     · P 求拉：WHISPER 发 P|id=法术ID → 主人弹简洁请求条，硬件点击调 LY.Invite 拉进队；申请方 60 秒内自动接该主人邀请切位面
--   ⛔ 合规：不自动发聊天频道文字、不自动邀请（邀请只在按钮点击硬件事件里调）、提供开关可永久关
local _, ns = ...; ns = _G.GearInsightForever or ns
local LY = ns.Layer
if not LY then return end
local L = function(cn, en) return ns.L(cn, en) end

local CD = {}
ns.LayerProfCD = CD

CD.DEFAULT_DUR = 600   -- 广播默认持续 10 分钟（可提前手动结束）
CD.BEAT_SEC = 60       -- 共享中心跳补发间隔
CD.ACCEPT_WIN = 60     -- 点击「请他拉我」后自动接受该主人邀请窗口（秒）
CD.REQ_TTL = 90        -- 主人侧待拉请求过期时间（秒）

-- 全部可放置专业工作台（来自 DB2 ProfData / ProfRecipes，300 级优先排前）
CD.STATIONS = {
    { id = 1263078, zh = "炼金实验室",         en = "Alchemy Laboratory",       sk = 300, prof = "alchemy" },
    { id = 1263073, zh = "大师级熔炉",         en = "Master Forge",             sk = 300, prof = "blacksmithing" },
    { id = 1263082, zh = "奥术熔炉",           en = "Arcane Forge",             sk = 300, prof = "enchanting" },
    { id = 1263083, zh = "无政府主义者的工作台", en = "Anarchist's Workbench",    sk = 300, prof = "engineering" },
    { id = 1263080, zh = "织布机",             en = "Loom",                     sk = 300, prof = "tailoring" },
    { id = 1263079, zh = "缝纫机",             en = "Sewing Machine",           sk = 300, prof = "leatherworking" },
    { id = 1263067, zh = "铁炉",               en = "Iron Oven",                sk = 300, prof = "cooking" },
    { id = 1263071, zh = "熔火铸造厂",         en = "Molten Foundry",           sk = 300, prof = "mining" },
    { id = 1263070, zh = "种子杂交器",         en = "Seed Hybridizer",          sk = 300, prof = "herbalism" },
    { id = 1263001, zh = "瘟疫医生实验室",     en = "Plague Doctor's Lab",      sk = 300, prof = "firstaid" },
    { id = 1263005, zh = "发酵桶",             en = "Fermenter",                sk = 140, prof = "alchemy" },
    { id = 1263041, zh = "铁砧",               en = "Anvil",                    sk = 140, prof = "blacksmithing" },
    { id = 1263056, zh = "奥术回收器",         en = "Arcane Salvager",          sk = 140, prof = "enchanting" },
    { id = 1263031, zh = "制革架",             en = "Tanning Rack",             sk = 140, prof = "leatherworking" },
    { id = 1263032, zh = "纺车",               en = "Spinning Wheel",           sk = 140, prof = "tailoring" },
}
CD.BY_ID = {}
for _, st in ipairs(CD.STATIONS) do CD.BY_ID[st.id] = st end

CD.shares = {}   -- [ownerShort] = { id, owner, full, m, x, y, z, exp, via, at }
CD.mine = nil    -- { id, m, x, y, z, exp, beatAt }
CD.wanted = {}   -- [ownerShort] = expireAt（我请求过他拉我 → 60s 内自动接他的邀请）
CD.reqs = {}     -- { { who, full, id, via, at }, ... } 主人侧待拉队列

local function now() return GetTime and GetTime() or 0 end
local function short(n) return type(n) == "string" and (n:match("^([^%-]+)") or n) or nil end
local function stName(id)
    local st = CD.BY_ID[tonumber(id) or 0]
    return st and L(st.zh, st.en) or ("#" .. tostring(id or "?"))
end
function CD.PopEnabled() return LY.DB().profCdPop ~= false end
function CD.SetPopEnabled(v) LY.DB().profCdPop = v and nil or false end

local function spellKnown(id)
    if C_SpellBook and C_SpellBook.IsSpellKnown then
        local ok, v = pcall(C_SpellBook.IsSpellKnown, id)
        if ok then return v and true or false end
    end
    if IsSpellKnown then
        local ok, v = pcall(IsSpellKnown, id)
        if ok then return v and true or false end
    end
    return false
end

local function spellCooldownLeft(id)
    local start, dur
    if C_Spell and C_Spell.GetSpellCooldown then
        local ok, info = pcall(C_Spell.GetSpellCooldown, id)
        if ok and type(info) == "table" then start, dur = info.startTime, info.duration end
    elseif GetSpellCooldown then
        local ok, s, d = pcall(GetSpellCooldown, id)
        if ok then start, dur = s, d end
    end
    if ns.Secret and (ns.Secret(start) or ns.Secret(dur)) then return 0 end
    start, dur = tonumber(start) or 0, tonumber(dur) or 0
    if start > 0 and dur > 1.5 then
        local left = start + dur - now()
        return left > 0 and left or 0
    end
    return 0
end

local function myPos()
    local m = C_Map and C_Map.GetBestMapForUnit and select(2, pcall(C_Map.GetBestMapForUnit, "player"))
    if type(m) ~= "number" then m = select(1, LY.Mine()) end
    local x, y = 0, 0
    if m and C_Map and C_Map.GetPlayerMapPosition then
        local ok, pos = pcall(C_Map.GetPlayerMapPosition, m, "player")
        if ok and pos and pos.GetXY then
            local ok2, px, py = pcall(pos.GetXY, pos)
            if ok2 and type(px) == "number" and type(py) == "number" then
                x = math.floor(px * 100 + 0.5)
                y = math.floor(py * 100 + 0.5)
            end
        end
    end
    return m, x, y
end

-- 我已学会的可放置工作台列表（含冷却剩余秒）
function CD.MyStations()
    local out = {}
    for _, st in ipairs(CD.STATIONS) do
        if spellKnown(st.id) then
            out[#out + 1] = { st = st, cd = spellCooldownLeft(st.id) }
        end
    end
    return out
end

local function fmtMin(sec)
    sec = math.max(0, math.floor(sec or 0))
    if sec < 60 then return sec .. "s" end
    return math.ceil(sec / 60) .. "m"
end

-- ---------- 广播我放的工作台 / 撤回 ----------
local function sendShareMsg(id, m, x, y, z, leftSec)
    local msg = LY.Encode("S", {
        id = id,
        m = m or 0,
        x = x or 0,
        y = y or 0,
        z = z or 0,
        l = math.max(0, math.floor(leftSec or 0)),
    })
    if IsInGuild and IsInGuild() then LY.Queue("GUILD", msg) end
    if LY.DB().pub then LY.Queue("PUB", msg) end
end

function CD.Broadcast(spellId, dur)
    local st = CD.BY_ID[tonumber(spellId) or 0]
    if not st then return false end
    local m, x, y = myPos()
    local _, z = LY.Mine()
    local d = tonumber(dur) or CD.DEFAULT_DUR
    local t = now()
    CD.mine = { id = st.id, m = m or 0, x = x or 0, y = y or 0, z = z, exp = t + d, beatAt = t }
    sendShareMsg(st.id, m, x, y, z, d)
    LY.dirty = true
    ns.Print(string.format(L("已广播共享【%s】（%s %d,%d，持续 %d 分钟）：别人点「请他拉我」会弹窗提示你邀请",
        "Sharing [%s] (%s %d,%d, %d min): others can request an invite to your layer"),
        L(st.zh, st.en), m and LY.MapName(m) or "?", x or 0, y or 0, math.floor(d / 60)))
    return true
end

function CD.StopBroadcast(silent)
    if not CD.mine then return false end
    local id, m, x, y, z = CD.mine.id, CD.mine.m, CD.mine.x, CD.mine.y, CD.mine.z
    CD.mine = nil
    sendShareMsg(id, m, x, y, z, 0)
    LY.dirty = true
    if not silent then
        ns.Print(string.format(L("已结束【%s】的位面共享", "Stopped sharing [%s]"), stName(id)))
    end
    return true
end

-- ---------- 导航插钉 ----------
function CD.Pin(entry)
    if not (entry and entry.m and entry.m > 0 and entry.x and entry.y and entry.x > 0 and entry.y > 0) then
        ns.Print(L("该工作台没有坐标信息", "No coordinates available for this station"))
        return false
    end
    if C_Map and C_Map.SetUserWaypoint and UiMapPoint and UiMapPoint.CreateFromCoordinates then
        local ok, pt = pcall(UiMapPoint.CreateFromCoordinates, entry.m, entry.x / 100, entry.y / 100)
        if ok and pt then
            pcall(C_Map.SetUserWaypoint, pt)
            if C_SuperTrack and C_SuperTrack.SetSuperTrackedUserWaypoint then pcall(C_SuperTrack.SetSuperTrackedUserWaypoint, true) end
            ns.Print(string.format(L("已在地图标记 %s 的【%s】（%s %d,%d）", "Pinned %s's [%s] (%s %d,%d)"),
                entry.owner or "?", stName(entry.id), LY.MapName(entry.m), entry.x, entry.y))
            return true
        end
    end
    ns.Print(string.format(L("%s 的【%s】位置：%s (%d, %d)", "%s's [%s]: %s (%d, %d)"),
        entry.owner or "?", stName(entry.id), LY.MapName(entry.m), entry.x, entry.y))
    return false
end

-- ---------- 请求别人拉我去他的工作台位面 ----------
function CD.AskPull(ownerShort)
    local e = ownerShort and CD.shares[ownerShort]
    if not e or e.exp <= now() then
        ns.Print(L("该工作台共享已过期", "This station share has expired"))
        return false
    end
    if LY.InCombat and LY.InCombat() then
        ns.Print(L("战斗中无法请求切位面", "Cannot request while in combat"))
        return false
    end
    if IsInGroup and IsInGroup() then
        ns.Print(L("你已在队伍中，请先离队再请求拉你过去", "Leave your current group before asking for an invite"))
        return false
    end
    CD.wanted[ownerShort] = now() + CD.ACCEPT_WIN
    local msg = LY.Encode("P", { id = e.id })
    local dist = "WHISPER:" .. (e.full or ownerShort)
    if not (LY._rawSend and LY._rawSend(dist, msg)) then LY.Queue(dist, msg, true) end
    LY.dirty = true
    ns.Print(string.format(L("已向 %s 发送蹭【%s】请求，对方点邀请后会自动进组切位面", "Requested [%s] layer invite from %s (will auto-accept for 60s)"),
        ownerShort, stName(e.id)))
    return true
end

-- 60 秒内收到目标工作台主人的邀请 → 自动同意进组切位面
LY.AddAcceptRule(function(inviter)
    local s = short(inviter)
    local exp = s and CD.wanted[s]
    if exp and exp >= now() then
        CD.wanted[s] = nil
        return L("蹭专业工作台", "profession station share"), "profcd"
    end
end)

-- ---------- 清理过期共享 & 待拉队列 ----------
function CD.Prune()
    local t = now()
    for k, e in pairs(CD.shares) do
        if (e.exp or 0) <= t then CD.shares[k] = nil; LY.dirty = true end
    end
    for k, exp in pairs(CD.wanted) do
        if exp <= t then CD.wanted[k] = nil end
    end
    for i = #CD.reqs, 1, -1 do
        if t - (CD.reqs[i].at or 0) > CD.REQ_TTL then table.remove(CD.reqs, i); LY.dirty = true end
    end
end

function CD.List()
    CD.Prune()
    local myM = select(1, LY.Mine())
    local list = {}
    for _, e in pairs(CD.shares) do list[#list + 1] = e end
    table.sort(list, function(a, b)
        local ag, bg = (a.via == "guild") and 1 or 0, (b.via == "guild") and 1 or 0
        if ag ~= bg then return ag > bg end
        local am, bm = (myM and a.m == myM) and 1 or 0, (myM and b.m == myM) and 1 or 0
        if am ~= bm then return am > bm end
        local as = (CD.BY_ID[a.id] and CD.BY_ID[a.id].sk or 0)
        local bs = (CD.BY_ID[b.id] and CD.BY_ID[b.id].sk or 0)
        if as ~= bs then return as > bs end
        return (a.exp or 0) > (b.exp or 0)
    end)
    return list
end

-- ---------- 顶部弹窗 1：刚放工作台时问要不要广播共享 ----------
local castPop
local function showCastPop(st)
    if not CD.PopEnabled() then return end
    if (LY.InCombat and LY.InCombat()) or (LY.InInstance and LY.InInstance()) then return end
    if ns.QuietToday and ns.QuietToday() then return end
    if not castPop then
        local f = CreateFrame("Frame", "GearInsightForeverProfCDCastPop", UIParent, BackdropTemplateMixin and "BackdropTemplate" or nil)
        f:SetSize(520, 62); f:SetPoint("TOP", UIParent, "TOP", 0, -162); f:SetFrameStrata("DIALOG"); f:SetClampedToScreen(true)
        if f.SetBackdrop then
            pcall(f.SetBackdrop, f, { bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\Buttons\\WHITE8x8", edgeSize = 1 })
            f:SetBackdropColor(0.04, 0.05, 0.08, 0.94); f:SetBackdropBorderColor(0.85, 0.68, 0.25, 0.9)
        end
        f.t = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        f.t:SetPoint("TOPLEFT", 10, -8); f.t:SetPoint("TOPRIGHT", -10, -8); f.t:SetJustifyH("LEFT")
        f.yes = ns.Button(f, L("广播位面共享", "Share station"), 116, 22, function()
            local id = f._id; f:Hide()
            if id then CD.Broadcast(id) end
        end)
        f.yes:SetPoint("BOTTOMLEFT", 10, 8)
        f.no = ns.Button(f, L("不共享", "Skip"), 72, 22, function() f:Hide() end)
        f.no:SetPoint("LEFT", f.yes, "RIGHT", 8, 0)
        f.off = ns.Button(f, L("不再提示", "Don't ask"), 82, 22, function()
            f:Hide(); CD.SetPopEnabled(false)
            ns.Print(L("已关闭放专业工作台时的共享弹窗，可在「位面」页重新开启", "Disabled station share popups (re-enable in the Layers tab)"))
        end)
        f.off:SetPoint("BOTTOMRIGHT", -10, 8)
        f:Hide()
        castPop = f
    end
    local m, x, y = myPos()
    castPop._id = st.id
    castPop._at = now()
    castPop.t:SetText(string.format(L("你放下了 |cffffd100【%s】|r（%s %d,%d），要广播给公会 / 同图位面共享吗？",
        "You placed |cffffd100[%s]|r (%s %d,%d). Share it with guild / nearby layer users?"),
        L(st.zh, st.en), m and LY.MapName(m) or "?", x or 0, y or 0))
    castPop:Show()
    local at = castPop._at
    if C_Timer and C_Timer.After then
        C_Timer.After(25, function() if castPop and castPop._at == at then castPop:Hide() end end)
    end
end

-- ---------- 顶部弹窗 2：主人收到「请他拉我」请求 → 硬件点击邀请 ----------
local reqPop
local function refreshReqPop()
    CD.Prune()
    local top = CD.reqs[1]
    if not top or (LY.InCombat and LY.InCombat()) then
        if reqPop then reqPop:Hide() end
        return
    end
    if not reqPop then
        local f = CreateFrame("Frame", "GearInsightForeverProfCDReqPop", UIParent, BackdropTemplateMixin and "BackdropTemplate" or nil)
        f:SetSize(500, 36); f:SetPoint("TOP", UIParent, "TOP", 0, -120); f:SetFrameStrata("HIGH"); f:SetClampedToScreen(true)
        if f.SetBackdrop then
            pcall(f.SetBackdrop, f, { bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\Buttons\\WHITE8x8", edgeSize = 1 })
            f:SetBackdropColor(0.04, 0.06, 0.1, 0.94); f:SetBackdropBorderColor(0.35, 0.8, 0.55, 0.92)
        end
        f.t = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        f.t:SetPoint("LEFT", 10, 0); f.t:SetPoint("RIGHT", -156, 0); f.t:SetJustifyH("LEFT")
        f.inv = ns.Button(f, L("邀请进队", "Invite"), 78, 22, function()
            local r = table.remove(CD.reqs, 1)
            if r then
                local ok = LY.Invite(r.full or r.who)
                if ok then
                    ns.Print(string.format(L("已邀请 %s 进组使用【%s】", "Invited %s for [%s]"), r.who or "?", stName(r.id)))
                end
            end
            LY.dirty = true
            refreshReqPop()
        end)
        f.inv:SetPoint("RIGHT", -72, 0)
        f.ign = ns.Button(f, L("忽略", "Skip"), 56, 22, function()
            table.remove(CD.reqs, 1)
            LY.dirty = true
            refreshReqPop()
        end)
        f.ign:SetPoint("RIGHT", -10, 0)
        f:Hide()
        reqPop = f
    end
    local tag = (top.via == "guild") and ("|cff33ff66" .. L("[公会]", "[Guild]") .. "|r ") or ("|cff88bbff" .. L("[同图]", "[Pub]") .. "|r ")
    local extra = (#CD.reqs > 1) and (" |cff999999(+" .. (#CD.reqs - 1) .. ")|r") or ""
    reqPop.t:SetText(tag .. string.format(L("|cffffd100%s|r 想用你的【%s】", "|cffffd100%s|r wants to use your [%s]"), top.who or "?", stName(top.id)) .. extra)
    reqPop:Show()
end
CD._refreshReqPop = refreshReqPop

-- ---------- 协议处理器（S 广播 / P 求拉） ----------
LY.handlers.S = function(t, s, via, sender)
    local id = tonumber(t.id)
    if not (id and CD.BY_ID[id]) then return end
    local left = tonumber(t.l) or 0
    if left <= 0 then
        if CD.shares[s] then CD.shares[s] = nil; LY.dirty = true end
        return
    end
    if left > 3600 then left = 3600 end
    local z = tonumber(t.z)
    if z == 0 then z = nil end
    local m = tonumber(t.m) or 0
    local prev = CD.shares[s]
    CD.shares[s] = {
        id = id,
        owner = s,
        full = sender or s,
        m = m,
        x = tonumber(t.x) or 0,
        y = tonumber(t.y) or 0,
        z = z,
        exp = now() + left,
        via = (prev and prev.via == "guild") and "guild" or via,
        at = now(),
    }
    if m > 0 and z and LY.Remember then LY.Remember(m, z) end
    LY.dirty = true
end

LY.handlers.P = function(t, s, via, sender)
    local id = tonumber(t.id) or (CD.mine and CD.mine.id) or 0
    if not (CD.mine and (id == 0 or id == CD.mine.id)) then return end
    if (CD.mine.exp or 0) <= now() then return end
    for _, r in ipairs(CD.reqs) do
        if r.who == s then r.at = now(); refreshReqPop(); return end
    end
    local isGuild = LY.peers and LY.peers[s] and LY.peers[s].via and LY.peers[s].via.guild ~= nil
    CD.reqs[#CD.reqs + 1] = { who = s, full = sender or s, id = CD.mine.id, via = isGuild and "guild" or (via or "whisper"), at = now() }
    LY.dirty = true
    refreshReqPop()
end

-- ---------- 监听玩家施放专业工作台法术 + 周期补发心跳 ----------
function CD.OnCast(spellId)
    local st = CD.BY_ID[tonumber(spellId) or 0]
    if not st then return end
    showCastPop(st)
end

local castEv = CreateFrame("Frame")
if castEv.RegisterUnitEvent then pcall(castEv.RegisterUnitEvent, castEv, "UNIT_SPELLCAST_SUCCEEDED", "player")
else pcall(castEv.RegisterEvent, castEv, "UNIT_SPELLCAST_SUCCEEDED") end
castEv:SetScript("OnEvent", function(_, _, unit, _, spellId)
    if unit ~= "player" then return end
    if ns.Secret and ns.Secret(spellId) then return end
    pcall(CD.OnCast, spellId)
end)

LY.OnTick(function()
    CD.Prune()
    if CD.mine then
        local t = now()
        local left = CD.mine.exp - t
        if left <= 0 then
            CD.StopBroadcast(true)
        elseif t - (CD.mine.beatAt or 0) >= CD.BEAT_SEC then
            CD.mine.beatAt = t
            local _, z = LY.Mine()
            if z then CD.mine.z = z end
            sendShareMsg(CD.mine.id, CD.mine.m, CD.mine.x, CD.mine.y, CD.mine.z, left)
        end
    end
end)

-- ---------- 「位面」页签卡片渲染 ----------
local function mkBtn(parent, text, w, h, fn)
    local b = ns.Button and ns.Button(parent, text, w, h, fn)
    if b then return b end
    b = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
    b:SetSize(w, h); b:SetText(text); b:SetScript("OnClick", fn)
    return b
end

local function openPublishMenu(anchor, page)
    if not (ns.PopMenu and ns.PopMenu.Show) then
        -- 降级：直接发第一个已学会的，或默认炼金实验室
        local mine = CD.MyStations()
        local pick = (mine[1] and mine[1].st.id) or CD.STATIONS[1].id
        CD.Broadcast(pick)
        if page and page.refreshNow then page.refreshNow() end
        return
    end
    local items = {}
    local mine = CD.MyStations()
    local seen = {}
    for _, m in ipairs(mine) do
        seen[m.st.id] = true
        local cdTxt = m.cd > 0 and (" |cff999999(CD " .. fmtMin(m.cd) .. ")|r") or (" |cff33ff66" .. L("就绪", "Ready") .. "|r")
        items[#items + 1] = { text = L(m.st.zh, m.st.en) .. cdTxt, fn = function()
            CD.Broadcast(m.st.id); if page and page.refreshNow then page.refreshNow() end
        end }
    end
    if #mine > 0 then items[#items + 1] = { sep = true } end
    for _, st in ipairs(CD.STATIONS) do
        if not seen[st.id] and st.sk >= 300 then
            items[#items + 1] = { text = "|cffaaaaaa" .. L(st.zh, st.en) .. "|r", fn = function()
                CD.Broadcast(st.id); if page and page.refreshNow then page.refreshNow() end
            end }
        end
    end
    ns.PopMenu.Show(anchor, items)
end

local MAX_ROWS = 6
local function ensureUI(p)
    local cached = rawget(p, "_profCdBox")
    if cached then return cached end
    local body = p.body
    local box = CreateFrame("Frame", nil, body)
    box:SetWidth(600)
    box.hd = box:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    box.hd:SetPoint("TOPLEFT", 0, 0)
    box.hd:SetText("|cffffd100" .. L("专业工作台位面共享（1 小时 CD 互助）", "Profession Station Layer Share (1h CD)") .. "|r")

    box.pubBtn = mkBtn(box, L("发布工作台", "Share station"), 108, 22, function(self)
        if CD.mine then
            CD.StopBroadcast()
            if p.refreshNow then p.refreshNow() end
        else
            openPublishMenu(self, p)
        end
    end)
    box.pubBtn:SetPoint("TOPRIGHT", box, "TOPRIGHT", 0, 2)

    box.popCb = CreateFrame("CheckButton", nil, box, "UICheckButtonTemplate")
    box.popCb:SetSize(20, 20)
    box.popCb:SetPoint("RIGHT", box.pubBtn, "LEFT", -110, 0)
    box.popCb.t = box:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    box.popCb.t:SetPoint("LEFT", box.popCb, "RIGHT", 2, 0)
    box.popCb.t:SetText(L("放置时问我共享", "Ask on place"))
    box.popCb:SetScript("OnClick", function(b) CD.SetPopEnabled(b:GetChecked() and true or false) end)

    box.myCd = box:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    box.myCd:SetPoint("TOPLEFT", 2, -22); box.myCd:SetWidth(596); box.myCd:SetJustifyH("LEFT")

    box.empty = box:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    box.empty:SetPoint("TOPLEFT", 2, -40); box.empty:SetWidth(596); box.empty:SetJustifyH("LEFT")

    box.rows = {}
    for i = 1, MAX_ROWS do
        local r = CreateFrame("Frame", nil, box, BackdropTemplateMixin and "BackdropTemplate" or nil)
        r:SetSize(600, 28)
        if r.SetBackdrop then
            pcall(r.SetBackdrop, r, { bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\Buttons\\WHITE8x8", edgeSize = 1 })
            r:SetBackdropColor(0.06, 0.08, 0.12, 0.85); r:SetBackdropBorderColor(0.22, 0.28, 0.36, 0.85)
        end
        r.t = r:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        r.t:SetPoint("LEFT", 8, 0); r.t:SetPoint("RIGHT", -158, 0); r.t:SetJustifyH("LEFT")
        r.pin = mkBtn(r, L("导航", "Pin"), 52, 20, function() if r._e then CD.Pin(r._e) end end)
        r.pin:SetPoint("RIGHT", -96, 0)
        r.go = mkBtn(r, L("请他拉我", "Ask pull"), 84, 20, function()
            if r._e then CD.AskPull(r._e.owner); if p.refreshNow then p.refreshNow() end end
        end)
        r.go:SetPoint("RIGHT", -6, 0)
        r:Hide()
        box.rows[i] = r
    end
    p._profCdBox = box
    return box
end

function CD.Refresh(p, y, myM, why)
    local box = ensureUI(p)
    y = y - 8
    box:ClearAllPoints(); box:SetPoint("TOPLEFT", p.body, "TOPLEFT", 12, y)
    box.popCb:SetChecked(CD.PopEnabled())

    local t = now()
    if CD.mine and CD.mine.exp > t then
        box.pubBtn:SetText(string.format(L("结束共享(%s)", "Stop (%s)"), fmtMin(CD.mine.exp - t)))
    else
        box.pubBtn:SetText(L("发布工作台", "Share station"))
    end

    -- 我的已学工作台 CD 状态
    local mine = CD.MyStations()
    local myParts = {}
    if CD.mine and CD.mine.exp > t then
        myParts[#myParts + 1] = string.format("|cff33ff66%s【%s】%s|r", L("共享中:", "Sharing:"), stName(CD.mine.id), fmtMin(CD.mine.exp - t))
    end
    for i = 1, math.min(#mine, 4) do
        local m = mine[i]
        local s = m.cd > 0 and ("|cffaaaaaa" .. fmtMin(m.cd) .. "|r") or ("|cff33ff66" .. L("就绪", "Ready") .. "|r")
        myParts[#myParts + 1] = L(m.st.zh, m.st.en) .. ":" .. s
    end
    if #myParts == 0 then
        box.myCd:SetText("|cff999999" .. L("我的工作台：未学可放置工作台，可直接蹭公会 / 同图玩家共享的", "My stations: none learned - use guild / public shares below") .. "|r")
    else
        box.myCd:SetText(L("我的：", "Mine: ") .. table.concat(myParts, "  "))
    end

    local list = CD.List()
    local _, myZ = LY.Mine()
    local curY = -42
    if #list == 0 then
        box.empty:SetText("|cff999999" .. L("当前公会与同图暂无共享的专业工作台（放下炼金实验室等工作台后可一键广播共享）",
            "No shared profession stations right now (place an Alchemy Lab etc. to broadcast)") .. "|r")
        box.empty:Show()
        for i = 1, MAX_ROWS do box.rows[i]:Hide() end
        curY = -62
    else
        box.empty:Hide()
        for i = 1, MAX_ROWS do
            local r = box.rows[i]
            local e = list[i]
            if e then
                r._e = e
                local srcTag = (e.via == "guild") and ("|cff33ff66" .. L("公会", "Guild") .. "|r") or ("|cff88bbff" .. L("同图", "Pub") .. "|r")
                local sameL = (myM and e.m == myM and myZ and e.z and e.z == myZ)
                local layTxt = sameL and ("|cff33ff66" .. L("同层", "Same") .. "|r")
                    or (e.z and e.m > 0 and LY.LayerName(e.m, e.z) or L("层未知", "Unknown"))
                local locTxt = (e.m and e.m > 0) and string.format("%s %d,%d", LY.MapName(e.m), e.x or 0, e.y or 0) or "?"
                r.t:SetText(string.format("|cffffd100【%s】|r %s %s · %s · %s · |cffaaaaaa%s|r",
                    stName(e.id), e.owner or "?", srcTag, locTxt, layTxt, fmtMin((e.exp or 0) - t)))
                local waiting = CD.wanted[e.owner] and CD.wanted[e.owner] > t
                if sameL then
                    r.go:SetText(L("同层可用", "Same layer"))
                    r.go:SetEnabled(false)
                elseif waiting then
                    r.go:SetText(L("等对方拉", "Waiting"))
                    r.go:SetEnabled(false)
                else
                    r.go:SetText(L("请他拉我", "Ask pull"))
                    r.go:SetEnabled(not why)
                end
                r:ClearAllPoints(); r:SetPoint("TOPLEFT", box, "TOPLEFT", 0, curY); r:Show()
                curY = curY - 32
            else
                r._e = nil; r:Hide()
            end
        end
    end
    local h = -curY + 4
    box:SetHeight(h)
    box:Show()
    return y - h
end

-- ---------- /gi cd / /gi lab 快捷入口 ----------
ns.ExtraSlash = ns.ExtraSlash or {}
local function cdSlash(rest)
    local sub = (rest or ""):match("^(%S*)") or ""
    if sub == "stop" or sub == "off" then CD.StopBroadcast(); return end
    if sub == "pop" then CD.SetPopEnabled(not CD.PopEnabled()); ns.Print(L("放工作台共享弹窗：", "Station popup: ") .. (CD.PopEnabled() and L("开", "on") or L("关", "off"))); return end
    local list = CD.List()
    if #list == 0 then
        ns.Print(L("当前暂无共享的专业工作台。已打开「位面」页查看或手动发布。", "No shared stations right now. Opening the Layers tab."))
    else
        ns.Print(string.format(L("当前有 %d 个共享专业工作台（已打开「位面」页可一键导航 / 请他拉我）：", "%d shared station(s) available (opening Layers tab):"), #list))
        for i = 1, math.min(#list, 5) do
            local e = list[i]
            ns.Print(string.format("  [%s] %s · %s (%d,%d) · %s", stName(e.id), e.owner or "?", e.m and LY.MapName(e.m) or "?", e.x or 0, e.y or 0, fmtMin((e.exp or 0) - now())))
        end
    end
    if ns.OpenPage then pcall(ns.OpenPage, "layer") elseif ns.ToggleMain then pcall(ns.ToggleMain) end
end
ns.ExtraSlash.cd = cdSlash
ns.ExtraSlash.lab = cdSlash
