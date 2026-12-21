-- 副本任务（10-10 用户「主要是副本任务」）：某个副本该提前接哪些任务 —— 谁给 / 在哪 / 前置 / 目标 / 奖励 / 经验 / 《无限》改了什么，
-- 以及「做过没 / 接了没 / 等级够不够」。数据 = DungeonQuestData.lua（scripts/gi_forever_dungeon_quests.py 生成）。
-- 入口：掉落页副本横幅「副本任务」按钮、升级规划刷本清单副本卡片右侧「任务」按钮。点一行 = 在地图上标接任务的位置。
-- 名字：任务名优先游戏现读（C_QuestLog.GetTitleForQuestID，国服客户端给官方中文，《无限》新任务也有），读不到用数据里的中文 / 英文；
--   物品名用 GetItemInfo 现读（新装备也是官方中文）。
-- ⛔ 状态符号一律用游戏贴图（√ ● → 这类字符在游戏字体里会变方框）
local _, ns = ...; ns = _G.GearInsightForever or ns

local byLoot = {}       -- 掉落数据英文名 → 副本任务的副本
local function index()
    if next(byLoot) or not ns.DQ then return end
    for _, d in ipairs(ns.DQ.dungeons) do
        for _, en in ipairs(d.loot or {}) do byLoot[en] = d end
    end
end

-- 掉落页 / 规划页按副本中文名或英文名找
function ns.DQForDungeon(name, nameEn)
    index()
    if nameEn and byLoot[nameEn] then return byLoot[nameEn] end
    for _, d in ipairs((ns.Data.loot or {}).dungeons or {}) do
        if d.n == name or d.nEn == name then return byLoot[d.nEn] end
    end
end

local CLASS_ID = { Warrior = 1, Paladin = 2, Hunter = 3, Rogue = 4, Priest = 5, Shaman = 7, Mage = 8, Warlock = 9, Druid = 11 }
local function mySide()
    local f = UnitFactionGroup and UnitFactionGroup("player")
    return f == "Alliance" and "A" or f == "Horde" and "H" or nil
end

-- 这个任务对当前角色：是否可接（阵营 / 职业）
function ns.DQFits(q)
    local side = mySide()
    if side and (q.side == "A" or q.side == "H") and q.side ~= side then return false end
    if q.cls and #q.cls > 0 then
        local my = CLASS_ID[ns.MyClass()]
        local ok = false
        for _, c in ipairs(q.cls) do if tonumber(c) == my then ok = true end end
        if not ok then return false end
    end
    return true
end

local function questDone(id)
    if C_QuestLog and C_QuestLog.IsQuestFlaggedCompleted then return C_QuestLog.IsQuestFlaggedCompleted(id) end
    if IsQuestFlaggedCompleted then return IsQuestFlaggedCompleted(id) end
    return false
end
local function inLog(id)
    if C_QuestLog and C_QuestLog.GetLogIndexForQuestID then
        local i = C_QuestLog.GetLogIndexForQuestID(id)
        return i and i > 0
    end
    return false
end

-- 状态：done 做过 / log 已接 / ok 现在能接 / pre 前置没做 / low 等级不够
function ns.DQState(id)
    local q = ns.DQ.quests[id]
    if not q then return "ok" end
    if questDone(id) then return "done" end
    if inLog(id) then return "log" end
    local lv = UnitLevel and UnitLevel("player") or 1
    if (q.req or 0) > lv then return "low" end
    for _, p in ipairs(q.pre or {}) do
        if not questDone(p) and not inLog(p) then return "pre" end
    end
    return "ok"
end

local STATE_TEX = {
    done = "Interface\\RaidFrame\\ReadyCheck-Ready",
    log = "Interface\\GossipFrame\\ActiveQuestIcon",
    ok = "Interface\\GossipFrame\\AvailableQuestIcon",
    pre = "Interface\\GossipFrame\\AvailableQuestIcon",
    low = "Interface\\GossipFrame\\AvailableQuestIcon",
}
local STATE_TXT = {
    done = { "已完成", "Done" }, log = { "已接", "In log" }, ok = { "可以接", "Available" },
    pre = { "先做前置", "Needs prerequisite" }, low = { "等级不够", "Level too low" },
}
local ORDER = { ok = 1, log = 2, pre = 3, low = 4, done = 5 }

-- 任务名：游戏现读 > 数据中文 > 英文；读不到的请求一次，QUEST_DATA_LOAD_RESULT 回来再刷
local asked = {}
function ns.DQTitle(id)
    local t
    if C_QuestLog and C_QuestLog.GetTitleForQuestID then t = C_QuestLog.GetTitleForQuestID(id) end
    if t and t ~= "" then return t end
    if not asked[id] and C_QuestLog and C_QuestLog.RequestLoadQuestByID then
        asked[id] = true
        pcall(C_QuestLog.RequestLoadQuestByID, id)
    end
    local q = ns.DQ.quests[id]
    if not q then return "#" .. id end
    return ns.L((q.c ~= "" and q.c) or q.n, q.n)
end

-- 11-15 GI-253「繁體客戶端中仍有部分簡體內容」：官方指南（d.off / d.ent / d.entNote / d.warn）、奖励物品兜底名、声望名
--   这些数据里的中文以前直接上屏，不经过 ns.L → 繁体端整组简体。显示前一律过 TD（繁体端逐字转繁，简体 / 英文端原样）；
--   地区名繁体端优先客户端自己给的地图名（C_Map.GetMapInfo = 台服官方译名），任务名有 qid 的优先游戏现读（同 DQTitle）
local function TD(s)
    if type(s) ~= "string" or s == "" then return s end
    return ns.TD and ns.TD(s) or s
end
local function zoneName(ui, zc)
    if type(zc) ~= "string" or zc == "" then return zc or "" end   -- 数据没写地区 → 照旧不显示（不拿地图名硬补）
    if ns.tw and ns.clientTw and ui and ui > 0 and C_Map and C_Map.GetMapInfo then
        local ok, info = pcall(C_Map.GetMapInfo, ui)
        local n = ok and type(info) == "table" and info.name
        if type(n) == "string" and n ~= "" then return ns.ToTW(n) end
    end
    return TD(zc)
end
ns.DQZoneName = zoneName   -- 测试用
-- 官方指南任务名：有 qid 且游戏读得到 → 游戏现读（繁体端 = 台服官方译名）；否则数据中文（繁体端逐字转繁）
local function offTitle(o)
    if o.qid and o.qid > 0 and C_QuestLog and C_QuestLog.GetTitleForQuestID then
        local t = C_QuestLog.GetTitleForQuestID(o.qid)
        if type(t) == "string" and t ~= "" then return t end
    end
    return TD(o.c or "")
end
ns.DQOffTitle = offTitle   -- 测试用

local function itemText(id)
    local name, _, quality = nil, nil, nil
    name, _, quality = ns.ItemInfo(id)
    if not name then
        -- 10-10 截图奖励全是「#279897」：《无限》新物品客户端没缓存，GetItemInfo 第一次拿不到 → 主动向服务器要，
        --   GET_ITEM_INFO_RECEIVED / ITEM_DATA_LOAD_RESULT 回来后弹框自动刷新成官方中文名
        if C_Item and C_Item.RequestLoadItemDataByID then pcall(C_Item.RequestLoadItemDataByID, id) end
        local zh = (ns.DQ.items or {})[id]
        -- GI-253：以前算出 ns.L(zh) 却把没转过的 zh 拿去显示 → 繁体端奖励名是简体
        local shown = zh and ns.L(zh, "") or ""
        return "|cffcccccc" .. (shown ~= "" and shown or ns.L("读取中…", "loading...")) .. "|r"
    end
    local col = (ITEM_QUALITY_COLORS and quality and ITEM_QUALITY_COLORS[quality] and ITEM_QUALITY_COLORS[quality].hex) or "|cffffffff"
    return col .. name .. "|r"
end

-- 10-11 用户截图「副本内，副本外，哪个地图，在这里展示下」：位置前加醒目标签
--   副本内（橙）+ 副本名 · 副本外（蓝）+ 地区 (x, y) · 物品（紫）= 打怪掉的物品右键开始 · 位置未知（灰）
local TAG_IN, TAG_OUT, TAG_ITEM, TAG_UNK = "|cffff9966", "|cff66ccff", "|cffc69bff", "|cff8a8a8a"
local function whoText(w, extra)
    if not w then return nil end
    local n = ns.L((w.c ~= "" and w.c) or w.n, w.n)
    local z = ns.zh and (w.zc ~= "") and zoneName(w.ui, w.zc) or ns.L((w.zc ~= "" and w.zc) or w.ze, w.ze)
    local sep = ns.L(" · ", " - ")
    if w.k == "item" then
        return TAG_ITEM .. ns.L("物品", "Item") .. "|r " .. n .. ((extra and extra ~= "") and (sep .. extra) or ns.L("（打怪掉落，右键开始）", " (drops - right-click to start)"))
    end
    if w.i then return n .. sep .. TAG_IN .. ns.L("副本内", "Inside") .. "|r " .. z end
    if z ~= "" then
        local at = (w.x and w.x > 0) and string.format(" (%.0f, %.0f)", w.x, w.y) or ""
        return n .. sep .. TAG_OUT .. ns.L("副本外", "Outside") .. "|r " .. z .. at
    end
    return n .. sep .. TAG_UNK .. ns.L("位置未知", "location unknown") .. "|r" .. ((extra and extra ~= "") and (" " .. extra) or "")
end

local function stTextWhere(stx, raw)
    if stx == "" then return nil end
    local low = tostring(raw or ""):gsub("[A-Z]", function(c) return string.char(c:byte() + 32) end)
    if low == "tbd" or stx == "待定" then
        return TAG_UNK .. ns.L("位置未知", "location unknown") .. "|r"
    end
    if low:find("inside", 1, true) or low:find("dungeon", 1, true) or low:find("object:", 1, true)
        or low:find("relic guardian", 1, true) or low:find("site of the guardian", 1, true)
        or low:find("anvilmar's rest", 1, true) or stx:find("副本里", 1, true) or stx:find("副本内", 1, true) then
        return TAG_IN .. ns.L("副本内", "Inside") .. "|r " .. stx
    end
    return TAG_OUT .. ns.L("副本外", "Outside") .. "|r " .. stx
end

local function money(c)
    if not c or c <= 0 then return "" end
    local g, s = math.floor(c / 10000), math.floor((c % 10000) / 100)
    return (g > 0 and (g .. ns.L("金", "g")) or "") .. (s > 0 and (s .. ns.L("银", "s")) or "")
end

-- 在地图上标接任务的人（暴雪自带地图标记 + 超级追踪）
function ns.DQWaypoint(q)
    local w = q and q.st
    if not w or not w.ui or w.ui == 0 or not w.x or w.x <= 0 then
        ns.Print(ns.L("这个任务没有可以标在地图上的位置（可能在副本里接，或者是掉落开始的任务）", "No map position for this quest's start"))
        return
    end
    -- 10-11：打标同时打开世界地图切到那个地区（ns.ShowOnMap，装了 TomTom 也打 TomTom 点）
    local ok = ns.ShowOnMap(w.ui, { { w.x, w.y } }, ns.L(w.c or w.n or "", w.n or w.c or ""))
    ns.Print((ok and ns.L("已在地图上标出：", "Map pin set: ") or "") .. (whoText(w) or ""))
end

-- ---------- 官方指南（11-04）：入口路线 / 敌对领地提示 / 官方任务清单（d.ent.o、d.entNote、d.warn、d.off；scripts/gi_forever_dq_official.py 写入） ----------
local CLS_ZH = { ["术士"] = "Warlock" }
local function offFits(o)
    local side = mySide()
    if side and (o.s == "A" or o.s == "H") and o.s ~= side then return false end
    if o.k and CLS_ZH[o.k] and ns.MyClass and ns.MyClass() ~= CLS_ZH[o.k] then return false end
    return true
end
local function sideText(t)   -- 当前阵营的文字；没有就退到另一阵营并注明
    if not t then return nil end
    local side = mySide() or "A"
    if t[side] and t[side] ~= "" then return TD(t[side]) end
    local other = (side == "A") and "H" or "A"
    if t[other] and t[other] ~= "" then
        return "|cff8a8a8a" .. (other == "A" and ns.L("【联盟路线】", "[Alliance] ") or ns.L("【部落路线】", "[Horde] ")) .. "|r" .. TD(t[other])
    end
end
-- GI-253：入口给界面用的是「显示副本」—— zc / sp 已按当前语言换好（繁体端地区名优先客户端官方译名），坐标等其它字段照读原表
local entShow = setmetatable({}, { __mode = "k" })
local function entDisplay(e)
    if not ns.tw then return e end
    local c = entShow[e]
    if not c then
        c = setmetatable({ zc = zoneName(e.ui, e.zc), sp = TD(e.sp) }, { __index = e })
        entShow[e] = c
    end
    return c
end
function ns.DQEntrance(d)
    local e = d and d.ent
    if not e or not e.o then return nil end   -- 只认官方覆盖过的入口（e.o）
    return entDisplay(e), sideText(d.entNote), sideText(d.warn)
end
-- 标入口：有坐标就打地图标记；路线文字打到聊天框
function ns.DQPinEntrance(d)
    local e, route, warn = ns.DQEntrance(d)
    if not e then return end
    if e.ui and e.ui > 0 and e.x and e.x > 0 and ns.ShowOnMap then
        ns.ShowOnMap(e.ui, { { e.x, e.y } }, d.n)
    end
    local at = (e.x and e.x > 0) and string.format(" (%.0f, %.0f)", e.x, e.y) or ""
    ns.Print(ns.L("入口：", "Entrance: ") .. (e.zc or "") .. at .. ((e.sp and e.sp ~= "") and ("　" .. e.sp) or ""))
    if route then ns.Print(route) end
    if warn then ns.Print("|cffff9966" .. ns.L("注意：", "Note: ") .. warn .. "|r") end
end
local function offList(d, all)
    local have = {}
    for _, id in ipairs(d.q or {}) do have[id] = true end
    local out = {}
    for _, o in ipairs(d.off or {}) do
        if not (o.qid and o.qid > 0 and have[o.qid]) and (all or offFits(o)) then out[#out + 1] = o end
    end
    return out
end
local function offByQid(d)
    local m = {}
    for _, o in ipairs(d.off or {}) do if o.qid and o.qid > 0 then m[o.qid] = o end end
    return m
end
local function offWaypoint(o)
    if not o.ui or o.ui == 0 or not o.x or o.x <= 0 then
        ns.Print(ns.L("官方指南没给这个任务可标的坐标：", "No map position: ") .. TD(o.p or o.t or ""))
        return
    end
    ns.ShowOnMap(o.ui, { { o.x, o.y } }, TD(o.g) or offTitle(o))
    ns.Print(ns.L("已在地图上标出：", "Map pin set: ") .. TD(o.g or "") .. " " .. zoneName(o.ui, o.z or "") .. string.format(" (%.0f, %.0f)", o.x, o.y))
end

-- ---------- 任务线（12-03 用户「任务链追踪好好从用户交互和界面美观角度设计下」）----------
-- 这条任务之前要先做的环（不含自己），按该做的先后排：顺着 pre / preAny 往回找 —— 比 q.chain 准（chain 里混着「几选一」的分身和后面的环）。
--   preAny = 几条里做过任意一条就行（职业 / 副本分身）→ 并成一环；两头都没写前置、但 chain 里排在它前面的 → 退回用 chain 的前半截
local RANK = { done = 4, log = 3, ok = 2, pre = 1, low = 0 }
function ns.DQTrack(id)
    local Q = ns.DQ.quests
    local q = Q[id]
    local out, seen = {}, { [id] = true }
    if not q then return out end
    local function add(ids)
        local st = { ids = ids }
        for _, x in ipairs(ids) do
            local sx = ns.DQState(x)
            if not st.id or (RANK[sx] or 0) > (RANK[st.s] or 0) then st.id, st.s = x, sx end
        end
        st.q = Q[st.id]
        out[#out + 1] = st
    end
    local function visit(x, depth)
        local xq = Q[x]
        if not xq or depth > 30 then return end
        for _, p in ipairs(xq.pre or {}) do
            if not seen[p] then seen[p] = true; visit(p, depth + 1); add({ p }) end
        end
        local any = {}
        for _, p in ipairs(xq.preAny or {}) do
            if not seen[p] then
                seen[p] = true
                if not Q[p] or ns.DQFits(Q[p]) then any[#any + 1] = p end
            end
        end
        if #any > 0 then visit(any[1], depth + 1); add(any) end
    end
    visit(id, 0)
    if #out == 0 then
        local at
        for i, c in ipairs(q.chain or {}) do if c == id then at = i end end
        for i = 1, (at or 1) - 1 do
            local c = q.chain[i]
            if Q[c] and ns.DQFits(Q[c]) then add({ c }) end
        end
    end
    return out
end
-- 现在该做哪一环：前置里第一条没做完的；前置都做了 / 没有前置 → nil（= 做它自己）
function ns.DQNext(id)
    for _, st in ipairs(ns.DQTrack(id)) do
        if st.s ~= "done" then return st end
    end
end
-- 掉落页横幅上的「副本任务 N」（12-03 用户截图「怎么是 0 了」：7 个全做完显示 0，看着像没有任务）：
--   还有没做的 → 数字（= 没做的条数）；这个角色能接的全做完了 → 「已清」；一条都接不了（另一阵营的副本）→ 「无」
--   ⛔ 这里不带颜色码（测试 / 别处会从文字里抠数字）
function ns.DQBadge(d)
    local left, done = 0, 0
    for _, e in ipairs(ns.DQList(d)) do
        if e.s == "done" then done = done + 1 else left = left + 1 end
    end
    local tail = (left > 0) and tostring(left) or (done > 0) and ns.L("已清", "done") or ns.L("无", "none")
    return ns.L("副本任务 ", "Quests ") .. tail, left, done
end

-- ---------- 弹框 ----------
local pop
local function build(parent)
    local f = CreateFrame("Frame", "GearInsightForeverDQPop", parent, BackdropTemplateMixin and "BackdropTemplate" or nil)
    f:SetPoint("TOPLEFT", parent, "TOPLEFT", 0, -40)
    f:SetPoint("BOTTOMRIGHT", parent, "BOTTOMRIGHT", 0, 0)
    f:SetFrameLevel((parent:GetFrameLevel() or 1) + 30)
    f:EnableMouse(true)
    if f.SetBackdrop then
        f:SetBackdrop({ bgFile = "Interface\\Tooltips\\UI-Tooltip-Background", edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
            edgeSize = 14, insets = { left = 3, right = 3, top = 3, bottom = 3 } })
        f:SetBackdropColor(0.04, 0.04, 0.07, 0.97)
    end
    -- 10-10 截图：提示框底图半透明，底下页面的字透上来 → 再铺一层实色底
    local solid = f:CreateTexture(nil, "BACKGROUND", nil, -8)
    solid:SetPoint("TOPLEFT", 4, -4); solid:SetPoint("BOTTOMRIGHT", -4, 4); solid:SetColorTexture(0.05, 0.05, 0.08, 1)
    f.title = f:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    f.title:SetPoint("TOPLEFT", 14, -12); f.title:SetPoint("RIGHT", -230, 0); f.title:SetJustifyH("LEFT"); f.title:SetWordWrap(false)
    f.sub = f:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    f.sub:SetPoint("TOPLEFT", f.title, "BOTTOMLEFT", 0, -4); f.sub:SetPoint("RIGHT", -34, 0); f.sub:SetJustifyH("LEFT"); f.sub:SetWordWrap(false)
    local close = CreateFrame("Button", nil, f, "UIPanelCloseButton")
    close:SetPoint("TOPRIGHT", -2, -2)
    close:SetScript("OnClick", function() f:Hide() end)   -- 10-18 战斗中关不掉：原生红叉走 HideUIPanel，战斗中被拦 → 直接 Hide
    f.all = ns.Button(f, "", 112, 22, function()
        ns.db.ui = ns.db.ui or {}
        ns.db.ui.dqAll = not ns.db.ui.dqAll
        if f.cur then ns.ShowDungeonQuests(f.cur) end
    end)
    f.all:SetPoint("TOPRIGHT", -34, -10)
    f.all:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
        GameTooltip:AddLine(ns.L("默认只列你这个角色能接的（阵营 / 职业）；点一下看全部", "By default only quests your character can take are listed"), 1, 1, 1, true)
        GameTooltip:Show()
    end)
    f.all:SetScript("OnLeave", function() GameTooltip:Hide() end)
    -- 11-04 官方指南：入口行（地区 坐标 位置 + 敌对领地提示），悬停看完整路线，点按钮标入口
    f.ent = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    f.ent:SetPoint("TOPLEFT", 14, -52); f.ent:SetPoint("RIGHT", -128, 0); f.ent:SetJustifyH("LEFT"); f.ent:SetWordWrap(false)
    f.entBtn = ns.Button(f, "", 100, 20, function() if f.cur then ns.DQPinEntrance(f.cur) end end)
    f.entBtn:SetPoint("TOPRIGHT", -20, -50)
    f.entBtn:SetScript("OnEnter", function(self)
        local e, route, warn = ns.DQEntrance(f.cur)
        if not e then return end
        GameTooltip:SetOwner(self, "ANCHOR_BOTTOMLEFT")
        GameTooltip:AddLine(ns.L("入口与路线（官方指南）", "Entrance and route (official guide)"), 1, 0.82, 0)
        if e.sp and e.sp ~= "" then GameTooltip:AddLine(e.sp, 1, 1, 1, true) end
        if route then GameTooltip:AddLine(route, 0.85, 0.85, 0.85, true) end
        if warn then GameTooltip:AddLine(warn, 1, 0.6, 0.4, true) end
        GameTooltip:Show()
    end)
    f.entBtn:SetScript("OnLeave", function() GameTooltip:Hide() end)
    -- 12-03 进度条（做完几条 / 这个角色一共几条），贴在列表上沿
    f.barBg = f:CreateTexture(nil, "ARTWORK"); f.barBg:SetPoint("TOPLEFT", 14, -72); f.barBg:SetSize(596, 3); f.barBg:SetColorTexture(1, 1, 1, 0.08)
    f.barFill = f:CreateTexture(nil, "OVERLAY"); f.barFill:SetPoint("TOPLEFT", f.barBg, "TOPLEFT", 0, 0); f.barFill:SetSize(1, 3); f.barFill:SetColorTexture(0.25, 0.75, 0.25, 0.9)
    f.heads, f.steps = {}, {}
    local sf, c = ns.Scroll(f, 10, -78, 610, 336)
    f.sf, f.child, f.rows = sf, c, {}
    f.foot = f:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    f.foot:SetPoint("BOTTOMLEFT", 14, 8); f.foot:SetPoint("RIGHT", -14, 0); f.foot:SetJustifyH("LEFT"); f.foot:SetWordWrap(false)
    f.foot:SetText(ns.L("点一行：地图上标出现在该找的人 · 图标悬停看装备 · 数据：Dungeon Assistant（Wowhead《无限》1.60.1）+ Dungeon Quests Forever", "Click a row to pin where to go now - hover icons for items - Data: Dungeon Assistant (Wowhead Forever 1.60.1) + Dungeon Quests Forever"))
    f:Hide()
    return f
end

local function rowTooltip(r)
    local q, id = r.q, r.id
    if r.offOnly then
        local o = r.offOnly
        GameTooltip:SetOwner(r, "ANCHOR_RIGHT")
        GameTooltip:AddLine(offTitle(o), 1, 0.82, 0)
        GameTooltip:AddLine(ns.L("来自官方副本任务指南；任务等级、经验、奖励以游戏内为准", "From the official dungeon quest guide; levels, XP and rewards: see in game"), 0.7, 0.7, 0.7, true)
        if o.g then GameTooltip:AddLine(ns.L("接：", "Start: ") .. TD(o.g) .. ((o.z and o.z ~= "") and ("　" .. zoneName(o.ui, o.z) .. ((o.x and o.x > 0) and string.format(" (%.0f, %.0f)", o.x, o.y) or "")) or "") .. ((o.p and o.p ~= "") and ("　" .. TD(o.p)) or ""), 1, 1, 1, true) end
        if o.i then GameTooltip:AddLine(ns.L("任务线起点：", "Chain starts: ") .. TD(o.i) .. (o.n and ("（" .. o.n .. ns.L(" 个任务）", " quests)")) or ""), 0.7, 0.9, 1, true) end
        if o.pre then GameTooltip:AddLine(ns.L("前置：", "Requires: ") .. TD(o.pre), 1, 0.6, 0.4, true) end
        if o.t then GameTooltip:AddLine(ns.L("触发：", "Trigger: ") .. TD(o.t), 1, 0.9, 0.5, true) end
        if o.nt then GameTooltip:AddLine(TD(o.nt), 0.8, 0.8, 0.8, true) end
        GameTooltip:AddLine(ns.L("点击：在地图上标出接任务的人", "Click: pin the quest giver on the map"), 0.5, 0.5, 0.5)
        GameTooltip:Show()
        return
    end
    if not q then return end
    GameTooltip:SetOwner(r, "ANCHOR_RIGHT")
    GameTooltip:AddLine(ns.DQTitle(id), 1, 0.82, 0)
    local st = STATE_TXT[ns.DQState(id)]
    GameTooltip:AddLine(ns.L(st[1], st[2]) .. ns.L("　任务等级 ", "  quest level ") .. (q.lv or 0) .. ns.L("　", "  ") .. (q.req or 0) .. ns.L(" 级可接", "+ to accept"), 0.8, 0.8, 0.8)
    if q.st then GameTooltip:AddLine(ns.L("接：", "Start: ") .. whoText(q.st, (q.stText ~= "") and ns.L(q.stTextC ~= "" and q.stTextC or q.stText, q.stText) or nil), 1, 1, 1, true)
    elseif q.stText ~= "" then GameTooltip:AddLine(ns.L("接：", "Start: ") .. ns.L(q.stTextC ~= "" and q.stTextC or q.stText, q.stText), 1, 1, 1, true) end
    if q.fi and (not q.st or q.fi.id ~= q.st.id) then GameTooltip:AddLine(ns.L("交：", "Turn in: ") .. whoText(q.fi), 1, 1, 1, true) end
    local o = ns.L((q.oc ~= "" and q.oc) or q.o, q.o)
    if o ~= "" then GameTooltip:AddLine(" "); GameTooltip:AddLine(o, 0.85, 0.85, 0.85, true) end
    if #(q.goals or {}) > 0 then
        for _, g in ipairs(q.goals) do
            GameTooltip:AddLine("  " .. ns.L((g.c ~= "" and g.c) or g.n, g.n) .. " x" .. (g.cnt or 1), 0.7, 0.9, 1)
        end
    end
    -- GI-243：职业单人副本任务（盗贼 C 的投递箱任务线等）—— 必须单人 + 任务物品怎么拿（按顺序）
    if q.solo then
        GameTooltip:AddLine(ns.L("必须单人进本：组队进去不算任务进度", "Solo only: a group run does not progress this quest"), 1, 0.4, 0.4, true)
    end
    if q.how and #q.how > 0 then
        GameTooltip:AddLine(" ")
        GameTooltip:AddLine(ns.L("任务物品怎么拿（按顺序）", "How to get the quest items (in order)"), 1, 0.82, 0)
        for i, h in ipairs(q.how) do
            GameTooltip:AddLine(i .. ". " .. ns.L(h.c, (h.e ~= "" and h.e) or h.c), 0.9, 0.9, 0.9, true)
        end
    end
    local chain = q.chain or {}
    if #chain > 1 then
        GameTooltip:AddLine(" ")
        GameTooltip:AddLine(ns.L("任务链（按顺序）", "Quest chain (in order)"), 1, 0.82, 0)
        for i, cid in ipairs(chain) do
            local s = ns.DQState(cid)
            local col = (s == "done") and "|cff40c040" or (cid == id) and "|cffffd100" or "|cffcccccc"
            GameTooltip:AddLine(col .. i .. ". " .. ns.DQTitle(cid) .. (s == "done" and ns.L("（已完成）", " (done)") or s == "log" and ns.L("（已接）", " (in log)") or "") .. "|r", 1, 1, 1, true)
        end
    elseif #(q.pre or {}) > 0 then
        local t = {}
        for _, p in ipairs(q.pre) do t[#t + 1] = ns.DQTitle(p) .. (questDone(p) and ns.L("（已完成）", " (done)") or "") end
        GameTooltip:AddLine(ns.L("前置：", "Requires: ") .. table.concat(t, ns.L("、", ", ")), 1, 0.6, 0.4, true)
    end
    local rw = {}
    for _, i in ipairs(q.r or {}) do rw[#rw + 1] = itemText(i) end
    if #rw > 0 then GameTooltip:AddLine(ns.L("奖励：", "Rewards: ") .. table.concat(rw, ns.L("、", ", ")), 1, 1, 1, true) end
    local ch = {}
    for _, i in ipairs(q.ch or {}) do ch[#ch + 1] = itemText(i) end
    if #ch > 0 then GameTooltip:AddLine(ns.L("任选其一：", "Choose one: ") .. table.concat(ch, ns.L("、", ", ")), 1, 1, 1, true) end
    local tail = {}
    if (q.xp or 0) > 0 then tail[#tail + 1] = ns.L("经验 ", "XP ") .. q.xp end
    if (q.money or 0) > 0 then tail[#tail + 1] = money(q.money) end
    for _, rp in ipairs(q.rep or {}) do tail[#tail + 1] = TD(rp[1]) .. ns.L(" 声望 +", " rep +") .. rp[2] end
    if #tail > 0 then GameTooltip:AddLine(table.concat(tail, ns.L("　", "  ")), 0.7, 0.7, 0.7, true) end
    if (q.changed or "") ~= "" then
        GameTooltip:AddLine(" ")
        GameTooltip:AddLine(ns.L("《无限》改动：", "Changed in Forever: ") .. ns.L(q.changedc ~= "" and q.changedc or q.changed, q.changed), 0.2, 1, 0.6, true)
    end
    local ofc = r.off
    if ofc then
        GameTooltip:AddLine(" ")
        GameTooltip:AddLine(ns.L("官方指南：", "Official guide: ") .. TD(ofc.p or ""), 0.2, 1, 0.6, true)
        if ofc.t then GameTooltip:AddLine(ns.L("触发：", "Trigger: ") .. TD(ofc.t), 1, 0.9, 0.5, true) end
        if ofc.nt then GameTooltip:AddLine(TD(ofc.nt), 0.8, 0.8, 0.8, true) end
    end
    if q.share then GameTooltip:AddLine(ns.L("可以共享给队友", "Shareable with your party"), 0.6, 0.6, 0.6) end
    if q.beta then
        GameTooltip:AddLine(ns.L("这条来自 Beta 实测整理（Dungeon Quests Forever）：任务等级是按副本等级估的，NPC 位置可能还要核对",
            "From beta play-testing notes (Dungeon Quests Forever): level estimated from the dungeon, NPC positions may need checking"), 0.7, 0.7, 0.7, true)
    end
    local nx = (not r.step) and ns.DQNext(id)
    if nx then
        GameTooltip:AddLine(ns.L("点击：在地图上标出要先做的「", "Click: pin the step to do first - ") .. ns.DQTitle(nx.id) .. ns.L("」", ""), 0.5, 0.5, 0.5, true)
    else
        GameTooltip:AddLine(ns.L("点击：在地图上标出接任务的人", "Click: pin the quest giver on the map"), 0.5, 0.5, 0.5)
    end
    GameTooltip:Show()
end

-- 12-03 奖励图标：悬停 = 装备提示，Shift 点 = 贴到聊天框，直接点 = 同点这一行
local function itemIcon(id)
    if C_Item and C_Item.GetItemIconByID then
        local ok, t = pcall(C_Item.GetItemIconByID, id)
        if ok and t then return t end
    end
    if GetItemIcon then return GetItemIcon(id) end
end
local function getIcon(r, k)
    local b = r.icons[k]
    if b then return b end
    b = CreateFrame("Button", nil, r)
    b:SetSize(16, 16)
    b.tex = b:CreateTexture(nil, "ARTWORK"); b.tex:SetAllPoints(); b.tex:SetTexCoord(0.07, 0.93, 0.07, 0.93)
    b:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        if GameTooltip.SetItemByID then GameTooltip:SetItemByID(self.id) end
        GameTooltip:Show()
    end)
    b:SetScript("OnLeave", function() GameTooltip:Hide() end)
    b:SetScript("OnClick", function(self)
        if IsModifiedClick and IsModifiedClick("CHATLINK") and ChatEdit_InsertLink then
            local _, link = ns.ItemInfo(self.id)
            if link then ChatEdit_InsertLink(link) end
            return
        end
        local f = r:GetScript("OnClick")
        if f then f(r) end
    end)
    r.icons[k] = b
    return b
end

-- 12-03 分组标题（现在能做 / 要先做前置 / 等级还不够 / 已完成）：只有「已完成」能点（展开 / 收起）
local function getHead(i)
    local h = pop.heads[i]
    if h then return h end
    h = CreateFrame("Button", nil, pop.child)
    h:SetHeight(22)
    local hl = h:CreateTexture(nil, "HIGHLIGHT"); hl:SetAllPoints(); hl:SetColorTexture(1, 1, 1, 0.05)
    h.t = h:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    h.t:SetPoint("LEFT", 6, 0); h.t:SetJustifyH("LEFT"); h.t:SetWordWrap(false)
    h.r = h:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    h.r:SetPoint("RIGHT", -8, 0); h.r:SetJustifyH("RIGHT")
    h.line = h:CreateTexture(nil, "ARTWORK"); h.line:SetHeight(1); h.line:SetColorTexture(1, 1, 1, 0.10)
    h.line:SetPoint("LEFT", h.t, "RIGHT", 8, 0); h.line:SetPoint("RIGHT", h.r, "LEFT", -8, 0)
    h:SetScript("OnClick", function(self) if self.fn then self.fn() end end)
    pop.heads[i] = h
    return h
end

-- 12-03 任务线的一环（挂在任务卡片下面）：左边一条竖线串起来；点 = 地图标这一环接任务的人，悬停 = 这一环的详情
--   小结行「前置任务线 2/4」也用它（fn = 展开 / 收起）
local function getStep(i)
    local st = pop.steps[i]
    if st then return st end
    st = CreateFrame("Button", nil, pop.child)
    st:SetHeight(18)
    if st.SetFrameLevel and pop.child.GetFrameLevel then st:SetFrameLevel((pop.child:GetFrameLevel() or 1) + 4) end
    local hl = st:CreateTexture(nil, "HIGHLIGHT"); hl:SetPoint("TOPLEFT", 26, 0); hl:SetPoint("BOTTOMRIGHT", -4, 0); hl:SetColorTexture(1, 0.82, 0, 0.08)
    st.line = st:CreateTexture(nil, "BACKGROUND"); st.line:SetWidth(1); st.line:SetColorTexture(1, 1, 1, 0.18)
    st.line:SetPoint("TOP", st, "TOPLEFT", 38, 0); st.line:SetPoint("BOTTOM", st, "BOTTOMLEFT", 38, 0)
    st.ic = st:CreateTexture(nil, "ARTWORK"); st.ic:SetSize(12, 12); st.ic:SetPoint("CENTER", st, "LEFT", 38, 0)
    st.t = st:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    st.t:SetPoint("LEFT", 50, 0); st.t:SetJustifyH("LEFT"); st.t:SetWordWrap(false)
    st.s = st:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    st.s:SetPoint("RIGHT", -8, 0); st.s:SetWidth(96); st.s:SetJustifyH("RIGHT"); st.s:SetWordWrap(false)
    st.w = st:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    st.w:SetPoint("LEFT", 256, 0); st.w:SetPoint("RIGHT", st.s, "LEFT", -6, 0); st.w:SetJustifyH("LEFT"); st.w:SetWordWrap(false)
    st.step, st.off, st.offOnly = true, false, false
    st:SetScript("OnEnter", function(self) if self.q then rowTooltip(self) end end)
    st:SetScript("OnLeave", function() GameTooltip:Hide() end)
    st:SetScript("OnClick", function(self)
        if self.fn then self.fn() elseif self.q then ns.DQWaypoint(self.q) end
    end)
    pop.steps[i] = st
    return st
end

local function getRow(i)
    local r = pop.rows[i]
    if r then return r end
    r = CreateFrame("Button", nil, pop.child)
    r.bg = r:CreateTexture(nil, "BACKGROUND"); r.bg:SetAllPoints(); r.bg:SetColorTexture(1, 1, 1, 0.03)
    local hl = r:CreateTexture(nil, "HIGHLIGHT"); hl:SetAllPoints(); hl:SetColorTexture(1, 0.82, 0, 0.07)
    r.ic = r:CreateTexture(nil, "ARTWORK"); r.ic:SetSize(18, 18); r.ic:SetPoint("TOPLEFT", 6, -6)
    r.t = r:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    r.t:SetPoint("TOPLEFT", 30, -6); r.t:SetPoint("RIGHT", -150, 0); r.t:SetJustifyH("LEFT"); r.t:SetWordWrap(false)
    r.tag = r:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    r.tag:SetPoint("TOPRIGHT", -8, -8); r.tag:SetWidth(140); r.tag:SetJustifyH("RIGHT"); r.tag:SetWordWrap(false)
    r.a = r:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    r.a:SetPoint("TOPLEFT", 30, -25); r.a:SetPoint("RIGHT", -8, 0); r.a:SetJustifyH("LEFT"); r.a:SetWordWrap(false)
    r.b = r:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    r.b:SetPoint("TOPLEFT", 30, -41); r.b:SetPoint("RIGHT", -8, 0); r.b:SetJustifyH("LEFT"); r.b:SetWordWrap(false)
    r:SetScript("OnEnter", rowTooltip)
    r:SetScript("OnLeave", function() GameTooltip:Hide() end)
    r:SetScript("OnClick", function(self)
        if self.offOnly then offWaypoint(self.offOnly) return end
        -- 12-03 前置没做完 → 标要先做的那一环（以前标的是这条自己，去了也接不了）
        local nx = self.id and ns.DQNext(self.id)
        if nx and nx.q then
            ns.Print(ns.L("要先做前置：", "Do this first: ") .. ns.DQTitle(nx.id))
            ns.DQWaypoint(nx.q)
        else
            ns.DQWaypoint(self.q)
        end
    end)
    r.bar = r:CreateTexture(nil, "BORDER"); r.bar:SetWidth(3); r.bar:SetPoint("TOPLEFT", 0, 0); r.bar:SetPoint("BOTTOMLEFT", 0, 0)
    r.icons = {}
    r.off, r.offOnly, r.step = false, false, false
    pop.rows[i] = r
    return r
end

-- 列表（给测试 / 规划页用）：这个副本对当前角色的任务，按「能接 > 已接 > 先做前置 > 等级不够 > 已完成」再按等级排
function ns.DQList(d, all)
    local list = {}
    for _, id in ipairs(d.q or {}) do
        local q = ns.DQ.quests[id]
        if q and (all or ns.DQFits(q)) then list[#list + 1] = { id = id, q = q, s = ns.DQState(id) } end
    end
    table.sort(list, function(a, b)
        if ORDER[a.s] ~= ORDER[b.s] then return ORDER[a.s] < ORDER[b.s] end
        if a.q.lv ~= b.q.lv then return a.q.lv < b.q.lv end
        return a.id < b.id
    end)
    return list
end

-- 12-03 分组标题 / 卡片左侧色条 / 展开状态（openQ[任务] = true 全展开 · false 收起 · nil 自动；showDone[副本] 同理，只在本次登录内记着）
local SECTION = {
    now = { "现在能做", "Ready now", "|cff40ff40" }, pre = { "要先做前置", "Lead-in needed", "|cffff9966" },
    low = { "等级还不够", "Level too low", "|cff9a9a9a" }, done = { "已完成", "Done", "|cff7f7f7f" },
}
local SEC_OF = { ok = "now", log = "now", pre = "pre", low = "low", done = "done" }
local BAR = { ok = { 0.25, 0.9, 0.25, 0.9 }, log = { 1, 0.82, 0, 0.9 }, pre = { 1, 0.6, 0.4, 0.8 }, low = { 0.5, 0.5, 0.5, 0.6 }, done = { 0.4, 0.4, 0.4, 0.4 } }
local openQ, showDone = {}, setmetatable({}, { __mode = "k" })
local focusId, focusD   -- 11-23 定位的任务 + 它所在的副本（换副本就清掉）
function ns._DQPop() return pop end   -- 测试用
function ns._DQFocus() return focusId end
-- focus：要定位的任务 ID（11-23「前5」点任务奖励件 → ns.DQOpenForItem）；不在「只看我能接的」里就临时显示全部
function ns.ShowDungeonQuests(d, parent, focus)
    if type(d) == "string" then d = ns.DQForDungeon(d) end
    if not d then return end
    parent = parent or (ns.ActivePage and ns.ActivePage()) or ns.LootPage
    if not parent then return end
    if not pop or pop:GetParent() ~= parent then
        if pop then pop:Hide() end
        pop = build(parent)
    end
    if focus or focusD ~= d then focusId, focusD = focus, d end
    pop.cur = d
    local all = ns.db.ui and ns.db.ui.dqAll
    local list = ns.DQList(d, all)
    local fy
    if focusId and not all then
        local hit = false
        for _, e in ipairs(list) do if e.id == focusId then hit = true end end
        if not hit then list = ns.DQList(d, true) end
    end
    local nOk, nDone = 0, 0
    for _, e in ipairs(list) do
        if e.s == "ok" or e.s == "log" then nOk = nOk + 1 elseif e.s == "done" then nDone = nDone + 1 end
    end
    local dn = d.n
    for _, ld in ipairs((ns.Data.loot or {}).dungeons or {}) do
        if ld.nEn == (d.loot or {})[1] then dn = ns.L((ld.n or ""):gsub("：.*$", ""), d.n) break end
    end
    pop.title:SetText("|cffffd100" .. dn .. "|r " .. ns.L("副本任务", "dungeon quests") .. "  |cff888888" .. #list .. "|r")
    pop.sub:SetText(ns.EnSafe(string.format(ns.L("等级 %d-%d · 现在能接 %d 个 · 已完成 %d 个", "Level %d-%d - %d available - %d done"), d.min, d.max, nOk, nDone)))
    pop.all:SetText(all and ns.L("只看我能接的", "Mine only") or ns.L("显示全部", "Show all"))
    for _, r in ipairs(pop.rows) do
        r:Hide(); r.offOnly = false; r.off = false; r.bg:SetColorTexture(1, 1, 1, 0.03)
        r.bar:Hide()
        for _, b in ipairs(r.icons) do b:Hide() end
        r.b:ClearAllPoints(); r.b:SetPoint("TOPLEFT", 30, -41); r.b:SetPoint("RIGHT", -8, 0)
    end
    for _, h in ipairs(pop.heads) do h:Hide() end
    for _, st in ipairs(pop.steps) do st:Hide() end
    pop.barFill:SetWidth(math.max(1, 596 * ((#list > 0) and (nDone / #list) or 0)))
    pop.barFill:SetShown(nDone > 0)
    local ent, _, warn = ns.DQEntrance(d)
    if ent then
        local at = (ent.x and ent.x > 0) and string.format(" (%.0f, %.0f)", ent.x, ent.y) or ""
        pop.ent:SetText("|cffaaaaaa" .. ns.L("入口：", "Entrance: ") .. "|r" .. TAG_OUT .. (ent.zc or "") .. "|r" .. at
            .. ((ent.sp and ent.sp ~= "") and ("　" .. ent.sp) or "") .. (warn and ("　|cffff9966" .. warn .. "|r") or ""))
        pop.entBtn:SetText(ns.L("入口路线", "Route")); pop.entBtn:Show()
    else
        pop.ent:SetText(""); pop.entBtn:Hide()
    end
    local offMap = offByQid(d)
    local y = -2
    if #list == 0 then
        local r = getRow(1)
        r.q, r.id = nil, nil
        r.ic:Hide(); r.tag:SetText(""); r.a:SetText(""); r.b:SetText("")
        local others = #ns.DQList(d, true)
        local msg
        if others == 0 then
            msg = d.new and ns.L("《无限》新副本：任务还没公开（Beta 等级上限还没开到这里）", "New Forever dungeon: quests not public yet")
                or ns.L("这个副本没有任务数据", "No quest data for this dungeon")
        else
            local fac = (d.side == "H") and ns.L("部落", "Horde") or (d.side == "A") and ns.L("联盟", "Alliance") or nil
            msg = (fac and string.format(ns.L("这是%s副本，%d 个任务都是%s的", "A %s dungeon: all %d quests are %s"), fac, others, fac)
                or string.format(ns.L("%d 个任务都是另一阵营或别的职业的", "All %d quests are for the other faction or other classes"), others))
                .. ns.L("，点右上「显示全部」看", " - click Show all")
        end
        r.t:SetText("|cff999999" .. msg .. "|r")
        r:ClearAllPoints(); r:SetPoint("TOPLEFT", 0, y); r:SetPoint("RIGHT", pop.child, "RIGHT", -4, 0); r:SetHeight(30); r:Show()
        y = y - 32
    end
    -- 12-03 分组：现在能做（能接 / 已接）→ 要先做前置 → 等级还不够 → 已完成（默认收起；全做完了 / 定位的任务在里面 → 展开）
    local nPre, nLow, focusDone = 0, 0, false
    for _, e in ipairs(list) do
        if e.s == "pre" then nPre = nPre + 1 elseif e.s == "low" then nLow = nLow + 1 end
        if e.s == "done" and e.id == focusId then focusDone = true end
    end
    local doneOpen = showDone[d]
    if doneOpen == nil then doneOpen = (nDone == #list) end
    if focusDone then doneOpen = true end
    local nHead, nStep, sec = 0, 0, nil
    local function head(key)
        nHead = nHead + 1
        local h = getHead(nHead)
        local S = SECTION[key]
        local n = (key == "now") and nOk or (key == "pre") and nPre or (key == "low") and nLow or nDone
        h.t:SetText(S[3] .. ns.L(S[1], S[2]) .. "|r  |cff888888" .. n .. "|r"
            .. ((key == "done" and nDone == #list) and ("  |cff40c040" .. ns.L("这个副本你能接的任务都做完了", "Every quest you can take here is done") .. "|r") or ""))
        if key == "done" then
            h.r:SetText(doneOpen and ns.L("收起", "Hide") or ns.L("展开", "Show"))
            h.fn = function() showDone[d] = not doneOpen; ns.ShowDungeonQuests(d, pop:GetParent()) end
        else
            h.r:SetText(""); h.fn = false
        end
        h:EnableMouse(key == "done")
        h:ClearAllPoints(); h:SetPoint("TOPLEFT", 0, y); h:SetPoint("RIGHT", pop.child, "RIGHT", -4, 0); h:Show()
        y = y - 24
    end
    local function place(st, yy)
        st:ClearAllPoints(); st:SetPoint("TOPLEFT", pop.child, "TOPLEFT", 0, yy); st:SetPoint("RIGHT", pop.child, "RIGHT", -4, 0); st:Show()
    end
    for i, e in ipairs(list) do
        local q, r = e.q, getRow(i)
        r.q, r.id = q, e.id
        local key = SEC_OF[e.s]
        if key ~= sec then sec = key; head(key) end
        if key ~= "done" or doneOpen then
            if e.id == focusId then fy = -y; r.bg:SetColorTexture(1, 0.82, 0, 0.22) end
            r.off = offMap[e.id] or false
            r.ic:SetTexture(STATE_TEX[e.s]); r.ic:Show()
            r.ic:SetDesaturated(e.s == "low" or e.s == "pre")
            local tc = (e.s == "done") and "|cff7f7f7f" or (e.s == "low") and "|cff9a9a9a" or "|cffffd100"
            r.t:SetText(tc .. ns.DQTitle(e.id) .. "|r  |cff888888Lv." .. (q.lv or 0) .. "|r")
            local tags = {}
            local st = STATE_TXT[e.s]
            tags[#tags + 1] = (e.s == "ok" and "|cff40ff40" or e.s == "log" and "|cffffd100" or "|cff9a9a9a") .. ns.L(st[1], st[2]) .. "|r"
            if q.solo then tags[#tags + 1] = "|cffff6666" .. ns.L("单人", "Solo") .. "|r" end
            if q.new then tags[#tags + 1] = "|cff33ff99" .. ns.L("新", "New") .. "|r" end
            if (q.changed or "") ~= "" then tags[#tags + 1] = "|cff33ff99" .. ns.L("有改动", "Changed") .. "|r" end
            if q.beta and not r.off then tags[#tags + 1] = "|cffaaaaaaBeta|r" end
            if r.off then tags[#tags + 1] = "|cff33ff99" .. ns.L("官方", "Official") .. "|r" end
            if r.off and r.off.t then tags[#tags + 1] = "|cffffd100" .. ns.L("触发", "Trigger") .. "|r" end
            r.tag:SetText(table.concat(tags, " "))
            local stx = (q.stText ~= "") and ns.L(q.stTextC ~= "" and q.stTextC or q.stText, q.stText) or ""
            local where = q.st and whoText(q.st, stx) or stTextWhere(stx, q.stText)
                or (TAG_UNK .. ns.L("位置未知", "location unknown") .. "|r" .. (q.fi and (ns.L("　交：", "  Turn in: ") .. whoText(q.fi)) or ns.L("（以游戏内为准）", " (see in game)")))
            local pre = ""
            if #(q.pre or {}) > 0 and e.s == "pre" then pre = "　|cffff9966" .. ns.L("前置：", "Needs: ") .. ns.DQTitle(q.pre[1]) .. (#q.pre > 1 and ns.L(" 等", " ...") or "") .. "|r" end
            r.a:SetText("|cffaaaaaa" .. ns.L("接：", "Start: ") .. "|r" .. where .. pre)
            local rw = {}
            for _, it in ipairs(q.r or {}) do rw[#rw + 1] = itemText(it) end
            if #(q.ch or {}) > 0 then
                local ch = {}
                for _, it in ipairs(q.ch) do ch[#ch + 1] = itemText(it) end
                rw[#rw + 1] = ns.L("任选：", "choose: ") .. table.concat(ch, ns.L(" / ", " / "))
            end
            if (q.xp or 0) > 0 then rw[#rw + 1] = "|cffaaaaaa" .. ns.L("经验 ", "XP ") .. q.xp .. "|r" end
            -- GI-243：有「物品怎么拿」步骤的放最前（这行不换行，放后面会被奖励挤掉）
            local howHint = (q.how and #q.how > 0) and ("|cffffd100" .. ns.L("悬停看任务物品怎么拿", "Hover: how to get the items") .. "|r　") or ""
            r.b:SetText(howHint .. (#rw > 0 and (ns.L("奖励：", "Rewards: ") .. table.concat(rw, ns.L("、", ", "))) or ("|cff777777" .. ns.L("没有物品奖励", "No item reward") .. "|r")))
            local bc = BAR[e.s]
            r.bar:SetColorTexture(bc[1], bc[2], bc[3], bc[4]); r.bar:Show()
            -- 奖励图标（最多 6 个）：排在第三行最前，名字跟在后面
            local nIc = 0
            for _, t in ipairs({ q.r or {}, q.ch or {} }) do
                for _, it in ipairs(t) do
                    local tex = (nIc < 6) and itemIcon(it)
                    if tex then
                        nIc = nIc + 1
                        local ib = getIcon(r, nIc)
                        ib.id = it; ib.tex:SetTexture(tex)
                        ib:ClearAllPoints(); ib:SetPoint("TOPLEFT", 30 + (nIc - 1) * 18, -39); ib:Show()
                    end
                end
            end
            if nIc > 0 then r.b:ClearAllPoints(); r.b:SetPoint("TOPLEFT", 34 + nIc * 18, -41); r.b:SetPoint("RIGHT", -8, 0) end
            -- 前置任务线：小结行「前置任务线 2/4」+ 一环一行。默认只列还没做的环（做完的收着）；都做完了 / 整条已完成 → 只留小结行
            local h = 58
            local track = ns.DQTrack(e.id)
            if #track > 0 then
                local nd = 0
                for _, st in ipairs(track) do if st.s == "done" then nd = nd + 1 end end
                local mode = openQ[e.id]
                local full = (mode == true)
                local show = full or (mode == nil and nd < #track and e.s ~= "done")
                nStep = nStep + 1
                local sm = getStep(nStep)
                sm.q, sm.id = false, false
                sm.ic:Hide(); sm.line:Hide(); sm.w:SetText(""); sm.t:SetWidth(440)
                -- 没做的环太多（最长的线 15 环）→ 先列 4 环，剩下的写「后面还有 N 环」，点「看全部」再展开
                local tail = (show and not full) and math.max(0, (#track - nd) - 4) or 0
                local more = show and not full and (nd > 0 or tail > 0)
                sm.t:SetText("|cffaaaaaa" .. ns.L("前置任务线", "Lead-in chain") .. "|r  " .. ((nd == #track) and "|cff40c040" or "|cffffd100") .. nd .. "/" .. #track .. "|r"
                    .. ((nd == #track) and ("  |cff40c040" .. ns.L("前置都做完了", "all done") .. "|r")
                        or (more and nd > 0) and ("  |cff777777" .. string.format(ns.L("做完的 %d 环收着", "%d done steps folded"), nd) .. "|r") or "")
                    .. ((tail > 0) and ("  |cff777777" .. string.format(ns.L("先列 4 环，后面还有 %d 环", "next 4 shown, %d more after"), tail) .. "|r") or ""))
                sm.s:SetText("|cff888888" .. ((more and ns.L("看全部", "Show all")) or (show and ns.L("收起", "Hide")) or ns.L("展开", "Show")) .. "|r")
                local qid = e.id
                sm.fn = function()
                    openQ[qid] = (more or not show) and true or false
                    ns.ShowDungeonQuests(d, pop:GetParent())
                end
                place(sm, y - h); h = h + 18
                if show then
                    local nextUsed, nShown = false, 0
                    for k, st in ipairs(track) do
                        local isNext = (st.s ~= "done") and not nextUsed
                        if isNext then nextUsed = true end
                        if full or (st.s ~= "done" and nShown < 4) then
                            nShown = nShown + 1
                            nStep = nStep + 1
                            local sr = getStep(nStep)
                            sr.q, sr.id, sr.fn = st.q, st.id, false
                            sr.line:Show(); sr.ic:Show(); sr.t:SetWidth(200)
                            sr.ic:SetTexture((st.s == "done") and STATE_TEX.done or (st.s == "log") and STATE_TEX.log or STATE_TEX.ok)
                            sr.ic:SetDesaturated(st.s ~= "done" and not isNext)
                            sr.ic:SetAlpha((st.s == "done" or isNext) and 1 or 0.6)
                            local col = (st.s == "done") and "|cff7f7f7f" or isNext and "|cffffd100" or "|cffbbbbbb"
                            sr.t:SetText(col .. k .. ". " .. ns.DQTitle(st.id) .. ((#st.ids > 1) and ns.L("（几选一）", " (any one)") or "") .. "|r")
                            local sq = st.q
                            local sx = sq and (sq.stText ~= "") and ns.L(sq.stTextC ~= "" and sq.stTextC or sq.stText, sq.stText) or ""
                            sr.w:SetText((sq and sq.st and whoText(sq.st, sx)) or sx)
                            local tag
                            if st.s == "done" then tag = "|cff40c040" .. ns.L("已完成", "Done") .. "|r"
                            elseif not isNext then tag = "|cff777777" .. ns.L("之后做", "Later") .. "|r"
                            elseif st.s == "log" then tag = "|cffffd100" .. ns.L("已接 · 去完成", "In log") .. "|r"
                            elseif st.s == "low" then tag = "|cff9a9a9a" .. ((sq and sq.req) or "?") .. ns.L(" 级可接", "+ to accept") .. "|r"
                            else tag = "|cff40ff40" .. ns.L("现在去接", "Go now") .. "|r" end
                            sr.s:SetText(tag)
                            place(sr, y - h); h = h + 18
                        end
                    end
                end
                h = h + 6
            end
            r:ClearAllPoints(); r:SetPoint("TOPLEFT", 0, y); r:SetPoint("RIGHT", pop.child, "RIGHT", -4, 0); r:SetHeight(h)
            r:Show()
            y = y - h - 2
        else
            r:Hide()   -- 新建的框体默认是显示的
        end
    end
    -- 官方指南里有、本地任务数据对不上的任务（多是《无限》新任务）：单独列，名字以官方文章为准
    local extra = offList(d, all)
    if #extra > 0 then
        local hi = #list + 1 + ((#list == 0) and 1 or 0)
        local h = getRow(hi)
        h.q, h.id, h.offOnly, h.off = nil, nil, false, false
        h.ic:Hide(); h.tag:SetText(""); h.a:SetText(""); h.b:SetText("")
        h.t:SetText("|cff33ff99" .. ns.L("官方指南补充", "Official guide additions") .. "|r  |cff888888" .. #extra .. "|r  |cff777777"
            .. ns.L("（本地任务数据里没有或对不上，等级 / 奖励以游戏内为准）", "(not in local quest data; see in game for level / rewards)") .. "|r")
        h:ClearAllPoints(); h:SetPoint("TOPLEFT", 0, y); h:SetPoint("RIGHT", pop.child, "RIGHT", -4, 0); h:SetHeight(26); h:Show()
        y = y - 28
        for j, o in ipairs(extra) do
            local r = getRow(hi + j)
            r.q, r.id, r.off, r.offOnly = nil, nil, false, o
            r.ic:SetTexture(STATE_TEX.ok); r.ic:SetDesaturated(false); r.ic:Show()
            r.t:SetText("|cffffd100" .. offTitle(o) .. "|r")
            local tags = {}
            if o.s == "A" then tags[#tags + 1] = "|cff66aaff" .. ns.L("联盟", "Alliance") .. "|r" elseif o.s == "H" then tags[#tags + 1] = "|cffff6666" .. ns.L("部落", "Horde") .. "|r" end
            if o.k then tags[#tags + 1] = "|cffc69bff" .. TD(o.k) .. ns.L("限定", " only") .. "|r" end
            if o.t then tags[#tags + 1] = "|cffffd100" .. ns.L("触发", "Trigger") .. "|r" end
            r.tag:SetText(table.concat(tags, " "))
            local who = (o.g and o.g ~= "") and (TD(o.g) .. ns.L(" · ", " - ")) or ""
            local where
            if o.w == "in" then
                where = who .. TAG_IN .. ns.L("副本内", "Inside") .. "|r" .. (o.t and (" " .. TD(o.t)) or "")
            else
                local at = (o.x and o.x > 0) and string.format(" (%.0f, %.0f)", o.x, o.y) or ""
                where = who .. TAG_OUT .. ns.L("副本外", "Outside") .. "|r " .. zoneName(o.ui, o.z or "") .. at .. ((o.p and o.p ~= "") and (" " .. TD(o.p)) or "")
                if o.t and who == "" then where = where .. " " .. TD(o.t) end
            end
            r.a:SetText("|cffaaaaaa" .. ns.L("接：", "Start: ") .. "|r" .. where)
            local bits = {}
            if o.i then bits[#bits + 1] = ns.L("起点任务：", "Starts with: ") .. TD(o.i) end
            if o.n then bits[#bits + 1] = ns.L("任务线共 ", "Chain of ") .. o.n .. ns.L(" 个", "") end
            if o.pk then bits[#bits + 1] = (o.pk > 0) and (ns.L("奖励任选其一（", "Choose one of ") .. o.pk .. ns.L(" 件）", "")) or ns.L("固定奖励", "Fixed reward") end
            if o.ex then bits[#bits + 1] = ns.L("额外：", "Extra: ") .. TD(o.ex) end
            r.b:SetText("|cffbbbbbb" .. table.concat(bits, ns.L("　", "  ")) .. "|r")
            r:ClearAllPoints(); r:SetPoint("TOPLEFT", 0, y); r:SetPoint("RIGHT", pop.child, "RIGHT", -4, 0); r:SetHeight(58)
            r:Show()
            y = y - 60
        end
    end
    pop.child:SetHeight(-y + 4)
    if fy and focus and pop.sf.SetVerticalScroll then pop.sf:SetVerticalScroll(fy) end
    pop:Show()
end

-- 11-23 用户「如果是任务的，可以直接打开任务链」：奖励物品 → 副本任务（奖励 / 任选奖励里有它的优先，没有按任务名对）→ 打开那个副本的任务弹框并定位
function ns.DQOpenForItem(id, qname, dry)   -- dry = 只问找不找得到，不打开（11-26 BiS 任务线面板的「在副本任务页查看」）
    if not ns.DQ then return false end
    local best, byName
    for k, q in pairs(ns.DQ.quests) do
        if (q.d or "") ~= "" then
            for _, t in ipairs({ q.r or {}, q.ch or {} }) do
                for _, x in ipairs(t) do if x == id and (not best or k < best) then best = k end end
            end
            if qname and qname ~= "" and (q.c == qname or q.n == qname) and (not byName or k < byName) then byName = k end
        end
    end
    local qid = best or byName
    if not qid then return false end
    for _, d in ipairs(ns.DQ.dungeons) do
        if d.k == ns.DQ.quests[qid].d then if not dry then ns.ShowDungeonQuests(d, nil, qid) end; return qid end
    end
    return false
end

-- 物品 / 任务名异步回来后刷新开着的弹框（只在弹框显示时刷，节流 0.3 秒）
local ev = CreateFrame("Frame")
local pending = false
ev:RegisterEvent("GET_ITEM_INFO_RECEIVED")
pcall(ev.RegisterEvent, ev, "ITEM_DATA_LOAD_RESULT")
pcall(ev.RegisterEvent, ev, "QUEST_DATA_LOAD_RESULT")      -- 《无限》客户端没有的事件别让整个插件报错
pcall(ev.RegisterEvent, ev, "QUEST_TURNED_IN")
pcall(ev.RegisterEvent, ev, "QUEST_ACCEPTED")
ev:SetScript("OnEvent", function()
    if not pop or not pop:IsShown() or pending then return end
    pending = true
    C_Timer.After(0.3, function()
        pending = false
        if pop and pop:IsShown() and pop.cur then ns.ShowDungeonQuests(pop.cur, pop:GetParent()) end
    end)
end)
