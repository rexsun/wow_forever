# WoW: Forever add-on updates, 2027 Q1

This log records changes made from January to March 2027 in `World of Warcraft/_forever_/Interface/AddOns`. See [readme.md](readme.md) for the current inventory and sources, and [CHANGELOG.md](../CHANGELOG.md) for the list of quarterly logs.

## 2027-01-01 - Update YUI, MapUtils and the DBM packages

- Update YUI v384 to v385 ([Forever source](https://www.wclbox.com/games/1/PluginItem/17520?version=9), 2027-01-01, stable), MapUtils 1.10.108 to 1.10.110 (forever build, [file 10799675](https://www.curseforge.com/wow/addons/maputils/files/10799675), 2027-01-01, stable), DBM-Core, DBM-GUI and DBM-StatusBarTimers 12.1.30 to 12.1.31 ([release](https://github.com/DeadlyBossMods/DeadlyBossMods/releases/tag/12.1.31), 2027-01-01), DBM-Party-Forever and DBM-Party-Vanilla r275 to r276 ([release](https://github.com/DeadlyBossMods/DBM-Dungeons/releases/tag/r276), 2027-01-01) and DBM-Raids-Forever r847 to r848 ([release](https://github.com/DeadlyBossMods/DBM-Vanilla/releases/tag/r848), 2027-01-01). Replaced folders hold the release contents, with the local patches reapplied. Every TOC keeps Interface 16001 and its load conditions, and no addon folder is added or removed. DBM-Core loads two new files and MapUtils one; YUI's Forever HUD loads six.
- YUI v385 review, no new guard rule needed:
  - Changed default: the raid monitor's advance voice calls are on for every profile, and an earlier choice to keep them off is reset once. They play only while the raid monitor is on, which stays off until a character opts in, so DBM remains the only boss mod. A new test pins both.
  - The info bar's dungeon lockout counts down while a single entry is used. The shopping assistant picks raid supplies by your talent tree, with an Auto choice; it stays off with `yui.auctionhelper`.
  - Fixes: the Druid Prowl action page in battlegrounds, chat history restored in battlegrounds, wrong Mooncloth and transmutation cooldowns (stored wrong values are repaired), and both score bars vanishing after the gates open (YUI's battleground monitor stays off under `yui.battleground`). Capital-city nameplate hiding, kept off, restores its settings more reliably.
  - No new chat or addon messages, console settings, purchases, key bindings or login windows.
  - Review scope: settings, defaults, voice rules, action bars, chat, nameplates and the info bar were read. The raid monitor's new boss files and timelines were searched for chat, console and popup calls, not read line by line.
- MapUtils 1.10.109-1.10.110 review, no new guard rule needed:
  - Two 3D map styles appear in its settings, greyed out with download links: they need the separate MapUtils_3D addon, which is not installed. Without it the map style falls back to the current one.
  - Fixes for errors on hidden names and values, and steadier placement of the map's menu, filter and side-panel buttons.
- DBM 12.1.31, r276 and r848 review, no new guard rule needed:
  - Normal and special warnings become one kind, with a Regular/Special choice per warning. Stored choices are moved once, and the alerts keep their defaults. The raid and dungeon modules need this core, so the three packages were updated together.
  - In `/dbm`, extra options per ability open in a side panel; "inline" options restore the old layout.
  - On Forever it now also watches boss health, as on retail, to notice fights that start without an encounter event.
  - Its debug log can be saved as screenshots. That needs debug mode and, for automatic export, a second switch; both are off.
  - Whispers by version checks and the automatic status reply stop while the game restricts chat. `dbm.autorespond` and `dbm.autosetrole` still match the source.
  - The VV voice pack has every sound the new modules play, and the zhTW texts cover the new warnings.
- Guard: unchanged at 0.57.1, 103 rules. Three new source tests: YUI's raid monitor opt-in, DBM's screenshot switches, and DBM-Core providing every warning type the installed boss modules use.
- Local patches: 46, all at their anchors; `tools/apply_addon_patches.py` is unchanged.
- Backup: `WoW Addon Backups/_forever_/daily-20270101-130010`.
- Verification:
  - 3,568 Lua files under AddOns compile under Lua 5.1.
  - 178 guard tests, 168 pytest tests, the 10 price feed tests, the CharacterUIBaseline tests and the patch check (46 patches) pass.
  - The adoption suite, wizard (100), sync (250), helper (3) and watcher (43) checks pass.
  - Nothing was run in game or checked at the three supported resolutions.
