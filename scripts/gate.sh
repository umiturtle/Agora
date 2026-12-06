#!/usr/bin/env bash
# Agora quality gate — must print "ALL GATES PASSED" before any push / PR.
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"

echo "[1/7] Zig 0.17.1 lint / 800-line limit / module boundaries..."
python3 scripts/lint_zig017.py src build.zig

echo "[2/7] Unidirectional DAG boundary check..."
python3 scripts/check_boundaries.py src

echo "[3/7] Docs governance (sharded tasks + local links)..."
python3 scripts/check-docs.py

echo "[4/7] Gitflow, release, and binary audit self-tests..."
bash scripts/gitflow.sh --self-test
bash scripts/release.sh --self-test
python3 scripts/check-binary-opt.py --self-test

echo "[5/7] zig fmt --check..."
./zigw fmt --check src/ build.zig build.zig.zon

echo "[6/7] direct zig test..."
./zigw quick-test

if [[ -d zig-out ]] && command -v spirv-val >/dev/null 2>&1 && find zig-out -name "*.spv" -print -quit | grep -q .; then
  echo "[7/7] spirv-val..."
  while IFS= read -r -d "" spv; do
    spirv-val --target-env vulkan1.2 "$spv"
  done < <(find zig-out -name "*.spv" -print0)
else
  echo "[7/7] spirv-val skipped (no .spv artifacts or spirv-val not installed)"
fi
echo "ALL GATES PASSED"
