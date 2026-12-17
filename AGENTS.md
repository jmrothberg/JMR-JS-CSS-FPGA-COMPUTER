# Project agent instructions

## Main only for both boards

- Use the existing checkout at `~/JMR-JS-CSS-FPGA-COMPUTER` on this workstation. Work on `main` for both KU5P (root) and A200T (`800p/`). Keep their latest source, RTL, storage, matching images, packages and documentation together.
- Do not create feature branches, worktrees, separate clones or pull requests. When asked to update GitHub, reconcile local changes with `origin/main`, preserve unrelated work, commit directly on `main` and push to `origin/main`. Verify the local and GitHub commit IDs match and report anything left unpublished.
- A published disk image and a physical USB card are separate. Verify the card contents before claiming it is current. Never infer a card write from a Git push or FPGA update.

Follow these project-wide user preferences in every chat:

- [.cursor/rules/single-active-release.mdc](.cursor/rules/single-active-release.mdc)
- [.cursor/rules/phone-diagrams.mdc](.cursor/rules/phone-diagrams.mdc)

Preserve other applicable project and user instructions.

- Only the local Agent_learning coding model authors or edits games. Import approved HTML and artwork unchanged. Fix shared harness, compiler, runtime or FPGA issues at their source. Return game-specific failures to the local model.
- Skip performance measurements and benchmarks unless explicitly requested.

## Agent_learning compiler handoff

Read the [FPGA machine handoff](README.md#fpga-machine-handoff) before importing P800 titles. The host compiler already includes the compact versioned JavaScript pass. Do not reapply KU5P_COMPACT.patch. Use this repository’s compiler and matching Toolbox for board images. Agent_learning can emit different native math IDs. Compare compiled images and packed art before calling a build reproducible. Track compiler fit, software execution and physical play separately.

The HoloChess package is a hardware test. To check the host build with both repositories present, run `.venv/bin/python tests/check_compact_host.py` from this repository. It uses temporary files and does not write to the board, game folders or storage.
