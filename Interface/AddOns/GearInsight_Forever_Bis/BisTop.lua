-- 60 级 BiS「前5」小面板 + 装备页 + 附魔详情（11-25 从 _Plan 的 PagePlan.lua 搬来：只给 60 级用，搬进按需加载的 _Bis，_Plan / 合并包少一截）
-- 用户截图「不要这样列出来，是旁边加个按钮是看前5，然后点击装备可以打开一个装备页，展示当前BOSS和掉落装备视图」：
--   「前5」= 这个小面板（图标 · 品质色名字 / 使用率 · 人数 · 来源；悬停物品提示，Shift 发聊天 / Ctrl 试穿，ESC 关）。
--   点装备 = 装备页：副本 → 掉落页定位到首领并高亮这件（ns.LootShowItem）；任务 → 副本任务链定位到那条任务（ns.DQOpenForItem）；
--   制造 → 专业页配方库定位到配方（ns.ProfOpenRecipe）；找不到 / 声望 / 野外 / 商人 → 这个面板换成「这件 + 来源说明」
--   11-26 任务奖励件不是副本任务 → 这个面板换成「这件 + 完整任务线」（11-27 起在按需加载的 _BisChain：ns.BisShowChain + QuestChainData.lua）
--   11-26 用户截图密林头盔「点了跳副本任务页」：任务件有任务线就一律先看任务线（副本任务页改成面板底下的「在副本任务页查看」）；
--     任务线里点某一环 → 地图上标出接任务的人（ns.ShowOnMap，同副本任务页），没坐标的环灰着不能点
--   11-25 附魔详情（BisPage.lua 点附魔小格）也用这一个面板：一个面板三种内容，⛔ 别再加框体
-- ⛔ 这里的文件都晚于主插件 / _Plan 加载：文件头一律 ns = _G.GearInsightForever or ns；_Plan 的局部函数经 ns.BisItemInfo / ns.BisCurItem /
--   ns.BisCuratedName / ns.BisStatText / ns.BisSrcText 拿（PagePlan.lua 导出）
local _, ns = ...; ns = _G.GearInsightForever or ns

local QCOLOR = { q1 = "ffffff", q2 = "1eff00", q3 = "0070dd", q4 = "a335ee", q5 = "ff8000" }
local CUR_KEYS = { head = "head", neck = "neck", shoulder = "shoulder", back = "back", chest = "chest", wrist = "wrist", hands = "hands",
    waist = "waist", legs = "legs", feet = "feet", finger1 = "finger", finger2 = "finger", trinket1 = "trinket", trinket2 = "trinket",
    main = "main", off = "off", ranged = "ranged" }
local SLOT_CN = { head = "头部", neck = "颈部", shoulder = "肩部", back = "背部", chest = "胸部", wrist = "手腕", hands = "手",
    waist = "腰部", legs = "腿部", feet = "脚", finger = "手指", trinket = "饰品", main = "武器", off = "副手", ranged = "远程" }
ns.BisCurKeys, ns.BisSlotCn, ns.BisQColor = CUR_KEYS, SLOT_CN, QCOLOR

-- 11-26 用户截图「翻译和乱码都解决掉」（前 5 第 2 名 #252605、第 3 名英文 Dinofrill Casque）：BiS 物品名统一走 ns.BisItemName(id)
--   （前 5 / 装备页 / 任务线标题；BisPage 格子 / 提示也请调它）。先照旧 ns.BisCuratedName（BisData 中文名 → 客户端名 → 装备池），
--   它给不出中文（#ID / 客户端没缓存时的英文）→ 制造表 gearCraft（原来漏查）→ 向服务器要、先显示「读取中…」，
--   GET_ITEM_INFO_RECEIVED / ITEM_DATA_LOAD_RESULT 回来原地换掉面板里这件的「读取中…」。⛔ 不再显示「#ID」；服务器说没有才退英文名。
--   ⛔ 省内存（_Bis 预算 170 KB）：不缓存、事件框要等时才建
local bisPop
local nmWait, nmEv = {}   -- id → 1 等服务器 / 2 服务器说没有
local function arrived(id)
    local f, ld = bisPop, ns.L("读取中…", "Loading…")
    if ns.BisPageNameArrived then pcall(ns.BisPageNameArrived, id) end   -- 12-16 用户截图「读取中都优化好」：BiS 页格子也原地换名（BisPage.lua）
    if not (f and f:IsShown()) then return end
    local nm, hit = ns.BisItemName(id), false
    local function sub(fs)
        local t = fs:GetText() or ""
        local p = string.find(t, ld, 1, true)
        if p then fs:SetText(t:sub(1, p - 1) .. nm .. t:sub(p + #ld)) end
    end
    for _, r in ipairs(f.rows) do
        if r:IsShown() and r.id == id then sub(r.t); r.nm = nm; hit = true end
    end
    if hit then sub(f.title) end
    for _, b in ipairs(rawget(f, "giSteps") or {}) do if b:IsShown() then sub(b.fs) end end
end
function ns.BisItemName(id)
    local nm, en = ns.BisCuratedName({ id = id }), (ns.BisItemInfo(id) or {}).nEn or ""
    if nm:sub(1, 1) ~= "#" and (nm ~= en or ns.L("z", "e") == "e" or nm == ns.ItemNameRaw(id)) then return nm end   -- 英文界面 / 客户端自己给的英文名照用
    local gc = ns.Data.gearCraft
    for _, g in ipairs(gc and gc.items or {}) do if g.id == id and (g.n or "") ~= "" then return ns.ItemNm(g) end end
    if nmWait[id] == 2 then return en ~= "" and en or ns.L("未知物品", "Unknown item") end
    if not nmWait[id] then
        nmWait[id] = 1
        if C_Item and C_Item.RequestLoadItemDataByID then pcall(C_Item.RequestLoadItemDataByID, id) end
        if not nmEv and CreateFrame then
            nmEv = CreateFrame("Frame")
            pcall(nmEv.RegisterEvent, nmEv, "GET_ITEM_INFO_RECEIVED"); pcall(nmEv.RegisterEvent, nmEv, "ITEM_DATA_LOAD_RESULT")
            nmEv:SetScript("OnEvent", function(_, _, iid, ok)
                if nmWait[iid] ~= 1 then return end
                nmWait[iid] = ok == false and 2 or nil
                pcall(arrived, iid)
            end)
        end
    end
    return ns.L("读取中…", "Loading…")
end
local function tipHide() GameTooltip:Hide() end
-- 行上的自定义回调 / 数据用 rawget 取（框体表上没有的键别走元表）
local function rowEnter(self)
    local fn = rawget(self, "giEnter")
    if fn then return fn(self) end
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    pcall(GameTooltip.SetItemByID, GameTooltip, self.id)
    local qc = (ns.BisItemInfo(self.id) or {}).how == "quest"   -- 任务件一律先开任务线面板（11-27 数据在 _BisChain，悬停不为它加载）
    local tp = rawget(self, "giTip")   -- 11-28 强度分 / 并列 / 更强（少人有）的口径
    if tp then GameTooltip:AddLine(tp, 0.8, 0.8, 0.8, true) end
    GameTooltip:AddLine((qc and ns.L("点击：看任务线", "Click: quest chain") or ns.L("点击：打开装备页", "Click: item page"))
        .. ns.L(" · Shift + 点击：发到聊天框 · Ctrl + 点击：试穿", " - Shift-click: link - Ctrl-click: try on"), 0.6, 0.6, 0.6, true)
    GameTooltip:Show()
end
local function rowClick(self)
    local fn = rawget(self, "giClick")
    if fn then return fn(self) end
    if not (ns.ItemModClick and ns.ItemModClick(self.id, self.nm)) then ns.BisOpenItem(self.id) end
end
-- rows = { { id 物品（物品行）| ic 图标, t 第一行, s 第二行, enter / click 自定义（附魔行）}… 最多 5 行 }；note = 底下的说明（nil = 不显示）
-- 11-28 用户「每一步都能点击定位」：steps = { { t 文字, click, tip }… } 接在 note 下面，每步一行可点（高亮 + 悬停提示）；tail = 最底下的灰字
local function stepEnter(self)
    local st = rawget(self, "giStep")
    if not (st and (st.tip or st.full)) then return end
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    if st.full then GameTooltip:AddLine(st.full, 1, 1, 1, true) end   -- 11-28 用户「TOOLTIP 补全」：悬停先给这一步全文，再说点了做什么
    if st.tip then GameTooltip:AddLine(st.tip, st.full and 0.4 or 1, st.full and 0.85 or 1, 1, true) end
    GameTooltip:Show()
end
local function stepClick(self)
    local st = rawget(self, "giStep")
    if st and st.click then st.click() end
end
local function pop(title, rows, note, steps, tail)
    local f = bisPop
    if not f then
        local gp = ns.GearPage or {}
        f = CreateFrame("Frame", "GearInsightForeverBisTop", gp.page or UIParent, BackdropTemplateMixin and "BackdropTemplate" or nil)
        f:SetSize(400, 214); f:SetFrameStrata("DIALOG"); f:EnableMouse(true); f:SetClampedToScreen(true)
        if f.SetBackdrop then
            f:SetBackdrop({ bgFile = "Interface\\Tooltips\\UI-Tooltip-Background", edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
                edgeSize = 14, insets = { left = 3, right = 3, top = 3, bottom = 3 } })
            f:SetBackdropColor(0.04, 0.04, 0.07, 0.97)
        end
        f.title = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        f.title:SetPoint("TOPLEFT", 12, -10); f.title:SetPoint("RIGHT", -30, 0); f.title:SetJustifyH("LEFT")
        local close = CreateFrame("Button", nil, f, "UIPanelCloseButton")
        close:SetPoint("TOPRIGHT", 0, 0); close:SetScript("OnClick", function() f:Hide() end)
        f.note = f:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
        f.note:SetJustifyH("LEFT"); f.note:SetJustifyV("TOP"); if f.note.SetSpacing then f.note:SetSpacing(3) end
        f.rows = {}
        for i = 1, 5 do
            local r = CreateFrame("Button", nil, f)
            r:SetPoint("TOPLEFT", 10, -44 - (i - 1) * 32); r:SetPoint("RIGHT", -10, 0); r:SetHeight(30)
            r.ic = r:CreateTexture(nil, "ARTWORK"); r.ic:SetSize(26, 26); r.ic:SetPoint("LEFT"); r.ic:SetTexCoord(0.07, 0.93, 0.07, 0.93)
            r.t = r:CreateFontString(nil, "OVERLAY", "GameFontHighlight"); r.t:SetPoint("TOPLEFT", 32, -1)
            r.s = r:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall"); r.s:SetPoint("BOTTOMLEFT", 32, 1)
            for _, fs in ipairs({ r.t, r.s }) do fs:SetPoint("RIGHT", 0, 0); fs:SetWordWrap(false); fs:SetJustifyH("LEFT") end
            local hl = r:CreateTexture(nil, "HIGHLIGHT"); hl:SetAllPoints(); hl:SetColorTexture(1, 1, 1, 0.08)
            r:SetScript("OnEnter", rowEnter); r:SetScript("OnLeave", tipHide); r:SetScript("OnClick", rowClick)
            f.rows[i] = r
        end
        if UISpecialFrames then table.insert(UISpecialFrames, "GearInsightForeverBisTop") end
        bisPop = f
    end
    f.title:SetText(title)
    f:SetWidth(400)
    if ns.BisChainHide then ns.BisChainHide() end   -- 任务线区（_BisChain 的 ns.BisShowChain）只在任务线内容时显示
    local n = 0
    for i, r in ipairs(f.rows) do
        local e = rows[i]
        r:SetShown(e ~= nil)
        if e then
            n = i
            r.ic:SetTexture(e.ic or "Interface\\Icons\\inv_misc_questionmark")
            r.t:SetText(e.t or ""); r.s:SetText(e.s or "")
            r.id, r.nm = e.id, e.nm
            rawset(r, "giEnter", e.enter); rawset(r, "giClick", e.click); rawset(r, "giData", e.data); rawset(r, "giTip", e.tip)
        end
    end
    f.note:ClearAllPoints(); f.note:SetPoint("TOPLEFT", 14, -44 - n * 32 - 8); f.note:SetPoint("RIGHT", -14, 0)
    f.note:SetText(note or ""); f.note:SetShown(note ~= nil)
    -- 11-26 用户截图「UI」：说明有几行就留几行高（原来写死 70，长说明掉到框外）
    local nh = note and math.max(40, math.ceil((f.note.GetStringHeight and f.note:GetStringHeight()) or 0) + 26) or 14
    local y = 44 + n * 32 + (steps and math.ceil((f.note.GetStringHeight and f.note:GetStringHeight()) or 0) + 12 or nh)
    local sb = rawget(f, "giSteps") or {}; rawset(f, "giSteps", sb)   -- 框体表上没有的键别走元表（同 rowEnter）
    for i = 1, math.max(#sb, steps and #steps or 0) do
        local st, b = steps and steps[i], sb[i]
        if st and not b then
            b = CreateFrame("Button", nil, f); sb[i] = b
            b.fs = b:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
            b.fs:SetPoint("TOPLEFT", 4, -2); b.fs:SetJustifyH("LEFT"); b.fs:SetJustifyV("TOP"); b.fs:SetWordWrap(true)
            local hl = b:CreateTexture(nil, "HIGHLIGHT"); hl:SetAllPoints(); hl:SetColorTexture(1, 0.82, 0, 0.12)
            b:SetScript("OnEnter", stepEnter); b:SetScript("OnLeave", tipHide); b:SetScript("OnClick", stepClick)
        end
        if b then
            b:SetShown(st ~= nil)
            if st then
                b:ClearAllPoints(); b:SetPoint("TOPLEFT", 10, -y); b:SetPoint("RIGHT", -10, 0)
                b.fs:SetWidth((f:GetWidth() or 400) - 28); b.fs:SetText(st.t or ""); rawset(b, "giStep", st)
                local h = math.ceil((b.fs.GetStringHeight and b.fs:GetStringHeight()) or 14) + 5
                b:SetHeight(h); y = y + h
            end
        end
    end
    if not rawget(f, "tail") then
        rawset(f, "tail", f:CreateFontString(nil, "OVERLAY", "GameFontHighlight")); f.tail:SetJustifyH("LEFT"); f.tail:SetJustifyV("TOP")
    end
    f.tail:ClearAllPoints(); f.tail:SetPoint("TOPLEFT", 14, -(y + 4)); f.tail:SetWidth((f:GetWidth() or 400) - 28); f.tail:SetWordWrap(true)
    f.tail:SetText(tail or ""); f.tail:SetShown(steps ~= nil and tail ~= nil)
    if steps then nh = y - 44 - n * 32 + (tail and math.ceil((f.tail.GetStringHeight and f.tail:GetStringHeight()) or 0) + 18 or 10) end
    f:SetHeight(math.max(120, 44 + n * 32 + nh))
    f:Show()
    return f
end
ns.BisPop = pop
ns._BisPopFrame = function() return bisPop end   -- 测试用

-- 11-28 强度分（scripts/gi_forever_bis_wcl.py score_slots；EnchantData.lua 的 C 行和 BisData.lua S 行同格同顺序逐件对齐）：
--   专精 + 格 + 物品 ID（S 行里那件或它的对等件）→ 分（nil = 不打分：饰品 / 圣物 / 查不到属性）, 套装（nil = 不是套装件；"" = 套装效果未计入；"6" = 已含套装效果、按通常凑 6 件算）
--   第一次用到某专精才拆（_Plan 全加载余量只剩 0.75 KB：bisView 不记第几件，这里按 ID 在 S 行里找位置）
--   11-28 第二版：用户拍板「强度最高的算 BiS」—— S 行顺序本身就是强度顺序（第 1 名 = 分最高），这里只给显示用的分数 / 套装说明
local scC = {}
local function dLine(d, prefix)
    local p = type(d) == "string" and string.find(d, "\n" .. prefix, 1, true)
    return p and d:sub(p + 1, (string.find(d, "\n", p + 1, true) or #d + 1) - 1) or ""
end
function ns.BisScore(full, key, id)
    local c = full and scC[full]
    if not c and full then
        c = {}
        local sl = dLine(ns.BisData and ns.BisData.d, "S\t" .. full .. "\t")
        for k, body in string.gmatch(dLine(ns.EnchantData and ns.EnchantData.d, "C\t" .. full .. "\t"), "\t(%a+)=([^\t]*)") do
            local t, v = {}, {}
            for x in string.gmatch(body .. ",", "([^,]*),") do v[#v + 1] = x end
            local i = 0
            for a, o in string.gmatch(string.match(sl, "\t" .. k .. "=([^\t]*)") or "", "(%d+),%d+%a*:?(%d*)") do
                i = i + 1
                t[tonumber(a)] = v[i]
                if o ~= "" then t[tonumber(o)] = v[i] end
            end
            c[k] = t
        end
        scC[full] = c
    end
    local v = c and c[key] and c[key][id]
    if not v then return nil end
    return tonumber(string.match(v, "^%d+")), string.match(v, "s(%d*)")
end
-- 一件的标记（前 5 第一行 / BiS 页悬停共用）：「强度 92 · 并列 · 套装件（含套装效果，按通常凑 6 件算）」+ 悬停口径（三端同一套文案，网站 / 小程序见 forever_xp / bis60_core）
function ns.BisMarks(e, key, full)
    full = full or ((ns.GearPage or {}).curTop or {}).full
    local sc, set = ns.BisScore(full, key, e.id)
    local p = {}
    if sc then p[#p + 1] = string.format(ns.L("强度 %d", "score %d"), sc) end
    if e.tie then p[#p + 1] = ns.L("并列", "tie") end
    if set then p[#p + 1] = set ~= "" and string.format(ns.L("套装件（含套装效果，按通常凑 %s 件算）", "set piece (set bonus included, %s pieces)"), set)
        or ns.L("套装件（套装效果未计入）", "set piece (set bonus not counted)") end
    if e.src == "curated" then   -- 12-16 装备换外网推荐：口径说明跟着换（原来那段 WCL 按人数排已经不对）
        return table.concat(p, " · "), ns.L("名次按外网推荐（wowtbc.gg）；强度 = 本专精属性权重分（本格最高 100；套装件含套装属性奖励；特效不计；饰品 / 圣物不打分）",
            "Ranked by wowtbc.gg; score = this spec's stat weights (best = 100; set bonuses included; procs not counted; trinkets / relics unscored)")
    end
    return table.concat(p, " · "), ns.L("按人数排（WCL 团本排行里穿这件的人数），同人数按强度；强度 = 本专精属性权重分（本格最高 100；套装件含套装属性奖励；特效不计；饰品 / 圣物不打分）；"
        .. "团本件强度不低于第 1 名时排第 1（远程栏除外）",
        "Ranked by players on WCL raid rankings, ties by score; score = this spec's stat weights (best = 100; set bonuses included; procs not counted; trinkets / relics unscored); "
        .. "a raid item scoring at least #1 moves to #1 (except ranged)")
end
-- 12-16 用户截图「字太多了，就留关键信息」「这里没用的字都隐藏」：BiS 页 / 前 5 悬停默认精简（名次 · 来源 · 你身上），
--   强度 / 口径说明 / 点击操作提示收进设置「推荐装备 → 悬停显示详细说明」（ns.db.ui.bisTipFull：nil = 精简，true = 详细）
function ns.BisTipFull() return ns.db and ns.db.ui and ns.db.ui.bisTipFull == true or false end
-- 物品行（前 5 / 装备页共用）
local function itemRow(e, key)
    local it, info = ns.BisCurItem(ns.MyClass(), e, key), ns.BisItemInfo(e.id) or {}
    local ic = (it.i and it.i ~= "") and it.i or info.i
    local nm = ns.BisItemName(e.id)
    local mk, tip = "", nil
    if key and e.rank then mk, tip = ns.BisMarks(e, key); if not ns.BisTipFull() then tip = nil end end
    return { id = e.id, nm = nm, tip = tip,
        ic = (ic and ic ~= "") and ("Interface\\Icons\\" .. ic) or (C_Item and C_Item.GetItemIconByID and C_Item.GetItemIconByID(e.id)) or nil,
        t = "|cff" .. (QCOLOR[it.q or info.q] or "ffffff") .. (e.rank and (e.rank .. ". ") or "") .. nm .. "|r" .. (mk ~= "" and ("  |cffd8c79a" .. mk .. "|r") or ""),
        s = (e.cnt and (ns.BisStatText(e) .. " · ") or "") .. ns.BisSrcText(info.how, info.s, info.sEn) }
end
ns.BisItemRow = itemRow

-- 格子旁「前5」：b.slotKey = 槽位键，b.side = 文字在哪边（L = 图标左边 → 面板往右下角对齐）
function ns.BisShowTop(b)
    local gp = ns.GearPage or {}
    local key, ct = CUR_KEYS[b.slotKey or ""], gp.curTop
    local top = key and ct and ct[key]
    if not top or #top == 0 then return nil end
    local rows = {}
    for i, e in ipairs(top) do rows[i] = itemRow(e, key) end
    local title
    if top[1] and top[1].src == "curated" then   -- 12-16 装备换外网推荐（wowtbc.gg）：标题写清是哪一套，不再写 WCL 人数
        title = string.format(ns.L("%s · %d 级 BiS 前 %d（外网推荐 · %s）", "%s - Lv %d BiS top %d (wowtbc.gg · %s)"),
            ns.L(ns.TD(SLOT_CN[key]), key), ct.lv or 60, #top,
            (ns.BisPhase and ns.BisPhase() == "P") and ns.L("开荒前", "pre-raid") or ns.L("团本毕业", "raid BiS"))
    else
        title = string.format(ns.L("%s · %d 级 BiS 前 %d（WCL 全球 %d 名%s实测）", "%s - Lv %d BiS top %d (WCL, %d %s players worldwide)"),
            ns.L(ns.TD(SLOT_CN[key]), key), ct.lv or 60, #top, ct.n or 0, ns.L(ct.zh or "", (ct.full or ""):match("/(.+)$") or ""))
    end
    local f = pop(title, rows, nil)
    f:ClearAllPoints()
    if b.side == "L" then f:SetPoint("TOPRIGHT", b, "BOTTOMRIGHT", 0, -2) else f:SetPoint("TOPLEFT", b, "BOTTOMLEFT", 0, -2) end
    return f
end

-- 11-26 任务奖励件 → 「这件 + 完整任务线」面板；11-27 任务线代码 + 数据搬进按需加载的 GearInsight_Forever_BisChain（BisChain.lua / QuestChainData.lua）：
--   _Bis 内存 169.9 / 170 KB 满了，用户截图密林头盔「这个任务链做好」要加每环目标 / 任务说明 → 第一次点任务件才 LoadAddOn（ns.BisShowChain）。
--   子插件不在（老包 / 加载失败）→ 照旧去副本任务页 / 来源说明小框
local chainTried
function ns.BisChainLoad()
    if ns.BisShowChain then return true end
    if chainTried then return false end
    chainTried = true
    local load = (C_AddOns and C_AddOns.LoadAddOn) or LoadAddOn   -- 《无限》客户端只有 C_AddOns.LoadAddOn
    if load then pcall(load, "GearInsight_Forever_BisChain") end
    return ns.BisShowChain ~= nil
end

-- 装备页：返回去了哪（测试用）loot / quest / recipe / questline（任务线面板）/ note
-- 11-26：任务件有任务线 → 一律先看任务线（副本任务页从任务线面板底下进）；没有任务线才照旧去副本任务页
function ns.BisOpenItem(id)
    local info = ns.BisItemInfo(id) or {}
    local how, s = info.how, info.s or ""
    local qn = (s:gsub("^任务：", ""))
    -- 11-26 用户截图屠兽者三叉戟（任务「绘制前路」）：任务件没有任务线数据也开任务线面板，只列一环（_BisChain 的 ns.BisShowChain 里兜底）
    if how == "quest" and ns.BisChainLoad() then ns.BisShowChain(id, info, qn); return "questline" end
    local went = (how == "drop" and ns.LootShowItem and ns.LootShowItem(id) and "loot")
        or (how == "quest" and ns.DQOpenForItem and ns.DQOpenForItem(id, qn) and "quest")
    if not went and how == "craft" and ns.LoadModule then
        pcall(ns.LoadModule, "prof", true)
        went = ns.ProfOpenRecipe and ns.ProfOpenRecipe(id) and "recipe"
    end
    if went then
        if bisPop then bisPop:Hide() end
        return went
    end
    -- 没有任务线、也不是副本任务 → 退回「这件 + 来源说明」
    local e, was = { id = id }, bisPop and bisPop:IsShown()
    local f = pop(ns.L("装备页 · ", "Item - ") .. ns.BisItemName(id), { itemRow(e, nil) }, ns.L("来源：", "Source: ") .. ns.BisSrcText(how, s, info.sEn))
    if not was then f:ClearAllPoints(); f:SetPoint("CENTER", (ns.GearPage or {}).page or UIParent, "CENTER", 0, 0) end
    return "note"
end
