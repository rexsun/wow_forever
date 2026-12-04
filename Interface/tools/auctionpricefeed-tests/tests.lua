local report = print
local failures, passed = 0, 0

local function test(name, fn)
  local ok, err = pcall(fn)
  if ok then
    passed = passed + 1
  else
    failures = failures + 1
    report("FAIL " .. name .. ": " .. tostring(err))
  end
end

local function eq(actual, expected, label)
  if actual ~= expected then
    error((label or "value") .. ": expected " .. tostring(expected) .. ", got " .. tostring(actual), 2)
  end
end

local function LoadData(source)
  _G.AuctionPriceFeedData = nil
  assert(loadstring(source))()
  return _G.AuctionPriceFeedData
end

-- A fresh client: stub WoW globals, a stub Auctionator, then Core.lua as the addon loads it.
local function Fresh(options)
  options = options or {}
  local world = { printed = {}, scans = {} }
  _G.print = function(text) table.insert(world.printed, text) end
  _G.time = function() return options.now or 5000 end
  _G.UnitFactionGroup = function() return options.faction or "Horde" end
  _G.SlashCmdList = {}
  _G.CreateFrame = function()
    local frame = { events = {} }
    function frame:RegisterEvent(event) self.events[event] = true end
    function frame:SetScript(_, fn) self.onEvent = fn end
    world.frame = frame
    return frame
  end
  _G.AuctionPriceFeedDB = options.db
  if options.auctionator ~= false then
    _G.Auctionator = {
      SavedState = options.savedState or {},
      Utilities = { SuffixBonusIDs = { [12688] = 1, [12730] = 43 } },
      Variables = {
        GetRegionalRulesetName = function() return options.ruleset or "PvE" end,
        GetConnectedRealmRoot = function() return options.root or "Realm Horde" end,
      },
      Database = {
        ProcessScan = function(_, info, callback)
          table.insert(world.scans, info)
          if not options.holdScan then callback(0) end
          world.finish = callback
        end,
      },
    }
  else
    _G.Auctionator = nil
  end
  world.ns = {}
  assert(loadfile(CORE_PATH))("AuctionPriceFeed", world.ns)
  return world
end

local function Login(world)
  world.frame.onEvent(world.frame, "PLAYER_LOGIN")
end

test("generated sample loads and carries its metadata", function()
  local data = LoadData(SAMPLE_LUA)
  eq(data.v, 1, "format")
  eq(data.house, 114, "house")
  eq(data.faction, "Horde", "faction")
  eq(data.ruleset, "PvE", "ruleset")
  eq(data.snapshot, 1000, "snapshot")
  eq(data.items[2447][1], 55, "price")
  eq(data.items[7454][3][12730][1], 6000, "suffix price")
end)

test("20,000 generated items load in Lua 5.1", function()
  local data = LoadData(LARGE_LUA)
  eq(data.count, 20000, "count")
  eq(data.items[20000][1], 140001, "last item")
end)

test("login applies base and suffix keys once", function()
  LoadData(SAMPLE_LUA)
  local w = Fresh()
  Login(w)
  eq(#w.scans, 1, "scans")
  local info = w.scans[1]
  eq(info["2447"][1].price, 55, "base price")
  eq(info["2447"][1].available, 8, "available")
  eq(info["7454"][1].price, 6000, "gear base")
  eq(info["gr:7454:43"][1].price, 6000, "suffix 12730")
  eq(info["gr:7454:1"][1].price, 9000, "suffix 12688")
  eq(info["gr:7454:99999"], nil, "unknown bonus")
  eq(AuctionPriceFeedDB.applied["Realm Horde"], 1000, "recorded")
  Login(w)
  eq(#w.scans, 1, "second login skips the applied snapshot")
end)

test("nothing is recorded until Auctionator finishes writing", function()
  LoadData(SAMPLE_LUA)
  local w = Fresh({ holdScan = true })
  Login(w)
  eq(AuctionPriceFeedDB.applied["Realm Horde"], nil, "pending")
  w.finish(2)
  eq(AuctionPriceFeedDB.applied["Realm Horde"], 1000, "after callback")
end)

test("a new snapshot is applied again", function()
  LoadData(SAMPLE_LUA)
  local w = Fresh({ db = { applied = { ["Realm Horde"] = 999 } } })
  Login(w)
  eq(#w.scans, 1, "scans")
end)

test("other factions and rulesets are left alone", function()
  LoadData(SAMPLE_LUA)
  local alliance = Fresh({ faction = "Alliance" })
  Login(alliance)
  eq(#alliance.scans, 0, "alliance")
  eq(alliance.ns.status.reason, "the feed is for Horde characters", "alliance reason")
  local pvp = Fresh({ ruleset = "PvP" })
  Login(pvp)
  eq(#pvp.scans, 0, "pvp")
  eq(pvp.ns.status.reason, "the feed is for PvE realms", "pvp reason")
end)

test("a newer in-game full scan wins", function()
  LoadData(SAMPLE_LUA)
  local w = Fresh({ savedState = { TimeOfLastBrowseScan = 1000 } })
  Login(w)
  eq(#w.scans, 0, "scans")
  eq(w.ns.status.reason, "your last in-game scan is newer than the snapshot", "reason")
  local older = Fresh({ savedState = { TimeOfLastReplicateScan = 999 } })
  Login(older)
  eq(#older.scans, 1, "older scan")
end)

test("missing Auctionator or data does nothing", function()
  LoadData(SAMPLE_LUA)
  local w = Fresh({ auctionator = false })
  Login(w)
  eq(w.ns.status.reason, "Auctionator is not loaded or its internals changed", "reason")
  _G.AuctionPriceFeedData = nil
  local empty = Fresh()
  Login(empty)
  eq(#empty.scans, 0, "no data")
  eq(empty.ns.status.reason, "no feed data installed", "reason")
end)

test("the coverage API names only the feed's market and ignores applied state", function()
  LoadData(SAMPLE_LUA)
  local w = Fresh({ savedState = { TimeOfLastBrowseScan = 5000 } })
  eq(AuctionPriceFeedAPI.CoverageGap(), nil, "covered before login and after a newer scan")
  Login(w)
  eq(AuctionPriceFeedAPI.CoverageGap(), nil, "covered after login")
  Fresh({ faction = "Alliance" })
  eq(AuctionPriceFeedAPI.CoverageGap(), "the feed is for Horde characters", "alliance")
  Fresh({ ruleset = "PvP" })
  eq(AuctionPriceFeedAPI.CoverageGap(), "the feed is for PvE realms", "pvp")
  Fresh({ auctionator = false })
  eq(AuctionPriceFeedAPI.CoverageGap(), "Auctionator is not loaded or its internals changed", "no auctionator")
  _G.AuctionPriceFeedData = nil
  Fresh()
  eq(AuctionPriceFeedAPI.CoverageGap(), "no feed data installed", "no data")
end)

test("login prints nothing; /apf reports status", function()
  LoadData(SAMPLE_LUA)
  local w = Fresh({ now = 1000 + 1800 })
  Login(w)
  eq(#w.printed, 0, "silent login")
  SlashCmdList.AUCTIONPRICEFEED("")
  eq(w.printed[1], "AuctionPriceFeed: house 114, snapshot 30 min old, applied 4 prices", "status")
  local skipped = Fresh({ faction = "Alliance", now = 1000 + 7200 })
  Login(skipped)
  SlashCmdList.AUCTIONPRICEFEED("")
  eq(skipped.printed[1], "AuctionPriceFeed: house 114, snapshot 2.0 h old, not applied: the feed is for Horde characters", "skipped")
end)

report(string.format("%d passed, %d failed", passed, failures))
return failures
