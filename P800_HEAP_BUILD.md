# KU5P heap capacities

| Ordinary JavaScript value | Capacity |
| --- | --- |
| Short array | 32 elements |
| Promoted array | 1,024 elements per array, 128 promoted arrays |
| Object | 64 named properties per object |

Array promotion preserves existing references. Object lookup and garbage collection walk occupied slots. For dense numeric buffers, the packed typed arrays use HyperRAM.

Run `make sim` followed by `.venv/bin/python tests/check_heap_capacity.py` to check the software VM and RTL at the boundaries. The checks cover adjacent arrays and objects, shrink and regrowth, enumeration, copying, collection and overflow.

The [release manifest](build/capabilities.json) identifies the installed-file pair and its timing result.
