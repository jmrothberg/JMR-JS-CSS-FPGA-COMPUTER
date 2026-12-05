# Mouse RTL verification — 2026-10-26

All 16 joystick titles/demos passed a native Verilator smoke test after the
mouse input change. Each serialized JSH contains the current HTML/art; the
RTL executes every JavaScript callback. No host JavaScript execution is used.

The sequence is boot, movement, a complete left click between frames,
simultaneous mouse/keyboard/joystick input, and right/middle-button release.
Donkey variants also click through character selection into play. Every
checkpoint has fault=0 and frame-cap=0. This establishes short input-path
coverage, not long-play stability or board timing/USB compatibility.

| Title | RTL checkpoints | Max fabric clocks in sampled frame | JSH SHA-256 prefix |
|---|---:|---:|---|
| ASTEROID | 5 | 3,093,526 | `9a4e8222fc7e` |
| BOMBFAST | 5 | 6,268,901 | `c4cbaecc11dc` |
| DNKF | 6 | 9,056,637 | `ecd13f31e20c` |
| DNKFAST | 6 | 9,056,777 | `1ed2fb71bcf3` |
| DOOMOLD | 5 | 10,698,725 | `cb22851b9cf3` |
| DOOM3DFI | 5 | 10,699,845 | `4ffd01dc01f7` |
| INVF | 5 | 4,193,578 | `70e658e3dc0a` |
| JOYDEMO | 5 | 1,141,226 | `5a1ab74a5b8e` |
| MISSILE | 5 | 1,579,692 | `f134c141677b` |
| MKBA | 5 | 2,766,640 | `c9a11f6754db` |
| MKCA | 5 | 2,797,349 | `9d344b00920a` |
| MRDOF | 5 | 31,862,854 | `82dacfc8908a` |
| PACFAST | 5 | 50,975,285 | `bc3379c68d87` |
| SNDDEMO | 5 | 1,278,846 | `51a2a46fad5d` |
| FLDF | 5 | 12,068,772 | `1d88dfab5b59` |
| 2DFANTA2 | 5 | 2,528,024 | `707f48c7a1eb` |

Additional gates:

- 24 mouse reference/RTL/compile tests pass, including quick clicks, all
  three buttons, motion coalescing, relative motion at clamped boundaries,
  coordinate conversion, visible FIFO overflow and RUN flushing.
- 18 existing Python keyboard/listener/event/canvas regressions pass.
- 5 existing RTL keyboard/listener/dispatch/analog-joystick regressions pass.
- PS/2 waveform test passes reset, BAT, device ID, F4, signed movement,
  all buttons, parity, overflow and frame/packet/absent-device recovery.
- PROG transport test passes mouse framing, prefix-valued payload bytes,
  unchanged keyboard/joystick delivery and existing telemetry.
- FAT LOAD/RUN of the staged JOYDEMO card image passes native mouse input
  (fault=0, frame-cap=0, pointer at 360,210).

Reproduce with the commands in [MOUSE.md](MOUSE.md). Full checkpoint data
and screenshots are in `build/mouse/`. The updated card is staged from the
existing card, preserving unrelated files; the installer makes a backup
before replacing the project image. No physical card or FPGA was flashed.
