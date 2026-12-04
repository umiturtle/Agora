## Summary

<!-- What does this PR change and why? Link the task shard: docs/tasks/<ID>-<slug>.md -->

## Gitflow

- [ ] Branch name passes `bash scripts/gitflow.sh --check <branch>`
- [ ] Base branch is explicit (`main` is default: pass `--base develop` for `feature/*`, `ai/*`, `arena/*`, or `main` back-merges; pass `--base main` for `release/*`, `hotfix/*`)
- [ ] Issue link (`Closes #<n>` / `Fixes #<n>` / `Resolves #<n>` / `Refs #<n>`) included for non-exempt branches
- [ ] Version sync passes `bash scripts/gitflow.sh --check-release-version <branch>`
- [ ] Task shard `docs/tasks/<ID>-<slug>.md` updated (moved to `docs/tasks/archive/` if done)

## Quality Gate

- [ ] `bash scripts/gate.sh` prints `ALL GATES PASSED` (zero errors, zero warnings)
- [ ] `./zigw full-test` passes (Debug / ReleaseFast / ReleaseSmall)
- [ ] No file exceeds 800 lines; Zig 0.17.1 cheatsheet respected
- [ ] `src/core/` imports only `std` / `builtin`; no domain-specific (NLE/media) code
- [ ] Frozen ABI (`src/core/gpu_abi.zig`) unchanged, or an ADR is included

## Cross-Review (Author != Reviewer)

- Author: <!-- agent / human -->
- Reviewer: <!-- must be a different agent / human -->
- [ ] Reviewer is not the author
- [ ] Reviewer re-ran `bash scripts/gate.sh` locally or verified CI via `bash scripts/ci-logs.sh`
