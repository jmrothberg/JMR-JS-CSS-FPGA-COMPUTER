# KU5P build and board checks

Use the [installation guide](README.md) and the [matching file hashes](build/SHA256SUMS). Physical acceptance is pending.

## JavaScript hardware

The KU5P remains a **pure JavaScript-native CPU** (zero soft RISC-V/ARM/MicroBlaze processors) executing NaN-boxed Value64 bytecode directly in silicon at **83.33 MHz `vm_clk` / 166.67 MHz `raw_core`** (routed slack **WNS = +0.041 ns**, **WHS = +0.010 ns**, 0 DRC / 0 routing errors; CLB LUTs 67.15%, FFs 11.41%, BRAM 91.04%, URAM 98.44%, DSP48E2 7.84%):

- **`jmr_math64`** executes binary64 `sqrt`, `sin`, `cos`, `tan`, `asin`, `acos`, `atan`, `atan2`, `exp`, `log`, `pow` and `hypot`. The CPU also handles `Math.trunc`, `sign`, `imul`, `clz32` and the four Number predicates. See the [complete JavaScript list](JAVASCRIPT_ADDITIONS.md#game-features).
- **`jmr_hheap`** manages 24 MiB of shared HyperRAM. Ordinary scripts can use all eight native typed arrays with views, fill and copy. It supports 512 typed descriptors, 4,096 overflow objects with up to 1,024 fields per overflow record and 4,096 overflow arrays with up to 65,535 elements each. These counts share the available space. See [allocation examples](P800_HEAP_BUILD.md).
- **Hardware `try` / `catch` / `finally` / `throw`**: Native opcodes `TRY_PUSH` (166), `TRY_POP` (167), and `THROW` (168) with a 32-entry hardware unwind stack (`vtry_sp`) that unwinds across nested JS function call frames in silicon.
- **IEEE-754 radix-4 divider**: Retained with full sticky-bit rounding and subnormal packing.

Artwork keeps its separate 16 MiB HyperRAM bank (`0x1000000..0x1FFFFFF`, 16 MiB) with zero interference with the JavaScript heap. See [`board/KU5P.md`](board/KU5P.md) for the full architecture diagram and native JavaScript table.

## Reproduce the checks

1. Run `make sim`, `.venv/bin/python tests/check_native_js_cpu.py`, `.venv/bin/python tests/check_math_dispatch.py`, `make verify-game-javascript` and `make verify-media`. Division tests include tiny operands, halfway rounding, signs, projection ratios and overflow.
2. Run `make disk` and `make audit`. The audit checks every published program against its source, disk resources, resident instructions and physical code capacity.
3. Run `.venv/bin/python tests/check_native_desktop.py`, `.venv/bin/python tests/check_game_menu.py` and `make verify-game-copy` for Finder, menu ownership, pointer coordinates and copy operations.
4. Use `make synth` for a hardware rebuild. The board script checks the clocks, placement, routing, setup, hold and design rules before it writes the bitstream.

## Physical checks

Cold-boot with the matching card. Check Finder window activation, game launch, both corners of the picture, keyboard and mouse input, audio and return to Finder. In Minecraft, mine a block, switch material, rebuild and revisit the tile. Try the driving games, a corridor game and a large sprite game. Recheck HDMI startup, external memory, input and sound across power cycles.
