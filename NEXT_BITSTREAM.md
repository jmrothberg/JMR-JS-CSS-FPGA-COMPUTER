# KU5P build and board checks for `/800png`

The matched build is on [main](build/). Physical acceptance is pending. Cold-boot the new disk with its matching bitstream before signing off on gameplay, sound and return to Finder.

## Build requirements

1. **Fit-check 2,048 native names.** Widen property, string and color indexes throughout the compiler, image loader, model and RTL. An index needs 11 bits. A count must also represent 2,048. Track the separate 61,440-byte string budget. Keep existing programs and the resident Toolbox compatible.
2. **Reuse temporary HUD text automatically.** A larger table alone delays exhaustion. Reclaim temporary strings or use managed text behind ordinary concatenation and number formatting. Preserve strings held in variables, arrays, objects and property keys. Require no special game code.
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
