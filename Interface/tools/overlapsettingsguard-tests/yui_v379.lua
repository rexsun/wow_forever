return function(test, eq, ok, Stubs, CurrentLoaded, StatusOf, ChatContains)
  local UT = "UtilityTools_Config"
  local PLAYERS, NPCS = "hideFriendlyPlayersInCities", "hideFriendlyNPCsInCities"

  local function Loaded()
    local loaded = CurrentLoaded()
    loaded.YUI, loaded.EllesmereUINameplates, loaded.GearInsight_Forever = true, true, true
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

  local function Utility(extra)
    local config = { nameplateOutline = false, syncFriendlyNameplates = false }
    for key, value in pairs(extra or {}) do config[key] = value end
    return { Components = { [UT] = config } }
  end

  -- Mirrors v379: UtilityTools fills hideFriendlyPlayersInCities = true on Forever while it is unset
  -- (an old hideFriendlyInCities carries over first); SetCitySetting writes the active profile and
  -- reconfigures the city runtime, which restores the friendly-nameplate CVar it changed.
  local function BuildYUI(live, profiles)
    local calls = {}
    local runtime = { enabled = false, Disable = function() end }
    local function LiveConfig() return live.Components[UT] end
    function runtime:GetCitySetting(key)
      local value = LiveConfig()[key == "players" and PLAYERS or NPCS]
      if key == "players" and value == nil then value = true end
      return value == true, true
    end
    function runtime:SetCitySetting(key, value)
      calls[#calls + 1] = { key = key, value = value }
      LiveConfig()[key == "players" and PLAYERS or NPCS] = value == true
    end
    local global = {}
    YUI = {
      DB = { GetProfile = function() return live end, GetGlobal = function(_, product)
        if product == "suite" then return global end
      end },
      UtilityToolsNameplates = runtime,
      UtilityToolsNameplateOutline = { enabled = false, Disable = function() end },
    }
    profiles.Default = live
    YUI_DB = { profiles = profiles, global = global }
    return calls, runtime, global
  end

  test("YUI v379 rules name their owners and run after login", function()
    local w = Stubs.Fresh(ADDON_ROOT, { loaded = Loaded() })
    local city = Rule(w, "yui.cityplates")
    ok(city, "yui.cityplates")
    if city then
      eq(city.when[1], "YUI")
      eq(city.when[2], "EllesmereUINameplates")
      eq(city.early, nil, "YUI's settings API exists only after login")
    end
    local invite = Rule(w, "yui.inviteguard")
    ok(invite, "yui.inviteguard")
    if invite then
      eq(invite.when[1], "YUI")
      eq(invite.when[2], "GearInsight_Forever")
      eq(invite.early, nil)
    end
    local lockout = Rule(w, "yui.lockoutannounce")
    ok(lockout, "yui.lockoutannounce")
    if lockout then
      eq(lockout.when[1], "YUI")
      eq(#lockout.when, 1, "YUI owns chat; no other addon needs to load")
    end
  end)

  test("YUI city friendly-nameplate hiding is off in every profile and the CVar is handed back", function()
    local w = Stubs.Fresh(ADDON_ROOT, { loaded = Loaded() })
    local live = Utility({ visibleCount = 30 })
    local other = Utility({ [PLAYERS] = true, [NPCS] = true })
    local legacy = Utility({ hideFriendlyInCities = false })
    local empty = {}
    local calls = BuildYUI(live, { Other = other, Legacy = legacy, Empty = empty })
    w.Login()
    eq(live.Components[UT][PLAYERS], false, "unset reads as YUI's Forever default on")
    eq(live.Components[UT].visibleCount, 30, "other utility settings kept")
    eq(other.Components[UT][PLAYERS], false)
    eq(other.Components[UT][NPCS], false)
    eq(legacy.Components[UT][PLAYERS], nil, "the old switch off carries over as off, nothing written")
    -- yui.nameplateoutline creates the utility settings of an empty profile, which then read YUI's default.
    eq(empty.Components == nil or empty.Components[UT][PLAYERS] == false, true, "an empty profile ends off")
    local players, npcs = false, false
    for _, call in ipairs(calls) do
      if call.key == "players" and call.value == false then players = true end
      if call.key == "npcs" and call.value == false then npcs = true end
    end
    ok(players, "the live city runtime is reconfigured, restoring the CVar")
    ok(not npcs, "a live switch already off is left to the runtime")
    ok(ChatContains(w, "Other"), "other profile named in chat")
    eq(StatusOf(w.ns.Check(), "yui.cityplates"), "off")
    YUI.UtilityToolsNameplates:SetCitySetting("players", true)
    w.RunTimers()
    eq(live.Components[UT][PLAYERS], false, "switching it back on in YUI is caught")
  end)

  test("YUI city friendly-nameplate hiding stays without EllesmereUI nameplates", function()
    local loaded = Loaded()
    loaded.EllesmereUINameplates = nil
    local w = Stubs.Fresh(ADDON_ROOT, { loaded = loaded })
    local live = Utility({})
    local calls = BuildYUI(live, {})
    w.Login()
    eq(live.Components[UT][PLAYERS], nil)
    eq(#calls, 0)
    eq(StatusOf(w.ns.Check(), "yui.cityplates"), "inactive")
  end)

  test("YUI city friendly-nameplate hiding reports a missing city API instead of writing", function()
    local w = Stubs.Fresh(ADDON_ROOT, { loaded = Loaded() })
    local live = Utility({ [PLAYERS] = true })
    BuildYUI(live, {})
    YUI.UtilityToolsNameplates.SetCitySetting = nil
    w.Login()
    eq(StatusOf(w.ns.Check(), "yui.cityplates"), "blocked")
    eq(live.Components[UT][PLAYERS], true, "nothing written")
  end)

  test("YUI invite filter is off for the account and stops at once; its other choices are kept", function()
    local w = Stubs.Fresh(ADDON_ROOT, { loaded = Loaded() })
    local _, _, global = BuildYUI(Utility({}), {})
    global.InviteGuard = { party = "smart", mute = true, alts = false }
    local refreshed = 0
    local guard = {}
    function guard:Refresh()
      refreshed = refreshed + 1
      local c = global.InviteGuard
      if c.party == "off" and c.guild == "off" then YUI.InviteGuard = nil end
    end
    YUI.InviteGuard = guard
    w.Login()
    eq(global.InviteGuard.party, "off")
    eq(global.InviteGuard.guild, "off", "a missing mode reads as smart")
    eq(global.InviteGuard.mute, true, "mute choice kept")
    eq(global.InviteGuard.alts, false, "alt guild choice kept")
    eq(refreshed, 1, "the running filter is refreshed once")
    eq(YUI.InviteGuard, nil, "the filter stopped listening")
    eq(StatusOf(w.ns.Check(), "yui.inviteguard"), "off")
    global.InviteGuard.party = "known"
    w.Tick()
    eq(global.InviteGuard.party, "off", "a mode chosen in YUI's settings is reverted")
  end)

  test("YUI invite filter is written for a fresh account and stays without GearInsight", function()
    local w = Stubs.Fresh(ADDON_ROOT, { loaded = Loaded() })
    local _, _, global = BuildYUI(Utility({}), {})
    w.Login()
    eq(type(global.InviteGuard), "table", "a fresh account gets the settings table")
    eq(global.InviteGuard.party, "off")
    eq(global.InviteGuard.guild, "off")
    local loaded = Loaded()
    loaded.GearInsight_Forever = nil
    local w2 = Stubs.Fresh(ADDON_ROOT, { loaded = loaded })
    local _, _, global2 = BuildYUI(Utility({}), {})
    w2.Login()
    eq(global2.InviteGuard, nil)
    eq(StatusOf(w2.ns.Check(), "yui.inviteguard"), "inactive")
  end)

  test("YUI invite filter reports a missing global store instead of writing", function()
    local w = Stubs.Fresh(ADDON_ROOT, { loaded = Loaded() })
    BuildYUI(Utility({}), {})
    YUI.DB.GetGlobal = nil
    w.Login()
    eq(StatusOf(w.ns.Check(), "yui.inviteguard"), "blocked")
  end)

  test("YUI dungeon lockout auto-announce is off in every bar instance; other choices are kept", function()
    local w = Stubs.Fresh(ADDON_ROOT, { loaded = Loaded() })
    local live = Utility({})
    live.YBar = { layout = { instances = {
      a = { moduleType = "DungeonLockout", config = { sound = false } },
      b = { moduleType = "Clock", config = { seconds = true } },
    } } }
    local legacy = Utility({})
    legacy.YBar = { DungeonLockout = { full = true } }
    local none = Utility({})
    none.YBar = { layout = { instances = {} } }
    BuildYUI(live, { Legacy = legacy, None = none })
    w.Login()
    local instances = live.YBar.layout.instances
    eq(instances.a.config.autoAnnounce, false)
    eq(instances.a.config.sound, false, "lockout sound choice kept")
    eq(instances.b.config.autoAnnounce, nil, "other bar modules untouched")
    eq(legacy.YBar.DungeonLockout.autoAnnounce, false, "an unmigrated module root is covered")
    eq(legacy.YBar.DungeonLockout.full, true)
    eq(none.YBar.DungeonLockout, nil, "nothing created where the module is not placed")
    eq(StatusOf(w.ns.Check(), "yui.lockoutannounce"), "off")
    instances.c = { moduleType = "DungeonLockout", config = {} }
    w.Tick()
    eq(instances.c.config.autoAnnounce, false, "a module placed later is caught")
  end)

  test("YUI dungeon lockout auto-announce reads off where no bar holds the module", function()
    local w = Stubs.Fresh(ADDON_ROOT, { loaded = Loaded() })
    local live = Utility({})
    BuildYUI(live, {})
    w.Login()
    eq(live.YBar, nil, "nothing created")
    eq(StatusOf(w.ns.Check(), "yui.lockoutannounce"), "off")
  end)

  test("guarded YUI v379 switches exist in the installed source", function()
    local root = ADDON_ROOT .. "../YUI/"
    local function has(file, needles)
      local text = ReadFile(root .. file)
      for _, needle in ipairs(needles) do ok(text:find(needle, 1, true), file .. ": " .. needle) end
    end
    has("Components/UtilityTools/UtilityTools.lua", {
      "DEFAULTS.hideFriendlyPlayersInCities = true", "DEFAULTS.hideFriendlyNPCsInCities = false",
      "config.hideFriendlyPlayersInCities = config.hideFriendlyInCities == true",
      'local cityFields = { players = "hideFriendlyPlayersInCities", npcs = "hideFriendlyNPCsInCities" }',
      "function runtime:GetCitySetting(key)", "function runtime:SetCitySetting(key, value, fromMenu)",
      "local players = featureEnabled and db.hideFriendlyPlayersInCities == true" })
    has("Components/UtilityTools/FriendlyNameplates.lua", {
      'local FRIENDLY_PLAYERS_CVAR = "nameplateShowFriendlyPlayers"', "function Feature:ConfigureCities(players, npcs, char, toolEnabled)" })
    has("Components/SocialEnhancement/InviteGuard_Forever.lua", {
      "local global = YUI.DB:GetGlobal(self.product)", "local c = global.InviteGuard",
      'if not modes[c.guild] then c.guild = "smart" end', 'if not modes[c.party] then c.party = "smart" end',
      'if not self.enabled or (c.guild == "off" and c.party == "off") then',
      "if YUI.InviteGuard == self then YUI.InviteGuard = nil end", "YUI.InviteGuard = self", "function Guard:Refresh()" })
    has("Components/SocialEnhancement/InvitePopup_Forever.lua", { "DeclineGroup" })
    has("Products/YBar/Modules/DungeonLockout_Forever.lua", {
      'local Module = YBar.Module:New("DungeonLockout")',
      "if db.autoAnnounce == false or self.party == false then return end", '"PARTY")' })
    has("Products/YBar/InfoModule_Mainline.lua", { "root[self.configKey or self.name] = root[self.configKey or self.name] or {}" })
    has("Products/YBar/InstanceContext_Mainline.lua", { "return instance.config[key]" })
  end)
end
