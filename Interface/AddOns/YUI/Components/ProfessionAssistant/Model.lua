local ADDON_NAME, YUI = ...
YUI = _G.YUI or YUI
local bootstrap = _G.YUI_CORE_EMBED_STATE and _G.YUI_CORE_EMBED_STATE[ADDON_NAME]
if not YUI or not YUI.IsForever or (bootstrap and bootstrap.productEnabled == false) then return end
local M, Result = {}, YUI.ProfessionResult
YUI.ProfessionAssistantModel = M

function M.New()
    return { slots = {}, quality = 2, qualityLimit = 0, maxLevel = 0, protected = {}, levels = {} }
end

function M.Contains(state, guid)
    for i = 1, 9 do
        local entry = state.slots[i]
        if entry and not entry.done and entry.item.guid == guid then return i end
    end
end

function M.Capacity(state)
    local count = 0
    for i = 1, 9 do
        local entry = state.slots[i]
        if not entry or entry.done then count = count + 1 end
    end
    return count
end

function M.Mark(item)
    if item.gearSet then return "set" end
    if item.equipped then return "wear" end
    if item.vendorGain then return "vendor" end
end

function M.SameComparison(a, b)
    return a == b or (a ~= nil and b ~= nil and a.slot == b.slot and a.level == b.level and a.quality == b.quality)
end

-- 确认只跟随本次队列条目。新加入的方案或新的对比对象需要再次确认。
function M.Approved(item, approved)
    if not item.gearSet and not item.equipped then return true end
    if not approved or approved.guid ~= item.guid or approved.link ~= item.link then return false end
    if item.gearSet and item.gearSet ~= approved.gearSet then return false end
    return not item.equipped or M.SameComparison(item.equipped, approved.equipped)
end

function M.IsProtected(state, item)
    local override = state.protected[item.guid]
    if override ~= nil then return override end
    return item.defaultProtected == true
end

function M.Add(state, item, approved)
    if not item or M.IsProtected(state, item) or M.Contains(state, item.guid) or M.Capacity(state) == 0 then return false end
    if not M.Approved(item, approved) then return false end
    -- Only a successful addition starts the next batch; pending equipment survives.
    state.summary = nil
    for i = 1, 9 do
        if state.slots[i] and state.slots[i].done then state.slots[i] = nil end
    end
    for i = 1, 9 do
        if not state.slots[i] then
            state.slots[i] = { item = item, approved = approved }
            return true
        end
    end
    return false
end

-- 数量和实际批量入队共用筛选条件，已入队的物品不计入跳过数。
function M.Batch(state, list, enqueue)
    local count, skipped, capacity = 0, 0, M.Capacity(state)
    if state.protectedOnly then return 0, 0 end
    for _, item in ipairs(list) do
        if not M.IsProtected(state, item) and not M.Contains(state, item.guid) then
            if M.Mark(item) then
                skipped = skipped + 1
            elseif count < capacity and (not enqueue or M.Add(state, item)) then
                count = count + 1
            end
        end
    end
    return count, skipped
end

function M.SetProtected(state, guid, protect, defaultProtected)
    state.protected[guid] = protect and true or nil
    -- 只有玩家主动解除默认保护时才保存 false，按 GUID 区分同名装备。
    if defaultProtected and not protect then state.protected[guid] = false end
    if protect then
        local index = M.Contains(state, guid)
        if index then state.slots[index] = nil end
    end
end

function M.Next(state)
    for i = 1, 9 do
        local entry = state.slots[i]
        if entry and not entry.done then return entry, i end
    end
end

function M.Reconcile(state, byGUID, busyGUID)
    local changed = false
    for i = 1, 9 do
        local entry = state.slots[i]
        if entry and not entry.done and entry.item.guid ~= busyGUID then
            local live = byGUID[entry.item.guid]
            if not live or M.IsProtected(state, live) then
                state.slots[i] = nil
            elseif not M.Approved(live, entry.approved) then
                state.slots[i], changed = nil, true
            else
                entry.item = live
                if not live.gearSet and not live.equipped then entry.approved = nil end
            end
        end
    end
    return changed
end

local function ItemOrder(a, b)
    if a.level ~= b.level then return a.level < b.level end
    if a.quality ~= b.quality then return a.quality < b.quality end
    if a.bag ~= b.bag then return (a.bag or 0) < (b.bag or 0) end
    if a.slot ~= b.slot then return (a.slot or 0) < (b.slot or 0) end
    return a.guid < b.guid
end

function M.Filter(state, items)
    local eligible, protected, levels, seen = {}, {}, {}, {}
    local lowest = 4
    for _, item in ipairs(items) do
        if M.IsProtected(state, item) then
            protected[#protected + 1] = item
        else
            if not seen[item.level] then
                seen[item.level] = true
                levels[#levels + 1] = item.level
            end
            if state.maxLevel == 0 or item.level <= state.maxLevel then
                lowest = math.min(lowest, item.quality)
                eligible[#eligible + 1] = item
            end
        end
    end
    state.quality = state.qualityLimit > 0 and state.qualityLimit or (#eligible > 0 and lowest or 2)
    table.sort(levels)
    state.levels = levels
    local result = {}
    for _, item in ipairs(eligible) do
        if item.quality <= state.quality then result[#result + 1] = item end
    end
    table.sort(result, ItemOrder)
    table.sort(protected, ItemOrder)
    return result, protected
end

function M.Clear(state)
    for i = 1, 9 do state.slots[i] = nil end
    state.summary = nil
end

function M.Complete(state, guid, loot, lootValue, estimate)
    local index = M.Contains(state, guid)
    if not index then return false end
    local entry = state.slots[index]
    entry.done, entry.loot, entry.lootValue = true, loot or {}, lootValue
    entry.comparison = Result.Compare(lootValue, estimate)
    state.summary = Result.Add(state.summary, lootValue, entry.comparison)
    return true, index
end

-- Source identity is mandatory: unrelated corpse loot must never become a result.
function M.OwnsLoot(attempt, sources)
    if not attempt or not attempt.succeeded then return false end
    for _, guid in ipairs(sources) do if guid ~= attempt.guid then return false end end
    return #sources > 0
end
