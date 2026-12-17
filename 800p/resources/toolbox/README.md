# Resident Toolbox

`toolbox.js`, `ui.js`, `session.js` and `documents.js` are linked in that order into the resident library. The `*_client.js` files supply optional code embedded in applications. The DAMAGE example demonstrates repainting from a background cache.

Run `python3 tools/sync_toolbox_clients.py --write` after editing client modules, then `make disk` from the project root to rebuild the library and applications.
