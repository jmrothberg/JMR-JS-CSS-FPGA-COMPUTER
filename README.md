# JMR JS Computer

A Macintosh-style computer whose FPGA processor executes compiled JavaScript. It boots Finder from microSD, loads a shared UI library called the Toolbox, and runs applications such as MacWrite, MacPaint and Pac-Man. Double-click a program in Finder to launch it. Esc returns to the desktop.

## Which programs run where?

**There are two source trees for the board programs.** The custom A200T and Vision share the root `storage/`. The single KU5P has its own `JS_KU5P/storage/`. Both contain the same 42 HTML filenames. Today 26 pairs have identical contents and 16 differ. Each board family compiles its own copy against its own Toolbox. A change in one folder reaches the other board family only when someone applies it there too.

| Where you run it | Where the programs come from | What runs |
|---|---|---|
| Custom A200T or Vision | [storage/](storage/) → `card.img` | The build 99 versions at 640 × 480. Both boards use the same disk and have their own bitstreams. |
| Single KU5P Rev C | [JS_KU5P/storage/](JS_KU5P/storage/) → `JS_KU5P/build/development.img` | The KU5P versions at 800 × 600. Finder and MacPaint use the extra space. Many games keep their 640 × 480 playfield. |
| [Native JavaScript in Chrome](https://jmrothberg.github.io/JMR-JS-CSS-FPGA-COMPUTER/web/native.html) | HTML on the root `card.img` first, then root `storage/` for missing source. Toolbox JS comes from root `resources/toolbox/`. | Chrome executes the A200T/Vision application source at 640 × 480. Finder, MacWrite, MacPaint, Pac-Man and Donkey Kong start. Space Invaders (`INVF`) currently fails at launch. [Full Chrome program list](web/README.md#native-chrome-program-catalog) |
| [Machine emulator in a browser](https://jmr-js-computer.jonathan-rothberg.chatgpt.site/) | A packaged copy of root `card.img` and the A200T/Vision Python model | Executes the board’s compiled `.JSH` instructions, including the on-machine compiler. Board limits apply. To run the KU5P model or RTL, use its [desktop simulator](JS_KU5P/README.md). |

**When editing a program**, choose the board’s source folder first. For example, the two `MACPAINT.HTML` files implement different page sizes. A fix intended for both belongs in both files. To see an edited disk-resident title in native Chrome, rebuild the **root** image and reload the page. Each board image ships 41 compiled programs plus `COMPTEST.HTM`, a source-only compiler exercise.

## Build a disk image

From the repository root, run the one line for your board.

| Board | Build from source | Image to write to the whole microSD |
|---|---|---|
| Custom A200T or Vision | `python3 tools/make_sd_image.py create card.img` | `card.img` |
| Single KU5P | `make -C JS_KU5P disk` | `JS_KU5P/build/development.img` |

**Install or simulate.** The persistent A200T install is `python3 A200T_D2A1_BRINGUP/jtag.py flash` from the repository root. For local Chrome, run `python3 web/serve.py` and open its native link. For the KU5P desktop simulator, run `make -C JS_KU5P gui`. [A200T and Vision installation, USB setup and simulator commands](docs/A200T_VISION_GUIDE.md) · [KU5P setup and disk audit](JS_KU5P/README.md) · [Browser setup](web/README.md)

## Custom A200T and KU5P compared

| Category | Custom A200T · build 99 | Single KU5P · Rev C |
|---|---|---|
| Video and desktop | 640 × 480 VGA on the C3 motherboard | 800 × 600 HDMI, full-width Finder menu |
| Documents | MacPaint saves 576 × 320 pixels in 16 colors | 720 × 432 in 16 colors, 69% more drawing area. Opens earlier pictures. MacWrite has a larger window. |
| Processor and display speed | 33.33 MHz JS CPU. Integer loop 8.040 ms, full-frame present 3.072 ms. | 41.67 MHz JS CPU. Same loop 6.432 ms, larger frame 1.936 ms. Both columns use RTL cycle counts at routed clocks. |
| FPGA resources used | 354.5/365 block RAM tiles, 70.3% of LUTs | 395.5/480 block RAM tiles, 19/64 UltraRAM blocks, 52.6% of LUTs |
| External RAM | 64 MiB installed, 8 MiB mapped for normal operation | 64 MiB installed, upper 32 MiB available to managed numeric storage and byte arrays |
| Program capacity | 29,696 code/metadata words, 512 globals, 32 KiB for names and strings | 49,152 words, 1,024 globals, 60 KiB for names and strings |
| Arrays and objects | 16 live arrays can exceed 32 elements, up to 128 per array. 32 properties per object. | 128 live native arrays can exceed 32 elements. Extended JS adds sparse arrays, packed byte arrays and larger objects. |
| JavaScript | Function-scoped `let` and `const`. Exceptions do not transfer control to a handler. | Opt in with `"use ku5p 1";` for block scope, constant checks, default parameters and exceptions across calls. |
| Porting limits | 64 KiB on-machine source window. Runtime strings use the permanent name table. | Extended syntax needs host preprocessing for on-machine builds. Strings are byte-oriented. Discarded external allocations are reclaimed at the next launch. |
| Input | USB keyboard and mouse, wired joystick | USB keyboard and mouse. Physical joystick input is unimplemented. |
| Toolbox and hardware | 8,192-word Toolbox bank loaded from the A200T/Vision disk | Same bank size, linked to the KU5P disk. On both platforms, UI software can ship on microSD. New native hardware operations require a matching bitstream. |

Both custom boards have booted Finder on hardware. The latest KU5P desktop, MacPaint and Donkey Kong updates, and the Pac-Man fixes on both boards, were tested in RTL simulation. [A200T implementation reports](docs/BOARD_BUILDS.md) · [KU5P measurements, language coverage and test results](JS_KU5P/README.md)

## Repository map

| Look here | What it contains |
|---|---|
| [storage/](storage/), [JS_KU5P/storage/](JS_KU5P/storage/) | The two disk builders’ inputs, including application HTML, game art and system files. |
| [JS_KU5P/](JS_KU5P/) | The complete KU5P port. Its `board/`, `rtl/`, models, tools, simulator and tests belong to this target. |
| [rtl/](rtl/), [boards/a200t_d2a1/](boards/a200t_d2a1/), [constraints/](constraints/) | A200T/Vision processor and peripherals, custom A200T board integration, and Vision constraints. |
| [A200T_D2A1_BRINGUP/](A200T_D2A1_BRINGUP/), [releases/current/](releases/current/) | Installable A200T and Vision bitstreams, respectively. The KU5P bitstream is `JS_KU5P/build/board/js_ku5p.bit`. |
| [resources/](resources/), [assets/](assets/), [vectors/](vectors/) | Toolbox and System sources, desktop artwork and generated ROM data. |
| [functional_model/](functional_model/), [hardware_model/](hardware_model/), [sim/](sim/), [runtime/](runtime/) | Python compiler and machine models, Verilator RTL simulator and desktop GUI backends. [web/](web/) holds both browser launchers. |
| [tools/](tools/), [scripts/](scripts/), [tests/](tests/), [CURRENT_SET.json](CURRENT_SET.json) | Build and development tools, tests and A200T/Vision release hashes. Local `build/` and `traces/` hold outputs and logs. |
| [game_projects/](game_projects/), [Prince/](Prince/) | Gauntlet and Vigil development files, and Prince of Persia source artwork. The disk builders take shipped titles from their respective storage trees. |
| [docs/](docs/), [CONSTITUTION.md](CONSTITUTION.md) | Guides and machine specification. Start with the [architecture](docs/ARCHITECTURE.md), [programming guide](docs/GAME_DESIGN.md) or [Toolbox API](docs/TOOLBOX_API.md). |
