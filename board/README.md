# KU5P Rev C board

`js_ku5p.sv` is the board top. The XDC files specify pins and timing. From the project root, `make synth` runs Vivado and writes `build/board/js_ku5p.bit`.

To install the bitstream in configuration flash using an FT2232 JTAG cable, run `openFPGALoader -c ft2232 --ftdi-channel 0 --freq 6000000 --fpga-part xcku5p-ffvb676 --verify --write-flash build/board/js_ku5p.bit`. Write `build/development.img` to the whole microSD for a fresh install. [Board specifications, game support and verification](KU5P.md)
