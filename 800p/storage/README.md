# KU5P disk contents

Copy a game’s entire `for_storage/` contents here, then run `make disk` from the project root. The builder compiles the HTML into a fresh program and writes `build/development.img`. A rebuild replaces any documents saved only inside that image.

| Host file | On the card |
|---|---|
| `NAME.HTML` | `NAME.HTM` and compiled `NAME.JSH` |
| `NAME.ARTX` | `NAME.ART` sprite artwork |
| `NAME.ICON` | `NAME.ICN` Finder icon |
| `NAME.WAV` | Sound referenced by the game |

Use a unique stem of up to eight characters. A disk build from a graphical terminal offers an icon picker for titles missing an icon. PNG sprite sheets and browser-only `.ARTJS` files stay on the host. [File transfer instructions](../README.md)
