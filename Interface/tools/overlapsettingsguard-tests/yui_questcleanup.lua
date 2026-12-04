return function(test, eq, ok, Stubs, CurrentLoaded, StatusOf, ChatContains)
  local RULE = "yui.questcleanup"

  local function Loaded()
    local loaded = CurrentLoaded()
    loaded.YouDontNeedThis = true
    return loaded
  end

  local function ReadFile(path)
    local file = assert(io.open(path, "rb"))
    local text = file:read("*a")
    file:close()
    return text
  end

  -- YBags keeps the active profile's YBags table as its config; other profiles keep theirs until used.
  local function BuildYUI(activeValue)
    local live = { YBags = { enabled = true, questCleanupEnabled = activeValue } }
    local other = { YBags = { questCleanupEnabled = true, skin = "native" } }
    local unset = { YBags = {} }
    local empty = {}
    local calls = {}
    local bags = { QuestCleanup = { enabled = activeValue ~= false }, client = "forever" }
    function bags:GetConfig() return live.YBags end
    function bags:SetQuestCleanupEnabled(enabled)
      enabled = enabled == true
      if live.YBags.questCleanupEnabled == enabled then return false end
      live.YBags.questCleanupEnabled = enabled
      self.QuestCleanup.enabled = enabled
      calls[#calls + 1] = enabled
      return true
    end
    YUI = { DB = { GetProfile = function() return live end }, YBags = bags }
    YUI_DB = { profiles = { Default = live, Other = other, Unset = unset, Empty = empty } }
    return live, other, unset, empty, calls
  end

  test("YUI Bags quest item cleanup rule needs YUI and You Don't Need This and runs after login", function()
    local w = Stubs.Fresh(ADDON_ROOT, { loaded = Loaded() })
    local rule
    for _, candidate in ipairs(w.ns.policy) do
      if candidate.id == RULE then rule = candidate end
    end
    ok(rule, RULE)
    eq(rule.adapter, "YUI")
    eq(rule.when[1], "YUI")
    eq(rule.when[2], "YouDontNeedThis")
    eq(rule.early, nil, "YUI Bags turns the cleanup on only when it starts after login")
  end)

  test("YUI Bags quest item cleanup is off in every profile and stops at once", function()
    local w = Stubs.Fresh(ADDON_ROOT, { loaded = Loaded() })
    local live, other, unset, empty, calls = BuildYUI(true)
    w.Login()
    eq(live.YBags.questCleanupEnabled, false)
    eq(other.YBags.questCleanupEnabled, false)
    eq(other.YBags.skin, "native", "other YUI Bags settings kept")
    eq(unset.YBags.questCleanupEnabled, false, "an unset value reads as YUI Bags' default on")
    eq(empty.YBags, nil, "profiles without YUI Bags settings are not created")
    eq(calls[#calls], false, "YUI Bags' own switch stops the cleanup, its red borders and tooltip lines")
    eq(YUI.YBags.QuestCleanup.enabled, false)
    ok(ChatContains(w, "Other"), "other profile named in chat")
    ok(not ChatContains(w, "/reload"), "no reload")
    eq(StatusOf(w.ns.Check(), RULE), "off")
    YUI.YBags:SetQuestCleanupEnabled(true)
    w.RunTimers()
    eq(live.YBags.questCleanupEnabled, false, "switching it back on in YUI Bags is caught")
  end)

  test("YUI Bags quest item cleanup that is already off is left alone", function()
    local w = Stubs.Fresh(ADDON_ROOT, { loaded = Loaded() })
    local live, other, _, _, calls = BuildYUI(false)
    other.YBags.questCleanupEnabled = false
    YUI_DB.profiles.Unset = nil
    w.Login()
    eq(#calls, 0, "no switch call when nothing is on")
    eq(live.YBags.questCleanupEnabled, false)
    eq(StatusOf(w.ns.Check(), RULE), "off")
  end)

  test("YUI Bags quest item cleanup stays on without You Don't Need This", function()
    local loaded = Loaded()
    loaded.YouDontNeedThis = nil
    local w = Stubs.Fresh(ADDON_ROOT, { loaded = loaded })
    local live, _, _, _, calls = BuildYUI(true)
    w.Login()
    eq(live.YBags.questCleanupEnabled, true)
    eq(#calls, 0)
    eq(StatusOf(w.ns.Check(), RULE), "inactive")
  end)

  test("YUI Bags quest item cleanup reports a missing API instead of writing", function()
    local w = Stubs.Fresh(ADDON_ROOT, { loaded = Loaded() })
    local live = BuildYUI(true)
    YUI.YBags.SetQuestCleanupEnabled = nil
    w.Login()
    eq(StatusOf(w.ns.Check(), RULE), "blocked")
    eq(live.YBags.questCleanupEnabled, true, "nothing written")
  end)

  test("YUI Bags' quest item cleanup and its switch exist in the installed source", function()
    local bags = ADDON_ROOT .. "../YUI/Products/YBags/"
    local load = ReadFile(bags .. "!load.xml")
    ok(load:find('<Script file="QuestCleanup.lua"/>', 1, true), "YUI Bags loads the quest item cleanup")
    local config = ReadFile(bags .. "Config.lua")
    ok(config:find("B.Defaults.questCleanupEnabled = true", 1, true), "the cleanup is on by default")
    ok(config:find("config.questCleanupEnabled = config.questCleanupEnabled ~= false", 1, true),
      "a missing value reads as on")
    ok(config:find("function B:SetQuestCleanupEnabled(enabled)", 1, true), "YUI Bags publishes its switch")
    ok(config:find("if enabled then cleanup:Enable() else cleanup:Disable() end", 1, true),
      "the switch stops the cleanup at once")
    ok(config:find("if type(profile.YBags) ~= \"table\" then profile.YBags = {} end", 1, true),
      "the profile's YBags table is the config")
    local view = ReadFile(bags .. "ViewOperations.lua")
    ok(view:find("if backend and backend.enabled and not data.window.questCleanup", 1, true),
      "red borders and tooltip lines need the cleanup on")
    local ydnt = ReadFile(ADDON_ROOT .. "../YouDontNeedThis/Integrations.lua")
    ok(ydnt:find("SetupYUIBags", 1, true), "You Don't Need This marks YUI Bags item buttons")
  end)
end
