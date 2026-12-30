local ADDON_NAME, YUI = ...
YUI = _G.YUI or YUI
local Finder = YUI.GroupFinder
local Model = Finder.Model
local API = YUI.API.GroupFinder
local Event = YUI.Event
local PRODUCT_ID = YUI:GetAddonProductId(ADDON_NAME, "suite")

local state = {
    categories = {}, activities = {}, offered = {}, selected = {}, styles = {}, teams = {}, players = {}, withdrawnIDs = {},
    dungeons = {}, scope = "all", query = "", skin = "native", searchStatus = "idle",
    resultFilters = { team = {}, player = {} }, playerSort = "native",
    activityDraft = YUI.IsForever and {} or nil, recommendedActivities = {},
    hiddenLeaderRevision = 0, favoriteRevision = 0,
}
local hiddenLeaders, favorites, favoriteDraft
local rosterUpdates = {}
local activityCache = {}
local availableCategories, snapshots = {}, {}
local levelColors, effectiveLevel = {}, nil
local rows, rowIDs, batchIDs = {}, {}, {}
local refreshTimer, searchTimer, searchTimerAt, dispatchingSearch
local catalogDirty, ownDirty, batchDirty, renderQueued, levelColorsDirty
local levelRangeDirty, dungeonProgressDirty, dungeonLayoutDirty
local dungeonCatalog, dungeonRecommendations, dungeonRecommendationIDs
local pendingCategory, readyCategory, failedCategory, coverage, earlyOutcome, terminalBeforeRefresh, localBatch
local lastSearchAt, requestUntil, overlappingSearch
local deferredCategory, statusText, queuedSearch
local autoSearchOnOpen
local closedSearch
local closedSearchOwner = {}
local publishSearchCategory
local SubmitSearch, SearchAfterPublish, RunQueuedSearch, ArmActivitySearch
local activitySearchAt, activitySearchTimer, activityAutoUnavailable
local searchFeedbackUntil, searchFeedbackTimer
local browseSubmission, browsePrevious, appliedOffered, appliedLevels
local sessionBrowse = {}
local WatchSearchWait, WatchSearch
local DisplayChanged
local restricted, unreadableBatch, actionable, canInvite = false, false, false, false
local SEARCH_TIMEOUT = 30
local SEARCH_HINT_DELAY = 10
local SEARCH_INTERVAL = 2
local ACTIVITY_SEARCH_DELAY = .4
local SEARCH_FEEDBACK_DURATION = .35
local CACHE_TTL = 10
local DUNGEON_CATEGORY_ID = 2
local RAID_CATEGORY_ID = 114

local function SearchAvailableAt(categorySwitch)
    if categorySwitch then return requestUntil or 0 end
    return math.max(requestUntil or 0, lastSearchAt and lastSearchAt + SEARCH_INTERVAL or 0)
end

local function CancelActivitySearch()
    activitySearchAt = nil
    if not activitySearchTimer then return end
    activitySearchTimer:Cancel()
    activitySearchTimer = nil
end

local function CopySelection(source)
    local selection = {}
    for id, checked in pairs(source or {}) do
        if checked == true and type(id) == "number" and id > 0 and id % 1 == 0 then selection[id] = true end
    end
    return selection
end

local function BrowsePreferences(create)
    local db = YUI.DB and YUI.DB.GetAceDB and YUI.DB:GetAceDB(PRODUCT_ID)
    local char = db and db.char
    if not char then return sessionBrowse end
    if type(char.groupFinderBrowse) == "table" then return char.groupFinderBrowse end
    if not create then return sessionBrowse end
    char.groupFinderBrowse = {}
    return char.groupFinderBrowse
end

local function HiddenLeaderStore(create)
    local db = YUI.DB
    local global = db and db.GetGlobal and db:GetGlobal(PRODUCT_ID)
    if not global then return end
    if type(global.groupFinderHiddenLeaders) ~= "table" then
        if not create then return end
        global.groupFinderHiddenLeaders = {}
    end
    return global.groupFinderHiddenLeaders
end

local function FavoriteGlobal()
    local db = YUI.IsForever and YUI.DB
    return db and db.GetGlobal and db:GetGlobal(PRODUCT_ID)
end

local function FavoriteStore()
    local global = FavoriteGlobal()
    local saved = global and global.groupFinderFavorites
    if type(saved) == "table" and next(saved) then return saved end
end

local function LoadActivitySelection()
    if YUI.IsForever then
        local preferences = BrowsePreferences()
        local selections = preferences.selections
        local saved = type(selections) == "table" and selections[state.categoryID]
        state.selected = CopySelection(type(saved) == "table" and saved or nil)
        state.activityDraft = CopySelection(state.selected)
    else
        Model.SetActivity(state.selected)
    end
    appliedOffered, appliedLevels = nil, state.showAll == true
end

local function HasActivityDraft(selection, levels)
    if (state.showAll == true) ~= (levels == true) then return true end
    for id in pairs(state.activityDraft) do
        if not selection[id] then return true end
    end
    for id in pairs(selection) do
        if not state.activityDraft[id] then return true end
    end
    return false
end

local function UpdateActivitySearchControls()
    if not YUI.IsForever then return end
    local searching = pendingCategory ~= nil or searchFeedbackUntil ~= nil
    state.activitySearchState = searching and "searching"
        or activitySearchAt and "queued"
        or state.waitingForSearch and "waiting"
        or HasActivityDraft(state.selected, appliedLevels) and "manual" or nil
    state.activitySearchEnabled = state.searchEnabled and not searching and not state.waitingForSearch
        and (not activitySearchAt or GetTime() >= SearchAvailableAt())
end

local function CancelSearchFeedback()
    searchFeedbackUntil = nil
    if not searchFeedbackTimer then return end
    searchFeedbackTimer:Cancel()
    searchFeedbackTimer = nil
end

local function CancelSearchTimeout()
    if not searchTimer then return end
    searchTimer:Cancel()
    searchTimer, searchTimerAt = nil, nil
end

local function ClearClosedSearch()
    if not closedSearch then return end
    closedSearch = nil
    Event:OffOwner(closedSearchOwner)
    CancelSearchTimeout()
end

local function OnClosedSearchFinished(event)
    if not closedSearch or Finder.open then return end
    Event:OffOwner(closedSearchOwner)
    CancelSearchTimeout()
    requestUntil, overlappingSearch = nil, nil
    local now = GetTime()
    if event == "LFG_LIST_SEARCH_RESULTS_RECEIVED" and now < closedSearch.expires then
        closedSearch.received, closedSearch.expires = true, now + CACHE_TTL
    else
        closedSearch = nil
    end
end

local function ResumeClosedSearch()
    local search = closedSearch
    if not search then return end
    ClearClosedSearch()
    if restricted or GetTime() >= search.expires or not availableCategories[search.categoryID]
        or (search.received and state.categoryID ~= search.categoryID) then return end
    local submission = search.submission
    if submission and state.categoryID == search.categoryID then
        state.showAll = submission.showAll
        state.selected = CopySelection(submission.selection)
        state.activityDraft = CopySelection(state.selected)
        appliedOffered, appliedLevels = submission.offered, submission.showAll
    end
    coverage, localBatch, browseSubmission = search.coverage, search.localBatch, submission
    if search.received then
        readyCategory, batchDirty = search.categoryID, true
    else
        pendingCategory = search.categoryID
    end
end

local function CancelPublishSearch()
    if not publishSearchCategory then return end
    publishSearchCategory = nil
    if not pendingCategory then CancelSearchTimeout() end
end

local function ClearResults()
    favoriteDraft = nil
    CancelSearchTimeout()
    CancelSearchFeedback()
    rows, rowIDs, batchIDs = {}, {}, {}
    -- The view can compare this table's identity to detect a batch reset.
    state.withdrawnIDs = {}
    pendingCategory, readyCategory, failedCategory = nil, nil, nil
    earlyOutcome, terminalBeforeRefresh, localBatch = nil, nil, nil
    coverage, unreadableBatch = nil, false
    browseSubmission, browsePrevious = nil, nil
    state.partialResults = nil
    batchDirty = false
    for id in pairs(rosterUpdates) do rosterUpdates[id] = nil end
end

local function Activity(id)
    if activityCache[id] == nil then activityCache[id] = API.GetActivity(id) or false end
    return activityCache[id] or nil
end

local function LevelColor(level)
    if not level or not effectiveLevel then return end
    local color = levelColors[level]
    if color == nil then
        color = API.GetLevelColor(level, effectiveLevel) or false
        levelColors[level] = color
    end
    return color or nil
end

function Finder:GetMemberLevelColor(level)
    return LevelColor(level)
end

local function RefreshLevelColors()
    local current = API.GetEffectiveLevel()
    if current == effectiveLevel and not levelColorsDirty then return false end
    levelColors, effectiveLevel = {}, current
    for _, snapshot in pairs(snapshots) do snapshot.displayRows = {} end
    for _, row in pairs(rows) do row.levelColor = LevelColor(row.level) end
    if state.own and not ownDirty then state.own.levelColor = LevelColor(state.own.level) end
    return true
end

local function BuildRow(entry, category)
    local first, names = nil, {}
    local dungeons = Finder.Dungeons
    local representativeArt, fallbackArt
    local hasDungeon, hasOtherCategory = false, false
    local capacity
    local fivePlayerDungeon = #entry.activityIDs > 0
    for _, id in ipairs(entry.activityIDs) do
        local activity = Activity(id)
        if activity then
            names[#names + 1] = activity.name
            local inCategory = not category or activity.category == category
            if inCategory then
                first = first or activity
                if dungeons and not representativeArt and entry.members > 1 then
                    local art, fallback = dungeons:GetArt(activity)
                    fallbackArt = fallbackArt or fallback
                    if art ~= fallback then representativeArt = art end
                end
            end
            if activity.category == DUNGEON_CATEGORY_ID then
                hasDungeon = true
            elseif activity.category then
                hasOtherCategory = true
            end
        end
        local limit = activity and activity.members
        if capacity == nil then
            capacity = limit or false
        elseif capacity ~= limit then
            capacity = false
        end
        fivePlayerDungeon = fivePlayerDungeon and activity ~= nil
            and activity.category == DUNGEON_CATEGORY_ID and activity.members == 5
    end
    if category and not first then return end
    entry.activity = table.concat(names, ", ")
    if Finder.Locations and entry.areaName then entry.zoneID = Finder.Locations.Resolve(entry.areaName) end
    if #entry.activityIDs > 1 then entry.activityNames = names end
    entry.levelColor = LevelColor(entry.level)
    entry.kind = entry.members > 1 and "team" or "player"
    entry.maxMembers = capacity and capacity >= entry.members and capacity or nil
    entry.isFull = entry.maxMembers == entry.members or nil
    entry.isFivePlayerDungeon = fivePlayerDungeon or nil
    if entry.kind == "team" then
        if category and entry.class and hiddenLeaders and hiddenLeaders[entry.name] == true then
            hiddenLeaders[entry.name] = entry.class
            state.hiddenLeaderRevision = state.hiddenLeaderRevision + 1
        end
        local dungeonOnly = hasDungeon and not hasOtherCategory
        local useTeamSummary = dungeonOnly and YUI.IsForever and category and not fivePlayerDungeon
        if dungeonOnly and not useTeamSummary then
            entry.lineup = Model.GetLineup(entry)
        end
        entry.art, entry.artFallback = representativeArt or fallbackArt, fallbackArt
        if not entry.art and hasDungeon and not hasOtherCategory and #entry.activityIDs > 1 then
            entry.art = "groupfinder-background-dungeons"
        end
        if not entry.lineup and entry.id then
            entry.roleCounts = API.GetRoleCounts(entry.id) or (useTeamSummary and Model.GetRosterRoleCounts(entry) or nil)
        end
    end
    return entry
end

local function SameRow(old, fresh)
    if not old or not fresh then return old == fresh end
    if old.name ~= fresh.name or old.activity ~= fresh.activity or old.level ~= fresh.level
        or old.areaName ~= fresh.areaName
        or old.levelColor ~= fresh.levelColor
        or old.class ~= fresh.class or old.specName ~= fresh.specName or old.style ~= fresh.style or old.comment ~= fresh.comment
        or old.commentMarkup ~= fresh.commentMarkup
        or old.members ~= fresh.members or old.maxMembers ~= fresh.maxMembers or old.isFull ~= fresh.isFull
        or old.friendly ~= fresh.friendly
        or old.isFivePlayerDungeon ~= fresh.isFivePlayerDungeon
        or old.art ~= fresh.art or old.artFallback ~= fresh.artFallback
        or old.hasFriend ~= fresh.hasFriend or old.hasGuildMate ~= fresh.hasGuildMate
        or #old.activityIDs ~= #fresh.activityIDs then return false end
    for index, id in ipairs(old.activityIDs) do
        if fresh.activityIDs[index] ~= id then return false end
    end
    local oldRoles, newRoles = old.roles or old.roleCounts, fresh.roles or fresh.roleCounts
    if oldRoles ~= newRoles and (not oldRoles or not newRoles or oldRoles.tank ~= newRoles.tank
        or oldRoles.healer ~= newRoles.healer or oldRoles.damage ~= newRoles.damage) then
        return false
    end
    if (old.lineup == nil) ~= (fresh.lineup == nil) then return false end
    local oldRoster, newRoster = old.roster, fresh.roster
    if oldRoster == newRoster then return true end
    if not oldRoster or not newRoster or #oldRoster ~= #newRoster then return false end
    for index = 1, #oldRoster do
        local left, right = oldRoster[index], newRoster[index]
        if left ~= right and (not left or not right or left.name ~= right.name or left.level ~= right.level
            or left.specName ~= right.specName or left.class ~= right.class or left.role ~= right.role
            or left.isLeader ~= right.isLeader) then return false end
    end
    return true
end

local function UpdateCatalog()
    state.categories = API.GetCategories()
    availableCategories = {}
    for _, category in ipairs(state.categories) do availableCategories[category.id] = true end
    for id in pairs(snapshots) do
        if not availableCategories[id] then snapshots[id] = nil end
    end
    if not availableCategories[state.categoryID] then
        local first = state.categories[1]
        state.categoryID = first and first.id
        CancelActivitySearch()
        LoadActivitySelection()
    end
end

local function UpdateActivities()
    local list, offered, recommended, seen = {}, {}, {}, {}
    local ownIDs = {}
    if state.own then
        for _, id in ipairs(state.own.activityIDs) do ownIDs[id] = true end
    end
    local player = API.GetPlayer()
    if Finder.Locations and not restricted then
        player.zoneID = Finder.Locations.Resolve(API.GetPlayerZone())
    end
    state.player = player
    local useInstanceLevels = state.categoryID == DUNGEON_CATEGORY_ID or state.categoryID == RAID_CATEGORY_ID
    for _, id in ipairs(API.GetActivityIDs(state.categoryID)) do
        local activity = Activity(id)
        if activity and not seen[id] then
            seen[id] = true
            local low, high = activity.low, activity.high
            if useInstanceLevels then low, high = Finder.Dungeons:GetRecommendedLevels(activity) end
            local inRange = not player.level
                or ((not low or player.level >= low) and (not high or player.level <= high))
            if inRange then recommended[#recommended + 1] = activity end
            if inRange or state.showAll or ownIDs[id] then
                list[#list + 1] = activity
                offered[id] = true
            end
        end
    end
    if not appliedOffered then
        for id in pairs(state.selected) do
            if not offered[id] then state.selected[id] = nil end
        end
    end
    if state.activityDraft then
        for id in pairs(state.activityDraft) do
            if not offered[id] then state.activityDraft[id] = nil end
        end
    end
    state.activities, state.offered, state.recommendedActivities = list, offered, recommended
end

local function ClearDungeonCards()
    dungeonCatalog, dungeonRecommendations, dungeonRecommendationIDs = nil, nil, nil
    state.dungeons = {}
end

local function UpdateDungeonVisibility()
    local id = state.categoryID
    local eligible = availableCategories[id] == true and (id == DUNGEON_CATEGORY_ID or id == RAID_CATEGORY_ID)
    local docked = eligible and Finder.View:CanDockDungeons()
    local visible = eligible and (state.dungeonPane == "open" or (state.dungeonPane ~= "closed" and docked))
    local floating = visible and not docked
    local opened = visible and not state.showDungeons
    local changed = state.canShowDungeons ~= eligible or state.showDungeons ~= visible or state.dungeonsFloating ~= floating
    if state.showDungeons and not visible then ClearDungeonCards() end
    state.canShowDungeons, state.showDungeons, state.dungeonsFloating = eligible, visible, floating
    return changed, opened
end

local function UpdateDungeonSelection()
    if not dungeonCatalog then return end
    if state.showAll then
        state.dungeons = dungeonCatalog
        return
    end
    local selection = state.activityDraft or state.selected
    state.dungeons = dungeonRecommendations
    for id in pairs(selection) do
        if not dungeonRecommendationIDs[id] then
            local cards = {}
            for _, card in ipairs(dungeonRecommendations) do cards[#cards + 1] = card end
            for _, card in ipairs(dungeonCatalog) do
                if selection[card.id] and not dungeonRecommendationIDs[card.id] then cards[#cards + 1] = card end
            end
            state.dungeons = cards
            return
        end
    end
end

local function UpdateDungeonCards()
    if not Finder.Dungeons or not state.showDungeons then return end
    dungeonCatalog = Finder.Dungeons:GetCards(state.categories, state.showAll, Activity, state.categoryID,
        state.activities, state.player and state.player.level)
    dungeonRecommendations, dungeonRecommendationIDs = {}, {}
    for _, card in ipairs(dungeonCatalog) do
        if card.recommended then
            dungeonRecommendations[#dungeonRecommendations + 1] = card
            dungeonRecommendationIDs[card.id] = true
        end
    end
    UpdateDungeonSelection()
end

local function RequestedActivities()
    return next(state.selected) and state.selected or appliedOffered or state.offered
end

local function CoversActivities(known, requested)
    if not known then return true end
    if not next(requested) then return false end
    for id in pairs(requested) do
        if not known[id] then return false end
    end
    return true
end

local function Status()
    if restricted or unreadableBatch then return "restricted" end
    if state.categoryID and state.categoryID == pendingCategory then return "loading" end
    if state.categoryID and state.categoryID == readyCategory then
        return CoversActivities(coverage, RequestedActivities()) and "ready" or "idle"
    end
    if state.categoryID and state.categoryID == deferredCategory then return "idle" end
    if state.categoryID and state.categoryID == failedCategory then return "failed" end
    return "idle"
end

local function TrimSnapshots(now)
    for id, snapshot in pairs(snapshots) do
        if now >= snapshot.expires then snapshots[id] = nil end
    end
end

local function FindSnapshot()
    local id = state.categoryID
    local snapshot = snapshots[id]
    if not snapshot then return end
    if GetTime() >= snapshot.expires then snapshots[id] = nil; return end
    local requested = RequestedActivities()
    if CoversActivities(snapshot.coverage, requested) then return snapshot, requested end
end

local function MakeReadOnly(cache, list)
    for index, row in ipairs(list) do
        local display = cache.displayRows[row.id]
        if not display then
            display = {}
            for key, value in pairs(row) do display[key] = value end
            display.id, display.canWhisper, display.canInvite = nil, false, false
            display.commentMarkup = nil
            display.levelColor = LevelColor(row.level)
            cache.displayRows[row.id] = display
        end
        display.proximity = row.proximity
        list[index] = display
    end
end

local function ReleasePublisher()
    if not state.publishing then return end
    state.publishing, state.publishDraft = nil, nil
    API.CloseNativePublisher()
end

local function MarkCompactPublisherUnavailable(draft)
    API.CloseNativePublisher()
    draft.unavailable = true
end

local function IsSlowSearch()
    return state.searchStatus == "loading" and pendingCategory ~= nil and pendingCategory == state.categoryID
        and GetTime() >= lastSearchAt + SEARCH_HINT_DELAY
end

local function Render()
    state.searchStatus = Status()
    if publishSearchCategory and publishSearchCategory == state.categoryID
        and state.searchStatus ~= "ready" and state.searchStatus ~= "restricted"
    then
        state.searchStatus = "loading"
    end
    state.searchDeferred = state.searchStatus == "idle" and state.categoryID ~= nil and state.categoryID == deferredCategory
    state.searchFailed = state.searchStatus == "failed"
    local cache, selection
    if state.searchStatus == "loading" and browsePrevious and browsePrevious.category == state.categoryID then
        cache, selection = browsePrevious, browsePrevious.selection
    elseif state.searchDeferred or state.searchStatus == "loading" or state.searchFailed then
        cache, selection = FindSnapshot()
    end
    if cache and (state.searchStatus == "loading" or state.searchFailed) and not next(cache.rows) then cache = nil end
    local refreshDeferred = YUI.IsForever and state.searchStatus == "ready" and state.categoryID == deferredCategory
    local queued = queuedSearch and state.categoryID == queuedSearch.id
        and state.searchStatus ~= "ready" and state.searchStatus ~= "restricted" and not activitySearchAt
    state.queuedSearchKind = queued and queuedSearch.kind or nil
    state.searchWaitSeconds = nil
    -- Manual opens respect the shared interval without queuing a request or showing a snapshot.
    local manualWait = not autoSearchOnOpen and state.browseSupported and state.searchStatus == "idle"
        and not state.searchDeferred
    if manualWait or state.searchFailed or refreshDeferred or (state.searchDeferred and (not cache or queued)) then
        state.searchWaitSeconds = WatchSearchWait()
    end
    state.waitingForSearch = state.searchStatus == "loading" or state.searchWaitSeconds ~= nil
    if pendingCategory and not state.searchWaitSeconds then WatchSearch() end
    if refreshDeferred and not state.waitingForSearch then deferredCategory = nil end
    state.resultsCached = cache ~= nil
    state.statusText = statusText
    state.searchEnabled = state.browseSupported and not restricted and not YUI.API.Security.InCombatLockdown()
    UpdateActivitySearchControls()
    local filters = YUI.IsForever and state.resultFilters
    local canFilterPlayerComposition = YUI.IsForever and state.categoryID == DUNGEON_CATEGORY_ID
    local canFilterTeamComposition = canFilterPlayerComposition or (YUI.IsForever and state.categoryID == RAID_CATEGORY_ID)
    local locations = Finder.Locations and Finder.Locations.Prepare(state, activityCache)
    local sort = locations and locations.sort or YUI.IsForever and state.playerSort
    local team, solo = filters and filters.team, filters and filters.player
    local teamCount = team and team.hideMultiActivity and 1 or 0
    if team and team.favoritesOnly then teamCount = teamCount + 1 end
    local playerCount = solo and (solo.minLevel or solo.maxLevel) and 1 or 0
    if locations and locations.filter then playerCount = playerCount + 1 end
    if solo and solo.tank then playerCount = playerCount + 1 end
    if solo and solo.healer then playerCount = playerCount + 1 end
    if canFilterTeamComposition then
        if team.differentClass then teamCount = teamCount + 1 end
        if team.differentArmor then teamCount = teamCount + 1 end
        if team.tank then teamCount = teamCount + 1 end
        if team.healer then teamCount = teamCount + 1 end
    end
    if canFilterPlayerComposition then
        if solo.differentClass then playerCount = playerCount + 1 end
        if solo.differentArmor then playerCount = playerCount + 1 end
    end
    state.canFilterTeamComposition, state.canFilterPlayerComposition = canFilterTeamComposition, canFilterPlayerComposition
    state.teamFilterCount, state.playerFilterCount = teamCount, playerCount
    state.favorites = state.searchStatus ~= "restricted" and favorites or nil
    local favoriteFirst = state.favorites and Finder:IsFavoriteFirstEnabled()
    local limitedTeams, limitedPlayers
    if cache then
        state.searchStatus = "ready"
        state.teams, state.players, limitedTeams, limitedPlayers = Model.Filter(cache.rows, cache.ids, selection, state.style, state.query,
            filters, canFilterTeamComposition, canFilterPlayerComposition, state.player, sort, hiddenLeaders, locations,
            state.favorites, favoriteFirst)
        MakeReadOnly(cache, state.teams)
        MakeReadOnly(cache, state.players)
    else
        local subset = state.searchStatus == "ready" and rowIDs or {}
        state.teams, state.players, limitedTeams, limitedPlayers = Model.Filter(rows, subset, RequestedActivities(), state.style, state.query,
            filters, canFilterTeamComposition, canFilterPlayerComposition, state.player, sort, hiddenLeaders, locations,
            state.favorites, favoriteFirst)
    end
    state.slowSearch = IsSlowSearch()
    state.queryMayMissNotes = (state.scope ~= "player" and limitedTeams) or (state.scope ~= "team" and limitedPlayers)
    state.hasLocalFilters = next(state.selected) ~= nil or state.style ~= nil or state.query:find("%S") ~= nil
        or (state.scope ~= "player" and teamCount > 0) or (state.scope ~= "team" and playerCount > 0)
    state.coverageMissing = state.searchStatus == "idle" and readyCategory ~= nil
        and readyCategory == state.categoryID
    Finder.View:Render(state)
    if YUI.IsForever then
        local view = Finder.View
        local slot = state.own and state.canPublish and not state.publishing and view:GetOwnRemoveSlot()
        view:SetOwnRemoveAvailable(API.LayoutOwnListingRemove(slot, state.skin == "dark", DisplayChanged))
    end
    local draft = state.publishDraft
    if state.publishing and not (draft and draft.unavailable) then
        local view = Finder.View
        local slots = draft and view:GetPublisherSlots()
        if API.LayoutNativePublisher(view:GetPublisherHost(), slots) == false and draft then
            MarkCompactPublisherUnavailable(draft)
            view:Render(state)
        end
    end
end

local function CheckRestrictions()
    local current = API.IsRestricted()
    if current ~= restricted then
        restricted = current
        CancelActivitySearch()
        CancelPublishSearch()
        ClearResults()
        snapshots, deferredCategory, queuedSearch = {}, nil, nil
        state.own = nil
        statusText = nil
        if restricted then
            ReleasePublisher()
            state.canPublish = false
            state.publishBlock = "restricted"
            levelColors, effectiveLevel = {}, nil
        end
        ownDirty, catalogDirty = true, true
    end
    return restricted
end

local function UpdatePublishAccess(inCombat)
    local grouped, canPublish, block = API.GetPublishFlags()
    state.inGroup = grouped
    state.canPublish = not restricted and not inCombat and canPublish
    state.publishBlock = restricted and "restricted" or inCombat and "combat" or block
end

local function SetRowActions(row)
    row.canWhisper = actionable and row.name ~= nil
    row.canInvite = canInvite and row.canWhisper and row.members == 1 or false
end

local function CommitBrowseSubmission(submission)
    if not submission or submission.categoryID ~= readyCategory or not availableCategories[readyCategory] then return end
    local preferences = BrowsePreferences(true)
    if type(preferences.selections) ~= "table" then preferences.selections = {} end
    preferences.selections[readyCategory] = submission.selection
    preferences.showAll = submission.showAll
    if readyCategory == state.categoryID then
        preferences.categoryID = readyCategory
        state.selected = CopySelection(submission.selection)
        appliedOffered, appliedLevels = submission.offered, submission.showAll
    end
end

local function SetSearchFailure(id, message, previous)
    failedCategory, readyCategory = id, nil
    if previous and previous.category == id then
        previous.expires = GetTime() + CACHE_TTL
        snapshots[id] = previous
    end
    if id == state.categoryID then statusText = message end
end

local function RebuildBatch()
    local submission, previous = browseSubmission, browsePrevious
    browseSubmission, browsePrevious = nil, nil
    local ids, reason = API.GetResultIDs()
    if not ids then
        local id = readyCategory
        ClearResults()
        if reason == "restricted" then
            snapshots = {}
            unreadableBatch = true
            state.own = nil
        else
            SetSearchFailure(id, Finder.L.searchResultsUnavailable, previous)
        end
        return
    end
    -- Keep native batch order even when an ID has no readable row.
    local unsafe, categoryMismatch = false, false
    for _, id in ipairs(ids) do
        if not batchIDs[id] then
            batchIDs[id] = true
            rowIDs[#rowIDs + 1] = id
            local raw, reason = API.GetResult(id, true)
            local row = raw and BuildRow(raw, readyCategory)
            if row then
                SetRowActions(row)
                rows[id] = row
            elseif raw then
                categoryMismatch = true
            elseif reason == "gone" then
                state.withdrawnIDs[id] = true
            elseif reason == "restricted" then
                unsafe = true
            end
        end
    end
    local empty = not next(rows)
    if unsafe and empty then
        ClearResults()
        snapshots = {}
        unreadableBatch = true
        state.own = nil
    elseif categoryMismatch and empty then
        local id = readyCategory
        ClearResults()
        SetSearchFailure(id, Finder.L.searchResultsUnavailable, previous)
    else
        CommitBrowseSubmission(submission)
        state.partialResults = unsafe
        if unsafe then
            snapshots = {}
        elseif localBatch and availableCategories[readyCategory] then
            local now = GetTime()
            TrimSnapshots(now)
            snapshots[readyCategory] = { coverage = coverage, rows = rows, ids = rowIDs,
                expires = now + CACHE_TTL, displayRows = {} }
        end
    end
end

local function Update()
    if not Finder.open then return end
    earlyOutcome, terminalBeforeRefresh = nil, nil
    local wasRestricted = restricted
    CheckRestrictions()
    local needsRender = renderQueued or catalogDirty or ownDirty or batchDirty or levelRangeDirty
        or dungeonProgressDirty or wasRestricted ~= restricted
    local actionsChanged
    if catalogDirty then
        UpdateCatalog()
        state.browseSupported = API.CanBrowse() and state.categoryID ~= nil
        ResumeClosedSearch()
    end
    if not restricted and (levelColorsDirty or ownDirty or batchDirty or next(rosterUpdates)) then
        if RefreshLevelColors() then needsRender = true end
    end
    if ownDirty then
        local _, _, canGroupInvite = API.GetGroupFlags()
        local inCombat = YUI.API.Security.InCombatLockdown()
        local canAct = not restricted and not inCombat
        local canSendInvite = canAct and YUI.IsForever and canGroupInvite
        actionsChanged = actionable ~= canAct or canInvite ~= canSendInvite
        actionable, canInvite = canAct, canSendInvite
        UpdatePublishAccess(inCombat)
        local active = not restricted and API.GetOwn()
        state.own = active and BuildRow(active) or nil
    end
    local draft = state.publishDraft
    if state.publishing and (not state.canPublish or (not (draft and draft.unavailable) and not API.IsNativePublisherVisible())
        or draft and (draft.editing ~= (state.own ~= nil) or draft.canChooseRoles == state.inGroup))
    then
        ReleasePublisher()
        needsRender = true
    end
    if catalogDirty or ownDirty or levelRangeDirty then UpdateActivities() end
    local opened
    if catalogDirty or dungeonLayoutDirty then
        local changed
        changed, opened = UpdateDungeonVisibility()
        needsRender = needsRender or changed
    end
    if opened or catalogDirty or ownDirty or levelRangeDirty or dungeonProgressDirty then UpdateDungeonCards() end
    if not restricted and readyCategory then
        if batchDirty then
            RebuildBatch()
        else
            local snapshot = snapshots[readyCategory]
            local withdrawnIDs = state.withdrawnIDs
            for id in pairs(rosterUpdates) do
                local entry, reason = API.GetResult(id, true)
                local fresh = entry and BuildRow(entry, readyCategory)
                if not SameRow(rows[id], fresh) then
                    if fresh then SetRowActions(fresh) end
                    rows[id] = fresh
                    if snapshot and snapshot.rows == rows then snapshot.displayRows[id] = nil end
                    needsRender = true
                end
                local withdrawn = reason == "gone" and true or nil
                if withdrawnIDs[id] ~= withdrawn then
                    withdrawnIDs[id] = withdrawn
                    needsRender = true
                end
                if reason == "restricted" then
                    snapshots = {}
                    if not state.partialResults then needsRender = true end
                    state.partialResults = true
                end
            end
        end
    end
    if actionsChanged and not batchDirty then
        for _, row in pairs(rows) do SetRowActions(row) end
    end
    if Finder.floatingWanted and (ownDirty or batchDirty and not state.own) then
        Finder:RenderFloatingListing(state.own)
    end
    for id in pairs(rosterUpdates) do rosterUpdates[id] = nil end
    catalogDirty, ownDirty, batchDirty, renderQueued, levelColorsDirty = false, false, false, false, false
    levelRangeDirty, dungeonProgressDirty, dungeonLayoutDirty = false, false, false
    if needsRender then Render() end
end

local function RunRefresh()
    refreshTimer = nil
    Update()
    if publishSearchCategory then SearchAfterPublish() end
    if activitySearchAt then ArmActivitySearch() end
    if queuedSearch then RunQueuedSearch() end
end

local function Queue()
    if Finder.open and not refreshTimer then refreshTimer = C_Timer.NewTimer(0, RunRefresh) end
end

local function CancelRefresh()
    if refreshTimer then
        refreshTimer:Cancel()
        refreshTimer = nil
    end
end

local function FinishSearchFeedback()
    if not searchFeedbackUntil then return end
    local delay = searchFeedbackUntil - GetTime()
    if delay <= 0 then
        searchFeedbackUntil = nil
        return
    end
    searchFeedbackTimer = C_Timer.NewTimer(delay, function()
        searchFeedbackUntil, searchFeedbackTimer = nil, nil
        renderQueued = true
        Queue()
    end)
end

local function SearchFinished(event)
    CancelSearchTimeout()
    if event == "blocked" or event == "dispatch-failed" then CancelSearchFeedback()
    else FinishSearchFeedback() end
    if event == "LFG_LIST_SEARCH_RESULTS_RECEIVED" and not overlappingSearch then
        readyCategory, failedCategory = pendingCategory, nil
        if coverage and not next(coverage) then renderQueued = true
        else batchDirty = true end
    else
        local message = event == "timeout" and Finder.L.searchTimeout
            or (event == "blocked" or event == "dispatch-failed") and Finder.L.searchUnavailable
            or event == "LFG_LIST_SEARCH_RESULTS_RECEIVED" and Finder.L.searchResultsUnavailable
            or Finder.L.searchFailed
        SetSearchFailure(pendingCategory, message, browsePrevious)
        browseSubmission, browsePrevious = nil, nil
        renderQueued = true
    end
    pendingCategory = nil
    if not overlappingSearch or event == "timeout" then
        requestUntil, overlappingSearch = nil, nil
    end
end

local function StartBatch(id, activities, now, fromClick)
    overlappingSearch = pendingCategory ~= nil or (requestUntil and now < requestUntil)
        or (not fromClick and terminalBeforeRefresh)
    ClearResults()
    pendingCategory = id
    lastSearchAt, requestUntil = now, now + SEARCH_TIMEOUT
    if fromClick and YUI.IsForever then searchFeedbackUntil = now + SEARCH_FEEDBACK_DURATION end
    localBatch = fromClick
    if deferredCategory == id then deferredCategory = nil end
    if activities and #activities > 0 then
        coverage = {}
        for _, activity in ipairs(activities) do coverage[activity] = true end
    end
    statusText = nil
    renderQueued = true
end

local function SearchTimerElapsed()
    searchTimer, searchTimerAt = nil, nil
    if not Finder.open then ClearClosedSearch(); return end
    local now = GetTime()
    local queuedTab = queuedSearch and queuedSearch.kind == "category"
    if requestUntil and now >= requestUntil and (pendingCategory or queuedTab) then
        if pendingCategory then SearchFinished("timeout") end
        if queuedTab then
            local id = queuedSearch.id
            queuedSearch, deferredCategory = nil, nil
            requestUntil, overlappingSearch = nil, nil
            SetSearchFailure(id, Finder.L.searchTimeout)
            renderQueued = true
        end
    elseif state.searchWaitSeconds then
        local seconds = WatchSearchWait(now)
        if seconds then
            if state.searchWaitSeconds ~= seconds then
                state.searchWaitSeconds = seconds
                Finder.View:UpdateSearchWait(seconds)
            end
            return
        end
        renderQueued = true
    elseif pendingCategory then
        WatchSearch()
        if not state.slowSearch and IsSlowSearch() then
            state.slowSearch = true
            Finder.View:UpdateSearchHint()
        end
        return
    end
    Queue()
end

local function WatchSearchAt(now, at)
    if searchTimerAt == at then return end
    CancelSearchTimeout()
    searchTimerAt = at
    searchTimer = C_Timer.NewTimer(math.max(0, at - now), SearchTimerElapsed)
end

WatchSearchWait = function(now)
    now = now or GetTime()
    local deadline = SearchAvailableAt(state.queuedSearchKind == "category")
    local seconds = math.ceil(deadline - now)
    if seconds <= 0 then return end
    WatchSearchAt(now, deadline - seconds + 1)
    return seconds
end

WatchSearch = function()
    if not pendingCategory then return end
    -- The hint and timeout share the original request clock, including after reopening.
    local now, hintAt = GetTime(), lastSearchAt + SEARCH_HINT_DELAY
    WatchSearchAt(now, now < hintAt and hintAt or requestUntil)
end

local function TrackUnobservedSearch(now)
    overlappingSearch = requestUntil and now < requestUntil
    lastSearchAt, requestUntil = now, now + SEARCH_TIMEOUT
end

local function NativeSearch(id, activities, coverageUnreadable)
    if dispatchingSearch then return end
    local now = GetTime()
    local wasRestricted = restricted
    if CheckRestrictions() then
        TrackUnobservedSearch(now)
        if not wasRestricted then
            Render()
            Queue()
        end
        return
    end
    if not id then
        TrackUnobservedSearch(now)
        ClearResults()
        deferredCategory, statusText = state.categoryID, nil
        Render()
        Queue()
        return
    end
    local receivedBeforeHook = earlyOutcome
    StartBatch(id, activities, now)
    if coverageUnreadable then coverage = {} end
    if receivedBeforeHook then SearchFinished(receivedBeforeHook) end
    WatchSearch()
    Queue()
end

local function OnSearchEvent(event, id)
    local terminal = event == "LFG_LIST_SEARCH_RESULTS_RECEIVED" or event == "LFG_LIST_SEARCH_FAILED"
    if terminal and type(dispatchingSearch) == "table" then
        dispatchingSearch.outcome = event
        return
    end
    local previous = restricted
    if CheckRestrictions() then
        if terminal and not overlappingSearch then requestUntil = nil end
        if not previous then Update() end
        return
    end
    if terminal then
        if pendingCategory then
            SearchFinished(event)
            terminalBeforeRefresh = true
        elseif requestUntil and GetTime() < requestUntil then
            -- A search abandoned on close or lockdown can still complete after reopening.
            if not overlappingSearch then
                requestUntil = nil
                if deferredCategory or state.searchWaitSeconds then
                    CancelSearchTimeout()
                    renderQueued = true
                end
            end
            terminalBeforeRefresh = true
        elseif event == "LFG_LIST_SEARCH_FAILED" then
            -- Native validation can fail before the secure post-hook runs in the same turn.
            earlyOutcome = event
        elseif not previous then
            return
        end
    elseif event == "LFG_LIST_SEARCH_RESULT_UPDATED" and readyCategory
        and not YUI.API.Security.IsSecretValue(id) and type(id) == "number" and batchIDs[id]
    then
        rosterUpdates[id] = true
    elseif not previous then
        return
    end
    Queue()
end

local function OnSearchBlocked(_, addon, operation)
    if YUI.API.Security.IsSecretValue(addon) or YUI.API.Security.IsSecretValue(operation)
        or addon ~= ADDON_NAME or type(operation) ~= "string"
    then
        return
    end
    if operation ~= "C_LFGList.Search" and operation ~= "C_LFGList.Search()" then return end
    if type(dispatchingSearch) == "table" then
        dispatchingSearch.blocked = true
        return
    end
    if not pendingCategory then return end
    if browseSubmission and browseSubmission.automatic then
        activityAutoUnavailable = true
        CancelActivitySearch()
    end
    SearchFinished("blocked")
    Queue()
end

local function GroupChanged(event, createdNew)
    local draft = state.publishDraft
    if YUI.IsForever and event == "LFG_LIST_ACTIVE_ENTRY_UPDATE" and draft and not draft.editing
        and not draft.unavailable and draft.category == state.categoryID
        and not YUI.API.Security.IsSecretValue(createdNew) and createdNew == true
    then
        publishSearchCategory = state.categoryID
    end
    ownDirty = true
    Queue()
end

local function ProgressChanged()
    if not YUI.IsForever then return end
    if Finder.Dungeons and Finder.Dungeons.InvalidateProgress then Finder.Dungeons:InvalidateProgress() end
    if not state.showDungeons then return end
    dungeonProgressDirty = true
    Queue()
end

local function CatalogChanged()
    activityCache = {}
    catalogDirty = true
    Queue()
end

local function LevelChanged()
    levelColorsDirty, ownDirty = true, true
    CatalogChanged()
end

function DisplayChanged()
    renderQueued = true
    dungeonLayoutDirty = true
    Queue()
end

local function StatusChanged()
    if activitySearchAt and YUI.API.Security.InCombatLockdown() then CancelActivitySearch() end
    local previous = restricted
    CheckRestrictions()
    if previous ~= restricted then
        CancelRefresh()
        Update()
    else
        ownDirty = true
        Queue()
    end
end

local function ObserveWhileOpen()
    if Finder.open then return true end
    -- Keep only timing for the actual call. The adapter skips argument and result reads.
    ClearClosedSearch()
    TrackUnobservedSearch(GetTime())
    return false
end

function Finder:ObserveNativeSearch()
    if not self.observing then self.observing = API.ObserveSearch(NativeSearch, ObserveWhileOpen) end
end

local function Subscribe()
    for _, event in ipairs({ "LFG_LIST_SEARCH_RESULTS_RECEIVED", "LFG_LIST_SEARCH_FAILED", "LFG_LIST_SEARCH_RESULT_UPDATED" }) do
        Event:On(event, OnSearchEvent, Finder)
    end
    Event:On("ADDON_ACTION_BLOCKED", OnSearchBlocked, Finder)
    Event:On("ADDON_ACTION_FORBIDDEN", OnSearchBlocked, Finder)
    for _, event in ipairs({ "GROUP_ROSTER_UPDATE", "PARTY_LEADER_CHANGED", "PLAYER_ROLES_ASSIGNED", "LFG_LIST_ACTIVE_ENTRY_UPDATE",
        "LFG_LIST_CENSORED_ACTIVE_ENTRY_UPDATE", "LFG_LIST_REVEALED_CENSORED_ACTIVE_ENTRY", "LFG_LIST_ROLE_UPDATE" }) do
        Event:On(event, GroupChanged, Finder)
    end
    for _, event in ipairs({ "QUEST_TURNED_IN", "LFG_COMPLETION_REWARD", "CRITERIA_UPDATE" }) do
        Event:On(event, ProgressChanged, Finder)
    end
    Event:On("LFG_LIST_AVAILABILITY_UPDATE", CatalogChanged, Finder)
    Event:On("PLAYER_LEVEL_UP", LevelChanged, Finder)
    Event:On("UNIT_LEVEL", LevelChanged, Finder, { unit = "player" })
    if YUI.IsForever then
        local function RefreshOwnPortrait() Finder.View:RefreshOwnPortrait() end
        Event:On("UNIT_MODEL_CHANGED", RefreshOwnPortrait, Finder, { unit = "player" })
        Event:On("PLAYER_EQUIPMENT_CHANGED", RefreshOwnPortrait, Finder)
        Event:On("PORTRAITS_UPDATED", function() Finder.View:RefreshOwnPortrait(true) end, Finder)
    end
    Event:On("UI_SCALE_CHANGED", DisplayChanged, Finder)
    Event:On("DISPLAY_SIZE_CHANGED", DisplayChanged, Finder)
    Event:On("PLAYER_ENTERING_WORLD", function()
        StatusChanged()
        if YUI.IsForever then Finder.View:RefreshOwnPortrait() end
    end, Finder)
    for _, event in ipairs({ "ZONE_CHANGED_NEW_AREA", "PLAYER_REGEN_DISABLED", "PLAYER_REGEN_ENABLED",
        "ENCOUNTER_START", "ENCOUNTER_END", "CHAT_MSG_RESTRICTED", "PVP_MATCH_ACTIVE", "PVP_MATCH_COMPLETE" }) do
        Event:On(event, StatusChanged, Finder)
    end
end

local function BuildStyles()
    local enum = Enum and Enum.LFGEntryGeneralPlaystyle or {}
    local styles = {}
    for _, item in ipairs({ {"FunSerious", "styleSerious"}, {"FunRelaxed", "styleRelaxed"}, {"Learning", "styleLearning"}, {"Expert", "styleExpert"} }) do
        local id = enum[item[1]]
        if id then styles[#styles + 1] = { id = id, name = Finder.L[item[2]], tone = item[1] } end
    end
    return styles
end

function Finder:GetOpenListing()
    return state.own
end

function Finder:IsSearchOnOpenEnabled()
    local profile = YUI.DB and YUI.DB:GetProfile(PRODUCT_ID)
    return not profile or profile.groupFinderSearchOnOpen ~= false
end

function Finder:IsFavoriteFirstEnabled()
    local profile = YUI.IsForever and YUI.DB and YUI.DB:GetProfile(PRODUCT_ID)
    return not profile or profile.groupFinderFavoriteFirst ~= false
end

function Finder:SetFavoriteFirstEnabled(value)
    if not YUI.IsForever or YUI.API.Security.IsSecretValue(value) or type(value) ~= "boolean" then return end
    local profile = YUI.DB and YUI.DB:GetProfile(PRODUCT_ID)
    if not profile or (profile.groupFinderFavoriteFirst ~= false) == value then return end
    profile.groupFinderFavoriteFirst = value
    state.favoriteRevision = state.favoriteRevision + 1
    if self.open then
        CheckRestrictions()
        Render()
    end
end

function Finder:Open()
    if not self.enabled or self.open then return end
    local reason = self:GetOpenBlockReason()
    if reason then return false, reason end
    self.open = true
    autoSearchOnOpen = self:IsSearchOnOpenEnabled()
    if self.floatingActive then self:StopFloatingWatch() end
    if YUI.IsForever then
        hiddenLeaders = HiddenLeaderStore()
        favorites = FavoriteStore()
        local preferences = BrowsePreferences()
        state.categoryID = type(preferences.categoryID) == "number" and preferences.categoryID or nil
        state.showAll = preferences.showAll == true
        LoadActivitySelection()
    end
    statusText = nil
    state.browseSupported = API.CanBrowse()
    state.playerLevelCap = YUI.IsForever and API.GetPlayerLevelCap() or nil
    state.dungeonPane = nil
    state.canShowDungeons, state.showDungeons, state.dungeonsFloating = false, false, false
    state.styles = BuildStyles()
    ClearDungeonCards()
    state.skin = self:GetSkin()
    state.displayOptions = self:GetDisplayOptions()
    if Finder.Dungeons and Finder.Dungeons.InvalidateProgress then Finder.Dungeons:InvalidateProgress() end
    self:ObserveNativeSearch()
    self.View:Show()
    Subscribe()
    catalogDirty, ownDirty = true, true
    Update()
    return true
end

function Finder:Close(forgetSnapshots)
    if forgetSnapshots then
        snapshots = {}
        ClearClosedSearch()
    end
    if not self.open then return end
    if YUI.IsForever and not forgetSnapshots and not restricted and not overlappingSearch then
        local received = not pendingCategory and readyCategory and batchDirty
        local id = pendingCategory or (received and readyCategory)
        if id then
            local now = GetTime()
            local expires = received and now + CACHE_TTL or requestUntil
            if expires and expires > now then
                closedSearch = { categoryID = id, coverage = coverage, localBatch = localBatch,
                    submission = browseSubmission, received = received, expires = expires }
            end
        end
    end
    self.open = nil
    ReleasePublisher()
    if YUI.IsForever then API.LayoutOwnListingRemove() end
    Event:OffOwner(self)
    CancelRefresh()
    CancelPublishSearch()
    CancelActivitySearch()
    ClearResults()
    if closedSearch and not closedSearch.received then
        Event:On("LFG_LIST_SEARCH_RESULTS_RECEIVED", OnClosedSearchFinished, closedSearchOwner)
        Event:On("LFG_LIST_SEARCH_FAILED", OnClosedSearchFinished, closedSearchOwner)
        WatchSearchAt(GetTime(), closedSearch.expires)
    end
    deferredCategory, statusText, queuedSearch = nil, nil, nil
    activityCache = {}
    levelColors, effectiveLevel, levelColorsDirty = {}, nil, false
    state.own, state.teams, state.players = nil, {}, {}
    state.locations = nil
    hiddenLeaders, favorites, state.favorites = nil, nil, nil
    ClearDungeonCards()
    state.queryMayMissNotes = nil
    renderQueued = false
    levelRangeDirty, dungeonProgressDirty, dungeonLayoutDirty = false, false, false
    state.statusText, state.searchDeferred, state.resultsCached, state.waitingForSearch = nil, false, false, false
    state.searchWaitSeconds = nil
    state.queuedSearchKind = nil
    state.searchFailed = nil
    self.View:Hide()
    if self.floatingWanted then self:SyncFloating() end
end

local function ChangeCategory(id)
    if state.categoryID == id then return end
    CancelPublishSearch()
    CancelActivitySearch()
    CancelSearchFeedback()
    if not pendingCategory then CancelSearchTimeout() end
    state.categoryID = id
    statusText, deferredCategory, queuedSearch = nil, nil, nil
    LoadActivitySelection()
    if YUI.IsForever and availableCategories[id] then BrowsePreferences(true).categoryID = id end
    UpdateActivities()
    UpdateDungeonVisibility()
    UpdateDungeonCards()
    return true
end

function Finder:SetCategory(id)
    if ChangeCategory(id) then Render() end
end

function Finder:SetActivity(id, single)
    if not self.open or YUI.API.Security.IsSecretValue(id) or (id ~= nil and (type(id) ~= "number" or id % 1 ~= 0)) then return end
    if single and id then
        local info = Activity(id)
        if info and info.category then self:SetCategory(info.category) end
    end
    if id and not state.offered[id] then return end
    CancelActivitySearch()
    appliedOffered, appliedLevels = nil, state.showAll == true
    Model.SetActivity(state.selected, id, single)
    if state.activityDraft then state.activityDraft = CopySelection(state.selected) end
    UpdateDungeonSelection()
    Render()
end

local function RedrawActivitySelection()
    UpdateActivitySearchControls()
    Finder.View:Render(state)
end

function Finder:CancelActivityAutoSearch()
    if not activitySearchAt then return end
    CancelActivitySearch()
    if self.open then RedrawActivitySelection() end
end

local function QueueActivityAutoSearch()
    if activityAutoUnavailable or not state.searchEnabled or state.publishing then return end
    local submitted = browseSubmission and browseSubmission.categoryID == state.categoryID and browseSubmission
    local levels = appliedLevels
    if submitted then levels = submitted.showAll end
    if not HasActivityDraft(submitted and submitted.selection or state.selected, levels) then return end
    queuedSearch, state.queuedSearchKind = nil, nil
    activitySearchAt = GetTime() + ACTIVITY_SEARCH_DELAY
    ArmActivitySearch()
    return true
end

function Finder:QueueActivityPickerSearch(selection, levels)
    if not self.open or not YUI.IsForever or not HasActivityDraft(selection, levels) then return end
    if QueueActivityAutoSearch() then RedrawActivitySelection() end
end

function Finder:ToggleSearchActivity(id, autoSearch)
    if not self.open or not YUI.IsForever or YUI.API.Security.IsSecretValue(id)
        or (id ~= nil and (type(id) ~= "number" or not state.offered[id])) then return end
    CancelActivitySearch()
    Model.SetActivity(state.activityDraft, id, false)
    UpdateDungeonSelection()
    if id and autoSearch then QueueActivityAutoSearch() end
    RedrawActivitySelection()
end

function Finder:SetScope(scope)
    if scope == state.scope then return end
    state.scope = scope
    Render()
end

function Finder:SetStyle(style)
    if style == state.style then return end
    state.style = style
    Render()
end

function Finder:ToggleResultFilter(scope, key, condition)
    if not self.open or not YUI.IsForever then return end
    local secret = YUI.API.Security.IsSecretValue
    if secret(scope) or secret(key) or secret(condition) then return end
    if scope ~= "team" and scope ~= "player" then return end
    if state.scope ~= "all" and scope ~= state.scope then return end
    local canFilterComposition = (scope == "team" and state.canFilterTeamComposition)
        or (scope == "player" and state.canFilterPlayerComposition)
    local filters = state.resultFilters[scope]
    local updated = {
        favoritesOnly = filters.favoritesOnly, hideMultiActivity = filters.hideMultiActivity, differentClass = filters.differentClass,
        differentArmor = filters.differentArmor, tank = filters.tank, healer = filters.healer,
        minLevel = filters.minLevel, maxLevel = filters.maxLevel, area = filters.area,
    }
    if key == "clear" then
        updated = {}
    elseif scope == "player" and key == "area" and state.locations then
        if condition ~= "all" and condition ~= "localZone" and condition ~= "localNear"
            and condition ~= "dungeon" and condition ~= "dungeonNear" then return end
        if not Finder.Locations.Available(state.locations, condition) then return end
        updated.area = condition ~= "all" and condition or nil
        if updated.area == filters.area then return end
    elseif scope == "team" and (key == "hideMultiActivity" or key == "favoritesOnly") then
        updated[key] = not filters[key] or nil
    elseif scope == "player" and (key == "tank" or key == "healer") and condition == nil then
        updated[key] = not filters[key] or nil
    elseif canFilterComposition then
        if key == "differentClass" or key == "differentArmor" then
            updated[key] = not filters[key] or nil
        elseif scope == "team" and (key == "tank" or key == "healer")
            and (condition == "present" or condition == "absent")
        then
            updated[key] = filters[key] ~= condition and condition or nil
        else
            return
        end
    else
        return
    end
    local previous = state.resultFilters
    state.resultFilters = { team = previous.team, player = previous.player }
    state.resultFilters[scope] = updated
    Render()
end

function Finder:SetPlayerLevelRange(lowText, highText)
    if not self.open or not YUI.IsForever or state.scope == "team" then return false end
    local cap = state.playerLevelCap
    local function Parse(text)
        if YUI.API.Security.IsSecretValue(text) or type(text) ~= "string" or not text:match("^%d+$") then return end
        return math.min(cap, math.max(1, tonumber(text)))
    end
    local low, high = Parse(lowText), Parse(highText)
    if low and high and low > high then low, high = high, low end
    local previous = state.resultFilters
    local player = previous.player
    if player.minLevel == low and player.maxLevel == high then return false end
    state.resultFilters = { team = previous.team, player = {
        differentClass = player.differentClass, differentArmor = player.differentArmor,
        tank = player.tank, healer = player.healer, area = player.area, minLevel = low, maxLevel = high,
    } }
    Render()
    return true
end

function Finder:SetPlayerSort(sort)
    if not self.open or not YUI.IsForever or state.scope ~= "player"
        or YUI.API.Security.IsSecretValue(sort) or state.playerSort == sort then return end
    if sort == "localZone" or sort == "dungeon" then
        if not state.locations or not Finder.Locations.Available(state.locations, sort) then return end
    elseif sort ~= "native" and sort ~= "levelDesc" and sort ~= "levelAsc" then return end
    state.playerSort = sort
    Render()
end

function Finder:SetQuery(text)
    if text == state.query then return end
    state.query = text
    renderQueued = true
    Queue()
end

function Finder:SetAllLevels(value)
    if value == state.showAll then return end
    state.showAll = value
    appliedOffered, appliedLevels = nil, value == true
    levelRangeDirty = true
    Queue()
end

function Finder:SetSearchAllLevels(value)
    if not self.open or value == state.showAll then return end
    CancelActivitySearch()
    appliedOffered = appliedOffered or state.offered
    state.showAll = value
    levelRangeDirty = true
    Queue()
end

function Finder:GetSkin()
    local profile = YUI.DB and YUI.DB:GetProfile(PRODUCT_ID)
    return profile and profile.groupFinderSkin == "dark" and "dark" or "native"
end

function Finder:SetSkin(skin)
    if skin ~= "native" and skin ~= "dark" then return end
    local profile = YUI.DB and YUI.DB:GetProfile(PRODUCT_ID)
    if profile and profile.groupFinderSkin ~= skin then profile.groupFinderSkin = skin end
    if state.skin == skin then return end
    state.skin = skin
    if self.open then Render() end
end

local function NormalizeDisplayOption(key, value)
    if YUI.API.Security.IsSecretValue(value) then value = nil end
    if key == "portrait" then
        return (value == "2d" or value == "off") and value or "3d"
    elseif key == "smoothScroll" then
        return value ~= false
    end
    local minimum, maximum, default
    if key == "scrollStep" then
        minimum, maximum, default = 20, 140, 100
    elseif key == "portraitSize" then
        minimum, maximum, default = 80, 160, 120
    elseif key == "portraitY" then
        minimum, maximum, default = -20, 20, 7
    end
    if not default then return end
    if type(value) ~= "number" or value ~= value then return default end
    return math.max(minimum, math.min(maximum, math.floor(value + .5)))
end

function Finder:GetDisplayOptions()
    local profile = YUI.DB and YUI.DB:GetProfile(PRODUCT_ID)
    local saved = profile and type(profile.groupFinderDisplay) == "table" and profile.groupFinderDisplay or {}
    return {
        portrait = NormalizeDisplayOption("portrait", saved.portrait),
        portraitSize = NormalizeDisplayOption("portraitSize", saved.portraitSize),
        portraitY = NormalizeDisplayOption("portraitY", saved.portraitY),
        smoothScroll = NormalizeDisplayOption("smoothScroll", saved.smoothScroll),
        scrollStep = NormalizeDisplayOption("scrollStep", saved.scrollStep),
    }
end

function Finder:SetDisplayOption(key, value)
    local profile = YUI.DB and YUI.DB:GetProfile(PRODUCT_ID)
    value = NormalizeDisplayOption(key, value)
    if not profile or value == nil then return end
    if type(profile.groupFinderDisplay) ~= "table" then profile.groupFinderDisplay = {} end
    if profile.groupFinderDisplay[key] == value then return end
    profile.groupFinderDisplay[key] = value
    if self.open then
        state.displayOptions = self:GetDisplayOptions()
        if key == "portrait" then
            self.View:Render(state)
        elseif key == "portraitSize" or key == "portraitY" then
            self.View:SetPortraitFraming()
        else
            self.View:SetScrollOptions(state.displayOptions)
        end
    end
end

local function WhisperTemplateKey(atMaxLevel)
    return atMaxLevel and "groupFinderWhisperMaxLevelTemplate" or "groupFinderWhisperTemplate"
end

function Finder:IsWhisperTemplateEnabled()
    local profile = YUI.DB and YUI.DB:GetProfile(PRODUCT_ID)
    local enabled = profile and profile.groupFinderWhisperEnabled
    return YUI.API.Security.IsSecretValue(enabled) or enabled ~= false
end

function Finder:SetWhisperTemplateEnabled(enabled)
    if YUI.API.Security.IsSecretValue(enabled) or type(enabled) ~= "boolean" then return end
    local profile = YUI.DB and YUI.DB:GetProfile(PRODUCT_ID)
    if profile then profile.groupFinderWhisperEnabled = enabled end
end

function Finder:GetWhisperTemplate(atMaxLevel)
    local profile = YUI.DB and YUI.DB:GetProfile(PRODUCT_ID)
    local template = profile and profile[WhisperTemplateKey(atMaxLevel)]
    if not YUI.API.Security.IsSecretValue(template) and type(template) == "string" then return template end
    return self.L[atMaxLevel and "whisper.default_max_level" or "whisper.default_leveling"]
end

function Finder:SetWhisperTemplate(template, atMaxLevel)
    if YUI.API.Security.IsSecretValue(template) or (template ~= nil and type(template) ~= "string") then return end
    local profile = YUI.DB and YUI.DB:GetProfile(PRODUCT_ID)
    if profile then profile[WhisperTemplateKey(atMaxLevel)] = template end
end

function Finder:ShowDungeons()
    if not self.open or not state.canShowDungeons or state.showDungeons then return end
    state.dungeonPane = "open"
    UpdateDungeonVisibility()
    UpdateDungeonCards()
    Render()
end

function Finder:DismissDungeons()
    if not self.open or not state.showDungeons then return end
    state.dungeonPane = "closed"
    UpdateDungeonVisibility()
    Render()
end

function SubmitSearch(id, afterPublish, automatic, queuedKind)
    if not Finder.open or not availableCategories[id] then return end
    if CheckRestrictions() then Render(); return end
    if dispatchingSearch or not state.browseSupported then return end
    if YUI.API.Security.InCombatLockdown() then
        statusText = Finder.L.searchUnavailable
        Render()
        return
    end
    local categoryChanged = ChangeCategory(id)
    local categorySwitch = YUI.IsForever and (categoryChanged or queuedKind == "category"
        or queuedSearch and queuedSearch.id == id and queuedSearch.kind == "category")
    if not categoryChanged and (catalogDirty or ownDirty or levelRangeDirty) then UpdateActivities() end
    local now = GetTime()
    TrimSnapshots(now)
    if pendingCategory or now < SearchAvailableAt(categorySwitch) then
        if id == pendingCategory and not categoryChanged then return end
        deferredCategory = id ~= pendingCategory and id or nil
        if categorySwitch and deferredCategory and not queuedSearch then
            queuedSearch = { id = id, kind = "category" }
        end
        Render()
        return
    end
    local selection = not afterPublish and state.activityDraft or state.selected
    local hasSelection = next(selection) ~= nil
    local activities = {}
    for _, activity in ipairs(state.activities) do
        if not hasSelection or selection[activity.id] then activities[#activities + 1] = activity.id end
    end
    local sentActivities = #activities > 0 and activities or nil
    local submission, previous
    if state.activityDraft and not afterPublish then
        submission = { categoryID = id, selection = CopySelection(selection), showAll = state.showAll == true,
            offered = state.offered, automatic = automatic }
        if id == readyCategory and Status() == "ready" and not state.partialResults and next(rows) then
            local saved = snapshots[id]
            previous = { category = id, rows = rows, ids = rowIDs, coverage = coverage,
                selection = CopySelection(RequestedActivities()),
                displayRows = saved and saved.rows == rows and saved.displayRows or {} }
        end
    end
    queuedSearch = nil
    if not afterPublish then CancelActivitySearch() end
    CancelPublishSearch()
    if automatic then
        -- A restricted timer call can fail synchronously. Keep the current batch until the client accepts it.
        local attempt = {}
        dispatchingSearch = attempt
        local search = API.SearchFromActivityFilter or API.SearchFromClick
        local accepted = search(id, sentActivities)
        dispatchingSearch = nil
        if not accepted or attempt.blocked then
            activityAutoUnavailable = true
            if queuedKind then
                SetSearchFailure(id, Finder.L.searchManualRetry, previous)
            else
                statusText = Finder.L.searchManualRetry
            end
            Render()
            return
        end
        StartBatch(id, sentActivities, now, true)
        browseSubmission, browsePrevious = submission, previous
        if attempt.outcome then SearchFinished(attempt.outcome) end
    else
        StartBatch(id, sentActivities, now, true)
        browseSubmission, browsePrevious = submission, previous
        dispatchingSearch = true
        local search = afterPublish and API.SearchAfterPublish or API.SearchFromClick
        local accepted = search(id, sentActivities)
        dispatchingSearch = nil
        if not accepted and pendingCategory == id then
            SearchFinished("dispatch-failed")
        end
    end
    WatchSearch()
    if categoryChanged then
        CancelRefresh()
        Update()
    else
        Queue()
    end
end

local function RunActivitySearch()
    activitySearchTimer = nil
    ArmActivitySearch()
end

function ArmActivitySearch()
    if not activitySearchAt or activitySearchTimer or pendingCategory then return end
    if not Finder.open or not state.searchEnabled or state.publishing or activityAutoUnavailable
        or YUI.API.Security.InCombatLockdown() or not availableCategories[state.categoryID]
    then
        CancelActivitySearch()
        if Finder.open then RedrawActivitySelection() end
        return
    end
    local delay = math.max(activitySearchAt, SearchAvailableAt()) - GetTime()
    if delay > 0 then
        activitySearchTimer = C_Timer.NewTimer(delay, RunActivitySearch)
        return
    end
    CancelActivitySearch()
    if HasActivityDraft(state.selected, appliedLevels) then SubmitSearch(state.categoryID, false, true)
    else RedrawActivitySelection() end
end

function SearchAfterPublish()
    local id = publishSearchCategory
    if not id then return end
    local status = Status()
    if not Finder.open or not state.own or id ~= state.categoryID or not state.browseSupported
        or status == "ready" or status == "restricted" or YUI.API.Security.InCombatLockdown()
    then
        CancelPublishSearch()
        if Finder.open and status ~= "ready" then Render() end
        return
    end
    -- Wait for Blizzard's search to finish and share the manual refresh interval.
    if pendingCategory or searchTimer then return end
    local now = GetTime()
    local deadline = SearchAvailableAt()
    if deadline > now then
        WatchSearchAt(now, deadline)
        return
    end
    SubmitSearch(id, true)
end

function Finder:Search()
    queuedSearch = nil
    SubmitSearch(state.categoryID)
end

function Finder:SearchOnOpen()
    if not autoSearchOnOpen then return end
    if YUI.IsForever and state.browseSupported and not restricted and not YUI.API.Security.InCombatLockdown() then
        if Status() == "ready" then return end
        if pendingCategory or GetTime() < SearchAvailableAt() then
            queuedSearch = { id = state.categoryID, kind = "reopen" }
            if pendingCategory ~= state.categoryID then deferredCategory = state.categoryID end
            Render()
            return
        end
    end
    self:Search()
end

function RunQueuedSearch()
    local id, kind = queuedSearch.id, queuedSearch.kind
    if id ~= state.categoryID or not state.browseSupported or restricted or state.publishing or activitySearchAt
        or Status() == "ready" or YUI.API.Security.InCombatLockdown() then
        queuedSearch = nil
        if state.queuedSearchKind then Render() end
        return
    end
    if pendingCategory then return end
    local now = GetTime()
    local deadline = SearchAvailableAt(kind == "category")
    -- A tab switch needs a terminal event even when the previous request has no readable category.
    if now < deadline or (kind == "category" and requestUntil) then
        if not searchTimer then WatchSearchAt(now, deadline) end
        return
    end
    queuedSearch, deferredCategory = nil, nil
    SubmitSearch(id, false, true, kind)
end

function Finder:SelectCategoryAndSearch(id)
    if self.open and not YUI.API.Security.IsSecretValue(id) then
        if queuedSearch and queuedSearch.kind == "reopen" then queuedSearch = nil end
        SubmitSearch(id)
    end
end

function Finder:ToggleDungeonActivity(id, autoSearch)
    if not state.showDungeons or YUI.API.Security.IsSecretValue(id) or type(id) ~= "number" then return end
    self:ToggleSearchActivity(id, autoSearch)
end

function Finder:ClosePublisher()
    if not self.open or not state.publishing then return end
    ReleasePublisher()
    Render()
end

function Finder:FocusPublisherComment()
    if state.publishDraft then API.FocusNativePublisherComment() end
end

local function OpenFullPublisher()
    local docked, opened = API.OpenNativePublisher(Finder.View:GetPublisherHost(), DisplayChanged)
    if docked then return end
    state.publishing = nil
    opened = opened or API.OpenNativeListing()
    statusText = Finder.L[opened and "nativeListingHint" or "nativeUnavailable"]
    Render()
end

function Finder:UseFullPublisher()
    local draft = state.publishDraft
    if not draft or CheckRestrictions() or YUI.API.Security.InCombatLockdown() then return end
    state.publishDraft = nil
    Render()
    if draft.unavailable then OpenFullPublisher() end
end

local publisherRoles = { "tank", "healer", "damage" }

local function PublisherPreferences(create)
    local db = YUI.DB and YUI.DB:GetAceDB(PRODUCT_ID)
    local char = db and db.char
    if not char then return end
    if type(char.groupFinderPublisher) ~= "table" then
        if not create then return end
        char.groupFinderPublisher = {}
    end
    return char.groupFinderPublisher
end

local function DefaultPublisherStyle(preferences)
    local default
    for _, style in ipairs(state.styles) do
        if preferences and style.id == preferences.style then return style.id end
        if style.tone == "FunSerious" then default = style.id end
    end
    return default
end

local function BuildPublisherDraft(inGroup)
    if not YUI.IsForever then return end
    local own = state.own
    local first = own and Activity(own.activityIDs[1])
    local category = first and first.category or not own and state.categoryID
    if not category then return end

    local preferences = PublisherPreferences()
    local draft = {
        category = category, activities = {}, selected = {}, roles = {},
        style = own and own.style or not own and DefaultPublisherStyle(preferences) or nil,
        editing = own ~= nil, canChooseRoles = not inGroup,
    }
    local catalog = {}
    for _, id in ipairs(API.GetActivityIDs(category)) do
        local entry = Activity(id)
        if entry and entry.category == category and not catalog[id] then
            catalog[id] = true
            draft.activities[#draft.activities + 1] = entry
        end
    end
    if #draft.activities == 0 then return end
    if own then
        for _, id in ipairs(own.activityIDs) do
            if not catalog[id] then return end
            draft.selected[id] = true
        end
    else
        for id in pairs(state.selected) do
            if catalog[id] then draft.selected[id] = true end
        end
    end
    if draft.canChooseRoles then
        local saved = not draft.editing and preferences and preferences.roles
        local recommended = not draft.editing and type(saved) ~= "table" and API.GetSinglePublisherRole()
        for _, role in ipairs(publisherRoles) do
            if recommended then
                draft.roles[role] = recommended == role
            elseif type(saved) == "table" and type(saved[role]) == "boolean" then
                draft.roles[role] = saved[role]
            end
        end
    end
    return draft
end

local function ApplyPublisherSelection(draft)
    local synced = API.SyncNativePublisher(draft)
    if not synced then MarkCompactPublisherUnavailable(draft) end
    Render()
    return synced and not draft.unavailable
end

function Finder:SetPublisherRecommendations(clear)
    local draft = state.publishDraft
    if not draft or draft.unavailable or not draft.choices or draft.category ~= 2 then return end
    local changed = false
    for _, entry in ipairs(draft.choices) do
        if clear and draft.selected[entry.id] then
            draft.selected[entry.id], changed = nil, true
        elseif not clear and entry.distance == 0 and not draft.selected[entry.id] then
            draft.selected[entry.id], changed = true, true
        end
    end
    if changed then
        draft.selectionRevision = (draft.selectionRevision or 0) + 1
        ApplyPublisherSelection(draft)
    end
end

function Finder:SetPublisherActivity(id)
    local draft = state.publishDraft
    if not draft or draft.unavailable or YUI.API.Security.IsSecretValue(id) then return end
    for _, activity in ipairs(draft.activities) do
        if activity.id == id then
            Model.SetActivity(draft.selected, id)
            draft.selectionRevision = (draft.selectionRevision or 0) + 1
            ApplyPublisherSelection(draft)
            return
        end
    end
end

function Finder:SetPublisherStyle(id)
    local draft = state.publishDraft
    if not draft or draft.unavailable or draft.editing or draft.hasStyle == false
        or YUI.API.Security.IsSecretValue(id) or id == draft.style then return end
    for _, style in ipairs(state.styles) do
        if style.id == id then
            draft.style = id
            if ApplyPublisherSelection(draft) then
                local preferences = PublisherPreferences(true)
                if preferences then preferences.style = id end
            end
            return
        end
    end
end

function Finder:SetPublisherRole(role)
    local draft = state.publishDraft
    if not draft or draft.unavailable or not draft.canChooseRoles
        or YUI.API.Security.IsSecretValue(role) or draft.roles[role] == nil then return end
    draft.roles[role] = not draft.roles[role]
    if ApplyPublisherSelection(draft) then
        local preferences = PublisherPreferences(true)
        if preferences then
            preferences.roles = { tank = draft.roles.tank, healer = draft.roles.healer, damage = draft.roles.damage }
        end
    end
end

function Finder:Publish()
    if not self.open or state.publishing then return end
    if CheckRestrictions() then Render(); return end
    UpdatePublishAccess(YUI.API.Security.InCombatLockdown())
    if not state.canPublish then Render(); return end
    queuedSearch = nil
    CancelActivitySearch()
    local inGroup = state.inGroup
    state.publishing, statusText = true, nil
    if not YUI.IsForever then
        Render()
        OpenFullPublisher()
        return
    end
    local draft = BuildPublisherDraft(inGroup) or {
        category = state.categoryID, editing = state.own ~= nil, activities = {}, selected = {}, roles = {},
        canChooseRoles = not inGroup, unavailable = true,
    }
    state.publishDraft = draft
    if type(rawget(_G, "YUI_ErrorCollector")) == "table" then
        rawset(Finder, draft.editing and "lfgEditObserved" or "lfgPublishObserved", true)
    end
    Render()
    if not draft.unavailable then
        local view = self.View
        local _, _, compact = API.OpenNativePublisher(view:GetPublisherHost(), DisplayChanged, draft, view:GetPublisherSlots())
        if compact and draft.category == 2 then
            draft.level = API.GetPlayer().level
            draft.choices = Finder.Dungeons:PublisherChoices(draft.activities, draft.level)
        end
        if not compact then MarkCompactPublisherUnavailable(draft) end
        Render()
    end
end

local function ResultActionFailed(id, reason)
    if reason == "changed" then
        statusText = Finder.L.actionResultChanged
        rosterUpdates[id], renderQueued = true, true
        Queue()
    else
        statusText = Finder.L.actionUnavailable
        Render()
    end
end

local function ReadWhisperTalents(player)
    local talent = YUI.API.Talent
    local read = talent and talent.GetCurrentConfigurationSpecializationInfo
    local isSecret = YUI.API.Security.IsSecretValue
    player.spec, player.talents = false, false
    if not read then return end
    local info = read()
    if isSecret(info) or type(info) ~= "table" then return end
    if not isSecret(info.name) and type(info.name) == "string" then player.spec = info.name end
    local a, b, c = info.points1, info.points2, info.points3
    if isSecret(a) or isSecret(b) or isSecret(c)
        or type(a) ~= "number" or type(b) ~= "number" or type(c) ~= "number" then return end
    player.talents = string.format("%d/%d/%d", a, b, c)
    if a + b + c == 0 then player.spec = Finder.L["whisper.unassigned"] end
end

-- 预览在一次编辑中复用角色快照，实际密语始终以点击时的角色为准。
function Finder:FormatWhisperTemplate(template, player)
    if YUI.API.Security.IsSecretValue(template) or type(template) ~= "string" then return end
    template = template:gsub("[\r\n]+", " ")
    local missing
    local draft = template:gsub("{([%a]+)}", function(tag)
        local value
        if tag == "level" then
            value = player.level
        elseif tag == "ilvl" then
            if player.ilvl == nil then
                local equipped = YUI.API.PaperDoll.ReadAverageItemLevel("player").equipped
                player.ilvl = not YUI.API.Security.IsSecretValue(equipped) and type(equipped) == "number"
                    and math.floor(equipped + 0.5) or false
                -- 国服密语可能拦截半角 64，只替换本次模板中的装等占位符。
                local unit = YUI.API.Unit
                if player.ilvl == 64 and unit and unit.GetForeverRegion and unit.GetForeverRegion() == "cn" then
                    player.ilvl = "６４"
                end
            end
            value = player.ilvl
        elseif tag == "class" then
            value = player.className
        elseif tag == "spec" or tag == "talents" then
            if player.spec == nil then ReadWhisperTalents(player) end
            value = player[tag]
        else
            return
        end
        if not value or value == "" then missing = true end
        return value
    end)
    if not missing then return draft end
end

local function BuildWhisperDraft()
    if not Finder:IsWhisperTemplateEnabled() then return end
    local player = API.GetPlayer()
    local levelCap = API.GetPlayerLevelCap()
    local atMaxLevel = player.level ~= nil and levelCap ~= nil and player.level >= levelCap
    return Finder:FormatWhisperTemplate(Finder:GetWhisperTemplate(atMaxLevel), player)
end

function Finder:Whisper(id, displayedName)
    if not self.open or YUI.API.Security.IsSecretValue(id) then return end
    if CheckRestrictions() then Render(); return end
    local row = rows[id]
    if Status() ~= "ready" or not row or not row.name then return end
    if YUI.API.Security.IsSecretValue(displayedName) then return end
    local draft = row.members > 1 and BuildWhisperDraft() or nil
    local accepted, reason = API.Whisper(id, draft, displayedName or row.name)
    if not accepted then ResultActionFailed(id, reason) end
end

function Finder:Invite(id, displayedName)
    if not self.open or YUI.API.Security.IsSecretValue(id) then return end
    if CheckRestrictions() then Render(); return end
    local row = rows[id]
    if Status() ~= "ready" or not row or not row.name then return end
    if YUI.API.Security.IsSecretValue(displayedName) then return end
    local accepted, reason = API.Invite(id, displayedName or row.name)
    if not accepted then ResultActionFailed(id, reason) end
end

local function LiveTeam(id, name)
    local entry = API.GetResult(id)
    if entry and entry.name == name and entry.members > 1 then return entry end
    ResultActionFailed(id, "changed")
end

local function FavoriteMetadata(row, entry)
    -- 多活动招募优先记录当前筛选命中的活动，不保存招募文案或结果 ID。
    local source
    for _, id in ipairs(entry.activityIDs) do
        local activity = Activity(id)
        if activity and activity.category == state.categoryID then
            source = source or activity.name
            if state.selected[id] then source = activity.name; break end
        end
    end
    return { class = row.class, level = row.level, source = source, date = date("%Y-%m-%d"), tags = {}, note = "" }
end

function Finder:RunTeamAction(action, id, displayedName)
    local isSecret = YUI.API.Security.IsSecretValue
    if not YUI.IsForever or not self.open or state.publishing or isSecret(id) or isSecret(action)
        or isSecret(displayedName) or type(displayedName) ~= "string"
    then return end
    if CheckRestrictions() then Render(); return end
    local row = rows[id]
    if Status() ~= "ready" or not row or row.name ~= displayedName or row.members <= 1 then return end
    if action == "report" then
        local accepted, reason = API.RunTeamAction(action, id, displayedName)
        if not accepted then ResultActionFailed(id, reason) end
    elseif action == "hide" or action == "favorite" then
        if YUI.API.Security.InCombatLockdown() or (hiddenLeaders and hiddenLeaders[displayedName]) then return end
        if action == "favorite" and favorites and favorites[displayedName] then return end
        local entry = LiveTeam(id, displayedName)
        if not entry then return end
        if action == "favorite" then
            favoriteDraft = { id = id, name = displayedName }
            self.View:EditFavorite(displayedName, FavoriteMetadata(row, entry), true)
            return
        end
        hiddenLeaders = hiddenLeaders or HiddenLeaderStore(true)
        if not hiddenLeaders then ResultActionFailed(id); return end
        hiddenLeaders[displayedName] = row.class or true
        state.hiddenLeaderRevision = state.hiddenLeaderRevision + 1
        Render()
    end
end

function Finder:CancelFavoriteDraft()
    favoriteDraft = nil
end

local function FavoriteNote(note)
    if not note then return "" end
    note = note:gsub("[%c|]", "")
    local count = 0
    for index in note:gmatch("()[^\128-\191]") do
        count = count + 1
        if count > 50 then return note:sub(1, index - 1) end
    end
    return note
end

local function ReadableTable(value)
    local security = YUI.API.Security
    return not security.IsSecretValue(value) and type(value) == "table"
        and (not security.CanAccessTable or security.CanAccessTable(value) ~= false)
end

local function CopyFavorite(record, metadata)
    if not ReadableTable(record) then return end
    local secret = YUI.API.Security.IsSecretValue
    local note, tags = record.note, record.tags
    if secret(note) or note ~= nil and type(note) ~= "string"
        or secret(tags) or tags ~= nil and not ReadableTable(tags) then return end
    if secret(metadata.class) or secret(metadata.level) or secret(metadata.source) or secret(metadata.date) then return end
    local selected = {}
    if tags then
        for id = 1, 18 do
            local value = tags[id]
            if secret(value) then return end
            if value == true then selected[id] = true end
        end
    end
    return { class = metadata.class, level = metadata.level, source = metadata.source, date = metadata.date,
        tags = selected, note = FavoriteNote(note) }
end

local function FavoritesChanged(global)
    local saved = global.groupFinderFavorites
    if saved and not next(saved) then global.groupFinderFavorites = nil end
    favorites = Finder.open and global.groupFinderFavorites or nil
    state.favoriteRevision = state.favoriteRevision + 1
    if Finder.open then Render() end
end

local function CanEditFavorite(name)
    if not YUI.IsForever or not Finder.enabled or not Finder.open or state.publishing
        or YUI.API.Security.IsSecretValue(name) or type(name) ~= "string" then return false end
    if CheckRestrictions() then Render(); return false end
    return not unreadableBatch
end

function Finder:SaveFavorite(name, record, isNew)
    if not CanEditFavorite(name) or YUI.API.Security.IsSecretValue(isNew) then return false end
    local global = FavoriteGlobal()
    if not global then return false end
    local metadata = favorites and favorites[name]
    if isNew then
        local draft = favoriteDraft
        if metadata or not draft or draft.name ~= name or Status() ~= "ready" or YUI.API.Security.InCombatLockdown()
            or hiddenLeaders and hiddenLeaders[name] then return false end
        local row = rows[draft.id]
        if not row or row.name ~= name or row.members <= 1 then return false end
        local entry = LiveTeam(draft.id, name)
        if not entry then favoriteDraft = nil; return false end
        metadata = FavoriteMetadata(row, entry)
    elseif not metadata then
        return false
    end
    local saved = CopyFavorite(record, metadata)
    if not saved then return false end
    favoriteDraft = nil
    local map = favorites or {}
    map[name] = saved
    global.groupFinderFavorites = map
    FavoritesChanged(global)
    return true
end

function Finder:RemoveFavorite(name)
    if not CanEditFavorite(name) or not favorites or not favorites[name] then return false end
    local global = FavoriteGlobal()
    if not global then return false end
    favorites[name] = nil
    FavoritesChanged(global)
    return true
end

local function CopyFavorites(map)
    local copy = {}
    if not ReadableTable(map) then return end
    for name, record in pairs(map) do
        if YUI.API.Security.IsSecretValue(name) then return end
        local saved = CopyFavorite(record, record)
        -- 检查原记录，避免草稿的截断和标签过滤掩盖已损坏的备份。
        if not saved or not Finder.IsValidFavorite(name, record) then return end
        copy[name] = saved
    end
    return copy
end

function Finder:SnapshotFavorites()
    local global = FavoriteGlobal()
    if not global then return nil, "profile_unavailable" end
    local saved = global.groupFinderFavorites
    if saved == nil then return {} end
    local copy = CopyFavorites(saved)
    if not copy then return nil, "invalid_personal_data" end
    return copy
end

function Finder:ReplaceFavorites(map)
    local global = FavoriteGlobal()
    if not global then return nil, "profile_unavailable" end
    local copy = CopyFavorites(map)
    if not copy then return nil, "invalid_personal_data" end
    if self.open then CheckRestrictions() end
    favoriteDraft = nil
    global.groupFinderFavorites = copy
    FavoritesChanged(global)
    return true
end

function Finder:GetHiddenLeaders()
    local entries = {}
    if hiddenLeaders then
        for name, class in pairs(hiddenLeaders) do
            if type(name) == "string" and (class == true or type(class) == "string") then
                entries[#entries + 1] = { name = name, class = type(class) == "string" and class or nil }
            end
        end
        table.sort(entries, function(left, right) return left.name < right.name end)
    end
    return entries
end

function Finder:RestoreHiddenLeader(name)
    if not self.open or state.publishing or not hiddenLeaders or YUI.API.Security.IsSecretValue(name)
        or type(name) ~= "string" or not hiddenLeaders[name]
    then return end
    hiddenLeaders[name] = nil
    state.hiddenLeaderRevision = state.hiddenLeaderRevision + 1
    Render()
end

function Finder:SnapshotHiddenLeaders()
    local saved = HiddenLeaderStore()
    if not saved then return {} end
    local copy = {}
    for name, class in pairs(saved) do copy[name] = class end
    return { leaders = copy }
end

function Finder:ReplaceHiddenLeaders(leaders)
    local db = YUI.DB
    local global = db and db:GetGlobal(PRODUCT_ID)
    if not global then return nil, "profile_unavailable" end
    local copy
    if leaders then
        copy = {}
        for name, class in pairs(leaders) do copy[name] = class end
    end
    global.groupFinderHiddenLeaders = copy
    hiddenLeaders = self.open and copy or nil
    state.hiddenLeaderRevision = state.hiddenLeaderRevision + 1
    return true
end

function Finder:RefreshTransferredSettings()
    self:SyncFloating()
    if not self.open then return end
    state.skin = self:GetSkin()
    state.displayOptions = self:GetDisplayOptions()
    Render()
end

function Finder:ClearFilters()
    state.query, state.style = "", nil
    local filters = state.resultFilters
    state.resultFilters = {
        team = state.scope == "player" and filters.team or {},
        player = state.scope == "team" and filters.player or {},
    }
    CancelActivitySearch()
    Model.SetActivity(state.selected)
    if state.activityDraft then Model.SetActivity(state.activityDraft) end
    appliedOffered, appliedLevels = nil, state.showAll == true
    UpdateDungeonSelection()
    Render()
end
