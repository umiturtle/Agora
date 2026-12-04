# Changelog

All notable changes to Agora are documented in this file.

The format follows [Keep a Changelog](https://keepachangelog.com/en/1.1.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [Unreleased]

### Added
- Automated pure-Gitflow release cycle (`scripts/release.sh`, `.github/workflows/release.yml`, `.github/release.yml`, and `docs/RELEASE.md`) covering `--status`, `--verify`, `--prepare [--hotfix]`, `--tag`, `--back-merge`, tarball packaging, `zig fetch` hash calculation, `SHA256SUMS`, and automated `main -> develop` back-merge PRs.
- Version and tag consistency checks (`--check-release-version`, `--check-tag`) in `scripts/gitflow.sh` verifying `build.zig.zon`, `src/root.zig`, and `CHANGELOG.md`, plus `origin/main` ancestry enforcement in `.github/workflows/ci.yml`.

### Changed
- Tightened `scripts/gitflow.sh` PR issue-link validation to require `#[1-9][0-9]*` (rejecting `#0`) and updated `AGENTS.md` and `.github/PULL_REQUEST_TEMPLATE.md` for `main` as the default GitHub branch.

## [0.2.2] - 2026-12-03

### Fixed
- **W0-04 (#12, PR #13)**: Downstream `build.zig` safety — leave `strip` unset (`?bool = null`) outside `ReleaseSmall`/`ReleaseFast` (preventing wasm32 `-fno-strip` compiler SEGV) and preserve Windows `unwind_tables` SEH defaults in `ReleaseSmall`.

### Added
- **W0-05 (#14, PR #15)**: Enforce Gitflow + Issue-Driven PR validation (`--check-pr-issue`, `PR_BODY` via `env:`, `pull_request.types: [..., edited]`) and add `--init` to `scripts/gitflow.sh`.

### Verified
- `bash scripts/gate.sh` (`ALL GATES PASSED`: 5 facade + 44 core tests) and 3-OS CI 8/8 green.

## [0.2.1] - 2026-12-03

### Added
- **W0-03 (#8, PR #9)**: Added `zig build bench` (`src/bench_main.zig`) simulating 1,000 warmed frames at 120Hz under `ZeroAllocGuard` with zero steady-state allocations and deterministic painter-order checksums, plus Linux CI benchmark execution.
- Expanded property and boundary unit tests across `src/core/gpu_abi.zig`, `src/core/geometry.zig`, `src/core/handle_pool.zig`, `src/core/owned_bytes.zig`, and `src/core/queue.zig`.

## [0.2.0] - 2026-12-03

### Added
- **W0-01 (#1, PR #2)**: Initial PureZig 0.17.1 generic UI common core (`agora_core` and `agora` facade, `link_libc = false`), frozen Wave 0 GPU ABI (`src/core/gpu_abi.zig`), `ZeroAllocGuard` (`src/core/test_harness.zig`), quality gates (`zigw`, `scripts/gate.sh`, `scripts/lint_zig017.py`, `scripts/check_boundaries.py`, `scripts/check-docs.py`, `scripts/gitflow.sh`, `scripts/status.sh`), 3-OS CI matrix, hardened `ai-worker.yml`, and Issue-Driven + Cross-Review governance (`AGENTS.md`, `CLAUDE.md`, `docs/ZIG_017_CHEATSHEET.md`, ADR 0001).
- **W0-02 (#4, PR #5)**: Extracted four domain-agnostic primitives into `src/core/` (`handle_pool.zig`, `queue.zig`, `geometry.zig`, `owned_bytes.zig`) with `ZeroAllocGuard` steady-state tests, added `scripts/boundaries.json` config-driven DAG/token enforcement, unified CI composite actions (`.github/actions/setup-zig`, `.github/actions/publish-summary`), and recorded ADR 0002.

[Unreleased]: https://github.com/umiturtle/Agora/compare/v0.2.2...develop
[0.2.2]: https://github.com/umiturtle/Agora/compare/v0.2.1...v0.2.2
[0.2.1]: https://github.com/umiturtle/Agora/compare/v0.2.0...v0.2.1
[0.2.0]: https://github.com/umiturtle/Agora/releases/tag/v0.2.0
