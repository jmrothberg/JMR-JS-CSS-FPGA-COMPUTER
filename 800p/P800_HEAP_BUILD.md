# A200T 800p game memory

The A200T caches object and array slots in BRAM, with full backing in HyperRAM. Larger allocations use a separate external heap. The following budgets apply to ordinary scripts compiled on the host. See the [language guide](P800.md#javascript-by-script-block) for the separate managed collections in versioned logic.

| Data | Cached slot space | HyperRAM allocation |
|---|---|---|
| Objects | 960 objects with 64 named slots each | Wider objects can use an overflow record. There are 4,096 overflow object descriptors with up to 1,024 properties per overflow record. |
| Arrays | 1,536 short rows of 32 elements and 128 long rows of 1,024 | `new Array(n)` with `n > 1024` allocates externally. Up to 4,096 overflow arrays can hold up to 65,535 elements each, subject to available memory. |
| Typed arrays | 512 descriptors shared by arrays and views | All eight element types. A `subarray` shares storage and uses a descriptor. A copy needs new storage. |

The 24 MiB hardware heap region includes descriptors and data for all three rows. The release specifies a 16 MiB typed-array budget. These maxima cannot all be allocated at once. The other 8 MiB of JavaScript memory serves the Toolbox and versioned runtime. The 16 MiB art bank is separate.

## Choosing storage

- For a 128 × 128 map, allocate `new Uint8Array(128 * 128)` once and index it with `y * 128 + x`. Use `fill(0)` to reset it. For one distance per display column, use `new Float32Array(800)`.
- For mixed values or references, preallocate `new Array(2048)` and track how many entries are active. Growing a small array with repeated pushes follows a different path. The compiler can page eligible queues automatically.
- Keep related fields together. A 65th field or a 961st live object can use external storage. Large numbers of distinct names can exhaust the separate symbol budget.
- Reuse external allocations across rounds. The hardware allocator resets at program launch. Dropping a reference or restarting a round inside the game does not reclaim its external reservation.

## Verification

From the project root with the simulator built, run the following checks.

```sh
.venv/bin/python tests/check_p800_heap_target.py
.venv/bin/python tests/check_native_js_cpu.py
.venv/bin/python tests/check_spill_calls.py
```

The first test checks cached indexing, resizing, aliases and neighboring values. The second compares the software model with Verilated RTL using a 120-field object, a 2,048-element array, 1,100 live objects, 1,800 live arrays and a 100,000-element typed buffer. The last checks local variables beyond 16 slots and captured bindings. These are functional cases. Physical board acceptance is tracked separately in [the release notes](NEXT_BITSTREAM.md).
