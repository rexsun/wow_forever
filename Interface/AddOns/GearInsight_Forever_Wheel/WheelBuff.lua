-- 12-14 用户「怎么看是否磕了（有BUFF了）」：转盘格子上直接看出哪些已经吃上 BUFF
--   · 身上有这件的 BUFF：格子绿边框 + 剩余时间（58m / 12m / 45s）；< 5 分钟变黄
--   · 没有：照旧；是本专精团本物资「必备」（tier 1）的 → 左上红角标「缺」
--   · 药水 / 治疗石 / 绷带这类瞬用的不看 BUFF（数据表里就没有），只显示冷却
--   · 转盘中心（没指着格子时）一行汇总「已吃 3 · 缺 1」；小点颜色同步（红 = 缺 / 绿 = 吃齐 / 灰 = 没数据）；鼠标提示列出缺的名字
-- 数据：WheelBuffData.lua（scripts/gi_forever_wheel_buff.py 从 DB2 + data/forever_raid_supply.json 导出；一串字，用到才 find）
--   食物统一按「进食充分」类光环判断（任何一个都算）；武器油 / 磨刀石读 GetWeaponEnchantInfo（主手 / 副手临时附魔 id + 剩余时间）
-- ⛔ 这里全是非安全显示层：只读光环（C_UnitAuras / UnitAura）、改贴图颜色和字；不碰任何安全属性 / Show / Hide 框体 / 锚点（战斗中照常跑）
-- 存档 ns.db.wheel：buffShow = false 关掉 BUFF 显示（默认开）· buffMiss = false 关掉红角标（默认开）
-- 12-15 用户截图（圣骑士 47 级野外，转盘没出来）「应该展示哪些药，包里有，但是没吃，吃了的还多久」：
--   · 原来只有「本专精团本必备」才标红「缺」→ 练级 / 野外的药剂、食物、卷轴包里有没吃看不出来 → 新增橙色角标「没吃」：
--     凡是能看 BUFF 的格子（数据表里有对应光环 / 临时附魔），包里有、身上没有就标（存档 buffBag = false 关掉，默认开）；必备的照旧红「缺」
--   · 汇总加「没吃 N」（同一个开关）
--   · 12.0 战斗中光环 / 武器附魔可能是保密值读不到：读不到的格子不显示时间、不标「没吃」/「缺」、不算进汇总（宁可空着也不显示错的）；
--     光环 id 读得到、剩余时间读不到 = 绿框但不写时间
--   · 和练级补全器的提醒条（主插件 XpCheck.lua，标题「经验 +3%」那一排）分工：那排只管经验加成（帐篷 / 睡袋 / 经验食物 / 休息经验 + 练级药剂 / 武器油），
--     满级 / 战斗中不显示、不能点；这里管背包消耗品本身（点了就用，战斗中可点）。物品 → BUFF 对照两边都不另写：这里用 WheelBuffData（DB2 + 团本物资导出）
local _, ns = ...; ns = _G.GearInsightForever or ns
local W = ns.Wheel
if type(W) ~= "table" then return end
local L = W.L
local RAW = ns.WheelBuffRaw or {}
W.BUFF_SOON = 300   -- 剩余 < 5 分钟 = 快到期（黄）
-- 12-15 防护药水（抗性类，《无限》里吸收护盾只持续 2 分钟）：按 5 分钟算会一直是黄的 → 这一类剩 30 秒才算快到期
W.SOON_SHORT = { resist = 30 }
function W.SoonAt(c) return (c and W.SOON_SHORT[c.cat]) or W.BUFF_SOON end

local function now() return GetTime and GetTime() or 0 end
local function clean(v)
    if v == nil then return nil end
    if ns.Secret and ns.Secret(v) then return nil end
    return v
end
local function call(fn, ...) if fn then local r = { pcall(fn, ...) }; if r[1] then return select(2, unpack(r)) end end end
function W.BuffOn() return W.Opt().buffShow ~= false end
function W.MissOn() return W.Opt().buffMiss ~= false end
function W.BagOn() return W.Opt().buffBag ~= false end   -- 12-15 包里有没吃 → 橙色「没吃」
W.UNK = -1   -- 剩余时间：光环在身上但时间是保密值读不到

-- 物品怎么看 BUFF：→ "F"（进食充分类）/ "a17626/17627"（这些光环）/ "w2627"（武器临时附魔 id）/ nil（不看，例：药水）
local KIND = {}
function W.BuffKind(id)
    id = tonumber(id)
    if not id then return nil end
    local k = KIND[id]
    if k == nil then
        local a = RAW.a and RAW.a:match("," .. id .. ":([%dF/]+),")
        if a then k = a == "F" and "F" or ("a" .. a)
        else
            local w = RAW.w and RAW.w:match("," .. id .. ":([%d/]+),")
            k = w and ("w" .. w) or false
        end
        KIND[id] = k
    end
    return k or nil
end

-- ---------- 读身上（每次重画读一遍，表复用不新建）----------
local AUR = {}   -- 光环 id → 到期时间（0 = 不会到期）
local function later(a, b)   -- 两个到期时间取更晚的（0 = 永久最大）
    if a == nil then return b end
    if a == 0 or b == 0 then return 0 end
    return a > b and a or b
end
function W.ReadAuras()
    for k in pairs(AUR) do AUR[k] = nil end
    local wf
    W.blind = nil   -- 12-15 有光环读不到（保密值 / 接口报错）= 「身上没有」不可信
    local get = C_UnitAuras and C_UnitAuras.GetAuraDataByIndex
    for i = 1, 40 do
        local sid, exp
        if get then
            local ok, a = pcall(get, "player", i, "HELPFUL")
            if not ok then W.blind = true; break end
            if type(a) ~= "table" then break end
            sid, exp = a.spellId, a.expirationTime
        elseif UnitAura then
            local ok, n, _, _, _, _, e, _, _, _, s = pcall(UnitAura, "player", i, "HELPFUL")
            if not ok then W.blind = true; break end
            if not n then break end
            sid, exp = s, e
        else W.blind = true; break end
        local rawExp = exp
        sid, exp = tonumber(clean(sid)), tonumber(clean(exp))
        if exp == nil then exp = (rawExp ~= nil and clean(rawExp) == nil) and W.UNK or 0 end   -- 时间是保密值 = 在身上但不知道还剩多久
        if not sid then W.blind = true end
        if sid then
            AUR[sid] = later(AUR[sid], exp)
            if RAW.f and RAW.f:find("," .. sid .. ",", 1, true) then wf = later(wf, exp) end
        end
    end
    W.wfExp = wf
    W.auras = AUR
end
function W.ReadWeapon()
    W.mhLeft, W.mhID, W.ohLeft, W.ohID, W.wBlind = nil, nil, nil, nil, nil
    if not GetWeaponEnchantInfo then W.wBlind = true; return end
    local ok, hasMH, mhExp, _, mhID, hasOH, ohExp, _, ohID = pcall(GetWeaponEnchantInfo)
    if not ok then W.wBlind = true; return end
    -- 12-15 保密值：有没有附魔读不到 = 武器格状态未知；读得到但剩余时间读不到 = 在但不写时间
    if hasMH ~= nil and clean(hasMH) == nil then W.wBlind = true end
    if hasOH ~= nil and clean(hasOH) == nil then W.wBlind = true end
    local function left(e) local v = tonumber(clean(e)); if v then return v / 1000 end; return (e ~= nil and clean(e) == nil) and W.UNK or 0 end
    if (mhID ~= nil and clean(mhID) == nil) or (ohID ~= nil and clean(ohID) == nil) then W.wBlind = true; return end   -- 附魔 id 读不到 = 对不上是哪种油，整体按未知
    if clean(hasMH) then W.mhLeft, W.mhID = left(mhExp), tonumber(clean(mhID)) end
    if clean(hasOH) then W.ohLeft, W.ohID = left(ohExp), tonumber(clean(ohID)) end
end

local function leftOf(exp, t)
    if exp == nil then return nil end
    if exp == 0 then return math.huge end
    if exp == W.UNK then return W.UNK end
    return exp > t and (exp - t) or 0
end
local function inList(list, id) return id and ("/" .. list .. "/"):find("/" .. id .. "/", 1, true) ~= nil end
-- 这件的 BUFF 还剩几秒：数字 = 在身上（math.huge = 不会到期）；nil = 没有 / 不看
function W.BuffLeft(id)
    local k = W.BuffKind(id)
    if not k then return nil end
    if k == "F" then return leftOf(W.wfExp, now()) end
    local typ, list = k:sub(1, 1), k:sub(2)
    if typ == "a" then
        local best, t = nil, now()
        for s in list:gmatch("%d+") do
            local l = leftOf(AUR[tonumber(s)], t)
            if l and (not best or l > best) then best = l end
        end
        return best
    end
    -- 武器：附魔 id 对得上（客户端不给 id 就只要有临时附魔就算）
    if W.mhLeft and (W.mhID == nil or inList(list, W.mhID)) then return W.mhLeft end
    if W.ohLeft and (W.ohID == nil or inList(list, W.ohID)) then return W.ohLeft end
    return nil
end
-- 12-15 这件的 BUFF 状态：left（同 BuffLeft；W.UNK = 在身上但时间读不到）/ false = 确定没吃 / nil = 不看 BUFF 或读不到（战斗中保密值）
function W.BuffState(id)
    local k = W.BuffKind(id)
    if not k then return nil end
    local left = W.BuffLeft(id)
    if left then return left end
    local w = k:sub(1, 1) == "w"
    local blind = w and W.wBlind or W.blind
    if blind then return nil end
    -- 12-16 用户截图（上了暗影之油，磨刀石 / 平衡石还标「没吃」）「暗影之油和磨刀石平衡石有一个其他都不要提示缺了」：
    --   武器临时附魔一把只能上一种 → 武器上已经有任何一种临时附魔，其余武器油 / 磨刀石都不算没吃（不标橙「没吃」、必备组也不算缺）
    if w and (W.mhLeft or W.ohLeft) then return nil end
    return false
end
function W.FmtLeft(s)
    if not s or s == math.huge or s == W.UNK then return "" end
    if s >= 3600 then return math.floor(s / 3600) .. "h" end
    if s >= 60 then return math.ceil(s / 60) .. "m" end
    return math.max(0, math.floor(s)) .. "s"
end

-- ---------- 本专精「必备」（团本物资 tier 1）----------
local TREES = {
    WARRIOR = { "Arms", "Fury", "Protection" }, PALADIN = { "Holy", "Protection", "Retribution" },
    HUNTER = { "BeastMastery", "Marksmanship", "Survival" }, ROGUE = { "Assassination", "Combat", "Subtlety" },
    PRIEST = { "Discipline", "Holy", "Shadow" }, SHAMAN = { "Elemental", "Enhancement", "Restoration" },
    MAGE = { "Arcane", "Fire", "Frost" }, WARLOCK = { "Affliction", "Demonology", "Destruction" },
    DRUID = { "Balance", "Feral", "Restoration" },
}
-- → 职业, WCL 专精：团本物资手选 / 自动（_Supply 加载了就听它的）> BiS 页手选 > 天赋点最多的系；认不出 = nil（不报缺，免得乱报）
function W.MySpec()
    local ok, _, cls = pcall(UnitClass or error, "player")
    cls = ok and type(cls) == "string" and clean(cls) or nil
    if not cls then return nil end
    local sp = ns.Supply
    if type(sp) == "table" and sp.Spec then
        local ws = call(sp.Spec, cls)
        if type(ws) == "string" then return cls, ws end
    end
    if ns.BisChosen then
        local full = call(ns.BisChosen, cls)
        local ws = type(full) == "string" and full:match("/(%a+)$")
        if ws then return cls, ws end
    end
    local t = ns.MyMainTree and call(ns.MyMainTree)
    return cls, TREES[cls] and t and TREES[cls][t] or nil
end
-- 必备组：{ "13512/215126", "13933/5095/…", … }（一组里任一件的 BUFF 在身上 = 吃了）；MUSTOF[物品] = 第几组
local MUST, MUSTOF = {}, {}
function W.MustGroups()
    local cls, ws = W.MySpec()
    local key = tostring(cls) .. ":" .. tostring(ws)
    if W.mustKey == key then return MUST, MUSTOF end
    W.mustKey = key
    for k in pairs(MUST) do MUST[k] = nil end
    for k in pairs(MUSTOF) do MUSTOF[k] = nil end
    local s = cls and ws and RAW.must and RAW.must[cls]
    local seg = s and ("|" .. s .. "|"):match("|" .. ws .. "=([^|]*)|")
    if seg then
        for g in seg:gmatch("[^;]+") do
            MUST[#MUST + 1] = g
            for id in g:gmatch("%d+") do MUSTOF[tonumber(id)] = MUSTOF[tonumber(id)] or #MUST end
        end
    end
    return MUST, MUSTOF
end

local function nameOf(id)
    local fn = (C_Item and C_Item.GetItemInfo) or GetItemInfo
    local n = fn and call(fn, id)
    return type(n) == "string" and n or ("#" .. id)
end

-- ---------- 重画（非安全：只改贴图颜色 / 字 / 区域显隐；战斗中照常）----------
-- 格子上的 BUFF 贴图 / 字用到才建（判有没有建过用 rawget：框体表上没这个字段 = 没建）（内存：没 BUFF 的药水格一个都不建）。贴图 / 字不是受保护的框体，战斗中建、改都行
--   edge = 绿 / 黄边框（BORDER 层垫在图标后面，四周露 2 像素）· left = 剩余时间（顶上）· missBg + miss = 左上角标：红「缺」（必备）/ 橙「没吃」（12-15，包里有没吃）
function W.BuffRegions(b, miss)
    if not rawget(b, "edge") then
        b.edge = b:CreateTexture(nil, "BORDER")
        b.edge:SetPoint("TOPLEFT", -2, 2)
        b.edge:SetPoint("BOTTOMRIGHT", 2, -2)
        b.edge:SetColorTexture(0.15, 0.9, 0.25, 1)
        b.edge:Hide()
        b.left = b:CreateFontString(nil, "OVERLAY", "NumberFontNormalSmall")
        b.left:SetPoint("TOP", 0, -2)
    end
    if miss and not rawget(b, "missBg") then
        b.missBg = b:CreateTexture(nil, "OVERLAY")
        b.missBg:SetPoint("TOPLEFT", -3, 3)
        b.missBg:SetSize(16, 13)
        b.missBg:SetColorTexture(0.85, 0.05, 0.05, 0.95)
        b.miss = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        b.miss:SetPoint("CENTER", b.missBg, "CENTER", 0, 0)
        b.miss:SetText(L("缺", "!"))
    end
end
-- 12-15 角标两种：must = 红「缺」（本专精必备）/ 橙「没吃」（包里有、身上没有）；同一组贴图换字和颜色（宽度跟字走）
local function badge(b, must)
    if rawget(b, "badge") == must then return end
    rawset(b, "badge", must)
    if must then
        b.missBg:SetSize(16, 13); b.missBg:SetColorTexture(0.85, 0.05, 0.05, 0.95); b.miss:SetText(L("缺", "!"))
    else
        b.missBg:SetSize(ns.zh and 26 or 22, 13); b.missBg:SetColorTexture(0.95, 0.5, 0.05, 0.95); b.miss:SetText(L("没吃", "off"))
    end
end
local ATE = {}            -- 第几组必备吃了没（true / false；nil = 读不到）
W.sum = { ok = 0, miss = 0, missN = {}, noBag = {}, n = 0, off = 0, offN = {}, unk = 0 }
function W.Buffs()
    local sum = W.sum
    sum.ok, sum.miss, sum.n, sum.off, sum.unk = 0, 0, 0, 0, 0
    for i = #sum.missN, 1, -1 do sum.missN[i] = nil end
    for i = #sum.noBag, 1, -1 do sum.noBag[i] = nil end
    for i = #sum.offN, 1, -1 do sum.offN[i] = nil end
    local show = W.BuffOn()
    if show then W.ReadAuras(); W.ReadWeapon() end
    local groups, of = MUST, MUSTOF
    if show then groups, of = W.MustGroups() end
    for k in pairs(ATE) do ATE[k] = nil end
    if show then
        for gi, g in ipairs(groups) do
            local ate, unk, bag
            for id in g:gmatch("%d+") do
                id = tonumber(id)
                local st = W.BuffState(id)
                if st then ate = true elseif st == nil then unk = true end
                if not bag and W.Count(id) > 0 then bag = id end
            end
            if ate then ATE[gi] = true elseif not unk then ATE[gi] = false end
            if ATE[gi] == false then
                -- 包里有却没吃 = 缺（计数 + 红角标）；包里也没有 = 「没带」（只在提示里列，不算缺，免得野外一直红）
                if bag then sum.miss = sum.miss + 1; sum.missN[#sum.missN + 1] = nameOf(bag)
                else sum.noBag[#sum.noBag + 1] = nameOf(tonumber(g:match("%d+"))) end
            end
        end
    end
    local warn, bagOn = show and W.MissOn(), show and W.BagOn()
    for i, b in ipairs(W.btn or {}) do
        local c = W.slot and W.slot[i]
        do
            local st
            if c and show then st = W.BuffState(c.id) end
            local left = st or nil
            if left then
                sum.ok = sum.ok + 1
                W.BuffRegions(b)
                local soon = left ~= W.UNK and left < W.SoonAt(c)
                b.edge:SetColorTexture(soon and 1 or 0.15, soon and 0.82 or 0.9, soon and 0.1 or 0.25, 1)
                b.edge:Show()
                b.left:SetText(W.FmtLeft(left))   -- 读不到时间 = 不写（不猜）
                if soon then b.left:SetTextColor(1, 0.82, 0.1) else b.left:SetTextColor(0.6, 1, 0.6) end
            elseif rawget(b, "edge") then
                b.edge:Hide()
                b.left:SetText("")
            end
            if c and show and W.BuffKind(c.id) then sum.n = sum.n + 1; if st == nil then sum.unk = sum.unk + 1 end end
            local gi = c and of[c.id]
            local miss = (warn and st == false and gi and ATE[gi] == false) and true or false
            -- 12-15 包里有、确定没吃（读不到的不算）→ 橙「没吃」；必备的已经是红「缺」就不重复
            local off = (not miss and bagOn and st == false and W.Count(c.id) > 0) and true or false
            if off then sum.off = sum.off + 1; sum.offN[#sum.offN + 1] = nameOf(c.id) end
            if miss or off then W.BuffRegions(b, true); badge(b, miss) end
            if rawget(b, "missBg") then b.missBg:SetShown(miss or off); b.miss:SetShown(miss or off) end
        end
    end
    -- 小点：红 = 有缺 · 绿 = 有吃上的 / 必备吃齐 · 金 = 没数据（或关了 BUFF 显示）
    local dot = W.dot
    if dot and dot.bg then
        local r, g, b, a
        if not show or (sum.ok == 0 and sum.miss == 0 and #groups == 0) then r, g, b, a = 1, 0.82, 0, 0.9
        elseif sum.miss > 0 and warn then r, g, b, a = 0.95, 0.15, 0.1, 1
        elseif sum.ok > 0 or #groups > 0 then r, g, b, a = 0.15, 0.9, 0.25, 1
        else r, g, b, a = 0.55, 0.55, 0.55, 0.9 end
        dot.bg:SetVertexColor(r, g, b, a)
        local need = show and warn and sum.miss > 0
        dot.txt:SetText(need and string.format(L("缺 %d", "need %d"), sum.miss) or "")
        if dot.txt.SetTextColor then dot.txt:SetTextColor(1, 0.85, 0.3) end   -- 12-16 美化：金字 + 深红底（原来红字压在橙色背景上看不清）
        if rawget(dot, "glow") then   -- 12-16 宝珠外发光跟状态色；缺必备 = 呼吸闪
            dot.glow:SetVertexColor(r, g, b, 1)
            local pulse = rawget(dot, "pulse")
            if pulse then if need then if not pulse:IsPlaying() then pulse:Play() end else pulse:Stop() end end
            if not (need and pulse) then dot.glow:SetAlpha(need and 1 or 0.45) end
            if rawget(dot, "pill") then dot.pill:SetShown(need and true or false) end
        end
    end
    -- 中心汇总（没指着格子时）
    local ring = W.ring
    if ring and ring.name and W.Mode() == "dock" and not W.lit and W.list and #W.list > 0 then ring.name:SetText(W.SumText()) end
    return sum
end
-- 「已吃 3 · 缺 1 · 没吃 2」（关了 / 没有能看 BUFF 的东西 = 空）
function W.SumText()
    local s = W.sum
    if not W.BuffOn() or (s.n == 0 and s.miss == 0) then return "" end
    local t
    if s.miss > 0 and W.MissOn() then t = string.format(L("已吃 %d · |cffff4040缺 %d|r", "Up %d · |cffff4040need %d|r"), s.ok, s.miss)
    else t = string.format(L("已吃 %d", "Up %d"), s.ok) end
    if s.off > 0 and W.BagOn() then t = t .. string.format(L(" · |cffff9020没吃 %d|r", " · |cffff9020off %d|r"), s.off) end
    return t
end
-- 圆心 / 小点的鼠标提示：缺的名字 + 没带的 + 没吃的
function W.SumTip()
    if not (GameTooltip and W.BuffOn()) then return end
    local s = W.sum
    if s.miss > 0 and W.MissOn() then GameTooltip:AddLine(L("缺（包里有、还没吃）：", "Missing (in bags, not active): ") .. table.concat(s.missN, "、"), 1, 0.3, 0.25, true) end
    if s.off > 0 and W.BagOn() then GameTooltip:AddLine(L("包里有、还没吃：", "In bags, not active: ") .. table.concat(s.offN, "、"), 1, 0.6, 0.15, true) end
    if #s.noBag > 0 and W.MissOn() then GameTooltip:AddLine(L("必备但没带：", "Must-have, not in bags: ") .. table.concat(s.noBag, "、"), 0.6, 0.6, 0.6, true) end
    if s.unk > 0 then GameTooltip:AddLine(L("战斗中有些 BUFF 读不到：这些格子先不显示时间 / 没吃，脱战后刷新", "Some buffs can't be read in combat: those slots show nothing until you leave combat"), 0.6, 0.6, 0.6, true) end
    if s.n > 0 then GameTooltip:AddLine(W.SumText(), 0.6, 1, 0.6) end
end
-- 格子的鼠标提示：这件的 BUFF 状态
function W.BuffTip(c)
    if not (GameTooltip and c and W.BuffOn() and W.BuffKind(c.id)) then return end
    local left = W.BuffState(c.id)
    if left == nil then
        GameTooltip:AddLine(L("战斗中读不到这个 BUFF，脱战后刷新", "Can't read this buff in combat - updates after combat"), 0.6, 0.6, 0.6)
    elseif left then
        local soon = left ~= W.UNK and left < W.SoonAt(c)
        GameTooltip:AddLine((left == math.huge or left == W.UNK) and L("已吃上 BUFF", "Buff active") or string.format(L("已吃上 BUFF，还剩 %s", "Buff active, %s left"), W.FmtLeft(left)),
            soon and 1 or 0.3, soon and 0.82 or 1, 0.3)
    else
        local _, of = W.MustGroups()
        GameTooltip:AddLine(of[c.id] and W.MissOn() and L("本专精团本必备，还没吃", "Raid must-have for your spec - not active") or L("身上没有这个 BUFF", "Buff not active"),
            of[c.id] and 1 or 0.7, of[c.id] and 0.3 or 0.7, of[c.id] and 0.25 or 0.7)
    end
end
