local YUI = _G.YUI
local B = YUI and YUI.YBags
if not B or not YUI.IsForever then return end

local A, S, Item = YUI.API.Bags, YUI.API.Security, YUI.API.Item
local M = {}
B.CrateModel = M

-- 背包可以先于贸易局加载。只缓存配方索引，库存与报价均由调用方按需刷新。
local indexed, relevant
local function Recipes()
    local data = YUI.AuctionHelperTradeData
    if type(data) ~= "table" or type(data.Load) ~= "function" then return end
    local loaded = data:Load()
    local crates = loaded and loaded.crates
    if type(crates) ~= "table" or not crates[1] then return end
    if crates ~= indexed then
        local ids = {}
        for _, recipe in ipairs(crates) do
            if not recipe.id or not recipe.options or not recipe.options[1] then return end
            ids[recipe.id] = true
            for _, option in ipairs(recipe.options) do
                if not option[1] or not option[2] or option[2] < 1 then return end
                ids[option[1]] = true
            end
        end
        indexed, relevant = crates, ids
    end
    return crates
end

local function AddStack(snapshot, item)
    local id = item.itemID
    local group = snapshot[id]
    if not group then
        group = { total = 0, slots = {}, blocked = false, name = item.name, icon = item.icon }
        snapshot[id] = group
    end
    -- 配置可能在操作期间改变，记录扫描当时每格的保护状态。
    item.crateProtected = not item.guid or item.guid == "" or B.Actions:Protected(item) or false
    if item.crateProtected then group.blocked = true end
    group.total = group.total + item.count
    group.slots[#group.slots + 1] = item
    if not group.best or item.count > group.best.count then group.best = item end
end

function M.Scan()
    if not Recipes() or not B.Actions or not B:GetConfig() then return nil end
    local snapshot = { sealed = 0, seals = {}, locked = false }
    local visited = 0
    for _, bag in ipairs(A.GetCarryBags(false)) do
        local size = S.SafeNumber(C_Container.GetContainerNumSlots(bag))
        if not size or size < 0 or size > 512 or size % 1 ~= 0 then return nil end
        visited = visited + size
        for slot = 1, size do
            local id = C_Container.GetContainerItemID(bag, slot)
            if S.IsSecretValue(id) then return nil end
            if id then
                local sealed = id >= 248765 and id <= 248779
                if sealed or relevant[id] then
                    local item, err = A.Slot(bag, slot)
                    if err or not item or item.itemID ~= id or item.bag ~= bag or item.slot ~= slot
                        or not item.count or item.count < 1 then return nil end
                    if item.locked then snapshot.locked = true end
                    if sealed then
                        snapshot.sealed = snapshot.sealed + item.count
                        snapshot.seals[id] = (snapshot.seals[id] or 0) + item.count
                    else
                        AddStack(snapshot, item)
                    end
                end
            end
        end
    end
    if visited > 0 then return snapshot end
end

local function SameSlot(a, b)
    return a ~= nil and b ~= nil and a.itemID ~= nil and a.itemID == b.itemID
        and type(a.guid) == "string" and a.guid ~= "" and a.guid == b.guid
        and a.bag ~= nil and a.bag == b.bag and a.slot ~= nil and a.slot == b.slot
end

function M.Same(a, b)
    return SameSlot(a, b) and a.count ~= nil and a.count == b.count
end

-- 固定格序允许逐堆对账。只允许原 best 减少，整堆耗尽时跳过它，
-- 余量即使已不再是最大堆，也必须留在同一格且 GUID 不变。
local function MatchesGroup(before, after, id, spent)
    local a, b = before[id], after[id]
    if not a or not a.slots or not a.best or not a.best.count or not a.total then return false end
    if b and (not b.slots or not b.total) then return false end
    if spent > 0 and a.blocked then return false end
    if (a.blocked or false) ~= (b and b.blocked or false) then return false end
    if a.total - spent ~= (b and b.total or 0) or a.best.count < spent then return false end
    local index, found = 1, false
    for _, item in ipairs(a.slots) do
        if item.itemID ~= id or not item.guid or item.guid == "" then return false end
        local remaining = item.count
        if M.Same(item, a.best) then
            remaining = remaining - spent
            found = true
        end
        if remaining > 0 then
            local current = b and b.slots[index]
            if not SameSlot(item, current) or current.count ~= remaining
                or item.crateProtected ~= current.crateProtected then return false end
            index = index + 1
        end
    end
    return found and index - 1 == (b and #b.slots or 0)
end

function M.Unchanged(before, after, entry)
    return before ~= nil and after ~= nil and entry ~= nil and before.sealed ~= nil
        and before.sealed == after.sealed and MatchesGroup(before, after, entry.box, 0)
        and MatchesGroup(before, after, entry.mat, 0)
end

function M.Receipt(before, after, entry)
    return before ~= nil and after ~= nil and not before.locked and not after.locked
        and entry ~= nil and entry.box ~= entry.mat and type(entry.need) == "number" and entry.need > 0
        and type(before.sealed) == "number" and after.sealed == before.sealed + 1
        and MatchesGroup(before, after, entry.box, 1) and MatchesGroup(before, after, entry.mat, entry.need)
end

local MAX_INTEGER = 9007199254740991
local function Positive(value)
    local n = S.SafeNumber(value)
    return n and n > 0 and n <= MAX_INTEGER and n % 1 == 0 and n or nil
end

-- 与贸易局共用缓存口径。仅取本服完整、未强制延长的快照，数量须覆盖一箱。
local function SnapshotPrice(supply, id, need, now)
    local q = supply(id)
    if type(q) ~= "table" or S.IsSecretValue(q) or S.CanAccessTable(q) == false
        or S.SafeBoolean(q.complete) ~= true or S.IsSecretValue(q.forced) or q.forced then return end
    local stamp, expires = Positive(q.observedAt), Positive(q.expiresAt)
    if not stamp or stamp > now or now - stamp > 86400 or not expires or expires <= now
        or (Positive(q.quantity) or 0) < need then return end
    return Positive(q.lowest) or Positive(q.market)
end

local function DailyPrice(api, id)
    if S.SafeNumber(api.GetAuctionAgeByItemID("YUI", id)) == 0 then
        return Positive(api.GetAuctionPriceByItemID("YUI", id))
    end
end

local function BoxPrice(supply, now, daily, id, need)
    local ok, price
    if now then ok, price = pcall(SnapshotPrice, supply, id, need, now) end
    if (not ok or not price) and daily then ok, price = pcall(DailyPrice, daily, id) end
    if ok and price and price <= MAX_INTEGER / need then return price * need end
end

local function Details(group, id)
    local name, icon = group and group.name, group and group.icon
    if not name or name == "" then name = Item.GetNameByID and S.SafeString(Item.GetNameByID(id)) end
    if not icon then icon = Item.GetIcon and S.SafeNumber(Item.GetIcon(id)) end
    return name and name ~= "" and name or "#" .. id, icon or 134400
end

local function Unavailable(box, mat, need, level, required, id)
    if box.blocked or mat and mat.blocked then return "protected" end
    if not level or not required then return "unknown" end
    if level < required then return "level" end
    local limit = mat and mat.best and mat.best.maxStack or Item.GetMaxStackSize and S.SafeNumber(Item.GetMaxStackSize(id))
    if limit and limit > 0 and need > limit then return "limit" end
    if not mat or mat.total < need then return "missing" end
    if not limit or limit <= 0 or not mat.best or not box.best then return "unknown" end
end

-- 整箱部分直接计数，零头按合堆模块使用的物理堆叠键累计，避免合算绑定状态不同的材料。
local function Capacity(mat, need, total)
    local count = math.min(total, math.floor(mat.total / need))
    if mat.best.count >= need * count then return count end
    local ready, parts = 0, nil
    for _, item in ipairs(mat.slots) do
        ready = ready + math.floor(item.count / need)
        local rest = item.count % need
        if rest > 0 and item.link and item.link ~= "" then
            local key = B.Classification:StackKey(item)
            if key then
                parts = parts or {}
                rest = rest + (parts[key] or 0)
                if rest >= need then ready, rest = ready + 1, rest - need end
                parts[key] = rest
            end
        end
        if ready >= count then return count end
    end
    return ready
end

local function Prefer(entry, current, policy)
    if not current then return true end
    if (entry.count > 0) ~= (current.count > 0) then return entry.count > 0 end
    if policy == "price" and entry.count > 0 and entry.price ~= current.price then
        return (entry.price or math.huge) < (current.price or math.huge)
    end
    if entry.count ~= current.count then return entry.count > current.count end
    return entry.owned > current.owned
end

function M.Options(snapshot, policy, prefs)
    local rows = {}
    local recipes = snapshot and Recipes()
    if not recipes then return rows end
    local unit = YUI.API.Unit
    local level = unit and unit.GetPlayerLevel and unit.GetPlayerLevel()
    local bridge = type(_G.DF_NS) == "table" and _G.DF_NS.AuctionBridge
    local supply = type(bridge) == "table" and bridge.GetAuctionSupply
    local now = type(supply) == "function" and type(GetServerTime) == "function" and Positive(GetServerTime())
    local versions = type(_G.Auctionator) == "table" and _G.Auctionator.API
    local api = type(versions) == "table" and versions.v1
    local daily = type(api) == "table" and type(api.GetAuctionAgeByItemID) == "function"
        and type(api.GetAuctionPriceByItemID) == "function" and api
    for _, recipe in ipairs(recipes) do
        local box = snapshot[recipe.id]
        if box and box.total > 0 then
            local row = { box = recipe.id, total = box.total, choices = {} }
            row.name, row.icon = Details(box, recipe.id)
            local pinned = prefs and prefs[recipe.id]
            for _, option in ipairs(recipe.options) do
                local id, need = option[1], option[2]
                local mat = snapshot[id]
                local reason = Unavailable(box, mat, need, level, recipe.level, id)
                local count = reason and 0 or Capacity(mat, need, box.total)
                if not reason and count == 0 then reason = "unknown" end
                local entry = {
                    box = recipe.id, name = row.name, icon = row.icon, reward = recipe.reward,
                    mat = id, need = need, owned = mat and mat.total or 0, reason = reason, count = count,
                    price = BoxPrice(supply, now, daily, id, need),
                }
                entry.matName, entry.matIcon = Details(mat, id)
                row.choices[#row.choices + 1] = entry
                if pinned == id or not pinned and Prefer(entry, row.selected, policy) then row.selected = entry end
            end
            rows[#rows + 1] = row
        end
    end
    return rows
end
