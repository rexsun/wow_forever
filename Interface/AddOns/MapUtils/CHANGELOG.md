# MapUtils by D4KiR

## [v1.9.6](https://github.com/d4kir92/MapUtils/tree/v1.9.6) (2026-11-29)
[Full Changelog](https://github.com/d4kir92/MapUtils/compare/v1.9.5...v1.9.6) [Previous Releases](https://github.com/d4kir92/MapUtils/releases)

- v1.9.6  
- Reduce CPU spikes from guild roster updates  
    - Guild roster updates on the map are bundled and cheaper per member  
- Mention GuildHelper in group position setting  
    - Group members setting description now lists GuildHelper as a supported addon  
- Add in-game calibration for dungeon map positions  
    - Add `/maputils instcal` to calibrate dungeon maps without position data by Shift+Left-clicking your spot  
    - Apply calibrated bounds live so the player arrow and group members appear on those maps  
    - Save calibration points per map for later inclusion  
