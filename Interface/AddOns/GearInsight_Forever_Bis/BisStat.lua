-- 12-16 共建看板 GI-478「推荐装备页面能否加入属性…开荒前装备推荐增加了多少属性，尤其是坦克的防御等级，最好能把现在属性也放上去。外加一栏对比栏」：
--   60 级 BiS 页「属性对比」：三列 当前（身上装备合计）/ 推荐（当前所选套装 —— 团本毕业或开荒前 —— 整套换上后的合计）/ 差值（绿 + / 红 -）。
--   ⛔ 不估权重：数值只取游戏自己的物品数据 —— GetItemStats(link)；客户端没给的「装备：」常驻属性（防御 / 命中 / 暴击 / 法伤…，经典版是装备效果）
--   再从同一件的物品提示里读「装备：」行补上（同一件同一属性 GetItemStats 有了就不读提示，不重复算）；触发特效 / 对某类怪才有的不算。附魔 / 套装加成不计（两边同口径）。
--   推荐那套：每格 = 页面上那件（BisPage 的 c.it）；没推荐的格子保持身上那件；主手推双手武器时副手算空。查看模式（看别的职业 / 别人分享的）不对比。
--   按专精把重点属性排前面（坦克：防御 / 护甲 / 耐力 / 躲闪 / 招架 / 格挡…），其余折叠在「其他属性」里。
--   面板挂在主窗口右侧外面（不遮 BiS 页任何格子），页底左下角「属性对比」按钮收起 / 展开；设置「BiS 页属性对比」关掉 = 按钮和面板都不出（ns.db.ui.bisStatOff，nil = 开）。
--   物品没缓存：先 RequestLoadItemDataByID，GET_ITEM_INFO_RECEIVED 到了只重算这块面板；5 秒还没到的按「读不到，未计入」写明，⛔ 不长期挂「读取中」。
--   HOLD（_hold.txt）：游戏里实测过、用户说「发版」才解除。⛔ 这里的文件都晚于主插件加载：文件头 ns = _G.GearInsightForever or ns
local _, ns = ...; ns = _G.GearInsightForever or ns

local FONT = STANDARD_TEXT_FONT or "Fonts\\ARKai_T.ttf"
local PW, RH, TOPH = 244, 14, 50
local PCT = { hit = 1, crit = 1, shit = 1, scrit = 1, dodge = 1, parry = 1, block = 1 }
local LBL = { str = { "力量", "Strength" }, agi = { "敏捷", "Agility" }, sta = { "耐力", "Stamina" }, int = { "智力", "Intellect" }, spi = { "精神", "Spirit" },
    armor = { "护甲", "Armor" }, def = { "防御", "Defense" }, dodge = { "躲闪", "Dodge" }, parry = { "招架", "Parry" }, block = { "格挡几率", "Block" },
    blockv = { "格挡值", "Block value" }, hit = { "命中", "Hit" }, crit = { "暴击", "Crit" }, shit = { "法术命中", "Spell hit" }, scrit = { "法术暴击", "Spell crit" },
    sp = { "法伤和治疗", "Spell power" }, spdmg = { "法术伤害", "Spell damage" }, heal = { "治疗", "Healing" }, ap = { "攻击强度", "Attack power" },
    rap = { "远程攻击强度", "Ranged AP" }, mp5 = { "每 5 秒回蓝", "MP5" }, hp5 = { "每 5 秒回血", "HP5" }, haste = { "急速", "Haste" } }
-- GetItemStats 的键（去掉 ITEM_MOD_ 前缀和 _SHORT 后缀）→ 统一键；不认识的键照原样列在「其他属性」（名字用客户端全局串）
local KEY = { STRENGTH = "str", AGILITY = "agi", STAMINA = "sta", INTELLECT = "int", SPIRIT = "spi", DEFENSE_SKILL_RATING = "def", DODGE_RATING = "dodge",
    PARRY_RATING = "parry", BLOCK_RATING = "block", BLOCK_VALUE = "blockv", HIT_RATING = "hit", HIT_MELEE_RATING = "hit", HIT_RANGED_RATING = "hit",
    HIT_SPELL_RATING = "shit", CRIT_RATING = "crit", CRIT_MELEE_RATING = "crit", CRIT_RANGED_RATING = "crit", CRIT_SPELL_RATING = "scrit",
    SPELL_POWER = "sp", SPELL_DAMAGE_DONE = "spdmg", SPELL_HEALING_DONE = "heal", ATTACK_POWER = "ap", RANGED_ATTACK_POWER = "rap",
    FERAL_ATTACK_POWER = "ap", POWER_REGEN0 = "mp5", MANA_REGENERATION = "mp5", HEALTH_REGEN = "hp5", HEALTH_REGENERATION = "hp5", HASTE_RATING = "haste" }
-- 物品提示「装备：」行 → 统一键（从上往下第一条命中的算；中文 / 英文各一组关键词，同组全含才算）
local EQ = {
    { "shit", { "法术", "击中" }, { "hit with spells" } }, { "scrit", { "法术", "致命一击" }, { "critical strike with spells" } },
    { "hit", { "击中", "几率" }, { "chance to hit" } }, { "crit", { "致命一击" }, { "critical strike" } },
    { "def", { "防御" }, { "defense" } }, { "dodge", { "躲闪" }, { "dodge" } }, { "parry", { "招架" }, { "parry" } },
    { "blockv", { "格挡值" }, { "block value" } }, { "block", { "格挡" }, { "block" } },
    { "sp", { "伤害和治疗" }, { "damage and healing" } }, { "heal", { "治疗" }, { "healing" } }, { "spdmg", { "法术", "伤害" }, { "damage done by" } },
    { "rap", { "远程攻击强度" }, { "ranged attack power" } }, { "ap", { "攻击强度" }, { "attack power" } },
    { "mp5", { "法力值", "5秒" }, { "mana per 5" } }, { "hp5", { "生命值", "5秒" }, { "health per 5" } },
}
-- 触发 / 条件特效（击中时、被击中、对亡灵…）不算常驻属性
local SKIP = { "可能", "有时", "击中时", "被击中", "亡灵", "恶魔", "may ", "when ", "chance on hit", "undead", "demon" }
-- 按专精排重点属性（前 3 个就算是 0 也列出来，比如坦克的防御）
local TANK, BEAR = { "def", "armor", "sta", "dodge", "parry", "block", "blockv", "str", "agi", "hit" }, { "def", "armor", "sta", "agi", "dodge", "str", "ap", "hit", "crit" }
local MELEE, HUNT = { "str", "agi", "ap", "hit", "crit", "sta", "armor" }, { "agi", "rap", "ap", "hit", "crit", "int", "sta" }
local CAST, HEAL = { "int", "sp", "spdmg", "shit", "scrit", "sta", "spi", "mp5" }, { "heal", "sp", "int", "mp5", "spi", "scrit", "sta" }
local ROLE = { ["Warrior/Protection"] = TANK, ["Paladin/Protection"] = TANK, ["Druid/Guardian"] = BEAR, ["Paladin/Holy"] = HEAL, ["Priest/Holy"] = HEAL,
    ["Priest/Discipline"] = HEAL, ["Shaman/Restoration"] = HEAL, ["Druid/Restoration"] = HEAL, ["Priest/Shadow"] = CAST, ["Shaman/Elemental"] = CAST, ["Druid/Balance"] = CAST }
local function role(full)
    local cls = (full or ""):match("^(%a+)/") or ""
    return ROLE[full or ""] or (cls == "Hunter" and HUNT) or ((cls == "Mage" or cls == "Warlock") and CAST) or MELEE
end

local function on() return not (ns.db and ns.db.ui and ns.db.ui.bisStatOff) end
local function ui() ns.db.ui = ns.db.ui or {}; return ns.db.ui end

-- ---------- 每件物品的属性（按链接缓存）----------
local C, WAIT, MISS = {}, {}, {}   -- C[链接] = { 统一键 = 数值 }；WAIT[id] = 等服务器；MISS[id] = 读不到（服务器说没有 / 5 秒没到）
local ev, soon, tip
local function canon(k)
    if k == "RESISTANCE0_NAME" then return "armor" end
    local r = k:match("^RESISTANCE(%d)_NAME$")
    if r then return "res" .. r end
    local m = k:match("^ITEM_MOD_(.-)_SHORT$") or k:match("^ITEM_MOD_(.+)$")
    if not m or m:find("DAMAGE_PER_SECOND", 1, true) then return nil end
    return KEY[m] or k
end
local function tipLines(link)
    local out, TI = {}, rawget(_G, "C_TooltipInfo")
    if TI and TI.GetHyperlink then
        local ok, d = pcall(TI.GetHyperlink, link)
        if ok and type(d) == "table" and type(d.lines) == "table" then
            for _, l in ipairs(d.lines) do out[#out + 1] = l.leftText end
            return out
        end
    end
    -- 没有 C_TooltipInfo：自己一张隐藏提示框（⛔ 不碰 GameTooltip，Auctionator 等钩在它上面）
    if not tip then
        local ok, t = pcall(CreateFrame, "GameTooltip", "GIFBisStatScan", nil, "GameTooltipTemplate")
        if not ok or not t then return out end
        tip = t
    end
    tip:SetOwner(WorldFrame or UIParent, "ANCHOR_NONE")
    tip:ClearLines()
    pcall(tip.SetHyperlink, tip, link)
    for i = 1, (tip:NumLines() or 0) do
        local f = rawget(_G, "GIFBisStatScanTextLeft" .. i)
        out[#out + 1] = f and f:GetText()
    end
    tip:Hide()
    return out
end
local function eqLine(s)
    -- ⛔ 中文关键词对原文找、数字用 [0-9]（string.lower / %u / %d 在有的运行库里会认高位字节，中文被改坏或把半个汉字当数字），英文关键词对小写找
    local lo = s:gsub("[A-Z]", string.lower)
    for _, x in ipairs(SKIP) do if s:find(x, 1, true) or lo:find(x, 1, true) then return nil end end
    for _, r in ipairs(EQ) do
        for g = 2, 3 do
            local all, t = true, g == 2 and s or lo
            for _, w in ipairs(r[g]) do if not t:find(w, 1, true) then all = false; break end end
            if all then
                local v = tonumber((lo:gsub("每5秒", ""):gsub("5秒", ""):gsub("per 5 sec", "")):match("([0-9]+%.?[0-9]*)"))
                return v and r[1], v
            end
        end
    end
end
ns._BisStatEqLine = eqLine   -- 测试用
local function cached(id)
    local CI = C_Item
    if CI and CI.IsItemDataCachedByID then local ok, r = pcall(CI.IsItemDataCachedByID, id); if ok then return r and true or false end end
    local f = (CI and CI.GetItemInfo) or GetItemInfo
    if not f then return true end
    return f(id) ~= nil
end
local function stats(link, id)
    local s = C[link]
    if s then return s end
    if MISS[id] then return nil, "miss" end
    if not cached(id) then
        if not WAIT[id] then
            WAIT[id] = true
            if C_Item and C_Item.RequestLoadItemDataByID then pcall(C_Item.RequestLoadItemDataByID, id) end
            if ev then ev:RegisterEvent("GET_ITEM_INFO_RECEIVED") end
        end
        return nil, "wait"
    end
    WAIT[id] = nil
    s = {}
    local f = (C_Item and C_Item.GetItemStats) or GetItemStats
    local ok, st = false, nil
    if f then ok, st = pcall(f, link) end
    if ok and type(st) == "table" then
        for k, v in pairs(st) do
            local c = type(k) == "string" and canon(k)
            if c and tonumber(v) then s[c] = (s[c] or 0) + tonumber(v) end
        end
    end
    local api = {}
    for k in pairs(s) do api[k] = true end
    local pre = (rawget(_G, "ITEM_SPELL_TRIGGER_ONEQUIP") or ""):gsub("%s+$", "")
    for _, l in ipairs(tipLines(link)) do
        if type(l) == "string" and ((pre ~= "" and l:find(pre, 1, true) == 1) or l:find("^装备：") or l:find("^Equip:")) then
            local k, v = eqLine(l)
            if k and not api[k] then s[k] = (s[k] or 0) + v end
        end
    end
    C[link] = s
    return s
end
ns._BisStatItem = stats   -- 测试用
ns._BisStatReset = function() C, WAIT, MISS = {}, {}, {} end   -- 测试用

-- 一套（每格一件链接）合计 → sum, 读取中件数, 读不到件数, 件数
local function total(list)
    local sum, w, m, n = {}, 0, 0, 0
    for _, x in ipairs(list) do
        n = n + 1
        local s, why = stats(x.link, x.id)
        if s then for k, v in pairs(s) do sum[k] = (sum[k] or 0) + v end
        elseif why == "wait" then w = w + 1 else m = m + 1 end
    end
    return sum, w, m, n
end
-- 页面上的格子 → 当前 / 推荐两套
local function sets(cells)
    local cur, rec = {}, {}
    for _, c in ipairs(cells or {}) do
        local w = c.w and c.w.id and { id = c.w.id, link = c.w.link or ("item:" .. c.w.id) }
        if w then cur[#cur + 1] = w end
        if c.it and c.it.id then rec[#rec + 1] = { id = c.it.id, link = "item:" .. c.it.id }
        elseif w and not c.offTwo then rec[#rec + 1] = w end   -- 没推荐 = 这格不换；主手推双手 = 副手空
    end
    return cur, rec
end
ns._BisStatSets = sets

-- 排好的行：{ 键, 当前, 推荐, 重点? }
local function rowsOf(full, a, b)
    local pri, seen, out, more = role(full), {}, {}, {}
    for i, k in ipairs(pri) do
        seen[k] = true
        local x, y = a[k] or 0, b[k] or 0
        if i <= 3 or x ~= 0 or y ~= 0 then out[#out + 1] = { k, x, y, true } end
    end
    for _, t in ipairs({ a, b }) do
        for k in pairs(t) do
            if not seen[k] then seen[k] = true; more[#more + 1] = { k, a[k] or 0, b[k] or 0 } end
        end
    end
    table.sort(more, function(p, q) return tostring(p[1]) < tostring(q[1]) end)
    return out, more
end
ns._BisStatRows = rowsOf

local function label(k)
    local l = LBL[k]
    if l then return ns.L(l[1], l[2]) .. (PCT[k] and " %" or "") end
    local r = k:match("^res(%d)$")
    local g = rawget(_G, r and ("RESISTANCE" .. r .. "_NAME") or k)
    return type(g) == "string" and g ~= "" and g or k
end
local function num(v)
    if v % 1 == 0 then return tostring(math.floor(v)) end
    return string.format("%.1f", v)
end
local function diff(d)
    if d > 0 then return "|cff33ff33+" .. num(d) .. "|r" end
    if d < 0 then return "|cffff4040-" .. num(-d) .. "|r" end
    return "|cff777777-|r"
end
ns._BisStatDiff = diff

-- ---------- 面板 ----------
local P, B, last
local function fs(parent, tmpl, size, j)
    local s = parent:CreateFontString(nil, "OVERLAY", tmpl)
    s:SetWordWrap(false)
    if size and s.SetFont then pcall(s.SetFont, s, FONT, size, "") end
    if j then s:SetJustifyH(j) end
    return s
end
local function tipHide() GameTooltip:Hide() end
local function row(i)
    if not rawget(P, "rows") then P.rows = {} end   -- rawget：框体上没有的键别走元表
    local r = P.rows[i]
    if r then return r end
    r = { fs(P, "GameFontHighlightSmall", 11, "LEFT"), fs(P, "GameFontHighlightSmall", 11, "RIGHT"), fs(P, "GameFontHighlightSmall", 11, "RIGHT"), fs(P, "GameFontHighlightSmall", 11, "RIGHT") }
    P.rows[i] = r
    return r
end
local function place(r, y)
    for j, x in ipairs({ { 8, 96 }, { 104, 42 }, { 148, 42 }, { 192, 46 } }) do
        r[j]:ClearAllPoints(); r[j]:SetPoint("TOPLEFT", P, "TOPLEFT", x[1], y); r[j]:SetWidth(x[2])
    end
end
local function build(F)
    if P then return P end
    P = CreateFrame("Frame", nil, F, BackdropTemplateMixin and "BackdropTemplate" or nil)
    P:SetWidth(PW)
    if P.SetClampedToScreen then P:SetClampedToScreen(true) end
    if P.EnableMouse then P:EnableMouse(true) end
    if P.SetBackdrop then
        P:SetBackdrop({ bgFile = "Interface\\Tooltips\\UI-Tooltip-Background", edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border", edgeSize = 14,
            insets = { left = 3, right = 3, top = 3, bottom = 3 } })
        P:SetBackdropColor(0.04, 0.05, 0.07, 0.96); P:SetBackdropBorderColor(0.85, 0.68, 0.25, 1)
    end
    P.title = fs(P, "GameFontNormal", 13, "LEFT"); P.title:SetPoint("TOPLEFT", 8, -8); P.title:SetWidth(PW - 30)
    P.sub = fs(P, "GameFontDisableSmall", 10, "LEFT"); P.sub:SetPoint("TOPLEFT", 8, -24); P.sub:SetWidth(PW - 16)
    P.x = CreateFrame("Button", nil, P, "UIPanelCloseButton"); P.x:SetSize(22, 22); P.x:SetPoint("TOPRIGHT", 0, 0)
    P.x:SetScript("OnClick", function() ui().bisStatFold = true; ns.BisStatRefresh() end)
    P.hit = CreateFrame("Frame", nil, P); P.hit:SetPoint("TOPLEFT", 4, -4); P.hit:SetPoint("RIGHT", -24, 0); P.hit:SetHeight(32); P.hit:EnableMouse(true)
    P.hit:SetScript("OnLeave", tipHide)
    P.hit:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:AddLine(ns.L("属性对比怎么算", "How this is counted"), 1, 0.82, 0)
        for _, t in ipairs({
            ns.L("当前 = 你身上每格装备的属性合计；推荐 = 把下拉里选的那套（团本毕业 / 开荒前）整套换上后的合计：没有推荐的格子保持身上那件，主手推双手武器时副手算空",
                "Current = what you wear; Pick = wearing the whole selected set (raid BiS / pre-raid). Slots without a pick keep yours; a two-hand pick leaves the off hand empty"),
            ns.L("数值全部取游戏自己的物品数据（GetItemStats；经典版「装备：」行上的防御 / 命中 / 暴击 / 法伤等从同一件的物品提示里读），不估权重",
                "Numbers come straight from the game's item data (GetItemStats; Equip: lines such as defense / hit / crit / spell power read from the item tooltip). No weights"),
            ns.L("不含附魔、套装加成、触发特效（两边同口径）", "Excludes enchants, set bonuses and procs (same for both sides)"),
        }) do GameTooltip:AddLine(t, 1, 1, 1, true) end
        GameTooltip:Show()
    end)
    P.head = row(0); place(P.head, -TOPH + 8)
    P.more = CreateFrame("Button", nil, P); P.more:SetHeight(RH)
    P.more:SetScript("OnClick", function() local u = ui(); u.bisStatMore = (not u.bisStatMore) or nil; ns.BisStatRefresh() end)
    P.moreT = fs(P.more, "GameFontNormalSmall", 11, "LEFT"); P.moreT:SetPoint("LEFT", 0, 0)
    P.sep = P:CreateTexture(nil, "ARTWORK"); P.sep:SetHeight(1); P.sep:SetColorTexture(1, 0.82, 0, 0.3)
    P.note = P:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall"); P.note:SetWidth(PW - 16); P.note:SetJustifyH("LEFT")
    if P.note.SetWordWrap then P.note:SetWordWrap(true) end
    if P.note.SetFont then pcall(P.note.SetFont, P.note, FONT, 10, "") end
    -- 主窗口右边外侧（⛔ 不盖 BiS 页格子）；上沿对齐 BiS 框；放不下由 SetClampedToScreen 推回屏幕里
    local M = rawget(_G, "GearInsightForeverMain")
    P:SetPoint("TOP", F, "TOP", 0, 0)
    P:SetPoint("LEFT", M or F, "RIGHT", M and 2 or 6, 0)
    return P
end
-- 页底左下角「属性对比」按钮（⛔ 不用 ns.Button：扁平皮肤一个十几 KB）；数据来源行右移让位
local function button(F)
    if B then return B end
    B = CreateFrame("Button", nil, F)
    B:SetSize(76, 14); B:SetPoint("BOTTOMLEFT", F, "BOTTOMLEFT", 4, 2)
    local bg = B:CreateTexture(nil, "BACKGROUND"); bg:SetAllPoints(); bg:SetColorTexture(0.25, 0.2, 0.05, 0.85)
    if B.SetNormalFontObject then B:SetNormalFontObject("GameFontNormalSmall") end
    if B.SetHighlightFontObject then B:SetHighlightFontObject("GameFontHighlightSmall") end
    B:SetScript("OnClick", function() local u = ui(); u.bisStatFold = (not u.bisStatFold) or nil; ns.BisStatRefresh() end)
    B:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:AddLine(ns.L("属性对比：当前 / 推荐 / 差值", "Stats: current / pick / difference"), 1, 0.82, 0)
        GameTooltip:AddLine(ns.L("点击展开 / 收起（面板在窗口右边）；设置 → 推荐装备里可整个关掉", "Click to show / hide (panel on the right). Turn off in Settings"), 1, 1, 1, true)
        GameTooltip:Show()
    end)
    B:SetScript("OnLeave", tipHide)
    if F.src then F.src:ClearAllPoints(); F.src:SetPoint("BOTTOMLEFT", F, "BOTTOMLEFT", 86, 2); F.src:SetPoint("RIGHT", F, "RIGHT", -24, 0) end
    return B
end

local function wake()   -- 物品信息到了：0.2 秒内合并成一次，只重算这块面板
    if soon then return end
    soon = true
    C_Timer.After(0.2, function() soon = false; ns.BisStatRefresh() end)
end
local function timeout()   -- 5 秒还没到的：这一轮登记的写成「读不到」（⛔ 不长期挂读取中）
    local ids = {}
    for id in pairs(WAIT) do ids[#ids + 1] = id end
    if #ids == 0 then return end
    C_Timer.After(5, function()
        local hit = false
        for _, id in ipairs(ids) do if WAIT[id] then WAIT[id] = nil; MISS[id] = true; hit = true end end
        if hit then ns.BisStatRefresh() end
    end)
end

function ns.BisStatRender(F, cells, full, vw)
    last = { F, cells, full, vw }
    if not F then return end
    if not on() then if B then B:Hide() end; if P then P:Hide() end; return end
    button(F):Show()
    local open = not (ns.db.ui and ns.db.ui.bisStatFold)
    B:SetText(ns.L("属性对比 ", "Stats ") .. (open and "<" or ">"))
    if not open then if P then P:Hide() end; return end
    if not ev and CreateFrame then
        ev = CreateFrame("Frame")
        ev:SetScript("OnEvent", function(self, _, id, ok)
            id = tonumber(id)
            if not (id and WAIT[id]) then return end
            WAIT[id] = nil
            if ok == false then MISS[id] = true end
            if not next(WAIT) then self:UnregisterEvent("GET_ITEM_INFO_RECEIVED") end
            wake()
        end)
    end
    build(F):Show()
    local phase = ns.BisPhase and ns.BisPhase() == "P" and ns.L("开荒前", "pre-raid") or ns.L("团本毕业", "raid BiS")
    P.title:SetText("|cff33ff99GI|r " .. ns.L("属性对比", "Stat comparison"))
    local h = P.head
    h[1]:SetText(ns.L("属性", "Stat")); h[2]:SetText(ns.L("当前", "Now")); h[3]:SetText(ns.L("推荐", "Pick")); h[4]:SetText(ns.L("差值", "Diff"))
    for j = 1, 4 do h[j]:SetTextColor(1, 0.82, 0) end
    for _, r in ipairs(P.rows) do for j = 1, 4 do r[j]:SetText(""); r[j]:Hide() end end
    P.more:Hide(); P.sep:Hide()
    if vw then
        P.sub:SetText(ns.L("查看别人 / 其他职业的配装时不对比", "Not compared while viewing another set"))
        P.note:ClearAllPoints(); P.note:SetPoint("TOPLEFT", 8, -TOPH - 8); P.note:SetText("")
        P:SetHeight(TOPH + 16)
        return
    end
    P.sub:SetText(ns.L("当前 → 推荐（", "Now -> pick (") .. phase .. ns.L("）", ")"))
    local cs, rs = sets(cells)
    local a, w1, m1, n1 = total(cs)
    local b, w2, m2, n2 = total(rs)
    local main, more = rowsOf(full, a, b)
    local y, i = -TOPH - 6, 0
    local function put(t)
        i = i + 1
        local r = row(i)
        place(r, y)
        r[1]:SetText(label(t[1])); r[2]:SetText(num(t[2])); r[3]:SetText(num(t[3])); r[4]:SetText(diff(t[3] - t[2]))
        r[1]:SetTextColor(t[4] and 1 or 0.75, t[4] and 1 or 0.75, t[4] and 1 or 0.75); r[2]:SetTextColor(0.85, 0.85, 0.85); r[3]:SetTextColor(1, 1, 1); r[4]:SetTextColor(1, 1, 1)
        for j = 1, 4 do r[j]:Show() end
        y = y - RH
    end
    for _, t in ipairs(main) do put(t) end
    if #more > 0 then
        y = y - 3
        P.sep:ClearAllPoints(); P.sep:SetPoint("TOPLEFT", P, "TOPLEFT", 8, y + 1); P.sep:SetWidth(PW - 16); P.sep:Show()
        local u = ns.db.ui or {}
        P.more:ClearAllPoints(); P.more:SetPoint("TOPLEFT", P, "TOPLEFT", 8, y - 1); P.more:SetWidth(PW - 16); P.more:Show()
        P.moreT:SetText(string.format(ns.L("其他属性（%d 项）", "Other stats (%d)"), #more) .. (u.bisStatMore and " ▲" or " ▼"))
        y = y - RH - 2
        if u.bisStatMore then for _, t in ipairs(more) do put(t) end end
    end
    -- 底注：口径 + 读取状态（读取中的会自己刷新；5 秒没到的写「读不到」）
    local st = {}
    if w1 + w2 > 0 then st[#st + 1] = string.format(ns.L("|cffffd100%d 件物品信息读取中，到了自动刷新|r", "|cffffd100%d items loading, refreshes when ready|r"), w1 + w2) end
    if m1 + m2 > 0 then st[#st + 1] = string.format(ns.L("|cffff8040%d 件读不到属性，未计入|r", "|cffff8040%d items unreadable, not counted|r"), m1 + m2) end
    st[#st + 1] = string.format(ns.L("身上 %d 件 · 推荐 %d 件；不含附魔 / 套装加成 / 触发特效（悬停标题看口径）", "%d worn - %d in set; excludes enchants / set bonuses / procs (hover title)"), n1, n2)
    P.note:ClearAllPoints(); P.note:SetPoint("TOPLEFT", P, "TOPLEFT", 8, y - 4)
    P.note:SetText(table.concat(st, "\n"))
    P:SetHeight(-y + 8 + #st * 12 + 20)
    if w1 + w2 > 0 then timeout() end
end
function ns.BisStatRefresh()
    if last and last[1] and last[1].IsShown and last[1]:IsShown() then ns.BisStatRender(last[1], last[2], last[3], last[4]) end
end
function ns.BisStatHide() if P then P:Hide() end end
ns._BisStatFrame = function() return P, B end   -- 测试用
