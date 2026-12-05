# JMR JavaScript Computer · KU5P

The Rev C KU5P runs JavaScript games and the Finder desktop at 800 × 600. Run these commands from the project root.

| Task | One line |
|---|---|
| Add one file to game storage | `cp ~/Agent_learning/games/ASTEROI9/for_storage/ASTEROI9.HTML storage/` |
| Add a whole game with its artwork and sound | `cp ~/Agent_learning/games/ASTEROI9/for_storage/* storage/` (replace `ASTEROI9` with the game folder) |
| Rebuild the local disk image from storage | `make disk` writes `build/development.img`, replacing its previous contents. |
| Send one game to the board over FT2232 JTAG | `.venv/bin/python tools/send_to_board.py --host storage/ASTEROI9.HTML` |
| Send several games in one transfer | `.venv/bin/python tools/send_to_board.py --host storage/ASTEROI9.HTML storage/TANK.HTML` |
| Use the file picker | `make gui` → **F8** → **Local disk image** or **KU5P microSD over FT2232 JTAG** → **Host file** → select one or more files. |

For a board transfer, connect the FT2232 cable and return the board to Finder. Selecting a game’s HTML compiles it and includes its artwork, icon and referenced WAV files when present.

## Current release

[Complete package](build/JS_KU5P.zip) · [Bitstream](build/board/js_ku5p.bit) · [microSD image](build/development.img). The 83.33 MHz build passed routed timing and RTL checks. Physical board acceptance is pending.

[Game storage](storage/) · [P800 game-writing guide](P800.md) · [KU5P board and installation](board/) · [Processor RTL](rtl/) · [Disk and transfer tools](tools/) · [Archived machines](archive/)
