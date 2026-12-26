local YUI = _G.YUI
local P = YUI and YUI.YQuestTracker
if not P then return end
local Data = {}
P.Data = Data
local EMPTY = {}

local security = YUI.API and YUI.API.Security
local isSecret = security and security.IsSecretValue or _G.issecretvalue
local canAccessTable = security and security.CanAccessTable or _G.canaccesstable

local function Public(value)
    if not isSecret or not isSecret(value) then return value end
end

local function Read(fn, ...)
    if type(fn) ~= "function" then return end
    local ok, a, b, c = pcall(fn, ...)
    if not ok then return end
    if isSecret and (isSecret(a) or isSecret(b) or isSecret(c)) then
        return Public(a), Public(b), Public(c), false
    end
    return a, b, c, true
end

local function IsTable(value)
    return type(Public(value)) == "table" and (not canAccessTable or canAccessTable(value) ~= false)
end

local function Text(value)
    if type(value) == "string" and value ~= "" then return value end
end

local function Number(value)
    if type(value) == "number" and value >= 0 and value < math.huge then return value end
end

local function Integer(value)
    if Number(value) and value == math.floor(value) then return value end
end

local function ID(value)
    if Integer(value) and value > 0 then return value end
end

local function Boolean(value)
    if type(value) == "boolean" then return value end
end

local function ReadQuestXP(questID)
    return Integer(Read(_G.GetQuestLogRewardXP, questID))
end

local function ReadLevelXP()
    local isAtCap = GameRulesUtil and GameRulesUtil.IsPlayerAtEffectiveMaxLevel
    if isAtCap and Read(isAtCap) ~= false then return end
    return ID(Read(_G.UnitXPMax, "player"))
end

local function SumQuestXP(rows, area, cache)
    local completed, pending = 0, 0
    local isLocal = P.Model.IsProgressLocal
    for _, quest in ipairs(rows) do
        if not area or isLocal(area, quest) then
            local xp = cache and cache[quest.id]
            if xp == nil then
                xp = ReadQuestXP(quest.id)
                if cache then cache[quest.id] = xp or false end
            end
            if not xp then return end
            if quest.ready then completed = completed + xp else pending = pending + xp end
        end
    end
    return completed, pending
end

function Data:ReadProgressXP(snapshot, areaOnly)
    local levelXP = ReadLevelXP()
    if not levelXP then return end
    local completed, pending = SumQuestXP(snapshot.entries, areaOnly and snapshot)
    if completed then return completed, pending, levelXP end
end

local function SumGroupXP(group, cache)
    local completed, pending = SumQuestXP(group.rows or EMPTY, nil, cache)
    if not completed then return end
    for _, child in ipairs(group.subgroups or EMPTY) do
        local childCompleted, childPending = SumGroupXP(child, cache)
        if not childCompleted then return end
        completed, pending = completed + childCompleted, pending + childPending
    end
    return completed, pending
end

function Data:ReadGroupXP(group, cache)
    if cache.levelXP == nil then cache.levelXP = ReadLevelXP() or false end
    if not cache.levelXP then return end
    local completed, pending = SumGroupXP(group, cache)
    if completed then return completed, pending, cache.levelXP end
end

function Data:ReadQuestText(questID)
    local log = _G.C_QuestLog
    if not log or not ID(Public(questID)) then return end
    local index = ID(Read(log.GetLogIndexForQuestID, questID))
    if not index or Read(log.GetQuestIDForLogIndex, index) ~= questID then return end
    local description, summary = Read(_G.GetQuestLogQuestText, index)
    return Text(description), Text(summary)
end

function Data:ReadQuestRewardXP(questID, awardedXP)
    local xp = Integer(Public(awardedXP)) or ReadQuestXP(questID)
    if not xp or xp == 0 then return end
    local levelXP = ReadLevelXP()
    return xp, levelXP and xp / levelXP * 100 or nil
end

local function AddItemRewards(rewards, questID, countFunction, itemFunction, choice)
    if type(itemFunction) ~= "function" then return end
    local count = Integer(Read(countFunction, questID)) or 0
    for index = 1, count do
        local ok, name, texture, quantity, quality, _, itemID = pcall(itemFunction, index, questID)
        name = ok and Text(Public(name))
        if name then
            quantity = Integer(Public(quantity))
            texture = Public(texture)
            rewards[#rewards + 1] = {
                text = name, icon = ID(texture) or Text(texture),
                quantity = quantity and quantity > 1 and quantity or nil,
                quality = Integer(Public(quality)), choice = choice,
                questID = questID, rewardIndex = index, itemID = ID(Public(itemID)),
            }
        end
    end
end

function Data:ReadQuestRewards(questID)
    local log = C_QuestLog
    if not log or not ID(Public(questID)) or Read(log.IsOnQuest, questID) ~= true then return end

    local rewards = {}
    local xp, percent = self:ReadQuestRewardXP(questID)
    if xp then
        rewards[1] = {
            xp = xp, percent = percent, icon = "Interface\\Icons\\XP_Icon",
        }
    end
    local money = Integer(Read(GetQuestLogRewardMoney, questID))
    if money and money > 0 then
        local coinText = Text(Read(C_CurrencyInfo and C_CurrencyInfo.GetCoinTextureString, money, 12))
            or Text(Read(GetCoinTextureString, money, 12)) or Text(Read(GetMoneyString, money))
        if coinText then
            rewards[#rewards + 1] = { text = coinText, icon = "Interface\\Icons\\INV_Misc_Coin_02", money = true }
        end
    end
    AddItemRewards(rewards, questID, GetNumQuestLogRewards, GetQuestLogRewardInfo)
    local currencies = Read(log.GetQuestRewardCurrencies, questID)
    if IsTable(currencies) then
        for index = 1, #currencies do
            local currency = currencies[index]
            if IsTable(currency) then
                local name = Text(Public(currency.name))
                local amount = Integer(Public(currency.totalRewardAmount))
                if name and amount and amount > 0 then
                    local texture = Public(currency.texture)
                    rewards[#rewards + 1] = { text = ("%s ×%d"):format(name, amount), icon = ID(texture) or Text(texture) }
                end
            end
        end
    end
    AddItemRewards(rewards, questID, GetNumQuestLogChoices, GetQuestLogChoiceInfo, true)
    return rewards
end

function Data:FormatRewardXPPercent(percent)
    return percent and (" |cff80caff(%.1f%%)|r"):format(percent) or ""
end

function Data:AddRewardTooltip(tooltip, questID)
    local rewards = self:ReadQuestRewards(questID)
    if not rewards or #rewards == 0 then return false end
    tooltip:AddLine(" ")
    tooltip:AddLine(P:T("reward.title"), 0.36, 1, 0.46)
    local itemAPI = YUI.API and YUI.API.Item
    local choices
    for _, reward in ipairs(rewards) do
        if reward.choice and not choices then
            tooltip:AddLine(P:T("reward.choice"), 183/255, 188/255, 196/255)
            choices = true
        end
        local value, r, g, b = reward.text
        if reward.xp then
            value = ("|cffcd90ff%d|r"):format(reward.xp) .. self:FormatRewardXPPercent(reward.percent)
        elseif reward.quantity then
            value = ("%s |cffffffff×%d|r"):format(value, reward.quantity)
        end
        if reward.quality and itemAPI then r, g, b = Read(itemAPI.GetQualityColor, reward.quality) end
        tooltip:AddLine(YUI.GUI2.Tooltip:IconText(value, reward.icon, 18), r or 1, g or 1, b or 1, true)
    end
    return true
end

local function HasPoint(x, y)
    return Number(x) and Number(y) and x <= 1 and y <= 1 and (x ~= 0 or y ~= 0)
end

local function GetMap(context, mapID)
    mapID = ID(mapID)
    if not mapID then return end
    local cached = context.maps[mapID]
    if cached ~= nil then return cached or nil end

    local info = Read(context.map.GetMapInfo, mapID)
    if IsTable(info) and Public(info.mapID) == mapID then
        local name = Text(Public(info.name))
        local mapType = Integer(Public(info.mapType))
        if name and mapType then
            cached = { id = mapID, name = name, kind = mapType, parent = ID(Public(info.parentMapID)) }
        end
    end
    context.maps[mapID] = cached or false
    return cached
end

-- UIMapType from 1.60.1.71139. Keep the leaf map for map opening and
-- compare its nearest zone for grouping. A standalone dungeon can be its own region.
local ZONE, DUNGEON = 3, 4

local function GetRegion(context, map)
    local instance
    local parent = map
    for _ = 1, 16 do
        if not parent or parent.kind < ZONE then break end
        if parent.kind == ZONE then return parent, instance end
        if parent.kind == DUNGEON then instance = parent end
        parent = GetMap(context, parent.parent)
    end
    return instance, instance
end

local npcZoneProvider, npcZoneMaps

local function ReadZoneTable(source)
    if IsTable(source) then return source end
    if type(Public(source)) ~= "string" then return EMPTY end
    -- The provider publishes these numeric lookup tables as Lua literals.
    local chunk
    if _G.loadstring then
        chunk = Read(_G.loadstring, source, "YQuestTracker.ZoneTable")
        if not chunk or not Read(_G.setfenv, chunk, {}) then return EMPTY end
    else
        chunk = Read(_G.load, source, "YQuestTracker.ZoneTable", "t", {})
    end
    local result = Read(chunk)
    return IsTable(result) and result or EMPTY
end

local function GetNPCZoneMaps(provider)
    if npcZoneProvider == provider then return npcZoneMaps end
    local support = provider.Support
    local zones = IsTable(support) and Read(Public(support.Get), "ZoneDB")
    local source = IsTable(zones) and zones.private
    if not IsTable(source) then return end
    npcZoneProvider = provider
    npcZoneMaps = {
        areaToMap = ReadZoneTable(source.areaIdToUiMapId),
        mapOverrides = ReadZoneTable(source.areaIdToUiMapIdOverride),
        parents = ReadZoneTable(source.subZoneToParentZone),
        parentOverrides = ReadZoneTable(source.subZoneToParentZoneOverride),
    }
    return npcZoneMaps
end

local function GetNPCMapRegion(context, mapID)
    local region, dungeon = GetRegion(context, GetMap(context, mapID))
    return dungeon or region
end

local function ResolveNPCArea(context, areaID)
    local zones = context.zones
    for _ = 1, 16 do
        if not areaID then return end
        local mapID = Public(zones.mapOverrides[areaID]) or Public(zones.areaToMap[areaID])
        if mapID == 0 then return end
        local region = GetNPCMapRegion(context, mapID)
        if region then return region end
        areaID = ID(Public(zones.parentOverrides[areaID]) or Public(zones.parents[areaID]))
    end
end

local function ReadNPCOutsideRegion(context, npc, id)
    if not context then return end
    local primary = ResolveNPCArea(context, ID(Read(Public(npc.zoneID), id)))
    if primary == context.current then return end
    local spawns, _, _, readable = Read(Public(npc.spawns), id)
    if readable == false or (spawns ~= nil and not IsTable(spawns)) then return end
    local first, multiple, hasPrimary
    for areaID, points in pairs(spawns or EMPTY) do
        if not IsTable(points) then return end
        if #points > 0 then
            local region = ResolveNPCArea(context, ID(Public(areaID)))
            if not region or region == context.current then return end
            if region == primary then hasPrimary = true end
            if not first then first = region elseif region ~= first then multiple = true end
        end
    end
    if multiple then return hasPrimary and primary.name or nil end
    local region = first or primary
    return region and region.name
end

local function ReadEndpointNPCs(questID, endpoint, npc, context)
    local locations = Read(endpoint, questID)
    local ids = IsTable(locations) and locations[1]
    if not IsTable(ids) or #ids == 0 then return end
    local entries, seen = {}, {}
    for index = 1, #ids do
        local id = ID(Public(ids[index]))
        local name = id and Text(Read(Public(npc.name), id))
        if name then
            local region = ReadNPCOutsideRegion(context, npc, id)
            local key = name .. "\0" .. (region or "")
            if not seen[key] then
                seen[key] = true
                entries[#entries + 1] = { name = name, region = region }
            end
        end
    end
    if #entries > 0 then return entries end
end

function Data:ReadQuestNPCs(questID)
    local provider = _G.LibQuestieDB
    if not ID(Public(questID)) or not IsTable(provider) or Read(Public(provider.RequireContract), 1) ~= true then return end
    local quest, npc = provider.Quest, provider.Npc
    if not IsTable(quest) or not IsTable(npc) or type(Public(npc.name)) ~= "function" then return end
    local context
    local map = _G.C_Map
    if map and (type(Public(npc.spawns)) == "function" or type(Public(npc.zoneID)) == "function") then
        local candidate = { map = map, maps = {} }
        candidate.current = GetNPCMapRegion(candidate, Read(map.GetBestMapForUnit, "player"))
        if candidate.current then
            candidate.zones = GetNPCZoneMaps(provider)
            if candidate.zones then context = candidate end
        end
    end
    return ReadEndpointNPCs(questID, Public(quest.startedBy), npc, context),
        ReadEndpointNPCs(questID, Public(quest.finishedBy), npc, context)
end

local function RecordObjectiveLocation(context, point, location, poi)
    local previous = point.objectiveLocation
    if previous == false or previous == location
        or Public(poi.inProgress) ~= true or Public(poi.isMapIndicatorQuest) ~= false then return end
    local count = Number(Public(poi.numObjectives))
    if not count or count == 0 then return end
    if not previous then
        point.objectiveLocation = location
        return
    end
    local first, firstInstance = GetRegion(context, previous)
    local second, secondInstance = GetRegion(context, location)
    if not first or first ~= second or firstInstance ~= secondInstance then
        point.objectiveLocation = false
    end
end

local function GetMapPOIs(context, map)
    if not map then return end
    local cached = context.pois[map.id]
    if cached then return cached end
    cached = {}
    context.pois[map.id] = cached

    local pois = Read(context.log.GetQuestsOnMap, map.id)
    if not IsTable(pois) then return cached end
    for i = 1, #pois do
        local poi = pois[i]
        if IsTable(poi) and Public(poi.isQuestStart) == false and Public(poi.isMapIndicatorQuest) ~= true then
            local x, y = Public(poi.x), Public(poi.y)
            local id = HasPoint(x, y) and ID(Public(poi.questID))
            local location = id and GetMap(context, Public(poi.mapID))
            if location then
                local point = cached[id]
                if not point then
                    -- POI coordinates belong to the queried map. The location map can be a child.
                    point = { location = location, mapID = map.id, x = x, y = y }
                    cached[id] = point
                elseif point.location.kind <= ZONE and location.kind > point.location.kind then
                    point.location, point.x, point.y = location, x, y
                end
                RecordObjectiveLocation(context, point, location, poi)
            end
        end
    end
    return cached
end

local function GetQuestPOI(context, map, id)
    local pois = GetMapPOIs(context, map)
    return pois and pois[id]
end

local function GetWaypointObjectiveRegion(context, id, waypointRegion)
    -- Look for an objective on the destination map, independently of the travel waypoint.
    local destination = GetMap(context, Read(_G.GetQuestUiMapID, id, true))
    local region, instance = GetRegion(context, destination)
    if not region or instance or region == waypointRegion then return end
    local poi = GetQuestPOI(context, region, id)
    if (not poi or poi.objectiveLocation == nil) and destination ~= region then
        poi = GetQuestPOI(context, destination, id)
    end
    if poi and poi.objectiveLocation then
        local objectiveRegion, objectiveInstance = GetRegion(context, poi.objectiveLocation)
        if objectiveRegion == region and not objectiveInstance then return region end
    end
end

local function CarriedCount(id)
    local api = YUI.API and YUI.API.Item
    return Integer(Read(api and api.GetCount, id, false, false, false, false))
end

local function RememberCount(context, id)
    local counts = context.bagCounts
    if not counts then counts = {}; context.bagCounts = counts end
    if counts[id] == nil then counts[id] = CarriedCount(id) or false end
    return counts[id]
end

local function QuestLocation(context, id, ready, failed)
    if id == 1948 and not ready and not failed then
        -- Items of Power: the bramble is made at the Circle of Outer Binding.
        if RememberCount(context, 7272) == 0 then
            local arathi = GetMap(context, 1417)
            if arathi then return arathi, { mapID = arathi.id, x = 0.520, y = 0.508 } end
        end
    end
    if not ready then
        local mapID, x, y = Read(context.log.GetNextWaypoint, id)
        local waypoint = HasPoint(x, y) and GetMap(context, mapID)
        if waypoint then return waypoint, { mapID = waypoint.id, x = x, y = y }, true end
    end

    -- The native quest details use ignoreWaypoints to show the destination.
    -- A map alone is useful for opening the log, but does not establish a point.
    local destination = GetMap(context, Read(_G.GetQuestUiMapID, id, true))
    if destination and not ready then
        local x, y = Read(context.log.GetNextWaypointForMap, id, destination.id)
        if HasPoint(x, y) then return destination, { mapID = destination.id, x = x, y = y } end
    end
    local poi = GetQuestPOI(context, destination, id)
    if poi then return poi.location, poi end
    local destinationRegion = GetRegion(context, destination)
    if ready and destinationRegion then
        if destination ~= destinationRegion then
            poi = GetQuestPOI(context, destinationRegion, id)
            if poi and GetRegion(context, poi.location) == destinationRegion then return poi.location, poi end
        end
        if context.region == destinationRegion and context.playerMap ~= destination and context.playerMap ~= destinationRegion then
            poi = GetQuestPOI(context, context.playerMap, id)
            if poi and GetRegion(context, poi.location) == destinationRegion then return poi.location, poi end
        end
        return destination
    end

    poi = GetQuestPOI(context, context.playerMap, id)
    if not poi and context.region ~= context.playerMap then
        poi = GetQuestPOI(context, context.region, id)
    end
    if poi then return poi.location, poi end
    if destinationRegion then return destination end

    if not ready then
        local taskMap = GetMap(context, Read(context.task.GetQuestZoneID, id))
        poi = GetQuestPOI(context, taskMap, id)
        if poi then return poi.location, poi end
        if GetRegion(context, taskMap) then return taskMap end
        return destination or taskMap
    end
    return destination
end

local function Percent(value)
    value = Number(value)
    if value and value <= 100 then return value end
end

-- On a bag-only update compare the displayed values in place. Objective text
-- can change before turn-in, including for objectives with no public item ID.
local function ReadObjectives(log, id, previous)
    local objectives = previous or {}
    local list
    if previous then
        -- Bag comparisons share one protected call. A full read still tolerates
        -- an unavailable objective list without dropping the rest of the log.
        list = log.GetQuestObjectives(id)
    else
        list = Read(log.GetQuestObjectives, id)
    end
    local progress
    if IsTable(list) then
        if previous and #list ~= #previous then return end
        for i = 1, #list do
            local objective = list[i]
            if IsTable(objective) then
                local text = Text(Public(objective.text))
                local finished = Boolean(Public(objective.finished))
                if text and finished ~= nil then
                    local kind, percent = Text(Public(objective.type))
                    local fulfilled = Number(Public(objective.numFulfilled))
                    local required = Number(Public(objective.numRequired))
                    if kind == "progressbar" then
                        if finished then
                            percent = 100
                        else
                            if progress == nil then progress = Percent(Read(_G.GetQuestProgressBarPercent, id)) or false end
                            percent = progress or nil
                        end
                    end
                    if previous then
                        local line = previous[i]
                        if line.text ~= text or line.finished ~= finished or line.percent ~= percent
                            or line.kind ~= kind or line.fulfilled ~= fulfilled or line.required ~= required then return end
                    else
                        objectives[#objectives + 1] = { text = text, finished = finished, percent = percent,
                            kind = kind, fulfilled = fulfilled, required = required }
                    end
                elseif previous then return end
            elseif previous then return end
        end
    elseif previous and ((isSecret and isSecret(list)) or list ~= nil or #previous > 0) then
        return
    end
    return objectives
end

local function ReadQuestTimers(log, now)
    if not now then return EMPTY end
    local list = Read(log.GetQuestTimers)
    if not IsTable(list) or #list == 0 then return EMPTY end
    local timers = {}
    for index = 1, #list do
        local entry = list[index]
        if IsTable(entry) then
            local id, remaining = ID(Public(entry.questID)), Number(Public(entry.questTimer))
            if id and remaining then timers[id] = now + remaining end
        end
    end
    return timers
end

local function TrackItem(context, id)
    context.questItemIDs = context.questItemIDs or {}
    context.questItemIDs[id or 0] = true
end

local function ReadItem(context, questID, index, ready)
    if questID == 3528 and not ready then
        -- The looted Essence fills the Egg of Hakkar, which can still occupy the native item slot.
        local essenceID = 10663
        local api = YUI.API and YUI.API.Item
        if ID(RememberCount(context, essenceID)) then
            local icon = Read(api.GetIcon, essenceID)
            icon = ID(icon) or Text(icon)
            if icon then return { id = essenceID, icon = icon, fromBags = true }, essenceID end
            TrackItem(context, essenceID)
            context.pendingBagItem = true
        end
    end

    local read = _G.GetQuestLogSpecialItemInfo
    if type(read) ~= "function" then return end
    local ok, link, icon, charges, showWhenComplete = pcall(read, index)
    if not ok or (isSecret and isSecret(link)) then
        -- An unresolved special item still needs the next successful load.
        TrackItem(context)
        return
    end
    showWhenComplete = Public(showWhenComplete) == true
    if ready and not showWhenComplete then return end
    link = Text(link)
    local id = link and ID(tonumber(link:match("^item:(%d+)") or link:match("|Hitem:(%d+)")))

    icon = Public(icon)
    icon = ID(icon) or Text(icon)
    if not icon and id then
        local item = YUI.API and YUI.API.Item
        local texture = Read(item and item.GetIcon, id)
        icon = ID(texture) or Text(texture)
    end
    if icon then
        return { id = id, link = link, icon = icon, charges = Integer(Public(charges)), index = index,
            showWhenComplete = showWhenComplete }, id
    end
    if link and not id then TrackItem(context) end
    return nil, id
end

-- QuestTag includes separate dungeon, heroic and raid values on this build.
local dungeonTags = { [62] = true, [81] = true, [85] = true, [88] = true, [89] = true }

-- Forever: instance ID -> outdoor UI map. Portals inside another instance are excluded.
local dungeonEntrances = {
    [33] = 1421, [34] = 1453, [36] = 1436, [43] = 1413, [47] = 1413, [48] = 1440,
    [70] = 1418, [90] = 1426, [109] = 1435, [129] = 1413, [189] = 1420, [209] = 1446,
    [229] = 1428, [230] = 1427, [289] = 1422, [329] = 1423, [349] = 1443, [389] = 1454,
    [429] = 1444, [2784] = 1440, [2875] = 1430, [2959] = 1416, [2970] = 1434,
    [2974] = 1447, [2994] = 1445, [2998] = 1437, [2999] = 1420, [3001] = 1449,
    [3039] = 2548, [3065] = 1455, [3109] = 1431,
}
local raidEntrances = { [249] = 1445, [2981] = 2482, [3052] = 2482 }
local otherEntrance = { [229] = 1427, [230] = 1428, [3052] = 1452 }
local dungeonIDs = P.DungeonIDsByName or EMPTY

-- A raid step can point to a different instance for turn-in (Quel'Serrar in Dire Maul).
local raidQuests = {
    [7509] = 249, [7635] = 249,
    [93314] = 2981, [99600] = 2981, [99602] = 2981,
    [97267] = 3052, [97273] = 3052,
}

-- Objectives filed under a class, profession or a different zone. Keep the native destination.
local questDungeon = {
    [377] = 34, [378] = 34, [386] = 34, [387] = 34, [388] = 34, [391] = 34,
    [1701] = 47, [1838] = 47, [96264] = 47, -- Phlogiston, Elemental Aid
    [1951] = 189, [1956] = 70, [4143] = 109,
    [5305] = 329, [5306] = 229, [5307] = 329, [5526] = 429,
    [7629] = 289, [7631] = 429, [7647] = 289, [7668] = 289, [8258] = 289,
    [8232] = 109, [8236] = 109, [8253] = 109, [8257] = 109, [8413] = 109,
    [8418] = 109, [8422] = 109, [8425] = 109, [9053] = 109,
    [8994] = 229, [78261] = 33, [78676] = 189, [80411] = 209,
    [96076] = 429, [96609] = 2959,
}

-- Each route is { instance ID, required item ID, ... }. No objective order assumptions.
local multiDungeon = {
    [1654] = { { 36, 6994 }, { 33, 6895 } },
    [1740] = { { 48, 6914 }, { 33, 6915 } },
    [8961] = { { 230, 21987 }, { 229, 21988 } },
    [96075] = { { 229, 272017, 272018 }, { 230, 272019 } },
    [96087] = { { 289, 272023 }, { 329, 272024, 272025 } },
    [96088] = { { 109, 272026 }, { 2974, 272027 }, { 3001, 272028 } },
}

local function DungeonItemFinished(itemID, objectives)
    local name
    for _, objective in ipairs(objectives) do
        if objective.finished and objective.kind == "item" then
            -- The large fragment contains the other item's full English name.
            if itemID == 6914 or itemID == 6915 then
                if objective.required == (itemID == 6914 and 3 or 1) then return true end
            else
                local item = YUI.API and YUI.API.Item
                name = name or Text(Read(item and item.GetNameByID, itemID))
                if not name then return false end
                if objective.text:find(name, 1, true) then return true end
            end
        end
    end
    return false
end

local function RouteFinished(route, objectives)
    for index = 2, #route do
        if not DungeonItemFinished(route[index], objectives) then return false end
    end
    return true
end

local function AtEntrance(context, id)
    if context.inInstance then return false end
    local main, other = dungeonEntrances[id] or raidEntrances[id], otherEntrance[id]
    if context.region then return context.region.id == main or context.region.id == other end
    -- A continent map alone has no zone ID. Compare client names, not the display locale.
    if not context.regionName then return false end
    local area = GetMap(context, main)
    if area and area.name == context.regionName then return true end
    area = other and GetMap(context, other)
    return area ~= nil and area.name == context.regionName
end

local function SelectDungeon(context, routes, ready, objectives, nativeID)
    local preferred, finishedHere
    for _, route in ipairs(routes) do
        local id = route[1]
        local here = context.instanceID == id or AtEntrance(context, id)
        if ready or not RouteFinished(route, objectives) then
            if here then return id end
            if not preferred or id == nativeID then preferred = id end
        elseif here then
            finishedHere = true
        end
    end
    -- A non-dungeon objective can still be open after every dungeon item has been collected.
    return preferred or routes[1][1], finishedHere
end

local function DungeonName(context, id)
    if context.lastDungeonID == id then return context.lastDungeonName end
    local name = id == 109 and Text(Read(_G.GetRealZoneText, id))
    local key = P.DungeonKeys and P.DungeonKeys[id]
    name = name or (key and P:T(key))
    context.lastDungeonID, context.lastDungeonName = id, name
    return name
end

local function ReadRow(context, info, id, index, header)
    local log = context.log
    local title = Text(Public(info.title)) or Text(Read(log.GetTitleForQuestID, id))
    local ready, _, _, readyRead = Read(log.ReadyForTurnIn, id)
    local failed = Boolean(Read(log.IsFailed, id))
    local watch, _, _, watchRead = Read(log.GetQuestWatchType, id)
    if not title or not readyRead or failed == nil or not watchRead then return end
    if (ready ~= nil and type(ready) ~= "boolean") or (watch ~= nil and Integer(watch) == nil) then return end
    ready = ready == true and not failed

    local tag = Read(log.GetQuestTagInfo, id)
    local tagID = IsTable(tag) and Integer(Public(tag.tagID))
    local objectives = ReadObjectives(log, id)
    local elite = Boolean(Read(log.IsEliteQuest, id))
    if elite == nil then elite = tagID == 1 or (IsTable(tag) and Public(tag.isElite) == true) end

    local map, waypoint, nativeWaypoint = QuestLocation(context, id, ready, failed)
    if failed then waypoint = nil end
    local area, instance = GetRegion(context, map)
    local instanceName = instance and instance.name
    local nativeID = instanceName and dungeonIDs[instanceName]
    local instanceID, finishedHere = raidQuests[id]
    if multiDungeon[id] then
        -- A single navigation destination cannot describe every active dungeon objective.
        instanceID, finishedHere = SelectDungeon(context, multiDungeon[id], ready, objectives, nativeID)
    elseif not instanceID then
        local logID = questDungeon[id] or dungeonIDs[header]
        -- A waypoint or turn-in can cross between a raid and a five-player dungeon.
        if not instance or (raidEntrances[nativeID] and dungeonEntrances[logID])
            or (dungeonEntrances[nativeID] and raidEntrances[logID]) then
            instanceID = logID
        else
            instanceID = nativeID
        end
    end
    if instanceID and instanceID ~= nativeID then instance, instanceName = nil, nil end
    local dungeon = instanceID ~= nil or dungeonTags[tagID] == true
    if instanceID then instanceName = DungeonName(context, instanceID) or instanceName end
    if nativeWaypoint and not failed and not dungeon and area and not instance then
        area = GetWaypointObjectiveRegion(context, id, area) or area
    end
    local fromLog = not area and header and header == context.regionName
    local objectiveAreaId, objectiveAreaName
    local previous = ready and not dungeon and context.previousQuests and context.previousQuests[id]
    if previous and not previous.failed then
        if previous.ready then
            objectiveAreaId, objectiveAreaName = previous.objectiveAreaId, previous.objectiveAreaName
        else
            objectiveAreaId, objectiveAreaName = previous.areaId, previous.areaName
        end
    end
    local r, g, b
    local difficulty = Read(C_PlayerInfo and C_PlayerInfo.GetContentDifficultyQuestForPlayer, id)
    if Number(difficulty) then
        local color = Read(_G.GetDifficultyColor, difficulty)
        if IsTable(color) then
            r, g, b = Public(color.r), Public(color.g), Public(color.b)
            if not (Number(r) and Number(g) and Number(b) and r <= 1 and g <= 1 and b <= 1) then r, g, b = nil, nil, nil end
        end
    end
    local expiresAt = not failed and context.questTimers[id] or nil
    if context.now and not (expiresAt or ready or failed) then
        local total, elapsed = Read(log.GetTimeAllowed, id)
        if Number(total) and total > 0 and Number(elapsed) then
            expiresAt = context.now + total - elapsed
        end
    end

    local item, itemID
    if not failed then item, itemID = ReadItem(context, id, index, ready) end
    if item or itemID then TrackItem(context, itemID) end
    if itemID and not item then context.pendingBagItem = true end
    -- The Ancient Egg is collected in Jintha'Alor even when the map supplies only a travel waypoint.
    if id == 4787 and not (ready or failed or dungeon) and #objectives == 1 and not objectives[1].finished then
        local hinterlands = GetMap(context, 1425)
        if hinterlands and hinterlands.kind == ZONE and hinterlands.name == header then area = hinterlands end
    end
    return {
        id = id, title = title, level = Integer(Public(info.difficultyLevel)) or Integer(Public(info.level)),
        r = r, g = g, b = b,
        elite = elite == true,
        dungeon = dungeon, instance = dungeon and (instanceName or header) or nil,
        instanceID = instanceID, atEntrance = instanceID and AtEntrance(context, instanceID),
        finishedHere = finishedHere,
        instanceMapID = dungeon and instance and instance.id or nil,
        areaId = area and area.id or (fromLog and context.region and context.region.id) or nil,
        areaName = area and area.name or header, logAreaName = header,
        objectiveAreaId = objectiveAreaId, objectiveAreaName = objectiveAreaName,
        ready = ready, failed = failed, watched = watch ~= nil, navigable = waypoint ~= nil, waypoint = waypoint,
        objectives = objectives,
        item = item, logIndex = index, campaign = ID(Public(info.campaignID)) ~= nil,
        expiresAt = expiresAt, mapID = map and map.id or (fromLog and context.region and context.region.id) or nil,
        canAbandon = Boolean(Read(log.CanAbandonQuest, id)),
    }
end

local function ReadPopupIdentity(index)
    local id, kind = Read(_G.GetAutoQuestPopUp, index)
    return ID(id), Text(kind)
end

function Data:IsQuestPopupCurrent(id, kind)
    if not ID(Public(id)) or not Text(Public(kind)) then return false end
    if kind ~= "OFFER" and kind ~= "COMPLETE" then return false end
    local count = Integer(Read(_G.GetNumAutoQuestPopUps))
    if not count then return false end
    local found = false
    for index = 1, count do
        local liveID, liveKind = ReadPopupIdentity(index)
        if not liveID then return false end
        if liveID == id then
            -- The native removal API addresses a popup by quest ID alone.
            if found or liveKind ~= kind then return false end
            found = true
        end
    end
    return found and Read(_G.GetNumAutoQuestPopUps) == count
end

local function ReadPopups(log, byID)
    local popups = {}
    if not _G.GetNumAutoQuestPopUps and not _G.GetAutoQuestPopUp then return popups end
    local count = Integer(Read(_G.GetNumAutoQuestPopUps))
    if count == nil then return end
    for i = 1, count do
        local id, kind = ReadPopupIdentity(i)
        if id and (kind == "OFFER" or kind == "COMPLETE") then
            local title = byID[id] and byID[id].title or Text(Read(log.GetTitleForQuestID, id))
            popups[#popups + 1] = { questID = id, type = kind, title = title }
        end
    end
    if Read(_G.GetNumAutoQuestPopUps) == count then return popups end
end

local function ReadScenarioObjective(api, index, now)
    local info = Read(api.GetCriteriaInfo, index)
    if not IsTable(info) then return end
    local text = Text(Public(info.description))
    local finished, failed = Boolean(Public(info.completed)), Boolean(Public(info.failed))
    local weighted, formatted = Boolean(Public(info.isWeightedProgress)), Boolean(Public(info.isFormatted))
    if not text or finished == nil or failed == nil or weighted == nil or formatted == nil then return end
    local quantity = Public(info.quantity)
    local objective = { text = text, finished = finished, failed = failed }
    if weighted then
        objective.percent = finished and 100 or Percent(quantity)
    elseif not formatted then
        objective.quantity, objective.total = Integer(quantity), Integer(Public(info.totalQuantity))
    end
    local duration, elapsed = Number(Public(info.duration)), Number(Public(info.elapsed))
    if now and not (finished or failed) and duration and duration > 0 and elapsed then
        objective.expiresAt = now + (duration - elapsed)
    end
    return objective
end

function Data:ReadScenario(provingScore)
    local scenario, api = _G.C_Scenario, _G.C_ScenarioInfo
    if not scenario or not api then return end
    local info = Read(api.GetScenarioInfo)
    if not IsTable(info) then return end
    local current, total = ID(Public(info.currentStage)), ID(Public(info.numStages))
    local id, title = Integer(Public(info.scenarioID)), Text(Public(info.name))
    local complete = Boolean(Public(info.isComplete))
    if not current or not total or not id or not title or complete == nil then return end
    local result = { title = title, current = current, total = total, complete = complete or current > total,
        type = Integer(Public(info.type)), objectives = {} }
    local now = Number(Read(_G.GetTime))
    local step = not result.complete and Read(api.GetScenarioStepInfo)
    if IsTable(step) then
        result.stepTitle = Text(Public(step.title))
        result.failed = Boolean(Public(step.stepFailed))
        if P.ScenarioExtras then result.stepSpells = Public(step.spells) end
        local count = Integer(Public(step.numCriteria))
        local weighted = step.weightedProgress
        if Read(scenario.ShouldShowCriteria) == true and (not isSecret or not isSecret(weighted)) then
            if weighted ~= nil then
                local description = Text(Public(step.description)) or result.stepTitle
                local progress = Percent(weighted)
                if description and progress then
                    result.objectives[1] = { text = description, percent = progress, failed = result.failed }
                end
            elseif count then
                for index = 1, count do
                    local objective = ReadScenarioObjective(api, index, now)
                    if objective then result.objectives[#result.objectives + 1] = objective end
                end
            end
        end
    end
    if P.ScenarioExtras then
        result.provingScore = provingScore
        P.ScenarioExtras:Read(result, now)
    end

    -- A stage transition can invalidate the step and criteria read above.
    local latest = Read(api.GetScenarioInfo)
    if IsTable(latest) and Public(latest.scenarioID) == id and Public(latest.currentStage) == current
        and Public(latest.numStages) == total and Public(latest.isComplete) == complete then return result end
end

function Data:ReadNavigation()
    local getter = _G.C_SuperTrack and _G.C_SuperTrack.GetSuperTrackedQuestID
    if not getter then return nil, true end
    local id, _, _, readable = Read(getter)
    return ID(id), readable
end

-- The native slot can appear or lose charges without a quest watch event.
-- Never ask for an icon or item metadata just to compare a bag update.
local function SpecialItemChanged(row, read)
    local item = row.item
    if row.failed or (item and item.fromBags) then return false end
    if item and item.carriedCount ~= nil and CarriedCount(item.id) ~= item.carriedCount then return true end
    if type(read) ~= "function" then return item ~= nil end
    local link, icon, charges, show = read(row.logIndex)
    if isSecret and (isSecret(link) or isSecret(icon) or isSecret(charges) or isSecret(show)) then
        return true
    end
    if row.ready and not show then return item ~= nil end
    link, icon = Text(link), ID(icon) or Text(icon)
    if not item then return link ~= nil or icon ~= nil end
    return link ~= item.link or (icon ~= nil and icon ~= item.icon) or Integer(charges) ~= item.charges
        or (show == true) ~= item.showWhenComplete
end

-- Check all cheap invalidations before requesting native objective tables.
-- Each phase runs once per bag comparison, including with a full quest log.
function Data:BagQuestStateChanged(log, snapshot)
    local length, count = log.GetNumQuestLogEntries()
    if Public(length) ~= snapshot.logLength or Public(count) ~= snapshot.count then return true end
    local getID, isReady, failed = log.GetQuestIDForLogIndex, log.ReadyForTurnIn, log.IsFailed
    for _, row in ipairs(snapshot.entries) do
        local id = row.id
        if getID and Public(getID(row.logIndex)) ~= id then return true end
        local ready = isReady(id)
        if (isSecret and isSecret(ready)) or (ready ~= nil and type(ready) ~= "boolean")
            or (ready == true and not row.failed) ~= row.ready
            or Public(failed(id)) ~= row.failed then return true end
    end
    return false
end

function Data:BagItemsChanged(snapshot)
    for id, old in pairs(snapshot.bagCounts or EMPTY) do
        if not old or CarriedCount(id) ~= old then return true end
    end
    local read = _G.GetQuestLogSpecialItemInfo
    for _, row in ipairs(snapshot.entries) do
        if SpecialItemChanged(row, read) then return true end
    end
    return false
end

function Data:BagObjectivesChanged(log, snapshot)
    for _, row in ipairs(snapshot.entries) do
        if not ReadObjectives(log, row.id, row.objectives) then return true end
    end
    return false
end

local function CheckBagState(self, log, snapshot)
    return self:BagQuestStateChanged(log, snapshot)
        or self:BagItemsChanged(snapshot)
        or self:BagObjectivesChanged(log, snapshot)
end

function Data:BagStateChanged(snapshot)
    local log = _G.C_QuestLog
    if not log or not snapshot or snapshot.pendingBagItem
        or (snapshot.questItemIDs and snapshot.questItemIDs[0]) then return true end
    -- Any failed native query invalidates the comparison, just like a mismatch.
    local ok, changed = pcall(CheckBagState, self, log, snapshot)
    return not ok or changed ~= false
end

function Data:Read(previous, provingScore)
    local log = _G.C_QuestLog
    if not log then return end
    local length, count = Read(log.GetNumQuestLogEntries)
    local capacity = ID(Read(log.GetMaxNumQuestsCanAccept)) or ID(Public(_G.MAX_QUESTS))
    if not Integer(length) or not Integer(count) or not capacity or (length == 0 and count > 0) then return end

    local context = {
        log = log, map = _G.C_Map or {}, task = _G.C_TaskQuest or {},
        maps = {}, pois = {}, now = Number(Read(_G.GetTime)),
        previousQuests = previous and previous.byID,
    }
    context.questTimers = ReadQuestTimers(log, context.now)
    context.playerMap = GetMap(context, Read(context.map.GetBestMapForUnit, "player"))
    local region, playerInstance = GetRegion(context, context.playerMap)
    context.region = region
    context.regionName = context.region and context.region.name or Text(Read(_G.GetRealZoneText))
    local system = YUI.API and YUI.API.System
    local inDungeon, inRaid = false, false
    local currentDungeon, currentDungeonMapID, currentInstanceID
    if system and system.GetCombatLogContext then
        local kind, _, instanceID, name = system.GetCombatLogContext()
        -- Only five-player instances override the saved filter. Both kinds own their local quests.
        inDungeon, inRaid = kind == "party", kind == "raid"
        if inDungeon or inRaid then
            context.inInstance = true
            -- Ignore stale names and maps from the other instance type during a transition.
            local otherKind = inRaid and dungeonEntrances or raidEntrances
            currentDungeon, currentInstanceID = Text(name), ID(Public(instanceID))
            if otherKind[currentInstanceID] then currentInstanceID = nil end
            if otherKind[dungeonIDs[currentDungeon]] then currentDungeon = nil end
            if playerInstance and otherKind[dungeonIDs[playerInstance.name]] then playerInstance = nil end
            currentInstanceID = currentInstanceID or dungeonIDs[currentDungeon]
                or (playerInstance and dungeonIDs[playerInstance.name])
            if inRaid and not currentInstanceID then
                local zoneID = dungeonIDs[context.regionName]
                if raidEntrances[zoneID] then currentInstanceID = zoneID end
            end
            if inRaid and not currentDungeon and currentInstanceID then
                currentDungeon = DungeonName(context, currentInstanceID)
            end
            context.instanceID = currentInstanceID
            currentDungeonMapID = playerInstance and playerInstance.id
        end
    end

    local entries, byID = {}, {}
    local header
    -- Native quest log enumeration returns the rows under collapsed headers too.
    for index = 1, length do
        local info = Read(log.GetInfo, index)
        if not IsTable(info) then return end
        local isHeader = Boolean(Public(info.isHeader))
        if isHeader == nil then return end
        if isHeader then
            header = Text(Public(info.title))
        else
            local hidden, internal, task = Public(info.isHidden), Public(info.isInternalOnly), Public(info.isTask)
            if Boolean(hidden) == nil or Boolean(internal) == nil or Boolean(task) == nil then return end
            if not (hidden or internal or task) then
                local id = ID(Public(info.questID))
                local bounty = Boolean(Public(info.isBounty))
                if not id or byID[id] or bounty == nil then return end
                local complete = not bounty or Boolean(Read(log.IsComplete, id))
                if complete == nil then return end
                if complete then
                    local row = ReadRow(context, info, id, index, header)
                    if not row then return end
                    entries[#entries + 1], byID[id] = row, row
                end
            end
        end
    end

    local navigation, navigationRead = self:ReadNavigation()
    if not navigationRead then return end
    local popups = ReadPopups(log, byID)
    local finalLength, finalCount = Read(log.GetNumQuestLogEntries)
    if length ~= finalLength or count ~= finalCount then return end

    return {
        entries = entries, byID = byID, count = count, capacity = capacity,
        currentArea = context.region and context.region.id, currentAreaName = context.regionName,
        inDungeon = inDungeon, inRaid = inRaid, currentDungeon = currentDungeon, currentDungeonMapID = currentDungeonMapID,
        currentInstanceID = currentInstanceID,
        navigation = navigation, pendingPopups = popups, scenario = self:ReadScenario(provingScore),
        questItemIDs = context.questItemIDs, logLength = length,
        bagCounts = context.bagCounts, pendingBagItem = context.pendingBagItem,
    }
end
