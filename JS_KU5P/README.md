# JS_KU5P

Development port of the native JavaScript computer for the Rev C XCKU5P-2FFVB676I module and its single-module motherboard. The FPGA executes Value64 JavaScript bytecode directly. Finder, MacWrite and the resident Toolbox run on that processor. The motherboard supplies the 125 MHz reference, direct CH9350 keyboard and mouse reports on AD14, microSD, 64 MiB HyperRAM and parallel RGB connection to the HDMI transmitter.

The working A200T installation is maintained in the parent project. The KU5P has its own board shell, RTL, Python models, compiler, Toolbox, storage sources and build directory. Run the commands below inside this folder.

## Display and CPU

The drawing surface and front image each hold 480,000 indexed pixels. The rasterizer writes individual bytes to a banked BRAM canvas. At presentation, a dedicated port reads two adjacent pixels per clock into UltraRAM. A clean 256-byte block costs one scan step. Continuous display refresh uses a separate read port and a two-line buffer. Both refresh and presentation have their own storage path, leaving HyperRAM bandwidth available for JavaScript, assets and files.

The pixel clock target is 40 MHz with a 1056 × 628 total raster, positive sync and 800 × 600 active pixels (60.32 Hz). Fabric and VM targets are 125 MHz and 41.67 MHz. The A200T runs at 100 MHz and 33.33 MHz. Full-chip timing and application measurements determine attainable board speed.

In Verilator the KU5P takes 241,939 fabric clocks to present a complete 800 × 600 image, 1,939 for a clean frame, and 2,067 for a single dirty block. The A200T fast presentation bench takes 307,208 clocks for 640 × 480. Separate KU5P tests check every visible pixel using simultaneous 125 MHz fabric and 40 MHz pixel clocks, sync polarity and blanking. Vivado mapped the front image alone to 15 of the device's 64 UltraRAM blocks. Its out-of-context 125 MHz timing report showed +4.711 ns setup and +0.117 ns hold slack.

An identical 85,008-instruction integer loop returned 33,221 on both Verilator CPUs. Including launch and canvas initialization, the A200T took 552,534 VM busy clocks and the KU5P took 508,180. The KU5P clears its single drawing surface once at launch. A second run at 1,000 iterations isolates the loop cost. Adding 4,000 iterations costs 268,000 VM clocks on each CPU. At the two routed clock rates, those 268,000 VM clocks take 6.432 ms on the KU5P and 8.040 ms on the A200T. Full display presentation takes 1.936 ms at 800 × 600 versus 3.072 ms at 640 × 480. These durations come from RTL clock counts.

The eight-frame application benchmark launches from Finder and feeds each device the same input sequence. At each design's clock, Space Invaders took 43.96 ms of busy VM time on KU5P and 56.15 ms on A200T. Donkey Kong took 6.42 ms and 8.13 ms. Finder with mouse movement took 1.64 ms and 2.03 ms. The KU5P used 706 more cycles in that Finder example and finished the work sooner at the higher clock. MacPaint drawing took 4.94 ms and 16.05 ms with different application instruction counts. These numbers exclude idle frame waits and external board measurements. The raw counts are in `build/games-ku5p-final.json` and `build/games-a200t.json`.

## Legacy bytecode and native storage

- Applications have 49,152 physical code and metadata words, up from 29,696. The boot-loaded Toolbox has a separate 8,192-word bank. A branch test executes code above word 40,960.
- Interned names and runtime string bytes share 61,440 bytes, up from 32,768. The native array allocator can promote 128 live arrays beyond 32 elements, up from 16. Each promoted array holds up to 128 elements. Tests also read the highest of 128 simultaneously promoted arrays and a string beyond 32 KiB. Legacy object records have 32 property slots. The physical global table has 1,024 slots. Both variable load and store accept the full ten-bit index. The standalone compiler has additional scratch and token limits.
- The host and device compiler sources support XOR, bitwise NOT and three shifts. The hardware supports signed and unsigned right shift. The host compiler applies JavaScript equality, bitwise and shift precedence. The standard library adds `Number.isFinite`, `Number.isNaN`, `Number.isSafeInteger`, `Math.imul` and `Math.clz32`. A serialized-image regression compares application results on the Python hardware model and Verilated VM.
- Finder places Disk at the upper right and Trash at the lower right. Shared menu bars span all 800 pixels. MacWrite uses the enlarged document window. MacPaint draws and saves a 720 × 432 page in 16 colors. Its palettes follow the window size, and older 576 × 320 PNT pictures open at the upper left of the larger page. Resident game sessions can use a centered 640 × 480 logical viewport. Native recovery and some existing application layouts retain legacy coordinates. The resident game-copy helper maps only the physical side of a copy to the centered game area. Off-screen caches keep their original 640-byte stride. Pac-Man records each eaten pellet in the saved maze once. When a life ends, it restores the previous ghost and player rectangles before moving them to their starting positions. Donkey Kong clears ground force when Mario starts climbing with Up.

## Versioned JavaScript

Start an application script with `"use ku5p 1";` to select the KU5P language frontend. The host parses the source and emits ordinary JavaScript VM instructions. On the board, function calls, collections, exception propagation and drawing all execute on the FPGA JavaScript CPU. Existing disk applications keep their current compilation path. A scalar integer-loop regression checks byte-for-byte identical instructions in both language versions.

- A versioned array has a sparse tree of 32-element pages. Small arrays stay on chip. Higher indexed pages can store unsigned 32-bit integers in HyperRAM and mixed JavaScript values in the traced native heap. Shrinking removes elements, including values in partially used pages. Objects use collision chains and compare complete property names. The tests use index 32,770 and an object with more than 40 properties.
- The runtime represents concatenated text with traced references to its parts, independently of permanent literal names. Creating intermediate concatenations no longer interns every intermediate result. Strings are byte-oriented. Converting managed text into a contiguous native string uses a 20 KiB staging window and the native string table.
- Versioned code supports block-scoped `let` and `const`, checks access before initialization, reports assignment to constants, and supports explicit `throw`, `catch`, and `finally` across JavaScript function calls. A completion tracks return, throw, break and continue through protected statements. Loose equality supports primitive coercions and ordinary array conversion. The host compiler supports default parameters and arrow callbacks in the supported subset.
- Arrays support `at`, `push`, `pop`, `includes`, `map`, `filter`, `some`, `every`, and `findIndex`. `Uint8Array` stores packed bytes in HyperRAM. The conformance test includes three unmodified TC39 Test262 programs and separate hardware/model comparisons for strings, sparse collections, heap boundaries, callbacks and error paths.

The versioned frontend covers a subset of ECMAScript. Per-iteration captured lexical bindings, arbitrary prototypes, custom primitive-conversion hooks and full Unicode semantics remain limitations. The on-chip collector manages ordinary object references. External numeric and typed-array allocations currently use a per-run allocation cursor. Unreachable external reservations become available at the next program launch. These limits matter for a long-running editor that repeatedly discards large buffers.

The normal host card builder recognizes the directive in an HTML script. For on-machine compilation, first run `python -m tools.lower_ku5p source.js lowered.js`, then put the lowered script in the HTML program. The on-machine compiler reports `LOWERJS` if given an unprocessed version directive. Its token and scratch limits still apply. The host is unnecessary when running a compiled program from the card.

## Board memory and input

The upper 32 MiB of the 64 MiB HyperRAM is reserved for the managed JavaScript heap. Native Toolbox operations 13, 14 and 15 read a word, update selected byte lanes and fill a word span. Each takes word offsets relative to this partition. Operations 13 and 14 accept offsets 0 through 16,777,215. Operation 14 uses mask 1 for the low byte, 2 for the high byte and 3 for both. The controller checks the entire fill span before writing. Existing assets, native application storage and the boot-loaded resources keep their lower addresses.

The HyperRAM clock is 41.67 MHz DDR, with the forwarded clock 7.625 ns after the controller edge and the receive clock 18.5 ns after it. Pixel, CPU and external-memory traffic use separate paths. The external-memory controller transfers 32-word aligned reads and masked eight-word writes. XSim ran the full CPU-facing port, its write buffer, read cache and prefetch buffer against the manufacturer's S80KS5122 model. The test read back sequential data, patched a word of a cached line and accessed both dies. A separate bus test exercised address bits, both register banks, byte masks and transaction timing. Simulation shortens the power-on memory-test range. The board image performs a full 64 MiB test before releasing the processor, which adds time to power-on.

## Build and verification

Use Python 3, the packages in requirements.txt and Verilator. A local virtual environment can be set up with `python3 -m venv .venv` and `.venv/bin/pip install -r requirements.txt`. Make uses this interpreter when present. Board synthesis also needs Vivado with the KU5P device installed. The card is minted from this folder's storage sources. The builder compiles the HTML and the audit recompiles every program and checks the resident instructions against TOOLBOX.ROM, TOOLBOX.LNK and SYSTEM.SYS.

```sh
make disk
make audit
make verify-vm
make verify-modern
make compare-cpu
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

Run `make gui` for the KU5P GUI. F9 switches between Python and the Verilated CPU. F10 opens the KU5P architecture monitor. The GUI uses the same development disk in both modes. The comparison benchmark requires a built A200T simulator in the parent checkout. The external-memory test runs with `make verify-memory MEMORY_MODEL=/path/to/s80ks5122_address37.v` and Vivado XSim.

The development disk is `build/development.img`. The document gate uses a disposable copy so its save/reopen tests cannot change the audited image. Board reports go to `build/board/`. To install this disk, write the image to the whole microSD, insert it in the single KU5P, and restart. The first KU5P image booted Finder on the board. This software update uses the same flashed bitstream.

## KU5P board build

The Rev C design completed full-chip implementation in Vivado 2026.1. Worst setup slack was +0.208 ns and worst hold slack was +0.010 ns. All 165,827 routable nets were routed. The design uses 114,008 of 216,960 LUTs, 395.5 of 480 block RAM tiles, 19 of 64 UltraRAM blocks and 127 of 1,824 DSPs. The timing report found zero unconstrained internal endpoints. The DRC report lists DSP pipelining advisories and one net without routable loads.

The separate clock-domain report flags the held audio payload, reset into the HDMI initialization controller, and independent reset synchronizers in the pixel domain. These findings are recorded for board qualification. Software and digital simulation cannot validate power-on behavior, HDMI link integrity or the external RAM signal margins on a particular assembly.

The audited image contains 41 executable programs, 38 linked to resident Toolbox identity `2ac67cbc`. The Toolbox is loaded from that disk on boot. The bitmap transport and external-memory operations live in the FPGA. Changing software copy policy or a drawing helper requires reminting the Toolbox, relinking its clients and rebooting. Adding a new native memory operation requires matching RTL.

For another computer, extract the combined candidate, enter `JS_KU5P` and run `shasum -a 256 -c SHA256SUMS` to verify the files. Install the Python requirements and Verilator, and run `make gui`. The archive includes the KU5P source, the matching disk and the board bitstream. The source and installation for the A200T live in the parent project.
