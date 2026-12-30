#!/usr/bin/env python3
"""Toolchain CLI regression tests for the X compiler (`x` command).

Usage (from anywhere, standard library only, run with ``python -I``):

    python -I compiler/tests/toolchain_cli/run.py

The suite drives the in-tree compiler binary via subprocess argument lists
(no shell), keeps every generated artifact inside a temporary directory, and
covers Wave 1 of the CLI plan:

  * `x help`, `x --help`/`-h`, no-arg usage, `x help <command>`,
    `x <command> --help`, unknown commands/options;
  * `x version`, `--version`/`-V`, `version --short`, invalid options;
  * global `-v`/`--verbose`, `-q`/`--quiet`, `--color=auto|always|never`;
  * `x env [NAME...]` for all names, single names, env overrides, errors;
  * `x check <file.x>...` human and JSON diagnostics (parse/type/missing);
  * `x build` with `-o` file/directory, `--emit`, `--emit-c`, `--emit-xir`,
    `-O`/`--opt`, `-g`/`--debug`, `--release`, `--target`, `--json`,
    unknown options, and a real hello build regression;
  * `x run` with options, `--` argument separation, and real hello/args runs;
  * `x xir` regression and error paths;
  * Wave 2: `x test` (discovery, filters, .out comparison, JSON summary,
    verbose/count, timeout, list, errors), `x list` text/JSON, `x clean`
    dry-run/removal/safety, `x init`/`x new` scaffolding, `x vet` rules and
    JSON diagnostics, `x doc` Markdown output, `-o`, `--all`, and errors,
    and `x fmt` (stdin, -l/--check, -w, -d, --ast-check, --help, errors);
  * Wave 4: `x bench` (whole-program repeated run timing, human/JSON output,
    warmup, verbose, errors) and `x profile` (compile/run phase timing
    breakdown, human/JSON output, errors);
  * Wave 5: `x build` `-c`/`--compile-only`, `-S`/`--emit-asm`,
    `-n`/`--dry-run`, `-x`, `-v`/`--verbose`, `-a`, `-I`; `x run` `-x`/`-v`/
    `--verbose`/`-I`; `x check -I`; `x test -failfast`/`-I`;
    `x env --json`/`-json`; `x clean -n`;
  * Wave 6: `x test` `-skip`, `-shuffle`, `-short`, `-c`/`-o`, `-outputdir`,
    `-args`, and `-exec`;
  * Wave 7: `x build`/`x run` C compiler pass-through (`-D`, `-U`, `-isystem`,
    `-L`, `-Xlinker`, `-Wl,`, `-Wa,`, `-Wp,`, `-nostdinc`, `-pthread`,
    `-pipe`, `-w`) including argv positions and validation errors, plus
    `-C <dir>` working-directory change for input/pattern/output resolution
    and program execution;
  * Wave 8: `x test` `-fullpath` (absolute display paths in list/human/JSON),
    `-x` (compile/run command lines and JSON `commands`), `-vet off|list|all`
    (parse-only `x vet` checks before compiling), and `-parallel`/`-p`
    (bounded concurrent test execution with deterministic result order);
  * Wave 9: second `x build`/`x run` C compiler pass-through batch (`-include`,
    `-imacros`, `-iquote`, `-idirafter`, `-isystem-after`, `-isysroot`,
    `-march=`, `-mtune=`, `-mcpu=`, `-fvisibility=`, and the verbatim boolean
    flags) with validation errors and argv ordering, plus `x vet -C <dir>`
    working-directory change for input and package-pattern resolution.
  * Wave 10 (Round 3): backend/GC hooks (`--emit-llvm`, `--jit`, `--interp`,
    `--gc=lxr|zgc|greentea|datas` with default lxr, `--pipeline`, `--facts`,
    `--cache`, `--native`, `--legacy-c`), `x diff-opt`, and the pure-X
    toolchain drivers: `x cc`, `x ar`, `x nm`, `x objdump`, `x strip`,
    `x go`, `x zig`, `x cargo`/`x rustc`/`x rustfmt`/`x clippy`/`x rustdoc`
    (Phase 2A: 100% pure-X internal engines, zero external toolchain
    processes; `toolchain/empty_path_isolation` runs every core subcommand
    with PATH set to an empty directory).

Round 3 Wave 10 additions: `x nm -U`/`--no-demangle`, `x strip
--keep-section=<name>`（真正保留节）与 strip 后对象重链接（重定位符号索引
重映射）, `x cargo new --registry`, `x cargo clean -n/-r/--target/-p/
--workspace` 与 `x cargo tree`/`metadata` 的扩展选项解析, `x zig init
-m/--minimal`, `x zig zen --list`, `x zig test-obj/objdump/objcopy/ranlib`.

The pure-X stage1 mirror of every Round 3 subcommand is checked separately by
`compiler/tests/toolchain_cli/stage1_toolchain_check.py`.

Set X_BIN to point at another compiler binary.
"""

from __future__ import annotations

import json
import os
import pathlib
import platform
import re
import subprocess
import sys
import tempfile

HERE = pathlib.Path(__file__).resolve().parent
ROOT = HERE.parents[2]
FIXTURES = HERE / "fixtures"
COMPILER = ROOT / "compiler" / "_build" / "default" / "bin" / "x.exe"
PROBE = FIXTURES / "cc_probe.py"

HELLO = FIXTURES / "hello.x"
ARGS = FIXTURES / "args.x"
BAD_PARSE = FIXTURES / "bad_parse.x"
BAD_LOWER = FIXTURES / "bad_lower.x"

TESTS_DIR = FIXTURES / "tests"
PASSING_TEST = TESTS_DIR / "passing_test.x"
WITH_OUT_TEST = TESTS_DIR / "with_out_test.x"
BAD_OUT_TEST = TESTS_DIR / "bad_out_test.x"
FAILING_TEST = TESTS_DIR / "failing_test.x"
TIMEOUT_TEST = TESTS_DIR / "timeout_test.x"
BENCH_FAIL = FIXTURES / "bench_fail.x"
MODNAME_TEST = TESTS_DIR / "modname_test.x"
NESTED_TEST = TESTS_DIR / "nested" / "sub_test.x"
VET_CLEAN = FIXTURES / "vet" / "clean.x"
VET_WARN = FIXTURES / "vet" / "warn.x"
VET_UNREACHABLE = FIXTURES / "vet" / "unreachable.x"
DOC_API = FIXTURES / "doc" / "api.x"

INIT_SOURCE = (
    'module main\n\n'
    'export function main() {\n'
    '    print("hello, X")\n'
    '}\n'
)

ENV_NAMES = [
    "XROOT",
    "XVERSION",
    "XSTDLIB",
    "XCACHE",
    "XCC",
    "XCFLAGS",
    "XOS",
    "XARCH",
    "XTARGET",
]
SUPPORTED_TARGETS = [
    "x86_64-windows-gnu",
    "x86_64-linux-gnu",
    "aarch64-linux-gnu",
    "aarch64-macos",
    "x86_64-macos",
]
VERSION_RE = re.compile(r"^x 0\.1\.0 \(frontend OCaml [^)\n]+\)\n$")
ERROR_RE = re.compile(r"^(.*):(\d+):(\d+): error: (.*)$")
WARNING_RE = re.compile(r"^(.*):(\d+):(\d+): warning: (.*)$")
NEW_COMMANDS = ("test", "list", "clean", "init", "new", "vet", "doc", "fmt",
                "mod", "work", "bench", "profile")
WORK_HEADER = "// x.work \u2014 workspace module list\n"
C_PASSTHROUGH_BOOL_FLAGS = [
    "-ffreestanding", "-fno-builtin", "-fcommon", "-fno-common",
    "-fomit-frame-pointer", "-fstack-protector", "-fstack-protector-strong",
    "-fstack-protector-all", "-fno-stack-protector", "-nostdlibinc",
    "-nobuiltininc", "-pedantic", "-Qunused-arguments",
    "-ffunction-sections", "-fdata-sections", "-fno-plt",
]


class TestFailure(Exception):
    pass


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


def norm(text: str) -> str:
    return text.replace("\r\n", "\n")


def run_x(
    compiler: pathlib.Path,
    args: list[str],
    *,
    cwd: pathlib.Path = ROOT,
    env: dict[str, str] | None = None,
    timeout: int = 120,
) -> subprocess.CompletedProcess[str]:
    try:
        result = subprocess.run(
            [str(compiler), *args],
            cwd=str(cwd),
            env=env,
            stdin=subprocess.DEVNULL,
            stdout=subprocess.PIPE,
            stderr=subprocess.PIPE,
            text=True,
            encoding="utf-8",
            errors="replace",
            timeout=timeout,
        )
    except subprocess.TimeoutExpired as exc:
        raise TestFailure(f"timed out after {timeout}s: x {' '.join(args)}") from exc
    result.stdout = norm(result.stdout)
    result.stderr = norm(result.stderr)
    return result


def require(condition: bool, message: str) -> None:
    if not condition:
        raise TestFailure(message)


def expect_eq(actual, expected, what: str) -> None:
    if actual != expected:
        raise TestFailure(f"{what}: expected {expected!r}, got {actual!r}")


def first_line(text: str) -> str:
    return text.split("\n", 1)[0]


def parse_human_error(result: subprocess.CompletedProcess[str], source: pathlib.Path):
    if result.returncode != 1:
        raise TestFailure(
            f"expected exit 1, got {result.returncode}; stderr={result.stderr[:300]!r}"
        )
    if result.stdout != "":
        raise TestFailure(f"expected empty stdout, got {result.stdout[:200]!r}")
    lines = result.stderr.split("\n")
    match = ERROR_RE.match(lines[0])
    if not match:
        raise TestFailure(f"diagnostic first line malformed: {lines[0]!r}")
    file_text, line_text, col_text, message = match.groups()
    expect_eq(file_text, str(source), "diagnostic file")
    return int(line_text), int(col_text), message, lines


def probe_cc(log_path: pathlib.Path) -> str:
    display = [str(sys.executable), str(PROBE), str(log_path)]
    if any(" " in item for item in display):
        raise TestFailure(
            "cc probe path contains spaces; --cc word splitting does not quote"
        )
    return " ".join(display)


def probe_log_args(log_path: pathlib.Path) -> list[str]:
    if not log_path.exists():
        raise TestFailure(f"cc probe log missing (C compiler was not invoked?): {log_path}")
    return json.loads(log_path.read_text(encoding="utf-8"))


def flag_value(args: list[str], flag: str) -> str:
    if flag not in args:
        raise TestFailure(f"flag {flag!r} missing from compiler args: {args!r}")
    index = args.index(flag)
    if index + 1 >= len(args):
        raise TestFailure(f"flag {flag!r} has no value in compiler args: {args!r}")
    return args[index + 1]


def args_index_pair(args: list[str], flag: str, value: str) -> int:
    for index in range(len(args) - 1):
        if args[index] == flag and args[index + 1] == value:
            return index
    raise TestFailure(
        f"pair {flag!r} {value!r} missing from compiler args: {args!r}"
    )


def expect_usage_error(
    result: subprocess.CompletedProcess[str], command: str, needle: str, what: str
) -> None:
    expect_eq(result.returncode, 2, f"{what} exit")
    expect_eq(result.stdout, "", f"{what} stdout")
    require(f"x {command}: " in result.stderr and needle in result.stderr,
            f"{what} stderr: {result.stderr[:300]!r}")
    require("Usage:" in result.stderr, f"{what} missing usage")


def c_passthrough_error_cases(work: pathlib.Path) -> list[tuple[list[str], str]]:
    missing_dir = work / "no_such_dir"
    missing_file = work / "no_such_file.h"
    not_dir = work / "not_a_dir"
    if not not_dir.exists():
        not_dir.write_text("x\n", encoding="utf-8", newline="\n")
    return [
        (["-L"], "option `-L` requires a value"),
        (["-Xlinker"], "option `-Xlinker` requires a value"),
        (["-isystem"], "option `-isystem` requires a value"),
        (["-D"], "option `-D` requires a value"),
        (["-U"], "option `-U` requires a value"),
        (["-D", ""], "option `-D` requires a non-empty macro"),
        (["-U", "   "], "option `-U` requires a non-empty macro"),
        (["-L", ""], "option `-L` requires a non-empty directory"),
        (
            ["-L", str(missing_dir)],
            f"library directory `{missing_dir}` does not exist or is not a directory",
        ),
        (["-L", str(not_dir)], "library directory"),
        (["-isystem", ""], "option `-isystem` requires a non-empty directory"),
        (
            ["-isystem", str(missing_dir)],
            f"system include directory `{missing_dir}` does not exist or is not a directory",
        ),
        (["-isystem", str(not_dir)], "system include directory"),
        (["-include"], "option `-include` requires a value"),
        (["-imacros"], "option `-imacros` requires a value"),
        (["-iquote"], "option `-iquote` requires a value"),
        (["-idirafter"], "option `-idirafter` requires a value"),
        (["-isystem-after"], "option `-isystem-after` requires a value"),
        (["-isysroot"], "option `-isysroot` requires a value"),
        (["-include", ""], "option `-include` requires a non-empty file"),
        (["-imacros", "   "], "option `-imacros` requires a non-empty file"),
        (["-iquote", ""], "option `-iquote` requires a non-empty directory"),
        (["-idirafter", ""], "option `-idirafter` requires a non-empty directory"),
        (["-isystem-after", ""],
         "option `-isystem-after` requires a non-empty directory"),
        (["-isysroot", ""], "option `-isysroot` requires a non-empty directory"),
        (
            ["-include", str(missing_file)],
            f"include file `{missing_file}` does not exist or is not a file",
        ),
        (["-include", str(work)], "include file"),
        (
            ["-imacros", str(missing_file)],
            f"macro include file `{missing_file}` does not exist or is not a file",
        ),
        (["-imacros", str(work)], "macro include file"),
        (
            ["-iquote", str(missing_dir)],
            f"quote include directory `{missing_dir}` does not exist or is not a directory",
        ),
        (["-iquote", str(not_dir)], "quote include directory"),
        (
            ["-idirafter", str(missing_dir)],
            f"after include directory `{missing_dir}` does not exist or is not a directory",
        ),
        (["-idirafter", str(not_dir)], "after include directory"),
        (
            ["-isystem-after", str(missing_dir)],
            f"system include after directory `{missing_dir}` does not exist or is not a directory",
        ),
        (["-isystem-after", str(not_dir)], "system include after directory"),
        (
            ["-isysroot", str(missing_dir)],
            f"sysroot directory `{missing_dir}` does not exist or is not a directory",
        ),
        (["-isysroot", str(not_dir)], "sysroot directory"),
        (["-march"], "option `-march` requires a value"),
        (["-mtune"], "option `-mtune` requires a value"),
        (["-mcpu"], "option `-mcpu` requires a value"),
        (["-fvisibility"], "option `-fvisibility` requires a value"),
        (["-march="], "option `-march=<value>` requires a non-empty value"),
        (["-mtune=   "], "option `-mtune=<value>` requires a non-empty value"),
        (["-mcpu="], "option `-mcpu=<value>` requires a non-empty value"),
        (["-fvisibility="],
         "option `-fvisibility=<value>` requires a non-empty value"),
        (["-Xlinker", ""], "option `-Xlinker` requires a non-empty argument"),
        (["-Wl,"], "option `-Wl,<arg>` requires a non-empty argument"),
        (["-Wa,"], "option `-Wa,<arg>` requires a non-empty argument"),
        (["-Wp,"], "option `-Wp,<arg>` requires a non-empty argument"),
        (["-Wl,   "], "option `-Wl,<arg>` requires a non-empty argument"),
    ]


def exe_suffix() -> str:
    return ".exe" if os.name == "nt" else ""


def expected_exe_name(stem: str) -> str:
    return stem + exe_suffix()


def exe_output_path(path: pathlib.Path) -> pathlib.Path:
    if os.name == "nt" and not str(path).endswith(".exe"):
        return pathlib.Path(str(path) + ".exe")
    return path


def host_triple() -> str:
    if sys.platform == "win32":
        return "x86_64-windows-gnu"
    machine = platform.machine().lower()
    if sys.platform == "darwin":
        return "aarch64-macos" if machine in ("arm64", "aarch64") else "x86_64-macos"
    if machine in ("aarch64", "arm64"):
        return "aarch64-linux-gnu"
    return "x86_64-linux-gnu"


class Suite:
    def __init__(self, compiler: pathlib.Path):
        self.compiler = compiler
        self.base_env = dict(os.environ)
        for key in ("X_CC", "X_CFLAGS", "X_STDLIB", "X_CACHE", "X_BIN",
                    "X_TEST_SHORT", "X_TEST_KEEP"):
            self.base_env.pop(key, None)
        self.base_env["PYTHONUTF8"] = "1"
        self.base_env["PYTHONIOENCODING"] = "utf-8"
        self.passed = 0
        self.failed = 0
        self.failures: list[str] = []

    def record(self, name: str, func) -> None:
        try:
            func()
        except TestFailure as exc:
            self.failed += 1
            self.failures.append(name)
            print(f"FAIL {name}: {exc}")
        except Exception as exc:  # keep runner diagnostics on one ASCII line
            self.failed += 1
            self.failures.append(name)
            detail = f"{type(exc).__name__}: {exc}"
            print(f"FAIL {name}: {detail}")
        else:
            self.passed += 1
            print(f"PASS {name}")

    def x(self, args, *, cwd=ROOT, env=None, timeout=120):
        args = list(args)
        if args and args[0] in ("build", "run"):
            skip = len(args) > 1 and args[1] in ("--help", "-h")
            for flag in ("--legacy-c", "--native", "--emit-llvm", "--jit",
                         "--interp", "--backend"):
                if flag in args or any(a.startswith("--backend=") for a in args):
                    skip = True
            if not skip:
                insert_at = 1
                if "-C" in args:
                    ci = args.index("-C")
                    if ci + 2 <= len(args):
                        insert_at = ci + 2
                args = args[:insert_at] + ["--legacy-c"] + args[insert_at:]
        return run_x(self.compiler, args, cwd=cwd, env=env, timeout=timeout)

    def x_raw(self, args, *, cwd=ROOT, env=None, timeout=120):
        return run_x(self.compiler, args, cwd=cwd, env=env, timeout=timeout)

    @staticmethod
    def write(path: pathlib.Path, text: str) -> None:
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_text(text, encoding="utf-8", newline="\n")

    # ---- help --------------------------------------------------------------
    def check_help(self, tmp: pathlib.Path) -> None:
        no_args = self.x([], env=self.base_env)
        expect_eq(no_args.returncode, 0, "x (no args) exit")
        expect_eq(no_args.stderr, "", "x (no args) stderr")
        for needle in ("Usage:", "x build", "x run", "x xir", "x check",
                       "x env", "x version", "x help", "--color",
                       "x test", "x list", "x clean", "x init", "x new",
                       "x vet", "x doc", "x fmt", "x mod", "x work",
                       "x bench", "x profile"):
            require(needle in no_args.stdout, f"usage missing {needle!r}")

        help_cmd = self.x(["help"], env=self.base_env)
        expect_eq(help_cmd.returncode, 0, "x help exit")
        expect_eq(help_cmd.stderr, "", "x help stderr")
        expect_eq(help_cmd.stdout, no_args.stdout, "x help output")

        for flag in ("--help", "-h"):
            result = self.x([flag], env=self.base_env)
            expect_eq(result.returncode, 0, f"x {flag} exit")
            expect_eq(result.stderr, "", f"x {flag} stderr")
            expect_eq(result.stdout, no_args.stdout, f"x {flag} output")

    def check_help_topics(self) -> None:
        for cmd in ("build", "run", "xir", "check", "env", "version", *NEW_COMMANDS):
            via_help = self.x(["help", cmd], env=self.base_env)
            expect_eq(via_help.returncode, 0, f"x help {cmd} exit")
            require("Usage:" in via_help.stdout, f"x help {cmd} missing Usage")
            require(cmd in via_help.stdout, f"x help {cmd} missing command name")
            via_flag = self.x([cmd, "--help"], env=self.base_env)
            expect_eq(via_flag.returncode, 0, f"x {cmd} --help exit")
            expect_eq(via_flag.stdout, via_help.stdout, f"x {cmd} --help output")
        help_help = self.x(["help", "help"], env=self.base_env)
        expect_eq(help_help.returncode, 0, "x help help exit")
        require("x help [command]" in help_help.stdout, "x help help missing synopsis")
        build_long = self.x(["build", "--help"], env=self.base_env)
        build_short = self.x(["build", "-h"], env=self.base_env)
        expect_eq(build_short.stdout, build_long.stdout, "build -h output")
        require("x build <file.x>" in build_long.stdout, "build --help missing synopsis")

    def check_help_errors(self) -> None:
        unknown_topic = self.x(["help", "nope"], env=self.base_env)
        expect_eq(unknown_topic.returncode, 2, "x help nope exit")
        require("x help: unknown command `nope`" in unknown_topic.stderr,
                f"stderr: {unknown_topic.stderr[:200]!r}")

        unknown_cmd = self.x(["frobnicate"], env=self.base_env)
        expect_eq(unknown_cmd.returncode, 2, "unknown command exit")
        expect_eq(unknown_cmd.stdout, "", "unknown command stdout")
        require("x: unknown command `frobnicate`" in unknown_cmd.stderr,
                f"stderr: {unknown_cmd.stderr[:200]!r}")
        require("Usage:" in unknown_cmd.stderr, "unknown command should print usage")

        unknown_opt = self.x(["--definitely-not-an-option"], env=self.base_env)
        expect_eq(unknown_opt.returncode, 2, "unknown top-level option exit")
        require("x: unknown option `--definitely-not-an-option`" in unknown_opt.stderr,
                f"stderr: {unknown_opt.stderr[:200]!r}")

    # ---- version -----------------------------------------------------------
    def check_version(self) -> None:
        plain = self.x(["version"], env=self.base_env)
        expect_eq(plain.returncode, 0, "x version exit")
        expect_eq(plain.stderr, "", "x version stderr")
        require(VERSION_RE.match(plain.stdout) is not None,
                f"version output format: {plain.stdout!r}")
        for args in (["--version"], ["-V"]):
            result = self.x(args, env=self.base_env)
            expect_eq(result.returncode, 0, f"x {' '.join(args)} exit")
            expect_eq(result.stdout, plain.stdout, f"x {' '.join(args)} output")

        short = self.x(["version", "--short"], env=self.base_env)
        expect_eq(short.returncode, 0, "version --short exit")
        expect_eq(short.stderr, "", "version --short stderr")
        expect_eq(short.stdout, "0.1.0\n", "version --short output")
        require("OCaml" not in short.stdout, "version --short must not include OCaml version")

        short_alias = self.x(["--version", "--short"], env=self.base_env)
        expect_eq(short_alias.returncode, 0, "--version --short exit")
        expect_eq(short_alias.stdout, "0.1.0\n", "--version --short output")

        bad = self.x(["version", "--bogus"], env=self.base_env)
        expect_eq(bad.returncode, 2, "version invalid option exit")
        expect_eq(bad.stdout, "", "version invalid option stdout")
        require("x version: unknown option `--bogus`" in bad.stderr,
                f"stderr: {bad.stderr[:200]!r}")

    # ---- global options ----------------------------------------------------
    def check_globals(self) -> None:
        plain = self.x(["version"], env=self.base_env)
        before = self.x(
            ["-v", "--quiet", "--color=never", "version"], env=self.base_env
        )
        expect_eq(before.returncode, 0, "globals before command exit")
        expect_eq(before.stdout, plain.stdout, "globals before command output")

        after_env = self.x(
            ["env", "-q", "--verbose", "--color=always", "XVERSION"], env=self.base_env
        )
        expect_eq(after_env.returncode, 0, "globals after command exit")
        expect_eq(after_env.stdout, "0.1.0\n", "globals after command output")

        after_check = self.x(
            ["check", str(HELLO), "--color=never", "-v"], env=self.base_env
        )
        expect_eq(after_check.returncode, 0, "check with trailing globals exit")
        expect_eq(after_check.stdout, "", "check with trailing globals stdout")

        for args in (
            ["--color=bogus", "version"],
            ["env", "--color=purple", "XROOT"],
            ["check", "--color=always-ish", str(HELLO)],
        ):
            bad = self.x(args, env=self.base_env)
            expect_eq(bad.returncode, 2, f"invalid color exit for {args!r}")
            require("--color" in bad.stderr, f"invalid color message: {bad.stderr[:200]!r}")
            require("bogus" in bad.stderr or "purple" in bad.stderr
                    or "always-ish" in bad.stderr,
                    f"invalid color should echo value: {bad.stderr[:200]!r}")

        missing = self.x(["--color"], env=self.base_env)
        expect_eq(missing.returncode, 2, "--color missing value exit")

    # ---- env ---------------------------------------------------------------
    def env_all(self, env: dict[str, str] | None = None) -> dict[str, str]:
        result = self.x(["env"], env=env or self.base_env)
        expect_eq(result.returncode, 0, "x env exit")
        expect_eq(result.stderr, "", "x env stderr")
        values: dict[str, str] = {}
        names: list[str] = []
        for line in result.stdout.splitlines():
            require("=" in line, f"env line missing '=': {line!r}")
            name, value = line.split("=", 1)
            names.append(name)
            values[name] = value
        expect_eq(names, ENV_NAMES, "x env names/order")
        return values

    def check_env_all(self) -> None:
        values = self.env_all()
        expect_eq(values["XVERSION"], "0.1.0", "XVERSION")
        root = pathlib.Path(values["XROOT"])
        require(root.is_dir(), f"XROOT is not a directory: {root}")
        require((root / "stdlib").is_dir(), f"XROOT has no stdlib dir: {root}")
        expect_eq(pathlib.Path(values["XSTDLIB"]), root / "stdlib", "XSTDLIB")
        expect_eq(pathlib.Path(values["XCACHE"]), root / ".xcache", "XCACHE")
        expect_eq(values["XCC"], "zig cc" if sys.platform == "win32" else "cc", "XCC")
        expect_eq(values["XCFLAGS"], "", "XCFLAGS")
        expected_os = "windows" if sys.platform == "win32" else (
            "macos" if sys.platform == "darwin" else "linux"
        )
        expect_eq(values["XOS"], expected_os, "XOS")
        require(values["XARCH"] != "", "XARCH must not be empty")
        expect_eq(values["XTARGET"], f"{values['XARCH']}-{values['XOS']}", "XTARGET")

    def check_env_single(self) -> None:
        values = self.env_all()
        for name in ENV_NAMES:
            result = self.x(["env", name], env=self.base_env)
            expect_eq(result.returncode, 0, f"x env {name} exit")
            expect_eq(result.stderr, "", f"x env {name} stderr")
            expect_eq(result.stdout, values[name] + "\n", f"x env {name} output")
        multi = self.x(["env", "XROOT", "XCC"], env=self.base_env)
        expect_eq(multi.returncode, 0, "x env multi exit")
        expect_eq(
            multi.stdout,
            values["XROOT"] + "\n" + values["XCC"] + "\n",
            "x env multi output",
        )

    def check_env_overrides(self, tmp: pathlib.Path) -> None:
        over = dict(self.base_env)
        custom_stdlib = str(tmp / "custom_stdlib")
        custom_cache = str(tmp / "custom_cache")
        over["X_CC"] = "my-cc --flag"
        over["X_CFLAGS"] = "-DFOO -DBAR"
        over["X_STDLIB"] = custom_stdlib
        over["X_CACHE"] = custom_cache
        values = self.env_all(env=over)
        expect_eq(values["XCC"], "my-cc --flag", "XCC override")
        expect_eq(values["XCFLAGS"], "-DFOO -DBAR", "XCFLAGS override")
        expect_eq(values["XSTDLIB"], custom_stdlib, "XSTDLIB override")
        expect_eq(values["XCACHE"], custom_cache, "XCACHE override")
        for name in ("XCC", "XCFLAGS", "XSTDLIB", "XCACHE"):
            single = self.x(["env", name], env=over)
            expect_eq(single.returncode, 0, f"override x env {name} exit")
            expect_eq(single.stdout, values[name] + "\n", f"override x env {name}")

    def check_env_errors(self) -> None:
        unknown = self.x(["env", "NOT_A_NAME"], env=self.base_env)
        expect_eq(unknown.returncode, 2, "env unknown name exit")
        expect_eq(unknown.stdout, "", "env unknown name stdout")
        require("x env: unknown variable `NOT_A_NAME`" in unknown.stderr,
                f"stderr: {unknown.stderr[:200]!r}")

        bad_opt = self.x(["env", "--bogus"], env=self.base_env)
        expect_eq(bad_opt.returncode, 2, "env unknown option exit")
        require("x env: unknown option `--bogus`" in bad_opt.stderr,
                f"stderr: {bad_opt.stderr[:200]!r}")

        help_res = self.x(["env", "--help"], env=self.base_env)
        expect_eq(help_res.returncode, 0, "env --help exit")
        require("Usage:" in help_res.stdout and "XROOT" in help_res.stdout,
                "env --help missing names")

    # ---- check -------------------------------------------------------------
    def check_check_ok(self) -> None:
        for path in (HELLO, ARGS):
            result = self.x(["check", str(path)], env=self.base_env)
            expect_eq(result.returncode, 0, f"x check {path.name} exit")
            expect_eq(result.stdout, "", f"x check {path.name} stdout")
            expect_eq(result.stderr, "", f"x check {path.name} stderr")

    def check_check_ok_json(self) -> None:
        for args in (
            ["check", "--json", str(HELLO)],
            ["check", str(HELLO), "--message-format=json"],
        ):
            result = self.x(args, env=self.base_env)
            expect_eq(result.returncode, 0, f"x {' '.join(args)} exit")
            expect_eq(result.stderr, "", f"x {' '.join(args)} stderr")
            expect_eq(
                result.stdout,
                '{"ok":true,"diagnostics":[]}\n',
                f"x {' '.join(args)} stdout",
            )
            parsed = json.loads(result.stdout)
            expect_eq(parsed, {"ok": True, "diagnostics": []}, "json success payload")
            expect_eq(list(parsed.keys()), ["ok", "diagnostics"], "success key order")

    def check_check_does_not_invoke_cc(self) -> None:
        env = dict(self.base_env)
        env["X_CC"] = "definitely-not-a-real-cc"
        result = self.x(["check", str(HELLO)], env=env)
        expect_eq(result.returncode, 0, "check with bogus X_CC exit")
        expect_eq(result.stderr, "", "check with bogus X_CC stderr")

    def check_check_human_errors(self) -> None:
        parse_res = self.x(["check", str(BAD_PARSE)], env=self.base_env)
        line, col, message, lines = parse_human_error(parse_res, BAD_PARSE)
        expect_eq((line, col), (2, 13), "bad_parse position")
        require("expected keyword `then`" in message, f"bad_parse message: {message!r}")
        require(len(lines) >= 3 and lines[2].strip() == "^", "missing caret line")

        lower_res = self.x(["check", str(BAD_LOWER)], env=self.base_env)
        line, col, message, lines = parse_human_error(lower_res, BAD_LOWER)
        expect_eq((line, col), (6, 13), "bad_lower position")
        require("expects `integer` but got `string`" in message,
                f"bad_lower message: {message!r}")
        require(len(lines) >= 3 and lines[2].strip() == "^", "missing caret line")

    def check_check_json_errors(self) -> None:
        for args, source, line, col, needle, expected_code, expected_category in (
            (["check", "--json", str(BAD_PARSE)], BAD_PARSE, 2, 13,
             "expected keyword `then`", "XPRS001", "parse"),
            (["check", str(BAD_LOWER), "--message-format=json"], BAD_LOWER, 6, 13,
             "expects `integer` but got `string`", "XTYP001", "type"),
        ):
            result = self.x(args, env=self.base_env)
            expect_eq(result.returncode, 1, f"x {' '.join(args)} exit")
            expect_eq(result.stderr, "", f"x {' '.join(args)} stderr")
            require(result.stdout.startswith('{"ok":false,"diagnostics":['),
                    f"json shape: {result.stdout[:120]!r}")
            parsed = json.loads(result.stdout)
            expect_eq(parsed["ok"], False, "json ok")
            expect_eq(list(parsed.keys()), ["ok", "diagnostics"], "top-level keys")
            diags = parsed["diagnostics"]
            expect_eq(len(diags), 1, "diagnostics count")
            diag = diags[0]
            expect_eq(list(diag.keys()),
                      ["file", "line", "column", "severity", "message",
                       "code", "category", "help"], "diag keys")
            expect_eq(diag["file"], str(source), "diag file")
            expect_eq(diag["line"], line, "diag line")
            expect_eq(diag["column"], col, "diag column")
            expect_eq(diag["severity"], "error", "diag severity")
            require(needle in diag["message"], f"diag message: {diag['message']!r}")
            expect_eq(diag["code"], expected_code, "diag code")
            expect_eq(diag["category"], expected_category, "diag category")
            require(isinstance(diag["help"], str) and diag["help"] != "",
                    f"diag help: {diag['help']!r}")

    def check_check_multiple(self) -> None:
        ok_many = self.x(["check", str(HELLO), str(ARGS)], env=self.base_env)
        expect_eq(ok_many.returncode, 0, "check two good files exit")
        expect_eq(ok_many.stdout, "", "check two good files stdout")

        bad_many = self.x(["check", str(HELLO), str(BAD_LOWER)], env=self.base_env)
        expect_eq(bad_many.returncode, 1, "check with bad file exit")
        expect_eq(bad_many.stdout, "", "check with bad file stdout")
        line, col, _, _ = parse_human_error(bad_many, BAD_LOWER)
        expect_eq((line, col), (6, 13), "multi check bad position")

        json_many = self.x(
            ["check", "--json", str(HELLO), str(BAD_PARSE), str(BAD_LOWER)],
            env=self.base_env,
        )
        expect_eq(json_many.returncode, 1, "check multi json exit")
        expect_eq(json_many.stderr, "", "check multi json stderr")
        parsed = json.loads(json_many.stdout)
        expect_eq(parsed["ok"], False, "multi json ok")
        expect_eq(len(parsed["diagnostics"]), 2, "multi json diagnostic count")
        expect_eq(parsed["diagnostics"][0]["file"], str(BAD_PARSE), "multi diag 0 file")
        expect_eq(parsed["diagnostics"][1]["file"], str(BAD_LOWER), "multi diag 1 file")
        expect_eq((parsed["diagnostics"][0]["line"], parsed["diagnostics"][0]["column"]),
                  (2, 13), "multi diag 0 position")
        expect_eq((parsed["diagnostics"][1]["line"], parsed["diagnostics"][1]["column"]),
                  (6, 13), "multi diag 1 position")

    def check_check_errors(self, tmp: pathlib.Path) -> None:
        missing = tmp / "missing_check.x"
        human = self.x(["check", str(missing)], env=self.base_env)
        expect_eq(human.returncode, 2, "check missing file exit")
        expect_eq(human.stdout, "", "check missing file stdout")
        require(human.stderr.startswith("x: "), f"missing file stderr: {human.stderr[:200]!r}")
        require(str(missing) in human.stderr, "missing file stderr should name path")
        require("No such file" in human.stderr, "missing file stderr should explain")

        as_json = self.x(["check", "--json", str(missing)], env=self.base_env)
        expect_eq(as_json.returncode, 2, "check missing file json exit")
        expect_eq(as_json.stderr, "", "check missing file json stderr")
        parsed = json.loads(as_json.stdout)
        expect_eq(parsed["ok"], False, "missing json ok")
        expect_eq(len(parsed["diagnostics"]), 1, "missing json count")
        diag = parsed["diagnostics"][0]
        expect_eq(diag["file"], str(missing), "missing json file")
        expect_eq(diag["line"], 0, "missing json line")
        expect_eq(diag["column"], 0, "missing json column")
        expect_eq(diag["severity"], "error", "missing json severity")
        require("No such file" in diag["message"], f"missing json message: {diag['message']!r}")

        no_files = self.x(["check"], env=self.base_env)
        expect_eq(no_files.returncode, 2, "check without files exit")
        require("x check: missing input file" in no_files.stderr,
                f"stderr: {no_files.stderr[:200]!r}")

        bad_opt = self.x(["check", "--bogus", str(HELLO)], env=self.base_env)
        expect_eq(bad_opt.returncode, 2, "check unknown option exit")
        require("x check: unknown option `--bogus`" in bad_opt.stderr,
                f"stderr: {bad_opt.stderr[:200]!r}")

        bad_fmt = self.x(
            ["check", "--message-format=yaml", str(HELLO)], env=self.base_env
        )
        expect_eq(bad_fmt.returncode, 2, "check bad message format exit")
        require("unsupported message format" in bad_fmt.stderr,
                f"stderr: {bad_fmt.stderr[:200]!r}")

    # ---- build -------------------------------------------------------------
    def check_build_errors(self, tmp: pathlib.Path) -> None:
        bad_opt = self.x(["build", "--bogus", str(HELLO)], env=self.base_env)
        expect_eq(bad_opt.returncode, 2, "build unknown option exit")
        expect_eq(bad_opt.stdout, "", "build unknown option stdout")
        require("x build: unknown option `--bogus`" in bad_opt.stderr,
                f"stderr: {bad_opt.stderr[:200]!r}")
        require("Usage:" in bad_opt.stderr, "build unknown option should print usage")

        no_file = self.x(["build", "--emit", "c"], env=self.base_env)
        expect_eq(no_file.returncode, 2, "build without file exit")
        require("x build: missing input file" in no_file.stderr,
                f"stderr: {no_file.stderr[:200]!r}")

        missing = tmp / "missing_build.x"
        missing_res = self.x(["build", str(missing)], env=self.base_env)
        expect_eq(missing_res.returncode, 2, "build missing file exit")
        expect_eq(missing_res.stdout, "", "build missing file stdout")
        require(missing_res.stderr.startswith("x: "),
                f"missing file stderr: {missing_res.stderr[:200]!r}")
        require(str(missing) in missing_res.stderr, "missing build path not named")

        bad_opt_level = self.x(["build", str(HELLO), "-O", "9"], env=self.base_env)
        expect_eq(bad_opt_level.returncode, 2, "build invalid -O exit")
        require("x build: invalid optimization level `9`" in bad_opt_level.stderr,
                f"stderr: {bad_opt_level.stderr[:200]!r}")

        bad_opt2 = self.x(["build", str(HELLO), "--opt", "fast"], env=self.base_env)
        expect_eq(bad_opt2.returncode, 2, "build invalid --opt exit")
        require("invalid optimization level `fast`" in bad_opt2.stderr,
                f"stderr: {bad_opt2.stderr[:200]!r}")

        bad_emit = self.x(["build", str(HELLO), "--emit", "llvm"], env=self.base_env)
        expect_eq(bad_emit.returncode, 2, "build invalid --emit exit")
        require("invalid --emit value `llvm`" in bad_emit.stderr,
                f"stderr: {bad_emit.stderr[:200]!r}")

        bad_target = self.x(
            ["build", str(HELLO), "--target", "sparc-unknown-linux"],
            env=self.base_env,
        )
        expect_eq(bad_target.returncode, 2, "build unsupported target exit")
        require("x build: unsupported target `sparc-unknown-linux`" in bad_target.stderr,
                f"stderr: {bad_target.stderr[:200]!r}")

    def check_build_json_errors(self, tmp: pathlib.Path) -> None:
        parse_res = self.x(["build", "--json", str(BAD_PARSE)], env=self.base_env)
        expect_eq(parse_res.returncode, 1, "build json parse error exit")
        expect_eq(parse_res.stderr, "", "build json parse error stderr")
        parsed = json.loads(parse_res.stdout)
        expect_eq(parsed["ok"], False, "build json ok")
        diag = parsed["diagnostics"][0]
        expect_eq(list(diag.keys()),
                  ["file", "line", "column", "severity", "message",
                   "code", "category", "help"], "build diag keys")
        expect_eq(diag["file"], str(BAD_PARSE), "build diag file")
        expect_eq((diag["line"], diag["column"]), (2, 13), "build diag position")
        expect_eq(diag["severity"], "error", "build diag severity")
        require("expected keyword `then`" in diag["message"],
                f"build diag message: {diag['message']!r}")
        expect_eq(diag["code"], "XPRS001", "build diag code")
        expect_eq(diag["category"], "parse", "build diag category")

        lower_res = self.x(
            ["build", str(BAD_LOWER), "--message-format=json"], env=self.base_env
        )
        expect_eq(lower_res.returncode, 1, "build message-format json exit")
        expect_eq(lower_res.stderr, "", "build message-format json stderr")
        parsed = json.loads(lower_res.stdout)
        diag = parsed["diagnostics"][0]
        expect_eq(diag["file"], str(BAD_LOWER), "build lower diag file")
        expect_eq((diag["line"], diag["column"]), (6, 13), "build lower diag position")
        require("expects `integer` but got `string`" in diag["message"],
                f"build lower diag message: {diag['message']!r}")

        missing = tmp / "missing_build_json.x"
        missing_res = self.x(["build", "--json", str(missing)], env=self.base_env)
        expect_eq(missing_res.returncode, 2, "build json missing exit")
        expect_eq(missing_res.stderr, "", "build json missing stderr")
        parsed = json.loads(missing_res.stdout)
        expect_eq(parsed["ok"], False, "build json missing ok")
        diag = parsed["diagnostics"][0]
        expect_eq(diag["file"], str(missing), "build json missing file")
        expect_eq((diag["line"], diag["column"]), (0, 0), "build json missing position")
        require("No such file" in diag["message"],
                f"build json missing message: {diag['message']!r}")

    def check_build_default_flags(self, tmp: pathlib.Path) -> None:
        log = tmp / "log_default.json"
        result = self.x(
            ["build", str(HELLO), "--cc", probe_cc(log), "-o", str(tmp / "out_default")],
            cwd=tmp,
            env=self.base_env,
        )
        expect_eq(result.returncode, 0, f"probe build exit: {result.stderr[:300]!r}")
        expect_eq(result.stdout, "", "probe build stdout")
        args = probe_log_args(log)
        joined = " ".join(args)
        require("-std=c23" in args, f"missing -std=c23: {args!r}")
        require("-O3" in args, f"missing -O3: {args!r}")
        require("-ffp-contract=off" in args, f"missing -ffp-contract=off: {args!r}")
        require(args.index("-std=c23") < args.index("-O3") < args.index("-ffp-contract=off"),
                f"flag order changed: {args!r}")
        require("-g" not in args, f"unexpected -g in default build: {args!r}")
        require("-target" not in args, f"unexpected -target in default build: {joined}")
        require(any(a.endswith(".c") for a in args),
                f"missing C input in args: {args!r}")
        require("-o" in args, f"missing -o in args: {args!r}")

    def check_build_opt_debug(self, tmp: pathlib.Path) -> None:
        cases = [
            (["-O", "2"], "-O2", False),
            (["--opt", "s"], "-Os", False),
            (["-O", "0"], "-O0", False),
            (["-O", "3", "-g"], "-O3", True),
            (["--debug"], "-O3", True),
            (["--release"], "-O3", False),
            (["-O", "1", "--release"], "-O3", False),
            (["--release", "-O", "2"], "-O2", False),
        ]
        opt_flags = ["-O0", "-O1", "-O2", "-O3", "-Os"]
        for index, (extra, expected_opt, expect_debug) in enumerate(cases):
            log = tmp / f"log_opt_{index}.json"
            result = self.x(
                ["build", str(HELLO), "--cc", probe_cc(log), "-o",
                 str(tmp / f"out_opt_{index}"), *extra],
                cwd=tmp,
                env=self.base_env,
            )
            expect_eq(result.returncode, 0,
                      f"opt case {extra!r} exit: {result.stderr[:300]!r}")
            args = probe_log_args(log)
            found = [flag for flag in opt_flags if flag in args]
            expect_eq(found, [expected_opt], f"opt case {extra!r} optimization flag")
            expect_eq("-g" in args, expect_debug, f"debug case {extra!r} -g presence")
            require("-std=c23" in args and "-ffp-contract=off" in args,
                    f"base cflags missing for {extra!r}")

    def check_build_cflags_cc_env(self, tmp: pathlib.Path) -> None:
        log_env = tmp / "log_env.json"
        env = dict(self.base_env)
        env["X_CC"] = probe_cc(log_env)
        env["X_CFLAGS"] = "-DENVFLAG -DENV2"
        result = self.x(
            ["build", str(HELLO), "-o", str(tmp / "out_env")],
            cwd=tmp,
            env=env,
        )
        expect_eq(result.returncode, 0, f"X_CC env build exit: {result.stderr[:300]!r}")
        args = probe_log_args(log_env)
        require("-DENVFLAG" in args and "-DENV2" in args,
                f"X_CFLAGS not passed: {args!r}")

        log_cli = tmp / "log_cli.json"
        result2 = self.x(
            ["build", str(HELLO), "--cc", probe_cc(log_cli),
             "--cflags", "-DCLI1 -DCLI2", "-o", str(tmp / "out_cli")],
            cwd=tmp,
            env=env,
        )
        expect_eq(result2.returncode, 0,
                  f"--cc/--cflags override exit: {result2.stderr[:300]!r}")
        args2 = probe_log_args(log_cli)
        require("-DCLI1" in args2 and "-DCLI2" in args2,
                f"--cflags not passed: {args2!r}")
        require("-DENVFLAG" not in args2,
                f"--cflags should replace X_CFLAGS: {args2!r}")

    def check_build_output_paths(self, tmp: pathlib.Path) -> None:
        log_default = tmp / "log_out_default.json"
        work_default = tmp / "out_default_cwd"
        work_default.mkdir()
        result = self.x(
            ["build", str(HELLO), "--cc", probe_cc(log_default)],
            cwd=work_default,
            env=self.base_env,
        )
        expect_eq(result.returncode, 0, f"default output build exit: {result.stderr[:300]!r}")
        args = probe_log_args(log_default)
        out_arg = flag_value(args, "-o")
        expect_eq(pathlib.Path(out_arg).name, expected_exe_name("hello"),
                  "default output basename")
        require(not pathlib.Path(out_arg).is_absolute(),
                f"default output should be relative to cwd: {out_arg!r}")
        require((work_default / out_arg).exists(),
                f"probe output file not found: {out_arg!r}")

        for label, suffix in (("dir", ""), ("dir_slash", "/")):
            log_dir = tmp / f"log_out_{label}.json"
            work_dir = tmp / f"out_{label}_cwd"
            work_dir.mkdir()
            outdir = work_dir / "outdir"
            outdir.mkdir()
            given = str(outdir) if suffix == "" else str(outdir) + "/"
            result_dir = self.x(
                ["build", str(HELLO), "--cc", probe_cc(log_dir), "-o", given],
                cwd=work_dir,
                env=self.base_env,
            )
            expect_eq(result_dir.returncode, 0,
                      f"-o directory ({label}) exit: {result_dir.stderr[:300]!r}")
            args_dir = probe_log_args(log_dir)
            out_value = flag_value(args_dir, "-o")
            out_path = pathlib.Path(out_value)
            expect_eq(out_path.name, expected_exe_name("hello"),
                      f"-o directory ({label}) basename")
            expect_eq(
                pathlib.Path(out_value).resolve().parent,
                outdir.resolve(),
                f"-o directory ({label}) parent",
            )

    def check_build_emit_c(self, tmp: pathlib.Path) -> None:
        env = dict(self.base_env)
        env["X_CC"] = "definitely-not-a-real-cc"

        work = tmp / "emit_c_default"
        work.mkdir()
        result = self.x(["build", str(HELLO), "--emit", "c"], cwd=work, env=env)
        expect_eq(result.returncode, 0, f"--emit c exit: {result.stderr[:300]!r}")
        expect_eq(result.stdout, "", "--emit c stdout")
        expect_eq(result.stderr, "", "--emit c stderr")
        c_file = work / "hello.c"
        require(c_file.is_file(), f"default --emit c file missing: {c_file}")
        text = c_file.read_text(encoding="utf-8", errors="replace")
        require("/* Generated by the X compiler" in text, "--emit c missing C header")
        require("int main(" in text, "--emit c missing main")
        require(not (work / expected_exe_name("hello")).exists(),
                "--emit c must not produce an executable")

        work2 = tmp / "emit_c_o"
        work2.mkdir()
        out_file = work2 / "custom.c"
        result2 = self.x(
            ["build", str(HELLO), "--emit", "c", "-o", str(out_file)],
            cwd=work2,
            env=env,
        )
        expect_eq(result2.returncode, 0, f"--emit c -o file exit: {result2.stderr[:300]!r}")
        require(out_file.is_file() and out_file.stat().st_size > 0, "custom.c missing")
        require(not (work2 / "hello.c").exists(), "--emit c -o file wrote default file too")

        work3 = tmp / "emit_c_dir"
        work3.mkdir()
        outdir = work3 / "c_out"
        outdir.mkdir()
        result3 = self.x(
            ["build", str(HELLO), "--emit", "c", "-o", str(outdir)],
            cwd=work3,
            env=env,
        )
        expect_eq(result3.returncode, 0,
                  f"--emit c -o dir exit: {result3.stderr[:300]!r}")
        require((outdir / "hello.c").is_file(), "--emit c -o dir missing hello.c")

    def check_build_emit_xir(self, tmp: pathlib.Path) -> None:
        env = dict(self.base_env)
        env["X_CC"] = "definitely-not-a-real-cc"

        work = tmp / "emit_xir_default"
        work.mkdir()
        result = self.x(["build", str(HELLO), "--emit", "xir"], cwd=work, env=env)
        expect_eq(result.returncode, 0, f"--emit xir exit: {result.stderr[:300]!r}")
        expect_eq(result.stdout, "", "--emit xir stdout")
        expect_eq(result.stderr, "", "--emit xir stderr")
        xir_file = work / "hello.xir"
        require(xir_file.is_file(), f"default --emit xir file missing: {xir_file}")
        xir_text = xir_file.read_text(encoding="utf-8", errors="replace")
        require("function main(" in xir_text, "--emit xir missing main function")
        require(not (work / expected_exe_name("hello")).exists(),
                "--emit xir must not produce an executable")

        work2 = tmp / "emit_xir_o"
        work2.mkdir()
        out_file = work2 / "custom.xir"
        result2 = self.x(
            ["build", str(HELLO), "--emit", "xir", "-o", str(out_file)],
            cwd=work2,
            env=env,
        )
        expect_eq(result2.returncode, 0, f"--emit xir -o exit: {result2.stderr[:300]!r}")
        require(out_file.is_file() and out_file.stat().st_size > 0, "custom.xir missing")

    def check_build_emit_exe_and_legacy_flags(self, tmp: pathlib.Path) -> None:
        log = tmp / "log_emit_exe.json"
        out = tmp / "emit_exe_out"
        result = self.x(
            ["build", str(HELLO), "--emit", "exe", "--cc", probe_cc(log),
             "-o", str(out)],
            cwd=tmp,
            env=self.base_env,
        )
        expect_eq(result.returncode, 0, f"--emit exe exit: {result.stderr[:300]!r}")
        args = probe_log_args(log)
        expect_eq(pathlib.Path(flag_value(args, "-o")).name,
                  expected_exe_name("emit_exe_out"), "--emit exe output path")

        log2 = tmp / "log_emit_c_legacy.json"
        c_file = tmp / "legacy_emit.c"
        out2 = tmp / "legacy_out"
        result2 = self.x(
            ["build", str(HELLO), "--emit-c", str(c_file), "--emit-xir",
             str(tmp / "legacy_emit.xir"), "--cc", probe_cc(log2), "-o", str(out2)],
            cwd=tmp,
            env=self.base_env,
        )
        expect_eq(result2.returncode, 0,
                  f"--emit-c/--emit-xir legacy exit: {result2.stderr[:300]!r}")
        require(c_file.is_file() and c_file.stat().st_size > 0, "legacy --emit-c missing")
        c_text = c_file.read_text(encoding="utf-8", errors="replace")
        require("int main(" in c_text, "legacy --emit-c content wrong")
        xir_file = tmp / "legacy_emit.xir"
        require(xir_file.is_file() and xir_file.stat().st_size > 0,
                "legacy --emit-xir missing")
        probe_log_args(log2)

    def check_build_target_flags(self, tmp: pathlib.Path) -> None:
        log_host = tmp / "log_target_host.json"
        result_host = self.x(
            ["build", str(HELLO), "--cc", probe_cc(log_host), "--target", "host",
             "-o", str(tmp / "out_target_host")],
            cwd=tmp,
            env=self.base_env,
        )
        expect_eq(result_host.returncode, 0,
                  f"--target host exit: {result_host.stderr[:300]!r}")
        args_host = probe_log_args(log_host)
        require("-target" not in args_host,
                f"--target host should not pass -target: {args_host!r}")

        host = host_triple()
        log_host2 = tmp / "log_target_host_triple.json"
        result_host2 = self.x(
            ["build", str(HELLO), "--cc", probe_cc(log_host2), "--target", host,
             "-o", str(tmp / "out_target_host_triple")],
            cwd=tmp,
            env=self.base_env,
        )
        expect_eq(result_host2.returncode, 0,
                  f"--target {host} exit: {result_host2.stderr[:300]!r}")
        args_host2 = probe_log_args(log_host2)
        require("-target" not in args_host2,
                f"host triple should not pass -target: {args_host2!r}")

        cross = next(t for t in SUPPORTED_TARGETS if t != host)
        log_cross = tmp / "log_target_cross.json"
        result_cross = self.x(
            ["build", str(HELLO), "--cc", probe_cc(log_cross), "--target", cross,
             "-o", str(tmp / "out_target_cross")],
            cwd=tmp,
            env=self.base_env,
        )
        expect_eq(result_cross.returncode, 0,
                  f"--target {cross} exit: {result_cross.stderr[:300]!r}")
        args_cross = probe_log_args(log_cross)
        expect_eq(flag_value(args_cross, "-target"), cross, "cross target flag")

    def check_build_real_hello(self, tmp: pathlib.Path) -> None:
        work = tmp / "real_build"
        work.mkdir()
        out = work / "hello_real"
        c_file = work / "hello_real.c"
        xir_file = work / "hello_real.xir"
        result = self.x(
            ["build", str(HELLO), "-o", str(out), "--emit-c", str(c_file),
             "--emit-xir", str(xir_file)],
            cwd=work,
            env=self.base_env,
            timeout=300,
        )
        expect_eq(result.returncode, 0, f"real hello build exit: {result.stderr[:400]!r}")
        expect_eq(result.stdout, "", "real hello build stdout")
        expect_eq(result.stderr, "", "real hello build stderr")
        exe = pathlib.Path(str(out) + exe_suffix())
        require(exe.is_file(), f"real hello executable missing: {exe}")
        run = subprocess.run(
            [str(exe)],
            cwd=str(work),
            stdin=subprocess.DEVNULL,
            stdout=subprocess.PIPE,
            stderr=subprocess.PIPE,
            text=True,
            encoding="utf-8",
            errors="replace",
            timeout=60,
        )
        expect_eq(run.returncode, 0, "built hello exit")
        expect_eq(norm(run.stdout), "hello, X!\n", "built hello output")
        require(c_file.is_file() and "int main(" in c_file.read_text(
            encoding="utf-8", errors="replace"), "real --emit-c missing")
        require(xir_file.is_file() and "function main(" in xir_file.read_text(
            encoding="utf-8", errors="replace"), "real --emit-xir missing")

    # ---- xir ---------------------------------------------------------------
    def check_xir(self, tmp: pathlib.Path) -> None:
        result = self.x(["xir", str(HELLO)], env=self.base_env)
        expect_eq(result.returncode, 0, "x xir exit")
        expect_eq(result.stderr, "", "x xir stderr")
        require(result.stdout.strip() != "", "x xir output empty")
        require("function main(" in result.stdout, "x xir missing function main")
        require(result.stdout.endswith("\n"), "x xir output should end with newline")

        help_res = self.x(["xir", "--help"], env=self.base_env)
        expect_eq(help_res.returncode, 0, "x xir --help exit")
        require("Usage:" in help_res.stdout, "x xir --help missing Usage")

        missing = tmp / "missing_xir.x"
        missing_res = self.x(["xir", str(missing)], env=self.base_env)
        expect_eq(missing_res.returncode, 2, "x xir missing file exit")
        expect_eq(missing_res.stdout, "", "x xir missing file stdout")
        require(missing_res.stderr.startswith("x: "),
                f"x xir missing stderr: {missing_res.stderr[:200]!r}")

        no_file = self.x(["xir"], env=self.base_env)
        expect_eq(no_file.returncode, 2, "x xir without file exit")
        require("x xir: missing input file" in no_file.stderr,
                f"stderr: {no_file.stderr[:200]!r}")

        bad_opt = self.x(["xir", "--bogus", str(HELLO)], env=self.base_env)
        expect_eq(bad_opt.returncode, 2, "x xir unknown option exit")
        require("x xir: unknown option `--bogus`" in bad_opt.stderr,
                f"stderr: {bad_opt.stderr[:200]!r}")

    # ---- run ---------------------------------------------------------------
    def check_run_hello(self, tmp: pathlib.Path) -> None:
        work = tmp / "run_hello"
        work.mkdir()
        result = self.x(["run", str(HELLO)], cwd=work, env=self.base_env, timeout=300)
        expect_eq(result.returncode, 0, f"x run hello exit: {result.stderr[:400]!r}")
        expect_eq(result.stdout, "hello, X!\n", "x run hello output")
        expect_eq(result.stderr, "", "x run hello stderr")

    def check_run_args(self, tmp: pathlib.Path) -> None:
        work = tmp / "run_args"
        work.mkdir()
        result = self.x(
            ["run", str(ARGS), "-O", "2", "-g", "--release", "--",
             "alpha", "beta gamma"],
            cwd=work,
            env=self.base_env,
            timeout=300,
        )
        expect_eq(result.returncode, 0, f"x run args exit: {result.stderr[:400]!r}")
        expect_eq(result.stdout, "alpha\nbeta gamma\n", "x run args output")
        expect_eq(result.stderr, "", "x run args stderr")

    def check_run_dash_args(self, tmp: pathlib.Path) -> None:
        work = tmp / "run_dash_args"
        work.mkdir()
        result = self.x(
            ["run", str(ARGS), "--", "-v", "--bogus"],
            cwd=work,
            env=self.base_env,
            timeout=300,
        )
        expect_eq(result.returncode, 0, f"x run dash args exit: {result.stderr[:400]!r}")
        expect_eq(result.stdout, "-v\n--bogus\n", "x run dash args output")

    def check_run_errors(self, tmp: pathlib.Path) -> None:
        bad_opt = self.x(["run", str(HELLO), "--bogus"], env=self.base_env)
        expect_eq(bad_opt.returncode, 2, "run unknown option exit")
        expect_eq(bad_opt.stdout, "", "run unknown option stdout")
        require("x run: unknown option `--bogus`" in bad_opt.stderr,
                f"stderr: {bad_opt.stderr[:200]!r}")

        bad_opt_level = self.x(
            ["run", str(HELLO), "--opt", "9"], env=self.base_env
        )
        expect_eq(bad_opt_level.returncode, 2, "run invalid -O exit")
        require("invalid optimization level `9`" in bad_opt_level.stderr,
                f"stderr: {bad_opt_level.stderr[:200]!r}")

        missing = tmp / "missing_run.x"
        missing_res = self.x(["run", str(missing)], env=self.base_env)
        expect_eq(missing_res.returncode, 2, "run missing file exit")
        expect_eq(missing_res.stdout, "", "run missing file stdout")
        require(missing_res.stderr.startswith("x: "),
                f"run missing stderr: {missing_res.stderr[:200]!r}")

        help_res = self.x(["run", "--help"], env=self.base_env)
        expect_eq(help_res.returncode, 0, "run --help exit")
        require("Usage:" in help_res.stdout, "run --help missing Usage")

    # ---- Wave 2: shared globals -------------------------------------------
    def check_new_globals(self) -> None:
        base_list = self.x(["list", "--json"], env=self.base_env)
        expect_eq(base_list.returncode, 0, "list json baseline exit")
        for args in (
            ["--color=never", "list", "--json"],
            ["list", "-q", "--verbose", "--color=always", "--json"],
            ["-v", "list", "--json"],
        ):
            result = self.x(args, env=self.base_env)
            expect_eq(result.returncode, 0, f"globals {args!r} exit")
            expect_eq(result.stdout, base_list.stdout, f"globals {args!r} output")

        vet_clean = self.x(
            ["vet", "--color=never", "-v", str(VET_CLEAN)], env=self.base_env
        )
        expect_eq(vet_clean.returncode, 0, "vet with globals exit")
        expect_eq(vet_clean.stdout, "", "vet with globals stdout")
        expect_eq(vet_clean.stderr, "", "vet with globals stderr")

        doc_plain = self.x(["doc", str(DOC_API)], env=self.base_env)
        doc_globals = self.x(
            ["doc", "--color=never", str(DOC_API), "-q"], env=self.base_env
        )
        expect_eq(doc_plain.returncode, 0, "doc plain exit")
        expect_eq(doc_globals.returncode, 0, "doc globals exit")
        expect_eq(doc_globals.stdout, doc_plain.stdout, "doc globals output")

    # ---- Wave 2: x test ----------------------------------------------------
    def check_test_pass_and_verbose(self) -> None:
        display = PASSING_TEST.as_posix()
        result = self.x(["test", str(PASSING_TEST)], env=self.base_env, timeout=300)
        expect_eq(result.returncode, 0, f"test pass exit: {result.stderr[:300]!r}")
        expect_eq(result.stderr, "", "test pass stderr")
        lines = result.stdout.splitlines()
        require(
            any(line.startswith("ok   ") and display in line for line in lines),
            f"test pass missing ok line: {result.stdout[:300]!r}",
        )
        expect_eq(lines[-1], "ok 1  failed 0", "test pass summary")

        verbose = self.x(
            ["test", str(PASSING_TEST), "-v", "-count", "2"],
            env=self.base_env,
            timeout=300,
        )
        expect_eq(verbose.returncode, 0,
                  f"test verbose exit: {verbose.stderr[:300]!r}")
        expect_eq(verbose.stderr, "", "test verbose stderr")
        require(f"compile {display}:" in verbose.stdout,
                f"verbose missing compile command: {verbose.stdout[:300]!r}")
        run_lines = [
            line for line in verbose.stdout.splitlines() if line.startswith("run ")
        ]
        expect_eq(len(run_lines), 2, "test -count 2 run line count")
        require(f"stdout {display}:" in verbose.stdout,
                "verbose missing stdout block")
        require("  pass" in verbose.stdout, "verbose missing program output")
        require("ok 1  failed 0" in verbose.stdout, "verbose missing summary")

    def check_test_out_comparison(self) -> None:
        good = self.x(["test", str(WITH_OUT_TEST)], env=self.base_env, timeout=300)
        expect_eq(good.returncode, 0, f"out pass exit: {good.stderr[:300]!r}")
        expect_eq(good.stderr, "", "out pass stderr")
        require("ok 1  failed 0" in good.stdout, "out pass missing summary")

        bad = self.x(["test", str(BAD_OUT_TEST)], env=self.base_env, timeout=300)
        expect_eq(bad.returncode, 1, "out mismatch exit")
        expect_eq(bad.stderr, "", "out mismatch stderr")
        require(bad.stdout.startswith("FAIL "), "out mismatch missing FAIL line")
        require("stdout mismatch" in bad.stdout, "out mismatch diagnostic missing")
        require("expected line" in bad.stdout and "actual line" in bad.stdout,
                "out mismatch should show expected/actual")
        require("ok 0  failed 1" in bad.stdout, "out mismatch summary")

    def check_test_failing_and_compile_error(self) -> None:
        failing = self.x(["test", str(FAILING_TEST)], env=self.base_env, timeout=300)
        expect_eq(failing.returncode, 1, "failing test exit")
        expect_eq(failing.stderr, "", "failing test stderr")
        require(failing.stdout.startswith("FAIL "), "failing test missing FAIL line")
        require("exit status 1" in failing.stdout, "failing test exit status missing")
        require("unhandled throw" in failing.stdout, "failing test stderr detail missing")
        require("ok 0  failed 1" in failing.stdout, "failing test summary")

        parse_bad = self.x(["test", str(BAD_PARSE)], env=self.base_env, timeout=60)
        expect_eq(parse_bad.returncode, 1, "test compile error exit")
        expect_eq(parse_bad.stderr, "", "test compile error stderr")
        require(parse_bad.stdout.startswith("FAIL "), "compile error missing FAIL")
        require("compile error" in parse_bad.stdout, "compile error label missing")
        require("expected keyword `then`" in parse_bad.stdout,
                "compile error message missing")
        require("ok 0  failed 1" in parse_bad.stdout, "compile error summary")

    def check_test_json(self) -> None:
        mixed = self.x(
            ["test", str(WITH_OUT_TEST), str(FAILING_TEST), "--json"],
            env=self.base_env,
            timeout=300,
        )
        expect_eq(mixed.returncode, 1, "test json mixed exit")
        expect_eq(mixed.stderr, "", "test json mixed stderr")
        parsed = json.loads(mixed.stdout)
        expect_eq(
            list(parsed.keys()),
            ["ok", "total", "passed", "failed", "tests"],
            "test json top-level keys",
        )
        expect_eq(
            (parsed["ok"], parsed["total"], parsed["passed"], parsed["failed"]),
            (False, 2, 1, 1),
            "test json summary values",
        )
        by_name = {entry["name"]: entry for entry in parsed["tests"]}
        expect_eq(sorted(by_name.keys()), ["failing_test", "with_out_test"],
                  "test json test names")
        for entry in parsed["tests"]:
            expect_eq(
                list(entry.keys()),
                ["name", "file", "passed", "exit_code", "duration_ms", "message"],
                "test json entry keys",
            )
            require(isinstance(entry["duration_ms"], int)
                    and entry["duration_ms"] >= 0,
                    f"test json duration_ms: {entry['duration_ms']!r}")
        passed = by_name["with_out_test"]
        expect_eq(passed["file"], WITH_OUT_TEST.as_posix(), "test json pass file")
        expect_eq(passed["passed"], True, "test json pass flag")
        expect_eq(passed["exit_code"], 0, "test json pass exit_code")
        expect_eq(passed["message"], "", "test json pass message")
        failed = by_name["failing_test"]
        expect_eq(failed["file"], FAILING_TEST.as_posix(), "test json fail file")
        expect_eq(failed["passed"], False, "test json fail flag")
        expect_eq(failed["exit_code"], 1, "test json fail exit_code")
        require("exit status 1" in failed["message"], "test json fail message")

        ok_json = self.x(
            ["test", str(TESTS_DIR), "-run", "passing", "--json"],
            env=self.base_env,
            timeout=300,
        )
        expect_eq(ok_json.returncode, 0, "test json filter exit")
        expect_eq(ok_json.stderr, "", "test json filter stderr")
        parsed_ok = json.loads(ok_json.stdout)
        expect_eq(
            (parsed_ok["ok"], parsed_ok["total"], parsed_ok["passed"],
             parsed_ok["failed"]),
            (True, 1, 1, 0),
            "test json filter counts",
        )
        expect_eq(len(parsed_ok["tests"]), 1, "test json filter test count")
        only = parsed_ok["tests"][0]
        expect_eq(only["name"], "passing_test", "test json filter name")
        expect_eq(
            only["file"],
            TESTS_DIR.as_posix().rstrip("/") + "/passing_test.x",
            "test json filter file",
        )
        expect_eq(only["passed"], True, "test json filter pass flag")

        alias = self.x(
            ["test", "--message-format=json", str(BAD_PARSE)],
            env=self.base_env,
            timeout=60,
        )
        expect_eq(alias.returncode, 1, "test message-format alias exit")
        expect_eq(alias.stderr, "", "test message-format alias stderr")
        parsed_alias = json.loads(alias.stdout)
        expect_eq(
            (parsed_alias["ok"], parsed_alias["total"], parsed_alias["failed"]),
            (False, 1, 1),
            "test message-format alias values",
        )
        require("compile error" in parsed_alias["tests"][0]["message"],
                "test message-format alias message")

    def check_test_discovery_and_list(self, tmp: pathlib.Path) -> None:
        base = TESTS_DIR.as_posix().rstrip("/")
        expected = sorted(
            [
                base + "/" + rel
                for rel in (
                    "bad_out_test.x",
                    "failing_test.x",
                    "modname_test.x",
                    "nested/sub_test.x",
                    "passing_test.x",
                    "timeout_test.x",
                    "with_out_test.x",
                )
            ]
        )
        listed = self.x(["test", str(TESTS_DIR), "-list"], env=self.base_env)
        expect_eq(listed.returncode, 0, "test -list exit")
        expect_eq(listed.stderr, "", "test -list stderr")
        expect_eq(listed.stdout.splitlines(), expected, "test -list output")

        by_module = self.x(
            ["test", str(TESTS_DIR), "-run", "special_module", "-list"],
            env=self.base_env,
        )
        expect_eq(by_module.returncode, 0, "test -run module -list exit")
        expect_eq(
            by_module.stdout.splitlines(),
            [MODNAME_TEST.as_posix()],
            "test -run module -list output",
        )
        by_k = self.x(
            ["test", str(TESTS_DIR), "-k", "sub", "-list"], env=self.base_env
        )
        expect_eq(by_k.returncode, 0, "test -k -list exit")
        expect_eq(
            by_k.stdout.splitlines(),
            [NESTED_TEST.as_posix()],
            "test -k -list output",
        )

        no_match = self.x(
            ["test", str(TESTS_DIR), "-run", "zzz"], env=self.base_env
        )
        expect_eq(no_match.returncode, 2, "test no match exit")
        expect_eq(no_match.stdout, "", "test no match stdout")
        require("no tests match pattern `zzz`" in no_match.stderr,
                f"test no match stderr: {no_match.stderr[:200]!r}")

        empty_dir = tmp / "empty_tests"
        empty_dir.mkdir()
        empty = self.x(["test", str(empty_dir)], env=self.base_env)
        expect_eq(empty.returncode, 2, "test empty dir exit")
        expect_eq(empty.stdout, "", "test empty dir stdout")
        require("no tests found" in empty.stderr,
                f"test empty dir stderr: {empty.stderr[:200]!r}")

        work = tmp / "discover"
        (work / "nested").mkdir(parents=True)
        (work / "nested" / "case_test.x").write_text(
            'function main() {\n    print("case")\n}\n',
            encoding="utf-8",
            newline="\n",
        )
        for skipped in ("_build", ".xcache", ".git"):
            (work / skipped).mkdir()
            (work / skipped / "ignored_test.x").write_text(
                "function main( {\n",
                encoding="utf-8",
                newline="\n",
            )
        (work / "notes.x").write_text("function helper() {}\n",
                                      encoding="utf-8", newline="\n")
        discovered = self.x(["test"], cwd=work, env=self.base_env, timeout=300)
        expect_eq(discovered.returncode, 0,
                  f"test discovery exit: {discovered.stderr[:300]!r}")
        expect_eq(discovered.stderr, "", "test discovery stderr")
        require("ok   nested/case_test.x" in discovered.stdout,
                f"test discovery output: {discovered.stdout[:300]!r}")
        require("ok 1  failed 0" in discovered.stdout, "test discovery summary")

    def check_test_timeout_and_errors(self, tmp: pathlib.Path) -> None:
        timed = self.x(
            ["test", str(TIMEOUT_TEST), "-timeout", "0.3"],
            env=self.base_env,
            timeout=120,
        )
        expect_eq(timed.returncode, 1, "test timeout exit")
        expect_eq(timed.stderr, "", "test timeout stderr")
        require(timed.stdout.startswith("FAIL "), "test timeout missing FAIL")
        require("timed out after 0.3s" in timed.stdout,
                f"test timeout message: {timed.stdout[:300]!r}")
        require("ok 0  failed 1" in timed.stdout, "test timeout summary")

        bad_cases = [
            (["test", "--bogus", str(PASSING_TEST)], "unknown option `--bogus`"),
            (["test", "-run"], "option `-run` requires a value"),
            (["test", "-timeout"], "option `-timeout` requires a value"),
            (["test", "-count"], "option `-count` requires a value"),
            (["test", "-timeout", "0", str(PASSING_TEST)], "invalid timeout `0`"),
            (["test", "-timeout", "nope", str(PASSING_TEST)], "invalid timeout `nope`"),
            (["test", "-count", "0", str(PASSING_TEST)], "invalid count `0`"),
            (["test", "--message-format=yaml", str(PASSING_TEST)],
             "unsupported message format"),
        ]
        for args, needle in bad_cases:
            bad = self.x(args, env=self.base_env)
            expect_eq(bad.returncode, 2, f"test invalid args {args!r} exit")
            expect_eq(bad.stdout, "", f"test invalid args {args!r} stdout")
            require(f"x test: " in bad.stderr and needle in bad.stderr,
                    f"test invalid args {args!r} stderr: {bad.stderr[:200]!r}")
            require("Usage:" in bad.stderr,
                    f"test invalid args {args!r} missing usage")

        missing = tmp / "missing_test.x"
        missing_res = self.x(["test", str(missing)], env=self.base_env)
        expect_eq(missing_res.returncode, 2, "test missing path exit")
        expect_eq(missing_res.stdout, "", "test missing path stdout")
        require("does not exist" in missing_res.stderr
                and str(missing) in missing_res.stderr,
                f"test missing path stderr: {missing_res.stderr[:200]!r}")

        plain = tmp / "notes.txt"
        plain.write_text("not x\n", encoding="utf-8", newline="\n")
        plain_res = self.x(["test", str(plain)], env=self.base_env)
        expect_eq(plain_res.returncode, 2, "test non-x path exit")
        require("not an X source file" in plain_res.stderr,
                f"test non-x path stderr: {plain_res.stderr[:200]!r}")

        help_res = self.x(["test", "--help"], env=self.base_env)
        expect_eq(help_res.returncode, 0, "test --help exit")
        require("Usage:" in help_res.stdout and "-timeout" in help_res.stdout,
                "test --help content")

    # ---- Wave 2: x list ----------------------------------------------------
    def check_list(self, tmp: pathlib.Path) -> None:
        stdlib_root = ROOT / "stdlib"
        expected_stdlib = sorted(
            p.relative_to(stdlib_root).with_suffix("").as_posix()
            for p in stdlib_root.rglob("*.x")
        )
        result = self.x(["list"], env=self.base_env)
        expect_eq(result.returncode, 0, "list default exit")
        expect_eq(result.stderr, "", "list default stderr")
        expect_eq(result.stdout.splitlines(), expected_stdlib, "list default output")
        require(not any(line.endswith(".x") for line in result.stdout.splitlines()),
                "list default should strip .x")

        as_json = self.x(["list", "--json"], env=self.base_env)
        expect_eq(as_json.returncode, 0, "list json exit")
        expect_eq(as_json.stderr, "", "list json stderr")
        expect_eq(json.loads(as_json.stdout), expected_stdlib, "list json payload")

        expected_dir = sorted(
            p.relative_to(TESTS_DIR).as_posix()
            for p in TESTS_DIR.rglob("*.x")
        )
        dir_res = self.x(["list", str(TESTS_DIR)], env=self.base_env)
        expect_eq(dir_res.returncode, 0, "list dir exit")
        expect_eq(dir_res.stdout.splitlines(), expected_dir, "list dir output")
        dir_json = self.x(["list", str(TESTS_DIR), "--json"], env=self.base_env)
        expect_eq(dir_json.returncode, 0, "list dir json exit")
        expect_eq(json.loads(dir_json.stdout), expected_dir, "list dir json payload")

        file_res = self.x(["list", str(PASSING_TEST)], env=self.base_env)
        expect_eq(file_res.returncode, 0, "list file exit")
        expect_eq(file_res.stdout, "passing_test\n", "list file output")
        file_json = self.x(
            ["list", str(PASSING_TEST), "--json"], env=self.base_env
        )
        expect_eq(file_json.returncode, 0, "list file json exit")
        expect_eq(json.loads(file_json.stdout), ["passing_test"],
                  "list file json payload")

        custom = tmp / "custom_stdlib"
        (custom / "core").mkdir(parents=True)
        (custom / "b.x").write_text("function b() {}\n", encoding="utf-8", newline="\n")
        (custom / "core" / "a.x").write_text("function a() {}\n",
                                             encoding="utf-8", newline="\n")
        (custom / "core" / "skip.txt").write_text("x\n",
                                                   encoding="utf-8", newline="\n")
        over = dict(self.base_env)
        over["X_STDLIB"] = str(custom)
        custom_res = self.x(["list"], env=over)
        expect_eq(custom_res.returncode, 0, "list X_STDLIB exit")
        expect_eq(custom_res.stdout.splitlines(), ["b", "core/a"],
                  "list X_STDLIB output")
        custom_json = self.x(["list", "--json"], env=over)
        expect_eq(json.loads(custom_json.stdout), ["b", "core/a"],
                  "list X_STDLIB json")

        missing = self.x(["list", str(tmp / "missing_list")], env=self.base_env)
        expect_eq(missing.returncode, 2, "list missing exit")
        expect_eq(missing.stdout, "", "list missing stdout")
        require("does not exist" in missing.stderr,
                f"list missing stderr: {missing.stderr[:200]!r}")

        missing_stdlib = dict(self.base_env)
        missing_stdlib["X_STDLIB"] = str(tmp / "missing_stdlib")
        bad_stdlib = self.x(["list"], env=missing_stdlib)
        expect_eq(bad_stdlib.returncode, 2, "list missing stdlib exit")
        require("standard library directory" in bad_stdlib.stderr,
                f"list missing stdlib stderr: {bad_stdlib.stderr[:200]!r}")

        bad_opt = self.x(["list", "--bogus"], env=self.base_env)
        expect_eq(bad_opt.returncode, 2, "list unknown option exit")
        require("x list: unknown option `--bogus`" in bad_opt.stderr,
                f"list unknown option stderr: {bad_opt.stderr[:200]!r}")
        extra = self.x(["list", "a", "b"], env=self.base_env)
        expect_eq(extra.returncode, 2, "list extra arg exit")
        require("unexpected argument `b`" in extra.stderr,
                f"list extra arg stderr: {extra.stderr[:200]!r}")
        help_res = self.x(["list", "--help"], env=self.base_env)
        expect_eq(help_res.returncode, 0, "list --help exit")
        require("Usage:" in help_res.stdout, "list --help missing Usage")

    # ---- Wave 2: x clean ---------------------------------------------------
    def check_clean(self, tmp: pathlib.Path) -> None:
        work = tmp / "clean_cases"
        work.mkdir()
        cache = work / "cache"
        (cache / "nested").mkdir(parents=True)
        marker = cache / "nested" / "file.txt"
        marker.write_text("cached\n", encoding="utf-8", newline="\n")
        env = dict(self.base_env)
        env["X_CACHE"] = str(cache)

        dry = self.x(["clean", "--dry-run"], env=env)
        expect_eq(dry.returncode, 0, "clean dry-run exit")
        expect_eq(dry.stderr, "", "clean dry-run stderr")
        require("would remove" in dry.stdout and str(cache) in dry.stdout,
                f"clean dry-run output: {dry.stdout!r}")
        require(marker.is_file(), "clean dry-run must not delete files")

        removed = self.x(["clean"], env=env)
        expect_eq(removed.returncode, 0, "clean exit")
        expect_eq(removed.stderr, "", "clean stderr")
        expect_eq(removed.stdout, f"removed {cache}\n", "clean output")
        require(not cache.exists(), "clean did not remove cache directory")

        again = self.x(["clean"], env=env)
        expect_eq(again.returncode, 0, "clean nothing exit")
        expect_eq(again.stdout, "nothing to clean\n", "clean nothing output")

        refuse = work / "refuse"
        refuse.mkdir()
        keep = refuse / "keep.txt"
        keep.write_text("keep\n", encoding="utf-8", newline="\n")
        unsafe_cases = [
            (str(refuse), refuse, dict(self.base_env, X_CACHE=str(refuse))),
            (".", refuse, dict(self.base_env, X_CACHE=".")),
            (str(ROOT), work, dict(self.base_env, X_CACHE=str(ROOT))),
            (str(ROOT / "stdlib"), work,
             dict(self.base_env, X_CACHE=str(ROOT / "stdlib"))),
            (str(work.anchor), work,
             dict(self.base_env, X_CACHE=str(work.anchor))),
        ]
        ancestor = work / "a" / "b"
        ancestor.mkdir(parents=True)
        unsafe_cases.append(
            (str(work / "a"), ancestor,
             dict(self.base_env, X_CACHE=str(work / "a")))
        )
        for label, cwd, unsafe_env in unsafe_cases:
            res = self.x(["clean"], cwd=cwd, env=unsafe_env)
            expect_eq(res.returncode, 2, f"clean unsafe {label} exit")
            expect_eq(res.stdout, "", f"clean unsafe {label} stdout")
            require("refusing to remove unsafe cache path" in res.stderr
                    and "x clean:" in res.stderr,
                    f"clean unsafe {label} stderr: {res.stderr[:200]!r}")
        require(keep.is_file() and refuse.is_dir(), "clean unsafe deleted data")
        require((work / "a").is_dir(), "clean ancestor deleted directory")

        cachefile = work / "cachefile"
        cachefile.write_text("file\n", encoding="utf-8", newline="\n")
        file_env = dict(self.base_env)
        file_env["X_CACHE"] = str(cachefile)
        not_dir = self.x(["clean"], env=file_env)
        expect_eq(not_dir.returncode, 2, "clean not-dir exit")
        expect_eq(not_dir.stdout, "", "clean not-dir stdout")
        require("is not a directory" in not_dir.stderr,
                f"clean not-dir stderr: {not_dir.stderr[:200]!r}")
        require(cachefile.is_file(), "clean not-dir removed file")

        bad_opt = self.x(["clean", "--bogus"], env=self.base_env)
        expect_eq(bad_opt.returncode, 2, "clean unknown option exit")
        require("x clean: unknown option `--bogus`" in bad_opt.stderr,
                f"clean unknown option stderr: {bad_opt.stderr[:200]!r}")
        extra = self.x(["clean", "extra"], env=self.base_env)
        expect_eq(extra.returncode, 2, "clean extra arg exit")
        require("unexpected argument `extra`" in extra.stderr,
                f"clean extra arg stderr: {extra.stderr[:200]!r}")
        help_res = self.x(["clean", "--help"], env=self.base_env)
        expect_eq(help_res.returncode, 0, "clean --help exit")
        require("Usage:" in help_res.stdout and "--dry-run" in help_res.stdout,
                "clean --help content")

    # ---- Wave 2: x init / x new --------------------------------------------
    def check_init_new(self, tmp: pathlib.Path) -> None:
        cwd_init = tmp / "init_cwd"
        cwd_init.mkdir()
        res = self.x(["init"], cwd=cwd_init, env=self.base_env)
        expect_eq(res.returncode, 0, f"init default exit: {res.stderr[:200]!r}")
        expect_eq(res.stderr, "", "init default stderr")
        expect_eq(res.stdout, "created main.x\ncreated x.mod\n",
                  "init default output")
        main_file = cwd_init / "main.x"
        expect_eq(main_file.read_text(encoding="utf-8"), INIT_SOURCE,
                  "init main.x content")
        xmod_file = cwd_init / "x.mod"
        expect_eq(xmod_file.read_text(encoding="utf-8"),
                  "module init_cwd\n\nx 0.1.0\n", "init x.mod content")
        raw_xmod = xmod_file.read_bytes()
        require(not raw_xmod.startswith(b"\xef\xbb\xbf") and b"\r" not in raw_xmod
                and raw_xmod.endswith(b"\n"), "init x.mod encoding")
        ran = self.x(["run", str(main_file)], cwd=tmp, env=self.base_env, timeout=300)
        expect_eq(ran.returncode, 0, f"run generated main exit: {ran.stderr[:300]!r}")
        expect_eq(ran.stdout, "hello, X\n", "run generated main output")

        nested = tmp / "init_nested" / "proj"
        nested_res = self.x(
            ["init", str(nested), "--color=never"], cwd=tmp, env=self.base_env
        )
        expect_eq(nested_res.returncode, 0, "init nested exit")
        expect_eq(nested_res.stderr, "", "init nested stderr")
        expect_eq(nested_res.stdout,
                  f"created {nested / 'main.x'}\ncreated {nested / 'x.mod'}\n",
                  "init nested output")
        expect_eq((nested / "main.x").read_text(encoding="utf-8"), INIT_SOURCE,
                  "init nested content")
        expect_eq((nested / "x.mod").read_text(encoding="utf-8"),
                  "module proj\n\nx 0.1.0\n", "init nested x.mod content")

        empty = tmp / "init_empty"
        empty.mkdir()
        empty_res = self.x(["init", str(empty)], env=self.base_env)
        expect_eq(empty_res.returncode, 0, "init empty dir exit")
        require((empty / "main.x").is_file(), "init empty dir missing main.x")
        require((empty / "x.mod").is_file(), "init empty dir missing x.mod")

        nonempty = tmp / "init_nonempty"
        nonempty.mkdir()
        keep = nonempty / "keep.txt"
        keep.write_text("keep\n", encoding="utf-8", newline="\n")
        refused = self.x(["init", str(nonempty)], env=self.base_env)
        expect_eq(refused.returncode, 2, "init nonempty exit")
        expect_eq(refused.stdout, "", "init nonempty stdout")
        require("not empty" in refused.stderr and "--force" in refused.stderr,
                f"init nonempty stderr: {refused.stderr[:200]!r}")
        require(not (nonempty / "main.x").exists(), "init nonempty wrote main.x")
        require(not (nonempty / "x.mod").exists(), "init nonempty wrote x.mod")
        forced = self.x(["init", str(nonempty), "--force"], env=self.base_env)
        expect_eq(forced.returncode, 0, "init --force exit")
        require((nonempty / "main.x").is_file(), "init --force missing main.x")
        require((nonempty / "x.mod").is_file(), "init --force missing x.mod")
        require(keep.is_file(), "init --force removed existing file")

        notdir = tmp / "not_a_dir"
        notdir.write_text("x\n", encoding="utf-8", newline="\n")
        bad_target = self.x(["init", str(notdir)], env=self.base_env)
        expect_eq(bad_target.returncode, 2, "init file target exit")
        require("not a directory" in bad_target.stderr,
                f"init file target stderr: {bad_target.stderr[:200]!r}")

        extra = self.x(["init", str(tmp / "a"), str(tmp / "b")],
                       env=self.base_env)
        expect_eq(extra.returncode, 2, "init extra arg exit")
        require("unexpected argument" in extra.stderr,
                f"init extra arg stderr: {extra.stderr[:200]!r}")

        missing = self.x(["new"], env=self.base_env)
        expect_eq(missing.returncode, 2, "new missing dir exit")
        require("missing directory" in missing.stderr and "Usage:" in missing.stderr,
                f"new missing dir stderr: {missing.stderr[:200]!r}")

        new_dir = tmp / "new_proj"
        new_res = self.x(["new", str(new_dir)], env=self.base_env)
        expect_eq(new_res.returncode, 0, "new exit")
        expect_eq(new_res.stderr, "", "new stderr")
        expect_eq(new_res.stdout,
                  f"created {new_dir / 'main.x'}\ncreated {new_dir / 'x.mod'}\n",
                  "new output")
        expect_eq((new_dir / "main.x").read_text(encoding="utf-8"), INIT_SOURCE,
                  "new main.x content")
        expect_eq((new_dir / "x.mod").read_text(encoding="utf-8"),
                  "module new_proj\n\nx 0.1.0\n", "new x.mod content")

        new_empty = tmp / "new_empty"
        new_empty.mkdir()
        new_empty_res = self.x(["new", str(new_empty)], env=self.base_env)
        expect_eq(new_empty_res.returncode, 0, "new empty dir exit")
        require((new_empty / "main.x").is_file(), "new empty dir missing main.x")
        require((new_empty / "x.mod").is_file(), "new empty dir missing x.mod")

        new_refused = self.x(["new", str(nonempty)], env=self.base_env)
        expect_eq(new_refused.returncode, 2, "new nonempty exit")
        require("not empty" in new_refused.stderr,
                f"new nonempty stderr: {new_refused.stderr[:200]!r}")
        new_forced = self.x(["new", str(nonempty), "--force"], env=self.base_env)
        expect_eq(new_forced.returncode, 0, "new --force exit")
        require(keep.is_file(), "new --force removed existing file")
        require((nonempty / "x.mod").is_file(), "new --force missing x.mod")

        new_bad_file = self.x(["new", str(notdir)], env=self.base_env)
        expect_eq(new_bad_file.returncode, 2, "new file target exit")
        require("not a directory" in new_bad_file.stderr,
                f"new file target stderr: {new_bad_file.stderr[:200]!r}")

        bad_opt = self.x(["new", "--bogus", str(tmp / "x")], env=self.base_env)
        expect_eq(bad_opt.returncode, 2, "new unknown option exit")
        require("x new: unknown option `--bogus`" in bad_opt.stderr,
                f"new unknown option stderr: {bad_opt.stderr[:200]!r}")
        for cmd in ("init", "new"):
            help_res = self.x([cmd, "--help"], env=self.base_env)
            expect_eq(help_res.returncode, 0, f"{cmd} --help exit")
            require("Usage:" in help_res.stdout, f"{cmd} --help missing Usage")

    # ---- Wave 2: x vet -----------------------------------------------------
    def check_vet(self, tmp: pathlib.Path) -> None:
        clean = self.x(["vet", str(VET_CLEAN)], env=self.base_env)
        expect_eq(clean.returncode, 0, f"vet clean exit: {clean.stderr[:200]!r}")
        expect_eq(clean.stdout, "", "vet clean stdout")
        expect_eq(clean.stderr, "", "vet clean stderr")

        warn = self.x(["vet", str(VET_WARN)], env=self.base_env)
        expect_eq(warn.returncode, 1, "vet warn exit")
        expect_eq(warn.stdout, "", "vet warn stdout")
        warn_lines = warn.stderr.splitlines()
        expect_eq(len(warn_lines), 6, "vet warn diagnostic count")
        matches = [WARNING_RE.match(line) for line in warn_lines]
        require(all(m is not None for m in matches),
                f"vet warn line format: {warn.stderr[:300]!r}")
        parsed = [m.groups() for m in matches if m is not None]
        expect_eq([(int(m[1]), int(m[2])) for m in parsed],
                  [(2, 13), (3, 13), (4, 13), (5, 13), (6, 13), (8, 5)],
                  "vet warn positions")
        require(all(m[0] == str(VET_WARN) for m in parsed),
                "vet warn file field")
        messages = [m[3] for m in parsed]
        require("`<<`" in messages[0] and "`+`" in messages[0],
                f"vet warn shift/add message: {messages[0]!r}")
        require("comparison" in messages[1] and "bitwise" in messages[1],
                f"vet warn bitwise/cmp message: {messages[1]!r}")
        require("`and`" in messages[2] and "`or`" in messages[2],
                f"vet warn and/or message: {messages[2]!r}")
        require("chained" in messages[3], f"vet warn chain message: {messages[3]!r}")
        require("shift" in messages[4] and "bitwise" in messages[4],
                f"vet warn bitwise/shift message: {messages[4]!r}")
        require("unreachable statement after `return`" in messages[5],
                f"vet warn unreachable message: {messages[5]!r}")

        unreachable = self.x(["vet", str(VET_UNREACHABLE)], env=self.base_env)
        expect_eq(unreachable.returncode, 1, "vet unreachable exit")
        unreach_lines = unreachable.stderr.splitlines()
        expect_eq(len(unreach_lines), 3, "vet unreachable count")
        for kind, line_no, text in zip(
            ("break", "throw", "continue"), (4, 8, 14), unreach_lines
        ):
            require(f":{line_no}:9: warning: unreachable statement after `{kind}`"
                    in text, f"vet unreachable line: {text!r}")

        warn_json = self.x(["vet", "--json", str(VET_WARN)], env=self.base_env)
        expect_eq(warn_json.returncode, 1, "vet json warn exit")
        expect_eq(warn_json.stderr, "", "vet json warn stderr")
        payload = json.loads(warn_json.stdout)
        expect_eq(list(payload.keys()), ["ok", "diagnostics"],
                  "vet json top-level keys")
        expect_eq(payload["ok"], False, "vet json warn ok")
        expect_eq(len(payload["diagnostics"]), 6, "vet json warn count")
        vet_codes = ["XVET001", "XVET003", "XVET004", "XVET005", "XVET002", "XVET006"]
        for index, diag in enumerate(payload["diagnostics"]):
            expect_eq(
                list(diag.keys()),
                ["file", "line", "column", "severity", "message",
                 "code", "category", "help"],
                "vet json diag keys",
            )
            expect_eq(diag["file"], str(VET_WARN), "vet json diag file")
            expect_eq(diag["severity"], "warning", "vet json diag severity")
            expect_eq((diag["line"], diag["column"]),
                      [(2, 13), (3, 13), (4, 13), (5, 13), (6, 13), (8, 5)][index],
                      "vet json diag position")
            expect_eq(diag["code"], vet_codes[index], "vet json diag code")
            expect_eq(diag["category"], "vet", "vet json diag category")
            require(isinstance(diag["help"], str) and diag["help"] != "",
                    f"vet json diag help: {diag['help']!r}")

        alias = self.x(
            ["vet", str(VET_WARN), "--message-format=json"], env=self.base_env
        )
        expect_eq(alias.returncode, 1, "vet message-format alias exit")
        expect_eq(alias.stdout, warn_json.stdout, "vet message-format alias output")

        clean_json = self.x(["vet", "--json", str(VET_CLEAN)], env=self.base_env)
        expect_eq(clean_json.returncode, 0, "vet json clean exit")
        expect_eq(clean_json.stderr, "", "vet json clean stderr")
        expect_eq(clean_json.stdout, '{"ok":true,"diagnostics":[]}\n',
                  "vet json clean output")

        parse_err = self.x(["vet", str(BAD_PARSE)], env=self.base_env)
        expect_eq(parse_err.returncode, 1, "vet parse error exit")
        expect_eq(parse_err.stdout, "", "vet parse error stdout")
        first = parse_err.stderr.splitlines()[0]
        match = ERROR_RE.match(first)
        require(match is not None, f"vet parse error format: {first!r}")
        file_text, line_text, col_text, message = match.groups()
        expect_eq((file_text, int(line_text), int(col_text)),
                  (str(BAD_PARSE), 2, 13), "vet parse error position")
        require("expected keyword `then`" in message,
                f"vet parse error message: {message!r}")

        parse_json = self.x(["vet", "--json", str(BAD_PARSE)], env=self.base_env)
        expect_eq(parse_json.returncode, 1, "vet json parse error exit")
        expect_eq(parse_json.stderr, "", "vet json parse error stderr")
        parsed_err = json.loads(parse_json.stdout)
        expect_eq(parsed_err["ok"], False, "vet json parse ok")
        expect_eq(len(parsed_err["diagnostics"]), 1, "vet json parse count")
        diag = parsed_err["diagnostics"][0]
        expect_eq(diag["file"], str(BAD_PARSE), "vet json parse file")
        expect_eq((diag["line"], diag["column"]), (2, 13), "vet json parse pos")
        expect_eq(diag["severity"], "error", "vet json parse severity")
        require("expected keyword `then`" in diag["message"],
                f"vet json parse message: {diag['message']!r}")

        missing = tmp / "missing_vet.x"
        missing_human = self.x(["vet", str(missing)], env=self.base_env)
        expect_eq(missing_human.returncode, 2, "vet missing exit")
        expect_eq(missing_human.stdout, "", "vet missing stdout")
        require(missing_human.stderr.startswith("x: "),
                f"vet missing stderr: {missing_human.stderr[:200]!r}")
        require(str(missing) in missing_human.stderr,
                "vet missing stderr should name path")
        missing_json = self.x(["vet", "--json", str(missing)], env=self.base_env)
        expect_eq(missing_json.returncode, 2, "vet json missing exit")
        expect_eq(missing_json.stderr, "", "vet json missing stderr")
        parsed_missing = json.loads(missing_json.stdout)
        expect_eq(parsed_missing["ok"], False, "vet json missing ok")
        diag_missing = parsed_missing["diagnostics"][0]
        expect_eq((diag_missing["file"], diag_missing["line"],
                   diag_missing["column"], diag_missing["severity"]),
                  (str(missing), 0, 0, "error"), "vet json missing diag")
        require("No such file" in diag_missing["message"],
                f"vet json missing message: {diag_missing['message']!r}")

        multi = self.x(
            ["vet", str(VET_CLEAN), str(VET_WARN), str(BAD_PARSE), "--json"],
            env=self.base_env,
        )
        expect_eq(multi.returncode, 1, "vet multi exit")
        expect_eq(multi.stderr, "", "vet multi stderr")
        multi_payload = json.loads(multi.stdout)
        expect_eq(multi_payload["ok"], False, "vet multi ok")
        expect_eq(len(multi_payload["diagnostics"]), 7, "vet multi count")
        expect_eq(
            [d["severity"] for d in multi_payload["diagnostics"]],
            ["warning"] * 6 + ["error"],
            "vet multi severities",
        )

        no_files = self.x(["vet"], env=self.base_env)
        expect_eq(no_files.returncode, 2, "vet no files exit")
        require("x vet: missing input file" in no_files.stderr,
                f"vet no files stderr: {no_files.stderr[:200]!r}")
        bad_opt = self.x(["vet", "--bogus", str(VET_CLEAN)], env=self.base_env)
        expect_eq(bad_opt.returncode, 2, "vet unknown option exit")
        require("x vet: unknown option `--bogus`" in bad_opt.stderr,
                f"vet unknown option stderr: {bad_opt.stderr[:200]!r}")
        bad_fmt = self.x(["vet", "--message-format=yaml", str(VET_CLEAN)],
                         env=self.base_env)
        expect_eq(bad_fmt.returncode, 2, "vet bad message format exit")
        require("unsupported message format" in bad_fmt.stderr,
                f"vet bad message format stderr: {bad_fmt.stderr[:200]!r}")
        help_res = self.x(["vet", "--help"], env=self.base_env)
        expect_eq(help_res.returncode, 0, "vet --help exit")
        require("Usage:" in help_res.stdout and "Rules:" in help_res.stdout,
                "vet --help content")

    # ---- Wave 2: x doc -----------------------------------------------------
    def check_doc(self, tmp: pathlib.Path) -> None:
        doc = self.x(["doc", str(DOC_API)], env=self.base_env)
        expect_eq(doc.returncode, 0, f"doc exit: {doc.stderr[:200]!r}")
        expect_eq(doc.stderr, "", "doc stderr")
        header = (
            "# module demo\n\n"
            "Summary: 7 declarations (functions: 1, records: 1, choices: 1, "
            "interfaces: 1, newtypes: 1, aliases: 1, constants: 1)\n"
        )
        require(doc.stdout.startswith(header),
                f"doc header mismatch: {doc.stdout[:300]!r}")
        needles = [
            "## function add",
            "function add(a: integer, b: integer) -> integer",
            "Adds two integers.\n\nReturns the sum.",
            "## record Point",
            "record Point {\n    x: float\n    y: float\n}",
            "A point in the plane.",
            "## choice Shape",
            "choice Shape {\n    Circle(radius: float)\n    Empty\n}",
            "Shape variants.",
            "## interface Greeter",
            "interface Greeter {\n    function greet(name: string) -> string\n}",
            "## newtype UserId",
            "newtype UserId = integer",
            "A user identifier.",
            "## alias Names",
            "alias Names = [string]",
            "Alias for a list of names.",
            "## constant VERSION",
            'constant VERSION: string = "0.1"',
            "Version string.",
        ]
        for needle in needles:
            require(needle in doc.stdout, f"doc missing {needle!r}")
        require("## function hidden" not in doc.stdout,
                "doc without --all should omit private function")
        require("Private helper." not in doc.stdout,
                "doc without --all should omit private doc text")
        require("Module-level constants" not in doc.stdout,
                "doc should stop at blank line above declaration")
        order = [doc.stdout.index(tag) for tag in (
            "## function add", "## record Point", "## choice Shape",
            "## interface Greeter", "## newtype UserId", "## alias Names",
            "## constant VERSION",
        )]
        expect_eq(order, sorted(order), "doc declaration order")

        all_doc = self.x(["doc", str(DOC_API), "--all"], env=self.base_env)
        expect_eq(all_doc.returncode, 0, "doc --all exit")
        expect_eq(all_doc.stderr, "", "doc --all stderr")
        require(
            "Summary: 8 declarations (functions: 2, records: 1, choices: 1, "
            "interfaces: 1, newtypes: 1, aliases: 1, constants: 1)"
            in all_doc.stdout,
            f"doc --all summary: {all_doc.stdout[:300]!r}",
        )
        require("## function hidden" in all_doc.stdout, "doc --all missing hidden")
        require("function hidden(x: integer) -> integer" in all_doc.stdout,
                "doc --all hidden signature")
        require("Private helper." in all_doc.stdout, "doc --all hidden doc text")

        out_file = tmp / "api.md"
        out_res = self.x(
            ["doc", str(DOC_API), "-o", str(out_file)], env=self.base_env
        )
        expect_eq(out_res.returncode, 0, "doc -o exit")
        expect_eq(out_res.stdout, "", "doc -o stdout")
        expect_eq(out_res.stderr, "", "doc -o stderr")
        require(out_file.is_file(), "doc -o output file missing")
        file_text = norm(out_file.read_text(encoding="utf-8"))
        expect_eq(file_text, doc.stdout, "doc -o file content")

        legacy = self.x(["doc", str(HELLO)], env=self.base_env)
        expect_eq(legacy.returncode, 0, "doc legacy exit")
        require(legacy.stdout.startswith(
            "# module hello\n\n"
            "Summary: 1 declarations (functions: 1, records: 0, choices: 0, "
            "interfaces: 0, newtypes: 0, aliases: 0, constants: 0)\n"
        ), f"doc legacy header: {legacy.stdout[:200]!r}")
        require("## function main" in legacy.stdout
                and "function main()" in legacy.stdout,
                "doc legacy signature missing")

        missing = tmp / "missing_doc.x"
        missing_res = self.x(["doc", str(missing)], env=self.base_env)
        expect_eq(missing_res.returncode, 2, "doc missing exit")
        expect_eq(missing_res.stdout, "", "doc missing stdout")
        require(missing_res.stderr.startswith("x: ")
                and str(missing) in missing_res.stderr,
                f"doc missing stderr: {missing_res.stderr[:200]!r}")

        parse_err = self.x(["doc", str(BAD_PARSE)], env=self.base_env)
        expect_eq(parse_err.returncode, 1, "doc parse error exit")
        expect_eq(parse_err.stdout, "", "doc parse error stdout")
        first = parse_err.stderr.splitlines()[0]
        match = ERROR_RE.match(first)
        require(match is not None, f"doc parse error format: {first!r}")
        file_text, line_text, col_text, message = match.groups()
        expect_eq((file_text, int(line_text), int(col_text)),
                  (str(BAD_PARSE), 2, 13), "doc parse error position")
        require("expected keyword `then`" in message,
                f"doc parse error message: {message!r}")

        no_file = self.x(["doc"], env=self.base_env)
        expect_eq(no_file.returncode, 2, "doc no file exit")
        require("x doc: missing input file" in no_file.stderr,
                f"doc no file stderr: {no_file.stderr[:200]!r}")
        bad_opt = self.x(["doc", "--bogus", str(DOC_API)], env=self.base_env)
        expect_eq(bad_opt.returncode, 2, "doc unknown option exit")
        require("x doc: unknown option `--bogus`" in bad_opt.stderr,
                f"doc unknown option stderr: {bad_opt.stderr[:200]!r}")
        missing_o = self.x(["doc", str(DOC_API), "-o"], env=self.base_env)
        expect_eq(missing_o.returncode, 2, "doc missing -o value exit")
        require("option `-o` requires a value" in missing_o.stderr,
                f"doc missing -o stderr: {missing_o.stderr[:200]!r}")
        extra = self.x(["doc", str(DOC_API), "extra"], env=self.base_env)
        expect_eq(extra.returncode, 2, "doc extra arg exit")
        require("unexpected argument `extra`" in extra.stderr,
                f"doc extra arg stderr: {extra.stderr[:200]!r}")
        help_res = self.x(["doc", "--help"], env=self.base_env)
        expect_eq(help_res.returncode, 0, "doc --help exit")
        require("Usage:" in help_res.stdout and "--all" in help_res.stdout,
                "doc --help content")

    # ---- Wave 2: x fmt -----------------------------------------------------
    def fmt_stdin(self, data: bytes):
        return subprocess.run(
            [str(self.compiler), "fmt"],
            cwd=str(ROOT),
            env=self.base_env,
            input=data,
            stdout=subprocess.PIPE,
            stderr=subprocess.PIPE,
            timeout=60,
        )

    def check_fmt(self, tmp: pathlib.Path) -> None:
        messy_src = "function  main( ) {\n  let x=1\n}\n"
        want = b"function main() {\n    let x = 1\n}\n"
        stdin_res = self.fmt_stdin(messy_src.encode("utf-8"))
        expect_eq(stdin_res.returncode, 0, "fmt stdin exit")
        expect_eq(stdin_res.stderr, b"", "fmt stdin stderr")
        expect_eq(stdin_res.stdout, want, "fmt stdin output")
        again = self.fmt_stdin(stdin_res.stdout)
        expect_eq(again.returncode, 0, "fmt stdin idempotent exit")
        expect_eq(again.stdout, want, "fmt stdin idempotent output")
        crlf_bom = b"\xef\xbb\xbf" + messy_src.replace("\n", "\r\n").encode("utf-8")
        bom_res = self.fmt_stdin(crlf_bom)
        expect_eq(bom_res.returncode, 0, "fmt BOM/CRLF exit")
        expect_eq(bom_res.stdout, want, "fmt BOM/CRLF output")

        d = tmp / "fmt"
        d.mkdir(parents=True, exist_ok=True)
        messy = d / "messy.x"
        clean = d / "clean.x"
        messy.write_bytes(messy_src.encode("utf-8"))
        clean.write_bytes(want)

        to_stdout = self.x(["fmt", str(messy)], env=self.base_env)
        expect_eq(to_stdout.returncode, 0, "fmt file exit")
        expect_eq(to_stdout.stderr, "", "fmt file stderr")
        expect_eq(to_stdout.stdout, want.decode("utf-8"), "fmt file stdout")

        globals_res = self.x(
            ["fmt", "--color=never", "-q", str(messy)], env=self.base_env
        )
        expect_eq(globals_res.returncode, 0, "fmt globals exit")
        expect_eq(globals_res.stdout, to_stdout.stdout, "fmt globals stdout")

        listed = self.x(["fmt", "-l", str(messy), str(clean)], env=self.base_env)
        expect_eq(listed.returncode, 1, "fmt -l exit")
        expect_eq(listed.stdout.splitlines(), [str(messy)], "fmt -l output")
        checked = self.x(["fmt", "--check", str(clean)], env=self.base_env)
        expect_eq(checked.returncode, 0, "fmt --check clean exit")
        expect_eq(checked.stdout, "", "fmt --check clean stdout")
        checked_bad = self.x(["fmt", "--check", str(messy)], env=self.base_env)
        expect_eq(checked_bad.returncode, 1, "fmt --check changed exit")
        expect_eq(checked_bad.stdout.splitlines(), [str(messy)],
                  "fmt --check changed output")

        diffed = self.x(["fmt", "-d", str(messy)], env=self.base_env)
        expect_eq(diffed.returncode, 0, "fmt -d exit")
        require(diffed.stdout.startswith(f"--- {messy}\n+++ {messy}\n"),
                f"fmt -d headers: {diffed.stdout[:120]!r}")
        require("-function  main( ) {" in diffed.stdout
                and "+function main() {" in diffed.stdout,
                f"fmt -d body: {diffed.stdout[:200]!r}")

        written = self.x(["fmt", "-w", str(messy)], env=self.base_env)
        expect_eq(written.returncode, 0, "fmt -w exit")
        expect_eq(written.stdout, "", "fmt -w stdout")
        expect_eq(written.stderr, "", "fmt -w stderr")
        expect_eq(messy.read_bytes(), want, "fmt -w rewritten file")
        clean_list = self.x(["fmt", "-l", str(messy)], env=self.base_env)
        expect_eq(clean_list.returncode, 0, "fmt -l after -w exit")
        expect_eq(clean_list.stdout, "", "fmt -l after -w stdout")

        ast_ok = self.x(["fmt", "--ast-check", str(clean)], env=self.base_env)
        expect_eq(ast_ok.returncode, 0, "fmt --ast-check ok exit")
        expect_eq(ast_ok.stdout, "", "fmt --ast-check ok stdout")
        ast_bad = self.x(["fmt", "--ast-check", str(BAD_PARSE)], env=self.base_env)
        expect_eq(ast_bad.returncode, 1, "fmt --ast-check bad exit")
        expect_eq(ast_bad.stdout, "", "fmt --ast-check bad stdout")

        parse_err = self.x(["fmt", str(BAD_PARSE)], env=self.base_env)
        expect_eq(parse_err.returncode, 1, "fmt syntax error exit")
        expect_eq(parse_err.stdout, "", "fmt syntax error stdout")
        first = parse_err.stderr.splitlines()[0]
        match = ERROR_RE.match(first)
        require(match is not None, f"fmt syntax error format: {first!r}")
        file_text, line_text, _col, _message = match.groups()
        expect_eq((file_text, int(line_text)), (str(BAD_PARSE), 2),
                  "fmt syntax error position")

        missing = self.x(["fmt", str(d / "missing.x")], env=self.base_env)
        expect_eq(missing.returncode, 2, "fmt missing exit")
        require(missing.stderr.startswith("x fmt: "),
                f"fmt missing stderr: {missing.stderr[:120]!r}")
        bad_opt = self.x(["fmt", "--bogus", str(clean)], env=self.base_env)
        expect_eq(bad_opt.returncode, 2, "fmt unknown option exit")
        require("x fmt: unknown option `--bogus`" in bad_opt.stderr,
                f"fmt unknown option stderr: {bad_opt.stderr[:120]!r}")
        write_empty = self.fmt_stdin(b"function main() {\n    let x = 1\n}\n")
        expect_eq(write_empty.returncode, 0, "fmt stdin default exit")
        no_file_write = self.x(["fmt", "-w"], env=self.base_env)
        expect_eq(no_file_write.returncode, 2, "fmt -w no file exit")
        require("requires at least one file" in no_file_write.stderr,
                f"fmt -w no file stderr: {no_file_write.stderr[:120]!r}")
        help_res = self.x(["fmt", "--help"], env=self.base_env)
        expect_eq(help_res.returncode, 0, "fmt --help exit")
        require("x fmt [options]" in help_res.stdout
                and "--ast-check" in help_res.stdout,
                f"fmt --help content: {help_res.stdout[:120]!r}")

    # ---- Wave 3: x.mod -----------------------------------------------------
    def check_mod_init(self, tmp: pathlib.Path) -> None:
        d = tmp / "mod_init_named"
        d.mkdir()
        res = self.x(["mod", "init", "example.com/hello"], cwd=d,
                     env=self.base_env)
        expect_eq(res.returncode, 0, f"mod init exit: {res.stderr[:200]!r}")
        expect_eq(res.stderr, "", "mod init stderr")
        expect_eq(res.stdout, "created x.mod (module example.com/hello)\n",
                  "mod init stdout")
        content = (d / "x.mod").read_text(encoding="utf-8")
        expect_eq(content, "module example.com/hello\n\nx 0.1.0\n",
                  "mod init x.mod content")
        raw = (d / "x.mod").read_bytes()
        require(not raw.startswith(b"\xef\xbb\xbf") and b"\r" not in raw
                and raw.endswith(b"\n"), "mod init x.mod encoding")

        dup = self.x(["mod", "init", "other"], cwd=d, env=self.base_env)
        expect_eq(dup.returncode, 2, "mod init duplicate exit")
        expect_eq(dup.stdout, "", "mod init duplicate stdout")
        require("x mod init: x.mod already exists" in dup.stderr,
                f"mod init duplicate stderr: {dup.stderr[:200]!r}")

        default = tmp / "mod_init_default"
        default.mkdir()
        res = self.x(["mod", "init"], cwd=default, env=self.base_env)
        expect_eq(res.returncode, 0,
                  f"mod init default exit: {res.stderr[:200]!r}")
        expect_eq(res.stdout, "created x.mod (module mod_init_default)\n",
                  "mod init default stdout")
        expect_eq((default / "x.mod").read_text(encoding="utf-8"),
                  "module mod_init_default\n\nx 0.1.0\n",
                  "mod init default content")

        globals_dir = tmp / "mod_init_globals"
        globals_dir.mkdir()
        res = self.x(["mod", "--color=never", "-q", "init", "g/mod"],
                     cwd=globals_dir, env=self.base_env)
        expect_eq(res.returncode, 0,
                  f"mod init globals exit: {res.stderr[:200]!r}")
        expect_eq(res.stdout, "created x.mod (module g/mod)\n",
                  "mod init globals stdout")

        bad = tmp / "mod_init_bad"
        bad.mkdir()
        for bad_path in ("bad path", "a//b", "/leading", "trailing/", "./rel",
                         "a/../b", "a/b?c", ""):
            r = self.x(["mod", "init", bad_path], cwd=bad, env=self.base_env)
            expect_eq(r.returncode, 2, f"mod init bad path {bad_path!r} exit")
            expect_eq(r.stdout, "", f"mod init bad path {bad_path!r} stdout")
            require("x mod init: invalid module path" in r.stderr,
                    f"mod init bad path {bad_path!r} stderr: {r.stderr[:200]!r}")
            require(not (bad / "x.mod").exists(),
                    f"mod init bad path {bad_path!r} wrote x.mod")

        extra = self.x(["mod", "init", "a", "b"], cwd=bad, env=self.base_env)
        expect_eq(extra.returncode, 2, "mod init extra arg exit")
        require("unexpected argument `b`" in extra.stderr,
                f"mod init extra stderr: {extra.stderr[:200]!r}")
        bad_opt = self.x(["mod", "init", "--bogus"], cwd=bad,
                         env=self.base_env)
        expect_eq(bad_opt.returncode, 2, "mod init unknown option exit")
        require("unknown option `--bogus`" in bad_opt.stderr,
                f"mod init unknown option stderr: {bad_opt.stderr[:200]!r}")

        mod_help = self.x(["help", "mod"], env=self.base_env)
        mod_flag = self.x(["mod", "--help"], env=self.base_env)
        expect_eq(mod_flag.returncode, 0, "mod --help exit")
        expect_eq(mod_flag.stdout, mod_help.stdout,
                  "mod --help equals help mod")
        require("init" in mod_help.stdout and "tidy" in mod_help.stdout,
                "mod help should mention init and tidy")
        mod_h = self.x(["mod", "-h"], env=self.base_env)
        expect_eq(mod_h.stdout, mod_help.stdout, "mod -h output")
        for sub in ("init", "tidy"):
            via = self.x(["mod", sub, "-h"], env=self.base_env)
            long = self.x(["mod", sub, "--help"], env=self.base_env)
            expect_eq(via.returncode, 0, f"mod {sub} -h exit")
            expect_eq(long.stdout, via.stdout, f"mod {sub} --help output")
            require("Usage:" in via.stdout and f"x mod {sub}" in via.stdout,
                    f"mod {sub} help content: {via.stdout[:120]!r}")

        unk = self.x(["mod", "frobnicate"], env=self.base_env)
        expect_eq(unk.returncode, 2, "mod unknown subcommand exit")
        expect_eq(unk.stdout, "", "mod unknown subcommand stdout")
        require("x mod: unknown command `frobnicate`" in unk.stderr
                and "Usage:" in unk.stderr,
                f"mod unknown subcommand stderr: {unk.stderr[:200]!r}")
        missing = self.x(["mod"], env=self.base_env)
        expect_eq(missing.returncode, 2, "mod missing subcommand exit")
        expect_eq(missing.stdout, "", "mod missing subcommand stdout")
        require("x mod: missing command" in missing.stderr,
                f"mod missing subcommand stderr: {missing.stderr[:200]!r}")

    def check_mod_tidy(self, tmp: pathlib.Path) -> None:
        no_mod = tmp / "tidy_no_mod"
        no_mod.mkdir()
        r = self.x(["mod", "tidy"], cwd=no_mod, env=self.base_env)
        expect_eq(r.returncode, 2, "tidy no x.mod exit")
        expect_eq(r.stdout, "", "tidy no x.mod stdout")
        require("x mod tidy: no x.mod found" in r.stderr,
                f"tidy no x.mod stderr: {r.stderr[:200]!r}")

        malformed = tmp / "tidy_malformed"
        malformed.mkdir()
        self.write(malformed / "x.mod", "bogus directive\n")
        r = self.x(["mod", "tidy"], cwd=malformed, env=self.base_env)
        expect_eq(r.returncode, 2, "tidy malformed exit")
        expect_eq(r.stdout, "", "tidy malformed stdout")
        require(
            "x mod tidy: x.mod:1: error: unknown directive `bogus`" in r.stderr,
            f"tidy malformed stderr: {r.stderr[:200]!r}",
        )

        unresolved = tmp / "tidy_unresolved"
        unresolved.mkdir()
        good = 'function main() {\n    print("x")\n}\n'
        self.write(
            unresolved / "x.mod",
            "module example.com/app\n\nx 0.1.0\n"
            "require example.com/does-not-exist\n",
        )
        self.write(unresolved / "main.x", good)
        r = self.x(["mod", "tidy"], cwd=unresolved, env=self.base_env)
        expect_eq(r.returncode, 1, "tidy unresolved exit")
        expect_eq(r.stdout, "", "tidy unresolved stdout")
        require("unresolved require `example.com/does-not-exist`" in r.stderr,
                f"tidy unresolved stderr: {r.stderr[:200]!r}")

        ws = tmp / "tidy_ws"
        self.write(ws / "lib" / "x.mod", "module example.com/lib\n")
        self.write(ws / "lib" / "lib.x",
                   'function main() {\n    print("lib")\n}\n')
        self.write(
            ws / "app" / "x.mod",
            "module example.com/app\n\nx 0.1.0\n"
            "require example.com/lib\nrequire core/math\n",
        )
        self.write(ws / "app" / "main.x",
                   'function main() {\n    print("app")\n}\n')
        self.write(ws / "app" / "sub" / "tool.x",
                   'function main() {\n    print("tool")\n}\n')
        self.write(ws / "app" / "broken_test.x", "function main( {\n")
        self.write(ws / "x.work", WORK_HEADER + "\nuse lib\nuse app\n")
        r = self.x(["mod", "tidy"], cwd=ws / "app", env=self.base_env)
        expect_eq(r.returncode, 0, f"tidy success exit: {r.stderr[:300]!r}")
        expect_eq(r.stderr, "", "tidy success stderr")
        expect_eq(r.stdout, "tidy ok (2 packages, 2 files)\n",
                  "tidy success output")

        err_dir = tmp / "tidy_frontend_err"
        self.write(err_dir / "x.mod", "module example.com/e\n\nx 0.1.0\n")
        self.write(err_dir / "main.x", good)
        self.write(err_dir / "sub" / "bad.x",
                   'function main() {\n    if true {\n        print("x")\n    }\n}\n')
        r = self.x(["mod", "tidy"], cwd=err_dir, env=self.base_env)
        expect_eq(r.returncode, 1, "tidy frontend error exit")
        expect_eq(r.stdout, "", "tidy frontend error stdout")
        first = r.stderr.splitlines()[0]
        match = ERROR_RE.match(first)
        require(match is not None, f"tidy diagnostic format: {first!r}")
        file_text, line_text, col_text, message = match.groups()
        expect_eq((file_text, int(line_text), int(col_text)),
                  ("sub/bad.x", 2, 13), "tidy diagnostic position")
        require("expected keyword `then`" in message,
                f"tidy diagnostic message: {message!r}")

        bad_opt = self.x(["mod", "tidy", "--bogus"], env=self.base_env)
        expect_eq(bad_opt.returncode, 2, "tidy unknown option exit")
        require("unknown option `--bogus`" in bad_opt.stderr,
                f"tidy unknown option stderr: {bad_opt.stderr[:200]!r}")
        extra = self.x(["mod", "tidy", "extra"], env=self.base_env)
        expect_eq(extra.returncode, 2, "tidy extra arg exit")
        require("unexpected argument `extra`" in extra.stderr,
                f"tidy extra arg stderr: {extra.stderr[:200]!r}")
        h = self.x(["mod", "tidy", "-h"], env=self.base_env)
        expect_eq(h.returncode, 0, "tidy -h exit")
        require("Usage:" in h.stdout and "x mod tidy" in h.stdout
                and "network" in h.stdout,
                f"tidy help content: {h.stdout[:120]!r}")

    # ---- Wave 3: x.work ----------------------------------------------------
    def check_work(self, tmp: pathlib.Path) -> None:
        d = tmp / "work_none"
        d.mkdir()
        r = self.x(["work", "init"], cwd=d, env=self.base_env)
        expect_eq(r.returncode, 0, f"work init exit: {r.stderr[:200]!r}")
        expect_eq(r.stderr, "", "work init stderr")
        expect_eq(r.stdout, "created x.work\n", "work init stdout")
        expect_eq((d / "x.work").read_text(encoding="utf-8"), WORK_HEADER,
                  "work init empty content")
        raw = (d / "x.work").read_bytes()
        require(not raw.startswith(b"\xef\xbb\xbf") and b"\r" not in raw
                and raw.endswith(b"\n"), "work init x.work encoding")

        d = tmp / "work_dot"
        self.write(d / "x.mod", "module example.com/dot\n")
        r = self.x(["work", "init"], cwd=d, env=self.base_env)
        expect_eq(r.returncode, 0, f"work init dot exit: {r.stderr[:200]!r}")
        expect_eq(r.stdout, "created x.work\n", "work init dot stdout")
        expect_eq((d / "x.work").read_text(encoding="utf-8"),
                  WORK_HEADER + "\nuse .\n", "work init dot content")
        dup = self.x(["work", "init"], cwd=d, env=self.base_env)
        expect_eq(dup.returncode, 2, "work init duplicate exit")
        expect_eq(dup.stdout, "", "work init duplicate stdout")
        require("x work init: x.work already exists" in dup.stderr,
                f"work init duplicate stderr: {dup.stderr[:200]!r}")

        d = tmp / "work_dirs"
        self.write(d / "a" / "x.mod", "module example.com/a\n")
        self.write(d / "b" / "x.mod", "module example.com/b\n")
        (d / "c").mkdir()
        r = self.x(["work", "init", "a", "./b", "a/"], cwd=d,
                   env=self.base_env)
        expect_eq(r.returncode, 0, f"work init dirs exit: {r.stderr[:200]!r}")
        expect_eq(r.stderr, "", "work init dirs stderr")
        expect_eq(r.stdout, "created x.work\n", "work init dirs stdout")
        expect_eq((d / "x.work").read_text(encoding="utf-8"),
                  WORK_HEADER + "\nuse a\nuse ./b\n", "work init dirs content")

        d2 = tmp / "work_bad_dir"
        self.write(d2 / "a" / "x.mod", "module example.com/a\n")
        (d2 / "c").mkdir()
        r = self.x(["work", "init", "a", "c"], cwd=d2, env=self.base_env)
        expect_eq(r.returncode, 2, "work init bad dir exit")
        expect_eq(r.stdout, "", "work init bad dir stdout")
        require("module directory `c` does not contain x.mod" in r.stderr,
                f"work init bad dir stderr: {r.stderr[:200]!r}")
        require(not (d2 / "x.work").exists(),
                "work init wrote x.work despite invalid dir")
        ws = self.x(["work", "init", "a b"], cwd=d2, env=self.base_env)
        expect_eq(ws.returncode, 2, "work init whitespace exit")
        require("whitespace" in ws.stderr,
                f"work init whitespace stderr: {ws.stderr[:200]!r}")

        d = tmp / "work_use"
        self.write(d / "a" / "x.mod", "module example.com/a\n")
        self.write(d / "b" / "x.mod", "module example.com/b\n")
        r = self.x(["work", "use", "a"], cwd=d, env=self.base_env)
        expect_eq(r.returncode, 0, f"work use exit: {r.stderr[:200]!r}")
        expect_eq(r.stdout, "use a\n", "work use first stdout")
        expect_eq(r.stderr, "", "work use first stderr")
        expect_eq((d / "x.work").read_text(encoding="utf-8"),
                  WORK_HEADER + "\nuse a\n", "work use content")
        again = self.x(["work", "use", "a"], cwd=d, env=self.base_env)
        expect_eq(again.returncode, 0, "work use again exit")
        expect_eq(again.stdout, "already used a\n", "work use again stdout")
        equiv = self.x(["work", "use", "./a"], cwd=d, env=self.base_env)
        expect_eq(equiv.returncode, 0, "work use equiv exit")
        expect_eq(equiv.stdout, "already used ./a\n",
                  "work use equiv stdout")
        add_b = self.x(["work", "use", "./b"], cwd=d, env=self.base_env)
        expect_eq(add_b.returncode, 0, "work use b exit")
        expect_eq(add_b.stdout, "use ./b\n", "work use b stdout")
        expect_eq((d / "x.work").read_text(encoding="utf-8"),
                  WORK_HEADER + "\nuse a\nuse ./b\n",
                  "work use after add content")
        listed = self.x(["work", "use"], cwd=d, env=self.base_env)
        expect_eq(listed.returncode, 0, "work use list exit")
        expect_eq(listed.stdout, "use a\nuse ./b\n", "work use list stdout")
        expect_eq(listed.stderr, "", "work use list stderr")

        empty = tmp / "work_use_empty"
        empty.mkdir()
        r = self.x(["work", "use"], cwd=empty, env=self.base_env)
        expect_eq(r.returncode, 0, "work use empty exit")
        expect_eq(r.stdout, "", "work use empty stdout")
        expect_eq((empty / "x.work").read_text(encoding="utf-8"), WORK_HEADER,
                  "work use empty creates x.work")

        invalid = tmp / "work_use_invalid"
        self.write(invalid / "a" / "x.mod", "module a\n")
        self.write(invalid / "b" / "x.mod", "module b\n")
        (invalid / "c").mkdir()
        self.write(invalid / "x.work", WORK_HEADER + "\nuse a\n")
        before = (invalid / "x.work").read_bytes()
        r = self.x(["work", "use", "b", "c"], cwd=invalid,
                   env=self.base_env)
        expect_eq(r.returncode, 2, "work use invalid exit")
        expect_eq(r.stdout, "", "work use invalid stdout")
        require("module directory `c` does not contain x.mod" in r.stderr,
                f"work use invalid stderr: {r.stderr[:200]!r}")
        expect_eq((invalid / "x.work").read_bytes(), before,
                  "work use invalid modified x.work")

        bad = tmp / "work_use_bad"
        self.write(bad / "a" / "x.mod", "module a\n")
        self.write(bad / "x.work", "bogus line\n")
        r = self.x(["work", "use", "a"], cwd=bad, env=self.base_env)
        expect_eq(r.returncode, 2, "work use malformed exit")
        expect_eq(r.stdout, "", "work use malformed stdout")
        require(
            "x work use: x.work:1: error: unknown directive `bogus`" in r.stderr,
            f"work use malformed stderr: {r.stderr[:200]!r}",
        )
        expect_eq((bad / "x.work").read_text(encoding="utf-8"),
                  "bogus line\n", "work use malformed untouched")

        work_help = self.x(["help", "work"], env=self.base_env)
        work_flag = self.x(["work", "--help"], env=self.base_env)
        expect_eq(work_flag.returncode, 0, "work --help exit")
        expect_eq(work_flag.stdout, work_help.stdout,
                  "work --help equals help work")
        require("init" in work_help.stdout and "use" in work_help.stdout,
                "work help should mention init and use")
        work_h = self.x(["work", "-h"], env=self.base_env)
        expect_eq(work_h.stdout, work_help.stdout, "work -h output")
        for sub in ("init", "use"):
            via = self.x(["work", sub, "-h"], env=self.base_env)
            long = self.x(["work", sub, "--help"], env=self.base_env)
            expect_eq(via.returncode, 0, f"work {sub} -h exit")
            expect_eq(long.stdout, via.stdout, f"work {sub} --help output")
            require("Usage:" in via.stdout and f"x work {sub}" in via.stdout,
                    f"work {sub} help content: {via.stdout[:120]!r}")
        unk = self.x(["work", "frobnicate"], env=self.base_env)
        expect_eq(unk.returncode, 2, "work unknown subcommand exit")
        expect_eq(unk.stdout, "", "work unknown subcommand stdout")
        require("x work: unknown command `frobnicate`" in unk.stderr
                and "Usage:" in unk.stderr,
                f"work unknown subcommand stderr: {unk.stderr[:200]!r}")
        missing = self.x(["work"], env=self.base_env)
        expect_eq(missing.returncode, 2, "work missing subcommand exit")
        expect_eq(missing.stdout, "", "work missing subcommand stdout")
        require("x work: missing command" in missing.stderr,
                f"work missing subcommand stderr: {missing.stderr[:200]!r}")

    # ---- Wave 3: x list -m -------------------------------------------------
    def check_list_module(self, tmp: pathlib.Path) -> None:
        root = tmp / "list_mod"
        deep = root / "sub" / "deep"
        deep.mkdir(parents=True)
        self.write(root / "x.mod", "module example.com/demo\n\nx 0.1.0\n")
        res = self.x(["list", "-m"], cwd=root, env=self.base_env)
        expect_eq(res.returncode, 0, f"list -m exit: {res.stderr[:200]!r}")
        expect_eq(res.stdout, "example.com/demo\n", "list -m output")
        expect_eq(res.stderr, "", "list -m stderr")
        nested = self.x(["list", "-m"], cwd=deep, env=self.base_env)
        expect_eq(nested.returncode, 0, "list -m nested exit")
        expect_eq(nested.stdout, "example.com/demo\n", "list -m nested output")

        as_json = self.x(["list", "-m", "--json"], cwd=root,
                         env=self.base_env)
        expect_eq(as_json.returncode, 0, "list -m json exit")
        expect_eq(as_json.stderr, "", "list -m json stderr")
        require(as_json.stdout.endswith("\n")
                and as_json.stdout.count("\n") == 1,
                f"list -m json should be one line: {as_json.stdout!r}")
        require(as_json.stdout.startswith(
            '{"path":"example.com/demo","dir":"'), "list -m json field order")
        parsed = json.loads(as_json.stdout)
        expect_eq(list(parsed.keys()), ["path", "dir", "version"],
                  "list -m json keys")
        expect_eq(parsed["path"], "example.com/demo", "list -m json path")
        expect_eq(parsed["version"], "0.1.0", "list -m json version")
        expect_eq(pathlib.Path(parsed["dir"]).resolve(), root.resolve(),
                  "list -m json dir")

        nov = tmp / "list_mod_no_version"
        self.write(nov / "x.mod", "module plain/mod\n")
        res = self.x(["list", "-m"], cwd=nov, env=self.base_env)
        expect_eq(res.returncode, 0, "list -m no version exit")
        expect_eq(res.stdout, "plain/mod\n", "list -m no version output")
        nov_json = self.x(["list", "-m", "--json"], cwd=nov,
                          env=self.base_env)
        parsed_nov = json.loads(nov_json.stdout)
        expect_eq(parsed_nov["version"], "", "list -m json empty version")
        expect_eq(parsed_nov["path"], "plain/mod", "list -m json no version path")

        empty = tmp / "list_mod_empty"
        empty.mkdir()
        res = self.x(["list", "-m"], cwd=empty, env=self.base_env)
        expect_eq(res.returncode, 2, "list -m missing exit")
        expect_eq(res.stdout, "", "list -m missing stdout")
        require("x list: no x.mod found" in res.stderr,
                f"list -m missing stderr: {res.stderr[:200]!r}")
        res_json = self.x(["list", "-m", "--json"], cwd=empty,
                          env=self.base_env)
        expect_eq(res_json.returncode, 2, "list -m missing json exit")
        expect_eq(res_json.stdout, "", "list -m missing json stdout")

        bad = tmp / "list_mod_bad"
        self.write(bad / "x.mod", "module\n")
        res = self.x(["list", "-m"], cwd=bad, env=self.base_env)
        expect_eq(res.returncode, 2, "list -m malformed exit")
        expect_eq(res.stdout, "", "list -m malformed stdout")
        require(
            "x list: x.mod:1: error: missing module path after `module`"
            in res.stderr,
            f"list -m malformed stderr: {res.stderr[:200]!r}",
        )
        cases = [
            ("x 0.1.0\n", "x.mod:1: error: missing `module` directive"),
            ("module a\nmodule b\n", "x.mod:2: error: duplicate `module` directive"),
            ("module a\nx 0.1.0\nx 0.2.0\n",
             "x.mod:3: error: duplicate `x` directive"),
            ("module a//b\n", "x.mod:1: error: invalid module path `a//b`"),
            ("module a\nrequire bad path\n",
             "x.mod:2: error: unexpected token `bad`"),
            ("module a\nbogus\n", "x.mod:2: error: unknown directive `bogus`"),
        ]
        for index, (text, needle) in enumerate(cases):
            d = tmp / f"list_mod_bad_{index}"
            self.write(d / "x.mod", text)
            r = self.x(["list", "-m"], cwd=d, env=self.base_env)
            expect_eq(r.returncode, 2, f"list -m malformed case {index} exit")
            expect_eq(r.stdout, "", f"list -m malformed case {index} stdout")
            require(needle in r.stderr,
                    f"malformed case {index}: {r.stderr[:200]!r}")

        extra = self.x(["list", "-m", "something"], cwd=root,
                       env=self.base_env)
        expect_eq(extra.returncode, 2, "list -m path arg exit")
        require("option `-m` does not accept a path argument" in extra.stderr,
                f"list -m path arg stderr: {extra.stderr[:200]!r}")
        help_res = self.x(["list", "--help"], env=self.base_env)
        require("-m" in help_res.stdout, "list --help missing -m")

    # ---- Wave 3: build patterns -------------------------------------------
    def check_build_patterns(self, tmp: pathlib.Path) -> None:
        work = tmp / "build_pkg"
        root_src = 'function main() {\n    print("root")\n}\n'
        tool_src = 'function main() {\n    print("tool")\n}\n'
        self.write(work / "x.mod", "module example.com/bp\n\nx 0.1.0\n")
        self.write(work / "main.x", root_src)
        self.write(work / "sub" / "tool.x", tool_src)
        self.write(work / "sub" / "skip_test.x", "function main( {\n")
        self.write(work / "_build" / "ignored.x", "function main( {\n")
        self.write(work / ".hidden" / "ignored.x", "function main( {\n")

        res = self.x(["build", "./..."], cwd=work, env=self.base_env,
                     timeout=300)
        expect_eq(res.returncode, 0, f"build ./... exit: {res.stderr[:400]!r}")
        expect_eq(res.stdout, "", "build ./... stdout")
        expect_eq(res.stderr, "", "build ./... stderr")
        for name, expected_out in (("main", "root\n"), ("tool", "tool\n")):
            exe = work / expected_exe_name(name)
            require(exe.is_file(), f"build ./... missing {exe.name}")
            run = subprocess.run(
                [str(exe)], cwd=str(work), stdin=subprocess.DEVNULL,
                stdout=subprocess.PIPE, stderr=subprocess.PIPE, text=True,
                encoding="utf-8", errors="replace", timeout=60,
            )
            expect_eq(run.returncode, 0, f"built {name} exit")
            expect_eq(norm(run.stdout), expected_out, f"built {name} output")
        require(not (work / expected_exe_name("skip_test")).exists(),
                "build ./... built a *_test.x file")

        outdir = work / "c_out"
        emit_res = self.x(
            ["build", "./...", "--emit", "c", "-o", str(outdir) + "/"],
            cwd=work, env=self.base_env,
        )
        expect_eq(emit_res.returncode, 0,
                  f"build ./... --emit c exit: {emit_res.stderr[:300]!r}")
        require((outdir / "main.c").is_file(), "pattern emit c missing main.c")
        require((outdir / "tool.c").is_file(), "pattern emit c missing tool.c")
        require(not (outdir / "skip_test.c").exists(),
                "pattern emit c included a test file")

        bad_o = self.x(["build", "./...", "-o", str(work / "one.exe")],
                       cwd=work, env=self.base_env)
        expect_eq(bad_o.returncode, 2, "build ./... -o file exit")
        expect_eq(bad_o.stdout, "", "build ./... -o file stdout")
        require(
            "x build: -o must be a directory when building multiple files"
            in bad_o.stderr,
            f"build ./... -o file stderr: {bad_o.stderr[:200]!r}",
        )

        sub_out = work / "sub_out"
        sub_emit = self.x(
            ["build", "./sub", "--emit", "c", "-o", str(sub_out) + "/"],
            cwd=work, env=self.base_env,
        )
        expect_eq(sub_emit.returncode, 0,
                  f"build ./sub --emit c exit: {sub_emit.stderr[:300]!r}")
        require((sub_out / "tool.c").is_file(), "build ./sub missing tool.c")

        (work / "empty").mkdir()
        no_match = self.x(["build", "./empty/..."], cwd=work,
                          env=self.base_env)
        expect_eq(no_match.returncode, 2, "build no match exit")
        expect_eq(no_match.stdout, "", "build no match stdout")
        require("x build: no X source files matched `./empty/...`" in no_match.stderr,
                f"build no match stderr: {no_match.stderr[:200]!r}")
        self.write(work / "onlytest" / "x_test.x",
                   'function main() {\n    print("x")\n}\n')
        no_match2 = self.x(["build", "./onlytest"], cwd=work,
                           env=self.base_env)
        expect_eq(no_match2.returncode, 2, "build only-test exit")
        expect_eq(no_match2.stdout, "", "build only-test stdout")
        require("no X source files matched `./onlytest`" in no_match2.stderr,
                f"build only-test stderr: {no_match2.stderr[:200]!r}")

        missing = self.x(["build", "./missing/..."], cwd=work,
                         env=self.base_env)
        expect_eq(missing.returncode, 2, "build missing pattern exit")
        expect_eq(missing.stdout, "", "build missing pattern stdout")
        require("x build: directory `./missing` does not exist" in missing.stderr,
                f"build missing pattern stderr: {missing.stderr[:200]!r}")

        bare = tmp / "build_bare"
        (bare).mkdir()
        self.write(bare / "solo.x", root_src)
        bare_res = self.x(["build", "./...", "--emit", "c"], cwd=bare,
                          env=self.base_env)
        expect_eq(bare_res.returncode, 0,
                  f"build bare exit: {bare_res.stderr[:300]!r}")
        require((bare / "solo.c").is_file(), "bare ./... missing solo.c")

    # ---- Wave 3: test/check/vet patterns ----------------------------------
    def check_test_patterns(self, tmp: pathlib.Path) -> None:
        pkg = tmp / "pkg_tests"
        self.write(pkg / "x.mod", "module example.com/pkgtests\n\nx 0.1.0\n")
        self.write(pkg / "a_test.x", 'function main() {\n    print("a")\n}\n')
        self.write(pkg / "sub" / "b_test.x",
                   'function main() {\n    print("b")\n}\n')
        self.write(pkg / "sub" / "helper.x", "function broken( {\n")
        listed = self.x(["test", "./...", "-list"], cwd=pkg,
                        env=self.base_env)
        expect_eq(listed.returncode, 0,
                  f"test ./... -list exit: {listed.stderr[:200]!r}")
        expect_eq(listed.stderr, "", "test ./... -list stderr")
        expect_eq(listed.stdout.splitlines(), ["a_test.x", "sub/b_test.x"],
                  "test ./... -list output")
        sub_list = self.x(["test", "./sub/...", "-list"], cwd=pkg,
                          env=self.base_env)
        expect_eq(sub_list.returncode, 0, "test ./sub/... -list exit")
        expect_eq(sub_list.stdout.splitlines(), ["sub/b_test.x"],
                  "test ./sub/... -list output")

        ran = self.x(["test", "./..."], cwd=pkg, env=self.base_env,
                     timeout=300)
        expect_eq(ran.returncode, 0, f"test ./... exit: {ran.stderr[:300]!r}")
        expect_eq(ran.stderr, "", "test ./... stderr")
        require("ok   a_test.x" in ran.stdout,
                f"test ./... missing a_test: {ran.stdout[:300]!r}")
        require("ok   sub/b_test.x" in ran.stdout,
                f"test ./... missing sub/b_test: {ran.stdout[:300]!r}")
        require("ok 2  failed 0" in ran.stdout, "test ./... summary")

        empty = tmp / "pkg_no_tests"
        self.write(empty / "x.mod", "module example.com/empty\n")
        self.write(empty / "main.x", 'function main() {\n    print("x")\n}\n')
        none = self.x(["test", "./..."], cwd=empty, env=self.base_env)
        expect_eq(none.returncode, 2, "test ./... no tests exit")
        expect_eq(none.stdout, "", "test ./... no tests stdout")
        require("no tests found" in none.stderr,
                f"test ./... no tests stderr: {none.stderr[:200]!r}")
        bad = self.x(["test", "./nope/..."], cwd=empty, env=self.base_env)
        expect_eq(bad.returncode, 2, "test missing pattern exit")
        expect_eq(bad.stdout, "", "test missing pattern stdout")
        require("does not exist" in bad.stderr,
                f"test missing pattern stderr: {bad.stderr[:200]!r}")

        bare = tmp / "pkg_tests_bare"
        self.write(bare / "c_test.x", 'function main() {\n    print("c")\n}\n')
        bare_list = self.x(["test", "./...", "-list"], cwd=bare,
                           env=self.base_env)
        expect_eq(bare_list.returncode, 0,
                  f"test ./... bare exit: {bare_list.stderr[:200]!r}")
        expect_eq(bare_list.stdout.splitlines(), ["c_test.x"],
                  "test ./... bare list output")

    def check_check_vet_patterns(self, tmp: pathlib.Path) -> None:
        pkg = tmp / "check_pkg"
        good = 'function main() {\n    print("ok")\n}\n'
        self.write(pkg / "x.mod", "module example.com/checkpkg\n\nx 0.1.0\n")
        self.write(pkg / "main.x", good)
        self.write(pkg / "sub" / "tool.x", good)
        self.write(pkg / "sub" / "tool_test.x", good)
        ok = self.x(["check", "./..."], cwd=pkg, env=self.base_env)
        expect_eq(ok.returncode, 0, f"check ./... exit: {ok.stderr[:300]!r}")
        expect_eq(ok.stdout, "", "check ./... stdout")
        expect_eq(ok.stderr, "", "check ./... stderr")
        vet_ok = self.x(["vet", "./..."], cwd=pkg, env=self.base_env)
        expect_eq(vet_ok.returncode, 0,
                  f"vet ./... exit: {vet_ok.stderr[:300]!r}")
        expect_eq(vet_ok.stdout, "", "vet ./... stdout")
        expect_eq(vet_ok.stderr, "", "vet ./... stderr")

        bad_root = tmp / "check_bad"
        self.write(bad_root / "x.mod", "module example.com/bad\n")
        self.write(bad_root / "main.x", good)
        self.write(
            bad_root / "sub" / "break.x",
            'function main() {\n    if true {\n        print("x")\n    }\n}\n',
        )
        bad = self.x(["check", "./..."], cwd=bad_root, env=self.base_env)
        expect_eq(bad.returncode, 1, "check ./... bad exit")
        expect_eq(bad.stdout, "", "check ./... bad stdout")
        first = bad.stderr.splitlines()[0]
        match = ERROR_RE.match(first)
        require(match is not None, f"check pattern diag format: {first!r}")
        file_text, line_text, col_text, message = match.groups()
        expect_eq((file_text, int(line_text), int(col_text)),
                  ("sub/break.x", 2, 13), "check pattern diag position")
        require("expected keyword `then`" in message,
                f"check pattern diag message: {message!r}")

        vet_root = tmp / "vet_pkg"
        self.write(vet_root / "x.mod", "module example.com/vetpkg\n")
        self.write(
            vet_root / "sub" / "warn.x",
            'function main() {\n    let x = 1 + 2 << 3\n'
            '    print(string(x))\n}\n',
        )
        warn = self.x(["vet", "./..."], cwd=vet_root, env=self.base_env)
        expect_eq(warn.returncode, 1, "vet ./... warn exit")
        expect_eq(warn.stdout, "", "vet ./... warn stdout")
        require("sub/warn.x:2:13: warning:" in warn.stderr,
                f"vet pattern warn stderr: {warn.stderr[:300]!r}")

        empty = tmp / "check_empty"
        self.write(empty / "x.mod", "module example.com/ce\n")
        for cmd in ("check", "vet"):
            r = self.x([cmd, "./empty_sub/..."], cwd=empty,
                       env=self.base_env)
            expect_eq(r.returncode, 2, f"{cmd} missing pattern exit")
            expect_eq(r.stdout, "", f"{cmd} missing pattern stdout")
            require(
                f"x {cmd}: directory `./empty_sub` does not exist" in r.stderr,
                f"{cmd} missing pattern stderr: {r.stderr[:200]!r}",
            )

    # ---- Wave 4: x bench ---------------------------------------------------
    def check_bench_basic(self) -> None:
        file_arg = str(HELLO)
        json_res = self.x(
            ["bench", file_arg, "-n", "2", "--warmup", "1", "--json"],
            env=self.base_env,
            timeout=300,
        )
        expect_eq(json_res.returncode, 0,
                  f"bench json exit: {json_res.stderr[:300]!r}")
        expect_eq(json_res.stderr, "", "bench json stderr")
        require(json_res.stdout.endswith("\n")
                and json_res.stdout.count("\n") == 1,
                f"bench json should be one line: {json_res.stdout[:200]!r}")
        parsed = json.loads(json_res.stdout)
        expect_eq(list(parsed.keys()),
                  ["ok", "file", "runs", "durations_ms", "min_ms",
                   "mean_ms", "median_ms"], "bench json keys")
        expect_eq(parsed["ok"], True, "bench json ok")
        expect_eq(parsed["file"], file_arg, "bench json file")
        expect_eq(parsed["runs"], 2, "bench json runs")
        durations = parsed["durations_ms"]
        expect_eq(len(durations), 2, "bench json durations length")
        for value in durations:
            require(isinstance(value, (int, float)) and value >= 0,
                    f"bench duration value: {value!r}")
        min_ms = parsed["min_ms"]
        mean_ms = parsed["mean_ms"]
        median_ms = parsed["median_ms"]
        for name, value in (("min_ms", min_ms), ("mean_ms", mean_ms),
                            ("median_ms", median_ms)):
            require(isinstance(value, (int, float)) and value >= 0,
                    f"bench {name}: {value!r}")
        require(min_ms <= mean_ms <= max(durations),
                f"bench stats order: {parsed!r}")
        require(min_ms <= median_ms <= max(durations),
                f"bench median order: {parsed!r}")

        human = self.x(
            ["bench", "--color=never", file_arg, "-n", "1", "-v"],
            env=self.base_env,
            timeout=300,
        )
        expect_eq(human.returncode, 0,
                  f"bench human exit: {human.stderr[:300]!r}")
        expect_eq(human.stderr, "", "bench human stderr")
        lines = human.stdout.splitlines()
        require(len(lines) >= 2, f"bench verbose lines: {human.stdout!r}")
        require(re.match(
            r"^bench .* n=1 min=[0-9]+\.[0-9]ms mean=[0-9]+\.[0-9]ms "
            r"median=[0-9]+\.[0-9]ms$",
            lines[0],
        ) is not None, f"bench summary format: {lines[0]!r}")
        require(any(line.startswith("run 1: ") and line.endswith("ms")
                    for line in lines[1:]),
                f"bench verbose missing run 1: {human.stdout[:300]!r}")

    def check_bench_errors(self, tmp: pathlib.Path) -> None:
        missing = tmp / "missing_bench.x"
        human = self.x(["bench", str(missing)], env=self.base_env)
        expect_eq(human.returncode, 2, "bench missing exit")
        expect_eq(human.stdout, "", "bench missing stdout")
        require(human.stderr.startswith("x bench: "),
                f"bench missing stderr: {human.stderr[:200]!r}")
        require(str(missing) in human.stderr, "bench missing should name path")

        missing_json = self.x(["bench", "--json", str(missing)],
                              env=self.base_env)
        expect_eq(missing_json.returncode, 2, "bench missing json exit")
        expect_eq(missing_json.stdout, "", "bench missing json stdout")
        require(missing_json.stderr.startswith("x bench: "),
                f"bench missing json stderr: {missing_json.stderr[:200]!r}")

        bad_cases = [
            (["bench", "--bogus", str(HELLO)], "unknown option `--bogus`"),
            (["bench"], "missing input file"),
            (["bench", str(HELLO), "-n", "0"], "invalid count `0`"),
            (["bench", str(HELLO), "--count=nope"], "invalid count `nope`"),
            (["bench", str(HELLO), "--warmup", "-1"],
             "invalid warmup count `-1`"),
            (["bench", str(HELLO), "-timeout", "0"], "invalid timeout `0`"),
            (["bench", str(HELLO), "--opt", "9"],
             "invalid optimization level `9`"),
            (["bench", str(HELLO), "extra"], "unexpected argument `extra`"),
            (["bench", str(HELLO), "--", "extra"],
             "unexpected argument `extra`"),
        ]
        for args, needle in bad_cases:
            bad = self.x(args, env=self.base_env)
            expect_eq(bad.returncode, 2, f"bench invalid {args!r} exit")
            expect_eq(bad.stdout, "", f"bench invalid {args!r} stdout")
            require("x bench: " in bad.stderr and needle in bad.stderr,
                    f"bench invalid {args!r} stderr: {bad.stderr[:200]!r}")
            require("Usage:" in bad.stderr,
                    f"bench invalid {args!r} missing usage")

        parse_bad = self.x(["bench", str(BAD_PARSE)], env=self.base_env)
        expect_eq(parse_bad.returncode, 1, "bench parse error exit")
        expect_eq(parse_bad.stdout, "", "bench parse error stdout")
        first = parse_bad.stderr.splitlines()[0]
        match = ERROR_RE.match(first)
        require(match is not None, f"bench parse error format: {first!r}")
        file_text, line_text, col_text, message = match.groups()
        expect_eq((file_text, int(line_text), int(col_text)),
                  (str(BAD_PARSE), 2, 13), "bench parse error position")
        require("expected keyword `then`" in message,
                f"bench parse error message: {message!r}")

        parse_json = self.x(["bench", "--json", str(BAD_PARSE)],
                            env=self.base_env)
        expect_eq(parse_json.returncode, 1, "bench json parse exit")
        expect_eq(parse_json.stderr, "", "bench json parse stderr")
        pj = json.loads(parse_json.stdout)
        expect_eq(list(pj.keys()), ["ok", "file", "error"],
                  "bench json parse keys")
        expect_eq(pj["ok"], False, "bench json parse ok")
        expect_eq(pj["file"], str(BAD_PARSE), "bench json parse file")
        require("expected keyword `then`" in pj["error"],
                f"bench json parse error: {pj['error']!r}")

        failed = self.x(["bench", str(BENCH_FAIL), "-n", "1"],
                        env=self.base_env, timeout=300)
        expect_eq(failed.returncode, 3, "bench failing exit")
        expect_eq(failed.stdout, "", "bench failing stdout")
        require(failed.stderr.startswith("error: program exited with status 3"),
                f"bench failing stderr: {failed.stderr[:200]!r}")

        failed_json = self.x(["bench", "--json", str(BENCH_FAIL)],
                             env=self.base_env, timeout=300)
        expect_eq(failed_json.returncode, 3, "bench failing json exit")
        expect_eq(failed_json.stderr, "", "bench failing json stderr")
        fj = json.loads(failed_json.stdout)
        expect_eq(list(fj.keys()), ["ok", "file", "error"],
                  "bench failing json keys")
        expect_eq(
            (fj["ok"], fj["file"], fj["error"]),
            (False, str(BENCH_FAIL), "program exited with status 3"),
            "bench failing json values",
        )

    # ---- Wave 4: x profile -------------------------------------------------
    def check_profile_basic(self) -> None:
        file_arg = str(HELLO)
        json_res = self.x(["profile", file_arg, "--json"],
                          env=self.base_env, timeout=300)
        expect_eq(json_res.returncode, 0,
                  f"profile json exit: {json_res.stderr[:300]!r}")
        expect_eq(json_res.stderr, "", "profile json stderr")
        require(json_res.stdout.endswith("\n")
                and json_res.stdout.count("\n") == 1,
                f"profile json should be one line: {json_res.stdout[:200]!r}")
        parsed = json.loads(json_res.stdout)
        expect_eq(list(parsed.keys()),
                  ["ok", "file", "lower_ms", "codegen_ms", "cc_ms",
                   "run_ms", "total_ms"], "profile json keys")
        expect_eq(parsed["ok"], True, "profile json ok")
        expect_eq(parsed["file"], file_arg, "profile json file")
        for key in ("lower_ms", "codegen_ms", "cc_ms", "run_ms", "total_ms"):
            value = parsed[key]
            require(isinstance(value, (int, float)) and value >= 0,
                    f"profile json {key}: {value!r}")
        phases = (parsed["lower_ms"] + parsed["codegen_ms"]
                  + parsed["cc_ms"] + parsed["run_ms"])
        require(parsed["total_ms"] >= phases - 0.5,
                f"profile total vs phases: {parsed!r}")
        require(abs(parsed["total_ms"] - phases) <= 0.5,
                f"profile total sum mismatch: {parsed!r}")

        human = self.x(["profile", "-q", file_arg],
                       env=self.base_env, timeout=300)
        expect_eq(human.returncode, 0,
                  f"profile human exit: {human.stderr[:300]!r}")
        expect_eq(human.stderr, "", "profile human stderr")
        lines = human.stdout.splitlines()
        expect_eq(len(lines), 5, f"profile human line count: {human.stdout!r}")
        tags = ["lower", "codegen", "cc", "run", "total"]
        pattern = re.compile(r"^([a-z]+): ([0-9]+\.[0-9])ms$")
        values: dict[str, float] = {}
        for tag, line in zip(tags, lines):
            match = pattern.match(line)
            require(match is not None, f"profile line format: {line!r}")
            expect_eq(match.group(1), tag, f"profile line tag {tag}")
            values[tag] = float(match.group(2))
        sum_phases = (values["lower"] + values["codegen"]
                      + values["cc"] + values["run"])
        require(values["total"] >= sum_phases - 0.5,
                f"profile human total: {human.stdout!r}")

    def check_profile_errors(self, tmp: pathlib.Path) -> None:
        missing = tmp / "missing_profile.x"
        human = self.x(["profile", str(missing)], env=self.base_env)
        expect_eq(human.returncode, 2, "profile missing exit")
        expect_eq(human.stdout, "", "profile missing stdout")
        require(human.stderr.startswith("x profile: "),
                f"profile missing stderr: {human.stderr[:200]!r}")

        missing_json = self.x(["profile", "--json", str(missing)],
                              env=self.base_env)
        expect_eq(missing_json.returncode, 2, "profile missing json exit")
        expect_eq(missing_json.stdout, "", "profile missing json stdout")
        require(missing_json.stderr.startswith("x profile: "),
                f"profile missing json stderr: {missing_json.stderr[:200]!r}")

        bad_cases = [
            (["profile", "--bogus", str(HELLO)],
             "unknown option `--bogus`"),
            (["profile"], "missing input file"),
            (["profile", str(HELLO), "extra"],
             "unexpected argument `extra`"),
            (["profile", str(HELLO), "--", "extra"],
             "unexpected argument `extra`"),
            (["profile", str(HELLO), "-O", "9"],
             "invalid optimization level `9`"),
        ]
        for args, needle in bad_cases:
            bad = self.x(args, env=self.base_env)
            expect_eq(bad.returncode, 2, f"profile invalid {args!r} exit")
            expect_eq(bad.stdout, "", f"profile invalid {args!r} stdout")
            require("x profile: " in bad.stderr and needle in bad.stderr,
                    f"profile invalid {args!r} stderr: {bad.stderr[:200]!r}")
            require("Usage:" in bad.stderr,
                    f"profile invalid {args!r} missing usage")

        parse_human = self.x(["profile", str(BAD_PARSE)], env=self.base_env)
        expect_eq(parse_human.returncode, 1, "profile parse error exit")
        expect_eq(parse_human.stdout, "", "profile parse error stdout")
        first = parse_human.stderr.splitlines()[0]
        match = ERROR_RE.match(first)
        require(match is not None, f"profile parse error format: {first!r}")
        file_text, line_text, col_text, message = match.groups()
        expect_eq((file_text, int(line_text), int(col_text)),
                  (str(BAD_PARSE), 2, 13), "profile parse error position")
        require("expected keyword `then`" in message,
                f"profile parse error message: {message!r}")

        parse_json = self.x(["profile", "--json", str(BAD_PARSE)],
                            env=self.base_env)
        expect_eq(parse_json.returncode, 1, "profile json parse exit")
        expect_eq(parse_json.stderr, "", "profile json parse stderr")
        pj = json.loads(parse_json.stdout)
        expect_eq(list(pj.keys()), ["ok", "file", "error"],
                  "profile json parse keys")
        expect_eq((pj["ok"], pj["file"]), (False, str(BAD_PARSE)),
                  "profile json parse values")
        require("expected keyword `then`" in pj["error"],
                f"profile json parse error: {pj['error']!r}")

        failed = self.x(["profile", str(BENCH_FAIL)], env=self.base_env,
                        timeout=300)
        expect_eq(failed.returncode, 3, "profile failing exit")
        expect_eq(failed.stdout, "", "profile failing stdout")
        require(failed.stderr.startswith("error: program exited with status 3"),
                f"profile failing stderr: {failed.stderr[:200]!r}")

    # ---- build compile-only / assembly modes -------------------------------
    def check_build_compile_modes(self, tmp: pathlib.Path) -> None:
        work = tmp / "build_modes"
        work.mkdir()

        log_c = tmp / "log_bc.json"
        out_c = work / "hello.o"
        res_c = self.x(
            ["build", str(HELLO), "-c", "--cc", probe_cc(log_c), "-o", str(out_c)],
            cwd=work,
            env=self.base_env,
        )
        expect_eq(res_c.returncode, 0, f"build -c exit: {res_c.stderr[:300]!r}")
        expect_eq(res_c.stdout, "", "build -c stdout")
        expect_eq(res_c.stderr, "", "build -c stderr")
        args_c = probe_log_args(log_c)
        require("-c" in args_c, f"build -c missing -c flag: {args_c!r}")
        require("-S" not in args_c, f"build -c unexpected -S flag: {args_c!r}")
        for lib in ("-lm", "-lws2_32", "-lpthread", "-lbcrypt"):
            require(lib not in args_c,
                    f"build -c must not link {lib}: {args_c!r}")
        expect_eq(flag_value(args_c, "-o"), str(out_c), "build -c output path")
        require(out_c.is_file(), "build -c output file missing")

        log_dir = tmp / "log_bc_dir.json"
        out_dir = work / "objs"
        out_dir.mkdir()
        res_dir = self.x(
            ["build", str(HELLO), "--compile-only", "--cc", probe_cc(log_dir),
             "-o", str(out_dir) + os.sep],
            cwd=work,
            env=self.base_env,
        )
        expect_eq(res_dir.returncode, 0,
                  f"build --compile-only exit: {res_dir.stderr[:300]!r}")
        args_dir = probe_log_args(log_dir)
        require("-c" in args_dir, f"--compile-only missing -c: {args_dir!r}")
        expect_eq(flag_value(args_dir, "-o"), str(out_dir / "hello.o"),
                  "--compile-only directory output")

        log_s = tmp / "log_bs.json"
        out_s = work / "hello.s"
        res_s = self.x(
            ["build", str(HELLO), "-S", "--cc", probe_cc(log_s), "-o", str(out_s)],
            cwd=work,
            env=self.base_env,
        )
        expect_eq(res_s.returncode, 0, f"build -S exit: {res_s.stderr[:300]!r}")
        expect_eq(res_s.stdout, "", "build -S stdout")
        args_s = probe_log_args(log_s)
        require("-S" in args_s and "-c" not in args_s,
                f"build -S flags wrong: {args_s!r}")
        require("-lm" not in args_s and "-lws2_32" not in args_s,
                f"build -S must not link: {args_s!r}")
        expect_eq(flag_value(args_s, "-o"), str(out_s), "build -S output path")
        require(out_s.is_file(), "build -S output file missing")

        log_s2 = tmp / "log_bs_alias.json"
        out_s2 = work / "hello2.s"
        res_s2 = self.x(
            ["build", str(HELLO), "--emit-asm", "--cc", probe_cc(log_s2),
             "-o", str(out_s2)],
            cwd=work,
            env=self.base_env,
        )
        expect_eq(res_s2.returncode, 0,
                  f"build --emit-asm exit: {res_s2.stderr[:300]!r}")
        args_s2 = probe_log_args(log_s2)
        require("-S" in args_s2, f"--emit-asm missing -S: {args_s2!r}")

        emit_conflict = self.x(
            ["build", str(HELLO), "-c", "--emit", "c", "-o",
             str(work / "conflict.c")],
            cwd=work,
            env=self.base_env,
        )
        expect_eq(emit_conflict.returncode, 2, "-c with --emit c exit")
        require("x build:" in emit_conflict.stderr
                and "cannot combine" in emit_conflict.stderr,
                f"-c --emit c stderr: {emit_conflict.stderr[:200]!r}")
        require(not (work / "conflict.c").exists(),
                "-c --emit c must not write output")

        mode_conflict = self.x(
            ["build", str(HELLO), "-c", "-S", "-o", str(work / "both")],
            cwd=work,
            env=self.base_env,
        )
        expect_eq(mode_conflict.returncode, 2, "-c -S conflict exit")
        require("cannot combine -c/--compile-only with -S/--emit-asm"
                in mode_conflict.stderr,
                f"-c -S conflict stderr: {mode_conflict.stderr[:200]!r}")
        require(not (work / "both").exists(), "-c -S conflict must not write")

        real_c = work / "real_hello.o"
        real = self.x(
            ["build", str(HELLO), "-c", "-o", str(real_c)],
            cwd=work,
            env=self.base_env,
        )
        expect_eq(real.returncode, 0,
                  f"real build -c exit: {real.stderr[:300]!r}")
        require(real_c.is_file() and real_c.stat().st_size > 0,
                "real build -c object missing or empty")

        real_s = work / "real_hello.s"
        real_asm = self.x(
            ["build", str(HELLO), "-S", "-o", str(real_s)],
            cwd=work,
            env=self.base_env,
        )
        expect_eq(real_asm.returncode, 0,
                  f"real build -S exit: {real_asm.stderr[:300]!r}")
        require(real_s.is_file() and real_s.stat().st_size > 0,
                "real build -S assembly missing or empty")

    # ---- build dry-run / command printing / verbose / force rebuild --------
    def check_build_dry_run_and_print(self, tmp: pathlib.Path) -> None:
        work = tmp / "build_trace"
        work.mkdir()

        log = tmp / "log_dry.json"
        out = work / "dry_out"
        res = self.x(
            ["build", str(HELLO), "-n", "--cc", probe_cc(log), "-o", str(out)],
            cwd=work,
            env=self.base_env,
        )
        expect_eq(res.returncode, 0, f"build -n exit: {res.stderr[:300]!r}")
        expect_eq(res.stderr, "", "build -n stderr")
        lines = res.stdout.splitlines()
        expect_eq(len(lines), 1, "build -n line count")
        cmd = lines[0]
        require("-std=c23" in cmd and "-O3" in cmd,
                f"build -n command missing flags: {cmd!r}")
        require("-o" in cmd and expected_exe_name("dry_out") in cmd,
                f"build -n command missing output: {cmd!r}")
        require(not log.exists(), "build -n must not invoke the C compiler")
        require(not (work / expected_exe_name("dry_out")).exists(),
                "build -n must not create the executable")

        log2 = tmp / "log_dry_json.json"
        out2 = work / "dry_obj.o"
        res2 = self.x(
            ["build", str(HELLO), "--dry-run", "-c", "--json", "--cc",
             probe_cc(log2), "-o", str(out2)],
            cwd=work,
            env=self.base_env,
        )
        expect_eq(res2.returncode, 0,
                  f"build --dry-run --json exit: {res2.stderr[:300]!r}")
        parsed = json.loads(res2.stdout)
        expect_eq(list(parsed.keys()), ["ok", "commands"],
                  "build dry-run json keys")
        expect_eq(parsed["ok"], True, "build dry-run json ok")
        expect_eq(len(parsed["commands"]), 1, "build dry-run json command count")
        require("-c" in parsed["commands"][0]
                and "-std=c23" in parsed["commands"][0],
                f"build dry-run json command: {parsed['commands'][0]!r}")
        require(not log2.exists() and not out2.exists(),
                "build --dry-run --json must not invoke cc or write output")

        log3 = tmp / "log_dry_bad.json"
        bad = self.x(
            ["build", str(BAD_PARSE), "-n", "--cc", probe_cc(log3)],
            cwd=work,
            env=self.base_env,
        )
        expect_eq(bad.returncode, 1, "build -n parse error exit")
        require("expected keyword `then`" in bad.stderr,
                f"build -n parse error stderr: {bad.stderr[:200]!r}")
        require(not log3.exists(), "build -n parse error must not invoke cc")

        emit_conflict = self.x(
            ["build", str(HELLO), "-n", "--emit", "c", "-o",
             str(work / "never.c")],
            cwd=work,
            env=self.base_env,
        )
        expect_eq(emit_conflict.returncode, 2, "-n with --emit c exit")
        require("dry-run" in emit_conflict.stderr
                and "requires building" in emit_conflict.stderr,
                f"-n --emit c stderr: {emit_conflict.stderr[:200]!r}")
        require(not (work / "never.c").exists(),
                "-n --emit c must not write output")

        xir_path = work / "dry_side.xir"
        log_side = tmp / "log_dry_side.json"
        res_side = self.x(
            ["build", str(HELLO), "-n", "--emit-xir", str(xir_path), "--cc",
             probe_cc(log_side), "-o", str(work / "dry_side")],
            cwd=work,
            env=self.base_env,
        )
        expect_eq(res_side.returncode, 0,
                  f"build -n --emit-xir exit: {res_side.stderr[:300]!r}")
        require(not xir_path.exists(), "-n must not write --emit-xir output")
        require(not log_side.exists(), "-n --emit-xir must not invoke cc")

        log4 = tmp / "log_x.json"
        out4 = work / "x_out"
        res_x = self.x(
            ["build", str(HELLO), "-x", "--cc", probe_cc(log4),
             "-o", str(out4)],
            cwd=work,
            env=self.base_env,
        )
        expect_eq(res_x.returncode, 0, f"build -x exit: {res_x.stderr[:300]!r}")
        expect_eq(res_x.stderr, "", "build -x stderr")
        xlines = res_x.stdout.splitlines()
        expect_eq(len(xlines), 1, "build -x line count")
        require("-std=c23" in xlines[0] and "-o" in xlines[0],
                f"build -x command line: {xlines[0]!r}")
        args_x = probe_log_args(log4)
        require("-std=c23" in args_x, "build -x must still invoke the C compiler")

        log5 = tmp / "log_x_json.json"
        out5 = work / "x_json_out"
        res_xj = self.x(
            ["build", str(HELLO), "-x", "--json", "--cc", probe_cc(log5),
             "-o", str(out5)],
            cwd=work,
            env=self.base_env,
        )
        expect_eq(res_xj.returncode, 0,
                  f"build -x --json exit: {res_xj.stderr[:300]!r}")
        parsed_xj = json.loads(res_xj.stdout)
        expect_eq(list(parsed_xj.keys()), ["ok", "commands"],
                  "build -x json keys")
        expect_eq(len(parsed_xj["commands"]), 1, "build -x json command count")
        probe_log_args(log5)

        log6 = tmp / "log_v.json"
        out6 = work / "v_out"
        res_v = self.x(
            ["build", str(HELLO), "-v", "--cc", probe_cc(log6),
             "-o", str(out6)],
            cwd=work,
            env=self.base_env,
        )
        expect_eq(res_v.returncode, 0, f"build -v exit: {res_v.stderr[:300]!r}")
        expect_eq(res_v.stderr, "", "build -v stderr")
        require(res_v.stdout.startswith(f"compile {HELLO}: "),
                f"build -v stdout: {res_v.stdout[:200]!r}")
        require("-std=c23" in res_v.stdout, "build -v missing command")
        probe_log_args(log6)

        log7 = tmp / "log_verbose.json"
        out7 = work / "verbose_out"
        res_verbose = self.x(
            ["build", str(HELLO), "--verbose", "--cc", probe_cc(log7),
             "-o", str(out7)],
            cwd=work,
            env=self.base_env,
        )
        expect_eq(res_verbose.returncode, 0,
                  f"build --verbose exit: {res_verbose.stderr[:300]!r}")
        require(res_verbose.stdout.startswith(f"compile {HELLO}: "),
                f"build --verbose stdout: {res_verbose.stdout[:200]!r}")
        probe_log_args(log7)

        log8 = tmp / "log_a.json"
        out8 = work / "a_out"
        stale = work / expected_exe_name("a_out")
        stale.write_bytes(b"stale")
        res_a = self.x(
            ["build", str(HELLO), "-a", "--cc", probe_cc(log8),
             "-o", str(out8)],
            cwd=work,
            env=self.base_env,
        )
        expect_eq(res_a.returncode, 0, f"build -a exit: {res_a.stderr[:300]!r}")
        probe_log_args(log8)
        require(stale.exists(), "build -a output missing")

    # ---- -I module search path --------------------------------------------
    def check_include_search_path(self, tmp: pathlib.Path) -> None:
        work = tmp / "include_path"
        inc = work / "inc"
        inc.mkdir(parents=True)
        (inc / "extmod.x").write_text(
            "module extmod\n\nfunction extmod_value() -> integer {\n"
            "    return 7\n}\n",
            encoding="utf-8",
            newline="\n",
        )
        src = work / "uses_extmod.x"
        source = "import extmod\n\nfunction main() {\n    print(extmod.value())\n}\n"
        src.write_text(source, encoding="utf-8", newline="\n")

        no_inc = self.x(
            ["build", str(src), "-o", str(work / "no_inc")],
            cwd=work,
            env=self.base_env,
        )
        expect_eq(no_inc.returncode, 1, "build without -I exit")
        require("unknown module `extmod`" in no_inc.stderr,
                f"build without -I stderr: {no_inc.stderr[:200]!r}")

        log = tmp / "log_inc.json"
        built = self.x(
            ["build", str(src), "-I", str(inc), "--cc", probe_cc(log),
             "-o", str(work / "inc_out")],
            cwd=work,
            env=self.base_env,
        )
        expect_eq(built.returncode, 0, f"build -I exit: {built.stderr[:300]!r}")
        expect_eq(built.stderr, "", "build -I stderr")
        probe_log_args(log)

        log_att = tmp / "log_inc_attached.json"
        built_att = self.x(
            ["build", str(src), f"-I{inc}", "--cc", probe_cc(log_att),
             "-o", str(work / "inc_out2")],
            cwd=work,
            env=self.base_env,
        )
        expect_eq(built_att.returncode, 0,
                  f"build attached -I exit: {built_att.stderr[:300]!r}")
        probe_log_args(log_att)

        checked = self.x(["check", str(src), "-I", str(inc)], cwd=work,
                         env=self.base_env)
        expect_eq(checked.returncode, 0,
                  f"check -I exit: {checked.stderr[:300]!r}")
        expect_eq(checked.stdout, "", "check -I stdout")
        expect_eq(checked.stderr, "", "check -I stderr")

        checked_no = self.x(["check", str(src)], cwd=work, env=self.base_env)
        expect_eq(checked_no.returncode, 1, "check without -I exit")
        require("unknown module `extmod`" in checked_no.stderr,
                f"check without -I stderr: {checked_no.stderr[:200]!r}")

        ran = self.x(["run", str(src), "-I", str(inc)], cwd=work,
                     env=self.base_env, timeout=300)
        expect_eq(ran.returncode, 0, f"run -I exit: {ran.stderr[:300]!r}")
        expect_eq(ran.stdout, "7\n", "run -I stdout")
        expect_eq(ran.stderr, "", "run -I stderr")

        tfile = work / "uses_extmod_test.x"
        tfile.write_text(source, encoding="utf-8", newline="\n")
        tested = self.x(["test", str(tfile), "-I", str(inc)], cwd=work,
                        env=self.base_env, timeout=300)
        expect_eq(tested.returncode, 0, f"test -I exit: {tested.stderr[:300]!r}")
        require("ok 1  failed 0" in tested.stdout,
                f"test -I stdout: {tested.stdout[:200]!r}")

        missing_i = self.x(["build", str(src), "-I"], cwd=work,
                           env=self.base_env)
        expect_eq(missing_i.returncode, 2, "build -I missing value exit")
        require("option `-I` requires a value" in missing_i.stderr,
                f"build -I missing value stderr: {missing_i.stderr[:200]!r}")
        test_missing_i = self.x(["test", str(tfile), "-I"], cwd=work,
                                env=self.base_env)
        expect_eq(test_missing_i.returncode, 2, "test -I missing value exit")
        require("option `-I` requires a value" in test_missing_i.stderr,
                f"test -I missing value stderr: {test_missing_i.stderr[:200]!r}")

        nonexistent = work / "missing_inc"
        for args in (
            ["build", str(src), "-I", str(nonexistent)],
            ["check", str(src), "-I", str(nonexistent)],
            ["run", str(src), "-I", str(nonexistent)],
            ["test", str(tfile), "-I", str(nonexistent)],
        ):
            bad = self.x(args, cwd=work, env=self.base_env)
            expect_eq(bad.returncode, 2, f"bad -I exit for {args!r}")
            expect_eq(bad.stdout, "", f"bad -I stdout for {args!r}")
            require("include directory" in bad.stderr
                    and str(nonexistent) in bad.stderr,
                    f"bad -I stderr for {args!r}: {bad.stderr[:200]!r}")

    # ---- run -x / -v command printing -------------------------------------
    def check_run_verbose(self, tmp: pathlib.Path) -> None:
        work = tmp / "run_verbose"
        work.mkdir()
        res_x = self.x(["run", str(HELLO), "-x"], cwd=work,
                       env=self.base_env, timeout=300)
        expect_eq(res_x.returncode, 0, f"run -x exit: {res_x.stderr[:300]!r}")
        expect_eq(res_x.stderr, "", "run -x stderr")
        lines = res_x.stdout.splitlines()
        require(len(lines) >= 2, f"run -x output: {res_x.stdout[:200]!r}")
        require("-std=c23" in lines[0] and "-o" in lines[0],
                f"run -x command line: {lines[0]!r}")
        require(lines[-1] == "hello, X!", f"run -x program output: {lines!r}")

        res_v = self.x(["run", str(HELLO), "-v"], cwd=work,
                       env=self.base_env, timeout=300)
        expect_eq(res_v.returncode, 0, f"run -v exit: {res_v.stderr[:300]!r}")
        expect_eq(res_v.stderr, "", "run -v stderr")
        require(res_v.stdout.startswith(f"compile {HELLO}: "),
                f"run -v stdout: {res_v.stdout[:200]!r}")
        require("hello, X!" in res_v.stdout, "run -v missing program output")

        res_verbose = self.x(["run", str(HELLO), "--verbose"], cwd=work,
                             env=self.base_env, timeout=300)
        expect_eq(res_verbose.returncode, 0,
                  f"run --verbose exit: {res_verbose.stderr[:300]!r}")
        require(res_verbose.stdout.startswith(f"compile {HELLO}: "),
                f"run --verbose stdout: {res_verbose.stdout[:200]!r}")

    # ---- build C compiler pass-through flags -------------------------------
    def check_build_c_passthrough(self, tmp: pathlib.Path) -> None:
        work = tmp / "build_c_pass"
        work.mkdir()
        libdir = work / "libdir"
        sysinc = work / "sysinc"
        libdir.mkdir()
        sysinc.mkdir()
        inc_file = work / "pre_include.h"
        inc_file.write_text("/* pre-include */\n", encoding="utf-8", newline="\n")
        macros_file = work / "pre_macros.h"
        macros_file.write_text("/* pre-macros */\n", encoding="utf-8", newline="\n")
        quoteinc = work / "quoteinc"
        afterinc = work / "afterinc"
        sysafter = work / "sysafter"
        sysroot = work / "sysroot"
        for directory in (quoteinc, afterinc, sysafter, sysroot):
            directory.mkdir()

        log = tmp / "log_c_pass_build.json"
        res = self.x(
            [
                "build", str(HELLO), "--cc", probe_cc(log),
                "-o", str(work / "c_pass_out"),
                "-D", "FOO=1", "-DBAR", "-U", "BAZ",
                "-isystem", str(sysinc),
                "-nostdinc", "-pthread", "-pipe", "-w",
                "-Wp,-DX=1", "-Wa,--fatal-warnings",
                "-Xlinker", "--gc-sections", "-Wl,--as-needed",
                "-L", str(libdir),
                "-include", str(inc_file), "-imacros", str(macros_file),
                "-iquote", str(quoteinc), "-idirafter", str(afterinc),
                "-isystem-after", str(sysafter),
                "-isysroot", str(sysroot),
                "-march=native", "-mtune=generic", "-mcpu=x86-64",
                "-fvisibility=hidden",
                *C_PASSTHROUGH_BOOL_FLAGS,
            ],
            cwd=work,
            env=self.base_env,
        )
        expect_eq(res.returncode, 0, f"build c passthrough exit: {res.stderr[:300]!r}")
        expect_eq(res.stdout, "", "build c passthrough stdout")
        expect_eq(res.stderr, "", "build c passthrough stderr")
        args = probe_log_args(log)
        c_index = next((i for i, a in enumerate(args) if a.endswith(".c")), None)
        require(c_index is not None, f"generated C input missing: {args!r}")
        out_index = args.index("-o") + 1
        compile_pairs = [
            ("-D", "FOO=1"),
            ("-D", "BAR"),
            ("-U", "BAZ"),
            ("-isystem", str(sysinc)),
        ]
        compile_tokens = [
            "-nostdinc", "-pthread", "-pipe", "-w",
            "-Wp,-DX=1", "-Wa,--fatal-warnings",
        ]
        new_pairs = [
            ("-include", str(inc_file)),
            ("-imacros", str(macros_file)),
            ("-iquote", str(quoteinc)),
            ("-idirafter", str(afterinc)),
            ("-isystem-after", str(sysafter)),
            ("-isysroot", str(sysroot)),
        ]
        new_tokens = [
            "-march=native", "-mtune=generic", "-mcpu=x86-64",
            "-fvisibility=hidden",
            *C_PASSTHROUGH_BOOL_FLAGS,
        ]
        compile_indices = [
            args_index_pair(args, flag, value) for flag, value in compile_pairs
        ]
        compile_indices += [args.index(tok) for tok in compile_tokens]
        compile_indices += [
            args_index_pair(args, flag, value) for flag, value in new_pairs
        ]
        compile_indices += [args.index(tok) for tok in new_tokens]
        require(all(i < c_index for i in compile_indices),
                f"compile pass-through flags must precede C input: {args!r}")
        require(compile_indices == sorted(compile_indices),
                f"compile pass-through order not preserved: {args!r}")
        link_indices = [
            args_index_pair(args, "-Xlinker", "--gc-sections"),
            args.index("-Wl,--as-needed"),
            args_index_pair(args, "-L", str(libdir)),
        ]
        require(all(i > out_index for i in link_indices),
                f"link pass-through flags must follow -o output: {args!r}")
        require(all(i < args.index("-lm") for i in link_indices),
                f"link pass-through flags must precede default link libs: {args!r}")
        require(link_indices == sorted(link_indices),
                f"link pass-through order not preserved: {args!r}")

        log_att = tmp / "log_c_pass_build_att.json"
        res_att = self.x(
            [
                "build", str(HELLO), "--cc", probe_cc(log_att),
                "-o", str(work / "c_pass_att_out"),
                "-DATTACHED=1", "-UATED", f"-L{libdir}",
            ],
            cwd=work,
            env=self.base_env,
        )
        expect_eq(res_att.returncode, 0,
                  f"build c passthrough attached exit: {res_att.stderr[:300]!r}")
        args_att = probe_log_args(log_att)
        args_index_pair(args_att, "-D", "ATTACHED=1")
        args_index_pair(args_att, "-U", "ATED")
        args_index_pair(args_att, "-L", str(libdir))

        err_log = tmp / "log_c_pass_build_err.json"
        for bad, needle in c_passthrough_error_cases(work):
            bad_res = self.x(
                ["build", str(HELLO), "--cc", probe_cc(err_log), *bad],
                cwd=work,
                env=self.base_env,
            )
            expect_usage_error(bad_res, "build", needle, f"build bad {bad!r}")
        require(not err_log.exists(),
                "invalid C pass-through flags must not invoke cc")

        real_work = tmp / "build_c_pass_real"
        real_work.mkdir()
        real_out = real_work / "hello_c_pass"
        real_res = self.x(
            ["build", str(HELLO), "-w", "-DHELLO_X=1",
             "-include", str(inc_file), "-imacros", str(macros_file),
             "-iquote", str(quoteinc), "-idirafter", str(afterinc),
             "-fno-common", "-fomit-frame-pointer", "-fvisibility=hidden",
             "-ffunction-sections", "-fdata-sections",
             "-pedantic", "-Qunused-arguments",
             "-isystem", str(sysinc), "-L", str(libdir),
             "-o", str(real_out)],
            cwd=real_work,
            env=self.base_env,
            timeout=300,
        )
        expect_eq(real_res.returncode, 0,
                  f"real build c passthrough exit: {real_res.stderr[:400]!r}")
        exe = pathlib.Path(str(real_out) + exe_suffix())
        require(exe.is_file(), f"real build c passthrough exe missing: {exe}")
        run = subprocess.run(
            [str(exe)],
            cwd=str(real_work),
            stdin=subprocess.DEVNULL,
            stdout=subprocess.PIPE,
            stderr=subprocess.PIPE,
            text=True,
            encoding="utf-8",
            errors="replace",
            timeout=60,
        )
        expect_eq(norm(run.stdout), "hello, X!\n",
                  "real build c passthrough output")

        help_res = self.x(["build", "--help"], env=self.base_env)
        expect_eq(help_res.returncode, 0, "build --help c pass exit")
        for needle in (
            "-C <dir>", "-D <macro>", "-U <macro>", "-isystem <dir>",
            "-include <file>", "-imacros <file>", "-iquote <dir>",
            "-idirafter <dir>", "-isystem-after <dir>", "-isysroot <dir>",
            "-march=<value>", "-mtune=<value>", "-mcpu=<value>",
            "-fvisibility=<value>",
            "-L <dir>", "-Xlinker <arg>", "-Wl,<arg>", "-Wa,<arg>",
            "-Wp,<arg>", "-nostdinc", "-pthread", "-pipe", "-w",
            *C_PASSTHROUGH_BOOL_FLAGS,
        ):
            require(needle in help_res.stdout,
                    f"build --help missing {needle!r}")

    # ---- run C compiler pass-through flags ---------------------------------
    def check_run_c_passthrough(self, tmp: pathlib.Path) -> None:
        work = tmp / "run_c_pass"
        work.mkdir()
        libdir = work / "libdir"
        sysinc = work / "sysinc"
        libdir.mkdir()
        sysinc.mkdir()
        inc_file = work / "pre_include.h"
        inc_file.write_text("/* pre-include */\n", encoding="utf-8", newline="\n")
        macros_file = work / "pre_macros.h"
        macros_file.write_text("/* pre-macros */\n", encoding="utf-8", newline="\n")
        quoteinc = work / "quoteinc"
        afterinc = work / "afterinc"
        sysafter = work / "sysafter"
        sysroot = work / "sysroot"
        for directory in (quoteinc, afterinc, sysafter, sysroot):
            directory.mkdir()

        wrapper = tmp / "cc_logging_wrapper.py"
        wrapper_lines = [
            "import json, os, pathlib, subprocess, sys, tempfile",
            "",
            "log = pathlib.Path(sys.argv[1])",
            "args = sys.argv[2:]",
            "log.write_text(json.dumps(args), encoding=\"utf-8\")",
            "out = args[args.index(\"-o\") + 1] if \"-o\" in args else \"a.out\"",
            "with tempfile.TemporaryDirectory() as td:",
            "    src = pathlib.Path(td) / \"trivial.c\"",
            "    src.write_text(\"int main(void) { return 0; }\\n\", encoding=\"utf-8\")",
            "    cc = [\"zig\", \"cc\"] if os.name == \"nt\" else [\"cc\"]",
            "    sys.exit(subprocess.call(cc + [str(src), \"-o\", out]))",
        ]
        self.write(wrapper, "\n".join(wrapper_lines) + "\n")

        log = tmp / "log_c_pass_run.json"
        display = [str(sys.executable), str(wrapper), str(log)]
        if any(" " in item for item in display):
            raise TestFailure(
                "logging compiler path contains spaces; --cc word splitting does not quote"
            )
        cc_cmd = " ".join(display)
        res = self.x(
            [
                "run", str(HELLO), "--cc", cc_cmd,
                "-D", "FOO=1", "-DBAR", "-U", "BAZ",
                "-isystem", str(sysinc),
                "-nostdinc", "-pthread", "-pipe", "-w",
                "-Wp,-DX=1", "-Wa,--fatal-warnings",
                "-Xlinker", "--gc-sections", "-Wl,--as-needed",
                "-L", str(libdir),
                "-include", str(inc_file), "-imacros", str(macros_file),
                "-iquote", str(quoteinc), "-idirafter", str(afterinc),
                "-isystem-after", str(sysafter),
                "-isysroot", str(sysroot),
                "-march=native", "-mtune=generic", "-mcpu=x86-64",
                "-fvisibility=hidden",
                *C_PASSTHROUGH_BOOL_FLAGS,
            ],
            cwd=work,
            env=self.base_env,
            timeout=300,
        )
        expect_eq(res.returncode, 0, f"run c passthrough exit: {res.stderr[:300]!r}")
        expect_eq(res.stdout, "", "run c passthrough stdout")
        expect_eq(res.stderr, "", "run c passthrough stderr")
        args = probe_log_args(log)
        c_index = next((i for i, a in enumerate(args) if a.endswith(".c")), None)
        require(c_index is not None, f"generated C input missing: {args!r}")
        out_index = args.index("-o") + 1
        compile_pairs = [
            ("-D", "FOO=1"),
            ("-D", "BAR"),
            ("-U", "BAZ"),
            ("-isystem", str(sysinc)),
        ]
        compile_tokens = [
            "-nostdinc", "-pthread", "-pipe", "-w",
            "-Wp,-DX=1", "-Wa,--fatal-warnings",
        ]
        new_pairs = [
            ("-include", str(inc_file)),
            ("-imacros", str(macros_file)),
            ("-iquote", str(quoteinc)),
            ("-idirafter", str(afterinc)),
            ("-isystem-after", str(sysafter)),
            ("-isysroot", str(sysroot)),
        ]
        new_tokens = [
            "-march=native", "-mtune=generic", "-mcpu=x86-64",
            "-fvisibility=hidden",
            *C_PASSTHROUGH_BOOL_FLAGS,
        ]
        compile_indices = [
            args_index_pair(args, flag, value) for flag, value in compile_pairs
        ]
        compile_indices += [args.index(tok) for tok in compile_tokens]
        compile_indices += [
            args_index_pair(args, flag, value) for flag, value in new_pairs
        ]
        compile_indices += [args.index(tok) for tok in new_tokens]
        require(all(i < c_index for i in compile_indices),
                f"run compile pass-through flags must precede C input: {args!r}")
        require(compile_indices == sorted(compile_indices),
                f"run compile pass-through order not preserved: {args!r}")
        link_indices = [
            args_index_pair(args, "-Xlinker", "--gc-sections"),
            args.index("-Wl,--as-needed"),
            args_index_pair(args, "-L", str(libdir)),
        ]
        require(all(i > out_index for i in link_indices),
                f"run link pass-through flags must follow -o output: {args!r}")
        require(all(i < args.index("-lm") for i in link_indices),
                f"run link pass-through flags must precede default link libs: {args!r}")
        require(link_indices == sorted(link_indices),
                f"run link pass-through order not preserved: {args!r}")

        err_log = tmp / "log_c_pass_run_err.json"
        err_display = [str(sys.executable), str(wrapper), str(err_log)]
        if any(" " in item for item in err_display):
            raise TestFailure(
                "logging compiler path contains spaces; --cc word splitting does not quote"
            )
        err_cc = " ".join(err_display)
        for bad, needle in c_passthrough_error_cases(work):
            bad_res = self.x(
                ["run", str(HELLO), "--cc", err_cc, *bad],
                cwd=work,
                env=self.base_env,
            )
            expect_usage_error(bad_res, "run", needle, f"run bad {bad!r}")
        require(not err_log.exists(),
                "invalid run C pass-through flags must not invoke cc")

        real_res = self.x(
            ["run", str(HELLO), "-w", "-DHELLO_X=1",
             "-include", str(inc_file), "-imacros", str(macros_file),
             "-iquote", str(quoteinc), "-idirafter", str(afterinc),
             "-fno-common", "-fomit-frame-pointer", "-fvisibility=hidden",
             "-ffunction-sections", "-fdata-sections",
             "-pedantic", "-Qunused-arguments",
             "-isystem", str(sysinc), "-L", str(libdir)],
            cwd=work,
            env=self.base_env,
            timeout=300,
        )
        expect_eq(real_res.returncode, 0,
                  f"real run c passthrough exit: {real_res.stderr[:400]!r}")
        expect_eq(real_res.stdout, "hello, X!\n", "real run c passthrough stdout")
        expect_eq(real_res.stderr, "", "real run c passthrough stderr")

        help_res = self.x(["run", "--help"], env=self.base_env)
        expect_eq(help_res.returncode, 0, "run --help c pass exit")
        for needle in (
            "-C <dir>", "-D <macro>", "-U <macro>", "-isystem <dir>",
            "-include <file>", "-imacros <file>", "-iquote <dir>",
            "-idirafter <dir>", "-isystem-after <dir>", "-isysroot <dir>",
            "-march=<value>", "-mtune=<value>", "-mcpu=<value>",
            "-fvisibility=<value>",
            "-L <dir>", "-Xlinker <arg>", "-Wl,<arg>", "-Wa,<arg>",
            "-Wp,<arg>", "-nostdinc", "-pthread", "-pipe", "-w",
            *C_PASSTHROUGH_BOOL_FLAGS,
        ):
            require(needle in help_res.stdout,
                    f"run --help missing {needle!r}")

    # ---- -C working directory change ---------------------------------------
    def check_build_chdir(self, tmp: pathlib.Path) -> None:
        work = tmp / "build_C"
        work.mkdir()
        sub = work / "sub"
        sub.mkdir()
        self.write(sub / "main.x",
                   'function main() {\n    print("hello, X!")\n}\n')
        self.write(sub / "x.mod", "module sub\n\nx 0.1.0\n")

        log = tmp / "log_build_C.json"
        res = self.x(
            ["build", "-C", "sub", "main.x", "--cc", probe_cc(log),
             "-o", "out"],
            cwd=work,
            env=self.base_env,
        )
        expect_eq(res.returncode, 0, f"build -C exit: {res.stderr[:300]!r}")
        expect_eq(res.stdout, "", "build -C stdout")
        expect_eq(res.stderr, "", "build -C stderr")
        args = probe_log_args(log)
        expect_eq(pathlib.Path(flag_value(args, "-o")).name,
                  expected_exe_name("out"), "build -C -o basename")
        out_in_sub = sub / expected_exe_name("out")
        require(out_in_sub.is_file(), f"build -C output missing: {out_in_sub}")
        require(not (work / expected_exe_name("out")).exists(),
                "build -C output must be relative to the -C directory")

        log_v = tmp / "log_build_C_verbose.json"
        res_v = self.x(
            ["build", "-v", "-C", "sub", "main.x", "--cc", probe_cc(log_v),
             "-o", "out_v"],
            cwd=work,
            env=self.base_env,
        )
        expect_eq(res_v.returncode, 0, f"build -v -C exit: {res_v.stderr[:300]!r}")
        require(res_v.stdout.startswith("compile main.x: "),
                f"build -v -C stdout: {res_v.stdout[:200]!r}")
        require((sub / expected_exe_name("out_v")).is_file(),
                "build -v -C output missing")

        res_p = self.x(["build", "-C", "sub", "--emit", "xir", "."],
                       cwd=work, env=self.base_env)
        expect_eq(res_p.returncode, 0,
                  f"build -C pattern exit: {res_p.stderr[:300]!r}")
        require((sub / "main.xir").is_file(),
                "build -C pattern output missing in sub")
        require(not (work / "main.xir").exists(),
                "build -C pattern wrote outside sub")

        not_dir = work / "not_a_dir"
        not_dir.write_text("x\n", encoding="utf-8", newline="\n")
        err_log = tmp / "log_build_C_err.json"
        cases = [
            (["-C"], "option `-C` requires a value"),
            (["-C", "", "main.x"], "option `-C` requires a non-empty directory"),
            (["-C", "missing_dir", "main.x"],
             "working directory `missing_dir` does not exist or is not a directory"),
            (["-C", "not_a_dir", "main.x"],
             "working directory `not_a_dir` does not exist or is not a directory"),
            (["-C", "sub", "-C", "sub", "main.x"],
             "option `-C` may only be specified once"),
            (["-o", "out", "-C", "sub", "main.x"],
             "option `-C` must be the first option"),
            (["main.x", "-C", "sub"],
             "option `-C` must be the first option"),
            (["-D", "FOO", "-C", "sub", "main.x"],
             "option `-C` must be the first option"),
        ]
        for tail, needle in cases:
            bad_args = ["build", *tail]
            if tail != ["-C"]:
                bad_args += ["--cc", probe_cc(err_log)]
            bad_res = self.x(bad_args, cwd=work, env=self.base_env)
            expect_usage_error(bad_res, "build", needle, f"build -C bad {tail!r}")
        require(not err_log.exists(), "build -C errors must not invoke cc")

    def check_run_chdir(self, tmp: pathlib.Path) -> None:
        work = tmp / "run_C"
        work.mkdir()
        sub = work / "sub"
        sub.mkdir()
        self.write(sub / "main.x",
                   'function main() {\n    print("hello, X!")\n}\n')

        res = self.x(["run", "-C", "sub", "main.x"], cwd=work,
                     env=self.base_env, timeout=300)
        expect_eq(res.returncode, 0, f"run -C exit: {res.stderr[:300]!r}")
        expect_eq(res.stdout, "hello, X!\n", "run -C stdout")
        expect_eq(res.stderr, "", "run -C stderr")

        self.write(
            sub / "cwd.x",
            "import os\n\n"
            "function main() {\n"
            "    when os.current_directory() is {\n"
            "        Result.ok(value: directory) => { print(directory) }\n"
            '        Result.error(problem: e) => { print("error") }\n'
            "    }\n"
            "}\n",
        )
        cwd_res = self.x(["run", "-C", "sub", "cwd.x"], cwd=work,
                         env=self.base_env, timeout=300)
        expect_eq(cwd_res.returncode, 0,
                  f"run -C cwd exit: {cwd_res.stderr[:300]!r}")
        expect_eq(cwd_res.stderr, "", "run -C cwd stderr")
        got_cwd = os.path.normcase(str(pathlib.Path(cwd_res.stdout.strip()).resolve()))
        want_cwd = os.path.normcase(str(sub.resolve()))
        expect_eq(got_cwd, want_cwd, "run -C program working directory")

        not_dir = work / "not_a_dir"
        not_dir.write_text("x\n", encoding="utf-8", newline="\n")
        cases = [
            (["-C"], "option `-C` requires a value"),
            (["-C", "", "main.x"], "option `-C` requires a non-empty directory"),
            (["-C", "missing_dir", "main.x"],
             "working directory `missing_dir` does not exist or is not a directory"),
            (["-C", "not_a_dir", "main.x"],
             "working directory `not_a_dir` does not exist or is not a directory"),
            (["-C", "sub", "-C", "sub", "main.x"],
             "option `-C` may only be specified once"),
            (["-D", "FOO", "-C", "sub", "main.x"],
             "option `-C` must be the first option"),
            (["main.x", "-C", "sub"],
             "option `-C` must be the first option"),
        ]
        for tail, needle in cases:
            bad_res = self.x(["run", *tail], cwd=work, env=self.base_env)
            expect_usage_error(bad_res, "run", needle, f"run -C bad {tail!r}")

    # ---- vet -C working directory change -----------------------------------
    def check_vet_chdir(self, tmp: pathlib.Path) -> None:
        work = tmp / "vet_C"
        work.mkdir()
        sub = work / "sub"
        sub.mkdir()
        self.write(sub / "clean.x", VET_CLEAN.read_text(encoding="utf-8"))
        self.write(sub / "warn.x", VET_WARN.read_text(encoding="utf-8"))
        self.write(sub / "x.mod", "module sub\n\nx 0.1.0\n")

        clean = self.x(["vet", "-C", "sub", "clean.x"], cwd=work,
                       env=self.base_env)
        expect_eq(clean.returncode, 0,
                  f"vet -C clean exit: {clean.stderr[:200]!r}")
        expect_eq(clean.stdout, "", "vet -C clean stdout")
        expect_eq(clean.stderr, "", "vet -C clean stderr")

        warn = self.x(["vet", "-C", "sub", "warn.x"], cwd=work,
                      env=self.base_env)
        expect_eq(warn.returncode, 1, "vet -C warn exit")
        expect_eq(warn.stdout, "", "vet -C warn stdout")
        warn_lines = warn.stderr.splitlines()
        expect_eq(len(warn_lines), 6, "vet -C warn diagnostic count")
        require(all(line.startswith("warn.x:") for line in warn_lines),
                f"vet -C warn paths: {warn.stderr[:300]!r}")

        # Global -v/--color may precede -C (filtered before vet sees args).
        glob_clean = self.x(
            ["vet", "-v", "--color=never", "-C", "sub", "clean.x"],
            cwd=work,
            env=self.base_env,
        )
        expect_eq(glob_clean.returncode, 0,
                  f"vet -v -C clean exit: {glob_clean.stderr[:200]!r}")
        expect_eq(glob_clean.stdout, "", "vet -v -C clean stdout")
        expect_eq(glob_clean.stderr, "", "vet -v -C clean stderr")

        # Pattern resolution happens after the chdir.
        subclean = work / "subclean"
        subclean.mkdir()
        self.write(subclean / "clean.x", VET_CLEAN.read_text(encoding="utf-8"))
        self.write(subclean / "x.mod", "module subclean\n\nx 0.1.0\n")
        pat = self.x(["vet", "-C", "subclean", "--json", "./..."], cwd=work,
                     env=self.base_env)
        expect_eq(pat.returncode, 0,
                  f"vet -C pattern exit: {pat.stderr[:200]!r}")
        expect_eq(pat.stderr, "", "vet -C pattern stderr")
        expect_eq(pat.stdout, '{"ok":true,"diagnostics":[]}\n',
                  "vet -C pattern json output")

        not_dir = work / "not_a_dir"
        not_dir.write_text("x\n", encoding="utf-8", newline="\n")
        cases = [
            (["-C"], "option `-C` requires a value"),
            (["-C", "", "clean.x"],
             "option `-C` requires a non-empty directory"),
            (["-C", "missing_dir", "clean.x"],
             "working directory `missing_dir` does not exist or is not a directory"),
            (["-C", "not_a_dir", "clean.x"],
             "working directory `not_a_dir` does not exist or is not a directory"),
            (["-C", "sub", "-C", "sub", "clean.x"],
             "option `-C` may only be specified once"),
            (["--json", "-C", "sub", "clean.x"],
             "option `-C` must be the first option"),
            (["clean.x", "-C", "sub"],
             "option `-C` must be the first option"),
        ]
        for tail, needle in cases:
            bad_res = self.x(["vet", *tail], cwd=work, env=self.base_env)
            expect_usage_error(bad_res, "vet", needle, f"vet -C bad {tail!r}")

        help_res = self.x(["vet", "--help"], env=self.base_env)
        expect_eq(help_res.returncode, 0, "vet --help -C exit")
        require("-C <dir>" in help_res.stdout, "vet --help missing -C <dir>")

    # ---- env --json --------------------------------------------------------
    def check_env_json(self) -> None:
        values = self.env_all()
        expected_keys = sorted(ENV_NAMES)
        res = self.x(["env", "--json"], env=self.base_env)
        expect_eq(res.returncode, 0, "env --json exit")
        expect_eq(res.stderr, "", "env --json stderr")
        require(res.stdout.endswith("\n") and len(res.stdout.splitlines()) == 1,
                f"env --json must print one line: {res.stdout!r}")
        parsed = json.loads(res.stdout)
        expect_eq(list(parsed.keys()), expected_keys, "env --json sorted keys")
        for name in ENV_NAMES:
            expect_eq(parsed[name], values[name], f"env --json {name}")

        alias = self.x(["env", "-json"], env=self.base_env)
        expect_eq(alias.returncode, 0, "env -json exit")
        expect_eq(alias.stdout, res.stdout, "env -json alias output")

        subset = self.x(["env", "--json", "XROOT", "XCC"], env=self.base_env)
        expect_eq(subset.returncode, 0, "env --json subset exit")
        parsed_subset = json.loads(subset.stdout)
        expect_eq(list(parsed_subset.keys()), ["XCC", "XROOT"],
                  "env --json subset keys")
        expect_eq(parsed_subset["XROOT"], values["XROOT"], "env json XROOT")
        expect_eq(parsed_subset["XCC"], values["XCC"], "env json XCC")

        unknown = self.x(["env", "--json", "NOT_A_NAME"], env=self.base_env)
        expect_eq(unknown.returncode, 2, "env --json unknown exit")
        expect_eq(unknown.stdout, "", "env --json unknown stdout")
        require("x env: unknown variable `NOT_A_NAME`" in unknown.stderr,
                f"env --json unknown stderr: {unknown.stderr[:200]!r}")

        over = dict(self.base_env)
        over["X_CC"] = "custom cc --flag"
        over["X_CFLAGS"] = "-DA -DB"
        over_res = self.x(["env", "--json"], env=over)
        expect_eq(over_res.returncode, 0, "env --json override exit")
        parsed_over = json.loads(over_res.stdout)
        expect_eq(parsed_over["XCC"], "custom cc --flag",
                  "env --json XCC override")
        expect_eq(parsed_over["XCFLAGS"], "-DA -DB",
                  "env --json XCFLAGS override")

        help_res = self.x(["env", "--help"], env=self.base_env)
        expect_eq(help_res.returncode, 0, "env --help json exit")
        require("--json" in help_res.stdout and "-json" in help_res.stdout,
                "env --help missing json options")

    # ---- test -failfast ----------------------------------------------------
    def check_test_failfast(self) -> None:
        both = self.x(
            ["test", str(FAILING_TEST), str(PASSING_TEST), "--json"],
            env=self.base_env,
            timeout=300,
        )
        expect_eq(both.returncode, 1, "test both exit")
        parsed_both = json.loads(both.stdout)
        expect_eq(
            (parsed_both["total"], parsed_both["passed"], parsed_both["failed"]),
            (2, 1, 1),
            "test both counts",
        )

        fast = self.x(
            ["test", str(FAILING_TEST), str(PASSING_TEST), "-failfast",
             "--json"],
            env=self.base_env,
            timeout=300,
        )
        expect_eq(fast.returncode, 1, "test failfast exit")
        expect_eq(fast.stderr, "", "test failfast stderr")
        parsed = json.loads(fast.stdout)
        expect_eq(list(parsed.keys()),
                  ["ok", "total", "passed", "failed", "tests"],
                  "test failfast json keys")
        expect_eq(
            (parsed["ok"], parsed["total"], parsed["passed"], parsed["failed"]),
            (False, 1, 0, 1),
            "test failfast summary",
        )
        expect_eq([entry["name"] for entry in parsed["tests"]],
                  ["failing_test"], "test failfast executed tests")

        human = self.x(
            ["test", str(FAILING_TEST), str(PASSING_TEST), "-failfast"],
            env=self.base_env,
            timeout=300,
        )
        expect_eq(human.returncode, 1, "test failfast human exit")
        require("failing_test" in human.stdout, "failfast human missing failure")
        require("passing_test" not in human.stdout,
                "failfast must not run tests after the first failure")
        require("ok 0  failed 1" in human.stdout,
                f"failfast human summary: {human.stdout[-120:]!r}")

        ok = self.x(
            ["test", str(PASSING_TEST), str(WITH_OUT_TEST), "-failfast",
             "--json"],
            env=self.base_env,
            timeout=300,
        )
        expect_eq(ok.returncode, 0, "failfast all-pass exit")
        parsed_ok = json.loads(ok.stdout)
        expect_eq(
            (parsed_ok["total"], parsed_ok["passed"], parsed_ok["failed"]),
            (2, 2, 0),
            "failfast all-pass counts",
        )

        listed = self.x(
            ["test", str(FAILING_TEST), str(PASSING_TEST), "-list", "-failfast"],
            env=self.base_env,
        )
        expect_eq(listed.returncode, 0, "failfast list exit")
        expect_eq(len(listed.stdout.splitlines()), 2, "failfast list count")

    # ---- Wave 6: x test -skip / -shuffle / -short / -c -o / -args -exec ----
    def check_test_skip(self, tmp: pathlib.Path) -> None:
        base = TESTS_DIR.as_posix().rstrip("/")
        all_paths = sorted(
            base + "/" + rel
            for rel in (
                "bad_out_test.x",
                "failing_test.x",
                "modname_test.x",
                "nested/sub_test.x",
                "passing_test.x",
                "timeout_test.x",
                "with_out_test.x",
            )
        )

        def listed(args: list[str]) -> list[str]:
            res = self.x(args, env=self.base_env)
            expect_eq(res.returncode, 0, f"test skip list {args!r} exit")
            expect_eq(res.stderr, "", f"test skip list {args!r} stderr")
            return res.stdout.splitlines()

        expect_eq(listed(["test", str(TESTS_DIR), "-list"]), all_paths,
                  "test skip baseline list")
        expect_eq(
            listed(["test", str(TESTS_DIR), "-skip", "passing", "-list"]),
            [p for p in all_paths if "passing_test" not in p],
            "test -skip basename filter",
        )
        expect_eq(
            listed(["test", str(TESTS_DIR), "-skip", "special_module", "-list"]),
            [p for p in all_paths if "modname_test" not in p],
            "test -skip module filter",
        )
        expect_eq(
            listed(["test", str(TESTS_DIR), "-skip", "failing", "-run", "test",
                    "-list"]),
            [p for p in all_paths if "failing_test" not in p],
            "test -skip combined with -run",
        )

        skipped = self.x(
            ["test", str(TESTS_DIR), "-run", "passing", "-skip", "passing",
             "-list"],
            env=self.base_env,
        )
        expect_eq(skipped.returncode, 2, "test -skip all exit")
        expect_eq(skipped.stdout, "", "test -skip all stdout")
        require("all tests skipped by pattern `passing`" in skipped.stderr,
                f"test -skip all stderr: {skipped.stderr[:200]!r}")

        work = tmp / "skip_run"
        self.write(work / "keep_test.x",
                   'function main() {\n    print("keep")\n}\n')
        self.write(work / "drop_test.x", "function main( {\n")
        ran = self.x(["test", str(work), "-skip", "drop"], env=self.base_env,
                     timeout=300)
        expect_eq(ran.returncode, 0,
                  f"test -skip run exit: {ran.stderr[:300]!r}")
        expect_eq(ran.stderr, "", "test -skip run stderr")
        require("ok   " in ran.stdout and "keep_test.x" in ran.stdout,
                f"test -skip run output: {ran.stdout[:300]!r}")
        require("drop_test" not in ran.stdout, "skipped test ran or compiled")
        require("ok 1  failed 0" in ran.stdout, "test -skip run summary")

        unskipped = self.x(["test", str(work)], env=self.base_env, timeout=120)
        expect_eq(unskipped.returncode, 1, "test without -skip exit")
        require("compile error" in unskipped.stdout,
                "broken test should fail to compile without -skip")

        missing = self.x(["test", "-skip"], env=self.base_env)
        expect_eq(missing.returncode, 2, "test -skip missing exit")
        expect_eq(missing.stdout, "", "test -skip missing stdout")
        require("option `-skip` requires a value" in missing.stderr,
                f"test -skip missing stderr: {missing.stderr[:200]!r}")

    def check_test_shuffle(self, tmp: pathlib.Path) -> None:
        work = tmp / "shuffle"
        for name, body in (
            ("a_test", "a"), ("b_test", "b"), ("c_test", "c"),
            ("d_test", "d"), ("e_test", "e"),
        ):
            self.write(work / f"{name}.x",
                       f'function main() {{\n    print("{body}")\n}}\n')
        names = ["a_test", "b_test", "c_test", "d_test", "e_test"]

        def park_miller(items: list[str], seed: int) -> list[str]:
            arr = list(items)
            state = seed % 2147483646 + 1
            for i in range(len(arr) - 1, 0, -1):
                state = (48271 * state) % 2147483647
                j = state % (i + 1)
                arr[i], arr[j] = arr[j], arr[i]
            return arr

        base = work.as_posix().rstrip("/")

        def listed(args: list[str]) -> list[str]:
            res = self.x(args, env=self.base_env)
            expect_eq(res.returncode, 0, f"test shuffle list {args!r} exit")
            expect_eq(res.stderr, "", f"test shuffle list {args!r} stderr")
            return res.stdout.splitlines()

        sorted_paths = [f"{base}/{n}.x" for n in names]
        expect_eq(listed(["test", str(work), "-list"]), sorted_paths,
                  "test shuffle default list")
        expect_eq(listed(["test", str(work), "-list", "-shuffle=off"]),
                  sorted_paths, "test -shuffle off list")
        first = listed(["test", str(work), "-list", "-shuffle=42"])
        expect_eq(first,
                  [f"{base}/{n}.x" for n in park_miller(names, 42)],
                  "test -shuffle=42 list")
        expect_eq(listed(["test", str(work), "-list", "-shuffle=42"]), first,
                  "test -shuffle=42 determinism")
        second = listed(["test", str(work), "-list", "-shuffle", "7"])
        expect_eq(second,
                  [f"{base}/{n}.x" for n in park_miller(names, 7)],
                  "test -shuffle 7 list")
        require(second != first, "different seeds should differ for 5 tests")

        json_res = self.x(
            ["test", str(PASSING_TEST), str(WITH_OUT_TEST), "-shuffle=7",
             "--json"],
            env=self.base_env,
            timeout=300,
        )
        expect_eq(json_res.returncode, 0,
                  f"test shuffle json exit: {json_res.stderr[:300]!r}")
        expect_eq(json_res.stderr, "", "test shuffle json stderr")
        parsed = json.loads(json_res.stdout)
        expect_eq(list(parsed.keys()),
                  ["ok", "total", "passed", "failed", "shuffle_seed", "tests"],
                  "test shuffle json keys")
        expect_eq(parsed["shuffle_seed"], 7, "test shuffle json seed")
        expect_eq(parsed["ok"], True, "test shuffle json ok")
        expect_eq([entry["name"] for entry in parsed["tests"]],
                  park_miller(["passing_test", "with_out_test"], 7),
                  "test shuffle json order")

        human = self.x(
            ["test", str(PASSING_TEST), str(WITH_OUT_TEST), "-shuffle", "on"],
            env=self.base_env,
            timeout=300,
        )
        expect_eq(human.returncode, 0,
                  f"test shuffle human exit: {human.stderr[:300]!r}")
        expect_eq(human.stderr, "", "test shuffle human stderr")
        lines = human.stdout.splitlines()
        require(lines and lines[0].startswith("-test.shuffle "),
                f"test shuffle human seed line: {lines[:1]!r}")
        seed = int(lines[0].split(" ", 1)[1])
        expected_human = park_miller(["passing_test", "with_out_test"], seed)
        ok_lines = [line for line in lines[1:] if line.startswith("ok   ")]
        expect_eq(len(ok_lines), 2, "test shuffle human ok line count")
        for line, expected_name in zip(ok_lines, expected_human):
            require(expected_name in line,
                    f"test shuffle human order: expected {expected_name!r} in {line!r}")
        require(any(line == "ok 2  failed 0" for line in lines),
                "test shuffle human summary")

        bad_cases = [
            (["test", str(PASSING_TEST), "-shuffle"],
             "option `-shuffle` requires a value"),
            (["test", str(PASSING_TEST), "-shuffle=bogus"],
             "invalid shuffle value `bogus`"),
            (["test", str(PASSING_TEST), "-shuffle=-1"],
             "invalid shuffle value `-1`"),
            (["test", str(PASSING_TEST), "-shuffle="],
             "invalid shuffle value ``"),
        ]
        for args, needle in bad_cases:
            bad = self.x(args, env=self.base_env)
            expect_eq(bad.returncode, 2, f"test shuffle invalid {args!r} exit")
            expect_eq(bad.stdout, "", f"test shuffle invalid {args!r} stdout")
            require("x test: " in bad.stderr and needle in bad.stderr,
                    f"test shuffle invalid {args!r} stderr: {bad.stderr[:200]!r}")
            require("Usage:" in bad.stderr,
                    f"test shuffle invalid {args!r} missing usage")

    def check_test_short(self, tmp: pathlib.Path) -> None:
        work = tmp / "short_env"
        on_test = work / "on_test.x"
        off_test = work / "off_test.x"
        self.write(on_test, '''import os

function main() {
    if os.environment_or("X_TEST_SHORT", "unset") != "1" then {
        throw "X_TEST_SHORT missing"
    }
    if os.environment_or("X_TEST_KEEP", "missing") != "kept" then {
        throw "X_TEST_KEEP lost"
    }
    print("short-ok")
}
''')
        self.write(off_test, '''import os

function main() {
    if os.environment_or("X_TEST_SHORT", "unset") != "unset" then {
        throw "X_TEST_SHORT unexpectedly set"
    }
    print("short-off")
}
''')
        keep_env = dict(self.base_env)
        keep_env["X_TEST_KEEP"] = "kept"

        on_ok = self.x(["test", str(on_test), "-short"], env=keep_env,
                       timeout=300)
        expect_eq(on_ok.returncode, 0,
                  f"test -short exit: {on_ok.stderr[:300]!r}")
        expect_eq(on_ok.stderr, "", "test -short stderr")
        require("ok 1  failed 0" in on_ok.stdout, "test -short summary")

        off_ok = self.x(["test", str(off_test)], env=self.base_env,
                        timeout=300)
        expect_eq(off_ok.returncode, 0,
                  f"test without -short exit: {off_ok.stderr[:300]!r}")
        require("ok 1  failed 0" in off_ok.stdout, "test without -short summary")

        on_plain = self.x(["test", str(on_test)], env=keep_env, timeout=300)
        expect_eq(on_plain.returncode, 1, "test -short missing exit")
        expect_eq(on_plain.stderr, "", "test -short missing stderr")
        require("X_TEST_SHORT missing" in on_plain.stdout,
                f"test without -short detail: {on_plain.stdout[:300]!r}")

        off_short = self.x(["test", str(off_test), "-short"],
                           env=self.base_env, timeout=300)
        expect_eq(off_short.returncode, 1, "test -short unexpected exit")
        require("X_TEST_SHORT unexpectedly set" in off_short.stdout,
                f"test -short unexpected detail: {off_short.stdout[:300]!r}")

        over_env = dict(keep_env)
        over_env["X_TEST_SHORT"] = "0"
        override = self.x(["test", str(on_test), "-short"], env=over_env,
                          timeout=300)
        expect_eq(override.returncode, 0,
                  f"test -short override exit: {override.stderr[:300]!r}")
        require("ok 1  failed 0" in override.stdout,
                "test -short override summary")

    def check_test_compile_only(self, tmp: pathlib.Path) -> None:
        work = tmp / "compile_only"
        work.mkdir()
        pass_file = work / "pass_test.x"
        self.write(pass_file, 'function main() {\n    print("compiled-ok")\n}\n')

        default_out = exe_output_path(work / "pass_test.test")
        res = self.x(["test", "pass_test.x", "-c"], cwd=work,
                     env=self.base_env, timeout=300)
        expect_eq(res.returncode, 0, f"test -c default exit: {res.stderr[:300]!r}")
        expect_eq(res.stderr, "", "test -c default stderr")
        require("ok   pass_test.x -> pass_test.test" in res.stdout,
                f"test -c default output: {res.stdout[:300]!r}")
        require("ok 1  failed 0" in res.stdout, "test -c default summary")
        require(default_out.is_file(), f"test -c default missing: {default_out}")
        run_default = subprocess.run(
            [str(default_out)], cwd=str(work), stdin=subprocess.DEVNULL,
            stdout=subprocess.PIPE, stderr=subprocess.PIPE, text=True,
            encoding="utf-8", errors="replace", timeout=60,
        )
        expect_eq(run_default.returncode, 0, "test -c default binary exit")
        expect_eq(norm(run_default.stdout), "compiled-ok\n",
                  "test -c default binary output")

        work_o = tmp / "compile_o"
        work_o.mkdir()
        out_given = work_o / "custom_prog"
        out_actual = exe_output_path(out_given)
        res_o = self.x(
            ["test", str(pass_file), "-c", "-o", str(out_given), "--json"],
            cwd=work_o,
            env=self.base_env,
            timeout=300,
        )
        expect_eq(res_o.returncode, 0, f"test -c -o exit: {res_o.stderr[:300]!r}")
        expect_eq(res_o.stderr, "", "test -c -o stderr")
        parsed = json.loads(res_o.stdout)
        expect_eq(list(parsed.keys()),
                  ["ok", "total", "passed", "failed", "tests"],
                  "test -c -o json keys")
        entry = parsed["tests"][0]
        expect_eq(list(entry.keys()),
                  ["name", "file", "passed", "exit_code", "duration_ms",
                   "message", "output"], "test -c -o entry keys")
        expect_eq(entry["output"], str(out_actual), "test -c -o output field")
        expect_eq(entry["passed"], True, "test -c -o passed")
        require(out_actual.is_file(), f"test -c -o missing: {out_actual}")
        run_o = subprocess.run(
            [str(out_actual)], cwd=str(work_o), stdin=subprocess.DEVNULL,
            stdout=subprocess.PIPE, stderr=subprocess.PIPE, text=True,
            encoding="utf-8", errors="replace", timeout=60,
        )
        expect_eq(run_o.returncode, 0, "test -c -o binary exit")
        expect_eq(norm(run_o.stdout), "compiled-ok\n",
                  "test -c -o binary output")
        require(not (work_o / expected_exe_name("pass_test.test")).exists(),
                "test -c -o wrote default output too")

        work_multi = tmp / "compile_multi"
        src = work_multi / "tests"
        self.write(src / "a_test.x", 'function main() {\n    print("a")\n}\n')
        self.write(src / "b_test.x", 'function main() {\n    print("b")\n}\n')
        self.write(src / "boom_test.x", 'function main() {\n    throw "boom"\n}\n')
        multi = self.x(["test", str(src), "-c"], cwd=work_multi,
                       env=self.base_env, timeout=300)
        expect_eq(multi.returncode, 0,
                  f"test -c multi exit: {multi.stderr[:300]!r}")
        expect_eq(multi.stderr, "", "test -c multi stderr")
        require("ok 3  failed 0" in multi.stdout,
                f"test -c multi summary: {multi.stdout[:400]!r}")
        for stem, expected_out in (("a_test", "a\n"), ("b_test", "b\n")):
            built = work_multi / expected_exe_name(stem + ".test")
            require(built.is_file(), f"test -c multi missing {built}")
            run_b = subprocess.run(
                [str(built)], cwd=str(work_multi), stdin=subprocess.DEVNULL,
                stdout=subprocess.PIPE, stderr=subprocess.PIPE, text=True,
                encoding="utf-8", errors="replace", timeout=60,
            )
            expect_eq(run_b.returncode, 0, f"compiled {stem} binary exit")
            expect_eq(norm(run_b.stdout), expected_out,
                      f"compiled {stem} binary output")
        boom_bin = work_multi / expected_exe_name("boom_test.test")
        require(boom_bin.is_file(), "test -c multi missing boom binary")
        boom_run = subprocess.run(
            [str(boom_bin)], cwd=str(work_multi), stdin=subprocess.DEVNULL,
            stdout=subprocess.PIPE, stderr=subprocess.PIPE, text=True,
            encoding="utf-8", errors="replace", timeout=60,
        )
        require(boom_run.returncode != 0,
                "compiled boom binary should fail when executed")

        work_fail = tmp / "compile_fail"
        work_fail.mkdir()
        broken = work_fail / "broken_test.x"
        self.write(broken, "function main( {\n")
        fail_res = self.x(["test", str(broken), "-c"], cwd=work_fail,
                          env=self.base_env, timeout=120)
        expect_eq(fail_res.returncode, 1, "test -c compile error exit")
        expect_eq(fail_res.stderr, "", "test -c compile error stderr")
        require(fail_res.stdout.startswith("FAIL "),
                "test -c compile error missing FAIL")
        require("compile error" in fail_res.stdout,
                "test -c compile error detail missing")
        require("ok 0  failed 1" in fail_res.stdout,
                "test -c compile error summary")
        require(not (work_fail / expected_exe_name("broken_test.test")).exists(),
                "test -c compile error wrote output")

        work_dup = tmp / "compile_dup"
        self.write(work_dup / "a" / "same_test.x",
                   'function main() {\n    print("a")\n}\n')
        self.write(work_dup / "b" / "same_test.x",
                   'function main() {\n    print("b")\n}\n')
        dup = self.x(["test", str(work_dup), "-c"], cwd=work_dup,
                     env=self.base_env, timeout=120)
        expect_eq(dup.returncode, 2, "test -c duplicate output exit")
        expect_eq(dup.stdout, "", "test -c duplicate output stdout")
        require("duplicate default output" in dup.stderr,
                f"test -c duplicate stderr: {dup.stderr[:200]!r}")
        require("Usage:" in dup.stderr, "test -c duplicate missing usage")

        outdir = work_o / "outdir"
        outdir.mkdir()
        bad_cases = [
            (["test", str(pass_file), "-o", str(work_o / "nope")],
             "option `-o` requires `-c`"),
            (["test", str(pass_file), "-c", "-o"],
             "option `-o` requires a value"),
            (["test", str(pass_file), "-c", "-o", str(outdir)],
             "option `-o` requires a file path, not a directory"),
            (["test", str(pass_file), "-c", "-o", ""],
             "option `-o` requires a non-empty path"),
            (["test", str(src), "-c", "-o", str(work_o / "multi_out")],
             "option `-o` requires a single test"),
            (["test", str(pass_file), "-c", "-list"],
             "cannot combine `-c` with `-list`"),
        ]
        for args, needle in bad_cases:
            bad = self.x(args, env=self.base_env, timeout=120)
            expect_eq(bad.returncode, 2, f"test -c invalid {args!r} exit")
            expect_eq(bad.stdout, "", f"test -c invalid {args!r} stdout")
            require("x test: " in bad.stderr and needle in bad.stderr,
                    f"test -c invalid {args!r} stderr: {bad.stderr[:200]!r}")
            require("Usage:" in bad.stderr,
                    f"test -c invalid {args!r} missing usage")
        require(not exe_output_path(work_o / "multi_out").exists(),
                "test -c -o multi wrote output despite error")

    def check_test_outputdir(self, tmp: pathlib.Path) -> None:
        work = tmp / "outputdir"
        work.mkdir()
        pass_file = work / "pass_test.x"
        self.write(pass_file, 'function main() {\n    print("compiled-ok")\n}\n')

        out_c = work / "out_c"
        expected_c = exe_output_path(out_c / "pass_test.test")
        res = self.x(["test", "pass_test.x", "-c", "-outputdir", str(out_c)],
                     cwd=work, env=self.base_env, timeout=300)
        expect_eq(res.returncode, 0,
                  f"test -c -outputdir exit: {res.stderr[:300]!r}")
        expect_eq(res.stderr, "", "test -c -outputdir stderr")
        require(f"ok   pass_test.x -> {expected_c}" in res.stdout,
                f"test -c -outputdir output: {res.stdout[:300]!r}")
        require("ok 1  failed 0" in res.stdout, "test -c -outputdir summary")
        require(out_c.is_dir(), f"test -c -outputdir did not create dir {out_c}")
        require(expected_c.is_file(), f"test -c -outputdir missing {expected_c}")
        require(not exe_output_path(work / "pass_test.test").exists(),
                "test -c -outputdir wrote cwd output too")
        run_c = subprocess.run(
            [str(expected_c)], cwd=str(work), stdin=subprocess.DEVNULL,
            stdout=subprocess.PIPE, stderr=subprocess.PIPE, text=True,
            encoding="utf-8", errors="replace", timeout=60,
        )
        expect_eq(run_c.returncode, 0, "test -c -outputdir binary exit")
        expect_eq(norm(run_c.stdout), "compiled-ok\n",
                  "test -c -outputdir binary output")

        out_eq = work / "nested" / "out_eq"
        expected_eq = exe_output_path(out_eq / "pass_test.test")
        res_eq = self.x(
            ["test", "pass_test.x", "-c", f"-outputdir={out_eq}", "--json"],
            cwd=work, env=self.base_env, timeout=300,
        )
        expect_eq(res_eq.returncode, 0,
                  f"test -c -outputdir= exit: {res_eq.stderr[:300]!r}")
        expect_eq(res_eq.stderr, "", "test -c -outputdir= stderr")
        parsed_eq = json.loads(res_eq.stdout)
        expect_eq(list(parsed_eq.keys()),
                  ["ok", "total", "passed", "failed", "tests"],
                  "test -c -outputdir= json keys")
        entry_eq = parsed_eq["tests"][0]
        expect_eq(list(entry_eq.keys()),
                  ["name", "file", "passed", "exit_code", "duration_ms",
                   "message", "output"], "test -c -outputdir= entry keys")
        expect_eq(entry_eq["output"], str(expected_eq),
                  "test -c -outputdir= output field")
        require(expected_eq.is_file(),
                f"test -c -outputdir= missing {expected_eq}")

        work_coll = tmp / "outputdir_coll"
        self.write(work_coll / "a" / "same_test.x",
                   'function main() {\n    print("col-a")\n}\n')
        self.write(work_coll / "b" / "same_test.x",
                   'function main() {\n    print("col-b")\n}\n')
        self.write(work_coll / "unique_test.x",
                   'function main() {\n    print("unique")\n}\n')
        out_coll = work_coll / "bin"
        coll = self.x(["test", ".", "-c", "-outputdir", str(out_coll),
                       "--json"], cwd=work_coll, env=self.base_env,
                      timeout=300)
        expect_eq(coll.returncode, 0,
                  f"test -c -outputdir collision exit: {coll.stderr[:300]!r}")
        expect_eq(coll.stderr, "", "test -c -outputdir collision stderr")
        parsed_coll = json.loads(coll.stdout)
        entries = {e["name"]: e for e in parsed_coll["tests"]}
        expect_eq(parsed_coll["total"], 3, "test -c -outputdir collision total")
        expected_coll = {
            "same_test": [out_coll / "a_same_test.test",
                          out_coll / "b_same_test.test"],
            "unique_test": [out_coll / "unique_test.test"],
        }
        by_output = {}
        for entry in parsed_coll["tests"]:
            out_field = pathlib.Path(entry["output"])
            by_output[out_field] = entry["file"]
        for name, paths in expected_coll.items():
            for path in paths:
                actual = exe_output_path(path)
                require(actual.is_file(),
                        f"test -c -outputdir collision missing {actual}")
                require(actual in by_output,
                        f"test -c -outputdir missing output field {actual}: "
                        f"{parsed_coll['tests']!r}")
        col_a = exe_output_path(out_coll / "a_same_test.test")
        col_b = exe_output_path(out_coll / "b_same_test.test")
        for binary, expected_text in ((col_a, "col-a\n"), (col_b, "col-b\n")):
            run_bin = subprocess.run(
                [str(binary)], cwd=str(work_coll), stdin=subprocess.DEVNULL,
                stdout=subprocess.PIPE, stderr=subprocess.PIPE, text=True,
                encoding="utf-8", errors="replace", timeout=60,
            )
            expect_eq(run_bin.returncode, 0,
                      f"test -c -outputdir collision binary {binary} exit")
            expect_eq(norm(run_bin.stdout), expected_text,
                      f"test -c -outputdir collision binary {binary} output")

        out_run = work / "out_run"
        run_mode = self.x(["test", "pass_test.x", "-outputdir", str(out_run)],
                          cwd=work, env=self.base_env, timeout=300)
        expect_eq(run_mode.returncode, 0,
                  f"test -outputdir run exit: {run_mode.stderr[:300]!r}")
        expect_eq(run_mode.stderr, "", "test -outputdir run stderr")
        require("ok   pass_test.x" in run_mode.stdout,
                f"test -outputdir run output: {run_mode.stdout[:300]!r}")
        require("ok 1  failed 0" in run_mode.stdout,
                "test -outputdir run summary")
        require(out_run.is_dir(),
                "test -outputdir run did not create/validate dir")
        require(list(out_run.iterdir()) == [],
                "test -outputdir run left files in outputdir")

        not_dir = work / "not_a_dir"
        self.write(not_dir, "x\n")
        bad_cases = [
            (["test", "pass_test.x", "-outputdir"],
             "option `-outputdir` requires a value"),
            (["test", "pass_test.x", "-outputdir", ""],
             "option `-outputdir` requires a non-empty directory"),
            (["test", "pass_test.x", "-c", "-outputdir="],
             "option `-outputdir` requires a non-empty directory"),
            (["test", "pass_test.x", "-c", "-outputdir", str(not_dir)],
             f"output directory `{not_dir}` exists and is not a directory"),
            (["test", "pass_test.x", "-c", "-outputdir", str(out_c),
              "-o", str(work / "combined_out")],
             "cannot combine `-o` with `-outputdir`"),
        ]
        for args, needle in bad_cases:
            bad = self.x(args, cwd=work, env=self.base_env, timeout=120)
            expect_eq(bad.returncode, 2,
                      f"test -outputdir invalid {args!r} exit")
            expect_eq(bad.stdout, "",
                      f"test -outputdir invalid {args!r} stdout")
            require("x test: " in bad.stderr and needle in bad.stderr,
                    f"test -outputdir invalid {args!r} stderr: "
                    f"{bad.stderr[:200]!r}")
            require("Usage:" in bad.stderr,
                    f"test -outputdir invalid {args!r} missing usage")

        imp_work = tmp / "outputdir_imp"
        self.write(imp_work / "a_b" / "x" / "same_test.x",
                   'function main() {\n    print("one")\n}\n')
        self.write(imp_work / "a" / "b_x" / "same_test.x",
                   'function main() {\n    print("two")\n}\n')
        out_imp = imp_work / "imp"
        imp = self.x(
            ["test", "a_b/x/same_test.x", "a/b_x/same_test.x", "-c",
             "-outputdir", str(out_imp)],
            cwd=imp_work, env=self.base_env, timeout=120,
        )
        expect_eq(imp.returncode, 2, "test -outputdir impossible collision exit")
        expect_eq(imp.stdout, "", "test -outputdir impossible collision stdout")
        require("duplicate default output" in imp.stderr,
                f"test -outputdir impossible collision stderr: "
                f"{imp.stderr[:200]!r}")
        require("Usage:" in imp.stderr,
                "test -outputdir impossible collision missing usage")
        require(not out_imp.exists(),
                "test -outputdir impossible collision created outputdir")

        help_res = self.x(["test", "--help"], env=self.base_env)
        expect_eq(help_res.returncode, 0, "test -outputdir help exit")
        require("-outputdir <dir>" in help_res.stdout
                and "-outputdir=<dir>" in help_res.stdout,
                "test --help missing -outputdir")

    def check_test_args_exec(self, tmp: pathlib.Path) -> None:
        work = tmp / "args_exec"
        args_file = work / "args_test.x"
        self.write(args_file, '''function main() {
    print(argument_string(1, "missing"))
    print(argument_string(2, "missing"))
    print(argument_string(3, "missing"))
}
''')
        self.write(work / "args_test.out", "-v\n--bogus\nx\n")
        flags_run = self.x(
            ["test", str(args_file), "-args", "-v", "--bogus", "x"],
            env=self.base_env,
            timeout=300,
        )
        expect_eq(flags_run.returncode, 0,
                  f"test -args flags exit: {flags_run.stderr[:300]!r}")
        expect_eq(flags_run.stderr, "", "test -args flags stderr")
        require("ok 1  failed 0" in flags_run.stdout,
                "test -args flags summary")
        require("compile " not in flags_run.stdout,
                "-v after -args must not enable verbose mode")

        spaces_file = work / "spaces_test.x"
        self.write(spaces_file, '''function main() {
    print(argument_string(1, "missing"))
    print(argument_string(2, "missing"))
}
''')
        self.write(work / "spaces_test.out", "alpha\nbeta gamma\n")
        spaces_run = self.x(
            ["test", str(spaces_file), "-args", "alpha", "beta gamma"],
            env=self.base_env,
            timeout=300,
        )
        expect_eq(spaces_run.returncode, 0,
                  f"test -args spaces exit: {spaces_run.stderr[:300]!r}")
        expect_eq(spaces_run.stderr, "", "test -args spaces stderr")
        require("ok 1  failed 0" in spaces_run.stdout,
                "test -args spaces summary")

        no_args = self.x(["test", str(PASSING_TEST), "-args"],
                         env=self.base_env, timeout=300)
        expect_eq(no_args.returncode, 0,
                  f"test -args empty exit: {no_args.stderr[:300]!r}")
        require("ok 1  failed 0" in no_args.stdout, "test -args empty summary")

        wrapper = work / "wrapper.py"
        self.write(wrapper, '''import json
import pathlib
import subprocess
import sys


def main():
    log = pathlib.Path(sys.argv[1])
    argv = sys.argv[2:]
    log.write_text(json.dumps(argv), encoding="utf-8")
    print("wrapped", flush=True)
    return subprocess.run(argv).returncode


if __name__ == "__main__":
    sys.exit(main())
''')
        log = work / "exec_log.json"
        exec_parts = [sys.executable, str(wrapper), str(log)]
        if any(" " in part for part in exec_parts):
            raise TestFailure("exec wrapper path contains spaces")
        exec_cmd = " ".join(exec_parts)
        exec_run = self.x(
            ["test", str(PASSING_TEST), "-v", "-exec", exec_cmd,
             "-args", "one", "two three"],
            env=self.base_env,
            timeout=300,
        )
        expect_eq(exec_run.returncode, 0,
                  f"test -exec exit: {exec_run.stderr[:300]!r}")
        expect_eq(exec_run.stderr, "", "test -exec stderr")
        require("run " in exec_run.stdout and str(wrapper) in exec_run.stdout,
                f"test -exec verbose run line: {exec_run.stdout[:300]!r}")
        require("  wrapped" in exec_run.stdout,
                f"test -exec wrapper stdout missing: {exec_run.stdout[:300]!r}")
        require("  pass" in exec_run.stdout,
                f"test -exec test stdout missing: {exec_run.stdout[:300]!r}")
        log_data = json.loads(log.read_text(encoding="utf-8"))
        expect_eq(len(log_data), 3, "test -exec wrapper argv length")
        expect_eq(pathlib.Path(log_data[0]).name.lower(),
                  "test.exe" if os.name == "nt" else "test",
                  "test -exec binary name")
        expect_eq(log_data[1:], ["one", "two three"],
                  "test -exec passed args")

        log2 = work / "exec_log2.json"
        exec_cmd2 = " ".join([sys.executable, str(wrapper), str(log2)])
        exec_plain = self.x(
            ["test", str(PASSING_TEST), "-exec", exec_cmd2],
            env=self.base_env,
            timeout=300,
        )
        expect_eq(exec_plain.returncode, 0,
                  f"test -exec plain exit: {exec_plain.stderr[:300]!r}")
        expect_eq(exec_plain.stderr, "", "test -exec plain stderr")
        log2_data = json.loads(log2.read_text(encoding="utf-8"))
        expect_eq(len(log2_data), 1, "test -exec plain wrapper argv")
        require(pathlib.Path(log2_data[0]).name.lower()
                in ("test", "test.exe"),
                f"test -exec plain binary: {log2_data[0]!r}")

        missing_exec = self.x(
            ["test", str(PASSING_TEST), "-exec",
             "definitely-not-a-real-wrapper-xyz"],
            env=self.base_env,
            timeout=300,
        )
        expect_eq(missing_exec.returncode, 1, "test -exec missing exit")
        expect_eq(missing_exec.stderr, "", "test -exec missing stderr")
        require(missing_exec.stdout.startswith("FAIL "),
                "test -exec missing missing FAIL")
        require("error:" in missing_exec.stdout,
                f"test -exec missing detail: {missing_exec.stdout[:200]!r}")

        for args, needle in (
            (["test", str(PASSING_TEST), "-exec"],
             "option `-exec` requires a value"),
            (["test", str(PASSING_TEST), "-exec", "   "],
             "option `-exec` requires a non-empty command"),
        ):
            bad = self.x(args, env=self.base_env, timeout=120)
            expect_eq(bad.returncode, 2, f"test -exec invalid {args!r} exit")
            expect_eq(bad.stdout, "", f"test -exec invalid {args!r} stdout")
            require("x test: " in bad.stderr and needle in bad.stderr,
                    f"test -exec invalid {args!r} stderr: {bad.stderr[:200]!r}")
            require("Usage:" in bad.stderr,
                    f"test -exec invalid {args!r} missing usage")

        help_res = self.x(["test", "--help"], env=self.base_env)
        expect_eq(help_res.returncode, 0, "test help new options exit")
        for needle in (
            "-skip <pattern>", "-shuffle off|on|seed", "-short",
            "\n  -c ", "\n  -o <path>", "-args [args...]",
            '-exec "<prog> [args...]"', "X_TEST_SHORT",
            "-test.shuffle", "shuffle_seed",
        ):
            require(needle in help_res.stdout,
                    f"test --help missing {needle!r}")

    # ---- Wave 8: x test -fullpath / -x / -vet / -parallel -p ----------------
    def check_test_fullpath(self, tmp: pathlib.Path) -> None:
        work = tmp / "fullpath"
        self.write(work / "nested" / "case_test.x",
                   'function main() {\n    print("case")\n}\n')
        self.write(work / "sibling_test.x",
                   'function main() {\n    print("sibling")\n}\n')
        abs_case = (work / "nested" / "case_test.x").as_posix()
        abs_sibling = (work / "sibling_test.x").as_posix()

        rel_list = self.x(["test", ".", "-list"], cwd=work,
                          env=self.base_env)
        expect_eq(rel_list.returncode, 0, "fullpath baseline list exit")
        expect_eq(rel_list.stdout.splitlines(),
                  ["./nested/case_test.x", "./sibling_test.x"],
                  "fullpath baseline list relative paths")

        full_list = self.x(["test", ".", "-list", "-fullpath"], cwd=work,
                           env=self.base_env)
        expect_eq(full_list.returncode, 0, "fullpath list exit")
        expect_eq(full_list.stderr, "", "fullpath list stderr")
        expect_eq(full_list.stdout.splitlines(), [abs_case, abs_sibling],
                  "fullpath list absolute paths")

        human = self.x(["test", ".", "-fullpath"], cwd=work,
                       env=self.base_env, timeout=300)
        expect_eq(human.returncode, 0,
                  f"fullpath human exit: {human.stderr[:300]!r}")
        expect_eq(human.stderr, "", "fullpath human stderr")
        require(f"ok   {abs_case}" in human.stdout,
                f"fullpath human missing case line: {human.stdout[:300]!r}")
        require(f"ok   {abs_sibling}" in human.stdout,
                f"fullpath human missing sibling line: {human.stdout[:300]!r}")
        require("./nested/case_test.x" not in human.stdout
                and "./sibling_test.x" not in human.stdout,
                "fullpath human still used relative paths")
        require("ok 2  failed 0" in human.stdout, "fullpath human summary")

        as_json = self.x(["test", ".", "-fullpath", "--json"], cwd=work,
                         env=self.base_env, timeout=300)
        expect_eq(as_json.returncode, 0,
                  f"fullpath json exit: {as_json.stderr[:300]!r}")
        expect_eq(as_json.stderr, "", "fullpath json stderr")
        parsed = json.loads(as_json.stdout)
        expect_eq(list(parsed.keys()),
                  ["ok", "total", "passed", "failed", "tests"],
                  "fullpath json keys")
        expect_eq([entry["file"] for entry in parsed["tests"]],
                  [abs_case, abs_sibling], "fullpath json file fields")

        cmd_x = self.x(["test", ".", "-fullpath", "-x"], cwd=work,
                       env=self.base_env, timeout=300)
        expect_eq(cmd_x.returncode, 0,
                  f"fullpath -x exit: {cmd_x.stderr[:300]!r}")
        require(f"compile {abs_case}: " in cmd_x.stdout,
                f"fullpath -x compile line: {cmd_x.stdout[:300]!r}")

        hidden = self.x(["test", ".", "-fullpath=yes", "-list"], cwd=work,
                        env=self.base_env)
        expect_eq(hidden.returncode, 2, "fullpath attached value exit")
        require("unknown option" in hidden.stderr,
                f"fullpath attached value stderr: {hidden.stderr[:200]!r}")

        help_res = self.x(["test", "--help"], env=self.base_env)
        expect_eq(help_res.returncode, 0, "fullpath help exit")
        require("-fullpath" in help_res.stdout, "test --help missing -fullpath")

    def check_test_print_commands(self, tmp: pathlib.Path) -> None:
        work = tmp / "print_commands"
        test_file = work / "cmd_test.x"
        self.write(test_file, 'function main() {\n    print("cmd")\n}\n')
        display = test_file.as_posix()

        human = self.x(["test", str(test_file), "-x"], env=self.base_env,
                       timeout=300)
        expect_eq(human.returncode, 0,
                  f"test -x exit: {human.stderr[:300]!r}")
        expect_eq(human.stderr, "", "test -x stderr")
        lines = human.stdout.splitlines()
        compile_lines = [
            line for line in lines
            if line.startswith(f"compile {display}: ")
        ]
        run_lines = [
            line for line in lines if line.startswith(f"run {display}: ")
        ]
        expect_eq(len(compile_lines), 1, "test -x compile line count")
        expect_eq(len(run_lines), 1, "test -x run line count")
        require("-std=c23" in compile_lines[0] and " -o " in compile_lines[0],
                f"test -x compile command: {compile_lines[0]!r}")
        require(lines.index(compile_lines[0]) < lines.index(run_lines[0]),
                f"test -x command order: {lines!r}")
        require(any(line.startswith("ok   ") and display in line
                    for line in lines),
                f"test -x missing ok line: {human.stdout[:300]!r}")
        require("  cmd" not in human.stdout,
                "test -x must not print captured program output")
        require(lines[-1] == "ok 1  failed 0", "test -x summary")

        repeated = self.x(
            ["test", str(test_file), "-x", "-count", "2"],
            env=self.base_env,
            timeout=300,
        )
        expect_eq(repeated.returncode, 0,
                  f"test -x count exit: {repeated.stderr[:300]!r}")
        repeated_lines = repeated.stdout.splitlines()
        expect_eq(
            len([l for l in repeated_lines
                 if l.startswith(f"compile {display}: ")]),
            1, "test -x count compile line count",
        )
        expect_eq(
            len([l for l in repeated_lines
                 if l.startswith(f"run {display}: ")]),
            2, "test -x count run line count",
        )

        verbose = self.x(["test", str(test_file), "-x", "-v"],
                         env=self.base_env, timeout=300)
        expect_eq(verbose.returncode, 0,
                  f"test -x -v exit: {verbose.stderr[:300]!r}")
        expect_eq(
            len([l for l in verbose.stdout.splitlines()
                 if l.startswith(f"compile {display}: ")]),
            1, "test -x -v command dedup",
        )
        require("  cmd" in verbose.stdout,
                "test -x -v should keep verbose output block")

        as_json = self.x(
            ["test", str(test_file), "-x", "-count", "2", "--json"],
            env=self.base_env,
            timeout=300,
        )
        expect_eq(as_json.returncode, 0,
                  f"test -x json exit: {as_json.stderr[:300]!r}")
        expect_eq(as_json.stderr, "", "test -x json stderr")
        parsed = json.loads(as_json.stdout)
        entry = parsed["tests"][0]
        expect_eq(
            list(entry.keys()),
            ["name", "file", "passed", "exit_code", "duration_ms", "message",
             "commands"],
            "test -x json entry keys",
        )
        commands = entry["commands"]
        expect_eq(len(commands), 3, "test -x json commands length")
        require(commands[0].startswith(f"compile {display}: ")
                and "-std=c23" in commands[0],
                f"test -x json compile command: {commands[0]!r}")
        for run_command in commands[1:]:
            require(run_command.startswith(f"run {display}: "),
                    f"test -x json run command: {run_command!r}")
        expect_eq(entry["passed"], True, "test -x json passed")

        plain_json = self.x(
            ["test", str(test_file), "--json"],
            env=self.base_env,
            timeout=300,
        )
        expect_eq(plain_json.returncode, 0, "test plain json exit")
        plain_entry = json.loads(plain_json.stdout)["tests"][0]
        require("commands" not in plain_entry,
                "test json without -x must not include commands")

        work_c = tmp / "print_commands_c"
        work_c.mkdir()
        compiled = self.x(
            ["test", str(test_file), "-c", "-x", "--json"],
            cwd=work_c,
            env=self.base_env,
            timeout=300,
        )
        expect_eq(compiled.returncode, 0,
                  f"test -c -x json exit: {compiled.stderr[:300]!r}")
        c_entry = json.loads(compiled.stdout)["tests"][0]
        expect_eq(
            list(c_entry.keys()),
            ["name", "file", "passed", "exit_code", "duration_ms", "message",
             "output", "commands"],
            "test -c -x json entry keys",
        )
        expect_eq(len(c_entry["commands"]), 1, "test -c -x command count")
        require(c_entry["commands"][0].startswith(f"compile {display}: "),
                f"test -c -x command: {c_entry['commands'][0]!r}")

        bad = self.x(["test", str(test_file), "-x=1"], env=self.base_env)
        expect_eq(bad.returncode, 2, "test -x=1 exit")
        expect_eq(bad.stdout, "", "test -x=1 stdout")
        require("unknown option `-x=1`" in bad.stderr,
                f"test -x=1 stderr: {bad.stderr[:200]!r}")

        help_res = self.x(["test", "--help"], env=self.base_env)
        expect_eq(help_res.returncode, 0, "test -x help exit")
        require("-x " in help_res.stdout and '"commands"' in help_res.stdout,
                "test --help missing -x/commands")

    def check_test_vet(self, tmp: pathlib.Path) -> None:
        work = tmp / "vet_test_mode"
        warn_file = work / "warn_test.x"
        clean_file = work / "clean_test.x"
        warning_source = (
            "function main() {\n"
            "    let x = 1 + 2 << 3\n"
            "    print(string(x))\n"
            "}\n"
        )
        self.write(warn_file, warning_source)
        self.write(clean_file,
                   'function main() {\n    print("clean")\n}\n')
        warn_display = warn_file.as_posix()

        default_off = self.x(["test", str(warn_file)], env=self.base_env,
                             timeout=300)
        expect_eq(default_off.returncode, 0,
                  f"test default vet off exit: {default_off.stderr[:300]!r}")
        expect_eq(default_off.stderr, "", "test default vet off stderr")
        require("ok 1  failed 0" in default_off.stdout,
                "test default vet off summary")

        for args in (
            ["test", str(warn_file), "-vet=off"],
            ["test", str(warn_file), "-vet", "off"],
            ["test", str(clean_file), "-vet=all"],
            ["test", str(clean_file), "-vet", "list"],
        ):
            ok = self.x(args, env=self.base_env, timeout=300)
            expect_eq(ok.returncode, 0,
                      f"test {args!r} exit: {ok.stderr[:300]!r}")
            expect_eq(ok.stderr, "", f"test {args!r} stderr")
            require("ok 1  failed 0" in ok.stdout,
                    f"test {args!r} summary: {ok.stdout[:200]!r}")

        for args in (
            ["test", str(warn_file), "-vet=list"],
            ["test", str(warn_file), "-vet", "list"],
            ["test", str(warn_file), "-vet=all"],
            ["test", str(warn_file), "-vet", "all"],
        ):
            failed = self.x(args, env=self.base_env, timeout=300)
            expect_eq(failed.returncode, 1, f"test {args!r} exit")
            expect_eq(failed.stderr, "", f"test {args!r} stderr")
            require(failed.stdout.startswith(f"FAIL {warn_display} "),
                    f"test {args!r} FAIL line: {failed.stdout[:200]!r}")
            require(f"vet: {warn_display}:2:13: warning:" in failed.stdout,
                    f"test {args!r} vet location: {failed.stdout[:400]!r}")
            require("mixed `<<`/`>>` and `+`/`-`" in failed.stdout,
                    f"test {args!r} vet message: {failed.stdout[:400]!r}")
            require("ok 0  failed 1" in failed.stdout,
                    f"test {args!r} summary")
            require("compile error" not in failed.stdout,
                    f"test {args!r} should not report compile error")

        as_json = self.x(
            ["test", str(warn_file), "-vet=all", "--json"],
            env=self.base_env,
            timeout=300,
        )
        expect_eq(as_json.returncode, 1, "test -vet json exit")
        expect_eq(as_json.stderr, "", "test -vet json stderr")
        parsed = json.loads(as_json.stdout)
        expect_eq(list(parsed.keys()),
                  ["ok", "total", "passed", "failed", "tests"],
                  "test -vet json keys")
        entry = parsed["tests"][0]
        expect_eq(
            list(entry.keys()),
            ["name", "file", "passed", "exit_code", "duration_ms", "message"],
            "test -vet json entry keys",
        )
        expect_eq(entry["passed"], False, "test -vet json passed")
        expect_eq(entry["exit_code"], -1, "test -vet json exit_code")
        require("vet:" in entry["message"] and "warning:" in entry["message"]
                and "mixed" in entry["message"],
                f"test -vet json message: {entry['message']!r}")

        parse_bad = self.x(
            ["test", str(BAD_PARSE), "-vet=all"],
            env=self.base_env,
            timeout=120,
        )
        expect_eq(parse_bad.returncode, 1, "test -vet parse error exit")
        expect_eq(parse_bad.stderr, "", "test -vet parse error stderr")
        require("vet:" in parse_bad.stdout
                and "error: expected keyword `then`" in parse_bad.stdout,
                f"test -vet parse error output: {parse_bad.stdout[:300]!r}")
        require("ok 0  failed 1" in parse_bad.stdout,
                "test -vet parse error summary")

        listed = self.x(
            ["test", str(warn_file), "-vet=all", "-list"],
            env=self.base_env,
        )
        expect_eq(listed.returncode, 0, "test -vet -list exit")
        expect_eq(listed.stdout.splitlines(), [warn_display],
                  "test -vet -list output")

        work_c = tmp / "vet_test_compile"
        work_c.mkdir()
        compile_fail = self.x(
            ["test", str(warn_file), "-c", "-vet=all"],
            cwd=work_c,
            env=self.base_env,
            timeout=120,
        )
        expect_eq(compile_fail.returncode, 1, "test -c -vet exit")
        expect_eq(compile_fail.stderr, "", "test -c -vet stderr")
        require("vet:" in compile_fail.stdout,
                f"test -c -vet output: {compile_fail.stdout[:300]!r}")
        require(not (work_c / expected_exe_name("warn_test.test")).exists(),
                "test -c -vet wrote output despite vet failure")

        bad_cases = [
            (["test", str(clean_file), "-vet"],
             "option `-vet` requires a value"),
            (["test", str(clean_file), "-vet=bogus"],
             "invalid vet value `bogus`"),
            (["test", str(clean_file), "-vet="],
             "invalid vet value ``"),
            (["test", str(clean_file), "-vet", "none"],
             "invalid vet value `none`"),
        ]
        for args, needle in bad_cases:
            bad = self.x(args, env=self.base_env)
            expect_eq(bad.returncode, 2, f"test vet invalid {args!r} exit")
            expect_eq(bad.stdout, "", f"test vet invalid {args!r} stdout")
            require("x test: " in bad.stderr and needle in bad.stderr,
                    f"test vet invalid {args!r} stderr: {bad.stderr[:200]!r}")
            require("Usage:" in bad.stderr,
                    f"test vet invalid {args!r} missing usage")

        help_res = self.x(["test", "--help"], env=self.base_env)
        expect_eq(help_res.returncode, 0, "test -vet help exit")
        require("-vet <off|list|all>" in help_res.stdout
                and "default: off" in help_res.stdout,
                "test --help missing -vet")

    def check_test_parallel(self, tmp: pathlib.Path) -> None:
        marker_a = '''import filesystem
import time

function write_marker(name: string) {
    when filesystem.write_text(name, name) is {
        Result.ok(value: _) => { }
        Result.error(problem: e) => { throw e.message }
    }
}

function main() {
    write_marker("a.ready")
    let mutable tries = 0
    loop {
        if filesystem.exists("b.ready") then { break }
        tries += 1
        if tries > 300 then { throw "parallel barrier timeout" }
        time.sleep(time.milliseconds(10))
    }
    print("a")
}
'''
        marker_b = marker_a.replace("a.ready", "b.ready").replace(
            '"b.ready" then', '"a.ready" then').replace(
            'print("a")', 'print("b")')

        work = tmp / "parallel_basic"
        self.write(work / "a_test.x",
                   'function main() {\n    print("a")\n}\n')
        self.write(work / "b_test.x",
                   'function main() {\n    print("b")\n}\n')

        as_json = self.x(
            ["test", str(work), "-parallel", "2", "-x", "--json"],
            env=self.base_env,
            timeout=300,
        )
        expect_eq(as_json.returncode, 0,
                  f"test -parallel json exit: {as_json.stderr[:300]!r}")
        expect_eq(as_json.stderr, "", "test -parallel json stderr")
        parsed = json.loads(as_json.stdout)
        expect_eq(
            (parsed["ok"], parsed["total"], parsed["passed"],
             parsed["failed"]),
            (True, 2, 2, 0),
            "test -parallel json summary",
        )
        expect_eq([entry["name"] for entry in parsed["tests"]],
                  ["a_test", "b_test"], "test -parallel json order")
        for entry in parsed["tests"]:
            commands = entry["commands"]
            expect_eq(len(commands), 2, "test -parallel json command count")
            require(commands[0].startswith("compile "),
                    f"parallel compile command: {commands[0]!r}")
            require(commands[1].startswith("run "),
                    f"parallel run command: {commands[1]!r}")

        human = self.x(
            ["test", str(work), "-p=2"],
            env=self.base_env,
            timeout=300,
        )
        expect_eq(human.returncode, 0,
                  f"test -p=2 exit: {human.stderr[:300]!r}")
        expect_eq(human.stderr, "", "test -p=2 stderr")
        ok_lines = [line for line in human.stdout.splitlines()
                    if line.startswith("ok   ")]
        expect_eq(len(ok_lines), 2, "test -p=2 ok line count")
        require("a_test" in ok_lines[0] and "b_test" in ok_lines[1],
                f"test -p=2 result order: {ok_lines!r}")
        require("ok 2  failed 0" in human.stdout, "test -p=2 summary")

        barrier = tmp / "parallel_barrier"
        self.write(barrier / "a_test.x", marker_a)
        self.write(barrier / "b_test.x", marker_b)

        def clear_markers() -> None:
            for name in ("a.ready", "b.ready"):
                try:
                    (barrier / name).unlink()
                except FileNotFoundError:
                    pass

        clear_markers()
        both = self.x(["test", ".", "-parallel", "2"], cwd=barrier,
                      env=self.base_env, timeout=300)
        expect_eq(both.returncode, 0,
                  f"test parallel barrier exit: {both.stderr[:300]!r}\n"
                  f"{both.stdout[:400]}")
        expect_eq(both.stderr, "", "test parallel barrier stderr")
        require("ok 2  failed 0" in both.stdout,
                f"test parallel barrier summary: {both.stdout[:400]!r}")

        clear_markers()
        alias = self.x(["test", ".", "-p", "2"], cwd=barrier,
                       env=self.base_env, timeout=300)
        expect_eq(alias.returncode, 0,
                  f"test -p barrier exit: {alias.stderr[:300]!r}\n"
                  f"{alias.stdout[:400]}")
        require("ok 2  failed 0" in alias.stdout,
                f"test -p barrier summary: {alias.stdout[:400]!r}")

        clear_markers()
        sequential = self.x(
            ["test", ".", "-timeout", "0.5"],
            cwd=barrier,
            env=self.base_env,
            timeout=300,
        )
        expect_eq(sequential.returncode, 1, "test sequential barrier exit")
        require("timed out after 0.5s" in sequential.stdout,
                f"test sequential barrier timeout: {sequential.stdout[:400]!r}")
        clear_markers()

        work_c = tmp / "parallel_compile"
        self.write(work_c / "ca_test.x",
                   'function main() {\n    print("ca")\n}\n')
        self.write(work_c / "cb_test.x",
                   'function main() {\n    print("cb")\n}\n')
        compiled = self.x(
            ["test", ".", "-c", "-parallel", "2", "--json"],
            cwd=work_c,
            env=self.base_env,
            timeout=300,
        )
        expect_eq(compiled.returncode, 0,
                  f"test -c -parallel exit: {compiled.stderr[:300]!r}")
        parsed_c = json.loads(compiled.stdout)
        expect_eq([entry["name"] for entry in parsed_c["tests"]],
                  ["ca_test", "cb_test"], "test -c -parallel order")
        require((work_c / expected_exe_name("ca_test.test")).is_file(),
                "test -c -parallel missing ca output")
        require((work_c / expected_exe_name("cb_test.test")).is_file(),
                "test -c -parallel missing cb output")

        bad_cases = [
            (["test", str(PASSING_TEST), "-parallel"],
             "option `-parallel` requires a value"),
            (["test", str(PASSING_TEST), "-parallel", "0"],
             "invalid -parallel value `0`"),
            (["test", str(PASSING_TEST), "-parallel=nope"],
             "invalid -parallel value `nope`"),
            (["test", str(PASSING_TEST), "-p"],
             "option `-p` requires a value"),
            (["test", str(PASSING_TEST), "-p", "0"],
             "invalid -p value `0`"),
            (["test", str(PASSING_TEST), "-p=x"],
             "invalid -p value `x`"),
        ]
        for args, needle in bad_cases:
            bad = self.x(args, env=self.base_env)
            expect_eq(bad.returncode, 2, f"test parallel invalid {args!r} exit")
            expect_eq(bad.stdout, "", f"test parallel invalid {args!r} stdout")
            require("x test: " in bad.stderr and needle in bad.stderr,
                    f"test parallel invalid {args!r} stderr: {bad.stderr[:200]!r}")
            require("Usage:" in bad.stderr,
                    f"test parallel invalid {args!r} missing usage")

        help_res = self.x(["test", "--help"], env=self.base_env)
        expect_eq(help_res.returncode, 0, "test -parallel help exit")
        require("-parallel <n>" in help_res.stdout
                and "-p <n>" in help_res.stdout,
                "test --help missing -parallel/-p")

    # ---- clean -n ----------------------------------------------------------
    def check_clean_short_dry_run(self, tmp: pathlib.Path) -> None:
        work = tmp / "clean_n"
        work.mkdir()
        cache = work / "cache"
        (cache / "nested").mkdir(parents=True)
        marker = cache / "nested" / "keep.txt"
        marker.write_text("cached\n", encoding="utf-8", newline="\n")
        env = dict(self.base_env)
        env["X_CACHE"] = str(cache)
        res = self.x(["clean", "-n"], env=env)
        expect_eq(res.returncode, 0, "clean -n exit")
        expect_eq(res.stderr, "", "clean -n stderr")
        require("would remove" in res.stdout and str(cache) in res.stdout,
                f"clean -n output: {res.stdout!r}")
        require(marker.is_file(), "clean -n must not delete files")
        help_res = self.x(["clean", "--help"], env=self.base_env)
        expect_eq(help_res.returncode, 0, "clean --help -n exit")
        require("-n" in help_res.stdout and "--dry-run" in help_res.stdout,
                "clean --help missing -n/--dry-run")

    # ---- Wave 10: backend/GC hooks, diff-opt, pure-X toolchain drivers -----
    def check_backend_hooks(self, tmp: pathlib.Path) -> None:
        # Default backend is zero-C Native x86-64 for debug builds: the C
        # compiler probe must not be invoked.
        log = tmp / "log_hook_default.json"
        res = self.x_raw(
            ["build", str(HELLO), "--cc", probe_cc(log), "-o", str(tmp / "hook_default")],
            cwd=tmp, env=self.base_env,
        )
        expect_eq(res.returncode, 0, f"default native build exit: {res.stderr[:300]!r}")
        require(not log.exists(), "default native build must not invoke the C compiler")
        default_exe = tmp / ("hook_default.exe" if os.name == "nt" else "hook_default")
        require(default_exe.exists(), "default native output missing")
        run_default = subprocess.run(
            [str(default_exe)], cwd=str(tmp), stdout=subprocess.PIPE,
            stderr=subprocess.PIPE, text=True, encoding="utf-8", errors="replace",
            timeout=120,
        )
        expect_eq(run_default.returncode, 0, "default native exe exit")
        expect_eq(run_default.stdout, "hello, X!\n", "default native exe output")

        # --legacy-c selects the C23 backend explicitly and invokes the probe.
        log2 = tmp / "log_hook_legacy.json"
        res2 = self.x_raw(
            ["build", str(HELLO), "--legacy-c", "--cc", probe_cc(log2),
             "-o", str(tmp / "hook_legacy")],
            cwd=tmp, env=self.base_env,
        )
        expect_eq(res2.returncode, 0, f"--legacy-c build exit: {res2.stderr[:300]!r}")
        probe_log_args(log2)

        # --emit-llvm is wired in stage0 and writes LLVM IR text.
        out_ll = tmp / "out.ll"
        r = self.x_raw(["build", str(HELLO), "--emit-llvm", str(out_ll)],
                       cwd=tmp, env=self.base_env)
        expect_eq(r.returncode, 0, f"build --emit-llvm exit: {r.stderr[:300]!r}")
        require(out_ll.is_file(), "build --emit-llvm output missing")
        ll_text = out_ll.read_text(encoding="utf-8", errors="replace")
        require("define " in ll_text and "@" in ll_text,
                f"build --emit-llvm content: {ll_text[:120]!r}")
        out_ll_rel = tmp / "out_release.ll"
        rrel = self.x_raw(["build", str(HELLO), "--emit-llvm", str(out_ll_rel), "--release"],
                          cwd=tmp, env=self.base_env)
        expect_eq(rrel.returncode, 0, f"build --emit-llvm --release exit: {rrel.stderr[:300]!r}")
        require(out_ll_rel.is_file(), "build --emit-llvm --release output missing")

        # --jit is wired in stage0 and executes the program.
        rj_build = self.x_raw(["build", str(HELLO), "--jit"], cwd=tmp, env=self.base_env)
        expect_eq(rj_build.returncode, 0, f"build --jit exit: {rj_build.stderr[:300]!r}")
        expect_eq(rj_build.stdout, "hello, X!\n", "build --jit output")
        rj_run = self.x_raw(["run", str(HELLO), "--jit"], cwd=tmp, env=self.base_env)
        expect_eq(rj_run.returncode, 0, f"run --jit exit: {rj_run.stderr[:300]!r}")
        expect_eq(rj_run.stdout, "hello, X!\n", "run --jit output")

        # --interp remains unwired in stage0 (stage1 wires the pure-X interpreter).
        ri = self.x_raw(["build", str(HELLO), "--interp"], cwd=tmp, env=self.base_env)
        expect_eq(ri.returncode, 1, "build --interp exit")
        require("not wired" in ri.stderr, f"build --interp stderr: {ri.stderr[:200]!r}")

        # --gc accepts lxr (default), zgc, greentea, datas; invalid values exit 2.
        for gc in ("lxr", "zgc", "greentea", "datas"):
            logg = tmp / f"log_gc_{gc}.json"
            rg = self.x_raw(
                ["build", str(HELLO), f"--gc={gc}", "--legacy-c", "--cc", probe_cc(logg),
                 "-o", str(tmp / f"gc_{gc}")],
                cwd=tmp, env=self.base_env,
            )
            expect_eq(rg.returncode, 0, f"--gc={gc} build exit: {rg.stderr[:300]!r}")
            probe_log_args(logg)
        rg_native = self.x_raw(["build", str(HELLO), "--gc=zgc", "-o", str(tmp / "gc_native")],
                               cwd=tmp, env=self.base_env)
        expect_eq(rg_native.returncode, 0, f"native --gc=zgc build exit: {rg_native.stderr[:300]!r}")
        bad_gc = self.x_raw(["build", str(HELLO), "--gc=bogus"], cwd=tmp, env=self.base_env)
        expect_eq(bad_gc.returncode, 2, "invalid --gc exit")
        require("invalid --gc value `bogus`" in bad_gc.stderr,
                f"invalid --gc stderr: {bad_gc.stderr[:200]!r}")
        missing_gc = self.x_raw(["build", str(HELLO), "--gc"], cwd=tmp, env=self.base_env)
        expect_eq(missing_gc.returncode, 2, "--gc without value exit")

        # --pipeline validates pass names; --facts writes a JSON facts document.
        bad_pipe = self.x_raw(["build", str(HELLO), "--pipeline", "bogus"], cwd=tmp,
                              env=self.base_env)
        expect_eq(bad_pipe.returncode, 2, "invalid --pipeline exit")
        require("unknown pipeline pass `bogus`" in bad_pipe.stderr,
                f"invalid --pipeline stderr: {bad_pipe.stderr[:200]!r}")
        facts = tmp / "facts.json"
        logf = tmp / "log_facts.json"
        rf = self.x_raw(
            ["build", str(HELLO), "--legacy-c", "--pipeline", "xir-opt", "--facts", str(facts),
             "--cc", probe_cc(logf), "-o", str(tmp / "facts_out")],
            cwd=tmp, env=self.base_env,
        )
        expect_eq(rf.returncode, 0, f"--facts build exit: {rf.stderr[:300]!r}")
        require(facts.is_file(), "--facts output missing")
        fdoc = json.loads(facts.read_text(encoding="utf-8"))
        expect_eq(fdoc["schema"], "x-stage0-facts-v1", "facts schema")
        expect_eq(fdoc["pipeline"]["name"], "xir-opt", "facts pipeline")
        require(any(fn["name"] == "main" for fn in fdoc["functions"]),
                f"facts missing main: {fdoc!r}")

        # --cache / --no-cache accepted on build.
        logc = tmp / "log_cache.json"
        rc = self.x_raw(
            ["build", str(HELLO), "--legacy-c", "--cache", "--no-cache", "--cc", probe_cc(logc),
             "-o", str(tmp / "cache_out")],
            cwd=tmp, env=self.base_env,
        )
        expect_eq(rc.returncode, 0, f"--cache/--no-cache build exit: {rc.stderr[:300]!r}")
        probe_log_args(logc)

        # run: --gc / --jit accepted; --jit executes; --interp still unwired.
        rr = self.x_raw(["run", str(HELLO), "--gc=lxr"], cwd=tmp, env=self.base_env,
                        timeout=300)
        expect_eq(rr.returncode, 0, f"run --gc=lxr exit: {rr.stderr[:300]!r}")
        expect_eq(rr.stdout, "hello, X!\n", "run --gc=lxr output")
        rj2 = self.x_raw(["run", str(HELLO), "--jit"], cwd=tmp, env=self.base_env)
        expect_eq(rj2.returncode, 0, "run --jit exit")
        expect_eq(rj2.stdout, "hello, X!\n", "run --jit output")
        bad_run_gc = self.x_raw(["run", str(HELLO), "--gc=nope"], cwd=tmp, env=self.base_env)
        expect_eq(bad_run_gc.returncode, 2, "run invalid --gc exit")

        # help mentions the new options.
        help_res = self.x_raw(["build", "--help"], env=self.base_env)
        for needle in ("--emit-llvm", "--jit", "--interp", "--gc", "--pipeline",
                       "--facts", "--cache", "--native", "--legacy-c"):
            require(needle in help_res.stdout, f"build --help missing {needle!r}")

    def check_diff_opt(self, tmp: pathlib.Path) -> None:
        res = self.x(["diff-opt", str(HELLO)], cwd=tmp, env=self.base_env, timeout=300)
        expect_eq(res.returncode, 0, f"diff-opt exit: {res.stderr[:300]!r}")
        require("diff-opt" in res.stdout and "MATCH" in res.stdout,
                f"diff-opt output: {res.stdout[:200]!r}")
        require("exit_code: debug=0 release=0 ok" in res.stdout,
                f"diff-opt exit line: {res.stdout[:200]!r}")
        jres = self.x(["diff-opt", str(HELLO), "--json"], cwd=tmp, env=self.base_env,
                      timeout=300)
        expect_eq(jres.returncode, 0, f"diff-opt --json exit: {jres.stderr[:300]!r}")
        parsed = json.loads(jres.stdout)
        expect_eq(parsed["ok"], True, "diff-opt json ok")
        expect_eq(parsed["matches"], {"exit_code": True, "stdout": True, "stderr": True},
                  "diff-opt json matches")
        args_res = self.x(
            ["diff-opt", str(ARGS), "--", "one", "two"], cwd=tmp, env=self.base_env,
            timeout=300,
        )
        expect_eq(args_res.returncode, 0, f"diff-opt args exit: {args_res.stderr[:300]!r}")
        require("MATCH" in args_res.stdout, "diff-opt args MATCH")
        help_res = self.x(["diff-opt", "--help"], env=self.base_env)
        expect_eq(help_res.returncode, 0, "diff-opt --help exit")
        require("Usage:" in help_res.stdout and "diff-opt" in help_res.stdout,
                "diff-opt --help content")
        missing = self.x(["diff-opt", str(tmp / "no_such.x")], cwd=tmp, env=self.base_env)
        expect_eq(missing.returncode, 2, "diff-opt missing file exit")
        no_file = self.x(["diff-opt"], env=self.base_env)
        expect_eq(no_file.returncode, 2, "diff-opt no file exit")
        require("x diff-opt: missing input file" in no_file.stderr,
                f"diff-opt no file stderr: {no_file.stderr[:200]!r}")
        bad_opt = self.x(["diff-opt", "--bogus", str(HELLO)], env=self.base_env)
        expect_eq(bad_opt.returncode, 2, "diff-opt unknown option exit")
        bad_front = self.x(["diff-opt", str(BAD_PARSE)], cwd=tmp, env=self.base_env)
        expect_eq(bad_front.returncode, 1, "diff-opt frontend error exit")

    def check_toolchain_help(self) -> None:
        no_args = self.x([], env=self.base_env)
        for cmd in ("cc", "ar", "nm", "objdump", "strip", "go", "zig", "cargo",
                    "rustc", "rustfmt", "clippy", "rustdoc", "diff-opt"):
            require(f"x {cmd}" in no_args.stdout, f"usage missing x {cmd}")
            via_help = self.x(["help", cmd], env=self.base_env)
            expect_eq(via_help.returncode, 0, f"x help {cmd} exit")
            require("Usage:" in via_help.stdout, f"x help {cmd} missing Usage")
            via_flag = self.x([cmd, "--help"], env=self.base_env)
            expect_eq(via_flag.returncode, 0, f"x {cmd} --help exit")
            expect_eq(via_flag.stdout, via_help.stdout, f"x {cmd} --help output")

    def check_toolchain_c(self, tmp: pathlib.Path) -> None:
        work = tmp / "tc_c"
        work.mkdir()
        self.write(work / "a.c", "int add(int a, int b) { return a + b; }\n")
        self.write(work / "m.c",
                   "#include <stdio.h>\nint add(int, int);\n"
                   "int main(void) { printf(\"%d\\n\", add(2, 3)); return 0; }\n")
        # x cc: compile, link, run.
        r = self.x(["cc", "-c", "a.c", "-o", "a.o"], cwd=work, env=self.base_env,
                   timeout=300)
        expect_eq(r.returncode, 0, f"x cc -c exit: {r.stderr[:300]!r}")
        require((work / "a.o").is_file(), "x cc -c output missing")
        r2 = self.x(["cc", "m.c", "a.o", "-o", "m.exe"], cwd=work, env=self.base_env,
                    timeout=300)
        expect_eq(r2.returncode, 0, f"x cc link exit: {r2.stderr[:300]!r}")
        run = subprocess.run([str(work / "m.exe")], cwd=str(work), stdout=subprocess.PIPE,
                             stderr=subprocess.PIPE, text=True, timeout=60)
        expect_eq(run.stdout, "5\n", "x cc linked program output")
        # dry-run and json
        dry = self.x(["cc", "-n", "--json", "-O2", "-Wall", "-std=c23", "-I", ".",
                      "-D", "FOO=1", "a.c", "-o", "out.o"], cwd=work, env=self.base_env)
        expect_eq(dry.returncode, 0, f"x cc -n --json exit: {dry.stderr[:200]!r}")
        dparsed = json.loads(dry.stdout)
        expect_eq(dparsed["ok"], True, "x cc dry-run ok")
        for needle in ("-std=c23", "-O2", "-Wall", "-I .", "-D FOO=1", "a.c", "-o out.o"):
            require(needle in dparsed["command"], f"x cc command missing {needle!r}: {dparsed['command']!r}")
        require(not (work / "out.o").exists(), "x cc -n must not write output")
        ver = self.x(["cc", "--version"], cwd=work, env=self.base_env)
        expect_eq(ver.returncode, 0, "x cc --version exit")
        require("clang" in ver.stdout.lower() or "zig" in ver.stdout.lower(),
                f"x cc --version output: {ver.stdout[:120]!r}")
        bad = self.x(["cc", "--bogus", "a.c"], cwd=work, env=self.base_env)
        expect_eq(bad.returncode, 2, "x cc unknown option exit")
        no_in = self.x(["cc"], cwd=work, env=self.base_env)
        expect_eq(no_in.returncode, 2, "x cc no input exit")
        # x ar: create, list, extract, symbols.
        ar = self.x(["ar", "rcs", "liba.a", "a.o"], cwd=work, env=self.base_env)
        expect_eq(ar.returncode, 0, f"x ar rcs exit: {ar.stderr[:200]!r}")
        require((work / "liba.a").is_file(), "x ar output missing")
        t = self.x(["ar", "t", "liba.a"], cwd=work, env=self.base_env)
        expect_eq(t.returncode, 0, "x ar t exit")
        expect_eq(t.stdout, "a.o\n", "x ar t output")
        tj = self.x(["ar", "t", "--json", "liba.a"], cwd=work, env=self.base_env)
        expect_eq(json.loads(tj.stdout)["members"], ["a.o"], "x ar t --json")
        exdir = work / "extract"
        ex = self.x(["ar", "x", "-o", str(exdir), "liba.a"], cwd=work, env=self.base_env)
        expect_eq(ex.returncode, 0, f"x ar x exit: {ex.stderr[:200]!r}")
        require((exdir / "a.o").is_file(), "x ar x output missing")
        # link against the archive with x cc
        r3 = self.x(["cc", "m.c", "liba.a", "-o", "m2.exe"], cwd=work, env=self.base_env,
                    timeout=300)
        expect_eq(r3.returncode, 0, f"x cc link archive exit: {r3.stderr[:300]!r}")
        run2 = subprocess.run([str(work / "m2.exe")], cwd=str(work), stdout=subprocess.PIPE,
                              stderr=subprocess.PIPE, text=True, timeout=60)
        expect_eq(run2.stdout, "5\n", "x cc archive-linked output")
        # x nm
        nm = self.x(["nm", "a.o"], cwd=work, env=self.base_env)
        expect_eq(nm.returncode, 0, f"x nm exit: {nm.stderr[:200]!r}")
        require(" T add" in nm.stdout, f"x nm missing add: {nm.stdout[:200]!r}")
        nmj = self.x(["nm", "--json", "a.o"], cwd=work, env=self.base_env)
        expect_eq(nmj.returncode, 0, "x nm --json exit")
        ndoc = json.loads(nmj.stdout)
        expect_eq(ndoc["ok"], True, "x nm json ok")
        require(any(sym["name"] == "add" and sym["type"] == "T"
                    for sym in ndoc["files"][0]["symbols"]), "x nm json missing add")
        nmg = self.x(["nm", "-g", "-j", "a.o"], cwd=work, env=self.base_env)
        expect_eq(nmg.returncode, 0, "x nm -g -j exit")
        require("add" in nmg.stdout.splitlines(), "x nm -g -j missing add")
        # x objdump
        oh = self.x(["objdump", "-h", "a.o"], cwd=work, env=self.base_env)
        expect_eq(oh.returncode, 0, f"x objdump -h exit: {oh.stderr[:200]!r}")
        require(".text" in oh.stdout and "coff-x86-64" in oh.stdout,
                f"x objdump -h output: {oh.stdout[:200]!r}")
        od = self.x(["objdump", "-d", "a.o"], cwd=work, env=self.base_env)
        expect_eq(od.returncode, 0, f"x objdump -d exit: {od.stderr[:200]!r}")
        require("Disassembly of section .text" in od.stdout,
                f"x objdump -d output: {od.stdout[:200]!r}")
        require("ret" in od.stdout, "x objdump -d missing ret")
        oj = self.x(["objdump", "--json", "-d", "a.o"], cwd=work, env=self.base_env)
        expect_eq(oj.returncode, 0, "x objdump --json exit")
        odoc = json.loads(oj.stdout)
        require(odoc["files"][0]["disassembly"][0]["instructions"],
                "x objdump json disassembly empty")
        # x strip
        st = self.x(["strip", "-o", "a_stripped.o", "a.o"], cwd=work, env=self.base_env)
        expect_eq(st.returncode, 0, f"x strip exit: {st.stderr[:200]!r}")
        require((work / "a_stripped.o").is_file(), "x strip output missing")
        require((work / "a_stripped.o").stat().st_size < (work / "a.o").stat().st_size,
                "x strip did not shrink object")
        nm2 = self.x(["nm", "a_stripped.o"], cwd=work, env=self.base_env)
        require(" T add" in nm2.stdout, f"x nm stripped missing add: {nm2.stdout[:200]!r}")
        r4 = self.x(["cc", "m.c", "a_stripped.o", "-o", "m3.exe"], cwd=work,
                    env=self.base_env, timeout=300)
        expect_eq(r4.returncode, 0, f"x cc link stripped exit: {r4.stderr[:300]!r}")
        # nm -U is the GNU alias for --defined-only.
        nmu = self.x(["nm", "-U", "a.o"], cwd=work, env=self.base_env)
        expect_eq(nmu.returncode, 0, "x nm -U exit")
        require(" T add" in nmu.stdout, f"x nm -U missing add: {nmu.stdout[:200]!r}")
        # --keep-section keeps a debug section that strip would otherwise drop.
        ks = self.x(["strip", "--keep-section=.debug$T", "-o", "a_keep.o", "a.o"],
                    cwd=work, env=self.base_env)
        expect_eq(ks.returncode, 0, f"x strip --keep-section exit: {ks.stderr[:200]!r}")
        oh_keep = self.x(["objdump", "-h", "a_keep.o"], cwd=work, env=self.base_env)
        require(".debug$T" in oh_keep.stdout,
                f"x strip --keep-section dropped .debug$T: {oh_keep.stdout[:300]!r}")
        require((work / "a_keep.o").stat().st_size > (work / "a_stripped.o").stat().st_size,
                "x strip --keep-section did not retain section data")
        # ELF64 object path (cross-compiled with zig cc)
        elf = self.x(["cc", "--target", "x86_64-linux-gnu", "-c", "a.c", "-o", "a_linux.o"],
                     cwd=work, env=self.base_env, timeout=300)
        if elf.returncode == 0 and (work / "a_linux.o").is_file():
            nm_elf = self.x(["nm", "a_linux.o"], cwd=work, env=self.base_env)
            expect_eq(nm_elf.returncode, 0, "x nm ELF exit")
            require(" T add" in nm_elf.stdout, f"x nm ELF missing add: {nm_elf.stdout[:200]!r}")
            oh_elf = self.x(["objdump", "-h", "a_linux.o"], cwd=work, env=self.base_env)
            require("elf64-x86-64" in oh_elf.stdout and ".text" in oh_elf.stdout,
                    f"x objdump ELF -h: {oh_elf.stdout[:200]!r}")
            st_elf = self.x(["strip", "-o", "a_linux_s.o", "a_linux.o"], cwd=work,
                            env=self.base_env)
            expect_eq(st_elf.returncode, 0, f"x strip ELF exit: {st_elf.stderr[:200]!r}")
            nm_elf2 = self.x(["nm", "a_linux_s.o"], cwd=work, env=self.base_env)
            require(" T add" in nm_elf2.stdout, f"x nm stripped ELF: {nm_elf2.stdout[:200]!r}")
        # errors
        for args, needle in (
            (["nm"], "missing input file"),
            (["nm", "--bogus", "a.o"], "unknown option `--bogus`"),
            (["ar"], "missing operation"),
            (["ar", "t", "no_such.a"], "No such file"),
            (["strip"], "missing input file"),
            (["objdump", "--bogus", "a.o"], "unknown option `--bogus`"),
        ):
            bad = self.x(args, cwd=work, env=self.base_env)
            expect_eq(bad.returncode, 2, f"x {' '.join(args)} exit")
            require(needle in bad.stderr, f"x {' '.join(args)} stderr: {bad.stderr[:200]!r}")
        nm_missing = self.x(["nm", "no_such.o"], cwd=work, env=self.base_env)
        expect_eq(nm_missing.returncode, 2, "x nm missing file exit")

    def check_toolchain_go(self, tmp: pathlib.Path) -> None:
        work = tmp / "tc_go"
        work.mkdir()
        r = self.x(["go", "mod", "init", "example.com/demo"], cwd=work, env=self.base_env)
        expect_eq(r.returncode, 0, f"x go mod init exit: {r.stderr[:200]!r}")
        require((work / "go.mod").is_file(), "go.mod missing")
        require("module example.com/demo" in (work / "go.mod").read_text(encoding="utf-8"),
                "go.mod content")
        again = self.x(["go", "mod", "init"], cwd=work, env=self.base_env)
        expect_eq(again.returncode, 1, "x go mod init existing exit")
        self.write(work / "main.go",
                   'package main\n\nimport "fmt"\n\nfunc main() { fmt.Println("hi") }\n')
        tidy = self.x(["go", "mod", "tidy", "--json"], cwd=work, env=self.base_env)
        expect_eq(tidy.returncode, 0, f"x go mod tidy exit: {tidy.stderr[:200]!r}")
        tdoc = json.loads(tidy.stdout)
        expect_eq(tdoc["ok"], True, "go mod tidy ok")
        expect_eq(tdoc["missing"], [], "go mod tidy missing")
        graph = self.x(["go", "mod", "graph", "--json"], cwd=work, env=self.base_env)
        expect_eq(graph.returncode, 0, "x go mod graph exit")
        expect_eq(json.loads(graph.stdout)["module"], "example.com/demo", "go mod graph module")
        verify = self.x(["go", "mod", "verify", "--json"], cwd=work, env=self.base_env)
        expect_eq(verify.returncode, 0, "x go mod verify exit")
        expect_eq(json.loads(verify.stdout)["ok"], True, "go mod verify ok")
        # missing import reported by tidy
        self.write(work / "extra.go",
                   'package main\n\nimport "example.com/unknown/pkg"\n\nvar _ = pkg.X\n')
        tidy2 = self.x(["go", "mod", "tidy", "--json"], cwd=work, env=self.base_env)
        expect_eq(tidy2.returncode, 1, "x go mod tidy missing import exit")
        require("example.com/unknown/pkg" in json.loads(tidy2.stdout)["missing"],
                "go mod tidy missing import listed")
        (work / "extra.go").unlink()
        # work init/use
        wk = self.x(["go", "work", "init", "."], cwd=work, env=self.base_env)
        expect_eq(wk.returncode, 0, f"x go work init exit: {wk.stderr[:200]!r}")
        require((work / "go.work").is_file(), "go.work missing")
        wu = self.x(["go", "work", "use", "--json"], cwd=work, env=self.base_env)
        expect_eq(wu.returncode, 0, "x go work use exit")
        expect_eq(json.loads(wu.stdout)["use"], ["."], "go work use list")
        # clean dry-run
        cl = self.x(["go", "clean", "-n", "--json"], cwd=work, env=self.base_env)
        expect_eq(cl.returncode, 0, "x go clean -n exit")
        require(json.loads(cl.stdout)["dry_run"] is True, "go clean dry_run")
        # host forwarding: version/env/build/run
        ver = self.x(["go", "version"], cwd=work, env=self.base_env)
        expect_eq(ver.returncode, 0, f"x go version exit: {ver.stderr[:200]!r}")
        require("go version" in ver.stdout, f"x go version output: {ver.stdout[:120]!r}")
        envr = self.x(["go", "env", "GOOS"], cwd=work, env=self.base_env)
        expect_eq(envr.returncode, 0, "x go env GOOS exit")
        require(envr.stdout.strip() in ("windows", "linux", "darwin"),
                f"x go env GOOS output: {envr.stdout!r}")
        bld = self.x(["go", "build", "-o", "demo.exe", "."], cwd=work, env=self.base_env,
                     timeout=300)
        expect_eq(bld.returncode, 0, f"x go build exit: {bld.stderr[:300]!r}")
        run = subprocess.run([str(work / "demo.exe")], cwd=str(work), stdout=subprocess.PIPE,
                             stderr=subprocess.PIPE, text=True, timeout=60)
        expect_eq(run.stdout, "hi\n", "x go built program output")
        # help and errors
        h = self.x(["go", "help", "mod"], env=self.base_env)
        expect_eq(h.returncode, 0, "x go help mod exit")
        require("x go mod" in h.stdout, "x go help mod content")
        bad = self.x(["go", "frobnicate"], env=self.base_env)
        expect_eq(bad.returncode, 2, "x go unknown command exit")
        require("unknown command `frobnicate`" in bad.stderr, "x go unknown command stderr")

    def check_toolchain_zig(self, tmp: pathlib.Path) -> None:
        work = tmp / "tc_zig"
        work.mkdir()
        r = self.x(["zig", "init", "--name", "demo"], cwd=work, env=self.base_env)
        expect_eq(r.returncode, 0, f"x zig init exit: {r.stderr[:200]!r}")
        for f in ("build.zig", "build.zig.zon", "src/main.zig"):
            require((work / f).is_file(), f"x zig init missing {f}")
        zon = (work / "build.zig.zon").read_text(encoding="utf-8")
        require(".name = .demo" in zon and ".fingerprint = 0x" in zon,
                f"build.zig.zon content: {zon[:200]!r}")
        again = self.x(["zig", "init"], cwd=work, env=self.base_env)
        expect_eq(again.returncode, 1, "x zig init existing exit")
        # -m/--minimal writes only src/main.zig (no build.zig / build.zig.zon).
        minw = tmp / "tc_zig_min"
        minw.mkdir()
        mini = self.x(["zig", "init", "-m", "--name", "mini", "--json"], cwd=minw, env=self.base_env)
        expect_eq(mini.returncode, 0, f"x zig init -m exit: {mini.stderr[:200]!r}")
        require((minw / "src" / "main.zig").is_file(), "x zig init -m missing src/main.zig")
        require(not (minw / "build.zig").exists() and not (minw / "build.zig.zon").exists(),
                "x zig init -m must not write build.zig/build.zig.zon")
        require(json.loads(mini.stdout)["files"] == ["src/main.zig"], "x zig init -m json files")
        # targets / zen / version / env
        tg = self.x(["zig", "targets", "--json"], cwd=work, env=self.base_env)
        expect_eq(tg.returncode, 0, "x zig targets exit")
        tdoc = json.loads(tg.stdout)
        require("x86_64" in tdoc["archs"] and "windows" in tdoc["os"] and tdoc["count"] > 0,
                "x zig targets json content")
        zen = self.x(["zig", "zen"], cwd=work, env=self.base_env)
        expect_eq(zen.returncode, 0, "x zig zen exit")
        require(zen.stdout.strip() != "", "x zig zen empty")
        zenl = self.x(["zig", "zen", "--list"], cwd=work, env=self.base_env)
        expect_eq(zenl.returncode, 0, "x zig zen --list exit")
        require(len(zenl.stdout.splitlines()) >= 10, "x zig zen --list lines")
        ver = self.x(["zig", "version"], cwd=work, env=self.base_env)
        expect_eq(ver.returncode, 0, "x zig version exit")
        require(ver.stdout.strip() != "", "x zig version empty")
        envr = self.x(["zig", "env"], cwd=work, env=self.base_env)
        expect_eq(envr.returncode, 0, "x zig env exit")
        require(".version" in envr.stdout, "x zig env content")
        # host forwarding: build, run, test, fmt
        bld = self.x(["zig", "build"], cwd=work, env=self.base_env, timeout=300)
        expect_eq(bld.returncode, 0, f"x zig build exit: {bld.stderr[:300]!r}")
        exe = work / "zig-out" / "bin" / ("demo.exe" if os.name == "nt" else "demo")
        require(exe.is_file(), f"x zig build output missing: {exe}")
        run = subprocess.run([str(exe)], cwd=str(work), stdout=subprocess.PIPE,
                             stderr=subprocess.PIPE, text=True, timeout=60)
        require("hello from demo" in run.stdout + run.stderr, "x zig built program output")
        tst = self.x(["zig", "build", "test"], cwd=work, env=self.base_env, timeout=300)
        expect_eq(tst.returncode, 0, f"x zig build test exit: {tst.stderr[:300]!r}")
        fmt = self.x(["zig", "fmt", "--check", "src/main.zig"], cwd=work, env=self.base_env)
        expect_eq(fmt.returncode, 0, f"x zig fmt --check exit: {fmt.stderr[:200]!r}")
        # build without build.zig fails clearly
        empty = tmp / "tc_zig_empty"
        empty.mkdir()
        nob = self.x(["zig", "build"], cwd=empty, env=self.base_env)
        expect_eq(nob.returncode, 1, "x zig build without build.zig exit")
        require("no build.zig" in nob.stderr, f"x zig build no build.zig stderr: {nob.stderr[:200]!r}")
        bad = self.x(["zig", "frobnicate"], env=self.base_env)
        expect_eq(bad.returncode, 2, "x zig unknown command exit")
        # test-obj forwards to the host zig tool (help topic is served natively).
        to_help = self.x(["zig", "test-obj", "--help"], env=self.base_env)
        expect_eq(to_help.returncode, 0, "x zig test-obj --help exit")
        require("x zig test-obj" in to_help.stdout, "x zig test-obj --help content")

    def check_toolchain_rust(self, tmp: pathlib.Path) -> None:
        work = tmp / "tc_rust"
        work.mkdir()
        r = self.x(["cargo", "new", "demo", "--json"], cwd=work, env=self.base_env)
        expect_eq(r.returncode, 0, f"x cargo new exit: {r.stderr[:200]!r}")
        ndoc = json.loads(r.stdout)
        expect_eq(ndoc["ok"], True, "cargo new json ok")
        pkg = work / "demo"
        for f in ("Cargo.toml", "src/main.rs", ".gitignore"):
            require((pkg / f).is_file(), f"cargo new missing {f}")
        again = self.x(["cargo", "new", "demo"], cwd=work, env=self.base_env)
        expect_eq(again.returncode, 1, "cargo new existing exit")
        reg = self.x(["cargo", "new", "regdemo", "--registry", "my-reg", "--json"], cwd=work,
                     env=self.base_env)
        expect_eq(reg.returncode, 0, f"cargo new --registry exit: {reg.stderr[:200]!r}")
        reg_toml = (work / "regdemo" / "Cargo.toml").read_text(encoding="utf-8")
        require('publish = ["my-reg"]' in reg_toml, f"cargo new --registry toml: {reg_toml!r}")
        # pkg add / tree / metadata / search / update / remove
        add = self.x(["cargo", "pkg", "add", "serde@1.0.200", "--features", "derive,std",
                      "--json"], cwd=pkg, env=self.base_env)
        expect_eq(add.returncode, 0, f"cargo pkg add exit: {add.stderr[:200]!r}")
        toml = (pkg / "Cargo.toml").read_text(encoding="utf-8")
        require('serde = { version = "1.0.200", features = ["derive", "std"] }' in toml,
                f"Cargo.toml after add: {toml!r}")
        lock = (pkg / "Cargo.lock").read_text(encoding="utf-8")
        require('name = "serde"' in lock and 'version = "1.0.200"' in lock,
                f"Cargo.lock after add: {lock[:200]!r}")
        tree = self.x(["cargo", "tree"], cwd=pkg, env=self.base_env)
        expect_eq(tree.returncode, 0, "cargo tree exit")
        require("demo v0.1.0" in tree.stdout and "serde v1.0.200" in tree.stdout,
                f"cargo tree output: {tree.stdout[:200]!r}")
        meta = self.x(["cargo", "metadata"], cwd=pkg, env=self.base_env)
        expect_eq(meta.returncode, 0, "cargo metadata exit")
        mdoc = json.loads(meta.stdout)
        expect_eq(mdoc["packages"][0]["name"], "demo", "cargo metadata root name")
        require(any(d["name"] == "serde" for d in mdoc["packages"][0]["dependencies"]),
                "cargo metadata missing serde dependency")
        search = self.x(["cargo", "pkg", "search", "ser", "--json"], cwd=pkg, env=self.base_env)
        expect_eq(search.returncode, 0, "cargo pkg search exit")
        require(json.loads(search.stdout)["results"][0]["name"] == "serde",
                "cargo pkg search result")
        upd = self.x(["cargo", "pkg", "update", "--json"], cwd=pkg, env=self.base_env)
        expect_eq(upd.returncode, 0, "cargo pkg update exit")
        rem = self.x(["cargo", "pkg", "remove", "serde", "--json"], cwd=pkg, env=self.base_env)
        expect_eq(rem.returncode, 0, "cargo pkg remove exit")
        toml2 = (pkg / "Cargo.toml").read_text(encoding="utf-8")
        require("serde" not in toml2, "Cargo.toml still lists serde")
        # publish validation + archive
        pub_bad = self.x(["cargo", "pkg", "publish", "--dry-run", "--json"], cwd=pkg,
                         env=self.base_env)
        expect_eq(pub_bad.returncode, 1, "cargo pkg publish missing metadata exit")
        self.write(pkg / "Cargo.toml",
                   '[package]\nname = "demo"\nversion = "0.1.0"\nedition = "2024"\n'
                   'description = "demo package"\nlicense = "MIT"\n\n[dependencies]\n')
        pub = self.x(["cargo", "pkg", "publish", "--json"], cwd=pkg, env=self.base_env)
        expect_eq(pub.returncode, 0, f"cargo pkg publish exit: {pub.stderr[:200]!r}")
        pdoc = json.loads(pub.stdout)
        crate = pkg / pdoc["crate"]
        require(crate.is_file(), f"crate archive missing: {crate}")
        require((pkg / "target" / "package" / "demo-0.1.0.crate.sha256").is_file(),
                "crate sha256 file missing")
        # host forwarding: build, run, fmt, clippy, clean
        bld = self.x(["cargo", "build"], cwd=pkg, env=self.base_env, timeout=300)
        expect_eq(bld.returncode, 0, f"cargo build exit: {bld.stderr[:300]!r}")
        run = self.x(["cargo", "run"], cwd=pkg, env=self.base_env, timeout=300)
        expect_eq(run.returncode, 0, f"cargo run exit: {run.stderr[:300]!r}")
        require("Hello, world!" in run.stdout, f"cargo run output: {run.stdout[:200]!r}")
        fmt = self.x(["cargo", "fmt", "--check"], cwd=pkg, env=self.base_env, timeout=300)
        expect_eq(fmt.returncode, 0, f"cargo fmt --check exit: {fmt.stderr[:300]!r}")
        cl = self.x(["cargo", "clean", "--dry-run", "--json"], cwd=pkg, env=self.base_env)
        expect_eq(cl.returncode, 0, "cargo clean --dry-run exit")
        require(json.loads(cl.stdout)["dry_run"] is True, "cargo clean dry_run")
        # -n alias, -r/--release, --target <triple>, -p/--package, --workspace
        cln = self.x(["cargo", "clean", "-n", "--json"], cwd=pkg, env=self.base_env)
        expect_eq(cln.returncode, 0, "cargo clean -n exit")
        require(json.loads(cln.stdout)["dry_run"] is True, "cargo clean -n dry_run")
        (pkg / "target" / "x86_64-unknown-linux-gnu" / "debug").mkdir(parents=True, exist_ok=True)
        clt = self.x(["cargo", "clean", "-n", "--target", "x86_64-unknown-linux-gnu", "--json"],
                     cwd=pkg, env=self.base_env)
        expect_eq(clt.returncode, 0, "cargo clean --target exit")
        require(any("x86_64-unknown-linux-gnu" in r
                    for r in json.loads(clt.stdout)["removed"]), "cargo clean --target removed")
        clr = self.x(["cargo", "clean", "-n", "-r", "--json"], cwd=pkg, env=self.base_env)
        expect_eq(clr.returncode, 0, "cargo clean -r exit")
        clp = self.x(["cargo", "clean", "-n", "-p", "demo", "--json"], cwd=pkg, env=self.base_env)
        expect_eq(clp.returncode, 0, "cargo clean -p exit")
        clw = self.x(["cargo", "clean", "-n", "--workspace", "--json"], cwd=pkg, env=self.base_env)
        expect_eq(clw.returncode, 0, "cargo clean --workspace exit")
        # tree/metadata accept the common cargo selection/format options.
        tr2 = self.x(["cargo", "tree", "--depth", "1", "--charset", "ascii", "--prefix", "indent",
                      "--format", "{p}", "--edges", "normal", "--target", "x86_64-pc-windows-msvc",
                      "--no-dedupe", "--all-features", "--no-default-features", "--features", "x",
                      "-F", "y", "--workspace", "--exclude", "other", "-p", "demo", "--color", "never"],
                     cwd=pkg, env=self.base_env)
        expect_eq(tr2.returncode, 0, f"cargo tree extended options exit: {tr2.stderr[:200]!r}")
        require("demo v0.1.0" in tr2.stdout, f"cargo tree extended output: {tr2.stdout[:200]!r}")
        md2 = self.x(["cargo", "metadata", "--format-version", "1", "--no-deps", "--all-features",
                      "--no-default-features", "--features", "x", "-F", "y",
                      "--filter-platform", "x86_64-pc-windows-msvc", "--color", "never"],
                     cwd=pkg, env=self.base_env)
        expect_eq(md2.returncode, 0, f"cargo metadata extended options exit: {md2.stderr[:200]!r}")
        require(json.loads(md2.stdout)["packages"][0]["name"] == "demo",
                "cargo metadata extended root name")
        # rustc / rustfmt / clippy / rustdoc forwarding
        for args, needle in (
            (["rustc", "--version"], "rustc"),
            (["rustfmt", "--version"], "rustfmt"),
            (["clippy", "--version"], "clippy"),
            (["rustdoc", "--version"], "rustdoc"),
        ):
            rr = self.x(args, cwd=pkg, env=self.base_env, timeout=120)
            expect_eq(rr.returncode, 0, f"x {' '.join(args)} exit: {rr.stderr[:200]!r}")
            require(needle in rr.stdout, f"x {' '.join(args)} output: {rr.stdout[:120]!r}")
        rc = self.x(["rustc", "--json", "src/main.rs", "-o", "hello_rs"], cwd=pkg,
                    env=self.base_env, timeout=300)
        expect_eq(rc.returncode, 0, f"x rustc --json exit: {rc.stderr[:300]!r}")
        rdoc = json.loads(rc.stdout)
        expect_eq(rdoc["ok"], True, "x rustc --json ok")
        require("rustc" in rdoc["command"], "x rustc --json command")
        # errors
        bad = self.x(["cargo", "frobnicate"], env=self.base_env)
        expect_eq(bad.returncode, 2, "x cargo unknown command exit")
        no_in = self.x(["rustc"], env=self.base_env)
        expect_eq(no_in.returncode, 2, "x rustc no input exit")
        bad_opt = self.x(["cargo", "tree", "--bogus"], cwd=pkg, env=self.base_env)
        expect_eq(bad_opt.returncode, 2, "x cargo tree unknown option exit")

    # ---- empty-PATH zero-dependency isolation ------------------------------
    def check_toolchain_empty_path(self, tmp: pathlib.Path) -> None:
        """Every C/Go/Zig/Rust core subcommand must run with an empty PATH."""
        empty_bin = tmp / "iso_empty_bin"
        empty_bin.mkdir()
        iso_env = dict(self.base_env)
        for key in ("X_GO", "X_ZIG", "X_CARGO", "X_RUSTC", "X_RUSTFMT",
                    "X_CLIPPY", "X_RUSTDOC", "X_CC", "X_CFLAGS", "X_STDLIB",
                    "X_CACHE"):
            iso_env.pop(key, None)
        iso_env["PATH"] = str(empty_bin)

        def ix(args, cwd, timeout=300):
            return self.x(args, cwd=cwd, env=iso_env, timeout=timeout)

        def run_exe(path, cwd, timeout=60):
            return subprocess.run([str(path)], cwd=str(cwd), env=iso_env,
                                  stdout=subprocess.PIPE, stderr=subprocess.PIPE,
                                  text=True, timeout=timeout)

        # ---- C ----
        cwork = tmp / "iso_c"
        cwork.mkdir()
        self.write(cwork / "a.c", "int add(int a, int b) { return a + b; }\n")
        self.write(cwork / "m.c",
                   '#include <stdio.h>\nint add(int, int);\n'
                   'int main(void) { printf("%d\\n", add(2, 3)); return 0; }\n')
        r = ix(["cc", "-c", "a.c", "-o", "a.o"], cwork)
        expect_eq(r.returncode, 0, f"iso x cc -c exit ({r.stderr[:200]!r})")
        r = ix(["cc", "m.c", "a.o", "-o", "m.exe"], cwork)
        expect_eq(r.returncode, 0, f"iso x cc link exit ({r.stderr[:200]!r})")
        p = run_exe(cwork / "m.exe", cwork)
        expect_eq(p.stdout, "5\n", "iso x cc linked output")
        r = ix(["cc", "-n", "--json", "-O2", "-Wall", "-std=c23", "-I", ".",
                "-D", "FOO=1", "a.c", "-o", "out.o"], cwork)
        expect_eq(r.returncode, 0, "iso x cc -n --json exit")
        doc = json.loads(r.stdout)
        require(doc.get("ok") is True, "iso x cc -n ok")
        for needle in ("-std=c23", "-O2", "-Wall", "-I .", "-D FOO=1", "a.c", "-o out.o"):
            require(needle in doc.get("command", ""), f"iso x cc command missing {needle}")
        require(not (cwork / "out.o").exists(), "iso x cc -n wrote output")
        r = ix(["cc", "--version"], cwork)
        expect_eq(r.returncode, 0, "iso x cc --version exit")
        r = ix(["ar", "rcs", "liba.a", "a.o"], cwork)
        expect_eq(r.returncode, 0, "iso x ar rcs exit")
        t = ix(["ar", "t", "--json", "liba.a"], cwork)
        expect_eq(json.loads(t.stdout)["members"], ["a.o"], "iso x ar t --json")
        r = ix(["cc", "m.c", "liba.a", "-o", "m2.exe"], cwork)
        expect_eq(r.returncode, 0, "iso x cc link archive exit")
        p = run_exe(cwork / "m2.exe", cwork)
        expect_eq(p.stdout, "5\n", "iso x cc archive output")
        r = ix(["nm", "a.o"], cwork)
        expect_eq(r.returncode, 0, "iso x nm exit")
        require(" T add" in r.stdout, "iso x nm missing add")
        r = ix(["objdump", "-d", "a.o"], cwork)
        expect_eq(r.returncode, 0, "iso x objdump -d exit")
        require("Disassembly of section .text" in r.stdout and "ret" in r.stdout,
                "iso x objdump -d output")
        r = ix(["strip", "-o", "a_s.o", "a.o"], cwork)
        expect_eq(r.returncode, 0, "iso x strip exit")
        require((cwork / "a_s.o").stat().st_size < (cwork / "a.o").stat().st_size,
                "iso x strip did not shrink")
        r = ix(["cc", "m.c", "a_s.o", "-o", "m3.exe"], cwork)
        expect_eq(r.returncode, 0, "iso x cc link stripped exit")
        p = run_exe(cwork / "m3.exe", cwork)
        expect_eq(p.stdout, "5\n", "iso x cc stripped output")
        r = ix(["cc", "--target", "x86_64-linux-gnu", "-c", "a.c", "-o", "a_linux.o"], cwork)
        expect_eq(r.returncode, 0, f"iso x cc ELF -c exit ({r.stderr[:200]!r})")
        r = ix(["nm", "a_linux.o"], cwork)
        expect_eq(r.returncode, 0, "iso x nm ELF exit")
        require(" T add" in r.stdout, "iso x nm ELF missing add")
        r = ix(["cc", "-S", "a.c", "-o", "a.s"], cwork)
        expect_eq(r.returncode, 0, "iso x cc -S exit")
        require((cwork / "a.s").is_file() and ".text" in (cwork / "a.s").read_text(encoding="utf-8"),
                "iso x cc -S output")
        r = ix(["cc", "-E", "a.c", "-o", "a.i"], cwork)
        expect_eq(r.returncode, 0, "iso x cc -E exit")
        require((cwork / "a.i").is_file(), "iso x cc -E output missing")

        # ---- Go ----
        gwork = tmp / "iso_go"
        gwork.mkdir()
        r = ix(["go", "mod", "init", "example.com/iso"], gwork)
        expect_eq(r.returncode, 0, "iso x go mod init exit")
        self.write(gwork / "main.go",
                   'package main\n\nimport "fmt"\n\nfunc main() { fmt.Println("hi") }\n')
        self.write(gwork / "main_test.go",
                   'package main\n\nimport "testing"\n\nfunc TestHi(t *testing.T) {\n'
                   '    if 1+1 != 2 {\n        t.Errorf("bad math")\n    }\n}\n')
        r = ix(["go", "mod", "tidy", "--json"], gwork)
        expect_eq(r.returncode, 0, "iso x go mod tidy exit")
        expect_eq(json.loads(r.stdout)["missing"], [], "iso x go mod tidy missing")
        r = ix(["go", "mod", "graph", "--json"], gwork)
        expect_eq(r.returncode, 0, "iso x go mod graph exit")
        r = ix(["go", "mod", "verify", "--json"], gwork)
        expect_eq(r.returncode, 0, "iso x go mod verify exit")
        r = ix(["go", "version"], gwork)
        expect_eq(r.returncode, 0, "iso x go version exit")
        require("go version" in r.stdout, "iso x go version output")
        r = ix(["go", "env", "GOOS"], gwork)
        expect_eq(r.returncode, 0, "iso x go env GOOS exit")
        require(r.stdout.strip() in ("windows", "linux", "darwin"), "iso x go env GOOS value")
        r = ix(["go", "build", "-o", "demo.exe", "."], gwork)
        expect_eq(r.returncode, 0, f"iso x go build exit ({r.stderr[:200]!r})")
        p = run_exe(gwork / "demo.exe", gwork)
        expect_eq(p.stdout, "hi\n", "iso x go build output")
        r = ix(["go", "run", "."], gwork)
        expect_eq(r.returncode, 0, "iso x go run exit")
        expect_eq(r.stdout, "hi\n", "iso x go run output")
        r = ix(["go", "test", "-v"], gwork)
        expect_eq(r.returncode, 0, f"iso x go test exit ({r.stderr[:200]!r})")
        require("PASS" in r.stdout and "TestHi" in r.stdout, "iso x go test output")
        r = ix(["go", "test", "-list", "."], gwork)
        expect_eq(r.returncode, 0, "iso x go test -list exit")
        require("TestHi" in r.stdout, "iso x go test -list output")
        r = ix(["go", "list"], gwork)
        expect_eq(r.returncode, 0, "iso x go list exit")
        require("example.com/iso" in r.stdout, "iso x go list output")
        r = ix(["go", "list", "-json"], gwork)
        expect_eq(r.returncode, 0, "iso x go list -json exit")
        require(json.loads(r.stdout)["ImportPath"] == "example.com/iso", "iso x go list -json")
        r = ix(["go", "vet"], gwork)
        expect_eq(r.returncode, 0, "iso x go vet exit")
        r = ix(["go", "doc"], gwork)
        expect_eq(r.returncode, 0, "iso x go doc exit")
        require("func main" in r.stdout, "iso x go doc output")
        self.write(gwork / "badfmt.go", "package main\n\nfunc helper() {\n    x := 1\n    _ = x\n}\n")
        r = ix(["go", "fmt", "badfmt.go"], gwork)
        expect_eq(r.returncode, 0, "iso x go fmt exit")
        require("\t x" not in (gwork / "badfmt.go").read_text(encoding="utf-8")
                and "\tx := 1" in (gwork / "badfmt.go").read_text(encoding="utf-8"),
                "iso x go fmt did not normalize indentation")
        self.write(gwork / "fix.go", "package main\n\nvar x interface{} = 1\n")
        r = ix(["go", "fix", "fix.go"], gwork)
        expect_eq(r.returncode, 0, "iso x go fix exit")
        require("any" in (gwork / "fix.go").read_text(encoding="utf-8"), "iso x go fix output")
        (gwork / "fix.go").unlink()
        r = ix(["go", "generate"], gwork)
        expect_eq(r.returncode, 0, "iso x go generate exit")
        r = ix(["go", "tool"], gwork)
        expect_eq(r.returncode, 0, "iso x go tool exit")
        require("build" in r.stdout, "iso x go tool output")
        r = ix(["go", "clean", "-n", "--json"], gwork)
        expect_eq(r.returncode, 0, "iso x go clean -n exit")
        require(json.loads(r.stdout)["dry_run"] is True, "iso x go clean dry_run")
        r = ix(["go", "work", "init", "."], gwork)
        expect_eq(r.returncode, 0, "iso x go work init exit")
        r = ix(["go", "work", "use", "--json"], gwork)
        expect_eq(json.loads(r.stdout)["use"], ["."], "iso x go work use")
        r = ix(["go", "work", "edit", "-print"], gwork)
        expect_eq(r.returncode, 0, "iso x go work edit exit")
        require("use ." in r.stdout, "iso x go work edit output")
        r = ix(["go", "work", "sync"], gwork)
        expect_eq(r.returncode, 0, "iso x go work sync exit")
        r = ix(["go", "work", "vendor"], gwork)
        expect_eq(r.returncode, 0, "iso x go work vendor exit")
        require((gwork / "vendor" / "modules.txt").is_file(), "iso x go work vendor output")
        r = ix(["go", "mod", "edit", "-require=example.com/dep@v1.0.0", "-print"], gwork)
        expect_eq(r.returncode, 0, "iso x go mod edit exit")
        require("example.com/dep v1.0.0" in r.stdout, "iso x go mod edit output")
        r = ix(["go", "mod", "download", "--json"], gwork)
        expect_eq(r.returncode, 0, "iso x go mod download exit")
        r = ix(["go", "mod", "vendor"], gwork)
        expect_eq(r.returncode, 0, "iso x go mod vendor exit")
        require((gwork / "vendor" / "modules.txt").is_file(), "iso x go mod vendor output")
        r = ix(["go", "mod", "why", "example.com/iso"], gwork)
        expect_eq(r.returncode, 0, "iso x go mod why exit")
        require("# example.com/iso" in r.stdout, "iso x go mod why output")

        # ---- Zig ----
        zwork = tmp / "iso_zig"
        zwork.mkdir()
        r = ix(["zig", "init", "--name", "iso"], zwork)
        expect_eq(r.returncode, 0, "iso x zig init exit")
        r = ix(["zig", "version"], zwork)
        expect_eq(r.returncode, 0, "iso x zig version exit")
        require("0.17.1" in r.stdout, "iso x zig version output")
        r = ix(["zig", "env"], zwork)
        expect_eq(r.returncode, 0, "iso x zig env exit")
        require(".version" in r.stdout, "iso x zig env output")
        r = ix(["zig", "targets", "--json"], zwork)
        expect_eq(r.returncode, 0, "iso x zig targets exit")
        require("x86_64" in json.loads(r.stdout)["archs"], "iso x zig targets output")
        r = ix(["zig", "zen", "--list"], zwork)
        expect_eq(r.returncode, 0, "iso x zig zen exit")
        require(len(r.stdout.splitlines()) >= 10, "iso x zig zen --list output")
        r = ix(["zig", "build"], zwork)
        expect_eq(r.returncode, 0, f"iso x zig build exit ({r.stderr[:200]!r})")
        zexe = zwork / "zig-out" / "bin" / ("iso.exe" if os.name == "nt" else "iso")
        require(zexe.is_file(), "iso x zig build output missing")
        p = run_exe(zexe, zwork)
        require("hello from iso" in p.stdout + p.stderr, "iso x zig built output")
        r = ix(["zig", "build", "test"], zwork)
        expect_eq(r.returncode, 0, "iso x zig build test exit")
        r = ix(["zig", "fmt", "--check", "src/main.zig"], zwork)
        expect_eq(r.returncode, 0, "iso x zig fmt --check exit")
        r = ix(["zig", "build-exe", "src/main.zig", "-femit-bin=app.exe"], zwork)
        expect_eq(r.returncode, 0, "iso x zig build-exe exit")
        p = run_exe(zwork / "app.exe", zwork)
        require("hello from iso" in p.stdout + p.stderr, "iso x zig build-exe output")
        r = ix(["zig", "run", "src/main.zig"], zwork)
        expect_eq(r.returncode, 0, "iso x zig run exit")
        require("hello from iso" in r.stdout + r.stderr, "iso x zig run output")
        r = ix(["zig", "build-obj", "src/main.zig", "-femit-bin=main.obj"], zwork)
        expect_eq(r.returncode, 0, "iso x zig build-obj exit")
        require((zwork / "main.obj").is_file(), "iso x zig build-obj output missing")
        r = ix(["zig", "test", "src/main.zig"], zwork)
        expect_eq(r.returncode, 0, "iso x zig test exit")
        require("All 1 tests passed" in r.stdout, "iso x zig test output")
        r = ix(["zig", "test-obj", "src/main.zig", "-femit-bin=test.obj"], zwork)
        expect_eq(r.returncode, 0, "iso x zig test-obj exit")
        r = ix(["zig", "ast-check", "src/main.zig"], zwork)
        expect_eq(r.returncode, 0, "iso x zig ast-check exit")
        self.write(zwork / "a.c", "int add(int a, int b) { return a + b; }\n")
        r = ix(["zig", "translate-c", "a.c"], zwork)
        expect_eq(r.returncode, 0, "iso x zig translate-c exit")
        require("pub fn add" in r.stdout, "iso x zig translate-c output")
        r = ix(["zig", "build-lib", "src/main.zig", "-femit-bin=libiso.a"], zwork)
        expect_eq(r.returncode, 0, "iso x zig build-lib exit")
        require((zwork / "libiso.a").is_file(), "iso x zig build-lib output missing")
        r = ix(["zig", "cc", "-c", "a.c", "-o", "za.o"], zwork)
        expect_eq(r.returncode, 0, "iso x zig cc exit")
        r = ix(["zig", "ar", "rcs", "libz.a", "za.o"], zwork)
        expect_eq(r.returncode, 0, "iso x zig ar exit")
        r = ix(["zig", "objdump", "-d", "za.o"], zwork)
        expect_eq(r.returncode, 0, "iso x zig objdump exit")
        require("Disassembly of section .text" in r.stdout, "iso x zig objdump output")
        r = ix(["zig", "objcopy", "za.o", "zc.o"], zwork)
        expect_eq(r.returncode, 0, "iso x zig objcopy exit")
        require((zwork / "zc.o").is_file(), "iso x zig objcopy output missing")
        r = ix(["zig", "ranlib", "libz.a"], zwork)
        expect_eq(r.returncode, 0, "iso x zig ranlib exit")

        # ---- Rust ----
        rwork = tmp / "iso_rust"
        rwork.mkdir()
        r = ix(["cargo", "new", "iso", "--json"], rwork)
        expect_eq(r.returncode, 0, "iso x cargo new exit")
        expect_eq(json.loads(r.stdout)["ok"], True, "iso x cargo new ok")
        pkg = rwork / "iso"
        r = ix(["cargo", "version"], pkg)
        expect_eq(r.returncode, 0, "iso x cargo version exit")
        require("cargo" in r.stdout, "iso x cargo version output")
        r = ix(["cargo", "build"], pkg)
        expect_eq(r.returncode, 0, f"iso x cargo build exit ({r.stderr[:200]!r})")
        r = ix(["cargo", "check"], pkg)
        expect_eq(r.returncode, 0, "iso x cargo check exit")
        r = ix(["cargo", "run"], pkg)
        expect_eq(r.returncode, 0, "iso x cargo run exit")
        require("Hello, world!" in r.stdout, "iso x cargo run output")
        r = ix(["cargo", "fmt", "--check"], pkg)
        expect_eq(r.returncode, 0, "iso x cargo fmt --check exit")
        r = ix(["cargo", "doc"], pkg)
        expect_eq(r.returncode, 0, "iso x cargo doc exit")
        require((pkg / "target" / "doc" / "iso" / "index.html").is_file(), "iso x cargo doc output missing")
        r = ix(["cargo", "clippy"], pkg)
        expect_eq(r.returncode, 0, "iso x cargo clippy exit")
        self.write(pkg / "src" / "main.rs",
                   "fn add(a: i64, b: i64) -> i64 {\n    return a + b;\n}\n\n"
                   "fn main() {\n    println!(\"Hello, world!\");\n}\n\n"
                   "#[test]\nfn it_works() {\n    assert_eq!(add(2, 2), 4);\n}\n\n"
                   "#[bench]\nfn bench_add(b: &mut Bencher) {\n    let _x = add(1, 2);\n}\n")
        r = ix(["cargo", "test"], pkg)
        expect_eq(r.returncode, 0, f"iso x cargo test exit ({r.stderr[:200]!r})")
        require("test result: ok" in r.stdout and "it_works" in r.stdout, "iso x cargo test output")
        r = ix(["cargo", "bench"], pkg)
        expect_eq(r.returncode, 0, "iso x cargo bench exit")
        require("bench" in r.stdout, "iso x cargo bench output")
        r = ix(["cargo", "fmt", "--check"], pkg)
        expect_eq(r.returncode, 0, "iso x cargo fmt --check after test edit")
        r = ix(["rustc", "--version"], pkg)
        expect_eq(r.returncode, 0, "iso x rustc --version exit")
        require("rustc" in r.stdout, "iso x rustc --version output")
        r = ix(["rustfmt", "--version"], pkg)
        expect_eq(r.returncode, 0, "iso x rustfmt --version exit")
        require("rustfmt" in r.stdout, "iso x rustfmt --version output")
        r = ix(["clippy", "--version"], pkg)
        expect_eq(r.returncode, 0, "iso x clippy --version exit")
        require("clippy" in r.stdout, "iso x clippy --version output")
        r = ix(["rustdoc", "--version"], pkg)
        expect_eq(r.returncode, 0, "iso x rustdoc --version exit")
        require("rustdoc" in r.stdout, "iso x rustdoc --version output")
        r = ix(["rustc", "src/main.rs", "-o", "hello_rs"], pkg)
        expect_eq(r.returncode, 0, f"iso x rustc compile exit ({r.stderr[:200]!r})")
        require((pkg / "hello_rs").is_file(), "iso x rustc output missing")
        r = ix(["rustc", "--json", "src/main.rs", "-o", "hello_rs"], pkg)
        expect_eq(r.returncode, 0, "iso x rustc --json exit")
        rdoc = json.loads(r.stdout)
        expect_eq(rdoc["ok"], True, "iso x rustc --json ok")
        require("rustc" in rdoc["command"], "iso x rustc --json command")
        r = ix(["rustfmt", "--check", "src/main.rs"], pkg)
        expect_eq(r.returncode, 0, "iso x rustfmt --check exit")
        r = ix(["rustdoc", "src/main.rs", "-o", "docout"], pkg)
        expect_eq(r.returncode, 0, "iso x rustdoc exit")
        require((pkg / "docout" / "main" / "index.html").is_file(), "iso x rustdoc output missing")

    # ---- encoding ----------------------------------------------------------
    def check_encoding(self) -> None:
        files = [HERE / "run.py"]
        files.extend(sorted(p for p in FIXTURES.rglob("*") if p.is_file()))
        problems: list[str] = []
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
        if problems:
            raise TestFailure("; ".join(problems))


def main() -> int:
    compiler = find_compiler()
    suite = Suite(compiler)
    # Scratch temp dir for the compiler's temporary .c/.exe files.
    with tempfile.TemporaryDirectory(prefix="x_toolchain_cli_") as td:
        tmp = pathlib.Path(td)
        scratch = tmp / "scratch"
        scratch.mkdir()
        for key in ("TMP", "TEMP", "TMPDIR"):
            suite.base_env[key] = str(scratch)

        def rec(name: str, func) -> None:
            suite.record(name, func)

        rec("help/no_args", lambda: suite.check_help(tmp))
        rec("help/command_topics", lambda: suite.check_help_topics())
        rec("help/errors", lambda: suite.check_help_errors())
        rec("version/plain_and_aliases", lambda: suite.check_version())
        rec("globals/validated", lambda: suite.check_globals())
        rec("env/all", lambda: suite.check_env_all())
        rec("env/single", lambda: suite.check_env_single())
        rec("env/overrides", lambda: suite.check_env_overrides(tmp))
        rec("env/errors", lambda: suite.check_env_errors())
        rec("check/ok", lambda: suite.check_check_ok())
        rec("check/ok_json", lambda: suite.check_check_ok_json())
        rec("check/does_not_invoke_cc", lambda: suite.check_check_does_not_invoke_cc())
        rec("check/human_errors", lambda: suite.check_check_human_errors())
        rec("check/json_errors", lambda: suite.check_check_json_errors())
        rec("check/multiple_files", lambda: suite.check_check_multiple())
        rec("check/errors", lambda: suite.check_check_errors(tmp))
        rec("build/errors", lambda: suite.check_build_errors(tmp))
        rec("build/json_errors", lambda: suite.check_build_json_errors(tmp))
        rec("build/default_flags", lambda: suite.check_build_default_flags(tmp))
        rec("build/opt_debug", lambda: suite.check_build_opt_debug(tmp))
        rec("build/cflags_cc_env", lambda: suite.check_build_cflags_cc_env(tmp))
        rec("build/output_paths", lambda: suite.check_build_output_paths(tmp))
        rec("build/emit_c", lambda: suite.check_build_emit_c(tmp))
        rec("build/emit_xir", lambda: suite.check_build_emit_xir(tmp))
        rec("build/emit_exe_and_legacy_flags",
            lambda: suite.check_build_emit_exe_and_legacy_flags(tmp))
        rec("build/target_flags", lambda: suite.check_build_target_flags(tmp))
        rec("build/real_hello", lambda: suite.check_build_real_hello(tmp))
        rec("xir/usage", lambda: suite.check_xir(tmp))
        rec("run/hello", lambda: suite.check_run_hello(tmp))
        rec("run/args", lambda: suite.check_run_args(tmp))
        rec("run/dash_args", lambda: suite.check_run_dash_args(tmp))
        rec("run/errors", lambda: suite.check_run_errors(tmp))
        rec("globals/wave2", lambda: suite.check_new_globals())
        rec("test/pass_verbose_count", lambda: suite.check_test_pass_and_verbose())
        rec("test/out_comparison", lambda: suite.check_test_out_comparison())
        rec("test/failing_and_compile_error",
            lambda: suite.check_test_failing_and_compile_error())
        rec("test/json", lambda: suite.check_test_json())
        rec("test/discovery_list", lambda: suite.check_test_discovery_and_list(tmp))
        rec("test/timeout_errors", lambda: suite.check_test_timeout_and_errors(tmp))
        rec("list/text_json", lambda: suite.check_list(tmp))
        rec("clean/remove_safety", lambda: suite.check_clean(tmp))
        rec("init/new/scaffold", lambda: suite.check_init_new(tmp))
        rec("vet/rules", lambda: suite.check_vet(tmp))
        rec("doc/markdown", lambda: suite.check_doc(tmp))
        rec("fmt/format_modes", lambda: suite.check_fmt(tmp))
        rec("mod/init", lambda: suite.check_mod_init(tmp))
        rec("mod/tidy", lambda: suite.check_mod_tidy(tmp))
        rec("work/init_use", lambda: suite.check_work(tmp))
        rec("list/module_manifest", lambda: suite.check_list_module(tmp))
        rec("build/patterns", lambda: suite.check_build_patterns(tmp))
        rec("test/patterns", lambda: suite.check_test_patterns(tmp))
        rec("check_vet/patterns", lambda: suite.check_check_vet_patterns(tmp))
        rec("bench/basic", lambda: suite.check_bench_basic())
        rec("bench/errors", lambda: suite.check_bench_errors(tmp))
        rec("profile/basic", lambda: suite.check_profile_basic())
        rec("profile/errors", lambda: suite.check_profile_errors(tmp))
        rec("build/compile_modes",
            lambda: suite.check_build_compile_modes(tmp))
        rec("build/dry_run_print",
            lambda: suite.check_build_dry_run_and_print(tmp))
        rec("build/include_path",
            lambda: suite.check_include_search_path(tmp))
        rec("run/verbose_trace", lambda: suite.check_run_verbose(tmp))
        rec("build/c_passthrough",
            lambda: suite.check_build_c_passthrough(tmp))
        rec("build/chdir", lambda: suite.check_build_chdir(tmp))
        rec("run/c_passthrough",
            lambda: suite.check_run_c_passthrough(tmp))
        rec("run/chdir", lambda: suite.check_run_chdir(tmp))
        rec("vet/chdir", lambda: suite.check_vet_chdir(tmp))
        rec("env/json", lambda: suite.check_env_json())
        rec("test/failfast", lambda: suite.check_test_failfast())
        rec("test/skip", lambda: suite.check_test_skip(tmp))
        rec("test/shuffle", lambda: suite.check_test_shuffle(tmp))
        rec("test/short", lambda: suite.check_test_short(tmp))
        rec("test/compile_only", lambda: suite.check_test_compile_only(tmp))
        rec("test/outputdir", lambda: suite.check_test_outputdir(tmp))
        rec("test/args_exec", lambda: suite.check_test_args_exec(tmp))
        rec("test/fullpath", lambda: suite.check_test_fullpath(tmp))
        rec("test/print_commands", lambda: suite.check_test_print_commands(tmp))
        rec("test/vet", lambda: suite.check_test_vet(tmp))
        rec("test/parallel", lambda: suite.check_test_parallel(tmp))
        rec("clean/short_dry_run",
            lambda: suite.check_clean_short_dry_run(tmp))
        rec("hooks/backend_gc_pipeline", lambda: suite.check_backend_hooks(tmp))
        rec("diff_opt/compare", lambda: suite.check_diff_opt(tmp))
        rec("toolchain/help_topics", lambda: suite.check_toolchain_help())
        rec("toolchain/c_cc_ar_nm_objdump_strip",
            lambda: suite.check_toolchain_c(tmp))
        rec("toolchain/go", lambda: suite.check_toolchain_go(tmp))
        rec("toolchain/zig", lambda: suite.check_toolchain_zig(tmp))
        rec("toolchain/rust_cargo", lambda: suite.check_toolchain_rust(tmp))
        rec("toolchain/empty_path_isolation",
            lambda: suite.check_toolchain_empty_path(tmp))
        rec("encoding/sources", lambda: suite.check_encoding())

    total = suite.passed + suite.failed
    print(f"{suite.passed}/{total} toolchain CLI checks passed")
    if suite.failures:
        print("failed: " + ", ".join(suite.failures))
    return 1 if suite.failed else 0


if __name__ == "__main__":
    sys.exit(main())
