# KU5P JavaScript additions

- [x] `Math.cos`, `Math.sin`, and `Math.atan2`
- [x] `performance.now()` using the animation frame clock
- [x] Canvas scaling, rotation, full `setTransform()`, and nested `save()` / `restore()`
- [x] `Object.keys()` and `Object.entries()`
- [x] Array and object destructuring, including `for (const [key, value] of entries)`
- [x] Object spread, e.g. `{...player, x: 0}`
- [ ] Calls to user-defined object methods in versioned game scripts, e.g. `helpers.rnd(lo, hi)`
- [ ] Array spread (`[...moves]`), `slice()`, `splice()`, and `shift()` in versioned game scripts
- [x] `find()` and `sort(compareFn)` on arrays in versioned game scripts
- [x] `Array.from()`, `fill()`, `flatMap()`, and `Set` with `add()` / `has()`
- [x] Canvas `globalAlpha`, `strokeRect()`, `ellipse()`, and linear gradients
- [ ] Canvas `createRadialGradient()` and `globalCompositeOperation` with `lighter` and `destination-out`
- [ ] Canvas pointer events, pointer capture during drags, and `dblclick`
- [ ] Keyboard events with `code`, `repeat`, `location`, and a frame-clock `timeStamp`
- [ ] `Int16Array` and `Uint16Array` for grid coordinates, search queues, and parent indices
- [ ] `Number.prototype.toFixed()` and decimal digit grouping for score and currency displays
- [x] Card-backed `Audio` clips with playback, a writable start offset, restart, pause and four overlapping voices
- [ ] Audio looping and a continuously advancing `currentTime` readback
- [ ] Skippable card-backed video with `play()`, `pause()`, `ended`, and `error` events for cinematic prompts
- [x] `Math.hypot` and `Math.pow`

The checked features run on the native Value64 VM. Use the ordinary game script for Canvas and audio, and `"use ku5p 1";` for destructuring, object spread and collections. The media bitstream exposes four PCM voices and a palette-aware span renderer. [Game-writing guide](P800.md)
