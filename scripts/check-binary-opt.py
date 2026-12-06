#!/usr/bin/env python3
"""Audit Agora release binaries for cross-OS/domain leaks, format magic, stripping, libc isolation, and size budgets.

Usage:
  python3 scripts/check-binary-opt.py --self-test
  python3 scripts/check-binary-opt.py \\
    --artifact agora-bench-linux-x86_64:linux:zig-out/bin/agora-bench:262144 \\
    --require-stripped --require-no-libc --markdown-out binary-audit.md
"""

from __future__ import annotations

import argparse
import os
import pathlib
import re
import shutil
import subprocess
import sys
import tempfile

FORBIDDEN_STRINGS = (
    b"SDL_CreateGPUDevice",
    b"libSDL3",
    b"WebView2",
    b"WKWebView",
    b"libgtk-3.so",
    b"nle_",
)

ELF_DEBUG_SECTIONS = (".debug_info", ".debug_line", ".debug_abbrev", ".symtab")
MACHO_MAGICS = (
    b"\xcf\xfa\xed\xfe",  # MH_MAGIC_64 little-endian
    b"\xfe\xed\xfa\xcf",  # MH_CIGAM_64
    b"\xca\xfe\xba\xbe",  # FAT_MAGIC
    b"\xbe\xba\xfe\xca",  # FAT_CIGAM
)


def run_readelf(args: list[str]) -> str:
    readelf = shutil.which("readelf") or shutil.which("llvm-readelf")
    if not readelf:
        raise RuntimeError("readelf / llvm-readelf not found on PATH")
    res = subprocess.run([readelf, *args], capture_output=True, text=True, check=False)
    if res.returncode != 0:
        raise RuntimeError(f"{os.path.basename(readelf)} {' '.join(args)} failed: {res.stderr.strip()}")
    return res.stdout


def parse_artifact_spec(spec: str) -> tuple[str, str, pathlib.Path, int | None]:
    parts = spec.split(":")
    if len(parts) not in (3, 4):
        raise ValueError(f"Invalid --artifact '{spec}', expected label:os:path[:max_bytes]")
    label, os_name, path_str = parts[:3]
    if not label or not path_str:
        raise ValueError(f"Empty label or path in --artifact '{spec}'")
    if os_name not in ("linux", "macos", "windows", "wasm"):
        raise ValueError(f"Unsupported OS '{os_name}' in '{spec}'")
    max_bytes = int(parts[3]) if len(parts) == 4 and parts[3] != "" else None
    return label, os_name, pathlib.Path(path_str), max_bytes


def verify_magic(label: str, os_name: str, data: bytes) -> str | None:
    if os_name == "linux" and not data.startswith(b"\x7fELF"):
        return f"{label}: expected ELF header for linux target"
    if os_name == "windows" and not data.startswith(b"MZ"):
        return f"{label}: expected PE 'MZ' header for windows target"
    if os_name == "macos" and not any(data.startswith(m) for m in MACHO_MAGICS):
        return f"{label}: expected Mach-O header for macos target"
    if os_name == "wasm" and not data.startswith(b"\x00asm"):
        return f"{label}: expected WebAssembly '\\0asm' header for wasm target"
    return None


def audit_artifact(
    label: str,
    os_name: str,
    path: pathlib.Path,
    max_bytes: int | None,
    require_stripped: bool,
    require_no_libc: bool,
) -> tuple[dict[str, str], list[str]]:
    errors: list[str] = []
    budget_str = f"{max_bytes:,} B" if max_bytes is not None else "—"
    if not path.is_file():
        return {
            "label": label,
            "os": os_name,
            "size": "0",
            "budget": budget_str,
            "status": "FAIL (missing)",
        }, [f"{label}: missing artifact {path}"]

    data = path.read_bytes()
    size = len(data)
    if size == 0:
        errors.append(f"{label}: empty artifact {path}")
    else:
        magic_err = verify_magic(label, os_name, data)
        if magic_err:
            errors.append(magic_err)
    if max_bytes is not None and size > max_bytes:
        errors.append(f"{label}: size {size} B exceeds budget {max_bytes} B")

    leaks = [s.decode("ascii") for s in FORBIDDEN_STRINGS if s in data]
    if leaks:
        errors.append(f"{label}: forbidden strings detected: {', '.join(leaks)}")

    if os_name == "linux" and (require_stripped or require_no_libc):
        if not data.startswith(b"\x7fELF"):
            errors.append(f"{label}: cannot verify ELF strip/libc flags on non-ELF binary")
        else:
            if require_stripped:
                sec_out = run_readelf(["-SW", str(path)])
                present = [sec for sec in ELF_DEBUG_SECTIONS if re.search(rf"\s{re.escape(sec)}\s", sec_out)]
                if present:
                    errors.append(f"{label}: unstripped ELF sections remain: {', '.join(present)}")
            if require_no_libc:
                dyn_out = run_readelf(["-d", str(path)])
                if re.search(r"NEEDED.*libc\.", dyn_out):
                    errors.append(f"{label}: unexpected libc dependency in DT_NEEDED")

    row = {
        "label": label,
        "os": os_name,
        "size": f"{size:,} B ({size / 1024:.1f} KiB)",
        "budget": budget_str,
        "status": "PASS" if not errors else "FAIL",
    }
    return row, errors


def render_markdown(rows: list[dict[str, str]]) -> str:
    lines = [
        "| Artifact | Target OS | Size | Budget | Audit |",
        "|---|---|---|---|---|",
    ]
    for r in rows:
        lines.append(f"| `{r['label']}` | `{r['os']}` | {r['size']} | {r['budget']} | {r['status']} |")
    return "\n".join(lines) + "\n"


def self_test() -> int:
    with tempfile.TemporaryDirectory() as tmpdir:
        tmp = pathlib.Path(tmpdir)
        clean = tmp / "clean.exe"
        clean.write_bytes(b"MZ\x00\x00AGORA_CLEAN_RELEASE_BINARY\x00")
        row, errs = audit_artifact("clean", "windows", clean, 1024, False, False)
        assert not errs and row["status"] == "PASS", f"expected PASS, got {errs}"

        bad_elf = tmp / "fake_linux"
        bad_elf.write_bytes(b"NOT_AN_ELF")
        _, errs = audit_artifact("bad-elf", "linux", bad_elf, 1024, True, True)
        assert errs and any("ELF" in e for e in errs), f"expected ELF error, got {errs}"

        leaked = tmp / "leaked.macho"
        leaked.write_bytes(b"\xcf\xfa\xed\xfe prefix SDL_CreateGPUDevice suffix")
        _, errs = audit_artifact("leaked", "macos", leaked, 1024, False, False)
        assert errs and "SDL_CreateGPUDevice" in errs[0], f"expected leak failure, got {errs}"

        over = tmp / "over.elf"
        over.write_bytes(b"\x7fELF" + b"x" * 200)
        _, errs = audit_artifact("over", "linux", over, 100, False, False)
        assert errs and "exceeds budget" in errs[0], f"expected budget failure, got {errs}"

        mrow, merrs = audit_artifact("missing", "linux", tmp / "nope", 0, False, False)
        assert merrs and mrow["budget"] == "0 B" and "missing" in merrs[0]

        for bad_spec in ("onlyone", "lbl:freebsd:path", ":linux:path", "lbl:linux:"):
            try:
                parse_artifact_spec(bad_spec)
                raise AssertionError(f"expected ValueError for {bad_spec}")
            except ValueError:
                pass

        md = render_markdown([row])
        assert "| `clean` | `windows` |" in md

        # Exercise actual --require-stripped / --require-no-libc parser + tool invocation on host binary if ELF.
        sh = pathlib.Path("/bin/sh")
        if shutil.which("readelf") and sh.is_file() and sh.read_bytes().startswith(b"\x7fELF"):
            _, sh_errs = audit_artifact("host-sh", "linux", sh, None, True, True)
            assert any("libc" in e or "unstripped" in e for e in sh_errs), f"expected libc/strip flag, got {sh_errs}"
    print("check-binary-opt: self-test OK")
    return 0


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description="Audit Agora binaries for size, stripping, libc, and forbidden leaks.")
    parser.add_argument("--self-test", action="store_true", help="Run internal self-tests and exit.")
    parser.add_argument("--artifact", action="append", default=[], help="Spec: label:os:path[:max_bytes]")
    parser.add_argument("--require-stripped", action="store_true", help="Require stripped ELF sections on Linux artifacts.")
    parser.add_argument("--require-no-libc", action="store_true", help="Require zero NEEDED libc entries on Linux ELF.")
    parser.add_argument("--markdown-out", help="Optional file path to write the Markdown summary table.")
    args = parser.parse_args(argv)

    if args.self_test:
        return self_test()
    if not args.artifact:
        parser.error("Provide --artifact or --self-test")

    rows: list[dict[str, str]] = []
    all_errors: list[str] = []
    for spec in args.artifact:
        label, os_name, path, max_bytes = parse_artifact_spec(spec)
        row, errs = audit_artifact(label, os_name, path, max_bytes, args.require_stripped, args.require_no_libc)
        rows.append(row)
        all_errors.extend(errs)

    md = render_markdown(rows)
    if args.markdown_out:
        pathlib.Path(args.markdown_out).write_text(md, encoding="utf-8")
    print(md, end="")
    if all_errors:
        for err in all_errors:
            print(f"ERROR: {err}", file=sys.stderr)
        return 1
    print(f"check-binary-opt: OK ({len(rows)} artifact(s) audited)")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
