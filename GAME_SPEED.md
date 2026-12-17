# Native game review

The disk contains 25 JavaScript games, four game demos and a graphics demo. All use one 800 × 600 canvas. Finder owns the top 22 rows. The three BASIC games run inside the terminal.

## Shared rendering and compiler checks

The KU5P bitstream with SHA-256 prefix `0365efa5` executes the new math commands. The full CPU simulation exercised nested trigonometry, the hill projection formula and scaled distances. The initial game traces showed time in memory allocation, property lookup and media drawing. The sampled sections showed no stalled math instruction or HyperRAM overflow transaction. A trace covers only the inputs and frames exercised.

A single RGBA style can select the extended Canvas renderer for a whole script. The host compiler decodes up to 16 literal RGBA colors ahead of time and preserves the CSS strings for style reads. Dynamic colors use the runtime parser. That path now reuses vertices and solid paint records. Strokes and trapezoids go directly to horizontal spans. General polygons keep only active edges in the row loop and recycle intersections. The host compiler also uses direct calls for extra scopes in functions with more than 16 locals, retaining closure frames where lexical `this` or nested functions require them.

Run these checks from the project root with the Verilator server built and the project environment active.

```sh
python tests/check_math_dispatch.py
python tests/check_spill_calls.py
node tests/check_canvas_spans.cjs
python tests/check_canvas_paths.py
python tests/check_device_compiler.py --source-stages
python tests/check_game_launches.py -j 8
```

## Board follow-up

The board owner confirmed that Asteroid 9 works. Its source and program image are unchanged in this update.

- **Asteroids** had two nested saves of the drawing origin. The native canvas has one saved origin, so the HUD displaced the whole next frame by another 22 rows. The game now applies the menu offset once and clears the entire playfield on each frame. Wrapped rocks draw on both axes, including diagonal copies at corners. Start with Enter, hold Up, rotate and fire. Watch for fragments and verify that the score stays in place.
- **Ridge Racer** uses cached perspective bands. Each indexed road strip includes its curbs, pavement, tire tracks and lane paint. The game redraws the countdown panel only when its digit changes. Start with Enter, hold Up through the countdown and steer to each shoulder. Complete three laps, collecting cyan boost pads along the way.
- **OutRun** uses five steering views of one red car and four separate traffic sprites. Hold Up to start and steer left and right. The plate, lamps and wheels should stay consistent as the car turns. Space engages boost. Watch for collisions while passing traffic and for the time extension at each checkpoint.

Both racers accept arrow keys and WASD. Each visible road strip is clipped together with its source texture to stay within the native raster width. To regenerate the indexed art after changing either racer's colors or geometry, run `node tools/race_art.cjs` before building the disk. The checks below cover rendering and input. Responsiveness still needs confirmation on the physical board.

## Where the work changed

| Game | Rendering and play |
|---|---|
| [Minecraft](storage/MINDCRFT.HTML) | A horizontal grid traversal draws each vertical strip. Cached terrain heights separate solid ground from tree crowns and platforms. Editing repairs the affected column. A separate precise center ray selects the block to mine or the face to build against. |
| [Starwars](storage/STARWARS.HTML) | A fixed course and reusable shots replace per-frame sorting. A banked fighter, moving patrols and illuminated gates share the same perspective. Steering through successive gates builds a score multiplier. Four in a row can recover a shield. |
| [Doom](storage/DOOM.HTML) and [Doom 3D](storage/DOOM3DFI.HTML) | Both games depth-sort enemies and items together and clip each visible part at wall edges. Each demon and Warden has idle, attack and recoil poses. The classic game retains its original corridor surfaces. Doom 3D uses steel and furnace panels, a perspective floor and ceiling, and an open route to every enemy. |
| [Quake](storage/QUAKE.HTML) | The guard and Warden have separate idle, attack and recoil poses. Projected height uses the same depth as the walls. Adjacent visible strips share a blit, while pillars split a sprite into separate visible pieces. The floor and ceiling use one precomputed perspective backdrop. |
| [Tank](storage/TANK.HTML) | A scrolling mountain skyline follows the camera. Steering wraps continuously while direction lookups use integer indices, including when reversing. The first turn clears the obstacle near the starting position. |
| [Ridge Racer](storage/RIDGERAC.HTML) and [OutRun](storage/OUTRUN63.HTML) | Both use indexed road strips, panoramas, transparent scenery and steering poses. Ridge Racer counts laps at the finish line. OutRun checks traffic crossings between frames. |
| [Supermar](storage/SUPERMAR.HTML) and [Prince B](storage/PRINCEB.HTML) | Supermar reuses camera trigonometry. Prince B uses its room and character sheets for play, with a separate start screen. |
| [Pac-Man](storage/CBPACFAST.HTML) | Early turns wait for an open junction. Reversals stay in the same lane. Only paired tunnel mouths wrap. Indexed frames draw the player and ghosts. The compiler protects native names after a sound variable collided with `fillStyle`, hiding the menu and actors on hardware. |
| [Donkey Kong](storage/CBDNKF.HTML) | Up and Down take priority when grabbing a ladder during a jump. Hold Space for a longer jump, then release it before jumping again. Grabbing a ladder drops an active hammer. The score and lives sit below the playfield, clear of the menu. |
| [Mr. Do](storage/CBMRDOF.HTML) | All 26 rows fit between the score and lives. Each move counts cherries across the full two-by-two footprint. Eight in a row score 900 including the bonus. The high score updates on screen during play and saves between scenes or at game over. Quitting earlier can discard a new record. |
| [Aurora](storage/AURORA.HTML) and [Invaders](storage/INVF.HTML) | Aurora resets on the third miss and keeps the growing paddle inside the screen. Invaders starts the next wave after a single countdown. |
| [Asteroids](storage/ASTEROID.HTML) and [Asteroid 9](storage/ASTEROI9.HTML) | Start puts the ship in the center and no longer triggers hyperspace. Asteroid 9 wraps objects when they reach the right and bottom edges. |
| [Gauntlet](storage/GAUNT.HTML) and [MK](storage/CBMKCA.HTML) | A corner slide requires clearance at all four corners. The second fighter watches for an incoming projectile. |

[Artwork generation](tools/game_scenery.py) creates the original scenery and sprites and calls the [Doom packer](tools/pack_doom.py). To rebuild only the two Doom titles’ graphics, run `.venv/bin/python tools/pack_doom.py` with the [source sheets](resources/doom/README.md) in place. Run it from the project root with the project Python environment before rebuilding the disk if changing this artwork.

Quake uses [original monster and dungeon artwork](resources/quake/README.md). Run `.venv/bin/python tools/pack_quake.py` to rebuild the indexed sheets. The script keeps the existing item sprites, packs three lighting levels for the walls and preserves the transparent silhouette of each monster.

## Saved backgrounds

On this bitstream, the first Canvas draw waits for the previous display copy to finish. A Toolbox bulk copy can start sooner. Draw the HUD or part of it before restoring the first moving object, or a new frame can erase an actor while the display still reads the old frame.

Pac-Man snapshots the maze and restores the old actor rectangles before drawing new positions. Centipede stores the mushroom region. Field Run saves the playfield separately from the sidebar and rebuilds the path when a tower changes. Its shortest-path queue covers all 598 cells. MK Big draws the supplied arena directly because a full-screen background exceeds the staging buffer.

## Play checks

- In Doom, Doom 3D and Quake, Up/Down and W/S walk forward and backward. Left/Right turn and A/D strafe. Try holding Up, adding W and releasing Up. Movement should continue at the same pace until you release W.
- In Doom, press Enter. In Doom 3D, press Space. Hold Space to fire. Back away during the raised-claw pose to dodge. In Doom, take the blue card and defeat the Warden before approaching the green exit. In Doom 3D, clear all 14 enemies. Health packs stay available at full health.

- In Minecraft, use W/S or Up/Down to walk, A/D to strafe, Left/Right to turn, I/K or the mouse to look up and down, Space to jump, F to mine and X to build. Select materials with 1–8. E opens the pack and C opens crafting. V toggles flight, Shift descends and N changes the sky. Balanced view uses wider samples while moving and refines once when stopped. Fast and Fine lock the sampling width. The framebuffer remains 800 × 600 in every view.
- In Starwars, steer with Left and Right and hold Space to fire. Aim between the cyan posts. Orange warns of a miss. P pauses and R restarts.
- In Mr. Do, follow the lower tunnel six steps to the right and dig up through four pairs of cherries. Verify that the score reaches 900, the menu stays visible and play continues after a lost life. The reported ID 5 did not reproduce in simulation. Repeat the route on the board.
- Run `.venv/bin/python tests/check_game_scores.py` to check that a small nested helper can save a score and the installed Mr. Do and Asteroids games read it on a fresh launch. The score and launch tests use disposable copies of the image.
- Run `node tests/check_arcade_play.cjs` for input, collision, scoring, life and wave checks. The source tests use a deterministic clock and mock drawing. The compiled checks inspect the actual framebuffer.
- Run `node tests/check_minecraft.cjs` and `node tests/check_starwars.cjs` for deterministic input checks. Run `make verify-game-launches` for the compiled games in the software model. Run `make verify-games` for additional RTL simulation. [Board checks](NEXT_BITSTREAM.md) cover installation and physical acceptance.

The hardware change applies to general JavaScript division. It preserves binary64 rounding while producing two quotient bits per step. There are no game-specific hardware instructions. No frame rates or whole-game speedups have been measured. Physical play, input latency and sound still need a board check.
