#!/usr/bin/env python3
"""Configurable unidirectional module DAG and domain-boundary checker."""
import json
import pathlib
import re
import sys

ROOT = pathlib.Path(__file__).resolve().parent.parent
DEFAULTS = {
    "max_lines": 800,
    "dag": {"core": ["std", "builtin"]},
    "forbidden_tokens": ["nle_core", "nle_capi", "sdl3", "waveform", "video_nv12", "zts_", "tauri", "webkit", "webview2", "gtk"],
}
IMPORT_RE = re.compile(r'@import\("([^"\n]+)"\)')


def load_config():
    config_path = ROOT / "scripts" / "boundaries.json"
    if not config_path.exists():
        return DEFAULTS
    try:
        with config_path.open(encoding="utf-8") as f:
            supplied = json.load(f)
        config = dict(DEFAULTS)
        config.update(supplied)
        config["dag"] = supplied.get("dag", DEFAULTS["dag"])
        return config
    except (OSError, json.JSONDecodeError, TypeError) as exc:
        print(f"check_boundaries: invalid boundaries.json: {exc}", file=sys.stderr)
        raise SystemExit(2)


def remove_comments(text: str) -> str:
    """Mask line and nested block comments while preserving strings and line numbers."""
    out, i, state, depth = [], 0, "code", 0
    while i < len(text):
        ch = text[i]
        nxt = text[i + 1] if i + 1 < len(text) else ""
        if state == "line":
            if ch == "\n":
                out.append("\n")
                state = "code"
            else:
                out.append(" ")
            i += 1
        elif state == "block":
            if ch == "/" and nxt == "*":
                depth += 1
                out.extend("  ")
                i += 2
            elif ch == "*" and nxt == "/":
                depth -= 1
                out.extend("  ")
                i += 2
                if depth == 0:
                    state = "code"
            else:
                out.append("\n" if ch == "\n" else " ")
                i += 1
        elif state == "string":
            out.append(ch)
            if ch == "\\" and i + 1 < len(text):
                out.append(text[i + 1])
                i += 2
            else:
                if ch == '"':
                    state = "code"
                i += 1
        else:
            if ch == "/" and nxt == "/":
                out.extend("  ")
                i += 2
                state = "line"
            elif ch == "/" and nxt == "*":
                out.extend("  ")
                i += 2
                state, depth = "block", 1
            else:
                out.append(ch)
                if ch == '"':
                    state = "string"
                i += 1
    return "".join(out)


def code_only(text: str) -> str:
    """Remove comments and quoted literals for identifier-token scans."""
    text = remove_comments(text)
    return re.sub(r'"(?:\\.|[^"\\])*"', '""', text)


def compile_token(tok: str) -> re.Pattern:
    """Match a token bounded by non-alphanumerics; `_` counts as a boundary (SDL3_Init, gtk_window_new).

    Tokens ending in `_` are prefixes (zts_ matches zts_handle_tag)."""
    return re.compile(r"(?<![A-Za-z0-9])" + re.escape(tok) + ("" if tok.endswith("_") else r"(?![A-Za-z0-9])"),
                      re.IGNORECASE)


def check_acyclic(dag: dict, aliases: dict | None = None) -> list:
    aliases = aliases or {}
    errors, state = [], {}

    def visit(node, stack):
        if state.get(node) == 1:
            errors.append(f"[DAG] cycle detected: {' -> '.join(stack + [node])}")
            return
        if state.get(node) == 2:
            return
        state[node] = 1
        for dep in dag.get(node, []):
            dep = aliases.get(dep, dep)
            if dep in dag:
                visit(dep, stack + [node])
        state[node] = 2

    for node in dag:
        visit(node, [])
    return errors


def main() -> int:
    config = load_config()
    src_dir = pathlib.Path(sys.argv[1] if len(sys.argv) > 1 else "src")
    dag = config.get("dag", DEFAULTS["dag"])
    aliases = {name: name for name in dag}
    aliases["agora_core"] = "core"
    allowed_modules = {name: set(deps) for name, deps in dag.items()}
    allowed_modules["<root>"] = set(config.get("root_imports", ["std", "builtin", "agora_core"]))
    errors = check_acyclic(dag, aliases)
    forbidden = [compile_token(str(token))
                 for token in config.get("forbidden_tokens", DEFAULTS["forbidden_tokens"])]
    if not src_dir.exists():
        print("check_boundaries: OK (no src)")
        return 0
    for path in sorted(src_dir.rglob("*.zig")):
        rel = path.relative_to(src_dir)
        module = rel.parts[0] if len(rel.parts) > 1 else "<root>"
        allowed = allowed_modules.get(module)
        if allowed is None:
            errors.append(f"{path}: [DAG] module '{module}' is not declared in boundaries.json")
            continue
        original = remove_comments(path.read_text(encoding="utf-8"))
        code = code_only(original)
        for lineno, line in enumerate(code.splitlines(), 1):
            for token in forbidden:
                if token.search(line):
                    errors.append(f"{path}:{lineno}: [GENERIC] forbidden domain token {token.pattern!r}")
        for lineno, line in enumerate(original.splitlines(), 1):
            for match in IMPORT_RE.finditer(line):
                target = match.group(1)
                if any(token.search(target) for token in forbidden):
                    errors.append(f"{path}:{lineno}: [GENERIC] forbidden import target {target!r}")
                if target.endswith((".zig", ".zon", ".spv")):
                    if ".." in pathlib.PurePosixPath(target).parts:
                        errors.append(f"{path}:{lineno}: [DAG] relative parent import '..' is banned ({target})")
                    continue
                if target not in allowed:
                    errors.append(f"{path}:{lineno}: [DAG] '{module}' -> '{target}' is not allowed (allowed: {sorted(allowed)})")
    if errors:
        print("\n".join(errors), file=sys.stderr)
        return 1
    print("check_boundaries: OK")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
