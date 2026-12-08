# JMR JavaScript Computer · KU5P

The Rev C KU5P runs JavaScript games and the Finder desktop at 800 × 600. Double-click `~/Agent_learning/games/<title>.p800.html` to play in Chrome. The matching folder beside it contains the board files. Each game’s README lists exactly what to copy.

[Game features](JAVASCRIPT_ADDITIONS.md) · [Build and board checks](NEXT_BITSTREAM.md)

Use `Float32Array` for fractional positions and velocities. The host compiler handles large grids, fixed records and extra arguments on direct calls. The new bitstream gives games 16 MiB for full-resolution artwork. In Agent_learning, assign the supplied PNG filename to `image.src`. The exporter maps it to the same sheet for Chrome and the card.

Run these commands from the project root.

| Task | One line |
|---|---|
| Add one file to game storage | `cp ~/Agent_learning/games/doom/DOOM.HTML storage/` |
| Add a whole game with its artwork and sound | `rsync -a --include='*.HTML' --include='*.ARTX' --include='*.WAV' --exclude='*' ~/Agent_learning/games/doom/ storage/` (replace `doom` with the game folder) |
| Rebuild the local disk image from storage | `make disk` writes `build/development.img`, replacing its previous contents. |
| Send one game to the board over FT2232 JTAG | `.venv/bin/python tools/send_to_board.py --host storage/DOOM.HTML` |
| Send several games in one transfer | `.venv/bin/python tools/send_to_board.py --host storage/DOOM.HTML storage/TANK.HTML` |
| Use the file picker | `make gui` → **F8** → **Local disk image** or **KU5P microSD over FT2232 JTAG** → **Host file** → select one or more files. |

For a board transfer, connect the FT2232 cable and return the board to Finder. Selecting a game’s HTML compiles it and includes its artwork, icon and referenced WAV files when present.

The disk includes the six [Agent_learning exports](https://github.com/jmrothberg/Agent_learning/tree/01ae775c7ba50e08de6c89459aaafa168ba8b96e/goodgame/800png-3d-20261206). Finder lists them as DOOM, OUTRUN63, QUAKE, RIDGERAC, STARWARS and SUPERMAR. DOOM3DFI remains separate.

## Current release

[Complete package](build/JS_KU5P.zip) · [Bitstream](build/board/js_ku5p.bit) · [microSD image](build/development.img) · [Checksums](build/SHA256SUMS) · [Capabilities](build/capabilities.json). The 83.33 MHz build passed routed timing and RTL checks. Physical board acceptance is pending.

Install the bitstream and disk together before using new Agent_learning exports. The VM supports 2,048 names. The compiler reuses temporary score and timer text in direct `fillText` calls and handles larger lookup tables and work queues automatically when safe.

[Game storage](storage/) · [P800 game-writing guide](P800.md) · [KU5P board and installation](board/) · [Processor RTL](rtl/) · [Disk and transfer tools](tools/) · [Archived machines](archive/)
