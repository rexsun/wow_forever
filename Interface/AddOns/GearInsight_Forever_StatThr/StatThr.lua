-- 「装备」大类 →「属性阈值」页（11-28 用户「设计并加入正式服那样的属性阈值设定，单独的TAB，统计高手的平均阈值」「就用前十名的吧」「各个专精」
--   「然后把前5名的各个专精的玩家，整套搬入进来」）。HOLD：没在游戏里实测前不进包（整个子插件 + 内核占位 StatThrStub.lua）
-- 两个视图（页内分段按钮切换）：
--   ① 属性阈值（照正式服 / 时光服「属性达成度」那一栏）：每项一行 = 名字 · 进度条 · 「我 X / 高手 Y  差 / 超 / 达标」；
--      高手 = 这个专精在 UBRS 通关日志里秒伤（治疗按秒疗）前 10 名，Y = 他们身上装备自带属性的平均；悬停写这项为什么重要 + 前 10 名最低~最高
--      12-14 用户「T1套装和高手配装都更新成最新的」：数据 kind = "raid" 时高手 = 新团本（海加尔峰 + 深穴；12-15 加奥妮克希亚）WCL 排行按全明星积分
--      （每首领本专精第 1 = 100 分，跨首领累加）前 10 名；配装串第 2 段 = 积分（s.m = "pts"）
--   ② 高手配装：前 5 名的整套（第 N 名 + 角色名-服务器；11-28 用户「显示真名吧」），每格 图标 · 名字 · 装等 · 附魔有没有 · 和我身上同款 / 不同；
--      悬停 = 带附魔的原生物品提示，Shift 点 = 发聊天，Ctrl 点 = 试穿（ns.ItemModClick）
-- 「我现在」口径 = 身上每件装备鼠标提示里的属性行（不含附魔 / 宝石 / 套装 / 天赋 / BUFF），和高手那边同一口径（数据见 scripts/gi_forever_stat_thresholds.py）
-- ⛔ 一页里框体复用（切专精 / 切名次只改字）；不往 ns 加键（只有 ns.StatThr 一个）
local _, ns = ...; ns = _G.GearInsightForever or ns
local L = function(a, b) return ns.L(a, b) end
local D = ns.StatThrData
local ST = {}
ns.StatThr = ST

-- 统一键 → 中文 / 英文 / 百分比？ / 为什么重要
local STAT = {
    hitP = { "命中", "Hit", true, "打不中 = 这一下全没了：近战 / 远程对 60 级怪的未命中，先堆到高手的数再堆别的", "Misses lose the whole hit: match the top players first" },
    critP = { "暴击", "Crit", true, "暴击打出双倍伤害，猎人 / 盗贼 / 战士还会触发天赋效果", "Crits double damage and fuel many talents" },
    shitP = { "法术命中", "Spell hit", true, "法术被抵抗 = 白读条还丢了法力；60 级副本里先补到高手的数", "Resisted spells waste the cast and mana" },
    scritP = { "法术暴击", "Spell crit", true, "法术暴击伤害 / 治疗翻 1.5 倍，火法、奶骑等天赋吃这个", "Spell crits hit 1.5x and fuel talents" },
    ap = { "攻击强度", "Attack power", false, "直接加近战 / 远程伤害", "Raises melee and ranged damage" },
    rap = { "远程攻击强度", "Ranged AP", false, "只加远程伤害（猎人）", "Ranged damage only (hunters)" },
    sp = { "法术强度", "Spell power", false, "伤害和治疗都加", "Raises both spell damage and healing" },
    spdmg = { "法术伤害", "Spell damage", false, "只加法术伤害", "Spell damage only" },
    heal = { "治疗效果", "Healing", false, "只加治疗量", "Healing only" },
    mp5 = { "每 5 秒回蓝", "Mana per 5", false, "战斗中也回蓝，治疗和长线输出不断蓝", "Mana regen during combat" },
    def = { "防御", "Defense", false, "坦克要够防御才不被暴击（碾压）", "Tanks need it to avoid crits" },
    agi = { "敏捷", "Agility", false, "加攻强 / 暴击 / 躲闪（猎人、盗贼、野德主属性）", "AP, crit and dodge for agility classes" },
    str = { "力量", "Strength", false, "加近战攻强（战士、圣骑士主属性）", "Melee AP for strength classes" },
    int = { "智力", "Intellect", false, "法力上限和法术暴击", "Mana pool and spell crit" },
    spi = { "精神", "Spirit", false, "不施法时回蓝", "Out-of-casting mana regen" },
    sta = { "耐力", "Stamina", false, "血量，坦克和副本里活下来", "Health" },
    armor = { "护甲", "Armor", false, "减少受到的物理伤害", "Reduces physical damage taken" },
}
ST.STAT = STAT

-- ---------- 数据 ----------
local function specs(cls) return D and D.specs and D.specs[cls] or {} end
local function parseStats(s)
    local out = {}
    for k, a, lo, hi in tostring(s or ""):gmatch("(%w+):([%d%.]+):([%d%.]+):([%d%.]+)") do
        out[#out + 1] = { k = k, avg = tonumber(a), lo = tonumber(lo), hi = tonumber(hi) }
    end
    return out
end
local function parseSet(s)
    local il, m, rg, tal, nm, sv, gear = tostring(s or ""):match("^([^|]*)|([^|]*)|([^|]*)|([^|]*)|([^|]*)|([^|]*)|(.*)$")
    local g = {}
    for sl, id, l, en in (gear or ""):gmatch("(%d+):(%d+):(%d+):(%d+)") do
        g[tonumber(sl)] = { id = tonumber(id), il = tonumber(l), en = tonumber(en) }
    end
    return { il = tonumber(il), m = tonumber(m), rg = rg, tal = tal, name = nm, server = sv, gear = g }
end
ST.ParseStats, ST.ParseSet = parseStats, parseSet

-- ---------- 「我现在」：身上装备鼠标提示里的属性行 ----------
-- 每条：{ 匹配串, 键, 除数 }；先长后短（「法术击中」先于「击中」，「远程攻击强度」先于「攻击强度」）
local PAT = {
    -- 11-28 法术命中 / 暴击的几种写法：「使你的法术击中目标的几率提高1%」「用法术击中」「法术命中」「法术造成致命一击」「法术爆击」→ 先认「法术…%」
    { "法术.-击中.-(%d+)%%", "shitP" }, { "法术命中.-(%d+)%%", "shitP" }, { "法术.-致命一击.-(%d+)%%", "scritP" }, { "法术.-爆击.-(%d+)%%", "scritP" },
    { "击中目标的几率提高(%d+)", "hitP" }, { "造成爆击的几率提高(%d+)", "critP" }, { "致命一击的几率提高(%d+)", "critP" }, { "爆击几率提高(%d+)", "critP" },
    { "法术命中等级提高(%d+)", "shitP", 8 }, { "法术爆击等级提高(%d+)", "scritP", 14 }, { "命中等级提高(%d+)", "hitP", 10 }, { "爆击等级提高(%d+)", "critP", 14 },
    { "远程攻击强度提高(%d+)", "rap" }, { "攻击强度提高(%d+)", "ap" }, { "%+(%d+) ?攻击强度", "ap" },
    { "法术强度提高(%d+)", "sp" }, { "%+(%d+) ?法术强度", "sp" }, { "伤害和治疗效果，最多(%d+)", "sp" }, { "伤害和治疗效果最多(%d+)", "sp" }, { "治疗效果，最多(%d+)", "heal" }, { "治疗效果最多(%d+)", "heal" }, { "治疗效果提高最多(%d+)", "heal" },
    -- 11-28 单系法伤：「提高暗影法术和效果所造成的伤害，最多N点」→ sd_<系>，按专精用得上的系并进法术伤害（ST.Mine）
    { "暗影法术.-最多(%d+)", "sd_shadow" }, { "火焰法术.-最多(%d+)", "sd_fire" }, { "冰霜法术.-最多(%d+)", "sd_frost" },
    { "自然法术.-最多(%d+)", "sd_nature" }, { "奥术法术.-最多(%d+)", "sd_arcane" }, { "神圣法术.-最多(%d+)", "sd_holy" },
    { "法术伤害提高最多(%d+)", "spdmg" }, { "伤害，最多(%d+)", "spdmg" },
    { "每5秒恢复(%d+)点法力值", "mp5" }, { "每 5 秒恢复(%d+)点法力值", "mp5" }, { "防御技能提高(%d+)", "def" }, { "%+(%d+) ?防御", "def" },
    { "^%+(%d+) ?敏捷", "agi" }, { "^%+(%d+) ?力量", "str" }, { "^%+(%d+) ?智力", "int" }, { "^%+(%d+) ?精神", "spi" }, { "^%+(%d+) ?耐力", "sta" },
    { "^(%d+) ?点护甲", "armor" },
    { "critical strike with spells by (%d+)%%", "scritP" }, { "spell critical strike.-by (%d+)%%", "scritP" }, { "hit with spells by (%d+)%%", "shitP" }, { "spell hit.-by (%d+)%%", "shitP" },
    { "[Ss]pell [Pp]ower by (%d+)", "sp" }, { "%+(%d+) Spell Power", "sp" },
    { "chance to hit by (%d+)%%", "hitP" }, { "critical strike by (%d+)%%", "critP" },
    { "ranged attack power by (%d+)", "rap" }, { "[Aa]ttack [Pp]ower by (%d+)", "ap" }, { "%+(%d+) Attack Power", "ap" },
    { "damage and healing done by magical spells and effects by up to (%d+)", "sp" }, { "healing done by spells and effects by up to (%d+)", "heal" },
    { "[Ss]hadow spells and effects by up to (%d+)", "sd_shadow" }, { "[Ff]ire spells and effects by up to (%d+)", "sd_fire" },
    { "[Ff]rost spells and effects by up to (%d+)", "sd_frost" }, { "[Nn]ature spells and effects by up to (%d+)", "sd_nature" },
    { "[Aa]rcane spells and effects by up to (%d+)", "sd_arcane" }, { "[Hh]oly spells and effects by up to (%d+)", "sd_holy" },
    { "damage done by magical spells and effects by up to (%d+)", "spdmg" },
    { "Restores (%d+) mana per 5 sec", "mp5" }, { "Defense %+(%d+)", "def" }, { "Defense by (%d+)", "def" },
    { "^%+(%d+) Agility", "agi" }, { "^%+(%d+) Strength", "str" }, { "^%+(%d+) Intellect", "int" }, { "^%+(%d+) Spirit", "spi" }, { "^%+(%d+) Stamina", "sta" },
    { "^(%d+) Armor", "armor" },
}
ST.PAT = PAT
local function secret(v) return ns.Secret and ns.Secret(v) end
-- 一行文字 → 加进 tot（返回加没加）；套装 / 使用 / 附魔说明行不算
function ST.ParseLine(t, tot)
    if type(t) ~= "string" or t == "" or secret(t) then return false end
    if t:find("^%(") or t:find("套装") or t:find("^使用") or t:find("^Use:") or t:find("^Set:") or t:find("^击中时") or t:find("^Chance on hit") then return false end
    for _, p in ipairs(PAT) do
        local v = t:match(p[1])
        if v then
            tot[p[2]] = (tot[p[2]] or 0) + tonumber(v) / (p[3] or 1)
            return true
        end
    end
    return false
end
local scan
local function lines(slot)
    local out = {}
    if C_TooltipInfo and C_TooltipInfo.GetInventoryItem then
        local ok, d = pcall(C_TooltipInfo.GetInventoryItem, "player", slot)
        if ok and type(d) == "table" and type(d.lines) == "table" then
            for _, ln in ipairs(d.lines) do out[#out + 1] = ln.leftText end
            return out
        end
    end
    if not scan then
        scan = CreateFrame("GameTooltip", "GIFStatThrScan", nil, "GameTooltipTemplate")
        scan:SetOwner(UIParent, "ANCHOR_NONE")
    end
    scan:ClearLines()
    if not pcall(scan.SetInventoryItem, scan, "player", slot) then return out end
    for i = 2, (scan:NumLines() or 0) do
        local f = _G["GIFStatThrScanTextLeft" .. i]
        out[#out + 1] = f and f:GetText()
    end
    return out
end
-- caster = 法系 / 治疗专精（数据 c = true）：通用的命中 / 暴击（「命中等级」、无「法术」字样的旧写法）也算法术命中 / 法术暴击，和高手那边同一口径
function ST.Mine(caster, schools)
    local tot = {}
    for slot = 1, 18 do
        if slot ~= 4 then
            local id = GetInventoryItemID and GetInventoryItemID("player", slot)
            if id and not secret(id) then
                for i, t in ipairs(lines(slot)) do if i > 1 or not C_TooltipInfo then ST.ParseLine(t, tot) end end
            end
        end
    end
    local sd = 0   -- 单系法伤：本专精用得上的系（数据 sc = "shadow,fire"）里最大的一项并进法术伤害（每件装备一般只有一系，按总和取最大）
    for x in tostring(schools or ""):gmatch("%a+") do sd = math.max(sd, tot["sd_" .. x] or 0) end
    if sd > 0 then tot.spdmg = (tot.spdmg or 0) + sd end
    if caster then
        tot.shitP = (tot.shitP or 0) + (tot.hitP or 0); tot.scritP = (tot.scritP or 0) + (tot.critP or 0)
        tot.hitP, tot.critP = nil, nil
    end
    return tot
end

-- ---------- 专精 ----------
local function myCls() return ns.MyClass and ns.MyClass() or nil end
local function pickIdx(cls)
    local u = ns.db and ns.db.ui and ns.db.ui.statSpec
    local i = u and tonumber(u[cls])
    if i and specs(cls)[i] then return i end
    if cls == myCls() and ns.MyMainTree then
        local ok, t = pcall(ns.MyMainTree)
        if ok and tonumber(t) and specs(cls)[tonumber(t)] then return tonumber(t) end
    end
    return 1
end
ST.PickIdx = pickIdx

-- ---------- 界面 ----------
local P, rows, cells, segs, rk = nil, {}, {}, {}, {}
ST._rows, ST._cells = rows, cells   -- 测试用
ST.view, ST.rank = "thr", 1
local GOLD = "|cffffd200"
local SLOTS = {   -- WCL 槽位（= 背包槽位 - 1），左列 / 右列 / 下排
    { 0, "头部", "Head" }, { 1, "颈部", "Neck" }, { 2, "肩部", "Shoulder" }, { 14, "背部", "Back" }, { 4, "胸部", "Chest" }, { 8, "手腕", "Wrist" },
    { 9, "手", "Hands" }, { 5, "腰部", "Waist" }, { 6, "腿部", "Legs" }, { 7, "脚", "Feet" }, { 10, "手指", "Finger" }, { 11, "手指", "Finger" },
    { 12, "饰品", "Trinket" }, { 13, "饰品", "Trinket" }, { 15, "主手", "Main hand" }, { 16, "副手", "Off hand" }, { 17, "远程", "Ranged" },
}
ST.SLOTS = SLOTS
-- 小按钮：⛔ 不用 ns.SegButton / ns.Button（套了皮肤，离线一个约 9 KB × 11 个）；一块底色 + 字，选中换金色
local function btn(parent, text, w, onClick)
    local b = CreateFrame("Button", nil, parent)
    b:SetSize(w, 20)
    b.bg = b:CreateTexture(nil, "BACKGROUND"); b.bg:SetAllPoints(); b.bg:SetColorTexture(0.12, 0.12, 0.16, 0.9)
    if b.SetNormalFontObject then b:SetNormalFontObject("GameFontHighlightSmall") end
    if b.SetHighlightTexture then b:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square", "ADD") end
    b:SetText(text)
    b:SetScript("OnClick", onClick)
    return b
end
local function sel(b, on) b.bg:SetColorTexture(on and 0.45 or 0.12, on and 0.35 or 0.12, on and 0.05 or 0.16, 0.9) end
local function fmt(v, pct) return pct and string.format("%.1f%%", v) or tostring(math.floor(v + 0.5)) end
local function tipHide() GameTooltip:Hide() end

local BAR_W = 280
local function statRow(i)
    if rows[i] then return rows[i] end
    local r = CreateFrame("Button", nil, P.thr)
    r:SetSize(640, 26); r:SetPoint("TOPLEFT", 0, -(i - 1) * 30)
    r.lbl = r:CreateFontString(nil, "OVERLAY", "GameFontNormal"); r.lbl:SetPoint("LEFT", 4, 0); r.lbl:SetWidth(110); r.lbl:SetJustifyH("LEFT")
    -- 进度条用三块贴图（底 / 填充 / 高手那条线），不建 StatusBar 框体；满格 = 高手的 1.25 倍
    local bg = r:CreateTexture(nil, "BACKGROUND"); bg:SetPoint("LEFT", 118, 0); bg:SetSize(BAR_W, 14); bg:SetColorTexture(0.1, 0.1, 0.12, 0.9)
    r.fill = r:CreateTexture(nil, "ARTWORK"); r.fill:SetPoint("LEFT", bg, "LEFT", 0, 0); r.fill:SetHeight(14)
    r.goal = r:CreateTexture(nil, "OVERLAY"); r.goal:SetSize(2, 18); r.goal:SetColorTexture(0.4, 0.75, 1, 1); r.goal:SetPoint("CENTER", bg, "LEFT", BAR_W / 1.25, 0)
    r.val = r:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall"); r.val:SetPoint("LEFT", bg, "RIGHT", 10, 0); r.val:SetWidth(220); r.val:SetJustifyH("LEFT")
    r:SetScript("OnEnter", ST._RowEnter)
    r:SetScript("OnLeave", tipHide)
    rows[i] = r
    return r
end
function ST._RowEnter(s)
        local x = s._x
        if not x then return end
        local m = STAT[x.k]
        GameTooltip:SetOwner(s, "ANCHOR_RIGHT")
        GameTooltip:SetText(L(m[1], m[2]), 1, 0.82, 0)
        GameTooltip:AddLine(L(m[4], m[5]), 1, 1, 1, true)
        GameTooltip:AddLine(string.format(L("高手前 %d 名平均 %s（最低 %s，最高 %s）", "Top %d average %s (min %s, max %s)"), s._top or 10, fmt(x.avg, m[3]), fmt(x.lo, m[3]), fmt(x.hi, m[3])), 0.4, 0.8, 1, true)
        GameTooltip:AddLine(string.format(L("我现在 %s（身上装备自带的，不含附魔 / 宝石 / 天赋 / BUFF）", "You: %s (gear only, no enchants / gems / talents / buffs)"), fmt(s._cur or 0, m[3])), 0.9, 0.9, 0.9, true)
        GameTooltip:Show()
end

local function slotCell(i)
    if cells[i] then return cells[i] end
    local col = i <= 6 and 0 or (i <= 14 and 1) or 2   -- 左列 6 格（每格 36 高）/ 右列 8 格（30 高）/ 下排三把武器
    local x, y = 0, -(i - 1) * 36
    if col == 1 then x, y = 330, -(i - 7) * 30 elseif col == 2 then x, y = (i - 15) * 220, -250 end
    local c = CreateFrame("Button", nil, P.set)
    c:SetSize(col == 2 and 215 or 320, 28); c:SetPoint("TOPLEFT", x, y)
    c.ic = c:CreateTexture(nil, "ARTWORK"); c.ic:SetSize(26, 26); c.ic:SetPoint("LEFT", 0, 0); c.ic:SetTexCoord(0.07, 0.93, 0.07, 0.93)
    c.t = c:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall"); c.t:SetPoint("LEFT", c.ic, "RIGHT", 5, 0); c.t:SetPoint("RIGHT", c, "RIGHT", 0, 0); c.t:SetJustifyH("LEFT")   -- 两行：名字 / 部位 · 装等 · 附魔 · 同款
    c:SetScript("OnEnter", ST._CellEnter)
    c:SetScript("OnLeave", tipHide)
    c:SetScript("OnClick", ST._CellClick)
    cells[i] = c
    return c
end
function ST._CellEnter(s)
        if not s._g then return end
        GameTooltip:SetOwner(s, "ANCHOR_RIGHT")
        -- 1.6.2 发版前 auc_tent 闸：SetHyperlink 喂服务器上没有的物品会让拍卖价格插件卡死（gi_forever_auc_tent_1124_test）→
        --   物品已缓存（服务器上确有）才用带附魔的链接，否则 SetItemByID
        local g = s._g
        if GameTooltip.SetItemByID and not (ns.ItemInfo and ns.ItemInfo(g.id)) then GameTooltip:SetItemByID(g.id) else pcall(GameTooltip.SetHyperlink, GameTooltip, "item:" .. g.id .. ":" .. (g.en or 0)) end
        GameTooltip:AddLine(" ")
        GameTooltip:AddLine(L("Shift + 点击：发到聊天框 · Ctrl + 点击：试穿", "Shift-click: link · Ctrl-click: try on"), 0.55, 0.55, 0.55)
        GameTooltip:Show()
end
function ST._CellClick(s) if s._g and ns.ItemModClick then ns.ItemModClick(s._g.id) end end

-- 11-29 用户截图高手配装整列「item:252605」：《无限》客户端没有全局 GetItemInfo（同 1.5.2 GetItemCount）→ 走 ns.ItemInfo（C_Item.GetItemInfo 优先）
local function itemInfo(id)
    local ok, name, _, q, _, _, _, _, _, _, tex = pcall(ns.ItemInfo or GetItemInfo or function() end, id)
    if not (ok and name) then
        if C_Item and C_Item.RequestLoadItemDataByID then pcall(C_Item.RequestLoadItemDataByID, id) end
        local okI, t = pcall((C_Item and C_Item.GetItemIconByID) or GetItemIcon or function() end, id)
        return nil, nil, okI and t or nil
    end
    return name, q, tex
end

function ST.Refresh()
    if not (P and P:IsVisible() and D) then return end
    local cls = myCls()
    local list = specs(cls)
    local si = pickIdx(cls)
    local s = list[si]
    for i, b in ipairs(segs) do
        local e = list[i]
        b:SetShown(e ~= nil)
        if e then b:SetText(ns.L(e.zh, e.s) .. " " .. e.n); sel(b, i == si) end
    end
    sel(P.vThr, ST.view == "thr"); sel(P.vSet, ST.view == "set")
    P.thr:SetShown(ST.view == "thr"); P.setRoot:SetShown(ST.view == "set")
    local metric = s and s.m == "pts" and L("WCL 积分", "WCL points") or (s and s.m == "hps" and L("秒疗", "HPS") or L("秒伤", "DPS"))
    if D.kind == "raid" then
        P.foot:SetText(string.format(L("数据：WCL 无限 海加尔峰 + 深穴 + 奥妮克希亚 团本排行 %s~%s · %d 份日志 · 本专精 %d 人，按全明星积分排（各首领第 1 = 100 分累加），阈值取前 %d 名平均 · 装备自带属性（不含附魔 / 宝石 / BUFF）",
            "Data: WCL Forever Hyjal Summit + Barrow Deeps + Onyxia rankings %s~%s · %d logs · %d players, ranked by all-star points (boss #1 = 100, summed over bosses), goals = top %d average · gear stats only"),
            D.from or "?", D.to or "?", D.reports or 0, s and s.n or 0, s and s.top or 0))
    else
        P.foot:SetText(string.format(L("数据：WCL 无限 黑石塔上层通关日志 %s~%s · %d 份 · 本专精 %d 人，按%s排，阈值取前 %d 名平均 · 装备自带属性（不含附魔 / 宝石 / BUFF）",
            "Data: WCL Forever UBRS clears %s~%s · %d logs · %d players, ranked by %s, goals = top %d average · gear stats only"),
            D.from or "?", D.to or "?", D.reports or 0, s and s.n or 0, metric, s and s.top or 0))
    end
    if not s or (s.n or 0) == 0 then
        P.empty:SetText(L("这个专精在日志里还没有合格的高手样本", "No qualified samples for this spec yet")); P.empty:Show()
        P.thr:Hide(); P.setRoot:Hide()
        return
    end
    P.empty:Hide()
    if ST.view == "thr" then
        local mine = ST.Mine(s.c, s.sc)
        local st = parseStats(s.st)
        for i, x in ipairs(st) do
            local r = statRow(i)
            local m = STAT[x.k] or { x.k, x.k, false, "", "" }
            local cur = mine[x.k] or 0
            local ratio = x.avg > 0 and cur / x.avg or 0
            r._x, r._cur, r._top = x, cur, s.top
            r.lbl:SetText(L(m[1], m[2]))
            r.fill:SetWidth(math.max(1, BAR_W * math.min(ratio, 1.25) / 1.25))
            if ratio >= 0.98 then r.fill:SetColorTexture(0.2, 0.8, 0.2) elseif ratio >= 0.8 then r.fill:SetColorTexture(1, 0.82, 0) else r.fill:SetColorTexture(0.85, 0.4, 0.3) end
            local diff = x.avg - cur
            local tol = m[3] and 0.05 or 0.5
            local dt = diff > tol and ("|cffff8844" .. L("差 ", "short ") .. fmt(diff, m[3]) .. "|r") or (diff < -tol and ("|cff66dd66" .. L("超 ", "over ") .. fmt(-diff, m[3]) .. "|r")) or ("|cff66dd88" .. L("达标", "met") .. "|r")
            r.val:SetText(string.format(L("我 %s / 高手 |cff66bbff%s|r  %s", "Me %s / top |cff66bbff%s|r  %s"), fmt(cur, m[3]), fmt(x.avg, m[3]), dt))
            r:Show()
        end
        for i = #st + 1, #rows do rows[i]:Hide() end
    else
        local sets = s.sets or {}
        if ST.rank > #sets then ST.rank = 1 end
        for i, b in ipairs(rk) do
            b:SetShown(sets[i] ~= nil)
            sel(b, i == ST.rank)
        end
        local e = parseSet(sets[ST.rank])
        P.info:SetText(string.format(L("第 %d 名 %s · %s · 平均装等 %s · %s %s%s", "#%d %s · %s · avg ilvl %s · %s %s%s"), ST.rank,
            GOLD .. (e.name or "?") .. "|r" .. ((e.server and e.server ~= "") and ("-" .. e.server) or ""), e.rg or "", tostring(e.il or "?"), metric,
            tostring(e.m or "?"), (e.tal and e.tal ~= "") and (L(" · 天赋 ", " · talents ") .. e.tal) or ""))
        local same = 0
        for i, sl in ipairs(SLOTS) do
            local c = slotCell(i)
            local g = e.gear[sl[1]]
            c._g = g
            if g then
                local name, q, tex = itemInfo(g.id)
                c.ic:SetTexture(tex or "Interface\\Icons\\INV_Misc_QuestionMark")
                local hex = q and ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[q] and ITEM_QUALITY_COLORS[q].hex or "|cffffffff"
                local t1 = hex .. (name or ("item:" .. g.id)) .. "|r"
                local wid = GetInventoryItemID and GetInventoryItemID("player", sl[1] + 1)
                local pair = (sl[1] == 10 and 12) or (sl[1] == 11 and 11) or (sl[1] == 12 and 14) or (sl[1] == 13 and 13) or nil
                local pid = pair and GetInventoryItemID and GetInventoryItemID("player", pair) or nil
                local isSame = wid == g.id or (pid and pid == g.id)
                if isSame then same = same + 1 end
                c.t:SetText(t1 .. "\n|cff9a9a9a" .. L(sl[2], sl[3]) .. " · " .. L("装等 ", "ilvl ") .. (g.il or "?") .. "|r · "
                    .. ((g.en or 0) > 0 and ("|cff1eff00" .. L("有附魔", "enchanted") .. "|r") or L("没附魔", "no enchant")) .. " · "
                    .. (isSame and ("|cff66dd66" .. L("和我同款", "same as mine") .. "|r") or ("|cffff8844" .. L("和我不同", "differs") .. "|r")))
            else
                c.ic:SetTexture("Interface\\PaperDoll\\UI-Backpack-EmptySlot")
                c.t:SetText("|cff808080" .. L(sl[2], sl[3]) .. "\n" .. L("（空）", "(empty)") .. "|r")
            end
            c:Show()
        end
        P.same:SetText(string.format(L("对比我身上：%d 格同款", "Compared with mine: %d slots match"), same))
    end
end

local function build(page)
    P = page
    ns.PageHeader(page, L("阈值·高手配装", "Stats & top sets"), L("同专精高手（WCL 前 10 名）装备属性平均 · 前 5 名整套配装", "Top-10 players' gear stat averages · top-5 full sets"))
    page.vThr = btn(page, L("属性阈值", "Stat goals"), 90, function() ST.view = "thr"; ST.Refresh() end)
    page.vThr:SetPoint("TOPLEFT", 12, -40)
    page.vSet = btn(page, L("高手配装", "Top sets"), 90, function() ST.view = "set"; ST.Refresh() end)
    page.vSet:SetPoint("LEFT", page.vThr, "RIGHT", 6, 0)
    for i = 1, 4 do
        local b = btn(page, "", 92, function()
            ns.db.ui = ns.db.ui or {}; ns.db.ui.statSpec = ns.db.ui.statSpec or {}
            ns.db.ui.statSpec[myCls() or "?"] = i; ST.Refresh()
        end)
        b:SetPoint("TOPRIGHT", -12 - (4 - i) * 96, -40)
        segs[i] = b
    end
    page.thr = CreateFrame("Frame", nil, page); page.thr:SetPoint("TOPLEFT", 14, -76); page.thr:SetSize(640, 340)
    page.set = CreateFrame("Frame", nil, page); page.set:SetPoint("TOPLEFT", 14, -76); page.set:SetSize(640, 340)
    for i = 1, 5 do
        local b = btn(page.set, string.format(L("第%d名", "#%d"), i), 58, function() ST.rank = i; ST.Refresh() end)
        b:SetPoint("TOPLEFT", (i - 1) * 62, 0)
        rk[i] = b
    end
    page.info = page.set:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall"); page.info:SetPoint("TOPLEFT", 0, -26); page.info:SetWidth(640); page.info:SetJustifyH("LEFT")
    page.same = page.set:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall"); page.same:SetPoint("TOPRIGHT", 0, -4)
    -- 配装格放在名次 / 说明两行下面：page.setRoot = 整个配装视图（名次 / 说明 + 格子），page.set = 格子区
    page.setRoot = page.set
    page.set = CreateFrame("Frame", nil, page.setRoot); page.set:SetPoint("TOPLEFT", 0, -46); page.set:SetSize(640, 300)
    page.empty = page:CreateFontString(nil, "OVERLAY", "GameFontDisable"); page.empty:SetPoint("CENTER", 0, 0)
    page.foot = page:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall"); page.foot:SetPoint("BOTTOMLEFT", 12, 6); page.foot:SetPoint("BOTTOMRIGHT", -12, 6)
    page.foot:SetJustifyH("LEFT"); page.foot:SetWordWrap(true)
    page:HookScript("OnShow", function() ST.Refresh() end)
    ST.Refresh()
end
ST._Build = build

ns.RegisterPage({ key = "stat", order = 3.1, title = L("阈值·高手配装", "Stats & top sets"), tabTitle = L("阈值·配装", "Caps & sets"), build = build, refresh = function() ST.Refresh() end })

-- 换装备：页开着就重算
local ev = CreateFrame("Frame")
for _, e in ipairs({ "PLAYER_EQUIPMENT_CHANGED", "GET_ITEM_INFO_RECEIVED", "ITEM_DATA_LOAD_RESULT" }) do
    local valid = not (C_EventUtils and C_EventUtils.IsEventValid) or C_EventUtils.IsEventValid(e)
    if valid then pcall(ev.RegisterEvent, ev, e) end
end
local pend
ev:SetScript("OnEvent", function()
    if pend or not (P and P:IsVisible()) then return end
    pend = true
    local function go() pend = nil; pcall(ST.Refresh) end
    if C_Timer and C_Timer.After then C_Timer.After(0.3, go) else go() end
end)
