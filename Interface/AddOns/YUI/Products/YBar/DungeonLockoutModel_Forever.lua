local YUI = _G.YUI
if not YUI.IsForever then return end

local Model = { Limit = 2, Window = 60 * 60 }
YUI.YBar.DungeonLockoutModel = Model

local RESET_WINDOW = 10 * 60
local KEEP = 24 * 60 * 60
local MAX_RECORDS = 200
local MAX_PREVIOUS_IDENTITIES = 4
-- These maps can contain separately entered dungeon wings.
local SHARED_MAPS = { [229] = true, [329] = true, [429] = true }

function Model.Bind(store)
    if type(store.records) ~= "table" then store.records = {} end
    if type(store.resets) ~= "table" then store.resets = {} end
    if type(store.denial) ~= "table" then store.denial = nil end
    return store
end

function Model.GetRecountDeadline(store, now)
    local deadline = store.recountUntil
    if type(deadline) == "number" and deadline > now and deadline < math.huge then return deadline end
end

function Model.Prune(store, now)
    local records = store.records
    while records[1] and records[1].at < now - KEEP do
        table.remove(records, 1)
    end
    while #records > MAX_RECORDS do
        local discard = 1
        for index, row in ipairs(records) do
            if not row.base or row.void or row.base + Model.Window <= now then
                discard = index
                break
            end
        end
        table.remove(records, discard)
    end
    for key, reset in pairs(store.resets) do
        if reset.at < now - RESET_WINDOW then store.resets[key] = nil end
    end
    if store.denial and store.denial.at < now - KEEP then store.denial = nil end
end

local function Append(store, row)
    store.records[#store.records + 1] = row
    Model.Prune(store, row.at)
    return row
end

function Model.Reset(store, character, name, now)
    local key = character .. ":" .. name
    local cutoff = now - 2
    local old = store.resets[key]
    if old and old.at >= cutoff then return end
    -- Keep suppressing a duplicate after an entry consumes the reset evidence.
    for index = #store.records, 1, -1 do
        local row = store.records[index]
        if row.at < cutoff then break end
        if row.source == "reset" and row.character == character and row.name == name then return end
    end
    store.resets[key] = { at = now }
    return Append(store, { character = character, name = name, at = now, source = "reset", reason = "reset_success" })
end

local function MatchesIdentity(identity, dungeon)
    return identity.map == dungeon.map and (identity.difficulty == nil or identity.difficulty == 0
        or dungeon.difficulty == nil or identity.difficulty == dungeon.difficulty)
end

local function MatchesDungeon(row, dungeon)
    if row.name ~= dungeon.name then return false end
    if MatchesIdentity(row, dungeon) then return true end
    if row.previousIdentities then
        for _, identity in ipairs(row.previousIdentities) do
            if MatchesIdentity(identity, dungeon) then return true end
        end
    end
    return false
end

function Model.UpdateVisitIdentity(row, dungeon)
    local map, difficulty = dungeon.map, dungeon.difficulty
    if row.map == map and row.difficulty == difficulty then return end
    -- Keep the identities observed in this visit so a later loading sequence
    -- can match from its first snapshot. Filling in an unknown difficulty
    -- on the same map is a correction and needs no wildcard alias.
    if row.map ~= map or (row.difficulty and row.difficulty ~= 0) then
        local previous = row.previousIdentities or {}
        row.previousIdentities = previous
        for index, identity in ipairs(previous) do
            if identity.map == map and identity.difficulty == difficulty then
                table.remove(previous, index)
                break
            end
        end
        if #previous >= MAX_PREVIOUS_IDENTITIES then table.remove(previous, 1) end
        previous[#previous + 1] = { map = row.map, difficulty = row.difficulty }
    end
    row.map, row.difficulty = map, difficulty
end

local function FindRecentVisit(store, character, dungeon, now, restoring, visitParties)
    local sharedMap = visitParties and SHARED_MAPS[dungeon.map]
    local restoreDuringRecount = restoring and Model.GetRecountDeadline(store, now)
    local related
    for i = #store.records, 1, -1 do
        local row = store.records[i]
        if not restoring and row.at <= now - Model.Window then break end
        if row.character == character and row.source == "enter" and (row.reason ~= "ghost" or restoreDuringRecount) then
            if MatchesDungeon(row, dungeon) then return row, related end
            if not related and sharedMap and row.name ~= dungeon.name and visitParties[row] ~= nil
                and MatchesIdentity(row, dungeon) then
                related = row
            end
        end
    end
    return nil, related
end

function Model.Enter(store, character, dungeon, now, restoring, ghost, visitParties, party)
    local records = store.records
    local recent, related = FindRecentVisit(store, character, dungeon, now, restoring, visitParties)
    -- Keep an instance already occupied at reload out of the new ledger unless it has a tracked visit.
    if restoring and not recent and Model.GetRecountDeadline(store, now) then return end
    local row = {
        character = character, name = dungeon.name, map = dungeon.map, difficulty = dungeon.difficulty,
        at = now, source = "enter",
    }
    local resetKey = character .. ":" .. dungeon.name
    local reset = store.resets[resetKey]
    local samePartyVisit
    if ghost then
        row.reason = "ghost"
    elseif restoring then
        -- Logging in inside an existing dungeon does not establish a fresh entry.
        row.reason = recent and "resumed" or "review"
        local previous = records[#records]
        if previous and previous.character == character and previous.source == "enter"
            and MatchesDungeon(previous, dungeon) then return previous end
    elseif reset and reset.at <= now and now - reset.at <= RESET_WINDOW then
        row.reason, row.base = "reset", reset.at
        store.resets[resetKey] = nil
    elseif recent then
        local previousParty = visitParties and visitParties[recent]
        row.reason = party and previousParty ~= nil and previousParty ~= party and "review" or "reentry"
        if previousParty == (party or false) then samePartyVisit = recent end
    elseif related then
        row.reason = "review"
    else
        row.reason, row.base = "entry", now
    end
    if row.base then store.denial = nil end
    return Append(store, row), samePartyVisit
end

function Model.Leave(store, character, dungeon, now)
    return Append(store, { character = character, name = dungeon.name, map = dungeon.map,
        difficulty = dungeon.difficulty, at = now, source = "exit" })
end

function Model.Manual(store, character, dungeon, now)
    return Append(store, { character = character, name = dungeon and dungeon.name, at = now,
        map = dungeon and dungeon.map, source = "manual", reason = "manual", base = now })
end

function Model.CanConfirm(row, now)
    return row and not row.void and row.source == "enter" and row.reason == "review"
        and row.at <= now and now < row.at + Model.Window
end

function Model.Confirm(row, now)
    if Model.CanConfirm(row, now) then
        row.base, row.reason = row.at, "confirmed"
        return true
    end
    return false
end

function Model.KeepPreviousVisit(row, now)
    if not Model.CanConfirm(row, now) then return false end
    row.reason = "same_visit"
    return true
end

function Model.IsActive(row, now)
    return row.base and not row.void and row.base <= now and row.base + Model.Window > now
end

function Model.Undo(store, now)
    for i = #store.records, 1, -1 do
        local row = store.records[i]
        if Model.IsActive(row, now) then
            row.void = true
            return true
        end
    end
    return false
end

local function Occupancy(store, now)
    local used, first, latest, second = 0, nil, nil, nil
    for _, row in ipairs(store.records) do
        if Model.IsActive(row, now) then
            local deadline = row.base + Model.Window
            used = used + 1
            first = not first and deadline or math.min(first, deadline)
            -- With a limit of two, the second-latest expiry frees a slot even
            -- when the local ledger contains more than two counted uses.
            if not latest or deadline >= latest then
                second, latest = latest, deadline
            elseif not second or deadline > second then
                second = deadline
            end
        elseif Model.CanConfirm(row, now) then
            local deadline = row.at + Model.Window
            first = not first and deadline or math.min(first, deadline)
        end
    end
    return used, first, second
end

function Model.Snapshot(store, now, corrected)
    local used, nextChange, retryAt = Occupancy(store, now)
    local denial = store.denial
    if denial then
        if not denial.untilAt or (corrected and denial.untilAt > now) then
            denial.untilAt = used >= Model.Limit and retryAt or nil
        end
        if not denial.untilAt then return "unknown", used, nil, nextChange end
        if denial.untilAt > now then
            return "denied", used, denial.untilAt, nextChange and math.min(nextChange, denial.untilAt) or denial.untilAt
        end
        if used < Model.Limit then return "retry", used, nil, nextChange end
    end
    if used >= Model.Limit then return "full", used, retryAt, nextChange end
    return "normal", used, nil, nextChange
end

function Model.Deny(store, character, now)
    if store.denial and store.denial.character == character and now - store.denial.at <= 3 then return false end
    local used, _, retryAt = Occupancy(store, now)
    store.denial = { character = character, at = now, untilAt = used >= Model.Limit and retryAt or nil }
    Append(store, { character = character, source = "denial", at = now })
    return true
end
