# JMR JavaScript Computer · KU5P Rev C

**Custom A200T D2-A1 / C3** · [Download the 800p update and guide](800p/build/A200T_800p.zip). On December 17, 2026, recovery v1 verified the 31.25 MHz application in slot A, generation 2 (CRC32 `14027144`). Slot B retains the previous 20 MHz image. Cold boot, Finder and input checks are pending.

Keep the existing microSD. For an update, extract the ZIP and follow its README. With power off, set JP1 to **2–3** for the C3 microUSB console. Start the updater, then power on when it says **Waiting for recovery**. Keep power connected until verification and reconfiguration are reported. Power off before restoring **1–2** for keyboard and mouse, then power on. The KU5P flashing instructions below apply only to the KU5P.

The KU5P runs an **800 × 600 Finder desktop** and JavaScript games from microSD. The board has 64 MiB of HyperRAM, including 32 MiB for the JavaScript heap and 16 MiB for full-resolution game artwork.

## Play in Chrome

[Play Bomberman](https://jmrothberg.github.io/JMR-JS-CSS-FPGA-COMPUTER/web/native.html?game=BOMBERMA) · [Play HoloChess](https://jmrothberg.github.io/JMR-JS-CSS-FPGA-COMPUTER/web/native.html?game=CHESS) · [Browse all microSD games in Finder](https://jmrothberg.github.io/JMR-JS-CSS-FPGA-COMPUTER/web/native.html)

**Bomberman** uses Enter to start, arrow keys to move, Space to drop a bomb and R to restart. [Download the three card files](https://jmrothberg.github.io/Agent_learning/800png/bomberman/storage.zip). Hardware play remains unverified.

**HoloChess** starts with White. Click a piece, then a highlighted square. Choose **Level** for search depth from 1 to 5, **Game → New Game** to restart, or **File → Quit** to return to Finder. In Finder, type **HOLO** and double-click the selected icon.

The games and Finder load the same 64 MiB microSD image. Chrome runs the JavaScript source with the resident Toolbox. The FPGA loads the matching compiled game. [HoloChess source](storage/CHESS.HTML) · [Artwork](storage/CHESS.ARTX) · [Compiled program](storage/CHESS.JSH).

## Install the matching pair

[Complete package](build/JS_KU5P.zip) · [Bitstream](build/board/js_ku5p.bit) · [microSD image](build/development.img) · [Checksums](build/SHA256SUMS) · [Capabilities](build/capabilities.json).

1. Follow the [board instructions](board/README.md) to flash `build/board/js_ku5p.bit` over FT2232 JTAG.
2. Write `build/development.img` to the **whole microSD card**. This overwrites its contents. Insert the card with power off, then start the board.

If the board already runs the native 800 × 600 bitstream with SHA-256 starting `56734273`, only the microSD image changes. The new Toolbox and its linked programs travel together on the disk. After that, you can transfer individual games with F8. Physical board acceptance is pending.

## Using Finder and games

The desktop has color icons, a blue stippled background and a striped title on the active window. Double-click the disk, Trash, a folder or an application to open it. Type the start of a name to select it. Use the list view or Get Info to check the actual filename.

Games use **one 800 × 600 canvas** with viewport 0. The system menu owns the first 22 rows. Drawing, pointer input and saved backgrounds all use the same physical pixels. The [game guide](P800.md) covers controls, artwork and audio. See the [game review](GAME_SPEED.md) for the changes and play checks.

In Doom, Doom 3D, Quake and Minecraft, use Up/Down or W/S to walk forward and backward. Left/Right turns and A/D strafes. In Minecraft, move the mouse or press I/K to look up and down.

## FPGA machine handoff

Pull this repository’s `main` on the machine that compiles games. Restart the host GUI after pulling so it loads the updated Python compiler. The host compiler now removes redundant JavaScript temporaries and checks. The preview packer recognizes counted loops that bind numbered sprite sheets. HoloChess is included in the card image. The matching KU5P release uses RTL from `66c0074`, bitstream `56734273…` and disk image `da023513…`. Physical verification of this HoloChess update remains pending.

## Submit from Agent_learning

Choose **Submit** next to a finished 800png game in a local batch room. The host compiler checks the selected package, adds its files and Finder caption to the card, and audits the programs before publication. [Submitted games](storage/submitted.json) use the same card filenames in Finder and in direct web links. Pull this repository’s main branch and restart the simulator for the latest disk.

## Add games to the disk image

Published [Agent_learning board packages](https://github.com/jmrothberg/Agent_learning/tree/main/games/p800) live in `games/p800/<title>/`. The `source/` folder holds editable originals and test builds. Copy the uppercase `.HTML`, any `.ARTX` and referenced `.WAV` files into [storage/](storage/). The disk builder compiles the game and generates its icon.

From the KU5P project root, replace `match-three` and `MATCHTHR` with your game’s folder and filename.

| Task | One line |
|---|---|
| Add one file to game storage | `cp ~/Agent_learning/games/p800/match-three/MATCHTHR.HTML storage/` |
| Add a whole game with its artwork and sound | `rsync -a --include='*.HTML' --include='*.ARTX' --include='*.WAV' --exclude='*' ~/Agent_learning/games/p800/match-three/ storage/`  |
| Rebuild the local disk image from storage | `make disk` writes `build/development.img`, replacing its previous contents. |

Write the rebuilt image to the card to apply these changes.

## Send games directly to the card

Connect FT2232 and leave the board at Finder. Selecting the HTML includes its artwork, icon and referenced sounds. Direct transfers leave the local disk image unchanged.

| Task | One line |
|---|---|
| Send one game to the board over FT2232 JTAG | `.venv/bin/python tools/send_to_board.py --host storage/DOOM.HTML` |
| Send several games in one transfer | `.venv/bin/python tools/send_to_board.py --host storage/DOOM.HTML storage/TANK.HTML` |
| Use the file picker | `make gui` → **F8** → **Local disk image** or **KU5P microSD over FT2232 JTAG** → **Host file** → select one or more files. |

## JavaScript and graphics

The host compiler handles large grids, fixed-layout records and extra arguments on direct calls. Use `Float32Array` for fractional motion. Assign the supplied PNG filename to `image.src` for matching artwork in Chrome and on the board.

[Game features](JAVASCRIPT_ADDITIONS.md) · [Build and board checks](NEXT_BITSTREAM.md)

[Game storage](storage/) · [P800 game-writing guide](P800.md) · [KU5P board and installation](board/) · [Processor RTL](rtl/) · [Disk and transfer tools](tools/) · [Archived machines](archive/)
