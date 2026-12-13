# MapUtils by D4KiR

## [v1.10.45](https://github.com/d4kir92/MapUtils/tree/v1.10.45) (2026-12-13)
[Full Changelog](https://github.com/d4kir92/MapUtils/compare/v1.10.44...v1.10.45) [Previous Releases](https://github.com/d4kir92/MapUtils/releases)

- v1.10.45  
- Fix WaypointOverlay crash and add Barrow Deeps entrances  
    - Fix nil-call crash in WaypointOverlay.Sync when C\_Map.GetUserWaypoint().position is a plain {x, y} table  
    - Add second World Map raid entrance for The Barrow Deeps in Winterspring (49.7, 47.3)  
    - Add two additional raid-map entrance pins on The Barrow Deeps map (3 entrances total)  
    - Track user waypoints per entrance so multi-entrance dungeons/raids highlight only the selected entrance  
