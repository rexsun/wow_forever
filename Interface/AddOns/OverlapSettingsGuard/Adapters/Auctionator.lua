local _, OSG = ...
local adapter = {}
OSG.adapters.Auctionator = adapter

-- Auctionator.Config.Get/Set follow its per-character config switch, so the change lands in
-- the config this character uses. The autoscan setting is read each time the auction house
-- opens, so no reload is needed.
local OPTIONS = {
  Autoscan = "AUTOSCAN",
}

local function Config(key)
  local A = _G.Auctionator
  local config = type(A) == "table" and A.Config
  local options = type(config) == "table" and config.Options
  local option = type(options) == "table" and options[OPTIONS[key]]
  if not (option and type(config.Get) == "function" and type(config.Set) == "function") then
    return nil, "Auctionator's " .. tostring(key) .. " setting is unavailable"
  end
  if _G.AUCTIONATOR_CONFIG == nil then
    return nil, "Auctionator's settings are not loaded yet"
  end
  return config, option
end

function adapter.Knows(key) return OPTIONS[key] ~= nil end

function adapter.Read(key)
  local config, option = Config(key)
  if not config then return nil, option end
  return config.Get(option) == true
end

function adapter.Revert(key)
  local config, option = Config(key)
  if not config then return false, option end
  config.Set(option, false)
  return true, false
end

function adapter.Watch(onChange)
  local A = _G.Auctionator
  local config = type(A) == "table" and A.Config
  if type(config) == "table" and type(config.Set) == "function" then
    hooksecurefunc(config, "Set", onChange)
  end
end
