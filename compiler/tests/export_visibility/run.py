#!/usr/bin/env python3
"""Tests for module `export` visibility enforcement.

A module that uses `export` on at least one top-level declaration opts into
explicit export visibility: every other top-level declaration in that module
is private and cannot be reached from another module (`module.fn(...)`,
`module.CONST`, `module.Type`, qualified record/choice construction and
qualified choice patterns).  Legacy modules with no `export` keyword keep
their historical auto-public behaviour.

Usage (from anywhere):
    python -I compiler/tests/export_visibility/run.py

The compiler binary can be overridden with X_BIN.
"""

import os
import pathlib
import shutil
import subprocess
import sys
import tempfile

ROOT = pathlib.Path(__file__).resolve().parents[3]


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


def run_case(compiler: pathlib.Path, stdlib: pathlib.Path, cases_dir: pathlib.Path,
             program: str, name: str):
    src = cases_dir / (name + ".x")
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
        timeout=180,
    )


MODULE_A = """module a

record PrivateRecord {
    secret: integer,
}

export record PublicRecord {
    value: integer,
}

choice PrivateChoice {
    hidden,
    shown(amount: integer),
}

export choice PublicChoice {
    alpha,
    beta(amount: integer),
}

alias PrivateAlias = integer
export alias PublicAlias = integer

constant A_SECRET = 5
export constant A_EXPORTED = 7

function a_private(x: integer) -> integer {
    return x + A_SECRET
}

function a_use_private(x: integer) -> integer {
    let r = PrivateRecord(secret: x)
    let c = PrivateChoice.shown(amount: r.secret)
    when c is {
        PrivateChoice.hidden => { return 0 }
        PrivateChoice.shown(amount: v) => { return a_private(v) + A_SECRET }
    }
}

export function a_public(x: integer) -> integer {
    return x * 2
}

export function a_roundtrip(x: integer) -> integer {
    return a_use_private(x)
}

export function a_self_qualified(x: integer) -> integer {
    let r = a.PrivateRecord(secret: x)
    return a.a_private(r.secret) + a.A_SECRET
}
"""

MODULE_B = """module b
import a

function use_types(r: a.PublicRecord) -> integer {
    return r.value + a.a_public(1)
}

function main() {
    let r: a.PublicRecord = a.PublicRecord(value: 3)
    let p: a.PublicAlias = 4
    let c = a.PublicChoice.alpha
    let d = a.PublicChoice.beta(amount: 5)
    let mutable total = r.value + p + use_types(r) + a.a_public(2)
        + a.A_EXPORTED + a.a_roundtrip(6) + a.a_self_qualified(8)
    when c is {
        a.PublicChoice.alpha => { total = total + 100 }
        a.PublicChoice.beta(amount: x) => { total = total + x }
    }
    when d is {
        a.PublicChoice.alpha => { total = total + 1000 }
        a.PublicChoice.beta(amount: y) => { total = total + y }
    }
    print(total)
}
"""

LEGACY_MODULE = """module legacy

record LegacyRecord {
    value: integer,
}

choice LegacyChoice {
    one,
    two(amount: integer),
}

constant LEGACY_VALUE = 9

function legacy_public(x: integer) -> integer {
    return x + 1
}

function legacy_private(x: integer) -> integer {
    return x + 2
}
"""

LEGACY_USE = """module uselegacy
import legacy

function main() {
    let r = legacy.LegacyRecord(value: 3)
    let c = legacy.LegacyChoice.two(amount: 2)
    let mutable total = r.value + legacy.legacy_public(1)
        + legacy.legacy_private(2) + legacy.VALUE
    when c is {
        legacy.LegacyChoice.one => { total = total + 100 }
        legacy.LegacyChoice.two(amount: v) => { total = total + v }
    }
    print(total)
}
"""

SELFUSE_MODULE = """module selfuse

record SecretBox {
    value: integer,
}

constant SECRET_VALUE = 10

function helper(x: integer) -> integer {
    return x + SECRET_VALUE
}

export function selfuse_compute(x: integer) -> integer {
    let box = SecretBox(value: helper(x))
    let via_qualified = selfuse.helper(box.value)
    return via_qualified + selfuse.SECRET_VALUE
}
"""

SELFUSE_USE = """module useselfuse
import selfuse

function main() {
    print(selfuse.selfuse_compute(5))
}
"""


def main() -> int:
    compiler = find_compiler()
    base = pathlib.Path(tempfile.mkdtemp(prefix="xexport_visibility_"))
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
        cases = base / "cases"
        cases.mkdir(parents=True, exist_ok=True)
        write(stdlib / "a.x", MODULE_A)
        write(stdlib / "legacy.x", LEGACY_MODULE)
        write(stdlib / "selfuse.x", SELFUSE_MODULE)

        # 1. Public symbols exported by a strict module work across modules.
        result = run_case(compiler, stdlib, cases, MODULE_B, "b_public")
        check(
            "strict module public function/constant/record/choice/alias work",
            result.returncode == 0 and result.stdout.strip() == "121",
            f"rc={result.returncode} out={result.stdout!r} err={result.stderr!r}",
        )

        # 2. Private symbols of a strict module are rejected with a clear message.
        negative = [
            (
                "private_function",
                "a_private",
                """module bneg_fn
import a
function main() { print(a.a_private(1)) }
""",
            ),
            (
                "private_constant",
                "A_SECRET",
                """module bneg_const
import a
function main() { print(a.A_SECRET) }
""",
            ),
            (
                "private_record_constructor",
                "PrivateRecord",
                """module bneg_rec
import a
function main() {
    let r = a.PrivateRecord(secret: 1)
    print(r.secret)
}
""",
            ),
            (
                "private_choice_unit_constructor",
                "PrivateChoice",
                """module bneg_choice_unit
import a
function main() {
    let c = a.PrivateChoice.hidden
    print(1)
}
""",
            ),
            (
                "private_choice_field_constructor",
                "PrivateChoice",
                """module bneg_choice_fields
import a
function main() {
    let c = a.PrivateChoice.shown(amount: 2)
    print(1)
}
""",
            ),
            (
                "private_type_annotation",
                "PrivateRecord",
                """module bneg_type
import a
function take(r: a.PrivateRecord) -> integer { return r.secret }
function main() { print(1) }
""",
            ),
            (
                "private_alias_annotation",
                "PrivateAlias",
                """module bneg_alias
import a
function main() {
    let x: a.PrivateAlias = 1
    print(x)
}
""",
            ),
            (
                "private_choice_pattern",
                "PrivateChoice",
                """module bneg_pat
import a
function main() {
    when a.PublicChoice.alpha is {
        a.PrivateChoice.hidden => { print(1) }
    }
}
""",
            ),
        ]
        for label, symbol, program in negative:
            result = run_case(compiler, stdlib, cases, program, label)
            detail = f"rc={result.returncode} out={result.stdout!r} err={result.stderr!r}"
            check(
                f"strict module private {label} is rejected",
                result.returncode != 0
                and "module `a`" in result.stderr
                and f"`{symbol}`" in result.stderr
                and "private" in result.stderr
                and "not exported" in result.stderr,
                detail,
            )

        # 3. Legacy modules without any `export` stay auto-public.
        result = run_case(compiler, stdlib, cases, LEGACY_USE, "legacy_use")
        check(
            "legacy module without export keeps auto-public symbols",
            result.returncode == 0 and result.stdout.strip() == "7",
            f"rc={result.returncode} out={result.stdout!r} err={result.stderr!r}",
        )

        # 4. A module may freely use its own private symbols (bare and qualified).
        result = run_case(compiler, stdlib, cases, SELFUSE_USE, "selfuse_use")
        check(
            "module internal private self-use (bare and module-qualified) works",
            result.returncode == 0 and result.stdout.strip() == "35",
            f"rc={result.returncode} out={result.stdout!r} err={result.stderr!r}",
        )

        # 5. Existing regression suites on the current compiler.
        reg_env = dict(os.environ)
        reg_env["X_BIN"] = str(compiler)
        reg_env.pop("X_STDLIB", None)

        core = subprocess.run(
            [str(compiler), "run", str(ROOT / "test" / "stdlib" / "core_test.x")],
            cwd=str(ROOT),
            env=reg_env,
            stdout=subprocess.PIPE,
            stderr=subprocess.PIPE,
            text=True,
            encoding="utf-8",
            errors="replace",
            timeout=300,
        )
        check(
            "regression: test/stdlib/core_test.x",
            core.returncode == 0 and "core ok" in core.stdout,
            f"rc={core.returncode} out={core.stdout!r} err={core.stderr!r}",
        )

        lang = subprocess.run(
            [sys.executable, "-I", str(ROOT / "test" / "language" / "run.py")],
            cwd=str(ROOT),
            env=reg_env,
            stdout=subprocess.PIPE,
            stderr=subprocess.PIPE,
            text=True,
            encoding="utf-8",
            errors="replace",
            timeout=300,
        )
        check(
            "regression: python -I test/language/run.py",
            lang.returncode == 0
            and "language tests passed" in lang.stdout
            and "FAIL" not in lang.stdout,
            f"rc={lang.returncode} out={lang.stdout!r} err={lang.stderr!r}",
        )

        print(f"{passed}/{passed + len(failures)} export visibility checks passed")
        return 1 if failures else 0
    finally:
        shutil.rmtree(base, ignore_errors=True)


if __name__ == "__main__":
    sys.exit(main())
