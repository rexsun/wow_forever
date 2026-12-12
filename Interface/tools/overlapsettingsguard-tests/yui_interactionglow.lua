return function(test, eq, ok, Stubs, CurrentLoaded, StatusOf, ChatContains)
  local KEY, ID = "InteractionGlow", "yui.interactionglow"

  local function Loaded()
    local loaded = CurrentLoaded()
    loaded.Lueur = true
    return loaded
  end

  local function ReadFile(path)
    local file = assert(io.open(path, "rb"))
    local text = file:read("*a")
    file:close()
    return text
  end

  local function BuildYUI(activeValue)
    local live = { Components = { [KEY] = activeValue } }
    local other = { Components = { [KEY] = true, Other = true } }
    local unset = { Components = {} }
    local calls = {}
    local components = {
      features = { [KEY] = { product = "suite", default = false } },
      initializedFeatureStates = { [KEY] = activeValue == true },
    }
    function components:GetStore() return live.Components end
    function components:SetFeatureEnabled(key, enable)
      live.Components[key] = enable == true
      self.initializedFeatureStates[key] = enable == true
      calls[#calls + 1] = enable == true
      return true
    end
    YUI = { DB = { GetProfile = function() return live end }, Components = components }
    YUI_DB = { profiles = { Default = live, Other = other, Unset = unset } }
    return live, other, unset, calls
  end

  test("YUI interaction glow rule needs YUI and Lueur", function()
    local w = Stubs.Fresh(ADDON_ROOT, { loaded = Loaded() })
    local rule
    for _, candidate in ipairs(w.ns.policy) do
      if candidate.id == ID then rule = candidate end
    end
    ok(rule, ID)
    eq(rule.adapter, "YUI")
    eq(rule.when[1], "YUI")
    eq(rule.when[2], "Lueur")
  end)

  test("YUI interaction glow is switched off in every profile, also when switched back on", function()
    local w = Stubs.Fresh(ADDON_ROOT, { loaded = Loaded() })
    local live, other, unset, calls = BuildYUI(true)
    w.Login()
    eq(live.Components[KEY], false)
    eq(other.Components[KEY], false)
    eq(other.Components.Other, true, "other components kept")
    eq(unset.Components[KEY], nil, "an unset value reads as YUI's default off")
    eq(calls[#calls], false, "YUI's own switch runs the disable callback, which gives the console settings back")
    ok(not ChatContains(w, "/reload"), "no reload")
    eq(StatusOf(w.ns.Check(), ID), "off")
    YUI.Components:SetFeatureEnabled(KEY, true)
    w.RunTimers()
    eq(live.Components[KEY], false, "switching it back on in YUI is caught")
  end)

  test("YUI interaction glow at its default needs no write", function()
    local w = Stubs.Fresh(ADDON_ROOT, { loaded = Loaded() })
    local live, other, _, calls = BuildYUI(nil)
    other.Components[KEY] = nil
    w.Login()
    eq(live.Components[KEY], nil)
    eq(#calls, 0)
    eq(StatusOf(w.ns.Check(), ID), "off")
  end)

  test("YUI interaction glow stays on without Lueur", function()
    local loaded = Loaded()
    loaded.Lueur = nil
    local w = Stubs.Fresh(ADDON_ROOT, { loaded = loaded })
    local live, _, _, calls = BuildYUI(true)
    w.Login()
    eq(live.Components[KEY], true)
    eq(#calls, 0)
    eq(StatusOf(w.ns.Check(), ID), "inactive")
  end)

  test("installed YUI interaction glow and Lueur write the same soft-target settings", function()
    local yui = ADDON_ROOT .. "../YUI/Components/"
    ok(ReadFile(yui .. "!load_Forever.xml"):find('<Include file="InteractionGlow\\!load.xml"/>', 1, true), "Forever loads the glow")
    local glow = ReadFile(yui .. "InteractionGlow/InteractionGlow.lua")
    ok(glow:find('local KEY, MODULE = "InteractionGlow"', 1, true), "component key")
    ok(glow:find("Components:RegisterFeature(KEY, Feature)", 1, true), "the glow is a YUI component feature")
    ok(glow:find("default = false, order = 309", 1, true), "off by default")
    local theirs = ReadFile(yui .. "InteractionGlow/ClientOptions.lua")
    local lueur = ReadFile(ADDON_ROOT .. "../Lueur/CVars.lua")
    for _, name in ipairs({ "SoftTargetInteract", "SoftTargetInteractRange", "SoftTargetInteractArc",
      "SoftTargetInteractOnlyInRange", "SoftTargetIconGameObject", "nameplateGameObjectMaxDistance" }) do
      ok(theirs:find('name = "' .. name .. '"', 1, true), "YUI writes " .. name)
      ok(lueur:find('"' .. name .. '"', 1, true), "Lueur writes " .. name)
    end
  end)
end
