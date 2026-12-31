local _, OSG = ...
local adapter = {}
OSG.adapters.MapUtils = adapter

-- MapUtils keeps its namespace private and publishes no refresh API, so the saved table
-- is the only control. Its settings default to on: a missing value counts as on.
local FIELDS = {
  WorldMapMove = "WORLDMAPMOVE",
  WorldMapScale = "WORLDMAPSCALE",
  WorldMapFade = "WORLDMAPFADE",
  -- 1.7.x: WORLDMAPPINS covers only zone maps; the category switch hides piers on every map
  -- and the Piers button on the map-icons bar.
  PierPins = "WORLDMAPPINS_ENABLED",
  -- 1.7.15: friend traffic stops only with both off (Friends.IsActive in friendmembers.lua).
  FriendShare = "FRIENDMEMBERSHARE",
  FriendPins = "FRIENDMEMBERPINS_ENABLED",
  -- 1.10.14: community traffic likewise stops only with both off (Community.IsActive).
  CommunityShare = "COMMUNITYMEMBERSHARE",
  CommunityPins = "COMMUNITYMEMBERPINS_ENABLED",
  -- 1.9.x: a D4 shared option kept in MAUTTAB; MapUtils hands it to the sharing code at login.
  InstanceGroupPos = "INSTANCEGROUPPOS",
  -- 1.10.0: a D4 shared option kept in MAUTTAB, reconciled at login.
  RareAlertWorld = "RAREALERT_WORLD",
  -- 1.10.1: read on every nameplate update, so a pre-login write needs no reload.
  QuestNameplates = "QUESTNAMEPLATES",
  -- 1.10.81: the module switch; the category switch alone would leave the minimap pins on.
  NpcServices = "MOD_NPCSERVICES",
  SearchWidget = "SEARCHWIDGET",
}

-- 1.10.108: position sharing is a mode ("OFF", "SAFE" outside PvP areas, "ALWAYS") kept beside the old
-- switch. A stored mode wins over the switch, so both are read and both are written.
local MODE_FIELDS = {
  FriendShare = "FRIENDMEMBERSHAREMODE",
  CommunityShare = "COMMUNITYMEMBERSHAREMODE",
}
local MODE_OFF = "OFF"

-- The exceptions to "missing counts as on"; leaving them missing keeps first runs quiet.
local DEFAULT_OFF = {
  RareAlertWorld = true,
}

function adapter.Knows(key) return FIELDS[key] ~= nil end

function adapter.Read(key)
  local db = _G.MAUTTAB
  if DEFAULT_OFF[key] then return type(db) == "table" and db[FIELDS[key]] == true end
  if type(db) ~= "table" then return true end
  local mode = MODE_FIELDS[key] and db[MODE_FIELDS[key]]
  if mode and mode ~= MODE_OFF then return true end
  return db[FIELDS[key]] ~= false
end

-- Before login MapUtils has not applied anything yet, so no reload is needed.
function adapter.Revert(key)
  if type(_G.MAUTTAB) ~= "table" then _G.MAUTTAB = {} end
  _G.MAUTTAB[FIELDS[key]] = false
  if MODE_FIELDS[key] then _G.MAUTTAB[MODE_FIELDS[key]] = MODE_OFF end
  return true, IsLoggedIn() == true
end

function adapter.Watch() end
