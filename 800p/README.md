# 800p for the custom A200T

This folder targets the **XC7A200T-FBG484-1 D2-A1 on the C3 motherboard**, with a 25 MHz input and a 64 MiB S80KS5122. The display is 800 × 600 at 60 Hz. The resident menu occupies the first 22 rows.

**December 17, 2026 · Installed and verified in flash.** The [31.25 MHz JavaScript application](build/board/a200t_800p.bit) passed routed timing and local checks. Recovery v1 verified CRC32 `14027144` and selected **slot A, generation 2**. Slot B retains the previous 20 MHz image (`16268f0c`). The board received a reconfiguration request. Cold boot, Finder and input checks are still pending. See [validation](VALIDATION.md).

**Mouse input.** In simulation, the pointer followed incoming positions even during a long JavaScript frame. The event queue combines excess movement, keeps click and release order and gives animation a turn after eight moves. The CPU can still spend time on game logic and redraws. **Keep the existing microSD**, including the updated Chess files. The packaged disk includes HoloChess and Bomberman. Back up personal changes before replacing a card.

## Update the FPGA over the C3 microUSB port

These steps apply to a D2-A1 with recovery v1 installed. The application is [a200t_800p.bit](build/board/a200t_800p.bit) with its matching [build manifest](build/board/a200t_800p.bit.json). The card stays in the board. The computer runs the full 800 × 600 JavaScript configuration after startup.

**Keep the first 2 MiB of boot flash intact. Never run `openFPGALoader -f`, `--write-flash`, a whole-chip erase, or the old A200T flash installer on this board.** An external programmer can bypass the recovery loader. Future application builds do not need to contain a copy of the loader.

1. Close the console GUI and stop card activity. Power off. Leave the external JTAG adapter and J3 wires disconnected. Connect C3 **CONSOLE + PROGRAM** by microUSB and keep the normal board power supply. Select **JP1 pins 2–3** for the PC console. This is the motherboard serial selector. The keyboard uses pins 1–2. Pin 1 has the square pad. Change JP1 only with power off.
2. From the extracted ZIP folder, with Python 3 and PySerial installed, run the command below. It checks the file before opening the serial port. In the full source checkout, the equivalent command is `make update-fpga` from `800p`.

   ```sh
   python3 tools/a200t_update.py update
   ```

3. When you see **Waiting for recovery**, turn the board on. If USB enumerates only with power on, power it on first and immediately start the command. The recovery loader checks the installed image and listens for the host for about three seconds. If the application has already started, power cycle while the command is waiting. Allow about two minutes for this image. Do not interrupt a transfer.
4. Wait for **Committed and verified** and **Reconfiguration requested**. An identical image reports **Already installed**. The application is persistent. Allow time for the 64 MiB RAM check and Finder. To use the keyboard and mouse again, power off, restore JP1 to **1–2**, and power on.

For a new source build, run `make synth` and `make check-bit` first. For the supplied package, the serial command works without Vivado. To supply a different approved application, append its path to that command and keep the paired `.bit.json` beside it. The port defaults to USB location `9-1` channel B. If the cable moves, set `A200T_CONSOLE_USB_PORT` to its new Linux USB location. Channel A programs the separate keyboard controller.

### Troubleshooting

- `make check-bit` checks the application and manifest locally. `python3 tools/a200t_update.py status` during startup pauses the loader and prints the installed slot, generation and CRC. Use `python3 tools/a200t_update.py boot` or power cycle to leave it. Use the project Python if the system Python lacks PySerial.
- If power drops during an upload, the last verified application remains available. Power cycle and repeat the command. If no valid image remains, recovery waits for the host indefinitely. If a valid application starts but misbehaves, upload a known working application and its paired manifest at the next power-on.
- F8 in the GUI updates **programs on the microSD** at idle Finder over the 115200-baud console. F9 selects the simulation runtime. The FPGA updater uses its own 1 Mbaud startup protocol. It does not access the microSD or the keyboard firmware.
- See [recovery engineering notes](recovery/README.md) for the fixed flash layout, host checks and maintenance boundaries.

## Programs and card

Keep your existing KU5P microSD. The hardware executes the same Value64 JavaScript bytecode directly. There is no soft general-purpose processor, browser, or host interpreter in the FPGA. The host compiler, on-card compiler, Toolbox ROM and loader format are unchanged. Keep the existing `"use ku5p 1"` directives and card identifier.

The matching image here is [build/development.img](build/development.img). It is a byte-for-byte copy of the local KU5P image, including its 50 compiled programs and card catalog. The SHA-256 is `9ba85ca2ece46e01b3a1c5135d7c2707bb37955bc22b00336f92a2b682ae9ba9`. The source checkout keeps the card files in `storage/`. Rebuilding is optional and replaces local image edits.

See [P800.md](P800.md) for authoring and [P800_HEAP_BUILD.md](P800_HEAP_BUILD.md) for the heap limits.

## Memory architecture

The 480,000-byte indexed drawing surface stays in BRAM, alongside bytecode, the VM stack and the active screen lines. The displayed image is separate. One in four 64-pixel stripes stays on chip. Scanout prefetches upcoming stripes into alternating buffers. Each remaining 64-pixel stripe uses one aligned 512-bit transfer. Scanout gets the next grant at every burst boundary. The presenter waits for the last dirty stripe to drain before signalling completion.

The VM uses two write-back caches. Neither changes JavaScript object sizes, array limits or Value64 representation.

- Objects use a directory. Each group of four 80-bit properties gets a physical row on its first write. There are 3,071 usable rows, plus row zero for untouched groups. The last lookup bypasses the directory on repeated accesses. FIFO replacement checks the full tag to handle stale directory entries.
- Arrays use a 1,024-line cache of eight 64-bit elements per line. Folding the high address bits into the index reduces conflicts for power-of-two strides.
- Both caches preserve the old value on simultaneous reads and writes. A miss writes a dirty victim before refilling. VM clock enables can pause while display and peripherals keep running. The RAM controller clears test patterns before releasing the CPU.
- Two small dirty maps alternate on presentation. Each tracks 1,875 blocks of 256 pixels. Drawing can mark the next frame while the current frame drains.

| HyperRAM 16-bit word addresses | Use |
|---|---|
| `0000000–03FFFFF` | Existing system, files, audio and workspace |
| `0400000–047FFFF` | Object slot backing, four per line |
| `0480000–057FFFF` | Array slot backing, eight per line |
| `0580000–06FFFFF` | Reserved |
| `0700000–073FFFF` | External stripes at their original pixel-pair offsets |
| `0740000–07FFFFF` | Reserved |
| `0800000–0FFFFFF` | Artwork |
| `1000000–1FFFFFF` | Existing heap and JavaScript data regions |

The build uses **62.5 MHz fabric, 31.25 MHz JavaScript, 40 MHz pixels and 50 MHz HyperRAM**. The frame clock stays at 60 Hz and the console at 115200 baud. SD starts below 400 kHz and switches to 7.8125 MHz. Working sets larger than the caches and index conflicts can still stall the CPU. The KU5P runs JavaScript at 83.33 MHz. Clock ratios alone do not predict game speed.

## Build and check

Run in this directory. The Makefile uses the local Python environment or the one in the parent project. Verilator builds the hardware simulator. Vivado with Artix-7 support builds the FPGA.

```sh
make audit
make verify-ku5p
make verify-cache verify-display verify-serial-sd verify-reports verify-numbers
make verify-native verify-game-javascript verify-vm verify-media verify-device-compiler
JMR_DMA_LATENCY=60 make verify-games
make gui
```

- `make verify-ku5p` compares the original image in the parent project. For a separate reference, use `python tests/check_ku5p_image.py /path/to/image`.
- `make verify-memory MEMORY_MODEL=/path/to/s80ks5122_address37.v` uses the corrected Infineon model and Vivado's xvlog, xelab and xsim. The vendor model is external. The simulation shortens the startup RAM sweep and tests both dies, all address bits, byte masks and simultaneous ordinary and burst traffic.
- `make disk audit` rebuilds the program image. `make synth` runs synthesis, placement, routing, design-rule and timing checks. The output on success is `build/board/a200t_800p.bit`. The implementation script stops before bitstream generation on failed timing or routing checks.

For a targeted test against the original card image, run the following with the project Python environment active. The test makes a temporary copy, boots Finder, sends key events, checks 12 frames including the 22-row menu, then returns to Finder. The reported percentage measures VM clock holds only.

```sh
JMR_CARD_IMG="$PWD/build/development.img" JMR_DMA_LATENCY=60 python3 tests/check_disk_games.py CBDNKF
```

On a cold start, allow about 30–45 seconds for configuration, the 64 MiB RAM check and Finder. Check keyboard, mouse, joystick, audio and the F8 console separately. The simulator cannot validate the physical RAM eye, board wiring or display.
