# Handoff: KU5P Slowdown Regression (`ASTEROI9`, `RIDGERAC`, `OUTRUN63`)

## Repair status

The 125 GB USB card was last verified with image `f4ed8ae2`. The owner confirmed that Asteroid 9 works on the board. The newer [local image](build/development.img) keeps the same `0365efa5` bitstream and Toolbox `8e0e8657`. It changes classic Asteroids, Ridge Racer and OutRun. Physical play on this revision is pending. See the [board follow-up](GAME_SPEED.md#board-follow-up) and [release checksums](build/SHA256SUMS).

The previous compiler and renderer changes are described in [shared rendering and compiler checks](GAME_SPEED.md#shared-rendering-and-compiler-checks). The initial traces and full CPU checks did not reproduce a stall in the new math instructions. They do not rule out a board-only issue.

## Original context
- **Repo:** `/home/jm-rothberg/JMR-JS-CSS-FPGA-COMPUTER` (uncommitted working tree on top of `66c0074`)
- **Flashed bitstream:** `build/board/js_ku5p.bit` (SHA-256 `0365efa594bc86adbf90fd9a5a9a5e3c8ddcce6d3f0842bb2091c62ea1a2f3e9`, timing closed at `vm_clk = 83.333 MHz` / `raw_core = 166.667 MHz`)
- **SD card:** `build/development.img` rebuilt (`make disk && make audit` 48/48 PASS) and synced to physical KU5P microSD.

## Symptom on Physical KU5P Hardware
- **Too slow to use:**
  - `ASTEROI9.JSH` (Asteroids) — too slow to play
  - `RIDGERAC.JSH` (Ridge Racer) — takes minutes to start
  - `OUTRUN63.JSH` (OutRun) — slow
- **Fast (unaffected):**
  - `TANK.JSH` — fast
  - `DOOM3DFI.JSH` — fast

## What Changed Since `66c0074` (Last Known-Fast Release)
Run `git diff --stat` to see the exact list:
- **RTL:**
  - New: `rtl/engines/jmr_math64.sv` (IEEE-754 binary64 hardware `sin`/`cos`/`tan`/`asin`/`acos`/`atan`/`atan2`/`pow`/`exp`/`log`/`hypot`)
  - New: `rtl/engines/jmr_hheap.sv` (HyperRAM TypedArrays + >64-prop object spillover + >1024-elem array overflow)
  - Modified: `rtl/engines/jmr_js_vm.sv`, `rtl/engines/jmr_js_vm_exec64.sv`, `rtl/engines/jmr_js_vm_pkg.sv`, `rtl/engines/jmr_value.sv`
- **Compiler / Runtime:**
  - `functional_model/compiler.py`: removed `game_math.js` polyfill injection; compiles `Math.sin/cos/tan/asin/acos/atan/atan2/pow/exp/log/hypot` to `CALL_NATIVE` (IDs `71..81`); added `try`/`catch`/`finally` (`OP_TRY_PUSH`/`OP_TRY_POP`/`OP_THROW`); `new Array(...)` & TypedArrays -> `CALL_NATIVE`
  - `functional_model/game_source.py`: disabled `KUBUF.JS` TypedArray rewrite (`packed = None`)
  - `functional_model/bytecode.py`, `functional_model/jsb_format.py`, `hardware_model/js_vm.py`
  - Recompiled `.JSH` files in `storage/`

## Already Verified
- Standalone `jmr_math64.sv` (`sim/tb_math64.cpp`) passes all 12 ops at binary64 precision (`sin`/`cos` max 127 cyc, `hypot` max 136 cyc, `atan2` max 294 cyc).
- A tiny `for (i=0; i<20; i++) out += Math.sin(i*0.1)` test on `sim/sim_build_synth/jmr_js_sim_server` completes in <1,000 clocks with exact IEEE-754 result.
- Bytecode check confirms `ASTEROI9.JSH`, `RIDGERAC.JSH`, `OUTRUN63.JSH`, and `DOOM3DFI.JSH` all emit `CALL_NATIVE` for `Math.sin(71)` / `Math.cos(72)` (and `ASTEROI9` uses `Math.hypot(81)`). `TANK.JSH` uses no `Math.sin`/`Math.cos`.

## Primary Suspects to Investigate First
1. **HyperRAM spillover / GC / `vobj_hspill` / `hh_has_ref_q` in `rtl/engines/jmr_js_vm.sv`:**
   - `vobj_hspill` BRAM (~lines 2918–2926) is cleared on free, not explicitly cleared on program load, and checked on property misses (`S_HEAP_LOOKUP` -> `S_V64_HHEAP`).
   - `!hh_has_ref_q` gates GC (`S_V64_GC_CLEAR` / `S_V64_GC_SWEEP_*`); if `hh_has_ref_q` ever flips to `1`, on-chip GC is bypassed and allocations overflow into slow HyperRAM (`S_V64_HHEAP`).
2. **`jmr_math64.sv` / `S_V64_MATH` edge-case input stall:**
   - Check whether specific inputs from `RIDGERAC`/`OUTRUN63`/`ASTEROI9` (e.g. `0.0`, negative angles, small/large magnitudes, subnormals, or back-to-back calls) cause excessive cycles or wrong values in `jmr_math64.sv`.
3. **Verilator profiling (`sim/sim_build_synth/jmr_js_sim_server`):**
   - Boot a slow game (`LOAD "RIDGERAC.HTML"` + `RUN` or `JSHLOAD` after `TOOLBOX.ROM` is loaded) and sample `VMSTAT?` / `IPTRACE` to see the exact RTL state (`S_V64_HHEAP`, `S_V64_MATH`, `S_V64_GC_*`, etc.) burning cycles.
   - Note: `TICKN <n>` runs `n * 1000` clocks (not `n`).
