#!/usr/bin/env bash
# Agora pure-Gitflow release helper (status, verify, prepare, tag, back-merge, self-test).
set -euo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$REPO_ROOT"

SEMVER_RE='^(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)(-((0|[1-9][0-9]*|[0-9]*[A-Za-z-][0-9A-Za-z-]*)(\.(0|[1-9][0-9]*|[0-9]*[A-Za-z-][0-9A-Za-z-]*))*))?$'
is_semver() { [[ "$1" =~ $SEMVER_RE ]]; }

read_zon_version() {
    python3 -c 'import re, sys
t = re.sub(r"\"(?:\\.|[^\"\\])*\"|//[^\n]*", lambda m: m.group(0) if m.group(0).startswith("\"") else "", sys.stdin.read())
m = re.search(r"\.version\s*=\s*\"([^\"]+)\"", t)
sys.exit("error: missing .version in build.zig.zon") if not m else print(m.group(1))'
}

usage() {
    cat <<'EOF'
Usage: scripts/release.sh <subcommand>
  --status                     Show branch, main/develop SHAs, ahead count, latest tag, build.zig.zon version
  --verify <x.y.z>             Validate SemVer, run gitflow.sh --check-tag v<x.y.z>, and print git status
  --prepare <x.y.z> [--hotfix] Create release/<x.y.z> (from origin/develop) or hotfix/<x.y.z> (from origin/main)
  --tag <x.y.z>                Verify origin/main files, create annotated tag v<x.y.z>, and push to origin
  --back-merge <x.y.z>         Open main -> develop PR via gh if origin/main is not an ancestor of origin/develop
  --self-test                  Non-destructively validate SemVer checks and --verify/--prepare rejections
EOF
}

cmd_status() {
    git fetch --tags --prune --quiet origin 2>/dev/null || echo "warning: git fetch origin failed (local refs)" >&2
    local branch l_main o_main l_dev o_dev ahead latest cur
    branch=$(git branch --show-current 2>/dev/null || true); branch=${branch:-detached}
    l_main=$(git rev-parse --short main 2>/dev/null || echo "missing")
    o_main=$(git rev-parse --short origin/main 2>/dev/null || echo "missing")
    l_dev=$(git rev-parse --short develop 2>/dev/null || echo "missing")
    o_dev=$(git rev-parse --short origin/develop 2>/dev/null || echo "missing")
    ahead=$(git rev-list --count origin/main..origin/develop 2>/dev/null || echo "?")
    latest=$(git tag -l 'v*' --sort=-v:refname | sed -n '1p')
    cur=$(read_zon_version < build.zig.zon) || return 1
    cat <<EOF
=== Agora Release Status ===
branch:        $branch
main:          $l_main (origin/main: $o_main)
develop:       $l_dev (origin/develop: $o_dev)
ahead:         $ahead commit(s) in origin/main..origin/develop
latest tag:    ${latest:-none}
build.zig.zon: $cur
EOF
}

cmd_verify() {
    local ver=${1:-}
    is_semver "$ver" || { echo "error: invalid SemVer '$ver' (expected SemVer 2.0.0)" >&2; return 1; }
    bash scripts/gitflow.sh --check-tag "v$ver" || return 1
    local st
    st=$(git status --short) || return 1
    [[ -n "$st" ]] && printf 'working tree:\n%s\n' "$st" || echo "working tree: clean"
}

cmd_prepare() {
    local ver="" hotfix=0 arg
    for arg in "$@"; do
        case "$arg" in
            --hotfix) hotfix=1 ;;
            -*) echo "error: unknown option '$arg'" >&2; return 2 ;;
            *) [[ -z "$ver" ]] || { echo "error: unexpected argument '$arg'" >&2; return 2; }; ver=$arg ;;
        esac
    done
    is_semver "$ver" || { echo "error: invalid SemVer '$ver' (expected SemVer 2.0.0)" >&2; return 1; }
    [[ -z "$(git status --porcelain)" ]] || { echo "error: working tree must be clean before --prepare" >&2; return 1; }

    git fetch --tags --prune origin || return 1
    local branch base_ref tmpdir
    if (( hotfix )); then branch="hotfix/$ver"; base_ref="origin/main"; else branch="release/$ver"; base_ref="origin/develop"; fi
    git show-ref --verify --quiet "refs/heads/$branch" && { echo "error: local branch '$branch' already exists" >&2; return 1; }
    git show-ref --verify --quiet "refs/remotes/origin/$branch" && { echo "error: remote branch 'origin/$branch' already exists" >&2; return 1; }
    git show-ref --verify --quiet "refs/tags/v$ver" && { echo "error: tag 'v$ver' already exists" >&2; return 1; }
    [[ -z "$(git ls-remote --tags origin "refs/tags/v$ver")" ]] || { echo "error: tag v$ver already exists on origin" >&2; return 1; }

    tmpdir=$(mktemp -d)
    trap 'rm -rf "${tmpdir:-}"; trap - RETURN' RETURN
    python3 - "$ver" "$base_ref" "$tmpdir" <<'PY' || return 1
import datetime, pathlib, re, subprocess, sys
ver, base_ref, out = sys.argv[1], sys.argv[2], pathlib.Path(sys.argv[3])
core, _, pre = ver.split("+", 1)[0].partition("-")
major, minor, patch = (int(x) for x in core.split("."))
git_show = lambda p: subprocess.check_output(["git", "show", f"{base_ref}:{p}"], text=True, encoding="utf-8")

zon_src, zc = git_show("build.zig.zon"), 0
def repl_zon(m):
    global zc
    if m.group(1) is None: return m.group(0)
    zc += 1; return f'{m.group(2)}"{ver}"'
zon_new = re.sub(r'//[^\n]*|((\.version\s*=\s*)"[^"]*")|"(?:\\.|[^"\\])*"', repl_zon, zon_src)
if zc != 1: sys.exit("error: failed to locate uncommented .version in build.zig.zon")

root_src = git_show("src/root.zig")
m_ver = re.search(r'(?m)^([ \t]*)pub\s+const\s+version\s*=\s*std\.SemanticVersion\s*\{([^}]*)\};', root_src)
if not m_ver: sys.exit("error: missing 'pub const version' in src/root.zig")
indent, body = m_ver.group(1), m_ver.group(2)
if "\n" in body:
    fi_m = re.search(r"\n([ \t]+)\.", body)
    fi = fi_m.group(1) if fi_m else indent + "    "
    lines = [f"{fi}.major = {major},", f"{fi}.minor = {minor},", f"{fi}.patch = {patch},"] + ([f'{fi}.pre = "{pre}",'] if pre else [])
    ver_decl = f"{indent}pub const version = std.SemanticVersion{{\n" + "\n".join(lines) + f"\n{indent}}};"
else:
    ver_decl = f"{indent}pub const version = std.SemanticVersion{{ .major = {major}, .minor = {minor}, .patch = {patch}" + (f', .pre = "{pre}"' if pre else "") + " };"
root_new = root_src[:m_ver.start()] + ver_decl + root_src[m_ver.end():]
pre_chk = f'    try std.testing.expectEqualStrings("{pre}", version.pre.?);\n' if pre else "    try std.testing.expect(version.pre == null);\n"
test_decl = f'test "version is {ver}" {{\n    try std.testing.expectEqual(@as(usize, {major}), version.major);\n    try std.testing.expectEqual(@as(usize, {minor}), version.minor);\n    try std.testing.expectEqual(@as(usize, {patch}), version.patch);\n{pre_chk}}}'
root_new, n2 = re.subn(r'(?m)^test\s+"version is [^"]+"\s*\{[^}]*\}', test_decl, root_new, count=1)
if n2 != 1: sys.exit("error: failed to update version test in src/root.zig")

if subprocess.run(["git", "cat-file", "-e", f"{base_ref}:CHANGELOG.md"], stderr=subprocess.DEVNULL).returncode == 0:
    cl_new = git_show("CHANGELOG.md")
    if not re.search(rf"^## \[v?{re.escape(ver)}\](?:\s|$)", cl_new, re.MULTILINE):
        today = datetime.datetime.now(datetime.timezone.utc).strftime("%Y-%m-%d")
        cl_new, nc = re.subn(r"^(## \[Unreleased\][^\n]*\n)\n*", rf"\1\n## [{ver}] - {today}\n\n", cl_new, count=1, flags=re.MULTILINE)
        if nc != 1 or not re.search(rf"^## \[v?{re.escape(ver)}\](?:\s|$)", cl_new, re.MULTILINE):
            sys.exit("error: CHANGELOG.md missing '## [Unreleased]' heading")
    (out / "CHANGELOG.md").write_text(cl_new, encoding="utf-8")
(out / "build.zig.zon").write_text(zon_new, encoding="utf-8")
(out / "root.zig").write_text(root_new, encoding="utf-8")
PY

    git switch -c "$branch" "$base_ref" || return 1
    mv "$tmpdir/build.zig.zon" build.zig.zon && mv "$tmpdir/root.zig" src/root.zig
    [[ -f "$tmpdir/CHANGELOG.md" ]] && mv "$tmpdir/CHANGELOG.md" CHANGELOG.md
    ./zigw fmt src/root.zig build.zig.zon || return 1

    local issue_hint=""
    (( hotfix )) && issue_hint=$'\n  (Include "Closes #<issue>" in the PR body for hotfix/*)'
    cat <<EOF
Prepared $branch from $base_ref for Agora v$ver.
Next steps:
  1. Review CHANGELOG.md and archive finished docs/tasks/*.md shards into docs/tasks/archive/
  2. bash scripts/gate.sh && ./zigw full-test
  3. git add -A && git commit -m "chore(release): prepare Agora v$ver" && git push -u origin $branch
  4. gh pr create --base main --head $branch --title "$branch: Agora v$ver"$issue_hint
  5. After merge to main: bash scripts/release.sh --tag $ver
EOF
}

cmd_tag() {
    local ver=${1:-}
    is_semver "$ver" || { echo "error: invalid SemVer '$ver'" >&2; return 1; }
    git fetch --tags --prune origin || return 1
    python3 - "$ver" <<'PY' || return 1
import re, subprocess, sys
ver = sys.argv[1]
strip_c = lambda s: re.sub(r'"(?:\\.|[^"\\])*"|//[^\n]*', lambda m: m.group(0) if m.group(0).startswith('"') else "", s)
git_show = lambda p: subprocess.check_output(["git", "show", f"origin/main:{p}"], text=True, encoding="utf-8")
errs, core_pre = [], ver.split("+", 1)[0]
core, _, pre_raw = core_pre.partition("-")
exp_pre, exp_t = (pre_raw if "-" in core_pre else None), tuple(int(x) for x in core.split("."))
m_z = re.search(r'\.version\s*=\s*"([^"]+)"', strip_c(git_show("build.zig.zon")))
if not m_z or m_z.group(1) != ver: errs.append(f"origin/main:build.zig.zon .version != {ver!r}")
m_r = re.search(r"pub\s+const\s+version\s*=\s*std\.SemanticVersion\s*\{([^}]*)\}", strip_c(git_show("src/root.zig")), re.DOTALL)
if not m_r: errs.append("origin/main:src/root.zig missing version")
else:
    body = m_r.group(1)
    vals = {f: int(m.group(1)) for f in ("major", "minor", "patch") if (m := re.search(rf"\.{f}\s*=\s*(\d+)", body))}
    if len(vals) != 3 or (vals["major"], vals["minor"], vals["patch"]) != exp_t: errs.append(f"origin/main:src/root.zig core != {exp_t}")
    mp, mn, ma = re.search(r'\.pre\s*=\s*"([^"]*)"', body), re.search(r"\.pre\s*=\s*null\b", body), re.search(r"\.pre\s*=", body)
    if exp_pre is not None and (not mp or mp.group(1) != exp_pre): errs.append(f"origin/main:src/root.zig .pre != {exp_pre!r}")
    elif exp_pre is None and ma and not mn: errs.append("origin/main:src/root.zig .pre must be absent or null")
try:
    if not re.search(rf"^## \[v?{re.escape(ver)}\](?:\s|$)", git_show("CHANGELOG.md"), re.MULTILINE): errs.append(f"origin/main:CHANGELOG.md missing heading for {ver}")
except subprocess.CalledProcessError: errs.append("origin/main:CHANGELOG.md missing")
if errs: [print(f"ERROR: {e}", file=sys.stderr) for e in errs]; sys.exit(1)
PY
    git rev-parse -q --verify "refs/tags/v$ver" >/dev/null 2>&1 && { echo "error: local tag v$ver already exists" >&2; return 1; }
    [[ -z "$(git ls-remote --tags origin "refs/tags/v$ver")" ]] || { echo "error: remote tag v$ver already exists on origin" >&2; return 1; }
    git tag -a "v$ver" origin/main -m "Agora v$ver" || return 1
    git push origin "v$ver" || return 1
    echo "OK tagged and pushed v$ver at origin/main ($(git rev-parse --short origin/main))"
}

cmd_back_merge() {
    local ver=${1:-}
    is_semver "$ver" || { echo "error: invalid SemVer '$ver'" >&2; return 1; }
    git fetch --prune origin || return 1
    git merge-base --is-ancestor origin/main origin/develop && { echo "OK: origin/main is already an ancestor of origin/develop"; return 0; }
    local existing
    existing=$(gh pr list --base develop --head main --state open --json url --jq '.[0].url // ""' || true)
    [[ -n "$existing" ]] && { echo "OK: back-merge PR already open: $existing"; return 0; }
    gh pr create --base develop --head main --title "chore(release): back-merge main (v${ver}) into develop" --body "Gitflow back-merge of \`main\` (v${ver}) into \`develop\`." || return 1
}

cmd_self_test() {
    local cur bad head_before
    cur=$(read_zon_version < build.zig.zon) || return 1
    cmd_verify "$cur" >/dev/null || { echo "FAIL: --verify $cur should pass" >&2; return 1; }
    head_before=$(git rev-parse --abbrev-ref HEAD 2>/dev/null || true)
    for bad in bad 99.99.99 0.2.3.4 0.2.3-. 01.0.0; do
        if cmd_verify "$bad" >/dev/null 2>&1; then echo "FAIL: --verify $bad should fail" >&2; return 1; fi
    done
    for bad in 0.2.3.4 0.2.3-. 01.0.0; do
        if cmd_prepare "$bad" >/dev/null 2>&1; then echo "FAIL: --prepare $bad should fail" >&2; return 1; fi
    done
    [[ "$(git rev-parse --abbrev-ref HEAD 2>/dev/null || true)" == "$head_before" ]] || { echo "FAIL: branch changed during --self-test" >&2; return 1; }
    echo "OK release.sh self-test (version=$cur)"
}

case "${1:-}" in
    --status) shift; [[ $# -eq 0 ]] || { usage >&2; exit 2; }; cmd_status ;;
    --verify) shift; [[ $# -eq 1 ]] || { usage >&2; exit 2; }; cmd_verify "$1" ;;
    --prepare) shift; [[ $# -ge 1 && $# -le 2 ]] || { usage >&2; exit 2; }; cmd_prepare "$@" ;;
    --tag) shift; [[ $# -eq 1 ]] || { usage >&2; exit 2; }; cmd_tag "$1" ;;
    --back-merge) shift; [[ $# -eq 1 ]] || { usage >&2; exit 2; }; cmd_back_merge "$1" ;;
    --self-test) shift; [[ $# -eq 0 ]] || { usage >&2; exit 2; }; cmd_self_test ;;
    --help|-h) usage ;;
    *) usage >&2; exit 2 ;;
esac
