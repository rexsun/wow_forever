local YUI = _G.YUI
local P = YUI and YUI.YQuestTracker
if not P then return end

local ExtraObjectives = {}
P.ExtraObjectives = ExtraObjectives
local achievementTimers = {}

ExtraObjectives.Events = {
    "PLAYER_ENTERING_WORLD", "ZONE_CHANGED", "ZONE_CHANGED_INDOORS", "ZONE_CHANGED_NEW_AREA",
    "PLAYER_MAP_CHANGED", "QUEST_LOG_UPDATE", "QUEST_WATCH_LIST_CHANGED", "QUEST_ACCEPTED",
    "QUEST_REMOVED", "QUEST_TURNED_IN", "QUEST_DATA_LOAD_RESULT", "TASK_PROGRESS_UPDATE", "CRITERIA_COMPLETE",
    "QUEST_POI_UPDATE", "SUPER_TRACKING_CHANGED",
    "CONTENT_TRACKING_UPDATE", "CONTENT_TRACKING_IS_ENABLED_UPDATE", "CONTENT_TRACKING_LIST_UPDATE",
    "TRACKED_ACHIEVEMENT_UPDATE", "TRACKED_ACHIEVEMENT_LIST_CHANGED", "ACHIEVEMENT_EARNED",
    "TRACKABLE_INFO_UPDATE", "TRACKING_TARGET_INFO_UPDATE", "TRANSMOG_COLLECTION_SOURCE_ADDED",
    "HOUSE_DECOR_ADDED_TO_CHEST",
}

local security = YUI.API and YUI.API.Security
local isSecret = security and security.IsSecretValue or _G.issecretvalue
local canAccessTable = security and security.CanAccessTable or _G.canaccesstable

local function Public(value)
    if not isSecret or not isSecret(value) then return value end
end

local function Read(fn, ...)
    if type(fn) ~= "function" then return end
    local ok, a, b, c, d, e = pcall(fn, ...)
    if ok then return a, b, c, d, e end
end

local function IsTable(value)
    return type(Public(value)) == "table" and (not canAccessTable or canAccessTable(value) ~= false)
end

local function Text(value)
    value = Public(value)
    if type(value) == "string" and value ~= "" then return value end
end

local function Number(value)
    value = Public(value)
    if type(value) == "number" and value >= 0 and value < math.huge then return value end
end

local function Integer(value)
    value = Number(value)
    if value and value % 1 == 0 then return value end
end

local function ID(value)
    value = Integer(value)
    if value and value > 0 then return value end
end

local function AddSection(sections, key, title, rows)
    title = Text(title)
    if rows and #rows > 0 and title then
        sections[#sections + 1] = { key = key, title = title, rows = rows }
    end
end

local function ReadAchievement(id)
    local ok, _, name, _, _, _, _, _, description, _, _, _, _, earned = pcall(_G.GetAchievementInfo, id)
    if ok and (not isSecret or not isSecret(earned)) and earned ~= true then
        return Text(name), Text(description)
    end
end

local MAX_ACHIEVEMENT_CRITERIA = 5
local ARENA_CATEGORY = 165

local function AchievementExpiry(id, now)
    local timers = achievementTimers[id]
    if not timers or not now then return end
    local soonest, lastExpired
    for _, expiresAt in pairs(timers) do
        if expiresAt > now then
            soonest = soonest and math.min(soonest, expiresAt) or expiresAt
        else
            lastExpired = lastExpired and math.max(lastExpired, expiresAt) or expiresAt
        end
    end
    return soonest or lastExpired
end

local function ReadAchievementObjectives(id, description, now)
    local objectives = {}
    local count = Integer(Read(_G.GetAchievementNumCriteria, id))
    if count == 0 then
        local expiresAt = AchievementExpiry(id, now)
        local text = description or (expiresAt and Text(_G.TIME_REMAINING))
        if text then
            objectives[1] = { text = text, finished = false, expiresAt = expiresAt,
                failed = Public(Read(_G.IsAchievementEligible, id)) == false }
        end
    elseif count then
        achievementTimers[id] = nil
    end
    for index = 1, count or 0 do
        local ok, text, kind, done, _, _, _, flags, assetID, quantityText, _, eligible, duration, elapsed =
            pcall(_G.GetAchievementCriteriaInfo, id, index)
        if ok and Public(done) == false then
            if #objectives == MAX_ACHIEVEMENT_CRITERIA and count > MAX_ACHIEVEMENT_CRITERIA + 1 then
                objectives[#objectives + 1] = { text = "...", finished = false }
                break
            end
            text, kind, assetID, flags = Text(text), Integer(kind), ID(assetID), Integer(flags)
            local progressFlag = ID(_G.EVALUATION_TREE_FLAG_PROGRESS_BAR)
            local progress = Text(quantityText)
            if description and progress and flags and progressFlag and _G.bit
                and Read(_G.bit.band, flags, progressFlag) == progressFlag then
                if progress:lower():find("interface\\moneyframe", 1, true) then
                    text = progress .. "\n" .. description
                else
                    text = progress:gsub(" / ", "/") .. " " .. description
                end
            elseif assetID and kind and kind == Integer(_G.CRITERIA_TYPE_ACHIEVEMENT) then
                local _, name = Read(_G.GetAchievementInfo, assetID)
                text = Text(name) or text
            end
            if text then
                local line = { text = text, finished = false, failed = Public(eligible) == false }
                duration, elapsed = Number(duration), Number(elapsed)
                if now and duration and elapsed and elapsed < duration then line.expiresAt = now + duration - elapsed end
                objectives[#objectives + 1] = line
            end
        end
    end
    return objectives
end

local function ReadAchievements(tracking, trackingTypes, now)
    local achievementType = Integer(trackingTypes and trackingTypes.Achievement)
    if not (tracking and achievementType) then return end
    local tracked = Read(tracking.GetTrackedIDs, achievementType)
    if not IsTable(tracked) then return end
    if #tracked == 0 then
        achievementTimers = {}
        return
    end

    local _, instanceType = Read(_G.IsInInstance)
    local arena = _G.CompactArenaFrame
    local arenaOnly = Text(instanceType) == "arena" and arena and Public(Read(arena.IsShown, arena)) == true
    local rows = {}
    local activeTimers = next(achievementTimers) and {} or nil
    for index = 1, #tracked do
        local id = ID(tracked[index])
        if activeTimers then
            if id then
                if achievementTimers[id] then activeTimers[id] = true end
            else
                activeTimers = nil
            end
        end
        if id and (not arenaOnly or Integer(Read(_G.GetAchievementCategory, id)) == ARENA_CATEGORY) then
            local title, description = ReadAchievement(id)
            if title then
                rows[#rows + 1] = {
                    key = "achievement:" .. id, title = title,
                    objectives = ReadAchievementObjectives(id, description, now),
                }
            end
        end
    end
    if activeTimers then
        for id in pairs(achievementTimers) do
            if not activeTimers[id] then achievementTimers[id] = nil end
        end
    end
    return rows
end

local function ReadAdventureRow(tracking, trackableType, id)
    local targetType, targetID = Read(tracking.GetCurrentTrackingTarget, trackableType, id)
    targetType, targetID = Integer(targetType), ID(targetID)
    local title = targetType and Text(Read(tracking.GetTitle, trackableType, id))
    if not title then return end
    local text = targetID and Text(Read(tracking.GetObjectiveText, targetType, targetID))
    text = text or Text(_G.CONTENT_TRACKING_RETRIEVING_INFO)
    return {
        key = ("collectable:%d:%d"):format(trackableType, id), title = title,
        objectives = text and { { text = text, finished = false } } or {},
    }
end

local function ReadAdventure(tracking, trackingTypes)
    local util = _G.ContentTrackingUtil
    -- The shared tracker exists even when collectable source tracking is disabled by the client.
    if not (tracking and util) or Public(Read(util.IsContentTrackingEnabled)) ~= true then return end
    local collectableTypes = Read(tracking.GetCollectableSourceTypes)
    if not IsTable(collectableTypes) then return end

    local rows = {}
    local achievementType = Integer(trackingTypes and trackingTypes.Achievement)
    for typeIndex = 1, #collectableTypes do
        local trackableType = Integer(collectableTypes[typeIndex])
        if trackableType and trackableType ~= achievementType then
            local tracked = Read(tracking.GetTrackedIDs, trackableType)
            if IsTable(tracked) then
                for index = 1, #tracked do
                    local id = ID(tracked[index])
                    local row = id and ReadAdventureRow(tracking, trackableType, id)
                    if row then rows[#rows + 1] = row end
                end
            end
        end
    end
    return rows
end

local function ReadTaskObjectives(id, count)
    local objectives = {}
    local percent
    for index = 1, count do
        local text, kind, finished = Read(_G.GetQuestObjectiveInfo, id, index, false)
        if not isSecret or not isSecret(finished) then
            text, kind = Text(text), Text(kind)
            local progress
            if kind == "progressbar" then
                if finished == true then
                    progress = 100
                else
                    if percent == nil then percent = Number(Read(_G.GetQuestProgressBarPercent, id)) or false end
                    if percent and percent <= 100 then progress = percent end
                end
                if progress then text = text or Text(_G.QUEST_OBJECTIVES) end
            end
            if text then objectives[#objectives + 1] = { text = text, finished = finished == true, percent = progress } end
        end
    end
    return objectives
end

local function ReadWorldExpiry(task, id, now)
    if not (task and now) then return end
    local shouldDisplay = _G.QuestUtils_ShouldDisplayExpirationWarning
    if shouldDisplay and Public(Read(shouldDisplay, id)) ~= true then return end
    local remaining = Number(Read(task.GetQuestTimeLeftSeconds, id))
    if remaining == nil then
        local minutes = Number(Read(task.GetQuestTimeLeftMinutes, id))
        if minutes then remaining = Number(minutes * 60) end
    end
    if remaining and remaining > 0 then return Number(now + remaining) end
end

local function ReadTask(id, task, now, worldQuest, watched)
    local inArea, onMap, count, name, displayAsObjective = Read(_G.GetTaskInfo, id)
    inArea, onMap, count = Public(inArea) == true, Public(onMap) == true, Integer(count)
    if not count or not (watched or inArea) then return end

    -- Task titles may arrive asynchronously. Use the client cache and reread it after its data events.
    local title = Text(name) or Text(Read(task and task.GetQuestInfoByQuestID, id)) or Text(_G.RETRIEVING_DATA)
    if not title then return end
    local objectives = ReadTaskObjectives(id, count)
    if worldQuest then
        local expiresAt = ReadWorldExpiry(task, id, now)
        local text = expiresAt and Text(_G.TIME_REMAINING)
        if text then objectives[#objectives + 1] = { text = text, finished = false, expiresAt = expiresAt } end
    end
    return {
        key = "quest:" .. id, title = title, objectives = objectives,
        questID = id, inArea = inArea, onMap = onMap,
    }, Public(displayAsObjective) == true
end

local function CompareWatchedWorldQuests(left, right)
    if left.inArea ~= right.inArea then return left.inArea end
    if left.onMap ~= right.onMap then return left.onMap end
    return left.questID < right.questID
end

local function ReadTasks(log, task, now)
    if not log then return end
    local bonus, world, watched, seen = {}, {}, {}, {}
    local watchCount = Integer(Read(log.GetNumWorldQuestWatches)) or 0
    for index = 1, watchCount do
        local id = ID(Read(log.GetQuestIDForWorldQuestWatchIndex, index))
        if id and not seen[id] then
            seen[id] = true
            local row = ReadTask(id, task, now, true, true)
            if row then watched[#watched + 1] = row end
        end
    end

    local bonusHeader = _G.TRACKER_HEADER_BONUS_OBJECTIVES
    -- GetTasksTable supplies the native area's candidates. A task POI on the map alone is not an active objective.
    local tasks = Read(_G.GetTasksTable)
    if IsTable(tasks) then
        for index = 1, #tasks do
            local id = ID(tasks[index])
            if id and not seen[id] then
                seen[id] = true
                local isWorld = Public(Read(log.IsWorldQuest, id))
                local ok, watchType = pcall(log.GetQuestWatchType, id)
                if type(isWorld) == "boolean" and ok and (not isSecret or not isSecret(watchType)) and watchType == nil then
                    local row, displayAsObjective = ReadTask(id, task, now, isWorld, false)
                    if row then
                        local rows = isWorld and world or bonus
                        rows[#rows + 1] = row
                        if not isWorld and displayAsObjective then bonusHeader = _G.TRACKER_HEADER_OBJECTIVE end
                    end
                end
            end
        end
    end

    table.sort(watched, CompareWatchedWorldQuests)
    for index = 1, #watched do world[#world + 1] = watched[index] end
    return bonus, bonusHeader, world
end

function ExtraObjectives:ObserveEvent(event, first, second, third, fourth)
    if event == "TRACKED_ACHIEVEMENT_UPDATE" then
        local id, criterion = ID(first), ID(second) or 0
        local elapsed, duration = Number(third), Number(fourth)
        if not (id and elapsed and duration and duration > 0) then return end
        local now = Number(Read(_G.GetTime))
        if not now then return end
        local timers = achievementTimers[id] or {}
        achievementTimers[id] = timers
        timers[criterion] = now + duration - elapsed
    elseif event == "ACHIEVEMENT_EARNED"
        or (event == "TRACKED_ACHIEVEMENT_LIST_CHANGED" and Public(second) == false) then
        local id = ID(first)
        if id then achievementTimers[id] = nil end
    elseif event == "CONTENT_TRACKING_UPDATE" and Public(third) == false then
        local types = _G.Enum and _G.Enum.ContentTrackingType
        local id = ID(second)
        if id and types and Integer(first) == types.Achievement then achievementTimers[id] = nil end
    end
end

function ExtraObjectives:Reset()
    achievementTimers = {}
end

function ExtraObjectives:Read()
    local sections = {}
    local tracking = _G.C_ContentTracking
    local trackingTypes = _G.Enum and _G.Enum.ContentTrackingType
    local now = Number(Read(_G.GetTime))
    AddSection(sections, "adventure", _G.ADVENTURE_TRACKING_MODULE_HEADER_TEXT, ReadAdventure(tracking, trackingTypes))
    AddSection(sections, "achievements", _G.TRACKER_HEADER_ACHIEVEMENTS, ReadAchievements(tracking, trackingTypes, now))
    local bonus, bonusHeader, world = ReadTasks(_G.C_QuestLog, _G.C_TaskQuest, now)
    AddSection(sections, "bonusObjectives", bonusHeader, bonus)
    AddSection(sections, "worldQuests", _G.TRACKER_HEADER_WORLD_QUESTS, world)
    return sections
end
