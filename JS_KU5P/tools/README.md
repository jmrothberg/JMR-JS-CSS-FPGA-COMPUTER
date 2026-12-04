# KU5P tools

Use the [KU5P guide](../README.md) for the make targets and simulator setup.

- `make_sd_image.py` builds the KU5P FAT32 image from `storage/` and compiles HTML applications into JSH programs.
- `toolbox_linker.py`, `toolbox_state.py` and `toolbox_manifest.py` generate the resident instructions, per-application state layout and link manifest. `sync_toolbox_clients.py` updates the source clients.
- `selfhost.py` builds and tests the standalone compiler chain. `lower_ku5p.py` prepares a versioned JavaScript file for compilation on the machine.
- `audit_toolbox_release.py` checks the disk programs, resident bank identity and system resources against the sources.
- `gui_runtime.py` checks the KU5P source and disk at GUI start. `simulator_provenance.py` checks the Verilator executable against its build inputs.
- `build_paint_resources.py` and `build_system_resources.py` generate the MacPaint and system resource files.
