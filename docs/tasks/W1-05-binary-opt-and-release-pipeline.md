# Task W1-05: Optimize release binaries, add binary audit gate, and upgrade multi-target release pipeline

- **Issue**: #26
- **Status**: review
- **Branch**: feature/binary-opt-release-pipeline
- **Scope**: build.zig, scripts/, .github/, docs/
- **Author**: Antigravity-Executor
- **Reviewer**: Agora W1-05 Cross-Reviewer

## Acceptance Criteria

- [x] Apply Zig 0.17.1 release linker/codegen optimizations (`link_function_sections`, `link_data_sections`, `link_gc_sections`, `discard_local_symbols` on non-freestanding, `dead_strip_dylibs` on macOS, `lto = .full` on non-libc Linux `ReleaseSmall`) in `build.zig` while keeping `wasm32` strip safety and Windows SEH `unwind_tables`.
- [x] Add `bench-bin` and `lib` install steps in `build.zig` for real cross-target and `wasm32-freestanding` verification.
- [x] Add `scripts/check-binary-opt.py` (`--self-test`, format magic checks, stripped/no-libc ELF checks, cross-OS/domain string leak checks, Markdown report) and wire into `scripts/gate.sh` and CI.
- [x] Upgrade `.github/workflows/release.yml` `verify` and `publish` jobs for multi-target `ReleaseSmall`/`ReleaseFast`, `wasm32-freestanding` `lib` check, `SHA256SUMS` verification, and binary audit notes.
- [x] Document the pipeline update in `docs/RELEASE.md`.

## Current State

- Implemented all optimizations, `lib` + `bench-bin` steps, `scripts/check-binary-opt.py`, workflow upgrades, and `docs/RELEASE.md`.
- Addressed Agora W1-05 Cross-Reviewer `REQUEST_CHANGES` findings: wired real `zig build lib -Dtarget=wasm32-freestanding` compilation, added binary magic + glibc/musl regex + expanded `--self-test` coverage, and updated this shard.
- Verified `bash scripts/gate.sh`, `bash scripts/release.sh --self-test`, `./zigw build lib -Dtarget=wasm32-freestanding -Doptimize=ReleaseSmall`, 4-target `check-binary-opt.py`, and `./zigw full-test`.

## Decisions & Notes

- Only set `lto = .full` on non-libc Linux `ReleaseSmall` (`compile.root_module.link_libc == false`); never enable LTO on macOS, Windows GNU, or `wasm32-freestanding`.
- Keep `strip = true` on `.small`/`.fast` (`null` otherwise, never `false` for `wasm32-freestanding`) and keep default `unwind_tables` on Windows for SEH.

## Next Step

- Re-submit for final `APPROVE` from Agora W1-05 Cross-Reviewer, commit, open PR `--base develop` (`Closes #26`), and merge cleanly after CI.
