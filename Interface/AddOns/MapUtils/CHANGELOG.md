# MapUtils by D4KiR

## [v1.10.6](https://github.com/d4kir92/MapUtils/tree/v1.10.6) (2026-12-05)
[Full Changelog](https://github.com/d4kir92/MapUtils/compare/v1.10.5...v1.10.6) [Previous Releases](https://github.com/d4kir92/MapUtils/releases)

- v1.10.6  
- Speed up post-blackout catch-up and trim moving rescan retries  
    - Bypassed fastSpin and noisyStep damping on the first recovery solve after a rescan or >0.8s gap (n >= 4, rms <= 1.2px) and kept the solved camera position on clean n >= 5 damped solves in shared/InstanceMap/instance\_pos.lua (v17) so the pin catches up immediately after staircase pitch-down gaps  
    - Skipped redundant burstCount == 3 solve attempts during confirmed moving rescans so the tracker waits one frame for 4 observations instead of logging n=3 rejects  
- Keep dungeon player pin visible and fix rescan recovery during camera whips  
    - Kept the local dungeon player pin visible at its last confirmed position in shared/InstanceMap/instance\_pos.lua (v16) instead of hiding after 5s or reject bursts, while pausing extrapolation, hiding the moving pointer after 1.5s, and keeping the 5s freshness limit on group broadcasts  
    - Prevented entering nap mode while camera pose is unlocked (ST.camOn == false) and blocked n < 4 rescan solves from hijacking a confirmed position  
    - Fixed camera-whip OOB and jump rejection spirals by spreading PrioritizeNear anchors across distance, elevation, and azimuth, applying a gentle position prior in 5/6-DOF global restarts (with a free n >= 5 teleport fallback), flushing ST.obs after 4 rescan rejects, and alternating fast 48-read wraps with full-pool scans  
    - Updated /maputils instmon status text in debug.lua to display SHOWN (HOLDING ...) when holding the last confirmed position  
- Fix staircase pitch-down tracking jitter and slow rescan blackout  
    - Prioritized lower-screen top-edge-safe anchors in ChooseVisible so active rotations stay unclamped deeper into negative camera pitch on stairs  
    - Added directional low-elevation 360-degree rescan ordering (core.BuildRescanList with 48-read wrap) and elevation-sorted PrioritizeNear in shared/InstanceMap/instance\_pos.lua (v15) to reacquire within ~0.15s instead of scanning all 239 anchors  
    - Applied tight moving observation age limits (0.18s max, 0.095s fresh window) during rescan recovery and flushed ST.obs on sudden GetCameraZoom collision snaps (> 1.2 yd)  
    - Damped high-RMS stair/pitch steps (rms > 0.55 and dist > 2 yd) and skipped noisy solves (rms > 0.70) from the heading trail to prevent zig-zagging and pointer whips  
- Stabilize dungeon player arrow heading and velocity smoothing  
    - Replaced 40ms finite-difference heading in shared/InstanceMap/instance\_pos.lua (v14) with a trailing displacement chord and adaptive shortest-angle filter to eliminate straight-run arrow wobble while keeping corner and circle turns responsive  
    - Switched moving position and velocity smoothing to dt-scaled time constants, lowered extrapolation cap to 0.12s, and required n >= 4 for teleport strikes  
    - Preserved anchor round-robin state when ChooseVisible selects the same anchor set and triggered reselection on camera angle changes instead of every 0.35s  
    - Added shortest-angle deadband check in ApplyPortraitPin and live heading readout to /maputils instmon in debug.lua  
- Polish circle-running smoothness and observation window in 3D PnP locator  
    - Cap PnP solves to the newest 6 observations within a 95 ms window to prevent stale-anchor RMS spikes during continuous turns (shared/InstanceMap/instance\_pos.lua VERSION 13)  
    - Relax fast-spin damping threshold during clean turns, keep updating movement velocity/heading during spins, and select two nearest anchors for stronger depth parallax  
- Add AreaPOI anchors for 360-degree PnP coverage and fix spin-prior loop  
    - Expand shared/InstanceMap/instance\_pos\_data.lua from 44 TaxiNodes to 71 Forever TaxiNodes plus 200 EK/Kalimdor AreaPOIs (from build 1.60.1.71309) to eliminate directional blind spots in dungeons  
    - Support both TaxiNode and AreaPOI super-tracked pins keyed by pin kind + ID with 16-sector interleaved scanning in shared/InstanceMap/instance\_pos.lua (VERSION 12)  
    - Lower n >= 5 continuity prior weight and gate fast-spin damping on actual camera rotation so walking no longer stalls behind the player position  
    - Show T/P anchor prefixes in the /maputils instmon live monitor (debug.lua)  
- Stabilize 3D PnP dungeon locator and add live diagnostic monitor  
    - Add /maputils instmon live diagnostic monitor window and lightweight counters/event log (debug.lua, settings.lua, shared/InstanceMap/instance\_pos.lua)  
    - Stabilize 3D PnP solver (VERSION 11): add 7-DOF camera pitch-rate (wpitch) compensation for n >= 5, speed/dt-scaled continuity prior, fast-spin damping and per-step cap to eliminate walking wobble  
    - Add dungeon art-bounds out-of-bounds rejection, coherent teleport strike validation, rescan reject reset, and POS\_MAX\_AGE = 5.0s so the arrow no longer jumps out of the dungeon or vanishes during camera turns  
- Restore dungeon position using 3D PnP on navigation frame projection  
    - Replace the restricted C\_Navigation.GetDistance trilaterator in shared/InstanceMap/instance\_pos.lua (VERSION 9, ENABLED = true) with a 1-frame-pipelined 3D PnP solver using C\_Navigation.GetFrame():GetCenter(), cameraFov, and GetCameraZoom()  
    - Add camera rotation-rate compensation (wyaw), frustum-based anchor selection, leave-one-out outlier rejection, FOV auto-calibration fallback, and low-CPU nap mode  
    - Add /maputils insttest async API probe window in debug.lua and settings.lua for live diagnostics  
