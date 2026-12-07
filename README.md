# JMR JavaScript Computer · KU5P

The Rev C KU5P runs JavaScript games and the Finder desktop at 800 × 600. Double-click `~/Agent_learning/games/<title>.p800.html` to play in Chrome. The matching folder beside it contains the board files. Each game’s README lists exactly what to copy.

[Game features](JAVASCRIPT_ADDITIONS.md) · [Next bitstream checklist](NEXT_BITSTREAM.md)

Use packed arrays directly in game scripts. The new build also adds pointer capture, keyboard metadata, radial gradients, blending, looping audio and score formatting.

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

The next bitstream targets Agent_learning `/800png` build failures and prompt workarounds. Pull `main` on the FPGA build computer and follow the [next bitstream checklist](NEXT_BITSTREAM.md#next-bitstream-work). The first planned change expands the current 1,024-entry name table. Run `make verify-name-capacity` against the expanded compiler and RTL before publishing a new matched bitstream and disk.

[Game storage](storage/) · [P800 game-writing guide](P800.md) · [KU5P board and installation](board/) · [Processor RTL](rtl/) · [Disk and transfer tools](tools/) · [Archived machines](archive/)
