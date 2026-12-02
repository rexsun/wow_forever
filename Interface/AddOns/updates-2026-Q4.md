# WoW: Forever add-on updates, 2026 Q4

This log records changes made from October to December 2026 in `World of Warcraft/_forever_/Interface/AddOns` (previously `_classic_beta_`). See [readme.md](readme.md) for the current inventory and sources, and [CHANGELOG.md](../CHANGELOG.md) for the list of quarterly logs.

## 2026-12-02 - Update EllesmereUI and MapUtils (OverlapSettingsGuard 0.31.0)

- Update the EllesmereUI suite 10.0.3 to 10.0.5 ([file 9966979](https://www.curseforge.com/wow/addons/ellesmereui/files/9966979), 2026-12-02) and MapUtils 1.9.11 to 1.10.0 (forever build, [file 9972579](https://www.curseforge.com/wow/addons/maputils/files/9972579), 2026-12-02). Both are stable releases. Only the seven installed EllesmereUI folders were replaced. Every TOC still lists Interface 16001: EllesmereUI's TOCs change only the version line, and MapUtils' adds `rarealert.lua` and longer notes. No game-type load condition, dependency or SavedVariables declaration changed. New files: two EllesmereUI border textures; MapUtils' `rarealert.lua`, three D4Lib UI files (cards, help tip, wizard, loaded from `D4UI.xml`) and eight preview images. New files load only after a full client restart. YUI v371, Auctionator 358, !BugGrabber, Bagnon, GatherLite, Lueur, Waypoint UI and You Don't Need This were already current.
- Held:
  - GearInsight Forever 1.6.7-1.8.1 ([file 9973377](https://www.curseforge.com/wow/addons/gearinsight-forever/files/9973377) is the newest) are published only on the beta channel; 1.6.3 stays installed.
  - Details has only alpha builds since 15450.172, and Skinner has nothing newer than beta12.71139.2.
- Guard 0.31.0, 72 rules:
  - Added `mu.rarealertworld` (`RAREALERT_WORLD`, while MapUtils and GearInsight load): MapUtils 1.10.0's Rare Alert shows a window and plays the raid-warning sound for a rare seen by nameplate, mouseover or target. GearInsight already pops its own window for the open-world rares it knows (on by default, never in instances), so MapUtils' open-world alerts, off by default, stay off. Its dungeon alerts (`RAREALERT_DUNGEON`, on) have no counterpart and are kept.
  - The MapUtils adapter reads `RAREALERT_WORLD` as off when it is missing and leaves it missing, so first runs stay quiet; only an explicit `true` is reverted. MapUtils rules now take their owner per setting (YUI unless given).
  - Tests: a new test pins the alert's switches and defaults, GearInsight's instance check and default, the early write and the revert after login, and the rule's absence without GearInsight; the first-run and saved-overlap tests cover the field; the rule count is 72. Five tests failed before the change.
- Overlap review, no further rule needed:
  - EllesmereUI 10.0.5: unit and raid frame portrait and background work with a click-gated 3D-portrait performance confirmation on the options pages; the setup wizard's layout step now also places the Battle.net toast and the world refresh timer above the chat (written only when the wizard runs); new profile keys `roundedButtons` and `questBlizzardStyling` are read only by the absent Blizzard Skins+ pages; border frames skip protected `Show` calls in combat. Forever Essentials changes only its version line. No new chat or addon messages, CVar or key-binding writes, equips or login windows.
  - MapUtils 1.10.0: settings split into modules with on/off switches (all on; a switched-off module only hides its features, and the guarded switches still apply); the map preset dialog becomes a two-step setup wizard behind the same `PRESETSHOWN` flag; a one-time tip on the world map's menu button about its Edit Mode appears the first time the map is opened (`EDITMODETIPSHOWN`; it changes nothing unless its button is clicked); Rare Alert's Target and Mark buttons are click-only macros (`/target`, `/tm !8`) and nothing is sent; dungeon and raid pre-quests are tagged in tooltips and their quest-giver pins tinted; Track all dungeon quests joins the quest-count menu (click-only); the four Eastern Plaguelands tower flight points are hidden; saved player/group pin sizes are converted once (100% now matches the former 160%, `INSTANCEPINSCALE_V`). `instance_pos.lua` is rewritten, but its send and request sites are unchanged, as the guard tests confirm; addon-message, channel, Battle.net and CVar call counts are identical to 1.9.11.
  - No new window, dialog or what's-new panel opens by itself at login: MapUtils' wizard and What's New still read `PRESETSHOWN` and `WHATSNEW.enabled`, which `QuietLogin.lua` already sets, so it is unchanged.
- Local patches: all 27 reapply. The MapUtils fade patch is re-anchored: 1.10.0 adds a Map window module gate (`IsModuleEnabled("MAPWINDOW")`) to the fader's `isEnabled` line, and the patch now drops only the `PlayerMovementFrameFader ~= nil or` shortcut and keeps that gate; its test also checks the gate and the `WORLDMAPFADE` read. The EllesmereUI Forever Essentials patches apply unchanged.
- Line endings: every replaced file keeps HEAD's line endings; no conversion was needed.
- Backup: `WoW Addon Backups/_forever_/daily-20261202-130009` (taken by the day's automatic run).
- Verification:
  - 3,229 Lua files under AddOns compile under Lua 5.1; installed files match the releases except the four patched files.
  - 110 guard tests pass; the rule count is 72.
  - 89 pytest tests and the patch check (27 patches) pass.
  - The adoption, sync (99), helper (3) and watcher (27) tests pass, as do the CharacterUIBaseline, profile-compatibility and font-asset scripts.
  - Nothing was run in game or checked at the three supported resolutions.

## 2026-12-01 - Allow the EllesmereUI threat meter (OverlapSettingsGuard 0.30.0)

- Owner decision: EllesmereUI Forever Essentials' threat meter helps with the nameplates, so it is not an overlap with Details_TinyThreat and is allowed. OverlapSettingsGuard drops rule `euife.threatmeter` and its `ThreatMeter` adapter entry; 71 rules remain. `Details_TinyThreat` leaves the guard's `OptionalDeps`, since no rule uses it now.
- The threat meter is off by default (`threatMeter.enabled = false`), and the guard leaves the saved value as it is, so it stays off until switched on under EllesmereUI → Forever Essentials.
- The Forever Essentials adapter now returns a blocked result for a feature it does not guard instead of erroring.
- Tests: a new test keeps an enabled threat meter on with Details_TinyThreat loaded and checks that no rule or adapter covers it; the missing-API test now uses the travel markers; the rule count is 71. Both failed before the change.
- Verification: 109 guard tests (rule count 71), 89 pytest tests, the profile-compatibility and CharacterUIBaseline scripts pass; the guard's Lua files compile under Lua 5.1.
- Nothing was run in game.

## 2026-12-01 - Update EllesmereUI to 10.0.3 (CharacterUIBaseline 0.4.3)

- Update the EllesmereUI suite 9.9.6 to 10.0.3 ([file 9954595](https://www.curseforge.com/wow/addons/ellesmereui/files/9954595), 2026-12-01, stable), which the [day's automatic run](#2026-12-01---update-five-addon-packages) held because only a `QuietLogin.lua` change keeps its 10.0 announcement closed. Only the seven installed folders were replaced. Every TOC still lists Interface 16001 (the list adds 120107); no game-type load condition, dependency or SavedVariables declaration changed. New load entries: the parent adds `EllesmereUI_Motion.lua`, `EllesmereUI_DebugMode.lua`, `EllesmereUI_ClickToEdit.lua`, the setup wizard (`EllesmereUI_SetupWizard.lua` with its Layout, MotionTheme and Windows steps, and `EllesmereUI_LayoutSets.lua`), `EllesmereUI_Release10Popup.lua` and `Bindings.xml`; Nameplates adds `EllesmereUINameplates_MarkerOverlay.lua`; Options adds the Appearance pages and adapters, the Click to Edit engine and its per-module parts, Undo, Shortcuts and Reset/Uninstall pages. New files load only after a full client restart.
- Login windows, suppressed in CharacterUIBaseline 0.4.3 (`QuietLogin.lua`):
  - The 10.0 announcement opens once at the next login on every account whose profiles already hold addon data, which includes this one. `release10IntroShown` is now set.
  - The first-run setup wizard replaces the module and style pickers on a fresh account, is unskippable and ends in a reload. `setupWizardDone` is now set and `setupWizardPending` and `_setupWizardDue` cleared; the wizard otherwise keeps `/eui` shut until it is finished.
  - Both decide at EllesmereUI's `ADDON_LOADED` but read their stamps again 0.5 s after the loading screen, so the load-time and `PLAYER_LOGIN` passes are in time. `/eui10intro` and `/euiwizard` still open them. A new test covers both.
- Guard: no new rule, 72 in total, version unchanged (0.29.0). All 108 tests pass unchanged against 10.0.3; every EllesmereUI key and source line they pin is still there.
- Overlap review, no rule needed:
  - Setup wizard, layout sets, Appearance themes and window skinning act only inside the wizard or the options panel. The window-skinning step shows only with Blizzard Skins+, which is absent, so Skinner keeps the Blizzard windows.
  - Relaxed Animations (`relaxedAnimations`, unset, so off): nothing runs until it is switched on. Its level-up toast belongs to the absent Quality of Life module.
  - Key bindings: `Bindings.xml` declares Toggle Unlock Mode and Toggle Click to Edit, both unbound. Bindings are written only when you set one on the General options page; YUI keeps owning the bindings.
  - Click to Edit Anything (`/euiedit`) and Debug Mode (turns other addons off for one character) start only by hand.
  - Nameplates: Markers In Front of Nameplates (`friendlyMarkersInFront`, off). The enemy-pet nameplate console setting is still written from `showEnemyPets`, now remembered between writes.
  - Forever Essentials: Most Valuable Reward is rewritten under the same setting; Show Solo Player Zones is renamed Show Player Zones in LFG; the loot feed no longer reads a rank-1 class line (Feral Combat) as a skill-up. Fishing Sounds upstream now lowers music and ambience to 30% and raises effects to at least 80%; the local patch still replaces that with its silence-and-full set.
  - No new chat or addon messages (13 send sites, as before), equips, buys or group actions.
- Local patches: all 27 reapply. The Fishing Sounds tooltip patch (Options and zhTW) is re-anchored on 10.0's reworded upstream tooltip, "Boosts sound and lowers music while you fish, even in the background."; the patched text is unchanged. The bobber size and sound-set patches apply unchanged.
- Line endings: every replaced file keeps HEAD's line endings; no conversion was needed.
- Restore point: the previous commit (9.9.6) and `WoW Addon Backups/_forever_/daily-20261201-130010`.
- Verification:
  - 3,225 Lua files under AddOns compile under Lua 5.1; installed files match the release except the three patched files.
  - 108 guard tests pass; the rule count is 72.
  - 89 pytest tests and the patch check (27 patches) pass.
  - The adoption, sync (99), helper (3) and watcher (27) tests pass, as do the CharacterUIBaseline and profile-compatibility scripts. `font-asset-tests.py` now also loads EllesmereUI's real `CurrentFontPath` block (9.9.6 and later map renamed bundled fonts before applying the damage font) instead of failing on its absence, and passes.
  - Nothing was run in game or checked at the three supported resolutions.

## 2026-12-01 - Update five addon packages

- Update YUI v370.2 to v371 (wclbox Forever download, 2026-12-01, extracted with GBK file names; `!YUI_Error` stays uninstalled), Auctionator 357 to 358 ([file 9950251](https://www.curseforge.com/wow/addons/auctionator/files/9950251), 2026-12-01), GatherLite 8.4.19 to 8.4.21 ([file 9952689](https://www.curseforge.com/wow/addons/gatherlite/files/9952689), 2026-12-01), MapUtils 1.9.8 to 1.9.11 (forever build, [file 9951524](https://www.curseforge.com/wow/addons/maputils/files/9951524), 2026-12-01) and Waypoint UI 1.7.5 to 1.7.6 ([file 9943379](https://www.curseforge.com/wow/addons/waypointui/files/9943379), 2026-12-01). All are stable releases. Every TOC still lists Interface 16001: Auctionator's list swaps 120100 for 120107, Waypoint UI's TOCs add a zhCN title, and the others change only the version line. No game-type load condition, dependency or SavedVariables declaration changed. Load manifests add files: YUI's `Products/YQuestTracker/!load.xml` adds `Recipes.lua`, `ExtraObjectives.lua` and `ScenarioExtras.lua`, and `Products/YHUD/!load_Shared.xml` adds `View\SpellIconFeedback.lua`; Waypoint UI's `SupportedAddons.xml` replaces `MapPinEnhanced.lua` (removed) with `Zygor.lua`. MapUtils adds two airship icons. New files load only after a full client restart. !BugGrabber, Bagnon, Lueur, Skinner and You Don't Need This were already current.
- Held:
  - EllesmereUI 10.0.3 ([file 9954595](https://www.curseforge.com/wow/addons/ellesmereui/files/9954595), 2026-12-01; 10.0 to 10.0.3 came out the same day). Its new 10.0 announcement (`EllesmereUI_Release10Popup.lua`) opens by itself at the next login on every account whose profiles already hold addon data, which includes this one; only `EllesmereUIDB.release10IntroShown` stops it. Keeping it closed needs a change to `CharacterUIBaseline/QuietLogin.lua`, which the daily job may not make. 10.0 also adds a setup wizard, click-to-edit, layout sets, motion and appearance themes and key bindings (`Bindings.xml`), to be reviewed when it is installed. 9.9.6 stays installed.
  - GearInsight Forever 1.6.4-1.6.6 ([file 9944615](https://www.curseforge.com/wow/addons/gearinsight-forever/files/9944615) is the newest) are published only on the beta channel; 1.6.3 stays installed.
  - Details has only alpha builds since 15450.172, and Skinner has nothing newer than beta12.71139.2.
- Guard: no new rule, 72 in total, version unchanged (0.29.0). One test pin moved: MapUtils 1.9.11's `IsPinCategoryEnabled` reads `MAUTTAB` directly and caches the `_ENABLED` key name, so the `mu.pierpins` source test now looks for `local db = MAUTTAB`, `ek = key .. "_ENABLED"` and `return db[ek] ~= false`; it failed before the change. Every other YUI, MapUtils, GatherLite and Waypoint UI key, function and source line the guard, its tests and CharacterUIBaseline use is unchanged, including YUI's `Installer.CheckInstall`, `EditMode.CheckAndPromptSwitchToYUI` and `Changelog:CheckVersion`, MapUtils' `PRESETSHOWN` and `WHATSNEW`, and GatherLite's `controlsGuideSeen`.
- Local patches: all 27 reapply unchanged; no anchor moved. YUI's seven font lines and `RANK_FONT` and MapUtils' fade line (`mapframe.lua:1156`) came back as upstream and were patched again.
- Overlap review, no rule needed:
  - YUI v371, on by default: a Hunter class-tools ammo button that glows below 200 rounds (`ammoThreshold`; GearInsight's ammo reminder stays off under `gi.ammoremind`) and a Warlock Soul Link button that glows while the link is missing; both act only on click. Off by default: General and Trade chat-bar buttons (they point the input box at channels already joined and join nothing), drink and bandage buttons on the consumables bar (itself off), missing-buff monitors and a Mage Cold Power preset. The quest tracker, still off, gains recipes, extra objectives, battleground auto-collapse and Polestar links (Polestar is not installed). Target distance keeps its look; the stats panel's new overview opens on right-click. Saved data only gains keys with defaults; Soulstone Resurrection is now off in the HUD's external-buff list. No new chat or addon messages, channel joins, CVar or key-binding writes, equips, buys or group actions.
  - MapUtils 1.9.9-1.9.11: a right-click menu on the quest log's quest count, with no switch (track or untrack all, track a zone, Abandon all grey quests with its own confirmation; You Don't Need This lists the same quests, and both act only on click); quest auto-track (`MAUTTABPC.QUESTAUTOTRACK`, per character, off); a badge on the game's waypoint marker (`WAYPOINTPINICON`, on, display only; Waypoint UI hides that marker while it shows a waypoint); a session-only Follow on group members' map pins; the player widget hidden by default; airship icons for the two Skycutter routes behind the existing transport switches; performance work. Send and CVar call sites are byte-identical to 1.9.8.
  - Waypoint UI 1.7.6: a waypoint sound volume slider (`AudioWaypointSoundVolume`, 100%), right-click to remove its map pins (`RightClickToClear`, on), a draggable navigation overlay, localised distance units and Zygor support (off; Zygor is not installed). `Waypoint_DataProvider.lua`, which the `euife.ingamenav` test reads, is unchanged.
  - GatherLite 8.4.20-8.4.21: node database update; the minimap tooltip setting now also hides its minimap-pin and launcher tooltips. The world-object skill line still has no switch, so `euife.gatherskill` stands.
  - Auctionator 358: the price database is saved in chunks of 10,000 items instead of 5,000; 355 and later read either.
  - No new window, dialog or what's-new panel opens by itself at login in the applied addons, so `QuietLogin.lua` is unchanged.
- Line endings: YUI's `Components/CharacterStatsPanel/Forever.lua` and `Products/YHUD/Product/Defaults.lua` came as LF and keep HEAD's CRLF; `Products/YQuestTracker/NativeTracker.lua` came with one CRLF line and keeps HEAD's LF; `Core/API/PaperDoll.lua`, `Core/Functions.lua`, `YUI_Mists.toc` and `YUI_Wrath.toc` keep HEAD's mixed endings line by line. YUI's three `AddonAssistant` locale files and `Data/Forever.lua`, and GatherLite's four line-ending-only files, keep HEAD's bytes.
- Backup: `WoW Addon Backups/_forever_/daily-20261201-130010` (taken by the day's automatic run).
- Verification:
  - 3,183 Lua files under AddOns compile under Lua 5.1.
  - Installed files match the releases except the patched YUI and MapUtils files.
  - 108 guard tests pass; the rule count is 72.
  - 89 pytest tests, the patch check (27 patches) and the adoption, sync (99), helper (3) and watcher (27) tests pass, as do the CharacterUIBaseline and profile-compatibility scripts. `font-asset-tests.py` stops at the EllesmereUI damage-font step (`CurrentFontPath` is not stubbed); EllesmereUI is unchanged, so that failure predates this update.
  - Nothing was run in game or checked at the three supported resolutions.

## 2026-11-30 - Update EllesmereUI and GearInsight Forever

- Update the EllesmereUI suite 9.9.5 to 9.9.6 ([file 9843031](https://www.curseforge.com/wow/addons/ellesmereui/files/9843031), 2026-11-27) and GearInsight Forever 1.4.20 to 1.6.3 (beta channel, [file 9932898](https://www.curseforge.com/wow/addons/gearinsight-forever/files/9932898), 2026-11-30). GearInsight has never published a stable file; the owner allowed this beta for this update only, and the daily job's stable-only rule is unchanged. Only the seven installed EllesmereUI folders were replaced. GearInsight adds 19 module folders, all installed: Mount, Dura, ClassRogue, ClassWarlock, Bis, BisChain, InspBis, StatThr, BisShare, BuffCheck, BuffAura, Party, PartyUI, GroupRec, LfgScan, RaidComp, QuestFarm, SSMenu and SSPop. All are load-on-demand except the Rogue and Warlock tools, which load only on those classes. Every TOC lists Interface 16001.
- EllesmereUI 9.9.6 loads LibSpecialization on Forever (its TOC dropped the standard-only gate). That was the only reason it was held since 2026-11-27, and it is accepted under the [owner's decision on hidden group data sharing](#2026-11-30---accept-hidden-group-data-sharing). Nothing installed uses the library's data. Other changes: pet frames show debuffs, dispel highlights and Buff Manager indicators; Player Aura Bars gain "Decimals Below" and "Color Below" (both off); the flight timer learns route times locally.
- GearInsight's hidden group messages (BisShare `GIFBIS1`, Party `GIFPS1`, Paladin blessing `GIFPB`) are accepted under the same decision and left on.
- Guard 0.29.0, 72 rules:
  - Added, written before login while YUI loads: `gi.aspecttrinket` (`aspTr.on`: the Hunter aspect trinket swap equips the Hyjal Postal Buckle with Aspect of the Cheetah or the Pack), `gi.commissiontrinket` (`mtComm`: Argent Dawn Commission auto-equip in the Plaguelands), `gi.hunterremind` (`tsRemind.on`, `aspRemind.on`: click-to-cast Trueshot Aura and aspect reminder icons that YUI's class-tools bar covers) and `gi.slotdurability` (`ui.dura`: slot durability that YUI's equipment info shows).
  - Removed by the owner's decision: `gi.guildchatlevel`, so GearInsight's guild, officer, whisper and party level and zone prefixes are on (its default), and `gi.layernetwork`, so the layer network keeps GearInsight's defaults. The auto-accept, auto-invite and auto-leave layer rules stay. The live saved values the removed rules had written (`ui.guildChatLevel`, `ui.whisperChatLevel`, `ui.partyChatLevel`, `layer.on`, `layer.pub`, `layer.helper`, `layer.helperV`) were cleared so GearInsight applies its defaults.
  - Kept at GearInsight's default by the owner's decision: the Rogue poison reminder (`poison.on`).
  - Test pins moved: the mount swap moved from `GearInsight_Forever_Bag` to `GearInsight_Forever_Mount` (still off through `gi.mounttrinket`, now also gloves and boots); the layer auto-invite and auto-leave anchors were reworded; `Keys.RestorePlan` is classed read-only. A new test checks that the guard leaves the chat prefixes and the layer network alone.
- Chat level coverage: GearInsight adds `[level·zone]` only in guild, officer, whisper and party chat, from the guild roster, the group and the friends list. Say, yell, raid, instance and public channels get no prefix, and no installed addon offers one.
- Local patches: all 27 reapply unchanged.
- Line endings: every replaced file keeps HEAD's line endings; no conversion was needed.
- Verification:
  - 3,178 Lua files under AddOns compile under Lua 5.1.
  - 108 guard tests pass; the rule count is 72. Removing any one new rule makes the rule tests fail.
  - 89 pytest tests, the patch check (27 patches) and the adoption, sync (99), helper (3) and watcher (27) tests pass.
  - Nothing was run in game or checked at the three supported resolutions.

## 2026-11-30 - Accept hidden group data sharing

- Record the owner's decision in [readme.md](readme.md#feature-ownership-and-overlaps): hidden addon messages that share game data with the group or guild are accepted. EllesmereUI 9.9.6's LibSpecialization (`LibSpec`) and GearInsight's BisShare (`GIFBIS1`), Party (`GIFPS1`) and Paladin blessing (`GIFPB`) messages are therefore no longer reasons to hold those addons, and no guard rule turns them off. Visible chat, chat whispers and actions without a click are still reviewed.

## 2026-11-30 - Hold alpha-channel Auctionator and Details

- Revert Auctionator 357-1-g96e525a to 357 ([file 9879114](https://www.curseforge.com/wow/addons/auctionator/files/9879114)) and Details 15450.172-4-g3a40ae5 to 15450.172 ([file 9801507](https://www.curseforge.com/wow/addons/details/files/9801507)), restoring both folders exactly as they were before the [four-package update](#2026-11-30---update-four-addon-packages). The owner's one-off allowance covered beta-channel and prerelease builds; alpha builds stay held. The Details modules were unchanged by that update and stay as they are.
- MapUtils 1.9.8 (stable) and Skinner beta12.71139.2 (prerelease) from the same update stay installed.
- Local patches: the Details patches were already part of the restored files; the patch check confirms they are in place.

## 2026-11-30 - Update four addon packages

- Update Auctionator 357 to 357-1-g96e525a (alpha channel, [file 9918335](https://www.curseforge.com/wow/addons/auctionator/files/9918335)), Details 15450.172 to 15450.172-4-g3a40ae5 (alpha channel, [file 9817297](https://www.curseforge.com/wow/addons/details/files/9817297)), MapUtils 1.9.6 to 1.9.8 (stable, forever build, [file 9936183](https://www.curseforge.com/wow/addons/maputils/files/9936183)) and Skinner beta12.70938.1 to beta12.71139.2 (GitHub prerelease, [release](https://github.com/jncl/Skinner/releases/tag/beta12.71139.2), 2026-11-27). For this run only, the owner allowed beta-channel and prerelease builds, so the newest build of any channel was the candidate. Every TOC still lists Interface 16001; only the version lines changed. No game-type load condition, dependency or SavedVariables declaration changed. Skinner's `_AddonSkins.xml` adds skins for Attune, ForeverBestiaryPetHunter, GearQuestForever, HuntersFieldGuide and TrueshotLodge, none installed. Nothing was removed. New files load only after a full client restart. !BugGrabber, Bagnon, GatherLite, Lueur, Waypoint UI, YUI and You Don't Need This were already current; Details_Streamer and Details_Vanguard stay uninstalled.
- Held:
  - EllesmereUI 9.9.6 ([file 9843031](https://www.curseforge.com/wow/addons/ellesmereui/files/9843031)) is still the newest release, and still lets LibSpecialization send your specialization and talents to the group with no switch and no guard rule; 9.9.5 stays installed.
  - GearInsight Forever 1.6.3 (beta channel, [file 9932898](https://www.curseforge.com/wow/addons/gearinsight-forever/files/9932898), 2026-11-30) was a candidate today, but it adds default-on automation that no guard rule turns off: the Hunter aspect trinket swap (`aspecttr.on`, on by default) equips the Hyjal Postal Buckle whenever Aspect of the Cheetah or the Pack is on and swaps back afterwards, without a click; the new `GearInsight_Forever_BisShare` module loads on joining any group, with no switch, and sends your class, spec, level and BiS needs as hidden `GIFBIS1` addon messages to the group, whispering requests to groupmates every 30 seconds; `GearInsight_Forever_Party` announces itself (`GIFPS1`) on joining. It also adds 19 new module folders, and the mount-trinket swap the guard keeps off (`gi.mounttrinket`) moved to the new `GearInsight_Forever_Mount` module. 1.4.20 stays installed.
- Guard: no new rule, 70 in total, version unchanged (0.28.0). One test pin moved: MapUtils 1.9.8 appends `BOSSDRAGONS` and `BOSSRAREDRAGONS` to `SHARED_KEYS`, so the `mu.instancegrouppos` source test now looks for `INSTANCEGROUPPOS` inside the `SHARED_KEYS` table instead of at its end; it failed before the change. Every other key and function the rules and CharacterUIBaseline use is unchanged, and MapUtils still honours `PRESETSHOWN` and `WHATSNEW`.
- Local patches: all 27 reapply unchanged; no anchor moved. The MapUtils fade-patch line is still upstream's (`mapframe.lua` is unchanged in 1.9.8).
- Overlap review, no rule needed:
  - Auctionator 357-1-g96e525a: the price database is saved in chunks of 10,000 items instead of 5,000; 355 and later read either. No new behaviour.
  - Details 15450.172-4-g3a40ae5: number abbreviation and title-bar fixes (an empty timer no longer leaves a space, the title font is applied again a second later), and window alpha now applies when Details uses the game's damage-meter API. No new automation.
  - MapUtils 1.9.7-1.9.8: the game's waypoint marker (`SuperTrackedFrame`) fades near arrival (`WAYPOINTFADE`, on; `WAYPOINTFADERADIUS`, 15 m) and under the cursor, and the waypoint is no longer cleared on arrival (optional auto-clear, off). Waypoint UI hides that frame while it shows a waypoint, so the fade applies only when navigation is handed back to the game. Also a shared player/group pin size slider (`INSTANCEPINSCALE`), normal, dungeon and raid quest giver filters (on), boss dragon badges (`BOSSDRAGONS`, `BOSSRAREDRAGONS`, off), smaller party pins and more dungeon positions and minimap views. Send and CVar call sites are unchanged (10). The map window's position, scale and fade are untouched.
  - Skinner beta12.71139.2: skin updates (Auctionator, Baganator, Questie, Altoholic, Forever professions), bundled Ace3 and LibSharedMedia updates, and a slightly warmer default Forever backdrop border colour. No option keys the guard uses changed.
  - No new window, dialog or what's-new panel opens by itself at login, so `QuietLogin.lua` is unchanged.
- Line endings: every replaced file keeps HEAD's line endings; no conversion was needed.
- Backup: `WoW Addon Backups/_forever_/daily-20261130-141621` (taken by the day's automatic run).
- Verification:
  - 3,127 Lua files under AddOns compile under Lua 5.1.
  - Installed files match the releases except the patched Details, MapUtils and Skinner files.
  - 110 guard tests pass; the rule count is 70.
  - 89 pytest tests, the patch check (27 patches) and the adoption, sync (99), helper (3) and watcher (27) tests pass.
  - Nothing was run in game or checked at the three supported resolutions.

## 2026-11-29 - Sync settings of every installed addon

- The settings export (`tools/wtf_settings.py`) now covers every installed addon's account-level saved-variables file instead of six approved ones. Machines updated by `sync_from_github.ps1` therefore restore Auctionator, Bagnon, Details, GatherLite, Lueur, MapUtils, Skinner, Waypoint UI and You Don't Need This settings as well as EllesmereUI, YUI and GearInsight. MapUtils' player position on dungeon maps (`INSTANCEPLAYERPOS`) previously stayed off on synced machines, where OverlapSettingsGuard 0.26.0 had written it before 0.27.0 dropped the rule.
- An addon counts as installed when its folder under `AddOns` holds a `.toc`, so addons installed later are exported without a code change. Leftover files of removed addons (`LootRollMover`, `EUIStandalone*`) and Blizzard UI data stay out, and Restore skips a snapshot whose addon is gone.
- Excluded as data rather than settings: `!BugGrabber` (error log), `BagBrother` (cached bags of every character), `CharacterUIBaseline` (captured baseline), Auctionator's 7 MB price database, history, caches and recent searches, Details' caches, per-character profile assignments, backups and timestamps, GatherLite's node database, Lueur's learned objects and its backup of this machine's CVars, all nested MapUtils tables (friends' transport sightings, flight knowledge, pins, What's New, shared-setting stamps) and its window geometry, Bagnon's last-character marker and Waypoint UI's last-loaded version. Restore keeps the live value of every excluded path.
- Character SavedVariables files stay excluded: they hold progress, combat data and session state.
- Design: a default-include policy with per-file exclusions replaces the allowlist, because new addons would otherwise silently stay unsynced. The trade-off is that a new addon's caches are exported until they are added to `EXCLUDED_PATHS`; review each new file when an addon is installed or updated.
- Verification: 59 settings tests (5 new), 27 watcher, 3 helper, 99 sync and the profile-compatibility checks pass. A real export writes 16 snapshot files; a scan of the decoded new snapshots found no BattleTags, character GUIDs, friend names or timestamps. Nothing was run in game.

## 2026-11-29 - Update four addon packages

- Update YUI v369 to v370.2 (wclbox Forever download, extracted with GBK file names; `!YUI_Error` stays uninstalled), Auctionator 355 to 357 ([file 9879114](https://www.curseforge.com/wow/addons/auctionator/files/9879114)), GatherLite 8.4.18 to 8.4.19 ([file 9886061](https://www.curseforge.com/wow/addons/gatherlite/files/9886061)) and MapUtils 1.9.3 to 1.9.6 (forever build, [file 9914327](https://www.curseforge.com/wow/addons/maputils/files/9914327)). Every TOC still lists Interface 16001; only the version lines changed. No game-type load condition, dependency or SavedVariables declaration changed. Load manifests add files: YUI's `YUI_Load_Forever.xml` adds `Products\YQuestTracker\!load.xml`; `Components/!load_Forever.xml` adds `LoginCheck\ForeverAddonConflict.lua`, `TradeEnhancement\MerchantRestock.lua` and `MerchantRestockView.lua`; `Products/YActionBar/!load_Shared.xml` adds `ReorderDrag`, `ConsumableData`, `ItemBarEquipment`, `ItemBarSecure` and `ItemBars`; `Products/YBags/!load.xml` adds `Badges`, `BadgeSettings` and `CategorySettings`. MapUtils' `libs/D4Lib/D4Lib.xml` adds `D4ProfilerBoot.lua` and `D4Profiler.lua`. Nothing was removed. New files load only after a full client restart. !BugGrabber, Bagnon, Details (only alpha builds since 15450.172), Lueur, Waypoint UI and You Don't Need This were already current.
- Held:
  - EllesmereUI 9.9.6 ([file 9843031](https://www.curseforge.com/wow/addons/ellesmereui/files/9843031)) is still the newest release, and still lets LibSpecialization send your specialization and talents to the group with no switch and no guard rule; 9.9.5 stays installed.
  - GearInsight Forever 1.6.2 ([file 9883769](https://www.curseforge.com/wow/addons/gearinsight-forever/files/9883769)) is published only on the beta channel, so it is not a stable release; 1.4.20 stays installed.
  - Skinner beta12.71139.2 is still a GitHub prerelease, like every Skinner release; beta12.70938.1 stays installed.
- Guard: no new rule, 70 in total, version unchanged (0.28.0). Every YUI and MapUtils key and function the guard and CharacterUIBaseline use is unchanged. `Installer:CheckInstall`, `EditMode:CheckAndPromptSwitchToYUI` and `Changelog:CheckVersion`, which `QuietLogin.lua` replaces, still exist, and MapUtils still honours `PRESETSHOWN` and `WHATSNEW.enabled`.
- Local patches: all 27 reapply unchanged; no anchor moved. YUI's seven font lines and `RANK_FONT` came back as upstream and were patched again. The MapUtils fade-patch line is still upstream's (`mapframe.lua:1156`).
- Overlap review, no rule needed:
  - YUI v370-v370.2, off by default on Forever: a YUI quest tracker (`YQuestTracker`). Switched on, it moves Blizzard's `ObjectiveTrackerFrame` under a hidden parent, so Skinner's tracker skin and EllesmereUI's unlock-mode tracker mover would stop applying; it abandons quests only through Blizzard's confirmation. Also a Flare consumables bar and a trinkets and gear bar, which equip only on a click outside combat; GearInsight's automatic mount-trinket swap stays off under `gi.mounttrinket`.
  - YUI v370, on by default: merchant auto-restock (`autoRestock = true`). At a merchant it buys only items on a per-character restock list you save. Lists start empty, no legacy `merchantRestockRules` exist in v369 or the saved settings, and its class preset is used only when chosen while saving a list. Nothing is bought until you make a list.
  - YUI v370, on by default: a login check (`CheckForeverAddonConflict`) that offers to switch off one side when EllesmereUI Action Bars, Bags, Minimap, Chat, Quest Tracker or Cooldown Manager runs beside the matching YUI module, or Platynator beside EllesmereUI Nameplates. None of these is installed, so its dialog does not open, and `QuietLogin.lua` is unchanged.
  - YUI v370 also: an Auto Dismount (`autoDismount`) row in the installer, written only when the installer is run by hand; mail contact favourites; an expected-progress mark on the experience bar; YUI Bags badges, combinable custom categories and recent-item handling (inert beside Bagnon). Saved data only gains new tables and keys with defaults. No new chat messages, group actions, key bindings or automatic CVar writes.
  - Auctionator 356-357: more fallbacks when reading a price database that was saved in parts or serialized twice. No new behaviour.
  - GatherLite 8.4.19: its version broadcast now runs every 5 minutes instead of every 10 seconds. Six new key bindings, all unbound (HUD, GPS, game minimap, minimap pins, world map pins, route); the game-minimap one shows or hides the YUI-owned `MinimapCluster` on a key press and never in combat, so leave it unbound. A circular HUD (`circularHUD`, off), `/gatherhud` and `/gathergps`. Its old `hud.circular` settings move into `circularHUD` once, and the route cache is rebuilt once (schema 2). The Gathering Skill tooltip line still has no switch, so `euife.gatherskill` stands.
  - MapUtils 1.9.4-1.9.6: a load-time profiler that records timing and memory marks only, and a function profiler that is off until started with `/maputils profile start` (it then wraps MapUtils functions; `/d4profile` is its command). Guild-roster updates and combat pins are batched, and map textures are preloaded in the background about 5 seconds after login. An opt-in `/maputils instcal` calibration for dungeon positions. Its What's New window can now be resized and still opens only as before. The map window's position, scale and fade are untouched; there are no new settings that act on their own, CVar writes, messages or channels.
  - No new window, dialog or what's-new panel opens by itself at login, so `QuietLogin.lua` is unchanged.
- Line endings: YUI's `Data/Forever.lua`, `Products/YHUD/Product/Defaults.lua` and the three `Components/AddonAssistant/Locales` files came as LF and keep HEAD's CRLF. GatherLite's `LICENSE`, `plugins/routes/navigation/vendor/LICENSE`, `vendor/manifest.json` and `LibDataBroker-1.1/README.textile` keep HEAD's CRLF.
- Backup: `WoW Addon Backups/_forever_/daily-20261129-130010` (taken by the day's automatic run).
- Verification:
  - 3,122 Lua files under AddOns compile under Lua 5.1.
  - Installed files match the releases except YUI's seven patched or line-ending files, GatherLite's four line-ending files and MapUtils' patched `mapframe.lua`.
  - 110 guard tests pass; the rule count is 70.
  - 85 pytest tests, the patch check (27 patches) and the adoption, sync (99), helper and watcher tests pass.
  - Nothing was run in game or checked at the three supported resolutions.

## 2026-11-28 - Update two addon packages (OverlapSettingsGuard 0.28.0)

- Update Auctionator 354 to 355 ([file 9876038](https://www.curseforge.com/wow/addons/auctionator/files/9876038)) and MapUtils 1.8.4 to 1.9.3 (forever build, [file 9873354](https://www.curseforge.com/wow/addons/maputils/files/9873354)). Both TOCs still list Interface 16001; only the version lines changed, except MapUtils' `MapUtils_Camelot.toc`, which adds `partymembers.lua`, `data\forever\minimapcaves.lua` and `data\forever\minimapbuildings.lua`. No game-type load condition, dependency or SavedVariables declaration changed. New files load only after a full client restart. !BugGrabber, Bagnon, Details, GatherLite, Lueur, Waypoint UI, YUI and You Don't Need This were already current.
- Held:
  - EllesmereUI 9.9.6 ([file 9843031](https://www.curseforge.com/wow/addons/ellesmereui/files/9843031)) is still the newest release, and still lets LibSpecialization send your specialization and talents to the group with no switch and no guard rule; 9.9.5 stays installed.
  - GearInsight Forever 1.6.1 ([file 9874783](https://www.curseforge.com/wow/addons/gearinsight-forever/files/9874783)) is published only on the beta channel, so it is not a stable release; 1.4.20 stays installed.
  - Skinner beta12.71139.2 is still a GitHub prerelease, like every Skinner release; beta12.70938.1 stays installed.
- Guard: one new rule, 70 in total.
  - `mu.instancegrouppos` (`MAUTTAB.INSTANCEGROUPPOS`, while YUI loads): MapUtils 1.9.x shares dungeon positions within the group, on by default. An open dungeon map (or its Minimap view) sends a `W:` request on the hidden `D4InstPos` addon prefix to the party, raid or instance group every 8-12 seconds. Every groupmate's client with the setting on then runs the flight-point super-tracking scan for its own position, which moves Waypoint UI's marker even with no map open, and sends `P:` messages with instance, coordinates, facing, class, race and sex every 1-10 seconds for 15-22 seconds. None of it needs a click, and YUI owns chat and group, as for `mu.friendshare`. The setting is a D4 shared option kept in `MAUTTAB`, and MapUtils hands it to the sharing code at login, so the MapUtils adapter writes it before login like the other MapUtils rules.
  - Your own position on dungeon maps (`INSTANCEPLAYERPOS`) stays on, as chosen in 0.27.0.
  - Tests: two new and four extended (the rule count and three MapUtils tests); all but the source test failed before the change. They pin the rule's owners, its write before login, the inactive case without YUI and the MapUtils source. The source checks cover four things: the switch is a `MAUTTAB` shared option handed over at login, requests are ignored and sharing stops with it off, both group pin updaters ask only with it on, and there are only two send sites.
  - Every key and function the existing rules and CharacterUIBaseline use is unchanged.
- Local patches: all 27 reapply unchanged; no anchor moved. The MapUtils fade-patch line is still upstream's (`mapframe.lua:1156`).
- Overlap review, no further rule needed:
  - Auctionator 355: each realm's price database is now saved at logout as CBOR chunks of 5,000 items (a table marked `serialized = true`) instead of one string, so very large databases are no longer wiped. Other realms are converted one per login. 354 and older cannot read the new format, so a downgrade loses the saved prices. The LibCBOR fallback is gone, so it now needs `C_EncodingUtil`; this client provides it, since the saved databases are already CBOR strings that only the `C_EncodingUtil` logout path writes. On Forever, Shift-hover disenchant breakdowns in tooltips show again and crafting costs use the auction price whenever it is below the vendor price. No new chat messages or automation.
  - MapUtils 1.9.0-1.9.3, on by default:
    - Up to four party members appear as round class-coloured portrait pins on the world map (race icon, flight icon on a taxi, red cross when dead, grey as a ghost, leader crown; hidden in raids), and the same pins appear beside the names in its Party list. They read the game's own unit positions and send nothing. Blizzard's small party dots still draw beneath them, and no other installed addon marks party members on the world map.
    - Caves and building interiors from minimap data are drawn on zone maps (`WORLDMAPCAVES`, `WORLDMAPBUILDINGS`). YUI's reveal stays off under `yui.mapreveal`.
    - Group pins on dungeon maps need `INSTANCEGROUPPOS`, now guarded.
    - The map window's position, scale and fade are untouched, and there are no new CVar writes or chat channels.
  - No new window, dialog or what's-new panel opens by itself at login: MapUtils' What's New code is unchanged and CharacterUIBaseline still quiets it, so `QuietLogin.lua` is unchanged.
- Line endings: every replaced file keeps HEAD's line endings; no conversion was needed.
- Backup: `WoW Addon Backups/_forever_/daily-20261128-130009` (taken by the day's automatic run).
- Verification:
  - 3,098 Lua files under AddOns compile under Lua 5.1.
  - Installed files match the releases except MapUtils' patched `mapframe.lua`.
  - 110 guard tests pass; the rule count is 70.
  - 85 pytest tests, the patch check (27 patches) and the adoption, sync (99), helper and watcher tests pass.
  - Nothing was run in game or checked at the three supported resolutions.

## 2026-11-28 - MapUtils shows your position on dungeon maps (OverlapSettingsGuard 0.27.0)

- Guard: one rule removed, 69 in total.
  - `mu.instancepos` is gone, so MapUtils 1.8.4's player position on dungeon maps (`MAUTTAB.INSTANCEPLAYERPOS`) is no longer kept off while Waypoint UI loads. No other installed addon shows where you are inside a dungeon, and the position was wanted.
  - Known cost, accepted: the game hides your coordinates inside instances, so while a dungeon map is open MapUtils switches the super-tracked target through flight-point pins several times a second and reads the distance. Waypoint UI draws the super-tracked target, so its pinpoint and arrow jump until the map closes, when MapUtils restores the target.
  - The rule had saved `INSTANCEPLAYERPOS = false`; the guard does not undo its own writes, so switch Player position back on once in `/maputils` after a `/reload`.
  - The `InstancePosition` adapter field and the unused per-setting owner on MapUtils rules are removed. Every other key and function the rules and CharacterUIBaseline use is unchanged.
  - Tests: the rule's two tests are replaced by one that keeps `INSTANCEPLAYERPOS` on with MapUtils, YUI and Waypoint UI loaded and checks no rule writes it; the preserved-settings test now lists it as kept, and the rule count is 69.
- Considered and not installed: Dungeon Maps Navigation 1.9.0 (`DungeonNav`, [file 9853785](https://www.curseforge.com/wow/addons/dungeon-maps-navigation/files/9853785), 2026-11-27). It estimates your position with the same flight-point super-tracking, so it would cost Waypoint UI the same; it would also add a third set of dungeon maps beside MapUtils and GearInsight, take over the world map key inside dungeons (on by default) and can move the YUI-owned minimap into its window (off by default). MapUtils' built-in position was chosen instead, and the world map key stays with the world map.
- Verification:
  - 108 guard tests pass; the rule count is 69.
  - Nothing was run in game or checked at the three supported resolutions.

## 2026-11-27 - Update three addon packages (OverlapSettingsGuard 0.26.0)

- Update Bagnon 12.1.13 to 12.1.14 ([file 9848799](https://www.curseforge.com/wow/addons/bagnon/files/9848799)), GatherLite 8.4.17 to 8.4.18 ([file 9844776](https://www.curseforge.com/wow/addons/gatherlite/files/9844776)) and MapUtils 1.7.39 to 1.8.4 (forever build, [file 9851952](https://www.curseforge.com/wow/addons/maputils/files/9851952)). Every TOC still lists Interface 16001; only the version lines changed, except MapUtils' `MapUtils_Camelot.toc`, which adds `shared\InstanceMap\instance_pos.lua`, `instance_pos_data.lua`, `instance_map.lua`, `shared\InstancePins\instance_pins.lua`, `data\classic\instanceminimap.lua` and `instanceminimap.lua` (the D4Lib copies `D4InstanceMap.lua` and `D4InstancePins.lua` moved into `shared\` and were removed). No game-type load condition, dependency or SavedVariables declaration changed. New files load only after a full client restart. Auctionator, !BugGrabber, Details, Lueur, Waypoint UI, YUI and You Don't Need This were already current.
- Held:
  - EllesmereUI 9.9.6 ([file 9843031](https://www.curseforge.com/wow/addons/ellesmereui/files/9843031)) removes `[AllowLoadGameType standard]` from the `Libs\LibSpecialization\LibSpecialization.lua` line of `EllesmereUI.toc`. The library (version 32, unchanged) is built for Forever as well, so it would start on this client: it sends your specialization and talent string as hidden `LibSpec` addon messages to your party, raid or instance group at login, on joining a group and on every talent change, and answers other players' requests. No setting turns it off and no guard rule covers it, so 9.9.5 stays installed.
  - GearInsight Forever 1.5.5 ([file 9828158](https://www.curseforge.com/wow/addons/gearinsight-forever/files/9828158)) is still published only on the beta channel, so it is not a stable release; 1.4.20 stays installed.
  - Skinner beta12.71139.2 ([release](https://github.com/jncl/Skinner/releases/tag/beta12.71139.2), 2026-11-27) is a GitHub prerelease, like every Skinner release; beta12.70938.1 stays installed.
- Guard: one new rule, 70 in total.
  - `mu.instancepos` (`MAUTTAB.INSTANCEPLAYERPOS`, while Waypoint UI loads): MapUtils 1.8.4 shows your position on dungeon maps, on by default. The game hides your coordinates inside instances, so while a dungeon map is open MapUtils switches the super-tracked target through nearby flight-point pins several times a second (`C_SuperTrack.SetSuperTrackedMapPin`), reads the navigation distance to triangulate, and restores the earlier target when the map closes. It hides only the game's own navigation frame meanwhile; Waypoint UI draws the super-tracked target with its own pinpoint and arrow, which would jump between flight points. The setting is a D4 shared option still stored in `MAUTTAB`, so the existing MapUtils adapter writes it before login like the other MapUtils rules. The mapUtils rule list now takes an owner per setting (YUI unless named).
  - Tests: two new and five extended (the rule count and four MapUtils tests), all failing before the change. They pin the rule's owners, its write before login and the inactive case without Waypoint UI, and the MapUtils source: the switch is a `MAUTTAB` option, both position requests (the dungeon map and its Minimap view) read it before asking, no caller bypasses it, and there is one super-track switch site.
  - Every key and function the existing rules and CharacterUIBaseline use is unchanged.
- Local patches: all 27 reapply unchanged; no anchor moved. Bagnon 12.1.14's `uiOverrides.lua` is unchanged upstream, and the MapUtils fade-patch line is still upstream's (`mapframe.lua:1156`).
- Overlap review, no further rule needed:
  - Bagnon 12.1.14: cached Forever characters and guilds are now kept per ruleset (`PvE`, `PvP`, `Harcore`, with an `RP-` prefix) instead of one `forever` key. Each character's and guild's data moves at that character's next login, with one chat line ("Character data converted…"), and leftover `CAMWOW*` realm entries are deleted; missing bank data returns at the next bank visit. The older item-format migration was removed. A Same-Faction Only tooltip option (`countPerFaction`, off) limits item, currency and gold counts to your faction. Sorting fixes. Its outdated-version check (`Bagnon_Sets.latest`, quieted by CharacterUIBaseline) is unchanged.
  - GatherLite 8.4.18: 158 more gathering locations (37,652 in total); only data and change-log text changed.
  - MapUtils 1.8.0-1.8.4: a round Minimap view button on dungeon maps (a minimap-style view of the dungeon plan inside the world map; the game's minimap, which YUI owns, is untouched), a draggable dark toolbar for the dungeon map controls, a Floors selector that can move into the map navigation bar (a confirmation popup, on click only), boss-pin scale slider tweaks, half-transparent library-book pins for books you own, an "unknown" flight-point status with a hint to visit a flight master, the nearest flight point marked known when the game reports a newly discovered flight path, and the game's navigation frame now hooked through `UpdateAlpha` instead of replacing its alpha functions. The map window's position, scale and fade are untouched, and there are no new CVar writes, messages or channels.
  - No new window, dialog or what's-new panel opens by itself at login, so `QuietLogin.lua` is unchanged.
- Line endings: GatherLite's four upstream LF copies of `LICENSE`, `plugins/routes/navigation/vendor/LICENSE`, `vendor/manifest.json` and `LibDataBroker-1.1/README.textile` keep their installed bytes.
- Backup: `WoW Addon Backups/_forever_/daily-20261127-130010` (taken by the day's automatic run).
- Verification:
  - 3,095 Lua files under AddOns compile under Lua 5.1.
  - Installed files match the releases except the two patched files in these folders and GatherLite's four line-ending files.
  - 109 guard tests pass; the rule count is 70.
  - 85 pytest tests, the patch check (27 patches) and the adoption, sync (99), helper and watcher tests pass.
  - Nothing was run in game or checked at the three supported resolutions.

## 2026-11-26 - Update three addon packages (OverlapSettingsGuard 0.25.0)

- Update YUI v368 to v369 (wclbox Forever download, extracted with GBK file names; `!YUI_Error` stays uninstalled), the EllesmereUI suite 9.9.4 to 9.9.5 ([file 9824526](https://www.curseforge.com/wow/addons/ellesmereui/files/9824526), the seven installed modules only) and MapUtils 1.7.37 to 1.7.39 (forever build, [file 9820970](https://www.curseforge.com/wow/addons/maputils/files/9820970)). Every TOC still lists Interface 16001; only the version lines changed, except YUI's `Products/YMap/!load_Forever.xml`, which adds the new `QuestObjectives.lua`. No game-type load condition, dependency or SavedVariables declaration changed. Auctionator, Bagnon, !BugGrabber, Details, GatherLite, Lueur, Waypoint UI and You Don't Need This were already current.
- Held:
  - GearInsight Forever 1.5.5 ([file 9828158](https://www.curseforge.com/wow/addons/gearinsight-forever/files/9828158)) is published only on the beta channel, so it is not a stable release; 1.4.20 stays installed.
  - Skinner beta12.71139.1 ([release](https://github.com/jncl/Skinner/releases/tag/beta12.71139.1), 2026-11-26) is a GitHub prerelease, so it is not a stable release; beta12.70938.1 stays installed. The author publishes Skinner only as prereleases, so it stays held until a stable release appears or the stable-release rule is relaxed for it.
- Guard: one new rule, 69 in total.
  - `eui.itemleveltip` (`EllesmereUIDB.tooltipItemLevelItems`, while YUI loads): EllesmereUI 9.9.5 adds Show Item Level for Items on Forever (Tooltips, Menus & Popups; off by default), which adds an item level line to weapon and armor tooltips, with an optional difference from the equipped item. YUI's item tooltips already add one (`tooltipItemLevelEnabled`, on by default on Forever). The setting is an account-wide root key that profiles carry only in exports, so the EllesmereUI adapter writes it back to false; its cog options are kept. EllesmereUI reads the switch on every tooltip, so no reload is needed. Four new tests (failing before the change) cover the rule, its enforcement and re-enforcement, the inactive case without YUI, and pin both addons' source.
  - Every key and function the existing rules and CharacterUIBaseline use is unchanged.
- Local patches: all 27 reapply unchanged; no anchor moved. The MapUtils fade-patch line is still upstream's (`mapframe.lua:1156`).
- Overlap review, no further rule needed:
  - YUI v369: a Questie objective-style button on the world map (detailed, simple or auto). It binds only to a loaded Questie, which is not installed, so it neither shows nor writes `questPOI`. Trueshot Aura on the Hunter class-tools bar (click-cast only). YUI Bags gains an on-by-default option to open the bags at a trade, faster bank sorting and a recipe-tint fix; YUI Bags installs nothing beside Bagnon, so they are inert. Gold totals now count characters on Forever's empty realm name. No new chat messages, group actions, key bindings or automatic CVar writes.
  - EllesmereUI 9.9.5: its bundled fonts are replaced by renamed open-licence files; font names stay the same and saved file paths are read as the new files, so nothing saved is rewritten. Its LibSharedMedia no longer registers "AR HeiUHK BD" outside retail. Optional clickable cast bars on enemy nameplates and Hide Your Pet in party frames (both off), cast bar texture fixes, and Aura Buff Reminders, Cooldown Manager and Resource Bars changes for modules this pack does not install (a one-time Aura Buff Reminders profile migration only copies existing values). The What's New card lists them inside the options window. No new chat messages, CVar writes or automation.
  - MapUtils 1.7.38-1.7.39: back to the standard One Map stepless zoom on Forever, for other map addons' pins and Blizzard quest areas; combat pin pass-through changes wait until combat ends; One Map picks the zone covering most of the visible land and keeps it until another leads by 25%; terrain tiles no longer flicker on zone switches. Zone levels revised (some zones now list two ranges) and a Razorfen Kraul boss pin added. The map window's position, scale and fade are untouched, and there are no new settings, CVar writes, messages or channels.
  - No new window, dialog or what's-new panel opens by itself at login, so `QuietLogin.lua` is unchanged.
- Line endings: YUI's `Data/Forever.lua` and `Products/YHUD/Product/Defaults.lua` came as LF again and keep HEAD's CRLF.
- Backup: `WoW Addon Backups/_forever_/daily-20261126-130010` (taken by the day's automatic run).
- Verification:
  - 3,091 Lua files under AddOns compile under Lua 5.1.
  - Installed files match the releases except the seven patched files in these folders and the two line-ending files.
  - 107 guard tests pass; the rule count is 69.
  - 85 pytest tests, the patch check (27 patches) and the adoption, sync (99), helper and watcher tests pass.
  - Nothing was run in game or checked at the three supported resolutions.

## 2026-11-26 - Install You Don't Need This 0.6.0

- Install `YouDontNeedThis` 0.6.0 by TheFolz ([file 9728556](https://www.curseforge.com/wow/addons/you-dont-need-this/files/9728556), 2026-11-21, the newest of its four releases) from CurseForge. Its TOC lists Interface 16001 only, the installed files are byte-identical to the release, and it is enabled in all 15 character addon lists. It marks quest items whose quests are all done, abandoned or unobtainable with a red tint and X in bags and bank, names those quests in item tooltips, and lists grey (or green) quests in your log with Abandon buttons. Quest data from QuestieDB 1.1.3 is bundled, so Questie is not needed.
- Guard: no new rule, 68 in total. The addon adds a feature no installed addon has. It never deletes, sells or moves items, writes no CVars, and abandons a quest only after a click and a confirmation popup.
- Overlap review, no rule needed:
  - GearInsight's bag cleanup and junk selling exclude quest items, and YUI's junk selling takes only grey items, so they complement it. YUI's quest automation accepts and turns in quests and never abandons them.
  - Bagnon 12.1.13: its item buttons still call `SetItemButtonTexture` with `info` set, which is how the addon adds its marks. Cached views of other characters are skipped. The red X draws over Bagnon's quest-item glow.
  - YUI owns the minimap. The addon's own minimap button is a direct child of `Minimap`, so YUI's button drawer may collect it. YUI hooks repositioning on collected buttons, so the button's own re-anchoring at login should not pull it back out.
  - Item tooltips get one extra line; GearInsight's translations and Skinner's tooltip skin are unaffected.
  - Its quest-log button is created only on the classic `QuestLogFrame`.
- Login: no window, dialog or what's-new panel opens by itself, so `QuietLogin.lua` is unchanged. Up to three chat lines can appear: the unneeded-item count, the low-level quest count about 6 seconds in, and an update notice.
- Defaults left on and worth knowing: it sends its version number, and nothing else, over hidden addon messages on the `YDNT` prefix to guild at login and to party/raid on joining a group, and answers players running an older version. It has no switch to turn this off. A red screen message appears when an item becomes unneeded.
- Backup: `WoW Addon Backups/_forever_/ydnt-install-20261126` holds the 15 edited character addon lists.
- Verification:
  - 3,090 Lua files under AddOns compile under Lua 5.1.
  - 103 guard tests and the character UI baseline and adoption tests pass.
  - Nothing was run in game or checked at the three supported resolutions.

## 2026-11-25 - Update seven addon packages (OverlapSettingsGuard 0.24.0)

- Update YUI v367 to v368 (wclbox Forever download, extracted with GBK file names; `!YUI_Error` stays uninstalled), Auctionator 353 to 354 ([file 9809922](https://www.curseforge.com/wow/addons/auctionator/files/9809922)), Bagnon 12.1.12 to 12.1.13 ([file 9811157](https://www.curseforge.com/wow/addons/bagnon/files/9811157)), Details 15410.172 to Details.20261124.15450.172 ([file 9801507](https://www.curseforge.com/wow/addons/details/files/9801507), the six installed modules only), the EllesmereUI suite 9.9.2 to 9.9.4 ([file 9807097](https://www.curseforge.com/wow/addons/ellesmereui/files/9807097), the seven installed modules only), GatherLite 8.4.16 to 8.4.17 ([file 9807711](https://www.curseforge.com/wow/addons/gatherlite/files/9807711)) and MapUtils 1.7.35 to 1.7.37 (forever build, [file 9812599](https://www.curseforge.com/wow/addons/maputils/files/9812599)). Every TOC still lists Interface 16001; no game-type load condition, dependency or SavedVariables declaration changed. Forever Essentials' Forever TOC adds `EllesmereUIForeverEssentials_InGameNavigation.lua` and EllesmereUIOptions adds `ActionBars_Options\BarSpells_Options.lua` and `EUI_QoL_LootRolls_Options.lua` (options for the absent ActionBars and QoL modules); new files load only after a full client restart. !BugGrabber, Lueur, Skinner and Waypoint UI were already current.
- Held: GearInsight Forever 1.5.2 ([file 9806365](https://www.curseforge.com/wow/addons/gearinsight-forever/files/9806365)) is published only on the beta channel, so it is not a stable release; 1.4.20 stays installed.
- Guard: one new rule, 68 in total.
  - `euife.ingamenav` (`inGameNavigation.enabled`, while Waypoint UI loads): Forever Essentials 9.9.3's Show Waypoints in the World, off by default, draws a marker, beam, distance, arrival time and screen-edge arrow for the super-tracked quest or map pin on the game's navigation frame, the frame Waypoint UI already draws its pinpoint and arrow on. Enforced through the published `EllesmereUI._InGameNavigation` `Get`/`Cfg`/`Apply`, like the other Forever Essentials rules; `Apply` is hooked. A source test pins both addons' use of `NAVIGATION_FRAME_CREATED`, the feature's off default, its API and its Forever TOC line.
  - Every key and function the existing rules and CharacterUIBaseline use is unchanged.
- Local patches: all 27 reapply unchanged; no anchor moved. Bagnon 12.1.13's `uiOverrides.lua` changed only in the patched lines' context, and the MapUtils fade-patch line is still upstream's.
- Overlap review, no further rule needed:
  - YUI v368: a fix for right-click in bags (on Forever `IsBagOpen` now reads the shown Blizzard bag frames, which stay closed beside Bagnon) and the character micro button now opens through the game's own button; micro-menu layout changes wait until combat ends.
  - Auctionator 354: suffixed-gear lookups fall back to the base item's price when the suffix is not recognised, and a typo fix in the modern auction house key lookup.
  - Bagnon 12.1.13: the deposit option also shows for the guild bank window.
  - Details 15450: a "Keep Size of Grouped Windows" profile option (off), "Animate Bars" moved to the window designer, the breakdown window no longer opens in combat and closes when combat starts, and fixes for hide-out-of-combat, the compare tab, deaths display and font lists. No new chat messages or automation.
  - EllesmereUI 9.9.3-9.9.4: rounded aura and cooldown icons (off), mini-frame power bars and rare/elite border colours on unit frames (off), Heal Prediction on by default for new Raid & Party Frames profiles only (a migration keeps existing profiles off), a mouse-wheel Fishing Key option, and a Chat sidebar migration for the absent EllesmereUIChat. Its bundled LibKeystone and LibSpecialization updates send addon messages only on the retail client. The What's New card covers the absent QoL module's Loot Roll Frame (off). EllesmereUI stays the owner of the frames and nameplates; no new CVar writes.
  - GatherLite 8.4.17: 738 more gathering locations (37,494 in total).
  - MapUtils 1.7.36-1.7.37: on Forever One Map's stepless zoom now uses the map canvas's own scale and scroll with a click-catching frame of its own under the map pins (left-click opens the zone under the cursor, Ctrl-left-click sets a map pin, right-click goes up a level), switches zones through the game's secure path and stops CombatPins from tainting the map, so opening the map in combat no longer blocks actions. Library-book pins are round and show the tracked circle. No change to the map window's position, scale or fade, and no new CVar writes, messages or channels.
  - No new window, dialog or what's-new panel opens by itself at login.
- Line endings: YUI's `Data/Forever.lua` and `Products/YHUD/Product/Defaults.lua` came as LF and keep HEAD's CRLF; GatherLite's four upstream LF copies of `LICENSE`, `plugins/routes/navigation/vendor/LICENSE`, `vendor/manifest.json` and `LibDataBroker-1.1/README.textile` keep their installed bytes.
- Backup: `WoW Addon Backups/_forever_/daily-20261125-130009` (taken by the day's automatic run).
- Verification:
  - 3,082 Lua files under AddOns compile under Lua 5.1.
  - Installed files match the releases except the ten files the local patches change.
  - 103 guard tests pass: the Forever Essentials rule tests cover the new rule (4 extended and 1 new, all failing before the change) and the rule count is 68.
  - 85 pytest tests, the patch check (27 patches) and the adoption, sync (99), helper and watcher tests pass.
  - Nothing was run in game or checked at the three supported resolutions.

## 2026-11-25 - Two backups of each kind

- Every backup kind now keeps only its two newest copies:
  - `sync_from_github.ps1` prunes `bootstrap-*` folders, `local-changes-*.patch`, `env-*.bak` (five before) and `sync-backup-*` branches after each sync.
  - `tools/wtf_settings.py` prunes `restore-*` folders after each successful restore, and `tools/character_ui_baseline.py` prunes `ui-baseline-refresh-*` after each refresh, through the shared `prune_backups`.
  - `adopt_addons.ps1` already kept two.
  - The daily upgrade job outside this repo now keeps its two newest `daily-*` backups instead of seven days' worth.
- Pruning matches each kind's own name prefix and skips links. Hand-made and one-off folders in the backup folder (such as `beta-migration-*`) are never pruned.
- Existing backups beyond the newest two of each kind were deleted on both machines.
- Verification: sync tests pass (99 checks, 5 new), the settings and character UI baseline unit tests (2 new) pass, adopt tests and Lua checks pass.

## 2026-11-25 - sync_from_github keeps Git data outside the install on every machine

- Problem: the earlier fix moved the Git data and backups out by hand. On the second machine, a checkout made by `sync_from_github.ps1 -Mode Install` had the same `.git` folder inside the install. Since 2026-11-13 it had 23 read-only object files and 228 permission-fix failures, and Battle.net had run 16 updates there for 4 real versions. Its folder above the install, `C:\Program Files (x86)`, can't be written by a normal account, so the backup rule would have failed at the first backup.
- Install now creates the checkout with `git init --separate-git-dir`. The Git data goes in `repo.git` in the private state folder `%LOCALAPPDATA%\WowSettings\<installation-hash>\`, which every account can write, and the game root keeps only the `.git` pointer file. A failed Install removes both.
- An older checkout with a `.git` folder inside the install is moved there by Install, and also at the start of every sync, so machines installed earlier fix themselves at the next sign-in. The move copies first and checks that the checkout still resolves to the same commit before deleting the old folder. If anything fails, `.git` stays where it was and `sync.log` says why. Install stops with a clear message if the pointer file names a folder that no longer exists, rather than making a new checkout over it.
- The backup rule (`Get-AddonBackupRoot` in both scripts, `addon_backup_root` in `tools/character_ui_baseline.py`) now uses `WoW Addon Backups\<game folder>` only if this account can create and write it. Otherwise it falls back to the in-game `addon-backups`. Backups hold no read-only Git objects, so they don't trigger the Battle.net repairs, but an administrator-created folder beside the install still keeps them out of its scans.
- `-Mode Status` now shows where the Git data and the backups are.
- The second machine was fixed by hand the same day: its Git data and 5 backups (3.6 GB) were moved out, and an administrator created its backup folder. Its sign-in sync then updated without errors, and Battle.net reported the game playable with no read-only files left in the install.
- Verification: sync tests pass (94 checks, 11 new: a new checkout keeps its Git data outside, a failed Install removes it, an older `.git` folder with read-only objects is moved with HEAD kept, an occupied destination leaves `.git` in place, and the backup fallback). Adopt tests and the character UI baseline unit tests (1 new) also pass.

## 2026-11-25 - Backups and Git data moved out of the Battle.net install

- Problem: Battle.net showed **Update** for this game about five times a day, but only five game builds (70888 to 71091) shipped between 2026-11-12 and 11-25 against 72 completed updates. The rest were repairs. Battle.net checks that every file under the install is writable, and Git for Windows writes its object files read-only. After each commit or fetch, the next check (at launcher start, at game exit and about hourly) logged `Build marked non-playable for wowf: Permissions check failure` (42 times in that period) and ran a same-version update to clear the flags. All 3,128 permission-fix failures in its logs were under `_forever_/.git/objects`. On 2026-11-25 one of these left the launcher stuck on **Update**.
- Fix: the Git data now lives outside the install. `_forever_/.git` is a one-line pointer file (`gitdir: …`), so Git, the hooks and the daily upgrade job work unchanged and Battle.net sees one ordinary writable file.
- Backups moved too: the 94k files in `_forever_/addon-backups`, mostly daily copies of AddOns and WTF, were scanned on every check. They now go to `WoW Addon Backups/<game folder>` in the folder holding the WoW install (`D:/Program Files/WoW Addon Backups/_forever_`), on the same volume so folders can still be moved in. `adopt_addons.ps1`, `sync_from_github.ps1` and `tools/character_ui_baseline.py` each derive this path with the same rule (`Get-AddonBackupRoot`, `addon_backup_root`). A game root with nothing above its install, such as a share pointing at the install itself, keeps the old `addon-backups`. The existing 25 backups were moved there.
- Verification: adopt tests pass and sync tests pass (83 checks); the character UI baseline unit tests (2 new) and Lua checks pass. The new assertions failed before the change. Test fixtures now sit one folder deeper so their backups stay inside each test's temporary folder.

## 2026-11-24 - CharacterUIBaseline 0.4.2: clearer `/uib` status

- Problem: `/uib` answered a pending sync with "sync pending; /uib apply retries.", meaning "`/uib apply` retries". Typed as written, `/uib apply retries` did not match the exact `apply` the handler accepted, so it printed the same line again and never retried. The status also gave no reason why the sync was still pending: `Apply` failures returned a bare `false`, and errors were swallowed by its `pcall`.
- Fix: `/uib` now acts on the first word only, ignoring case (`/uib apply retries`, `/uib APPLY` apply). The status reads "sync pending (<reason>). It keeps retrying; type /uib apply to retry now.", or "Automatic retries stopped" after thirty attempts. The reason is the last failure: character or realm name not available yet, no valid source UI published, chat frame not ready, screen size not available yet, or the caught error text. The thirty-attempt message now names that reason too. A synchronized login reads "this login is synchronized. Type /uib apply to sync again; on the source character, /uib capture publishes its UI."
- No addon errors were recorded in the 19:36-19:39 test session: BugGrabber's newest entries are from earlier sessions. Those are YUI v365's tooltip-hide error, fixed in v367's `Security.HideTooltip`, and MapUtils 1.7.29 blocked from `SetPassThroughButtons`. The client logs show only routine entries, plus the client's own complaint that `maxLightCount` failed validation for its initial value.
- The configured source character is still the beta realm's `Vwv-Vvovv` ("Classic Beta PvP"), whose last publication is from 2026-10-22. Release characters apply that publication. A source on the release realm would need `Settings/character-ui-source.local.json` to name it.
- Verification: 32 baseline checks (2 new, both failing before the fix) pass.

## 2026-11-24 - Update MapUtils and GearInsight Forever (OverlapSettingsGuard 0.23.0)

- Update MapUtils 1.7.29 to 1.7.35 (forever build, [file 9799275](https://www.curseforge.com/wow/addons/maputils/files/9799275)) and GearInsight Forever 1.2.3 to 1.4.20 (beta channel, [file 9788605](https://www.curseforge.com/wow/addons/gearinsight-forever/files/9788605)), the two the day's automatic run held; both were approved after review. Every TOC lists Interface 16001; no SavedVariables declaration changed. MapUtils 1.7.36 and GearInsight 1.5.0 (beta) appeared later the same day and are not installed.
- GearInsight 1.4.20 adds six load-on-demand folders: `GearInsight_Forever_Bag`, `_ClassHunter`, `_ClassMage`, `_Gate`, `_LayerUI` and `_Xp`. `_GroupMage` and `_GroupUI` no longer depend on `_Group`. `Trash.lua` moved from the main folder into `_Bag`, so the main folder's copy was removed. `_ClassHunter` loads at login on every Hunter, with no switch for the module.
- CharacterUIBaseline 0.4.1: `QuietLogin.lua` sets `MAUTTAB.PRESETSHOWN = true`, creating `MAUTTAB` when MapUtils loads without saved settings and setting it again at `PLAYER_LOGIN` after MapUtils marks first use. MapUtils 1.7.35's map preset dialog therefore no longer opens by itself on an account without MapUtils settings; `/maputils preset` still opens it. GearInsight 1.4 publishes its What's New table only after its own load; the existing `PLAYER_LOGIN` pass still marks the version seen before its 4-second timer (new test).
- Guard: ten new early rules, 67 in total; `gi.buffask` extended.
  - `gi.buffask` now also writes `buffAsk.dmode = "off"` and `buffAsk.ss = false`. 1.4 reads a saved `dmode` (off/ask/auto) before `auto`, so `auto = false` alone no longer stops a dungeon ask or post once `dmode` is saved. Its new soulstone reminder loads `GearInsight_Forever_GroupMage` from the Group module, bypassing `gi.magewater`. `BuffAsk.SetDMode` is hooked.
  - While YUI loads:
    - `gi.tradereceipt` (`ui.tradeReceipt`): whispers your trade partner the items and gold exchanged after every trade.
    - `gi.mounttrinket` (`mountTrinket`, `mtBtn.hide`): equips Carrot on a Stick on mount, swaps back on dismount, and shows a carrot icon even with the swap off.
    - `gi.auraremind` (`auraRemind.on`): Paladin no-aura bar with a secure cast button.
    - `gi.ammoremind` (`ammoRemind.on`): Hunter ammo icon, raid-warning text and a sound on every capital entry, plus vendor and top-up buttons. YUI's Forever HUD already shows the equipped ammo count.
    - `gi.xpprep` (`xpcheck.prep`): departure checklist that opens when rested in a city or inn, including at login.
    - `gi.selljunk` (`sellJunk.panel`, `sellJunk.auto`): sell-junk panel at every merchant. Automatic selling is already off by default and stays off.
  - While MapUtils loads: `gi.dungeonnav` (`dnav.on`), a dungeon guide that opens by itself in every dungeon, including at login inside one.
  - While Auctionator loads:
    - `gi.auctionpricetip` (`sellJunk.ahTip`): auction-versus-vendor line in item tooltips.
    - `gi.profshopping` (`prof.quick`, `prof.btn`): profession shopping list and button at merchants and the auction house.
  - While Bagnon loads: `gi.bagbuttons` (`bagButtons.show`), clean-up and sell-junk buttons on the bag frames.
  - Hooked: `SetFeature` (the feature centre that can switch any of these back on), `TradeReceipt.SetOn`, `AuraRemind.SetOn`, `AmmoRemind.SetOn`, `DungeonNav.SetEnabled`, `SellCfg.SetOpt` and `BagButtons.SetOpt`.
  - The previous rules' keys and functions are unchanged. `Keys.lua`, `KeysHud.lua` and `KeysKb.lua` are byte-identical. 1.4 adds no one-time migration that overwrites a stored `false`. New in 1.4, GearInsight switches `autoHelp`, `autoAccept` and `autoLeave` on while they are nil for members of a guild named "Gearinsight"; the guard's stored `false` values prevent that.
  - The four upstream lines the v1 source test anchors on were reworded and re-anchored: `Layer.SyncPub`, `LayerHop` auto-help and auto-leave, and `BuffAsk.AutoOn`.
  - GearInsight 1.4 added an off switch for its skinning tooltip line (`ui.skinTip`). `euife.skinningskill` keeps GearInsight as the owner, and its test now checks the switch.
- Local patches: all 27 reapply unchanged. The MapUtils fade-patch anchor did not move.
- Overlap review, no further rule needed:
  - MapUtils 1.7.30-1.7.35: quest status on quest-item tooltips (`QUESTITEMTOOLTIP`, on; no other installed addon adds it), a collapsible instance-map floor panel, coloured turn-in pins and gamepad guards. Picking a map preset by hand can switch on world map fade and friends on the map; the guard turns its guarded keys back off at the next reload.
  - GearInsight 1.4, left on:
    - 60 BiS rank tooltip line (`ui.bisTip`).
    - A popup after casting a tent offering to announce it; posting is click-only.
    - Hunter beast-ability tooltips (`feat.beasttip`) and taming records (`feat.obs`; no messages sent).
    - Once-per-login bags-full chat tip.
    - A "GI · WCL talents" button on the talent frame.
    - Deliberate typos in buff and water requests you send yourself (`dchat.rec.askTypo`).
  - GearInsight 1.4, click-only:
    - Item deletion, ammo and profession purchases, Mage portal-finder invites, layer requests and AutoBuff key binding (AutoBuff is off by default).
  - GearInsight 1.4 adds no new CVar, binding or action-bar writes outside `AutoBuff`.
- Backup: `addon-backups/daily-20261124-130010` (taken by the day's automatic run) holds MapUtils 1.7.29, GearInsight 1.2.3 and the 0.22.0 guard, which were unchanged since.
- Verification:
  - 3,079 Lua files under AddOns compile under Lua 5.1.
  - Installed files match the releases except the patched `MapUtils/mapframe.lua`.
  - 102 guard tests pass: 6 new for the 1.4 rules (failing before the change), and the v1 and skinning tests updated.
  - 80 pytest tests, 30 baseline checks (2 new), the 18-profile compatibility test, the font test, the patch check (27 patches) and the adoption, sync, helper and watcher tests pass.
  - Nothing was run in game or checked at the three supported resolutions.

## 2026-11-24 - Update three addon packages

- Update YUI v365 to v367 (wclbox Forever download, extracted with GBK file names; `!YUI_Error` stays uninstalled), Auctionator 351 to 353 ([file 9797528](https://www.curseforge.com/wow/addons/auctionator/files/9797528)) and GatherLite 8.4.15 to 8.4.16 ([file 9770790](https://www.curseforge.com/wow/addons/gatherlite/files/9770790)). Every TOC still lists Interface 16001; no game-type load condition, dependency or SavedVariables declaration changed. YUI's Forever manifest adds `NativeInterface\SocialCompactView_Forever.lua` and `NativeInterface\SocialList_Forever.lua` and now loads `CharacterEquipmentInfo\ForeverTabs.lua` after `NativeInterface.lua`; new files load only after a full client restart. !BugGrabber, Bagnon, Details (only alpha builds since 15410.172), EllesmereUI, Lueur, Skinner and Waypoint UI were already current.
- Held: MapUtils 1.7.35 (forever build, [file 9799275](https://www.curseforge.com/wow/addons/maputils/files/9799275)) adds a map preset dialog that opens by itself at the first login of any account whose MapUtils settings have none of `PRESETSHOWN`, `MMBTN` and `WINDOWWIDTH` (this account has the last two, so it would stay closed here, but a new account would see it). `AGENTS.md` requires such windows to be suppressed in `CharacterUIBaseline/QuietLogin.lua`, which an unattended update may not edit, so 1.7.29 stays installed. 1.7.35 also adds quest-status lines to item tooltips (`QUESTITEMTOOLTIP`, on), gamepad guards, a collapsible instance-map floor panel and coloured turn-in pins; its fade-patch anchor is unchanged. GearInsight Forever 1.4.20 ([file 9788605](https://www.curseforge.com/wow/addons/gearinsight-forever/files/9788605)) is published only on the beta channel, so it is not a stable release; 1.2.3 stays installed.
- Guard: no new rule, 57 in total, version unchanged (0.22.0). Every YUI key and function the guard and CharacterUIBaseline use is unchanged; `Installer:CheckInstall`, `EditMode:CheckAndPromptSwitchToYUI` and `Changelog:CheckVersion`, which `QuietLogin.lua` replaces, still exist.
- Local patches: all 27 reapply unchanged; no anchor moved.
- Overlap review, no rule needed:
  - YUI v366-v367: on by default on Forever, a compact friends and recent-contacts list (current-game-first sorting, adjustable font, a v367 fix for collapsed friend groups) and bottom tabs on the character and inspect windows, migrated from the former `foreverBottomTabs`. YUI hands these windows to EllesmereUI Friends, EllesmereUI Blizzard Skins+ or ElvUI skins when present; none is installed, and Skinner's friends and character skins are complementary styling. Also a scalable loot-roll queue and loot-history font, more ship stops on YUI's map markers (MapUtils' pier pins stay off), Halo eat/drink, totem and buff layout fixes, Flare quest-item and Warlock Succubus entries, and XP-food markers and deposit previews in YUI Bags (inert beside Bagnon). The installer's layout step can now replace unfinished Edit Mode changes and offers `AutoPushSpellToActionBar` off; both act only when the installer is run by hand, and `QuietLogin.lua` keeps it from opening at login. The quest-item bar can follow EllesmereUI's custom quest tracker, which is not installed. No new chat messages, group actions, key bindings or automatic CVar writes. `Products/YHUD/Product/Defaults.lua` and `Data/Forever.lua` came as LF; they keep HEAD's CRLF.
  - Auctionator 353: Forever random-suffix prices are keyed by suffix index (`gr:<item>:<index>`) instead of the English label. At the first login after the update each realm's price database is converted once and marked `suffixes = true`; all 52 labels match the conversion pattern. Suffixes are now recognised on non-English clients such as zhTW, where 351 produced no price key for suffixed gear. Upstream leaves `seen` undeclared in `DBKeyFromLink.lua`, so on zhTW a suffixed item it cannot match may still get no price after one that matched; plain items are unaffected.
  - GatherLite 8.4.16: 412 more gathering locations (36,756 in total). Its four upstream LF copies of `LICENSE`, `plugins/routes/navigation/vendor/LICENSE`, `vendor/manifest.json` and `LibDataBroker-1.1/README.textile` keep their installed bytes.
- Backup: `addon-backups/daily-20261124-130010`.
- Verification: 3,029 Lua files under AddOns compile under Lua 5.1. 96 guard tests, 80 pytest tests, the patch check (27 patches) and the adoption, sync, helper and watcher tests pass. Nothing was run in game or checked at the three supported resolutions.

## 2026-11-23 - Sync fetches the alias map over SSH

- Problem: a synced machine's restore fails with "Snapshot alias is missing or invalid in the private map" whenever the main machine exported settings with new aliases. The fix was to copy `Interface\.env` by hand, and nothing copied it while either machine was off.
- `sync_from_github.ps1 -Mode Install -EnvSource user@host [-EnvSourceKey <key>]` records an SSH source in `sync.json`. Each sync with a pending restore first fetches the map. The fetch uses `ssh -n -T` with `BatchMode`, a 10-second connect timeout and `StrictHostKeyChecking=accept-new`. The source authorizes the key with `restrict,command="powershell … -EncodedCommand …"`, which prints the file as base64, so the key can do nothing else. Base64 keeps the UTF-8 bytes intact through a PowerShell default shell and the process text reader. `-n` closes stdin, which that shell otherwise waits on forever. Windows `ssh.exe` started without a console (as in the hidden sign-in task) can ignore `ConnectTimeout` and hang on a switched-off host, so the fetch first checks that port 22 answers within 5 seconds and kills `ssh` after 60 seconds; `Invoke-Native` gained an optional `-TimeoutSeconds` for this.
- The fetched map replaces the local copy only when it is an alias map with `WTF_MAP_VERSION` 1 that keeps every alias the local copy has. This refuses a wrong file, an error message or a shrunken map. The old copy is kept as `env-<timestamp>.bak` (five newest) in the private state directory. Any failure is logged as `Interface\.env not refreshed`, and the restore then runs with the local copy. The fetch runs only when a restore is pending. `-EnvSource off` clears the setting.
- Setup is documented in `auto-update.md` under "Fetch the alias map over SSH".
- Verification: 83 sync checks (23 new: map decisions, base64 decoding, reachability and native-command timeouts, fetch before restore, no fetch without a pending restore, unreachable source, shrunken map). They failed before the change. Live on the synced machine: the forced command returned a byte-identical map in 3 seconds, a switched-off address was refused in 5 seconds and an unknown host name in 3. Before the reachability check, the switched-off address hung `ssh` for minutes.

## 2026-11-23 - Profile compatibility test runs against AceDB 40

- Problem: `tools/profile-compatibility-tests.py` stopped while loading `YUI/Libs/AceDB-3.0/AceDB-3.0.lua` with `attempt to call global 'UnitNameUnmodified'`. The 2026-11-22 package update moved YUI's AceDB from revision 33 to 40, and revision 40 builds the character profile key from `UnitNameUnmodified("player")` instead of `UnitName`. The test's game-API stubs defined only `UnitName`.
- The test now stubs `UnitNameUnmodified` with the same test name. The game provides this API: `EllesmereUI.lua`, BugGrabber and `CharacterUIBaseline/Bootstrap.lua` already call it, so no addon changed. The stubs don't define `RegionalUniqueNamesEnabled`, so AceDB still uses the `Name - Realm` key the saved profiles were written with.
- Verification: `uv run --with lupa python tools/profile-compatibility-tests.py` passes (18 fresh character profiles: 9 classes × 2 factions).

## 2026-11-23 - One unreadable addon file no longer blocks the settings export

- Problem: the export was all-or-nothing. One approved file that failed to decode or parse stopped every addon's export, including EllesmereUI's, so `Settings/WTF` stopped tracking the game with no visible reason. Examples: a string WoW saved with invalid UTF-8 (strict `utf-8-sig` decoding), or syntax the safe parser rejects. A failing CharacterUIBaseline refresh, which runs first, did the same. The watcher logged only a generic "Export deferred" line every 30 seconds and threw away the reason.
- Saved variables now decode with `surrogateescape`, which the parser and Lua serializer already supported. Invalid bytes are kept and written back unchanged on restore (as `\ddd` escapes).
- A file that still fails is skipped. It keeps its previous snapshot (or stays absent if it never had one), and the other files publish as usual. The helper prints `Skipped <file>: <reason> Line <n>.` Parse errors now include the line. The watcher copies those lines into `watcher.log`, and `last-export.json` records them, so the pre-commit hook warns that the snapshot is older without blocking the commit.
- A CharacterUIBaseline refresh failure is reported as `Skipped UI baseline refresh: …` and the export continues. A game-restart refusal still stops the export.
- `watcher.log` now records why an export was deferred. It shows the reason only for the scripts' own fixed messages (an exact `RuntimeException` whose error id is its text, or a `SettingsError`). Any other error is logged by type alone, since its text can contain private paths. A repeated reason is logged once until an export succeeds.
- Verification: 54 helper tests (6 new, plus 1 updated: a bad file now keeps its snapshot instead of failing the export) and 27 watcher checks (5 new). All the new and changed checks fail against the previous code. The helper-process, sync, CharacterUIBaseline unit and runtime suites pass. `profile-compatibility-tests.py` stops inside EllesmereUI's Lua the same way before and after this change. On this installation, a dry-run export validated 7 files, the reinstalled watcher exported byte-identical JSON, and `check` passes.

## 2026-11-23 - Stopping the settings task ends its watcher

- Problem: the scheduled task runs `wscript.exe`, which starts the hidden PowerShell watcher. `Stop-ScheduledTask` ended only `wscript.exe`, so the watcher kept running with the old code and held the installation mutex. A restarted task then quit at once (and logged nothing), and Restore could not get the mutex. Reinstalling the task had the same problem.
- New `Stop-OrphanedWatchers`, used by Install, Uninstall and Restore after stopping the task. It ends `powershell.exe` processes that run this installation's `watch_wtf_settings.ps1 -Mode Watch` and whose parent is `wscript.exe` or no longer exists. Terminal watchers, other modes, other installations and the calling process are left alone. Restore now also resumes the task when it ended such a leftover watcher, even if the task itself was no longer shown as running.
- A watcher that exits because another one holds the mutex now writes that to `watcher.log`.
- Verification: 22 watcher checks pass (2 new, both failing against the previous script). On this installation, detection found the running task watcher, and `-Mode Install` replaced it with a single new watcher (`Watcher started` at 12:26:36).

## 2026-11-23 - Settings commits wait for the watcher's export

- Problem: WoW saved EllesmereUI's nameplate changes at 11:34:50, but the watcher only published `EllesmereUI.json` at 11:36:13 (wait for the process to exit, six quiet seconds, baseline refresh, re-validation of every snapshot). The 11:35:38 "update saved JSON" commit happened in between and captured only an older `YUI.json`. The export itself was complete: every changed nameplate setting is in the JSON.
- New `tools/git-hooks/pre-commit`, enabled by `watch_wtf_settings.ps1 -Mode Install` through `core.hooksPath`. It runs only when `Settings/WTF` is staged. It blocks the commit when those files changed after staging, or when the approved live WTF files differ from the ones the last export read. The comparison uses a content fingerprint that each export writes to the private `last-export.json`, checked by the new `wtf_settings.py check` mode.
- Watcher: a probe error (for example a `Wow*.exe` whose path cannot be read, such as an elevated client) left `pending` unchanged. A session seen only through failing probes was therefore never exported after exit. The error handler now marks the session pending.
- Found while restarting the task: `Stop-ScheduledTask` ends the `wscript.exe` launcher but not its PowerShell child, so the old watcher kept the mutex and the restarted task quit. It was stopped by hand. Restore's task pause has the same gap, but it fails safe ("Stop the foreground settings watcher"). Not changed here.
- Verification: 49 helper tests (5 new) and 20 watcher checks (1 new) pass. The new watcher check fails against the previous script. The helper-process, sync and CharacterUIBaseline suites pass. The restarted watcher re-exported byte-identical JSON, and `check` passes against the live installation.

## 2026-11-22 - Update five addon packages (OverlapSettingsGuard 0.22.0)

- Update YUI v362 to v365 (wclbox Forever download, extracted with GBK file names; `!YUI_Error` stays uninstalled), Auctionator 349 to 351 ([file 9740188](https://www.curseforge.com/wow/addons/auctionator/files/9740188)), the EllesmereUI suite 9.9.1 to 9.9.2 ([file 9747094](https://www.curseforge.com/wow/addons/ellesmereui/files/9747094), the seven installed modules only), GatherLite 8.4.14 to 8.4.15 ([file 9730320](https://www.curseforge.com/wow/addons/gatherlite/files/9730320)) and MapUtils 1.7.22 to 1.7.29 (forever build, [file 9756503](https://www.curseforge.com/wow/addons/maputils/files/9756503)). Every TOC still lists Interface 16001; no dependency or SavedVariables declaration changed. !BugGrabber, Bagnon, Details, Lueur, Skinner and Waypoint UI were already current.
- Held: GearInsight Forever 1.4.14 ([file 9750143](https://www.curseforge.com/wow/addons/gearinsight-forever/files/9750143)) is published only on the beta channel, so it is not a stable release; 1.2.3 stays installed.
- Load conditions: Auctionator 351 adds `Data_Forever\Suffixes.lua [AllowLoadGameType camelot][ExcludeLoadGameType classic, standard]`, the game type every Forever TOC here uses. A new test pins that line, its place after `Source\Manifest.xml`, the file it names and that the only other suffix table stays gated to vanilla, tbc and wrath; it failed before the update. YUI adds `Dev\BagSortSlash.lua` (a `/yui dev bagsort` command) and `QueuedAttack_Forever.lua` to its Forever manifests, EUI Unit Frames adds `EUI_UnitFrames_ForeverEmptyPower.lua` and Forever Essentials adds `_LFGLanguages.lua` and `_LFGZones.lua`. New files load only after a full client restart.
- Guard: no new rule, 57 in total, version unchanged. Every YUI, EllesmereUI, Forever Essentials and MapUtils key and function the guard and CharacterUIBaseline use is unchanged.
- Local patches: all 27 reapply unchanged; no anchor moved. The MapUtils fade patch is still needed (1.7.29 ships the same `PlayerMovementFrameFader` check).
- Overlap review, no rule needed:
  - YUI v363-v365: on by default inside YUI's HUD, Halo "usable ability" glows for Overpower, Revenge, Victory Rush, Execute, Mongoose Bite, Counterattack, Riposte and Hammer of Wrath, a queued-attack highlight for Heroic Strike, Cleave, Maul and Raptor Strike, and a Paladin seal icon. Class tools gain sharpening and weight stones, firestones and spellstones with remaining-time readouts, click-only; the existing runtime-binding refresh now covers them and writes no user key bindings. YUI Bags (off, inert beside Bagnon) gets sort, quest-item marker and personal-bank fixes, and its grey-item delete now also requires a non-equippable item. Outside YUI Bags, the window mover adds a passive `ShowUIPanel` and bank-window hook for its bank handle. A silent one-time recovery fills missing settings from an old `Name - Realm` entry only for a character without a profile binding; the manual restore asks for confirmation. Its bundled AceDB moves to minor 40, which Skinner already ships. No new chat messages, CVar writes or group actions. `YHUD/Product/Defaults.lua` came as LF; it keeps HEAD's CRLF.
  - Auctionator 351: Forever random-suffix gear is priced per suffix (`gr:<item>:<suffix>` keys) beside the base item's price, and full scans are fixed. Existing prices are kept.
  - EllesmereUI 9.9.2 (installed modules): Forever Essentials adds a Choose Languages menu to the Looking For Group window's settings (it searches only on click and posts nothing) and an opt-in zone line on group-finder results (`Show Solo Player Zones`, off; GearInsight's recruit list shows zones in its own window). Unit Frames add an opt-in Hide Empty Power Bar for target and focus and a druid health strip in the class power row, which stays inactive while `eui.classpower` keeps the row off. A Forever-only step moves per-character data when a character's ID changes. No new chat, group or automatic actions.
  - MapUtils 1.7.23-1.7.29: its own border around the world map when not maximised, a one-pixel re-layout on each opening that restores the anchors it found, wheel zoom anchored on the player while following, a map-settings button, an opt-in neighbour-zone highlight (`ONEMAPHOVER`), a dungeon-map switch, a simple spirit-healer style and a `/maputils taint` report. It drops its four world-art overrides (`media/worldart`). No new CVar writes, messages or channels; guild and friend sharing code is unchanged.
  - GatherLite 8.4.15: 411 more gathering locations (36,344 in total). Its four upstream LF copies of `LICENSE`, `plugins/routes/navigation/vendor/LICENSE`, `vendor/manifest.json` and `LibDataBroker-1.1/README.textile` keep their installed bytes.
- Backup: `addon-backups/daily-20261122-130007`.
- Verification: 3,027 Lua files under AddOns compile under Lua 5.1. 96 guard tests, 71 pytest tests (1 new), the patch check (27 patches) and the adoption, sync, helper and watcher tests pass. Nothing was run in game or checked at the three supported resolutions.

## 2026-11-21 - Remove Splash Alert

- Splash Alert did not detect bites reliably, so it is removed. `autostart.ps1 -Mode Uninstall` stopped it and unregistered the `WoWSplashAlert` sign-in task; `Interface/tools/splash-alert` (scripts, tests, the Git-ignored calibrations) and its log folder `%LOCALAPPDATA%\SplashAlert` are deleted.
- Kept: EllesmereUI Forever Essentials' Fishing Key and Fishing Sounds, which never depended on it. No addon, guard rule, TOC or patch referred to it.
- Verification: no scheduled task or process remains, and no tracked file outside this log refers to it.

## 2026-11-21 - YUI keeps its class resource bars (OverlapSettingsGuard 0.22.0)

- Problem: a level 9 rogue had no combo points anywhere. `yui.resources` kept YUI's mana, rage, energy and combo-point HUD bars off because EllesmereUI was meant to show them, but EllesmereUI 9.9.1 on Forever gives rogues under its own look a separate class power style, `player.foreverRogueClassPowerStyle`, which is `none` until picked (`ns.UF_RogueCPKey`). Level and spec played no part: EllesmereUI keys Forever class power by class alone.
- YUI's Forever class resource defaults (`Catalog/Forever/Classes.lua`, `DefaultProfile.lua`, selection default `catalog`): warrior rage; paladin, hunter, priest, mage and warlock mana; rogue energy and combo points; shaman mana plus Maelstrom Weapon for Enhancement (11363); druid mana in caster, moonkin and travel form, energy and combo points in cat form, rage in bear form; swing timers per class. Inspected for writers: only this guard wrote them. CharacterUIBaseline only replaces YUI's login prompts, and the WTF settings tools write YUI only on an explicit restore.
- Rule `yui.resources` removed. The YUI adapter no longer knows class resources; it still guards the opt-in player health and cast bars (`yui.playerhealth`, `yui.playercast`), which count only when explicitly on.
- EllesmereUI's player power bar stays on beside YUI's bars: both read the same power value independently, so nothing conflicts and the number shows twice by choice. No rule hides it, and a test fails if one does.
- New rule `eui.classpower` (EllesmereUIUnitFrames + YUI, 57 rules in total): EllesmereUI's `player.classPowerStyle` and the rogue-only style stay `none` in every profile, spec preset and spec/conditional override, so YUI's combo points in the middle of the screen are the only ones: no second row for cat-form druids and no target-frame arc under the WoW Forever look. An unset shared style counts as on, because the Forever default is `modern`. The adapter applies the change live through `_EUF_ReloadFrames` and reports the rule blocked when that API is missing; reading never writes. EllesmereUI's nameplate energy bar runs only with nameplate class power, which `eui.nameplatepower` already keeps off. GearInsight's combined HUD stays off (`gi.combathud`, `gi.resources`); Forever Essentials and the other addons have no power or combo display.
- Settings: with the game closed, the values the old rule had written to the account's YUI saved variables are set back to YUI's defaults: 14 combo-point and 100 mana, rage and energy selections across class specs, druid forms and resource-manager contexts, in the active HUD and one stored set. Cat-form and bear-form mana stay off, as in YUI's defaults; Maelstrom Weapon and swing timers were never touched.
- Verification: 96 guard tests pass. New tests cover the EllesmereUI class power rule (unset defaults, the rogue key, spec overrides and `__SPECOV_NIL__` entries, no writes on read, a missing reload API, inactivity without YUI), assert that no rule targets YUI class resources or EllesmereUI's player power bar, run every rule over warrior, shaman, rogue and druid resource selections and confirm none changes, and check the installed EllesmereUI keys and YUI's rogue and cat-form combo points. Tests that used class resources to exercise YUI enforcement now use the health and cast bars. Nothing was run in game or checked at the three supported resolutions.

## 2026-11-20 - Sync Install keeps the CharacterUIBaseline source configuration

- Problem: `sync_from_github.ps1 -Mode Install` moves the old `Interface` to `addon-backupsootstrap-<timestamp>` and carried only `.env` back. On a machine first set up with `adopt_addons.ps1`, the Git-ignored CharacterUIBaseline source configuration (`Settings/character-ui-source.local.json` and `AddOns/CharacterUIBaseline/Source.local.lua`) stayed in the backup, so the per-login source UI sync turned itself off there.
- Install now carries every file in a `$PrivateInterfaceFiles` list (those two plus `.env`) from the replaced folder. Regular syncs already kept them, because `git checkout --force` leaves ignored files alone.
- The `rex` Edit Mode switch and the login-popup suppression need no private files, so a GitHub-synced machine gets them from the push alone. `adopt_addons.ps1` needed no change: it copies the whole `Interface` (including the private files and the two new CharacterUIBaseline files) and `WTF`.
- Verification: the sync tests pass (60 checks). The two new carry-over checks failed against the previous script.

## 2026-11-20 - CharacterUIBaseline 0.4.0: `rex` layout for every character, no login popups

- Problem: a new character, on this or another installation, started on Blizzard's preset Edit Mode layout instead of the account layout `rex`, and its first login opened YUI's setup wizard (followed by YUI's "switch to the YUI layout" prompt), GearInsight's leveling window with a guard chat line, and Blizzard's help tips. 0.3.0 only reported a layout mismatch, and compared against the stale published name `YUI v3`, which no longer exists on the account.
- New `EditModeLayout.lua`: when a character's active layout is a Blizzard preset and the account has a layout named `rex`, it selects `rex` and reloads the UI at once, once per spec group (recorded in `CharacterUIBaselineDB.editModeLayout`). The reload discards the tainted Edit Mode state that broke logout in 0.2.0, the pattern EllesmereUI documents for its own preset import. Characters already on `rex` or on another saved layout are left alone; if the selection does not persist, it asks for a manual selection instead of reloading again. It defers in combat or while Edit Mode is open, and needs no source configuration, so GitHub-synced installations get it too. Offline edits to the Edit Mode cache were not used: the server's copy replaced them at login (2026-11-04).
- New `QuietLogin.lua`, following the new `AGENTS.md` rule that no window may open by itself at any login. It replaces YUI's `Installer.CheckInstall`, `EditMode.CheckAndPromptSwitchToYUI` and `Changelog.CheckVersion` (the last records the version as seen), stamps EllesmereUI's first-install state and holds its incompatible-add-on popup, hides GearInsight's leveling window under YUI (same condition as `gi.levelingstats`) and records its What's New version as seen, skips the Details first-run welcome once, marks GatherLite's controls guide seen, turns off MapUtils' "Show what's new", holds Bagnon's outdated-version popup, and closes every Blizzard `LE_FRAME_TUTORIAL_*` help tip plus `showTutorials`. Upstream addon files are unchanged.
- Inspected without change: EllesmereUI's other popups, the Details profile picker, Auctionator, WaypointUI, Lueur and Skinner open nothing at login here. Bagnon's invalid-build popup, GatherLite's login chat line and BugGrabber's chat reminder remain.
- Bootstrap: the stale layout-mismatch notice is removed, and the per-character record is read at use time, because a cached reference pointed at the table that the loaded saved variables replace.
- Overlap review: no new guard rule; these are one-time login actions on owner settings, documented with the existing CharacterUIBaseline overlaps in the guard readme. The private source configuration's `fallbackLayoutName` is now informational; the example uses `rex`.
- Verification: 28 CharacterUIBaseline runtime checks (including the `rex` switch, deferral, kept choices, failed persistence, per-spec handling and each suppression), 7 helper tests and 92 guard tests pass; all addon Lua compiles under Lua 5.1. In-game behaviour on a new character, including the one extra loading screen, is unverified.
- The suppression replaces the add-ons' own login checks at load time instead of patching their files, so add-on updates do not undo it. Like the layout switch, it needs no private source configuration, so it applies on every installation.
- A new character sees one extra loading screen on its first login, and once more on its second spec group. An account without a `rex` layout is told so and left unchanged.
- YUI's changelog page and GearInsight's `/gif lv` stay available manually.

## 2026-11-20 - Correct Bagnon tooltip-count note

- `readme.md` said no installed addon adds tooltip item counts. Bagnon's `TooltipCounts` module adds cross-character item, guild-bank and currency counts (`countItems`, `countGuild`, `countCurrency`, on by default and not overridden in the account's `Bagnon_Sets`). The note now credits Bagnon and states that YUI Bags has none. Bagnon stays installed after a feature comparison with YUI Bags; no addon, setting or guard rule changed.

## 2026-11-20 - Replace LootRollMover with YUI's Loot Roll HUD (OverlapSettingsGuard 0.21.0)

- Remove LootRollMover 8.3. YUI v361's Loot Roll HUD, on by default on Forever, replaces it: it hides `GroupLootFrame1`-`4` and draws its own roll list with Need, Greed, Disenchant, Transmog and Pass choices, roll counts, a filterable loot history and a local winner readout. It is placed in YUI's layout edit mode, sized by width, visible items and growth direction, and keeps YUI's default position right of screen centre. LootRollMover was used only for the roll window's anchor: its alert-toast mover was off (`alertEnabled=false`) and this client has no bonus-roll frame. Blizzard's confirmation popup for bind-on-pickup rolls still appears; with the gamepad interface on, YUI hands rolls back to Blizzard's frames at their default position.
- Guard: rule `yui.lootroll` removed, 57 in total. The YUI adapter's component-feature code now serves only `AuctionHelper`, and the TOC no longer lists LootRollMover as an optional dependency. `yui_lootroll.lua` now asserts that no rule depends on LootRollMover or targets YUI's `LootRoll`, that the HUD stays on with the installed pack loaded, that LootRollMover is gone and that YUI's component still loads on Forever; three of its tests and the rule count failed before the removal.
- Settings: the account's YUI `Components.LootRoll`, written false by the guard, is set back to true with the game closed. LootRollMover's saved `LRMDB` file is left in WTF and is unused.
- `adopt_addons.ps1` needs no change: it replaces the destination Interface after backup, so the removed folder does not survive adoption.
- Verification: 3,019 Lua files under AddOns compile under Lua 5.1. 92 guard tests, 71 pytest tests (70 passed, 1 skipped for Splash Alert's numpy), the patch check (27 patches) and the adoption tests pass. Nothing was run in game or checked at the three supported resolutions.

## 2026-11-20 - Update three addon packages (OverlapSettingsGuard 0.20.0)

- Update YUI v360 to v362 (wclbox Forever download, extracted with GBK file names; `!YUI_Error` stays uninstalled), the EllesmereUI suite 9.9 to 9.9.1 ([file 9708838](https://www.curseforge.com/wow/addons/ellesmereui/files/9708838), the seven installed modules only) and MapUtils 1.7.15 to 1.7.22 (forever build, [file 9721259](https://www.curseforge.com/wow/addons/maputils/files/9721259)). Every TOC still lists Interface 16001; only version lines changed in YUI's and the EUI TOCs, apart from EUI Nameplates' new `EUI_Nameplates_AlliedColors.lua`. No game-type load condition, dependency or SavedVariables declaration changed. YUI v361 adds 51 files loaded through its Forever XML manifests (YUI Bags, Loot Roll, class tools, stats panel, item tooltip); new files load only after a full client restart. Auctionator, Bagnon, !BugGrabber, Details, GatherLite, LootRollMover, Lueur, Skinner and Waypoint UI were already current.
- Held: GearInsight Forever 1.4.5 ([file 9716227](https://www.curseforge.com/wow/addons/gearinsight-forever/files/9716227)) is published only on the beta channel, so it is not a stable release; 1.2.3 stays installed.
- Guard: two new rules, 58 in total.
  - New `yui.lootroll` (YUI `Components.LootRoll` = false while YUI and LootRollMover load). YUI v361's Loot Roll HUD is on by default on Forever, hides `GroupLootFrame1`-`4` (alpha 0, mouse off) and draws its own roll list, so LootRollMover's saved anchor would place frames nobody sees. The rule uses YUI's own `SetFeatureEnabled`, whose callback runs `API.Release` and hands the frames back at once. The YUI adapter's auction-helper code now serves any YUI component feature (`AuctionHelper`, `LootRoll`). A new test file pins the component key, default, disable path and the frames both addons touch; it failed before the rule existed.
  - New `gi.pallyfloat` (GearInsight `pally.float` = false while YUI loads, written before login). YUI v361 adds a Paladin raid blessing bar to its class tools; GearInsight's floating one-click blessing button does the same job, with an optional key binding, beside YUI's action bars. GearInsight's Blessings page and assignments stay; its `GIFPB` assignment messages are not gated by this switch. The GearInsight tests gained the rule, a revert through `PallyBless.SetFloat`, and source pins for its switch; they failed before the rule existed.
- Local patches: all 27 reapply unchanged; no anchor moved. The MapUtils fade patch is still needed (1.7.22 ships the same `PlayerMovementFrameFader` check) and YUI's two portable-font files keep their anchors.
- Overlap review, no further rule needed:
  - YUI v361-v362: YUI Bags is off by default and installs no hooks while Bagnon loads; its offline sync whispers only peers you trust by hand. Class tool bars for nine classes are click-cast only and write no persistent key bindings. Item level on item tooltips is on (GearInsight's is already off). The Loot Roll winner readout goes only to a local on-screen frame; rolls are click-only, and the chat-bar roll button now opens the roll history. A new Maelstrom Weapon stack bar for Enhancement Shamans is outside `yui.resources`, but EllesmereUI draws no Maelstrom display on Forever, so nothing is duplicated. YChat's chat-window line limit is removed. No new chat messages, CVar writes or group actions. Every YUI function and field the guard uses is unchanged.
  - EllesmereUI 9.9.1 (installed modules): friendly and neutral name colours by relationship (friend, guild, group, NPC kind, pet; all off by default), optional friendly pet nameplates with owner names, AFK/DND tags, name-only friendly players in instances, tracked buffs on target and focus, power text following the number-style setting, and 2D portraits that show druid forms. Pet and minion nameplate CVars are now written only when their toggles are clicked, no longer at every login. Dialog Keys and the Dual Spec block are in QoL and Data Bars, which are not installed. No new chat, group or automatic actions.
  - MapUtils 1.7.16-1.7.22: cloth-donation quest givers hidden unless the new `QUESTGIVERCLOTH` option (off) is on, opposite-faction reputation quests hidden, low-level quest filtering limited to one-star quests, quest-giver and library-book caching, world-map click and cursor fixes, and its damage-meter movers moved into a shared edit-mode snapping helper. No new CVar writes, messages or channels.
- Backup: `addon-backups/daily-20261120-130007`.
- Verification: 3,033 Lua files under AddOns compile under Lua 5.1. Installed files match the releases byte for byte except the locally patched files (`YUI/Media/Init_SharedMedia.lua`, `YUI/Components/TalentFrameEnhancement/TalentFrameEnhancement.lua`, `EllesmereUIForeverEssentials_Fishing.lua`, `EUI_ForeverEssentials_General_Options.lua`, `EllesmereUILocales/zhTW.lua`, `MapUtils/mapframe.lua`). 94 guard tests (5 new, 4 extended), 71 pytest tests (70 passed, 1 skipped for Splash Alert's numpy), the patch check and the adoption, sync, helper and watcher tests pass. Nothing was run in game or checked at the three supported resolutions.
- `gi.pallyfloat` keeps YUI's raid blessing bar rather than GearInsight's button because YUI owns action bars and key bindings.
- MapUtils 1.7.22 also adds one Lua file, which loads only after a full client restart, not `/reload`.

## 2026-11-19 - Update three addon packages (OverlapSettingsGuard 0.19.0)

- Update the EllesmereUI suite 9.8.9 to 9.9 ([file 9696790](https://www.curseforge.com/wow/addons/ellesmereui/files/9696790), the seven installed modules only), GatherLite 8.4.13 to 8.4.14 ([file 9704354](https://www.curseforge.com/wow/addons/gatherlite/files/9704354)) and MapUtils 1.7.10 to 1.7.15 (forever build, [file 9703128](https://www.curseforge.com/wow/addons/maputils/files/9703128)). Every TOC still lists Interface 16001; no game-type load condition, dependency or SavedVariables declaration changed. MapUtils' TOC adds three files (`friendmembers.lua`, `legacyprogress.lua`, `data\forever\extraart.lua`), which load only after a full client restart. Auctionator, Bagnon, !BugGrabber, Details, LootRollMover, Lueur, Skinner, Waypoint UI and YUI were already current.
- Held: GearInsight Forever 1.4.1 ([file 9702423](https://www.curseforge.com/wow/addons/gearinsight-forever/files/9702423)) is published only on the beta channel, so it is not a stable release; 1.2.3 stays installed.
- Guard: two new rules, 56 in total.
  - New `mu.friendshare` (MapUtils `FRIENDMEMBERSHARE` = false) and `mu.friendpins` (MapUtils `FRIENDMEMBERPINS_ENABLED` = false), both while MapUtils and YUI load and written before login. MapUtils 1.7.15 shows online friends on the map and shares your position with friends, both on by default. With either switch on it greets every online friend (hidden addon whisper) and Battle.net friend (game data) at each login and when they come online; with sharing on it then sends your map ID, coordinates, class, level, faction and flight state to friends who answer, every 10 seconds while moving and every 30 standing still. No other addon shows friends, but this is default-on whisper traffic and YUI owns chat, so both stay off; only both off stops it (`Friends.IsActive`). Guild member pins and guild sharing are unchanged. A new test pins every switch check and the number of send sites in `friendmembers.lua`; the rule, first-run and saved-settings tests failed before the rules existed.
- Local patches: all 27 reapply unchanged; no anchor moved. The MapUtils fade patch is still needed (1.7.15 ships the same `PlayerMovementFrameFader` check).
- Overlap review, no further rule needed:
  - MapUtils 1.7.11-1.7.15: after joining its hidden `MapUtils` channel it swaps chat channels so that channel takes the last number and the others keep their usual numbers (out of combat). The zone-info box adds Forever Legacy exploration and dungeon progress (`LEGACYPROGRESS`, on; hover for details) and a fishing icon. Quest givers include low-level quests while the minimap's low-level quest tracking is on. Map dragging is reworked (still off under `mu.worldmapmove`) and hands the map to ClassicUIForever, which is not installed. New world and zone-mask art. No new CVar writes.
  - EllesmereUI 9.9 (installed modules): nameplate custom borders snap correctly as plates grow in, non-dispellable enemy buffs follow the buff row size, enrage icons keep their row order, target arrows sit closer beside an empty aura row; unit-frame interrupt markers and empowered stage marks follow Reverse Fill; boss simple aura duration offsets apply live. Forever Essentials updates its flight-route lengths (build 1.60.1.70959). Translations updated. The Sleeping Bag timer and Loadout Manager changes are in AuraBuff Reminders, which is not installed. No new chat, group or automatic actions.
  - GatherLite 8.4.14: 240 more gathering locations (35,933 in total); Shift-click on its world-map button hides or restores its markers; minimap ring opacity, an optional custom ring colour and a switch for its minimap tooltips. Nearby-marker hiding now defaults to 150 yards, and a one-time migration turns hiding back on for profiles using regular icons that had it off. Upstream again ships CRLF copies of `LICENSE`, `scripts/libraries/LibDataBroker-1.1/README.textile`, `plugins/routes/navigation/vendor/LICENSE` and `vendor/manifest.json`; the installed copies keep their bytes.
- Backup: `addon-backups/daily-20261119-130007`.
- Verification: 2,984 Lua files under AddOns compile under Lua 5.1. Installed files match the releases byte for byte except the four locally patched files in the updated folders (`EllesmereUIForeverEssentials_Fishing.lua`, `EUI_ForeverEssentials_General_Options.lua`, `EllesmereUILocales/zhTW.lua`, `MapUtils/mapframe.lua`) and GatherLite's four line-ending-only files. 89 guard tests (1 new, 4 extended), 71 pytest tests (70 passed, 1 skipped for Splash Alert's numpy), the patch check and the adoption, sync, helper and watcher tests pass. Nothing was run in game or checked at the three supported resolutions.
- The friend rules sit with the other MapUtils rules under YUI as the chat owner, as the GearInsight network rules do. Guild pins and guild sharing, accepted earlier, are left as they were.

## 2026-11-18 - Update four addon packages (OverlapSettingsGuard 0.18.0)

- Update Auctionator 347 to 349 ([file 9690303](https://www.curseforge.com/wow/addons/auctionator/files/9690303)), Bagnon 12.1.11 to 12.1.12 ([file 9688481](https://www.curseforge.com/wow/addons/bagnon/files/9688481), all five folders), the EllesmereUI suite 9.8.8 to 9.8.9 ([file 9679998](https://www.curseforge.com/wow/addons/ellesmereui/files/9679998), the seven installed modules only) and MapUtils 1.7.9 to 1.7.10 (forever build, [file 9682395](https://www.curseforge.com/wow/addons/maputils/files/9682395)). Every TOC still lists Interface 16001; no dependency or SavedVariables declaration changed. !BugGrabber, Details, GatherLite, LootRollMover, Lueur, Skinner, Waypoint UI and YUI were already current.
- Held: GearInsight Forever 1.3.1 ([file 9686374](https://www.curseforge.com/wow/addons/gearinsight-forever/files/9686374)) is published only on the beta channel, so it is not a stable release; 1.2.3 stays installed.
- Load conditions: Auctionator 349 moves Forever's disenchant data from `Source_Mainline` into new `Source_Classic\Enchant`, `Prospect` and `Mill` TOC lines gated `[AllowLoadGameType camelot][ExcludeLoadGameType classic, standard]` (the game type every Forever TOC here uses), and retail's enchant data into `Source_Retail` for `standard`. A new test pins those lines, the files they name and that no other manifest loads a second copy.
- Guard: one new rule, 54 in total.
  - New `euife.skinningskill` (Forever Essentials `gatherSkill.skinning` = false while GearInsight Forever loads): Forever Essentials 9.8.9 adds a Skinning option to Gathering Skill (off by default) that appends the skill a skinnable creature needs to the game's Skinnable line. GearInsight always adds its own "GI: Skinning N required" line to the same unit tooltips, with no switch, so both on would show the requirement twice. The Forever Essentials adapter now reverts a named switch of a feature, not only `enabled`, and hooks each feature's `Apply` once. Tests pin both upstream hooks; the five Forever Essentials guard tests that cover it failed before the rule existed.
- Local patches: all 27 reapply unchanged; no anchor moved. The MapUtils fade patch is still needed (1.7.10 ships the same `PlayerMovementFrameFader` check), and the three BagBrother `combinedBags` anchors are unchanged.
- Overlap review, no further rule needed:
  - MapUtils 1.7.10: the world-map size grip now also resizes the window (drag; Shift-drag scales; right-click resets). The grip and any saved `WORLDMAPSIZE` apply only while `WORLDMAPSCALE` is on, which `mu.worldmapscale` keeps off, so YUI keeps the map size too; a guard test now pins that gate and failed on 1.7.9. Zone crossings, spirit healers, meeting stones and ley lines show only on zone maps; the quest-log toggle loses its corner shadow; the map zoom and panning are reworked. Its MoveAny hand-off is gone (MoveAny is not installed). No new CVar writes, messages or channels.
  - EllesmereUI 9.8.9 (installed modules): Forever Essentials adds flight time to flight-map destination tooltips (always on, no setting; no other installed addon hooks those tooltips), an opacity option for Active Form and a Skinning option for Gathering Skill (guarded above). Unit frames add a hunter pet icon whose click opens a Feed Pet grid (acts only on click), an optional PvP flag timer and a Forever druid combo-point lock until Cat Form; friendly nameplates tint group members by PvP flag; profiles gain key-bound switch buttons and screen data in export strings. Spell ID on Tooltip with a modifier now toggles `tooltipShowAuraSpellIDs` while the key is held, only when that option is on. The Loadout Manager becomes a tab of AuraBuff Reminders (not installed); a core migration splits class-wide Talent Reminders per spec. On Forever, whisper and invite names drop the realm. No new chat, group or automatic actions.
  - Auctionator 349: on Forever the price database is keyed by ruleset plus faction; the earlier shared price history moves to one faction's key at that faction's second login, and the other faction rebuilds prices from new scans. Disenchant results now treat uncommon items correctly.
  - Bagnon 12.1.12: bank bag icons and tooltips use the current bank API, Shift-click on a currency adds it to the backpack (click only), the slot-background default moves into the frame settings, and the item search fades profession-quality overlays. The `combinedBags` hook stays idle with the local patch.
- Backup: `addon-backups/daily-20261118-130007`.
- Verification: 2,981 Lua files under AddOns compile under Lua 5.1. Installed files match the releases byte for byte except the five locally patched files (`BagBrother/core/features/uiOverrides.lua`, `EllesmereUIForeverEssentials_Fishing.lua`, `EUI_ForeverEssentials_General_Options.lua`, `EllesmereUILocales/zhTW.lua`, `MapUtils/mapframe.lua`). 88 guard tests (2 new, 4 extended), 71 pytest tests (1 new; 70 passed, 1 skipped for Splash Alert's numpy), the patch check and the adoption, sync, helper and watcher tests pass. Nothing was run in game or checked at the three supported resolutions.
- `euife.skinningskill` targets the `skinning` switch alone, so Gathering Skill stays under its own GatherLite rule (`euife.gatherskill`).
- The Forever Essentials adapter gained per-rule switch names instead of a second adapter being added, because both rules use the same published `_GatherSkill` API.

## 2026-11-17 - Update four addon packages (OverlapSettingsGuard 0.17.0)

- Update the EllesmereUI suite 9.8.6 to 9.8.8 ([file 9643268](https://www.curseforge.com/wow/addons/ellesmereui/files/9643268), the seven installed modules only), GatherLite 8.4.12 to 8.4.13 ([file 9670242](https://www.curseforge.com/wow/addons/gatherlite/files/9670242)), Lueur 1.7.0 to 2.0.0 ([file 9661950](https://www.curseforge.com/wow/addons/lueur/files/9661950)) and MapUtils 1.7.6 to 1.7.9 (forever build, [file 9668058](https://www.curseforge.com/wow/addons/maputils/files/9668058)). Every TOC still lists Interface 16001; no game-type load condition, dependency or SavedVariables declaration changed. Auctionator, !BugGrabber, Details, Bagnon, LootRollMover, Skinner, Waypoint UI and YUI were already current.
- Held: GearInsight Forever 1.2.13 ([file 9667592](https://www.curseforge.com/wow/addons/gearinsight-forever/files/9667592)) is published only on the beta channel, so it is not a stable release; 1.2.3 stays installed.
- Guard: two rules removed, 53 in total. Lueur 2.0.0 removed its minimap herb and ore markers (`NodeScan.lua`, `Nodes.lua`) and its schema 11 migration deletes `nodeHerbs`/`nodeOre` from `LueurDB`, so `lueur.nodeherbs` and `lueur.nodeore` guarded a feature that no longer exists, and would have rewritten the deleted keys at every login. The rules, the Lueur adapter and the guard's `Lueur` optional dependency are removed; the Lueur tests now check that no rule or adapter remains, that the installed Lueur has no node scan and that the guard leaves `LueurDB` untouched.
- Local patches: 27 (one added). Forever Essentials 9.8.7 reworded the Fishing Sounds header comment, options tooltip and zhTW translation, so those three patches were re-anchored to the new upstream text; the volume patch still applies unchanged. 9.8.7 also adds a second set of sound settings used when the game's sound was off as fishing starts (it turns sound on and keeps music, ambience and dialog silent); a new patch adds master volume at 100% to that set too. The Bobber Indicator size patch and the MapUtils fade patch (1.7.9 ships the same `PlayerMovementFrameFader` check) are unchanged.
- Overlap review, no further rule needed:
  - EllesmereUI 9.8.7-9.8.8 (installed modules): a Secondary Spec condition for profile and buff groups, Rested Indicator settings now per profile (old account-wide values are read as the fallback), player-frame pings, Riptide in the Core Healing Buffs, stronger-buff awareness in Forever missing-buff reminders, separate Elite/Rare and Quest nameplate indicators, and an icon picker for the Macro Manager. Auto Uprank Spells now also covers Gamepad-style bars; it stays locked off by `euife.spelluprank`. Group-death announcements and other new automation are in modules not installed here (QoL, Group Finder, Bags).
  - GatherLite 8.4.13: 812 more gathering locations (35,693 in total) and the changelog page. Upstream changed line endings only in `LICENSE`, `scripts/libraries/LibDataBroker-1.1/README.textile`, `plugins/routes/navigation/vendor/LICENSE` and `vendor/manifest.json`; the installed copies keep their previous bytes.
  - Lueur 2.0.0: the code is split into separate files with per-character profiles and adds Italian, Korean, Portuguese and Chinese text (zhTW is now used on this client). It keeps soft-target interact, its CVar restore on logout and the optional herb/ore tracking alternation (`nodeSwitch`, off). The far-glow prototype is gone; a waypoint it had borrowed is handed back once at login. Its new files load only after a full client restart.
  - MapUtils 1.7.7-1.7.9: pin performance work, nearby world-map pins of one type grouped under a shared tooltip, quest-giver data, an addon compartment entry (on, switchable in `/maputils`), and a PvP quest-giver filter and One Map transitions (both off). No new CVar writes, messages or channels.
- Backup: `addon-backups/daily-20261117-141902`.
- Verification: 2,981 Lua files under AddOns compile under Lua 5.1. Installed files match the releases byte for byte except the four locally patched files and GatherLite's four line-ending-only files. 86 guard tests (Lueur tests rewritten, failing before the rules were removed), 69 pytest tests (1 skipped, see below), the patch check and the adoption, sync, helper and watcher tests pass. The Splash Alert tests need numpy, which the shared `pytest tools` run does not install, so its module now skips there instead of failing collection; its own command still runs all 50 tests, which pass. Nothing was run in game or checked at the three supported resolutions.
- The sound-off set reuses the patched effects entry but had no master volume. Adding it keeps Fishing Sounds' behaviour the same whether or not the game's sound was on.

## 2026-11-16 - Splash Alert works without calibration

- Splash Alert now builds its splash template at start-up from the game's own bite sound, `sound/spells/tradeskills/fishbite.ogg` (file 569816), read from the local game data (read-only, no network, no addon). Alerts work from the first cast; `calibrate` is optional.
- Matching compares how the spectrum changes over the sound's first quarter second (11 frames x 24 bands, onset allowed ±2 frames), not one averaged spectrum. On 1,276 sounds sampled from the game, 3.5% reach the 0.7 threshold; with the old averaged spectrum, 22% of random game sounds reached 0.75. The three `fishingbobber_ver2` sounds, which score up to 0.82 against the bite, are kept as decoys: a sound closer to one is ignored.
- The game file cannot say how loud your own bobber is, so at first any matching splash fires. Three alerts you reel in within 10 s become a learned calibration (template, loudness, threshold), after which other players' fainter splashes are ignored; the overlay shows `🎣 Splash learned`.
- `calibrate` stays for re-sampling and now first copies the existing `calibration.local.json` to `calibration.<date-time>.local.json`. The file records its source (`game`, `learned` or `calibrate`), shown by `autostart.ps1 -Mode Status`. Calibrations in the old format are set aside the same way and rebuilt from the game.
- Safety net: after three casts in a row run their full channel with nothing matched, the overlay shows `🎣 No bite heard` and the log suggests `calibrate`. Each such cast logs its closest match.
- Verification: 50 unit tests, including the real bite sound read from this installation; a bite 20 dB quieter or muffled to 3 kHz still matches (0.75-0.81) and no decoy takes it, while the bobber sounds and a tone do not match. Under heavy background noise the bite scores 0.64-0.69 and is missed; that is what the notice and `calibrate` cover. Not yet tried on a real fishing session.
- The bite sound is read from the local CASC storage by a small read-only reader, `casc.py` (local indices, BLTE, encoding table, MFST root).
- Reading the file instead of having an addon play it gives the exact sound with no need to time a capture around an in-game playback.
- Calibration files move to format 2: a time-frequency template, `source`, optional `decoys`, and a `level_db` that may be null.
- New dependency: `soundfile`, for Ogg Vorbis decoding.

## 2026-11-16 - Splash Alert shows a missing calibration

- The auto-started copy had run since 2026-11-15 without `calibration.local.json`, so it could never alert, and the only sign was a log line nobody sees while playing. `run` now shows `🎣 Not calibrated` in the overlay at the first cast without a calibration (again only if the calibration is later lost), and `autostart.ps1 -Mode Status` reports `calibrated: True/False`.
- Each counted Fishing Key press now logs `Line out`, so the log shows whether presses reach the tool.
- Verification: 28 unit tests; the overlay shows the notice and then the bite text on both monitors and closes on its timer; task restarted on the new code. Calibration itself still needs a fishing session in game.

## 2026-11-15 - Splash Alert fishing bite notifier

- New `Interface/tools/splash-alert` (not an addon): flashes a full-screen overlay when your own bobber splashes. It captures only Wow.exe's audio, counts Fishing Key presses (Delete or Backspace) only while WoW has focus, and never sends input to the game. See its [readme](../tools/splash-alert/readme.md).
- Captures audio only while a line is out (from a Fishing Key press until 25 s after the last one) and only from WoW. `autostart.ps1 -Mode Install` starts it hidden at each sign-in.
- Works with Forever Essentials' Fishing Key and Fishing Sounds; needs the game's Sound in Background on. No addon files or guard rules changed.
- Verification: 25 unit tests; live capture of the running game, and isolation and on-demand capture against a test process; overlay checked on both monitors; installed task runs hidden. Not yet run during a real fishing session.
- On a splash that matches the calibrated one, it shows a click-through overlay on every monitor: a 20% black wash with `🎣 Bite!` in Maple Mono NF CN, 64 pt, light blue, for 3 s or until the next key press.
- `calibrate` records three of your own splashes at your fishing spot. `preview` shows the overlay once.
- `autostart.ps1 -Mode Install|Status|Uninstall` registers a current-user sign-in task that starts `run` hidden through `splash_alert.vbs`, logging to `%LOCALAPPDATA%\SplashAlert`. A running copy reloads a new calibration at the next cast, and a second `run` refuses to start (single-instance guard verified).
- Detection happens on the audio outside the game because addons get no bite event and the Fishing Key relies on hearing the splash.
- The tool sends no input: an alert keeps every in-game action with the player, whereas a key presser would be unattended play.
- WASAPI process loopback isolates the game's audio, so other apps cannot cause alerts. Other players' splashes are filtered by loudness (yours is closest), a spectral match against your calibrated splash, the per-cast window and one alert per cast.
- The overlay uses PySide6: per-pixel alpha keeps the text opaque over a 20% background, it renders the colour emoji, and DPI-aware points keep the size at 1080p, 1440p and 4K.
- Windows provides the game's mixed output, not individual sounds, so the splash is still picked out by loudness and spectrum.
- Needs Windows 11 (or Windows 10 build 20348+) and Windowed (Fullscreen). There is no fallback to capturing all system audio.
- A bobber landing right beside yours can still trigger a false alert. Recalibrate after changing game volume.

## 2026-11-15 - Update three addon packages (OverlapSettingsGuard 0.16.0)

- Update Bagnon 12.1.10 to 12.1.11 ([file 9638308](https://www.curseforge.com/wow/addons/bagnon/files/9638308), all five folders), GatherLite 8.4.11 to 8.4.12 ([file 9635893](https://www.curseforge.com/wow/addons/gatherlite/files/9635893)) and MapUtils 1.7.5 to 1.7.6 (forever build, [file 9633091](https://www.curseforge.com/wow/addons/maputils/files/9633091)). Every TOC still lists Interface 16001; no TOC load condition, dependency or SavedVariables declaration changed. Auctionator, !BugGrabber, Details, EllesmereUI, LootRollMover, Lueur, Skinner, Waypoint UI and YUI were already current.
- Held: GearInsight Forever 1.2.5 ([file 9633634](https://www.curseforge.com/wow/addons/gearinsight-forever/files/9633634)) is published only on the beta channel, so it is not a stable release; 1.2.3 stays installed.
- Guard: one new rule, 55 in total.
  - New `euife.gatherskill` (Forever Essentials `gatherSkill.enabled` = false while GatherLite loads): GatherLite 8.4.12 moves its node tooltip into native tooltip post-calls for world objects and minimap tracking and now adds "Requires <profession> (<skill>)" whenever that exact line is missing, with no setting to stop it. Forever Essentials' Gathering Skill (off by default, unset in live settings) appends the same number to the game's own profession line, so both on would show the requirement twice. A test pins both upstream hooks.
- Local patches: all 26 reapply unchanged. The MapUtils fade patch is still needed (1.7.6 ships the same `PlayerMovementFrameFader` check at `mapframe.lua:561`); the three BagBrother `combinedBags` anchors did not move.
- Overlap review, no further rule needed:
  - Bagnon 12.1.11: the combined-backpack hook now opens the inventory through `ToggleBag('inventory', 0)` (still idle while `combinedBags` stays off), the guild-bank log uses `TimeUtil.GetRecentTimeDate` when present, and "Server-Side Sorting" is renamed "Blizzard Sorting". No new automation.
  - GatherLite 8.4.12: tooltip rework only, plus the changelog page. Its version broadcast is unchanged. Upstream changed `LICENSE` line endings only; the installed copy keeps its previous bytes.
  - MapUtils 1.7.6: non-Forever fixes (settings and map cog on other clients, a nil guard for library-book pins). No new CVar writes, messages or popups.
- Backup: `addon-backups/daily-20261115-184621`.
- Verification: 2,971 Lua files under AddOns compile under Lua 5.1. Installed files match the releases byte for byte except the two locally patched files (`BagBrother/core/features/uiOverrides.lua`, `MapUtils/mapframe.lua`) and GatherLite's `LICENSE` line endings. 89 guard tests (1 new, 3 extended for `euife.gatherskill`, failing without the rule), 69 pytest tests, the patch check and the adoption, sync, helper and watcher tests pass. Nothing was run in game or checked at the three supported resolutions; check with `/osg` that `euife.gatherskill` shows locked off, that hovering a herb or ore node in the world and on the minimap shows one skill-requirement line, that Bagnon still opens alone (no Blizzard combined bag), and that the world map still fades with YUI while moving.

## 2026-11-15 - Sync installs uv's Python and reports restore failures clearly

- On a fresh machine, settings restore failed with only "+ FullyQualifiedErrorId : Settings helper failed". uv had no Python, so `uv python find` failed before the helper could print a reason, and the sync logged the last line of PowerShell's multi-line error record.
- `watch_wtf_settings.ps1` now asks uv for Python 3.13 or newer and names the fix when none exists. `sync_from_github.ps1` installs one with `uv python install 3.13` during Install and before each restore, and its log carries the restore's own one-line reason.

## 2026-11-15 - Fix sync Install started from inside Interface

- `sync_from_github.ps1 -Mode Install` failed with "the item at ...\Interface is in use" when the shell's current directory was `Interface`, because Windows will not move a folder that is any process's current directory. The bootstrap now moves the folder's contents into `addon-backups\bootstrap-<timestamp>\Interface` and leaves the folder itself in place. It uses atomic renames, because `Move-Item` falls back to copy-then-delete and leaves a half-moved tree when a subfolder is locked. A locked item now fails with a hint to close programs using it, and everything is rolled back.

## 2026-11-15 - Sign-in sync from GitHub for other machines

- New `Interface/sync_from_github.ps1` and `sync_from_github.vbs`: a current-user sign-in task updates a second installation from `main`, restores the settings bundle when it changed, and fits `gxWindowedResolution` and the EllesmereUI options-panel scale to that machine's game setting or display (1920x1080, 2560x1440 or 3840x2160). See [auto-update.md](../../auto-update.md).
- `adopt_addons.ps1` now uses the shared `tools/WowResolution.psm1`; its behaviour is unchanged. No addon files changed.
- Install turns a game root into a checkout of `main`, backing up the previous Interface and carrying over `.env`, then registers the sign-in task. Sync fetches, waits for WoW to close and resets to `origin/main` before the restore and fitting steps.
- `tools/WowResolution.psm1` writes files only when their content changes, and adds Config.wtf and display detection with snapping to the three supported sizes.
- Git is used instead of zip downloads: updates are incremental, files of removed addons are deleted exactly, and the ignore rules already keep the client, WTF and `.env` out. The repository is public, so no credentials are needed.
- Restore runs only when `Settings/WTF` changed since its last success, so in-game tweaks on the second machine are not reverted at every sign-in. Failed restores retry by themselves.
- The resolution is read before restore, because restore writes the authoring machine's `gxWindowedResolution`. A value that differs from what the script last wrote is treated as a deliberate game setting.
- The `.env` alias map is still copied by hand. It changes only when exports add aliases, and keeping it off GitHub preserves the pseudonymization design.
- Install refuses an authoring checkout: one with uncommitted or unpushed work, or with the export watcher task installed. Sync force-resets tracked files, saving them first as a patch and a backup branch.
- Settings restore needs uv, the same game account logged in once, and a current `.env`. Until then, each sync updates addons and resolution and logs what is missing.

## 2026-11-15 - Update eight addon packages (OverlapSettingsGuard 0.15.0)

- Update YUI v359 to v360, Auctionator 346 to 347, Bagnon 12.1.9 to 12.1.10 (all five folders), the EllesmereUI suite 9.8.4 to 9.8.6 (the seven installed modules only), GatherLite 8.4.8 to 8.4.11, GearInsight Forever 1.1.4 to 1.2.3 (beta channel, [file 9627081](https://www.curseforge.com/wow/addons/gearinsight-forever/files/9627081), all five folders), MapUtils 1.7.1 to 1.7.5 (forever build, [file 9629926](https://www.curseforge.com/wow/addons/maputils/files/9629926)) and Skinner beta12.70688.1 to beta12.70938.1. Every TOC still lists Interface 16001. !BugGrabber, Details, LootRollMover, Lueur and Waypoint UI were already current. YUI was extracted with GBK file names; its file set matches the previous install exactly, and `!YUI_Error` stays uninstalled.
- Guard: two new early rules, 54 in total.
  - New `gi.lowrank` (`ui.lowRank`, `ui.lowRankW`, `ui.lowRankP` = false): GearInsight 1.2's low-rank spell checker, on by default in the main addon, whispers any party or raid member who casts an outdated spell rank, names them in party or raid chat and sends `GIFLR` addon messages. `LR.On()` gates every path; the other two keys are a backstop. YUI owns chat and spell ranks.
  - New `gi.buffask` (`buffAsk.auto`, `buffAsk.field` = false): the Group module's buff requests post to party or raid chat by themselves on entering a dungeon and pop up near players who can buff. Manual requests from its page still work; `BuffAsk.SyncEvents` drops the triggers at once when the module is loaded.
  - `LowRank.SetOn`/`SetWhisper`/`SetParty` and `BuffAsk.SetOpt` are hooked. Every GearInsight key and function the existing rules use is unchanged; `KeysHud.lua`, `Keys.lua`, `Leveling.lua`, `ItemLevel.lua` and `LayerGuild.lua` are byte-identical. The new one-time migrations (`shareOff1113`, `thanksOff1113`, `lvlShareV == 4`) do not touch the guard's values.
- Local patches: all 26 reapply. Skinner beta12.70938.1 loads its Forever files through `[Game]\_Support.xml [AllowLoadGameType forever]`; no other TOC here uses that game type, so the patch now replaces that line with the proven `Forever\_Support.xml [AllowLoadGameType camelot]` line instead of adding one, and the Forever files load once. The MapUtils fade patch is still needed (now `mapframe.lua:561`).
- Overlap review, no further rule needed:
  - YUI v360: five-page shopping helper (stays off under `yui.auctionhelper`), a secure profession menu on the info bar with campfire crafting/use and a disenchant-helper entry (click only, hidden in combat), talent tooltips prefer Dungeons Forever handbook data when that addon loads, addon helper can clear uninstalled-addon records. No new CVar writes, chat, group calls or popups.
  - EllesmereUI 9.8.6: per-character data moves into `EllesmereUIDB.chars[guid]` through the one-time `char_roster_v1` migration (`tools/wtf_settings.py` already excludes `chars`); Forever Essentials now requires the matching parent and loads its game-name files from EllesmereUILocales; its nameplate distance write changes from 60 to 45 (the guard still sets 41 after startup); the new Forever energy bar only shows with `showClassPower`, so `eui.nameplatepower` covers it. New options (loot history, map-fade click-through, BootyBayBroker price source) are off by default.
  - GearInsight 1.2.x, left on: talent card on the level-up popup (`ui.lvlTalent`); Mage-only whisper-for-water popup (no auto-reply); Paladin-only floating blessing button that sends `GIFPB` addon messages to the group, and a page button that rewrites key bindings outside the `gi.actionbaredits` lock; the Group module hides your own outgoing `[Gearinsight插件]` whispers (`dchat.rec.showOwn`). Bag cleanup destroys items only on click.
  - MapUtils 1.7.5: quest pickup/turn-in pins on dungeon maps, a map-view dropdown replacing "Remember map view" (the saved value migrates), "Remember quest categories" removed with its quest-header hooks. Same counts of CVar writes, addon messages, channel joins and popups as 1.7.1.
  - Skinner beta12.70938.1: Forever default border colour, Tutorial UI option, updated Auctionator, BugSack and Questie skins. Minimap changes stay behind the guarded `Minimap` settings.
  - GatherLite 8.4.9-8.4.11: node data and optional minimap ring markers (off by default); display settings move from per-character storage into AceDB profiles, and a character with its own display settings gets a profile named after it once.
  - Bagnon 12.1.10: tooltip counts on recipe items count the recipe. Auctionator 347: the black market no longer skews crafting costs; fixes undercut-cancel errors.
- `tools/profile-compatibility-tests.py` now accepts GearInsight 1.1's per-character leveling hide list; the live WTF lost the account-wide `leveling.shown` after 1.1.4's migration, so the old assertion failed independently of this update.
- Backup: `addon-backups/addon-upgrade-20261115` holds the replaced folders, the 0.14.0 guard and live WTF.
- Verification: 2,464 Lua files in the updated folders and the guard compile under Lua 5.1. Installed files match the releases byte for byte except the nine locally patched files. 88 guard tests (5 extended for 1.2.x, failing without the new rules), 69 pytest tests (patch tool, settings, baseline, cursor), fresh-profile, font, baseline, adoption, watcher and helper tests pass. Nothing was run in game or checked at the three supported resolutions; check with `/osg` that `gi.lowrank` and `gi.buffask` show locked off, that Skinner starts without errors and still skins Forever windows, and that Forever Essentials' Gathering Skill shows node names.
- `gi.lowrank` and `gi.buffask` follow the existing no-automatic-chat posture. The low-rank checker's own page stays usable.
- Replacing Skinner's line, rather than adding one, avoids risking Skinner aborting or loading its Forever files twice under the unproven `forever` game type.

## 2026-11-13 - Update four addon packages (OverlapSettingsGuard 0.14.0)

- Update YUI v357 to v359, GatherLite 8.4.7 to 8.4.8, MapUtils 1.6.3 to 1.7.1 (forever build, [file 9602570](https://www.curseforge.com/wow/addons/maputils/files/9602570)) and GearInsight Forever 1.0.1 to 1.1.4 (beta channel, [file 9593791](https://www.curseforge.com/wow/addons/gearinsight-forever/files/9593791)). Every TOC still lists Interface 16001. Auctionator, !BugGrabber, Details, EllesmereUI, Skinner, Waypoint UI, Bagnon, LootRollMover and Lueur were already current. YUI's optional `!YUI_Error` stays uninstalled; its other file names match the previous install.
- GearInsight adds two load-on-demand folders, `GearInsight_Forever_GroupMage` and `GearInsight_Forever_GroupUI`, both depending on `_Group`. `_Group` was replaced whole, removing `DungeonChat.lua` and `MageWater.lua`.
- Guard: two new rules and three changed rules, 52 in total.
  - New `gi.questshare` (`qm.share=false`): once loaded, the Group module sends your level, class, map position and quest progress every 30 seconds to guild and as hidden addon whispers to nearby players. Written before login; `QM.SetSharing(false)` drops queued messages.
  - New `gi.magewater` (`dchat.mw.thank=false`, `dchat.mw.fieldAsk=false`): 1.1.x auto-loads `_GroupMage` for non-Mages, whispers a thank-you after a trade with a Mage and pops up a request window near Mages outside instances. With both off the module loads only when used.
  - `gi.groupautoload` also writes `ui.groupLazy=true`. GearInsight 1.0.1 already loaded the Group module at every login unless `ui.groupLazy` was set, so quest sharing ran despite the old rule's stated reason; this upgrade closes that gap.
  - `gi.levelingstats`: 1.1.x moved `leveling.shown` to a per-character `leveling.hide` list and deletes `shown`. The adapter now uses `LevelingShown`/`SetLevelingShown` (hooked) when present and keeps the 1.0.x path.
  - `mu.pierpins` now writes `WORLDMAPPINS_ENABLED`. In 1.7.x `WORLDMAPPINS` covers only zone maps and world and continent maps follow `WORLDMAPPINS_AZEROTH` (unset counts as on), so the old key let piers back onto those maps. The category switch covers every map and hides the Piers button.
  - GearInsight's adapter now takes dotted section paths and several sections per rule.
- Local patches: all 26 reapply. The MapUtils fade patch is still needed: 1.7.1 still enables its fader whenever `PlayerMovementFrameFader` exists (moved to `mapframe.lua:550`).
- Overlap review, no further rule needed:
  - YUI v358-v359: action-bar icons no longer vanish or keep stale textures, macro names and cooldowns update after spell changes, Halo glow rules match readable aura stacks, Mage Arcane Blast stacks are tracked on Forever. No new CVar writes, chat or group calls; no YUI function the guard uses changed.
  - GatherLite 8.4.8: 402 more locations (34,016); data only.
  - MapUtils 1.7.1: sets `showKeyring` to 1 at every login (nothing else in the pack sets it), shows a What's New window once, adds middle-click custom markers, library-book pins, settings import/export (replaces `MAUTTAB` and reloads; the early rules apply again) and One Map terrain art. Guild map, guild invite links and its hidden channel only changed how they recognise your own messages. New hooks on the world map are post-hooks.
  - GearInsight 1.1.x: the officer auto-accept, guildmate auto-invite and auto-leave switches now ask once when unset; their one-time migration clears only `true`, so the guard's `false` values stay and nothing is asked. City nameplates also toggle `UnitNameFriendlyPlayerName`, still behind `gi.cityplates`. New, left on: a capital-city reminder to train spells in your own chat (`ui.trainRemind`). The loot tooltip line moved to `LootTip.lua` unchanged. The new `*Stub`/`*Init` files are placeholders for future split modules; every key and function the guard uses still lives in the main folder.
- Caveat: the leveling window is now per character and the guard reverts it two seconds after entering the world, so a character that never closed it can show it briefly once.
- Backup: `addon-backups/addon-upgrade-20261113` holds the replaced folders, the 0.13.0 guard and live WTF.
- Verification: 1,299 Lua files in the updated folders and the guard compile under Lua 5.1. 88 guard tests (1 new, 6 updated for 1.1.x and 1.7.x), 69 pytest tests (patch tool, settings, baseline, cursor), fresh-profile, font, adoption, watcher and helper tests pass. Nothing was run in game or checked at the three supported resolutions; check with `/osg` that `gi.questshare`, `gi.magewater`, `gi.groupautoload`, `gi.levelingstats` and `mu.pierpins` show locked off, that no Group module loads at login (`/gi` Group tab still opens it), that piers stay hidden on the continent map, and the action bars and world-map fade while moving, with BugGrabber.
- The Mage water whisper is outbound chat, which YUI owns.

## 2026-11-12 - Update GearInsight Forever to 1.0.1 (OverlapSettingsGuard 0.13.0)

- Update GearInsight Forever 0.7.4 to 1.0.1 (beta channel, [file 9574276](https://www.curseforge.com/wow/addons/gearinsight-forever/files/9574276)), all three folders. Every TOC lists Interface 16001; Group and Guild stay load-on-demand. The installed files are byte-identical to the release.
- Guard: seven new rules and one extended rule, 50 in total. While YUI loads, `gi.layernetwork` (`layer.on`, `pub`, `helper` off with `helperV=2`), `gi.layerautoaccept` (`autoAccept`), `gi.layerautoinvite` (`autoHelp`) and `gi.layerautoleave` (`autoLeave`) keep the layer network's broadcasts and automatic group changes off, and `gi.groupautoload` (`qm.thanks=false`) stops the Group module loading by itself in a group. `gi.cityplates` (`cityPlates.on`) keeps city-only friendly-nameplate hiding off under EUI Nameplates, and `gi.itemlevel` (`ui.ilvl`) keeps GearInsight's item level off under YUI's equipment info. `gi.guildchatlevel` now also covers the whisper and party prefixes. Every rule except `gi.itemlevel` and `gi.guildchatlevel` is written to `GearInsightForeverDB` when the guard loads, before the first layer heartbeat.
- The layer rules have no competing owner; they pair with YUI as the chat and group owner, as agreed before the upgrade. Side effect of `gi.groupautoload`: the thank-you popup after a group ends is gone, because GearInsight has no separate switch for the auto-load.
- Every existing GearInsight key and method the guard uses is unchanged (`keysHud`, `leveling.shown`, `qm.autoPlates`/`platesV3`/`platesWeOpened`, the ten `Keys` editing functions, `GuildChatLevel.Enabled`/`SetEnabled`).
- Left on, worth knowing: tent-sharing pop-up and a thank-you whisper after leaving the tent owner's group, XP-check window and alerts, auto-whisper to dungeon recruit responders missing level or role (Group module), What's New pop-up, material-source tooltip line, Traditional Chinese conversion on zhTW. Opening the Group tab still starts quest-mate sharing until `/gi qm off`. Its Group/Guild loader still re-enables those modules if they are disabled in the addon list.
- Backup: `addon-backups/gearinsight-upgrade-20261112` holds the 0.7.4 folders and live WTF.
- Verification: 94 GearInsight Lua files compile under Lua 5.1. 87 guard tests (7 new), patch-tool, settings, baseline and fresh-profile tests pass. Nothing was run in game; check with `/osg` that all GearInsight rules show locked off, that no `GIFM` channel is joined, that party invites from officers still prompt, and that item level shows only from YUI.
- Settings are written straight into GearInsight's saved table because GearInsight sends its first heartbeat on the first frame after loading and publishes no API for most switches.

## 2026-11-12 - Update six addon packages (OverlapSettingsGuard 0.12.0)

- Update YUI v355 to v357, Auctionator 344 to 346, Bagnon 12.1.8 to 12.1.9 (all five folders), MapUtils 1.5.6 to 1.6.3 (forever build), GatherLite 8.4.5 to 8.4.7 and Lueur 1.6.1 to 1.7.0. Every TOC still lists Interface 16001. Details, EllesmereUI, !BugGrabber, Waypoint UI, LootRollMover and Skinner were already current. YUI was extracted with GBK file names; its 178 Chinese file names match the previous install.
- Not installed: YUI v357's new optional `!YUI_Error` folder. It bundles BugGrabber 12.1.1, which stays idle beside !BugGrabber, and registers as a BugGrabber display, which silences BugGrabber's chat notice so errors show only in YUI's own viewer (`/yuierror`). YUI's error recorder stays hidden without it.
- Held: GearInsight Forever stays at 0.7.4. Release 1.0.1 (beta) keeps every 0.9.7 hold reason on by default: the layer network (auto-accept officer invites, auto-invite guildmates, auto-leave, 60-second broadcasts to guild and a hidden per-map channel, sent on the first frame after load), city-only friendly-nameplate CVar toggling, whisper/party level prefixes, and the Group module loading by itself in any group. It also adds item-level display that duplicates YUI's. About seven new early guard rules would be needed first.
- Guard: new rule `yui.auctionhelper`, 43 in total. YUI v357 loads its Auction Helper on Forever, on by default; it docks a shopping panel beside the auction house that overlaps Auctionator. The rule keeps `Components.AuctionHelper` off in the active and stored profiles while Auctionator loads, through YUI's `Components:SetFeatureEnabled`, which hides the panel at once without a reload. Every other key and function the YUI, MapUtils and Lueur adapters use is unchanged.
- Local patches: all 26 reapply unchanged. The MapUtils fade patch is still needed: 1.6.3 still enables its fader whenever `PlayerMovementFrameFader` exists.
- Overlap review, no further rule needed:
  - YUI v356-v357: built-in error log, Mage scroll/Intellect/armor tool buttons (Mages get a new tool bar, on by default, bottom centre at y=232), shared Mage/Hunter/Shaman class-bar layout, camp tools on the quest-item bar, shift-click world markers on the raid-marker bar, Druid page and keybinding sync fixes. Its installer now imports Edit Mode layout "YUI v4" and deletes older "YUI v…" layouts, and its alignment step writes EllesmereUI `petFrames.ownerSide`; both run only through the installer or a character's first setup. No new CVar writes or chat traffic.
  - MapUtils 1.6.3: cog menu on the map title bar, a map-icons bar, party list and zone-info box (Blizzard's map area label is always hidden), waypoint distance in metres by default, guild members grouped by zone, terrain fade sliders, pier icon style. The map-icons bar's Piers button can switch `WORLDMAPPINS` back on; `mu.pierpins` reverts it at the next load. No new network traffic or CVar writes.
  - Bagnon 12.1.9: BagBrother hooks `ToggleBackpack_Combined` to hide Blizzard's combined bag window itself; it stays idle while the local patch keeps `combinedBags` off. Soul Shards count in the souls rule. The APIs YUI's enchanting entry and Skinner use are unchanged.
  - Auctionator 346: copper shows again for gear (Blizzard fixed the AH error), Forever crafting profit no longer rounds to silver, percentage prices round down to whole copper.
  - GatherLite 8.4.7: 1,549 more locations (33,614), Demonsage and three chest types, accent-insensitive name matching. Lueur 1.7.0: Brackets effect restored, ignore-by-name; `nodeHerbs`/`nodeOre` and its CVar handling are unchanged.
- Backup: `addon-backups/addon-upgrade-20261112` holds the replaced folders and live WTF.
- Verification: all Lua in the updated folders compiles under Lua 5.1 (1,663 files). 80 guard tests (5 new), 13 patch-tool tests, settings, baseline, cursor, fresh-profile, font, adoption and watcher tests pass. Nothing was run in game or checked at the three supported resolutions; check for a Bagnon load error and that B opens only Bagnon, that the YUI auction panel stays hidden at the auction house, that the MapUtils cog and YUI's map drag handle both work, the Mage tool bar position, and the world-map fade while moving, with BugGrabber.
- Turning the Auction Helper off through YUI's component switch keeps its saved shopping lists.

## 2026-11-10 - Update seven addon packages and patch MapUtils fade

- Update YUI v354 to v355, Auctionator 342 to 344, Details 15402.172 to 15410.172 (the six installed folders), the EllesmereUI suite 9.8 to 9.8.4 (installed modules only), GatherLite 8.4.3 to 8.4.5, Lueur 1.5.0 to 1.6.1 and MapUtils 1.4.25 to 1.5.6 (forever build). Every TOC still lists Interface 16001. !BugGrabber, Bagnon, Waypoint UI, LootRollMover and Skinner were already current. YUI was extracted with GBK file names so its Chinese media names match the previous install.
- Held: GearInsight Forever stays at 0.7.4. Release 0.9.7 (beta) turns on, by default and outside the guard: a layer-hopping network that auto-accepts guild officers' invites, auto-invites guildmates who ask, leaves the party after a layer change, and every 60 seconds sends level, class, map, layer and quest IDs to guild and to a hidden public channel per map; city-only friendly-nameplate toggling through the nameplate CVars that EUI Nameplates owns; and level/zone prefixes on whisper and party chat that `gi.guildchatlevel` does not cover. Its Group module also loads by itself in any group. Upgrading needs new guard rules first.
- Local patch: MapUtils 1.5.x keeps its world-map fader enabled whenever `PlayerMovementFrameFader` exists, even with `WORLDMAPFADE` off, then holds the map at full opacity and its `SetAlpha` hook undoes YUI's fade while moving (saved YUI fade: on, 0.4). The patch restores the 1.4.25 `isEnabled` check, so `mu.worldmapfade` works again. `tools/apply_addon_patches.py` now has 26 patches, all applied.
- Guard: no rule changes, still 42 rules. Every key and function the YUI, EllesmereUI, Forever Essentials, MapUtils and Lueur adapters use is unchanged. Lueur 1.6.0 defaults `nodeHerbs`/`nodeOre` to off; the guard test now accepts either default, and the adapter comment and guard readme say so.
- Overlap review, no new rule needed:
  - YUI v355: error/info message mover (off by default), auto-repair skips characters below level 10 (default), guild invite removed from the Forever right-click menu, add-friend uses the game's dialog, case-insensitive chat keyword filter (still off under the guard). Its enchanting entry on Bagnon's backpack now appears, because the check that allowed only Bagnon 12.1.7 is gone.
  - EllesmereUI 9.8.4: new features that overlap other owners are off by default; friendly NPC name-only plates show raid markers. Six one-time announcement popups were deleted upstream. Per-character data is re-keyed to the character GUID at each character's first login. Friendly plates now move the game's interact icon onto game-object nameplates, which Lueur 1.6.x handles, so the two were updated together.
  - Details 15410: adds Damage/Healing Spells displays for the local player. The row-hover local patch is now redundant upstream but harmless; the death-log and Midnight breakdown patches are still needed.
  - MapUtils 1.5.6: separate zone and city map styles, Ironforge underground art, de-duplicated version notices, a world-map fullscreen button that ignores YUI's window placement (acts only when clicked), and the map backdrop is always hidden. With One Map off, zone art now still draws unless the style is MAP. The other three `MAUTTAB` rules and their pre-login timing still hold.
  - Lueur 1.6.1: new glow effects; Brackets and Reticle migrate to Sigil and Aura. GatherLite 8.4.5: 607 more nodes; automatic tracking switching replaced by a clickable minimap reminder.
  - Auctionator 344: Forever selling fixes (copper hidden for gear, prices round up to silver). On RP-PvP realms with regional unique names, old price history is not reused.
- Backup: `addon-backups/addon-upgrade-20261110` holds the replaced folders and live WTF.
- Verification: 321 changed Lua files compile under Lua 5.1. 75 guard tests, 13 patch-tool tests, settings, baseline, cursor, fresh-profile, font and adoption tests pass. Nothing was run in game or checked at the three supported resolutions; check the world-map fade while moving, the Lueur glow on game objects, and Details' new spell displays with BugGrabber.
- The one-line patch keeps YUI as the world-map fade owner, matching the existing `mu.worldmapfade` decision. Handing the fade to MapUtils instead would have changed the look and the guard's ownership split.

## 2026-11-09 - Restore unexplored areas on the world map (OverlapSettingsGuard 0.11.1)

- Problem: unexplored parts of the world map showed as blank parchment after MapUtils was installed on 2026-11-08.
- Cause: MapUtils' One Map view, on by default, draws its own zone art and hides the exploration layer YUI's reveal draws on. That art only includes unexplored areas when MapUtils' own reveal is on, and `mu.mapreveal` kept it off.
- Fix: MapUtils now owns the reveal. `mu.mapreveal` is removed and the new `yui.mapreveal` keeps YUI's reveal off in every profile while MapUtils loads, so the two never draw twice when One Map is off or a city map is shown. Still 42 rules. The `euife.mapreveal` rule stays, with its reason reworded.
- Saved setting: `REVEALMAP` in the account's `MapUtils.lua` changed from false to true, because the removed rule had written false. No other MapUtils or YUI setting changed.
- Coverage: MapUtils has reveal data for 45 map art IDs. The 39 more in YUI's data appear to be superseded art (Durotar's old art ID shares files with its current one); EUI Forever Essentials has the identical 45, GatherLite's Leatrix data 44 of them, and neither lists the 39.
- Appearance: MapUtils' saved tint is Blue (0.6, 0.6, 1, opaque), which is close to YUI's blue (0.65, 0.75, 1 at 65% opacity) but not identical. Change it under Unexplored areas in `/maputils`. Only zone maps are tinted, as upstream does.
- Backup: `addon-backups/map-reveal-owner-20261109` holds the previous `MapUtils.lua` saved variables.
- Verification: 75 guard tests pass, 4 of them new. Nothing was run in game or checked at the three supported resolutions.
- MapUtils is the one owner that works with One Map on or off. Turning One Map off instead would have kept YUI's look but removed stepless zoom.
- Removing MapUtils later leaves YUI's reveal saved as off, so turn it back on in YUI.

## 2026-11-09 - Install GatherLite 8.4.3 and Lueur 1.5.0 (OverlapSettingsGuard 0.11.0)

- Install `GatherLite` 8.4.3 by Wuild ([file 9510987](https://www.curseforge.com/wow/addons/gatherlite/files/9510987)) and `Lueur` 1.5.0 by Armytille ([file 9523609](https://www.curseforge.com/wow/addons/lueur/files/9523609)) from CurseForge. Both TOCs list Interface 16001, the installed files are byte-identical to the releases, and both are enabled in all 15 character addon lists. DungeonsForever was reviewed and not adopted: it overlaps GearInsight, MapUtils and YUI's spellbook and talent handling, and loads all seven modules at login by default.
- Guard: two new rules, 42 in total. `lueur.nodeherbs` and `lueur.nodeore` keep Lueur's minimap markers off while MapUtils loads, using a new `Lueur` adapter.
- Overlap review, no rule needed: GatherLite's minimap markers show possible spawn locations rather than tracked nodes, so they stay on beside MapUtils'. Its map reveal and zoom apply only to its own window.
- Defaults left on and worth knowing: GatherLite broadcasts its version number every 10 seconds to guild, group and yell addon channels and loads about 12 MB of route data at login. Lueur keeps soft-target interact on at 15 yards in all directions until logout.
- Caveats: Lueur shares `SoftTargetInteractRange` with EUI Fishing Key, and its glow attaches to game-object nameplates that EUI Nameplates also handles; check fishing and that the glow appears. GatherLite's compressed route data was not decoded during review.
- Backup: `addon-backups/gatherlite-lueur-install-20261109` holds the 15 edited character addon lists.
- Verification: 71 guard tests pass, 6 of them new. Nothing was run in game or checked at the three supported resolutions.
- GatherLite adds known gathering locations, fish areas and zone routes. Lueur adds an in-world glow on the object you would interact with.
- MapUtils stays the owner of markers for tracked nodes because Lueur draws the same nodes and each of its scans briefly hides the minimap.
- Lueur publishes no API, so the guard writes its saved table before login, when no reload is needed.

## 2026-11-09 - Silence other channels in Forever Essentials Fishing Sounds

- Local patch to EllesmereUI Forever Essentials 9.8: while Fishing Sounds is on and you fish, music, ambience and dialog go to 0 and effects and master volume go to 100%, instead of music and ambience × 0.3 and effects at least 80%. The existing CVar hold restores your exact values when you move, enter combat or change zone. `tools/apply_addon_patches.py` reapplies it, now 25 patches.
- The tooltip and its zhTW translation describe the new behavior. Other locales show the English text until upstream translates it.
- Not possible: hearing only your own float. Every float plays the same sound file on the effects channel, and addons get no bite or sound event, so other players' floats stay audible and are raised along with yours. Researched against addon listings, the Blizzard forums and addon-author notes; none shows a way around this.
- Overlap review, no new rule needed: YUI only offers manual volume controls and writes no volume during fishing.
- Verification: 12 patch-tool tests pass, one of them new. Nothing was run in game.

## 2026-11-08 - Install MapUtils 1.4.25 (OverlapSettingsGuard 0.10.0)

- Install `MapUtils` 1.4.25 by D4KiR from CurseForge ([file 9494803](https://www.curseforge.com/wow/addons/maputils/files/9494803)); `MapUtils_Camelot.toc` lists Interface 16001 and the installed files are byte-identical to the release. It is enabled in all 15 character addon lists. Chosen over BetterMaps 1.28.0 because it ships 224 boss pins (BetterMaps ships 32 positions, 31 of them rough, and learns the rest from kills) and adds pins to the existing map.
- Guard: seven new rules, 40 in total. `mu.worldmapmove`, `mu.worldmapscale`, `mu.worldmapfade`, `mu.mapreveal` and `mu.pierpins` keep the competing MapUtils settings off while YUI loads. `yui.flightmarkers` keeps YUI's flight-point marker off, so MapUtils' discovered/undiscovered pins are the only ones. `euife.zonelevels` keeps Forever Essentials Zone Levels off. New `Adapters/MapUtils.lua` writes `MAUTTAB`, because MapUtils publishes no API; its rules run before `PLAYER_LOGIN`.
- Overlap review, no rule needed: moving transports, minimap piers, dungeon entrances, meeting stones, zone crossings, quest-giver pins and gathering icons have no installed counterpart. One Map (stepless zoom, on by default) changes how the world map zooms, but YUI has no equivalent. MapUtils yields its window control to YUI by itself once YUI has made the map movable or scaled it (saved YUI scale 1.4).
- Defaults left on and worth knowing: MapUtils shares your map position with your guild (at most every 5 seconds while moving, never in instances) and joins a hidden `MapUtils` chat channel, using guild and group messages too, to exchange transport timetables. Switch these off in `/maputils`.
- Caveats: MapUtils uses its own dungeon maps and boss pins only if the client has no native art for those instances; confirm "Show boss pins" appears in `/maputils`. Undiscovered flight points need each character to open a flight master before they are confirmed. Neither fishing pool locations nor zone-crossing coverage were checked in game. Nothing was run in game, including appearance at 1080p, 1440p and 4K.
- Backup: `addon-backups/maputils-install-20261108` holds the 15 edited character addon lists.
- Verification: 65 guard tests pass, 9 of them new.
- MapUtils adds undiscovered flight points, zone crossings, fishing-skill and zone-level labels, and dungeon maps with boss pins.
- YUI keeps the map window and the static transport markers it already manages. MapUtils owns flight points because YUI shows an unconfirmed point as a normal pin.

## 2026-11-07 - Update six addon packages (OverlapSettingsGuard 0.9.1)

- Update YUI v352 to v354, GearInsight Forever 0.5.11 to 0.7.4 (beta channel, like earlier versions), EllesmereUI suite 9.7.6 to 9.8 (installed modules only), Details 15400.172 to 15402.172 (the six installed folders), Auctionator 341 to 342 and !BugGrabber v12.1.0 to v12.1.1. Every TOC still lists Interface 16001. Skinner, Waypoint UI, Bagnon and LootRollMover were already current. Details' newer `-1`/`-2` alpha builds and the uninstalled EUI modules, `Details_Streamer` and `Details_Vanguard` are not installed.
- Local patches: all 21 reapply unchanged. Details 15402 now has its own secret check on row-hover truncation, but only when `IsAddonApocalypseWow()` is true, so the local patch is kept.
- Guard: `yui.chatkeywordfilter` keeps YChat's keyword filter off. Its reason text now says GearInsight owns level-up filtering through `/gi lvlmute` rather than claiming the filter is on: GearInsight 0.7.x turned its level-up filter off by default, so other players' level-up announcements now show in chat until `/gi 屏蔽升级 开` is used. YUI v354 adds `[GearInsight插件]` to its default keywords (the filter stays off) and migrates uncustomized keyword lists without changing `enabled`.
- Overlap review, no new rule needed:
  - GearInsight 0.7.x: all guarded keys and the ten locked editing methods are unchanged. New default-on features stay within GearInsight or need a click: PvP kill/death pop-up (its map link briefly sets and restores the user waypoint; watch for Waypoint UI flicker), guild level-prefix zone tag (inactive under `gi.guildchatlevel`), character-panel corner icons, quest-chain tracker, guild-invite menu entry, LibDBIcon minimap button, and free-for-all loot when leading a group formed from its Group tab. Own level-ups now post to guild automatically every fifth level with a pop-up at other levels; the old milestone default is migrated. Hunter-pet sightings and tames, with NPC ID and coordinates, are always recorded for its updater. No new CVars, bindings, Edit Mode writes or protected calls.
  - YUI v354: the quest-tracker scroll and auto-turn-in button now follow EllesmereUI's custom quest tracker through hooks and write no EUI settings. Paladin Seal of Righteousness tracking migrates to ranks 1-8.
  - EllesmereUI 9.8: guarded keys unchanged. New default-on options (target sounds, elite/classification markers in instances) stay within EUI. The 97 new files are rounded-corner masks, two icons and a friends list that runs only with the uninstalled Blizzard Skins module. The saved damage font now applies only if the client locale can draw it; on zhTW this needs LSM to list `Fonts\YUILongZhu.ttf`, which YUI registers after EUI loads, so the font is first applied at `PLAYER_LOGIN` instead of at load. Unverified in game.
  - Details 15402: `show_percent` now defaults on (cosmetic, one-time upgrade). The `cooltip.lua:2517` secret-value error is fixed upstream, `rounded_panel.lua:432` partly, and `fw.lua:6016` is unchanged.
  - Auctionator 342: Forever search/duration fixes. It now drops Hidden Items and favourites whose item is unknown to the client.
- `tools/font-asset-tests.py` now loads EUI's real damage-font locale gate instead of failing on the missing `EllesmereUI` table.
- Backup: `addon-backups/addon-upgrade-20261107` holds the replaced folders and live WTF.
- Verification: 56 guard tests, 11 patch-tool tests, settings, baseline, fresh-profile, font and adoption tests pass. 2,673 Lua files compile under Lua 5.1 except five unchanged-style files that start with a UTF-8 BOM, which the client accepts. Nothing was run in game.
- GearInsight is kept as the single owner of level-up announcement filtering, even though it is now off by default, rather than re-enabling YUI's broader keyword filter.

## 2026-11-06 - Enlarge the Forever Essentials Bobber Indicator

- `EllesmereUIForeverEssentials_Fishing.lua`: `INDICATOR_SIZE` 40 → 100 UI units, as a local patch in `tools/apply_addon_patches.py`. Upstream hard-codes the size and registers the indicator with Unlock Mode as fixed-size, so there was no setting for it. The key label and border scale with it; its saved position is unchanged.
- Caveat: the indicator is a status icon only. Clicks pass through it to the world, but it takes mouse hover, so the cursor cannot hover a bobber behind it; keep it away from where the bobber lands (move it in Unlock Mode). The size is in UI units, so its share of the screen depends on the UI scale at 1080p, 1440p and 4K. Unverified in game.
- Verification: `apply_addon_patches.py --check` reports 21 patches in place; `tools/test_apply_addon_patches.py` passes.

## 2026-11-06 - Keep only the latest two adoption backups

- `adopt_addons.ps1`: after a successful adoption, delete older backups the script made in the destination's `addon-backups`, keeping the newest two (including the one just made). Only folders named like the script's own backups (`yyyyMMdd-HHmmss-<guid>`) are counted; hand-made backups there are never touched. A backup that cannot be deleted produces a warning, not a failed adoption. Failed or rolled-back runs prune nothing.
- Verification: `tools/adopt-addons-tests.ps1` passes, including a new check that a third run removes the oldest backup and keeps an unrelated folder.

## 2026-11-06 - Replace LootRollAnchor with LootRollMover 8.3

- Install `LootRollMover` 8.3 by Xruptor from CurseForge ([file 9163856](https://www.curseforge.com/wow/addons/lootrollmover/files/9163856)); its TOC lists Interface 16001. Upstream files unchanged. It takes LootRollAnchor's place in all 14 character addon lists.
- Remove the local `LootRollAnchor` addon, its tests and its current documentation (revert of `f255b24`); its `LootRollAnchorDB` saved variables are deleted. The 2026-11-05 entry below is kept as history.
- Account-wide default in `LRMDB` (LootRollMover has no profiles or per-character settings, so it applies to every character): anchor `BOTTOM` of UIParent, x=-4, y=154. In the shared `Default` YUI profile all characters use, action bar 3's top is 113 UI units above the screen bottom (main bar y=3, then main, bar 2 and bar 3 at 36 units with 1-unit gaps). The stance and totem bars sit 2 units above bar 3's top-left corner at 36 units tall, so their top is 151 and can reach the roll column for classes with three or more buttons. The first roll window's bottom is 5 units above that (156). No UI scale is set, so the screen is 768 units tall and the gap is the same at 1080p, 1440p and 4K. The -4/+2 offsets cancel the gap LootRollMover leaves between its anchor and the roll window, which keeps the window centred.
- `alertEnabled=false`: LootRollMover otherwise moves Blizzard's alert toasts to a new anchor at screen centre. No other setting is changed.
- Overlap review: no other installed addon positions the roll stack or alert toasts on this client; YUI's loot-roll bridge loads only on retail. No guard policy is added.
- Caveats: YUI HUD groups centred near y=169 (important, utility, resources) and the buff group can still overlap the roll stack while it is shown; accepted because rolls are short-lived. The position is fixed, so it does not follow later changes to YUI bar size, rows or position; drag it with `/lrm anchor`. LootRollMover re-anchors the roll windows from Blizzard's `GroupLootContainer_Update`/`GroupLootFrame_OnShow` hooks; whether this client's bottom-managed layout moves them afterwards is unverified in-game, as is placement at 1080p, 1440p and 4K.
- Backups of the edited character addon lists are in `addon-backups/lootrollanchor-removal-20261106`.
- A maintained community addon with a fixed, user-adjustable anchor replaces local placement code that depended on EllesmereUI's frame placer and YUI internals.

## 2026-11-06 - Install EllesmereUI Forever Essentials for its fishing tools (OverlapSettingsGuard 0.9.0)

- Install `EllesmereUIForeverEssentials` 9.7.6 from the same suite release as the other EUI modules ([file 9450137](https://www.curseforge.com/wow/addons/ellesmereui/files/9450137)); upstream files unchanged. This reverses the 2026-11-05 decision to keep it out. Its options pages were already installed with `EllesmereUIOptions`, so the Fishing settings showed in the panel but did nothing. It is enabled in all 14 character addon lists.
- Wanted features: Fishing Key (one key equips your best pole, casts, reels in through soft interact, applies lures and shows a bobber indicator), Double-Click to Cast, Fishing Sounds, and the world map's Show Fishing Skill. Every fishing option is off until set in EllesmereUI → Forever Essentials → General → Fishing.
- No module settings were saved before, so only upstream defaults apply: every feature is off except Flight Timer, which nothing else installed provides.
- Eight new guard rules (adapter `ForeverEssentials`) lock off the features that duplicate an installed owner: spell uprank, map reveal, map fade, travel markers, junk items, classic spellbook and classic talents (YUI), and the threat meter (Details_TinyThreat). The guard sets `enabled=false` and calls the feature's `Apply`, so no reload is needed.
- Overlap review, no rule needed: the fishing key temporarily raises the `SoftTargetInteract*` CVars and fishing sounds the volume CVars while fishing, then restores them; no installed addon or startup CVar touches them. No installed addon has a fishing key or zone-level labels. YUI only records known flight paths and has no flight timer. The other unguarded features (gathering skill, loot feed, quest rewards, pet summon, active form, simplified stats, macro manager) are off by default and were not reviewed; review them before switching one on.
- Verification: 56 guard tests pass (five new), and every module and guard Lua file compiles under Lua 5.1. Unverified in game.

## 2026-11-05 - Fix loot roll window position (LootRollAnchor 0.1.0)

- Problem: the group loot roll window appeared at wrong spots, and sometimes not visibly at all before its roll timed out.
- Cause, from the Forever 1.60.1.70790 interface source:
  - Blizzard places `GroupLootContainer` (the roll stack) in its bottom managed container. The container's height comes from the first visible, default-position frame in `OverrideActionBar`, `MultiBarBottomLeft` and `MicroMenuContainer` (`Blizzard_EditMode/Camelot/EditModeUtil.lua`).
  - YUI hides the micro menu and keeps the native bars as invisible copies, so the height is read from frames that are not where the visible bars are, and it changes whenever Blizzard re-runs its bottom layout.
  - YUI's bridge that lifts the roll stack above its bars and HUD (`YHUD/View/Bridges/Loot.lua`) loads only on retail.
- Fix: new local addon `LootRollAnchor`. It registers an EllesmereUI frame placer for `GroupLootContainer`, which runs each time Blizzard lays the stack out, before the frame draws. The stack is centred on screen, starts 120 UI units above the bottom of the screen, and steps above every shown YUI action-bar holder and YHUD group in the roll column. It is enabled in all 14 existing character addon lists.
- Overlap review: no other installed addon positions the roll stack. Skinner's loot-frame skin is styling only. EllesmereUI's `cdm` placer owner is otherwise used only by the absent EllesmereUICooldownManager. No guard policy is added.
- Caveats:
  - The "not shown until timeout" symptom is attributed to the same misplacement and is not confirmed in-game.
  - A YUI frame that appears only after a roll opens is not avoided until the next layout.
  - `/lra` reports the current anchor and the computed spot.
- Verification: 8 new LootRollAnchor tests and the existing suites pass, and the addon's Lua compiles under Lua 5.1. Placement is unverified in-game at 1080p, 1440p and 4K.
- A separate addon keeps the fix out of upstream files and survives YUI updates. The EllesmereUI frame placer is used rather than direct `SetPoint` calls because it also hands Blizzard's anchor back when it is removed.
- Requires EllesmereUI.

## 2026-11-05 - Guard Details row hover against a secret truncation value

- Problem: hovering a Details meter row threw `window_main.lua:1022: attempt to perform boolean test on a secret boolean value` (BugGrabber, 4 times in the first session on the upgraded pack). Upstream skips the truncation check only when the row text has a secret aspect, but `IsTruncated()` can still return a secret boolean. The line is unchanged between 15339 and 15400, so the upgrade did not cause it.
- A local patch skips the check when the result is secret, so the pop-out for long names is not shown for that row. `tools/apply_addon_patches.py` now holds 20 patches.
- The same session logged one `ADDON_ACTION_BLOCKED` for `Button:SetPassThroughButtons()` from Blizzard's world-map quest pins, blamed on GearInsight. An earlier session, before the upgrade, blamed Skinner for the same error, so it is left alone. The two new chat guard rules saved `messageFilter.enabled=false` and `guildChatLevel=false`. The `MultiBarRight:SetScale` warning and the Skinner startup errors did not return.
- Verification: patch-tool tests pass, and all 2,625 Lua files compile under Lua 5.1. The fix is unverified in-game.

## 2026-11-05 - Update six addon packages and guard two new chat filters (OverlapSettingsGuard 0.8.3)

- Update YUI v351 to v352, GearInsight Forever 0.5.9 to 0.5.11, EllesmereUI suite 9.7.3 to 9.7.6, Details 15339.172 to 15400.172, Waypoint UI 1.7.4 to 1.7.5 and Bagnon 12.1.7 to 12.1.8. Skinner and Auctionator were already current. !BugGrabber stays at v12.1.0.
- Keep `EllesmereUIForeverEssentials` and the other unused EUI modules, `Details_Streamer` and `Details_Vanguard` out. Forever Essentials competes with YUI's rank upgrade, map reveal and fade, junk selling and talent/spellbook handling, and with Details' threat display.
- Two new guard rules, both active while YUI and GearInsight load:
  - `yui.chatkeywordfilter`: YUI v352's YChat keyword filter is on by default and hides any player message containing `[GearInsight 无限版]` or `白云飞整合插件任务指南` in 19 channels, history and replay. GearInsight's own level-up filter already covers its announcements. The guard turns `messageFilter.enabled` off through YChat's setter in the active profile, and in stored profiles that have a YChat table. The keyword list is kept.
  - `gi.guildchatlevel`: GearInsight 0.5.11 re-enables the guild/officer level prefix (`[26]` before the message) through a chat filter, and YUI owns chat. The guard sets `ui.guildChatLevel=false`. The filter checks the flag per message, so no reload is needed.
- Details now ships upstream commit `803d6220` and our parser guard, so four of the six local Details patches are already upstream. The death-log (`util.lua`) and Midnight breakdown lookups still need the local patch. The patch tool still holds 19 patches and applies cleanly.
- Overlap review, no further rule needed:
  - GearInsight 0.5.11 quest-mate sharing now uses guild chat and hidden addon whispers to up to six nearby players. It runs only after the Group tab loads, and `/gi qm off` stops it. GearInsight now also records gathering-node coordinates. All ten locked editing methods are unchanged.
  - Waypoint UI hooks the YUI minimap's `OnMouseUp` for custom pins, which are off by default.
  - EUI 9.7.4-9.7.6 adds only opt-in features to installed modules. Under the WoW Forever nameplate style, only Highlight marks the target now (Glow and border choices are ignored).
  - Bagnon 12.1.8 only stops counting warband bank slots on Forever.
- Risk review: none of the six updates changes a key or method the guard uses, and the new versions write no Edit Mode layouts or CVars.
  - Unverified API on 1.60.1: Waypoint UI's new `SuperTrackedFrame:CheckInitializeNavigationFrame()` call, and EUI's opt-in unit-frame Max Health Style (`GetUnitTotalModifiedMaxHealthPercent`). Leave Max Health Style off until it is confirmed in-game.
  - YUI now requires a windup block in ranged swing-timer settings, which its validation fills in.
- YUI's archive has Chinese media filenames, which `unzip` garbled. It was extracted with the archive's UTF-8 names instead, and all 178 voice/music files match v351 byte for byte.
- Backup: `addon-backups/addon-upgrade-20261105` holds the replaced folders and live WTF.
- Verification:
  - 51 guard tests pass, 4 of them new. 11 patch-tool tests, 44 settings tests and 7 baseline tests pass, plus the baseline runtime, fresh-profile, font and adoption checks.
  - All 2,625 Lua files under AddOns compile under Lua 5.1.
  - Nothing was run in game: settings migrations, `/osg` (25 rules), the two chat rules, nameplate target marking and appearance at 1080p/1440p/4K still need in-game checks.
- The live state goes through each addon's own setter (`SetMessageFilterEnabled`, `GuildChatLevel.SetEnabled`), so YChat refreshes its filter interests and no reload is needed.

## 2026-11-05 - Turn off bloom at startup (OverlapSettingsGuard 0.8.2)

- Added `SetCVar("graphicsBloomUserMult", "0")` to the startup console settings, after `volumeFog 0`. `volumeFog 0` was already applied at startup and is unchanged.
- The client stores this setting (`Config.wtf` had `graphicsBloomUserMult "1"`), and no installed addon writes it, so no overlap rule is added. `raidGraphicsBloomUserMult`, used by the raid graphics preset, is left unchanged.
- Verification: 47 tests pass, including the startup CVar order test, which now checks eleven values. The visible effect is unverified in-game. The value is the same at 1080p, 1440p and 4K.

## 2026-11-04 - Set the baseline chat font to 12

- Problem: chat font size 12 returned to 18 at each login. YUI has no separate message size and uses Blizzard's chat setting. CharacterUIBaseline reapplies the source character's font to every target character at every login, and the source's value was 18.
- Set 12 in all three places it is stored: the source character's `chat-cache.txt` (all ten windows), the source publication in `CharacterUIBaseline.lua` saved variables, and generated `Baseline.lua`, rebuilt with `tools/character_ui_baseline.py`. Only the font value changed in `Baseline.lua`. `addon-backups/chat-font-20261104` holds the previous files.
- Caveats: logging in on the source character can restore the server's copy of its chat settings and publish 18 again at logout; set 12 on that character if that happens. Chat windows on target characters still follow the baseline at every login, so a different size set on one target will not last.
- Verification: 7 baseline helper tests and the runtime baseline checks pass. The size after login is unverified in-game.

## 2026-11-04 - Correction: save the right-bar minimap flag in-game

- The offline edit in the entry below was replaced by the server's copy at the 17:40 login, and the `MultiBarRight:SetScale` warning continued. YUI's Edit Mode claims keep the Minimap and action bars from being selected there, so the flag had to be saved in-game.
- A first `C_EditMode.SaveLayouts` command passed only `GetLayouts()` output and had no effect, because `SaveLayouts` expects the presets first. Saving through `EllesmereUI.EditModeLayoutsForSave()`, which adds them, marked the Minimap non-default in `rex`.
- Verification: `MinimapCluster:IsInDefaultPosition()` stayed `false` after `/reload` and after a full logout and login. The layout file on disk has the new flag. The warning stayed at 945 from the reload through the player's fights and logout. Addon code still must not write Edit Mode layouts at login: this was a one-time manual command. On a new account or a reset layout, the warning can return until the flag is saved again.

## 2026-11-04 - Stop Blizzard's bag window opening beside Bagnon

- Problem: bag buttons opened Bagnon and a Blizzard bag window together. Bagnon hides only `ContainerFrame1..N` and relies on `combinedBags` being off, or `ContainerFrameCombinedBags` opens too. Its `C_CVar.SetCVar('combinedBags', nil)` left no saved value in any WTF config, so the likely cause is that the nil write does nothing on this client.
- Local patches to `BagBrother/core/features/uiOverrides.lua` write an explicit `0` at load and whenever the CVar changes while Bagnon's inventory is enabled, including outside the tutorial-constant guard that upstream's write sits behind. `tools/apply_addon_patches.py` now also matches multi-line text in CRLF files and holds 19 patches.
- Caveats: the value is saved, so if Bagnon's inventory is later disabled, Blizzard uses separate bags until `combinedBags` is set back to 1. Blizzard still uses its combined window in gamepad mode, which this does not change. The CVar's live value before the fix was not read in-game.
- Overlap review: no new guard rule. YUI reads the combined window but never writes this CVar. Its combined-bag position, `fixBagSortButton` and Profession Assistant backpack entry stay inactive as already documented.
- Verification: patch-tool and guard tests pass, and the patched file compiles under Lua 5.1. In-game, the bag button now opens only Bagnon.

## 2026-11-04 - Fix Skinner startup, Details secret icons and right-bar scale warnings

- Skinner: beta12.70688.1 removed `Forever\_Support.xml` from its TOC and relies on `[Family]`, which is `Mainline` on this client (Blizzard's own Edit Mode TOC only resolves that way). `SetupForever_*` stayed nil, `OnInitialize` aborted at `Skinner.lua:51`, and `prdb`, `Backdrop` and `lmAddons` were never set, so Skinner was non-functional. A local patch restores the line. Upstream's latest code still lacks it.
- Details: `specIconID` can be secret, and using it as a table key threw `fw.lua:6016` on window refreshes. Local patches apply upstream commit `803d6220` (not yet released) and guard three more lookups of the same kind that it leaves open: `util.lua` death logs, the Midnight breakdown data provider and `bParser.GetSerial`.
- Right action bars: YUI places the minimap at the bottom of the screen while the `rex` Edit Mode layout still marked it default, so Blizzard computed the bars' space from its bottom edge: (2 - 10) - (86 + 24) = -118, and -118 / 562 = the logged scale of -0.209964. The cached layout now marks the Minimap non-default with the same anchor, so the limit becomes the top of the screen. This changes a flag rather than a position, so it does not vary by resolution, and YUI still places the minimap. It was edited offline because addon Edit Mode writes taint Blizzard's handler (see 2026-10-17). `addon-backups/error-fixes-20261104` holds the previous `edit-mode-cache-account.txt` and `cache.md5`.
- `tools/apply_addon_patches.py` now supports additive patches and keeps each file's line endings; it holds 16 patches.
- Overlap review: no new guard rule. These fixes change no overlapping setting, and the guard's Skinner policies apply again now that Skinner starts.
- Verification: patch-tool tests and guard tests pass, and the patched Lua files compile under Lua 5.1. In-game loading is unverified. If the server copy replaces the layout edit at login, the scale warning returns.

## 2026-11-04 - Update six addon packages and adapt the guard

- Update YUI v341 to v351, GearInsight Forever 0.4.31 to 0.5.9, EllesmereUI suite 9.5.5 to 9.7.3, Skinner beta12.70425.2 to beta12.70688.1, Details 15330.172 to 15339.172 and Waypoint UI 1.7.3 to 1.7.4. Auctionator 341 and Bagnon 12.1.7 were already current. !BugGrabber stays at v12.1.0 by choice; v12.1.1 only bumps its TOC.
- Add `GearInsight_Forever_Group` and `GearInsight_Forever_Guild`, which 0.5.9 requires for those tabs, and enable them in existing character addon lists. Keep unused EUI modules, `Details_Streamer` and `Details_Vanguard` out.
- OverlapSettingsGuard 0.8.1: GearInsight removed `Keys.ApplyAll` and added five editing methods, which would have blocked the entire action-bar lock; the lock now covers ten methods and survives a missing one. Friendly-nameplate enforcement handles `QM` moving to a load-on-demand module and sets `platesV3` so upstream's one-time migration cannot re-enable `autoPlates`. YUI rules now cover the resource manager's `itemsByContext`, which edited contexts read instead of `bySpec`.
- Exclude Skinner's new EllesmereUI skin with a local patch. Upstream, it moves Skinner to a new profile with all Blizzard skins disabled and depends on callbacks from the absent EllesmereUIBlizzardSkin; Skinner has no setting to skip it. No Skinner "EllesmereUI" profile was created because the skin never ran.
- Add `tools/apply_addon_patches.py` to reapply this patch and YUI's eight portable-font references after updates; it fails without writing if upstream text changed. YUI's seven bundled fonts are byte-identical to v341, so game-root copies are unchanged.
- Overlap review: no new guard rule. YUI's `EllesmereUIEnhancement` window styling needs the absent EllesmereUIBlizzardSkin. Its damage-meter reset prompt is opt-in and supplements Details. GearInsight now hides other players' level-up announcements by default and announces your own at every tenth level; no installed addon overlaps this.
- Backup: `addon-backups/addon-upgrade-20261104` holds the replaced folders and live WTF. Verification: every installed file matches its release archive except the two YUI files and one Skinner file patched above; 2,130 Lua files compile under Lua 5.1; 47 guard tests, 5 patch tests, 51 settings/baseline tests, font, fresh-profile, baseline runtime and adoption checks pass. Nothing was run in game: settings migrations, `/osg`, the Group tab, `AsyncFile.log` and appearance at 1080p/1440p/4K still require in-game checks.
- Editing methods are locked one by one, and a test fails on unclassified methods, so new ones are reviewed at update time. GearInsight and YUI both ship several releases per week.
- YUI's portable-font paths are kept to preserve current behaviour. Whether upstream's bundled paths now load cleanly is untested.
- Saved settings migrate on first login.

## 2026-10-23 - Inspect release client language resources

- Verify release `wowf` installed-language tags include enUS and zhTW only, with no zhCN; live WTF selects zhTW text and enUS audio. No separate zhCN client pack is registered for release, so no client-resource deletion is needed.
- Keep all custom fonts (including zhCN-named overrides), addon translations and zhTW resources. The three temporarily removed font overrides were restored byte-for-byte from beta.
- Beta's separate installed-language record still lists zhCN. Shared game archives, beta installation and migration backups are unchanged.

## 2026-10-23 - Migrate beta project to release

- Migrate the working repository, complete Interface, live WTF and Fonts to `_forever_`, the installed `wowf` 1.60.1.70532 release. Retain Git history, branches, index and the four existing uncommitted files. No addon is installed, updated or removed; feature ownership and overlap policies are unchanged.
- Preserve existing addon backups, font backup, diagnostics, utility files and private watcher state under `addon-backups/beta-migration-20261023-141603`. Keep beta files intact until uninstall.
- Update the current inventory and adoption examples for release; replace the beta scheduled settings watcher with the release watcher. Private source-character identities are retained rather than guessed for new release realms.
- Verify copied files with SHA256 and run existing adoption, overlap guard and settings checks from release. First release login, profile/realm mapping and visuals at 1080p/1440p/4K require in-game verification.
- The existing adoption utility was used to preserve UI configuration and rollback behaviour. Addon versions and overlap ownership stay unchanged because the beta and release clients share the same build and Interface 16001.
- New release identities may require selecting shared profiles and updating the private UI source configuration.

## 2026-10-17 - Stop CharacterUIBaseline Edit Mode writes

- Problem: on a target character, 0.2.0 called `C_EditMode.SetActiveLayout` from addon code. BugGrabber recorded `EditMode: Error updating layout info in EDIT_MODE_LAYOUTS_UPDATED handler` with that call on the stack, and the character could not log out. It also switched the character to Blizzard's `現代模式` (Modern) preset, because the source's latest logout publication (09:39) recorded that preset rather than `YUI v3`.
- CharacterUIBaseline 0.3.0 never selects or imports Edit Mode layouts. It compares the active layout name read-only and prints both names when they differ; the player selects the layout once in Edit Mode. CVars are written only when they differ from the source value. Chat font/geometry and EUI party/raid positions still sync each login. The source still publishes its layout name (no native layout export).
- Follow-up: the source's saved Edit Mode selection is layout `11` (first spec) and `YUI v3` (other specs); neither is Modern, so the logout-time API value was wrong. The source now remembers its layout on world entry and `EDIT_MODE_LAYOUTS_UPDATED` and publishes that at logout. Lu Jessica's per-spec selection (`edit-mode-cache-character.txt`) was restored offline to match the source; the previous file is in the backup under `WTF-Lu-Jessica`. The stale published layout name refreshes on the source's next login/logout.
- The 10:44 logout "crash" was a Windows-reported hang (AppHangB1) while the client rewrote large `.slug`/`.slugo` font caches (latest written 11 seconds before the hang ended), the first rebuild after the Rurutia font replacement. No add-on error was saved; saved variables from that session were not written.
- Backup: `addon-backups/uib-no-editmode-20261017-104044`. Verification: 12 runtime checks (including no Edit Mode writes, mismatch reporting and three resolutions), helper unit tests and 39 guard tests pass; all addon Lua compiles under Lua 5.1. Logout and layout selection still require an in-game check after `/reload`.

## 2026-10-17 - Install Bagnon 12.1.7

- Install upstream Bagnon 12.1.7 (CurseForge file 9193505, 2026-10-15) unchanged: `Bagnon`, required `BagBrother` and load-on-demand `Bagnon_Bank`, `Bagnon_GuildBank`, `Bagnon_Config`. Every TOC lists Interface 16001. All 188 files are byte-identical to the release archive.
- Overlap review: Bagnon replaces Blizzard bag/bank windows, so YUI's combined-bag position, bag-sort fix and Profession Assistant backpack entry go inactive, and YUI's `auto` bag-bar visibility keeps the Blizzard bag bar hidden. EUI's competing EllesmereUIBags is absent; no installed addon adds tooltip item counts; Skinner's Bagnon skin is complementary. No guard policy added; the guard readme records the review.
- `BrotherBags` stores per-character inventory caches; it is outside the anonymous settings allowlist and travels only with live WTF through adoption. No saved settings were changed. Window placement at 1080p/1440p/4K, bank/guild-bank loading and the Profession Assistant entry still require in-game checks.

## 2026-10-17 - Install Waypoint UI 1.7.3

- Install upstream Waypoint UI 1.7.3 (CurseForge file 8961715, 2026-09-24) unchanged; its `WaypointUI_Camelot.toc` declares Interface 16001. 240 files are byte-identical to the release archive.
- Overlap review: it hides Blizzard's in-world super-tracking frame, forces `showInGameNavigation` on until logout and registers `/way`, `/waypoint`, `/wp`. YUI map markers/event navigation and GearInsight map destinations set the target it displays; no installed addon owns these slash commands (EUI's optional `/way` lives in the absent EllesmereUIQoL), and Skinner has no competing skin. No guard policy was added; the guard readme records the review.
- Its default font is the client game font, so it follows Rurutia. No saved settings or adoption changes; first-load settings come from upstream defaults. Settings persistence across `/reload` and a full restart still requires an in-game check.

## 2026-10-17 - Use Rurutia as the default game font

- Replace eleven non-damage client font files in game-root Fonts (Latin/Cyrillic standard, header and narrow; zhCN and zhTW standard, unit-name and chat) with Rurutia v2.2.9, superseding the previous Maple Mono NF CN copies. Keep the four damage-text files (`skurri.ttf`, `SKURRI_CYR.TTF`, `ARKai_C.ttf`, `bKAI00M.ttf`) and YUI's bundled fonts unchanged.
- Coverage check: Big5 13,741/13,742 (missing only U+02CD) and GBK 21,791/21,791. No add-on code or saved setting changed; EUI's zhTW system font resolves to `bLEI00D.ttf`.
- Backup of the eleven replaced files: `addon-backups/default-font-rurutia-20261017-081346/Fonts`. All replacements are byte-identical to the source file. In-game rendering needs a full client restart and visual check.

## 2026-10-17 - Revert YUI buff placement overrides

- Restore the original relative anchors for official buff icons and tracked buff bars in all six active/saved placement tables from the pre-change backup. Preserve buff visibility, tracked content and specialization settings.
- Keep the combined bag position, configurable source character and login synchronization unchanged. Refresh the anonymous YUI snapshot so adoption retains the reverted anchors.
- Recovery backup: `addon-backups/revert-yui-buffs-20261017-075222` outside Interface. Parsed-data comparison confirms only the six placement tables changed; all 153 other WTF files are byte-identical to that backup. Visual placement still requires an in-game check.

## 2026-10-17 - Synchronize the configurable source UI on every login

- Upgrade local CharacterUIBaseline to 0.2.0. Replace the persisted revision skip with a session gate: target characters sync on every login/UI reload; zone changes do not repeat it. The configured source is excluded from application and publishes its current UI at logout or `/uib capture`.
- Add private `Settings/character-ui-source.local.json` for source account, realm folder, character folder, in-game realm and fallback layout name, plus an anonymous example. Generate private `Source.local.lua` with a source identity key; changing sources ignores stale publications. Configure the previously selected reference as the initial source.
- Refresh the generated baseline from source WTF during the existing post-exit settings export, without writing live WTF. Same-account character switches use the latest account publication; cross-account distribution uses the generated fallback on the next client start. The offline helper validates paths and source data, supports dry runs/disabling, backs up changed generated files and rolls both files back on write failure.
- Sync the existing UI-only CVar allowlist, native chat font/primary geometry and EUI party/raid positions. Capture/export the source native layout and use EUI's existing import API when a target's named layout is absent or different. Defer combat/Edit Mode editing and bound readiness retries. OSG startup preferences still run normally and can supersede conflicting captured CVars; no continuous competing display toggle is introduced, so its 23 rules remain unchanged.
- Preserve specialization/talent choices, spec-to-profile assignments, per-spec content/documents, action contents, macros, bindings, subscriptions, tracking and combat history. Source and generated private configuration are ignored by Git and carried by adoption. A transferred installation may require changing the configured source folder identifiers.
- Recovery copies of the previous initializer, live WTF, helper/tests and documentation are outside Interface under `addon-backups/login-ui-sync-20261017-072226`. In-game identity matching, source publication and final visuals still require a fresh source/target login cycle.
- Verification: 51 Python tests (44 settings plus seven source-refresh cases), eleven runtime checks including source publication, native custom/preset layouts, per-login application, spec/talent exclusions and three-resolution geometry; 39 guard tests and 18 fresh-character profiles pass. Three-resolution adoption carries both private configuration files intact and preserves rollback behavior. All 151 live WTF files are byte-identical to the pre-change backup. Generated output is stable, all initializer Lua files compile under Lua 5.1 and TOC references resolve. The existing watcher task is running and uses the updated exporter without reinstalling it.
- Game addons cannot read another character's or account's WTF directly, so account SavedVariables carry source-to-target character switches and an offline bridge carries persisted and cross-account updates.
- Another running client's unsaved settings are unavailable. Other addon appearance stays managed by the existing shared profiles.

## 2026-10-17 - Share the reference UI across characters

- Synchronize the other three existing characters with the reference character's native Edit Mode selection, saved UI-window positions, chat presentation and fifteen display-only character CVars. Enable the local initializer on all four. Preserve character macros/bindings, chat subscriptions, quest/currency/profession tracking, role selections, community IDs and mixed addon gameplay databases.
- EUI and YUI already use shared account profiles. Retain EUI's `Default` party position, x=-446.4761980796349 and y=20.57142892175792 relative to screen center; no per-character EUI database exists to clone. Correct the differing native Edit Mode selection and refresh the shared EUI frames during initialization. Native layout differences are observed; the original visual symptom still needs in-game confirmation.
- Configure Details to always use the reference character's existing shared profile and align existing character profile pointers. Preserve the other stored profiles and all combat histories. Keep future per-character initialization markers outside anonymous settings capture.
- Install local CharacterUIBaseline 0.1.0 for Interface 16001. Capture native layout name `YUI v3`, display CVars, chat font 18 and normalized primary chat geometry. Apply once during first login, defer combat/Edit Mode editing, bound readiness retries and expose `/uib apply`. Use the existing named layout instead of importing upstream defaults. No upstream addon is patched. This is a captured template, not automatic mirroring of later source-character edits.
- Review initialization overlaps in the guard readme; no continuously competing setting toggle is introduced, so its 23 enforcement policies remain unchanged. Adoption already copies the initializer and live revision markers with all Interface/WTF files.
- Back up live WTF, anonymous snapshots and current pack documentation outside Interface under `addon-backups/character-ui-20261017-071132`. The manifest lists twenty changed/created WTF files. First-login behavior and visual consistency at 1080p/1440p/4K require in-game verification.
- Verification: five initializer checks, including the three target resolutions; all 39 overlap-guard tests; 18 fresh character profiles. Generated baseline and initializer compile under Lua 5.1, all TOC references exist, and exact-file/semantic checks confirm the twenty WTF changes while preserving macros, bindings, subscriptions, tracking and combat history. Anonymous snapshots are refreshed; the existing adoption script needs no modification.
- Successful initialization is marked per character so later deliberate customization survives subsequent logins.

## 2026-10-17 - Save independent buff anchors and bag clearance

- Change only YUI saved configuration: anchor the official buff icon group directly to UIParent center and its tracked-bar group to center minus 64 UI units. Update both YHUD placement storage and suite layout storage, plus the corresponding anchors in the existing saved HUD configuration set, so selecting that set does not restore the old dependent anchors.
- Save the combined bag window center at normalized screen coordinates x=0.88, y=0.30 using YUI's existing permanent window-position support. Retain automatic bag-bar visibility, existing window scale, individual-bag layout and all other window positions. This is a fixed saved position with generous clearance, not a dynamic 12-unit collision rule; varying bag dimensions still need an in-game check at 1080p/1440p/4K.
- Preserve all per-specialization buff assignments, serialized content documents, native buff import, action bars, resource ownership rules and UI scale. The saved Mage configurations contain no tracked buffs, and neither the prior saved-variable backup nor saved HUD preset contains missing Mage selections to restore. No spell assignments are invented. An empty tracked group still needs its buffs selected in-game; these saved-position changes do not repair the previously recorded native CooldownViewer taint errors.
- Back up all live WTF and the prior anonymous snapshots outside Interface under `addon-backups/yui-layout-20261017-070043`. Apply seven targeted table edits in live YUI.lua without rewriting unrelated file contents; refresh the anonymous settings snapshot. No addon source or adoption-script changes are needed.
- Verification: the updated saved variables load under Lua 5.1, a semantic allowlist confirms only the intended placement fields changed, and only live YUI.lua and anonymous YUI.json differ from their backups. Normalized bag coordinates are valid at all three target resolutions. Actual buff rendering and bag dimensions still need an in-game check.

## 2026-10-17 - Install Skinner with guarded ownership

- Install the author's packaged [Skinner beta12.70425.2 prerelease](https://github.com/jncl/Skinner/releases/tag/beta12.70425.2), published 2026-10-16 and latest checked 2026-10-17. It declares Interface 16001 and dedicated Forever/Camelot support for the installed 1.60.1.70450 client. All 377 package files are unchanged. Archive SHA256: `46087dd15c0f20cdbc8eddb5b71c16fdd59b57a9dea99a2d2c8f91e9a412b87c`.
- Upgrade OverlapSettingsGuard to 0.8.0 with twelve Skinner policies, for 23 total rules. Each overlapping setting is listed in Policy.lua and the policy table: individual/party/compact frames, castbars and nameplates stay with EUI; action/status bars, maps/minimap, chat and tooltips stay with YUI. Disable Skinner's Details and DetailsFramework library skins to retain Details appearance. Blizzard-window and Auctionator skins remain available.
- Enforce Skinner's active and stored profiles, cached skin profile and UnitFrames namespace with inherited defaults. Check before PLAYER_LOGIN and again at login to precede Skinner's module enable and delayed skin passes; retain combat deferral and normal profile-change/periodic checks. Request a manual reload when a changed skin has already been applied. No upstream source patch, layout, viewport, map-size or UI-scale change.
- Enable Skinner in four existing character addon lists. All 137 other live WTF files are byte-identical to the backup; existing anonymous settings snapshot edits are preserved. Skinner settings remain outside anonymous capture, while adoption copies future live SkinnerDB settings with all other WTF data. The existing adoption script copies Skinner and the updated guard without a code change.
- Recovery copies of WTF, the previous guard, current documentation, adoption script and release ZIP are outside Interface in `addon-backups/skinner-20261017-063922`.
- Verification: 39 Lua 5.1 guard tests, including actual Skinner AceDB/default/UnitFrames source, first-login timing and real profile resets; 365 package TOC/XML references resolve and 349 Skinner/guard Lua files compile. Adoption checks pass at 1080p/1440p/4K, including scale preservation and failure rollback. In-game loading, beta API behavior and appearance at these resolutions still require a fresh client session.

## 2026-10-15 - Keep settings monitoring invisible

- Launch the sign-in watcher through Windows Script Host with a hidden PowerShell child, avoiding a console at startup. Start uv interpreter discovery and Python exports with console creation disabled and captured output; retain manual command output and failure handling. Background export status goes to the existing private watcher log.
- Add helper checks for no console window, quoted paths and nonzero exits with large output on both streams. Addons, overlap policies and adoption behavior are unchanged.

## 2026-10-15 - Restrict tracked snapshots to reusable configuration

- Filter account-level addon settings before anonymization; exclude character files/scopes, profile-to-character mappings, gold, XP, session statistics, known flights, social/history records and runtime caches. Retain shared UI profiles, layouts, fonts, feature preferences and migration markers. GearInsight preferences use an explicit allowlist.
- Restore shared configuration while preserving current excluded data, including nested caches and records absent from the selected bundle. Ignore excluded data in older snapshots and skip legacy character-file snapshots. Regenerate the current settings bundle without modifying live WTF.
- Keep private adoption as a full live-WTF transfer. Filtering applies to version-controlled snapshots, not the private game installation or adoption backups. Existing Git history and private aliases are retained.
- Verification: 44 settings tests and 19 watcher/restore lifecycle checks pass, including gameplay-only export stability, shared-preference retention, old-snapshot protection and missing-file restore. Seven real settings targets validate in restore dry run; all 106 live WTF files remain byte-identical after export, and a repeated export produces identical snapshots.
- Anonymization alone does not make gameplay records useful configuration. Migration markers are kept so migrations do not rerun against restored layouts.
- Addon schema updates require a filter review.

## 2026-10-15 - Install Details combat analysis

- Install unchanged Details.20261014.15330.172 from [CurseForge file 9177176](https://www.curseforge.com/wow/addons/details/files/9177176), the latest release checked 2026-10-15. The release supports Forever 1.60.1; all six selected modules have Interface 16001 Camelot TOCs. Archive SHA256: `67c4fe6c81e7bc331098e67bce00ee049735d278a7c9d04c9d749930233e5086`.
- Install Details, Details_DataStorage, Details_Compare2, Details_EncounterDetails, Details_RaidCheck and Details_TinyThreat; enable them in existing character addon lists. Omit optional Details_Streamer and Details_Vanguard to avoid duplicate cast/action overlays and tank health/debuff frames.
- Confirm YUI's Forever loader excludes YDamageMeter and EUI Damage Meters is absent. Details is the sole combat meter; YUI icon synchronization and EUI threat indicators remain complementary. No new overlapping setting remains in the selected modules, so the guard's existing eleven rules stay unchanged. Document the overlap review in its readme.
- Preserve all existing saved addon settings, UI scale, fonts and layouts. First-run Details window setup is upstream. Private recovery copies of WTF, current documentation and the release ZIP live outside Interface under `_classic_beta_/addon-backups/details-20261015-111109`. The adoption script already copies the new folders and future live saved variables at all three target resolutions.
- Verification: all 636 installed files match the official archive; six Camelot TOCs and 311 reachable load files/dependencies resolve; all 33 guard tests and three-resolution adoption/rollback checks pass. Four character lists enable the modules; all other live WTF files are byte-identical to the recovery copy. In-game loading, combat data, Chinese UI text and meter placement at 1080p/1440p/4K still need a fresh client session.
- Details combat databases are not added to anonymous snapshots.

## 2026-10-15 - Inspect the first post-migration session

- Checked the 10:38-10:53 session: no new BugGrabber errors; all four older reports and counters were unchanged. GearInsight persisted the disabled overlapping HUD, floating leveling panel and automatic friendly-nameplate settings.
- AsyncFile.log recorded one YUIInterBlack.ttf manifest-load failure and two failures for texture ID 137237. The font exists on disk; the texture's caller is not identified. These asset issues remain unresolved. Old FrameXML/taint logs do not describe this session.
- No new crash artifacts were found. Voice disconnection coincided with shutdown; startup CVar validation messages remain a lower-priority beta-client finding. No runtime settings were changed during inspection.

## 2026-10-15 - Replace the planning addons with GearInsight Forever

- Install unchanged GearInsight Forever 0.4.31 from the official Forever ZIP, latest published release checked 2026-10-15. TOC includes Interface 16001. Archive SHA256: `84edba6d538689323a0775fe10f212bae1d19dde01cdde73780917f31030ce46`.
- Remove DungeonsForever 1.8.6, TalentsForeverBook 0.38.2 and RestedXP 4.11.23 from active AddOns, along with eight account/character `.lua`/`.lua.bak` saved files. Clean their entries from four character AddOns.txt files and enable GearInsight there. No guide, talent-plan or wishlist migration into GearInsight is attempted.
- Upgrade OverlapSettingsGuard to 0.7.0: retain the six YUI/EUI ownership rules and replace six obsolete RestedXP rules with five GearInsight rules. Disable its automatic friendly-nameplate toggling, combined resource/cooldown/DoT/proc HUD and floating leveling panel. Keep its key/bar editing actions read-only under YUI without modifying upstream source. Preserve talents, loot, planning, macros and the distinct rotation board.
- Seed account GearInsight overlap defaults off, preserve YUI/EUI settings and other WTF bytes, and switch anonymous settings capture to EUI/YUI/GearInsight. Remove obsolete RestedXP adapter, dependencies, fixtures, tests and current documentation. Update fresh-profile checks to use YUI's installed AceDB libraries. Preserve historical changelogs and private aliases.
- Keep private recovery copies outside Interface under `_classic_beta_/addon-backups/gearinsight-20261015-102755`; retired active files were moved there. Existing unrelated working changes remain. The settings watcher was paused for migration and resumed afterward.
- Verification: 33 Lua 5.1 guard tests, including actual GearInsight bar-editor code; 36 settings tests; 18 fresh class/faction profiles; seven font assets and EUI damage-font application; adoption at 1080p/1440p/4K with rollback; 19 watcher/restore checks. Official archive integrity, removed files and preservation of unrelated active files are checked separately. The existing adoption script copies the new pack without code changes. In-game loading and rendering remain unverified.
- The local guard enforces the editing locks because upstream provides no setting to disable GearInsight's bar editor.

## 2026-10-14 - Upgrade Forever addons and retain EUI frame ownership

- Upgraded YUI v338 to v341, Auctionator 340 to 341, DungeonsForever 1.8.0 to 1.8.6, TalentsForeverBook 0.38.1 to 0.38.2 beta and all six installed EllesmereUI folders from 9.4 to 9.5.5. Official release links are in the inventory; all declare Interface 16001 for the installed 1.60.1.70374 client. RestedXP v4.11.23 and BugGrabber v12.1.0 remain current. YUI's listing dates v341 October 15; the Forever download was already available on October 14 local time.
- Kept EUI Unit Frames, Raid Frames, Nameplates, Options, Locales and shared core; installed no other suite modules. Inspection of YUI v341 confirms no party/raid replacement, an unloaded YUnitFrames product and player-only health/cast HUD resources.
- Updated OverlapSettingsGuard to 0.6.0 with separate player-health and player-cast policies. Cover resource selections, all 27 Forever specialization IDs, druid forms, stored profiles/HUD sets, dedicated cast-only groups and native castbar suppression. Retain swing timers and other HUD content; defer changes in combat and retry failed refreshes independently per rule.
- Reapplied YUI's portable SharedMedia font references and talent-rank Inter Black path. All seven game-root font copies match the new upstream font bytes. TalentsForeverBook 0.38.2 already selects regular Cinzel upstream, removing the need for its previous local patch. EUI damage-font settings and all live WTF files are preserved byte-for-byte.
- Upstream changes include YUI player bars and interface fixes; EUI frame/aura customization and CPU improvements; DungeonsForever gear/reputation pages and expanded datasets; Talents Forever gamepad, trainer, keybinding and leveling-order fixes; Auctionator Retail compatibility metadata. DungeonsForever publishes no changelog; its changes were identified by archive comparison. New EUI suite features outside the six retained modules are not installed. Existing optional map/navigation, quest-item and statistics overlaps remain user choices.
- Backed up AddOns, WTF, tools, the root changelog and adoption script under `_classic_beta_/addon-backups/upgrade-20261014-155318`; retained moved original package folders there as well. The archive hash manifest is stored with the backup. No settings were reset.
- Verification: 32 Lua 5.1 guard tests, including installed YUI catalog normalization; seven font assets and EUI damage-font application; 18 fresh class/faction profiles; adoption at 1080p/1440p/4K plus backup/rollback; 35 settings tests and 19 watcher/restore checks. Package integrity and exact file sets are checked against the release archives except the two documented YUI font-reference files. `adopt_addons.ps1` already copies the updated pack and guard, so its code is unchanged. Live loading, errors and rendering at all three resolutions still need an in-game session.

## 2026-10-13 - Add explicit settings restore and private .env aliases

- Added `watch_wtf_settings.ps1 -Mode Restore`, with DryRun validation, strict alias/path checks, complete restoration of represented addon saved files, selective Config.wtf merging, private backups and rollback.
- Pause/resume the scheduled watcher around restoration without overwriting the selected source bundle at startup. Foreground watchers must be stopped first; a previously stopped task remains stopped.
- Migrated private mappings to ignored Interface/.env and added .env.example. Existing aliases and anonymous snapshots are preserved. Logs/locks/backups stay outside the repository, with an optional state-directory override. Addon code and overlap policies are unchanged.
- The selected bundle is the recovery source and Git is not changed. The full reversible map is kept as flat `.env` variables, and bulk aliases are read directly instead of enlarging the Windows process environment. Lua is parsed and serialized as data.
- Files absent from the bundle and unrepresented Config.wtf fields remain intact. Account and character folders must already exist. The former `map.json` remains only as a private backup.
- Verification: validated in fixtures and with DryRun against the installed bundle. A live restore was not run.

## 2026-10-13 - Add anonymous settings capture after game exit

- Added `Interface/watch_wtf_settings.ps1`, a restricted data parser/exporter and local settings-review documentation. Optional current-user sign-in installation monitors this game installation and exports after all its WoW processes exit and WTF writes settle.
- Snapshots in `Interface/Settings/WTF` alias every text and numeric value using a private map outside the repository. Live WTF, addon behavior, resolution values, existing overlap policies and adoption's private-copy behavior are unchanged.
- No automatic staging, commits or pushes. Fixture checks cover privacy, stable aliases, failure preservation, parser safety, concurrent exports, readable review and the Git index; watcher checks cover lifecycle, retries and settling.
- Manual export and review commands are included. Snapshots are published as a unit with locking and rollback, and diffs are decoded only for local review.
- Coverage is restricted to eight approved addon saved-file names and an explicit CVar allowlist.
- Real game shutdown timing remains a live check.

## 2026-10-13 - Match screenshot display settings at startup

- Updated OverlapSettingsGuard to 0.5.2. Append separate SetCVar calls for Contrast 85, Brightness 55 and Gamma 1.5 after the existing seven startup commands, matching the screenshot's 85%, 55% and 1.5 values.
- Retained once-per-login/reload timing and documented EllesmereUI's contrast Optimize/Restore overlap. Later option changes can overwrite these startup values; continuous policies and resolution-specific layouts are unchanged. Adoption already copies the updated files.
- Verification: all 26 Lua 5.1 tests pass, including the ten calls in order with exact values and reload/zone-transition behavior. Live client rendering remains unverified.
- The values are the same at 1080p, 1440p and 4K.

## 2026-10-13 - Add six startup console settings

- Updated OverlapSettingsGuard to 0.5.1. After the existing loot-effect command, make separate SetCVar calls in order: cameraDistanceMaxZoomFactor 4, nameplateMaxDistance 41, targetNearestDistanceRadius 50, ffxGlow 0, volumeFog 0 and ResampleAlwaysSharpen 1.
- Retained the two-second world-entry delay and once-per-login/reload behavior. Documented existing camera, nameplate-distance and sharpening writers; later addon option/profile changes can overwrite these startup preferences. Continuous overlap rules remain unchanged.
- Verification: 26 Lua 5.1 tests cover individual calls, exact order/values, startup timing, zone transitions and reloads. Live client acceptance/effects still need in-game verification. Values are shared across 1080p, 1440p and 4K; adoption already copies the changed files.

## 2026-10-12 - Complete 1080p UNC adoption after a transient move failure

- A non-mutating DELETE-access scan found no denied handles in 5,015 destination Interface entries. A scratch directory move and the exact original Interface move succeeded; the original was restored immediately after the probe. The earlier sharing error did not establish that any user application was open, and its precise trigger remains unknown.
- Retried full adoption successfully. Destination Interface, WTF and Fonts were installed, with window resolution 1920x1080 and EUI panel scale 0.90. Original folders and copy logs are retained in destination `addon-backups/20261012-173033-8c0fb3a3e40843d28cd0763971b018e4`.
- Verified destination resolution, EUI scale and LongZhu selection, all seven custom font hashes, YUI font-path Lua/script hashes and presence of each original-folder backup. No remote processes were stopped or remote-management configuration changed.

## 2026-10-12 - Diagnose a locked destination during UNC adoption

- Exercised adoption against a writable UNC destination at 1920x1080. Interface, WTF and Fonts staged successfully, and the staged EUI panel scale was fitted to 0.90. Windows then refused to back up the destination Interface directory because it was in use; no replacement completed. The staged files and copy logs remain in destination addon-backups.
- Adoption failures now identify the operation and destination path, including backup and install steps, before reporting preservation or rollback. Added a simulated locked-directory regression that checks the error identifies the affected operation and original folders remain intact.
- Windows PowerShell regression checks pass. The destination lock must be released before retrying; remote-client state cannot be verified through the available management connection. No remote processes were stopped.

## 2026-10-12 - Push addon adoption from the current game root

- Reversed adoption's direction: run `Interface/adopt_addons.ps1` from the local source game root, passing the destination root as its only positional argument. The named parameter is now `-Destination`; a writable UNC share is supported through filesystem/robocopy operations.
- Reject runs whose current directory is not the game root containing the invoked script. Validate source Interface/AddOns and WTF/Config.wtf, existing destination directory and non-overlapping roots before staging. Check WoW processes locally on the source; close the remote client separately.
- Kept destination backups/logs, exact Interface/WTF replacement, optional Fonts merging, rollback and resolution fitting. Source files remain unchanged. Corrected the existing invalid-EUI test fixture so its rejection case actually executes.
- Verification: Windows PowerShell 5.1 tests with real robocopy pass for both argument forms, repeated transfers, all three resolutions, full source preservation, wrong working directory, invalid/overlapping roots, empty destination, local-client refusal, fonts, copy failure and folder/font rollback. Actual UNC permissions and remote-client state remain untested. No addon ownership or overlap policy changed.

## 2026-10-12 - Correct custom fonts to the game-root Fonts directory

- Corrected all seven YUI custom-font registrations and talent rank text to `Fonts\YUI*.ttf`, using the game-root Fonts directory beside Interface. Updated EllesmereUI's LongZhu damage-font selection to `Fonts\YUILongZhu.ttf`. Copies match the original YUI files; existing game font overrides are unchanged.
- Git tracks these seven custom font copies so a checkout includes the assets their paths require. Other game-root font overrides and caches remain excluded.
- Retained the misplaced Interface font copies and pre-correction EllesmereUI settings under `_classic_beta_/addon-backups/font-root-correction-20261012-164919`. Interface no longer contains a Fonts directory.
- Restored the disabled border/arrow/sound registrations and commented background values removed during the font change. No texture or sound file bytes or active paths were changed; the YUI source diff now changes only font paths.
- Adoption now stages source Fonts over a copy of destination Fonts, preserving destination-only files and backing up the original directory. Fonts participates in rollback. Sources without Fonts keep the destination font directory unchanged.
- Local verification covers all seven font registrations, byte identity/numeric glyphs, EllesmereUI damage-font application, adoption merge/preservation and folder/font rollback. A full game restart and live font loading/appearance checks remain required.

## 2026-10-12 - Move all YUI font references to Interface fonts

- Copied the remaining Inter Bold, Text, HOOGE, Damage1 and Dark files into `Interface\Fonts` using names without spaces, alongside the existing Inter Black and LongZhu copies. All seven files remain byte-identical to the original YUI assets.
- Inspected YUI Lua, XML, TOC and configuration references. All seven SharedMedia font registrations now use `Interface\Fonts`; talent ranks already use that folder. SharedMedia selection names remain unchanged. Blizzard font references and YBar's legacy missing-bundle path check do not reference these copied assets and remain intact.
- The adoption script already copies the complete Interface directory, including every font copy. No new overlapping setting or owner was introduced; existing overlap policies remain applicable. LongZhu remains the selected damage font through EllesmereUI.
- Verification: expanded font checks pass for all seven registered faces, copied hashes and numeric glyphs, plus EllesmereUI's saved LongZhu application. Full game restart and in-game font loading/appearance checks remain required. Upstream YUI updates can overwrite the registration patch.

## 2026-10-12 - Restore custom range font and select LongZhu damage text

- Replaced the previous locale-font substitution with YUI's original Inter Black face for its existing SharedMedia selection and talent rank text. The saved target-distance selection remains valid.
- Copied `YUI Inter Black.ttf` and `YUI LongZhu.ttf` byte-for-byte to `Interface\Fonts\YUIInterBlack.ttf` and `Interface\Fonts\YUILongZhu.ttf`. YUI uses these short, fresh asset paths for those selections instead of default fonts. This is a path workaround for the prior manifest errors, pending confirmation by the game client.
- With WoW closed, selected the LongZhu copy through EllesmereUI's existing saved `fctFont` setting. Original settings are backed up at `_classic_beta_/addon-backups/font-restore-20261012-154126/EllesmereUI.lua`. EllesmereUI already owns damage-font application; no new competing writer or overlap policy was added.
- Clarified adoption-script documentation: Interface fonts and WTF settings are copied; game-root Fonts remain excluded. Added a font-copy regression check. No font-size, UI-scale or layout changes were made.
- Verification: custom font registrations, copied hashes/numeric glyphs and EllesmereUI's actual startup font application pass locally. All 26 overlap guard tests, 18 fresh-profile compatibility checks and adoption checks (including Interface fonts and all three resolutions) pass. A full game restart is required for new assets and cached damage fonts; in-game appearance and absence of manifest errors at 1080p, 1440p and 4K remain pending. Upstream YUI updates may overwrite the Lua patch. TalentsForeverBook's existing Cinzel workaround is unchanged.

## 2026-10-12 - Avoid recurring addon font loading failures

- Confirmed both font errors in the October 12 08:02-10:37 session: TalentsForeverBook Cinzel-Bold at 08:03:10 and YUI Inter Black at 08:05:25, each reporting `Can't find file in build manifest`.
- Changed both TalentsForeverBook title paths to the existing regular Cinzel font. Changed YUI talent rank text and its legacy Inter Black SharedMedia registration to the client locale font, retaining the saved selection key. Font weight/face changes; sizes and layout remain unchanged.
- No new overlap setting or ownership change; existing policies remain applicable. The adoption script already copies these Interface Lua files. No top-level font overrides or saved settings were changed. The game arrow texture failure remains separate.
- Verification: Lua 5.1 syntax and overlap guard suite checked locally. A subsequent game session must confirm font loading and appearance at 1080p, 1440p and 4K. Upstream addon updates may overwrite this local patch.

## 2026-10-11 - Apply loot-effect console setting at startup

- Updated OverlapSettingsGuard to 0.5.0. After initial world entry and a two-second initialization delay, apply `outlineModeShowLootEffectWhenDisabled = 1` using SetCVar, equivalent to `/console outlineModeShowLootEffectWhenDisabled 1`. Run after the initial guard checks on every login and UI reload, regardless of the selected addon profile.
- Startup now waits for PLAYER_ENTERING_WORLD rather than PLAYER_LOGIN and is queued only once per session. Zone transitions and periodic checks do not repeat the CVar write. Arbitrary later addon/profile changes can still overwrite it.
- No new overlap rule, profile-table mutation, layout or adoption-script change is required. Chat-only notifications remain unchanged.
- Verification: all 26 Lua 5.1 tests pass, including delayed startup, later world entries and reload reapplication. Live loot rendering remains pending.

## 2026-10-11 - Remove obsolete OverlapSettingsGuard integrations

- Updated the local guard to 0.4.3. Deleted 11 obsolete policies for removed addons and the Leatrix, Plater and Kallye adapters; removed their TOC dependencies and unused RestedXP nameplate-distance key. The pack now has ten rules for YUI, EllesmereUI, RestedXP and TalentsForeverBook.
- Removed obsolete adapter fixtures and tests, plus orphaned Kallye setup test scripts. Retained current-pack profile/template, hook, combat, timer, reload-message and refresh-retry coverage. Added installed-pack dependency and unused-adapter checks.
- Updated the policy table, inventory and AGENTS.md removal requirements. Existing overlap ownership and chat-only reporting remain intact. No new overlapping setting was introduced; no settings, layout or adoption-script changes are required.
- Verification: all 24 Lua 5.1 guard tests pass. Live in-game confirmation remains pending.
- Removed integrations must be implemented again if their addons return.

## 2026-10-11 - OverlapSettingsGuard messages moved to chat

- Updated local OverlapSettingsGuard to 0.4.2. Removed both notification popups; setting names, ownership reasons and affected profiles remain in chat. Changes requiring a reload print a `/reload` reminder instead of a dialog.
- Existing overlap policies and combat deferral remain unchanged. Chat output uses the existing game print API across 1080p, 1440p and 4K; no layout or adoption-script changes are needed.
- Verification: all 34 Lua 5.1 guard tests pass, including login, stored-profile changes, option hooks, timer enforcement and chat reload reminders. Live in-game confirmation remains pending.

## 2026-10-11 - Verify new characters and resolution-aware adoption

- User confirmed the repaired EUI frames and RestedXP arrow work in-game. Verified EUI/YUI shared Default profiles and RestedXP's separate character profiles. Saved the working RXP layout as its supported new-character default with complete upstream defaults and overlap options off; guide progress remains separate.
- Removed the three inactive EUI standalone folders from the installation to prevent default-enabled conflicts on fresh characters. The shared core and selected modules remain byte-identical to the upstream release.
- Added optional -Resolution to adopt_addons.ps1 for 1920x1080, 2560x1440 and 3840x2160. It changes only the staged gxWindowedResolution and EUI panelScale (0.90/1.00/1.50), preserving gameplay UI scale, positions, Unicode and source settings. Without this option copying is unchanged; existing backup/rollback behavior is retained.
- Verified 18 new class/faction profiles with the installed EUI/AceDB engines; 34 guard tests pass. Adoption tests pass for transfers/repeated runs, all three resolutions, source preservation, rejection paths and rollback. Resolution tests establish panel fit; live appearance on other displays remains unverified.
- Latest BugGrabber session records one blocked SubmitBug() call attributed to DungeonsForever through Blizzard PTR feedback. No EUI/RestedXP errors were captured; the separate feedback-report issue remains unresolved. WTF remains excluded from Git and is transferred by the adoption script.
- A frozen EUI options scale of 1.5 exceeds 1080p, so only that window is resized during staging and the gameplay layout is left intact.
## 2026-10-11 - Repair EUI startup and RestedXP arrow visibility

- Confirmed that EUI 9.4 standalone modules deliberately become inert when another standalone is enabled. Installed the unmodified shared EllesmereUI 9.4 core with UnitFrames, RaidFrames, Nameplates, Options and Locales from the official suite release; no other suite modules are installed. Disabled the three standalone addons for all four stored characters.
- Migrated the minimal player-castbar and eight raid-group preferences into EllesmereUIDB. Explicitly enabled EUI player/target frame sources. Upgraded OverlapSettingsGuard to 0.4.1, updated ownership dependencies/database and covered encoded spec overrides for nameplate class power.
- Stopped the lingering WoW process at the user's request before writing settings. Explicitly enabled RestedXP and its arrow, disabled raid hiding and reset the arrow to a top-center anchor with scale 1 and 32-unit size. Preserved current guide and progress. Saved settings/logs do not establish the exact runtime reason; arrow rendering still requires a valid active waypoint and player location/facing.
- Latest BugGrabber errors are empty; old FrameXML/taint reports are from previous configurations. Verified 704 installed upstream files against archive bytes, six Interface 16001 TOCs, four character addon lists and saved-variable settings. All 34 Lua 5.1 guard tests pass. Live rendering at 1080p/1440p/4K remains pending.
## 2026-10-11 - Restore OverlapSettingsGuard with YUI/EllesmereUI policies

- Restored the local guard from ClassUI and upgraded it to 0.4.0. Added YUI and EllesmereUI adapters and nine policies; retained twelve legacy policies, of which the RestedXP/TalentsForeverBook talent-guidance rule is active in this installation.
- Enforce YUI nameplate outline/friendly-nameplate synchronization off while EllesmereUI Nameplates loads; enforce YHUD mana/rage/energy/combo-point displays off while EllesmereUI Unit Frames loads. Cover active/stored profiles, stored HUD sets and druid forms; retain swing timers. Refresh live runtimes and retry failed refreshes.
- Keep EllesmereUI nameplate class-power displays off while its unit frames load, including saved profiles/spec presets. Assign quest/gossip/reward automation and junk selling to YUI, disabling competing RestedXP options. TalentsForeverBook owns talent guidance. Navigation and optional statistics remain user-adjustable.
- Enabled the guard for four stored characters. It checks after login, on supported hooks and every two seconds, defers during combat, reports blocked APIs, and exposes status/reasons via /osg. Addon enable lists and optional appearance settings are tracked separately; the guard does not turn disabled addons on.
- Verification: 33 Lua 5.1 tests pass, including missing APIs, refresh retries, profile resets, combat deferral and retained swing timers. Upstream YUI/EllesmereUI packages remain unmodified. Live rendering and three-resolution validation remain pending.
- Saved settings alone cannot preserve ownership after user changes or profile resets, so the combat-safe guard is reused with adapters for the current upstream APIs.

## 2026-10-11 - Install EllesmereUI standalone frames and nameplates

- Installed EUIStandaloneUnitFrames, EUIStandaloneRaidFrames and EUIStandaloneNameplates 9.4 from the official CurseForge files linked in the inventory. All declare Interface 16001 and Forever 1.60.1 support. Enabled all three for four stored characters.
- Assigned individual frames, party/raid frames and nameplates to EllesmereUI. Left YUI's unloaded YUnitFrames product unchanged. Enabled EllesmereUI's player castbar and visibility of all eight raid groups in saved settings.
- Disabled YUI's nameplate outline and friendly-nameplate synchronization. Disabled YHUD mana/rage/energy/combo-point resource displays across all nine Forever classes, druid form overrides and the saved HUD configuration set; retained swing timers and cooldown tracking. EllesmereUI nameplate class-power display is off by upstream default.
- No upstream Lua/XML was edited and OverlapSettingsGuard remains absent under the prior code restriction. Settings are not continuously enforced, and unrelated automation/talent/navigation overlaps remain configurable.
- Verified archive integrity and paths, all 1,598 installed files against archive bytes, saved-variable Lua syntax and intended resource settings. Live rendering, group combat and 1080p/1440p/4K layouts remain unverified.

## 2026-10-11 - Restore specialist addons and inspect YUI frames

- Installed latest published Forever-compatible Auctionator 340, DungeonsForever 1.8.0, TalentsForeverBook 0.38.1 (beta) and !BugGrabber v12.1.0. Sources are linked in the inventory; all declare Interface 16001.
- Checked archive integrity and paths; verified all 983 installed files against archive bytes with zero mismatches. No upstream addon code was locally edited. Live loading remains pending.
- Documented talent-guidance overlap with RXPGuides and optional DungeonsForever navigation overlap. No settings or overlap policy were changed, and OverlapSettingsGuard remains absent.
- Traced unavailable YUI individual frames to an unloaded YUnitFrames product; it does not provide group frames. Nameplate presets require external Platynator plus an existing YUI profile. Recorded recommendations without applying frame fixes.
- The specialist auction, dungeon, talent and Lua-error tools are kept while the upstream YUI interface is evaluated.

## 2026-10-11 - Clean YUI and RestedXP trial

- Switched to main and removed every previous addon folder, including OverlapSettingsGuard. Installed unmodified YUI v338 from the wclbox Forever download and RXPGuides v4.11.23 from the official GitHub release. Both declare Interface 16001 and camelot loading.
- Deleted the entire WTF folder at the user's request. No backup was created; the user already backed up. Kept the game's top-level Fonts directory and the adoption utility.
- Identified optional overlaps in quest/gossip automation, junk selling, quest-item displays, experience statistics and map navigation. No guard or custom settings are installed for this fresh-default trial.
- Verified download archive integrity, staged TOCs, final folder inventory, copied-file hashes and absence of WTF before launching. In-game behavior and all three target resolutions remain unverified.

## 2026-10-10 - Kallye group frames installed and obsolete UI integrations removed

- Installed Kallye Raid Frames release 12.1.003c ([CurseForge file 8975166](https://www.curseforge.com/wow/addons/kallye-raid-frames/files/8975166)); its TOC reports 12.1.003 and includes Interface 16001. Enabled it for all four stored characters. Backed up WTF before installation to `_classic_beta_/addon-backups/kallye-install-20261010-214742/WTF`.
- Enabled health highlights, custom group auras and raid markers. Set nearby/out-of-range alpha to 100/55, three buffs at 75% size and three debuffs at 125% size. Kept inverted bars, solo frames and nameplate styling off. Hid Blizzard auras in favour of Kallye's; kept the taint-method workaround off. Enabled role icons, hid damage-role icons and realm suffixes, and enabled death icons. Individual Blizzard unit frames and Leatrix's raid toggle remain unchanged.
- Added a local `LocalSetup.lua` and TOC entry for one-time raid-style party setup at next login. It waits for Edit Mode readiness and combat to end, changes only the party style, copies an immutable preset if needed, and preserves later user changes. Serialized offline layout caches are unchanged. Upstream updates may overwrite the patch.
- OverlapSettingsGuard 0.3.1 adds `kallye.nameplates` to prevent Kallye nameplate styling while Plater loads. Group-frame features remain available.
- Removed the obsolete ForeverUI adapter, TOC dependency, eight policies, related adapter settings, fixtures and tests from the active branch. Replaced generic guard coverage with current addon scenarios. The `ForeverUI` backup branch and migration backup preserve rollback; historical change-log entries remain historical records. RestedXP upgrade tooltips are now user-adjustable; existing saved values are unchanged.
- Updated inventory, overlap-policy documentation and project changelog. Verification: 20 Lua 5.1 guard tests and four setup tests pass. Live group combat appearance, aura behavior and Edit Mode API effects still need an in-game login.

## 2026-10-10 - ForeverUI replaced by ClassUIEnhanced and Plater

- Created local backup branch `ForeverUI` at `50579665b579eb33f52f649f1834c57af2fea606`, preserving the complete pre-migration tracked addon bundle. Copied all WTF settings to `_classic_beta_/addon-backups/foreverui-replacement-20261010-211803/WTF` before changing settings. Git excludes WTF.
- Installed unmodified ClassUIEnhanced 3.1.0 ([CurseForge file 9106446](https://www.curseforge.com/wow/addons/classuienhanced/files/9106446)) and Plater v658 ([file 9119013](https://www.curseforge.com/wow/addons/plater-nameplates/files/9119013)). Their main and Camelot TOCs respectively declare Interface 16001, matching client 1.60.1.70338. Existing Plater saved profiles are retained.
- Uninstalled ForeverUI 0.4.65 and its bundled QuestForever 0.4.7 by moving their folders and saved-variable files into the migration backup. Removed their character AddOns.txt entries; enabled ClassUIEnhanced, Plater and OverlapSettingsGuard for all four stored characters.
- Blizzard owns action bars, bags and full unit/party/raid frames. ClassUIEnhanced owns trackers, player health/resources and player/target/focus cast bars; Plater owns nameplates. Leatrix Enhance minimap and Minimap button bag are on, Square minimap remains on, Hide addon menu is off, chat font is enabled at 12 and Move editbox to top is on. Leatrix Combat plates is off. Standard game keybindings and Blizzard layouts are preserved.
- OverlapSettingsGuard 0.3.0 adds rules for Leatrix combat plates and Plater class resource/personal health-mana displays, enforcing across stored Plater profiles and live CVars after combat. RestedXP's maximum nameplate-distance rule now depends on Plater. Legacy ForeverUI rules remain inactive. Leatrix options are labelled locked only when their policy is active.
- ClassUIEnhanced manages duplicate Blizzard cooldown viewers through its own first-login prompt; allow it to hide the viewers while retaining the Cooldown Manager data source. Personal Plater health/resource/buff displays disappear with its personal bar, leaving CUE trackers. Leatrix quest automation and RestedXP navigation remain unchanged.
- Verification: 27 Lua 5.1 guard tests pass, including no-ForeverUI ownership, inactive option labels, stored profiles, profile changes and combat deferral. Package contents, TOC references, saved-setting syntax and backup integrity are checked separately. In-game cooldown behaviour, quest-item use and group-frame appearance still require login.
- Each UI area gets one owner, which avoids the broad hooks and maintenance of the previous full UI replacement.

## 2026-10-10 - Removed adoption confirmation prompt

- Removed the typed `CLOSED` confirmation from `Interface/adopt_addons.ps1`. With the source argument supplied, adoption proceeds without interactive confirmation.
- Updated usage documentation and regression tests to reject any interactive prompt. Backup, rollback and validation behavior are unchanged.

## 2026-10-10 - Addon and settings adoption script

- Added `Interface/adopt_addons.ps1`, accepting one positional source game-root path (including a UNC share). The destination comes from the script location. It requires source Interface/AddOns and WTF/Config.wtf, rejects overlapping roots and links, refuses local WoW processes, and requires confirmation that source WoW is closed.
- Stages copies with robocopy, retains dated destination backups under the game root's `addon-backups`, then replaces Interface and WTF exactly. Copy failures preserve the originals; replacement failures trigger rollback. Logs and failed copies are retained. Fonts and resolution/UI scale settings are unchanged; the utility remains available if absent from the source.
- Documented usage and restoration in `AddOns/readme.md`. No addon packages or overlap policy changed, and no live saved variables were modified.
- Verification: Windows PowerShell 5.1 regression tests with real robocopy in temporary installations cover exact replacement, backup contents, repeat runs, unchanged source/settings/Fonts, invalid sources, local WoW refusal, cancellation, copy failure and replacement rollback. UNC access depends on the destination's share permissions and has not been exercised against another machine.
- Whole folders are replaced so source patches and settings are kept and obsolete destination addons do not remain.

## 2026-10-10 - Party frames enabled for groups

- Cause: the shared ForeverUI Default profile hid Blizzard's party frames (`hideBlizzardParty = true`) while all replacement role grids were off (`gridsUp.dps`, `tank` and `healer` were false). This left two-person parties without a visible party frame.
- With WoW closed, set `frames.gridsUp.dps = true` and `frames.gridSolo.dps = false` in `WTF/Account/308676042#1/SavedVariables/ForeverUI.lua`. The DPS grid now shows in parties and raids and stays hidden solo. Existing layout and click bindings are preserved.
- Overlap inspection: ForeverUI and Blizzard provide party frames; Blizzard's remain hidden to avoid duplicates. No addon package or overlap policy changed.
- Verification: saved variables load in Lua 5.1; a full table comparison confirms only the two intended settings changed. Executed ForeverUI's actual grid-state and visibility functions: party driver is `[group:raid] hide; [group] show; hide`, with no minimum party size; raid headers show in raids. All 24 OverlapSettingsGuard tests pass. Visual confirmation awaits the next login and party invite.
- Backup: `D:\tmp\wow-party-frames-20261010-075324\ForeverUI.lua`.

## 2026-10-09 - Quest automation moved to Leatrix Plus; OverlapSettingsGuard 0.2.1

- Replaced the two rules disabling Leatrix quest/gossip automation with four rules disabling RestedXP quest acceptance/turn-in, gossip, guide-selected rewards and calculated reward choices. All stored profiles and templates are covered while both add-ons load.
- With WoW closed, enabled Leatrix AutomateQuests, AutomateGossip, AutoQuestRegular, AutoQuestDaily, AutoQuestWeekly and AutoQuestCompleted; AutoQuestShift is off. Set all four RestedXP automation flags off in every current account profile. No account or character templates currently exist. Leatrix settings remain user-adjustable.
- RestedXP flight-path, binding and trainer automation are unchanged. Reward recommendations remain available. Leatrix still requires manual selection when a quest offers multiple reward choices.
- Verification: 24 guard tests pass, including enforcement across profiles and changes from options; Lua syntax and saved settings checked. In-game behavior awaits the next login.
- Saved-variable backups: `D:\tmp\wow-quest-automation-20261009-183620`.
- Guide-dependent RestedXP automation left quests outside the active route manual. RestedXP navigation is kept and quest interactions go to Leatrix.

## 2026-10-09 — RestedXP Guides installed; OverlapSettingsGuard 0.2.0

- Installed RestedXP Guides v4.11.21 (CurseForge file 9104439), folder `RXPGuides`. Its main TOC lists Interface 16001, and its file list loads Forever's own guides, quest data and flight data for game type `camelot`. RestedXP's own add-on incompatibility list (TomTom, SilverDragon, TotemTimers, Leatrix Maps, Narcissus) flags nothing installed: it checks "Leatrix Maps" with a space, which never matches the `Leatrix_Maps` folder. No RestedXP saved variables existed before. Not yet confirmed in game.
- Overlaps found with RestedXP, now locked by OverlapSettingsGuard (six new rules, 14 in all):
  - flight times: Leatrix Plus "Show flight times" is locked off (already off); RestedXP's are kept;
  - junk selling: Leatrix Plus keeps "Sell junk automatically", so RestedXP Auto Sell Junk and ForeverUI Loot "Sell junk" are locked off (both already off);
  - talent guides: RestedXP's are locked off in favour of Talents Forever;
  - item upgrade tooltips: RestedXP's are locked off in favour of ForeverUI's Loot module (RestedXP's quest reward advice stays on);
  - nameplate range: RestedXP's "Maximize Nameplate Distance" set the range to 41 at every loading screen, overriding ForeverUI's 60. It is locked off.
- Checked, no overlap: rare scanning (RestedXP's scanner is disabled on this client, RareScanner stays), target marking vs ForeverUI Markers, RestedXP's quest item window, its quest log additions, its leveling tracker vs ForeverUI XPBar.
- OverlapSettingsGuard now switches a setting off at every level the add-on stores it:
  - ForeverUI: the active profile (live), plus every other profile in `ForeverUIDB.profiles`.
  - RestedXP: the live profile of this character, every stored profile in `RXPSettings.profiles`, the account template `RXPData.defaultProfile` and the character template `RXPCData.localDB`.
  - Leatrix Plus: has only one account-wide copy, `LeaPlusDB`.
  - The chat line names the other copies it changed.
- Expected at the first login with RestedXP, all switched off by the guard with one popup offering a reload:
  - Leatrix Plus Automate quests and Automate gossip (both on);
  - ForeverUI QuestForever and "open the quest guide on accept" (both on in profile "Default");
  - RestedXP talent guides, upgrade tooltips and nameplate distance (on by RestedXP's defaults).
- Tests: 23 cases pass and all add-on Lua files parse. One test expectation was wrong and was corrected: a stored RestedXP profile without its own value inherits the account template, as AceDB does, so the guard doesn't write it. Not yet confirmed in game.

## 2026-10-09 — OverlapSettingsGuard 0.1.0 added

- New add-on of our own, `OverlapSettingsGuard`. It keeps settings that duplicate another installed add-on's feature switched off: at login, after any change in game (switched back on the next frame, after combat if in combat), with a chat line and a popup giving the reason. There is no in-game override. Its eight rules and how it works are in [OverlapSettingsGuard/readme.md](OverlapSettingsGuard/readme.md).
- Active now: the three Leatrix Plus rules overlapping ForeverUI (Enhance minimap, Move editbox to top, Set chat font size). They were already off (2026-10-07 entries), so the first login changes nothing. The five RestedXP Guide rules (Leatrix quest/gossip automation; ForeverUI QuestForever, guide on accept, waypoint arrow) start once RestedXP Guide is installed.
- Leatrix Plus checkboxes have no names, so they are found by page and position as of Leatrix Plus 1.60.11. If a Leatrix update moves one, `/osg` shows that rule as "cannot enforce" rather than switching the wrong option.
- Tests: `tools/overlapsettingsguard-tests` (16 cases, Lua 5.1 through `lupa`, run with `uv`) pass; all add-on Lua files parse (luaparser). One test caught a bug before release: a Leatrix checkbox never shown since login holds a stale state, so clicking it could have switched the option on. The switch now reads the live value into the box first. Not yet confirmed in game.
- `AGENTS.md`: new policy line. Overlapping settings of each installed or updated add-on go into OverlapSettingsGuard's policy.

## 2026-10-08 — Blocked-action errors from the 8 Oct session

The game logs (`General.log`, `FrameXML.log` and the others) had no Lua errors for the 21:04–22:20 session. BugGrabber recorded three blocked actions:

- 21:07, ForeverUI: `ForeverUIbar2Button3:SetAttribute()`. Cause: an `ACTIONBAR_SLOT_CHANGED` in combat reached the button through ForeverUI's own event driver (`OwnButtons.lua`, the 4 Oct patch). Blizzard's `UpdateAction` ends in `UpdatePingAttributes`, which calls `SetAttribute` on the protected button, and that call ran as ForeverUI. Fix in `ForeverUI/Modules/ActionBars/OwnButtons.lua`: `GuardPing` wraps `UpdatePingAttributes` on ForeverUI's own buttons only. In combat it records the button and returns; the driver replays the update on `PLAYER_REGEN_ENABLED`. `ActionBars.lua` `GuardButtonCooldowns` also applies it, so every ForeverUI button gets the guard when it is built. Ping targets on a changed slot update when combat ends; icons, counts and cooldowns update as before.
- 21:44, QuestForever: `Frame:SetPassThroughButtons()`, after opening the quest log (world map) in combat. Cause: `AcquirePin` runs Blizzard's `CheckMouseButtonPassthrough` on each QuestForever pin, and that call is protected in combat. Fix in `QuestForever/Pins.lua`: the pin mixin's `SetPassThroughButtons` does nothing in combat and calls the original otherwise. A pin placed in combat keeps its previous pass-through setting.
- 21:29, DungeonsForever: `SubmitBug()`. On a quest turn-in, the beta client's built-in feedback module (`Blizzard_PTRFeedback`, `AutoQuestReport` attached to `QuestFrame`) submitted its report while execution was tainted by DungeonsForever. The only effect was that one automatic beta quest report was not sent. The exact tainted value was not identified. Blizzard's report code reads only game API results and its own survey frame, so the likely source is DungeonsForever showing tooltips through `GameTooltip`, which runs the feedback module's tooltip hook as DungeonsForever. No fix is available on the add-on side. A related bug was fixed: `DungeonsForever/Core/DungeonUI.lua` `makeRow` (loot cards) assigned its row to the global `r`. The variable is now local; the function already returned the row, so nothing else changes.
- All four edited files parse (luaparser); a scan of `DungeonsForever/Core` finds no other global writes besides its saved variables and slash commands. Not yet confirmed in game. Check BugGrabber after the next session that includes combat. A ForeverUI, QuestForever or DungeonsForever update overwrites these patches.

## 2026-10-07 — Leatrix Plus minimap and edit box options off

- At the user's request, turned off Leatrix Plus "Enhance minimap" (`MinimapModder`) and "Move editbox to top" (`MoveChatEditBoxToTop`) in `WTF/Account/308676042#1/SavedVariables/Leatrix_Plus.lua`, with WoW not running. ForeverUI's Minimap module and its chat "Where you type: Above the chat" setting now handle these alone. Leatrix's `SquareMinimap` and other minimap sub-settings only apply under "Enhance minimap", so they are inactive too. The pre-change file is still `D:\tmp\wow-forever-chat-minimap-2026-10-07\Leatrix_Plus.lua.orig`. Confirmed in game by the user on 2026-10-07.

## 2026-10-07 — Chat font held at ForeverUI's size; late minimap buttons gathered

- Chat font. Cause: Leatrix Plus "Set chat font size" was on at 20, ran after ForeverUI at login, and hooked `FCF_SetChatWindowFontSize`, so the chat showed Leatrix's size until opening ForeverUI's options repainted it at ForeverUI's 12. Fixes:
  - Turned Leatrix Plus `SetChatFontSize` off in `WTF/Account/308676042#1/SavedVariables/Leatrix_Plus.lua` (WoW was not running). The original is in `D:\tmp\wow-forever-chat-minimap-2026-10-07\Leatrix_Plus.lua.orig`.
  - `ForeverUI/Modules/Chat/Chat.lua`: new `HookFontSize`, called from `OnEnable`, re-applies ForeverUI's chat size to every chat window (whisper windows included, via `CHAT_FRAMES`) after `FCF_SetChatWindowFontSize`, `FCF_OpenTemporaryWindow`, `PLAYER_ENTERING_WORLD`, `UPDATE_CHAT_WINDOWS` and `UPDATE_FLOATING_CHAT_WINDOWS`. The game's stored per-window size (Leatrix had written 20 for window 1) no longer wins after login. A size of "The UI's own" (0) still leaves the game's size alone.
- Minimap buttons. Cause: ForeverUI collected minimap buttons into its bar (default spot: the screen's top-right corner, `/fui move` → "Minimap buttons") only once, at `PLAYER_LOGIN`. Buttons made later stayed on the map's edge: those of add-ons loading after ForeverUI (Leatrix Plus, Leatrix Maps, RareScanner, Talents Forever) and LibDBIcon buttons registered at or after login. Fix in `ForeverUI/Modules/Minimap/Minimap.lua`:
  - `WatchForLateButtons` runs the gather again, coalesced to once per second and out of combat, after `ADDON_LOADED`, `PLAYER_ENTERING_WORLD`, LibDBIcon's `LibDBIcon_IconCreated` callback, and 5 s and 15 s after enable.
  - `SquareButton` now uses a button's own `.icon` texture when it has one. LibDBIcon creates its dark round background first, which had been picked as the icon and stretched instead of the picture.
- Overlaps left in place: Leatrix Plus "Enhance minimap" (`MinimapModder`, with `SquareMinimap`) and ForeverUI both square and restyle the minimap. Leatrix "Move editbox to top" and ForeverUI "Where you type: Above the chat" both move the input line.
- Both Lua files parse (luaparser). Confirmed in game by the user on 2026-10-07: chat at 12, minimap icons in the top-right bar. A ForeverUI update overwrites these patches.

## 2026-10-07 — Maple Mono font for zh-TW (outside AddOns)

- After the switch to `textLocale "zhTW"`, the client used its zh-TW fonts, which `_classic_beta_/Fonts` did not override. Copied `MapleMono-NF-CN-Regular.ttf` from [Maple Mono v7.9 NF CN unhinted](https://github.com/subframe7536/maple-font/releases/download/v7.9/MapleMono-NF-CN-unhinted.zip) to `bHEI00M.ttf`, `bHEI01B.ttf`, `bKAI00M.ttf`, `bLEI00D.ttf` and `arheiuhk_bd.ttf`. The existing ten font overrides were already that same file (matching MD5).
- Deleted the five `.slug`/`.slugo` font caches that had been built from Blizzard's original fonts so the client rebuilds them. Not yet confirmed in game.

## 2026-10-07 — Five add-ons installed, ForeverMeter removed

- Installed the latest CurseForge files that list Forever 1.60.1: Leatrix Maps 1.60.18-forever (file 9091243), BugGrabber v12.1.0 (8907587), Details! Details.20261006.15326.172 (9082615, eight folders), Talents Forever 0.37.1 beta (9059414, folder `TalentsForeverBook`), and DungeonsForever 1.6.9 (9065559). Every package has a TOC declaring Interface 16001; Details! uses `_Camelot.toc` files, a suffix the client binary recognizes.
- Uninstalled ForeverMeter at the user's request: deleted the folder, permanently deleted `WTF/Account/308676042#1/SavedVariables/ForeverMeter.lua` and `.lua.bak` (no backup, as requested), and removed its line from the two character `AddOns.txt` files that listed it.
- Overlaps: Details! replaces ForeverMeter as the only meter. BugGrabber and ForeverUI both install a Lua error handler; BugGrabber has no display without BugSack. Leatrix Maps and Leatrix Plus both touch the world map; QuestForever adds its own map pins.
- The account still holds `Details.lua` and `Details_Streamer.lua` saved variables from the Details! install removed on 2026-10-02; the new Details! will read them.
- Not yet confirmed in game. Details! last failed here on 2026-10-02 with missing-library and unsupported-event errors, so check `Logs/General.log` after the next login.

## 2026-10-04 — ForeverUI Edit Mode taint: verified fixed, !TaintProbe removed

- Verification run 18:36 to 18:43, with a `/reload`: `Logs/General.log` holds no Lua errors, and ForeverUI's error log has nothing after 18:35:25, the previous session. After the reload, `!TaintProbe` recorded no tainted Edit Mode snap writes. The fields that had been tainted at login, `snappedToFrame` on `MainActionBar`, `MainStatusTrackingBarContainer` and `StanceBar`, and `MultiCastActionBarFrame.inMainActionBarState`, are no longer tainted. What remains tainted is only ForeverUI's own marker fields (`fuiConcealed`, `fuiFadeHook`, `fuiGrabHeld`), which Blizzard code does not read, and two ChatFrame1 history fields written when ForeverUI prints to chat.
- Removed `!TaintProbe`: the folder, its saved variables and its lines in the four characters' `AddOns.txt`. All are moved to `D:\tmp\wow-forever-foreverui-taint-2026-10-04\`.
- The earlier local patches stay in place: the `Layout.lua` fade, `Movers.lua` `SetPointBase`, the `Skin.lua` `Deafen` and `Conceal` changes, and the stance/pet/possess list in `ActionBars.lua`. Each removes a real addon write into Blizzard frames, even though the root cause was the shared button loop. A ForeverUI update will overwrite all of these. Check whether upstream has moved its buttons out of Blizzard's loops before reapplying.

## 2026-10-04 — ForeverUI Edit Mode taint: root cause found, own button loop (fifth patch)

- The error recurred at 18:26:40 after the fourth patch. `!TaintProbe` caught 45 tainted Edit Mode snap writes, all to `MainActionBar`, `MainStatusTrackingBarContainer` and `StanceBar`, with one call stack and no ForeverUI frame on it: `ActionBarController.lua:68` (bar event) → `ActionBarController_UpdateAll` → `ValidateActionBarTransition` → `MainActionBar:Show` → `UpdateVisibility` → `EditModeManager:UpdateActionBarLayout` → `UpdateBottomActionBarPositions` → `SetPoint` → `SetSnappedToFrame`.
- Cause: `ActionBarController_UpdateAll` first runs `for k, frame in pairs(ActionBarButtonEventsFrame.frames) do frame:UpdateAction() end`. ForeverUI's own action buttons, built from `ActionBarButtonTemplate`, are in that list. Running them makes the rest of the call run as ForeverUI, so Edit Mode's bar layout records are written tainted on every page or bar-state event. Every later Edit Mode pass reads them and redraws Blizzard's party frames tainted. The same shared loops are why ForeverUI wrapped Blizzard's buttons' cooldowns, and that wrapping tainted other Blizzard code.
- Fix:
  - New `ForeverUI/Modules/ActionBars/OwnButtons.lua` (added to `ForeverUI.toc` after `ActionBars.lua`). It is ForeverUI's own event and update driver for its buttons, mirroring the events of Blizzard's `ActionBarButtonEventsFrame` and `ActionBarActionEventsFrame`, including the spell-ID filter for spellcast events, plus the `ActionBarButtonUpdateFrame` OnUpdate. It takes ForeverUI's buttons out of the two keyed lists and keeps them out through secure post-hooks on `RegisterFrame` and `UnregisterFrame`.
  - `ActionBars.lua`:
    - `DropSleepingPadsFromLoop` now also drops ForeverUI's buttons from the ordered `ActionBarButtonEventsFrame.frames` and hands them to the new driver. Everything from the first such entry to the end goes, so no Blizzard entry is shifted. If an awake Blizzard button sits after them, as in controller mode, it leaves the list alone as before.
    - `GuardButtonCooldowns` now wraps only ForeverUI's own buttons. Blizzard's buttons are no longer touched.
    - `OnEnable` runs the sweep straight after building the bars, before the first world-entry bar update.
- Not covered: Blizzard's assisted-combat highlight and the "countdown for cooldowns" option are not forwarded to ForeverUI's buttons. ForeverUI's buttons still share Blizzard's range and usability watcher lists, which affect colours only.
- Backups in `D:\tmp\wow-forever-foreverui-taint-2026-10-04\`: `ActionBars.lua.before-ownloop` and `ForeverUI.toc.orig`. `ActionBars.lua`, `OwnButtons.lua` and `Skin.lua` parse as Lua 5.1. `!TaintProbe` stays installed to verify the fix.

## 2026-10-04 — ForeverUI Edit Mode taint: fourth patch (Conceal) and !TaintProbe

- Result of the third patch: after a full restart at 12:43, entering Edit Mode still raised the `CompactUnitFrame.lua:699` error (6× from 12:44:02). The chat `AddMessage` "attempt to call a nil value" error did not return with taint logging off, which fits its link to taint logging.
- New evidence from the 11:58 `taint.log`: the other blocked actions have origin lines at `EditModeSystemTemplates.lua:731 ClearFrameSnap()` (on `MainStatusTrackingBarContainer` and `MainActionBar`) and `ObjectiveTrackerFrame:GetAvailableHeight()`. Edit Mode writes those snap records (`snappedToFrame`, `snappedFrames`) itself through its `SetPoint`/`ClearAllPoints`/`Hide` overrides. They carry ForeverUI's taint when that Lua runs inside ForeverUI's call. Edit Mode's `for snappedFrame in pairs(self.snappedFrames)` loop matches the `(for generator)` origin seen at entry.
- Fix in `ForeverUI/Core/Skin.lua`: `skin.Conceal` now fades every Edit Mode system frame (detected by the `HideBase`/`system` fields Edit Mode puts on them) instead of `HideBase` plus a reparent to a hidden frame. This covers the bag bar, cast bar and status-tracking manager hidden by the user's settings. Their OnHide no longer runs Edit Mode code under ForeverUI's name. Parses as Lua 5.1.
- Added `!TaintProbe` 2.0, a temporary read-only diagnostic. The `!` makes it load before ForeverUI. It post-hooks every Edit Mode system's `SetSnappedToFrame` and `ClearFrameSnap`, and records the call stack whenever a snap record ends up tainted. It also snapshots tainted fields on Edit Mode systems and party frames at login, 10 s after, and on entering Edit Mode, into `TaintProbeDB`. Enabled in all four characters' `AddOns.txt`.

## 2026-10-04 — ForeverUI Edit Mode taint: cooldown wrappers on Blizzard buttons (third patch)

- Evidence: `Logs/taint.log` (taint logging was on from 11:58 to 12:04). On each "Edit Mode" click from the game menu, the game blocked `TargetUnit()` and `FocusUnit()` in `RefreshTargetAndFocus` as ForeverUI's. It then raised the `CompactUnitFrame.lua:699` error in `RefreshPartyFrames`. So the taint entered Edit Mode's setup sequence before either step, in the part that shows the stance, pet and possess bars. In combat the same log shows Blizzard's `MultiBarBottomLeft` buttons running tainted from `ActionButton.lua:891 ActionButton_SetOrClearCooldown()`.
- Cause: ForeverUI writes its own Lua function in place of `SetCooldown` on Blizzard's button cooldown frames (`skin.GuardCooldowns`, called from `Skin.Deafen` for every child of a Blizzard bar it hides) and in `ActionBars.lua`'s `BLIZZARD_BUTTONS` sweep. A field written by an addon taints every Blizzard read of it. When Edit Mode opens it shows the stance, pet and possess bars, their buttons update their cooldowns, and the rest of the pass, including the party frames, runs tainted.
- Fix:
  - `Core/Skin.lua`: removed `skin.GuardCooldowns` and its call from `Deafen`, which still takes the mouse off hidden Blizzard buttons.
  - `Modules/ActionBars/ActionBars.lua`: removed `StanceButton`, `ShapeshiftButton`, `PetActionButton` and `PossessButton` from `BLIZZARD_BUTTONS`. Those bars drive their own buttons and never run in the shared action-button loops the wrapper was guarding.
  - Blizzard's main and multi-bar action buttons are still wrapped, as upstream intended.
- Backups: `D:\tmp\wow-forever-foreverui-taint-2026-10-04\Skin.lua.before-cooldowns` and `ActionBars.lua.before-cooldowns`. Both files parse as Lua 5.1 (luaparse).
- Removed the `TaintProbe` diagnostic addon. It never loaded, because the game was not restarted after it was added, and `taint.log` answered the question. It is kept at `D:\tmp\wow-forever-foreverui-taint-2026-10-04\TaintProbe`.
- Other errors in this session's `General.log`:
  - `attempt to call a nil value` from chat `AddMessage` (150×, 11:56 to 12:04). It began in the minute taint logging was switched on and does not pass through ForeverUI's code. `taintLog` was not saved to `Config.wtf`, so it is off at the next launch. If the error comes back without it, it needs another look.
  - `GetAuraDataByIndex()` at 11:21: one occurrence, before the `Movers.lua` patch.
- Residual, not user-visible: the taint log still shows ForeverUI's own code hitting secret values inside its `pcall` guards, and Blizzard's main and multi-bar buttons blocked in combat by the remaining wrappers. The full cure is upstream's: take ForeverUI's own buttons out of Blizzard's shared button loops.
- Not yet confirmed in game.

## 2026-10-04 — TaintProbe diagnostic installed

- The `Movers.lua` patch below did not stop the error. ForeverUI's error log recorded it again at 11:57:08 and 11:57:27, after the patched file had loaded. `General.log` names only the tainting addon, not the tainted value, and `Logs/taint.log` was not written.
- Added a local read-only addon, `TaintProbe`. Ten seconds after login, half a second after Edit Mode opens, and on `/taintprobe`, it lists every tainted global and every tainted field under Blizzard's party, raid and Edit Mode frames, with the tainting addon's name, into `TaintProbeDB`. It writes into no Blizzard table, and it watches Edit Mode with a secure post-hook.
- Temporary: remove the `TaintProbe` folder and its saved variables once the cause is found.

## 2026-10-04 — ForeverUI Edit Mode taint errors, second patch (Movers.lua)

- Symptom: the `CompactUnitFrame.lua:699 ... 'oldR' (a secret number value, while execution tainted by 'ForeverUI')` error came back at 11:34 (count 2), in a session started after the morning patch below. It appeared when Edit Mode opened from the game menu. So the `Stash()` change was not the real taint source.
- Cause: `Logs/EditMode.log` shows the saved layout anchors Edit Mode system 16 (`DurabilityFrame`) to `ForeverUIGrabDurabilityFrame`. ForeverUI adopts `DurabilityFrame` at every login (`ADOPTED` / `ns.RegrabAll` in `Core/Movers.lua`). Its `Hold()` repositioned the frame with plain `ClearAllPoints`/`SetPoint`, and on an Edit Mode system those are Lua overrides that write into the Edit Mode manager. A `hooksecurefunc(frame, "SetPoint")` re-ran that inside every Edit Mode pass, so the manager's state carried ForeverUI's taint. The party frame refresh later in the same pass then ran tainted.
- Fix: `Hold()` now calls the C originals through `ns.Skin.Plain(frame, "ClearAllPoints")` and `ns.Skin.Plain(frame, "SetPoint", ...)` (`ClearAllPointsBase`/`SetPointBase`). This is the addon's own approach for Edit Mode frames elsewhere. Non-Edit Mode frames fall back to the normal methods. The armour-damage figure still follows its `/fui move` handle.
- The morning `Stash()` change in `Layout.lua` stays in place.
- Backup: `D:\tmp\wow-forever-foreverui-taint-2026-10-04\Movers.lua.orig`.
- `Core/Movers.lua` parses as Lua 5.1 (luaparse). Not yet confirmed in game.

## 2026-10-04 — ForeverUI Edit Mode taint errors (local patch)

- Symptom: two Lua errors in this morning's session, both blaming ForeverUI. `CompactUnitFrame.lua:699: attempt to compare local 'oldR' (a secret number value, while execution tainted by 'ForeverUI')` appeared 9 times between 07:36 and 07:41, on entering or leaving Edit Mode and on ticking its party-frame boxes. `GetAuraDataByIndex(): Auras cannot be accessed when secret while tainted by 'ForeverUI'` came from Edit Mode's `InvokeOnAnyEditModeSystemAnchorChanged` at 07:50 and 07:59, each at a level-up. Sources: `Logs/General.log`, the console history in `WTF/SavedVariables/Blizzard_Console.lua`, and ForeverUI's own error log in its saved variables.
- Cause: ForeverUI 0.4.65 hides Blizzard's party frames by default (a new behaviour in that release). Its `Stash()` in `Modules/Frames/Layout.lua` hid `PartyFrame` and `CompactPartyFrame` and moved them under a hidden parent. That fires Blizzard's OnHide code inside ForeverUI's call, so the Edit Mode systems carried ForeverUI's taint into later Edit Mode passes. ForeverUI's own `Skin.Conceal` already avoids this for managed and protected frames, but the party/raid code did not.
- Fix: `Core/Skin.lua` now exports its existing `Fade` helper as `skin.Fade`. `Stash()` in `Modules/Frames/Layout.lua` now fades the frame to alpha 0 (kept at 0) and turns the mouse off on it and its buttons. It still unregisters their events. It no longer hides or reparents them. The same path covers `CompactRaidFrameContainer` when "Hide Blizzard's raid frames" is on. Blizzard's party frames stay invisible and unclickable, as before.
- Backups: `D:\tmp\wow-forever-foreverui-taint-2026-10-04\Layout.lua.orig` and `Skin.lua.orig`. A ForeverUI update will overwrite this patch and the 2026-10-03 keybind patch; check whether upstream fixed both before reapplying.
- Both edited files parse as Lua 5.1 (luaparse). Not yet confirmed in game: after `/reload`, open and close Edit Mode and watch for the errors.

## 2026-10-03 — ForeverUI action bar keybind labels (local patch)

- Symptom: ForeverUI action buttons showed no key labels.
- Cause: ForeverUI showed a key only when it had been bound with ForeverUI's own keybind mode (`CLICK ForeverUI…Button:LeftButton`). The account's `bindings-cache.wtf` holds standard game bindings such as `ACTIONBUTTON7` and `MULTIACTIONBAR1BUTTON1`. These bindings press the same action slots, but ForeverUI ignored them.
- Fix in `ForeverUI/Modules/ActionBars/ActionBars.lua`: each bar is mapped to the game's binding command for its slots (Main bar `ACTIONBUTTON`, Bar 2-8 `MULTIACTIONBAR1-7BUTTON`). A button now shows its ForeverUI binding, or the game's binding when no ForeverUI binding exists. Keybind mode's tooltip and status text use the same lookup. Backspace in keybind mode now clears both bindings, so a cleared key disappears from the button.
- The original file is backed up at `D:\tmp\wow-forever-foreverui-hotkeys-2026-10-03\ActionBars.lua.orig`. A ForeverUI update will overwrite this patch; reapply it if the upstream release still has the problem.
- Verified the edited file parses as Lua 5.1 (luaparse). In-game display is not yet confirmed.

## 2026-10-03 — ForeverUI replacement

- At the user's request, removed ElvUI (including Libraries and Options), Platynator, LuckyoneUI, TomTom, and WeakAuras (including Archive, ModelPaths, Options, and Templates) from the active `AddOns` directory.
- Moved 15 matching account and character saved-variable files (`.lua` and `.lua.bak`) out of `WTF`. Removed 34 stale entries, including WeakAurasCompanion, from the four character `AddOns.txt` files. Retained add-ons' settings were preserved.
- Automatic command review rejected permanent folder deletion. The removed addon folders and saved variables are inactive at `D:\tmp\wow-forever-ui-replaced-2026-10-03`.
- Installed [ForeverUI 0.4.65](https://www.curseforge.com/wow/addons/foreverui/files/9047043) from the official Forever 1.60.1 archive. The archive also bundles `QuestForever` 0.4.7; both folders declare Interface 16001.
- Marked `ForeverUI` and `QuestForever` enabled in all four character `AddOns.txt` files.
- Updated [readme.md](readme.md) to reflect the active inventory. Installation and file checks are complete; an in-game character login is still needed to confirm behavior.

## 2026-10-02 — Inventory documentation

- Added [readme.md](readme.md) with installed versions, source pages, compatibility notes, and a repeatable update procedure.
- Added this change log to preserve the reason for each replacement and the remaining ElvUI and RangeDisplay checks.

## 2026-10-02 — RangeDisplay trial

- Installed the latest CurseForge RangeDisplay v6.3.6 package (`RangeDisplay` and `RangeDisplay_Options`) at the user's request.
- CurseForge does not list Forever as a supported flavor for this release, although both `.toc` files declare interface 16001. In-game behavior and Lua errors remain unverified.

## 2026-10-02 — LuckyoneUI layout dependency

- Found that LuckyoneUI's full player and target unit frame layout requires ElvUI. LuckyoneUI alone had loaded, but ElvUI was absent, explaining why those frames stayed unchanged.
- Installed official ElvUI v15.26 (`ElvUI`, `ElvUI_Libraries`, `ElvUI_Options`) at the user's request. The official release does not list Forever 1.60.1, and no completed character session has confirmed it works there. The in-game layout command is `/lucky install` if ElvUI loads.
- Rechecked installed add-on metadata: no required add-on dependency was missing. Optional integration names are not required packages. The later 19:37 launch reached the login queue, then exited before character selection; it logged no fresh Lua errors and cannot establish whether ElvUI loads in game.

## 2026-10-02 — Lua error repair

- Inspected `Logs/General.log` and `Logs/FrameXML.log`. WeakAuras Forever 1.3.2 had Lua syntax errors; Plater v656 repeatedly failed in the Forever UI; Details! produced missing-library and unsupported-event errors.
- Backed up affected add-on folders under `D:\tmp\wow-forever-repair-2026-10-02\backup`.
- Replaced WeakAuras Forever 1.3.2 with the working 1.3.0 package, including its five folders. Replaced Plater with Platynator 493 and Details! with Forever Details Meter v1.8.
- After a character session, the fresh `General.log` contained no Lua errors. Saved variables for WeakAuras, Platynator, and ForeverMeter had updated. The old `FrameXML.log` entries predate this repair.

## 2026-10-02 — Initial installation

- Installed the requested LuckyoneUI, Plater, WeakAuras, Details!, DBM, Leatrix Plus, TomTom, RareScanner, and Auctionator packages from CurseForge files selected for WoW: Forever 1.60.1.
- Confirmed `_classic_beta_` as the user's intended game installation.
