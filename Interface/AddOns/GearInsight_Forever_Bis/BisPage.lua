-- 60 级 BiS 正式服样式纸娃娃（带附魔）——11-25 用户「能不能把60的BIS界面换成正式服的那种，有附魔各种的，展示」（「都按推荐」）
--   设计稿 bis60_retail_style_design.md §4：「推荐装备」页目标 60 级且有 BisData 时 _Plan 的 refreshGearPage 调 ns.Bis60Render(gp, 60)，
--   这块框体盖在老纸娃娃的位置上（第一次进 60 视图才建）；< 60 级 ns.Bis60Hide 收起、老纸娃娃照旧。
-- 每格三行：① 装备（品质色名 + 「前5」）② 热门度 · 来源（已毕业 / 身上的排第 N / 可升级）③ 附魔 + 状态色：
--   绿 已附（身上这格附的是本格前 3）· 黄 非热门（附了，但不在前 3）· 红 缺附魔（本格有 ≥10 人在用的附魔，你没附）· 灰 本格少有人附魔 / 这格无附魔
-- 顶部：专精下拉（本职业全部 WCL 专精 + 样本数，样本少标注）、汇总行（已毕业 N/格数 · 附魔 M/Z · 缺附魔 · 非热门）；底部数据来源行（悬停看口径）。
-- 附魔：悬停 = 客户端原生说明（SetSpellByID）+ 怎么获得 + 本格前 3；点击 = 附魔详情（复用「前5」面板 ns.BisPop）；Shift = 配方 / 卷轴链接进聊天；
--   拍卖行开着点击 = 直接搜卷轴 / 护甲片；商人卖的配方 = 详情里点一下插旗（ns.ShowOnMap）。物品提示一律 SetItemByID / SetInventoryItem（⛔ 不用 SetHyperlink，Auctionator 会卡价格）
-- 去掉衬衣 / 战袍格（60 BiS 不推外观）；主手 / 副手并进左列，远程放模型下方；行高 46。规则同老纸娃娃（ns.BisPicks = _Plan 的 applyCurated：
--   戒指 / 饰品第 2 格 = 第 2 名、主手双手不推副手、唯一装备顺延；不能双持 / 祖格装 / 猎人投掷在生成数据时已剔）
-- ⛔ 这里的文件都晚于主插件 / _Plan 加载：文件头一律 ns = _G.GearInsightForever or ns；最后置 ns._bisReady
local _, ns = ...; ns = _G.GearInsightForever or ns

local QC, CK, SC = ns.BisQColor, ns.BisCurKeys, ns.BisSlotCn
local ROW_H, ICON, ESZ, WSZ, COL_W, TOP_Y = 46, 34, 18, 16, 246, -16
local MHW, T5W = 70, 22   -- 中间模型半宽；「前5」按钮宽（11-26 挪到附魔小格正下方，和附魔格一列、上下对齐主图标）
local FONT = STANDARD_TEXT_FONT or "Fonts\\ARKai_T.ttf"
local LEFT = { { "head", "HeadSlot" }, { "neck", "NeckSlot" }, { "shoulder", "ShoulderSlot" }, { "back", "BackSlot" },
    { "chest", "ChestSlot" }, { "wrist", "WristSlot" }, { "main", "MainHandSlot" }, { "off", "SecondaryHandSlot" } }
local RIGHT = { { "hands", "HandsSlot" }, { "waist", "WaistSlot" }, { "legs", "LegsSlot" }, { "feet", "FeetSlot" },
    { "finger1", "Finger0Slot" }, { "finger2", "Finger1Slot" }, { "trinket1", "Trinket0Slot" }, { "trinket2", "Trinket1Slot" } }
local RANGED = { "ranged", "RangedSlot" }
local NO_ENCH = { waist = true, finger1 = true, finger2 = true, trinket1 = true, trinket2 = true }
local STATE_RGB = { ok = { 0.3, 0.95, 0.3 }, cold = { 1, 0.82, 0 }, miss = { 1, 0.25, 0.2 }, rare = { 0.4, 0.4, 0.4 }, none = { 0.25, 0.25, 0.25 }, pick = { 0.85, 0.85, 0.85 } }
local SPEC_EN = { ["野兽控制"] = "Beast Mastery" }

-- ---------- EnchantData：长字符串按行首前缀找（同 BisData），第一次用到某专精 / 某附魔才拆 ----------
local function eLine(prefix)
    local d = ns.EnchantData and ns.EnchantData.d
    if type(d) ~= "string" then return nil end
    local p = string.find(d, "\n" .. prefix, 1, true)
    if not p then return nil end
    local q = string.find(d, "\n", p + 1, true) or (#d + 1)
    return d:sub(p + 1 + #prefix, q - 1)
end
local function split(s)
    local out, p = {}, 1
    while true do
        local q = string.find(s, "\t", p, true)
        if not q then out[#out + 1] = s:sub(p); return out end
        out[#out + 1] = s:sub(p, q - 1); p = q + 1
    end
end
local spC, inC = {}, {}
-- 一个 WCL 专精 → { n, nAll, lo, [槽位键] = { k = 附了魔的人数, top = { { spell, n, pct, pctE, rank }… } } }
local function enchSpec(full)
    local c = spC[full]
    if c ~= nil then return c or nil end
    local raw = eLine("N\t" .. full .. "\t")
    if not raw then spC[full] = false; return nil end
    local f = split(raw)
    c = { n = tonumber(f[1]) or 0, nAll = tonumber(f[2]) or 0, lo = f[3] == "1" }
    for i = 4, #f do
        local key, k, body = string.match(f[i], "^(%a+)=(%d+):(.*)$")
        if key and k ~= "0" then   -- 没人附魔的格子不建表（消费处都按 c.es 为 nil 当空榜处理，省内存）
            local lst = {}
            k = tonumber(k) or 0
            for sp, n in string.gmatch(body, "(%d+),(%d+)") do
                n = tonumber(n)
                lst[#lst + 1] = { spell = tonumber(sp), n = n, pct = c.n > 0 and math.floor(n * 1000 / c.n + 0.5) / 10 or 0,
                    pctE = k > 0 and math.floor(n * 1000 / k + 0.5) / 10 or 0, rank = #lst + 1 }
            end
            c[key] = { k = k, top = lst }
        end
    end
    spC[full] = c
    return c
end
-- 附魔法术 → { spell, ench, func, trainer, eff, zh, recipe, scroll, kit, prof, how, s, sEn, vui, vx, vy, vfac }
local function enchInfo(spell)
    local c = inC[spell]
    if c then return c end
    local raw = spell and eLine("P" .. spell .. "\t")
    if not raw then return nil end
    local f = split(raw)
    local fl = f[2] or ""
    c = { spell = spell, ench = tonumber(f[1]) or 0, func = string.find(fl, "f", 1, true) ~= nil, trainer = string.find(fl, "t", 1, true) ~= nil,
        eff = f[3] or "", zh = f[4] or "", recipe = tonumber(f[5]), scroll = tonumber(f[6]), kit = tonumber(f[7]), prof = f[8] or "" }
    local r = tonumber(f[9]) and eLine("R" .. f[9] .. "\t")
    if r then local x = split(r); c.how, c.s, c.sEn = x[1], x[2] or "", x[3] or "" end
    local ui, x, y, fac = string.match(f[10] or "", "^(%d+),([%d.]+),([%d.]+),(%a*)$")
    if ui then c.vui, c.vx, c.vy, c.vfac = tonumber(ui), tonumber(x), tonumber(y), fac end
    -- 11-27 用户「附魔头部的来源，以及做的方法的攻略可以增加进去吗？」：G 行 = 来源 + 怎么做（秘药这类非专业附魔才有）
    local g = eLine("G" .. spell .. "\t")
    if g then
        local x2 = split(g)
        c.g = { bop = x2[1] == "b", s = x2[2] or "", sEn = x2[3] or "" }
        for i = 4, #x2 - 1, 2 do c.g[#c.g + 1] = { x2[i], x2[i + 1] } end   -- 每步 { 中, 英 }，显示时再 ns.L（切语言不用重拆）
        local j = eLine("J" .. spell .. "\t")   -- 11-28 每步点了做什么（第 3 项：m: 插旗 / z: 开地图 / i: 拍卖行搜）
        if j then for i, a in ipairs(split(j)) do if c.g[i] then c.g[i][3] = a end end end
        local k = eLine("K" .. spell .. "\t")   -- 11-28 出发前带上：金币 + { 物品, 数量, 拍卖行能买 }…
        if k then
            local x3 = split(k)
            c.g.gold, c.g.need = tonumber(x3[1]) or 0, {}
            for id, n, ah in (x3[2] or ""):gmatch("(%d+),(%d+),(%d)") do c.g.need[#c.g.need + 1] = { tonumber(id), tonumber(n), ah == "1" } end
        end
    end
    inC[spell] = c
    return c
end
ns.BisEnchSpec, ns.BisEnchInfo = enchSpec, enchInfo   -- 测试 / 三端对拍用

local function itemName(id, alt)   -- alt：客户端没汉化的新附魔公式 / 卷轴（名字全英文）时中文界面用的中文名
    if not id then return nil end
    local nm = (ns.ItemNameRaw and ns.ItemNameRaw(id)) or (C_Item and C_Item.GetItemNameByID and C_Item.GetItemNameByID(id)) or (ns.ItemInfo and ns.ItemInfo(id))
    if type(nm) ~= "string" or nm == "" then return nil end
    if alt and ns.zh and not nm:find("[\228-\233]") then return alt end
    return ns.FromClient and ns.FromClient(nm) or nm
end
local function itemIcon(id)
    if not id then return nil end
    return (C_Item and C_Item.GetItemIconByID and C_Item.GetItemIconByID(id)) or (GetItemIcon and GetItemIcon(id))
end
-- 附魔名：客户端本地化名（ns.SpellNm：C_Spell.GetSpellName / GetSpellInfo，繁体照规矩转）优先，没有用数据里的中文名（DB2 SpellName zhCN）；⛔ 不用 WCL 的名字
local function enchName(e)
    local nm = ns.SpellNm and ns.SpellNm(e.spell, e.zh ~= "" and e.zh or nil, nil)
    if type(nm) == "string" and nm ~= "" and nm ~= "?" then
        if ns.zh and not nm:find("[\228-\233]") then return ns.TWName(e.zh) end   -- 客户端没汉化的新附魔：用数据里的中文名
        return nm
    end
    return e.zh ~= "" and e.zh or ("#" .. e.spell)
end
local function spellIcon(id)
    local f = C_Spell and C_Spell.GetSpellTexture or GetSpellTexture
    if f then local ok, t = pcall(f, id); if ok and t then return t end end
end
local function enchIcon(e)
    return itemIcon(e.scroll) or itemIcon(e.recipe) or itemIcon(e.kit) or spellIcon(e.spell) or "Interface\\Icons\\INV_Enchant_FormulaGood_01"
end
local function pctTxt(p) return (p % 1 == 0 and math.floor(p) or p) .. "%" end
-- 怎么获得（一段话）：公式 + 来源 / 附魔训练师 / 专业制作 / 成品卷轴可交易
local function srcText(e)
    local s = ns.L(e.s or "", e.sEn or "")
    if (e.s or ""):find("待补", 1, true) then return s end   -- 来源没查到的别套「野外：」
    return ns.BisSrcText(e.how, e.s, e.sEn)
end
-- 弹框里每行第二行用的短说法（一行放得下）：最省事的那条路
local function howShort(e)
    if e.g then return e.g.bop and ns.L("不靠专业，自己做任务换（拾取绑定）", "No profession: quest reward (BoP)") or ns.L("不靠专业，任务换", "No profession: quest reward") end
    if e.scroll then return ns.L("成品卷轴可交易，拍卖行能买", "Scroll is tradable (AH)") end
    if e.kit then return ns.L("成品可交易", "Tradable") end
    if e.trainer then return ns.L("附魔训练师可学", "Enchanting trainer") end
    if e.recipe then return ns.L("公式：", "Formula: ") .. srcText(e) end
    return ns.L("来源待补", "Source TBD")
end
local function howText(e)
    local nm, parts = enchName(e), {}
    if e.recipe then
        parts[#parts + 1] = ns.L("公式「", "Formula \"") .. (itemName(e.recipe, "公式：" .. nm) or nm) .. ns.L("」：", "\": ") .. srcText(e)
            .. (e.vui and ns.L("（点一下插旗）", " (click to pin)") or "")
    elseif e.trainer then
        parts[#parts + 1] = ns.L("附魔训练师可学", "Learned from an enchanting trainer")
    end
    if e.kit and e.g then   -- 11-27 有攻略的（秘药）：来源单独一行（guideSrc），这里只说成品能不能交易
        parts[#parts + 1] = ns.L("「", "\"") .. (itemName(e.kit) or nm) .. (e.g.bop and ns.L("」拾取绑定，要自己做任务换（不靠专业）", "\" is BoP: do the quest yourself (no profession)")
            or ns.L("」任务换（不靠专业）", "\" comes from a quest (no profession)"))
    elseif e.kit then parts[#parts + 1] = srcText(e) .. ns.L("「", " \"") .. (itemName(e.kit) or nm) .. ns.L("」，可交易", "\", tradable") end
    if e.scroll then parts[#parts + 1] = ns.L("成品卷轴「", "Scroll \"") .. (itemName(e.scroll, nm) or nm) .. ns.L("」可交易（拍卖行能搜）", "\" is tradable (AH)") end
    if #parts == 0 then parts[1] = ns.L("来源待补", "Source TBD") end
    return table.concat(parts, ns.L("；", "; "))
end
ns._BisHowText = howText   -- 测试用
-- 11-27 攻略：「来源：…」一行 / 「怎么做」逐步（弹框说明用，一步一行带序号）
local function guideSrc(e) return e.g and (ns.L("来源：", "Source: ") .. ns.L(e.g.s, e.g.sEn)) or nil end
local function guideSteps(e)
    local out = {}
    for i, st in ipairs(e.g or {}) do out[i] = i .. ". " .. ns.L(st[1], st[2]) end
    return table.concat(out, "\n")
end
ns._BisGuideSrc, ns._BisGuideSteps = guideSrc, guideSteps

-- ---------- 身上 / 拍卖行 ----------
local function worn(inv)
    if not (GetInventorySlotInfo and GetInventoryItemLink) then return nil end
    local ok, slot = pcall(GetInventorySlotInfo, inv)
    if not ok or not slot then return nil end
    local link = GetInventoryItemLink("player", slot)
    if type(link) ~= "string" then return nil end
    local id, en = string.match(link, "item:(%d+):?(%-?%d*)")
    return { id = tonumber(id), ench = tonumber(en) or 0, slot = slot, link = link }
end
local function ahOpen()
    for _, n in ipairs({ "AuctionHouseFrame", "AuctionFrame" }) do
        local f = rawget(_G, n)
        if f and f.IsShown and f:IsShown() then return true end
    end
    return false
end
local function ahSearch(name)   -- ⛔ 只搜不买；有 Auctionator 走它的接口，否则用暴雪拍卖行的搜索框 + 搜索按钮
    if type(name) ~= "string" or name == "" or not ahOpen() then return false end
    local A = rawget(_G, "Auctionator")
    local api = type(A) == "table" and type(A.API) == "table" and A.API.v1
    if type(api) == "table" then
        local fn = api.MultiSearchExact or api.MultiSearch
        if fn and pcall(fn, "GearInsight", { name }) then return true end
    end
    local ah = rawget(_G, "AuctionHouseFrame")
    local bar = ah and ah.IsShown and ah:IsShown() and ah.SearchBar
    if bar and bar.SearchBox and bar.SearchButton then bar.SearchBox:SetText(name); bar.SearchButton:Click(); return true end
    local box, btn = rawget(_G, "BrowseName"), rawget(_G, "BrowseSearchButton")
    if box and btn then box:SetText(name); btn:Click(); return true end
    return false
end
ns._BisAHSearch = ahSearch

-- ---------- 专精：本职业全部 WCL 专精（BisData 的 S 行）+ 选中的 ----------
local function specList(cls)
    local d, out = ns.BisData and ns.BisData.d, {}
    if type(d) ~= "string" then return out end
    for ws, n, zh in string.gmatch(d, "\nS\t" .. cls .. "/(%a+)\t(%d+)\t([^\t]*)") do
        local es = enchSpec(cls .. "/" .. ws)
        -- 12-09 TOP25 口径每专精固定 25 人：有 N 行（es）就以它的 lo 为准，没有才按 < 30 人猜（原 `es and es.lo or n < 30` 在 lo = false 时落到 n < 30，28 个专精全标「样本少」）
        local lo
        if es then lo = es.lo == true else lo = tonumber(n) < 30 end
        out[#out + 1] = { ws = ws, full = cls .. "/" .. ws, n = tonumber(n), zh = zh, lo = lo }
    end
    return out
end
local function chosen(cls) return ns.BisChosen(cls) end   -- 11-26 和角色面板角标同一个判断（PagePlan.lua bisChosen）
-- 选专精：ws = WCL 专精（优先，角标同一个）/ nil = 自动（装备页天赋也回自动）
local function setChosen(cls, ws)
    local u = ns.db.ui or {}
    ns.db.ui = u
    u.bisWcl = u.bisWcl or {}
    u.bisWcl[cls] = ws
    if not ws and ns.SpecGear then ns.SpecGear.Set(cls, "auto") end
    if ns.BisCorner then pcall(ns.BisCorner.Update) end
end
ns._BisChosen, ns._BisSpecList = chosen, specList
-- 12-02 用户「装备页直接选任何职业任何专精」「整套发到聊天」：查看模式 = 临时看别的职业 / 别人分享的那套（⛔ 不写 ns.db.ui.bisWcl、⛔ 不动角标）
--   V = { cls, full, by = 分享人, items / ench = { 槽位键 = 物品 ID / 附魔法术 }（分享的才有）}；nil = 看自己（和原来一样）
--   _Bis 内存满了：菜单 / 汇总行 / 发送 / 编解码在按需加载的 GearInsight_Forever_BisSend（ns.BisSendLoad），这里只留渲染分支 + 「发到聊天」按钮
local V, SEND = nil, "GearInsight_Forever_BisSend"
function ns.BisView(v) V = v; if ns.RefreshGearPage then ns.RefreshGearPage() end end
ns._BisViewState = function() return V end
function ns.BisSendLoad(peek)   -- 加载 _BisSend；peek = 只看在不在（HOLD 没进包 = MISSING → 不出按钮 / 菜单行）
    if ns.BisShareMenu then return true end
    local A = C_AddOns or _G
    if not peek then pcall(A.LoadAddOn, SEND); return ns.BisShareMenu ~= nil end
    local ok, n, _, _, _, why = pcall(A.GetAddOnInfo, SEND)
    return ok and n ~= nil and why ~= "MISSING"
end

-- ---------- 框体 ----------
local F, cells
local function tipHide() GameTooltip:Hide() end
local function fs(parent, tmpl, size)
    local s = parent:CreateFontString(nil, "OVERLAY", tmpl)
    s:SetWordWrap(false)
    if s.SetShadowOffset then s:SetShadowOffset(1, -1); s:SetShadowColor(0, 0, 0, 1) end
    if size and s.SetFont then pcall(s.SetFont, s, FONT, size, "") end
    return s
end
local function iconBtn(parent, sz)
    local b = CreateFrame("Button", nil, parent, BackdropTemplateMixin and "BackdropTemplate" or nil)
    b:SetSize(sz, sz)
    if b.SetBackdrop then
        b:SetBackdrop({ bgFile = "Interface\\Tooltips\\UI-Tooltip-Background", edgeFile = "Interface\\Buttons\\WHITE8x8", edgeSize = sz >= 30 and 2 or 1,
            insets = { left = 1, right = 1, top = 1, bottom = 1 } })
        b:SetBackdropColor(0.06, 0.06, 0.09, 0.9)
    end
    b.icon = b:CreateTexture(nil, "ARTWORK"); b.icon:SetPoint("TOPLEFT", 2, -2); b.icon:SetPoint("BOTTOMRIGHT", -2, 2)
    b.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
    if b.SetHighlightTexture then b:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square", "ADD") end
    b:SetScript("OnLeave", tipHide)
    return b
end
-- 「前5」小按钮：⛔ 不用 ns.Button（套了扁平皮肤，一个十几 KB × 17 格）；按钮自带文字 + 一块底色
local function miniBtn(parent, text, onClick)
    local b = CreateFrame("Button", nil, parent)
    b:SetSize(T5W, 14)
    local bg = b:CreateTexture(nil, "BACKGROUND"); bg:SetAllPoints(); bg:SetColorTexture(0.25, 0.2, 0.05, 0.85)
    if b.SetNormalFontObject then b:SetNormalFontObject("GameFontNormalSmall") end
    if b.SetHighlightFontObject then b:SetHighlightFontObject("GameFontHighlightSmall") end
    b:SetText(text)
    b:SetScript("OnClick", onClick)
    return b
end
local function border(b, r, g, bb) if b.SetBackdropBorderColor then b:SetBackdropBorderColor(r, g, bb, 1) end end

local enchTip, enchClick, itemEnter, itemClick, wornEnter, wornClick, sumEnter
-- 一格：side = "R" 字在图标右边（左列）/ "L" 字在图标左边（右列）/ "C" 远程（图标居中，字在下面）
local function makeCell(key, inv, side)
    local c = { key = key, inv = inv, side = side, slotKey = key }
    c.worn = iconBtn(F, WSZ); c.bis = iconBtn(F, ICON); c.en = iconBtn(F, ESZ)
    c.l1, c.l2, c.l3 = fs(F, "GameFontNormalSmall", 11), fs(F, "GameFontDisableSmall", 10), fs(F, "GameFontDisableSmall", 10)
    c.hit = CreateFrame("Button", nil, F)         -- 第 1-2 行：同 BiS 图标（悬停 / 点击）
    c.ehit = CreateFrame("Button", nil, F)        -- 第 3 行：同附魔小格
    c.t5 = miniBtn(F, ns.L("前5", "Top"), function() ns.BisShowTop(c.bis) end)
    c.bis.slotKey, c.bis.side, c.bis.cell = key, (side == "R") and "R" or "L", c
    for _, b in ipairs({ c.bis, c.hit }) do b.cell = c; b:SetScript("OnEnter", itemEnter); b:SetScript("OnClick", itemClick); b:SetScript("OnLeave", tipHide) end
    for _, b in ipairs({ c.en, c.ehit }) do
        b.cell = c; b:SetScript("OnEnter", enchTip); b:SetScript("OnClick", enchClick); b:SetScript("OnLeave", tipHide)
        if b.RegisterForClicks then b:RegisterForClicks("LeftButtonUp", "RightButtonUp") end
    end
    c.worn.cell = c; c.worn:SetScript("OnEnter", wornEnter); c.worn:SetScript("OnClick", wornClick)
    return c
end
-- 11-26 用户截图「前5挤在名字和纸娃娃中间、来源被截断」：附魔小格（上）+「前5」（下）叠成一列贴在主图标旁，上下沿和主图标对齐；
--   三行字用足整列宽度（不再给「前5」让位）。所有元素都锚 F 的 TOPLEFT（gi_forever_bis_ui_test.py 按坐标查不重叠）
local function at(o, a, x, y, w, h) o:SetPoint(a, F, "TOPLEFT", x, y); if h then o:SetSize(w, h) elseif w then o:SetWidth(w) end end
local function placeCell(c, x, y)
    for _, o in ipairs({ c.worn, c.bis, c.en, c.l1, c.l2, c.l3, c.hit, c.ehit, c.t5 }) do o:ClearAllPoints() end
    c.x, c.y = x, y
    if c.side == "C" then   -- 远程：图标一排居中（附魔 / 前5 一列），三行字在下面，宽度不超出模型
        at(c.worn, "TOPLEFT", x - 46, y - 14); at(c.bis, "TOPLEFT", x - 28, y - 5); at(c.en, "TOPLEFT", x + 10, y - 5); at(c.t5, "TOPLEFT", x + 8, y - 25)
        for i, l in ipairs({ c.l1, c.l2, c.l3 }) do at(l, "TOPLEFT", x - MHW, y - 44 - (i - 1) * 13, MHW * 2); l:SetJustifyH("CENTER") end
        at(c.hit, "TOPLEFT", x - MHW, y - 44, MHW * 2, 26); at(c.ehit, "TOPLEFT", x - MHW, y - 70, MHW * 2, 13)
        return
    end
    local R = c.side == "R"
    local a, d = R and "TOPLEFT" or "TOPRIGHT", R and 1 or -1
    local tw = COL_W - 80
    at(c.worn, a, x, y - 15); at(c.bis, a, x + d * 18, y - 6); at(c.en, a, x + d * 56, y - 6); at(c.t5, a, x + d * 54, y - 26)
    for i, l in ipairs({ c.l1, c.l2, c.l3 }) do at(l, a, x + d * 80, y - 3 - (i - 1) * 14, tw); l:SetJustifyH(R and "LEFT" or "RIGHT") end
    at(c.hit, a, x + d * 80, y - 3, tw, 28); at(c.ehit, a, x + d * 80, y - 31, tw, 13)
end
-- 11-26 已毕业（身上就是这格推荐的那件）：主图标金色发光边框（暴雪动作条边框贴图，静态，⛔ 不建 OnUpdate）+ 格子淡金底；第一次用到才建
local function gradFx(c, on)
    if on and not c.gl then
        local g, b, C = c.bis:CreateTexture(nil, "OVERLAY"), F:CreateTexture(nil, "BACKGROUND", nil, -7), c.side == "C"
        g:SetTexture("Interface\\Buttons\\UI-ActionButton-Border"); g:SetBlendMode("ADD"); g:SetPoint("CENTER"); g:SetSize(60, 60)
        b:SetColorTexture(1, 0.82, 0, 0.1)
        at(b, "TOPLEFT", c.x - (C and MHW or c.side == "L" and COL_W or 0), c.y, C and MHW * 2 or COL_W, C and 84 or ROW_H - 2)
        c.gl, c.gbg = g, b
    end
    if c.gl then c.gl:SetShown(on); c.gbg:SetShown(on) end
end

local function build(gp)
    if F then return F end
    F = CreateFrame("Frame", nil, gp.page)
    F:SetPoint("TOPLEFT", 4, -72); F:SetSize(646, 396)
    local bg = F:CreateTexture(nil, "BACKGROUND", nil, -8); bg:SetAllPoints(); bg:SetColorTexture(0.03, 0.03, 0.05, 0.92)
    for _, e in ipairs({ { "TOPLEFT", "TOPRIGHT", nil, 1 }, { "BOTTOMLEFT", "BOTTOMRIGHT", nil, 1 }, { "TOPLEFT", "BOTTOMLEFT", 1, nil }, { "TOPRIGHT", "BOTTOMRIGHT", 1, nil } }) do
        local l = F:CreateTexture(nil, "BORDER"); l:SetPoint(e[1]); l:SetPoint(e[2]); l:SetColorTexture(1, 0.82, 0, 0.35)
        if e[3] then l:SetWidth(e[3]) else l:SetHeight(e[4]) end
    end
    -- 汇总行（悬停看每格明细）+ 数据来源行（悬停看口径）
    F.sum = fs(F, "GameFontHighlightSmall", 11); F.sum:SetPoint("TOPLEFT", 8, -2); F.sum:SetPoint("RIGHT", -8, 0); F.sum:SetJustifyH("LEFT")
    F.sumHit = CreateFrame("Frame", nil, F); F.sumHit:SetPoint("TOPLEFT", F.sum); F.sumHit:SetPoint("BOTTOMRIGHT", F.sum); F.sumHit:EnableMouse(true)
    F.sumHit:SetScript("OnLeave", tipHide)
    F.src = fs(F, "GameFontDisableSmall", 10); F.src:SetPoint("BOTTOM", -8, 2)
    F.srcI = F:CreateTexture(nil, "OVERLAY"); F.srcI:SetSize(13, 13); F.srcI:SetPoint("LEFT", F.src, "RIGHT", 3, 0)
    F.srcI:SetTexture("Interface\\FriendsFrame\\InformationIcon")
    F.srcHit = CreateFrame("Frame", nil, F); F.srcHit:SetPoint("TOPLEFT", F.src); F.srcHit:SetPoint("BOTTOMRIGHT", F.srcI); F.srcHit:EnableMouse(true)
    F.srcHit:SetScript("OnLeave", tipHide)
    F.srcHit:SetScript("OnEnter", function(self)
        local B, E = ns.BisData or {}, ns.EnchantData or {}
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:AddLine(ns.L("数据口径", "How these numbers are made"), 1, 0.82, 0)
        for _, t in ipairs({
            ns.L("装备（毕业）：WCL 海加尔峰总 BOSS DPS（治疗 HPS）前 20 名实测，同部位强度更高的团本/T1装备优先置顶，各部位取前 5", "Gear (BiS): WCL Hyjal Summit Complete Raid top 20 boss DPS (HPS for healers), stronger raid/T1 items promoted to #1, top 5 per slot"),
            ns.L("装备（开荒前）：wowtbc.gg 开荒前推荐（下拉可切换）", "Gear (pre-raid): wowtbc.gg pre-raid list (switch in dropdown)"),
            string.format(ns.L("附魔：海加尔峰前 20 名实测，每格前 %d（≥2 人）", "Enchants: Hyjal top 20, top %d per slot (min 2 players)"), E.top or 3),
            ns.L("附魔名字 / 效果取客户端数据；功能性附魔照实统计", "Enchant names / effects from client data; utility enchants counted as-is"),
        }) do GameTooltip:AddLine(t, 1, 1, 1, true) end
        GameTooltip:Show()
    end)
    F.model = ns.PlanBuildModel and ns.PlanBuildModel(F)
    if F.model then F.model:SetPoint("TOPLEFT", 323 - MHW, TOP_Y); F.model:SetPoint("BOTTOMRIGHT", F, "TOPLEFT", 323 + MHW, TOP_Y - 6 * ROW_H + 8) end
    cells = {}
    for i, g in ipairs(LEFT) do local c = makeCell(g[1], g[2], "R"); placeCell(c, 4, TOP_Y - (i - 1) * ROW_H); cells[#cells + 1] = c end
    for i, g in ipairs(RIGHT) do local c = makeCell(g[1], g[2], "L"); placeCell(c, 642, TOP_Y - (i - 1) * ROW_H); cells[#cells + 1] = c end
    local rc = makeCell(RANGED[1], RANGED[2], "C"); placeCell(rc, 323, TOP_Y - 6 * ROW_H + 4); cells[#cells + 1] = rc
    -- 专精下拉（盖在老「天赋：自动」按钮的位置；那个按钮按插件天赋键挑，这里按 WCL 专精挑）
    F.spec = ns.Button(gp.page, "", 190, 22, function() ns._BisMenu() end)
    F.spec:SetPoint("TOPRIGHT", gp.page, "TOPRIGHT", -12, -46)
    F.spec:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_BOTTOMRIGHT")
        GameTooltip:AddLine(ns.L("按哪个专精看 60 级 BiS", "Which spec's Lv60 BiS"), 1, 0.82, 0)
        GameTooltip:AddLine(ns.L("「我自己」= 按你点数最多的一系；点开可换本职业任一专精（带人数），或看其他职业", "Me = your main tree; open to pick any spec (sample size shown) or other classes"), 1, 1, 1, true)
        GameTooltip:Show()
    end)
    F.spec:SetScript("OnLeave", tipHide)
    -- 12-02 「发到聊天」：⛔ 不用 ns.Button（扁平皮肤一个十几 KB）；点了才加载 _BisSend
    F.share = CreateFrame("Button", nil, F, "UIPanelButtonTemplate")
    F.share:SetSize(72, 18); F.share:SetText(ns.L("发到聊天", "To chat"))
    F.share:SetScript("OnClick", function(self) if ns.BisSendLoad() then ns.BisShareMenu(self) end end)
    F.share:SetShown(ns.BisSendLoad(1))
    F:Hide()
    return F
end
ns._BisFrame = function() return F, cells end   -- 测试用

-- 专精下拉菜单（内核 ns.PopMenu，⛔ 不用 UIDropDownMenu：会污染暴雪框体）
function ns._BisMenu()
    local cls, title = ns.MyClass(), ns.L("按哪个专精看 60 级 BiS", "Which spec's Lv60 BiS")
    local m = ns._PopMenu
    if m and m:IsShown() and m.t:GetText() == title then m:Hide(); return m end   -- 再点一下 = 收起（只认自己这份菜单）
    local cur, auto = chosen(cls)
    if V then cur, auto = nil, false end   -- 查看模式：自己这几行都不打勾，点哪行都回到自己
    local function row(ws, on, t) return { text = (on and "|cff33ff99> |r" or "   ") .. t, fn = function() V = nil; setChosen(cls, ws); if ns.RefreshGearPage then ns.RefreshGearPage() end end } end
    local items = { row(nil, auto, ns.L("我自己（按天赋）", "Me (by talents)")) }
    for _, s in ipairs(specList(cls)) do
        items[#items + 1] = row(s.ws, (not auto) and cur == s.full,
            ns.L(s.zh, SPEC_EN[s.zh] or s.ws))
    end
    if ns.BisSendLoad(1) then items[#items + 1] = { text = (V and "|cff33ff99> |r" or "   ") .. ns.L("看其他职业 >", "Other classes >"), fn = function() if ns.BisSendLoad() then ns._BisClassMenu(F.spec) end end } end
    -- 12-16 外网推荐两套：毕业（wowtbc t1）/ 开荒前（wowtbc pre-raid），存 ns.db.ui.bisPhase（PagePlan bisSpec 读）
    local pre = ns.BisPhase() == "P"
    for _, x in ipairs({ { false, ns.L("装备：团本毕业", "Gear: raid BiS") }, { true, ns.L("装备：开荒前", "Gear: pre-raid") } }) do
        items[#items + 1] = { text = ((x[1] == pre) and "|cff33ff99> |r" or "   ") .. x[2], fn = function()
            ns.db.ui = ns.db.ui or {}; ns.db.ui.bisPhase = x[1] and "pre" or nil
            if ns.BisCorner then pcall(ns.BisCorner.Update) end
            if ns.RefreshGearPage then ns.RefreshGearPage() end end }
    end
    return ns.PopMenu(F.spec, title, items)
end

-- ---------- 每格状态 ----------
-- 附魔状态：ok 已附（前 3 之一）/ cold 非热门 / miss 缺附魔 / rare 本格少有人附魔 / none 这格无附魔（或主手双手时的副手）
local function enchState(c)
    if NO_ENCH[c.key] or c.offTwo then return "none" end
    local top = c.es and c.es.top or {}
    local mine = c.w and c.w.ench or 0
    if mine > 0 and #top > 0 then   -- 11-29 用户截图兽王头部附魔「？」：这格没有热门附魔（WCL 才 4 人附魔）→ 不算「非热门」，走 rare
        for i, e in ipairs(top) do
            local inf = enchInfo(e.spell)
            if inf and inf.ench == mine then return "ok", i end
        end
        return "cold"
    end
    if #top > 0 then return "miss" end
    return "rare"
end
ns._BisEnchState = enchState

-- 12-16 用户截图「读取中都优化好」：格子名字是「读取中…」的，物品信息到了（BisTop.lua nmEv → arrived）原地换成名字
function ns.BisPageNameArrived(id)
    for _, c in ipairs(cells or {}) do
        if c.it and c.it.id == id and c.l1 then c.l1:SetText("|cff" .. (c.hex or "ffffff") .. ns.BisItemName(id) .. "|r") end
    end
end
local function fillCell(c, it, cur, es, vw)
    local key = CK[c.key]
    c.it, c.top, c.es, c.w, c.view = it, cur and key and cur[key] or {}, es and es[c.key:gsub("%d$", "")] or nil, (not vw) and worn(c.inv) or nil, vw and true or nil
    c.entry, c.cmp, c.eqRank = nil, nil, nil
    if it then for _, e in ipairs(c.top) do if e.id == it.id then c.entry = e end end end
    -- 物品：图标 + 品质色边框；和身上比
    if it then
        local info = ns.BisItemInfo(it.id) or {}
        local ic = (it.i and it.i ~= "") and ("Interface\\Icons\\" .. it.i) or ((info.i and info.i ~= "") and ("Interface\\Icons\\" .. info.i)) or itemIcon(it.id)
        c.bis.icon:SetTexture(ic or "Interface\\Icons\\inv_misc_questionmark"); c.bis.icon:SetDesaturated(false)
        local hex = QC[it.q or info.q] or "ffffff"
        border(c.bis, tonumber(hex:sub(1, 2), 16) / 255, tonumber(hex:sub(3, 4), 16) / 255, tonumber(hex:sub(5, 6), 16) / 255)
        if c.w and c.w.id == it.id then c.cmp = "worn"
        elseif c.w then
            for r, e in ipairs(c.top) do if e.id == c.w.id then c.eqRank = r end end
            c.cmp = c.eqRank and "inlist" or "up"
        end
        c.hex = hex
        c.l1:SetText("|cff" .. hex .. ns.BisItemName(it.id) .. "|r")
        -- 11-26 用户截图来源被截断：前缀缩短（「副本：」「野外：」去掉、分隔只留一个空格），全文在悬停里
        local pre = (c.cmp == "worn" and ("|TInterface\\RaidFrame\\ReadyCheck-Ready:11:11|t|cffffd100" .. ns.L("已毕业", "Done") .. "|r "))
            or (c.cmp == "inlist" and ("|cffffd100" .. string.format(ns.L("身上第%d", "yours #%d"), c.eqRank) .. "|r "))
            or (c.cmp == "up" and ("|cff66ff66" .. ns.L("可升级", "upgrade") .. "|r ")) or ""
        local pct = c.entry and (c.entry.cnt or 0) > 0 and ("|cffd8c79a" .. pctTxt(c.entry.pct) .. "|r ") or ""
        local src = ns.BisSrcText(info.how or it.how, info.s, info.sEn):gsub("^副本：", ""):gsub("^野外：", ""):gsub("^Dungeon: ", ""):gsub("任务：", "任务 "):gsub(" · ", "·")
        c.l2:SetText(pre .. pct .. "|cff999999" .. src .. "|r")
    else
        c.bis.icon:SetTexture("Interface\\PaperDoll\\UI-PaperDoll-Slot-" .. ((c.key == "off") and "SecondaryHand" or "Chest")); c.bis.icon:SetDesaturated(true)
        border(c.bis, 0.3, 0.3, 0.3)
        c.l1:SetText("|cff777777" .. ns.L(ns.TD(SC[key] or ""), c.key) .. "|r")
        c.l2:SetText(c.offTwo and ns.L("主手是双手武器", "Two-handed main hand") or ns.L("暂无推荐", "No pick yet"))
    end
    c.t5:SetShown(#c.top > 0 and it ~= nil)
    gradFx(c, c.cmp == "worn")
    if c.cmp == "worn" then border(c.bis, 1, 0.82, 0) end
    -- 身上那件（查看模式不显示）
    c.worn:SetShown(not vw)
    if c.w then c.worn.icon:SetTexture(GetInventoryItemTexture and GetInventoryItemTexture("player", c.w.slot) or itemIcon(c.w.id)); c.worn:SetAlpha(1)
    else c.worn.icon:SetTexture("Interface\\PaperDoll\\UI-Backpack-EmptySlot"); c.worn:SetAlpha(0.5) end
    border(c.worn, 0.35, 0.35, 0.35)
    -- 附魔
    -- 12-02 pickSpell = 这格推荐的附魔（发到聊天用）：自己 = 本格第 1 名；查看模式（c.w = nil，不比身上）= 第 1 名 / 分享里附的那个，灰白字
    local st, rank = enchState(c)
    local sp = st ~= "none" and c.es and c.es.top[1] and c.es.top[1].spell or nil
    if vw then
        if vw.ench and sp then sp, rank = vw.ench[c.key], nil; for i, e in ipairs(c.es.top) do if e.spell == sp then rank = i end end end
        st = sp and "pick" or vw.ench and "none" or st
    end
    c.est, c.erank, c.pickSpell = st, rank, sp
    local top1 = c.es and c.es.top[rank or 1]
    if vw and sp and top1 and top1.spell ~= sp then top1 = nil end
    local inf = (vw and sp and enchInfo(sp)) or (top1 and enchInfo(top1.spell))
    local rgb = STATE_RGB[st]
    border(c.en, rgb[1], rgb[2], rgb[3])
    c.en.icon:SetTexture(inf and enchIcon(inf) or (st == "rare" and "Interface\\Icons\\INV_Enchant_FormulaGood_01") or "Interface\\Icons\\INV_Misc_QuestionMark"); c.en.icon:SetDesaturated(inf == nil)
    c.en:SetAlpha(st == "none" and 0.35 or 1)
    local nm = inf and (enchName(inf) .. (top1 and (" " .. pctTxt(top1.pct)) or "") .. (inf.func and ns.L(" |cff999999功能性|r", " |cff999999utility|r") or "")) or ""
    local t
    if st == "ok" then t = (rank == 1 and "|TInterface\\TargetingFrame\\UI-RaidTargetingIcon_1:11:11|t" or "") .. "|cff66ff66" .. ns.L("已附 ", "Enchanted ") .. "|r" .. nm .. ((rank or 1) > 1 and string.format(ns.L("（第 %d）", " (#%d)"), rank) or "")
    elseif st == "cold" then
        local t1 = c.es.top[1] and enchInfo(c.es.top[1].spell)
        t = "|cffffd100" .. ns.L("非热门", "Not popular") .. "|r" .. (t1 and (ns.L("（热门：", " (popular: ") .. enchName(t1) .. " " .. pctTxt(c.es.top[1].pct) .. ns.L("）", ")")) or "")
    elseif st == "miss" then t = "|cffff4040" .. ns.L("缺附魔：", "No enchant: ") .. "|r" .. nm
    elseif st == "pick" then t = "|cffaaaaaa" .. ns.L("推荐 ", "Pick ") .. "|r|cffffffff" .. nm .. "|r"
    elseif st == "rare" then t = "|cff888888" .. ns.L("本格少有人附魔", "Rarely enchanted") .. ((c.w and (c.w.ench or 0) > 0) and ns.L(" · 你已附魔", " - yours enchanted") or "") .. "|r"
    else t = "|cff666666" .. (c.offTwo and ns.L("（副手不用附魔）", "(no off hand)") or ns.L("（" .. ns.TD(SC[key] or "") .. "无附魔）", "(no enchants here)")) .. "|r" end
    c.l3:SetText(t)
end

-- 汇总行悬停：每格对照（状态词一张表，省内存）
local GW = { worn = ns.L("|cff66ff66已毕业|r", "|cff66ff66done|r"), inlist = ns.L("|cffffd100前 5 第 ", "|cffffd100#"), up = ns.L("可升级", "upgrade"),
    ok = ns.L("|cff66ff66已附|r", "|cff66ff66ok|r"), miss = ns.L("|cffff4040缺附魔|r", "|cffff4040missing|r"), cold = ns.L("|cffffd100非热门|r", "|cffffd100not popular|r"), rare = ns.L("|cff888888少有人附|r", "|cff888888rare|r") }
-- ---------- 悬停 / 点击 ----------
itemEnter = function(self)
    local c = self.cell
    local it = c.it
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    if not it then
        GameTooltip:AddLine(ns.TD(SC[CK[c.key]] or ""), 1, 0.82, 0)
        GameTooltip:AddLine(c.offTwo and ns.L("推荐的主手是双手武器，副手用不上", "The main-hand pick is two-handed, so no off hand") or ns.L("这格暂无推荐", "No pick for this slot yet"), 0.8, 0.8, 0.8, true)
        GameTooltip:Show(); return
    end
    pcall(GameTooltip.SetItemByID, GameTooltip, it.id)
    if (GameTooltip:NumLines() or 0) == 0 then GameTooltip:AddLine(ns.BisItemName(it.id)) end
    GameTooltip:AddLine(" ")
    local e, info = c.entry, ns.BisItemInfo(it.id) or {}
    GameTooltip:AddLine("|cff33ff99GI|r " .. string.format(ns.L("60 级 BiS 第 %d 名", "Lv60 BiS #%d"), e and e.rank or 1) .. (e and (" · " .. ns.BisStatText(e)) or ""), 1, 0.82, 0)
    local full = ns.BisTipFull()   -- 12-16 默认精简：只留名次 · 来源 · 你身上；强度 / 口径 / 点击提示在设置里打开
    if e and full then   -- 11-28 强度分 / 并列 / 更强（少人有）+ 口径
        local mk, tip = ns.BisMarks(e, CK[c.key])
        if mk ~= "" then GameTooltip:AddLine("|cff33ff99GI|r " .. mk, 0.85, 0.78, 0.6) end
        GameTooltip:AddLine(tip, 0.6, 0.6, 0.6, true)
    end
    GameTooltip:AddLine("|cff33ff99GI|r " .. ns.L("来源：", "Source: ") .. ns.BisSrcText(info.how or it.how, info.s, info.sEn), 1, 0.82, 0.4, true)
    if c.cmp then GameTooltip:AddLine(ns.L("你身上：", "Yours: ") .. GW[c.cmp] .. (c.cmp == "inlist" and (c.eqRank .. "|r") or ""), 1, 1, 1) end
    local how = info.how or it.how   -- 11-26 按实际来源写（点了去哪：ns.BisOpenItem）
    if full then GameTooltip:AddLine((how == "quest" and ns.L("点击：看任务线", "Click: quest chain") or how == "drop" and ns.L("点击：看掉落首领", "Click: boss loot")
        or how == "craft" and ns.L("点击：看配方", "Click: recipe") or ns.L("点击：看来源", "Click: source")) .. ns.L(" · 「前5」看前 5 · Shift 发聊天 · Ctrl 试穿", " - Top: top 5 - Shift: link - Ctrl: try on"), 0.6, 0.6, 0.6, true) end
    GameTooltip:Show()
end
itemClick = function(self)
    local it = self.cell.it
    if not it then return end
    if ns.ItemModClick and ns.ItemModClick(it.id, ns.BisItemName(it.id)) then return end
    ns.BisOpenItem(it.id)
end
wornEnter = function(self)
    local c = self.cell
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    if c.w and GameTooltip.SetInventoryItem then pcall(GameTooltip.SetInventoryItem, GameTooltip, "player", c.w.slot)
    else GameTooltip:AddLine(ns.L("身上这格是空的", "Nothing equipped here"), 0.8, 0.8, 0.8) end
    GameTooltip:AddLine(ns.L("你身上这格 · Shift：发聊天", "Yours - Shift: link"), 0.6, 0.6, 0.6)
    GameTooltip:Show()
end
wornClick = function(self)
    local c = self.cell
    if c.w and IsShiftKeyDown and IsShiftKeyDown() and ChatEdit_InsertLink then ChatEdit_InsertLink(c.w.link) end
end

-- 本格附魔前 3 的几行字（悬停 / 详情共用）
local function topLines(c)
    local out = {}
    for i, e in ipairs(c.es and c.es.top or {}) do
        local inf = enchInfo(e.spell)
        if inf then
            out[#out + 1] = string.format("%d. %s  %s" .. ns.L("（附了魔的人里 %s）", " (%s of enchanted)"), i, enchName(inf), pctTxt(e.pct), pctTxt(e.pctE))
                .. (inf.func and ns.L(" |cff999999功能性|r", " |cff999999utility|r") or "") .. ((c.est == "ok" and c.erank == i) and ns.L("  |cff66ff66你已附|r", "  |cff66ff66yours|r") or "")
        end
    end
    return out
end
local function curEnch(c, i)
    local e = c.es and c.es.top[i or c.show or c.erank or 1]
    return e and enchInfo(e.spell), e
end
-- 身上这件的附魔 ID → 名字：本格前 3 里有就用名字，否则 EnchantData 反查写效果（同一个附魔 ID 几个部位共用）
local function wornEnch(c, id)
    for _, e in ipairs(c.es and c.es.top or {}) do local x = enchInfo(e.spell); if x and x.ench == id then return enchName(x) end end
    local x = enchInfo(tonumber(string.match(ns.EnchantData.d, "\nP(%d+)\t" .. id .. "\t")))
    return x and x.eff or ("#" .. id)
end
-- 11-26 用户「附魔提示说清楚」：推荐附魔全名 + 效果 · 第几名 / 使用率 · 你这件现在附的什么、是不是推荐 · 怎么获得 · 操作
enchTip = function(self, cc)   -- cc：详情面板某一行（看第 show 个附魔）；不给 = 这一格
    -- 12-05 群里报错「BisPage.lua:521: attempt to index local 'c' (a boolean value)」x37：挂成 OnEnter 时第二个参数是暴雪给的 motion（true），不是详情行
    local c = type(cc) == "table" and cc or self.cell
    local T = GameTooltip
    T:SetOwner(self, "ANCHOR_RIGHT")
    local inf, e = curEnch(c)
    if inf then
        local ok = T.SetSpellByID and pcall(T.SetSpellByID, T, inf.spell)
        local f, r = ok and ns.zh and GameTooltipTextLeft1, ns.SpellNameRaw(inf.spell)   -- 原生提示标题里是客户端没汉化的英文附魔名 → 换成中文名
        local x = f and f:GetText()
        if x and (ns.Secret and ns.Secret(x)) then x = nil end
        local a, b = x and r and x:find(r, 1, true)
        if type(a) == "number" and type(b) == "number" then f:SetText(x:sub(1, a - 1) .. enchName(inf) .. x:sub(b + 1)) end
        if not ok or (T:NumLines() or 0) == 0 then T:AddLine(enchName(inf), 1, 1, 1) end
        T:AddLine(" ")
        T:AddLine("|cff33ff99GI|r " .. string.format(ns.L("推荐：%s（%s）· 第 %d 名 %s", "Pick: %s (%s) - #%d %s"), enchName(inf), inf.eff, e.rank, pctTxt(e.pct)), 1, 0.82, 0, true)
        T:AddLine(ns.L("怎么获得：", "How to get: ") .. howText(inf), 1, 0.82, 0.4, true)
        if inf.g then
            T:AddLine(guideSrc(inf), 1, 0.82, 0.4, true)
            if not cc then T:AddLine(string.format(ns.L("怎么做：点击看 %d 步攻略（材料 / 去哪交）", "How: click for the %d-step guide (mats / where)"), #inf.g), 0.4, 0.85, 1, true) end
        end
    else
        T:AddLine(ns.L("附魔", "Enchant"), 1, 0.82, 0)
    end
    if c.es and #c.es.top > 0 then
        T:AddLine("|cff33ff99GI|r " .. ns.L("本格热门附魔（使用率 / 附了魔的人里）", "Popular here (used / of enchanted)"), 1, 0.82, 0)
        for _, l in ipairs(topLines(c)) do T:AddLine(l, 1, 1, 1) end
    end
    local st, id = c.est, c.w and c.w.ench or 0
    if c.view then T:Show(); return end   -- 12-02 查看模式：不和你身上比
    local mine = not c.w and ns.L("这格没穿装备", "nothing equipped") or st == "none" and ns.L("这格没有附魔", "no enchants for this slot")
        or id == 0 and ns.L("没附魔", "not enchanted")
        or wornEnch(c, id) .. (st == "ok" and ns.L("（已是推荐）", " (a pick)") or ns.L("（不是推荐）", " (not a pick)"))
    T:AddLine(ns.L("你身上：", "Yours: ") .. mine, STATE_RGB[st][1], STATE_RGB[st][2], STATE_RGB[st][3], true)
    if inf then
        T:AddLine((cc and ns.L("点击：拍卖行开着直接搜，没开放进聊天框（可复制）", "Click: AH open = search, else into chat to copy") or ns.L("点击：详情（拍卖行开着直接搜）", "Click: details (AH open = search)"))
            .. ns.L(" · Shift：发链接", " - Shift: link"), 0.6, 0.6, 0.6, true)
    end
    T:Show()
end
-- 一个附魔的「动作」：Shift = 链接；拍卖行开着 = 搜；商人配方 = 插旗；返回做了什么（测试用）
local function enchAct(inf)
    if not inf then return nil end
    local id = inf.scroll or inf.recipe or inf.kit
    if IsShiftKeyDown and IsShiftKeyDown() then
        if id and ns.ItemModClick then ns.ItemModClick(id, itemName(id) or enchName(inf)) end
        return "link"
    end
    local nm = itemName(inf.scroll) or itemName(inf.kit) or itemName(inf.recipe) or enchName(inf)
    if ahOpen() then ahSearch(nm); return "ah" end
    -- 11-26 拍卖行没开：名字放进聊天输入框方便复制（可交易成品有物品链接就给链接）；商人 / 声望 / 任务有坐标的顺带插旗
    if inf.vui and ns.ShowOnMap then ns.ShowOnMap(inf.vui, { { inf.vx, inf.vy } }, enchName(inf)) end
    local t = (inf.scroll or inf.kit) and ns.ItemLink and ns.ItemLink(inf.scroll or inf.kit) or nm
    local ok, r = pcall(ChatEdit_InsertLink, t)
    if (ok and r) or pcall(ChatFrame_OpenChat, t) then ns.Print(ns.L("已放进聊天输入框，可复制：", "Put in the chat box, ready to copy: ") .. nm) end
    return "chat"
end
ns._BisEnchAct = enchAct
-- 11-28 用户「每一步都能点击定位」：攻略每步一行可点（EnchantData J 行）：m: 插旗 + 开地图（多点都给 TomTom，按阵营挑）/ z: 只开地图（入口没精确坐标，不插旗）/
--   i: 拍卖行开着直接搜、没开放进聊天框，再点换下一样材料；返回做了什么（测试用）
local function stepGo(st, i)
    local a = st[3] or ""
    local k, body = a:sub(1, 1), a:sub(3)
    if k == "m" then
        local fac = ((UnitFactionGroup and UnitFactionGroup("player")) or ""):sub(1, 1)
        local ui, pts = nil, {}
        for u, x, y, f in body:gmatch("(%d+),([%d.]+),([%d.]+),?(%a*)") do
            if f == "" or f == fac then ui = ui or tonumber(u); pts[#pts + 1] = { tonumber(x), tonumber(y) } end
        end
        if ns.ShowOnMap then ns.ShowOnMap(ui, pts, string.format(ns.L("第 %d 步", "Step %d"), i)) end
        return "map"
    elseif k == "z" then
        local ui = tonumber(body)
        if ui and not (InCombatLockdown and InCombatLockdown()) then
            if OpenWorldMap then pcall(OpenWorldMap, ui)
            elseif WorldMapFrame then
                if not WorldMapFrame:IsShown() and ToggleWorldMap then pcall(ToggleWorldMap) end
                if WorldMapFrame.SetMapID then pcall(WorldMapFrame.SetMapID, WorldMapFrame, ui) end
            end
        end
        return "zone"
    elseif k == "i" then
        local ids = {}
        for id in body:gmatch("%d+") do ids[#ids + 1] = tonumber(id) end
        if #ids == 0 then return nil end
        st.k = (st.k or 0) % #ids + 1
        local id = ids[st.k]
        local nm = itemName(id) or ("#" .. id)
        if ahOpen() then ahSearch(nm); return "ah" end
        local t = ns.ItemLink and ns.ItemLink(id) or nm
        local ok, r = pcall(ChatEdit_InsertLink, t)
        if not (ok and r) then pcall(ChatFrame_OpenChat, t) end
        return "chat"
    end
end
ns._BisStepGo = stepGo
local MAP_IC, COIN_IC = " |TInterface\\Icons\\INV_Misc_Map_01:14:14|t", " |TInterface\\Icons\\INV_Misc_Coin_01:14:14|t"
local STEP_IC = { m = MAP_IC, z = MAP_IC, i = COIN_IC }
-- 11-28 用户「走之前带上，去AH买啥提醒玩家」：「出发前带上」一行 —— 每样材料「有几个 / 要几个」（背包 + 银行），够了绿、不够红；
--   拍卖行能买的写「拍卖行买」、拾取绑定的写「自己打」；要金币的看身上钱够不够。点这一行 = 拍卖行开着搜还缺的那样（再点换下一样），没开放进聊天框
local function haveN(id)
    local f = (C_Item and C_Item.GetItemCount) or GetItemCount
    local ok, n = pcall(f, id, true)
    return ok and tonumber(n) or 0
end
local function packRow(inf)
    local g = inf.g
    if not (g and g.need and #g.need > 0) then return nil end
    local ah, farm, miss = {}, {}, {}
    for _, nd in ipairs(g.need) do
        local have = haveN(nd[1])
        local ok = have >= nd[2]
        local t = (ok and "|cff33ff33" or "|cffff5040") .. ns.BisItemName(nd[1]) .. " " .. math.min(have, nd[2]) .. "/" .. nd[2] .. "|r"
        if nd[3] then ah[#ah + 1] = t; if not ok then miss[#miss + 1] = nd[1] end else farm[#farm + 1] = t end
    end
    local parts = {}
    if #ah > 0 then parts[#parts + 1] = ns.L("拍卖行买 ", "AH: ") .. table.concat(ah, ns.L("、", ", ")) end
    if #farm > 0 then parts[#parts + 1] = ns.L("自己打 ", "Farm: ") .. table.concat(farm, ns.L("、", ", ")) end
    if (g.gold or 0) > 0 then
        local m = (GetMoney and GetMoney() or 0) >= g.gold * 10000
        parts[#parts + 1] = (m and "|cff33ff33" or "|cffff5040") .. ns.L("身上带 ", "Carry ") .. g.gold .. ns.L(" 金", "g") .. "|r"
    end
    local st = { "i:" .. table.concat(#miss > 0 and miss or {}, ",") }
    local full = "|cffffd100" .. ns.L("出发前带上：", "Before you go: ") .. "|r" .. table.concat(parts, ns.L("；", "; "))
    return { t = full .. (#miss > 0 and COIN_IC or ""), full = full,
        click = #miss > 0 and function() stepGo(st, 0) end or nil,
        tip = #miss > 0 and ns.L("点击：拍卖行开着直接搜还缺的那样，再点换下一样；没开放进聊天框（数量算背包 + 银行）", "Click: search the AH for what you still lack (bags + bank counted)")
            or ns.L("能在拍卖行买的都齐了（数量算背包 + 银行）", "All AH mats in hand (bags + bank)") }
end
ns._BisPackRow = packRow
local function guideRows(inf)
    local out, pk = {}, packRow(inf)
    if pk then out[1] = pk end
    for i, st in ipairs(inf.g or {}) do
        local k = (st[3] or ""):sub(1, 1)
        local full = i .. ". " .. ns.L(st[1], st[2])
        out[#out + 1] = { t = full .. (STEP_IC[k] or ""), click = STEP_IC[k] and function() stepGo(st, i) end or nil, full = full,
            tip = k == "m" and ns.L("点击：在地图上标出来（装了 TomTom 每个点都打）", "Click: pin it on the map (TomTom gets every point)")
                or k == "z" and ns.L("点击：打开这张地图（入口没有精确坐标，不插旗）", "Click: open this map (no exact coords, no pin)")
                or k == "i" and ns.L("点击：拍卖行开着直接搜，没开放进聊天框；再点换下一样材料", "Click: AH open = search, else into chat; click again for the next mat") or nil }
    end
    return out
end
ns._BisGuideRows = guideRows
local function detail(c)
    local spec = (ns.GearPage or {}).curTop or {}
    local es = enchSpec(spec.full or "")
    local rows, lines = {}, topLines(c)
    for i, e in ipairs(c.es and c.es.top or {}) do
        local inf = enchInfo(e.spell)
        if inf then
            rows[#rows + 1] = { ic = enchIcon(inf), t = lines[#rows + 1], s = inf.eff .. " · " .. howShort(inf), data = inf,
                enter = function(self) enchTip(self, { es = c.es, est = c.est, erank = c.erank, show = i, key = c.key, w = c.w, view = c.view }) end,
                click = function(self) enchAct(rawget(self, "giData")) end }
        end
    end
    local inf = curEnch(c, 1)
    -- 11-26 用户截图「UI」：说明分行（公式 / 成品各一行），操作提示灰字单独一行；框高跟着说明长（BisTop pop）
    -- 11-27 有攻略的（秘药）：怎么获得 + 来源 + 「怎么做」逐步（材料 / 哪能买 / 去哪交），有坐标的点一行顺带插旗
    -- 11-28 用户「每一步都能点击定位」：「怎么做」每步单独一行可点（guideRows → BisPop steps），操作提示挪到最底下
    local gd = inf and inf.g and ("\n" .. guideSrc(inf) .. "\n|cffffd100" .. ns.L("怎么做（每一步都能点）", "How to make it (click a step)") .. "|r") or ""
    local hint = inf and ("|cff8c8c8c" .. ns.L("点上面的附魔行：拍卖行开着直接搜，没开放进聊天框（可复制）· Shift 发链接", "Click an enchant row: AH open = search, else into chat - Shift: link")
        .. (inf.g and ns.L("\n点一步：地图图标 = 插旗 / 开地图，金币图标 = 拍卖行搜材料", "\nClick a step: map icon = pin / open map, coin = search the AH") or "") .. "|r")
    local note = inf and ("|cffffd100" .. ns.L("第 1 名怎么获得", "How to get #1") .. "|r\n" .. (howText(inf):gsub(ns.L("；", "; "), "\n")) .. gd
        .. (inf.g and "" or ("\n" .. hint)))
        or ns.L("本格少有人附魔：没有一个附魔 ≥10 人在用", "Rarely enchanted: no enchant with 10+ players")
    local f = ns.BisPop(string.format(ns.L("附魔 · %s（%s，%d 人）", "Enchants - %s (%s, %d players)"), ns.L(ns.TD(SC[CK[c.key]] or ""), c.key),
        ns.L(spec.zh or "", (spec.full or ""):match("/(.+)$") or ""), es and es.n or 0), rows, note, inf and inf.g and guideRows(inf) or nil, inf and inf.g and hint or nil)
    f:ClearAllPoints()
    if c.side == "L" then f:SetPoint("TOPRIGHT", c.en, "BOTTOMRIGHT", 0, -2) else f:SetPoint("TOPLEFT", c.en, "BOTTOMLEFT", 0, -2) end
    return f
end
ns._BisEnchDetail = detail
enchClick = function(self)
    local c = self.cell
    if c.est == "none" then return end
    local inf = curEnch(c)
    if (IsShiftKeyDown and IsShiftKeyDown()) or ahOpen() then return enchAct(inf) end
    return detail(c)
end

-- ---------- 汇总 ----------
local function summary(list)
    local n, done, z, ok, miss, cold = 0, 0, 0, 0, 0, 0
    for _, c in ipairs(list) do
        if c.it then n = n + 1; if c.cmp == "worn" then done = done + 1 end end
        if c.est ~= "none" and c.es and #c.es.top > 0 then z = z + 1 end
        if c.est == "ok" then ok = ok + 1 elseif c.est == "miss" then miss = miss + 1 elseif c.est == "cold" then cold = cold + 1 end
    end
    return n, done, z, ok, miss, cold
end
ns._BisSummary = summary

sumEnter = function(self)
    GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
    GameTooltip:AddLine(ns.L("每格对照（你身上 vs 60 级 BiS）", "Per slot (you vs Lv60 BiS)"), 1, 0.82, 0)
    for _, c in ipairs(cells) do
        if c.it or c.est ~= "none" then
            local k = c.cmp or (c.it and "up")
            GameTooltip:AddDoubleLine(ns.L(ns.TD(SC[CK[c.key]] or ""), c.key) .. (c.key:find("2", 1, true) and " 2" or ""),
                (GW[k] or "-") .. (k == "inlist" and (c.eqRank .. "|r") or "") .. (GW[c.est] and (" · " .. GW[c.est]) or ""), 1, 1, 1, 1, 1, 1)
        end
    end
    GameTooltip:Show()
end

function ns.Bis60Render(gp, tgt)
    local cls = ns.MyClass()
    local full, auto = chosen(cls)
    local vw = V and ns.BisViewSum and ns.BisSpecRaw(V.full, V.phase) and V or nil
    if vw then cls, full, auto = vw.cls, vw.full, false end
    local ph = (vw and vw.phase) or (ns.BisPhase and ns.BisPhase()) or "S"
    local isPre = ph == "P"
    local cur = full and ns.BisSpecRaw(full, ph)
    if not cur or not gp or not gp.page then return false end
    build(gp)
    local es = enchSpec(full)
    gp.gearFrame:Hide(); if gp.specBtn then gp.specBtn:Hide() end
    F:Show(); F.spec:Show()
    -- 11-26 用户「60级这些选项就可以没有了」：自己 60 级，收起「目标等级 - 60 + / 当前等级 / +5 / +10 / 60 级」一行（gp.row）→ 框上移 22，汇总行右边让出专精按钮；
    --   不到 60 级（角标点进来的）留着这一行，好回到自己的等级
    local cmp = ((UnitLevel and UnitLevel("player")) or 0) >= (ns.BisData.lv or 60)
    gp.bisCompact = cmp
    for _, o in ipairs(gp.row or {}) do if cmp then o:Hide() else o:Show() end end
    F:ClearAllPoints(); F:SetPoint("TOPLEFT", 4, cmp and -50 or -72); F:SetHeight(cmp and 418 or 396)
    -- 12-02 「发到聊天」挂汇总行右边：60 级挂专精下拉左边，不到 60 级挂框右上角；查看模式再加「回到我自己」（_BisSend 的 BisViewSum）
    F.share:ClearAllPoints()
    if cmp then F.share:SetPoint("RIGHT", F.spec, "LEFT", -4, 0) else F.share:SetPoint("TOPRIGHT", F, "TOPRIGHT", -4, -1) end
    F.sum:SetPoint("RIGHT", F.share, "LEFT", -6, 0)   -- 子插件不在时按钮藏着，位置照留
    if gp.hint then gp.hint:SetPoint("RIGHT", F.spec, "LEFT", -8, 0) end   -- 11-26 用户截图：专精下拉（比「天赋」按钮宽）压住了「= 你现在…」
    if F.spec.SetFrameLevel and F.GetFrameLevel then F.spec:SetFrameLevel((F:GetFrameLevel() or 1) + 5) end
    local sub = rawget(gp.page, "_sub")   -- 页面标题旁的说明（ns.PageHeader 建的）：60 视图换成 GearInsight 品牌色标题，回 < 60 级还原
    if sub then
        if not rawget(F, "giSubOrig") then rawset(F, "giSubOrig", sub:GetText() or "") end
        sub:SetText("|cff33ff99GearInsight|r " .. (isPre
            and ns.L("60 级开荒前 BiS（wowtbc.gg 推荐 · 各部位前5）", "Lv60 Pre-Raid BiS (wowtbc.gg · Top 5/slot)")
            or ns.L("60 级 BiS（海山总BOSS前20实测 · 团本优先 · 各部位前5）", "Lv60 BiS (Hyjal Top 20 · Raid Priority · Top 5/slot)")))
    end
    gp.curTop, gp.curLv, gp.curSpec, gp.curAlts = cur, tgt, nil, {}
    local picks = ns.BisPicks(cur, cls)
    if vw and vw.items then   -- 分享的那套：每格就是发送人页面上的那件
        picks = {}
        for k, id in pairs(vw.items) do picks[k] = ns.BisCurItem(cls, { id = id }, CK[k]) end
    end
    local mainTwo = picks.main and (picks.main.two or (ns.BisItemInfo(picks.main.id) or {}).two)
    for _, c in ipairs(cells) do
        c.offTwo = (c.key == "off" and mainTwo and not picks.off) or nil
        fillCell(c, picks[c.key], cur, es, vw)
    end
    local n, done, z, ok, miss, cold = summary(cells)
    F.sum:SetText("|cff33ff99GI|r " .. string.format(ns.L("已毕业 |cffffffff%d/%d|r 格 · 附魔 |cffffffff%d/%d|r", "Done |cffffffff%d/%d|r - enchants |cffffffff%d/%d|r"), done, n, ok, z)
        .. (miss > 0 and string.format(ns.L(" · |cffff4040缺附魔 %d 格|r", " · |cffff4040%d missing|r"), miss) or "")
        .. (cold > 0 and string.format(ns.L(" · |cffffd100附魔不是热门 %d 格|r", " · |cffffd100%d not popular|r"), cold) or "")
        .. ns.L("（悬停看明细）", " (hover)"))
    F.sumHit:SetScript("OnEnter", sumEnter)
    local B, E = ns.BisData or {}, ns.EnchantData or {}
    -- 12-28 团本毕业 = WCL 海山总BOSS DPS 前20实测（同部位更高强度团本/T1装优先置顶）；开荒前 = wowtbc.gg pre-raid
    F.src:SetText(string.format(isPre
        and ns.L("装备：wowtbc.gg 开荒前推荐 · 附魔：海山前20实测 %s %d 人 · %s", "Gear: wowtbc.gg pre-raid - enchants: Hyjal Top 20 %s %d players - %s")
        or ns.L("数据：WCL 海山总BOSS DPS 前20实测（%s %d 人）· 团本优先 · %s", "Data: WCL Hyjal Top 20 Boss DPS (%s %d players) - Raid Priority - %s"),
        ns.L(cur.zh, (cur.full or ""):match("/(.+)$") or ""), cur.n or 0, B.date or ""))
    -- 11-26 用户截图「UI」：「专精：野兽控制 · 185 人（自动）▼」比按钮宽，▼ 跑到框外 → 去掉前缀、人数和「自动」写紧凑
    F.spec:SetText(ns.L(cur.zh or "", SPEC_EN[cur.zh] or (full:match("/(.+)$") or "")) .. " · " .. (ns.BisPhase() == "P" and ns.L("开荒前", "pre") or ns.L("毕业", "BiS"))
        .. (auto and ns.L(" · 自动", " · auto") or "") .. " ▼")
    if ns.BisViewSum then ns.BisViewSum(F, vw, cls, cur, n) end   -- 查看模式：汇总行「正在看 / XX 分享的」+ 专精按钮 + 「回到我自己」（不是查看模式：收起「回到我自己」）
    if F.model then
        pcall(F.model.SetUnit, F.model, "player")
        if F.model.TryOn then
            if F.model.Dress then pcall(F.model.Dress, F.model) end
            for _, it in pairs(picks) do if type(it) == "table" and it.id then pcall(F.model.TryOn, F.model, "item:" .. it.id) end end
        end
    end
    -- 12-16 GI-478 属性对比（BisStat.lua，HOLD 没进包 = 没有这个函数，什么都不做）
    if ns.BisStatRender then pcall(ns.BisStatRender, F, cells, full, vw) end
    return true
end

function ns.Bis60Hide(gp)
    if not F then return end
    F:Hide(); F.spec:Hide()
    local m = ns._PopMenu
    if m and m.t:GetText() == ns.L("按哪个专精看 60 级 BiS", "Which spec's Lv60 BiS") then m:Hide() end
    local sub = gp and gp.page and rawget(gp.page, "_sub")
    if sub and rawget(F, "giSubOrig") then sub:SetText(rawget(F, "giSubOrig")) end
    if gp and gp.gearFrame then gp.gearFrame:Show() end
    for _, o in ipairs(gp and gp.row or {}) do o:Show() end
    if gp and gp.hint and gp.specBtn then gp.hint:SetPoint("RIGHT", gp.specBtn, "LEFT", -8, 0) end
end

-- 11-26 用户「角色面板 / 物品上的推荐角标点击 → 打开 60 级 BiS 页面并定位到这个部位」（BisCorner.lua 调）：
--   推荐装备页切到 60 级 BiS 视图（不到 60 级把目标等级定到 60，页上「当前等级」恢复跟随），这一格 BiS 图标高亮 + 金边；
--   返回 "bispage"；没打开（没 BisData / 这个专精没数据 → 页面是老纸娃娃）→ nil，角标照旧走老的指引
function ns.BisOpenSlot(key)
    local B, db = ns.BisData, ns.db
    if not (B and db and ns.OpenPage) then return nil end
    db.ui = db.ui or {}
    local lv = B.lv or 60
    db.ui.gearTgt = ((UnitLevel and UnitLevel("player")) or 0) < lv and lv or nil
    ns.OpenPage("gear")
    if ns.RefreshGearPage then ns.RefreshGearPage() end
    if not (F and F:IsShown() and cells) then return nil end
    for _, c in ipairs(cells) do
        if c.key == key then c.bis:LockHighlight(); border(c.bis, 1, 0.82, 0) else c.bis:UnlockHighlight() end
    end
    return "bispage"
end

ns._bisReady = true
