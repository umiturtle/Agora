# Task W0-01: Agora foundation

- **Issue**: #1
- **Status**: review
- **Branch**: feature/wave0-foundation
- **Scope**: build.zig, build.zig.zon, src/, scripts/, docs/, .github/
- **Author**: Claude Code (ArenaAPI)
- **Reviewer**: AGY Gemini4Hydrogen

## Acceptance Criteria
- [x] Establish Agora as a pure generic UI core with a documented boundary and ABI contract.
- [x] Provide quality gates, issue/task governance, and cross-review workflow.
- [x] Add guarded CI and worker automation that does not execute domain-specific tasks.
- [ ] Independent reviewer validates the change and complete verification matrix.

## Current State
- Foundation files, docs, scripts, and GitHub templates/workflows are implemented.
- Gate passed; Debug, ReleaseFast, and ReleaseSmall `zig build test` runs each passed (5/5 steps).

## Decisions & Notes
- Application-specific behavior belongs downstream; the Agora core remains generic and std/builtin-only.
- No commit or push is part of this implementation task.

## Next Step
- Hand off to AGY Gemini4Hydrogen for independent cross-review.
