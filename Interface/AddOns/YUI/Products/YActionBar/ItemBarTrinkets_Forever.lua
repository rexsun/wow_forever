local YUI = _G.YUI
local YAB = YUI and YUI.YActionBar
if not (YAB and YAB.Client and YAB.Client.id == "forever" and YAB.Client.itemBars) then return end

local Security, System = YUI.API.Security, YUI.API.System
local Secret = Security.IsSecretValue
local Trinkets = {}
YAB.ItemBarTrinkets = Trinkets

-- wowf 1.60.1.71619. A terrain bonus can modify a use or equip effect.
-- Target rules require an equip effect or a bonus stat on the item itself.
-- A kill, corpse, control, nearby unit or set bonus is not enough.
local function Forest(gain, amount, aura)
    return { "forest", "grassland", gain = gain, amount = amount, terrainAura = aura }
end

local rules = {
    -- Only the area-gated equip effect, never the base, on-use or proc spell.
    [19120]  = Forest("ap", 42, 1287704),
    [270275] = Forest("ap", 42, 1317999),
    [270225] = Forest("spell", 24, 1318002),
    [270276] = Forest("spell", 24, 1318003),
    [270226] = Forest(),
    [277910] = Forest(),
    [21566]  = Forest("penetration", 4, 1315971),
    [21565]  = Forest("penetration", 7, 1317444),
    [21568]  = Forest("resist", 4, 1315990),
    [21567]  = Forest("resist", 7, 1317442),
    [272062] = Forest("resist", 5, 1316052),
    [271904] = Forest("resist", 5, 1316058),
    [271906] = Forest("resist", 8, 1318103),
    [272060] = Forest("resist", 8, 1318130),
    [271905] = Forest("extra_mp5", 6, 1316054),
    [272059] = Forest("extra_mp5", 6, 1316056),
    [272061] = Forest("extra_mp5", 10, 1318125),
    [271903] = Forest("extra_mp5", 10, 1318132),
    [18470]  = Forest("spirit", 16, 1318478),
    [12930]  = { "swamp", "marsh", gain = "spell", amount = 30, terrainAura = 1318327 },
    [11302]  = { "waste", "haunted", gain = "shield" },
    [20512]  = { "waste", "haunted" },
    [277950] = { "waste" },
    [18472]  = { "haunted", gain = "mp5", amount = 9, terrainAura = 1318477 },
    [11819]  = { "mountain", gain = "mana_double" },
    [227967] = { "mountain", gain = "mana_double" },
    [249469] = { "snow", gain = "frost_shadow" },
    [274760] = { "snow" },
    [249470] = { "volcanic" }, -- 1249113; no confirmed area group, label only
    [18469]  = { "cave", "underground", gain = "spirit", amount = 16, terrainAura = 1318480 },
    [14557]  = { "stronghold", "city" },
    [13966]  = { "stronghold", "city" },
    [19287]  = { "stronghold", "city" },
    [20147]  = { "stronghold", "city" },
    [272440] = { "stronghold", "city" },
    [274386] = { "stronghold", "city" },
    [274648] = { "desert", terrainAura = 1294646 },
    [277844] = { "desert" },
    [286556] = { "desert" },
    [18706]  = { "arena", gain = "reduction", amount = 5, terrainAura = 1317285 },
    [19024]  = { "arena", gain = "reduction", amount = 6, terrainAura = 1318318 },

    -- ItemXItemEffect -> ItemEffect (equip) -> Spell / SpellEffect.
    [13209]  = { "undead", target = true, gain = "target_ap", amount = 78 },
    [19812]  = { "undead", target = true, gain = "target_spell", amount = 46 },
    [18467]  = { "demon", target = true, gain = "extra_target_spell", amount = 18 },
    [18471]  = { "demon", target = true, gain = "extra_target_spell", amount = 18 },
    [18537]  = { "mechanical", target = true, gain = "target_ap", amount = 60 },
    [278990] = { "demon", target = true },
    [280573] = { "demon", target = true },
    [22268]  = { "dragonkin", target = true },

    -- ItemSparse.StatModifier_bonusStat (including zhCN hotfix records).
    -- StatPercentEditor holds weights, not tooltip amounts. Only the two
    -- confirmed level-72 spell bonuses below use their displayed amounts.
    [18465]  = { "humanoid", target = true, gain = "ap_vs" },       -- 125
    [10659]  = { "demon", target = true, gain = "ap_vs" },          -- 127
    [18473]  = { "demon", target = true, gain = "ap_vs" },          -- 127
    [23206]  = { "demon", "undead", target = true, gain = "ap_vs" }, -- 127, 128
    [282778] = { "dragonkin", target = true, gain = "ap_vs" },      -- 129
    [278487] = { "beast", target = true, gain = "ap_vs" },          -- 131
    [7506]   = { "mechanical", target = true, gain = "ap_vs" },     -- 132, independent of control
    [278419] = { "elemental", target = true, gain = "spell_vs" },   -- 134
    [23207]  = { "demon", "undead", target = true, gain = "spell_vs" }, -- 135, 136
    [17064]  = { "dragonkin", target = true, gain = "spell_vs" },   -- 137, level 68
    [278476] = { "dragonkin", target = true, gain = "target_spell", amount = 33 }, -- 137
    [291869] = { "beast", target = true, gain = "target_spell", amount = 53 },     -- 139
}

-- AreaGroupMember direct memberships, deduplicated within each group. A
-- shared group (e.g. forest/grassland) has one representative tag as in v3.
local flags = { forest = 1, swamp = 2, waste = 4, snow = 8, mountain = 16,
    haunted = 32, cave = 64, city = 128, desert = 256, arena = 512 }
local masks = {}
local function Areas(flag, ...)
    for i = 1, select("#", ...) do
        local id = select(i, ...)
        masks[id] = (masks[id] or 0) + flag
    end
end
Areas(flags.forest, -- 9161
    1, 8, 10, 11, 12, 15, 16, 28, 33, 35, 38, 40, 44, 45, 47, 85, 130, 139, 141, 148, 209, 215, 267,
    331, 357, 361, 406, 489, 490, 493, 616, 618, 1519, 1657, 1977, 2557, 2597, 3277, 3358, 16554,
    16591, 16593, 16597, 16603, 16606, 16638, 16651, 16667, 16732, 16756, 16842, 16870, 17065, 17183, 17185, 17188)
Areas(flags.swamp, -- 9162
    8, 11, 15, 148, 357, 490, 718, 1477, 2100, 16550, 16591, 16667, 16732, 16805, 17183, 17185, 17187, 17188)
Areas(flags.waste, -- 9163
    3, 4, 14, 17, 28, 40, 41, 46, 51, 85, 130, 139, 361, 405, 440, 491, 722, 1176, 1377, 1497, 1637,
    2017, 16611, 16651, 17181, 17182)
Areas(flags.snow, 1, 36, 618, 2597, 16587, 17179, 17184, 17186) -- 9164
Areas(flags.mountain, -- 9165
    1, 3, 16, 17, 25, 33, 36, 38, 41, 44, 45, 46, 47, 51, 215, 267, 400, 406, 616, 618, 1638,
    2597, 3358, 16554, 16593, 16597, 16842, 16870)
Areas(flags.haunted, -- 9202
    8, 10, 28, 41, 85, 130, 139, 209, 361, 722, 796, 1176, 1477, 1497, 1977, 2017, 2057, 2100, 2557,
    3456, 16394, 16550, 16590, 16611, 16651, 16756, 16805, 16919, 17065, 17180, 17191)
Areas(flags.cave, -- 9324
    717, 718, 721, 1337, 1497, 1537, 1581, 1583, 1584, 2100, 2159, 2437, 2677, 2717, 16554, 16620,
    16805, 16871, 16919, 17179, 17180, 17181, 17182, 17184, 17186)
Areas(flags.city, -- 9326
    25, 35, 209, 491, 717, 719, 721, 722, 796, 976, 1176, 1337, 1477, 1497, 1519, 1537, 1581, 1583,
    1584, 1637, 1638, 1657, 1977, 2017, 2057, 2255, 2557, 2677, 3277, 3428, 3429, 3456, 3478, 16076,
    16394, 16544, 16550, 16554, 16558, 16560, 16603, 16611, 16620, 16638, 16756, 16842, 16919, 17065,
    17181, 17182, 17184, 17191)
Areas(flags.desert, 3, 4, 14, 17, 400, 405, 440, 1176, 1337, 1377, 1637, 3428, 3429, 3478, 16017, 16076, 16115) -- 9097
Areas(flags.arena, 2177, 3217) -- 9337, not every arena

local children = {
    [33] = { 35, 2177 }, [357] = { 489, 3217 }, [440] = { 976 }, [618] = { 2255 },
    [16544] = { 16558 }, [16593] = { 16638 },
    -- Rooms belong to the raid, never to the outdoor entrance map.
    [16597] = { 16587, 16590, 16805, 17845 },
    [16871] = { 17179, 17180, 17181, 17182, 17183, 17184, 17185, 17186, 17187, 17188, 17189 },
}
-- UiMapAssignment.UiMapID -> AreaID, restricted to the verified terrain
-- groups. A best map alone is not evidence of a particular area.
local mapAreas = {
    [1411]=14, [1412]=215, [1413]=17, [1416]=36, [1417]=45, [1418]=3, [1419]=4,
    [1420]=85, [1421]=130, [1422]=28, [1423]=139, [1424]=267, [1425]=47, [1426]=1,
    [1427]=51, [1428]=46, [1429]=12, [1430]=41, [1431]=10, [1432]=38, [1433]=44,
    [1434]=33, [1435]=8, [1436]=40, [1437]=11, [1438]=141, [1439]=148, [1440]=331,
    [1441]=400, [1442]=406, [1443]=405, [1444]=357, [1445]=15, [1446]=440, [1447]=16,
    [1448]=361, [1449]=490, [1450]=493, [1451]=1377, [1452]=618, [1453]=1519,
    [1454]=1637, [1455]=1537, [1456]=1638, [1457]=1657, [1458]=1497, [1459]=2597,
    [1460]=3277, [1461]=3358, [2482]=616, [2521]=16593, [2524]=16606, [2548]=16591, [2652]=16651,
}
-- AreaTable.ContinentID rejects stale maps during a transfer.
local worlds = {
    [1]=0, [3]=0, [4]=0, [8]=0, [10]=0, [11]=0, [12]=0, [14]=1, [15]=1, [16]=1, [17]=1,
    [25]=0, [28]=0, [33]=0, [36]=0, [38]=0, [40]=0, [41]=0, [44]=0, [45]=0, [46]=0, [47]=0,
    [51]=0, [85]=0, [130]=0, [139]=0, [141]=1, [148]=1, [209]=33, [215]=1, [267]=0, [331]=1,
    [357]=1, [361]=1, [400]=1, [405]=1, [406]=1, [440]=1, [490]=1, [491]=47, [493]=1,
    [616]=1, [618]=1, [717]=34, [718]=43, [719]=48, [721]=90, [722]=129, [796]=189,
    [1176]=209, [1337]=70, [1377]=1, [1477]=0, [1497]=0, [1519]=0, [1537]=0, [1581]=36,
    [1583]=0, [1584]=0, [1637]=1, [1638]=1, [1657]=1, [1977]=309, [2017]=329, [2057]=289,
    [2100]=349, [2159]=1, [2437]=389, [2557]=429, [2597]=30, [2677]=469,
    [2717]=409, [3277]=489, [3358]=529, [3428]=531, [3429]=509, [3456]=533, [3478]=1,
    [16017]=2832, [16076]=531, [16115]=2853, [16394]=2921, [16544]=2959,
    [16560]=2959, [16591]=0, [16593]=2991, [16603]=2996, [16606]=2997, [16611]=2999,
    [16651]=1, [16732]=2998, [16756]=0, [16919]=3065, [17065]=0, [17191]=3109,
    [16550]=2970, [16554]=2974, [16597]=2981, [16667]=3001, [16842]=3039, [16871]=3052,
}
-- Instances often have no exploration data. Keep only unambiguous worlds
-- and still require an exact, localized zone name before using their mask.
local instanceAreas = {}
for area, world in pairs(worlds) do
    if world > 1 then
        if instanceAreas[world] == nil then instanceAreas[world] = area else instanceAreas[world] = false end
    end
end
-- Normalize both exploration and named room lookups to the same union.
local parents = {}
for parent, list in pairs(children) do
    for _, child in ipairs(list) do
        parents[child] = parent
        worlds[child] = worlds[parent]
        masks[child] = bit.bor(masks[parent], masks[child] or 0)
    end
end
local creatureTypes = { [1] = "beast", [2] = "dragonkin", [3] = "demon", [4] = "elemental",
    [6] = "undead", [7] = "humanoid", [9] = "mechanical" }

function Trinkets:Get(id)
    if not Secret(id) and type(id) == "number" then return rules[id] end
end

local function Read(fn, ...)
    if type(fn) ~= "function" then return nil end
    local ok, value = pcall(fn, ...)
    if ok and not Secret(value) then return value end
end

-- A room describes the player, not the unit. Keep inferred types out of
-- ReadTarget's first result, which is also used for swap notifications.
local raidAreas = { [3052] = 16871, [2981] = 16597 }
-- Same encounter IDs as the raid catalog. No dependency on the monitor
-- being enabled. Mixed fights have NPC data only, never a whole-fight type.
local encounters, raidNPCs = {}, {}
local function Boss(world, encounter, typeID, ...)
    local npcs = raidNPCs[world] or {}
    local fights = encounters[world] or {}
    raidNPCs[world], encounters[world] = npcs, fights
    if encounter then fights[encounter] = typeID end
    for i = 1, select("#", ...) do npcs[select(i, ...)] = typeID end
end
Boss(3052, 3491, 1, 259867)
Boss(3052, 3486, 7, 259904)
Boss(3052, 3489, 1, 259902, 271308)
Boss(3052, 3483, 4, 259866)
Boss(3052, 3484, 5, 259907)
Boss(3052, 3487, 7, 259911)
Boss(3052, 3485, 3, 259905, 259906)
Boss(3052, 3490, 7, 259912)
Boss(3052, 3488, 3, 259913)
Boss(2981, 3337, 7, 249790)
Boss(2981, 3338, 4, 250070)
Boss(2981, nil, 7, 250081, 257638) -- 3339 / 3340
Boss(2981, nil, 5, 250080)
Boss(2981, nil, 2, 261790)
Boss(2981, nil, 1, 250071)
Boss(2981, 3341, 7, 249787)
Boss(2981, 3342, 7, 253861, 254160, 254161)
Boss(2981, 3343, 7, 250074)
Boss(2981, 3344, 4, 250076)
Boss(2981, 3345, 6, 250075, 254472)
Boss(2981, 3346, 6, 250077)
Boss(2981, 3347, 7, 250082, 250083, 250084, 250085)
Boss(2981, 3348, 2, 250078)
Boss(2981, 3349, 7, 250079)
Boss(249, 1084, 2, 10184)
-- A boss can be targeted across a doorway. Both the well and the spiders
-- are reachable from the forest. A wipe only disambiguates that approach.
local roomBoss = {
    [17179] = {3491}, [17185] = {3489, 3483}, [17187] = {3489}, [17188] = {3486},
    [17181] = {3485, 3487}, [17189] = {3490, 3488},
    [16587] = {3341}, [16805] = {3338, 3345},
}
local function Predict(world, roomID, wipe)
    local kinds = encounters[world]
    if not kinds then return end
    if world == 249 then return creatureTypes[kinds[1084]] end
    local candidates = roomBoss[roomID]
    if candidates then
        local first, second = creatureTypes[kinds[candidates[1]]], creatureTypes[kinds[candidates[2]]]
        if wipe and (candidates[1] == wipe or candidates[2] == wipe or roomID == 16805 and wipe == 3346) then
            return creatureTypes[kinds[wipe]]
        end
        return first, second
    end
    if not roomID or roomID == 16590 and wipe == 3344 then return creatureTypes[kinds[wipe]] end
end

-- One protected call for the mandatory target checks. Keep optional
-- fallbacks isolated so a failing classifier cannot erase other evidence.
local TargetSecret = _G.issecretvalue or Secret
local function TargetValue(value)
    if not TargetSecret(value) then return value end
end

local function CurrentTarget(world, roomID, wipe)
    if TargetValue(_G.UnitExists("target")) ~= true
        or TargetValue(_G.UnitCanAttack("player", "target")) ~= true
        or TargetValue(_G.UnitIsPlayer("target")) ~= false then return nil end
    local check = _G.C_Secrets and _G.C_Secrets.ShouldUnitIdentityBeSecret
    local restricted = check and TargetValue(check("target")) ~= false
    local npcs = raidNPCs[world]
    if restricted and not npcs then return nil end
    local guess, other
    if restricted then
        guess, other = Predict(world, roomID, wipe)
        if not guess then return nil end
    end
    if TargetValue(_G.UnitIsDeadOrGhost("target")) ~= false
        or TargetValue(_G.UnitPlayerControlled("target")) ~= false
        or TargetValue(_G.UnitIsEnemy("player", "target")) ~= true then return nil end
    if not restricted then
        local ok, name, id = pcall(_G.UnitCreatureType, "target")
        if ok and not TargetSecret(name) and not TargetSecret(id) and type(id) == "number" and id > 0 then
            return creatureTypes[id] -- a known unsupported type also rules out a guess
        end
        if npcs then
            local guid = Read(_G.UnitGUID, "target")
            if type(guid) == "string" then
                local token, npc = guid:match("^(%a+)%-%d+%-%d+%-%d+%-%d+%-(%d+)%-")
                if token == "Creature" or token == "Vehicle" then return creatureTypes[npcs[tonumber(npc)]] end
                return nil
            end
            guess, other = Predict(world, roomID, wipe)
        end
    end
    if guess and (Read(_G.UnitIsBossMob, "target") == true
        or Read(_G.UnitClassification, "target") == "worldboss" or Read(_G.UnitLevel, "target") == -1) then
        return nil, guess, other
    end
end

function Trinkets:ReadTarget(world, roomID, wipe)
    local ok, exact, guess, other = pcall(CurrentTarget, world, roomID, wipe)
    if ok then return exact, guess, other end
end

local function ReadableTable(value)
    if Secret(value) or type(value) ~= "table" then return false end
    local access = Security.CanAccessTable(value)
    return access == true or access == nil and not _G.canaccesstable
end

local function Coordinate(value)
    return not Secret(value) and type(value) == "number" and value >= 0 and value <= 1
end

local function SubArea(map, area, name, verified)
    if name == "" then return area end
    -- The exploration overlay can return the parent even inside a town.
    local list = children[area]
    if list then
        local unknown = false
        for i = 1, #list do
            local child = Read(map.GetAreaInfo, list[i])
            if child == name then return list[i] end
            if type(child) ~= "string" or child == "" then unknown = true end
        end
        -- An unreadable town cannot supply extra flags. Keep a verified parent.
        if unknown and not verified then return nil end
    end
    if verified or Read(map.GetAreaInfo, area) == name then return area end
end

-- The localized area table may not contain every raid room. These are
-- client place names, independent of the display language selected in YUI.
local roomNames = {
    ["幽蕈林"] = 17185, ["蛛丝洞穴"] = 17187, ["黑喉兽穴"] = 17183, ["先知之巢"] = 17188,
    ["Fungi Forest"] = 17185, ["Silken Hollow"] = 17187, ["Blackmaw Den"] = 17183,
    ["Lair of the Seer"] = 17188, ["Shimmering Cavern"] = 17179, ["Lucent Grotto"] = 17186,
    ["Seat of the Raven"] = 17184, ["Vault of Chains"] = 17182, ["Vor'danar Prison"] = 17181,
    ["The Shadow Expanse"] = 17189,
    ["沃达纳尔牢狱"] = 17181, ["暗影幽垠"] = 17189,
    ["Southern Peaks"] = 16587, ["Verdant Labyrinth"] = 16590, ["The Undergrove"] = 16805,
    ["南部山峰"] = 16587, ["青翠迷林"] = 16590,
}
local function RaidRoom(map, parent, name, zone)
    if type(name) ~= "string" or name == "" or name == zone then return end
    local id = roomNames[name]
    if id and parents[id] == parent then return id end
    if map then
        id = SubArea(map, parent, name, true)
        if id ~= parent then return id end
    end
end

local function CurrentZone()
    local map, exploration = _G.C_Map, _G.C_MapExplorationInfo
    local world
    if _G.GetInstanceInfo then
        local instance, kind, _, _, _, _, _, id = _G.GetInstanceInfo()
        if Secret(id) or type(id) ~= "number" or id < 0 then return nil end
        world = id
        -- Map restrictions can cover unit identity while instance and room
        -- text remain public. This branch needs no map position or overlay.
        if not Secret(kind) and kind == "raid" and encounters[world] then
            local parent = raidAreas[world]
            if not parent then return nil, nil, nil, nil, world end
            local zone = Read(_G.GetRealZoneText)
            if type(zone) ~= "string" or zone == "" then zone = nil end
            if Secret(instance) or type(instance) ~= "string" or instance == "" then instance = nil end
            if not instance and not zone then return nil end
            local sub = Read(_G.GetSubZoneText)
            local mini = Read(_G.GetMinimapZoneText)
            local room = RaidRoom(map, parent, sub, instance or zone)
            local other = mini ~= sub and RaidRoom(map, parent, mini, instance or zone)
            if room and other and room ~= other then
                return masks[parent], parent, "", nil, world
            end
            if other then sub, room = mini, other end
            if type(sub) ~= "string" or sub == "" then sub = type(mini) == "string" and mini or "" end
            return masks[room or parent], parent, sub, room, world
        end
    end
    if not map then return nil end
    local restrictions = _G.C_RestrictedActions
    local types = _G.Enum and _G.Enum.AddOnRestrictionType
    if types and types.Map and restrictions
        and Read(restrictions.IsAddOnRestrictionActive, types.Map) ~= false then return nil end
    local uiMap
    if System and System.GetPlayerMapID then
        uiMap = System.GetPlayerMapID()
    else
        uiMap = map.GetBestMapForUnit("player")
    end
    if Secret(uiMap) or uiMap ~= nil and (type(uiMap) ~= "number" or uiMap <= 0) then return nil end
    local sub = _G.GetSubZoneText()
    if Secret(sub) or type(sub) ~= "string" then return nil end
    -- Exploration returns local landmarks or no overlay at all. Ordinary
    -- landmarks share the verified zone's terrain. A town or arena may add
    -- its own group to that zone, even on the same UI map.
    local parent = instanceAreas[world] or mapAreas[uiMap]
    local zone
    if _G.GetRealZoneText then
        zone = Read(_G.GetRealZoneText)
        if type(zone) ~= "string" or zone == "" then return nil end
    end
    if parent and world and zone then
        if world ~= worlds[parent] then return nil end
        -- Crossings can leave a readable but stale exploration overlay.
        -- Do not let it override conflicting or restricted zone information.
        if Read(map.GetAreaInfo, parent) ~= zone then return nil end
        return masks[SubArea(map, parent, sub, true)], parent, sub
    end
    if not uiMap or not exploration then return nil end
    local position = map.GetPlayerMapPosition(uiMap, "player")
    if not ReadableTable(position) then return nil end
    local x, y = position.x, position.y
    if position.GetXY then x, y = position:GetXY() end
    if not Coordinate(x) or not Coordinate(y) or x == 0 and y == 0 then return nil end
    local areas = exploration.GetExploredAreaIDsAtPosition(uiMap, position)
    if not ReadableTable(areas) then return nil end
    -- Without a verified zone, require exact exploration candidates and
    -- only use their common flags. Never treat a UI map ID as an AreaID.
    local common
    for i = 1, #areas do
        local area = areas[i]
        if Secret(area) or type(area) ~= "number" then return nil end
        local exact
        if (not world or not worlds[area] or worlds[area] == world)
            and (not zone or Read(map.GetAreaInfo, parents[area] or area) == zone) then
            exact = SubArea(map, area, sub)
        end
        if exact then
            local mask = masks[exact]
            if not mask then return nil end
            common = common and bit.band(common, mask) or mask
        end
    end
    if common and common ~= 0 then return common end
end

function Trinkets:ReadZone()
    local ok, mask, parent, sub, room, world = pcall(CurrentZone)
    if ok then return mask, parent, sub, room, world end
end

-- An exact positive aura is evidence for its own terrain only. A missing
-- or protected read says nothing about the map or other equipped items.
function Trinkets:ReadTerrainBuff(rule)
    local unit = YUI.API.Unit
    local spell = rule and rule.terrainAura
    if not spell or not unit or not unit.GetPlayerAuraBySpellID then return end
    local aura, failure = unit.GetPlayerAuraBySpellID(spell)
    if Secret(aura) then return end
    if aura == nil and not failure and unit.CanConfirmAuraAbsence and unit.CanConfirmAuraAbsence() then
        return false
    end
    if ReadableTable(aura) and not Secret(aura.spellId) and aura.spellId == spell then
        local id = aura.auraInstanceID
        return flags[rule[1]], not Secret(id) and type(id) == "number" and id or nil
    end
end

local function RelevantInstances(list, first, second)
    if Secret(list) then return true end
    if not list then return false end
    if not ReadableTable(list) then return true end
    for i = 1, #list do
        local id = list[i]
        if Secret(id) or id == first or id == second then return true end
    end
    return false
end

-- Ignore unrelated public deltas. Missing or opaque information falls back
-- to the same bounded, delayed exact queries as a full update.
function Trinkets:BuffChanged(update, state)
    if not ReadableTable(update) or Secret(update.isFullUpdate) or update.isFullUpdate then return true end
    local added = update.addedAuras
    if Secret(added) then return true end
    if added then
        if not ReadableTable(added) then return true end
        for i = 1, #added do
            local aura = added[i]
            if not ReadableTable(aura) then return true end
            local spell = aura.spellId
            if Secret(spell) or not spell or state.probe1 and spell == state.probe1.terrainAura
                or state.probe2 and spell == state.probe2.terrainAura then return true end
        end
    end
    if state.flag1 and not state.aura1 or state.flag2 and not state.aura2 then return true end
    return RelevantInstances(update.removedAuraInstanceIDs, state.aura1, state.aura2)
        or RelevantInstances(update.updatedAuraInstanceIDs, state.aura1, state.aura2)
end

function Trinkets:Match(rule, zone, target)
    if not rule then return nil end
    if rule.target then
        if target and (target == rule[1] or target == rule[2]) then return target end
    elseif zone then
        for i = 1, #rule do
            local tag = rule[i]
            if flags[tag] and bit.band(zone, flags[tag]) ~= 0 then
                local other = i == 1 and flags[rule[2]]
                return tag, other and bit.band(zone, other) ~= 0
            end
        end
    end
end

local L
local function Tag(key)
    L = L or YUI.Locale:Get("YActionBar")
    return L["item_bars.trinket.tag." .. key]
end

local function Display(key, match, estimated)
    local text = Tag(key)
    if key == match then return (estimated and "|cffffd100" or "|cffb6ff90") .. text .. "|r" end
    return text
end

function Trinkets:Label(rule, match, both, estimated)
    if not rule then return "" end
    -- Two names for one terrain group share one result. Creature types
    -- and independent terrain groups still highlight only the matching tag.
    if match and rule[2] and not rule.target and (both or not (flags[rule[1]] and flags[rule[2]])) then
        return "|cffb6ff90" .. Tag(rule[1]) .. " / " .. Tag(rule[2]) .. "|r"
    end
    local first = Display(rule[1], match, estimated)
    if rule[2] then return first .. " / " .. Display(rule[2], match, estimated) end
    return first
end

function Trinkets:Benefit(rule, match)
    local gain = rule and rule.gain
    if not gain or not match or match ~= rule[1] and match ~= rule[2] then return nil end
    if gain == "mp5" or gain == "extra_mp5" or gain == "mana_double" then
        local mana = Read(_G.UnitPowerMax, "player", 0)
        if type(mana) ~= "number" or mana <= 0 then return nil end
    end
    local tag = Tag(match)
    return string.format(L["item_bars.trinket.gain." .. gain], tag, rule.amount)
end
