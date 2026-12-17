# Custom A200T 800p

- Follow the project rules for one active release. Read [the update guide](README.md) before changing configuration or flashing this board.
- The standalone recovery design in `recovery/` owns the first 2 MiB of the W25Q128. Never use a generic flash command, chip erase, the archived installer or an offset-zero application image. An external programmer bypasses all loader safeguards.
- For normal builds run `make synth`, then `make check-bit`. Keep the compressed SPI x1 application and its generated `.bit.json` together. Install via `make update-fpga` over the C3 microUSB console. F8 remains the program transfer tool. F9 selects a runtime.
- Keep loader v1 compatible. Never add loader RTL to the application or change flash layout, serial protocol or activation rules in an application update. Changes to loader source have no effect on installed hardware. A loader replacement is a separate, explicitly authorized maintenance operation requiring a recovery plan.
- Run `make verify-recovery` for changes to the host or loader. Keep both the address guard in hardware and the part, size and build checks on the host. Do not change jumpers under power.
