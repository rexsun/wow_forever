local _, OSG = ...

OSG.policy = {
  {
    id = "yui.nameplateoutline", adapter = "YUI", key = "NameplateOutline",
    label = "YUI: Nameplate font outline", when = { "YUI", "EllesmereUINameplates" },
    reason = "EllesmereUI owns nameplate fonts and styling.",
  },
  {
    id = "yui.friendlynameplates", adapter = "YUI", key = "FriendlyNameplates",
    label = "YUI: Linked friendly nameplates", when = { "YUI", "EllesmereUINameplates" },
    reason = "EllesmereUI owns friendly nameplate visibility; YUI must not synchronize its CVars.",
  },
  {
    id = "eui.classpower", adapter = "EllesmereUI", key = "ClassPower",
    label = "EllesmereUI: Player frame combo points", when = { "EllesmereUIUnitFrames", "YUI" },
    reason = "YUI's HUD owns combo points in the middle of the screen; do not duplicate them on the player or target frame.",
  },
  {
    id = "yui.playerhealth", adapter = "YUI", key = "PlayerHealth",
    label = "YUI: Player health HUD bar", when = { "YUI", "EllesmereUIUnitFrames" },
    reason = "EllesmereUI unit frames own player health; do not duplicate it in YHUD.",
  },
  {
    id = "yui.playercast", adapter = "YUI", key = "PlayerCast",
    label = "YUI: Player cast HUD bars", when = { "YUI", "EllesmereUIUnitFrames" },
    reason = "EllesmereUI owns the player castbar; YHUD cast selections, cast-only groups and native castbar suppression stay off.",
  },
  {
    id = "yui.chatkeywordfilter", adapter = "YUI", key = "ChatKeywordFilter",
    label = "YUI: Chat keyword filter", when = { "YUI", "GearInsight_Forever" },
    reason = "GearInsight owns level-up announcement filtering (/gi lvlmute); YChat must not also hide player messages by keyword.",
  },
  {
    id = "eui.nameplatepower", adapter = "EllesmereUI", key = "NameplatePower",
    label = "EllesmereUI: Nameplate class power", when = { "EllesmereUINameplates", "EllesmereUIUnitFrames" },
    reason = "Combo points already show on the YUI HUD or the EllesmereUI player frame; do not duplicate them on the target nameplate.",
  },
  {
    id = "eui.itemleveltip", adapter = "EllesmereUI", key = "ItemLevelTooltip",
    label = "EllesmereUI: Item level on item tooltips", when = { "EllesmereUI", "YUI" },
    reason = "YUI's item tooltips already show the item level.",
  },
  -- Blizzard Skins+ (EllesmereUIBlizzardSkin, added 2026-12-17) keeps its window, popup and menu
  -- skins; YUI keeps the tooltips and the two features Blizzard Skins+ only offers opt-in.
  {
    id = "euibs.tooltips", adapter = "EllesmereUI", key = "BlizzSkinTooltips", early = true, needsReload = true,
    label = "EllesmereUI Blizzard Skins+: Tooltip handling", when = { "EllesmereUIBlizzardSkin", "YUI" },
    reason = "YUI owns tooltips, including its cursor anchor; Blizzard Skins+ would pin them to its own fixed anchor and hide their health bar.",
  },
  {
    id = "euibs.bulkbuy", adapter = "EllesmereUI", key = "BlizzSkinBulkBuy",
    label = "EllesmereUI Blizzard Skins+: Merchant bulk buy", when = { "EllesmereUIBlizzardSkin", "YUI" },
    reason = "YUI's merchant batch buy owns buying several stacks; both would open a quantity window on the same click.",
  },
  {
    id = "euibs.mailalts", adapter = "EllesmereUI", key = "BlizzSkinMailAlts",
    label = "EllesmereUI Blizzard Skins+: Mail alt list", when = { "EllesmereUIBlizzardSkin", "YUI" },
    reason = "YUI's mail contacts panel owns the recipient list beside Send Mail; both would sit on the same edge.",
  },
  {
    id = "gi.friendlynameplates", adapter = "GearInsight", key = "FriendlyNameplates",
    label = "GearInsight: Automatic friendly nameplates", when = { "GearInsight_Forever", "EllesmereUINameplates" },
    reason = "EllesmereUI owns friendly nameplate visibility; GearInsight must not change its CVars.",
  },
  {
    id = "gi.combathud", adapter = "GearInsight", key = "CombatHUD",
    label = "GearInsight: Cooldown, DoT and proc HUD", when = { "GearInsight_Forever", "YUI" },
    reason = "YUI owns cooldown and combat HUD tracking; GearInsight rotation advice remains available.",
  },
  {
    id = "gi.resources", adapter = "GearInsight", key = "CombatHUD",
    label = "GearInsight: Power and combo-point HUD", when = { "GearInsight_Forever", "EllesmereUIUnitFrames" },
    reason = "EllesmereUI's player frame and YUI's HUD already show player power and combo points; the combined GearInsight HUD stays off.",
  },
  {
    id = "gi.levelingstats", adapter = "GearInsight", key = "LevelingStats",
    label = "GearInsight: Floating leveling statistics", when = { "GearInsight_Forever", "YUI" },
    reason = "YUI owns the experience display; GearInsight's main leveling plan remains available.",
  },
  {
    id = "gi.actionbaredits", adapter = "GearInsight", key = "ActionBarEditing",
    label = "GearInsight: Action-bar and keybinding edits", when = { "GearInsight_Forever", "YUI" },
    reason = "YUI owns action bars and bindings; GearInsight's key display is read-only and macro import remains available.",
  },
  {
    id = "gi.cityplates", adapter = "GearInsight", key = "CityPlates",
    label = "GearInsight: Friendly nameplates hidden in capitals", when = { "GearInsight_Forever", "EllesmereUINameplates" },
    reason = "EllesmereUI owns friendly nameplate visibility; GearInsight must not change its CVars.",
    early = true,
  },
  {
    id = "gi.itemlevel", adapter = "GearInsight", key = "ItemLevel",
    label = "GearInsight: Item level on the character panel, bags and tooltips", when = { "GearInsight_Forever", "YUI" },
    reason = "YUI's equipment info owns item level display.",
  },
  {
    id = "yui.flightmarkers", adapter = "YUI", key = "FlightMarkers",
    label = "YUI: World map flight-point markers", when = { "YUI", "MapUtils" },
    reason = "MapUtils owns flight-point pins and greys out undiscovered ones; YUI's other map markers stay on.",
  },
  -- v374: zone-crossing arrows on the world map, which MapUtils already draws.
  {
    id = "yui.crossingmarkers", adapter = "YUI", key = "CrossingMarkers",
    label = "YUI: World map zone-crossing markers", when = { "YUI", "MapUtils" },
    reason = "MapUtils owns zone crossings on the world map; YUI's other map markers stay on.",
  },
  {
    id = "yui.mapreveal", adapter = "YUI", key = "MapReveal",
    label = "YUI: World map unexplored area reveal", when = { "YUI", "MapUtils" },
    reason = "MapUtils owns unexplored areas: its One Map view hides the layer YUI's reveal draws on.",
  },
  {
    id = "yui.auctionhelper", adapter = "YUI", key = "AuctionHelper",
    label = "YUI: Auction house shopping panel", when = { "YUI", "Auctionator" },
    reason = "Auctionator owns auction shopping lists and searches; YUI must not dock a second shopping panel.",
  },
  -- v378 on Forever: in capitals it sets nameplateShowFriendlyPlayers to 0 and back, apart from the linked
  -- friendly nameplates above.
  {
    id = "yui.cityplates", adapter = "YUI", key = "CityNameplates",
    label = "YUI: Hide friendly nameplates in capitals", when = { "YUI", "EllesmereUINameplates" },
    reason = "EllesmereUI owns friendly nameplate visibility; YUI must not switch its console setting on entering a capital.",
  },
  -- v378: on characters up to level 10 it declines party and guild invites from strangers without a click.
  {
    id = "yui.inviteguard", adapter = "YUI", key = "InviteGuard",
    label = "YUI: Invite filter that declines strangers' invites", when = { "YUI", "GearInsight_Forever" },
    reason = "Invites stay with the normal accept dialog; GearInsight's layer network invites come from players you do not know.",
  },
  -- v378: posts the lockout count to party chat without a click; inert until the module is placed on a bar.
  {
    id = "yui.lockoutannounce", adapter = "YUI", key = "LockoutAnnounce",
    label = "YUI: Dungeon Lockout auto-announce to party", when = { "YUI" },
    reason = "Party chat posts stay manual; the module's Announce button still posts on click.",
  },
  -- v383: on by default; puts each newly learned active spell in the first empty slot without a click.
  {
    id = "yui.autoaddspells", adapter = "YUI", key = "AutoAddSpells",
    label = "YUI: Newly learned spells added to the action bars", when = { "YUI" },
    reason = "Empty action-bar slots are filled by hand; YUI's automatic rank upgrades of spells already on the bars stay on.",
  },
  -- v384: on by default, per character; it also replaces Blizzard's score display in battlegrounds.
  {
    id = "yui.battleground", adapter = "YUI", key = "Battleground",
    label = "YUI: Battleground monitor", when = { "YUI", "GearInsight_Forever" },
    reason = "GearInsight's battleground helper already shows the flag carriers, base timers, queue countdown and win forecast; YUI must not draw a second set or hide Blizzard's score display.",
  },
  -- v374: on by default, priced from Auctionator by wrapping Auctionator's own tooltip function.
  {
    id = "yui.disenchantvalue", adapter = "YUI", key = "DisenchantValue",
    label = "YUI: Disenchant value in item tooltips", when = { "YUI", "Auctionator" },
    reason = "Auctionator owns auction prices in tooltips, including its disenchant line; YUI's Enchanting material breakdown stays on.",
  },
  -- Only where the feed prices this character's market: other markets keep Auctionator's own
  -- scan. The setting is account-wide unless Auctionator's per-character config is on.
  {
    id = "auctionator.autoscan", adapter = "Auctionator", key = "Autoscan",
    label = "Auctionator: Automatic full scan when the auction house opens", when = { "Auctionator", "AuctionPriceFeed" },
    applies = function()
      local api = _G.AuctionPriceFeedAPI
      if type(api) ~= "table" or type(api.CoverageGap) ~= "function" then
        return nil, "AuctionPriceFeed publishes no coverage check"
      end
      local gap = api.CoverageGap()
      return gap == nil, gap
    end,
    reason = "AuctionPriceFeed loads the hourly Battle.net price snapshot at each login. The background scan kept the Post button disabled until it finished, lost every price it had gathered when the auction house closed first, and could drop the price of an item searched meanwhile. The Full Scan button and item searches still update prices.",
  },
  {
    id = "dbm.autorespond", adapter = "DBM", key = "AutoRespond",
    label = "DBM: Automatic whisper replies during boss fights and kill/wipe stats", when = { "DBM-Core", "YUI" },
    reason = "YUI owns chat; DBM must not whisper on its own. On by default, DBM answers every whisper from a friend, guildmate or groupmate during a boss fight with the boss, its health and how many are alive, and answers \"status\" whispers the same way.",
  },
  {
    -- Early: DBM checks the role 2 seconds after a group forms, which can come before the
    -- guard's after-login start. DBM.Options exists from DBM-Core's own ADDON_LOADED.
    id = "dbm.autosetrole", adapter = "DBM", key = "AutoSetRole", early = true,
    label = "DBM: Automatic group role from your talents", when = { "DBM-Core", "YUI" },
    reason = "YUI owns group tools; DBM must not change your group role on its own. Since 12.1.28 it replaces the damage role the game gives you on joining a group with the tank or healer role it guesses from your talents, which on Forever are guessed for hybrid classes. Set your role by hand.",
  },
}

-- These follow the guard's chat, group and class-tools owner, YUI. Early, because GearInsight reads
-- them as soon as it loads.
local gearInsightGroup = {
  { id = "layerautoaccept", key = "LayerAutoAccept", label = "Auto-accept guild officers' party invites",
    reason = "Party invites stay with the normal accept dialog." },
  { id = "layerautoinvite", key = "LayerAutoInvite", label = "Auto-invite guildmates who ask for your layer",
    reason = "Invites stay manual; YUI keeps its own optional keyword auto-invite." },
  { id = "layerautoleave", key = "LayerAutoLeave", label = "Auto-leave the party after a layer change",
    reason = "Leaving a party stays manual." },
  { id = "groupautoload", key = "GroupAutoLoad", label = "Group module auto-load at login and in any group, with the thank-you popup",
    reason = "The Group module loads only when its tab, slash command or minimap entry is used." },
  { id = "questshare", key = "QuestShare", label = "Quest-progress sharing to guild and nearby players",
    reason = "GearInsight must not send your level, class, map position and quest progress every 30 seconds." },
  { id = "magewater", key = "MageWater", label = "Mage water helpers: thank-you whisper after trades and nearby-Mage popup",
    reason = "YUI owns chat; GearInsight must not whisper on its own, and its Mage module loads only when used." },
  { id = "lowrank", key = "LowRank", label = "Low-rank spell checker: whispers and party/raid call-outs to groupmates",
    reason = "YUI owns chat and spell ranks; GearInsight must not whisper or name groupmates in group chat on its own." },
  { id = "buffask", key = "BuffAsk", label = "Buff requests: dungeon ask or auto-post, soulstone reminder and nearby-player popup",
    reason = "YUI owns chat; GearInsight must not post buff requests to group chat on its own." },
  { id = "pallyfloat", key = "PallyFloat", label = "Floating one-click Paladin blessing button",
    reason = "YUI owns action bars and bindings and has its own raid blessing bar; GearInsight's Blessings page stays available." },
  { id = "tradereceipt", key = "TradeReceipt", label = "Trade receipt whisper after every trade",
    reason = "YUI owns chat; GearInsight must not whisper your trade partner on its own." },
  { id = "mounttrinket", key = "MountTrinket", label = "Carrot on a Stick swap on mount, Hyjal Postal Buckle swap while swimming, and the carrot icon",
    reason = "Equipment changes stay manual; GearInsight must not swap trinkets when you mount, dismount or swim." },
  { id = "auraremind", key = "AuraRemind", label = "Paladin no-aura reminder bar",
    reason = "YUI owns action bars and class tool bars; GearInsight must not add a cast bar of its own." },
  { id = "ammoremind", key = "AmmoRemind", label = "Hunter ammo reminder: icon, city alerts and vendor button",
    reason = "YUI's HUD shows the equipped ammo count; GearInsight's Ammo page stays available." },
  { id = "xpprep", key = "XpPrep", label = "Departure checklist that opens in cities and inns",
    reason = "YUI owns the experience display; GearInsight's checklist page stays available." },
  { id = "selljunk", key = "SellJunk", label = "Sell-junk panel at every merchant and automatic grey selling",
    reason = "YUI owns junk selling at merchants." },
  -- 1.6.x: both equip a trinket without a click.
  { id = "aspecttrinket", key = "AspectTrinket", label = "Hunter aspect trinket swap (Hyjal Postal Buckle with Cheetah or Pack)",
    reason = "Equipment changes stay manual; GearInsight must not swap trinkets when an aspect starts or ends." },
  { id = "commissiontrinket", key = "CommissionTrinket", label = "Argent Dawn Commission auto-equip in the Plaguelands",
    reason = "Equipment changes stay manual; GearInsight must not equip the Commission on its own." },
  -- 1.15.10 adds a Lone Wolf "dismiss your pet" icon with a message and sound in raids.
  { id = "hunterremind", key = "HunterRemind", label = "Hunter Trueshot Aura, aspect and Lone Wolf pet reminder icons",
    reason = "YUI's class-tools bar owns Hunter aspects, auras and pet commands; GearInsight must not add click-to-cast icons of its own." },
  { id = "slotdurability", key = "SlotDurability", label = "Durability on character equipment slots",
    reason = "YUI already shows durability on the character equipment slots." },
  -- 1.9.x: both post to visible group chat without a click after a quest-mate invite.
  { id = "groupwelcome", key = "GroupWelcome", label = "Party/raid welcome for quest-mate invitees and the \"time saved\" post",
    reason = "YUI owns chat; GearInsight must not post to party or raid chat on its own." },
  -- 1.13.x: shown whenever a trinket is worn; nil reads as on. 1.15.0 loads it at every login and adds a
  -- Hyjal bar with a chat line that offers its best trinket for the zone.
  { id = "trinketwin", key = "TrinketWin", label = "Trinket window with use buttons and swap menu, and the Hyjal trinket bar",
    reason = "YUI's HUD already shows both equipped trinkets with their cooldowns; GearInsight must not add a second trinket window or a trinket bar of its own." },
  -- 1.14.13: raid marks without a click while leader or assistant; the raid notice is off by default.
  { id = "fungalmark", key = "FungalMark", label = "Automatic Fungal Infection raid marks and raid notice",
    reason = "YUI owns group tools and the raid-marker bar; GearInsight must not set raid marks on its own." },
  -- 1.14.13: off by default; a backstop because each invites, whispers or moves players without a click.
  -- 1.15.0 adds roster detection, off by default, which invites roster members and converts to a raid.
  -- 1.15.5 adds an open mode, off by default, that invites anyone who whispers the keyword.
  { id = "raidautoinv", key = "RaidAutoInv", label = "Raid auto-invite by keyword or roster, auto-reply whispers and auto-arranged groups",
    reason = "YUI owns chat and group tools; invites, replies and group moves stay manual." },
  -- 1.15.16: a second auto-invite in a module of its own; off by default, held as the same backstop.
  { id = "whisperinv", key = "WhisperInv", label = "Whisper auto-invite for 5-man, raid and world groups, with auto-reply whispers",
    reason = "YUI owns chat and has its own optional keyword auto-invite; GearInsight must not invite whoever whispers a keyword, convert the party to a raid or whisper replies on its own." },
  -- 1.14.13: loads with the Group module and opens its panel at every instance entry.
  { id = "lockout", key = "Lockout", label = "Instance cap tracker and its panel at every instance entry",
    reason = "YUI's Dungeon Lockout info-bar module owns the hourly instance count." },
  -- 1.14.13: a one-time migration switches the wheel on, with a clickable consumable dock on screen.
  { id = "wheel", key = "Wheel", label = "Consumable wheel and its on-screen dock",
    reason = "YUI owns action bars and its consumables bar; the wheel stays off as before 1.14.13." },
  -- 1.14.13: Hunters with Improved Tracking get an icon, message and sound.
  { id = "trackremind", key = "TrackRemind", label = "Hunter tracking reminder icon, message and sound",
    reason = "YUI's class-tools bar owns Hunter tracking and aspects." },
  -- 1.14.18: grouped Warlocks get a bar, centre text, chat line and sound at each instance entry.
  { id = "soulstone", key = "Soulstone", label = "Warlock soulstone reminder: bar, centre text, chat line and sound in group instances",
    reason = "YUI's class-tools bar owns the Warlock soulstone; GearInsight's soulstone tracker stays available." },
  -- 1.14.20: hands in Alterac Valley quests and takes the reward at every gossip and quest page.
  { id = "avturnin", key = "AVTurnIn", label = "Automatic Alterac Valley quest turn-ins",
    reason = "YUI's AutoGossip owns quest turn-ins; GearInsight must not hand in quests or take rewards on its own. Its AV map and other AV alerts stay available; summon progress, read from the turn-in pages, is lost with it." },
  -- 1.15.0: the strip loads the Raid module at every bank visit unless bankAlert is false.
  { id = "raidprep", key = "RaidPrep", label = "Raid prep consumables strip at the bank and login reminder banner",
    reason = "YUI Bags owns the bank window; GearInsight must not open a strip beside it or a banner at login on its own. /gi prep still opens the raid prep page." },
  -- 1.15.5: nil reads as on. The Raid module opens the monitor in raids and, in Hyjal Summit, the leader bars.
  { id = "raidtools", key = "RaidTools", label = "Warlock curse monitor with its missing-curse sound, and raid bars that open by themselves in Hyjal Summit",
    reason = "YUI owns group tools; GearInsight must not open leader bars or play a warning sound in raids on its own. /gi curse, /gi bossgrp and /gi tools still open them." },
  -- 1.15.5: nil reads as on. Loads the Bag module at every trade and mailbox.
  { id = "tradelog", key = "TradeLog", label = "Trade and mail log with trade alerts",
    reason = "YUI's Trade History owns the trade log; GearInsight must not keep a second one, record your mail or show alerts over a trade. /gi trade still opens its window." },
  -- 1.15.10: nil reads as on. Checked on every target change, zone change and end of combat.
  { id = "ammoswap", key = "AmmoSwap", label = "Hunter ammo swap (epic ammo for raid bosses, cheap ammo elsewhere)",
    reason = "Equipment changes stay manual; GearInsight must not equip other ammo on its own. /gi ammoswap boss and /gi ammoswap cheap still switch by hand." },
  -- 1.15.10: nil reads as on. Opens with every character and inspect window.
  { id = "gearside", key = "GearSide", label = "Gear insight panel beside the character and inspect windows",
    reason = "YUI's gear summary card owns that edge of both windows; the GI button on both windows still opens the panel for a look." },
  -- 1.15.10: nil reads as on. Listing rides on the click that sends a recruit message.
  { id = "lfglist", key = "LfgList", label = "Group finder listing added when a recruit message is sent",
    reason = "YUI's Group Finder+ owns group finder listings; GearInsight must not list a dungeon or replace your listing along with a chat message." },
}

-- Early, because each is read when its window, tooltip or button first appears after login.
local gearInsightOwned = {
  { id = "dungeonnav", key = "DungeonNav", owner = "MapUtils", label = "Dungeon guide that opens in every dungeon",
    reason = "MapUtils owns dungeon maps with boss pins; /gi 导航 still opens GearInsight's guide." },
  { id = "auctionpricetip", key = "AuctionPriceTip", owner = "Auctionator", label = "Auction-versus-vendor line in item tooltips",
    reason = "Auctionator owns auction prices in tooltips." },
  { id = "profshopping", key = "ProfShopping", owner = "Auctionator", label = "Profession shopping list and button at merchants and the auction house",
    reason = "Auctionator owns auction shopping lists and searches; GearInsight's profession pages stay available." },
  -- 1.14.6: read each time the auction house opens.
  { id = "raidsupply", key = "RaidSupply", owner = "Auctionator", label = "Raid supplies window that opens with the auction house",
    reason = "Auctionator owns auction shopping lists and searches; the Raid supplies button on the auction house still opens it." },
  -- 1.14.13: read on raid entry and at each pull.
  { id = "combatlog", key = "CombatLog", owner = "Details", label = "Advanced combat logging CVar and combat log recording in raids",
    reason = "Details owns combat analysis; GearInsight must not change a console setting or start writing the combat log on its own." },
  { id = "deathlog", key = "DeathLog", owner = "Details", label = "Raid death log",
    reason = "Details owns combat analysis, including its death log." },
  { id = "bosswarn", key = "BossWarn", owner = "DBM-Core", label = "Heaven's Wrath countdown, flash and sound",
    reason = "DBM owns boss warnings and timers." },
  -- 1.15.1 adds a boss tips card that opens at the pull.
  { id = "raidcmd", key = "RaidCmd", owner = "DBM-Core", label = "Raid command boss alerts, boss panel, entrance tip, boss tips card and recap card",
    reason = "DBM owns boss warnings and timers; the leader tools stay available." },
  -- 1.14.16: also loads the Raid module at every raid entry, past the raid switches above.
  { id = "wostears", key = "WosTears", owner = "DBM-Core", label = "Corrupted Tears wave timer, alert and sound (Well of Sorrow)",
    reason = "DBM owns boss warnings and timers." },
  { id = "bagbuttons", key = "BagButtons", owner = "YUI", label = "Clean-up and sell-junk buttons on bag windows",
    reason = "YUI Bags owns the bag windows and YUI owns junk selling; GearInsight's Bag page stays available." },
}

for _, setting in ipairs(gearInsightOwned) do
  OSG.policy[#OSG.policy + 1] = {
    id = "gi." .. setting.id, adapter = "GearInsight", key = setting.key,
    label = "GearInsight: " .. setting.label, reason = setting.reason,
    when = { "GearInsight_Forever", setting.owner }, early = true,
  }
end

for _, setting in ipairs(gearInsightGroup) do
  OSG.policy[#OSG.policy + 1] = {
    id = "gi." .. setting.id, adapter = "GearInsight", key = setting.key,
    label = "GearInsight: " .. setting.label, reason = setting.reason,
    when = { "GearInsight_Forever", "YUI" }, early = true,
  }
end

local foreverEssentials = {
  { id = "spelluprank", key = "SpellUprank", owner = "YUI", label = "Spell uprank", reason = "YUI owns action bars and upgrades spell ranks on them." },
  { id = "mapreveal", key = "MapReveal", owner = "YUI", label = "World map reveal", reason = "YUI or MapUtils already reveals unexplored areas." },
  { id = "mapfade", key = "MapFade", owner = "YUI", label = "World map fade", reason = "YUI owns world map fading while moving." },
  { id = "junkitems", key = "JunkItems", owner = "YUI", label = "Junk items window", reason = "YUI owns junk selling at merchants." },
  { id = "classicspellbook", key = "ClassicSpellbook", owner = "YUI", label = "Classic spellbook", reason = "YUI owns the spellbook and talent window handling." },
  { id = "classictalents", key = "ClassicTalents", owner = "YUI", label = "Classic talents", reason = "YUI owns the spellbook and talent window handling; GearInsight plans talents." },
  { id = "maptravel", key = "MapTravel", owner = "YUI", label = "World map travel markers", reason = "YUI's map markers already show portals, transports and points of interest." },
  { id = "zonelevels", key = "ZoneLevels", owner = "MapUtils", label = "World map zone levels and fishing skill", reason = "MapUtils owns zone level and fishing skill labels on the world map." },
  { id = "gatherskill", key = "GatherSkill", owner = "GatherLite", label = "Gathering skill in tooltips", reason = "GatherLite always adds the skill a herb or ore node needs to its tooltip." },
  { id = "skinningskill", key = "GatherSkinning", owner = "GearInsight_Forever", label = "Skinning skill on corpse tooltips", reason = "GearInsight adds the skill a skinnable creature needs to its tooltip by default." },
  { id = "ingamenav", key = "InGameNavigation", owner = "WaypointUI", label = "Show Waypoints in the World", reason = "Waypoint UI owns the in-world waypoint, distance and edge arrow on the game's navigation frame." },
  -- 10.0.9: switching it off puts back the value it found, which can undo YUI's hold.
  -- 10.2.3: the same switch also sparkles herbs, ore and corpses and holds soft-interact CVars that YUI's
  -- Interaction Glow holds the other way.
  { id = "lootsparkles", key = "LootSparkles", owner = "YUI", label = "Sparkles (quest items, herbs, ore and corpses)", reason = "YUI's Quest Loot Sparkles already keeps the loot-effect setting on, and YUI's Interaction Glow owns the soft-interact settings." },
  -- 10.1.4: both off by default; switched on, they buy or place actions without a click.
  { id = "restock", key = "Restock", owner = "YUI", label = "Restock at Vendors", reason = "YUI's merchant auto-restock owns buying at merchants; both on could buy the same item twice." },
  { id = "syncactionbars", key = "SyncActionBars", owner = "YUI", label = "Sync Action Bars", reason = "YUI owns action bars; Sync Action Bars rewrites and empties slots on every talent switch." },
}

for _, setting in ipairs(foreverEssentials) do
  OSG.policy[#OSG.policy + 1] = {
    id = "euife." .. setting.id, adapter = "ForeverEssentials", key = setting.key,
    label = "EllesmereUI Forever Essentials: " .. setting.label, reason = setting.reason,
    when = { "EllesmereUIForeverEssentials", setting.owner },
  }
end

local mapUtilsSettings = {
  { id = "worldmapmove", key = "WorldMapMove", label = "World map moving", reason = "YUI owns the world map position." },
  { id = "worldmapscale", key = "WorldMapScale", label = "World map scaling", reason = "YUI owns the world map scale." },
  { id = "worldmapfade", key = "WorldMapFade", label = "World map fade while moving", reason = "YUI owns world map fading while moving." },
  { id = "pierpins", key = "PierPins", label = "World map pier, zeppelin and tram pins", reason = "YUI's map markers already show docks, zeppelin towers and the tram." },
  -- 1.7.15: no other addon shows friends, but either switch greets every online friend with hidden
  -- addon whispers at login, and sharing then sends them your map position; YUI owns chat.
  { id = "friendshare", key = "FriendShare", label = "Share my position with friends", reason = "YUI owns chat; MapUtils must not send your map position to friends by hidden whispers." },
  { id = "friendpins", key = "FriendPins", label = "Friends on the map", reason = "YUI owns chat; showing friends greets every online friend with hidden addon whispers at each login." },
  -- 1.10.14: the same for character communities, which the 2026-11-30 group/guild decision does not cover:
  -- either switch greets up to 50 online community members by hidden whispers at login and on every
  -- community event, and sharing then sends your map position to those who answer.
  { id = "communityshare", key = "CommunityShare", label = "Share my position with community members", reason = "YUI owns chat; MapUtils must not send your map position to community members by hidden whispers." },
  { id = "communitypins", key = "CommunityPins", label = "Community members on the map", reason = "YUI owns chat; showing community members greets every online member with hidden addon whispers at login and on community changes." },
  -- 1.9.x: a groupmate's open dungeon map asks for positions, which starts this client's flight-point
  -- scan (moving Waypoint UI's marker) and hidden position messages to the group, with no click.
  { id = "instancegrouppos", key = "InstanceGroupPos", label = "Group positions on dungeon maps", reason = "YUI owns chat and group; MapUtils must not send your dungeon position to the group by hidden addon messages whenever a groupmate opens a dungeon map." },
  -- Not guarded since 0.27.0: 1.8.4's player position on dungeon maps (INSTANCEPLAYERPOS) is a chosen
  -- feature; its flight-point super-tracking moves Waypoint UI's marker only while that map is open.
  -- 1.10.0: GearInsight never pops its rare window in instances, so MapUtils' dungeon alerts stay.
  { id = "rarealertworld", key = "RareAlertWorld", owner = "GearInsight_Forever", label = "Rare alerts in the open world", reason = "GearInsight already pops a window for open-world rares; MapUtils keeps its dungeon rare alerts." },
  -- 1.10.1: it yields only to DaylightUI nameplates, so it would draw beside EllesmereUI's quest indicator.
  { id = "questnameplates", key = "QuestNameplates", owner = "EllesmereUINameplates", label = "Quest icons and progress on enemy nameplates", reason = "EllesmereUI owns nameplates and already shows quest objectives on them." },
  { id = "npcservices", key = "NpcServices", label = "NPC service pins on the world map and minimap", reason = "YUI's map markers already show banks, inns, auction houses, trainers and other services." },
  -- 1.10.90: MapUtils writes a missing value as on at login for every profile that is not new.
  { id = "searchwidget", key = "SearchWidget", label = "Map search bar", reason = "YUI owns the world map window; MapUtils switches this bar on by itself after an update." },
}

-- Early, because MapUtils applies its map window and fade settings at PLAYER_LOGIN.
for _, setting in ipairs(mapUtilsSettings) do
  OSG.policy[#OSG.policy + 1] = {
    id = "mu." .. setting.id, adapter = "MapUtils", key = setting.key,
    label = "MapUtils: " .. setting.label, reason = setting.reason,
    when = { "MapUtils", setting.owner or "YUI" }, early = true, needsReload = true,
  }
end
