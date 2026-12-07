# MapUtils by D4KiR

## [v1.10.14](https://github.com/d4kir92/MapUtils/tree/v1.10.14) (2026-12-07)
[Full Changelog](https://github.com/d4kir92/MapUtils/compare/v1.10.13...v1.10.14) [Previous Releases](https://github.com/d4kir92/MapUtils/releases)

- v1.10.14  
- Fix Forever dungeon quest tags and multi-dungeon pre-quest chains  
    - Follow full quest prerequisite graphs (allOf, oneOf, breadcrumbFor, nextQuest) filtered by player faction, race, and class when detecting dungeon/raid pre-quests and Shift chain previews  
    - List all distinct downstream dungeon and raid names on multi-instance pre-quests (such as Forlorn Gardens for Maraudon and Razorfen Downs) and on dungeon quests leading to another dungeon  
    - Add 102 missing Forever dungeon/raid tags, 101 instance area IDs, and 8 Forever UBRS dungeon tag updates in data/forever/questgivers.lua (Blackmaw Hold, Alcaz Prison, Krol'dok Stronghold, The Drowned City, Maraudon/RFD Shen'dralas chain, In Demand, Horde Paladin Charger, Libram of Binding, T0.5 variants)  
