# Next Rev C KU5P bitstream

Scope is the next 800 × 600 KU5P release for native JavaScript, Finder, and /800png games. The board repository lists nine open feature groups. This checklist also includes the packed-array issue found by the game harness and a release check for capabilities that may be absent from the flashed image.

## JavaScript and game API checklist

| Priority | Feature | Acceptance |
|---|---|---|
| 1 | Packed Uint8Array in ordinary game scripts | Lower ordinary-script construction through the existing packed-byte path. Until it works end to end, reject it with a source-line diagnostic. Verify zero initialization and reads and writes across index 32, index 128, and beyond. Verify host and on-device behavior, including a room map or voxel grid. |
| 1 | Int16Array and Uint16Array | Verify signed and unsigned values, byte order, lane and page boundaries, zero initialization, conversion on writes, and bounds behavior. Exercise a search queue or 3D coordinate table. |
| 1 | Calls to user-defined object methods in versioned scripts | Support calls such as helpers.rnd(lo, hi). Verify the receiver, method lookup, arguments, and returned value. |
| 1 | Array spread, slice(), splice(), and shift() in versioned scripts | Verify insertion and removal, order, length, return values, omitted arguments, and sparse arrays beyond the first page. |
| 2 | Keyboard event metadata | Verify consistent code, repeat, location, and frame-clock timeStamp. Cover held keys, releases, left and right modifiers, and existing keyCode callers. |
| 2 | Canvas pointer events, pointer capture, and dblclick | Verify a drag continues outside the game canvas while captured, releases cleanly, and uses the same coordinates as rendering. Check existing mouse input and Finder menus. |
| 2 | Radial gradients and compositing | Add createRadialGradient() and globalCompositeOperation modes lighter and destination-out. Verify palette output, clipping, overlap, and save/restore. |
| 2 | Number formatting | Add Number.prototype.toFixed() and decimal digit grouping for scores and currency. Define the grouping API and check precision, carry, negative values, and output length. |
| 3 | Card-backed audio looping and advancing currentTime | Verify progression during playback, freeze on pause, seek and restart, loop wrap, and four overlapping voices with existing PCM clips. |
| 3 | Skippable card-backed video | Agree on the card format and decoding path. Verify play(), pause(), ended, error, skip back into play, and a readable fallback for missing or corrupt media. Check sustained storage and display behavior on the physical board. |

The repository already marks basic WAV playback, writable start offset, pause, restart, and four overlapping voices as implemented. It also marks affine transforms, nested save/restore, alpha, strokeRect(), ellipse(), and linear gradients as implemented. Include those in the physical smoke tests so the release record says what the flashed board actually supports. The repository's published package has RTL and routed-timing results. Its physical acceptance is listed as pending.

## Limits to keep visible

- Ordinary objects have 32 properties and ordinary arrays have up to 128 elements. Use the existing managed storage or paged arrays for larger data. Improve compiler diagnostics at the point where ordinary syntax would silently select an unintended storage type.
- The ordinary name table has 1,024 entries. Repeatedly formatting new color or HUD strings can exhaust it. Keep fixed colors and numerical alpha in raster loops. Test long-running string churn before considering a larger table. The versioned path already has managed text, subject to its flattening and native conversion limits.
- Keep the game interface at 800 × 600 and the Finder menu in rows 0–21. Battlezone firing and OutRun off-road recovery were gameplay failures after startup. They belong in game acceptance rather than in the RTL change list.

## What lets /800png prompts get shorter

Packed arrays in ordinary scripts have the most direct payoff. Generated shooters and voxel games can use familiar grid code instead of choosing between paged arrays and a separate logic module. Ordinary-script support would also avoid the misleading runtime fault where a buffer is treated as a record and fails at key 32. The versioned collections and object-method work will reduce instructions for games that use the versioned frontend. Keyboard and pointer parity can remove the corresponding input workarounds after the browser player, FPGA runtime, and harness agree on their behavior.

For each capability, retire the prompt rule only after the compiler, browser preview, and board contract agree and the harness has a focused replay. The opening prompt can then state the game objective, the 800 × 600 canvas, the Finder menu reservation, and the local sprite and input conventions. Supply rules specific to the requested features, such as audio or persistence, only when relevant. Keep capacity limits and unsupported syntax in compiler diagnostics where possible.

### Additional work worth considering

1. **A machine-readable release capability manifest.** Generate it from the compiler, Toolbox, and RTL release inputs. Record the supported JavaScript modes, available APIs, and limits for the matched bitstream and disk. Let the harness load that manifest instead of maintaining a separate capabilities list in its prompt.
2. **Source locations and resource counts for native failures.** Map a faulting instruction back to the HTML/JavaScript line and report the relevant allocation, property key, or limit. Use the same diagnostic in the preview, F8 host compilation, and device workflow where available. This can prevent repeated blind repairs without expanding the bitstream's resource budgets.
3. **Reclaim discarded external buffers when evidence warrants it.** The current external allocator reclaims reservations at program exit. If long-running worlds or editors exhaust memory even after reusing buffers, add a conformance case for repeated allocation and release before changing the allocator.

Media, gradients, and compositing are mainly visual or audio improvements. They only shorten prompts that ask for those features. Prioritize ordinary packed arrays, input consistency, and compiler diagnostics for the next harness improvement.

## Release and board acceptance

1. Record the source commit and the currently installed bitstream and disk identities if available. Keep the old matched bitstream and disk for rollback.
2. Update the host compiler, device compiler or supported device workflow, model, RTL, and Toolbox together where the feature requires them. Record which changes only require recompiling titles or reminting the Toolbox and disk.
3. Add a focused conformance case for each feature. Run the Python hardware model and Verilated checks. Use the existing make targets for the VM, modern language, JavaScript games, media, display, device compiler, game copy, live replacement, and JTAG storage. Rebuild and audit the disk.
4. Build with the Rev C KU5P Vivado flow. Verify routed setup and hold timing and review the existing CDC findings for audio payload transfer, HDMI reset, and pixel-domain reset. Re-run the vendor HyperRAM model where the features change memory usage or access.
5. On the actual board, verify cold boot, HDMI and Finder, keyboard and mouse, JTAG microSD transfer, and representative /800png games. Exercise packed maps, checkpoint controls, save/reopen, sound, and any video included in this release.
6. Publish the matching build/board/js_ku5p.bit, build/development.img, checksums, and a feature list with separate model, RTL, and physical-board results. Remint Toolbox and game sidecars from the same source revision.

## Sources

- [KU5P JavaScript feature checklist](JAVASCRIPT_ADDITIONS.md)
- [KU5P board specifications and verification](board/KU5P.md)
- [KU5P build targets](Makefile)
