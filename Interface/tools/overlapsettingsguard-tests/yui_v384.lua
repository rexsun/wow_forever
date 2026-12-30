return function(test, eq, ok, Stubs, CurrentLoaded, StatusOf)
  local ID = "yui.battleground"

  local function Loaded()
    local loaded = CurrentLoaded()
    loaded.YUI, loaded.GearInsight_Forever = true, true
    return loaded
  end

  local function ReadFile(path)
    local file = assert(io.open(path, "rb"))
    local text = file:read("*a")
    file:close()
    return (text:gsub("\r\n", "\n"))
  end

  -- Mirrors v384: the switch is per character, a missing value reads as on, and IsBattlegroundEnabled
  -- also answers false while the character's preferences cannot be read.
  local function BuildYUI(preferences)
    local calls = { set = {} }
    local live = {}
    local hud = {}
    function hud:LoadConsolePreferences()
      if not preferences.row then return nil, "character-storage-unavailable" end
      self.consolePreferences = preferences.row
      return preferences.row
    end
    function hud:IsBattlegroundEnabled()
      local row = self.consolePreferences or self:LoadConsolePreferences()
      return row ~= nil and row.battlegroundEnabled ~= false
    end
    function hud:SetBattlegroundEnabled(on)
      calls.set[#calls.set + 1] = on
      if calls.refuse then return false, "refused" end
      local row, code = self:LoadConsolePreferences()
      if not row then return false, code end
      row.battlegroundEnabled = on
      return true
    end
    YUI = {
      DB = { GetProfile = function() return live end, GetGlobal = function() return {} end },
      YHUD = hud,
    }
    YUI_DB = { profiles = { Default = live }, global = {} }
    return calls, hud
  end

  test("YUI battleground monitor rule pairs with GearInsight and runs after login", function()
    local w = Stubs.Fresh(ADDON_ROOT, { loaded = Loaded() })
    local rule
    for _, candidate in ipairs(w.ns.policy) do
      if candidate.id == ID then rule = candidate end
    end
    ok(rule, ID)
    eq(rule.when[1], "YUI")
    eq(rule.when[2], "GearInsight_Forever")
    eq(rule.early, nil, "YUI's settings API exists only after login")
  end)

  test("YUI battleground monitor is switched off for the character and stays off", function()
    local w = Stubs.Fresh(ADDON_ROOT, { loaded = Loaded() })
    local row = { classMonitorEnabled = true, soundEnabled = true }
    local calls, hud = BuildYUI({ row = row })
    w.Login()
    eq(row.battlegroundEnabled, false, "a missing value reads as on")
    eq(row.classMonitorEnabled, true, "the class monitor is YUI's own and stays")
    eq(row.soundEnabled, true)
    eq(#calls.set, 1, "switched off once, through YUI's setter so a running monitor stops")
    eq(StatusOf(w.ns.Check(), ID), "off")
    w.Tick()
    eq(#calls.set, 1, "nothing rewritten while it is off")
    hud:SetBattlegroundEnabled(true)
    w.RunTimers()
    eq(row.battlegroundEnabled, false, "switching it back on in YUI is caught")
  end)

  test("YUI battleground monitor is not reported off before the preferences can be read", function()
    local w = Stubs.Fresh(ADDON_ROOT, { loaded = Loaded() })
    local preferences = {}
    local calls = BuildYUI(preferences)
    w.Login()
    eq(StatusOf(w.ns.Check(), ID), "blocked")
    eq(#calls.set, 0, "nothing written")
    preferences.row = {}
    w.Tick()
    eq(preferences.row.battlegroundEnabled, false, "caught once they load")
  end)

  test("YUI battleground monitor reports a missing or refusing switch", function()
    local w = Stubs.Fresh(ADDON_ROOT, { loaded = Loaded() })
    local calls = BuildYUI({ row = {} })
    calls.refuse = true
    w.Login()
    eq(StatusOf(w.ns.Check(), ID), "on", "a refused switch is not reported as off")
    local tries = #calls.set
    w.RunTimers()
    eq(#calls.set, tries, "a refusal waits for the periodic check instead of being retried at once")
    w = Stubs.Fresh(ADDON_ROOT, { loaded = Loaded() })
    local row = {}
    local _, hud = BuildYUI({ row = row })
    hud.SetBattlegroundEnabled = nil
    w.Login()
    eq(StatusOf(w.ns.Check(), ID), "blocked")
    eq(row.battlegroundEnabled, nil, "nothing written")
  end)

  test("YUI battleground monitor rule is inactive without GearInsight", function()
    local loaded = Loaded()
    loaded.GearInsight_Forever = nil
    local w = Stubs.Fresh(ADDON_ROOT, { loaded = loaded })
    local row = {}
    BuildYUI({ row = row })
    w.Login()
    eq(StatusOf(w.ns.Check(), ID), "inactive")
    eq(row.battlegroundEnabled, nil)
  end)

  test("guarded YUI v384 battleground switch and the features it duplicates exist in the installed source", function()
    local function has(file, needles)
      local text = ReadFile(ADDON_ROOT .. "../" .. file)
      for _, needle in ipairs(needles) do ok(text:find(needle, 1, true), file .. ": " .. needle) end
    end
    has("YUI/Products/YHUD/Settings/Battleground.lua", {
      "return row ~= nil and row.battlegroundEnabled ~= false", "function HUD:SetBattlegroundEnabled(on)",
      "if on and self:IsEnabled() then bg:Start() else bg:Stop() end" })
    has("YUI/Products/YHUD/Product/Defaults.lua", { "function YHUD:LoadConsolePreferences()" })
    has("YUI/Products/YHUD/Product/Lifecycle.lua", { 'CallBattleground("Start")' })
    has("GearInsight_Forever_Group/PvPBGHook.lua", {
      "flag = true,", "timer = true, timerAll = true,", "safeQueue = true,", "abPredict = true," })
  end)

  test("YUI v384 features that would act or replace a display by themselves stay opt-in", function()
    local function has(file, needles)
      local text = ReadFile(ADDON_ROOT .. "../YUI/" .. file)
      for _, needle in ipairs(needles) do ok(text:find(needle, 1, true), file .. ": " .. needle) end
    end
    has("Components/RaidBuffAssistant/Feature.lua", { "default = false, isBeta = true," })
    has("Components/MouseEnhancement/MouseEnhancement.lua", {
      "    tooltipSkinEnabled = false,", "    tooltipStatsEnabled = false," })
    has("Products/YBags/Config.lua", { "shortcut=false" })
  end)
end
