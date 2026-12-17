-- 10-25 专业攻略（烹饪篇）的数据缺口 → 游戏内观测众包（用户：「数据不全的，可以众包采集」）
-- 和 Obs.lua 同一条通道：ns.Obs.Add 记下来 → 掉落导出串 GIFD1 的 ob 字段 → 更新器上传（更新器不用发版）
-- → 服务端 gi_fv_obs 按设备数汇总，≥2 台一致才进数据。攻略页上标「待众包确认」的都靠这几类补：
--   fr 声望    贸易组织（联盟 2586 艾泽拉斯贸易局 / 部落 2587 杜隆塔尔补给后勤部）的声望变化消息：一次涨多少
--              （视频说第一次填满货箱送的纸条交了给 2000；客户端「伪造交货回执」的数值对不上，要实测）
--   mc 青睐价  商人卖的东西里要「商人青睐」付的：每件要多少（配方价目现在只有社区整理）；mc npc:<id> = 这个商人在哪
--              另外盯几样按金币卖的专业物品（OP.ITEMS，如中级烹饪教材）：谁卖、卖多少铜（值 g:<铜>）
--   qg 接任务  专业任务（攻略里标了的任务 ID）由哪个 NPC 给、在哪、接的时候角色几级（烹饪 225 任务「蚌肉大餐」视频和经典数据说法不同）
-- ⛔ 不记角色名 / 服务器名；系统消息里带自己名字的不记。⛔ 在 HOLD 里，游戏内验收完才进发行包。
local _, ns = ...
-- 11-17 界面重构第 6a 期：功能开关「obs」—— 正文包成函数，读完存档关着就不跑（见 Features.lua 的 ns.FeatureDefer；正文没缩进是为了不动原有行）
local function body()

local OP = {}
ns.ObsProf = OP

OP.FACTIONS = { 2586, 2587 }      -- 艾泽拉斯贸易局（联盟） / 杜隆塔尔补给后勤部（部落），freight.json orgs
OP.FAVOR = 3402                    -- 货币「商人青睐」
OP.QUESTS = { [6610] = true, [6611] = true, [6612] = true }   -- 蚌肉大餐 + 两条前置（烹饪 225 → 300）；攻略数据里 crowd.quests 会追加
OP.ITEMS = { [16072] = true }      -- 中级烹饪教材（150 → 225 要买的书）；攻略数据里 crowd.items 会追加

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
local function lv() return (UnitLevel and clean(UnitLevel("player"))) or 0 end

-- 攻略数据里标了「待众包」的任务一起盯（GuideData.profs.guides.<k>.crowd.quests）
local function watchQuests()
    local W = {}
    for id in pairs(OP.QUESTS) do W[id] = true end
    local G = ns.GuideData
    local P = G and type(G.profs) == "table" and type(G.profs.guides) == "table" and G.profs.guides or nil
    for _, pg in pairs(P or {}) do
        local c = type(pg) == "table" and type(pg.crowd) == "table" and pg.crowd or nil
        for _, id in ipairs(c and type(c.quests) == "table" and c.quests or {}) do
            id = tonumber(id)
            if id then W[id] = true end
        end
    end
    return W
end
OP.WatchQuests = watchQuests

-- 组织名（当前客户端语言）→ ID：只在本机用来认声望消息，不上传
local names = {}
function OP.Factions()
    if not GetFactionInfoByID then return 0 end
    local n = 0
    for _, id in ipairs(OP.FACTIONS) do
        local ok, name = pcall(GetFactionInfoByID, id)
        name = ok and clean(name) or nil
        if type(name) == "string" and name ~= "" then
            names[name] = id
            n = n + 1
        end
    end
    return n
end

-- ---------- fr 声望变化 ----------
function OP.RepMsg(_, msg)
    msg = clean(msg)
    if type(msg) ~= "string" then return end
    if not next(names) then OP.Factions() end
    local me = UnitName and clean(UnitName("player"))
    if me and msg:find(me, 1, true) then return end
    for name, id in pairs(names) do
        if msg:find(name, 1, true) then
            local amt = tonumber(msg:match("([0-9]+)"))   -- ⛔ 别用 %d：Windows 的 C 区域设置下会把中文的高位字节也当数字
            if amt then
                if msg:find("降低", 1, true) or msg:find("減少", 1, true) or msg:lower():find("decrease", 1, true) then amt = -amt end
                add("fr", tostring(id), tostring(amt))
            end
            return
        end
    end
end

-- ---------- mc 商人青睐价目 ----------
local function favorName()
    local C = C_CurrencyInfo
    if C and C.GetCurrencyInfo then
        local ok, info = pcall(C.GetCurrencyInfo, OP.FAVOR)
        if ok and type(info) == "table" and clean(info.name) then return info.name end
    end
end
local function itemIdAt(i)
    if GetMerchantItemID then
        local ok, id = pcall(GetMerchantItemID, i)
        if ok and tonumber(id) then return tonumber(id) end
    end
    if GetMerchantItemLink then
        local ok, link = pcall(GetMerchantItemLink, i)
        local id = ok and type(link) == "string" and link:match("item:(%d+)")
        if id then return tonumber(id) end
    end
end
local function watchItems()
    local W = {}
    for id in pairs(OP.ITEMS) do W[id] = true end
    local G = ns.GuideData
    local P = G and type(G.profs) == "table" and type(G.profs.guides) == "table" and G.profs.guides or nil
    for _, pg in pairs(P or {}) do
        local c = type(pg) == "table" and type(pg.crowd) == "table" and pg.crowd or nil
        for _, id in ipairs(c and type(c.items) == "table" and c.items or {}) do
            id = tonumber(id)
            if id then W[id] = true end
        end
    end
    return W
end
function OP.Merchant()
    if not (GetMerchantNumItems and GetMerchantItemCostInfo and GetMerchantItemCostItem) then return 0 end
    local npc = unitNpc("npc")
    if npc == 0 then return 0 end
    local fav = favorName()
    local watch = watchItems()
    local ok, n = pcall(GetMerchantNumItems)
    n = ok and tonumber(n) or 0
    local added, any = 0, false
    for i = 1, n do
        local wid = itemIdAt(i)
        if wid and watch[wid] and GetMerchantItemInfo then
            local okp, _, _, price = pcall(GetMerchantItemInfo, i)
            if okp and tonumber(price) then
                any = true
                if add("mc", npc .. "|" .. wid, "g:" .. tostring(price)) then added = added + 1 end
            end
        end
        local ok2, cn = pcall(GetMerchantItemCostInfo, i)
        cn = ok2 and tonumber(cn) or 0
        for j = 1, cn do
            local ok3, _, value, link, cname = pcall(GetMerchantItemCostItem, i, j)
            if ok3 then
                link, cname = clean(link), clean(cname)
                local isFav = (type(link) == "string" and link:find("currency:" .. OP.FAVOR, 1, true))
                    or (fav and cname == fav)
                local id = isFav and itemIdAt(i)
                if id and tonumber(value) then
                    any = true
                    if add("mc", npc .. "|" .. id, OP.FAVOR .. ":" .. tostring(value)) then added = added + 1 end
                end
            end
        end
    end
    if any then
        local m, x, y = where()
        add("mc", "npc:" .. npc, m .. ":" .. x .. ":" .. y)
    end
    return added
end

-- ---------- qg 专业任务接取人 ----------
function OP.QuestDetail()
    local id = GetQuestID and tonumber((select(2, pcall(GetQuestID))))
    if not id or not watchQuests()[id] then return false end
    local m, x, y = where()
    return add("qg", tostring(id), unitNpc("npc") .. ":" .. m .. ":" .. x .. ":" .. y .. ":" .. lv())
end

table.insert(ns.modules, function()
    local f = CreateFrame("Frame")
    -- ⛔ 事件一律容错注册：《无限》客户端没有的事件名会报错
    for _, e in ipairs({ "PLAYER_ENTERING_WORLD", "UPDATE_FACTION", "CHAT_MSG_COMBAT_FACTION_CHANGE", "MERCHANT_SHOW", "QUEST_DETAIL" }) do
        pcall(f.RegisterEvent, f, e)
    end
    local seen
    ns._obsProfEvent = function(_, e, ...)
        if e == "PLAYER_ENTERING_WORLD" or e == "UPDATE_FACTION" then
            if e == "UPDATE_FACTION" and seen then return end   -- 名字一次就够，声望条每次变动都会触发
            pcall(OP.Factions)
            if next(names) then seen = true end
        elseif e == "CHAT_MSG_COMBAT_FACTION_CHANGE" then pcall(OP.RepMsg, nil, ...)
        elseif e == "MERCHANT_SHOW" then pcall(OP.Merchant)
        elseif e == "QUEST_DETAIL" then pcall(OP.QuestDetail)
        end
    end
    f:SetScript("OnEvent", ns._obsProfEvent)
end)
end
if ns.FeatureDefer then ns.FeatureDefer("obs", body) else body() end
