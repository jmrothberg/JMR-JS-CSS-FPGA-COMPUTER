# KU5P simulator

Run these commands from the KU5P project root. Build the matching card with `make disk` and check its programs and resident Toolbox with `make audit`. The Python GUI and Verilator read `build/development.img`. The GUI registers both simulator backends and starts in Python. Press F9 for FPGA-SIM and F10 for the live architecture monitor.

- `make gui` builds the Verilator server from the KU5P RTL and opens the 800 × 600 display.
- `make verify-vm verify-modern` compares serialized JavaScript programs on Python and RTL. It checks globals, exceptions, external memory and selected Test262 cases.
- `make verify-display verify-game-copy` checks the video timing, every active pixel and the linked Toolbox drawing path. The CopyBits test compares the full drawing surface on both models.
- `make verify-games` opens eight disk games through Finder, sends input and samples their 800 × 600 frames. The smoke test checks for a blank playfield and VM faults. Visual details such as a one-pixel trail require a pixel reference for the particular scene.
- `make documents` checks MacWrite and MacPaint through Finder, including typing, drawing and reopening saved documents.
- `python3 sim/user_loop.py` exercises Editor, an animated game, Compile and return to Finder.
- `python3 sim/cpi_profile.py [results.json]` measures busy VM clocks per opcode on Finder, Space Invaders, Donkey Kong and MacPaint. Set `CPI_FRAMES` to choose the sample length.
- `make -C sim tb_mouse_packet_merge` checks relative motion, button transitions under backpressure, the bottom-right pixel and stability without new input.

Document and game regressions make their own disposable disk copies. An interactive GUI save writes the selected disk. The normal GUI checks that the selected disk is the KU5P development image.

The GUI and application regressions simulate the shared JavaScript computer core. The display and HyperRAM testbenches also exercise their separate clock domains. The full-chip Vivado build uses the board shell in `board/js_ku5p.sv`. Its default 125 MHz boot timer is shortened in the interactive simulator. For board-duration timers, build with `make -C sim sim_server_synth -B JMR_SIM_PARAMS=BOOT_CLOCK_HZ=125000000`.
