# KU5P game speed review

**25 JavaScript games in [storage](storage/), five updated.** Estimates compare the revised source and compiler with the previous card on the same KU5P. They describe expected frame improvements from code inspection. No timings or FPS were measured. The counts below describe individual operations, not whole-game multipliers.

| Game | Expected gain | Work removed |
|---|---|---|
| [STARWARS · Canal Run](storage/STARWARS.HTML) | High with a crowded course | Reuse depth order until a prop enters or leaves. On unchanged frames the prop sort disappears. A changed list of 110 props takes at most seven merge passes instead of up to 109 bubble passes. Project each drone once per frame and skip offscreen pylons. |
| [RIDGERAC](storage/RIDGERAC.HTML) | Moderate to high once moving | Cache hills and bends in eight pages of 90 segments. Reusing a full road view avoids 182 hill sine calls plus bend calculations. New segments still need calculation. |
| [SUPERMAR · Ruins of the Six Shards](storage/SUPERMAR.HTML) | Moderate in complex scenes | Compute the camera sine and cosine once per draw. For N projected points, camera trigonometry drops from 4N + 2 calls to 2. Sprite painting and depth sorting remain. |
| [MINDCRFT](storage/MINDCRFT.HTML) | Small to moderate | Calculate vertical ray direction and slope terms once per row. Reuse heading values in movement. Voxel traversal still runs per ray. |
| [OUTRUN63 · Coast Road Racer](storage/OUTRUN63.HTML) | Small to moderate | Precompute 56 perspective divisions, road heights and widths at startup. Curvature, traffic and road polygons remain dynamic. |

Canal Run also draws the finish marker only through its own renderer. The standard gate path read missing width and height fields and sent NaN to moveTo. Run `node tests/check_canal_run.cjs` for the regression check. The hardware ID=5 cause remains open. The model passed a focused finish, win and restart check. Scripted JavaScript runs preserved gameplay state both with no input and through a full course with firing enabled. The other four games produced matching drawing commands in the scenes checked.

## Remaining games

These sources are unchanged. The gain column estimates the opportunity from the listed follow-up, not a speedup delivered by this disk.

| Game | Potential | Source review |
|---|---|---|
| 2DFANTA2 | Turn-specific | Chess search dominates CPU moves. Packed board data would need signed piece codes and identical search results. |
| ASTEROI9 | Moderate | Rock outlines use sine and cosine per vertex. Cached unit vectors need a rotation and collision alignment check. |
| ASTEROID | Low | Already uses 64 heading vectors. Keep the current wrap and collision math. |
| AURORA | Low | Already erases changed rectangles. The gem list is short and order affects overlapping catches. |
| BOMBFAST | Low | Already queues changed tiles. Keep the full redraw for maze changes. |
| CBCENTIPED | Low | Background restoration is cached. Changing deletion order could affect chain splits. |
| CBDNKF | Low | Already restores narrow bands and uses sprite blits. Preserve overlapping damage regions. |
| CBFLDF | Low | Existing pools and damage tracking avoid full redraws. Range comparisons need boundary checks before changing distance math. |
| CBMKBA | Low | Saved playfield and fighter rectangles already limit repainting. |
| CBMKCA | Low | Same playfield cache with extra projectile restoration. Keep overlap order. |
| CBMRDOF | Low | Already updates the saved field when tiles change. |
| CBPACFAST | Low | Map copies and ghost path routines already avoid repeated work. |
| DOOM | Moderate | Reuse ray directions when heading is unchanged. Preserve strip sampling, texture coordinates and depth. |
| DOOM3DFI | Uncertain | Custom angle approximations feed wall and billboard projection. Switching math implementations could change alignment. |
| GAUNT | Low | Already separates animated tiles and HUD changes from full room painting. |
| INVF | Low | Grid bounds and projectile sweeps already limit scans. Preserve collision order. |
| MISSILE | Low | Scaled distance math protects long trajectories. A shorter hypot call alone gives no speed guarantee. |
| PRINCEB | Low | Existing room patches reduce redraws. Keep animation and ledge timing intact. |
| QUAKE | Moderate | Reuse camera-space ray setup between turns. Preserve depth clipping and pickup distances. |
| TANK | Moderate | Strokes are already grouped by color. Reusing projected box corners needs near-plane clipping checks. |

## What the current bitstream changes

The 16 MiB artwork bank allows more pre-rendered graphics. It does not speed up an unchanged drawing loop. Packed integer arrays suit bounded grids. Float32Array rounds coordinates, so these edits keep the existing numeric precision. Direct RGB packing helps changing colors, while literal palettes already avoid building color strings. Temporary HUD text reuse is automatic on eligible draws. Larger records, additional arguments and About wrapping improve compatibility.

The BASIC titles GUESS, STARTREK and SCOTTADV with its five adventure data files run through TRSBASIC. P800 JavaScript changes do not compile their BASIC source. BOXES and BOXES2 are drawing demos.
