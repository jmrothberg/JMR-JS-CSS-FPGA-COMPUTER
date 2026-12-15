# Project agent instructions

Follow these project-wide user preferences in every chat:

- [.cursor/rules/single-active-release.mdc](.cursor/rules/single-active-release.mdc)
- [.cursor/rules/phone-diagrams.mdc](.cursor/rules/phone-diagrams.mdc)

Preserve other applicable project and user instructions.

- When I ask to update GitHub, publish directly to the default branch. Work in the existing project directory and skip feature branches and pull requests.
- Only the local Agent_learning coding model authors or edits games. Import approved HTML and artwork unchanged. Fix shared harness, compiler, runtime or FPGA issues at their source. Return game-specific failures to the local model.
- Skip performance measurements and benchmarks unless explicitly requested.

## Agent_learning compiler handoff

Read the [FPGA machine handoff](README.md#fpga-machine-handoff) before importing P800 titles. The host compiler already includes the compact versioned JavaScript pass. Do not reapply KU5P_COMPACT.patch. Use this repository’s compiler and matching Toolbox for board images. Agent_learning can emit different native math IDs. Compare compiled images and packed art before calling a build reproducible. Track compiler fit, software execution and physical play separately.

The HoloChess package is a hardware test. To check the host build with both repositories present, run `.venv/bin/python tests/check_compact_host.py` from this repository. It uses temporary files and does not write to the board, game folders or storage.
