-- 12-03 用户截图（工程学 135/150，开着暴雪专业窗口 + 插件专业助手）「在冲的，能不能直接展示和锚定到技能框体上…点…保留不需要这么展示的按钮，可以从专业页再打开」
--   + 补充「最好能做到点击一键做需要的数量（能动态展示已经做了几个，还差几个）」
-- 打开暴雪专业窗口（《无限》= 12.x 引擎的 ProfessionsFrame；经典 TradeSkillFrame 兜底只显示）时，在窗口左边（放不下就右边）贴一小块：
--   现在这一步做什么 ×几个（专业助手同一口径：ns.ProfAssist.StepRemain）、已做 / 还差（按技能点算，冲到下一步自动换）、材料够不够、要铁砧 / 熔炉 / 营地设施、下一步
--   · 点「现在做」那一行：C_TradeSkillUI.OpenRecipe 选中这个配方 + 数量框填还差的个数（玩家自己点暴雪的「制造」）
--   · 「一键做 N 个」：就在这次点击里 C_TradeSkillUI.CraftRecipe(配方, N)（和暴雪「制造」按钮同一个接口，一次点击 = 一次制造指令，不循环、不排队、不在计时器里点）；
--     战斗中不做；附魔（要选目标物品）不做；客户端拦了（ADDON_ACTION_BLOCKED / FORBIDDEN）= 以后退回「选中 + 填数量」
--   · 「完整路线」：主面板「专业 · 专业助手」切到这个专业，贴在专业窗口旁边
--   · 12-04 用户截图（炼金 150/225，只有「下一步：166-175 火力药剂 ×11」一行）「这个为啥只有下一步，最好可以让用户指定是多少到多少技能点，然后也检查材料情况」：
--     「计划 从 [ ] 到 [ ] 点」两个数字框（默认 = 现在的技能到当前档上限；回车生效，按专业记住；起点练过了自动跟着当前技能走）
--     + 这一段每一步做什么 ×几个 + 这一段合计材料 有/要（够绿、不够红写缺几个）。取代原来的「下一步」一行
--   · ×：关掉（ns.db.prof.anchor = false）；专业助手页顶上 / /gi 专业提示 再打开
-- ⛔ 不改暴雪框体、不赋值暴雪全局、不 hook 制造按钮；只在专业窗口开着时听几个低频事件（关窗口就注销），刷新 0.3 秒合并一次
-- ⛔ 在 HOLD（_Prof/_hold.txt）：没在游戏里实测前不进发行包；不在时 PageProf / PageProfAssist / 内核桩一律无事发生
local _, ns = ...; ns = _G.GearInsightForever or ns

local X = {}
ns.ProfAnchor = X
local GREEN, RED, GREY, GOLD = "|cff33ff99", "|cffff6060", "|cff999999", "|cffffd100"
local W = 250
local f, cur, made, ev, pend = nil, nil, 0, nil, false

local function A() return ns.ProfAssist end
local function sec(v) return v == nil or (ns.Secret and ns.Secret(v)) end
local function C() return rawget(_G, "C_TradeSkillUI") end
local function db() ns.db.prof = ns.db.prof or {}; return ns.db.prof end
function X.On() return ns.db ~= nil and not (type(ns.db.prof) == "table" and ns.db.prof.anchor == false) end
function X.Set(on)
    if on then db().anchor = nil else db().anchor = false end
    if on then X.Show() elseif f then f:Hide() end
end

-- 专业窗口：12.x ProfessionsFrame（只在「配方」页显示）；经典 TradeSkillFrame 兜底
function X.Host()
    local pf = rawget(_G, "ProfessionsFrame")
    if pf and pf.IsShown and pf:IsShown() then return pf, rawget(pf, "CraftingPage") or pf, true end
    local tf = rawget(_G, "TradeSkillFrame")
    if tf and tf.IsShown and tf:IsShown() then return tf, tf, false end
    return nil
end

-- 开着的是哪个专业、多少技能：别人的链接 / 公会 / NPC 代工不算
function X.Trade()
    local c = C()
    for _, k in ipairs({ "IsTradeSkillLinked", "IsTradeSkillGuild", "IsNPCCrafting" }) do
        local fn = c and c[k]
        if fn then local ok, v = pcall(fn); if ok and v == true then return nil end end
    end
    local P = ns.Prof
    local key, r, m
    if c and c.GetBaseProfessionInfo then
        local ok, info = pcall(c.GetBaseProfessionInfo)
        if ok and type(info) == "table" then
            key = P.KeyOf(not sec(info.professionID) and info.professionID or -1) or (not sec(info.professionName) and P.KeyOf(info.professionName))
            r = not sec(info.skillLevel) and tonumber(info.skillLevel) or nil
            m = not sec(info.maxSkillLevel) and tonumber(info.maxSkillLevel) or nil
        end
    end
    if not key and GetTradeSkillLine then
        local ok, nm, a, b = pcall(GetTradeSkillLine)
        if ok and not sec(nm) then key, r, m = P.KeyOf(nm), tonumber(a), tonumber(b) end
    end
    if not key then return nil end
    if not r then local s = P.Skills()[key]; r, m = s and s.r, s and s.m end
    return key, r, m
end

-- 现在这一步 + 下一步：路线上 rank 落在 [f, t) 的那步；落在两步之间就取后面第一步（同专业助手页的「>」那一行）
function X.Step(key, rank)
    local a, pd = A(), ns.ProfData
    if not (a and a.Ready() and a.KIND[key] == "craft" and rank) then return nil end
    local p = pd.profs[key]
    if not (p and p.route) then return nil end
    local st, nx
    for _, s in ipairs(p.route) do
        if s.f and s.t > rank then
            if not st then st = s elseif not nx then nx = s break end
        end
    end
    if not st then return nil end
    local rem = a.StepRemain(key, st, rank)
    if not rem then return nil end
    local done = math.max(0, (st.c or rem.c) - rem.c)
    return { key = key, rank = rank, st = st, rem = rem, need = st.c or rem.c, done = done, nx = nx }
end

-- ---------- 计划范围：从多少点到多少点（按专业记在 ns.db.prof.anchorRange[key] = { f, t }）----------
-- 起点没指定 / 已经练过了 = 跟着当前技能走；终点没指定 / 不比起点高 = 当前档上限（已到上限就 300）
function X.Range(key, rank, maxR)
    local r = type(db().anchorRange) == "table" and db().anchorRange[key] or nil
    local from, to = r and tonumber(r.f), r and tonumber(r.t)
    if not from or from <= rank then from = rank end
    if not to or to <= from then to = (maxR and maxR > from and maxR) or 300 end
    return from, math.min(to, 300)
end
-- 玩家填的：1-300 的整数；起点 ≤ 当前技能不记（跟着走）；终点 ≤ 起点不记（回默认）
function X.SetRange(key, from, to, rank)
    local d = db()
    d.anchorRange = type(d.anchorRange) == "table" and d.anchorRange or {}
    from, to = tonumber(from), tonumber(to)
    from = from and math.max(1, math.min(299, math.floor(from))) or nil
    to = to and math.max(2, math.min(300, math.floor(to))) or nil
    if from and rank and from <= rank then from = nil end
    if to and to <= (from or rank or 0) then to = nil end
    d.anchorRange[key] = (from or to) and { f = from, t = to } or nil
    X.Queue()
end
-- 这一段每一步做几个 + 合计材料。和专业助手同一口径：整步用路线上的次数，半截按期望次数取整，材料 = 单次用量 × 次数
--   返回 { rows = { { st, c, lo, hi } }, mats = { { 物品, 要, 有 } }, short = 不够的有几样 }
function X.Plan(key, from, to)
    local a, pd = A(), ns.ProfData
    local p = pd and pd.profs[key]
    if not (a and p and p.route and from and to and to > from) then return nil end
    local P = ns.Prof
    local out = { rows = {}, mats = {}, short = 0, f = from, t = to }
    local idx = {}
    for _, st in ipairs(p.route) do
        if st.f and st.t > from and st.f < to then
            local lo, hi = math.max(from, st.f), math.min(to, st.t)
            local c = st.c
            if lo > st.f or hi < st.t then
                local e = a.Expect(st.y, st.gr, lo, hi)
                c = e and math.min(st.c, math.ceil(e - 1e-9)) or st.c
            end
            out.rows[#out.rows + 1] = { st = st, c = c, lo = lo, hi = hi }
            local info = a.StepInfo(key, st)
            if info and info.sp ~= st.sp then info = nil end
            for _, mt in ipairs(info and info.pm or st.m or {}) do
                local need = info and mt[2] * c or math.ceil(mt[2] * c / math.max(1, st.c) - 1e-9)
                local row = idx[mt[1]]
                if not row then row = { mt[1], 0 }; idx[mt[1]] = row; out.mats[#out.mats + 1] = row end
                row[2] = row[2] + need
            end
        end
    end
    -- 求解器在：自己做的半成品（这一段前面做出来的 / 背包里现成的）先抵掉、不够的折成原料，和专业助手页合计同一口径
    local parts = {}
    for _, r in ipairs(out.rows) do parts[#parts + 1] = { r.st.sp, r.c } end
    local ok, rows = pcall(a.Account, key, parts)
    if ok and type(rows) == "table" then
        out.mats, out.deducted = {}, true
        for _, r in ipairs(rows) do out.mats[#out.mats + 1] = { r.item, r.need } end
    end
    for _, row in ipairs(out.mats) do
        row[3] = P.BagCount and P.BagCount(row[1]) or nil
        if row[3] and row[3] < row[2] then out.short = out.short + 1 end
    end
    return out
end

-- 材料一行：够了绿字，不够红字写缺几个
local function matLine(mats)
    local a, P, out, short = A(), ns.Prof, {}, 0
    for _, mt in ipairs(mats or {}) do
        local have = P.BagCount and P.BagCount(mt[1]) or nil
        local s = a.ItemName(mt[1]) .. " "
        if have and have >= mt[2] then s = s .. GREEN .. have .. "/" .. mt[2] .. "|r"
        elseif have then s = s .. RED .. have .. "/" .. mt[2] .. ns.L(" 缺", " need ") .. (mt[2] - have) .. "|r"; short = short + 1
        else s = s .. "×" .. mt[2] end
        out[#out + 1] = s
    end
    return table.concat(out, ns.L("、", ", ")), short
end

-- 配方在客户端认不认、学没学、材料够做几个
function X.Recipe(sp)
    local c = C()
    local info
    if c and c.GetRecipeInfo then local ok, v = pcall(c.GetRecipeInfo, sp); if ok and type(v) == "table" then info = v end end
    local avail
    if c and c.GetCraftableCount then local ok, v = pcall(c.GetCraftableCount, sp); if ok and not sec(v) then avail = tonumber(v) end end
    if not avail and info and not sec(info.numAvailable) then avail = tonumber(info.numAvailable) end
    return info, (info and info.learned == true) or false, avail
end

-- 要做几个：还差的个数，材料只够更少就做更少
function X.Count(s)
    local _, learned, avail = X.Recipe(s.st.sp)
    local n = s.rem.c
    if avail then n = math.min(n, avail) end
    return n, learned, avail
end

function X.CanCraft(s)
    local c = C()
    return c and c.CraftRecipe and s.key ~= "enchanting" and not db().anchorNoCraft and select(2, X.Host()) and true or false
end

-- 选中这个配方 + 数量框填好（不制造）
-- ⛔ 12-22 修复（用户截图「点了为啥直接关闭了」）：12.x ProfessionsFrame 已经开着时直接调 C_TradeSkillUI.OpenRecipe(sp) 会触发暴雪关窗，
--   连带挂在 CraftingPage 上的 GI 冲级一起关掉；优先走已开窗口里的 RecipeList:SelectRecipe(info, true)；一键制造路径（noOpen=true）绝不调 OpenRecipe。
function X.Select(s, n, noOpen)
    local c = C()
    local ok = false
    local _, page = X.Host()
    local rl = page and rawget(page, "RecipeList")
    if rl and rl.SelectRecipe then
        local info = X.Recipe(s.st.sp)
        if info then ok = pcall(rl.SelectRecipe, rl, info, true) end
    end
    if not ok and not noOpen and c and c.OpenRecipe then ok = pcall(c.OpenRecipe, s.st.sp) end
    local function fill()
        local _, pg = X.Host()
        local box = pg and rawget(pg, "CreateMultipleInputBox")
        if box and box.SetValue and n and n > 0 then pcall(box.SetValue, box, n) end
    end
    fill()
    if C_Timer and C_Timer.After then C_Timer.After(0.2, fill) end   -- 选中是事件回来才切，切完暴雪会把数量重置成 1
    return ok
end

-- 一键做：⛔ 只在玩家点按钮的这次点击里调（硬件事件），不进计时器、不循环
function X.Craft(s)
    if InCombatLockdown and InCombatLockdown() then ns.Print(ns.L("战斗中不制造", "Not crafting in combat")); return false end
    local n, learned = X.Count(s)
    if not learned then
        X.Select(s, n)
        ns.Print(X.Recipe(s.st.sp) and ns.L("还没学这个配方：看「完整路线」里去哪学", "Recipe not learned yet - see the full route for where to learn it")
            or ns.L("专业窗口里没认出这个配方，请在列表里自己找：", "The profession window doesn't know this recipe - find it in the list: ") .. ns.L(s.st.zh, s.st.en))
        return false
    end
    local can = X.CanCraft(s)
    X.Select(s, n, can)
    if not (n and n > 0) then ns.Print(ns.L("材料不够做一个，已选中配方", "Not enough mats for one - recipe selected")); return false end
    if not can then return false end
    X.armed = GetTime and GetTime() or 0
    local ok = pcall(C().CraftRecipe, s.st.sp, n)
    if ok then ns.Print(string.format(ns.L("开始做 %s ×%d", "Crafting %s x%d"), ns.L(s.st.zh, s.st.en), n)) end
    return ok
end

local function btn(parent, w, text, fn)
    local b = (ns.Button or function(p, t, bw, bh, cb)
        local x = CreateFrame("Button", nil, p, "UIPanelButtonTemplate"); x:SetSize(bw, bh); x:SetText(t); x:SetScript("OnClick", cb); return x
    end)(parent, text, w, 20, fn)
    return b
end

local function fs(parent, font)
    local t = parent:CreateFontString(nil, "OVERLAY", font or "GameFontHighlightSmall")
    t:SetWidth(W - 16); t:SetJustifyH("LEFT")
    return t
end

function X.Build()
    if f then return f end
    f = CreateFrame("Frame", "GearInsightForeverProfAnchor", UIParent, BackdropTemplateMixin and "BackdropTemplate" or nil)
    f:SetSize(W, 120); f:SetFrameStrata("HIGH")
    if f.SetBackdrop then
        pcall(f.SetBackdrop, f, { bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\Buttons\\WHITE8x8", edgeSize = 1 })
        f:SetBackdropColor(0.05, 0.06, 0.08, 0.95); f:SetBackdropBorderColor(1, 0.82, 0, 0.6)
    end
    f.title = fs(f, "GameFontNormalSmall"); f.title:SetPoint("TOPLEFT", 8, -7)
    local close = CreateFrame("Button", nil, f, "UIPanelCloseButton"); close:SetSize(20, 20); close:SetPoint("TOPRIGHT", 0, 0)
    close:SetScript("OnClick", function()
        X.Set(false)
        ns.Print(ns.L("专业窗口旁的冲级提示已关；再打开：专业页「专业助手」顶上那一行，或 /gi 专业提示", "Profession window helper off - turn it back on from Professions > Assistant, or /gi profhint"))
    end)
    f.close = close
    -- 「现在做」整行可点：选中配方 + 填数量
    f.now = CreateFrame("Button", nil, f); f.now:SetSize(W - 12, 34); f.now:SetPoint("TOPLEFT", 6, -22)
    f.now.hl = f.now:CreateTexture(nil, "HIGHLIGHT"); f.now.hl:SetAllPoints(); f.now.hl:SetColorTexture(1, 0.82, 0, 0.12)
    f.now.ic = f.now:CreateTexture(nil, "ARTWORK"); f.now.ic:SetSize(30, 30); f.now.ic:SetPoint("LEFT", 2, 0)
    f.now.t = f.now:CreateFontString(nil, "OVERLAY", "GameFontHighlight"); f.now.t:SetPoint("TOPLEFT", f.now.ic, "TOPRIGHT", 6, 0)
    f.now.t:SetPoint("RIGHT", -2, 0); f.now.t:SetJustifyH("LEFT"); f.now.t:SetWordWrap(false)
    f.now.s = f.now:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall"); f.now.s:SetPoint("BOTTOMLEFT", f.now.ic, "BOTTOMRIGHT", 6, 0)
    f.now.s:SetPoint("RIGHT", -2, 0); f.now.s:SetJustifyH("LEFT"); f.now.s:SetWordWrap(false)
    f.now:SetScript("OnClick", function() if cur then X.Select(cur, (X.Count(cur))) end end)
    f.now:SetScript("OnEnter", function(self)
        if not cur then return end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:AddLine(ns.L(cur.st.zh, cur.st.en), 1, 0.82, 0)
        GameTooltip:AddLine(ns.L("点一下：在专业窗口里选中这个配方，数量填好还差的个数，你再点「制造」", "Click: select this recipe and fill in how many are left, then press Create"), 1, 1, 1, true)
        GameTooltip:AddLine(ns.L("已做 / 还差按你现在的技能点算（和专业助手同一口径：黄色必涨、绿色按几率算期望），冲到下一步自动换", "Done / left follow your skill (same as the assistant); moves to the next step on its own"), 0.6, 0.6, 0.6, true)
        GameTooltip:Show()
    end)
    f.now:SetScript("OnLeave", function() GameTooltip:Hide() end)
    f.mats = fs(f); f.mats:SetPoint("TOPLEFT", 8, -60)
    f.note = fs(f); f.note:SetPoint("TOPLEFT", f.mats, "BOTTOMLEFT", 0, -3)
    f.make = btn(f, 128, "", function() if cur then X.Craft(cur) end end)
    f.route = btn(f, 104, ns.L("完整路线", "Full route"), function() X.OpenRoute() end)
    -- 计划范围：从 [ ] 到 [ ] 点
    f.rl = fs(f, "GameFontNormalSmall"); f.rl:SetWidth(0); f.rl:SetText(ns.L("计划 从", "Plan from"))
    local function box()
        local e = CreateFrame("EditBox", nil, f, "InputBoxTemplate")
        e:SetSize(34, 18); e:SetAutoFocus(false); e:SetMaxLetters(3)
        if e.SetNumeric then e:SetNumeric(true) end
        e.giFocus, e.giSkip = false, false
        e:SetScript("OnEditFocusGained", function(self) self.giFocus = true end)
        e:SetScript("OnEditFocusLost", function(self) self.giFocus = false; X.Apply() end)
        e:SetScript("OnEnterPressed", function(self) self:ClearFocus(); if self.giFocus then self.giFocus = false; X.Apply() end end)
        e:SetScript("OnEscapePressed", function(self) self.giSkip = true; self:ClearFocus(); self.giSkip = false; X.Queue() end)
        return e
    end
    f.rf = box(); f.rf:SetPoint("LEFT", f.rl, "RIGHT", 8, 0)
    f.rm = fs(f, "GameFontNormalSmall"); f.rm:SetWidth(0); f.rm:SetText(ns.L("到", "to")); f.rm:SetPoint("LEFT", f.rf, "RIGHT", 4, 0)
    f.rt = box(); f.rt:SetPoint("LEFT", f.rm, "RIGHT", 8, 0)
    f.re = fs(f, "GameFontNormalSmall"); f.re:SetWidth(0); f.re:SetText(ns.L("点（回车）", "(Enter)")); f.re:SetPoint("LEFT", f.rt, "RIGHT", 4, 0)
    f.next = fs(f); f.next:SetTextColor(0.75, 0.75, 0.75)
    f.total = fs(f)
    -- 12-22 用户截图「我怎么能一键把这所以都加到拍卖行list」：合计材料下方直接给「一键加拍卖行清单(+20%)」+「清单详情」
    f.ahList = btn(f, 158, ns.L("一键加拍卖行清单(+20%)", "Add to AH List (+20%)"), function() X.PushAHList() end)
    f.ahList:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
        GameTooltip:AddLine(ns.L("一键把上方范围的缺料（默认多备20%、自动剔除商人便宜货）写入 Auctionator 购物清单并同步到 GI 拍卖行窗",
            "1-click sends missing mats for this range (+20% buffer, skips cheap vendor mats) to your Auctionator shopping list and GI AH panel"), 1, 1, 1, true)
        GameTooltip:Show()
    end)
    f.ahList:SetScript("OnLeave", function() GameTooltip:Hide() end)
    f.ahList:Hide()
    f.ahDetail = btn(f, 74, ns.L("清单详情", "Details"), function() X.OpenAHList() end)
    f.ahDetail:Hide()
    f:Hide()
    return f
end

function X.PushAHList()
    if not cur then return false end
    local key, rank = cur.key, cur.rank
    local from, to = X.Range(key, rank)
    local a, S = A(), ns.ProfShop
    if not (a and a.RangePlan and S) then return false end
    local rp = a.RangePlan(key, from, to, { excludeVendor = true, includeRecipes = true, bufferPct = 20 })
    if not rp or #(rp.ah or {}) == 0 then
        ns.Print(ns.L("这个范围背包材料已经够了，没有要上拍卖行买的", "You already have everything needed on the AH for this range"))
        return false
    end
    S.SetCustomAH(rp)
    local ok, why, lnm, cnt, _, pend = S.PushAuctionator(rp)
    local vnote = ""
    if rp.vendor and #rp.vendor > 0 then
        local vs = {}
        for _, v in ipairs(rp.vendor) do vs[#vs + 1] = a.ItemName(v.id) .. "×" .. v.lack end
        vnote = ns.L("；商人直购：", "; vendor: ") .. table.concat(vs, ns.L("、", ", "))
    end
    if ok then
        ns.Print(string.format(ns.L("已一键加入 Auctionator 购物清单「%s」（%d 项，已多备20%%）%s%s",
            "Added to Auctionator list \"%s\" (%d items, +20%%)%s%s"),
            lnm, cnt, pend > 0 and string.format(ns.L("，另有 %d 项待加载", ", %d loading"), pend) or "", vnote))
        if S.AHOpen and S.AHOpen() and S.QuickShow then pcall(S.QuickShow, "ah", true) end
        return true
    elseif why == "no_addon" then
        if ns.ProfShopListOpen then ns.ProfShopListOpen(key, rank, from, to, true) end
        ns.Print(ns.L("未检测到 Auctionator：已同步到 GI 拍卖行窗并打开导入串", "Auctionator not found: synced GI AH panel and opened export string"))
        return true
    elseif why == "loading" then
        ns.Print(ns.L("部分物品名还在加载，过 1 秒再点一次", "Some item names are still loading - click again in 1s"))
        return false
    end
    ns.Print(ns.L("写入 Auctionator 失败：", "Auctionator error: ") .. tostring(why))
    return false
end

function X.OpenAHList()
    if not cur then return false end
    local from, to = X.Range(cur.key, cur.rank)
    if ns.ProfShopListOpen then return ns.ProfShopListOpen(cur.key, cur.rank, from, to) end
    return false
end

-- 数字框回车 / 失去焦点：记下范围（Esc = 不改）
function X.Apply()
    if not (cur and f) or f.rf.giSkip or f.rt.giSkip then return end
    X.SetRange(cur.key, f.rf:GetText(), f.rt:GetText(), cur.rank)
end

-- 贴在专业窗口左边；左边放不下（窗口太靠左）就贴右边
function X.Place(host, page)
    f:SetParent(page); f:SetFrameStrata("HIGH")
    f:ClearAllPoints()
    local l, sc = host.GetLeft and host:GetLeft(), host.GetEffectiveScale and host:GetEffectiveScale() or 1
    local us = UIParent and UIParent.GetEffectiveScale and UIParent:GetEffectiveScale() or 1
    if l and (l * sc / us) < W + 8 then f:SetPoint("TOPLEFT", host, "TOPRIGHT", 4, 0)
    else f:SetPoint("TOPRIGHT", host, "TOPLEFT", -4, 0) end
end

local function stationText(st)
    local w = st.fo == 1 and ns.L("要铁砧", "needs an anvil") or st.fo == 3 and ns.L("要熔炉", "needs a forge") or ""
    local F = ns.ProfFocus
    local tag = F and F.Tag and F.Tag(st.sp) or ""
    return w .. tag
end

function X.Render()
    local host, page, modern = X.Host()
    if not (host and X.On()) then if f then f:Hide() end; cur = nil; return false end
    local key, rank, maxR = X.Trade()
    local s = key and X.Step(key, rank)
    if not s then if f then f:Hide() end; cur = nil; return false end
    if cur and (cur.key ~= s.key or cur.st ~= s.st) then made = 0 end
    cur = s
    X.Build(); X.Place(host, page)
    local st, P = s.st, ns.Prof
    f.title:SetText(GOLD .. "GI " .. ns.L("冲级", "Leveling") .. " · " .. P.Name(key) .. " " .. rank .. (maxR and ("/" .. maxR) or "") .. "|r")
    local info = X.Recipe(st.sp)
    f.now.ic:SetTexture((info and not sec(info.icon) and info.icon) or "Interface\\Icons\\INV_Misc_QuestionMark")
    local col = P.HEX and P.RecipeColor and P.HEX[P.RecipeColor(st, rank)] or "ffffff"
    f.now.t:SetText(ns.L("现在做：", "Make: ") .. "|cff" .. col .. ns.L(st.zh, st.en) .. "|r ×" .. s.need .. GREY .. "  " .. st.f .. "-" .. st.t .. "|r")
    f.now.s:SetText(string.format(ns.L("已做 %s%d|r · 还差 %s%d|r", "Done %s%d|r - left %s%d|r"), GREEN, s.done, GOLD, s.rem.c)
        .. (made > 0 and (GREY .. string.format(ns.L("（这次做了 %d）", " (%d this session)"), made) .. "|r") or ""))
    local ml, short = matLine(s.rem.mats)
    f.mats:SetText(ns.L("材料：", "Mats: ") .. ml)
    local notes = {}
    local stn = stationText(st)
    if stn ~= "" then notes[#notes + 1] = GREY .. stn .. "|r" end
    if maxR and rank >= maxR and rank < 300 then notes[#notes + 1] = RED .. string.format(ns.L("技能到上限 %d：先去学下一档（完整路线里有去哪学）", "Capped at %d: train the next rank first (see the full route)"), maxR) .. "|r" end
    local n, learned, avail = X.Count(s)
    if info and not learned then
        local ttxt
        if st.src == "trainer" and ns.ProfTrain and ns.ProfTrain.RecipeWhere then
            local rr = ns.ProfRecipeBySpell and ns.ProfRecipeBySpell(st.sp)
            local ok, txt = pcall(ns.ProfTrain.RecipeWhere, key, (rr and rr[4]) or st.f)
            if ok and type(txt) == "string" and txt ~= "" then ttxt = txt end
        end
        if ttxt then
            notes[#notes + 1] = RED .. ns.L("还没学这个配方：找训练师 ", "Recipe not learned: train at ") .. ttxt .. "|r"
        else
            notes[#notes + 1] = RED .. ns.L("还没学这个配方：完整路线里有去哪学", "Recipe not learned yet: see the full route") .. "|r"
        end
    end
    f.note:SetText(table.concat(notes, "\n"))
    local y = -60 - (f.mats:GetStringHeight() or 12) - 3 - ((#notes > 0) and ((f.note:GetStringHeight() or 12) + 3) or 0) - 4
    f.make:ClearAllPoints(); f.make:SetPoint("TOPLEFT", 8, y)
    f.route:ClearAllPoints(); f.route:SetPoint("LEFT", f.make, "RIGHT", 6, 0)
    local can = modern and X.CanCraft(s)
    if not learned then f.make:SetText(ns.L("选中配方", "Select recipe"))
    elseif not can then f.make:SetText(ns.L("选中并填数量", "Select + count"))
    elseif (n or 0) > 0 then f.make:SetText(string.format(ns.L("一键做 %d 个", "Craft %d"), n))
    else f.make:SetText(ns.L("材料不够：选中", "Short: select")) end
    f.make:SetScript("OnClick", function() if not cur then return end; if can and learned then X.Craft(cur) else X.Select(cur, (X.Count(cur))) end end)
    f.make:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
        GameTooltip:AddLine(can and ns.L("点一下 = 选中配方并制造还差的个数（材料只够更少就做更少）；和暴雪「制造」按钮同一个接口，一次点击一次", "Click: select and craft what's left (fewer if mats run short) - same call as Create, one click each")
            or ns.L("选中配方、数量填好，你再点暴雪的「制造」", "Selects the recipe and fills the count; then press Create"), 1, 1, 1, true)
        if avail then GameTooltip:AddLine(string.format(ns.L("背包材料够做 %d 个", "Mats for %d in bags"), avail), 0.6, 0.6, 0.6) end
        if short > 0 then GameTooltip:AddLine(ns.L("有材料不够：完整路线里每段合计行能直接买 / 搜", "Some mats short: buy / search them from the full route"), 1, 0.4, 0.4, true) end
        GameTooltip:Show()
    end)
    f.make:SetScript("OnLeave", function() GameTooltip:Hide() end)
    y = y - 26
    -- 计划范围 + 这一段每一步 + 合计材料
    local from, to = X.Range(key, rank, maxR)
    f.rl:ClearAllPoints(); f.rl:SetPoint("TOPLEFT", 8, y - 3)
    if not f.rf.giFocus then f.rf:SetText(tostring(from)) end
    if not f.rt.giFocus then f.rt:SetText(tostring(to)) end
    y = y - 22
    local plan = X.Plan(key, from, to)
    X.plan = plan
    if plan and #plan.rows > 0 then
        local ls, MAXL = {}, 8
        for i, r in ipairs(plan.rows) do
            if i > MAXL then ls[#ls + 1] = GREY .. string.format(ns.L("… 还有 %d 步（看完整路线）", "... %d more steps (see the full route)"), #plan.rows - MAXL) .. "|r"; break end
            ls[#ls + 1] = (r.st == st and GOLD or "") .. r.lo .. "-" .. r.hi .. " " .. ns.L(r.st.zh, r.st.en) .. " ×" .. r.c .. (r.st == st and "|r" or "")
        end
        f.next:SetText(table.concat(ls, "\n"))
        f.next:ClearAllPoints(); f.next:SetPoint("TOPLEFT", 8, y); f.next:Show()
        y = y - (f.next:GetStringHeight() or 12) - 4
        local ms = {}
        for _, m in ipairs(plan.mats) do
            local nm = A().ItemName(m[1]) .. " "
            if not m[3] then ms[#ms + 1] = nm .. "×" .. m[2]
            elseif m[3] >= m[2] then ms[#ms + 1] = nm .. GREEN .. m[3] .. "/" .. m[2] .. "|r"
            else ms[#ms + 1] = nm .. RED .. m[3] .. "/" .. m[2] .. ns.L(" 缺", " need ") .. (m[2] - m[3]) .. "|r" end
        end
        f.total:SetText(GOLD .. string.format(ns.L("%d-%d 点合计材料", "%d-%d total mats"), from, to) .. "|r "
            .. (plan.short > 0 and (RED .. string.format(ns.L("缺 %d 样", "%d short"), plan.short) .. "|r") or (GREEN .. ns.L("都够了", "all in bags") .. "|r"))
            .. "\n" .. table.concat(ms, ns.L("、", ", ")))
        f.total:ClearAllPoints(); f.total:SetPoint("TOPLEFT", 8, y); f.total:Show()
        y = y - (f.total:GetStringHeight() or 12) - 4
        if f.ahList then
            f.ahList:ClearAllPoints(); f.ahList:SetPoint("TOPLEFT", 8, y); f.ahList:Show()
            f.ahDetail:ClearAllPoints(); f.ahDetail:SetPoint("LEFT", f.ahList, "RIGHT", 6, 0); f.ahDetail:Show()
            y = y - 24
        end
    else
        f.next:SetText(GREY .. ns.L("这一段路线上没有要做的", "Nothing on the route in this range") .. "|r")
        f.next:ClearAllPoints(); f.next:SetPoint("TOPLEFT", 8, y); f.next:Show()
        y = y - (f.next:GetStringHeight() or 12) - 2
        f.total:Hide()
        if f.ahList then f.ahList:Hide(); f.ahDetail:Hide() end
    end
    f:SetHeight(-y + 6)
    f:Show()
    return true
end

-- 主面板「专业 · 专业助手」切到这个专业，贴在专业窗口旁边
function X.OpenRoute()
    local key = cur and cur.key or X.Trade()
    if key and ns.ProfSetRouteKey then ns.ProfSetRouteKey(key) end
    local host = X.Host()
    if ns.ProfOpenBeside and host then return ns.ProfOpenBeside(host) end
    if ns.ProfOpenTab then ns.ProfOpenTab("route") end
end

-- 刷新 0.3 秒合并一次（技能 / 背包 / 制造成功都会连着来）
function X.Queue()
    if pend then return end
    pend = true
    local function go() pend = false; pcall(X.Render) end
    if C_Timer and C_Timer.After then C_Timer.After(0.3, go) else go() end
end

local LIVE = { "TRADE_SKILL_LIST_UPDATE", "TRADE_SKILL_DATA_SOURCE_CHANGED", "CHAT_MSG_SKILL", "SKILL_LINES_CHANGED", "BAG_UPDATE_DELAYED", "UNIT_SPELLCAST_SUCCEEDED" }
local function valid(e) return not (C_EventUtils and C_EventUtils.IsEventValid) or C_EventUtils.IsEventValid(e) end
function X.Live(on)
    for _, e in ipairs(LIVE) do
        if valid(e) then
            if not on then pcall(ev.UnregisterEvent, ev, e)
            elseif e == "UNIT_SPELLCAST_SUCCEEDED" and ev.RegisterUnitEvent then pcall(ev.RegisterUnitEvent, ev, e, "player")
            else pcall(ev.RegisterEvent, ev, e) end
        end
    end
end

-- 专业窗口开了：建 / 刷这一块（内核桩 ProfStub 开窗时加载本子插件后也走这里）
function X.Show()
    if not X.On() then return false end
    X.Live(true)
    X.Queue()
    return true
end
ns.ProfAnchorShow = X.Show

ev = CreateFrame("Frame")
-- ⛔ GI-499：12.0 引擎注册 ADDON_ACTION_BLOCKED / ADDON_ACTION_FORBIDDEN 本身触发「该功能只对暴雪的UI开放」（pcall 接不住）
for _, e in ipairs({ "TRADE_SKILL_SHOW", "TRADE_SKILL_CLOSE" }) do
    if valid(e) then pcall(ev.RegisterEvent, ev, e) end
end
ev:SetScript("OnEvent", function(_, e, a1, _, a3)
    if e == "TRADE_SKILL_SHOW" then X.Show(); return end
    if e == "TRADE_SKILL_CLOSE" then X.Live(false); made = 0; if f then f:Hide() end; return end
    if e == "ADDON_ACTION_BLOCKED" or e == "ADDON_ACTION_FORBIDDEN" then
        -- 一键做刚点过 2 秒内被客户端拦：以后只选中 + 填数量
        local t = GetTime and GetTime() or 0
        if X.armed and t - X.armed < 2 and type(a1) == "string" and a1:find("^GearInsight") then
            db().anchorNoCraft = true
            ns.Print(ns.L("客户端不让插件直接制造：以后「一键做」改成选中配方 + 填好数量，你再点「制造」", "The client blocked crafting from the addon - the button now just selects and fills the count"))
            X.Queue()
        end
        return
    end
    if e == "UNIT_SPELLCAST_SUCCEEDED" then
        if not (cur and not sec(a3) and tonumber(a3) == cur.st.sp) then return end
        made = made + 1
    end
    if e == "CHAT_MSG_SKILL" and ns.ProfShop and ns.ProfShop._SkillUp then pcall(ns.ProfShop._SkillUp, a1) end
    X.Queue()
end)
X._ev = ev   -- 测试用

-- 「窗口与提醒」+ 命令：关了从这里 / 专业助手页 / /gi 专业提示 找回
if ns.RegisterWindow then
    ns.RegisterWindow({ key = "profAnchor", order = 72, title = function() return ns.L("专业窗口旁的冲级提示", "Profession window helper") end,
        state = function() return X.On() and ns.L("开专业窗口时显示", "Shown with the profession window") or ns.L("已关闭", "Off") end,
        actions = function()
            local on = X.On()
            return { { text = on and ns.L("关闭", "Turn off") or ns.L("打开", "Turn on"), fn = function() X.Set(not on) end } }
        end })
end
ns.ExtraSlash = ns.ExtraSlash or {}
for _, c in ipairs({ "专业提示", "profhint" }) do
    ns.ExtraSlash[c] = function()
        X.Set(not X.On())
        ns.Print(X.On() and ns.L("专业窗口旁的冲级提示：已打开", "Profession window helper: on") or ns.L("专业窗口旁的冲级提示：已关闭", "Profession window helper: off"))
    end
end
if X.Host() then X.Show() end   -- 加载时专业窗口已经开着（内核桩开窗才加载本子插件）
