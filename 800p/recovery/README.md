# A200T recovery v1

For day-to-day use, follow [Update the FPGA over the C3 microUSB port](../README.md#update-the-fpga-over-the-c3-microusb-port). Routine builds change only the 800p application. The loader and the JavaScript computer run at different times and never compete for FPGA resources.

## Fixed 16 MiB W25Q128 layout

| Inclusive byte addresses | Purpose |
|---|---|
| `000000–1FFFFF` | Recovery. No serial command writes here. |
| `200000–8EFFFF` | Application A |
| `8F0000–8FFFFF` | A commit record and reserved space |
| `900000–FEFFFF` | Application B |
| `FF0000–FFFFFF` | B commit record and reserved space |

Each application has 7,274,496 bytes (`0x6F0000`) after removing the Vivado header and padding the data to 4 KiB with FF. Keep compression and SPI x1 enabled. Each record contains five 32-bit big-endian words. They are the magic `41324A53`, generation, padded byte count, data CRC32, and CRC32 over the first 16 record bytes. CRC32 uses the standard zlib convention. Generation zero is invalid. A full generation counter stops updates instead of wrapping.

Power-on starts the independent recovery design at address zero. It checks the W25Q128 JEDEC ID and both records, then reads and checks the newest image. A bad CRC triggers a check of the older slot. A valid image starts after the serial listening window using ICAPE2, WBSTAR and IPROG. A missing or broken application leaves recovery available. If an application passes CRC but fails to run, start the updater before the next power cycle and install the last known working build. The loader cannot diagnose application behavior.

The hardware derives all erase/program addresses from the inactive base, a sequential byte counter and a page counter. It rejects overflow, misaligned requests, a different image CRC mid-transfer, unexpected offsets and malformed packets. The first update uses B. The loader erases that slot's record before data and programs the new record only after checking the entire image from flash. It then reads back the record. The next normal update targets the other slot. A failed or interrupted transfer does not invalidate the active slot.

This protection is enforced by loader logic. It is not a hardware flash lock, authentication or a signature. Trust the source of every bitstream. A raw programmer or other FPGA logic with SPI access could bypass these protections. Never ship a generic flash command as an application updater.

## Protocol and source files

The PC connects to FT2232 channel B at 1,000,000 baud 8N1. The C3 routes PC input to A16 through JP1 pins 2–3. With JP1 on 1–2 a PC may still receive the loader beacon on A18, but cannot send the handshake. The application console and F8 use 115200 baud after reconfiguration.

- [tools/a200t_update.py](../tools/a200t_update.py) waits passively for a valid beacon. Its only input is a qualified application and paired SHA-256 manifest. There is no flash offset option. Keep both files from the same build.
- Request fields in wire order are ASCII `A2UP`, one opcode byte, two big-endian 32-bit arguments, optional data and a big-endian CRC32 over the opcode, arguments and data. Responses are `A2OK`, opcode, flags, three-byte JEDEC ID, three-byte next offset, four-byte generation, four-byte size, four-byte image CRC, and CRC32 of the preceding 24 bytes. Flag bits 0–4 indicate slot B, valid application, write in progress, error and recognized chip.
- Commands are 1 for hold/status, 2 for begin (length, CRC), 3 for a 4096-byte data packet (offset, CRC), 4 for verify and commit (length, CRC), and 5 for boot (generation, CRC). Opcode 0 is a beacon. Errors return E0–EF. Status pauses automatic boot until reboot or an explicit boot request. After a failed upload power cycle before retrying.
- [loader.sv](loader.sv) owns the protocol and flash state machine. [recovery_top.sv](recovery_top.sv) uses STARTUPE2 on the dedicated clock and byte-wise bit reversal only at ICAPE2. See [AMD UG470](https://docs.amd.com/v/u/en-US/ug470_7Series_Config), [XAPP1247](https://docs.amd.com/api/khub/documents/5P~3UdOsly0vpmX42taDfg/content) and the [W25Q128JV command table](https://cdn.sparkfun.com/assets/9/d/7/a/d/w25q128jv_revf_03272018_plus.pdf#page=23).
- `make verify-recovery` uses Verilator with a pin-level SPI NOR model and the serial host protocol. `make recovery` builds the **separate** first-stage design in Vivado. These commands never flash hardware. Do not include this design in the normal application sources. Installing or changing the recovery region itself requires a separate maintenance operation with external JTAG. Test in SRAM first, verify console communication, board identity, loader timing, size and application handoff, and retain a verified recovery path before replacing boot flash. Never install the application at zero.
