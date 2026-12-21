return function(test, eq, ok, Stubs, CurrentLoaded, StatusOf)
  local FEATURES = {
    { id = "euife.spelluprank", key = "SpellUprank", api = "_SpellUprank" },
    { id = "euife.mapreveal", key = "MapReveal", api = "_MapReveal" },
    { id = "euife.mapfade", key = "MapFade", api = "_MapFade" },
    { id = "euife.junkitems", key = "JunkItems", api = "_JunkItems" },
    { id = "euife.classicspellbook", key = "ClassicSpellbook", api = "_ClassicSpellbook" },
    { id = "euife.classictalents", key = "ClassicTalents", api = "_ClassicTalents" },
    { id = "euife.maptravel", key = "MapTravel", api = "_MapTravel" },
    { id = "euife.zonelevels", key = "ZoneLevels", api = "_ZoneLevels" },
    { id = "euife.gatherskill", key = "GatherSkill", api = "_GatherSkill" },
    { id = "euife.skinningskill", key = "GatherSkinning", api = "_GatherSkill", field = "skinning" },
    { id = "euife.ingamenav", key = "InGameNavigation", api = "_InGameNavigation" },
    -- 10.0.9: Quest Item Sparkles holds the same loot-effect CVar YUI already owns.
    { id = "euife.lootsparkles", key = "LootSparkles", api = "_LootSparkles" },
    -- 10.1.4: Restock buys at every merchant like YUI's autoRestock; Sync Action Bars rewrites YUI's bars.
    { id = "euife.restock", key = "Restock", api = "_Restock" },
    { id = "euife.syncactionbars", key = "SyncActionBars", api = "_SyncActionBars" },
  }

  local function Field(f) return f.field or "enabled" end

  local function Loaded()
    local loaded = CurrentLoaded()
    loaded.EllesmereUIForeverEssentials, loaded.Details, loaded.Details_TinyThreat = true, true, true
    loaded.MapUtils, loaded.GatherLite, loaded.WaypointUI = true, true, true
    return loaded
  end

  -- Mirrors the 9.7.6 feature kit: unset keys read defaults, Apply reads the saved switches.
  -- Gathering Skill's Skinning (9.8.9) is a second switch on the same feature.
  local function BuildFE(w, saved)
    EllesmereUIDB = saved or {}
    EllesmereUI = {}
    w.applied = {}
    for _, f in ipairs(FEATURES) do
      local dbKey = f.api
      EllesmereUI[f.api] = EllesmereUI[f.api] or {
        Get = function(key)
          local c = EllesmereUIDB[dbKey]
          local v = c and c[key]
          if v == nil and (key == "enabled" or key == "skinning") then return false end
          return v
        end,
        Cfg = function()
          EllesmereUIDB[dbKey] = EllesmereUIDB[dbKey] or {}
          return EllesmereUIDB[dbKey]
        end,
        Apply = function()
          local c = EllesmereUIDB[dbKey]
          for _, g in ipairs(FEATURES) do
            if g.api == dbKey then w.applied[g.key] = c and c[Field(g)] == true or false end
          end
        end,
      }
    end
    EllesmereUI._Fishing = { Get = function() end }
  end

  local function Enable(f)
    EllesmereUI[f.api].Cfg()[Field(f)] = true
  end

  test("Forever Essentials rules cover the documented YUI and Details overlaps", function()
    local w = Stubs.Fresh(ADDON_ROOT, { loaded = Loaded() })
    local ids = {}
    for _, rule in ipairs(w.ns.policy) do ids[rule.id] = rule end
    for _, f in ipairs(FEATURES) do
      ok(ids[f.id], f.id)
      eq(ids[f.id].when[1], "EllesmereUIForeverEssentials", f.id .. " watches the module first")
    end
    eq(ids["euife.threatmeter"], nil, "the threat meter is allowed beside Details")
    eq(ids["euife.gatherskill"].when[2], "GatherLite")
    eq(ids["euife.skinningskill"].when[2], "GearInsight_Forever")
    eq(ids["euife.ingamenav"].when[2], "WaypointUI")
    eq(ids["euife.lootsparkles"].when[2], "YUI")
    eq(ids["euife.restock"].when[2], "YUI")
    eq(ids["euife.syncactionbars"].when[2], "YUI")
    eq(#w.ns.ValidatePolicy(w.ns.policy, w.ns.adapters), 0, "policy validates")
  end)

  -- GatherLite has no switch for its node-skill tooltip line, so only EUI's copy can give way.
  test("GatherLite always adds the node skill line that Forever Essentials Gathering Skill adds", function()
    local function ReadFile(path)
      local file = assert(io.open(path, "rb"))
      local text = file:read("*a")
      file:close()
      return text
    end
    local addons = ADDON_ROOT .. "../"
    local gl = ReadFile(addons .. "GatherLite/scripts/main.lua")
    ok(gl:find("TooltipDataProcessor.AddTooltipPostCall(types.Object, function(tooltip, data)\n"
      .. "            if tooltip == GameTooltip then GatherLite.ModifyTooltip(tooltip, data, false, true) end", 1, true),
      "GatherLite hooks world-object tooltips")
    ok(gl:find("tooltip:AddLine(requirement, GatherLite:GetNodeSkillRequirementColor(object, profession))", 1, true),
      "GatherLite adds the skill requirement line")
    ok(not gl:find("db.profile.tooltip", 1, true), "GatherLite still has no tooltip switch")
    local fe = ReadFile(addons .. "EllesmereUIForeverEssentials/EllesmereUIForeverEssentials_GatherSkill.lua")
    ok(fe:find("TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Object, OnObjectTooltip)", 1, true),
      "Forever Essentials hooks the same tooltips")
    ok(fe:find('module.Feature("gatherSkill", { enabled = false, skinning = false })', 1, true),
      "Forever Essentials is off by default")
    ok(fe:find("EllesmereUI._GatherSkill = {", 1, true), "Forever Essentials publishes the feature API")
  end)

  -- GearInsight's skinning line is on unless ui.skinTip is false (1.4.x); it stays the owner, so EUI's Skinning gives way.
  test("GearInsight always adds the skinning skill line that Forever Essentials Skinning adds", function()
    local function ReadFile(path)
      local file = assert(io.open(path, "rb"))
      local text = file:read("*a")
      file:close()
      return text
    end
    local addons = ADDON_ROOT .. "../"
    local gi = ReadFile(addons .. "GearInsight_Forever/Prof.lua")
    ok(gi:find("TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Unit, function(t) if t == GameTooltip then pcall(P.SkinTip, t) end end)", 1, true),
      "GearInsight hooks unit tooltips for skinning")
    ok(gi:find("UNIT_SKINNABLE_LEATHER", 1, true), "GearInsight finds the Skinnable line")
    local skinTip = gi:sub(gi:find("function P.SkinTip", 1, true), gi:find("table.insert(ns.modules", 1, true))
    ok(skinTip:find("not P.SkinTipOn()", 1, true), "GearInsight's skinning line has its own switch")
    ok(gi:find("return not (ns.db and ns.db.ui and ns.db.ui.skinTip == false)", 1, true), "GearInsight's skinning line is on by default")
    local fe = ReadFile(addons .. "EllesmereUIForeverEssentials/EllesmereUIForeverEssentials_GatherSkill.lua")
    ok(fe:find('not (F.Enabled() and F.Get("skinning"))', 1, true), "Forever Essentials Skinning reads its own switch")
    ok(fe:find("TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Unit, OnUnitTooltip)", 1, true),
      "Forever Essentials hooks the same tooltips")
    ok(fe:find("text == UNIT_SKINNABLE_LEATHER", 1, true), "Forever Essentials annotates the same line")
  end)

  -- 9.9.3 draws its own marker on the game's navigation frame, the frame Waypoint UI already draws on.
  test("Waypoint UI and Forever Essentials Show Waypoints in the World draw on the same navigation frame", function()
    local function ReadFile(path)
      local file = assert(io.open(path, "rb"))
      local text = file:read("*a")
      file:close()
      return text
    end
    local addons = ADDON_ROOT .. "../"
    local wp = ReadFile(addons .. "WaypointUI/Code/Waypoint/Waypoint_DataProvider.lua")
    ok(wp:find("local GetNavigationFrame = C_Navigation.GetFrame", 1, true), "Waypoint UI reads the navigation frame")
    ok(wp:find('f:RegisterEvent("NAVIGATION_FRAME_CREATED")', 1, true), "Waypoint UI follows new navigation frames")
    local fe = ReadFile(addons .. "EllesmereUIForeverEssentials/EllesmereUIForeverEssentials_InGameNavigation.lua")
    ok(fe:find('eventFrame:RegisterEvent("NAVIGATION_FRAME_CREATED")', 1, true), "Forever Essentials follows the same frame")
    ok(fe:find('marker:SetPoint("CENTER", nav, "CENTER")', 1, true), "Forever Essentials draws its marker on it")
    ok(fe:find('module.Feature("inGameNavigation", {\n    enabled = false,', 1, true)
      or fe:find('module.Feature("inGameNavigation", {\r\n    enabled = false,', 1, true), "Forever Essentials is off by default")
    ok(fe:find("EllesmereUI._InGameNavigation = {", 1, true), "Forever Essentials publishes the feature API")
    ok(ReadFile(addons .. "EllesmereUIForeverEssentials/EllesmereUIForeverEssentials_Camelot.toc")
      :find("EllesmereUIForeverEssentials_InGameNavigation.lua", 1, true), "the Forever TOC loads it")
  end)

  -- 10.0.9: switching Quest Item Sparkles off puts back the value it found, which can undo YUI's hold.
  test("YUI and Forever Essentials Quest Item Sparkles hold the same loot-effect CVar", function()
    local function ReadFile(path)
      local file = assert(io.open(path, "rb"))
      local text = file:read("*a")
      file:close()
      return text
    end
    local addons = ADDON_ROOT .. "../"
    local yui = ReadFile(addons .. "YUI/Components/NativeInterface/QuestLootSparkles_Forever.lua")
    ok(yui:find('local SPARKLE_CVAR = "outlineModeShowLootEffectWhenDisabled"', 1, true), "YUI holds the CVar")
    ok(ReadFile(addons .. "YUI/Core/Defaults_Forever.lua"):find("questLootSparkles = true", 1, true), "YUI's sparkles are on by default")
    local fe = ReadFile(addons .. "EllesmereUIForeverEssentials/EllesmereUIForeverEssentials_LootSparkles.lua")
    -- 10.2.3 split the constants and added herb, ore and corpse kinds under the same switch.
    ok(fe:find('local OWNER = "EllesmereUIForeverEssentials"', 1, true), "Forever Essentials holds CVars as itself")
    ok(fe:find('local CVAR = "outlineModeShowLootEffectWhenDisabled"', 1, true), "Forever Essentials holds the same CVar")
    ok(fe:find('module.Feature("lootSparkles", { enabled = false,', 1, true), "Forever Essentials is off by default")
    -- The new kinds hold soft-interact settings that YUI's Interaction Glow holds at 0.
    ok(fe:find('{ "SoftTargetInteract", "3" },', 1, true), "Forever Essentials holds soft interact")
    local glow = ReadFile(addons .. "YUI/Components/InteractionGlow/ClientOptions.lua")
    ok(glow:find('{ name = "SoftTargetIconInteract", value = "0" },', 1, true), "YUI's Interaction Glow holds the interact icon off")
    ok(fe:find("EllesmereUI.ReleaseCVar(CVAR, was, OWNER)", 1, true), "switching it off restores the earlier value")
    ok(fe:find("EllesmereUI._LootSparkles = {", 1, true), "Forever Essentials publishes the feature API")
    ok(ReadFile(addons .. "EllesmereUIForeverEssentials/EllesmereUIForeverEssentials_Camelot.toc")
      :find("EllesmereUIForeverEssentials_LootSparkles.lua", 1, true), "the Forever TOC loads it")
  end)

  -- 10.1.4: both are off by default and buy or place actions without a click once switched on.
  test("Forever Essentials Restock and Sync Action Bars act on YUI-owned merchants and bars", function()
    local function ReadFile(path)
      local file = assert(io.open(path, "rb"))
      local text = file:read("*a")
      file:close()
      return text
    end
    local addons = ADDON_ROOT .. "../"
    local yui = ReadFile(addons .. "YUI/Components/TradeEnhancement/MerchantRestock.lua")
    ok(yui:find("if self.options.getConfig().autoRestock ~= true then return \"disabled\" end", 1, true), "YUI restocks at merchants")
    local rs = ReadFile(addons .. "EllesmereUIForeverEssentials/EllesmereUIForeverEssentials_Restock.lua")
    ok(rs:find("local DEFAULTS = { enabled = false, maxSpend = 20 }", 1, true), "Restock is off by default")
    ok(rs:find('local F = module.Feature("restock", DEFAULTS)', 1, true), "Restock uses the feature kit")
    ok(rs:find("BuyMerchantItem(q.index, q.n)", 1, true), "Restock buys without a click")
    ok(rs:find("EllesmereUI._Restock = {", 1, true), "Restock publishes the feature API")
    local sab = ReadFile(addons .. "EllesmereUIForeverEssentials/EllesmereUIForeverEssentials_SyncActionBars.lua")
    ok(sab:find('local F = module.Feature("syncActionBars", { enabled = false })', 1, true), "Sync Action Bars is off by default")
    ok(sab:find("PlaceAction(slot)", 1, true), "Sync Action Bars places actions")
    ok(sab:find('events:RegisterEvent("ACTIVE_TALENT_GROUP_CHANGED")', 1, true), "on every talent-group switch")
    ok(sab:find("EllesmereUI._SyncActionBars = {", 1, true), "Sync Action Bars publishes the feature API")
    local toc = ReadFile(addons .. "EllesmereUIForeverEssentials/EllesmereUIForeverEssentials_Camelot.toc")
    ok(toc:find("EllesmereUIForeverEssentials_Restock.lua", 1, true), "the Forever TOC loads Restock")
    ok(toc:find("EllesmereUIForeverEssentials_SyncActionBars.lua", 1, true), "the Forever TOC loads Sync Action Bars")
  end)

  test("Forever Essentials Skinning is switched off without touching Gathering Skill", function()
    local w = Stubs.Fresh(ADDON_ROOT, { loaded = Loaded() })
    BuildFE(w, { _GatherSkill = { skinning = true } })
    w.Login()
    eq(EllesmereUIDB._GatherSkill.skinning, false, "skinning off")
    eq(EllesmereUIDB._GatherSkill.enabled, nil, "Gathering Skill default left unwritten")
    eq(StatusOf(w.ns.Check(), "euife.skinningskill"), "off")
    eq(StatusOf(w.ns.Check(), "euife.gatherskill"), "off")
  end)

  test("Forever Essentials defaults stay off and saved overlaps are switched off at login", function()
    local w = Stubs.Fresh(ADDON_ROOT, { loaded = Loaded() })
    BuildFE(w, { _MapReveal = { enabled = true, alpha = 0.5 } })
    w.Login()
    eq(EllesmereUIDB._MapReveal.enabled, false)
    eq(EllesmereUIDB._MapReveal.alpha, 0.5, "other feature settings preserved")
    eq(w.applied.MapReveal, false, "change applied at once")
    for _, f in ipairs(FEATURES) do
      eq(StatusOf(w.ns.Check(), f.id), "off", f.id)
    end
    eq(EllesmereUIDB._SpellUprank, nil, "untouched defaults write nothing")
  end)

  test("Forever Essentials options toggles are reverted on the next frame", function()
    local w = Stubs.Fresh(ADDON_ROOT, { loaded = Loaded() })
    BuildFE(w)
    w.Login()
    for _, f in ipairs(FEATURES) do
      local api = EllesmereUI[f.api]
      api.Cfg()[Field(f)] = true
      api.Apply()
      w.RunTimers()
      eq(api.Get(Field(f)), false, f.key)
      eq(w.applied[f.key], false, f.key .. " applied off")
    end
    Enable(FEATURES[1])
    w.Tick()
    eq(EllesmereUI._SpellUprank.Get("enabled"), false, "direct writes are caught by the ticker")
  end)

  test("Forever Essentials rules are inactive without their owners and leave fishing alone", function()
    local loaded = Loaded()
    loaded.YUI, loaded.Details_TinyThreat, loaded.MapUtils, loaded.GatherLite = nil, nil, nil, nil
    loaded.GearInsight_Forever, loaded.WaypointUI = nil, nil
    local w = Stubs.Fresh(ADDON_ROOT, { loaded = loaded })
    BuildFE(w)
    for _, f in ipairs(FEATURES) do Enable(f) end
    w.Login()
    for _, f in ipairs(FEATURES) do
      eq(EllesmereUI[f.api].Get(Field(f)), true, f.key .. " kept without its owner")
      eq(StatusOf(w.ns.Check(), f.id), "inactive", f.id)
    end
  end)

  test("Forever Essentials reports a missing feature API instead of writing storage", function()
    local w = Stubs.Fresh(ADDON_ROOT, { loaded = Loaded() })
    BuildFE(w)
    EllesmereUI._MapTravel = nil
    EllesmereUIDB._MapTravel = { enabled = true }
    w.Login()
    eq(StatusOf(w.ns.Check(), "euife.maptravel"), "blocked")
    eq(EllesmereUIDB._MapTravel.enabled, true, "nothing written")
    eq(w.ns.adapters.ForeverEssentials.Revert("MapTravel"), false)
  end)

  -- Owner decision, 2026-12-01: the threat meter helps with the nameplates, so it is not an
  -- overlap with Details_TinyThreat; the guard neither writes nor reports it.
  test("Forever Essentials threat meter stays on beside Details_TinyThreat", function()
    local w = Stubs.Fresh(ADDON_ROOT, { loaded = Loaded() })
    local saved = { _ThreatMeter = { enabled = true } }
    BuildFE(w, saved)
    EllesmereUI._ThreatMeter = {
      Get = function(key) return EllesmereUIDB._ThreatMeter[key] end,
      Cfg = function() return EllesmereUIDB._ThreatMeter end,
      Apply = function() w.applied.ThreatMeter = EllesmereUIDB._ThreatMeter.enabled end,
    }
    w.Login()
    eq(EllesmereUIDB._ThreatMeter.enabled, true, "threat meter kept on")
    eq(w.applied.ThreatMeter, nil, "threat meter not re-applied by the guard")
    eq(StatusOf(w.ns.Check(), "euife.threatmeter"), nil, "no threat meter rule")
    eq(w.ns.adapters.ForeverEssentials.Revert("ThreatMeter"), false, "no threat meter adapter")
  end)
end
