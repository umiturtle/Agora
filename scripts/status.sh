#!/usr/bin/env bash
# Agora agent status & parallel radar (Jujutsu + Git aware). Read-only except for a safe
# cold-restore sync of a plain-git checkout that is strictly behind its remote.
set -euo pipefail
REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$REPO_ROOT"

HAS_JJ=0
if command -v jj >/dev/null 2>&1 && [[ -d .jj ]]; then HAS_JJ=1; fi

if (( HAS_JJ )); then
  jj git fetch --quiet >/dev/null 2>&1 || true
  CUR="$(jj log -r @ --no-graph -T 'bookmarks.map(|x| x.name()).join(" ")' 2>/dev/null || true)"
  [[ -z "$CUR" ]] && CUR="$(jj log -r @- --no-graph -T 'bookmarks.map(|x| x.name()).join(" ")' 2>/dev/null || true)"
  CUR="${CUR:-(no bookmark)}"
  echo "=== Agora Agent Status (jj bookmark: ${CUR}) ==="
  jj status 2>/dev/null || true
  echo "--- Recent changes ---"
  jj log -r '::@' --limit 5 2>/dev/null || true
else
  CUR="$(git branch --show-current 2>/dev/null || true)"
  CUR="${CUR:-detached}"
  git fetch --prune --quiet origin 2>/dev/null || true
  if [[ "$CUR" != "detached" ]] && git rev-parse --verify "origin/${CUR}" >/dev/null 2>&1; then
    LOCAL_HEAD="$(git rev-parse HEAD)"
    REMOTE_HEAD="$(git rev-parse "origin/${CUR}")"
    if [[ "$LOCAL_HEAD" != "$REMOTE_HEAD" ]] && git merge-base --is-ancestor "$LOCAL_HEAD" "$REMOTE_HEAD" 2>/dev/null \
       && [[ -z "$(git status --porcelain)" ]]; then
      echo "[auto-sync] Cold restore detected; fast-forwarding to origin/${CUR}"
      git merge --ff-only --quiet "origin/${CUR}" || true
    fi
  fi
  echo "=== Agora Agent Status (git branch: ${CUR}) ==="
  git status -s || true
fi

echo "--- Gitflow ---"
bash scripts/gitflow.sh 2>&1 || true

echo "--- Active Tasks (docs/tasks/*.md, excluding TEMPLATE.md and archive/) ---"
shopt -s nullglob
found=0
for f in docs/tasks/*.md; do
  [[ "$(basename "$f")" == "TEMPLATE.md" ]] && continue
  found=1
  st="$(grep -m1 '^- \*\*Status\*\*:' "$f" | sed 's/^- \*\*Status\*\*: *//' || true)"
  br="$(grep -m1 '^- \*\*Branch\*\*:' "$f" | sed 's/^- \*\*Branch\*\*: *//' || true)"
  sc="$(grep -m1 '^- \*\*Scope\*\*:' "$f" | sed 's/^- \*\*Scope\*\*: *//' || true)"
  echo "  $(basename "$f"): status=${st:-?} branch=${br:-?} scope=${sc:-?}"
done
(( found )) || echo "  (none)"

echo "--- Remote Parallel Branches ---"
git for-each-ref --sort=-committerdate --format='  %(refname:short) (%(committerdate:relative))' refs/remotes/origin/ 2>/dev/null \
  | grep -vE 'origin/(HEAD|main)$' || echo "  (none)"
