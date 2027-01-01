return function(test, eq, ok, Stubs, CurrentLoaded, StatusOf, ChatContains)
  local ID = "dbm.autorespond"

  local function Loaded()
    local loaded = CurrentLoaded()
    loaded["DBM-Core"] = true
    return loaded
  end

  local function ReadFile(path)
    local file = assert(io.open(path, "rb"))
    local text = file:read("*a")
    file:close()
    return text
  end

  -- Mirrors DBM-Core's CoreOptions.lua: DBM.Options is the active profile table inside
  -- DBM_AllSavedOptions, and ApplyProfile swaps it for another stored profile.
  local function BuildDBM(profiles, active)
    _G.DBM_AllSavedOptions = profiles
    local dbm = { Options = profiles[active] }
    function dbm:ApplyProfile(name)
      self.Options = _G.DBM_AllSavedOptions[name]
    end
    function dbm:CopyProfile() end
    function dbm:CreateProfile() end
    _G.DBM = dbm
  end

  local function Fresh(options)
    options = options or {}
    return Stubs.Fresh(ADDON_ROOT, {
      loaded = options.loaded or Loaded(),
      beforeGuard = function()
        BuildDBM(options.profiles or {
          Default = { AutoRespond = true, WhisperStats = false },
          Raid = { AutoRespond = true, WhisperStats = true },
        }, options.active or "Default")
      end,
    })
  end

  local function Rule(w)
    for _, rule in ipairs(w.ns.policy) do
      if rule.id == ID then return rule end
    end
  end

  test("DBM auto-respond rule needs DBM-Core and YUI and runs after login", function()
    local rule = Rule(Fresh())
    ok(rule, ID)
    eq(rule.adapter, "DBM")
    eq(rule.when[1], "DBM-Core")
    eq(rule.when[2], "YUI")
    eq(rule.early, nil, "DBM reads the option when a whisper arrives")
    ok(rule.reason:find("YUI owns chat", 1, true), "names the chat owner")
  end)

  test("DBM auto-respond and stats whispers are switched off in every profile", function()
    local w = Fresh()
    w.Login()
    eq(DBM_AllSavedOptions.Default.AutoRespond, false, "active profile")
    eq(DBM_AllSavedOptions.Raid.AutoRespond, false, "stored profile")
    eq(DBM_AllSavedOptions.Raid.WhisperStats, false, "stored profile stats")
    ok(ChatContains(w, "DBM: Automatic whisper replies"), "explained in chat")
    ok(ChatContains(w, "Also switched off in profiles: Raid."), "names the other profile")
    ok(not ChatContains(w, "/reload"), "no reload")
    eq(StatusOf(w.ns.Check(), ID), "off")
  end)

  test("DBM auto-respond switched back on is caught by the ticker and on profile change", function()
    local w = Fresh()
    w.Login()
    DBM.Options.AutoRespond = true
    w.Tick()
    eq(DBM.Options.AutoRespond, false, "GUI checkbox write caught")
    DBM_AllSavedOptions.Raid.WhisperStats = true
    DBM:ApplyProfile("Raid")
    w.RunTimers()
    eq(DBM.Options.WhisperStats, false, "applied profile caught")
  end)

  test("DBM auto-respond stays untouched without YUI", function()
    local loaded = Loaded()
    loaded.YUI = nil
    local w = Fresh({ loaded = loaded })
    w.Login()
    eq(DBM_AllSavedOptions.Default.AutoRespond, true)
    eq(StatusOf(w.ns.Check(), ID), "inactive")
  end)

  test("DBM auto-respond rule cannot tell before DBM's options load", function()
    local w = Stubs.Fresh(ADDON_ROOT, { loaded = Loaded(), beforeGuard = function() _G.DBM = {} end })
    local status, detail = StatusOf(w.ns.Check(), ID)
    eq(status, "blocked")
    ok(detail:find("not loaded yet", 1, true), detail)
  end)

  test("installed DBM-Core still gates its whispers on AutoRespond and WhisperStats", function()
    local core = ADDON_ROOT .. "../DBM-Core/"
    local main = ReadFile(core .. "DBM-Core.lua")
    ok(main:find('msg == "status" and #inCombat > 0 and DBM.Options.AutoRespond', 1, true), "status reply gate")
    ok(main:find("#inCombat > 0 and DBM.Options.AutoRespond and", 1, true), "busy reply gate")
    local combat = ReadFile(core .. "modules/CombatDetection.lua")
    ok(combat:find("if self.Options.WhisperStats then", 1, true), "stats whisper gate")
    local options = ReadFile(core .. "modules/objects/CoreOptions.lua")
    ok(options:find("AutoRespond = true,", 1, true), "AutoRespond on by default")
    ok(options:find("self.Options = DBM_AllSavedOptions[usedProfile]", 1, true), "profile storage")
    for _, name in ipairs({ "CreateProfile", "ApplyProfile", "CopyProfile" }) do
      ok(options:find("function DBM:" .. name .. "(", 1, true), name)
    end
  end)

  local ROLE_ID = "dbm.autosetrole"

  local function RoleRule(w)
    for _, rule in ipairs(w.ns.policy) do
      if rule.id == ROLE_ID then return rule end
    end
  end

  local function FreshRoles(options)
    options = options or {}
    return Fresh({
      loaded = options.loaded,
      profiles = {
        Default = { AutoRespond = false, WhisperStats = false, AutoSetRole = true },
        Raid = { AutoRespond = false, WhisperStats = false, AutoSetRole = true },
      },
    })
  end

  test("DBM auto set role rule needs DBM-Core and YUI and runs before login", function()
    local rule = RoleRule(FreshRoles())
    ok(rule, ROLE_ID)
    eq(rule.adapter, "DBM")
    eq(rule.key, "AutoSetRole")
    eq(rule.when[1], "DBM-Core")
    eq(rule.when[2], "YUI")
    eq(rule.early, true, "DBM checks the role 2 seconds after a group forms at login")
    ok(rule.reason:find("YUI owns group", 1, true), "names the group owner")
  end)

  test("DBM auto set role is switched off in every profile before login", function()
    local w = FreshRoles()
    eq(DBM_AllSavedOptions.Default.AutoSetRole, false, "active profile, at the guard's load")
    eq(DBM_AllSavedOptions.Raid.AutoSetRole, false, "stored profile")
    w.Login()
    ok(ChatContains(w, "DBM: Automatic group role"), "explained in chat")
    ok(not ChatContains(w, "/reload"), "no reload")
    eq(StatusOf(w.ns.Check(), ROLE_ID), "off")
  end)

  test("DBM auto set role switched back on is caught by the ticker and on profile change", function()
    local w = FreshRoles()
    w.Login()
    DBM.Options.AutoSetRole = true
    w.Tick()
    eq(DBM.Options.AutoSetRole, false, "GUI checkbox write caught")
    DBM_AllSavedOptions.Raid.AutoSetRole = true
    DBM:ApplyProfile("Raid")
    w.RunTimers()
    eq(DBM.Options.AutoSetRole, false, "applied profile caught")
  end)

  test("DBM auto set role stays untouched without YUI", function()
    local loaded = Loaded()
    loaded.YUI = nil
    local w = FreshRoles({ loaded = loaded })
    w.Login()
    eq(DBM_AllSavedOptions.Default.AutoSetRole, true)
    eq(StatusOf(w.ns.Check(), ROLE_ID), "inactive")
  end)

  test("installed DBM-Core sets the role on Forever only while AutoSetRole is on", function()
    local core = ADDON_ROOT .. "../DBM-Core/"
    local main = ReadFile(core .. "DBM-Core.lua")
    ok(main:find("local lessAccurateRoleClient = private.isForever or", 1, true), "Forever takes the gated branch")
    ok(main:find('(self.Options.AutoSetRole and (currentRole == "NONE" or currentRole == "DAMAGER" or roleWasSetByDBM))', 1, true),
      "role change gate")
    ok(main:find('UnitSetRole("player", role)', 1, true), "role write")
    local options = ReadFile(core .. "modules/objects/CoreOptions.lua")
    ok(options:find('AutoSetRole = playerClass ~= "DRUID",', 1, true), "on by default except for Druids")
  end)

  -- 12.1.31 can export its debug log as screenshots, which also switches screenshotFormat for the export.
  test("installed DBM-Core takes debug-log screenshots only with debug mode and its own switch on", function()
    local core = ADDON_ROOT .. "../DBM-Core/"
    local options = ReadFile(core .. "modules/objects/CoreOptions.lua")
    ok(options:find("DebugMode = false,", 1, true), "debug mode off by default")
    ok(options:find("DebugLogAutoScreenshot = false,", 1, true), "automatic export off by default")
    local dev = ReadFile(core .. "modules/DevTools.lua")
    ok(dev:find("if not DBM.Options.DebugMode or not DBM.Options.DebugLogAutoScreenshot then return end", 1, true),
      "automatic export gate")
    ok(dev:find("if not DBM.Options or not DBM.Options.DebugMode then return end\n\t\tif not LibExfiltrator then", 1, true)
      or dev:find("if not DBM.Options or not DBM.Options.DebugMode then return end\r\n\t\tif not LibExfiltrator then", 1, true),
      "log window gate")
  end)

  -- The r848 raid and r276 dungeon modules build their alerts with mod:Warning, which older cores lack.
  test("installed DBM-Core provides the warning API and every warning type the boss modules use", function()
    local core = ADDON_ROOT .. "../DBM-Core/"
    ok(ReadFile(core .. "DBM-Core.toc"):find("modules\\objects\\Warning.lua", 1, true), "Warning.lua is loaded")
    ok(ReadFile(core .. "modules/objects/Warning.lua"):find("function bossModPrototype:Warning(args)", 1, true), "constructor")
    local locale = ReadFile(core .. "localization.en.lua")
    local texts = locale:match("L%.AUTO_WARNING_TEXTS%s*=%s*(%b{})")
    local labels = locale:match("L%.AUTO_WARNING_OPTIONS%s*=%s*(%b{})")
    ok(texts and labels, "warning texts and option labels")
    for _, folder in ipairs({ "DBM-Raids-Forever", "DBM-Party-Forever", "DBM-Party-Vanilla" }) do
      local toc = ReadFile(ADDON_ROOT .. "../" .. folder .. "/" .. folder .. ".toc")
      for file in toc:gmatch("([^\r\n]-%.lua)") do
        local source = ReadFile(ADDON_ROOT .. "../" .. folder .. "/" .. file:gsub("\\", "/"))
        for kind in source:gmatch('mod:Warning%({type = "(%w+)"') do
          if kind ~= "text" then
            ok(texts:find("%f[%w]" .. kind .. "%s*=") and labels:find("%f[%w]" .. kind .. "%s*="), file .. ": " .. kind)
          end
        end
      end
    end
  end)
end
