#!/usr/bin/env python3
"""Interface consistency checker tests for the X compiler.

Usage (from anywhere):
    python -I compiler/tests/interface/run.py

Fixtures are written into temporary directories.  Positive cases must compile
and run with the expected stdout; negative cases must fail with a non-zero
exit code and diagnostics containing the asserted keywords.

The language currently has no explicit record-implements-interface syntax.
The checker therefore uses the documented opt-in convention from
compiler/lib/interface_check.ml: a record named `<Interface>Impl` implements
interface `<Interface>` when that interface exists in the loaded program.
"""

import os
import pathlib
import subprocess
import sys
import tempfile

ROOT = pathlib.Path(__file__).resolve().parents[3]

POSITIVE = [
    (
        "valid_record_impl_runs",
        """
interface Printable {
    function label(self) -> string,
    function size(self) -> integer,
}

record PrintableImpl {
    name: string,
    count: integer,
    function label(self) -> string { return self.name }
    function size(self) -> integer { return self.count }
}

function main() {
    let p = PrintableImpl(name: "ok", count: 3)
    print(p.label())
    print(p.size())
}
""",
        "ok\n3\n",
    ),
    (
        "valid_alias_and_generic_conservative",
        """
alias Label = string

interface GenericIface<T> {
    function get(self, key: T) -> T,
    function label(self) -> Label,
}

record GenericIfaceImpl<T> {
    function get(self, key: T) -> T { return key }
    function label(self) -> string { return "generic" }
}

function main() {
    let g = GenericIfaceImpl()
    print(g.label())
    print(g.get(key: 9))
}
""",
        "generic\n9\n",
    ),
    (
        "valid_marker_and_orphan_impl",
        """
interface Marker {
}

record MarkerImpl {
    value: integer,
}

record TraitImpl {
    x: integer,
}

function main() {
    let m = MarkerImpl(value: 4)
    print(m.value)
    print(TraitImpl(x: 1).x)
}
""",
        "4\n1\n",
    ),
    (
        "valid_legacy_stdlib_interfaces",
        """
import traitsx
import fmt2x

function main() {
    print(7)
}
""",
        "7\n",
    ),
]

NEGATIVE = [
    (
        "duplicate_interface_name",
        """
interface Same {
    function ping(self),
}

interface Same {
    function pong(self),
}

function main() {}
""",
        ("interface", "Same", "more than once"),
    ),
    (
        "duplicate_interface_method",
        """
interface Dup {
    function ping(self) -> integer,
    function ping(self) -> integer,
}

function main() {}
""",
        ("interface", "Dup", "method", "ping", "more than once"),
    ),
    (
        "duplicate_parameter_name",
        """
interface BadParam {
    function f(self, x: integer, x: string),
}

function main() {}
""",
        ("interface", "BadParam", "method", "f", "duplicate parameter", "x"),
    ),
    (
        "self_not_first",
        """
interface BadSelf {
    function f(x: integer, self),
}

function main() {}
""",
        ("interface", "BadSelf", "method", "f", "`self`", "first parameter"),
    ),
    (
        "duplicate_self",
        """
interface TwoSelf {
    function f(self, self),
}

function main() {}
""",
        ("interface", "TwoSelf", "method", "f", "`self`", "more than once"),
    ),
    (
        "duplicate_type_parameter",
        """
interface BadGeneric<T, T> {
    function f(self) -> T,
}

function main() {}
""",
        ("interface", "BadGeneric", "type parameter", "T", "more than once"),
    ),
    (
        "missing_method",
        """
interface Greeter {
    function hello(self) -> string,
    function bye(self) -> string,
}

record GreeterImpl {
    function hello(self) -> string { return "hi" }
}

function main() {}
""",
        ("record", "GreeterImpl", "interface", "Greeter", "missing method", "bye"),
    ),
    (
        "parameter_count_mismatch",
        """
interface Adder {
    function add(self, a: integer, b: integer) -> integer,
}

record AdderImpl {
    function add(self, a: integer) -> integer { return a }
}

function main() {}
""",
        ("record", "AdderImpl", "method", "add", "interface", "Adder", "parameter count mismatch"),
    ),
    (
        "parameter_type_mismatch",
        """
interface Sink {
    function put(self, value: integer) -> integer,
}

record SinkImpl {
    function put(self, value: string) -> integer { return 1 }
}

function main() {}
""",
        ("record", "SinkImpl", "method", "put", "interface", "Sink", "parameter 2", "type mismatch", "integer", "string"),
    ),
    (
        "return_type_mismatch",
        """
interface Value {
    function value(self) -> integer,
}

record ValueImpl {
    function value(self) -> string { return "x" }
}

function main() {}
""",
        ("record", "ValueImpl", "method", "value", "interface", "Value", "return type mismatch", "integer", "string"),
    ),
    (
        "nested_type_mismatch",
        """
interface Collector {
    function items(self) -> [integer],
}

record CollectorImpl {
    function items(self) -> [string] { return ["x"] }
}

function main() {}
""",
        ("record", "CollectorImpl", "interface", "Collector", "return type mismatch", "[integer]", "[string]"),
    ),
    (
        "receiver_mismatch",
        """
interface Receiver {
    function bump(self) -> integer,
}

record ReceiverImpl {
    function bump(x: integer) -> integer { return x }
}

function main() {}
""",
        ("record", "ReceiverImpl", "method", "bump", "interface", "Receiver", "receiver mismatch"),
    ),
    (
        "receiver_mutability_mismatch",
        """
interface Mut {
    function bump(mutable self) -> integer,
}

record MutImpl {
    function bump(self) -> integer { return 1 }
}

function main() {}
""",
        ("record", "MutImpl", "method", "bump", "interface", "Mut", "receiver mutability mismatch"),
    ),
]


def find_compiler() -> pathlib.Path:
    env = os.environ.get("X_BIN")
    if env:
        return pathlib.Path(env)
    candidates = [
        ROOT / "compiler" / "_build" / "default" / "bin" / "x.exe",
        ROOT / "compiler" / "_build" / "default" / "bin" / "x",
    ]
    for candidate in candidates:
        if candidate.exists():
            return candidate
    raise SystemExit("cannot find X compiler; build compiler/ or set X_BIN")


def run_fixture(compiler: pathlib.Path, name: str, source: str):
    with tempfile.TemporaryDirectory(prefix="x-interface-") as tmp:
        path = pathlib.Path(tmp) / f"{name}.x"
        with open(path, "w", encoding="utf-8", newline="\n") as handle:
            handle.write(source.lstrip("\n"))
        try:
            return subprocess.run(
                [str(compiler), "run", str(path)],
                cwd=str(ROOT),
                stdout=subprocess.PIPE,
                stderr=subprocess.PIPE,
                text=True,
                encoding="utf-8",
                errors="replace",
                timeout=90,
            )
        except subprocess.TimeoutExpired:
            return None


def check_positive(compiler: pathlib.Path, name: str, source: str, expected: str) -> bool:
    result = run_fixture(compiler, name, source)
    if result is None:
        print("FAIL", name, "(timed out)")
        return False
    actual = result.stdout.replace("\r\n", "\n")
    if result.returncode == 0 and actual == expected:
        print("PASS", name)
        return True
    print("FAIL", name, f"(exit {result.returncode})")
    if actual != expected:
        print("expected:\n" + expected + "actual:\n" + actual)
    if result.stderr:
        print(result.stderr.rstrip())
    return False


def check_negative(compiler: pathlib.Path, name: str, source: str, keywords) -> bool:
    result = run_fixture(compiler, name, source)
    if result is None:
        print("FAIL", name, "(timed out)")
        return False
    combined = result.stdout + "\n" + result.stderr
    missing = [keyword for keyword in keywords if keyword not in combined]
    if result.returncode != 0 and not missing:
        print("PASS", name)
        return True
    print("FAIL", name, f"(exit {result.returncode})")
    if missing:
        print("missing keywords: " + ", ".join(repr(keyword) for keyword in missing))
    print(combined.rstrip())
    return False


def main() -> int:
    compiler = find_compiler()
    passed = 0
    total = len(POSITIVE) + len(NEGATIVE)
    for name, source, expected in POSITIVE:
        if check_positive(compiler, name, source, expected):
            passed += 1
    for name, source, keywords in NEGATIVE:
        if check_negative(compiler, name, source, keywords):
            passed += 1
    print(f"{passed}/{total} interface tests passed")
    return 0 if passed == total else 1


if __name__ == "__main__":
    sys.exit(main())
