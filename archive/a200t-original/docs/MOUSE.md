# Mouse and trackball input

Mouse input is additive: keyboard events, digital joystick bits and analog
joystick axes keep their existing interfaces. Game JavaScript chooses the
controls. There are no title-specific mappings in hardware.

## Processor interface

The shared `jmr_js_core` accepts peripheral-clock `mouse_stb`, signed 16-bit
`mouse_dx`/`mouse_dy`, three `mouse_buttons` bits and `mouse_present`.
Positive Y is down. Buttons are left=1, right=2, middle=4. A report with
`mouse_present=0` releases the buttons. This interface can be driven by a
PS/2 PHY or a CH9350L report decoder without changing the processor.

`jmr_mouse_input.sv` accumulates relative movement and clamps the pointer to
640×480, starting at (320,240). A 64-entry synchronous FIFO records button
transitions with their coordinates. A toggle request/ack handshake transfers
an atomic, held snapshot from the peripheral clock to the divided VM clock.
Overflow faults visibly (capacity code 3, site 16001) rather than silently dropping a release.
The FIFO and relative accumulators clear on RUN/BREAK; cursor position stays.

Before each JavaScript frame the VM delivers queued button transitions, then
one coalesced movement event. Quick down/up pairs between frames survive.
It uses the existing JS heap, SRAM writer, listener table and callback path.

Supported events: `mousemove`, `mousedown`, `mouseup`, primary-button `click`.
Fields: `type`, `clientX`, `clientY`, `movementX`, `movementY`, `button`,
`buttons`. `button` follows DOM numbering (left=0, middle=1, right=2).
Relative deltas remain available at the screen boundary, for FPS aiming.
`canvas.getBoundingClientRect()` returns left/top=0, width=640, height=480
on the machine, so existing browser coordinate conversions work. This is a
single-canvas input surface, not a general DOM layout or event-bubbling engine.

The Python reference and hardware models implement the same contract. The
GUI sends independent mouse reports; it never overwrites KEYBITS/JOY. Its
focus-loss and button-release handling clears held buttons.

## Games

All 16 joystick titles/demos are covered: ASTEROID, BOMBFAST, DNKF, DNKFAST,
DOOMOLD, DOOM3DFI, INVF, JOYDEMO, MISSILE, MKBA, MKCA, MRDOF, PACFAST,
SNDDEMO, FLDF and 2DFANTA2.

Existing FLDF and 2DFANTA2 point/click handlers run unchanged. Their browser
coordinate conversion now works on the processor. Doom retains its Chrome
pointer-lock handler and also consumes native relative movement on the
machine. Invaders' browser form buttons stay in Chrome-only code so a canvas
click cannot activate hidden save/clear/start controls.

Other titles have an additive fallback embedded from
`tools/game_mouse_adapter.js` by `tools/update_game_mouse.py`. Their existing
keyboard and joystick paths remain. Short mouse taps last through a game
frame; motion gestures expire instead of leaving a direction stuck. Mouse
release never clears keyboard state. After editing the common adapter, run:

```bash
.venv/bin/python tools/update_game_mouse.py
```

| Titles | Mouse controls |
|---|---|
| MISSILE | Point to aim, left click fires; click restarts after game over |
| FLDF | Existing point/select/place and right-button sell |
| 2DFANTA2 | Existing point/click selects and moves pieces |
| INVF | Pointer X moves cannon, click starts/fires; keyboard/stick movement takes over |
| PACFAST, MRDOF, BOMBFAST | Directional gestures; left button starts/acts/fires |
| DNKF, DNKFAST | Click through title; click left/right half chooses character and starts; gestures move/climb, left jumps |
| ASTEROID | Horizontal gestures rotate, left fires/starts, right thrusts; middle is second action |
| DOOMOLD, DOOM3DFI | Relative movement aims, left fires/starts, right moves forward; keyboard/stick movement retained |
| MKBA, MKCA | Gestures move/jump/crouch; left punches, right kicks |
| JOYDEMO, SNDDEMO | Gestures move/select, left fires/plays |

## Simulator and board

Restart the GUI to load the new bindings, select FPGA-SIM with F9, LOAD/RUN a
title and use the mouse over the canvas. Normal keyboard/joystick controls
remain available. The simulator RPC is `MOUSE dx dy buttons [present]`;
`MOUSESTAT?` exposes the snapshot for debugging. These reports enter real RTL.

The default Nexys Video build retains J15 as a keyboard and accepts GUI
mouse reports over the PROG tether (`0xFA`, little-endian signed dx/dy,
flags byte with buttons in bits 2:0 and present in bit 3). It also keeps JA
keyboard and JB joystick.

For standalone USB mouse hardware, `JMR_USB_MOUSE=1` selects top parameter
`USB_MOUSE=1` during a **fresh** board build. J15 then uses the PS/2 mouse
host and JA provides keyboard input. This mode disables the normal J15 USB
keyboard decoder. It does **not** meet the requirement to retain a USB
keyboard and receive its built-in mouse through that same connector.

The PIC24 firmware is unchanged. The [Nexys Video reference manual, sections
8 and 8.1](https://digilent.com/reference/_media/reference/programmable-logic/nexys-video/nexys-video_rm.pdf)
documents one keyboard or one mouse on a shared PS/2 interface. The FPGA
does not receive raw USB HID reports. Combined keyboard/mouse support
therefore requires a USB-controller path that forwards both functions;
enabling two FPGA decoders alone cannot establish that support. A related
[Digilent response about PIC24 combined devices](https://forum.digilent.com/topic/24733-does-basys-3-usb-hid-supports-device-with-mousekeyboard/)
confirms the factory-firmware limitation on Basys 3; this is supporting
context, not a test of a particular Nexys keyboard.

The owner's Macintosh custom motherboard has a different path: CH9350L
USB host, Lattice U3 report forwarder, and an FPGA keyboard/trackball decoder.
Its U3 image is not compatible with the Nexys PIC24 controller.

The isolated USB mouse build completed on 2026-10-26 with `USB_MOUSE=1`:
`build/mouse_usb_20261026/jmr_nexys_video_usb_mouse.bit` (and matching `.bin`).
It uses J15 for the USB mouse, JA for the PS/2 keyboard, and JB for the I2C
joystick. Final routed setup slack is +0.038 ns and hold slack is +0.022 ns,
with zero setup, hold or pulse-width violations. Utilization is 91,405 LUTs,
28,574 slices and 353.5 BRAM tiles. The build retains the existing clock rates.

Frozen sources, checkpoints, reports and `release.json` are in that isolated
build directory. All six protected original `.bit`/`.bin` files were verified
against their pre-build SHA-256 hashes and remain unchanged. No FPGA was
flashed. Actual USB-device and wireless/composite-receiver compatibility
still require a board test; the PIC24 firmware is unchanged.

## Verification

```bash
make -C sim sim_server_synth tb_ps2_mouse tb_uart_link
.venv/bin/python -m pytest tests/test_mouse_input.py tests/test_mouse_games.py -q
.venv/bin/python tools/verify_mouse_games.py
```

The real RTL tests cover serialized ProgramImages, correct coordinates,
relative deltas, button down/up/click, quick taps, canvas bounds conversion,
and simultaneous keyboard/joystick input. The physical PS/2 test covers
reset/BAT/ID/F4, parity, all buttons, overflow, timeouts and absent-device
recovery. The transport test checks that mouse packets do not corrupt
keyboard, joystick or loader parsing.

The game verifier compiles current HTML/art to JSH, feeds that serialized
image to `jmr_js_core`, exercises mouse plus keyboard/joystick, asserts no
VM fault or frame cycle cap, checks the ordinary JS pointer object, and
exports actual RTL screenshots and a JSON report under `build/mouse/`.
This is a short functional smoke test, not a long-play or silicon claim.
