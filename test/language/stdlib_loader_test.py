#!/usr/bin/env python3
"""Tests for the compiler's nested/hierarchical standard library loader.

The loader searches <root>/<name>.x, <root>/{core,platform,ext}/<name>.x and
recursively below core/, platform/ and ext/ for <name>.x.  Simple imports must
resolve to exactly one file; duplicate basenames are an error.  Qualified
imports (core.text.foo, net.http, "ext/net/http") pin the path explicitly.

Usage (from anywhere):
    python -I test/language/stdlib_loader_test.py
"""

import os
import pathlib
import shutil
import subprocess
import sys
import tempfile

ROOT = pathlib.Path(__file__).resolve().parents[2]


def find_compiler() -> pathlib.Path:
    env = os.environ.get("X_BIN")
    if env:
        return pathlib.Path(env)
    for name in ("x.exe", "x"):
        candidate = ROOT / "compiler" / "_build" / "default" / "bin" / name
        if candidate.exists():
            return candidate
    raise SystemExit("cannot find X compiler; build compiler/ or set X_BIN")


def write(path: pathlib.Path, text: str) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_bytes(text.encode("utf-8"))


def run_case(compiler: pathlib.Path, stdlib: pathlib.Path, program: str, name: str):
    src = stdlib.parent / (name + ".x")
    write(src, program)
    env = dict(os.environ)
    env["X_STDLIB"] = str(stdlib)
    return subprocess.run(
        [str(compiler), "run", str(src)],
        cwd=str(ROOT),
        env=env,
        stdout=subprocess.PIPE,
        stderr=subprocess.PIPE,
        text=True,
        encoding="utf-8",
        errors="replace",
        timeout=120,
    )


def main() -> int:
    compiler = find_compiler()
    base = pathlib.Path(tempfile.mkdtemp(prefix="xstdlib_loader_"))
    failures = []
    passed = 0

    def check(label: str, condition: bool, detail: str = "") -> None:
        nonlocal passed
        if condition:
            passed += 1
            print("PASS", label)
        else:
            failures.append(label)
            print("FAIL", label, detail)

    try:
        stdlib = base / "stdlib"
        # Nested modules under every layer.
        write(stdlib / "core" / "text" / "nested_a.x", """module nested_a
function nested_a_value() -> integer {
    return 41
}
""")
        write(stdlib / "core" / "text" / "sub" / "nested_b.x", """module nested_b
import nested_a
function nested_b_value() -> integer {
    return nested_a.value() + 1
}
""")
        write(stdlib / "platform" / "sys" / "deep" / "platmod.x", """module platmod
function platmod_value() -> integer {
    return 7
}
""")
        write(stdlib / "ext" / "net" / "http" / "httpx.x", """module httpx
function httpx_value() -> integer {
    return 9
}
""")
        # Legacy flat layout must keep working.
        write(stdlib / "flatmod.x", """module flatmod
function flatmod_value() -> integer {
    return 5
}
""")
        write(stdlib / "platform" / "layered.x", """module layered
function layered_value() -> integer {
    return 6
}
""")

        # 1. Simple import of a nested module, with a nested import of its own.
        result = run_case(
            compiler,
            stdlib,
            """import nested_b
function main() {
    print(nested_b.value())
}
""",
            "case_nested_simple",
        )
        check(
            "simple import resolves nested modules recursively",
            result.returncode == 0 and result.stdout.strip() == "42",
            f"rc={result.returncode} out={result.stdout!r} err={result.stderr!r}",
        )

        # 2. Qualified layer import through nested directories.
        result = run_case(
            compiler,
            stdlib,
            """import platform.sys.deep.platmod
function main() {
    print(platmod.value())
}
""",
            "case_layer_qualified",
        )
        check(
            "qualified import platform.sys.deep.platmod",
            result.returncode == 0 and result.stdout.strip() == "7",
            f"rc={result.returncode} out={result.stdout!r} err={result.stderr!r}",
        )

        # 3. Relative hierarchical import resolved under a layer recursively.
        result = run_case(
            compiler,
            stdlib,
            """import net.http.httpx
function main() {
    print(httpx.value())
}
""",
            "case_relative_hier",
        )
        check(
            "relative hierarchical import net.http.httpx",
            result.returncode == 0 and result.stdout.strip() == "9",
            f"rc={result.returncode} out={result.stdout!r} err={result.stderr!r}",
        )

        # 4. Quoted path import.
        result = run_case(
            compiler,
            stdlib,
            """import "ext/net/http/httpx"
function main() {
    print(httpx.value())
}
""",
            "case_quoted_path",
        )
        check(
            "quoted path import ext/net/http/httpx",
            result.returncode == 0 and result.stdout.strip() == "9",
            f"rc={result.returncode} out={result.stdout!r} err={result.stderr!r}",
        )

        # 5. Existing flat and layer paths.
        result = run_case(
            compiler,
            stdlib,
            """import flatmod
import layered
function main() {
    print(flatmod.value() + layered.value())
}
""",
            "case_legacy",
        )
        check(
            "legacy flat and layer imports still work",
            result.returncode == 0 and result.stdout.strip() == "11",
            f"rc={result.returncode} out={result.stdout!r} err={result.stderr!r}",
        )

        # 6. Duplicate basenames across directories make a simple import fail.
        write(stdlib / "core" / "dupmod.x", """module dupmod
function dupmod_value() -> integer {
    return 1
}
""")
        write(stdlib / "ext" / "other" / "dupmod.x", """module dupmod
function dupmod_value() -> integer {
    return 2
}
""")
        result = run_case(
            compiler,
            stdlib,
            """import dupmod
function main() {
    print(dupmod.value())
}
""",
            "case_duplicate",
        )
        check(
            "duplicate basename is reported as an error",
            result.returncode != 0
            and "ambiguous module" in result.stderr
            and "dupmod.x" in result.stderr,
            f"rc={result.returncode} out={result.stdout!r} err={result.stderr!r}",
        )

        # 7. An explicit layer-qualified path still resolves a duplicate.
        result = run_case(
            compiler,
            stdlib,
            """import core.dupmod
function main() {
    print(dupmod.value())
}
""",
            "case_duplicate_qualified",
        )
        check(
            "explicit layer path disambiguates duplicate basename",
            result.returncode == 0 and result.stdout.strip() == "1",
            f"rc={result.returncode} out={result.stdout!r} err={result.stderr!r}",
        )

        # 8. Missing module still reports an error.
        result = run_case(
            compiler,
            stdlib,
            """import does_not_exist_xyz
function main() {
}
""",
            "case_missing",
        )
        check(
            "missing module reports unknown module",
            result.returncode != 0 and "unknown module" in result.stderr,
            f"rc={result.returncode} out={result.stdout!r} err={result.stderr!r}",
        )
    finally:
        shutil.rmtree(base, ignore_errors=True)

    print(f"{passed}/{passed + len(failures)} loader tests passed")
    return 1 if failures else 0


if __name__ == "__main__":
    sys.exit(main())
