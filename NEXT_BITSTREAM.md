# KU5P build and board checks for `/800png`

The matched build is on [main](build/). Physical acceptance is pending. Cold-boot the new disk with its matching bitstream before signing off on gameplay, sound and return to Finder.

## Compatibility changes

- Both script modes store binary32 values in two HyperRAM words. The host compiler rounds to nearest, ties to even.
- The exporter maps literal PNG paths to sheet indexes before compilation and preview. An unknown PNG reports its source line. A single named 2D context receives the missing session defaults. Existing explicit settings take precedence.
- The compiler uses the sprite dimensions supplied by the VM for image readiness and natural size.
- Ordinary arrays use an 8-bit length and a 256-word row after promotion. Index 254 is the last valid element. Eligible larger push/pop lists use 32-element pages. The object limit remains 32 fields.

Physical acceptance is pending. Run `.venv/bin/python tests/check_compat.py` after `make sim` to check the model and RTL together.

## Complete build checklist from the 24-game replay

1. **Let games store lists of decimal numbers in `Float32Array`.** Both the compiler from release 9f92143 and the copy bundled with Agent_learning reject this constructor in versioned scripts. The ordinary script in Particle Fireworks instead received an object and faulted writing index 32 of its Float32 buffer on the first Space press. Bring any existing implementation into both tools first. Test a list longer than 32 entries by writing `-1.25` and reading it back. Also check Float32 rounding and that new entries start at zero. Replay Fireworks through launch and a sustained burst. Update the capability manifest after both script modes, the KU5P model, and the board agree on indexed reads and writes.
2. **Let games ask if a sprite is ready and how big it is.** Serve `width`, `height`, `naturalWidth`, `naturalHeight` and `complete` from the existing sprite-sheet entry. Start in the compiler and Toolbox, since the sheet already carries the dimensions. If runtime-handle reads need an RTL change, use the VM's existing sprite-dimension table. Across recent attempts, 14 of the 24 titles hit these checks. Test both embedded images and card sprites in Chrome and on KU5P. Check a missing sprite as well as a loaded one.
3. **Support longer ordinary lists.** Mobile Snake and Pac-Man hit the 128-element ordinary-array limit. Check how the compiler represents indexed collections, then extend array storage where needed. Test indexed reads, `push`, truncation, and retained references. Measure memory and frame time before choosing a larger capacity.

### Compiler and memory updates

- Direct calls to named functions pass overflow arguments in a per-call array. Fixed records accessed only by known field names can use indexed storage. Dense loops can split a list into pages and store uniform records in the separate array pool. Dynamic and escaping objects still use the native 32-field, 960-object heap.
- The exporter wraps literal About text to the Toolbox font widths and reports overflow before launch. The dialog displays one title and five body lines.
- Host-built titles have 16 MiB for full-size artwork. The new bitstream moves runtime art away from Finder and the JavaScript heap.

Run `.venv/bin/python tests/check_game_layout.py` and `.venv/bin/python tests/check_art_bank.py` after `make sim`.

### Previously observed limits

Retest these with the three fixes above. Change the hardware capacity if the same failure survives the software checks.

| Limit | Recorded example | First action |
| --- | --- | --- |
| 32 named fields on one object | Fighter Showcase faulted on `isJump` | Check compiler layout for named fields separately from indexed lists. |
| 960 live objects | Roguelike Dungeon hit 961 | Check object lifetimes and reuse through play and restart. |
| 16 parameters per call | Checkers and Super Mario 64 tried to pass 17 | Handle call layout in the compiler. |
| About text uses a 128-entry resident list | Ridge Racer and Street Fighter hit the limit | Keep About text compact in the Toolbox and report overflow before launch. |
| About 6.86 MB for packed art | One Fighter Showcase attempt needed 8.52 MB | Repack shared sheets and remove unused atlas space. |

The host model's instruction watchdog also stopped several runs. Record those as unverified and replay the same build on the board to measure its frame time.

### Compiler and exporter work

Bind supplied sprite paths to the same atlas entry in Chrome and on KU5P. Across recent attempts, 17 of the 24 titles had missing or invalid card-sprite bindings. Give unknown paths a line-specific diagnostic. Set up the selected script mode and resident session when the source is unambiguous. Check ordinary object enumeration, loops, and nested functions in the compiler against the failing games. Keep these target details out of the default game prompt.

The published name capacity is already 2,048. All 24 saved builds fit at link time, with a maximum of 1,159 names. Use the capacity checks below to verify the release and distinguish long-session string growth from static name count.

## Build requirements

1. **Verify the published 2,048-name capacity.** Check the 11-bit property, string and color indexes throughout the compiler, image loader, model and RTL. Check that counts can represent 2,048. Track the separate 61,440-byte string budget. Keep existing programs and the resident Toolbox compatible.
2. **Verify temporary HUD text reuse.** Exercise ordinary concatenation and number formatting through a sustained run. Check that strings held in variables, arrays, objects and property keys still read back exactly.
3. **Move capacity handling into the tools.** Report the failing resource, usage, limit and location on failure. Distinguish name entries from bytes, object fields and local slots. Handle local spills in the compiler. Send only the relevant diagnostic to the coding model on repair.

## Agent_learning handoff

- Bundle the matching compiler, model, Toolbox, guide and limits in Agent_learning for Mac and Linux. Keep both checkouts independent. Compare the compiled program from the harness with the one installed by F8 or the disk builder.
- Plan with the game request, playable rows 22–599, art and observable controls. Give the coder one starter on the first build, the selected game-class example and only relevant API guidance. Keep capacity tables and HUD workarounds out of the default prompt. Check the actual messages for a simple keyboard game and a pointer game.
- Keep Chrome-only previews available after rejection. Preserve the last good board package. Distinguish verified startup from gameplay warnings. A missing probe value or a failed control check needs a replay before claiming the game works.

## Capacity and compatibility review before routing

1. Keep [`make verify-name-capacity`](tests/check_name_capacity.py) as a smoke test. It crosses 1,024 names and creates strings for 128 frames. Add model and RTL cases for the last valid index, 2,048 entries, one entry too many and the independent byte boundary. Verify lookups across index 1,023/1,024 without aliasing.
2. Generate more than 2,048 distinct temporary HUD values and more than 61,440 cumulative bytes with a small live set. Check exact retained text, changing score and timer, property lookups and restart. Separately exceed each live limit and require a clear failure without corruption.
3. Replay an unchanged saved game that hit the name limit with its original controls. Check movement against idle, key release, a visible outcome and restart. Keep a previously passing game as a regression case. Handle incomplete model replies, unmatched edits and faulty probes in the harness.

## Release

Route one candidate and check timing. Publish the matched RTL, bitstream, disk, checksums and capability manifest together with the corresponding Agent_learning runtime. Keep physical acceptance pending until the KU5P cold-boots the matched disk, launches the same transferred export, responds to its controls, updates the HUD, plays sound and returns to Finder.
