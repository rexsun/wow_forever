-- 12-02 用户「整套发到聊天」（拍板：频道 队伍 / 团队 / 公会 / 密语目标 / 说；完整版 / 精简版）+ 聊天里点「查看整套配装」打开别人分享的那套
--   发的是「当前页面显示的那一套」（自己的 / 查看模式里别的职业 / 别人分享的），每格第 1 名推荐（不带前 5 备选）：
--   完整版：第 1 行「【GearInsight】<专精><职业> 60 级 BiS（N 件）」+ 按部位拼物品链接，每行 ≤ 255 字节，行间隔 0.3 秒；
--     物品没缓存先请求，等 GET_ITEM_INFO_RECEIVED 最多 3 秒，仍缺的用纯文本「[名字]」并在本地提示
--   精简版：一行纯文本「【GearInsight 配装】<专精><职业> 60级BiS GIB1:<编码>」（⛔ 服务器不让自定义 |H 链接经 SendChatMessage 发出去）；
--     收到的人由 _Group 常驻的 BisLinkFilter.lua 把「GIB1:<编码>」换成本地可点链接，点了走 ns.BisOpenShared（解码 + 界面都在这里）
--   编码 GIB1:<职业 1-9（ns.CLASSES 顺序）><专精 1-4（BisData S 行顺序）><17 格，「.」分隔：物品 ID base36 [_附魔法术 base36]>
-- ⛔ 插件绝不自动说话：只有玩家点「发到聊天」→ 选频道 → 选版本才 SendChatMessage
-- 同一子插件还管「看其他职业」（9 个职业 → 专精 → 查看模式）和查看模式的汇总行 / 「回到我自己」：_Bis 内存满了（161.9 / 170 KB），整块单拆成按需加载的
--   GearInsight_Forever_BisSend（同 _BisChain），_Bis 只留查看模式的渲染分支 + 「发到聊天」按钮 + 加载钩子 ns.BisSendLoad
-- ⛔ 这里的文件都晚于主插件 / _Plan / _Bis 加载：文件头一律 ns = _G.GearInsightForever or ns
local _, ns = ...; ns = _G.GearInsightForever or ns

local SLOTS = { "head", "neck", "shoulder", "back", "chest", "wrist", "hands", "waist", "legs", "feet",
    "finger1", "finger2", "trinket1", "trinket2", "main", "off", "ranged" }
local MAXB = 255
local DIG = "0123456789abcdefghijklmnopqrstuvwxyz"
local function b36(n)
    n = math.floor(tonumber(n) or 0)
    if n <= 0 then return "0" end
    local t = ""
    while n > 0 do local r = n % 36; t = DIG:sub(r + 1, r + 1) .. t; n = math.floor(n / 36) end
    return t
end

function ns.BisCodeEncode(cls, ws, items, ench)
    local ci, si
    for i, k in ipairs(ns.CLASSES) do if k == cls then ci = i end end
    for i, s in ipairs(ns._BisSpecList(cls or "")) do if s.ws == ws then si = i end end
    if not (ci and si) then return nil end
    local t = {}
    for i, k in ipairs(SLOTS) do
        local id, sp = items[k], ench and ench[k]
        t[i] = (id and b36(id) or "") .. (sp and ("_" .. b36(sp)) or "")
    end
    return "GIB1:" .. ci .. si .. table.concat(t, ".")
end
-- → { cls, ws, full, zh, items, ench }；坏的 / 版本不认识 → nil
function ns.BisCodeDecode(code)
    if type(code) ~= "string" then return nil end
    local ci, si, body = code:match("^GIB1:(%d)(%d)([%w%._]*)$")
    local cls = ci and ns.CLASSES[tonumber(ci)]
    local s = cls and ns._BisSpecList(cls)[tonumber(si)]
    if not s then return nil end
    local items, ench, n = {}, {}, 0
    for part in (body .. "."):gmatch("([^%.]*)%.") do
        n = n + 1
        local k = SLOTS[n]
        local a, b = part:match("^(%w*)_?(%w*)$")
        if not (k and a) or (part:find("_", 1, true) and b == "") then return nil end
        items[k], ench[k] = tonumber(a, 36), tonumber(b, 36)
    end
    if n ~= #SLOTS then return nil end
    return { cls = cls, ws = s.ws, full = s.full, zh = s.zh, items = items, ench = ench }
end

-- 当前页面显示的那一套：{ cls, ws, full, zh, phase, items, ench, n }；页面没开 → nil
function ns.BisCurSet()
    local F, cells = ns._BisFrame()
    local cur = (ns.GearPage or {}).curTop
    if not (F and F:IsShown() and cells and cur and cur.full) then return nil end
    local vw = ns._BisViewState and ns._BisViewState()
    local ph = (vw and vw.phase) or (ns.BisPhase and ns.BisPhase()) or "S"
    local set = { full = cur.full, zh = cur.zh, phase = ph, items = {}, ench = {}, n = 0 }
    set.cls, set.ws = cur.full:match("^(%a+)/(%a+)$")
    for _, c in ipairs(cells) do
        if c.it then set.items[c.key] = c.it.id; set.n = set.n + 1 end
        set.ench[c.key] = c.pickSpell
    end
    return set
end

local function itemLink(id)
    local f = (C_Item and C_Item.GetItemInfo) or GetItemInfo
    if not f then return nil end
    local ok, _, link = pcall(f, id)
    return ok and type(link) == "string" and link:find("|Hitem:", 1, true) and link or nil
end
ns._BisItemLink = itemLink   -- 测试用

-- 拼要发的几行（每行 ≤ 255 字节，UTF-8 按字节算）→ lines, 用了纯文本名字的件数
function ns.BisShareLines(set, mode)
    local nm = ns._BisSetName(set.cls, set.zh, set.ws, true)
    local pre = set.phase == "P"
    if mode == "short" then
        local code = ns.BisCodeEncode(set.cls, set.ws, set.items, set.ench)
        local tag = pre and ns.ChatL(" 60级开荒前BiS ", " Lv60 Pre-Raid BiS ") or ns.ChatL(" 60级BiS ", " Lv60 BiS ")
        return { ns.ChatL("【GearInsight 配装】", "[GearInsight set] ") .. nm .. tag .. (code or "") }, 0
    end
    local hdr = pre and ns.ChatL(" 60 级开荒前 BiS（%d 件）", " Lv60 Pre-Raid BiS (%d items)") or ns.ChatL(" 60 级 BiS（%d 件）", " Lv60 BiS (%d items)")
    local lines, cur, miss = { ns.ChatL("【GearInsight】", "[GearInsight] ") .. nm .. string.format(hdr, set.n) }, "", 0
    for _, k in ipairs(SLOTS) do
        local id = set.items[k]
        if id then
            local t = itemLink(id)
            if not t then miss = miss + 1; t = "[" .. ns.BisItemName(id) .. "]" end
            if cur ~= "" and #cur + 1 + #t > MAXB then lines[#lines + 1] = cur; cur = t else cur = (cur == "" and t) or (cur .. " " .. t) end
        end
    end
    if cur ~= "" then lines[#lines + 1] = cur end
    return lines, miss
end

-- 物品信息等齐（或 3 秒到）再回调；事件框要等时才建
local wf, waits = nil, {}
local function pump()
    for i = #waits, 1, -1 do
        local w = waits[i]
        local all = true
        for _, id in ipairs(w.ids) do if not itemLink(id) then all = false end end
        if all or w.over then table.remove(waits, i); pcall(w.cb) end
    end
    if #waits == 0 and wf then wf:UnregisterAllEvents() end
end
ns._BisWaitPump = pump   -- 测试用（= 收到 GET_ITEM_INFO_RECEIVED）
function ns.BisWaitItems(ids, cb)
    local need = {}
    for _, id in ipairs(ids) do
        if not itemLink(id) then
            need[#need + 1] = id
            if C_Item and C_Item.RequestLoadItemDataByID then pcall(C_Item.RequestLoadItemDataByID, id) end
        end
    end
    if #need == 0 then cb(); return true end
    local w = { ids = need, cb = cb }
    waits[#waits + 1] = w
    if not wf then wf = CreateFrame("Frame"); wf:SetScript("OnEvent", pump) end
    pcall(wf.RegisterEvent, wf, "GET_ITEM_INFO_RECEIVED")
    if C_Timer and C_Timer.After then C_Timer.After(3, function() w.over = true; pump() end) else w.over = true; pump() end
    return false
end

local function send(lines, chan, to)
    for i, s in ipairs(lines) do
        local function go() pcall(SendChatMessage, s, chan, nil, to) end
        if i == 1 or not (C_Timer and C_Timer.After) then go() else C_Timer.After((i - 1) * 0.3, go) end
    end
end
-- 玩家点了菜单才到这里（⛔ 别的地方不许调）
function ns.BisShareSend(chan, to, mode)
    local set = ns.BisCurSet()
    if not (set and SendChatMessage) or set.n == 0 then return false end
    local function go()
        local lines, miss = ns.BisShareLines(set, mode)
        send(lines, chan, to)
        if miss > 0 then ns.Print(string.format(ns.L("有 %d 件物品信息没取到，用了纯文本名字", "%d items had no item info yet, sent as plain names"), miss)) end
    end
    if mode == "short" then go(); return true end
    local ids = {}
    for _, id in pairs(set.items) do ids[#ids + 1] = id end
    ns.BisWaitItems(ids, go)
    return true
end

-- 「发到聊天」→ 选频道 → 选版本（默认的排第一并标「推荐」：队伍 / 团队 / 密语 = 完整版，公会 / 说 = 精简版）
local function modeMenu(anchor, where, chan, to, def)
    local full = { text = "   " .. ns.L("完整版（物品链接，分几行）", "Full (item links, several lines)"), fn = function() ns.BisShareSend(chan, to, "full") end }
    local short = { text = "   " .. ns.L("精简版（一行，装了插件的点开看整套）", "Short (one line, addon users click to view)"), fn = function() ns.BisShareSend(chan, to, "short") end }
    local first = def == "full" and full or short
    first.text = first.text .. ns.L("  |cff33ff99推荐|r", "  |cff33ff99recommended|r")
    return ns.PopMenu(anchor, where .. ns.L(" · 选版本", " - format"), { first, first == full and short or full })
end
function ns.BisShareMenu(anchor)
    local items = {}
    local function add(t, chan, to, def) items[#items + 1] = { text = "   " .. t, fn = function() modeMenu(anchor, t, chan, to, def) end } end
    if IsInGroup and IsInGroup() then add(ns.L("队伍", "Party"), "PARTY", nil, "full") end
    if IsInRaid and IsInRaid() then add(ns.L("团队", "Raid"), "RAID", nil, "full") end
    if IsInGuild and IsInGuild() then add(ns.L("公会", "Guild"), "GUILD", nil, "short") end
    if UnitIsPlayer and UnitIsPlayer("target") and not (UnitIsUnit and UnitIsUnit("target", "player")) then
        local nm = GetUnitName and GetUnitName("target", true)   -- 《无限》角色名「名 姓」：密语用全名
        if type(nm) == "string" and nm ~= "" and not ns.Secret(nm) then add(ns.L("密语 ", "Whisper ") .. nm, "WHISPER", nm, "full") end
    end
    add(ns.L("说", "Say"), "SAY", nil, "short")
    return ns.PopMenu(anchor, ns.L("整套发到哪里", "Send the set to"), items)
end

-- ---------- 看其他职业（查看模式）：_Bis 的下拉「看其他职业 >」→ 9 个职业 → 该职业各专精 ----------
-- PopMenu 没有子菜单：点了职业再弹一个专精菜单；选了 = ns.BisView（临时，⛔ 不写 ns.db.ui.bisWcl、⛔ 不动角标）
local SPEC_EN = { ["野兽控制"] = "Beast Mastery" }
local function cn(k) return ns.L((ns.Data.classCn or {})[k] or k, k) end
-- 「冰霜法师」/「Frost Mage」（chat = 对外说话语言，发到聊天用）
function ns._BisSetName(cls, zh, ws, chat)
    local L = chat and ns.ChatL or ns.L
    return L((zh or "") .. ((ns.Data.classCn or {})[cls] or cls or ""), (SPEC_EN[zh] or ws or "") .. " " .. (cls or ""))
end
local function mark(on) return on and "|cff33ff99> |r" or "   " end
function ns._BisClassMenu(anchor)
    local V, items = ns._BisViewState(), {}
    for _, k in ipairs(ns.CLASSES) do
        items[#items + 1] = { text = mark(V and V.cls == k) .. "|cff" .. (ns.CLASS_COLOR[k] or "ffffff") .. cn(k) .. "|r >", fn = function() ns._BisSpecMenu(k, anchor) end }
    end
    return ns.PopMenu(anchor, ns.L("看哪个职业的 60 级 BiS", "Which class's Lv60 BiS"), items)
end
function ns._BisSpecMenu(k, anchor)
    if k == ns.MyClass() then return ns._BisMenu() end   -- 自己的职业 = 回到原来的下拉（存档、角标照旧）
    local V, items = ns._BisViewState(), {}
    for _, s in ipairs(ns._BisSpecList(k)) do
        items[#items + 1] = { text = mark(V and V.full == s.full and not V.items) .. ns.L(s.zh, SPEC_EN[s.zh] or s.ws) .. " · " .. s.n .. ns.L(" 人", "")
            .. (s.lo and ns.L("  |cffff8040样本少|r", "  |cffff8040small sample|r") or ""), fn = function() ns.BisView({ cls = k, full = s.full }) end }
    end
    items[#items + 1] = { text = "   " .. ns.L("< 返回职业", "< Classes"), fn = function() ns._BisClassMenu(anchor) end }
    return ns.PopMenu(anchor, cn(k) .. ns.L(" · 选专精", " - pick a spec"), items)
end
-- 查看模式的汇总行 / 专精按钮 / 「回到我自己」（_Bis 的 Bis60Render 每次渲染都调；不是查看模式 = 收起「回到我自己」）
local function viewTip(self)
    GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
    GameTooltip:AddLine(ns.L("查看模式：不和你身上比，也不改你自己的专精设置", "View mode: not compared with your gear, your own spec choice is untouched"), 1, 1, 1, true)
    GameTooltip:AddLine(ns.L("点「回到我自己」或下拉里的「我自己」回去", "Click \"Back to me\" or \"Me\" in the menu to return"), 0.6, 0.6, 0.6, true)
    GameTooltip:Show()
end
function ns.BisViewSum(F, vw, cls, cur, n)
    local b = rawget(F, "back")
    if not vw then if b then b:Hide() end; return end
    if not b then
        b = CreateFrame("Button", nil, F, "UIPanelButtonTemplate")
        b:SetSize(84, 18); b:SetText(ns.L("回到我自己", "Back to me")); b:SetScript("OnClick", function() ns.BisView(nil) end)
        rawset(F, "back", b)
    end
    b:ClearAllPoints()
    if F.share:IsShown() then b:SetPoint("RIGHT", F.share, "LEFT", -4, 0) else b:SetPoint("RIGHT", F.spec, "LEFT", -4, 0) end
    b:Show()
    F.sum:SetPoint("RIGHT", b, "LEFT", -6, 0)
    local nm = ns._BisSetName(cls, cur.zh, (cur.full or ""):match("/(.+)$"))
    local pre = vw.phase == "P"
    F.sum:SetText("|cff33ff99GI|r " .. (vw.by and string.format(pre
        and ns.L("|cffffffff%s|r 分享的 |cffffd100%s|r 60 级开荒前 BiS（%d 件）", "|cffffffff%s|r shared |cffffd100%s|r Lv60 Pre-Raid BiS (%d)")
        or ns.L("|cffffffff%s|r 分享的 |cffffd100%s|r 60 级 BiS（%d 件）", "|cffffffff%s|r shared |cffffd100%s|r Lv60 BiS (%d)"), vw.by, nm, n)
        or string.format(pre
        and ns.L("正在看：|cffffd100%s|r 60 级开荒前 BiS", "Viewing: |cffffd100%s|r Lv60 Pre-Raid BiS")
        or ns.L("正在看：|cffffd100%s|r 60 级 BiS", "Viewing: |cffffd100%s|r Lv60 BiS"), nm)))
    F.sumHit:SetScript("OnEnter", viewTip)
    F.spec:SetText(nm .. (pre and ns.L(" · 开荒前 ▼", " · pre ▼") or ns.L(" · 查看 ▼", " · view ▼")))
end

-- 12-28 识别分享串属于「毕业 (S)」还是「开荒前 (P)」（兼容旧版无阶段位的 GIB1 串，避免把别人分享的开荒前套装错挂海山实测标题）
local function detectSharedPhase(d)
    if not (d and d.full and d.items and ns.BisSpecRaw and ns.BisPicks) then return nil end
    local curS, curP = ns.BisSpecRaw(d.full, "S"), ns.BisSpecRaw(d.full, "P")
    if not (curS and curP) then return nil end
    local pS, pP = ns.BisPicks(curS, d.cls), ns.BisPicks(curP, d.cls)
    local hs, hp = 0, 0
    for k, id in pairs(d.items) do
        if pS[k] and pS[k].id == id then hs = hs + 1 end
        if pP[k] and pP[k].id == id then hp = hp + 1 end
    end
    if hp > hs then return "P" end
    if hs > hp then return "S" end
    return nil
end

-- 聊天里点「查看整套配装」（_Group/BisLinkFilter.lua 转来）：打开推荐装备页的 60 级 BiS，进查看模式显示发送人那一套
function ns.BisOpenShared(code, who)
    local d = ns.BisCodeDecode(code)
    if not d then ns.Print(ns.L("这条配装认不出来（可能是更新版本的插件发的）", "Can't read this shared set (maybe from a newer addon version)")); return false end
    d.by = (type(who) == "string" and who ~= "") and who or ns.L("队友", "Someone")
    d.phase = detectSharedPhase(d)
    local B, db = ns.BisData, ns.db
    db.ui = db.ui or {}
    db.ui.gearTgt = ((UnitLevel and UnitLevel("player")) or 0) < (B.lv or 60) and (B.lv or 60) or nil   -- 同 BisOpenSlot：不到 60 级把目标等级定到 60
    if ns.OpenPage then ns.OpenPage("gear") end
    ns.BisView(d)
    local ids = {}
    for _, id in pairs(d.items) do ids[#ids + 1] = id end
    ns.BisWaitItems(ids, function()
        local F = ns._BisFrame()
        if F and F:IsShown() and ns._BisViewState() == d and ns.RefreshGearPage then ns.RefreshGearPage() end
    end)
    return true
end
