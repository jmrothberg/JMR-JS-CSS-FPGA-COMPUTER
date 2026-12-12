# JMR JavaScript Computer · KU5P Rev C

The KU5P runs an **800 × 600 Finder desktop** and JavaScript games from microSD. The board has 64 MiB of HyperRAM, including 32 MiB for the JavaScript heap and 16 MiB for full-resolution game artwork.

## Install the matching pair

[Complete package](build/JS_KU5P.zip) · [Bitstream](build/board/js_ku5p.bit) · [microSD image](build/development.img) · [Checksums](build/SHA256SUMS) · [Capabilities](build/capabilities.json).

1. Follow the [board instructions](board/README.md) to flash `build/board/js_ku5p.bit` over FT2232 JTAG.
2. Write `build/development.img` to the **whole microSD card**. This overwrites its contents. Insert the card with power off, then start the board.

If the board already runs the native 800 × 600 bitstream with SHA-256 starting `56734273`, only the microSD image changes. The new Toolbox and its linked programs travel together on the disk. After that, you can transfer individual games with F8. Physical board acceptance is pending.

## Using Finder and games

The desktop has color icons, a blue stippled background and a striped title on the active window. Double-click the disk, Trash, a folder or an application to open it. Type the start of a name to select it. Use the list view or Get Info to check the actual filename.

Games use **one 800 × 600 canvas** with viewport 0. The system menu owns the first 22 rows. Drawing, pointer input and saved backgrounds all use the same physical pixels. The [game guide](P800.md) covers controls, artwork and audio. See the [game review](GAME_SPEED.md) for the changes and play checks.

In Doom, Doom 3D, Quake and Minecraft, use Up/Down or W/S to walk forward and backward. Left/Right turns and A/D strafes. In Minecraft, move the mouse or press I/K to look up and down.

## Add games to the disk image

[Agent_learning](https://github.com/jmrothberg/Agent_learning) creates a Chrome preview at `games/<title>.p800.html` and a separate board package in `games/<title>/`. Copy the uppercase `.HTML`, any `.ARTX` and referenced `.WAV` files into [storage/](storage/). The disk builder compiles the game and generates its icon.

From the KU5P project root, replace `doom` and `DOOM` with your game’s folder and filename.

| Task | One line |
|---|---|
| Add one file to game storage | `cp ~/Agent_learning/games/doom/DOOM.HTML storage/` |
| Add a whole game with its artwork and sound | `rsync -a --include='*.HTML' --include='*.ARTX' --include='*.WAV' --exclude='*' ~/Agent_learning/games/doom/ storage/` (replace `doom` with the game folder) |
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
