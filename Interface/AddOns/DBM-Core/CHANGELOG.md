# DBM - Core

## [12.1.31](https://github.com/DeadlyBossMods/DeadlyBossMods/tree/12.1.31) (2027-01-01)
[Full Changelog](https://github.com/DeadlyBossMods/DeadlyBossMods/compare/12.1.30...12.1.31) [Previous Releases](https://github.com/DeadlyBossMods/DeadlyBossMods/releases)

- prep new tag  
- Complete warning refactor with backwards compat (#2336)  
     - Warnings can now all be special and non special. No more separate constructors  
     - Args tables are used to avoid annoying "nil" spam  
     - Notes feature expanded to count types that differ from norm (such as 3-2 or 2/5 displays)  
     - GUI now supports a more compact layout by default where extra options are separated into a new panel. For people who don't like change though you can toggle "inline" options to be used like before.  
- Improve debug log  
- initial P2 mythic timers. Wish this could have come months ago but I never got any special logs til now :\ . If you want to see features faster, please help out with info here: https://github.com/DeadlyBossMods/DeadlyBossMods/wiki/How-to-contribute-Midnight-&-Forever-Logs . Process is ridiculously easy and mods are usually updated within minutes of getting these special logs.  
- Optimize DBT 100Hz bar updates and Announce tickers; fix fontHide3 overrideDuration (#2334)  
- chore(localization): update zhCN (#2296)  
- Update RU locale (#2331)  
- Add /dbm debug keepvartimers to turn off keeping variance timers (#2332)  
- Add guild wipe localization (#2330)  
- Eliminate redundant text that can make a line truncate with the new dispatches  
    fix it not handling state changed correctly  
- Outdoor/world boss modules will now start timestamping for debuglog using CombatStart/End as fallback due to lack of ENCOUNTER\_START/END events here. Note, the reason why dungeon/raid bosses don't use CombatStart/End is to make sure we timestamp unadded encounters so that continues to remain using ES/EE  
- Add dispatch status to timeline logging (#2329)  
- 12.2 delve map information  
- Fix raid checks frame so name column resizes smarter and avoids line wraps that cause overlapping player names (#2328)  
- Update koKR (#2323)  
- Massive update RU locale (#2325)  
- Core: Show and export the debug log through LibExfiltrator (#2324)  
- improve uwutek  
- Core: Register UNIT\_HEALTH on Forever like on retail (#2327)  
- allow forks to also generaet test packages, without extra write access  
- Fix gui overlap bug  
- Prepare for upcoming client changes  
- Clarify logs messages  
- disable UNIT\_COMBAT logging for now. it's a bit excessive  
- bump alpha  
