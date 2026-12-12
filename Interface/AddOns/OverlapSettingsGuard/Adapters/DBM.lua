local _, OSG = ...
local adapter = {}
OSG.adapters.DBM = adapter

-- DBM.Options is the active profile's table inside DBM_AllSavedOptions, so a write lands in the
-- saved profile at once. Stored profiles are switched off too: DBM:ApplyProfile and
-- DBM:CopyProfile swap DBM.Options for one of them. DBM reads these options each time a whisper
-- arrives, a fight ends or it checks the group role, so no reload is needed.
local SETTINGS = {
  AutoRespond = { "AutoRespond", "WhisperStats" },
  AutoSetRole = { "AutoSetRole" },
}

local function Active()
  local dbm = _G.DBM
  local options = type(dbm) == "table" and dbm.Options
  if type(options) ~= "table" then
    return nil, "DBM's options are not loaded yet"
  end
  return options
end

local function IsOn(options, fields)
  for _, field in ipairs(fields) do
    if options[field] == true then return true end
  end
  return false
end

function adapter.Knows(key) return SETTINGS[key] ~= nil end

function adapter.Read(key)
  local options, problem = Active()
  if not options then return nil, problem end
  return IsOn(options, SETTINGS[key])
end

function adapter.Revert(key)
  local options, problem = Active()
  if not options then return false, problem end
  local fields = SETTINGS[key]
  for _, field in ipairs(fields) do options[field] = false end
  local others = {}
  local stored = _G.DBM_AllSavedOptions
  if type(stored) == "table" then
    for name, profile in pairs(stored) do
      if type(profile) == "table" and profile ~= options and IsOn(profile, fields) then
        for _, field in ipairs(fields) do profile[field] = false end
        others[#others + 1] = tostring(name)
      end
    end
    table.sort(others)
  end
  return true, false, others
end

function adapter.Watch(onChange)
  local dbm = _G.DBM
  if type(dbm) ~= "table" then return end
  for _, name in ipairs({ "ApplyProfile", "CopyProfile", "CreateProfile" }) do
    if type(dbm[name]) == "function" then hooksecurefunc(dbm, name, onChange) end
  end
end
