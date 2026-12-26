local YUI = _G.YUI
local P = YUI and YUI.YQuestTracker
if not P then return end
local Model = {}
P.Model = Model

local EMPTY = {}
local groupOrder = { "pinned", "current", "remote", "dungeon" }
local hasSubgroups = { dungeon = true, remote = true }

function Model.QuestTitle(quest)
    if not quest.level or quest.level <= 0 then return quest.title end
    return ("[%d%s] %s"):format(quest.level, quest.elite and "+" or "", quest.title)
end

local function IsCurrentDungeon(snapshot, row)
    if row.finishedHere then return false end
    if row.instanceID and snapshot.currentInstanceID then
        return row.instanceID == snapshot.currentInstanceID
    end
    return row.dungeon and (
        (snapshot.currentDungeonMapID ~= nil and snapshot.currentDungeonMapID == row.instanceMapID)
        or (snapshot.currentDungeon ~= nil and snapshot.currentDungeon == row.instance))
end

local function IsCurrentArea(snapshot, id, name)
    if snapshot.currentArea and id then return snapshot.currentArea == id end
    return snapshot.currentAreaName ~= nil and snapshot.currentAreaName == name
end

local function IsLocal(snapshot, row)
    if row.finishedHere then return false end
    if snapshot.inRaid or (row.instanceID and snapshot.inDungeon) then return IsCurrentDungeon(snapshot, row) end
    return row.atEntrance or IsCurrentDungeon(snapshot, row) or IsCurrentArea(snapshot, row.areaId, row.areaName)
end

local function IsTurnInFromHere(snapshot, row)
    return row.ready and not snapshot.inRaid and not row.dungeon and row.areaId ~= nil
        and IsCurrentArea(snapshot, row.objectiveAreaId, row.objectiveAreaName or row.logAreaName)
end

local function IsProgressLocal(snapshot, row, here)
    if snapshot.inDungeon and (snapshot.currentInstanceID or snapshot.currentDungeonMapID or snapshot.currentDungeon) then
        return IsCurrentDungeon(snapshot, row)
    end
    if here ~= nil then return here end
    return IsLocal(snapshot, row) or IsTurnInFromHere(snapshot, row)
end
Model.IsProgressLocal = IsProgressLocal

local function GroupFor(row, here, focused, pinned)
    if focused or pinned then return "pinned" end
    if row.dungeon then return "dungeon" end
    if here then return "current" end
    return "remote"
end

local function SubgroupFor(group, row)
    if row.instance then return group .. ":instance:" .. row.instance, row.instance end
    if group ~= "dungeon" then
        if row.areaId then
            return group .. ":map:" .. row.areaId, row.areaName
        end
        if row.areaName then return group .. ":name:" .. row.areaName, row.areaName end
    end
    return group .. ":unknown"
end

local function ReadyLast(rows)
    local ready, nextActive = nil, 1
    for _, row in ipairs(rows) do
        if row.ready then
            ready = ready or {}
            ready[#ready + 1] = row
        elseif ready then
            rows[nextActive] = row
            nextActive = nextActive + 1
        else
            nextActive = nextActive + 1
        end
    end
    if ready then
        for index, row in ipairs(ready) do rows[nextActive + index - 1] = row end
    end
end

local function BuildSubgroups(key, rows, snapshot)
    local subgroups, byKey = {}, {}
    local currentDungeon
    for _, row in ipairs(rows) do
        local subkey, label = SubgroupFor(key, row)
        local subgroup = byKey[subkey]
        if not subgroup then
            subgroup = { key = subkey, label = label or P:T("region.unknown"), isLocation = label ~= nil, count = 0, rows = {} }
            subgroups[#subgroups + 1], byKey[subkey] = subgroup, subgroup
        end
        subgroup.count = subgroup.count + 1
        subgroup.rows[subgroup.count] = row
        if not currentDungeon and key == "dungeon" and IsCurrentDungeon(snapshot, row) then
            currentDungeon = subgroup
        end
    end
    for _, subgroup in ipairs(subgroups) do ReadyLast(subgroup.rows) end
    if currentDungeon then
        for index, subgroup in ipairs(subgroups) do
            if subgroup == currentDungeon then table.remove(subgroups, index); break end
        end
    end
    return subgroups, currentDungeon
end

local function AddItems(rows, items, seenItems)
    for _, row in ipairs(rows) do
        local itemID = row.item and (row.item.id or -row.id)
        if itemID and (not row.ready or row.item.showWhenComplete) and not row.failed and not seenItems[itemID] then
            seenItems[itemID] = true
            items[#items + 1] = row
        end
    end
end

function Model:Build(snapshot, config, state, dungeonLocalOnly, navigation, collapsed)
    if not snapshot then return end
    config, state = config or EMPTY, state or EMPTY
    if collapsed == nil then collapsed = state.collapsed == true end
    local localOnly = state.localOnly == true
    if snapshot.inDungeon then localOnly = dungeonLocalOnly ~= false end
    local pinned = state.pinned or EMPTY
    local buckets, seen, dungeonIsLocal = {}, {}, {}
    local localTurnIns
    navigation = navigation or snapshot.navigation
    local focusID = config.focusFirst and navigation or nil
    local countProgress = config.showProgressBar and config.progressBarEnabled and not collapsed
    local areaProgress = config.progressMode == "area"
    local progressCount, progressReady = 0, 0
    for _, row in ipairs(snapshot.entries) do
        local here = IsLocal(snapshot, row)
        local localTurnIn = not here and IsTurnInFromHere(snapshot, row)
        local inLocalList = here or localTurnIn
        if countProgress and (not areaProgress or IsProgressLocal(snapshot, row, inLocalList)) then
            progressCount = progressCount + 1
            if row.ready then progressReady = progressReady + 1 end
        end
        -- Keep each dungeon in one section even if a quest's turn-in is elsewhere.
        -- A dungeon map's parent zone takes precedence over other destinations.
        if row.dungeon and row.instance then
            if row.instanceMapID and row.areaId and row.areaId ~= row.instanceMapID then
                dungeonIsLocal[row.instance] = here
            elseif here and dungeonIsLocal[row.instance] == nil then
                dungeonIsLocal[row.instance] = true
            end
        end
        if not seen[row.id] and (not state.watchedOnly or row.watched) and (not localOnly or inLocalList) then
            seen[row.id] = true
            local focused = row.id == focusID
            local key = GroupFor(row, inLocalList, focused, pinned[row.id])
            local rows = buckets[key]
            if key == "current" and localTurnIn then
                localTurnIns = localTurnIns or {}
                rows = localTurnIns
            elseif not rows then
                rows = {}
                buckets[key] = rows
            end
            if focused then
                table.insert(rows, 1, row)
            else
                rows[#rows + 1] = row
            end
        end
    end

    local groups, items, seenItems = {}, {}, {}
    local currentDungeon, localDungeonIndex
    for _, key in ipairs(groupOrder) do
        if key == "remote" then localDungeonIndex = #groups + 1 end
        local rows = buckets[key]
        local turnIns = key == "current" and localTurnIns
        if rows or turnIns then
            rows = rows or EMPTY
            local label = key == "current" and (snapshot.currentAreaName or P:T("region.unknown")) or P:T("group." .. key)
            local group = { key = key, label = label, count = #rows,
                isLocation = key == "current" and snapshot.currentAreaName ~= nil }
            if hasSubgroups[key] then
                local promoted
                group.subgroups, promoted = BuildSubgroups(key, rows, snapshot)
                if promoted then
                    currentDungeon = promoted
                    group.count = group.count - promoted.count
                end
                if key == "dungeon" then
                    local remoteDungeons = {}
                    for _, subgroup in ipairs(group.subgroups) do
                        if dungeonIsLocal[subgroup.rows[1].instance] then
                            subgroup.colorKey = "dungeon"
                            table.insert(groups, localDungeonIndex, subgroup)
                            localDungeonIndex = localDungeonIndex + 1
                            group.count = group.count - subgroup.count
                        else
                            remoteDungeons[#remoteDungeons + 1] = subgroup
                        end
                    end
                    group.subgroups = remoteDungeons
                end
            else
                ReadyLast(rows)
                group.rows = rows
                if turnIns then
                    group.subgroups = BuildSubgroups(key, turnIns, snapshot)
                    group.count = group.count + #turnIns
                end
            end
            if group.count > 0 then groups[#groups + 1] = group end

            -- The View applies state.closed. External items follow the filtered
            -- log order inside each group and remain available when that group closes.
            if not collapsed then
                AddItems(rows, items, seenItems)
                if turnIns then AddItems(turnIns, items, seenItems) end
            end
        end
    end
    if currentDungeon then
        currentDungeon.isCurrentDungeon = true
        table.insert(groups, buckets.pinned and 2 or 1, currentDungeon)
    end
    return { groups = groups, items = items, localOnly = localOnly, navigation = navigation,
        collapsed = collapsed, progressCount = progressCount, progressReady = progressReady }
end
