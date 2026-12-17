-- 10-29 用户「插件里也加上记录商人标价」：商人青睐 / 图纸总表（网站 /wow/forever/favor）的点数现在全是「社区整理」——
-- 客户端里没有商人价目表，只有在游戏里打开商人窗口才看得到。这里把标价记下来，走 Obs 同一条众包通道
-- （ns.Obs.Add → 掉落导出串 GIFD1 的 ob 字段 → 更新器上传，更新器不用发版），服务端 ≥2 台设备一致才采信：
--   vp 标价    键 npc|物品ID → 值「金币铜|替代货币|标志」
--              替代货币：c<货币ID>x<数量>（商人青睐 = c3402）/ i<物品ID>x<数量>，多种用 + 连
--              标志：L = 限量（GetMerchantItemInfo 剩余数量 ≥0）、S<n> = 一次买 n 个（标价是一组的价）
--              金币是当前角色看到的价（可能带声望折扣）——服务端按折扣折回原价（同训练师学费 pt 的做法）
--   vn 商人    键 npcID → 值「地图:x:y:名字」（名字 = 客户端当前语言；格式同训练师 pn，服务端同一套聚类）
--   vr 声望要求 键 npc|物品ID → 值 = 鼠标提示里「需要 XX - 尊敬」那行原文（能读到 C_TooltipInfo 才记）
-- 记哪些：图纸 / 配方类（ProfRecipes 认得的，或物品类别 = 配方）+ 所有要替代货币付的东西（青睐 / 代币兑换）；普通金币商品不记。
-- ⛔ 不记角色名 / 服务器名；保密值（ns.Secret）不记；每个商人最多 VP_MAX 件。⛔ 在 HOLD 里，游戏内验收完才进发行包。
-- 探针：/gi vp（看记了多少 + 最近一个商人）· /gi vp scan（商人窗口开着时重扫一遍）
local _, ns = ...
-- 11-17 界面重构第 6a 期：功能开关「obs」—— 正文包成函数，读完存档关着就不跑（见 Features.lua 的 ns.FeatureDefer；正文没缩进是为了不动原有行）
local function body()

local V = {}
ns.ObsVendor = V

V.FAVOR = 3402          -- 货币「商人青睐」
V.VP_MAX = 80           -- 每个商人最多记这么多件（军需官全是配方也就五六十）
V.VP_TOTAL = 300        -- 标价总共最多留这么多条（Obs 存档 800 条是各类共用的，别把训练师 / 采集的挤掉），超了删最旧的标价
V.RECIPE_CLASS = 9      -- 物品类别：配方
V.last = nil            -- 最近一次扫描：{ npc, n, rec, fav, cur, gold, rep, t }

local STANDING = { "中立", "友善", "尊敬", "崇敬", "崇拜", "Neutral", "Friendly", "Honored", "Revered", "Exalted" }

local function clean(v)
    if v == nil or (ns.Secret and ns.Secret(v)) then return nil end
    return v
end
local function add(k, key, val)
    return ns.Obs and ns.Obs.Add and ns.Obs.Add(k, key, val) or false
end
local function where()
    local m = C_Map and C_Map.GetBestMapForUnit and C_Map.GetBestMapForUnit("player")
    if not m then return 0, 0, 0 end
    local ok, pos = pcall(C_Map.GetPlayerMapPosition, m, "player")
    if not ok or not pos then return m, 0, 0 end
    local x, y = pos:GetXY()
    return m, math.floor((x or 0) * 100 + 0.5), math.floor((y or 0) * 100 + 0.5)
end
local function unitNpc(unit)
    local guid = UnitGUID and clean(UnitGUID(unit))
    if not guid then return 0 end
    local kind, _, _, _, _, id = strsplit("-", guid)
    if kind ~= "Creature" and kind ~= "Vehicle" then return 0 end
    return tonumber(id) or 0
end

local function itemIdAt(i)
    if GetMerchantItemID then
        local ok, id = pcall(GetMerchantItemID, i)
        if ok and tonumber(clean(id)) then return tonumber(id) end
    end
    if GetMerchantItemLink then
        local ok, link = pcall(GetMerchantItemLink, i)
        link = ok and clean(link)
        local id = type(link) == "string" and link:match("item:(%d+)")
        if id then return tonumber(id) end
    end
end

-- 标价 / 一组几个 / 剩余数量：新接口 C_MerchantFrame.GetItemInfo（表）优先，老接口 GetMerchantItemInfo 兜底
local function infoAt(i)
    if C_MerchantFrame and C_MerchantFrame.GetItemInfo then
        local ok, t = pcall(C_MerchantFrame.GetItemInfo, i)
        if ok and type(t) == "table" then
            return clean(t.price), clean(t.stackCount), clean(t.numAvailable)
        end
    end
    if GetMerchantItemInfo then
        local ok, _, _, price, qty, avail = pcall(GetMerchantItemInfo, i)
        if ok then return clean(price), clean(qty), clean(avail) end
    end
end

local function isRecipe(id)
    if ns.ProfRecipeOfItem and ns.ProfRecipeOfItem(id) then return true end
    local f = (C_Item and C_Item.GetItemInfoInstant) or GetItemInfoInstant
    if f then
        local ok, _, _, _, _, _, cls = pcall(f, id)
        if ok and tonumber(cls) == V.RECIPE_CLASS then return true end
    end
    return false
end

local favorName
local function isFavorCost(link, name)
    if type(link) == "string" and link:find("currency:" .. V.FAVOR, 1, true) then return true end
    if favorName == nil and C_CurrencyInfo and C_CurrencyInfo.GetCurrencyInfo then
        local ok, info = pcall(C_CurrencyInfo.GetCurrencyInfo, V.FAVOR)
        favorName = ok and type(info) == "table" and clean(info.name) or false
    end
    return favorName and name == favorName or false
end

-- 替代货币串：c<货币ID>x<n> / i<物品ID>x<n>，按字面排序（同一件东西每台设备拼出来一样）
local function costsAt(i)
    if not (GetMerchantItemCostInfo and GetMerchantItemCostItem) then return "", false end
    local ok, cn = pcall(GetMerchantItemCostInfo, i)
    cn = ok and tonumber(clean(cn)) or 0
    local parts, fav = {}, false
    for j = 1, math.min(cn, 5) do
        local ok2, _, value, link, name = pcall(GetMerchantItemCostItem, i, j)
        value, link, name = ok2 and tonumber(clean(value)), ok2 and clean(link), ok2 and clean(name)
        if value and value > 0 then
            local cid = type(link) == "string" and tonumber(link:match("currency:(%d+)"))
            local iid = type(link) == "string" and tonumber(link:match("item:(%d+)"))
            if not cid and isFavorCost(link, name) then cid = V.FAVOR end
            if cid then
                parts[#parts + 1] = "c" .. cid .. "x" .. value
                if cid == V.FAVOR then fav = true end
            elseif iid then
                parts[#parts + 1] = "i" .. iid .. "x" .. value
            end
        end
    end
    table.sort(parts)
    return table.concat(parts, "+"), fav
end

-- 声望要求：鼠标提示里「需要 XX - 尊敬」那行（读不到 C_TooltipInfo 就不记）
local function repAt(i)
    if not (C_TooltipInfo and C_TooltipInfo.GetMerchantItem) then return nil end
    local ok, data = pcall(C_TooltipInfo.GetMerchantItem, i)
    if not ok or type(data) ~= "table" or type(data.lines) ~= "table" then return nil end
    for _, ln in ipairs(data.lines) do
        local t = type(ln) == "table" and clean(ln.leftText)
        if type(t) == "string" and t:find("-", 1, true) then
            for _, w in ipairs(STANDING) do
                if t:find(w, 1, true) then return t:sub(1, 60) end
            end
        end
    end
end

-- 标价（vp / vr）超过 VP_TOTAL 条：删最旧的，只删这两类
function V.Trim()
    local D = ns.db and ns.db.obs
    if not D then return 0 end
    local list = {}
    for id, r in pairs(D) do
        if r.k == "vp" or r.k == "vr" then list[#list + 1] = { id = id, t = r.t or 0 } end
    end
    if #list <= V.VP_TOTAL then return 0 end
    table.sort(list, function(a, b) return a.t < b.t end)
    local n = #list - V.VP_TOTAL
    for i = 1, n do D[list[i].id] = nil end
    return n
end

function V.Scan()
    if not GetMerchantNumItems then return 0, "noapi" end
    local npc = unitNpc("npc")
    if npc == 0 then return 0, "nonpc" end
    local ok, n = pcall(GetMerchantNumItems)
    n = ok and tonumber(clean(n)) or 0
    local s = { npc = npc, name = clean(UnitName and UnitName("npc")), n = n, rec = 0, fav = 0, cur = 0, gold = 0, rep = 0, miss = 0, t = time() }
    local added = 0
    for i = 1, n do
        if s.rec >= V.VP_MAX then break end
        local id = itemIdAt(i)
        if id then
            local costs, fav = costsAt(i)
            if costs ~= "" or isRecipe(id) then
                local price, qty, avail = infoAt(i)
                price = tonumber(price)
                if price == nil and costs == "" then
                    s.miss = s.miss + 1          -- 物品信息还没缓存：等 MERCHANT_SHOW 后的那次重扫
                else
                    local flags = ""
                    if tonumber(avail) and tonumber(avail) >= 0 then flags = flags .. "L" end
                    if tonumber(qty) and tonumber(qty) > 1 then flags = flags .. "S" .. tonumber(qty) end
                    if add("vp", npc .. "|" .. id, tostring(price or 0) .. "|" .. costs .. "|" .. flags) then added = added + 1 end
                    s.rec = s.rec + 1
                    if fav then s.fav = s.fav + 1 elseif costs ~= "" then s.cur = s.cur + 1 end
                    if (price or 0) > 0 then s.gold = s.gold + 1 end
                    local rep = repAt(i)
                    if rep then
                        add("vr", npc .. "|" .. id, rep)
                        s.rep = s.rep + 1
                    end
                end
            end
        end
    end
    if s.rec > 0 then
        local m, x, y = where()
        add("vn", tostring(npc), m .. ":" .. x .. ":" .. y .. ":" .. (s.name or ""))
    end
    V.Trim()
    V.last = s
    return added, s
end

local function count(k)
    local n = 0
    for _, r in pairs((ns.db and ns.db.obs) or {}) do
        if r.k == k then n = n + 1 end
    end
    return n
end

function V.Probe(rest)
    if rest == "scan" then
        if not (MerchantFrame and MerchantFrame:IsShown()) then
            ns.Print(ns.L("先打开一个商人窗口再 /gi vp scan", "Open a vendor window first, then /gi vp scan"))
            return
        end
        local _, s = V.Scan()
        if type(s) ~= "table" then ns.Print("vp scan: " .. tostring(s)) end
    end
    ns.Print(string.format(ns.L("商人标价记录：标价 %d 条 · 商人 %d 个 · 声望要求 %d 条", "Vendor prices: %d prices · %d vendors · %d rep reqs"),
        count("vp"), count("vn"), count("vr")))
    local s = V.last
    if s then
        ns.Print(string.format(ns.L("最近：%s（#%d）共 %d 件商品，记了 %d 件：商人青睐 %d · 其他货币 %d · 金币 %d · 声望要求 %d · 信息没加载 %d",
                "Last: %s (#%d) %d items, recorded %d: favor %d · other currency %d · gold %d · rep %d · not loaded %d"),
            s.name or "?", s.npc, s.n, s.rec, s.fav, s.cur, s.gold, s.rep, s.miss))
    else
        ns.Print(ns.L("还没扫过商人：找个卖图纸的商人或军需官打开窗口", "No vendor scanned yet: open a recipe vendor or quartermaster"))
    end
end

ns.ExtraSlash = ns.ExtraSlash or {}
ns.ExtraSlash.vp = function(rest) pcall(V.Probe, rest) end

table.insert(ns.modules, function()
    local f = CreateFrame("Frame")
    pcall(f.RegisterEvent, f, "MERCHANT_SHOW")     -- ⛔ 容错注册：客户端没有的事件名会报错
    ns._obsVendorEvent = function(_, e)
        if e ~= "MERCHANT_SHOW" then return end
        pcall(V.Scan)
        -- 物品信息没缓存的那几件：过一会儿再扫一遍（同一条 Obs.Add 只加次数，不重复）
        if C_Timer and C_Timer.After then
            C_Timer.After(1.5, function()
                if MerchantFrame and MerchantFrame:IsShown() then pcall(V.Scan) end
            end)
        end
    end
    f:SetScript("OnEvent", ns._obsVendorEvent)
end)
end
if ns.FeatureDefer then ns.FeatureDefer("obs", body) else body() end
