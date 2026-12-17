# JMR JavaScript Computer · A200T and KU5P

Both boards run an 800 × 600 Finder desktop with a 22-row menu. They use the same microSD image in this release. **Choose the bitstream and programming method for your board.**

| Board | Processor clock | Source and installation | Release |
| --- | ---: | --- | --- |
| A200T D2-A1 on C3 | 31.25 MHz | [800p guide](800p/README.md) · [RTL](800p/rtl/) · C3 microUSB recovery v1 | [A200T ZIP](800p/build/A200T_800p.zip) · [Checksums](800p/build/SHA256SUMS) |
| KU5P Rev C | 83.33 MHz | [Board guide](board/README.md) · [RTL](rtl/) · FT2232 JTAG | [KU5P ZIP](build/JS_KU5P.zip) · [Checksums](build/SHA256SUMS) |

**A200T** — On December 17, 2026, recovery v1 verified the application in slot A, generation 2 (CRC32 `14027144`). Slot B retains the 20 MHz image. Leave the current card in place for a firmware update. With power off, set JP1 to **2–3**. Start the updater before powering on. After verification and reconfiguration, power off before restoring **1–2** for keyboard and mouse. [Cold boot, Finder and input checks](800p/VALIDATION.md) remain pending.

**Shared software** — The [64 MiB disk](build/development.img) includes HoloChess and Bomberman. Both builds use Toolbox `8e0e8657`. Back up any personal card changes before writing an image. Hardware play on this combined disk remains unverified.

## Play in Chrome

[Play Bomberman](https://jmrothberg.github.io/JMR-JS-CSS-FPGA-COMPUTER/web/native.html?game=BOMBERMA) · [Play HoloChess](https://jmrothberg.github.io/JMR-JS-CSS-FPGA-COMPUTER/web/native.html?game=CHESS) · [Browse all microSD games in Finder](https://jmrothberg.github.io/JMR-JS-CSS-FPGA-COMPUTER/web/native.html)

**Bomberman** uses Enter to start, arrow keys to move, Space to drop a bomb and R to restart. [Download the three card files](https://jmrothberg.github.io/Agent_learning/800png/bomberman/storage.zip). Hardware play remains unverified.

**HoloChess** starts with White. Click a piece, then a highlighted square. Choose **Level** for search depth from 1 to 5, **Game → New Game** to restart, or **File → Quit** to return to Finder. In Finder, type **HOLO** and double-click the selected icon.

The games and Finder load the same 64 MiB microSD image. Chrome runs the JavaScript source with the resident Toolbox. The FPGA loads the matching compiled game. [HoloChess source](storage/CHESS.HTML) · [Artwork](storage/CHESS.ARTX) · [Compiled program](storage/CHESS.JSH).

## Install the KU5P Rev C release

[Complete package](build/JS_KU5P.zip) · [Bitstream](build/board/js_ku5p.bit) · [microSD image](build/development.img) · [Checksums](build/SHA256SUMS) · [Capabilities](build/capabilities.json).

1. Verify the files with `sha256sum -c build/SHA256SUMS` from the project root.
2. If the board already runs the bitstream whose SHA-256 begins `0365efa5`, keep it. Otherwise follow the [board instructions](board/README.md) to flash `build/board/js_ku5p.bit` over FT2232 JTAG.
3. Write `build/development.img` to the **whole target microSD card**. This overwrites its contents. Insert the card with power off, then start the board.

The current Rev C release pairs bitstream `0365efa5…`, Toolbox `8e0e8657` and disk `9ba85ca2…`. The image includes the updated Finder compiler, drawing library and rebuilt programs. Keep those files together. The FPGA retains its native binary64 math unit, HyperRAM typed arrays and hardware exception handling. [The shared compiler and Canvas changes](GAME_SPEED.md#shared-rendering-and-compiler-checks) address allocations during drawing. Physical play checks are pending.

## Using Finder and games

The desktop has color icons, a blue stippled background and a striped title on the active window. Double-click the disk, Trash, a folder or an application to open it. Type the start of a name to select it. Use the list view or Get Info to check the actual filename.

Games use **one 800 × 600 canvas** with viewport 0. The system menu owns the first 22 rows. Drawing, pointer input and saved backgrounds all use the same physical pixels. The [game guide](P800.md) covers controls, artwork and audio. See the [game review](GAME_SPEED.md) for the changes and play checks.

In Doom, Doom 3D, Quake and Minecraft, use Up/Down or W/S to walk forward and backward. Left/Right turns and A/D strafes. In Minecraft, move the mouse or press I/K to look up and down.

## FPGA machine handoff

Pull this repository’s `main` on the machine that compiles games. Restart the host GUI after pulling so it loads the updated Python compiler. The host compiler now removes redundant JavaScript temporaries and checks. The preview packer recognizes counted loops that bind numbered sprite sheets. HoloChess is included in the card image. The matching KU5P release uses [the root RTL](rtl/), bitstream `0365efa5…` and disk image `9ba85ca2…`. Physical verification of this HoloChess update remains pending.

## Submit from Agent_learning

Choose **Submit** next to a finished 800png game in a local batch room. The host compiler checks the selected package, adds its files and Finder caption to the card, and audits the programs before publication. [Submitted games](storage/submitted.json) use the same card filenames in Finder and in direct web links. Pull this repository’s main branch and restart the simulator for the latest disk.

## Add games to the disk image

[Agent_learning](https://github.com/jmrothberg/Agent_learning) creates a Chrome preview at `games/<title>.p800.html` and a separate board package in `games/<title>/`. Copy the uppercase `.HTML`, any `.ARTX` and referenced `.WAV` files into [storage/](storage/). The disk builder compiles the game and generates its icon.

From the KU5P project root, replace `doom` and `DOOM` with your game’s folder and filename.

| Task | One line |
|---|---|
| Add one file to game storage | `cp ~/Agent_learning/games/doom/DOOM.HTML storage/` |
| Add a whole game with its artwork and sound | `rsync -a --include='*.HTML' --include='*.ARTX' --include='*.WAV' --exclude='*' ~/Agent_learning/games/doom/ storage/` (replace `doom` with the game folder) |
| Rebuild the local disk image from storage | `make disk` writes `build/development.img`, replacing its previous contents. |

For a full card installation, follow the steps above. For individual games, use the USB transfer below.

## Send games directly to the card

Connect FT2232 and return to Finder before starting a transfer. USB takes control of the card and holds the CPU in reset. The display can go blank until verification finishes and the board restarts. Selecting the HTML includes its artwork, icon and referenced sounds. Direct transfers leave the local disk image unchanged.

| Task | One line |
|---|---|
| Send one game to the board over FT2232 JTAG | `.venv/bin/python tools/send_to_board.py --host storage/DOOM.HTML` |
| Send several games in one transfer | `.venv/bin/python tools/send_to_board.py --host storage/DOOM.HTML storage/TANK.HTML` |
| Use the file picker | `make gui` → **F8** → **Local disk image** or **KU5P microSD over FT2232 JTAG** → **Host file** → select one or more files. |

## JavaScript and graphics

The KU5P executes Value64 JavaScript bytecode directly in FPGA hardware. A normal game can use the following features in an ordinary inline script. F8 **Host file** and `make disk` compile the source for the board.

| Task | What you can use |
|---|---|
| Camera, movement and physics | Native binary64 `Math.sin`, `cos`, `tan`, `asin`, `acos`, `atan`, `atan2`, `sqrt`, `hypot`, `pow`, `exp` and `log`. Use `Math.pow(x, y)` for powers. |
| Numeric checks and bit operations | `Math.abs`, `min`, `max`, `floor`, `ceil`, `round`, `trunc`, `sign`, `random`, `imul`, `clz32` and `Number.isFinite`, `isInteger`, `isNaN`, `isSafeInteger`. |
| Grids, depth buffers and coordinates | All eight native typed arrays, including `Int8Array` and `Float64Array`. Use `fill`, `set` and shared `subarray` views. |
| Larger game state | Preallocate `new Array(n)` for up to 65,535 elements. Records can grow past 64 fields and the live object count can exceed 960. HyperRAM capacity is shared. |
| Control flow | Functions, closures, classes, loops and hardware `try` / `catch` / `finally` / `throw` across calls. The host compiler can store extra locals beyond the first 16 slots. |
| Drawing, input and sound | Indexed Canvas 2D, cropped sprite sheets, transforms, gradients, keyboard and pointer events, PSG and four PCM voices. |

The ordinary host compiler also accepts `Object.keys`, `Object.entries` and `shift()`. For destructuring, spread, `Set` and collection callbacks, use an optional versioned logic block before the drawing script. Finder’s on-card **Compile** accepts a smaller source subset. A host-built game runs directly from microSD.

[JavaScript support by compiler](JAVASCRIPT_ADDITIONS.md) · [Game examples and limits](P800.md#javascript-by-script-block) · [Heap allocation](P800_HEAP_BUILD.md) · [Architecture](board/KU5P.md) · [Build checks](NEXT_BITSTREAM.md)

[Game storage](storage/) · [P800 game-writing guide](P800.md) · [KU5P board and installation](board/) · [Processor RTL](rtl/) · [Disk and transfer tools](tools/) · [Archived machines](archive/)
