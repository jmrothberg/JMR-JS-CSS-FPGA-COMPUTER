# KU5P JavaScript additions

- [x] `Math.cos`, `Math.sin`, `Math.tan`, `Math.asin`, `Math.acos`, `Math.atan` and `Math.atan2`
- [x] Direct calls through simple, unmodified aliases of Math functions in ordinary scripts
- [x] Radix-4 binary64 division for projection and other JavaScript arithmetic
- [x] `performance.now()` using the animation frame clock
- [x] Canvas scaling, rotation, full `setTransform()`, and nested `save()` / `restore()`
- [x] `Object.keys()` and `Object.entries()`
- [x] Array and object destructuring, including `for (const [key, value] of entries)`
- [x] Object spread, e.g. `{...player, x: 0}`
- [x] Calls to user-defined object methods in versioned game scripts, e.g. `helpers.rnd(lo, hi)`
- [x] Array spread (`[...moves]`), `slice()`, `splice()`, and `shift()` in versioned game scripts
- [x] `find()` and `sort(compareFn)` on arrays in versioned game scripts
- [x] `Array.from()`, `fill()`, `flatMap()`, and `Set` with `add()` / `has()`
- [x] Canvas `globalAlpha`, `strokeRect()`, `ellipse()`, and linear gradients
- [x] Canvas `createRadialGradient()` and `globalCompositeOperation` with `lighter` and `destination-out`
- [x] Canvas pointer events, pointer capture during drags, and `dblclick`
- [x] Keyboard events with `code`, `repeat`, `location`, and a frame-clock `timeStamp`
- [x] Packed `Uint8Array` in ordinary and versioned scripts
- [x] `Int16Array` and `Uint16Array` for grid coordinates, search queues, and parent indices
- [x] `Number.prototype.toFixed()` and integer digit grouping with `toLocaleString("en-US")` for score and currency displays
- [x] Card-backed `Audio` clips with playback, a writable start offset, restart, pause and four overlapping voices
- [x] Audio looping and a continuously advancing `currentTime` readback
- [ ] Skippable card-backed video with `play()`, `pause()`, `ended`, and `error` events for cinematic prompts
- [x] `Math.hypot` and `Math.pow`
- [x] 2,048 names and automatic reuse of temporary text in direct HUD draws
- [x] Direct RGB color packing for changing Canvas styles without string readback
- [x] Automatic paging for eligible large lookup tables and local work queues

Checks refer to the compiler and simulated KU5P. Physical acceptance is pending. Use F8 Host file or `make disk` to compile games. [Game-writing guide](P800.md)
