# KU5P ordinary heap

The RTL and software VM support 1,024 elements per ordinary array and 64 named properties per ordinary object. Short arrays promote after 32 elements and keep their identity. The pool has 128 long rows. Object lookup and garbage collection walk occupied fields. See the [release manifest](build/capabilities.json) for the matched bitstream and disk.

## Separate limit found in saved games

The board and software model also share a pool of 960 live objects. Roguelike Dungeon and an earlier Dig Dug build both stopped on allocation 961. That number identifies the first failed allocation. That Dig Dug opening tried to keep 1,100 soil speckles alone. Its Chrome preview also stopped while setting up the drawing context. Dig Dug’s third repair opened in P800 Chrome and passed the KU5P software model with the same 960-object pool.

The live-object pool holds 960 objects. To support these allocations in hardware, measure peak live objects through opening, play and restart first. The current object tables have 1,024 physical rows and use 10-bit indices. Supporting more than 1,024 requires widening the indices and sizing the object, function and garbage-collection tables together. Verify memory fit and timing with the 64-property change included. No larger pool has been verified on the board.

## Boundary checks

Run `make sim` and `.venv/bin/python tests/check_p800_heap_target.py` from the FPGA checkout. This compares model and RTL boundary values. Fill two separate arrays across indices 254, 255 and 1,023. Shrink one, grow it again and check both through existing references. Fill two separate objects through properties 32, 33 and 64. Read and enumerate the fields, copy them and force garbage collection. Verify that element 1,025 and property 65 report a limit without changing a neighbor.

Replay the saved Pac-Man build that stopped at 256 and the OutRun build that stopped on helpOverlayText. Check startup, an original control and restart on the physical board. Publish the matching bitstream, disk and capabilities manifest after implementation and timing checks. Keep the 2,048 native names and the existing Float32 behavior.
