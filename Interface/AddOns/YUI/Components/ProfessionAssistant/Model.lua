local ADDON_NAME, YUI = ...
YUI = _G.YUI or YUI
local bootstrap = _G.YUI_CORE_EMBED_STATE and _G.YUI_CORE_EMBED_STATE[ADDON_NAME]
if not YUI or not YUI.IsForever or (bootstrap and bootstrap.productEnabled == false) then return end
local M = {}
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

function M.Add(state, item)
    if not item or state.protected[item.guid] or M.Contains(state, item.guid) or M.Capacity(state) == 0 then return false end
    -- Only a successful addition starts the next batch; pending equipment survives.
    for i = 1, 9 do
        if state.slots[i] and state.slots[i].done then state.slots[i] = nil end
    end
    for i = 1, 9 do
        if not state.slots[i] then
            state.slots[i] = { item = item }
            return true
        end
    end
    return false
end

function M.SetProtected(state, guid, protect)
    state.protected[guid] = protect and true or nil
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
    for i = 1, 9 do
        local entry = state.slots[i]
        if entry and not entry.done and entry.item.guid ~= busyGUID then
            if not state.protected[entry.item.guid] and byGUID[entry.item.guid] then entry.item = byGUID[entry.item.guid]
            else state.slots[i] = nil end
        end
    end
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
        if state.protected[item.guid] then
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

function M.Complete(state, guid, loot, lootValue)
    local index = M.Contains(state, guid)
    if not index then return false end
    state.slots[index].done = true
    state.slots[index].loot = loot or {}
    state.slots[index].lootValue = lootValue
    return true
end

-- Source identity is mandatory: unrelated corpse loot must never become a result.
function M.OwnsLoot(attempt, sources)
    if not attempt or not attempt.succeeded then return false end
    for _, guid in ipairs(sources) do if guid ~= attempt.guid then return false end end
    return #sources > 0
end
