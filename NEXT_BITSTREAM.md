# Rev C KU5P game support and acceptance

The current 800 × 600 game update is packaged at [`e6ef3df`](https://github.com/jmrothberg/JMR-JS-CSS-FPGA-COMPUTER/commit/e6ef3df). It keeps the 1,024-entry name table. Use [P800.md](P800.md) for the supported syntax and [the feature list](JAVASCRIPT_ADDITIONS.md) for a quick reference.

- Recompile games through F8 Host file or `make disk` for packed buffers, versioned collections, formatting, input and drawing helpers. The standalone compiler accepts lowered buffers and reports `LOWERJS` for raw constructors.
- The new FPGA image distinguishes left and right modifiers, blends palette spans and handles looping PCM with position readback. `toolbox(25,0,2,0)` returns `0x4d454432` on this media revision.
- The board is unflashed by this update. Hardware acceptance remains open. The previous matched files are in Git at `36553f7`.

## Release results

| Check | Result |
|---|---|
| Imported games | All six HTML and ARTX pairs match Agent_learning at `01ae775`. The bundled harness produced the same compiled programs as the disk, and the model ran the opening frames. |
| Compiler and VM | Ordinary and versioned maps, collections, methods, input and formatting passed in the model and Verilated CPU. The standalone compiler compiled the lowered grid and rejected the raw constructors. |
| Graphics and audio | Chrome and the model agreed on palette pixels. RTL passed menu clipping, blend, texture, gradient, looping and I2S checks. |
| Disk and interfaces | 48 executable files, 45 resident clients, Toolbox `584053bb`. Display, game copy, live replacement, simulated JTAG storage and both HyperRAM model tests passed. |
| Rev C implementation | Vivado 2026.1 met routed setup and hold timing with zero routing errors. [Board report](board/KU5P.md#ku5p-board-build) |
| Physical board | Pending cold boot, HDMI, input, card transfer, gameplay, save/reopen and audio. The clock-domain findings remain open. |

## Current release regression checklist

| Feature | Acceptance |
|---|---|
| Packed Uint8Array in ordinary game scripts | Verify zero initialization and reads and writes across index 32, index 128, and beyond. Exercise a room map or voxel grid through F8 and the supported on-device compilation workflow. |
| Int16Array and Uint16Array | Verify signed and unsigned values, byte order, lane and page boundaries, zero initialization, conversion on writes, and bounds behavior. Exercise a search queue or 3D coordinate table. |
| User-defined methods and versioned collections | Verify the receiver, method lookup, arguments, and returned value. Exercise array spread, slice, splice, and shift across sparse pages, including omitted arguments. |
| Keyboard and pointer input | Cover held keys, releases, left and right modifiers, keyCode, code, repeat, location, and frame-clock timeStamp. Verify pointer capture outside the canvas, release, double-click, and Finder menus. |
| Canvas and number formatting | Verify radial and linear gradients, blend modes, clipping, overlap, and save/restore. Check precision, carry, negative values, and grouped scores. |
| Card-backed audio | Verify playback, pause, seek, restart, position readback, loop wrap, and four overlapping voices with existing PCM clips. |

## Next bitstream work

1. **Expand the native name table beyond 1,024 entries.** Increase usable entries and preserve headroom for strings created during play. Update name-index widths, property and string lookups, hashes, byte offsets and lengths, color lookup, and the image loader. Audit the separate 61,440-byte store and diagnose overflow. Run [`make verify-name-capacity`](tests/check_name_capacity.py) on the FPGA build computer against the expanded compiler and RTL, then run a representative /800png title above the old limit on the board.
2. **Card-backed video remains deferred.** If scheduled, define the card format and test playback, pause, completion, errors, skip back into play, and sustained storage and display behavior.

## Capacity and compatibility review before routing

Use the largest representative builds the harness already produced, including a textured corridor game and either a voxel or multi-room game. Measure startup and sustained play. For each resource, record peak usage, release capacity, and whether the release increases the cap or reports it early enough for the coding agent to recover.

| Area | Current boundary | Release check |
|---|---|---|
| Names and strings | 1,024 entries shared by identifiers, keys, literals, and dynamic strings, plus a separate 61,440-byte store. Managed text has a 20 KiB flattening window. | Select a target from measured large titles and runtime headroom. Check old and new index boundaries, high-index property and color lookup, retained strings, runtime allocation, and a clear failure at the new ceiling. The acceptance test loads more than 1,024 static names, then checks 128 frames that each create a new string and still read the original strings. Run a longer score and HUD session to measure churn and decide whether managed text or safe reclamation is needed. |
| Program and compiler | 49,152 application words include metadata, with a separate 8,192-word Toolbox. There are separate 1,024-slot limits for constants and globals, 16 classes and 16 methods per class. The standalone compiler has a 65,536-byte source window and smaller token and scratch resources. | Report each resource separately in host compilation. Test an oversized HTML file through F8 host compilation, exercise the on-device boundary and its diagnostic, and verify the resident Toolbox and existing disk titles with the same program format. |
| Variables, calls, and closures | 16 parameters and 16 fast local slots with host spills, a 1,024-value evaluation stack, 128 call frames, and 384 live environments. | Test a large drawing function that spills, a closure captured across frames, and a bounded recursive call. Check that unsupported cases produce a source-located message and preserve the previous accepted build. |
| Objects, arrays, and HyperRAM | Ordinary objects have 32 properties. Ordinary arrays can grow to 128 elements. Native live pools include 960 objects, 1,536 short arrays, and 128 promoted arrays. Managed data and packed buffers share 32 MiB of HyperRAM and external reservations last for the program run. | Check the first index beyond each ordinary limit, packed lane/page boundaries, aliases, record keys, and repeated allocation during level transitions. Prefer fixing silent storage selection and providing managed storage before widening native structures. Qualify sustained allocation or reclamation if representative games exhaust external memory. |
| Rendering and frame time | 800 × 600 with rows 0–21 reserved for Finder. Artwork and blending use a 256-color title palette and the display persists across frames. Use the physical board to measure frame timing. | Measure the worst recurring draw frame on the board with textured walls, sprite scaling, transparency, and animation. Check input latency, HUD readability, and Finder recovery. Exercise transforms and clipping across nested Canvas state. Record the usable drawing budget before expanding graphics APIs. |
| Art, sound, and card I/O | Up to 16 atlas sheets and a 6,860,800-byte art bank. WAV playback shares 65,536 cached mono samples and four clip voices. Card filenames and transfers use the project's 8.3 conventions. | Verify near-cap art packing and transparent sprites, oversized or missing assets with exact diagnostics, audio overlap and looping, JTAG F8 transfer, save/reopen, and the matched disk. Exercise browser, host mint, and device behavior with the same assets. |
| Timers and persistence | The VM has 64 timer slots and 8,192 bytes of JSON scratch. Large serialized saves can also use the string and heap budgets. | Verify that restarting or changing levels releases timers. Test checkpoint save and restore close to the JSON limit, report the failing resource on overflow, and verify that the previous save remains readable. |
| Language, input, and browser parity | Ordinary and versioned scripts expose different JavaScript features. The Chrome preview can run code that exceeds the board's budgets. | Track supported syntax and API behavior across host compiler, device workflow, model, RTL, and Chrome. Exercise held keys, pointer capture, timing, game restart, and menu ownership. Keep a Chrome-only preview available for player review when a build is rejected. Require the board and gameplay gates for the gallery. |

Recent /800png builds already hit the name-entry limit and the 32-property limit. Check those first. Replay player-visible control and recovery failures in the game harness.

## Local models

The opening prompt gives the screen layout, input conventions and storage limits. Agent_learning keeps its own compiler, preview and guide. Load the example for the selected game class and include extra API details only when the game needs them. Use the actual compile diagnostic for repairs.

### Preflight and diagnostics

1. **Release capabilities.** Use [the current capability manifest](build/capabilities.json) as the baseline. Refresh it from the matched compiler, Toolbox, and RTL when a release changes. Use the same contract for harness preflight, game guidance, and release tests.
2. **Source locations and resource counts for native failures.** Map a faulting instruction back to the HTML/JavaScript line and report the relevant allocation, property key, or limit. Use the same diagnostic in the preview, F8 host compilation, and device workflow where available. Report remaining capacity on successful builds so the harness can catch games that fit at startup and grow past a limit during play.
3. **Reclaim discarded external buffers when evidence warrants it.** The current external allocator reclaims reservations at program exit. If long-running worlds or editors exhaust memory even after reusing buffers, add a conformance case for repeated allocation and release before changing the allocator.

## Release and board acceptance

1. Record the source commit and the currently installed bitstream and disk identities if available. Keep the old matched bitstream and disk for rollback.
2. Update the host compiler, device compiler or supported device workflow, model, RTL, and Toolbox together where the feature requires them. Record which changes only require recompiling titles or reminting the Toolbox and disk.
3. Run focused conformance cases for the new features and boundary checks. Run `make verify-name-capacity` against the expanded compiler and RTL. Run the existing targets for the VM, modern language, JavaScript games, media, display, device compiler, game copy, live replacement, and JTAG storage. Rebuild and audit the disk.
4. Review post-synthesis RAM use and timing before routing the full candidate. The current route reported +0.091 ns setup and +0.010 ns hold slack. Route the combined candidate with the Rev C KU5P Vivado flow. Verify setup and hold timing and review the existing CDC findings for audio payload transfer, HDMI reset, and pixel-domain reset. Re-run the vendor HyperRAM model where the features change memory usage or access.
5. On the actual board, verify cold boot, HDMI and Finder, keyboard and mouse, JTAG microSD transfer, and representative /800png games. Exercise packed maps, checkpoint controls, save/reopen, sound, and any video included in this release.
6. Publish the matching build/board/js_ku5p.bit, build/development.img, checksums, and a feature list with separate model, RTL, and physical-board results. Remint Toolbox and game sidecars from the same source revision.

## Sources

- [KU5P JavaScript feature checklist](JAVASCRIPT_ADDITIONS.md)
- [KU5P board specifications and verification](board/KU5P.md)
- [KU5P build targets](Makefile)
