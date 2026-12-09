# Two capacity changes for the next KU5P build

Agent_learning now targets the following two changes. The published bitstream still has its original limits of 255 array elements and 32 properties per object. Implement these changes in the active RTL before building. The release manifest in build/ describes the binary that actually shipped.

1. **Let an ordinary array grow to 1,024 elements.** Pac-Man (#60) stopped while adding element 256. That was the first failing addition. A larger array needs room for all 1,024 values and a length counter that can represent 1,024. Keep the small-array pool and promote an array without changing its identity. Update allocation, indexing, growth, truncation, copying and garbage collection together. Expand or page the backing store so adjacent long arrays cannot overwrite one another.
2. **Let one ordinary object hold 64 named properties.** OutRun (#63) stopped at property 33. Its initial state has 42 fields. Widen both the property index and the field count. Update the storage stride and every path that reads, writes, copies, enumerates or marks those properties. Enumeration and garbage collection must reach the final field.

## Separate limit found in saved games

The board and software model also share a pool of 960 live objects. Roguelike Dungeon and an earlier Dig Dug build both stopped on allocation 961. That number identifies the first failed allocation. That Dig Dug opening tried to keep 1,100 soil speckles alone. Its Chrome preview also stopped while setting up the drawing context. Dig Dug’s third repair opened in P800 Chrome and passed the KU5P software model with the same 960-object pool.

The two changes above leave the pool at 960. To support these allocations in hardware, measure peak live objects through opening, play and restart first. The current object tables have 1,024 physical rows and use 10-bit indices. Supporting more than 1,024 requires widening the indices and sizing the object, function and garbage-collection tables together. Verify memory fit and timing with the 64-property change included. No larger pool has been verified on the board.

## Before publishing the bitstream

After implementing the RTL, run `make sim` and `.venv/bin/python tests/check_p800_heap_target.py` from the FPGA checkout. This compares model and RTL boundary values. Fill two separate arrays across indices 254, 255 and 1,023. Shrink one, grow it again and check both through existing references. Fill two separate objects through properties 32, 33 and 64. Read and enumerate the fields, copy them and force garbage collection. Verify that element 1,025 and property 65 report a limit without changing a neighbor.

Replay the saved Pac-Man build that stopped at 256 and the OutRun build that stopped on helpOverlayText. Check startup, an original control and restart on the physical board. Publish the matching bitstream, disk and capabilities manifest after implementation and timing checks. Keep the 2,048 native names and the existing Float32 behavior.
