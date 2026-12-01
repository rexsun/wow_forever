# MapUtils by D4KiR

## [v1.9.11](https://github.com/d4kir92/MapUtils/tree/v1.9.11) (2026-12-01)
[Full Changelog](https://github.com/d4kir92/MapUtils/compare/v1.9.10...v1.9.11) [Previous Releases](https://github.com/d4kir92/MapUtils/releases)

- v1.9.11  
- Cache parsed frame paths in D4:GetFrameByName  
    - Cache split frame name paths and region indices in D4:GetFrameByName to avoid repeated string parsing  
- Smooth world map and minimap transport movement  
    - Interpolate visible world map transport pins every frame between route updates for smooth movement and rotation  
    - Schedule the next transport update at segment boundaries to keep turns smooth without overshooting  
    - Double active minimap transport update rate when a vessel is visible on the minimap  
- Fix pin cache thrashing, throttle pool scans, and enhance profiler diagnostics  
    - Cache One Map static space pins per visibility key to prevent rebuilds on scope changes  
    - Skip empty table allocations in HidePinHighlight when pins have no hover textures  
    - Throttle CombatPins pool scans triggered by MarkCanvasDirty  
    - Measure Blizzard SetMapID and OnCanvasScaleChanged callbacks separately in SmoothZoom  
    - Exclude profiler layer-counting frames from Blizzard spike tracking and sample every 3 seconds  
    - Add per-state p95 frame and Lua times, active canvas pin counts, cache hit/miss stats, and top C\_AddOnProfiler addons to reports  
    - Fix hardcoded AC mem label in D4Profiler reports to use the active addon title  
- Optimize world map zooming, culling, pin caches, and login spikes  
    - Eliminate repeated guild zone pie redraws when overlapping zone pins merge  
    - Throttle Blizzard canvas scale callbacks and defer global pin sweeps during smooth zoom and map open  
    - Reduce ZoneDetail culling allocations, throttle hover highlight checks, and cache One Map rect lookups  
    - Cache canvas pin anchors, pool pin cluster nodes, and lower map-switch pin spread frame budget  
    - Cache quest giver collection per zone and avoid redundant quest log reads and zoom re-clustering  
    - Add space-level static pin caching, throttle pin outline and waypoint fade updates, and cache pin visibility keys  
    - Skip redundant quest watch resets on login when watched quests already match auto-track order  
    - Reduce transport decoding allocations and idle world map transport and zone tooltip update overhead  
