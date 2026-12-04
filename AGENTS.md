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

## 7. Multi-Agent Parallel Execution Playbook (External Agents & Contributors)

This workflow lets multiple independent AI agents or contributors implement non-overlapping issues concurrently without colliding in the primary checkout or bypassing Gitflow guards:

1. **Reconnaissance & Claim**: Run `bash scripts/status.sh` and `gh issue list --state open`. Pick an issue whose dependencies are merged and whose **Exclusive File Scope** does not overlap any open PR or active `docs/tasks/*.md` shard. Comment on the issue when claiming it.
2. **Isolated Worktree**: Create a dedicated worktree from fresh `origin/develop` (keep the main repo checkout clean):
   ```bash
   git fetch origin --prune
   git worktree add -b feature/<slug> /tmp/wt-agora-<slug> origin/develop
   ```
3. **Sharded Task Memory**: Copy `docs/tasks/TEMPLATE.md` to `docs/tasks/<ID>-<slug>.md` with `Issue`, `Status: in_progress`, `Branch`, `Scope`, and `Author`. Update checkpoints on milestones so interrupted sessions can resume cleanly.
4. **Local Mechanical Gates**: Run full local verification inside the worktree before opening a PR:
   ```bash
   bash scripts/gate.sh
   bash scripts/release.sh --self-test
   ./zigw full-test
   ```
5. **Independent Cross-Review (`Author != Reviewer`)**: Have a distinct reviewer (separate agent/session or human) inspect `git diff --cached` and re-run `bash scripts/gate.sh`. Fix every review finding and re-verify locally before pushing.
6. **Explicit `--base develop` PR & CI Watch**: `main` is GitHub's default branch, so feature PRs must pass `--base develop` (and include `Closes #<issue>` plus `.github/PULL_REQUEST_TEMPLATE.md` checks). Monitor checks reactively (`gh pr checks <num> --watch --interval 15`); inspect failures with `bash scripts/ci-logs.sh <run_id>`.
7. **Worktree-Safe Merge & Cleanup**: Merge ONLY after all required checks pass and `mergeStateStatus == "CLEAN"`. Run `gh pr merge <num> --merge` (**omit `--delete-branch`** inside a linked worktree; repository `delete_branch_on_merge: true` removes the remote branch automatically). Then remove the worktree and fast-forward local `develop` / `main`:
   ```bash
   git worktree remove /tmp/wt-agora-<slug> && git worktree prune
   git branch -D feature/<slug> && git fetch origin --prune
   ```
8. **Release Cycle**: Cut releases from `origin/develop` (or hotfixes from `origin/main`) with `bash scripts/release.sh --prepare <x.y.z> [--hotfix]`, merge `--base main` (`protect-main` enforces merge commits), run `bash scripts/release.sh --tag <x.y.z>`, and let `.github/workflows/release.yml` publish archives and open the `main -> develop` back-merge PR.

