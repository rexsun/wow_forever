local _, OSG = ...

-- gi.groupautoload keeps GearInsight's Group module from loading at login, but that module hosts
-- PvPBGHook.lua, the only trigger for GearInsight_Forever_PvPBG. This loads the Group module just for
-- battlegrounds: inside one, or while a battleground queue is waiting or has popped, so the
-- queue-ready bar can show. A loaded addon cannot be unloaded, so it stays until the next reload.
local GEARINSIGHT, GROUP = "GearInsight_Forever", "GearInsight_Forever_Group"
local DEFAULT_QUEUES = 3

local loader = {}
OSG.pvpLoader = loader

local pending = false
local gaveUp = false

local function IsLoaded(name)
  return C_AddOns.IsAddOnLoaded(name) and true or false
end

local function InBattleground()
  if type(IsInInstance) ~= "function" then return false end
  local called, inside, kind = pcall(IsInInstance)
  return called and inside and kind == "pvp" or false
end

-- "confirm" when any queue has popped, "queued" when any is waiting, otherwise nil.
local function QueueState()
  if type(GetBattlefieldStatus) ~= "function" then return nil end
  local count = DEFAULT_QUEUES
  if type(GetMaxBattlefieldID) == "function" then
    local called, max = pcall(GetMaxBattlefieldID)
    if called and type(max) == "number" and max > 0 then count = max end
  end
  local state
  for index = 1, count do
    local called, status = pcall(GetBattlefieldStatus, index)
    if called and status == "confirm" then return "confirm" end
    if called and status == "queued" then state = "queued" end
  end
  return state
end

-- The beacon's own handlers missed the event that loaded it, so do what they would have done.
local function StartPvPBG(state)
  local gi = _G.GearInsightForever
  if type(gi) ~= "table" or type(gi.PvPBGLoad) ~= "function" then return end
  if InBattleground() then
    local module = gi.PvPBGLoad()
    if type(module) == "table" and type(module.Changed) == "function" then module.Changed() end
  elseif state == "confirm" and type(gi.PvPBGGet) == "function" and gi.PvPBGGet("safeQueue") then
    local module = gi.PvPBGLoad()
    local util = type(module) == "table" and module.Util
    if type(util) == "table" and type(util.CheckQueue) == "function" then util.CheckQueue() end
  end
end

function loader.Check()
  if gaveUp or not IsLoaded(GEARINSIGHT) or IsLoaded(GROUP) then return end
  local state = QueueState()
  if not (state or InBattleground()) then return end
  -- PvPBG builds secure click buttons, which cannot be created in combat.
  if InCombatLockdown() then
    pending = true
    return
  end
  pending = false
  local load = C_AddOns.LoadAddOn
  if type(load) ~= "function" then return end
  local called, loaded, reason = pcall(load, GROUP)
  if not (called and loaded) then
    -- A disabled or missing module fails the same way every time; report it once a session.
    gaveUp = true
    print("|cffff9933OverlapSettingsGuard|r could not load " .. GROUP .. " for battlegrounds: "
      .. tostring(called and reason or loaded))
    return
  end
  local started, err = pcall(StartPvPBG, state)
  if not started then
    print("|cffff9933OverlapSettingsGuard|r GearInsight battleground helper failed to start: " .. tostring(err))
  end
end

local events = CreateFrame("Frame")
events:RegisterEvent("PLAYER_ENTERING_WORLD")
events:RegisterEvent("ZONE_CHANGED_NEW_AREA")
events:RegisterEvent("UPDATE_BATTLEFIELD_STATUS")
events:RegisterEvent("PLAYER_REGEN_ENABLED")
events:SetScript("OnEvent", function(_, event)
  if event == "PLAYER_REGEN_ENABLED" and not pending then return end
  loader.Check()
end)
