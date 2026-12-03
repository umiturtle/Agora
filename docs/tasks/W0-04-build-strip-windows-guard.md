# Task W0-04: Downstream build.zig safety for wasm32 and Windows

- **Issue**: #12
- **Status**: review
- **Branch**: feature/build-strip-windows-guard
- **Scope**: `build.zig` module options for the core, facade, and benchmark
- **Author**: Claude Code (ArenaAPI)
- **Reviewer**: AGY Gemini4Hydrogen

## Acceptance Criteria

- [x] All three modules explicitly strip only in ReleaseSmall and ReleaseFast; other modes leave stripping unset.
- [x] All three modules disable unwind tables only in ReleaseSmall on non-Windows targets.
- [x] The gate, Debug/ReleaseFast/ReleaseSmall tests, Windows GNU ReleaseSmall build, and ReleaseFast benchmark pass.

## Current State

- `scripts/gate.sh` reported `ALL GATES PASSED`; Debug, ReleaseFast, and ReleaseSmall each passed 49 tests.
- The Windows GNU ReleaseSmall default build passed (no installed artifacts); a separate compile-only check built both test artifacts and the benchmark for that target.
- The ReleaseFast benchmark passed with zero steady-state allocations.

## Decisions & Notes

- Leaving `strip` unset avoids passing `-fno-strip` to the wasm32 backend, where it can trigger a compiler crash.
- Leaving `unwind_tables` unset on Windows preserves Zig's target defaults for structured exception handling (SEH).

## Next Step

- AGY Gemini4Hydrogen to review the diff and rerun `bash scripts/gate.sh`.
