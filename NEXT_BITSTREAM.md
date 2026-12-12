# KU5P build and board checks

Use the [installation guide](README.md) and the [matching file hashes](build/SHA256SUMS). Physical acceptance is pending.

## JavaScript hardware

The Value64 divider now uses the ratio of normalized significands. It seeds the leading bit and generates two quotient bits per step for 27 steps. It sends the full remainder to the existing rounding and subnormal packer. The power-of-two shortcuts, remainder operation, bytecode format and clock constraints are unchanged.

The host compiler supplies tangent and inverse trigonometry to both game script modes. It resolves simple unmodified Math aliases in ordinary scripts. Conditional expressions with decimal literals can coexist with optional chaining.

The [heap](P800_HEAP_BUILD.md) holds 1,024 elements per ordinary array and 64 fields per ordinary object. The native object pool still has 960 entries. Artwork has a separate 16 MiB bank. Draw large scenes with bounded geometry and reuse buffers to keep allocations under control.

## Reproduce the checks

1. Run `make sim`, `make verify-game-javascript` and `make verify-media`. Division tests include tiny operands, halfway rounding, signs, projection ratios and overflow.
2. Run `make disk` and `make audit`. The audit checks every published program against its source, disk resources, resident instructions and physical code capacity.
3. Run `.venv/bin/python tests/check_native_desktop.py`, `.venv/bin/python tests/check_game_menu.py` and `make verify-game-copy` for Finder, menu ownership, pointer coordinates and copy operations.
4. Use `make synth` for a hardware rebuild. The board script checks the clocks, placement, routing, setup, hold and design rules before it writes the bitstream.

## Physical checks

Cold-boot with the matching card. Check Finder window activation, game launch, both corners of the picture, keyboard and mouse input, audio and return to Finder. In Minecraft, mine a block, switch material, rebuild and revisit the tile. Try the driving games, a corridor game and a large sprite game. Recheck HDMI startup, external memory, input and sound across power cycles.
