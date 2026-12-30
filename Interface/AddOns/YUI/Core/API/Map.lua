local _, YUI = ...
YUI.API = YUI.API or {}
local Map = YUI.API.Map or {}
YUI.API.Map = Map

-- Map-art metadata, not unit positions. Nil means unavailable; no cached result tables.
function Map.GetArtID(mapID)
    if C_Map and C_Map.GetMapArtID then return C_Map.GetMapArtID(mapID) end
end

function Map.GetArtLayers(mapID)
    if C_Map and C_Map.GetMapArtLayers then return C_Map.GetMapArtLayers(mapID) end
end

function Map.GetExploredTextures(mapID)
    if C_MapExplorationInfo and C_MapExplorationInfo.GetExploredMapTextures then
        return C_MapExplorationInfo.GetExploredMapTextures(mapID)
    end
end

-- Forever 1.60.1.71619. Indices can move when a spell is learned. Only read on
-- tracking changes, never cache an index or infer a spell from a shared icon.
local function ReadTrackingSpell(allowed)
    local api, security = C_Minimap, YUI.API.Security
    if not (api and api.GetNumTrackingTypes and api.GetTrackingInfo and security
        and security.CanAccessTable and allowed) then return nil, 0 end
    local ok, count = pcall(api.GetNumTrackingTypes)
    count = ok and security.SafeNumber(count)
    if not count or count <= 0 or count % 1 ~= 0 then return nil, 0 end
    local matched = 0
    for index = 1, count do
        local read, info = pcall(api.GetTrackingInfo, index)
        if read and not security.IsSecretValue(info) and type(info) == "table" and security.CanAccessTable(info) then
            local id = security.SafeNumber(info.spellID)
            if not id and not security.IsSecretValue(info.spellID) and api.GetTrackingFilter
                and security.SafeString(info.type) == "spell" then
                local valid, filter = pcall(api.GetTrackingFilter, index)
                if valid and not security.IsSecretValue(filter) and type(filter) == "table" and security.CanAccessTable(filter) then
                    id = security.SafeNumber(filter.spellID)
                end
            end
            if id and allowed[id] then
                local active = security.SafeBoolean(info.active)
                if active then return id, matched + 1, index end
                if active == false then matched = matched + 1 end
            end
        end
    end
    return nil, matched
end

-- The public ID is nil when no requested tracking is active. In that case
-- the second result is the number of public matches (zero if unavailable).
-- The third result indicates whether the native setter exists.
function Map.GetActiveTrackingSpell(allowed)
    local id, matched = ReadTrackingSpell(allowed)
    return id, matched, C_Minimap ~= nil and type(C_Minimap.SetTracking) == "function"
end

-- Only from a hardware click. Re-resolve the active row before submission.
-- A void return confirms dispatch only. MINIMAP_UPDATE_TRACKING owns state.
function Map.CancelActiveTrackingSpell(allowed)
    if not (C_Minimap and C_Minimap.SetTracking) then return false end
    local _, _, index = ReadTrackingSpell(allowed)
    if not index then return false end
    local ok = pcall(C_Minimap.SetTracking, index, false)
    return ok
end
