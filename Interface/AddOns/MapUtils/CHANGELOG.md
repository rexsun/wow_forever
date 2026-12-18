# MapUtils by D4KiR

## [v1.10.65](https://github.com/d4kir92/MapUtils/tree/v1.10.65) (2026-12-18)
[Full Changelog](https://github.com/d4kir92/MapUtils/compare/v1.10.63...v1.10.65) [Previous Releases](https://github.com/d4kir92/MapUtils/releases)

- v1.10.65  
- Prevent pooled OneForAll pins from triggering self-scaling detection  
    - Stop custom pin SetSize self-scaling detection from false-positiving on pooled pins that switch between fixed icon sizes (such as OneForAll landmarks cycling between 34x34 dungeon and 14x14 continent flight pins)  
    - Tighten SetScale self-scaling detection to require matching updates across two zoom levels on the same map  
- v1.10.64  
- Exclude pooled MapUtils pins and self-scaling addons from custom pin rescaling  
    - Register MapUtils world map pool pins (towns, library books, docks, etc.) and D4GuildMap pins as own canvas frames so they no longer drift sideways while zooming  
    - Automatically detect and leave untouched third-party pins that already scale themselves from the live canvas scale (such as AzerothCompendium)  
- Scale third-party custom map pins generically during SmoothZoom  
    - Automatically detect and rescale custom third-party world map pins (such as OneForAll - Forever, Leatrix Maps, and external pin containers) so they stay properly sized when zooming in with taint-free SmoothZoom on WoW Forever  
    - Preserve exact pin positions and anchors across zooms, zone switches, and addon refreshes without modifying foreign frames  
    - Exclude MapUtils overlays/pins, full-canvas overlays, large map tiles, and invisible hitbox frames from custom pin rescaling  
- Add Ruins of Lordaeron dungeon route and update D4Lib helpers  
    - Add the Ruins of Lordaeron Full Run dungeon route (entrance, all 7 bosses, and all 5 Crest of Lordaeron spawns)  
    - Include Retail alongside WoW Forever in protected guild invite detection  
    - Fix slider label formatting when the label contains literal percent signs  
- Fix misplaced extended town pin coordinates and Classic Silverwind Refuge faction  
    - Move Ghost Walker Post in Desolace to its actual position (55.0, 55.0) across Classic Era, Forever, TBC, and Wrath  
    - Fix misplaced Maestra's Post and Silverwind Refuge pins in Ashenvale and mark pre-Cataclysm Silverwind Refuge as Alliance  
    - Move Odesyus' Landing on Azuremyst Isle onto the outpost instead of the ocean across TBC, Wrath, Cataclysm, and Mists  
