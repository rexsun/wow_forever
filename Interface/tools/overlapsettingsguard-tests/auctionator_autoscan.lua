return function(test, eq, ok, Stubs, CurrentLoaded, StatusOf, ChatContains)
  local ID = "auctionator.autoscan"

  local function Loaded()
    local loaded = CurrentLoaded()
    loaded.Auctionator = true
    loaded.AuctionPriceFeed = true
    return loaded
  end

  local function ReadFile(path)
    local file = assert(io.open(path, "rb"))
    local text = file:read("*a")
    file:close()
    return text
  end

  -- Mirrors Auctionator's Get/Set: the per-character table wins when it exists.
  local function BuildAuctionator(world, account, character)
    world.account, world.character = account, character
    _G.AUCTIONATOR_CONFIG = account
    _G.AUCTIONATOR_CHARACTER_CONFIG = character
    local config = { Options = { AUTOSCAN = "autoscan_2" } }
    function config.Get(name)
      return (_G.AUCTIONATOR_CHARACTER_CONFIG or _G.AUCTIONATOR_CONFIG)[name]
    end
    function config.Set(name, value)
      (_G.AUCTIONATOR_CHARACTER_CONFIG or _G.AUCTIONATOR_CONFIG)[name] = value
    end
    _G.Auctionator = { Config = config }
  end

  local function Fresh(options)
    options = options or {}
    return Stubs.Fresh(ADDON_ROOT, {
      loaded = options.loaded or Loaded(),
      beforeGuard = function(world)
        BuildAuctionator(world, options.account or { autoscan_2 = true }, options.character)
        if options.api ~= false then
          _G.AuctionPriceFeedAPI = { CoverageGap = function() return options.gap end }
        else
          _G.AuctionPriceFeedAPI = nil
        end
      end,
    })
  end

  test("Auctionator autoscan rule needs Auctionator and the price feed and runs after login", function()
    local w = Fresh()
    local rule
    for _, candidate in ipairs(w.ns.policy) do
      if candidate.id == ID then rule = candidate end
    end
    ok(rule, ID)
    eq(rule.when[1], "Auctionator")
    eq(rule.when[2], "AuctionPriceFeed")
    eq(rule.early, nil, "autoscan is read only when the auction house opens")
    ok(rule.reason:find("Post button", 1, true), "names the blocked Post button")
    ok(rule.reason:find("closed first", 1, true), "names the lost partial scan")
    ok(rule.reason:find("searched", 1, true), "names the lost search price")
    ok(rule.reason:find("hourly Battle.net price snapshot", 1, true), "names the price feed")
  end)

  test("Auctionator autoscan is switched off where the feed covers the market", function()
    local w = Fresh()
    w.Login()
    eq(w.account.autoscan_2, false)
    ok(ChatContains(w, "Auctionator: Automatic full scan"), "explained in chat")
    ok(not ChatContains(w, "/reload"), "no reload")
    eq(StatusOf(w.ns.Check(), ID), "off")
    Auctionator.Config.Set("autoscan_2", true)
    w.RunTimers()
    eq(w.account.autoscan_2, false, "switching it back on is caught")
  end)

  test("Auctionator autoscan follows its per-character config", function()
    local w = Fresh({ character = { autoscan_2 = true } })
    w.Login()
    eq(w.character.autoscan_2, false, "character config")
    eq(w.account.autoscan_2, true, "account config untouched")
  end)

  test("Auctionator autoscan stays on for markets the feed does not cover", function()
    local w = Fresh({ gap = "the feed is for Horde characters" })
    w.Login()
    eq(w.account.autoscan_2, true)
    local status, detail = StatusOf(w.ns.Check(), ID)
    eq(status, "inactive")
    eq(detail, "the feed is for Horde characters")
  end)

  test("Auctionator autoscan stays on without the price feed", function()
    local loaded = Loaded()
    loaded.AuctionPriceFeed = nil
    local w = Fresh({ loaded = loaded })
    w.Login()
    eq(w.account.autoscan_2, true)
    eq(StatusOf(w.ns.Check(), ID), "inactive")
  end)

  test("Auctionator autoscan reports a missing coverage check or config instead of writing", function()
    local w = Fresh({ api = false })
    w.Login()
    local status, detail = StatusOf(w.ns.Check(), ID)
    eq(status, "blocked")
    eq(detail, "AuctionPriceFeed publishes no coverage check")
    eq(w.account.autoscan_2, true, "nothing written")
    local renamed = Fresh()
    Auctionator.Config.Options = {}
    renamed.Login()
    eq(StatusOf(renamed.ns.Check(), ID), "blocked")
    eq(renamed.account.autoscan_2, true, "nothing written")
  end)

  test("a failing applies() blocks the rule", function()
    local w = Fresh()
    _G.AuctionPriceFeedAPI = { CoverageGap = function() error("boom") end }
    w.Login()
    eq(StatusOf(w.ns.Check(), ID), "blocked")
    eq(w.account.autoscan_2, true, "nothing written")
  end)

  test("Auctionator's autoscan option and the feed's coverage API exist in the installed source", function()
    local addons = ADDON_ROOT .. "../"
    local options = ReadFile(addons .. "Auctionator/Source_ModernAH/Config/Main.lua")
    ok(options:find('Auctionator.Config.Options.AUTOSCAN = "autoscan_2"', 1, true), "Auctionator names the option")
    local config = ReadFile(addons .. "Auctionator/Source/Config/Main.lua")
    ok(config:find("function Auctionator.Config.Set(name, value)", 1, true), "Auctionator publishes Config.Set")
    ok(config:find("function Auctionator.Config.Get(name)", 1, true), "Auctionator publishes Config.Get")
    local feed = ReadFile(addons .. "AuctionPriceFeed/Core.lua")
    ok(feed:find("AuctionPriceFeedAPI = {", 1, true), "the feed publishes its API")
    ok(feed:find("CoverageGap = function()", 1, true), "the feed publishes CoverageGap")
  end)
end
