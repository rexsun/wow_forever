return function(test, eq, ok, Stubs, CurrentLoaded, StatusOf, ChatContains)
  local GUARDED = {
    { id = "mu.worldmapmove", field = "WORLDMAPMOVE" },
    { id = "mu.worldmapscale", field = "WORLDMAPSCALE" },
    { id = "mu.worldmapfade", field = "WORLDMAPFADE" },
    { id = "mu.pierpins", field = "WORLDMAPPINS_ENABLED" },
    { id = "mu.friendshare", field = "FRIENDMEMBERSHARE" },
    { id = "mu.friendpins", field = "FRIENDMEMBERPINS_ENABLED" },
    -- 1.10.14: the same traffic to the online members of your character communities.
    { id = "mu.communityshare", field = "COMMUNITYMEMBERSHARE" },
    { id = "mu.communitypins", field = "COMMUNITYMEMBERPINS_ENABLED" },
    { id = "mu.instancegrouppos", field = "INSTANCEGROUPPOS" },
    -- 1.10.0: open-world rare alerts default off, so a missing value is left missing.
    { id = "mu.rarealertworld", field = "RAREALERT_WORLD", owner = "GearInsight_Forever", defaultOff = true },
    -- 1.10.1: quest icons on enemy nameplates, which EllesmereUI owns and already marks.
    { id = "mu.questnameplates", field = "QUESTNAMEPLATES", owner = "EllesmereUINameplates" },
    -- 1.10.81: the module switch covers the world map, the minimap and the map-icons bar.
    { id = "mu.npcservices", field = "MOD_NPCSERVICES" },
    -- 1.10.90: MapUtils switches the bar on for every profile that has no value yet.
    { id = "mu.searchwidget", field = "SEARCHWIDGET" },
  }
  local FLIGHT = "travel.flight"

  local function Loaded()
    local loaded = CurrentLoaded()
    loaded.MapUtils = true
    loaded.WaypointUI = true
    return loaded
  end

  local function Saved(values)
    return function() MAUTTAB = values end
  end

  local function ReadFile(path)
    local file = assert(io.open(path, "rb"))
    local text = file:read("*a")
    file:close()
    return text
  end

  local function BuildYUI(activeFilters)
    local live = { YMap = { markers = { serviceFilters = activeFilters or {} } } }
    local other = { YMap = { markers = { serviceFilters = { [FLIGHT] = true, ["service.bank"] = false } } } }
    local noMarkers = { YMap = {} }
    YUI = {
      DB = { GetProfile = function() return live end },
      YMap = { Markers = { GetConfig = function() return live.YMap.markers end } },
    }
    YUI_DB = { profiles = { Default = live, Other = other, Empty = noMarkers } }
    return live, other, noMarkers
  end

  local function BuildRevealYUI(activeEnabled)
    local live = { YMap = { worldMap = { reveal = { enabled = activeEnabled, tint = true } } } }
    local other = { YMap = { worldMap = { reveal = { enabled = true, tint = false } } } }
    local noReveal = { YMap = { worldMap = {} } }
    local empty = { YMap = {} }
    local reveal = { disabled = 0 }
    function reveal:Disable() self.disabled = self.disabled + 1 end
    local map = { MapReveal = reveal, Markers = { GetConfig = function() return { serviceFilters = {} } end } }
    function map:GetDB() return live.YMap end
    YUI = { DB = { GetProfile = function() return live end }, YMap = map }
    YUI_DB = { profiles = { Default = live, Other = other, NoReveal = noReveal, Empty = empty } }
    return live, other, noReveal, empty, reveal
  end

  test("MapUtils rules need both addons and are applied before login", function()
    local w = Stubs.Fresh(ADDON_ROOT, { loaded = Loaded() })
    local ids = {}
    for _, rule in ipairs(w.ns.policy) do ids[rule.id] = rule end
    for _, setting in ipairs(GUARDED) do
      local rule = ids[setting.id]
      ok(rule, setting.id)
      eq(rule.when[1], "MapUtils", setting.id)
      eq(rule.when[2], setting.owner or "YUI", setting.id)
      eq(rule.early, true, setting.id .. " runs before login")
    end
    eq(ids["yui.flightmarkers"].when[2], "MapUtils")
    eq(ids["yui.mapreveal"].when[2], "MapUtils")
    eq(ids["euife.zonelevels"].when[2], "MapUtils")
    eq(ids["mu.mapreveal"], nil, "MapUtils keeps its reveal")
  end)

  test("MapUtils is the only reveal that can draw under One Map", function()
    local addons = ADDON_ROOT .. "../"
    local detail = ReadFile(addons .. "MapUtils/zonedetail.lua")
    ok(detail:find('EnumeratePinsByTemplate("MapExplorationPinTemplate")', 1, true), "One Map hides the exploration pin")
    ok(detail:find("pin:SetShown(not hide)", 1, true), "One Map toggles the exploration pin")
    ok(detail:find("MapUtils:GetRevealTint(mapID)", 1, true), "One Map art asks for the reveal tint")
    local reveal = ReadFile(addons .. "MapUtils/reveal.lua")
    ok(reveal:find('MAUTTAB["REVEALMAP"] == false', 1, true), "MapUtils reads its reveal switch")
    local yui = ReadFile(addons .. "YUI/Products/YMap/MapReveal.lua")
    ok(yui:find('TEMPLATE = "MapExplorationPinTemplate"', 1, true), "YUI draws on the exploration pin")
    ok(yui:find("config.enabled and db.worldMap.enabled", 1, true), "YUI reads its reveal switch")
    ok(yui:find("function Reveal:Disable()", 1, true), "YUI publishes Disable")
  end)

  test("YUI reveal is off in every profile and other reveal settings are kept", function()
    local w = Stubs.Fresh(ADDON_ROOT, { loaded = Loaded() })
    local live, other, noReveal, empty, reveal = BuildRevealYUI(true)
    w.Login()
    eq(live.YMap.worldMap.reveal.enabled, false)
    eq(live.YMap.worldMap.reveal.tint, true, "tint kept")
    eq(other.YMap.worldMap.reveal.enabled, false)
    eq(other.YMap.worldMap.reveal.tint, false, "stored tint kept")
    eq(noReveal.YMap.worldMap.reveal.enabled, false, "a missing reveal table reads as on")
    eq(empty.YMap.worldMap, nil, "profiles without a world map are not created")
    ok(reveal.disabled > 0, "drawn textures are released at once")
    ok(ChatContains(w, "Other"), "other profile named in chat")
    ok(not ChatContains(w, "/reload"), "no reload")
    eq(StatusOf(w.ns.Check(), "yui.mapreveal"), "off")
    live.YMap.worldMap.reveal.enabled = true
    w.Tick()
    eq(live.YMap.worldMap.reveal.enabled, false, "turning it back on is caught")
  end)

  test("YUI reveal stays on without MapUtils", function()
    local loaded = Loaded()
    loaded.MapUtils = nil
    local w = Stubs.Fresh(ADDON_ROOT, { loaded = loaded })
    local live, _, _, _, reveal = BuildRevealYUI(true)
    w.Login()
    eq(live.YMap.worldMap.reveal.enabled, true)
    eq(reveal.disabled, 0)
    eq(StatusOf(w.ns.Check(), "yui.mapreveal"), "inactive")
  end)

  test("YUI reveal reports a missing API instead of writing", function()
    local w = Stubs.Fresh(ADDON_ROOT, { loaded = Loaded() })
    local live = BuildRevealYUI(true)
    YUI.YMap.MapReveal = nil
    w.Login()
    eq(StatusOf(w.ns.Check(), "yui.mapreveal"), "blocked")
    eq(live.YMap.worldMap.reveal.enabled, true, "nothing written")
  end)

  test("guarded MapUtils keys and YUI's flight filter exist in the installed source", function()
    local addons = ADDON_ROOT .. "../"
    local settings = ReadFile(addons .. "MapUtils/settings.lua")
    local mapframe = ReadFile(addons .. "MapUtils/mapframe.lua")
    for _, setting in ipairs(GUARDED) do
      if setting.id ~= "mu.pierpins" and setting.id ~= "mu.friendpins" and setting.id ~= "mu.communitypins"
        and setting.id ~= "mu.npcservices" then
        ok(settings:find('"' .. setting.field .. '"', 1, true), setting.field .. " in MapUtils settings")
      end
    end
    -- 1.7.x: WORLDMAPPINS only covers zone maps; the category switch covers every map.
    local visibility = ReadFile(addons .. "MapUtils/pinvisibility.lua")
    local pins = ReadFile(addons .. "MapUtils/pins.lua")
    ok(settings:find('%["key"%] = "WORLDMAPPINS",\r?\n%s*%["mod"%] = "PIERS",'), "pier category in MapUtils settings")
    ok(settings:find('AddCheckbox(key .. "_ENABLED", true', 1, true), "category switch defaults on")
    -- 1.9.11 reads MAUTTAB directly and caches the key name.
    ok(visibility:find('ek = key .. "_ENABLED"', 1, true) and visibility:find("local db = MAUTTAB", 1, true)
      and visibility:find("return db[ek] ~= false", 1, true), "category switch reads MAUTTAB")
    ok(visibility:find("if not MapUtils:IsPinCategoryEnabled(key) then return false end", 1, true),
      "category switch hides pins on every map")
    ok(pins:find('if worldMap then return MapUtils:IsPinShownOnMap("WORLDMAPPINS", true) end', 1, true),
      "world map piers use the category switch")
    ok(mapframe:find('IsEnabled("WORLDMAPMOVE")', 1, true), "MapUtils reads the move switch")
    ok(mapframe:find('IsEnabled("WORLDMAPSCALE")', 1, true), "MapUtils reads the scale switch")
    ok(mapframe:find('MAUTTAB["WORLDMAPFADE"] ~= false', 1, true), "MapUtils reads the fade switch")
    -- 1.7.10 adds window resizing to the scale grip: with mu.worldmapscale off, YUI keeps the size too.
    ok(mapframe:find('if not ScaleEnabled() or not MAP_SIZE.CanResize() or type(size) ~= "table"', 1, true),
      "MapUtils applies a saved map size only with the scale switch on")
    ok(mapframe:find("if foreign or not ScaleEnabled%(%) or [^\n]+ then\r?\n\t\tgrip:Hide%(%)"),
      "MapUtils hides the resize grip with the scale switch off")
    local markers = ReadFile(addons .. "YUI/Products/YMap/Markers/MapEnhancement.lua")
    local data = ReadFile(addons .. "YUI/Products/YMap/Markers/MapDataShared.lua")
    ok(markers:find("config.serviceFilters[source.typeID] ~= false", 1, true), "YUI filters by marker type")
    ok(data:find('typeID == "travel.flight"', 1, true), "YUI flight groups use the guarded type")
    local zones = ReadFile(addons .. "EllesmereUIForeverEssentials/EllesmereUIForeverEssentials_ZoneLevels.lua")
    ok(zones:find("EllesmereUI._ZoneLevels", 1, true), "Forever Essentials publishes zone levels")
  end)

  -- 1.7.15 greets every online friend and Battle.net friend with hidden addon whispers while
  -- either friend switch is on, and sends map positions while sharing is on.
  test("MapUtils friend traffic stops with both guarded friend switches off", function()
    local friends = ReadFile(ADDON_ROOT .. "../MapUtils/friendmembers.lua")
    local settings = ReadFile(ADDON_ROOT .. "../MapUtils/settings.lua")
    ok(settings:find('AddPinEnabled("FRIENDMEMBERPINS"', 1, true), "friend pins are a pin category")
    ok(settings:find('MapUtils:SetPositionShareMode("FRIEND", value)', 1, true), "friend sharing is a mode since 1.10.108")
    ok(friends:find('if not MapUtils:IsPinCategoryEnabled("FRIENDMEMBERPINS") then return false end', 1, true),
      "friend pins read the category switch")
    ok(friends:find('return MapUtils:CanSharePosition("FRIEND")', 1, true), "sharing reads the mode")
    ok(friends:find('return MapUtils:IsPositionShareEnabled("FRIEND")', 1, true), "the switch reads the mode")
    ok(friends:find("return Friends.IsShown() or Friends.IsSharingEnabled()", 1, true), "active needs one switch")
    ok(friends:find("local active, shown = Friends.IsActive(), Friends.IsShown()", 1, true), "greetings need a switch")
    ok(friends:find("if not Friends.IsSharing() or next(Friends.known) == nil then return end", 1, true),
      "positions need sharing")
    ok(friends:find("if name == nil or Friends.online[name] == nil or not Friends.IsActive() then return end", 1, true),
      "replies need a switch")
    ok(friends:find("if name == nil or Friends.online[name] == nil or not Friends.IsShown() then return end", 1, true),
      "OpenMap replies need the pins")
    local _, sends = friends:gsub("Friends%.Queue%(", "")
    eq(sends, 7, "no unreviewed send site (6 sends and the definition)")
    -- 1.10.88: answers a greeting with one position message at once.
    ok(friends:find("function Friends%.SendPositionTo%(name%)\r?\n\tif not Friends%.IsSharing%(%) "), "the direct position needs sharing")
  end)

  -- 1.10.14 greets up to 50 online members of your character communities with hidden addon
  -- whispers at login and on every community event while either switch is on, and then sends
  -- your map position to those who answer while sharing is on.
  test("MapUtils community traffic stops with both guarded community switches off", function()
    local community = ReadFile(ADDON_ROOT .. "../MapUtils/communitymembers.lua")
    local settings = ReadFile(ADDON_ROOT .. "../MapUtils/settings.lua")
    ok(settings:find('AddPinEnabled("COMMUNITYMEMBERPINS"', 1, true), "community pins are a pin category")
    ok(settings:find('MapUtils:SetPositionShareMode("COMMUNITY", value)', 1, true),
      "community sharing is a mode since 1.10.108")
    ok(community:find('if not MapUtils:IsPinCategoryEnabled("COMMUNITYMEMBERPINS") then return false end', 1, true),
      "community pins read the category switch")
    ok(community:find('return MapUtils:CanSharePosition("COMMUNITY")', 1, true), "sharing reads the mode")
    ok(community:find('return MapUtils:IsPositionShareEnabled("COMMUNITY")', 1, true), "the switch reads the mode")
    ok(community:find("return Community.IsShown() or Community.IsSharingEnabled()", 1, true), "active needs one switch")
    ok(community:find("function Community%.GreetAll%(%)\r?\n\tif not Community%.IsActive%(%) then return end"),
      "greetings need a switch")
    ok(community:find("if not Community.IsSharing() or next(Community.known) == nil then return end", 1, true),
      "positions need sharing")
    ok(community:find("if name == nil or Community.online[name] == nil or not Community.IsActive() then return end", 1, true),
      "replies need a switch")
    local _, sends = community:gsub("Community%.Queue%(", "")
    eq(sends, 5, "no unreviewed send site (4 sends and the definition)")
    ok(community:find("function Community%.SendPositionTo%(name%)\r?\n\tif not Community%.IsSharing%(%) "),
      "the direct position needs sharing")
  end)

  test("MapUtils community switches are written off before login and kept with YUI absent", function()
    local w = Stubs.Fresh(ADDON_ROOT, {
      loaded = Loaded(),
      beforeGuard = Saved({ COMMUNITYMEMBERSHARE = true, COMMUNITYMEMBERPINS_ENABLED = true }),
    })
    eq(MAUTTAB.COMMUNITYMEMBERSHARE, false, "sharing off before login")
    eq(MAUTTAB.COMMUNITYMEMBERPINS_ENABLED, false, "pins off before login")
    w.Login()
    eq(StatusOf(w.ns.Check(), "mu.communityshare"), "off")
    eq(StatusOf(w.ns.Check(), "mu.communitypins"), "off")

    local loaded = Loaded()
    loaded.YUI = nil
    local saved = { COMMUNITYMEMBERSHARE = true }
    local other = Stubs.Fresh(ADDON_ROOT, { loaded = loaded, beforeGuard = Saved(saved) })
    other.Login()
    eq(saved.COMMUNITYMEMBERSHARE, true, "left on without YUI")
    eq(saved.COMMUNITYMEMBERPINS_ENABLED, nil, "nothing written without YUI")
  end)

  -- 1.10.108 replaces the sharing switches with a mode (OFF, SAFE outside PvP areas, ALWAYS) that wins
  -- over the old switch, so a rule writing only the switch would leave sharing on.
  test("MapUtils position sharing modes are off for friends and communities; the guild's is kept", function()
    local source = ReadFile(ADDON_ROOT .. "../MapUtils/guildmembers.lua"):gsub("\r\n", "\n")
    ok(source:find('FRIEND = {"FRIENDMEMBERSHAREMODE", "FRIENDMEMBERSHARE"}', 1, true), "friend mode key")
    ok(source:find('COMMUNITY = {"COMMUNITYMEMBERSHAREMODE", "COMMUNITYMEMBERSHARE"}', 1, true), "community mode key")
    ok(source:find("if rawMode ~= nil then return MapUtils:NormalizePositionShareMode(rawMode) end", 1, true),
      "a stored mode wins over the switch")
    ok(source:find('return MapUtils:GetPositionShareMode(channel) ~= "OFF"', 1, true), "only OFF stops the traffic")
    for _, mode in ipairs({ "SAFE", "ALWAYS" }) do
      -- The switch alone already reads off here: the mode must be enough to trip the rule.
      local saved = { FRIENDMEMBERSHAREMODE = mode, FRIENDMEMBERSHARE = false, COMMUNITYMEMBERSHAREMODE = mode,
        COMMUNITYMEMBERSHARE = false, GUILDMEMBERSHAREMODE = mode, GUILDMEMBERSHARE = true }
      local w = Stubs.Fresh(ADDON_ROOT, { loaded = Loaded(), beforeGuard = Saved(saved) })
      eq(saved.FRIENDMEMBERSHAREMODE, "OFF", "friends " .. mode)
      eq(saved.COMMUNITYMEMBERSHAREMODE, "OFF", "communities " .. mode)
      w.Login()
      eq(StatusOf(w.ns.Check(), "mu.friendshare"), "off")
      eq(StatusOf(w.ns.Check(), "mu.communityshare"), "off")
      saved.FRIENDMEMBERSHAREMODE, saved.FRIENDMEMBERSHARE = mode, true
      saved.COMMUNITYMEMBERSHAREMODE, saved.COMMUNITYMEMBERSHARE = mode, true
      w.Tick()
      eq(saved.FRIENDMEMBERSHAREMODE, "OFF", "choosing " .. mode .. " again is caught")
      eq(saved.FRIENDMEMBERSHARE, false, "the old switch follows")
      eq(saved.COMMUNITYMEMBERSHAREMODE, "OFF", "choosing " .. mode .. " again is caught")
      eq(saved.COMMUNITYMEMBERSHARE, false, "the old switch follows")
      eq(saved.GUILDMEMBERSHAREMODE, mode, "guild mode kept")
      eq(saved.GUILDMEMBERSHARE, true, "guild switch kept")
    end

    local fresh = Stubs.Fresh(ADDON_ROOT, { loaded = Loaded() })
    eq(MAUTTAB.FRIENDMEMBERSHAREMODE, "OFF", "first run")
    eq(MAUTTAB.COMMUNITYMEMBERSHAREMODE, "OFF", "first run")
    eq(MAUTTAB.GUILDMEMBERSHAREMODE, nil, "the guild mode is left to MapUtils")
    fresh.Login()

    local loaded = Loaded()
    loaded.YUI = nil
    local kept = { FRIENDMEMBERSHAREMODE = "SAFE", COMMUNITYMEMBERSHAREMODE = "ALWAYS" }
    local other = Stubs.Fresh(ADDON_ROOT, { loaded = loaded, beforeGuard = Saved(kept) })
    other.Login()
    eq(kept.FRIENDMEMBERSHAREMODE, "SAFE", "kept without YUI")
    eq(kept.COMMUNITYMEMBERSHAREMODE, "ALWAYS", "kept without YUI")
  end)

  -- 1.9.x shares dungeon positions with the group: a groupmate's open dungeon map sends "W:", which
  -- starts this client's flight-point scan and its "P:" position messages without a click.
  test("MapUtils group position traffic stops with INSTANCEGROUPPOS off", function()
    local addons = ADDON_ROOT .. "../MapUtils/"
    local settings = ReadFile(addons .. "settings.lua")
    local pos = ReadFile(addons .. "shared/InstanceMap/instance_pos.lua")
    local map = ReadFile(addons .. "shared/InstanceMap/instance_map.lua")
    local provider = ReadFile(addons .. "instancemap.lua")
    local plan = ReadFile(addons .. "instanceminimap.lua")
    local sharedKeys = settings:match("local SHARED_KEYS = (%b{})")
    ok(sharedKeys and sharedKeys:find('"INSTANCEGROUPPOS"', 1, true), "group position is a shared option")
    ok(settings:find('["getDB"] = function() return MAUTTAB end', 1, true), "shared options live in MAUTTAB")
    ok(settings:find('MapUtils:SetInstanceGroupPosEnabled(MapUtils:GetConfig("INSTANCEGROUPPOS", true) ~= false)', 1, true),
      "login hands the saved switch to the sharing code")
    ok(pos:find('if tag == "W:" then\r?\n\t\tif GROUP.shareEnabled == false then return end'), "requests are ignored with it off")
    ok(pos:find("if GROUP.shareEnabled == false or grp.GetChannel() == nil then", 1, true), "sharing stops with it off")
    ok(provider:find('["isGroupPosEnabled"] = function() return MapUtils:GetConfig("INSTANCEGROUPPOS", true) ~= false end', 1, true),
      "the dungeon map reads the switch")
    ok(map:find("local groupEnabled = provider.isGroupPosEnabled == nil or provider.isGroupPosEnabled()", 1, true),
      "the dungeon map asks only with it on")
    ok(plan:find('local groupEnabled = MapUtils:GetConfig("INSTANCEGROUPPOS", true) ~= false', 1, true),
      "the Minimap view asks only with it on")
    local _, sends = pos:gsub("grp%.Send%(", "")
    eq(sends, 3, "no unreviewed send site (2 sends and the definition)")
    local _, asks = pos:gsub("reg%.impl%.NotifyGroupWatch%(", "")
    eq(asks, 2, "requests go out only from the two group pin updaters")
    local _, callers = (map .. plan):gsub("UpdateInstanceGroup%a*Pins%(", "")
    eq(callers, 2, "both group pin updaters are called behind the switch")
  end)

  test("MapUtils group position is off before login with YUI and back on without it", function()
    local saved = { INSTANCEGROUPPOS = true, INSTANCEPLAYERPOS = true }
    local w = Stubs.Fresh(ADDON_ROOT, { loaded = Loaded(), beforeGuard = Saved(saved) })
    eq(saved.INSTANCEGROUPPOS, false, "written before MapUtils hands it over at login")
    eq(saved.INSTANCEPLAYERPOS, true, "own position kept")
    w.Login()
    eq(StatusOf(w.ns.Check(), "mu.instancegrouppos"), "off")
    local loaded = Loaded()
    loaded.YUI = nil
    local kept = { INSTANCEGROUPPOS = true }
    local w2 = Stubs.Fresh(ADDON_ROOT, { loaded = loaded, beforeGuard = Saved(kept) })
    w2.Login()
    eq(kept.INSTANCEGROUPPOS, true)
    eq(StatusOf(w2.ns.Check(), "mu.instancegrouppos"), "inactive")
  end)

  -- Not guarded since 0.27.0: the player position on dungeon maps is wanted even though its
  -- flight-point super-tracking moves Waypoint UI's marker while the dungeon map is open.
  test("MapUtils instance position is left alone with Waypoint UI loaded", function()
    local saved = { INSTANCEPLAYERPOS = true }
    local w = Stubs.Fresh(ADDON_ROOT, { loaded = Loaded(), beforeGuard = Saved(saved) })
    w.Login()
    w.Tick()
    eq(saved.INSTANCEPLAYERPOS, true)
    for _, rule in ipairs(w.ns.policy) do
      ok(rule.key ~= "InstancePosition", rule.id .. " does not guard INSTANCEPLAYERPOS")
    end
  end)

  test("MapUtils first run: missing saved variables are created and need no reload", function()
    local w = Stubs.Fresh(ADDON_ROOT, { loaded = Loaded() })
    for _, setting in ipairs(GUARDED) do
      if setting.defaultOff then
        eq(MAUTTAB[setting.field], nil, setting.field .. " left at its off default")
      else
        eq(MAUTTAB[setting.field], false, setting.field)
      end
    end
    w.Login()
    ok(not ChatContains(w, "/reload"), "no reload before MapUtils applied anything")
    for _, setting in ipairs(GUARDED) do eq(StatusOf(w.ns.Check(), setting.id), "off", setting.id) end
  end)

  -- 1.10.0's Rare Alert pops a window for rares; GearInsight already pops one for open-world rares
  -- (never in instances), so only MapUtils' dungeon alerts stay available beside it.
  test("MapUtils open-world rare alerts are off beside GearInsight; dungeon alerts are kept", function()
    local addons = ADDON_ROOT .. "../"
    local alert = ReadFile(addons .. "MapUtils/rarealert.lua")
    local settings = ReadFile(addons .. "MapUtils/settings.lua")
    local stub = ReadFile(addons .. "GearInsight_Forever/RareCallStub.lua")
    ok(alert:find('return MapUtils:GetConfig("RAREALERT_DUNGEON", true) == true', 1, true), "dungeon alerts read their own switch")
    ok(alert:find('return MapUtils:GetConfig("RAREALERT_WORLD", false) == true', 1, true), "open-world alerts read MAUTTAB, off by default")
    ok(settings:find('key ~= "RAREALERT_WORLD"', 1, true), "the shared default is off")
    ok(settings:find('["getDB"] = function() return MAUTTAB end', 1, true), "shared options live in MAUTTAB")
    ok(stub:find("call(IsInInstance) then return false end", 1, true), "GearInsight's popup skips instances")
    ok(stub:find("return RC.DB().on ~= false end", 1, true), "GearInsight's popup is on by default")
    local saved = { RAREALERT_WORLD = true, RAREALERT_DUNGEON = true }
    local w = Stubs.Fresh(ADDON_ROOT, { loaded = Loaded(), beforeGuard = Saved(saved) })
    eq(saved.RAREALERT_WORLD, false, "written before MapUtils reconciles shared options at login")
    eq(saved.RAREALERT_DUNGEON, true, "dungeon alerts kept")
    w.Login()
    eq(StatusOf(w.ns.Check(), "mu.rarealertworld"), "off")
    saved.RAREALERT_WORLD = true
    w.Tick()
    eq(saved.RAREALERT_WORLD, false, "switching it back on is caught")
    local loaded = Loaded()
    loaded.GearInsight_Forever = nil
    local kept = { RAREALERT_WORLD = true }
    local w2 = Stubs.Fresh(ADDON_ROOT, { loaded = loaded, beforeGuard = Saved(kept) })
    w2.Login()
    eq(kept.RAREALERT_WORLD, true, "kept without GearInsight")
    eq(StatusOf(w2.ns.Check(), "mu.rarealertworld"), "inactive")
  end)

  -- 1.10.1 draws quest icons with progress beside enemy nameplates; EllesmereUI's nameplates
  -- already show quest objective text there, and MapUtils only yields to DaylightUI. 1.10.21 makes
  -- the switch default off, but the rule stays so that switching it on is caught.
  test("MapUtils quest nameplate icons are off beside EllesmereUI nameplates", function()
    local addons = ADDON_ROOT .. "../"
    local plates = ReadFile(addons .. "MapUtils/questnameplates.lua")
    local settings = ReadFile(addons .. "MapUtils/settings.lua")
    local eui = ReadFile(addons .. "EllesmereUINameplates/EllesmereUINameplates.lua")
    ok(plates:find('MapUtils:GetConfig("QUESTNAMEPLATES", false) == true', 1, true), "the icons read MAUTTAB, off by default")
    ok(plates:find('IsAddOnActive("DaylightUI_Nameplates")', 1, true), "MapUtils yields only to DaylightUI")
    ok(not plates:find("EllesmereUI", 1, true), "MapUtils does not yield to EllesmereUI")
    ok(plates:find("NAME_PLATE_UNIT_ADDED", 1, true), "the icons attach to nameplates")
    ok(settings:find('AddCheckbox("QUESTNAMEPLATES", false', 1, true), "the switch defaults off")
    -- 1.10.29: quest-starter item icons default on, but only draw inside the switched-off icons.
    ok(settings:find('RequiresNameplates(AddCheckbox("QUESTNAMEPLATESTARTERS", true', 1, true),
      "quest-starter icons depend on the nameplate switch")
    ok(plates:find("QN.FromStarters(npcID, entries, seen)", 1, true), "quest starters join the nameplate icon entries")
    ok(eui:find("replaceQuestIconWithObjective = (EllesmereUI.IS_FOREVER == true) and true or false", 1, true),
      "EllesmereUI shows quest objective text on Forever nameplates")
    ok(eui:find("classificationHideQuest = false,", 1, true), "EllesmereUI's quest indicator is on by default")
    local saved = {}
    local w = Stubs.Fresh(ADDON_ROOT, { loaded = Loaded(), beforeGuard = Saved(saved) })
    eq(saved.QUESTNAMEPLATES, false, "a missing value counts as on and is written off before login")
    w.Login()
    eq(StatusOf(w.ns.Check(), "mu.questnameplates"), "off")
    saved.QUESTNAMEPLATES = true
    w.Tick()
    eq(saved.QUESTNAMEPLATES, false, "switching it back on is caught")
    local loaded = Loaded()
    loaded.EllesmereUINameplates = nil
    local kept = { QUESTNAMEPLATES = true }
    local w2 = Stubs.Fresh(ADDON_ROOT, { loaded = loaded, beforeGuard = Saved(kept) })
    w2.Login()
    eq(kept.QUESTNAMEPLATES, true, "kept without EllesmereUI nameplates")
    eq(StatusOf(w2.ns.Check(), "mu.questnameplates"), "inactive")
  end)

  -- 1.10.81 marks repairers, innkeepers, bankers, mailboxes, auctioneers and trainers by default;
  -- YUI's map markers already show the same services.
  test("MapUtils NPC service pins are off with YUI and hidden on both maps by one switch", function()
    local addons = ADDON_ROOT .. "../"
    local services = ReadFile(addons .. "MapUtils/npcservices.lua")
    local visibility = ReadFile(addons .. "MapUtils/pinvisibility.lua")
    ok(visibility:find('["NPCSERVICEWORLDMAPPINS"] = "NPCSERVICES"', 1, true), "world map pins belong to the module")
    ok(visibility:find('return db["MOD_" .. key] ~= false', 1, true), "the module switch reads MAUTTAB, on by default")
    ok(services:find('not MapUtils:IsModuleEnabled("NPCSERVICES") then return false end', 1, true), "minimap pins need the module")
    ok(services:find("return MapUtils:IsPinShownOnMap(Services.pinsKey, true, mapID)", 1, true), "world map pins need the category")
    local names = ReadFile(addons .. "YUI/Products/YMap/Markers/Locales/enUS.lua")
    for _, service in ipairs({ "bank", "auction", "inn" }) do
      ok(names:find('["service.' .. service .. '"]', 1, true), "YUI marks service." .. service)
    end
    local saved = { MOD_NPCSERVICES = true, NPCSERVICEMINIMAPPINS = true, MOD_QUESTS = true }
    local w = Stubs.Fresh(ADDON_ROOT, { loaded = Loaded(), beforeGuard = Saved(saved) })
    eq(saved.MOD_NPCSERVICES, false, "module off before login")
    eq(saved.NPCSERVICEMINIMAPPINS, true, "the minimap choice inside it is kept")
    eq(saved.MOD_QUESTS, true, "other modules are kept")
    w.Login()
    eq(StatusOf(w.ns.Check(), "mu.npcservices"), "off")
  end)

  test("MapUtils map search bar is written off before MapUtils switches it on", function()
    local settings = ReadFile(ADDON_ROOT .. "../MapUtils/settings.lua")
    local search = ReadFile(ADDON_ROOT .. "../MapUtils/mapsearch.lua")
    ok(settings:find('if not isFirstUse and MAUTTAB["SEARCHWIDGET"] == nil then', 1, true), "only a missing value is switched on")
    ok(search:find('MAUTTAB["SEARCHWIDGET"] == true', 1, true), "the bar reads MAUTTAB")
    local saved = { MMBTN = true }
    local w = Stubs.Fresh(ADDON_ROOT, { loaded = Loaded(), beforeGuard = Saved(saved) })
    eq(saved.SEARCHWIDGET, false, "a missing value is written off before login")
    w.Login()
    eq(StatusOf(w.ns.Check(), "mu.searchwidget"), "off")
    saved.SEARCHWIDGET = true
    w.Tick()
    eq(saved.SEARCHWIDGET, false, "switching it back on is caught")
  end)

  test("MapUtils saved overlaps are off before login and other settings are preserved", function()
    local saved = { WORLDMAPMOVE = true, WORLDMAPSCALE = true, WORLDMAPFADE = true, REVEALMAP = true, WORLDMAPPINS_ENABLED = true,
      WORLDMAPPINS = true, WORLDMAPPINS_AZEROTH = true,
      WORLDMAPSCALEVALUE = 1.2, ONEMAP = true, MINIMAPPINS = true, VESSELWORLDMAPPINS = true,
      FLIGHTWORLDMAPPINS = true, CROSSINGWORLDMAPPINS = true, FISHINGLEVELS = true, ZONELEVELS = true,
      FRIENDMEMBERSHARE = true, FRIENDMEMBERPINS_ENABLED = true, GUILDMEMBERPINS_ENABLED = true, GUILDMEMBERSHARE = true,
      INSTANCEPLAYERPOS = true, INSTANCEGROUPPOS = true, RAREALERT_WORLD = true, RAREALERT_DUNGEON = true,
      QUESTNAMEPLATES = true }
    local w = Stubs.Fresh(ADDON_ROOT, { loaded = Loaded(), beforeGuard = Saved(saved) })
    for _, setting in ipairs(GUARDED) do eq(saved[setting.field], false, setting.field) end
    for _, key in ipairs({ "WORLDMAPPINS", "WORLDMAPPINS_AZEROTH", "ONEMAP", "MINIMAPPINS", "VESSELWORLDMAPPINS", "FLIGHTWORLDMAPPINS",
      "CROSSINGWORLDMAPPINS", "FISHINGLEVELS", "ZONELEVELS", "GUILDMEMBERPINS_ENABLED", "GUILDMEMBERSHARE",
      "INSTANCEPLAYERPOS", "RAREALERT_DUNGEON" }) do
      eq(saved[key], true, key .. " kept")
    end
    eq(saved.REVEALMAP, true, "reveal kept")
    eq(saved.WORLDMAPSCALEVALUE, 1.2, "scale value kept")
    w.Login()
    ok(not ChatContains(w, "/reload"), "no reload")
    for _, setting in ipairs(GUARDED) do eq(StatusOf(w.ns.Check(), setting.id), "off", setting.id) end
  end)

  test("MapUtils options toggled after login are reverted and request a reload", function()
    local w = Stubs.Fresh(ADDON_ROOT, { loaded = Loaded() })
    w.Login()
    w.printed = {}
    MAUTTAB.WORLDMAPFADE = true
    w.Tick()
    eq(MAUTTAB.WORLDMAPFADE, false)
    ok(ChatContains(w, "/reload"), "reload requested")
  end)

  test("MapUtils settings stay available without YUI", function()
    local loaded = Loaded()
    loaded.YUI = nil
    local saved = { WORLDMAPMOVE = true }
    local w = Stubs.Fresh(ADDON_ROOT, { loaded = loaded, beforeGuard = Saved(saved) })
    w.Login()
    eq(saved.WORLDMAPMOVE, true)
    eq(StatusOf(w.ns.Check(), "mu.worldmapmove"), "inactive")
  end)

  test("YUI flight markers are off in every profile; other filters are kept", function()
    local w = Stubs.Fresh(ADDON_ROOT, { loaded = Loaded() })
    local live, other, noMarkers = BuildYUI({ ["service.bank"] = true })
    w.Login()
    eq(live.YMap.markers.serviceFilters[FLIGHT], false)
    eq(live.YMap.markers.serviceFilters["service.bank"], true, "active filter kept")
    eq(other.YMap.markers.serviceFilters[FLIGHT], false)
    eq(other.YMap.markers.serviceFilters["service.bank"], false, "stored filter kept")
    eq(noMarkers.YMap.markers, nil, "profiles without markers are not created")
    ok(ChatContains(w, "Other"), "other profile named in chat")
    eq(StatusOf(w.ns.Check(), "yui.flightmarkers"), "off")
    live.YMap.markers.serviceFilters = {}
    w.Tick()
    eq(live.YMap.markers.serviceFilters[FLIGHT], false, "filter reset is caught")
  end)

  test("YUI flight markers stay on without MapUtils", function()
    local loaded = Loaded()
    loaded.MapUtils = nil
    local w = Stubs.Fresh(ADDON_ROOT, { loaded = loaded })
    local live = BuildYUI({})
    w.Login()
    eq(live.YMap.markers.serviceFilters[FLIGHT], nil)
    eq(StatusOf(w.ns.Check(), "yui.flightmarkers"), "inactive")
  end)

  test("YUI flight markers report a missing marker API instead of writing", function()
    local w = Stubs.Fresh(ADDON_ROOT, { loaded = Loaded() })
    local live = BuildYUI({})
    YUI.YMap.Markers = nil
    w.Login()
    eq(StatusOf(w.ns.Check(), "yui.flightmarkers"), "blocked")
    eq(live.YMap.markers.serviceFilters[FLIGHT], nil, "nothing written")
  end)
end
