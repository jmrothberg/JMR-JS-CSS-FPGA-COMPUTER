# Browser preview

`native.html` and `native.js` run the KU5P desktop and game source in a browser. From the project root, run `python3 -m http.server` and open `http://localhost:8000/web/native.html`. The player reads `build/development.img`. The P800 preview tool also embeds this player in standalone game HTML.

[Open Finder](https://jmrothberg.github.io/JMR-JS-CSS-FPGA-COMPUTER/web/native.html) or [play HoloChess](https://jmrothberg.github.io/JMR-JS-CSS-FPGA-COMPUTER/web/native.html?game=CHESS). To launch a program on the card directly, append `?game=CHESS` using its filename without the .HTM extension. Unknown names open Finder.
