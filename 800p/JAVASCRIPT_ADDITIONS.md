# JavaScript features inherited from KU5P

This table records the upstream KU5P results. See the [800p status](README.md) for A200T checks. The Rev C bitstream is for the KU5P only.

## Rev C feature parity

**F8 → Host file** and `make disk` compile on the host. The FPGA runs the resulting `.JSH` without a host. **Compile** in Finder is a separate compiler on the card. Running a host-built program does not establish that Finder can compile its original source.

The Finder column describes the standalone compiler in `storage/` and `build/development.img`. “Direct” means no host translation of the application source. A verified file transfer does not by itself confirm physical execution.

| Feature | Ubuntu host | Finder Compile (release disk) | KU5P model / RTL simulation | Physical Rev C |
|---|---|---|---|---|
| Ordinary arithmetic, bitwise operations and shifts | Direct | Direct | Device test in `check_device_compiler.py` | Pending |
| Versioned JavaScript (`"use ku5p 1"`): records, destructuring, spread, arrays, sets | Direct | Prepare first; outside the numeric buffer subset expect `LOWERJS` | Host output tested; prepared exceptions tested | Pending |
| Trig, `hypot`, `pow`, simple Math aliases, `performance.now()` | Direct | Direct in ordinary scripts; aliases must be top-level and called directly | Staged alias, `hypot`, `pow`, clock and local parameters passed | Pending |
| Eight typed array constructors, with native views, fill and copy in ordinary host scripts | Direct | All eight indexed constructor cases passed in isolation. Use a host build for the full native API. | Native types passed in `check_native_js_cpu.py`. See the Finder notes below. | Pending |
| Ordinary `try`, `catch`, `finally`, `throw` | Direct | Raw exception handling fails in the staged compiler. Use the host compiler. | Nested throws passed with host bytecode | Pending |
| Large mixed arrays and wide records | Direct | Use a host build for verified behavior | 120 fields, 2,048 elements and additional live objects passed | Pending |
| Packed `Uint8Array`, `Int16Array`, `Uint16Array` | Direct | Direct | Staged grid, signed values and bounds passed | Pending |
| Packed `Int32Array`, `Uint32Array`, fractional `Float32Array` | Direct | Direct in ordinary scripts and straight-line numeric `var` scripts with the version directive | Staged copy, fill and index updates passed in both modes | Pending |
| Private integer lookups, including −1, 1023 and 1024 | Automatic | Direct for a private empty record indexed by a single local integer key | Staged in-range and fallback keys passed | Pending |
| Paged tables and queues, `toFixed`, grouped scores | Automatic | Prepare first | Host output tested | Pending |
| Transforms, nested state, ellipses and general compositing | Direct | Prepare first; full parity unverified | Host pixels matched Chrome and RTL | Pending |
| HSL gradient stops, RGBA, computed RGB, `globalAlpha` | Direct | Direct for named Canvas contexts using `fillRect`; use host build for sprite sheets | Staged linear gradient, opacity and computed color pixels passed | Pending |
| Keyboard metadata, pointer events and capture | Direct | Prepare first; full parity unverified | See `check_game_input.py` | Pending |
| WAV playback, overlap, pause and restart | Direct | Use host build; raw parity unverified | Host playback controls passed | Pending |
| Large sprite banks, HUD text reuse and loader name protection | Automatic | Host optimizations not guaranteed | See `check_loader_names.py` and `check_media_release.py` | Pending |
| Card-backed video | Not implemented | Not implemented | Not implemented | Not available |

“Prepare first” means translating a JavaScript block with [lower_ku5p.py](tools/lower_ku5p.py) before the card compiler sees it. Use `--resident` for a resident-v2 drawing block. This still requires a host and is subject to the [standalone compiler limits](board/KU5P.md#versioned-javascript). Do not recompile a host-built title in Finder to test a feature that requires preparation.

“Staged” means `python tests/check_device_compiler.py --source-stages` ran the card compiler's JavaScript under Node with in-memory card I/O, then the KU5P model and Verilated RTL ran the emitted bytecode. Without `--source-stages`, the [device tests](tests/check_device_compiler.py) run the compiler binaries themselves in the model. Neither is a physical board test.

**Finder source checks.** With the current card compiler stages running under Node and their output running in the software model, each of the eight ordinary typed constructors passed an isolated indexed read, write and `byteLength` check. The compiler uses packed helpers for six types and emitted native constructors for `Int8Array` and `Float64Array`. A `Float64Array.subarray` write reached the parent. These checks cover individual operations.

**Use the host compiler for exceptions.** In the same staged check, the following raw source returned 0. The emitted instructions contained no exception opcodes. The host compiler emitted `TRY_PUSH`, `THROW` and `TRY_POP` and returned 42. Throwing from a called function showed the same difference.

```js
var out = 0;
try { throw 41; } catch (error) { out = error + 1; }
```

The matched compiler binaries passed `KUMIX` with raw source in the model. The resulting resident program passed the value and pixel checks in both the model and RTL after Finder loaded the Toolbox. A separate standalone check passed for alpha-only fills and local `Math` and `performance` parameters.

Run `python tools/card_runtime.py --write` to regenerate the Finder native table from the [JSB instruction definitions](functional_model/jsb_format.py) and update the runtime sizes and CRCs in both compiler stages. Run `python tools/card_runtime.py` to verify them. Then run `make disk && make audit` to rebuild the compiler, manifest, programs and image together.

The FPGA host compiler and Finder Compile share native math IDs for supported calls. In ordinary scripts, simple aliases such as `var length2D = Math.hypot` work when all references are direct calls and the binding is unambiguous. Calls with more than two inputs reduce left to right using the scaled hardware norm, avoiding overflow from squaring large coordinates. The disk retains `KUMATH.JS` for compatibility. These compilation paths no longer inject its software math routines.

The new buffer, palette and lookup changes use existing Rev C instructions. Recompile affected programs with the matching tools. Keep the current bitstream. Compare the [shared media case](tests/check_media_release.py) with [Chrome](tests/check_p800_native_media.py) and the [layout cases](tests/check_game_layout.py). Mark a physical pass only after checking the matching program on the board.

## Game features

### Ordinary scripts compiled on the host

Use these features directly in a normal game script with the Rev C bitstream `0365efa5…`, the matching Toolbox and the host compiler. Canvas effects, formatting and storage may use compiler-supplied JavaScript running on the CPU. Hardware support for an operation and acceptance of a source construct by Finder Compile are separate questions.

| Area | Supported operations |
|---|---|
| Language | Numbers, booleans, byte strings, `null`, `undefined`, objects, arrays, functions, closures, classes, `new`, `this`, loops, array `for…of`, `switch`, short-circuit logic, arithmetic, bitwise operators and shifts. |
| Exceptions | Hardware `try`, `catch`, `finally` and explicit `throw`, including across function calls. Up to 32 active handlers. A hardware fault is separate from a JavaScript exception. |
| Binary64 math | `Math.sqrt`, `sin`, `cos`, `tan`, `asin`, `acos`, `atan`, `atan2`, `exp`, `log`, `pow`, `hypot`. Use `Math.pow(a,b)` instead of the unsupported `**` operator. The FPGA host compiler combines multi-input `hypot` calls using the scaled two-input operation. |
| Numeric helpers | `Math.abs`, `min`, `max`, `floor`, `ceil`, `round`, `trunc`, `sign`, `random`, `imul`, `clz32`. Constants include `Math.PI`, `E`, `SQRT2`, `SQRT1_2`, `LN2`, `LN10`, `LOG2E`, `LOG10E`. |
| Number and text | `Number.isInteger`, `isFinite`, `isNaN`, `isSafeInteger`, `Number()`, `String()`, `parseInt`, `parseFloat`, `toFixed`, grouped integer scores with `toLocaleString("en-US")`, byte-string operations, `JSON.parse` / `stringify` and `localStorage`. |
| Native typed buffers | `Uint8Array`, `Int8Array`, `Uint16Array`, `Int16Array`, `Uint32Array`, `Int32Array`, `Float32Array`, `Float64Array`. Construct by length or from another typed array. Index, `fill`, copy with `set`, share storage with `subarray` and read `length`, `byteLength`, `byteOffset` and instance `BYTES_PER_ELEMENT`. |
| Ordinary host helpers | `Object.keys(record)`, `Object.entries(record)`, `list.shift()`, `padStart`, zero-argument `toString()` and literal string `repeat`. |
| Larger state | Objects can exceed 64 fields and 960 live objects. Preallocate `new Array(n)` for up to 65,535 entries. The 24 MiB external heap is shared. See [allocation rules](P800_HEAP_BUILD.md) for descriptor limits and reuse. |
| Calls | The host compiler handles extra locals past 16 and extra arguments for direct named calls. Keep indirect calls within 16 arguments. Simple unmodified Math aliases work when every use is a direct call. |
| Frame and input | `performance.now()`, `Date.now()` and callback timestamps use the frame clock. Keyboard events include `code`, `repeat`, `location` and `timeStamp`. Mouse, pointer events, drag capture and `dblclick` are available. |
| Drawing | One 800 × 600 canvas. Text, paths, rectangles, arcs, ellipses, sprite crops, transforms, gradients, computed RGB, HSL stops, RGBA, `globalAlpha` and `source-over`, `lighter`, `destination-out`. Use the full renderer for nested state. Images expose dimensions and readiness. |
| Sound | Four PSG channels and four overlapping PCM voices. Card WAV playback supports pause, loop, seek, restart and `currentTime`. |

### Optional versioned logic

Place `<script data-ku5p-logic>` before the drawing script and start its body with `"use ku5p 1";`. The host supports block bindings, arrows, default parameters, destructuring, spread, methods, `Object.keys`, `Object.entries`, `Array.from`, `slice`, `splice`, `shift`, `unshift`, `map`, `filter`, `find`, stable comparator sorting, `flatMap` and `Set`. See [the example and full collection list](P800.md#javascript-by-script-block).

The versioned frontend accepts packed `Uint8Array`, `Uint16Array`, `Int16Array`, `Uint32Array`, `Int32Array`, `Float32Array`. Use an ordinary script for `Int8Array`, `Float64Array`, native buffer views and copies, Math aliases and constants beyond `Math.PI`. Call Math functions directly inside versioned logic. Share numeric and boolean results with the drawing script.

### Remaining boundaries

The target provides an offline Canvas and Toolbox environment. Browser page layout, networking, promises, `async` / `await`, WebGL, Web Audio and card video are outside this release. [Native CPU tests](tests/check_native_js_cpu.py), [math dispatch](tests/check_math_dispatch.py) and [local storage for function calls](tests/check_spill_calls.py) compare compiled programs in the model and RTL. Physical acceptance is a separate step.
