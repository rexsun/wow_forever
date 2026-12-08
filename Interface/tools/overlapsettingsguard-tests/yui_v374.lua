return function(test, eq, ok, Stubs, CurrentLoaded, StatusOf, ChatContains)
  local CONFIG, FIELD = "ProfessionAssistant_Config", "showDisenchantValue"
  local FLIGHT, CROSSING = "travel.flight", "travel.crossing"

  local function Loaded()
    local loaded = CurrentLoaded()
    loaded.Auctionator, loaded.MapUtils = true, true
    return loaded
  end

  local function ReadFile(path)
    local file = assert(io.open(path, "rb"))
    local text = file:read("*a")
    file:close()
    return text
  end

  local function Rule(w, id)
    for _, rule in ipairs(w.ns.policy) do
      if rule.id == id then return rule end
    end
  end

  -- Mirrors v374: ProfessionAssistant_Config fills showDisenchantValue = true when unset, and
  -- Tooltip.Configure(feature, prices, details) installs or removes the price line at once.
  local function BuildDisenchant(activeValue)
    local live = { Components = { [CONFIG] = { [FIELD] = activeValue, themeStyle = "dark" } } }
    local other = { Components = { [CONFIG] = { [FIELD] = true } } }
    local unset = { Components = {} }
    local empty = {}
    local state = { enabled = true, details = true, prices = activeValue ~= false }
    local calls = {}
    local tooltip = {}
    function tooltip.GetStats()
      return { enabled = state.enabled, details = state.details, prices = state.prices, installed = true }
    end
    function tooltip.Configure(feature, prices, details)
      calls[#calls + 1] = { feature = feature, prices = prices, details = details }
      state.prices = feature == true and prices ~= false
      state.details = feature == true and details == true
      state.enabled = state.prices or state.details
    end
    local components = { features = { ProfessionAssistant = { product = "suite", default = true } } }
    function components:GetStore() return live.Components end
    YUI = { DB = { GetProfile = function() return live end }, Components = components,
      ProfessionAssistantTooltip = tooltip,
      YMap = { Markers = { GetConfig = function() return { serviceFilters = {} } end } } }
    YUI_DB = { profiles = { Default = live, Other = other, Unset = unset, Empty = empty } }
    return live, other, unset, empty, calls, state
  end

  local function BuildMarkers(activeFilters)
    local live = { YMap = { markers = { serviceFilters = activeFilters or {} } } }
    local other = { YMap = { markers = { serviceFilters = { [CROSSING] = true, ["service.bank"] = false } } } }
    local noMarkers = { YMap = {} }
    YUI = {
      DB = { GetProfile = function() return live end },
      YMap = { Markers = { GetConfig = function() return live.YMap.markers end } },
    }
    YUI_DB = { profiles = { Default = live, Other = other, Empty = noMarkers } }
    return live, other, noMarkers
  end

  test("YUI v374 rules name their owners and run after login", function()
    local w = Stubs.Fresh(ADDON_ROOT, { loaded = Loaded() })
    local value = Rule(w, "yui.disenchantvalue")
    ok(value, "yui.disenchantvalue")
    eq(value.when[1], "YUI")
    eq(value.when[2], "Auctionator")
    eq(value.early, nil, "the tooltip is configured when YUI's module enables")
    local crossing = Rule(w, "yui.crossingmarkers")
    ok(crossing, "yui.crossingmarkers")
    eq(crossing.when[1], "YUI")
    eq(crossing.when[2], "MapUtils")
  end)

  test("YUI disenchant value is off in every profile and the price line goes at once", function()
    local w = Stubs.Fresh(ADDON_ROOT, { loaded = Loaded() })
    local live, other, unset, empty, calls, state = BuildDisenchant(nil)
    w.Login()
    eq(live.Components[CONFIG][FIELD], false, "unset reads as YUI's default on")
    eq(live.Components[CONFIG].themeStyle, "dark", "other assistant settings kept")
    eq(other.Components[CONFIG][FIELD], false)
    eq(unset.Components[CONFIG][FIELD], false, "a profile without assistant settings defaults on")
    eq(empty.Components, nil, "profiles without components are not created")
    eq(#calls, 1, "the tooltip is reconfigured once")
    eq(calls[1].feature, true)
    eq(calls[1].prices, false, "prices off")
    eq(calls[1].details, true, "the material breakdown is kept")
    eq(state.prices, false)
    ok(ChatContains(w, "Other"), "other profile named in chat")
    ok(not ChatContains(w, "/reload"), "no reload")
    eq(StatusOf(w.ns.Check(), "yui.disenchantvalue"), "off")
    live.Components[CONFIG][FIELD] = true
    YUI.ProfessionAssistantTooltip.Configure(true, true, true)
    w.RunTimers()
    eq(live.Components[CONFIG][FIELD], false, "switching it back on in YUI is caught")
    eq(state.prices, false)
  end)

  test("YUI disenchant value stays on without Auctionator", function()
    local loaded = Loaded()
    loaded.Auctionator = nil
    local w = Stubs.Fresh(ADDON_ROOT, { loaded = loaded })
    local live, _, _, _, calls = BuildDisenchant(true)
    w.Login()
    eq(live.Components[CONFIG][FIELD], true)
    eq(#calls, 0)
    eq(StatusOf(w.ns.Check(), "yui.disenchantvalue"), "inactive")
  end)

  test("YUI disenchant value reports a missing tooltip API instead of writing", function()
    local w = Stubs.Fresh(ADDON_ROOT, { loaded = Loaded() })
    local live = BuildDisenchant(true)
    YUI.ProfessionAssistantTooltip = nil
    w.Login()
    eq(StatusOf(w.ns.Check(), "yui.disenchantvalue"), "blocked")
    eq(live.Components[CONFIG][FIELD], true, "nothing written")
  end)

  test("YUI's disenchant value and Auctionator's disenchant line exist in the installed source", function()
    local addons = ADDON_ROOT .. "../"
    local pa = addons .. "YUI/Components/ProfessionAssistant/"
    ok(ReadFile(pa .. "!load.xml"):find('<Script file="DisenchantTooltip.lua"/>', 1, true), "YUI loads the tooltip")
    local main = ReadFile(pa .. "ProfessionAssistant.lua")
    ok(main:find("local DEFAULTS = { themeStyle = \"auto\", bagnonEntry = true, showDisenchantValue = true }", 1, true),
      "the value line is on by default")
    ok(main:find('Components:EnsureConfig("ProfessionAssistant_Config", DEFAULTS, PRODUCT)', 1, true),
      "settings live in the Components store")
    ok(main:find("Tooltip.Configure(active, GetConfig().showDisenchantValue, active and API.HasEnchanting())", 1, true),
      "YUI passes the switch to the tooltip")
    local tip = ReadFile(pa .. "DisenchantTooltip.lua")
    ok(tip:find("local nextPrices = featureEnabled == true and pricesEnabled ~= false", 1, true), "prices follow the switch")
    ok(tip:find("if showPrices then InstallPriceAnchor() else Anchor.Detach() end", 1, true),
      "switching prices off removes the Auctionator hook")
    ok(tip:find("details = showDetails, prices = showPrices", 1, true), "GetStats reports both parts")
    ok(tip:find("YUI.ProfessionAssistantTooltip = Tooltip", 1, true), "YUI publishes the tooltip API")
    ok(ReadFile(pa .. "DisenchantValue.lua"):find("api.GetAuctionPriceByItemID", 1, true), "YUI prices from Auctionator")
    local auctionator = ReadFile(addons .. "Auctionator/Source/Tooltips/Main.lua")
    ok(auctionator:find("function Auctionator.Tooltip.AddDisenchantTip (", 1, true), "Auctionator adds its disenchant line")
  end)

  test("YUI zone-crossing markers are off in every profile; flight and other filters are kept", function()
    local w = Stubs.Fresh(ADDON_ROOT, { loaded = Loaded() })
    local live, other, noMarkers = BuildMarkers({ ["service.bank"] = true })
    w.Login()
    eq(live.YMap.markers.serviceFilters[CROSSING], false)
    eq(live.YMap.markers.serviceFilters[FLIGHT], false, "flight markers stay guarded")
    eq(live.YMap.markers.serviceFilters["service.bank"], true, "active filter kept")
    eq(other.YMap.markers.serviceFilters[CROSSING], false)
    eq(other.YMap.markers.serviceFilters["service.bank"], false, "stored filter kept")
    eq(noMarkers.YMap.markers, nil, "profiles without markers are not created")
    eq(StatusOf(w.ns.Check(), "yui.crossingmarkers"), "off")
    live.YMap.markers.serviceFilters[CROSSING] = nil
    w.Tick()
    eq(live.YMap.markers.serviceFilters[CROSSING], false, "filter reset is caught")
  end)

  test("YUI zone-crossing markers stay on without MapUtils", function()
    local loaded = Loaded()
    loaded.MapUtils = nil
    local w = Stubs.Fresh(ADDON_ROOT, { loaded = loaded })
    local live = BuildMarkers({})
    w.Login()
    eq(live.YMap.markers.serviceFilters[CROSSING], nil)
    eq(StatusOf(w.ns.Check(), "yui.crossingmarkers"), "inactive")
  end)

  test("YUI zone-crossing markers and MapUtils zone crossings exist in the installed source", function()
    local addons = ADDON_ROOT .. "../"
    local markers = addons .. "YUI/Products/YMap/Markers/"
    ok(ReadFile(markers .. "MapDataShared.lua"):find('Data.types["travel.crossing"] =', 1, true), "YUI has the crossing type")
    ok(ReadFile(markers .. "MapData_Forever.lua"):find('"travel.crossing"', 1, true), "Forever data has crossings")
    ok(ReadFile(markers .. "MapEnhancement.lua"):find("config.serviceFilters[source.typeID] ~= false", 1, true),
      "YUI filters by marker type")
    ok(ReadFile(addons .. "MapUtils/libs/D4Lib/D4ZoneCrossings.lua"):find("function D4:GetZoneCrossings(uiMapID)", 1, true),
      "MapUtils draws zone crossings")
    ok(ReadFile(addons .. "MapUtils/settings.lua"):find('MakeModuleEntry("ZONECROSSINGS"', 1, true),
      "MapUtils has its own crossing module")
  end)
end
