# Task W0-06: Formalize pure-Gitflow guards and automated release cycle

- **Issue**: #18
- **Status**: review
- **Branch**: feature/release-cycle-and-branch-guards
- **Scope**: scripts/, .github/, CHANGELOG.md, docs/, AGENTS.md
- **Author**: AGY Release Builder
- **Reviewer**: Independent Research Subagent

## Acceptance Criteria

- [x] `scripts/gitflow.sh` rejects `#0` (`#[1-9][0-9]*`), adds `--check-release-version <head>` and `--check-tag <tag>`, and covers them dynamically in `--self-test`.
- [x] `scripts/release.sh` (`<= 220` lines, executable) provides `--status`, `--verify`, `--prepare [--hotfix]`, `--tag`, `--back-merge`, and `--self-test`.
- [x] `.github/workflows/ci.yml` runs `release.sh --self-test`, `--check-release-version`, and `origin/main` ancestry checks on `release/*`/`hotfix/*` -> `main` PRs.
- [x] `.github/workflows/release.yml` verifies tagged `v*` commits against `origin/main` + `gate.sh`, builds `agora-<version>.tar.gz` + `zig fetch` hash + `SHA256SUMS`, publishes with `.github/release.yml` fallback, and opens automated `main -> develop` back-merge PRs.
- [x] `CHANGELOG.md`, `docs/RELEASE.md`, `AGENTS.md`, and `.github/PULL_REQUEST_TEMPLATE.md` document the `main`-default Gitflow rulesets and release cycle.
- [x] `bash scripts/gate.sh && bash scripts/release.sh --self-test && ./zigw full-test` pass cleanly.

## Current State

- Implemented all release automation, Gitflow version/tag/ancestry guards, changelog, release guide, and governance docs in `/tmp/wt-agora-release-cycle`.
- Addressed independent review (`REQUEST_CHANGES`) fixes: strict SemVer 2.0.0 validation, `.pre` verification & preservation in `src/root.zig`, in-memory `--prepare` validation before branch switch, full `origin/main` validation in `--tag`, SIGPIPE-free tag checks, least-privilege `release.yml` job permissions + relative `zig fetch`, and fork-safe PR ancestry fetch in `ci.yml`.
- Verified `bash scripts/gate.sh`, `bash scripts/release.sh --self-test`, `./zigw full-test`, and YAML syntax validation.

## Decisions & Notes

- `gitflow.sh` and `release.sh` strip `//` comments safely outside quoted strings, validate SemVer 2.0.0 strictly before git branch mutations, and check `.pre` on `std.SemanticVersion` in `src/root.zig`.
- `.github/workflows/release.yml` uses least-privilege job permissions (`contents: read` top-level), invokes `zig fetch "$TARBALL"` directly, appends `.github/release.yml` categories via `--notes-file notes.md --generate-notes`, and downgrades blocked back-merge PR creation to a workflow warning.

## Next Step

- Re-submit for independent cross-review approval (`Reviewer` != `Author`) before committing and opening PR to `develop` (`Closes #18`).
