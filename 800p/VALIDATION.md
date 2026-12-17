# A200T 800p validation

The shared release disk has SHA-256 `9ba85ca2ece46e01b3a1c5135d7c2707bb37955bc22b00336f92a2b682ae9ba9`. Both board audits checked the same 50 compiled programs against Toolbox `8e0e8657`. Hardware testing of the combined disk is pending.

The earlier simulation reference was the KU5P disk with SHA-256 `9c4873b5f04a84a22841df45b8964ffc038aa979d2e5ebf5340fe1d3312e1299`. All 197 files matched, including 48 JSH programs and 45 resident clients. The Toolbox ROM identifier is `8e0e8657`.

## Pointer and animation

The owner reported that the arrow paused or jumped in Chess while Finder worked normally. The C3 receiver and original event FIFO stopped accepting samples on report 60 with the JavaScript consumer stalled. The core feeds the display pointer from accepted samples. The stalled queue also backs up the relative report buffer, which can discard motion on overflow.

The revised FIFO starts combining motion at two queued events while hovering and four while dragging. After eight movement events the dispatcher gives animation a turn. A button event already at the head still goes through. It keeps the latest position, accumulates displacement from the last committed point, and sends motion up to each button edge before the edge itself. Button events still use the ordered FIFO. A sustained flood of button transitions can still fill it. JavaScript callbacks still wait for the running code to yield.

- `make verify-reports` drives the C3 serial decoder, pointer accumulator and event FIFO in Verilator, checks input while the consumer is stalled, then checks e2 and e4 clicks, a held drag, edge clamping and final delivery.
- `make sim && ../.venv/bin/python tests/check_pointer_stall.py` checks the Verilated core's cursor after every input while a compiled JavaScript loop runs and verifies listener coordinates after it yields. A second burst checks that animation advances before the movement backlog drains and all eight press/release pairs arrive.
- On a newly built board, move across Chess while pieces redraw and select e2 then e4. Check Finder dragging and a mouse-controlled game, including held fire and release. Physical acceptance is pending.

## December 17 application

The C3 microUSB update connected to recovery v1 on the W25Q128 (JEDEC `ef4018`). The loader reported slot B, generation 1, before the transfer. It checked all 6,586,368 padded bytes by CRC32 (`14027144`), committed slot A as generation 2 and requested reconfiguration. This verifies flash contents and slot selection. Cold boot and Finder operation still need observation.

Vivado 2026.1 routed all 176,606 routable nets for the XC7A200T-FBG484-1. The [timing report](build/board/timing.rpt) gives +0.055 ns setup, +0.018 ns hold and +0.264 ns pulse-width slack with zero unconstrained internal endpoints. There were no routing or design-rule errors. The fabric runs at 62.5 MHz and the native CPU at 31.25 MHz. The application SHA-256 is `6d157ac67e9612a4904c2ed3d400050066eb4bdf63f27875299f6939dbcee24b` and recovery CRC32 is `14027144`.

The slot caches capture the read-first result between CPU clock edges. The object cache probes its recent row alongside the directory. Stack operations use fixed window entries for property and array operands, with simulation assertions on the stack pointer. Array join captures the element during the existing name lookup. These changes preserve the bytecode and compiler interface.

The Number multiplier uses 12 DSP blocks in parallel and four enabled cycles to form an exact 106-bit product. Special cases stay in the opcode decoder. `make verify-product` checked 204,657 finite nonzero products against an independent binary64 reference, including stalls, subnormals, overflow and ties to even.

The [utilization report](build/board/utilization.rpt) shows 124,652 LUTs (93.16%), 363 of 365 BRAM tiles and 168 of 740 DSP blocks.

The [clock-domain report](build/board/cdc_details.rpt) still flags critical crossings. These include six separate pixel reset synchronizers, 336 HyperRAM receiver clear paths, two read-count checks after the RAM burst, 237 held audio payload paths and two single-stage joystick I²C inputs. The RAM logic relies on the read strobe being idle during reset release. Audio relies on a held request until acknowledgement. Check cold initialization, reset behavior, sound and joystick on hardware. The [design-rule report](build/board/drc.rpt) also warns about asynchronous control of block RAM and DSP pipelining. Timing closure alone does not prove these interfaces are reliable.

Vivado also flags two external timing checks. `HR_CK_N_SRC` is the complementary output of the forwarded HyperRAM clock. Only the positive leg has a generated clock constraint. `SD_MISO` has a partial input constraint. The normal card reader uses a two-stage synchronizer, while the maintenance reader has a maximum path delay. Test a cold boot, program loading and F8 with the actual board and card.

The tightest CPU path is now inside `u_math64` (31.751 ns of data path delay on a 32 ns clock). The memory-to-Finder path takes 15.760 ns on a 16 ns clock. Both need architectural work for another large clock increase. Keep the timing constraints and repeat the full implementation for each future revision.

### Clock limits on the first A200T port

The KU5P closed timing at 83.33 MHz for JavaScript. The original A200T 83.33 MHz placement study stopped before routing. The cache performs a lookup and a write or hit check on separate fabric edges. With that design an 80 MHz CPU needs 160 MHz fabric, leaving 12.5 ns and 6.25 ns respectively. The pixel clock remains independent at 40 MHz.

| Path | Setup slack at 83.33 MHz, placed | Failing endpoints | Setup slack at 20 MHz, routed |
|---|---:|---:|---:|
| CPU to CPU | −22.864 ns | 52,963 | +7.531 ns |
| Fabric to fabric | −16.237 ns | 33,077 | +1.979 ns |
| CPU to fabric | −16.043 ns | 12,085 | +3.862 ns |
| Fabric to CPU | −22.565 ns | 3,287 | +1.042 ns |

These historical runs used the original CPU paths. The updated design passed at 25 MHz and 29.41 MHz before the 31.25 MHz implementation. Each clock change used a new placement, route and timing check. The results do not establish a maximum frequency or a frame rate.

## Recovery v1 and December 16 installation

On December 16, 2026 the recovery design passed [timing](build/loader/timing.rpt) with +9.472 ns setup and +0.065 ns hold slack and zero unconstrained internal endpoints. All 4,191 nets requiring routing were routed. The [design-rule report](build/loader/drc.rpt) had no violations.

The temporary recovery design detected the physical W25Q128 (`EF4018`) and completed the microUSB handshake on JP1 2–3. The host sent the 800p application to the blank B slot. Recovery read back 6,574,080 padded bytes, checked CRC32 `16268f0c`, committed generation 1 and launched it. All 16 application console rows arrived at 115200 baud.

The first-stage loader was then programmed at zero and verified by readback. It occupies 1,531,432 bytes. Its SPI binary SHA-256 is `1f9d91c0b5c928fcf9ff774b0c0917542ad9bde10cfb604bbbad54a5e0fc89c3`. The app started automatically from flash. After a second configuration reset the microUSB tool recognized the same B image, skipped the write and rebooted it. Both runs delivered all 16 console rows. These checks exercised configuration resets. A physical power-off cold start after installation remains an owner check.

Verilator tested the two-slot logic with a pin-level flash model. Cases included a rejected flash ID, out-of-bounds writes, missing packets, timeouts, invalid CRC, interrupted upload, both slot choices and fallback after corruption. The host also rejected a truncated file, wrong top, wrong part, absent manifest and changed application. Failure injection was confined to simulation.

## December 17 simulation checks

- All 13 regression groups passed, covering native JavaScript, the device compiler chain, desktop, game scripting and input, display, serial card maintenance, audio, CopyBits, menus and ladder behavior. Both slot cache configurations and the vendor HyperRAM model passed. The scanout test checked 480,000 pixels with 157-cycle read stalls at 62.5 MHz.
- A private image matched all 203 file hashes from the previous USB card update. The Chess test opened the game from Finder, checked the cursor on each sample in two 160-position sweeps, clicked e2 and e4, and captured the computer reply f7–f5. Centipede received 160 hover and 160 held-button positions plus release. The blaster reached the end of the drag. These tests leave the physical card and the 197-file reference image alone.
- All 29 reference games passed `tests/check_disk_games.py` on private disk copies with `JMR_DMA_LATENCY=60`. Each launched through Finder, ran 12 frames, retained the menu during sampled frames and returned to Finder.

Physical acceptance still requires a power cycle, pointer movement during Chess redraws, two clicks for a move, held fire and release in Centipede, and checks of audio, joystick and F8. The tests do not measure physical game speed. No game scripts or card files changed in this hardware update.

## December 16 baseline coverage

- Verilator executed the native Value64 RTL with the 40 MHz fabric and 20 MHz VM settings and a shortened splash screen. All 29 games below launched through Finder on private copies of that image. Each ran 12 frames with Enter and Space events and returned to Finder. Checks sampled the last five front buffers, requiring 800 × 600 output, a stable nonblank top 22 rows and a nonblank play area. Some games also have scene-specific checks. A single distinct image can be a static title screen.
- Keyboard checks covered modifier ordering, key release, duplicates, rollover, arrow events and backpressure. A separate RTL ladder test covered jumping with Space held and stopping on the upper girder.
- The display tests checked the full 480,000-pixel image, a clean frame, last-pixel updates, concurrent dirty marks, beam alignment and scanout with 100-cycle read stalls at 40 MHz and 410-cycle stalls at 166.67 MHz.
- A separate simulation used the S80KS5122 memory model with a shortened power-on sweep. It checked both dies, 25 word-address bits, masks, post-test clearing, and concurrent ordinary and burst accesses.
- The source-stage compiler tests passed at the temporary clock settings. The full device compiler chain also passed during development at the earlier target clock settings with the same bytecode format. JavaScript checks covered native math, collections, buffer views, typed arrays, exceptions, animation timestamps, Canvas transforms, gradients, alpha, clipping and overlapping PCM. The serial maintenance tests used simulated card and serial interfaces.

### Historical 20 MHz game checks

The VM clock normally pulses once every two fabric cycles. The percentage below is the extra active fabric cycles relative to twice the observed VM pulses. The simulator added 50 cycles per DMA burst. The narrow memory path is behavioral. These figures isolate clock holds. They cannot establish frame rate or the full difference from a physical KU5P. The median was 0.76%. 5 games exceeded 3%.

| Program | Slot transfers | Extra active clocks | Colors | Distinct samples |
|---|---:|---:|---:|---:|
| `2DFANTA2` | 19,062 | 2.47% | 235 | 4 |
| `ASTEROI9` | 2 | 4.62% | 6 | 5 |
| `ASTEROID` | 52 | 0.57% | 2 | 5 |
| `AURORA` | 2 | 0.75% | 8 | 5 |
| `BOMBFAST` | 45,415 | 3.24% | 180 | 5 |
| `BOXES` | 2 | 0.28% | 4 | 4 |
| `BOXES2` | 2 | 0.10% | 18 | 5 |
| `CBCENTIP` | 4,405 | 2.53% | 191 | 5 |
| `CBDNKF` | 76 | 0.44% | 19 | 4 |
| `CBFLDF` | 124 | 0.52% | 15 | 1 |
| `CBMKBA` | 910 | 0.65% | 245 | 2 |
| `CBMKCA` | 96 | 0.18% | 246 | 5 |
| `CBMRDOF` | 56 | 0.76% | 23 | 5 |
| `CBPACFAS` | 1,445 | 3.26% | 92 | 2 |
| `DOOM` | 102 | 0.34% | 235 | 2 |
| `DOOM3DFI` | 20,224 | 2.23% | 226 | 5 |
| `GAUNT` | 3 | 1.29% | 81 | 5 |
| `INVF` | 1,472 | 2.78% | 7 | 5 |
| `JOYDEMO` | 6 | 0.52% | 4 | 2 |
| `MINDCRFT` | 913 | 3.23% | 94 | 5 |
| `MISSILE` | 8,892 | 2.88% | 14 | 5 |
| `OUTRUN63` | 78 | 0.33% | 105 | 5 |
| `PRINCEB` | 12,028 | 1.52% | 49 | 5 |
| `QUAKE` | 3,057 | 2.85% | 211 | 2 |
| `RIDGERAC` | 17 | 0.43% | 106 | 1 |
| `SNDDEMO` | 55 | 0.52% | 10 | 5 |
| `STARWARS` | 6 | 0.19% | 168 | 5 |
| `SUPERMAR` | 9,323 | 3.41% | 241 | 5 |
| `TANK` | 18 | 1.60% | 96 | 5 |

See [the build guide](README.md) for the commands and hardware status. On the December 16 build the owner confirmed Donkey Kong and Pac-Man on the A200T and reported 12 of 12 compiler checks passed. Audio, F8, full runtime behavior and speed still need hardware acceptance. Two separate exploratory titles from a different GitHub revision were outside the reference image. One of those, `BOMBERMA`, reached a frame timeout in an earlier simulation.
