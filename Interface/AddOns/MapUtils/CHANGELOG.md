# MapUtils by D4KiR

## [v1.10.54](https://github.com/d4kir92/MapUtils/tree/v1.10.54) (2026-12-16)
[Full Changelog](https://github.com/d4kir92/MapUtils/compare/v1.10.53...v1.10.54) [Previous Releases](https://github.com/d4kir92/MapUtils/releases)

- v1.10.54  
- Refresh quest objective blobs after SmoothZoom scale changes on WoW Forever  
    - Refresh active QuestBlobPinTemplate and ScenarioBlobPinTemplate pins after SmoothZoom settles or changes scale on WoW Forever so quest objective areas stay properly positioned and sized when zoomed in  
    - Guard blob refreshes against combat lockdown and defer pending refreshes until combat ends to avoid protected action errors  
- Add Darkmoon Faire map icons, schedule tooltips, and buff cooldown timer  
    - Add Darkmoon Faire icons on world map, Azeroth/One Map, and minimap at all flavor locations (Elwynn Forest & Mulgore with WoW Forever coordinate override, plus Terokkar Forest on TBC/Wrath and Darkmoon Island portals on Cata/Mists)  
    - Show active purple ring, setup gold ring, or dimmed inactive icon state with live-refreshing tooltips displaying current dates, countdowns, and next return dates at both locations even when inactive  
    - Read live C\_Calendar holiday dates when available with automatic monthly schedule fallback  
    - Track Sayge's Dark Fortune active buff and 4-hour online cooldown per character (including 8-hour rested offline reset) in the tooltip  
    - Add Darkmoon Faire module settings, pin toggle button, and localized strings across all 11 locales  
