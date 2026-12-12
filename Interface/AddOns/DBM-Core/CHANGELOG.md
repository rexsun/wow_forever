# DBM - Core

## [12.1.28](https://github.com/DeadlyBossMods/DeadlyBossMods/tree/12.1.28) (2026-12-12)
[Full Changelog](https://github.com/DeadlyBossMods/DeadlyBossMods/compare/12.1.27...12.1.28) [Previous Releases](https://github.com/DeadlyBossMods/DeadlyBossMods/releases)

- prep new core update. mark mandatory since it has required changes for modules  
- Expand more events to nameplates on forever  
- disable spammy debug events that aren't being debugged at moment.  
- Forever Improvements (#2317)  
    Allow multiple aura sound options for a single spellid  
    Generic Trash now scopes Boss level enemies as awlays allowed  
- Force reset variance enabled for all the players who copied uis from retail to forever and broke internal timer logic where forever mostly relies on variance being enabled.  
    fix auto role never running since blizzard sets players a damager on group join instead of none like they did previously. it caused DBM to believe player was setting role themselves and to never auto do it.  
- one time defaults reset  
- adjust filter rules a bit since level 1 and 2 were mostly same with only like 2 new non spammy events, so old level 1 scrapped, level 2 is now the new level 1, and level 2 is now the verbose logic level 3 used to be, and level 3 is verbose logic AND spammy nameplate added/removed events  
- fix inefficient nameplate registeration in forever.  
    Add even more events seen in transcriptor logs in alpha.  
- Fix vashnik LFR report. Closes https://github.com/DeadlyBossMods/DeadlyBossMods/issues/2316  
    Fix print spam for events that shouldn't be logged if not in combat  
- Fix odd nil error that happens once in a million  
- Forgot to hide 12.2 modules on live  
- further refinements for forever logging.  
- Always log boss level for forever  
- add event parity to transcriptor logging for in game secret viewable versions.  
- bump alpha  
