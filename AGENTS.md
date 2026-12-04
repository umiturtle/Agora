# AGENTS.md — Agora (PureZig 0.17.1 generic UI common core) operating rules

Every AI agent (Arena workers, Claude Code, Antigravity remote agents) and human contributor must follow these rules.

## 0. First 30 seconds

```bash
bash scripts/status.sh      # jj/git state, gitflow classification, active tasks, parallel branches
./zigw quick-test           # Zig 0.17.1 bootstrap + zig build test
bash scripts/gate.sh        # mandatory gate before any push / PR (must print ALL GATES PASSED)
```

## 1. Scope: Agora is a pure generic UI core

- Agora is shared by Zelos and other Zig UI consumers. **No domain-specific code** (no NLE/media types, no `nle_*` modules, no app-specific `QuadKind` values). Consumers use `QuadKind.custom_a` / `custom_b`.
- `src/core/` (`agora_core`) may import only `std` / `builtin` and sibling files. No SDL3, no libc (`link_libc = false`).
- `src/core/gpu_abi.zig` is a **frozen contract**. Changes require an ADR in `docs/decisions/` and Cross-Review.
- Relative parent imports (`@import("../x.zig")`) are banned. Enforced by `scripts/lint_zig017.py` and `scripts/check_boundaries.py`.

## 2. Version control: Jujutsu + Gitflow

- Use Jujutsu (`jj`) colocated with Git. One change per logical unit; describe it with `jj describe`.
- `main` is the default branch on GitHub; PRs for `feature/*`, `ai/*`, and `arena/*` **must explicitly pass `--base develop`** (`gh pr create --base develop ...`).
- Branch / bookmark names follow Gitflow, validated by `bash scripts/gitflow.sh --check <name>`:
  `main`, `develop`, `feature/<slug>`, `release/<x.y.z>`, `hotfix/<x.y.z>`, `ai/<slug>`, `arena/<slug>`.
- Active GitHub rulesets (PR-only emergency admin bypass): `protect-main` (merge-only from `release/*` / `hotfix/*`), `protect-develop` (merge/squash from `feature/*`, `ai/*`, `arena/*`, `main`), and `protect-release-tags` (`v*` tags).
- Agents never push to `main` / `develop` directly and never rewrite other agents' bookmarks. See [docs/RELEASE.md](docs/RELEASE.md) for the release, hotfix, and back-merge cycle (`scripts/release.sh`).

## 3. Cross-Review: Author != Reviewer

- The agent/human that authored a change **must not** approve or merge it.
- A different agent (or a human) reviews the diff, re-runs `bash scripts/gate.sh`, and records the review in the PR.
- The PR template checklist (`.github/PULL_REQUEST_TEMPLATE.md`) must be completed before merge.

## 4. Issue-Driven Development and sharded tasks

- Every change starts from a tracked issue with observable acceptance criteria; no drive-by, untracked implementation work.
- One task = one shard: copy [docs/tasks/TEMPLATE.md](docs/tasks/TEMPLATE.md) to `docs/tasks/<ID>-<slug>.md` and record `Issue`, `Status`, `Branch`, `Scope`, `Author`, and a distinct `Reviewer`.
- Keep the shard's progress and next step current. Never create root `TODO.md`, `PROGRESS.md`, or `memory.md` (rejected by `scripts/check-docs.py`).
- When a task is complete and reviewed, move its file to `docs/tasks/archive/`; archive shards are excluded from the active-task radar.

## 5. Coding constraints

- **Zig 0.17.1 only**: follow [docs/ZIG_017_CHEATSHEET.md](docs/ZIG_017_CHEATSHEET.md).
- **800-line limit** per file; keep nesting shallow with early `return` and helpers.
- **Memory**: tests use `std.testing.allocator` (leak count 0). Steady-state paths are verified with `ZeroAllocGuard` (`deny_alloc = true`).
- `zig fmt` clean: `./zigw fmt --check src/ build.zig build.zig.zon`.

## 6. CI inspection

Arena sandboxes cannot download raw logs (`gh run view --log` fails). Use `bash scripts/ci-logs.sh [run_id]`, which reads the Check Run summaries mirrored by `scripts/publish-check-run-summary.js`.
