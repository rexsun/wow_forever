# MapUtils by D4KiR

## [v1.10.110](https://github.com/d4kir92/MapUtils/tree/v1.10.110) (2027-01-01)
[Full Changelog](https://github.com/d4kir92/MapUtils/compare/v1.10.109...v1.10.110) [Previous Releases](https://github.com/d4kir92/MapUtils/releases)

- v1.10.110  
- fixes  
    - Fixed secret-value comparison ordering before `IsSecret()` checks in discovery areas, map menu, map search, party widgets, and `SidePanelToggle` layout  
    - Fixed 3D map style fallback in `zonedetail.lua` to revert to `MIXED` when `MapUtils_3D` is disabled or missing  
    - Fixed parchment bleed-through during 3D-to-minimap terrain crossfades and enabled coarse/LOD terrain tiles when `MIX3D` uses terrain at far zoom  
    - Hardened `SetMap3DMediaPath` (flush cached tiles) and `AddMap3DBlock` (deduplicate by block ID)  
    - Updated `LID_MAPSTYLERELIEFDESC` wording across all 11 locales to reference `MapUtils_3D`  
- Fix RareAlert secret string comparison and switch MapUtils\_3D fallback link to GitHub  
