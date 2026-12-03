# Task W0-03: 120Hz ZeroAllocGuard benchmark and expanded property tests

- **Issue**: #8
- **Status**: review
- **Branch**: feature/bench-and-property-tests
- **Scope**: src/bench_main.zig, src/core/, build.zig, .github/workflows/ci.yml, README.md
- **Author**: Claude Code (ArenaAPI)
- **Reviewer**: AGY Gemini4Hydrogen

## Acceptance Criteria

- [x] `zig build bench` runs 1,000 warmed frames under `ZeroAllocGuard` and reports zero allocation attempts and a deterministic workload checksum.
- [x] Cover GPU flag boundaries, stable painter ordering, and quad byte serialization without changing the frozen ABI.
- [x] Cover DPI and clipping edges, color rounding and invalid input, generational pool reuse and capacity, multi-producer FIFO, and exactly-once ownership transfer.
- [x] Run the ReleaseFast benchmark in the Linux CI job.
- [ ] Independent reviewer verifies the diff and acceptance criteria.

## Current State

- Benchmark and test coverage are implemented; `zig build bench` and `./zigw quick-test` pass.

## Decisions & Notes

- The benchmark runs without sleeps. The deterministic summary includes the simulated quad rate at 120Hz and a checksum of the native-endian painter-ordered records; measured timing is reported separately and is not a CI threshold.
- `HandlePool.tryAcquire` never grows the pool, and `PhysicalRect.clampTo` clips to explicit viewport bounds without altering signed coordinate conversion.
- GPU ABI layouts and fields are unchanged. No commit or push is part of this task.

## Next Step

- Request independent review from AGY Gemini4Hydrogen.
