local ADDON_NAME, YUI = ...
YUI = _G.YUI or YUI
local bootstrap = _G.YUI_CORE_EMBED_STATE and _G.YUI_CORE_EMBED_STATE[ADDON_NAME]
if bootstrap and bootstrap.productEnabled == false then return end
-- Nova can provide this adapter even when another addon supplied the shared Core.
if YUI.API.GroupFinder then return end

local Security = YUI.API.Security
local unpack = unpack or table.unpack
local API = {}
YUI.API.GroupFinder = API
local dungeonAtlas = "questlog-questtypeicon-dungeon"
local foreverCategoryAtlas = {
    [2] = dungeonAtlas,
    [114] = "questlog-questtypeicon-raid",
    [116] = "questlog-questtypeicon-quest",
    [118] = "questlog-questtypeicon-pvp",
    [120] = "questlog-questtypeicon-group",
}

local function MarkLFGAction(key)
    -- Only touch our own table here. The optional recorder reads these flags on a warning.
    if type(rawget(_G, "YUI_ErrorCollector")) == "table" then rawset(API, key, true) end
end

local function Public(value, kind)
    if not Security.IsSecretValue(value) and type(value) == kind then return value end
end

local function Integer(value, minimum)
    value = Public(value, "number")
    if value and value >= (minimum or 1) and value < math.huge and value % 1 == 0 then return value end
end

local function Read(func, ...)
    if type(func) ~= "function" then return nil, false end
    local ok, value = pcall(func, ...)
    if ok then return value, true end
    return nil, false
end

local function Table(value)
    if Public(value, "table") and Security.CanAccessTable(value) ~= false then return value end
end

local function IDs(value)
    local source = Table(value)
    if not source then return nil end
    local ids = {}
    for index, id in ipairs(source) do
        local safeID = Integer(id)
        if not safeID then return nil end
        ids[index] = safeID
    end
    return ids
end

local function ReadIDs(value)
    local ok, ids = pcall(IDs, value)
    if ok then return ids end
end

local function LFG()
    return _G.C_LFGList or {}
end

local function ValidTarget(value)
    value = Public(value, "string")
    if value and value:match("%S") and not value:find("[%c|]") then return value end
end

function API.IsRestricted()
    local check = _G.C_ChatInfo and _G.C_ChatInfo.InChatMessagingLockdown
    if type(check) ~= "function" then return false end
    local value, ok = Read(check)
    return not ok or Public(value, "boolean") ~= false
end

function API.CanBrowse()
    local api = LFG()
    return type(api.GetAvailableCategories) == "function"
        and type(api.GetSearchResultInfo) == "function"
        and type(api.GetFilteredSearchResults) == "function"
        and type(api.Search) == "function"
end

-- Forever 1.60.1.71427: Blizzard_LFGVanilla_ParentFrame.lua:137 and Blizzard_LFGVanilla_Minimap.lua:27.
function API.GetPremadeGroupAccess()
    local check = _G.C_LFGInfo and _G.C_LFGInfo.CanPlayerUsePremadeGroup
    if type(check) ~= "function" then return end
    local ok, allowed, reason = pcall(check)
    if not ok then return end
    return Public(allowed, "boolean"), Public(reason, "string")
end

function API.IsPlayerModelReady()
    local check = _G.IsUnitModelReadyForUI
    if type(check) ~= "function" then return true end
    return Public(Read(check, "player"), "boolean") == true
end

local function NormalizeCategory(raw, id)
    raw = Table(raw)
    if not raw then return end
    local name = Public(raw.name, "string")
    if name then
        local atlas = YUI.IsForever and foreverCategoryAtlas[id] or id == 2 and dungeonAtlas or nil
        return { id = id, name = name, atlas = atlas }
    end
end

function API.GetCategories()
    local api = LFG()
    local raw = Read(api.GetAvailableCategories)
    local ids = ReadIDs(raw) or {}
    local categories = {}
    for _, id in ipairs(ids) do
        local value = Read(api.GetLfgCategoryInfo, id)
        local ok, category = pcall(NormalizeCategory, value, id)
        if ok and category then categories[#categories + 1] = category end
    end
    return categories
end

local function NormalizeActivity(raw, id)
    raw = Table(raw)
    if not raw then return end
    local name = Public(raw.fullName, "string") or Public(raw.shortName, "string")
    if not name then return end
    local roleSlots = Public(raw.useDungeonRoleExpectations, "boolean") == true
    local roleCountType = YUI.IsForever and Enum and Enum.LFGListDisplayType and Enum.LFGListDisplayType.RoleCount
    if roleCountType and Integer(raw.displayType, 0) == roleCountType then roleSlots = false end
    return {
        id = id, name = name, category = Integer(raw.categoryID), mapID = Integer(raw.mapID),
        low = Integer(raw.minLevelSuggestion), high = Integer(raw.maxLevelSuggestion),
        minLevel = Integer(raw.minLevel), members = Integer(raw.maxNumPlayers),
        dungeonRoleSlots = roleSlots,
    }
end

function API.GetActivity(id)
    local value = Read(LFG().GetActivityInfoTable, id)
    local ok, activity = pcall(NormalizeActivity, value, id)
    if ok then return activity end
end

function API.GetActivityIDs(category)
    if not Integer(category) then return {} end
    local value = Read(LFG().GetAvailableActivities, category, nil, 0)
    return ReadIDs(value) or {}
end

function API.GetPlayer()
    local ok, className, class = pcall(UnitClass, "player")
    local level = Read(UnitLevel, "player")
    return { level = Integer(level), class = ok and Public(class, "string"), className = ok and Public(className, "string") }
end

local function AreaName(value)
    local name = Public(value, "string")
    if name and name:find("%S") then return name end
end

function API.GetPlayerZone()
    if not YUI.IsForever then return end
    return AreaName(Read(_G.GetRealZoneText)) or AreaName(Read(_G.GetZoneText))
end

function API.GetAreaName(areaID)
    if YUI.IsForever and Integer(areaID) then
        return AreaName(Read(_G.C_Map and _G.C_Map.GetAreaInfo, areaID))
    end
end

function API.GetEffectiveLevel()
    local value = Read(UnitEffectiveLevel, "player")
    return Integer(value)
end

function API.GetPlayerLevelCap()
    local rules = _G.GameRulesUtil
    return Integer((Read(rules and rules.GetEffectiveMaxLevelForPlayer)))
        or Integer((Read(_G.GetMaxPlayerLevel))) or (YUI.IsForever and 60 or nil)
end

local function NormalizeColor(raw)
    raw = Table(raw)
    if not raw then return end
    local r, g, b = Public(raw.r, "number"), Public(raw.g, "number"), Public(raw.b, "number")
    if r and g and b and r >= 0 and r <= 1 and g >= 0 and g <= 1 and b >= 0 and b <= 1 then
        return { r, g, b, 1 }
    end
end

function API.GetLevelColor(level, effectiveLevel)
    level, effectiveLevel = Integer(level), Integer(effectiveLevel)
    if not level or not effectiveLevel then return end
    local raw = Read(_G.GetRelativeDifficultyColor, effectiveLevel, level)
    local ok, color = pcall(NormalizeColor, raw)
    if ok then return color end
end

-- Forever 1.60.1.71427, Blizzard_ChatFrameBase/Shared/ChatFrameUtil.lua:919.
function API.GetWhisperColor()
    local types = Table(_G.ChatTypeInfo)
    if types then return NormalizeColor(types.WHISPER) end
end

local function UnitLeader(unit)
    local value = Read(UnitIsGroupLeader, unit)
    return Public(value, "boolean")
end

function API.GetGroupFlags()
    local grouped = Read(IsInGroup)
    local leader = UnitLeader("player")
    local assistant = Read(UnitIsGroupAssistant, "player")
    local inGroup = Public(grouped, "boolean")
    local canLead = leader == true
    local canAssist = Public(assistant, "boolean") == true
    local count = Read(GetNumGroupMembers)
    return inGroup == true, inGroup == false or canLead, inGroup == false or canLead or canAssist, Integer(count) or 1, leader
end

function API.GetPublishFlags()
    local category = YUI.IsForever and _G.LE_PARTY_CATEGORY_HOME or nil
    local grouped = Public(Read(IsInGroup, category), "boolean")
    if grouped == false then return false, true end
    if grouped == nil then return false, false end
    local leader = Public(Read(UnitIsGroupLeader, "player", category), "boolean")
    return true, leader == true, leader == false and "leader" or nil
end

local function NormalizeRoles(raw)
    raw = Table(raw)
    if not raw then return end
    return {
        tank = Public(raw.tank, "boolean") == true,
        healer = Public(raw.healer, "boolean") == true,
        damage = Public(raw.dps, "boolean") == true,
    }
end

local function NormalizeMember(raw, roster)
    raw = Table(raw)
    if not raw then return end
    local isLeader = Public(raw.isLeader, "boolean")
    return {
        name = Public(raw.name, "string"), specName = Public(raw.specName, "string"),
        areaName = YUI.IsForever and (not roster or isLeader) and AreaName(raw.areaName) or nil,
        level = Integer(raw.level), class = Public(raw.classFilename, "string"),
        role = Public(raw.assignedRole, "string"),
        roles = NormalizeRoles(raw.lfgRoles),
        isLeader = isLeader,
    }
end

local function Member(func, roster, ...)
    local raw = Read(func, ...)
    local ok, normalized = pcall(NormalizeMember, raw, roster)
    if ok then return normalized end
end

local function NormalizeRoleCounts(raw)
    raw = Table(raw)
    if not raw then return end
    local tank, healer, damage = Integer(raw.TANK, 0), Integer(raw.HEALER, 0), Integer(raw.DAMAGER, 0)
    if tank and healer and damage then return { tank = tank, healer = healer, damage = damage } end
end

function API.GetRoleCounts(id)
    if not Integer(id) then return end
    local raw = Read(LFG().GetSearchResultMemberCounts, id)
    local ok, counts = pcall(NormalizeRoleCounts, raw)
    if ok then return counts end
end

local function NormalizeEntry(raw, isResult)
    raw = Table(raw)
    if not raw then return nil, "restricted" end
    local activityIDs = ReadIDs(raw.activityIDs)
    if not activityIDs then return nil, "restricted" end
    local entry = { activityIDs = activityIDs }
    if isResult then
        local removed = Public(raw.isDelisted, "boolean")
        local hasSelf = Public(raw.hasSelf, "boolean")
        entry.members = Integer(raw.numMembers)
        if removed == nil or hasSelf == nil or not entry.members then return nil, "restricted" end
        if removed or hasSelf then return nil, "gone" end
        entry.name = ValidTarget(raw.leaderName)
        entry.hasFriend = Integer(raw.numCharFriends) ~= nil or Integer(raw.numBNetFriends) ~= nil
        entry.hasGuildMate = Integer(raw.numGuildMates) ~= nil
    end
    if Public(raw.censored, "boolean") == false then
        local comment = Public(raw.comment, "string")
        if comment and comment:match("^|K%a%d+|k$") then
            -- The client renders this opaque token. It is not searchable text.
            entry.commentMarkup = comment
        else
            entry.comment = comment
        end
    end
    entry.style = Integer(raw.generalPlaystyle)
    entry.friendly = Public(raw.newPlayerFriendly, "boolean") == true
    return entry
end

local function Entry(func, isResult, id)
    local value, ok
    if isResult then
        value, ok = Read(func, id)
    else
        value, ok = Read(func)
    end
    if not ok or Security.IsSecretValue(value) then return nil, "restricted" end
    if value == nil then return nil, "gone" end
    local readable, data, reason = pcall(NormalizeEntry, value, isResult)
    if not readable then return nil, "restricted" end
    return data, reason
end

function API.GetResultIDs()
    if API.IsRestricted() then return nil, "restricted" end
    local func = LFG().GetFilteredSearchResults
    if type(func) ~= "function" then return nil, "unavailable" end
    local ok, _, raw = pcall(func)
    if not ok then return nil, "unavailable" end
    local ids = ReadIDs(raw)
    if not ids then return nil, "restricted" end
    return ids
end

function API.GetResult(id, withRoster)
    if not Integer(id) then return nil, "gone" end
    local api = LFG()
    local entry, reason = Entry(api.GetSearchResultInfo, true, id)
    if not entry or not withRoster then return entry, reason end
    entry.id = id
    local lead = Member(api.GetSearchResultLeaderInfo, false, id)
    if entry.members == 1 then
        local solo = Member(api.GetSearchResultPlayerInfo, false, id, 1) or lead
        if solo then
            entry.level, entry.class, entry.roles, entry.specName = solo.level, solo.class, solo.roles, solo.specName
            entry.areaName = solo.areaName or (lead and lead.areaName)
        end
    else
        if lead then entry.level, entry.class, entry.areaName = lead.level, lead.class, lead.areaName end
        entry.roster = {}
        if entry.members <= 10 then
            for index = 1, entry.members do
                entry.roster[index] = Member(api.GetSearchResultPlayerInfo, true, id, index) or false
                local member = entry.roster[index]
                if member and member.isLeader and not entry.areaName then entry.areaName = member.areaName end
            end
        end
    end
    return entry
end

-- The collapsed listing never needs character, comment or roster data.
local function ActiveActivityIDs(raw)
    local entry = Table(raw)
    if entry then return IDs(entry.activityIDs) end
end

function API.GetOwnActivityIDs()
    if API.IsRestricted() then return end
    local entry = Read(LFG().GetActiveEntryInfo)
    local ok, ids = pcall(ActiveActivityIDs, entry)
    if ok and ids and #ids > 0 then return ids end
end

function API.GetListingSize()
    if API.IsRestricted() then return end
    local value = Read(GetNumGroupMembers, _G.LE_PARTY_CATEGORY_HOME)
    local count = Integer(value, 0)
    if count then return math.max(1, count) end
end

local function SoloRoles()
    local raw = Read(_G.C_LFGListRoles and _G.C_LFGListRoles.GetRoles)
    local ok, roles = pcall(NormalizeRoles, raw)
    if ok then return roles end
end

-- Hover only. Avoid fetching names, levels and classes or retaining a roster.
function API.GetListingRoles(count)
    if API.IsRestricted() or not count or count > 40 then return end
    if count == 1 then return SoloRoles() end
    local raid = Public(Read(IsInRaid, _G.LE_PARTY_CATEGORY_HOME), "boolean")
    if raid == nil or (not raid and count > 5) then return end
    local tank, healer, damage = 0, 0, 0
    for index = 1, count do
        local unit = raid and ("raid" .. index) or index == 1 and "player" or ("party" .. (index - 1))
        local role = Public(Read(UnitGroupRolesAssigned, unit), "string")
        if role == "TANK" then tank = tank + 1
        elseif role == "HEALER" then healer = healer + 1
        elseif role == "DAMAGER" then damage = damage + 1
        else return end
    end
    return { tank = tank, healer = healer, damage = damage }
end

function API.GetOwn()
    if API.IsRestricted() then return nil, "restricted" end
    local entry = Entry(LFG().GetActiveEntryInfo, false)
    if not entry then return end
    local _, _, _, count, playerLeader = API.GetGroupFlags()
    local player = API.GetPlayer()
    local name = Read(UnitName, "player")
    entry.members, entry.name, entry.level, entry.class = count, Public(name, "string"), player.level, player.class
    entry.isLeader = playerLeader
    entry.roster = {}
    if count == 1 then
        entry.roles = SoloRoles()
    elseif count <= 10 then
        local raidFlag = Read(IsInRaid)
        local inRaid = Public(raidFlag, "boolean")
        for index = 1, count do
            local unit = inRaid and ("raid" .. index)
                or index == 1 and "player" or ("party" .. (index - 1))
            local ok, _, class = pcall(UnitClass, unit)
            local role = Read(UnitGroupRolesAssigned, unit)
            local memberLeader, memberName, memberLevel
            if inRaid ~= nil then
                memberName = Read(UnitName, unit)
                memberLevel = Read(UnitLevel, unit)
                if unit == "player" then
                    memberLeader = playerLeader
                else
                    memberLeader = UnitLeader(unit)
                end
            end
            entry.roster[index] = {
                name = Public(memberName, "string"), level = Integer(memberLevel),
                class = ok and Public(class, "string"), role = Public(role, "string"), isLeader = memberLeader,
            }
        end
    end
    return entry
end

local function CanInteract()
    return not Security.InCombatLockdown() and not API.IsRestricted()
end

-- Local patch of this pack: a replaced method makes Blizzard's window run as YUI, so Blizzard
-- opens its window first and this secure post-hook swaps it for YUI's when that one can open.
local queueToggleOpen, queueToggleHooked

function API.SetQueueToggleRoute(open)
    queueToggleOpen = YUI.IsForever and open or nil
    local button = _G.QueueStatusButton
    if queueToggleHooked or not queueToggleOpen or not button or (button.IsForbidden and button:IsForbidden())
        or type(button.ShowLFGFrame) ~= "function" then return end
    queueToggleHooked = true
    -- The eye passes true for its group finder toggle. The other queue actions stay in OnClick.
    hooksecurefunc(button, "ShowLFGFrame", function(_, toggle)
        if not queueToggleOpen or Public(toggle, "boolean") ~= true or not CanInteract() then return end
        if not queueToggleOpen() then return end
        local frame = _G.LFGParentFrame
        if frame and frame:IsShown() then pcall(_G.HideUIPanel, frame) end
    end)
end

function API.RouteQueueView(canOpen, open)
    local menu, utils = _G.Menu, _G.MenuUtil
    if not YUI.IsForever or not menu or type(menu.ModifyMenu) ~= "function"
        or not utils or type(utils.GetElementText) ~= "function" then return false end
    menu.ModifyMenu("MENU_QUEUE_STATUS_FRAME", function(owner, root)
        if not owner or owner ~= _G.QueueStatusButton or type(owner.ShowLFGFrame) ~= "function"
            or not canOpen() or not CanInteract() then return end
        local label = _G.LFG_LIST_VIEW_GROUP
        if type(label) ~= "string" or type(root.EnumerateElementDescriptions) ~= "function" then return end
        local match
        for _, entry in root:EnumerateElementDescriptions() do
            if Public(utils.GetElementText(entry), "string") == label then
                if match then return end
                match = entry
            end
        end
        if not match or type(match.SetResponder) ~= "function" then return end
        match:SetResponder(function()
            if not CanInteract() then return end
            if canOpen() and open() then return end
            owner:ShowLFGFrame()
        end)
    end)
    return true
end

local function MarkSearchSource(collector, source)
    if getmetatable(collector) ~= nil or rawget(collector, "lfgSearchHooked") ~= true then return end
    local previous = rawget(collector, "lfgSearchSource")
    collector.lfgSearchSource = source
    return true, previous
end

-- Local patch of this pack: a search can fail inside this call, and Blizzard's result list would
-- then refresh as YUI. Later results reach it untouched.
local function PauseNativeResults()
    local browse, paused = YUI.IsForever and _G.LFGBrowseFrame, {}
    if browse and not browse:IsForbidden() then
        for _, event in ipairs({ "LFG_LIST_SEARCH_FAILED", "LFG_LIST_SEARCH_RESULTS_RECEIVED" }) do
            if browse:IsEventRegistered(event) then
                browse:UnregisterEvent(event)
                paused[#paused + 1] = event
            end
        end
    end
    return function()
        for _, event in ipairs(paused) do browse:RegisterEvent(event) end
    end
end

local function Search(category, activities, source)
    if not CanInteract() or Security.IsSecretValue(activities) then return false end
    local id = Integer(category)
    local selected = activities ~= nil and ReadIDs(activities) or nil
    local search = LFG().Search
    if not id or (activities ~= nil and not selected) or type(search) ~= "function" then return false end
    local retailFilters = YUI.IsRetail and Enum and Enum.LFGListFilter
    local filter = id == 2 and retailFilters and Integer(retailFilters.Recommended) or 0
    -- Scope the diagnostic marker to this call, including synchronous callbacks.
    local collector = YUI.IsForever and rawget(_G, "YUI_ErrorCollector")
    local tracing, previousSource
    if type(collector) == "table" then
        local marked, active, previous = pcall(MarkSearchSource, collector, source or "signal-manual")
        if marked and active then tracing, previousSource = true, previous end
    end
    local resumeNativeResults = PauseNativeResults()
    local ok, result = pcall(search, id, filter, 0, nil, nil, nil, selected)
    resumeNativeResults()
    if tracing then pcall(rawset, collector, "lfgSearchSource", previousSource) end
    return ok and Public(result, "boolean") ~= false
end

function API.SearchFromClick(category, activities)
    return Search(category, activities)
end

function API.SearchFromActivityFilter(category, activities)
    return YUI.IsForever and Search(category, activities, "signal-automatic") or false
end

function API.SearchAfterPublish(category, activities)
    return YUI.IsForever and Search(category, activities, "signal-publish") or false
end

local function MatchesTarget(entry, expectedName)
    if not entry or not entry.name or Security.IsSecretValue(expectedName) then return false end
    return expectedName == nil or entry.name == ValidTarget(expectedName)
end

function API.Whisper(id, draft, expectedName)
    if not CanInteract() then return false end
    local entry = API.GetResult(id)
    if not MatchesTarget(entry, expectedName) then return false, "changed" end
    local target = entry.name
    local chat = _G.ChatFrameUtil
    if not chat then return false end
    if entry.members > 1 and type(chat.SendTellWithMessage) == "function"
        and Public(draft, "string") and draft:find("%S")
    then
        return pcall(chat.SendTellWithMessage, target, draft)
    end
    if type(chat.SendTell) == "function" then return pcall(chat.SendTell, target) end
    return false
end

function API.Invite(id, expectedName)
    if not YUI.IsForever or not CanInteract() then return false end
    local _, _, allowed = API.GetGroupFlags()
    if not allowed then return false end
    local entry = API.GetResult(id)
    if not MatchesTarget(entry, expectedName) or entry.members ~= 1 then return false, "changed" end
    local invite = _G.C_PartyInfo and _G.C_PartyInfo.InviteUnit
    if type(invite) ~= "function" then return false end
    return pcall(invite, entry.name)
end

local function TeamAction(action)
    if not YUI.IsForever or Security.IsSecretValue(action) then return nil end
    if action == "report" then return _G.LFGBrowseUtil_ReportListing end
    return nil
end

function API.CanUseTeamAction(action)
    return type(TeamAction(action)) == "function"
end

function API.RunTeamAction(action, id, expectedName)
    local run = TeamAction(action)
    if type(run) ~= "function" or not CanInteract() or not ValidTarget(expectedName) then return false end
    local entry = API.GetResult(id)
    if not MatchesTarget(entry, expectedName) or entry.members <= 1 then return false, "changed" end
    return pcall(run, id, entry.name)
end

local function CanOpenNativeListing()
    if not CanInteract() then return false end
    local lfgInfo = _G.C_LFGInfo or {}
    if YUI.IsForever and lfgInfo.CanPlayerUsePremadeGroup then
        return API.GetPremadeGroupAccess() == true
    end
    local check = lfgInfo.CanPlayerUseGroupFinder
    if type(check) == "function" then
        local allowed = Read(check)
        if Public(allowed, "boolean") ~= true then return false end
    end
    return true
end

-- Local patch of this pack: once YUI fills in Blizzard's listing form, the form's active-entry
-- handler runs as YUI and takes Blizzard's search and result list with it. YUI refreshes the form
-- itself instead, without that search, for the rest of the session.
local listingIsolated, listingPosted
local function IsolateNativeListing()
    local editor = YUI.IsForever and _G.LFGListingFrame
    if listingIsolated or not editor or editor:IsForbidden() then return end
    listingIsolated = true
    editor:UnregisterEvent("LFG_LIST_ACTIVE_ENTRY_UPDATE")
    if editor.PostButton then
        editor.PostButton:HookScript("OnClick", function() listingPosted = true end)
    end
    YUI.Event:On("LFG_LIST_ACTIVE_ENTRY_UPDATE", function()
        local posted = listingPosted
        listingPosted = nil
        if Public(Read(LFG().HasActiveEntryInfo), "boolean") ~= true then
            pcall(function() editor:SetDirty(editor:IsAnyActivitySelected()) end)
            return
        end
        pcall(editor.LoadActiveEntry, editor)
        if not posted then return end
        if _G.PlaySound and _G.SOUNDKIT then pcall(_G.PlaySound, _G.SOUNDKIT.PVP_ENTER_QUEUE) end
        -- Blizzard's switch to its result list used to hide the form, which closes YUI's composer.
        if API.IsNativePublisherVisible() then editor:Hide() end
    end, API)
end

function API.OpenNativeListing()
    if not CanOpenNativeListing() then return false end
    local ok, frame, content
    if YUI.IsForever and type(_G.LFGVanilla_ShowFrame) == "function" then
        MarkLFGAction("lfgListingObserved")
        IsolateNativeListing()
        if type(_G.LFGParentFrameTab1_OnClick) == "function" then pcall(_G.LFGParentFrameTab1_OnClick) end
        ok = pcall(_G.LFGVanilla_ShowFrame, 1)
        frame, content = _G.LFGParentFrame, _G.LFGListingFrame
    elseif YUI.IsRetail and type(_G.PVEFrame_ShowFrame) == "function" and _G.LFGListPVEStub then
        ok = pcall(_G.PVEFrame_ShowFrame, "GroupFinderFrame", _G.LFGListPVEStub)
        frame, content = _G.PVEFrame, _G.LFGListFrame
    end
    if not ok or not frame or not content then return false end
    local shown = Public(Read(frame.IsShown, frame), "boolean")
    local visible = Public(Read(content.IsVisible, content), "boolean")
    local alpha = Public(Read(frame.GetAlpha, frame), "number")
    return shown == true and visible == true and alpha ~= nil and alpha > 0
end

local publisher
local restoringPublisher
local ownRemove
local restoringOwnRemove
local ownRemovePanelChanged
local publisherHooks = setmetatable({}, { __mode = "k" })
local publisherPanelHooks

local function PublisherPanelChanged(frame)
    local callback = publisher and publisher.onChange or frame == _G.LFGParentFrame and ownRemovePanelChanged
    if callback and not Security.InCombatLockdown() then callback() end
end

local function EnsurePublisherPanelHooks()
    if publisherPanelHooks or type(hooksecurefunc) ~= "function" or type(_G.ShowUIPanel) ~= "function"
        or type(_G.HideUIPanel) ~= "function" then return end
    hooksecurefunc(_G, "ShowUIPanel", PublisherPanelChanged)
    hooksecurefunc(_G, "HideUIPanel", PublisherPanelChanged)
    publisherPanelHooks = true
end

local function PublisherHidden(frame)
    if publisher and (publisher.frame == frame or publisher.content == frame) then
        publisher.onChange()
    end
end

local function CapturePublisherFrame(frame)
    local layout = {
        frame = frame, scale = frame:GetScale(), strata = frame:GetFrameStrata(),
        level = frame:GetFrameLevel(), points = {},
    }
    for i = 1, frame:GetNumPoints() do layout.points[i] = { frame:GetPoint(i) } end
    return layout
end

local function RestorePublisherFrame(layout)
    local frame = layout.frame
    frame:SetScale(layout.scale)
    frame:SetFrameStrata(layout.strata)
    frame:SetFrameLevel(layout.level)
    frame:ClearAllPoints()
    for _, point in ipairs(layout.points) do frame:SetPoint(unpack(point, 1, 5)) end
end

-- 悬停时客户端会重设字体外观。统一隐藏原生按钮的绘制，保留其命中、提示和点击脚本。
local function PaintListingFace(layout)
    local button, slot = layout.frame, layout.faceSlot
    local enabled = Public(Read(button.IsEnabled, button), "boolean") == true
    local hover = enabled and Public(Read(button.IsMouseOver, button), "boolean") == true
    local down = enabled and Public(Read(button.GetButtonState, button), "string") == "PUSHED"
    local label = Public(Read(button.GetText, button), "string")
    slot:SetListingFace(label, enabled, hover, down)
end

local function ListingVisualChanged(button)
    local session = publisher or ownRemove
    local widgets = session and session.widgets
    if not widgets then return end
    local layout = widgets.post
    if not layout or layout.frame ~= button then layout = widgets.unlist end
    if layout and layout.frame == button and layout.faceSlot then PaintListingFace(layout) end
end

local function SetPublisherButtonSkin(layout, dark, slot)
    if not layout.buttonAlpha then return end
    local target = dark and slot and slot.SetListingFace and slot or nil
    if target == layout.faceSlot then return end
    local button = layout.frame
    if target and not publisherHooks[button] then
        for _, script in ipairs({ "OnEnable", "OnDisable", "OnEnter", "OnLeave", "OnMouseDown", "OnMouseUp", "OnEvent" }) do
            button:HookScript(script, ListingVisualChanged)
        end
        publisherHooks[button] = true
    end
    if layout.faceSlot then layout.faceSlot:SetListingFace(nil) end
    layout.faceSlot = target
    button:SetAlpha(target and 0 or layout.buttonAlpha)
    if target then PaintListingFace(layout) end
end

-- UIPanelInputScrollFrameTemplate 的九块底图独立于滚动、光标和受限文本。
local commentTextures = { "TopLeftTex", "TopTex", "TopRightTex", "LeftTex", "MiddleTex", "RightTex",
    "BottomLeftTex", "BottomTex", "BottomRightTex" }

local function CaptureCommentText(region)
    if not region or not region.GetFont or not region.GetTextColor then return end
    local font, size, flags = region:GetFont()
    local r, g, b, a = region:GetTextColor()
    if not Security.IsSecretValue(flags) and flags == nil then flags = "" end
    if not Security.IsSecretValue(a) and a == nil then a = 1 end
    if not Public(font, "string") or not Public(size, "number") or not Public(flags, "string")
        or not Public(r, "number") or not Public(g, "number") or not Public(b, "number")
        or not Public(a, "number") then return end
    return { region = region, font = font, size = size, flags = flags, r = r, g = g, b = b, a = a }
end

local function RestoreCommentText(style)
    if not style then return end
    style.region:SetFont(style.font, style.size, style.flags)
    style.region:SetTextColor(style.r, style.g, style.b, style.a)
end

local function CommentFocusChanged(edit)
    local layout = publisher and publisher.widgets and publisher.widgets.comment
    if layout and layout.editBox == edit and layout.commentSlot then
        layout.commentSlot:SetCommentFocus(Public(Read(edit.HasFocus, edit), "boolean") == true)
    end
end

local function SetCommentSkin(layout, slot)
    if layout.commentSlot == slot then return end
    local edit = layout.editBox
    if layout.commentSlot then
        layout.commentSlot:SetCommentInput(nil)
        for region, alpha in pairs(layout.commentArt) do region:SetAlpha(alpha) end
        RestoreCommentText(layout.commentText)
        RestoreCommentText(layout.commentHint)
        if layout.hintWidth then edit.Instructions:SetWidth(layout.hintWidth) end
        layout.commentSlot = nil
    end
    if not slot then return end
    if not layout.commentArt then
        layout.commentArt = {}
        for _, key in ipairs(commentTextures) do
            local region = layout.frame[key]
            local alpha = region and Public(Read(region.GetAlpha, region), "number")
            if alpha then layout.commentArt[region] = alpha end
        end
        layout.commentText = CaptureCommentText(edit)
        layout.commentHint = CaptureCommentText(edit.Instructions)
        if layout.commentHint then layout.hintWidth = Public(Read(edit.Instructions.GetWidth, edit.Instructions), "number") end
    end
    if not publisherHooks[edit] then
        edit:HookScript("OnEditFocusGained", CommentFocusChanged)
        edit:HookScript("OnEditFocusLost", CommentFocusChanged)
        publisherHooks[edit] = true
    end
    layout.commentSlot = slot
    for region in pairs(layout.commentArt) do region:SetAlpha(0) end
    if layout.hintWidth then edit.Instructions:SetWidth(edit:GetWidth()) end
    slot:SetCommentInput(layout.commentText and edit, layout.commentHint and edit.Instructions,
        Public(Read(edit.HasFocus, edit), "boolean") == true)
end

local function RestorePublisherWidget(layout)
    if layout.editBox then SetCommentSkin(layout, nil) else SetPublisherButtonSkin(layout, false) end
    if layout.frame:GetParent() ~= layout.parent then layout.frame:SetParent(layout.parent) end
    local edit = layout.editBox
    if edit then
        edit:SetWidth(layout.editWidth)
        edit:SetFrameStrata(layout.editStrata)
        edit:SetFrameLevel(layout.editLevel)
        if layout.editClicks == false then edit:SetMouseClickEnabled(false) end
        if layout.commentClicks == false then layout.frame:SetMouseClickEnabled(false) end
    end
    layout.frame:SetSize(layout.width, layout.height)
    RestorePublisherFrame(layout)
    if edit then layout.frame:UpdateScrollChildRect() end
end

local function RestoreCompactPublisher(session)
    if session.widgets then
        for _, layout in pairs(session.widgets) do RestorePublisherWidget(layout) end
    end
    if session.parkedAlpha ~= nil then
        session.frame:SetAlpha(session.parkedAlpha)
        session.parkedAlpha = nil
    end
    if session.unmanaged then session.frame:SetClampedToScreen(session.clamped) end
    session.frame:SetFrameStrata(session.strata)
    session.hostX, session.widgets = nil, nil
end

local function ParkCompactPublisher(frame)
    if Public(Read(frame.GetAlpha, frame), "number") ~= 0 then frame:SetAlpha(0) end
    if frame:IsClampedToScreen() then frame:SetClampedToScreen(false) end
    local point, relative, relativePoint, x, y = frame:GetPoint(1)
    if point == "BOTTOMRIGHT" and relative == _G.UIParent and relativePoint == "TOPLEFT" and x == -96 and y == 96 then
        return
    end
    frame:ClearAllPoints()
    frame:SetPoint("BOTTOMRIGHT", _G.UIParent, "TOPLEFT", -96, 96)
end

local function RestorePublisher(session)
    RestoreCompactPublisher(session)
    RestorePublisherFrame(session)
    if session.unmanaged then session.frame:SetClampedToScreen(session.clamped) end
end

local function PlacePublisher(session, host)
    local frame = session.frame
    local x, y = host:GetCenter()
    local parentScale, hostScale = frame:GetParent():GetEffectiveScale(), host:GetEffectiveScale()
    local width, height = frame:GetSize()
    if not x or not y or width <= 0 or height <= 0 then return false end
    -- Include the native tabs and portrait, which overhang the outer frame.
    local availableWidth = host:GetWidth() * hostScale
    local availableHeight = host:GetHeight() * hostScale
    local scale = math.min(session.scale, availableWidth / ((width + 72) * parentScale),
        availableHeight / ((height + 24) * parentScale))
    if scale <= 0 then return false end
    local point, relative, relativePoint, offsetX, offsetY = frame:GetPoint(1)
    if session.hostX == x and session.hostY == y and session.hostScale == hostScale and math.abs(frame:GetScale() - scale) < .0001
        and point == "CENTER" and relative == _G.UIParent and relativePoint == "BOTTOMLEFT"
        and offsetX == session.offsetX and offsetY == session.offsetY
    then return true end
    frame:SetScale(scale)
    frame:SetFrameStrata(host:GetFrameStrata())
    frame:SetFrameLevel(host:GetFrameLevel() + 5)
    frame:ClearAllPoints()
    local effectiveScale = frame:GetEffectiveScale()
    frame:SetPoint("CENTER", _G.UIParent, "BOTTOMLEFT", x * hostScale / effectiveScale, y * hostScale / effectiveScale)
    local _, _, _, placedX, placedY = frame:GetPoint(1)
    session.hostX, session.hostY, session.hostScale = x, y, hostScale
    session.offsetX, session.offsetY = placedX, placedY
    return true
end

local nativeRoleKeys = { tank = "Tank", healer = "Healer", damage = "DPS" }

function API.GetSinglePublisherRole()
    local getRoles = _G.UnitGetAvailableRoles
    if not YUI.IsForever or type(getRoles) ~= "function" then return end
    local ok, tank, healer, damage = pcall(getRoles, "player")
    if not ok then return end
    tank, healer, damage = Public(tank, "boolean"), Public(healer, "boolean"), Public(damage, "boolean")
    if tank == nil or healer == nil or damage == nil then return end
    if (tank and 1 or 0) + (healer and 1 or 0) + (damage and 1 or 0) == 1 then
        return tank and "tank" or healer and "healer" or "damage"
    end
end

local function SyncPublisherDraft(session, draft, initial)
    local editor = session.content
    local view = editor.ActivityView
    if initial and Integer(editor:GetCategorySelection()) ~= draft.category then
        editor:SetCategorySelection(draft.category)
    end
    local activities = Table(editor.activities)
    if not activities then return false end
    local current = {}
    for id, value in pairs(activities) do
        if not Integer(id) then return false end
        local selected = Public(value, "boolean")
        if selected == nil then return false end
        current[id] = selected
    end
    for id in pairs(draft.selected) do if current[id] == nil then return false end end
    draft.hasStyle = view.PlayStyleDropdown ~= nil
    local style
    if draft.hasStyle then
        local value = view.generalPlaystyle
        if Security.IsSecretValue(value) then return false end
        style = Integer(value)
    end
    local checks
    if draft.canChooseRoles then
        checks = {}
        for role, key in pairs(nativeRoleKeys) do
            local checked = Public(editor.SoloRoleButtons[key].CheckButton:GetChecked(), "boolean")
            if checked == nil then return false end
            checks[role] = checked
        end
    end
    if initial then
        local offered, available = {}, {}
        local keepNativeSelection = next(draft.selected) == nil
        for _, activity in ipairs(draft.activities) do
            local selected = current[activity.id]
            if selected ~= nil then
                offered[#offered + 1], available[activity.id] = activity, true
                if keepNativeSelection and selected then draft.selected[activity.id] = true end
            end
        end
        if #offered == 0 then return false end
        for id in pairs(draft.selected) do if not available[id] then return false end end
        draft.activities = offered
    end
    for id, selected in pairs(current) do
        local wanted = draft.selected[id] == true
        if selected ~= wanted then editor:SetActivity(id, wanted, false, true) end
    end
    if draft.hasStyle then
        if initial and not draft.style then draft.style = style end
        if draft.style and draft.style ~= style then
            -- Restored listings can have a saved style with an empty native form field.
            -- Seed the posted value for validation without marking an edit dirty.
            _G.LFGListingActivityView_OnPlayStyleSelectedInternal(view, draft.style)
            if not initial and not draft.editing then editor:SetDirty(true) end
        end
    end
    if checks then
        local changed = false
        for role, key in pairs(nativeRoleKeys) do
            if initial and draft.roles[role] == nil then
                draft.roles[role] = checks[role]
            elseif checks[role] ~= (draft.roles[role] == true) then
                editor.SoloRoleButtons[key].CheckButton:SetChecked(draft.roles[role] == true)
                changed = true
            end
        end
        if changed and not initial then editor:SetDirty(true) end
    end
    return true
end

local function PlacePublisherWidgets(session, slots, strataOverride)
    for key, layout in pairs(session.widgets) do
        local slot = slots[key]
        if not slot or not slot:IsVisible() then return false end
        local frame = layout.frame
        if frame:GetParent() ~= slot then frame:SetParent(slot) end
        if frame:GetParent() ~= slot then return false end
        local wide, high = slot:GetWidth(), slot:GetHeight()
        local commentSlot = layout.editBox and slots.dark and slot.SetCommentInput and slot or nil
        if commentSlot then
            wide, high = math.max(1, wide - 2 * slot.insetX), math.max(1, high - 2 * slot.insetY)
        end
        local point, relative, relativePoint = frame:GetPoint(1)
        if point ~= "CENTER" or relative ~= slot or relativePoint ~= "CENTER"
            or math.abs(frame:GetScale() - 1) > .0001
            or frame:GetWidth() ~= wide or frame:GetHeight() ~= high
        then
            frame:SetScale(1)
            frame:SetSize(wide, high)
            if layout.editBox then
                layout.editBox:SetWidth(math.max(1, wide - layout.width + layout.editWidth))
                if commentSlot and layout.commentSlot and layout.hintWidth then
                    layout.editBox.Instructions:SetWidth(layout.editBox:GetWidth())
                end
            end
            frame:ClearAllPoints()
            frame:SetPoint("CENTER", slot, "CENTER")
            if layout.editBox then frame:UpdateScrollChildRect() end
        end
        local strata, level = strataOverride or slot:GetFrameStrata(), slot:GetFrameLevel() + 4
        if frame:GetFrameStrata() ~= strata then frame:SetFrameStrata(strata) end
        if frame:GetFrameLevel() ~= level then frame:SetFrameLevel(level) end
        local edit = layout.editBox
        if edit then
            if edit:GetFrameStrata() ~= strata then edit:SetFrameStrata(strata) end
            if edit:GetFrameLevel() ~= level + 1 then edit:SetFrameLevel(level + 1) end
            if layout.commentClicks == false and not frame:IsMouseClickEnabled() then frame:SetMouseClickEnabled(true) end
            if layout.editClicks == false and not edit:IsMouseClickEnabled() then edit:SetMouseClickEnabled(true) end
        end
        -- 已换肤的按钮自身透明，继续校验承载它的可见区域。首次挂载和备注仍校验原控件。
        local visibleRegion = layout.faceSlot and slot or frame
        local alpha = Public(visibleRegion:GetEffectiveAlpha(), "number")
        if not frame:IsVisible() or not alpha or alpha <= 0 then return false end
        if edit then SetCommentSkin(layout, commentSlot) else SetPublisherButtonSkin(layout, slots.dark == true, slot) end
    end
    return true
end

local function CapturePublisherWidget(frame, isComment)
    local layout = CapturePublisherFrame(frame)
    layout.parent = frame:GetParent()
    layout.width, layout.height = frame:GetSize()
    if isComment then
        local edit = frame.EditBox
        layout.editBox, layout.editWidth = edit, edit:GetWidth()
        layout.editStrata, layout.editLevel = edit:GetFrameStrata(), edit:GetFrameLevel()
        layout.commentClicks = Public(Read(frame.IsMouseClickEnabled, frame), "boolean")
        layout.editClicks = Public(Read(edit.IsMouseClickEnabled, edit), "boolean")
    else
        layout.buttonAlpha = Public(Read(frame.GetAlpha, frame), "number")
    end
    return layout
end

local function ReleaseOwnRemove()
    local session = ownRemove
    if not session then return end
    ownRemove = nil
    local function Restore()
        local layout = session.widgets.unlist
        RestorePublisherWidget(layout)
        local button = layout.frame
        if button:IsShown() ~= session.shown then
            if session.shown then button:Show() else button:Hide() end
        end
        if type(layout.parent.UpdateBackButtonEnableState) == "function" then
            layout.parent:UpdateBackButtonEnableState()
        end
    end
    if Security.InCombatLockdown() then
        restoringOwnRemove = session
        YUI.Event:Once("PLAYER_REGEN_ENABLED", function()
            pcall(Restore)
            restoringOwnRemove = nil
        end, session)
    else
        pcall(Restore)
    end
end

function API.LayoutOwnListingRemove(slot, dark, onChange)
    ownRemovePanelChanged = slot and onChange or nil
    if ownRemovePanelChanged then EnsurePublisherPanelHooks() end
    local panel = YUI.IsForever and _G.LFGParentFrame
    if not slot or not slot:IsVisible() or publisher or restoringPublisher or Security.InCombatLockdown()
        or (panel and panel:IsShown())
    then
        ReleaseOwnRemove()
        return false
    end
    if restoringOwnRemove then return false end
    local _, canPublish = API.GetPublishFlags()
    if not canPublish or not CanOpenNativeListing()
        or Public(Read(LFG().HasActiveEntryInfo), "boolean") ~= true
    then
        ReleaseOwnRemove()
        return false
    end
    if not ownRemove then
        local editor = YUI.IsForever and _G.LFGListingFrame
        local button = editor and editor.BackButton
        if not button or button:IsForbidden() or button:IsProtected() or button:GetParent() ~= editor then return false end
        local ok, layout = pcall(CapturePublisherWidget, button)
        if not ok then return false end
        if type(_G.LFGListingBackButton_UpdateText) == "function"
            and not pcall(_G.LFGListingBackButton_UpdateText, button) then return false end
        ownRemove = { widgets = { unlist = layout }, shown = button:IsShown(), slots = {} }
    end
    local session = ownRemove
    local button = session.widgets.unlist.frame
    if Public(Read(button.IsEnabled, button), "boolean") ~= true then
        ReleaseOwnRemove()
        return false
    end
    session.slots.unlist, session.slots.dark = slot, dark
    local ok, placed = pcall(function()
        if not button:IsShown() then button:Show() end
        return PlacePublisherWidgets(session, session.slots)
    end)
    if ok and placed then return true end
    ReleaseOwnRemove()
    return false
end

local function OpenCompactPublisher(session, draft, slots)
    local editor = session.content
    local view = editor.ActivityView
    local comment = view and view.Comment
    if not comment or not comment.EditBox or not editor.PostButton or not slots.comment or not slots.post
        or type(editor.SetCategorySelection) ~= "function" or type(editor.SetActivity) ~= "function"
        or type(_G.LFGListingActivityView_OnPlayStyleSelectedInternal) ~= "function"
    then return false end
    if comment.EditBox:IsForbidden() or comment.EditBox:IsProtected() then return false end
    local frames = { comment = comment, post = editor.PostButton, unlist = slots.unlist and editor.BackButton }
    if slots.unlist and not frames.unlist then return false end
    for _, frame in pairs(frames) do
        if frame:IsForbidden() or frame:IsProtected() then return false end
    end
    if not SyncPublisherDraft(session, draft, true) or not comment:IsVisible() then return false end
    draft.noteLocked = Public(Read(LFG().IsPlayerAuthenticatedForLFG, draft.category), "boolean") == false
    local widgets = {}
    for key, frame in pairs(frames) do widgets[key] = CapturePublisherWidget(frame, key == "comment") end
    session.widgets = widgets
    return PlacePublisherWidgets(session, slots, "FULLSCREEN_DIALOG")
end

local function PrepareCompactPublisher(session, draft, slots)
    local frame = session.frame
    if type(_G.LFGParentFrameTab1_OnClick) ~= "function" or not slots then return false end
    if frame:IsShown() then
        _G.HideUIPanel(frame)
        if frame:IsShown() then return false end
    end
    local alpha = Public(Read(frame.GetAlpha, frame), "number")
    if alpha == nil then return false end
    session.unmanaged, session.clamped, session.parkedAlpha = true, frame:IsClampedToScreen(), alpha
    ParkCompactPublisher(frame)
    -- Run native OnShow initialization off-screen without registering a UIPanel.
    MarkLFGAction("lfgCompactObserved")
    IsolateNativeListing()
    _G.LFGParentFrameTab1_OnClick()
    frame:Show()
    return frame:IsShown() and session.content:IsVisible() and OpenCompactPublisher(session, draft, slots)
end

function API.OpenNativePublisher(host, onChange, draft, slots)
    if publisher or restoringPublisher or restoringOwnRemove or not host or not CanOpenNativeListing() then return false end
    ReleaseOwnRemove()
    local frame = YUI.IsForever and _G.LFGParentFrame or YUI.IsRetail and _G.PVEFrame
    local content = YUI.IsForever and _G.LFGListingFrame or YUI.IsRetail and _G.LFGListFrame
    if not frame or not content or frame:IsForbidden() or frame:IsProtected() or type(_G.HideUIPanel) ~= "function" then return false end
    local compact = YUI.IsForever and draft ~= nil
    if not compact then
        local opened = API.OpenNativeListing() and frame:IsShown()
        if not opened or not content:IsVisible() then return false, opened end
    end
    local session = CapturePublisherFrame(frame)
    session.content, session.onChange = content, onChange
    local ok, placed
    if compact then ok, placed = pcall(PrepareCompactPublisher, session, draft, slots)
    else ok, placed = pcall(PlacePublisher, session, host) end
    if not ok or not placed then
        if session.unmanaged and frame:IsShown() then pcall(frame.Hide, frame) end
        pcall(RestorePublisher, session)
        return false, not compact
    end
    publisher = session
    EnsurePublisherPanelHooks()
    for _, widget in ipairs({ frame, content }) do
        if not publisherHooks[widget] then
            widget:HookScript("OnHide", PublisherHidden)
            publisherHooks[widget] = true
        end
    end
    -- The retail opener can restore an old search panel. Go back to the native
    -- category chooser so its own start-group button drives form creation.
    if YUI.IsRetail and content.activePanel == content.SearchPanel and content.CategorySelection
        and type(_G.LFGListFrame_SetActivePanel) == "function"
    then
        pcall(_G.LFGListFrame_SetActivePanel, content, content.CategorySelection)
    end
    return true, not compact, compact
end

function API.SyncNativePublisher(draft)
    if not publisher or not publisher.widgets or not CanInteract() then return false end
    local ok, synced = pcall(SyncPublisherDraft, publisher, draft)
    return ok and synced
end

function API.FocusNativePublisherComment()
    local layout = publisher and publisher.widgets and publisher.widgets.comment
    if not layout or not CanInteract() then return end
    local edit = layout.editBox
    if edit:IsVisible() and Public(Read(edit.IsEnabled, edit), "boolean") == true then
        pcall(edit.SetFocus, edit)
    end
end

function API.IsNativePublisherVisible()
    return publisher ~= nil and publisher.frame:IsShown() and publisher.content:IsVisible()
        and (not publisher.widgets or publisher.widgets.comment.frame:IsVisible())
end

function API.LayoutNativePublisher(host, slots)
    if not publisher or Security.InCombatLockdown() then return end
    if publisher.widgets and not slots then pcall(RestoreCompactPublisher, publisher) end
    local ok, placed
    if publisher.widgets then
        ok, placed = pcall(function()
            ParkCompactPublisher(publisher.frame)
            return PlacePublisherWidgets(publisher, slots, "FULLSCREEN_DIALOG")
        end)
    else ok, placed = pcall(PlacePublisher, publisher, host) end
    return ok and placed
end

function API.CloseNativePublisher()
    local session = publisher
    if not session then return end
    publisher = nil
    local frame = session.frame
    if Security.InCombatLockdown() then
        -- The panel manager rejects addon Show/HideUIPanel in combat. This top-level
        -- frame can hide without layout writes until the manager can release it.
        if frame:IsShown() and not frame:IsForbidden() and not frame:IsProtected() then pcall(frame.Hide, frame) end
        restoringPublisher = session
        YUI.Event:Once("PLAYER_REGEN_ENABLED", function()
            if not session.unmanaged then pcall(_G.HideUIPanel, frame, nil, true) end
            pcall(RestorePublisher, session)
            restoringPublisher = nil
        end, session)
    else
        if frame:IsShown() then pcall(session.unmanaged and frame.Hide or _G.HideUIPanel, frame) end
        pcall(RestorePublisher, session)
    end
end

function API.ObserveSearch(listener, isActive)
    if type(hooksecurefunc) ~= "function" or type(LFG().Search) ~= "function" then return false end
    return pcall(hooksecurefunc, LFG(), "Search", function(category, _, _, _, _, _, rawActivities)
        if not isActive() then return end
        local id = Integer(category)
        if not id then listener(); return end
        local secret = Security.IsSecretValue(rawActivities)
        local activities = not secret and ReadIDs(rawActivities)
        listener(id, activities, secret or (rawActivities ~= nil and activities == nil))
    end)
end
