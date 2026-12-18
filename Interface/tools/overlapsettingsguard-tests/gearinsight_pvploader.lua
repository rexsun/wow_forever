return function(test, eq, ok, Stubs)
  local GROUP, PVPBG = "GearInsight_Forever_Group", "GearInsight_Forever_PvPBG"

  -- A stand-in for GearInsight with the Group beacon's battleground API (PvPBGHook.lua 1.14.20).
  local function Fresh(options)
    local loaded = { GearInsight_Forever = options.gi ~= false, YUI = true }
    if options.groupLoaded then loaded[GROUP] = true end
    local state = { loads = {}, entered = 0, changed = 0, queueChecks = 0,
      instance = options.instance, queues = options.queues or {}, settings = options.settings or {} }
    local w = Stubs.Fresh(ADDON_ROOT, { loaded = loaded })
    w.state = state
    C_AddOns.LoadAddOn = function(name)
      table.insert(state.loads, name)
      loaded[name] = true
      if name ~= GROUP then return true end
      local gi = _G.GearInsightForever or {}
      _G.GearInsightForever = gi
      local module = {
        Changed = function() state.changed = state.changed + 1 end,
        Util = { CheckQueue = function() state.queueChecks = state.queueChecks + 1 end },
      }
      gi.PvPBGGet = function(key)
        if state.settings[key] ~= nil then return state.settings[key] end
        return true
      end
      gi.PvPBGLoad = function()
        if not loaded[PVPBG] then C_AddOns.LoadAddOn(PVPBG) end
        return module
      end
      return true
    end
    if not options.noApi then
      _G.IsInInstance = function()
        if state.instance then return true, state.instance end
        return false, "none"
      end
      _G.GetMaxBattlefieldID = function() return 3 end
      _G.GetBattlefieldStatus = function(index) return state.queues[index] or "none", "Warsong Gulch" end
    else
      _G.IsInInstance, _G.GetMaxBattlefieldID, _G.GetBattlefieldStatus = nil, nil, nil
    end
    return w
  end

  local function Count(list, name)
    local n = 0
    for _, value in ipairs(list) do if value == name then n = n + 1 end end
    return n
  end

  test("battleground loader loads GearInsight's Group module on battleground entry and starts PvPBG", function()
    local w = Fresh({ instance = "pvp" })
    w.Login()
    eq(Count(w.state.loads, GROUP), 1, "Group module loaded once")
    eq(Count(w.state.loads, PVPBG), 1, "PvPBG loaded")
    eq(w.state.changed, 1, "PvPBG applies its own on/off settings for the battleground")
    w.Fire("ZONE_CHANGED_NEW_AREA")
    eq(Count(w.state.loads, GROUP), 1, "an already-loaded Group module is left to its own trigger")
  end)

  test("battleground loader stays idle outside battlegrounds and queues", function()
    local w = Fresh({ instance = "party" })
    w.Login()
    w.Fire("ZONE_CHANGED_NEW_AREA")
    w.Fire("UPDATE_BATTLEFIELD_STATUS")
    eq(#w.state.loads, 0, "nothing loaded in a dungeon with no queue")
  end)

  test("battleground loader loads the Group module while queued so the queue-ready bar can show", function()
    local w = Fresh({})
    w.Login()
    eq(#w.state.loads, 0, "nothing at login without a queue")
    w.state.queues[2] = "queued"
    w.Fire("UPDATE_BATTLEFIELD_STATUS")
    eq(Count(w.state.loads, GROUP), 1, "Group module loaded on joining a queue")
    eq(Count(w.state.loads, PVPBG), 0, "PvPBG waits for the queue to pop")
  end)

  test("battleground loader shows the queue-ready bar when a queue pops before the Group module loaded", function()
    local w = Fresh({ queues = { "confirm" } })
    w.Fire("UPDATE_BATTLEFIELD_STATUS")
    eq(Count(w.state.loads, GROUP), 1, "Group module loaded")
    eq(w.state.queueChecks, 1, "queue-ready bar checked")
    local off = Fresh({ queues = { "confirm" }, settings = { safeQueue = false } })
    off.Fire("UPDATE_BATTLEFIELD_STATUS")
    eq(Count(off.state.loads, GROUP), 1, "Group module still loaded for its own trigger")
    eq(Count(off.state.loads, PVPBG), 0, "PvPBG not loaded with the queue-ready bar off")
  end)

  test("battleground loader waits for combat to end", function()
    local w = Fresh({ instance = "pvp" })
    w.combat = true
    w.Fire("PLAYER_ENTERING_WORLD")
    eq(#w.state.loads, 0, "no load in combat")
    w.combat = false
    w.Fire("PLAYER_REGEN_ENABLED")
    eq(Count(w.state.loads, GROUP), 1, "loaded after combat")
    eq(w.state.changed, 1, "PvPBG started after combat")
  end)

  test("battleground loader does nothing without GearInsight, with Group already loaded or without the game API", function()
    local noGi = Fresh({ instance = "pvp", gi = false })
    noGi.Login()
    eq(#noGi.state.loads, 0, "GearInsight not loaded")
    local already = Fresh({ instance = "pvp", groupLoaded = true })
    already.Login()
    eq(#already.state.loads, 0, "the Group module's own trigger handles it")
    local noApi = Fresh({ noApi = true })
    noApi.Login()
    noApi.Fire("UPDATE_BATTLEFIELD_STATUS")
    eq(#noApi.state.loads, 0, "missing battleground API reads as not in a battleground")
  end)

  test("battleground loader reports a module that cannot load once a session", function()
    local w = Fresh({ instance = "pvp" })
    local attempts = 0
    C_AddOns.LoadAddOn = function() attempts = attempts + 1; return false, "DISABLED" end
    w.Login()
    w.Fire("ZONE_CHANGED_NEW_AREA")
    w.Fire("UPDATE_BATTLEFIELD_STATUS")
    eq(attempts, 1, "one load attempt")
    local reports = 0
    for _, line in ipairs(w.printed) do
      if line:find("could not load " .. GROUP, 1, true) and line:find("DISABLED", 1, true) then reports = reports + 1 end
    end
    eq(reports, 1, "one chat report with the reason")
  end)

  test("battleground loader matches GearInsight's Group beacon source", function()
    local file = assert(io.open(ADDON_ROOT .. "../GearInsight_Forever_Group/PvPBGHook.lua", "rb"))
    local text = file:read("*a")
    file:close()
    ok(text:find("ns.PvPBGLoad = load", 1, true), "Group beacon exports PvPBGLoad")
    ok(text:find("ns.PvPBGGet = get", 1, true), "Group beacon exports PvPBGGet")
    ok(text:find('t == "pvp"', 1, true), "Group beacon detects battlegrounds by instance type pvp")
    local toc = assert(io.open(ADDON_ROOT .. "../GearInsight_Forever_Group/GearInsight_Forever_Group.toc", "rb"))
    ok(toc:read("*a"):find("\nPvPBGHook.lua", 1, true), "the beacon still loads its battleground hook")
    toc:close()
    local pvp = assert(io.open(ADDON_ROOT .. "../GearInsight_Forever_PvPBG/PvPBG.lua", "rb"))
    local source = pvp:read("*a")
    pvp:close()
    ok(source:find("function M.Changed()", 1, true), "PvPBG exposes Changed")
  end)
end
