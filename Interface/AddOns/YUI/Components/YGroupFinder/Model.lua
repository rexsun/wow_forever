local _, YUI = ...
YUI = _G.YUI or YUI
local Finder = {}
YUI.GroupFinder = Finder

local Model = {}
Finder.Model = Model

local positions = { "TANK", "HEALER", "DAMAGER", "DAMAGER", "DAMAGER" }

function Model.GetLineup(entry)
    if entry.members < 2 or entry.members > #positions or not entry.roster then return end
    local nextSlot = { TANK = 1, HEALER = 2, DAMAGER = 3 }
    local assigned, remaining = {}, {}
    local unreadable = 0
    for index = 1, entry.members do
        local member = entry.roster[index]
        local role = member and member.role
        local slot = nextSlot[role]
        if slot and positions[slot] == role then
            assigned[slot] = member
            nextSlot[role] = slot + 1
        elseif member and (slot or (member.class and member.class ~= "") or member.isLeader) then
            remaining[#remaining + 1] = member
        else
            unreadable = unreadable + 1
        end
    end
    if unreadable == entry.members then return end
    local slots, remainingIndex = {}, 1
    for index, role in ipairs(positions) do
        local member = assigned[index]
        if not member then
            member = remaining[remainingIndex]
            if member then remainingIndex = remainingIndex + 1 end
        end
        if member then
            slots[index] = { status = "occupied", role = member.role, className = member.class, isLeader = member.isLeader }
        elseif unreadable > 0 then
            slots[index] = { status = "unknown", role = role }
            unreadable = unreadable - 1
        else
            slots[index] = { status = "vacant", role = role }
        end
    end
    return slots
end

function Model.SetActivity(selection, id, single)
    if id == nil or single then
        for old in pairs(selection) do selection[old] = nil end
    end
    if id then selection[id] = (single or not selection[id]) and true or nil end
end

local function HasActivity(entry, selection)
    for _, id in ipairs(entry.activityIDs) do
        if selection[id] then return true end
    end
    return false
end

local function MatchText(entry, query)
    return (entry.name and entry.name:lower():find(query, 1, true))
        or (entry.activity and entry.activity:lower():find(query, 1, true))
        or (entry.comment and entry.comment:lower():find(query, 1, true))
end

local armor = {
    MAGE = "cloth", PRIEST = "cloth", WARLOCK = "cloth",
    DRUID = "leather", ROGUE = "leather",
    HUNTER = "mail", SHAMAN = "mail", PALADIN = "plate", WARRIOR = "plate",
}
local lowLevelArmor = { HUNTER = "leather", SHAMAN = "leather", PALADIN = "mail", WARRIOR = "mail" }
local assignedRoles = { TANK = "tank", HEALER = "healer", DAMAGER = "damage" }

function Model.GetRosterRoleCounts(entry)
    local roster = entry.roster
    if not roster or #roster ~= entry.members then return end
    local counts = { tank = 0, healer = 0, damage = 0 }
    for _, member in ipairs(roster) do
        local key = member and assignedRoles[member.role]
        if not key then return end
        counts[key] = counts[key] + 1
    end
    return counts
end

local function ForeverArmor(member)
    local lower = lowLevelArmor[member.class]
    if lower then
        if not member.level or member.level < 1 then return end
        if member.level < 40 then return lower end
    end
    return armor[member.class]
end

local function MatchMember(member, ownClass, ownArmor)
    if not member then return false end
    if ownClass and (not member.class or member.class == "" or member.class == ownClass) then return false end
    if not ownArmor then return true end
    local memberArmor = ForeverArmor(member)
    return memberArmor ~= nil and memberArmor ~= ownArmor
end

local function MatchRole(condition, present, rolesComplete)
    if not condition then return true end
    if condition == "present" then return present end
    return rolesComplete and not present
end

local function MatchTeam(row, ownClass, ownArmor, tank, healer)
    if ownClass and row.class == ownClass then return false end
    if ownArmor and ForeverArmor(row) == ownArmor then return false end
    local roster = row.roster
    local memberCount = roster and math.min(#roster, row.members) or 0
    local matchRoles = tank or healer
    local counts = matchRoles and row.roleCounts
    local hasTank = counts and counts.tank > 0
    local hasHealer = counts and counts.healer > 0
    local knownRoles = 0
    for index = 1, memberCount do
        local member = roster[index]
        if member and (ownClass and member.class == ownClass or ownArmor and ForeverArmor(member) == ownArmor) then return false end
        if matchRoles then
            local role = member and member.role
            if assignedRoles[role] then
                knownRoles = knownRoles + 1
                hasTank = hasTank or role == "TANK"
                hasHealer = hasHealer or role == "HEALER"
            end
        end
    end
    local rolesComplete = knownRoles == row.members or counts and counts.tank + counts.healer + counts.damage == row.members
    return MatchRole(tank, hasTank, rolesComplete) and MatchRole(healer, hasHealer, rolesComplete)
end

-- 地区只有同区、邻区、其他、未知四档。按原始顺序填入各档，不需要比较排序或行号表。
local function SortByArea(players)
    local offsets = { [0] = 0, 0, 0, 0 }
    local last, sorted = 0, true
    for _, entry in ipairs(players) do
        local rank = entry.proximity
        if rank < last then sorted = false end
        offsets[rank], last = offsets[rank] + 1, rank
    end
    if sorted then return players end
    local ordered, total = {}, 0
    for rank = 0, 3 do
        offsets[rank], total = total, total + offsets[rank]
    end
    for _, entry in ipairs(players) do
        local rank = entry.proximity
        local index = offsets[rank] + 1
        ordered[index], offsets[rank] = entry, index
    end
    return ordered
end

local function SortPlayers(players, sort)
    local descending = sort == "levelDesc"
    local order = {}
    for index, entry in ipairs(players) do order[entry] = index end
    table.sort(players, function(left, right)
        if left.level == right.level then return order[left] < order[right] end
        if not left.level then return false end
        if not right.level then return true end
        if descending then return left.level > right.level end
        return left.level < right.level
    end)
end

function Model.Filter(rows, ids, selection, style, query, filters, teamComposition, playerComposition, player, sort,
    hiddenLeaders, locations, favorites, favoriteFirst)
    local teams, players = {}, {}
    local promoted
    local limitedTeams, limitedPlayers = false, false
    local filtered = next(selection) ~= nil
    local match = query:match("^%s*(.-)%s*$"):lower()
    local team, solo = filters and filters.team, filters and filters.player
    local hideMultiActivity = team and team.hideMultiActivity
    local favoritesOnly = team and team.favoritesOnly
    if not favoritesOnly and not favoriteFirst then favorites = nil end
    local minLevel, maxLevel = solo and solo.minLevel, solo and solo.maxLevel
    local soloTank, soloHealer = solo and solo.tank, solo and solo.healer
    team, solo = teamComposition and team, playerComposition and solo
    local tank, healer = team and team.tank, team and team.healer
    local needsTeamArmor = team and team.differentArmor
    local needsSoloClass, needsSoloArmor = solo and solo.differentClass, solo and solo.differentArmor
    local class = player and player.class
    local knownClass = class and class ~= "" and class
    local teamClass = team and team.differentClass and knownClass
    local playerArmor = (needsTeamArmor or needsSoloArmor) and player and ForeverArmor(player)
    local teamArmor = needsTeamArmor and playerArmor
    local canMatchSolo = (not needsSoloClass or knownClass) and (not needsSoloArmor or playerArmor)
    for _, id in ipairs(ids) do
        local row = rows[id]
        if row and (not filtered or HasActivity(row, selection)) and (not style or style == row.style) then
            local matched = match == "" or MatchText(row, match)
            if matched or row.commentMarkup then
                if row.members > 1 then
                    local favorite = favorites and favorites[row.name]
                    if (not hideMultiActivity or #row.activityIDs <= 1) and not (hiddenLeaders and hiddenLeaders[row.name])
                        and (not favoritesOnly or favorite)
                        and (not (teamClass or teamArmor or tank or healer)
                            or MatchTeam(row, teamClass, teamArmor, tank, healer))
                        and (not locations or Finder.Locations.Match(row, locations))
                    then
                        if not matched then
                            limitedTeams = true
                        elseif favorite and favoriteFirst and not favoritesOnly then
                            promoted = promoted or {}
                            promoted[#promoted + 1] = row
                        else
                            teams[#teams + 1] = row
                        end
                    end
                elseif (not (minLevel or maxLevel) or row.level and (not minLevel or row.level >= minLevel)
                    and (not maxLevel or row.level <= maxLevel))
                    and (not (soloTank or soloHealer) or row.roles
                        and (soloTank and row.roles.tank == true or soloHealer and row.roles.healer == true))
                    and canMatchSolo and MatchMember(row, needsSoloClass and class, needsSoloArmor and playerArmor)
                    and (not locations or Finder.Locations.Match(row, locations))
                then
                    if matched then players[#players + 1] = row else limitedPlayers = true end
                end
            end
        end
    end
    -- 两组都保留客户端顺序，不改写实时结果或缓存的 ID 列表。
    if promoted then
        for _, row in ipairs(teams) do promoted[#promoted + 1] = row end
        teams = promoted
    end
    if #players > 1 then
        if sort == "levelAsc" or sort == "levelDesc" then SortPlayers(players, sort)
        elseif locations and (sort == "localZone" or sort == "dungeon") then players = SortByArea(players) end
    end
    return teams, players, limitedTeams, limitedPlayers
end
