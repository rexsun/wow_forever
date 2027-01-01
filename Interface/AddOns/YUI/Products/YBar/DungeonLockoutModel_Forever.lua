local YUI = _G.YUI
if not YUI.IsForever then return end

local Model = { Limit = 2, Window = 60 * 60 }
YUI.YBar.DungeonLockoutModel = Model

-- A group may reset immediately and wait at the portal until a slot frees.
local RESET_WINDOW = Model.Window
local KEEP = 24 * 60 * 60
local MAX_RECORDS = 200
local MAX_PREVIOUS_IDENTITIES = 4
local COUNTED = { entry = true, reset = true, confirmed = true }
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

local function OwnsTicket(row)
    return COUNTED[row.reason] or row.reused
end

-- An open run uses a slot without a deadline. Older ledgers only have base,
-- so let those estimates expire normally instead of guessing a past exit.
function Model.IsActive(row, now)
    return not row.void and row.at <= now and (row.inside and OwnsTicket(row)
        or row.base and row.base + Model.Window > now)
end

-- Replay the bounded ledger only when the details change. Keep the two
-- longest uses on overflow, as in Occupancy. Never renumber the surviving
-- ticket when the other one expires, is undone or drops out of history.
function Model.CollectTickets(store, now, tickets, endings, pending)
    wipe(tickets)
    -- The hover tooltip needs the two current slots, without exit history.
    if endings then
        wipe(endings)
        wipe(pending)
    end
    for _, row in ipairs(store.records) do
        if not row.void and row.at <= now then
            local character = endings and row.character
            if character and row.source == "enter" and row.reason ~= "ghost" then
                pending[character] = row.base and row or nil
            elseif character and (row.source == "exit" or row.source == "reset") then
                local visit = pending[character]
                if visit and visit.name == row.name and visit.base == row.at then
                    endings[row] = visit
                    endings[visit] = row
                    pending[character] = nil
                end
            end
            if row.base or (row.inside and OwnsTicket(row)) then
                local a, b = tickets[1], tickets[2]
                if a and not Model.IsActive(a, row.at) then a, tickets[1] = nil, nil end
                if b and not Model.IsActive(b, row.at) then b, tickets[2] = nil, nil end
                local slot = row.ticket == 2 and 2 or 1
                if a and b then
                    slot = (a.base or math.huge) <= (b.base or math.huge) and 1 or 2
                    if (row.base or math.huge) < (tickets[slot].base or math.huge) then slot = nil end
                elseif tickets[slot] then
                    slot = 3 - slot
                end
                if slot then tickets[slot] = row end
            end
        end
    end
    if pending then wipe(pending) end
    local first, second = tickets[1], tickets[2]
    if first and not Model.IsActive(first, now) then first = nil end
    if second and not Model.IsActive(second, now) then second = nil end
    -- A late confirmation can insert an older use ahead of a visible one.
    -- Honor the existing number after selecting the two surviving uses.
    if (first and first.ticket == 2) or (second and second.ticket == 1) then
        first, second = second, first
    end
    tickets[1], tickets[2] = first, second
    if first and first.ticket ~= 1 then first.ticket = 1 end
    if second and second.ticket ~= 2 then second.ticket = 2 end
end

function Model.Prune(store, now)
    local records = store.records
    while records[1] and records[1].at < now - KEEP do
        table.remove(records, 1)
    end
    while #records > MAX_RECORDS do
        local discard = 1
        for index, row in ipairs(records) do
            if not row.inside and not Model.IsActive(row, now) then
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

local function OpenVisit(store, character)
    for i = #store.records, 1, -1 do
        local row = store.records[i]
        if row.character == character and row.inside then return row end
    end
end

local function Finish(row, now)
    row.inside = nil
    if row.reason == "review" then
        row.endedAt = now
    elseif OwnsTicket(row) then
        row.base = now
    end
end

-- A character can log out inside a run without an exit event. Only a new
-- counted visit on the account gives us a fallback end time for that run.
local function FinishOtherCharacters(store, visit)
    for _, row in ipairs(store.records) do
        if row.inside and row.character ~= visit.character and row.at <= visit.at then
            Finish(row, visit.at)
        end
    end
end

function Model.FinishVisit(store, character, now, name)
    local row = OpenVisit(store, character)
    if row and (not name or row.name == name) then
        Finish(row, now)
        return true
    end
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
    local ended = Model.FinishVisit(store, character, now, name)
    return Append(store, { character = character, name = name, at = now, source = "reset", reason = "reset_success" }), ended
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
        -- Exit order can differ from entry order. A long run can still be
        -- cooling down even when its entry predates the entire window.
        if row.character == character and row.source == "enter" and (row.reason ~= "ghost" or restoreDuringRecount)
            and (restoring or row.inside or (row.base or row.endedAt or row.at) > now - Model.Window) then
            if MatchesDungeon(row, dungeon) then return row, related end
            if not related and sharedMap and row.name ~= dungeon.name and visitParties[row] ~= nil
                and MatchesIdentity(row, dungeon) then
                related = row
            end
        end
    end
    return nil, related
end

-- Keep both history rows, but only the latest leg owns the ticket. An
-- unconfirmed or undone visit has no ticket to pass on.
local function ResumeTicket(store, previous, visit, returnedAt)
    returnedAt = returnedAt or visit.at
    if not previous or not previous.base or previous.base > returnedAt or not Model.IsActive(previous, returnedAt) then return end
    local previousDeadline = previous.base + Model.Window
    visit.reused, visit.ticket = true, previous.ticket
    previous.base = nil
    if not visit.inside then visit.base = visit.endedAt end
    local denial = store.denial
    if denial and denial.untilAt == previousDeadline then denial.untilAt = nil end
end

function Model.Enter(store, character, dungeon, now, restoring, ghost, visitParties, party, reviving)
    local records = store.records
    local open = OpenVisit(store, character)
    if open and not ghost then
        -- No living exit was seen. A corpse run or reload can publish a
        -- different map/difficulty before the same dungeon settles again.
        if open.name == dungeon.name then
            Model.UpdateVisitIdentity(open, dungeon)
            return open
        end
        Finish(open, now)
    end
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
        -- A ghost-only record cannot stand in for a living visit after reload.
        if recent and recent.reason == "ghost" then recent = nil end
        if recent and recent == records[#records] then return recent end
        row.reason = recent and "resumed" or "review"
    elseif reset and reset.at <= now and now - reset.at <= RESET_WINDOW then
        row.reason = "reset"
        store.resets[resetKey] = nil
    elseif recent then
        local previousParty = visitParties and visitParties[recent]
        row.reason = party and previousParty ~= nil and previousParty ~= party and "review" or "reentry"
        if previousParty == (party or false) then samePartyVisit = recent end
    elseif related or reviving then
        -- A ghost portal followed by a resurrection doesn't prove a new run.
        row.reason = "review"
    else
        row.reason = "entry"
    end
    -- A corpse return with an open visit already returned above. A ghost
    -- alone cannot establish a living reentry or cancel an old cooldown.
    if not ghost then row.inside = true end
    local change
    if COUNTED[row.reason] then
        FinishOtherCharacters(store, row)
        store.denial, change = nil, "entry"
    elseif row.reason == "review" then
        change = "review"
    elseif row.reason == "reentry" and not reviving then
        ResumeTicket(store, recent, row)
    end
    return Append(store, row), samePartyVisit, change
end

function Model.Leave(store, character, dungeon, now)
    Model.FinishVisit(store, character, now, dungeon.name)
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

function Model.Confirm(store, row, now, current)
    if Model.CanConfirm(row, now) then
        FinishOtherCharacters(store, row)
        if not row.inside then row.base = row.endedAt or row.at end
        row.reason = "confirmed"
        row.endedAt = nil
        if current then ResumeTicket(store, row, current) end
        return true
    end
    return false
end

function Model.KeepPreviousVisit(store, row, now, current)
    if not Model.CanConfirm(row, now) then return false end
    row.reason = "same_visit"
    local visit = current or row
    for i = #store.records, 1, -1 do
        local previous = store.records[i]
        if previous.character == row.character and previous.name == row.name then
            if previous.source == "reset" then break end
            if previous.source == "enter" and previous.base and previous.at <= row.at and MatchesDungeon(previous, row) then
                -- A restored card confirms the first return, even if the
                -- original cooldown expired before the player answered.
                ResumeTicket(store, previous, visit, row.at)
                break
            end
        end
    end
    return true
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
            -- A running dungeon sorts after all known expiries, but must
            -- never schedule a wake or display a fabricated return time.
            local deadline = row.inside and math.huge or row.base + Model.Window
            used = used + 1
            if not row.inside then first = not first and deadline or math.min(first, deadline) end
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
    if second == math.huge then second = nil end
    -- first 还可能是待确认记录的期限，单券倒计时只取实际冷却。
    local singleExpiry = used == 1 and latest ~= math.huge and latest or nil
    return used, first, second, singleExpiry
end

function Model.Snapshot(store, now, corrected)
    local used, nextChange, retryAt, singleExpiry = Occupancy(store, now)
    local denial = store.denial
    if denial then
        if not denial.untilAt or (corrected and denial.untilAt > now) then
            denial.untilAt = used >= Model.Limit and retryAt or nil
        end
        if not denial.untilAt then return "unknown", used, nil, nextChange end
        if denial.untilAt > now then
            return "denied", used, denial.untilAt, nextChange and math.min(nextChange, denial.untilAt) or denial.untilAt
        end
        if used < Model.Limit then return "retry", used, nil, nextChange, singleExpiry end
    end
    if used >= Model.Limit then return "full", used, retryAt, nextChange end
    return "normal", used, nil, nextChange, singleExpiry
end

function Model.Deny(store, character, now)
    if store.denial and store.denial.character == character and now - store.denial.at <= 3 then return false end
    local used, _, retryAt = Occupancy(store, now)
    store.denial = { character = character, at = now, untilAt = used >= Model.Limit and retryAt or nil }
    Append(store, { character = character, source = "denial", at = now })
    return true
end
