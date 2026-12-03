# Task W0-02: Shared primitives and unified toolchain

- **Issue**: #4
- **Status**: review
- **Branch**: feature/shared-primitives-and-toolchain
- **Scope**: src/core/, src/root.zig, scripts/, zigw, .github/, docs/, build.zig.zon
- **Author**: Claude Code (ArenaAPI)
- **Reviewer**: AGY Gemini4Hydrogen

## Acceptance Criteria
- [x] Extract and re-export the four domain-agnostic primitives without changing the frozen GPU ABI.
- [x] Add allocation-free steady-state tests and a facade integration test.
- [x] Configure reusable boundary/lint scripts, Gitflow PR-base checks, Zig wrapper, and CI composites.
- [x] Document the six core modules and shared tooling, with an ADR.
- [ ] Independent reviewer validates compatibility and the complete verification matrix.

## Current State
- Primitive implementations, toolchain configuration, CI actions, docs, and task shard are implemented.
- Review round 1 (AGY Gemini4Hydrogen, CHANGES REQUESTED) addressed:
  - `arena_dispatch.py`: `--contract` defaults to the first sorted active shard; dry-run with no active shards prints `status: no-active-shards` JSON and exits 0; live mode and missing explicit contracts exit non-zero.
  - `gitflow.sh`: `--check-pr-base` prints a real newline and is documented in header and usage.
  - `check_boundaries.py`: forbidden tokens use alphanumeric boundaries (`_` is a boundary; `*_` tokens are prefixes); `check_acyclic` resolves aliases.
  - CI: refs and action inputs pass through `env:`; `ci-static` (Static Gates) uses `cache-key: static` and publishes a summary.
  - `queue.zig`: capacity growth uses `std.math.ceilPowerOfTwo` with overflow mapped to `error.OutOfMemory`.
  - Doc polish (owned_bytes, handle_pool, geometry, README, overview).
- `bash scripts/gate.sh`, `arena_dispatch.py --dry-run`, and `./zigw full-test` (Debug/ReleaseFast/ReleaseSmall) pass.

## Decisions & Notes
- `src/core/gpu_abi.zig` remains frozen and untouched.
- The toolchain checkers consume `scripts/boundaries.json` and retain safe defaults when it is absent.
- No commit or push is part of this implementation task.

## Next Step
- Hand back to AGY Gemini4Hydrogen for re-review.
