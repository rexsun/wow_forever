return function(test, eq, ok, Stubs, CurrentLoaded, StatusOf, ChatContains)
  local ID = "yui.autoaddspells"

  local function Loaded()
    local loaded = CurrentLoaded()
    loaded.YUI = true
    return loaded
  end

  local function ReadFile(path)
    local file = assert(io.open(path, "rb"))
    local text = file:read("*a")
    file:close()
    return text
  end

  local function Bars(interaction)
    return { YActionBar = { enabled = true, interaction = interaction } }
  end

  -- Mirrors v383: a missing autoAddSpells reads as on, SetAddEnabled writes the active profile and
  -- re-syncs the running watcher, and the active config set keeps its own copy.
  local function BuildYUI(live, profiles)
    local calls = { set = {}, saved = {} }
    YUI = {
      DB = { GetProfile = function() return live end, GetGlobal = function() return {} end },
      YActionBar = {
        GetDB = function() return live.YActionBar end,
        RankUpgrade = { SetAddEnabled = function(_, value)
          calls.set[#calls.set + 1] = value
          live.YActionBar.interaction.autoAddSpells = value == true
        end },
        ConfigSets = { SaveActiveGlobalSetting = function(_, section, field, value)
          calls.saved[#calls.saved + 1] = section .. "." .. field .. "=" .. tostring(value)
          return true
        end },
      },
    }
    profiles.Default = live
    YUI_DB = { profiles = profiles, global = {} }
    return calls
  end

  test("YUI auto-add spells rule needs only YUI and runs after login", function()
    local w = Stubs.Fresh(ADDON_ROOT, { loaded = Loaded() })
    local rule
    for _, candidate in ipairs(w.ns.policy) do
      if candidate.id == ID then rule = candidate end
    end
    ok(rule, ID)
    eq(rule.when[1], "YUI")
    eq(#rule.when, 1)
    eq(rule.early, nil, "YUI's settings API exists only after login")
  end)

  test("YUI auto-add spells is off in every profile and in the active config set", function()
    local w = Stubs.Fresh(ADDON_ROOT, { loaded = Loaded() })
    local live = Bars({ tooltipMode = "always", autoRankUpgrade = true })
    local other = Bars({ autoAddSpells = true, autoRankUpgrade = false })
    local bare = { YActionBar = { enabled = true } }
    local off = Bars({ autoAddSpells = false })
    local none = {}
    local calls = BuildYUI(live, { Other = other, Bare = bare, Off = off, None = none })
    w.Login()
    eq(live.YActionBar.interaction.autoAddSpells, false, "a missing value reads as on")
    eq(live.YActionBar.interaction.autoRankUpgrade, true, "rank upgrades are YUI's own and stay")
    eq(live.YActionBar.interaction.tooltipMode, "always")
    eq(other.YActionBar.interaction.autoAddSpells, false)
    eq(other.YActionBar.interaction.autoRankUpgrade, false)
    eq(bare.YActionBar.interaction.autoAddSpells, false)
    eq(none.YActionBar, nil, "nothing created for a profile without action bars")
    eq(#calls.set, 1, "the running watcher is switched off once")
    eq(calls.set[1], false)
    eq(calls.saved[1], "interaction.autoAddSpells=false", "the active config set agrees")
    ok(ChatContains(w, "Other"), "other profile named in chat")
    eq(StatusOf(w.ns.Check(), ID), "off")
    w.Tick()
    eq(#calls.set, 1, "nothing rewritten while it is off")
    YUI.YActionBar.RankUpgrade:SetAddEnabled(true)
    w.RunTimers()
    eq(live.YActionBar.interaction.autoAddSpells, false, "switching it back on in YUI is caught")
    live.YActionBar.interaction.autoAddSpells = true
    w.Tick()
    eq(live.YActionBar.interaction.autoAddSpells, false, "a config set applied later is caught")
  end)

  test("YUI auto-add spells works without the config set API", function()
    local w = Stubs.Fresh(ADDON_ROOT, { loaded = Loaded() })
    local live = Bars({})
    BuildYUI(live, {})
    YUI.YActionBar.ConfigSets = nil
    w.Login()
    eq(live.YActionBar.interaction.autoAddSpells, false)
    eq(StatusOf(w.ns.Check(), ID), "off")
  end)

  test("YUI auto-add spells reports a missing switch instead of writing", function()
    local w = Stubs.Fresh(ADDON_ROOT, { loaded = Loaded() })
    local live = Bars({})
    BuildYUI(live, {})
    YUI.YActionBar.RankUpgrade.SetAddEnabled = nil
    w.Login()
    eq(StatusOf(w.ns.Check(), ID), "blocked")
    eq(live.YActionBar.interaction.autoAddSpells, nil, "nothing written")
  end)

  test("YUI auto-add spells rule is inactive without YUI", function()
    local loaded = Loaded()
    loaded.YUI = nil
    local w = Stubs.Fresh(ADDON_ROOT, { loaded = loaded })
    w.Login()
    eq(StatusOf(w.ns.Check(), ID), "inactive")
  end)

  test("guarded YUI v383 auto-add switch exists in the installed source", function()
    local root = ADDON_ROOT .. "../YUI/Products/YActionBar/"
    local function has(file, needles)
      local text = ReadFile(root .. file)
      for _, needle in ipairs(needles) do ok(text:find(needle, 1, true), file .. ": " .. needle) end
    end
    has("RankUpgrade_Forever.lua", {
      "if setting then return db.interaction[setting] ~= false end",
      'if not Enabled("autoAddSpells")', "local add = self.addEnabled and",
      'local add, rank = Enabled("autoAddSpells"), Enabled("autoRankUpgrade")',
      "function Upgrade:SetAddEnabled(value)", "db.interaction.autoAddSpells = value == true" })
    has("Defaults.lua", { "autoAddSpells = Client.rankUpgrade == true and true or nil," })
    has("ConfigSets.lua", {
      "function ConfigSets:SaveActiveGlobalSetting(section, field, value, reason, owner)",
      'GLOBAL_PATHS["interaction.autoAddSpells"] = true' })
  end)
end
