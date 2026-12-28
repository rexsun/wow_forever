return function(test, eq, ok, Stubs, CurrentLoaded, StatusOf, ChatContains)
  local SKIN = "EllesmereUIBlizzardSkin"
  local IDS = { "euibs.tooltips", "euibs.bulkbuy", "euibs.mailalts" }

  local function ReadFile(path)
    local file = assert(io.open(path, "rb"))
    local text = file:read("*a")
    file:close()
    return text
  end

  local function Loaded(withSkin, withYUI)
    local loaded = CurrentLoaded()
    loaded.EllesmereUI = true
    loaded[SKIN] = withSkin ~= false or nil
    loaded.YUI = withYUI ~= false or nil
    return loaded
  end

  local function Rule(w, id)
    for _, rule in ipairs(w.ns.policy) do
      if rule.id == id then return rule end
    end
  end

  test("Blizzard Skins+ rules are owned by YUI and validate", function()
    local w = Stubs.Fresh(ADDON_ROOT, { loaded = Loaded() })
    for _, id in ipairs(IDS) do
      local rule = Rule(w, id)
      ok(rule, id)
      eq(rule.adapter, "EllesmereUI", id .. " adapter")
      eq(rule.when[1], SKIN, id .. " watches Blizzard Skins+")
      eq(rule.when[2], "YUI", id .. " owner")
    end
    ok(Rule(w, "euibs.tooltips").early, "tooltip rule runs before Blizzard Skins+ reads it at login")
    eq(#w.ns.ValidatePolicy(w.ns.policy, w.ns.adapters), 0, "policy validates")
  end)

  test("Blizzard Skins+ tooltip handling is off before login with no reload", function()
    local w = Stubs.Fresh(ADDON_ROOT, { loaded = Loaded(), beforeGuard = function()
      EllesmereUIDB = { reskinPopupsMenus = true, tooltipItemLevel = true, profiles = {} }
    end })
    eq(EllesmereUIDB.customTooltips, false, "tooltip master off before PLAYER_LOGIN")
    eq(EllesmereUIDB.tooltipHideHealthStrip, false, "health strip kept")
    eq(EllesmereUIDB.reskinPopupsMenus, true, "popup and menu skins kept")
    eq(EllesmereUIDB.tooltipItemLevel, true, "its own tooltip options are kept")
    w.Login()
    ok(not ChatContains(w, "/reload"), "no reload")
  end)

  test("Blizzard Skins+ tooltip handling switched back on after login is reverted with a reload", function()
    local w = Stubs.Fresh(ADDON_ROOT, { loaded = Loaded(), beforeGuard = function()
      EllesmereUIDB = { profiles = {} }
    end })
    w.Login()
    local applied = 0
    EllesmereUI = { _applyTooltipHealthStrip = function() applied = applied + 1 end }
    EllesmereUIDB.customTooltips = nil
    w.Tick()
    eq(EllesmereUIDB.customTooltips, false, "unset counts as on and is written off")
    ok(ChatContains(w, "Blizzard Skins+: Tooltip handling"), "reported in chat")
    ok(ChatContains(w, "/reload"), "asks for a reload once Blizzard Skins+ has set up tooltips")
    EllesmereUIDB.tooltipHideHealthStrip = true
    w.Tick()
    eq(EllesmereUIDB.tooltipHideHealthStrip, false, "health strip shown again")
    ok(applied > 0, "health strip applied live")
  end)

  test("Blizzard Skins+ bulk buy and mail alt list stay off while YUI loads", function()
    local w = Stubs.Fresh(ADDON_ROOT, { loaded = Loaded(), beforeGuard = function()
      EllesmereUIDB = { customTooltips = false, tooltipHideHealthStrip = false, profiles = {} }
    end })
    w.Login()
    eq(StatusOf(w.ns.Check(), "euibs.bulkbuy"), "off", "unset bulk buy is off")
    eq(StatusOf(w.ns.Check(), "euibs.mailalts"), "off", "unset alt list is off")
    EllesmereUIDB.merchantBulkBuy, EllesmereUIDB.mailAltList = true, true
    EllesmereUIDB.mailAltListSort = "name"
    w.Tick()
    eq(EllesmereUIDB.merchantBulkBuy, false, "bulk buy off")
    eq(EllesmereUIDB.mailAltList, false, "alt list off")
    eq(EllesmereUIDB.mailAltListSort, "name", "its cog options are kept")
    ok(not ChatContains(w, "/reload"), "both read their switch on use")
  end)

  test("Blizzard Skins+ rules are inactive without it or without YUI, and blocked without settings", function()
    for _, loaded in ipairs({ Loaded(false), Loaded(true, false) }) do
      local w = Stubs.Fresh(ADDON_ROOT, { loaded = loaded, beforeGuard = function()
        EllesmereUIDB = { merchantBulkBuy = true, profiles = {} }
      end })
      w.Login()
      eq(EllesmereUIDB.customTooltips, nil, "tooltips untouched")
      eq(EllesmereUIDB.merchantBulkBuy, true, "bulk buy untouched")
      for _, id in ipairs(IDS) do eq(StatusOf(w.ns.Check(), id), "inactive", id) end
    end
    local w = Stubs.Fresh(ADDON_ROOT, { loaded = Loaded() })
    eq(StatusOf(w.ns.Check(), "euibs.tooltips"), "blocked", "no EllesmereUIDB yet")
  end)

  test("installed Blizzard Skins+ and YUI read the guarded switches as the rules assume", function()
    local addons = ADDON_ROOT .. "../"
    local toc = ReadFile(ADDON_ROOT .. "OverlapSettingsGuard.toc")
    ok(toc:match("## OptionalDeps:[^\n]*EllesmereUIBlizzardSkin"), "guard loads after Blizzard Skins+")
    local frames = addons .. SKIN .. "/Frames/Unmigrated/"
    local anchor = ReadFile(frames .. "EUI_BlizzardSkin_TooltipAnchor.lua")
    ok(anchor:find("if EllesmereUIDB and EllesmereUIDB.customTooltips == false then return false end", 1, true),
      "the fixed tooltip anchor stands down when the tooltip master is off")
    local skin = ReadFile(frames .. "EUI_BlizzardSkin_TooltipSkin.lua")
    ok(skin:find('f:RegisterEvent("PLAYER_LOGIN")', 1, true) and skin:find("if _enabled() then", 1, true),
      "the tooltip master is read once at PLAYER_LOGIN")
    local visibility = ReadFile(frames .. "EUI_BlizzardSkin_TooltipVisibility.lua")
    ok(visibility:find("EllesmereUIDB.tooltipHideHealthStrip == false", 1, true), "health strip hidden unless false")
    ok(visibility:find("EllesmereUI._applyTooltipHealthStrip = function()", 1, true), "health strip applies live")
    ok(ReadFile(frames .. "EllesmereUIBlizzardSkin_MerchantBulkBuy.lua")
      :find("return EllesmereUIDB and EllesmereUIDB.merchantBulkBuy == true", 1, true), "bulk buy opt-in, read on use")
    ok(ReadFile(frames .. "EllesmereUIBlizzardSkin_MailAlts.lua")
      :find("return EllesmereUIDB and EllesmereUIDB.mailAltList == true", 1, true), "alt list opt-in, read on use")
    local cursor = ReadFile(addons .. "YUI/Components/MouseEnhancement/TooltipCursor.lua")
    ok(cursor:find("tooltipCursorEnabled", 1, true), "YUI anchors tooltips to the cursor by its own switch")
    local trade = ReadFile(addons .. "YUI/Core/Defaults_Forever.lua")
    ok(trade:find("batchBuy = true,", 1, true), "YUI's batch buy is on by default")
  end)

  test("installed EllesmereUI keeps retail's friends window off Forever and auto-accept off by default", function()
    local addons = ADDON_ROOT .. "../"
    ok(ReadFile(addons .. SKIN .. "/" .. SKIN .. ".toc")
      :find("Frames\\EUI_BlizzardSkin_FriendsFrame.lua [AllowLoadGameType standard]", 1, true), "friends window is retail only")
    ok(ReadFile(addons .. "EllesmereUI/EllesmereUI.toc")
      :find("EllesmereUI_FriendsMove.lua [AllowLoadGameType standard]", 1, true), "its one-time move is retail only")
    ok(ReadFile(addons .. "EllesmereUI/EllesmereUI_FriendsMove.lua")
      :find("if EUI_CLIENT_FOREVER == true then return end", 1, true), "the move also stops itself on Forever")
    ok(ReadFile(addons .. SKIN .. "/Frames/EUI_BlizzardSkin_FriendsCard.lua")
      :find("autoAcceptFriendInvites = false, autoAcceptGuildInvites = false,", 1, true), "group invites are not auto-accepted")
  end)
end
