# KU5P hardware and software reference

## Display and CPU

Use the [P800 game-writing instructions](../P800.md) for a full-size game, PNG sheet budgets, JavaScript options and KU5P build commands.

The drawing surface and front image each hold 480,000 indexed pixels. The rasterizer writes individual bytes to a banked BRAM canvas. At presentation, a dedicated port reads two adjacent pixels per clock into UltraRAM. A clean 256-byte block costs one scan step. Continuous display refresh uses a separate read port and a two-line buffer. Both refresh and presentation have their own storage path, leaving HyperRAM bandwidth available for JavaScript, assets and files.

The pixel clock target is 40 MHz with a 1056 × 628 total raster, positive sync and 800 × 600 active pixels (60.32 Hz). The released KU5P bitstream runs the fabric at 166.67 MHz and the JavaScript VM at 83.33 MHz.

## Legacy bytecode and native storage

- Applications have 49,152 physical code and metadata words. The boot-loaded Toolbox has a separate 8,192-word bank. A branch test executes code above word 40,960.
- Interned names and runtime string bytes share 61,440 bytes. The native array allocator can promote 128 live arrays beyond 32 elements. Each promoted array holds up to 1,024 elements. Tests also read the highest of 128 simultaneously promoted arrays and a string beyond 32 KiB. An ordinary object has 64 named property slots. The physical global table has 1,024 slots. Both variable load and store accept the full ten-bit index. The standalone compiler has additional scratch and token limits.
- The host and device compiler sources support XOR, bitwise NOT and three shifts. The hardware supports signed and unsigned right shift. The host compiler applies JavaScript equality, bitwise and shift precedence. The standard library adds `Number.isFinite`, `Number.isNaN`, `Number.isSafeInteger`, `Math.imul` and `Math.clz32`. A serialized-image regression compares application results on the Python hardware model and Verilated VM.
- Finder places Disk at the upper right and Trash at the lower right. Shared menu bars span all 800 pixels. MacWrite uses the enlarged document window. MacPaint draws and saves a 720 × 432 page in 16 colors. Its palettes follow the window size, and older 576 × 320 PNT pictures open at the upper left of the larger page.

## Game enhancements

All games use one 800 × 600 canvas and viewport 0. The shared Toolbox clips gameplay to rows 22–599 and delivers unscaled pointer positions and deltas. Background copies use the same physical coordinates. A game must fit its own saved rectangles into the available staging arena. See the [game review](../GAME_SPEED.md).

| Game on the KU5P disk | Enhancement |
|---|---|
| Donkey Kong | Two collectible hammers on the barrel stage. Mario or Luigi swings automatically for up to nine seconds. A hammer-head hit smashes a barrel for 300 points. Climbing releases the hammer. A held jump extends the leap and does not trigger another jump on landing. Press Up while overlapping a ladder to grab it, release to hold a rung, and use Down to descend. The drawn rungs meet both girders. Score and lives occupy their own strip below the girders. |
| Pac-Man | Tap a direction before an intersection to turn at its center. Reverse within a corridor at any time. The saved maze uses physical pixels so eating a dot or losing a life restores the right patch. |
| Centipede | The mushroom field, blaster band and lives display scale together. Mouse aiming tracks the enlarged field, including its edges. |
| Mr. Do! | All 26 rows fit in a 480 × 520 playfield with 20-pixel cells. Each dug cell updates the corresponding background pixels. High scores save on scene changes and game over. |
| Space Invaders | The formation, bunkers, saucer, cannon and score display scale together. Mouse movement covers the expanded firing line. The last invader starts the next-wave countdown once. |
| Asteroids | The ship, rocks and shots use the larger field while keeping their original turning radius and wraparound. |
| Missile Command | Cities and incoming missiles span the wider skyline. The crosshair and explosion centers follow the same mapping as the pointer. |
| Bomberman | The maze, bombs and flame corridors enlarge together, maintaining the original tile-based blast distances. |
| MK Big | Both players fight on an enlarged stage. The full arena blits directly from its artwork sheet. |
| MK Big CPU | The same stage treatment covers the computer opponent and ranged attacks, including ice and fire shots. |
| Field Run | The tower grid and build sidebar fill the display. Mouse placement, range outlines and path markers align with the enlarged cells. |
| Fantasy Chess | The animated board and captured-piece display scale together. Mouse selection uses the displayed square under the pointer. |
| Gauntlet | The dungeon, inventory, shop and hero selection use the area below the menu, with a single top margin. |
| Prince B | Rooms, characters, traps, hints and the health display enlarge together. The Apple II movement tables still control the prince. |
| Doom 3D | Corridors, enemies, weapon and status display share the larger view. Mouse input uses native pixels. |
| Minecraft | Mine and place textured blocks, craft, toggle flight and change the time of day. |
| Starwars | Fly through twelve gates and clear patrols. Use arrows to steer, Space to fire and R to restart. |
| Aurora | The shooter, enemies, projectiles and status display use the full game area. |
| Tank | The arena, vehicles and projectiles scale together, retaining the existing collision geometry. |
| Two Boxes / Sixteen Boxes | Both Finder graphics demos use the game viewport, including their labels. |
| Guess / Star Trek / Scott Adams adventures | The BASIC interpreter fits the original 64-column, 16-row terminal to the KU5P document window. Text, semigraphics, cursor and scrolling share the new cell dimensions. |

Ordinary barrels in this port award 300 points. Nintendo’s arcade scoring sheet lists hammer awards of 300–800 points across targets. [Nintendo arcade scoring sheet](https://gamegear.net/media/canonical/arcade/manual/dkongo__90170.pdf) · [Donkey Kong instruction booklet](https://pixelatedarcade.s3.us-east-005.dream.io/pictures/package-contents/61/Donkey-Kong-Intellivision-Instruction-Manual.pdf)

[JavaScript feature checklist](../JAVASCRIPT_ADDITIONS.md)

## Native game APIs

| Area | New native game support |
|---|---|
| Math and time | `Math.sin`, `cos`, `atan2`, `hypot` and `pow`. `performance.now()` reads the animation frame timestamp in milliseconds. |
| Ordinary and versioned scripts | Packed Uint8Array, Int16Array and Uint16Array, bulk fill, toFixed and grouped integer scores. |
| Input | Keyboard code, location, repeat and timestamp. Mouse-backed pointer events, drag capture and double click. |
| Versioned game logic | User-defined methods, array spread, slice, splice, shift, object keys and entries, object spread, destructuring in declarations and loops, stable comparator sort, array find, from, fill and flatMap, and Set add and has. |
| Canvas | Six-coefficient affine transforms, scaling, rotation, nested save and restore, alpha, stroked rectangles, ellipses and linear and radial gradients, lighter and destination-out. Transformed sprites sample the title atlas. Game drawing respects the 22-pixel menu. |
| Audio | F8 sends referenced PCM WAV files with the game. Four PCM voices with seek, pause, repeat and position readback play from 65,536 cached mono samples and mix with the existing sound channels. |
| Tank | The existing `strokeRect()` call now draws the radar border. |

Use `"use ku5p 1";` for versioned collections and methods. Use `<script data-ku5p-canvas>` for the full drawing API. A host build emits the usual native program image. The framebuffer uses the title’s 256 colors for gradients and blended pixels. [Game-writing guide](../P800.md)

The span renderer caches exact RGB matches and searches eight palette entries per clock on a miss. Equal distances select the lowest index. The host compiler routes opaque upright sprites and whole-scale HUD text to native drawing hardware. Recompile with F8 or `make disk` to update existing binaries. Run `.venv/bin/python tests/check_game_jump.py` with the Verilated simulator to replay Space through landing on the disk’s unchanged SUPERMAR export.

## Versioned JavaScript

Start an application script with `"use ku5p 1";` to select the KU5P language frontend. The host parses the source and emits ordinary JavaScript VM instructions. On the board, function calls, collections, exception propagation and drawing all execute on the FPGA JavaScript CPU. Existing disk applications keep their current compilation path. A scalar integer-loop regression checks byte-for-byte identical instructions in both language versions.

- A versioned array has a sparse tree of 32-element pages. Small arrays stay on chip. Higher indexed pages can store unsigned 32-bit integers in HyperRAM and mixed JavaScript values in the traced native heap. Shrinking removes elements, including values in partially used pages. Objects use collision chains and compare complete property names. The tests use index 32,770 and an object with more than 40 properties.
- The runtime represents concatenated text with traced references to its parts, independently of permanent literal names. Creating intermediate concatenations no longer interns every intermediate result. Strings are byte-oriented. Converting managed text into a contiguous native string uses a 20 KiB staging window and the native string table.
- Versioned code supports block-scoped `let` and `const`, checks access before initialization, reports assignment to constants, and supports explicit `throw`, `catch`, and `finally` across JavaScript function calls. A completion tracks return, throw, break and continue through protected statements. Loose equality supports primitive coercions and ordinary array conversion. The host compiler supports default parameters and arrow callbacks in the supported subset.
- Arrays support `at`, `push`, `pop`, `includes`, `map`, `filter`, `some`, `every`, `findIndex`, `slice`, `splice`, `shift` and array spread. Both frontends store packed buffers in HyperRAM. The conformance test includes three unmodified TC39 Test262 programs and separate hardware/model comparisons for strings, sparse collections, heap boundaries, callbacks and error paths.

The versioned frontend covers a subset of ECMAScript. Arbitrary prototypes, custom primitive-conversion hooks and full Unicode semantics remain limitations. The on-chip collector manages ordinary object references. External numeric and typed-array allocations currently use a per-run allocation cursor. Unreachable external reservations become available at the next program launch. These limits matter for a long-running editor that repeatedly discards large buffers.

The normal host card builder recognizes the directive in an HTML script. For on-machine compilation, first run `python -m tools.lower_ku5p source.js lowered.js`, then put the lowered script in the HTML program. The on-machine compiler reports `LOWERJS` if given an unprocessed version directive. Its token and scratch limits still apply. The host is unnecessary when running a compiled program from the card.

A callback created inside a loop can capture its iteration’s `let` binding. For example, `for (let i=0; i<3; i++) { callbacks.push(()=>i); }` creates callbacks returning 0, 1 and 2. Sibling callbacks share writes within an iteration. The host lowering emits ordinary VM closures and heap objects.

The KU5P host linker redirects application branches that would otherwise land on unconditional jumps. The Rev C disk with Toolbox ID `2ac67cbc` bypassed redundant VM dispatch at 1,271 branch sites across 31 programs, including Finder, MacWrite and MacPaint. The count describes compiled sites. Overall application speedup has not been measured.

## Board memory and input

The upper 32 MiB of the 64 MiB HyperRAM is reserved for the managed JavaScript heap. Native Toolbox operations 13, 14 and 15 read a word, update selected byte lanes and fill a word span. Each takes word offsets relative to this partition. Operations 13 and 14 accept offsets 0 through 16,777,215. Operation 14 uses mask 1 for the low byte, 2 for the high byte and 3 for both. The controller checks the entire fill span before writing. Host-minted programs load the palette and full-resolution sprites into a separate 16 MiB bank at byte offsets 16–32 MiB. The loader, raster cache and transformed image renderer use the same 24-bit byte offsets. The first 16 MiB stays separate for native storage, the Finder cache, system resources and scratch space. The standalone on-board compiler still stages artwork below the Finder cache. Use the host disk builder for larger art.

The HyperRAM clock is 41.67 MHz DDR, with the forwarded clock 7.625 ns after the controller edge and the receive clock 18.5 ns after it. Pixel, CPU and external-memory traffic use separate paths. The external-memory controller transfers 32-word aligned reads and masked eight-word writes. XSim ran the full CPU-facing port, its write buffer, read cache and prefetch buffer against the manufacturer's S80KS5122 model. The test read back sequential data, patched a word of a cached line and accessed both dies. A separate bus test exercised address bits, both register banks, byte masks and transaction timing. Simulation shortens the power-on memory-test range. The board image performs a full 64 MiB test before releasing the processor, which adds time to power-on.

## Build and verification

Use Python 3, the packages in requirements.txt and Verilator. A local virtual environment can be set up with `python3 -m venv .venv` and `.venv/bin/pip install -r requirements.txt`. Make uses this interpreter when present. Board synthesis also needs Vivado with the KU5P device installed. The card is minted from this folder's storage sources. The builder compiles the HTML and the audit recompiles every program and checks the resident instructions against TOOLBOX.ROM, TOOLBOX.LNK and SYSTEM.SYS.

```sh
make disk
make audit
make verify-vm
make verify-modern
make verify-game-copy
make verify-games
make verify-live-replace
make verify-device-compiler
make verify-display
make documents
make -C sim tb_mouse_packet_merge
make display-fit
make synth
```

Run `make gui` for the KU5P GUI. F9 switches between Python and the Verilated CPU. F10 opens the KU5P architecture monitor. The GUI uses the same development disk in both modes. The external-memory test runs with `make verify-memory MEMORY_MODEL=/path/to/s80ks5122_address37.v` and Vivado XSim.

The development disk is `build/development.img`. The document gate uses a disposable copy so its save/reopen tests cannot change the audited image. Board reports go to `build/board/`. To install this disk, write the image to the whole microSD, insert it in the single KU5P, and restart.

## KU5P board build

See the [capability manifest](../build/capabilities.json) for the source revision, routed timing, limits and file hashes. The VM supports 2,048 names, including temporary strings. The compiler releases temporary formatting after eligible direct text draws. Stored strings and property keys remain live.

The JavaScript clock rises every two fabric cycles. After two synchronization stages, a separate reset register releases the VM on its third rising edge. The VM clock remains at 83.33 MHz.

The separate clock-domain report flags the held audio payload, reset into the HDMI initialization controller, and independent reset synchronizers in the pixel domain. These findings are recorded for board qualification. Software and digital simulation cannot validate power-on behavior, HDMI link integrity or the external RAM signal margins on a particular assembly.

The audited image contains 48 executable programs, 45 linked to resident Toolbox identity `8e0e8657`. The Toolbox is loaded from that disk on boot. The bitmap transport and external-memory operations live in the FPGA. Changing software copy policy or a drawing helper requires reminting the Toolbox, relinking its clients and rebooting. Adding a new native memory operation requires matching RTL.

For another computer, extract the release package, enter `JS_KU5P` and run `shasum -a 256 -c SHA256SUMS` to verify the files. Install the Python requirements and Verilator, and run `make gui`. The archive includes the KU5P source, the matching disk and the board bitstream.
