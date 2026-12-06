# Agora Release & Branch Protection Guide

Agora follows **pure Gitflow** with `main` as the default branch on GitHub and `develop` as the integration branch.

## 1. Branch Model & GitHub Rulesets

| Ref / Pattern | Ruleset | Merge / Push Policy | Notes |
| :--- | :--- | :--- | :--- |
| `main` (default) | `protect-main` | **Merge-only PRs** (`release/*`, `hotfix/*`) | Preserves exact release merge history; PR-only emergency admin bypass |
| `develop` | `protect-develop` | **Merge or squash PRs** (`feature/*`, `ai/*`, `arena/*`, `main`) | Pass `--base develop` explicitly when opening PRs; PR-only emergency admin bypass |
| `v*` | `protect-release-tags` | Immutable release tags | Prevents tag deletion/mutation after release |

Automated PR and release checks enforce:
- Branch naming and allowed `base <- head` pairs via [`scripts/gitflow.sh`](../scripts/gitflow.sh) (`--check-pr-base`).
- Issue links (`Closes #<n>`, `Fixes #<n>`, `Resolves #<n>`, `Refs #<n>` with `#[1-9][0-9]*`) on non-exempt branches (`--check-pr-issue`).
- Version synchronization across [`build.zig.zon`](../build.zig.zon), [`src/root.zig`](../src/root.zig), and [`CHANGELOG.md`](../CHANGELOG.md) (`--check-release-version` on PRs, `--check-tag` on tags).
- `origin/main` ancestry on `release/*` / `hotfix/*` PRs targeting `main` (in [`.github/workflows/ci.yml`](../.github/workflows/ci.yml)) and on tagged release commits (in [`.github/workflows/release.yml`](../.github/workflows/release.yml)).

## 2. Pre-Release Checks

```bash
bash scripts/release.sh --status        # main/develop SHAs, ahead count, latest v* tag, build.zig.zon version
bash scripts/release.sh --verify 0.2.2  # check SemVer, v0.2.2 tag sync, and working tree status
```

## 3. Standard Release Cycle (`develop` -> `main` -> `vX.Y.Z` -> `develop`)

1. **Prepare the release branch** from a clean working tree:
   ```bash
   bash scripts/release.sh --prepare 0.2.3
   ```
   Creates `release/0.2.3` from `origin/develop`, updates `build.zig.zon`, `src/root.zig` (`version` + test), and inserts `## [0.2.3] - YYYY-MM-DD` under `## [Unreleased]` in `CHANGELOG.md`.
2. **Finalize release prep**: move completed shards from `docs/tasks/` to `docs/tasks/archive/` and curate the `[0.2.3]` notes in `CHANGELOG.md`.
3. **Run gates and tests**:
   ```bash
   bash scripts/gate.sh && ./zigw full-test
   ```
4. **Open release PR to `main`** (requires an independent reviewer, `Author != Reviewer`):
   ```bash
   git add -A && git commit -m "chore(release): prepare Agora v0.2.3"
   git push -u origin release/0.2.3
   gh pr create --base main --head release/0.2.3 --title "release/0.2.3: Agora v0.2.3"
   ```
   Merge using a **merge commit** (enforced by `protect-main`).
5. **Tag `origin/main` and trigger automated publishing**:
   ```bash
   bash scripts/release.sh --tag 0.2.3
   ```
   Pushing annotated tag `v0.2.3` triggers [`.github/workflows/release.yml`](../.github/workflows/release.yml), which:
   - Verifies tag format, version sync, `origin/main` ancestry, `spirv-tools` + `bash scripts/gate.sh`, `ReleaseFast` & `ReleaseSmall` test matrices, `zig build lib -Dtarget=wasm32-freestanding -Doptimize=ReleaseSmall`, and [`scripts/check-binary-opt.py`](../scripts/check-binary-opt.py) audits across Linux/macOS/Windows `agora-bench` binaries.
   - Packages `dist/agora-0.2.3.tar.gz`, computes the `zig fetch` hash and verifies `dist/SHA256SUMS`, publishes the GitHub Release (including the `CHANGELOG.md` notes, `.agora` `build.zig.zon` snippet, and binary audit table, falling back to `.github/release.yml` generated notes if empty).
   - Opens an automated `main -> develop` back-merge PR when `origin/main` is not yet an ancestor of `origin/develop`.
6. **Manual back-merge fallback** (if the automated PR step was skipped or blocked):
   ```bash
   bash scripts/release.sh --back-merge 0.2.3
   ```

## 4. Hotfix Cycle (`main` -> `hotfix/<x.y.z>` -> `main` -> `vX.Y.Z` -> `develop`)

1. Start from `origin/main` using `--hotfix`:
   ```bash
   bash scripts/release.sh --prepare 0.2.3 --hotfix
   ```
2. Apply the scoped fix, link the tracking issue (`Closes #<n>` is required for `hotfix/*` PRs), run `bash scripts/gate.sh && ./zigw full-test`, and open a merge-only PR with `--base main`.
3. After merging to `main`, run `bash scripts/release.sh --tag 0.2.3` and merge the resulting `main -> develop` back-merge PR.
