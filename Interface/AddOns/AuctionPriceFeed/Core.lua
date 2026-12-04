-- Merges the generated AuctionPriceFeed_Data snapshot into Auctionator's price database once per
-- snapshot and price database. It uses Auctionator internals (Database:ProcessScan, SavedState,
-- Utilities.SuffixBonusIDs, Variables.*) because the public v1 API cannot write prices; when an
-- Auctionator update renames them the feed does nothing and /apf says why.
local _, ns = ...
ns = ns or {}

local FORMAT_VERSION = 1

ns.status = { reason = "waiting for login" }

local function Auctionator()
  local A = _G.Auctionator
  if type(A) ~= "table" then return nil end
  local database, variables = A.Database, A.Variables
  if type(database) ~= "table" or type(database.ProcessScan) ~= "function" then return nil end
  if type(variables) ~= "table" or type(variables.GetConnectedRealmRoot) ~= "function"
    or type(variables.GetRegionalRulesetName) ~= "function" then
    return nil
  end
  return A
end

local function LastInGameScan(A)
  local state = type(A.SavedState) == "table" and A.SavedState or {}
  return math.max(tonumber(state.TimeOfLastBrowseScan) or 0, tonumber(state.TimeOfLastReplicateScan) or 0)
end

--- Returns nil when the feed prices this character's market, else the reason it does not.
function ns.CoverageGap(data, context)
  if type(data) ~= "table" or type(data.items) ~= "table" then return "no feed data installed" end
  if data.v ~= FORMAT_VERSION then return "unsupported feed format " .. tostring(data.v) end
  if not context.auctionator then return "Auctionator is not loaded or its internals changed" end
  if context.faction ~= data.faction then return "the feed is for " .. tostring(data.faction) .. " characters" end
  if context.ruleset ~= data.ruleset then return "the feed is for " .. tostring(data.ruleset) .. " realms" end
  return nil
end

--- Returns nil when the snapshot should be applied, else the reason it is skipped.
function ns.SkipReason(data, context)
  local gap = ns.CoverageGap(data, context)
  if gap then return gap end
  if (context.applied or 0) >= data.snapshot then return "this snapshot is already applied" end
  if (context.lastScan or 0) >= data.snapshot then return "your last in-game scan is newer than the snapshot" end
  return nil
end

--- Builds ProcessScan input: base item keys, plus Auctionator's "gr:<item>:<suffix>" keys for
--- bonus IDs it knows as random suffixes. Unknown bonus IDs only count toward the base key.
function ns.BuildScan(items, suffixIndexOf)
  local info, count = {}, 0
  local function Add(key, price, available)
    local existing = info[key]
    if existing then
      existing[1].price = math.min(existing[1].price, price)
      existing[1].available = existing[1].available + available
    else
      info[key] = { { price = price, available = available } }
      count = count + 1
    end
  end
  for itemID, entry in pairs(items) do
    Add(tostring(itemID), entry[1], entry[2])
    if type(entry[3]) == "table" then
      for bonusID, variant in pairs(entry[3]) do
        local index = suffixIndexOf[bonusID]
        if index then Add("gr:" .. itemID .. ":" .. index, variant[1], variant[2]) end
      end
    end
  end
  return info, count
end

local function CoverageContext(A)
  local context = { auctionator = A ~= nil, faction = UnitFactionGroup("player") }
  if A then
    local okRuleset, ruleset = pcall(A.Variables.GetRegionalRulesetName)
    context.ruleset = okRuleset and ruleset or nil
  end
  return context
end

local function Context(A)
  local db = _G.AuctionPriceFeedDB
  local context = CoverageContext(A)
  if A then
    local okRoot, root = pcall(A.Variables.GetConnectedRealmRoot)
    context.root = okRoot and root or nil
    context.lastScan = LastInGameScan(A)
    context.applied = context.root and db.applied[context.root] or 0
  end
  return context
end

function ns.Run()
  _G.AuctionPriceFeedDB = type(_G.AuctionPriceFeedDB) == "table" and _G.AuctionPriceFeedDB or {}
  local db = _G.AuctionPriceFeedDB
  db.applied = type(db.applied) == "table" and db.applied or {}

  local data, A = _G.AuctionPriceFeedData, Auctionator()
  local context = Context(A)
  ns.status = { snapshot = type(data) == "table" and data.snapshot or nil, house = type(data) == "table" and data.house or nil }
  local reason = ns.SkipReason(data, context)
  if not reason and not context.root then reason = "Auctionator did not report a price database" end
  if reason then
    ns.status.reason = reason
    return false
  end

  local suffixes = type(A.Utilities) == "table" and type(A.Utilities.SuffixBonusIDs) == "table" and A.Utilities.SuffixBonusIDs or {}
  local info, count = ns.BuildScan(data.items, suffixes)
  ns.status.reason = "applying"
  A.Database:ProcessScan(info, function()
    db.applied[context.root] = data.snapshot
    ns.status.reason = nil
    ns.status.keys = count
  end)
  return true
end

local function Age(seconds)
  if seconds < 3600 then return math.floor(seconds / 60) .. " min" end
  if seconds < 172800 then return string.format("%.1f h", seconds / 3600) end
  return math.floor(seconds / 86400) .. " days"
end

function ns.StatusLine(now)
  local status = ns.status
  local parts = { "AuctionPriceFeed:" }
  if status.house then table.insert(parts, "house " .. status.house .. ",") end
  if status.snapshot then table.insert(parts, "snapshot " .. Age(math.max(0, now - status.snapshot)) .. " old,") end
  if status.reason then
    table.insert(parts, "not applied: " .. status.reason)
  else
    table.insert(parts, "applied " .. tostring(status.keys) .. " prices")
  end
  return table.concat(parts, " ")
end

--- OverlapSettingsGuard keeps Auctionator's autoscan off only where this returns nil: other
--- markets still need Auctionator's own scan.
AuctionPriceFeedAPI = {
  CoverageGap = function() return ns.CoverageGap(_G.AuctionPriceFeedData, CoverageContext(Auctionator())) end,
}

local frame = CreateFrame("Frame")
frame:RegisterEvent("PLAYER_LOGIN")
frame:SetScript("OnEvent", function() ns.Run() end)

SLASH_AUCTIONPRICEFEED1 = "/apf"
SlashCmdList.AUCTIONPRICEFEED = function()
  print(ns.StatusLine(time()))
end
