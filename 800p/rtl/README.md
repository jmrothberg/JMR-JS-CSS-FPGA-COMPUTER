# KU5P RTL

`jmr_js_core.sv` connects the JavaScript processor, native Toolbox operations, graphics and storage engines. The GUI simulator builds this core with Verilator. The KU5P board top wraps the same core with a clock generator, HyperRAM controller, keyboard and mouse input, SD pins, and the parallel RGB output to the motherboard HDMI transmitter.

- The board build selects [js_ku5p.sv](../board/js_ku5p.sv) and uses [motherboard.xdc](../board/motherboard.xdc).
- The [engines](engines) directory contains the VM, drawing BRAM, presentation engine and UltraRAM display store.
- [Video](video) contains pixel scanout and overlays. [Physical interfaces](phys) include the SD SPI master.
- See the [KU5P build and verification instructions](../README.md) and [simulator guide](../sim/README.md).
