# Next KU5P bitstream for `/800png`

## Next bitstream work

1. Fit-check **2,048 native names**. Widen the RTL indexes and lookups for properties, strings, and colors. Keep the compiler, image loader, and hardware model on the same limits.
2. **Keep score, timer, and HUD text running through sustained play.** Verify that new strings leave retained strings valid. If the table still fills during ordinary play, route temporary HUD text through managed text or add reusable native text storage.
3. **Sync Agent_learning to the candidate.** Update the bundled compiler, model, and `/800png` guide together. Put exact capacity diagnostics in the tools and remove prompt workarounds that the candidate makes unnecessary.

## Capacity and compatibility review before routing

1. Run [`make verify-name-capacity`](tests/check_name_capacity.py). It loads more than 1,024 names and verifies 128 frames that create new strings.
2. Replay a saved `/800png` game that exceeded the name limit with its original controls. Exercise sustained HUD updates and restart. Verify that the harness produces an export only after its checks pass.
3. Route the combined candidate and check timing. On the physical board, boot the matched disk, transfer and start the game, then replay the same controls and exercise the HUD, sound, and return to Finder. Publish the matched `.bit`, disk, checksums, and capability manifest once those checks pass.
