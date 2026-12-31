#!/usr/bin/env python3
"""Lowering / XIR / C23 codegen regression tests for the X compiler.

Usage (from anywhere):
    python -I compiler/tests/lower_codegen/run.py

The suite drives ./compiler/_build/default/bin/x.exe via subprocess argument
lists (no shell), isolates build artifacts in temporary directories, and
covers:

  * positive fixtures: build + run the compiled executable and assert the
    exact stdout and exit code 0 (or run a dedicated assertion subset);
  * negative fixtures: assert a non-zero exit code and the real diagnostic
    keyword produced by the compiler/runtime, probed against the current
    compiler;
  * --emit-c determinism: two consecutive emit-c runs on the same fixture
    must be byte-identical;
  * --emit-xir: non-empty and containing key instructions/labels for the
    construct under test.

Fixtures live next to this file under fixtures/positive, fixtures/negative
and fixtures/cycle. Expected stdout for positive fixtures is stored in the
matching .out file (UTF-8, LF).  Set X_BIN to point at another compiler.
"""

import os
import pathlib
import subprocess
import sys
import tempfile

HERE = pathlib.Path(__file__).resolve().parent
ROOT = HERE.parents[2]
COMPILER = ROOT / "compiler" / "_build" / "default" / "bin" / "x.exe"
POSITIVE = HERE / "fixtures" / "positive"
NEGATIVE = HERE / "fixtures" / "negative"
CYCLE = HERE / "fixtures" / "cycle"

# Positive fixtures: exact stdout (read from *.out) and exit code 0.
# Optionally assert XIR fragments (any-of groups: every group must match at
# least one entry) and C source markers.
XIR_EXPECTATIONS = {
    "mutability": [["t1 = t3"], ["t1 = t9"], ["t62 = (t60, t61)"], ["t74 = t73 is integer"], ["t84 = t83 as string"]],
    "closure_shared": [["box("], ["box_get("], ["box_set("], ["closure $anon_"], ["call_closure "]],
    "finally_paths": [["get_thrown"], ["set_throw "], ["rethrow"], ["if throw jump L"]],
    "when_choice": [["choice Shape #0"], ["choice?#0.0(t0)", "choice?#0.0("], ["fail \"no matching branch in `when`\""]],
    "defaults_named": [["function trace("], ["function defaults("], ["call trace("], ["call defaults("]],
    "generics": [["function identity("], ["function pair_second("], ["call_closure "]],
    "records": [["record Point #0"], ["record Segment #1"], ["record#0(t0, t1)"], ["typed_field("]],
    "module_constants": [["global LIMITS_INTEGER_MAX = t0"], ["global MATH_PI ="], ["t0 = global LIMITS_INTEGER_MAX"], ["t15 = global LOCAL_B"]],
    "slices_builder": [["string[t1] t4"], ["from t7 until t8"], ["from t11 through t12"], ["builder_append_char"], ["builder_to_string"], ["builder_clear"], ["list_length"], ["builtin new_string_builder()"]],
}

# Negative fixtures: (fixture filename, expected substring in stdout+stderr,
# whether the failure is at runtime rather than compile time).
NEGATIVE_CASES = [
    ("assign_let.x", "cannot assign to `x` because it is not declared with `let mutable`", False),
    ("unknown_name.x", "unknown name `does_not_exist`", False),
    ("arity_missing.x", "missing argument `b` for function `add`", False),
    ("too_many_args.x", "too many arguments for function `f`", False),
    ("missing_then.x", "expected keyword `then`", False),
    ("dup_local.x", "`x` is already declared in this block", False),
    ("dup_decl.x", "`foo` is declared more than once in this module", False),
    ("bad_as.x", "unknown type `NoSuchType`", False),
    ("bad_as_union.x", "`as` needs a single target type, not a union", False),
    ("const_assign.x", "cannot assign to constant `K`", False),
    ("wrong_type.x", "expects `integer` but got `string`", False),
    ("bad_variant.x", "choice `C` has no variant named `c`", False),
    ("unhandled_throw.x", "unhandled throw: oops", True),
    ("when_no_match.x", "no matching branch in `when`", True),
]

CYCLE_CASE = ("cycle/src/cycle.x", "circular import involving module `mod_a`")

# Deterministic C generation + XIR emission: (fixture, xir fragment groups).
EMIT_CASES = ["mutability", "finally_paths", "when_choice", "records", "slices_builder"]
EMIT_XIR_CASES = ["mutability", "closure_shared", "finally_paths", "when_choice", "records", "slices_builder", "defaults_named"]


def find_compiler() -> pathlib.Path:
    env = os.environ.get("X_BIN")
    if env:
        path = pathlib.Path(env)
        if not path.exists():
            raise SystemExit(f"X_BIN points at a missing compiler: {path}")
        return path
    candidates = [
        COMPILER,
        ROOT / "compiler" / "_build" / "default" / "bin" / "x",
    ]
    for candidate in candidates:
        if candidate.exists():
            return candidate
    raise SystemExit("cannot find X compiler; build compiler/ or set X_BIN")


def run_cmd(argv, *, cwd=ROOT, env=None, timeout=120):
    try:
        return subprocess.run(
            argv,
            cwd=str(cwd),
            env=env,
            stdout=subprocess.PIPE,
            stderr=subprocess.PIPE,
            timeout=timeout,
        )
    except subprocess.TimeoutExpired:
        return None


def decode(data: bytes) -> str:
    return data.decode("utf-8", errors="replace")


def executable_path(out_stem: pathlib.Path) -> pathlib.Path:
    if sys.platform == "win32" and not str(out_stem).endswith(".exe"):
        return pathlib.Path(str(out_stem) + ".exe")
    return out_stem


class Suite:
    def __init__(self, compiler: pathlib.Path):
        self.compiler = compiler
        self.passed = 0
        self.failed = 0
        self.failures = []

    def record(self, name: str, ok: bool, detail: str = ""):
        if ok:
            self.passed += 1
            print(f"PASS {name}")
        else:
            self.failed += 1
            self.failures.append(name)
            print(f"FAIL {name}")
            if detail:
                for line in detail.rstrip().splitlines():
                    print("  " + line)

    # ---- positive fixtures -------------------------------------------------
    def check_positive(self, tmp: pathlib.Path, name: str):
        source = POSITIVE / (name + ".x")
        out_expected_path = POSITIVE / (name + ".out")
        expected = out_expected_path.read_text(encoding="utf-8")
        out_stem = tmp / name
        c_file = tmp / (name + ".c")
        xir_file = tmp / (name + ".xir")
        build = run_cmd(
            [
                str(self.compiler),
                "build",
                "--legacy-c",
                str(source),
                "-o",
                str(out_stem),
                "--emit-c",
                str(c_file),
                "--emit-xir",
                str(xir_file),
            ],
            cwd=ROOT,
        )
        if build is None:
            self.record(f"positive/{name}", False, "compiler build timed out")
            return
        if build.returncode != 0:
            self.record(
                f"positive/{name}",
                False,
                f"build exit {build.returncode}\nstderr: {decode(build.stderr).rstrip()}\nstdout: {decode(build.stdout).rstrip()}",
            )
            return
        exe = executable_path(out_stem)
        if not exe.exists():
            self.record(f"positive/{name}", False, f"missing executable {exe}")
            return
        run = run_cmd([str(exe)], cwd=tmp)
        if run is None:
            self.record(f"positive/{name} (run)", False, "compiled program timed out")
            return
        actual = run.stdout.decode("utf-8", errors="replace").replace("\r\n", "\n")
        if run.returncode != 0 or actual != expected:
            detail = f"exit {run.returncode}"
            if actual != expected:
                detail += f"\nexpected: {expected!r}\nactual:   {actual!r}"
            if run.stderr:
                detail += f"\nstderr: {decode(run.stderr).rstrip()}"
            self.record(f"positive/{name}", False, detail)
            return
        # --emit-c byte determinism (second emit-c pass must match).
        c_file2 = tmp / (name + ".second.c")
        build2 = run_cmd(
            [
                str(self.compiler),
                "build",
                "--legacy-c",
                str(source),
                "-o",
                str(tmp / (name + "_2")),
                "--emit-c",
                str(c_file2),
            ],
            cwd=ROOT,
        )
        if build2 is None or build2.returncode != 0:
            detail = "second emit-c failed"
            if build2 is not None:
                detail += f" exit {build2.returncode}: {decode(build2.stderr).rstrip()}"
            self.record(f"positive/{name}/emit-c-deterministic", False, detail)
            return
        c1 = c_file.read_bytes()
        c2 = c_file2.read_bytes()
        if c1 != c2:
            self.record(
                f"positive/{name}/emit-c-deterministic",
                False,
                f"emit-c differs between runs ({len(c1)} vs {len(c2)} bytes)",
            )
            return
        if b"/* Generated by the X compiler" not in c1 or b"int main(" not in c1:
            self.record(f"positive/{name}/emit-c-deterministic", False, "C output missing header/main markers")
            return
        self.record(f"positive/{name}/emit-c-deterministic", True)

        # --emit-xir non-empty and contains the key instruction/label markers.
        xir_bytes = xir_file.read_bytes()
        if not xir_bytes.strip():
            self.record(f"positive/{name}/emit-xir", False, "empty XIR output")
            return
        xir_text = xir_bytes.decode("utf-8", errors="replace")
        groups = XIR_EXPECTATIONS.get(name, [])
        missing = []
        for group in groups:
            if not any(token in xir_text for token in group):
                missing.append(" | ".join(group))
        if missing:
            self.record(
                f"positive/{name}/emit-xir",
                False,
                "missing XIR markers: " + "; ".join(missing),
            )
            return
        self.record(f"positive/{name}/emit-xir", True)

    # ---- negative fixtures ------------------------------------------------
    def check_negative(self, name: str, needle: str, runtime: bool):
        source = NEGATIVE / name
        # Compile first via `run` so both frontend diagnostics and runtime
        # failures are covered; isolate any artifacts in a temp cwd.
        with tempfile.TemporaryDirectory(prefix="xneg-") as td:
            result = run_cmd([str(self.compiler), "run", "--legacy-c", str(source)], cwd=td)
        if result is None:
            self.record(f"negative/{name}", False, "timed out")
            return
        combined = decode(result.stdout) + "\n" + decode(result.stderr)
        if result.returncode == 0:
            self.record(f"negative/{name}", False, f"unexpected success (exit 0)\n{combined.rstrip()}")
            return
        if needle not in combined:
            self.record(
                f"negative/{name}",
                False,
                f"exit {result.returncode} but missing {needle!r}\n{combined.rstrip()}",
            )
            return
        if runtime and "X runtime error:" not in combined:
            self.record(f"negative/{name}", False, f"expected runtime failure marker\n{combined.rstrip()}")
            return
        self.record(f"negative/{name}", True)

    # ---- circular imports -------------------------------------------------
    def check_cycle(self, relative: str, needle: str):
        source = HERE / "fixtures" / relative
        env = dict(os.environ)
        env["X_STDLIB"] = str(CYCLE / "lib")
        with tempfile.TemporaryDirectory(prefix="xcycle-") as td:
            result = run_cmd([str(self.compiler), "run", "--legacy-c", str(source)], cwd=td, env=env)
        if result is None:
            self.record("negative/cycle", False, "timed out")
            return
        combined = decode(result.stdout) + "\n" + decode(result.stderr)
        if result.returncode != 0 and needle in combined:
            self.record("negative/cycle", True)
        else:
            self.record(
                "negative/cycle",
                False,
                f"exit {result.returncode}\n{combined.rstrip()}",
            )

    # ---- standalone --emit-xir non-empty for all emit-xir cases ----------
    def check_emit_xir_case(self, tmp: pathlib.Path, name: str):
        source = POSITIVE / (name + ".x")
        xir_file = tmp / (name + "_only.xir")
        result = run_cmd(
            [str(self.compiler), "build", "--legacy-c", str(source), "-o", str(tmp / (name + "_x")), "--emit-xir", str(xir_file)],
            cwd=ROOT,
        )
        if result is None or result.returncode != 0:
            detail = "emit-xir build failed"
            if result is not None:
                detail += f" exit {result.returncode}: {decode(result.stderr).rstrip()}"
            self.record(f"emit-xir/{name}", False, detail)
            return
        if not xir_file.exists() or xir_file.stat().st_size == 0:
            self.record(f"emit-xir/{name}", False, "empty XIR file")
            return
        # Compare with the `x xir <file>` CLI as well: same text.
        direct = run_cmd([str(self.compiler), "xir", str(source)], cwd=ROOT, timeout=60)
        if direct is None or direct.returncode != 0:
            self.record(f"emit-xir/{name}", False, "`x xir` CLI failed")
            return
        # `x xir` writes to stdout, which on Windows translates LF to CRLF;
        # normalize the direct stdout before comparing with the LF file.
        direct_text = direct.stdout.decode("utf-8", errors="replace").replace("\r\n", "\n")
        file_text = xir_file.read_bytes().decode("utf-8", errors="replace")
        if direct_text != file_text:
            self.record(f"emit-xir/{name}", False, "`x xir` output differs from --emit-xir file")
            return
        self.record(f"emit-xir/{name}", True)


def self_check_sources():
    """Ensure all fixture/expected files are UTF-8 without BOM, LF, final newline."""
    problems = []
    roots = [POSITIVE, NEGATIVE, CYCLE, HERE / "run.py"]
    files = []
    for root in roots:
        if root.is_file():
            files.append(root)
        elif root.is_dir():
            files.extend(sorted(p for p in root.rglob("*") if p.is_file()))
    for path in files:
        data = path.read_bytes()
        if data.startswith(b"\xef\xbb\xbf"):
            problems.append(f"{path}: UTF-8 BOM present")
        if b"\r" in data:
            problems.append(f"{path}: CR byte present (expected LF)")
        try:
            data.decode("utf-8")
        except UnicodeDecodeError as exc:
            problems.append(f"{path}: invalid UTF-8 ({exc})")
        if data and not data.endswith(b"\n"):
            problems.append(f"{path}: missing trailing newline")
    return problems


def main() -> int:
    compiler = find_compiler()
    print(f"compiler: {compiler}")
    problems = self_check_sources()
    suite = Suite(compiler)
    if problems:
        for p in problems:
            print("FAIL encoding/" + p)
        suite.failed += len(problems)
        suite.failures.extend(problems)

    positive_names = sorted(p.stem for p in POSITIVE.glob("*.x"))
    # Sanity: every positive fixture has an expected .out file.
    for name in positive_names:
        if not (POSITIVE / (name + ".out")).exists():
            print(f"FAIL setup/positive/{name}: missing .out")
            suite.failed += 1
            suite.failures.append(f"setup/positive/{name}")
    with tempfile.TemporaryDirectory(prefix="xlower-") as td:
        tmp = pathlib.Path(td)
        for name in positive_names:
            if (POSITIVE / (name + ".out")).exists():
                suite.check_positive(tmp, name)
        for name in EMIT_XIR_CASES:
            suite.check_emit_xir_case(tmp, name)

    for name, needle, runtime in NEGATIVE_CASES:
        suite.check_negative(name, needle, runtime)
    suite.check_cycle(*CYCLE_CASE)

    total = suite.passed + suite.failed
    print(f"summary: {suite.passed}/{total} passed, {suite.failed} failed")
    if suite.failures:
        print("failed cases: " + ", ".join(suite.failures))
    return 1 if suite.failed else 0


if __name__ == "__main__":
    sys.exit(main())
