# MapUtils by D4KiR

## [v1.10.53](https://github.com/d4kir92/MapUtils/tree/v1.10.53) (2026-12-15)
[Full Changelog](https://github.com/d4kir92/MapUtils/compare/v1.10.52...v1.10.53) [Previous Releases](https://github.com/d4kir92/MapUtils/releases)

- v1.10.53  
- Remove baked-in continent and sea text from Forever world maps  
    - Replace the 17 text-bearing Azeroth, Kalimdor, and Eastern Kingdoms tiles on WoW Forever with textless DXT1 BLP2 tiles preserving untouched original blocks across all 9 mipmaps  
    - Apply the textless tiles in both One Map and Blizzard's native Zones map view without tainting WorldMapFrame  
    - Keep the custom worldart tiles restricted to WoW Forever in the flavor pkgmeta files  
