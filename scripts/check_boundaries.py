#!/usr/bin/env python3
"""Agora: standalone unidirectional module DAG boundary checker.

Rules:
  - src/core/**   : may import only std / builtin and sibling .zig files (no '..').
  - src/*.zig     : may import std / builtin / agora_core (the facade), no '..'.
  - No module may import NLE- or SDL-specific code: Agora is a pure generic UI core.
  - The declared DAG itself must be acyclic.
"""
import pathlib
import re
import sys

# module -> allowed named-module imports
DAG = {
    "core": {"std", "builtin"},
    "<root>": {"std", "builtin", "agora_core"},
}
# named module -> DAG node it resolves to
MODULE_ALIASES = {"agora_core": "core"}
FORBIDDEN_TOKENS = [re.compile(token, re.IGNORECASE) for token in (r"\bnle_capi\b", r"\bnle_core\b", r"\bvideo_nv12\b", r"\bwaveform\b", r"\bsdl3\b")]
IMPORT_RE = re.compile(r'@import\("([^"]+)"\)')


def check_acyclic() -> list:
    edges = {m: {MODULE_ALIASES[t] for t in deps if t in MODULE_ALIASES} for m, deps in DAG.items()}
    errors, state = [], {}

    def visit(n, stack):
        if state.get(n) == 1:
            errors.append(f"[DAG] cycle detected: {' -> '.join(stack + [n])}")
            return
        if state.get(n) == 2:
            return
        state[n] = 1
        for d in edges.get(n, ()):
            visit(d, stack + [n])
        state[n] = 2

    for n in edges:
        visit(n, [])
    return errors


def main() -> int:
    src_dir = pathlib.Path(sys.argv[1] if len(sys.argv) > 1 else "src")
    violations = check_acyclic()
    if not src_dir.exists():
        print("check_boundaries: OK (no src)")
        return 0
    for f in sorted(src_dir.rglob("*.zig")):
        rel = f.relative_to(src_dir)
        mod = rel.parts[0] if len(rel.parts) > 1 else "<root>"
        allowed = DAG.get(mod)
        if allowed is None:
            violations.append(f"{f}: [DAG] module '{mod}' is not declared in check_boundaries.py")
            continue
        for lineno, line in enumerate(f.read_text(encoding="utf-8").splitlines(), 1):
            code = line.split("//", 1)[0]
            for tok in FORBIDDEN_TOKENS:
                if tok.search(code):
                    violations.append(f"{f}:{lineno}: [GENERIC] domain-specific token {tok!r} is forbidden in Agora")
            for m in IMPORT_RE.finditer(code):
                target = m.group(1)
                if target.endswith((".zig", ".zon", ".spv")):
                    if ".." in pathlib.PurePosixPath(target).parts:
                        violations.append(f"{f}:{lineno}: [DAG] relative parent import '..' is banned ({target})")
                    continue
                if target not in allowed:
                    violations.append(
                        f"{f}:{lineno}: [DAG] '{mod}' -> '{target}' is not allowed (allowed: {sorted(allowed)})"
                    )
    if violations:
        print("\n".join(violations), file=sys.stderr)
        return 1
    print("check_boundaries: OK")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
