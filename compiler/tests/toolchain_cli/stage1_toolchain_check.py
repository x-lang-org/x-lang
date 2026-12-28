#!/usr/bin/env python3
"""Automated CLI checks for the pure-X stage1 toolchain drivers (Round 3).

The main toolchain suite (``run.py``) drives the stage0 ``x`` binary.  This
script drives the pure-X stage1 binary built from
``compiler/stage1/src/stage1_main.x`` (which imports the pure-X mirrors
``stage1_toolchain_{util,obj,c,go,zig,rust,help}.x`` and
``stage1_cli_hooks.x``) and exercises every Round 3 subcommand:

  * ``x cc`` (compile/link/run, ``-n --json``, ``--version``)
  * ``x ar`` (``rcs``/``t``/``x`` ``--json``)
  * ``x nm`` (``-U``/``--defined-only``, ``--no-demangle``, ``--json``)
  * ``x objdump`` (``-h``, ``-d``, ``--json``)
  * ``x strip`` (``-o``, ``--keep-section=``, relink stripped object)
  * ``x go`` (native ``mod init/tidy/graph/verify``, ``work init/use``,
    ``clean -n``; host forwarding ``version``/``build``/``run``)
  * ``x zig`` (native ``init``/``init -m``/``targets --json``/``zen``/
    ``zen --list``/``version``/``env``; host forwarding ``build``/``build test``/
    ``fmt --check``)
  * ``x cargo``/``x rustc``/``x rustfmt``/``x clippy``/``x rustdoc`` (native
    ``new``/``clean``/``tree``/``metadata``/``pkg add/tree/search/update/remove/
    publish``; host forwarding ``build``/``run``/``fmt --check`` and
    ``--version`` probes)
  * ``x diff-opt`` (``MATCH`` + ``--json``, delegated to ``stage1_driver``)
  * CLI hooks (Round 4 phase 1 wiring): ``--emit-llvm <file.ll>`` writes LLVM
    IR text, ``--native`` builds and runs a host executable, ``--jit`` runs
    the scalar subset, ``--interp`` stays reserved for phase 2 (exit 1 with
    the "not wired" diagnostic), ``--gc=lxr|zgc|greentea|datas`` builds,
    ``--gc=bogus`` exits 2, ``--pipeline xir-opt --facts`` writes the
    ``x-stage1-facts-v1`` facts JSON, ``--cache`` reports hit/store under
    ``X_CACHE``, ``--legacy-c`` builds and runs, and ``x xir --pipeline``/
    ``x emit-c --pipeline --facts`` use the pure-X driver.

Usage (from anywhere, standard library only, run with ``python -I``):

    python -I compiler/tests/toolchain_cli/stage1_toolchain_check.py
    python -I compiler/tests/toolchain_cli/stage1_toolchain_check.py --exe <stage1-exe>

Without ``--exe`` (or ``X_STAGE1_BIN``) the script builds
``stage1_main.x`` with stage0 ``x build --legacy-c`` and
``X_STDLIB=compiler/stage1/src`` into a temporary directory.

Host tools (``go``, ``zig``, ``cargo``/``rustc``/``rustfmt``/``clippy``/
``rustdoc``, the default C compiler ``zig cc``/``cc``) are required by the
forwarding checks; a missing host tool reports ``SKIP`` for that check group
instead of a failure (the native checks still run).
"""

from __future__ import annotations

import argparse
import json
import os
import pathlib
import shutil
import subprocess
import sys
import tempfile

HERE = pathlib.Path(__file__).resolve().parent
ROOT = HERE.parents[2]
STAGE1_SRC = ROOT / "compiler" / "stage1" / "src"
MAIN_SRC = STAGE1_SRC / "stage1_main.x"
HELLO = HERE / "fixtures" / "hello.x"
ARGS_FIXTURE = HERE / "fixtures" / "args.x"


def find_stage0() -> pathlib.Path:
    env = os.environ.get("X_BIN")
    if env:
        p = pathlib.Path(env)
        if p.exists():
            return p
    for cand in (
        ROOT / "compiler" / "_build" / "default" / "bin" / "x.exe",
        ROOT / "compiler" / "_build" / "default" / "bin" / "x",
    ):
        if cand.exists():
            return cand
    raise SystemExit("stage0 compiler binary not found (build with dune build in compiler/)")


def clean_env() -> dict:
    env = dict(os.environ)
    for key in (
        "X_CC", "X_CFLAGS", "X_STDLIB", "X_CACHE", "X_BIN",
        "X_GO", "X_ZIG", "X_CARGO", "X_RUSTC", "X_RUSTFMT", "X_CLIPPY", "X_RUSTDOC",
    ):
        env.pop(key, None)
    env["PYTHONUTF8"] = "1"
    env["PYTHONIOENCODING"] = "utf-8"
    return env


def run(exe, args, *, cwd, env, timeout=300):
    return subprocess.run(
        [str(exe)] + list(args),
        cwd=str(cwd),
        env=env,
        stdout=subprocess.PIPE,
        stderr=subprocess.PIPE,
        text=True,
        encoding="utf-8",
        errors="replace",
        timeout=timeout,
    )


class Failure(Exception):
    pass


def expect(cond, msg):
    if not cond:
        raise Failure(msg)


def expect_eq(got, want, msg):
    if got != want:
        raise Failure(f"{msg}: expected {want!r}, got {got!r}")


def run_with(exe, args, cwd, env, *, timeout=300):
    return run(exe, args, cwd=cwd, env=env, timeout=timeout)


def check_cc(exe, work, env):
    (work / "a.c").write_text("int add(int a, int b) { return a + b; }\n", encoding="utf-8", newline="\n")
    (work / "m.c").write_text(
        '#include <stdio.h>\nint add(int, int);\nint main(void) { printf("%d\\n", add(2, 3)); return 0; }\n',
        encoding="utf-8",
        newline="\n",
    )
    r = run(exe, ["cc", "-c", "a.c", "-o", "a.o"], cwd=work, env=env)
    expect_eq(r.returncode, 0, f"stage1 x cc -c exit ({r.stderr[:200]!r})")
    r = run(exe, ["cc", "m.c", "a.o", "-o", "m.exe"], cwd=work, env=env)
    expect_eq(r.returncode, 0, f"stage1 x cc link exit ({r.stderr[:200]!r})")
    p = subprocess.run([str(work / "m.exe")], cwd=str(work), stdout=subprocess.PIPE,
                       stderr=subprocess.PIPE, text=True, timeout=60)
    expect_eq(p.stdout, "5\n", "stage1 x cc linked program output")
    dry = run(exe, ["cc", "-n", "--json", "-O2", "-Wall", "-std=c23", "a.c", "-o", "out.o"], cwd=work, env=env)
    expect_eq(dry.returncode, 0, "stage1 x cc -n --json exit")
    doc = json.loads(dry.stdout)
    expect(doc.get("ok") is True, "stage1 x cc -n ok")
    for needle in ("-O2", "-Wall", "-std=c23", "a.c", "-o out.o"):
        expect(needle in doc.get("command", ""), f"stage1 x cc command missing {needle}")
    expect(not (work / "out.o").exists(), "stage1 x cc -n must not write output")
    ver = run(exe, ["cc", "--version"], cwd=work, env=env)
    expect_eq(ver.returncode, 0, "stage1 x cc --version exit")
    bad = run(exe, ["cc", "--bogus", "a.c"], cwd=work, env=env)
    expect_eq(bad.returncode, 2, "stage1 x cc unknown option exit")


def check_ar(exe, work, env):
    expect((work / "a.o").is_file(), "a.o missing before x ar")
    r = run(exe, ["ar", "rcs", "liba.a", "a.o"], cwd=work, env=env)
    expect_eq(r.returncode, 0, f"stage1 x ar rcs exit ({r.stderr[:200]!r})")
    expect((work / "liba.a").is_file(), "stage1 x ar output missing")
    t = run(exe, ["ar", "t", "--json", "liba.a"], cwd=work, env=env)
    expect_eq(t.returncode, 0, "stage1 x ar t --json exit")
    expect_eq(json.loads(t.stdout)["members"], ["a.o"], "stage1 x ar t --json members")
    exdir = work / "extract"
    x = run(exe, ["ar", "x", "-o", str(exdir), "liba.a"], cwd=work, env=env)
    expect_eq(x.returncode, 0, f"stage1 x ar x exit ({x.stderr[:200]!r})")
    expect((exdir / "a.o").is_file(), "stage1 x ar x output missing")
    r3 = run(exe, ["cc", "m.c", "liba.a", "-o", "m2.exe"], cwd=work, env=env)
    expect_eq(r3.returncode, 0, f"stage1 x cc link archive exit ({r3.stderr[:200]!r})")


def check_nm(exe, work, env):
    nm = run(exe, ["nm", "a.o"], cwd=work, env=env)
    expect_eq(nm.returncode, 0, f"stage1 x nm exit ({nm.stderr[:200]!r})")
    expect(" T add" in nm.stdout, f"stage1 x nm missing add: {nm.stdout[:200]!r}")
    nmj = run(exe, ["nm", "--json", "a.o"], cwd=work, env=env)
    expect_eq(nmj.returncode, 0, "stage1 x nm --json exit")
    ndoc = json.loads(nmj.stdout)
    expect(ndoc["ok"] is True, "stage1 x nm json ok")
    expect(any(s["name"] == "add" and s["type"] == "T" for s in ndoc["files"][0]["symbols"]),
           "stage1 x nm json missing add")
    nmu = run(exe, ["nm", "-U", "a.o"], cwd=work, env=env)
    expect_eq(nmu.returncode, 0, "stage1 x nm -U exit")
    expect(" T add" in nmu.stdout, f"stage1 x nm -U missing add: {nmu.stdout[:200]!r}")
    nmnd = run(exe, ["nm", "--no-demangle", "a.o"], cwd=work, env=env)
    expect_eq(nmnd.returncode, 0, "stage1 x nm --no-demangle exit")


def check_objdump(exe, work, env):
    oh = run(exe, ["objdump", "-h", "a.o"], cwd=work, env=env)
    expect_eq(oh.returncode, 0, f"stage1 x objdump -h exit ({oh.stderr[:200]!r})")
    expect(".text" in oh.stdout, f"stage1 x objdump -h output: {oh.stdout[:200]!r}")
    od = run(exe, ["objdump", "-d", "a.o"], cwd=work, env=env)
    expect_eq(od.returncode, 0, f"stage1 x objdump -d exit ({od.stderr[:200]!r})")
    expect("Disassembly of section .text" in od.stdout and "ret" in od.stdout,
           f"stage1 x objdump -d output: {od.stdout[:200]!r}")
    oj = run(exe, ["objdump", "--json", "-d", "a.o"], cwd=work, env=env)
    expect_eq(oj.returncode, 0, "stage1 x objdump --json exit")
    odoc = json.loads(oj.stdout)
    expect(odoc["files"][0]["disassembly"][0]["instructions"], "stage1 x objdump json disassembly empty")


def check_strip(exe, work, env):
    st = run(exe, ["strip", "-o", "a_stripped.o", "a.o"], cwd=work, env=env)
    expect_eq(st.returncode, 0, f"stage1 x strip exit ({st.stderr[:200]!r})")
    expect((work / "a_stripped.o").stat().st_size < (work / "a.o").stat().st_size,
           "stage1 x strip did not shrink object")
    nm2 = run(exe, ["nm", "a_stripped.o"], cwd=work, env=env)
    expect(" T add" in nm2.stdout, f"stage1 x nm stripped missing add: {nm2.stdout[:200]!r}")
    # Link the stripped object: the pure-X strip must remap relocation symbol indices.
    r4 = run(exe, ["cc", "m.c", "a_stripped.o", "-o", "m3.exe"], cwd=work, env=env)
    expect_eq(r4.returncode, 0, f"stage1 x cc link stripped exit ({r4.stderr[:200]!r})")
    ks = run(exe, ["strip", "--keep-section=.debug$T", "-o", "a_keep.o", "a.o"], cwd=work, env=env)
    expect_eq(ks.returncode, 0, f"stage1 x strip --keep-section exit ({ks.stderr[:200]!r})")
    oh = run(exe, ["objdump", "-h", "a_keep.o"], cwd=work, env=env)
    expect(".debug$T" in oh.stdout, f"stage1 x strip --keep-section dropped .debug$T: {oh.stdout[:300]!r}")


def check_go(exe, work, env):
    w = work / "go_proj"
    w.mkdir()
    r = run(exe, ["go", "mod", "init", "example.com/demo"], cwd=w, env=env)
    expect_eq(r.returncode, 0, f"stage1 x go mod init exit ({r.stderr[:200]!r})")
    expect((w / "go.mod").is_file() and "module example.com/demo" in (w / "go.mod").read_text(encoding="utf-8"),
           "stage1 x go mod init content")
    again = run(exe, ["go", "mod", "init"], cwd=w, env=env)
    expect_eq(again.returncode, 1, "stage1 x go mod init existing exit")
    (w / "main.go").write_text('package main\n\nimport "fmt"\n\nfunc main() { fmt.Println("hi") }\n',
                               encoding="utf-8", newline="\n")
    tidy = run(exe, ["go", "mod", "tidy", "--json"], cwd=w, env=env)
    expect_eq(tidy.returncode, 0, f"stage1 x go mod tidy exit ({tidy.stderr[:200]!r})")
    expect_eq(json.loads(tidy.stdout)["missing"], [], "stage1 x go mod tidy missing")
    graph = run(exe, ["go", "mod", "graph", "--json"], cwd=w, env=env)
    expect_eq(graph.returncode, 0, "stage1 x go mod graph exit")
    expect_eq(json.loads(graph.stdout)["module"], "example.com/demo", "stage1 x go mod graph module")
    verify = run(exe, ["go", "mod", "verify", "--json"], cwd=w, env=env)
    expect_eq(verify.returncode, 0, "stage1 x go mod verify exit")
    expect_eq(json.loads(verify.stdout)["ok"], True, "stage1 x go mod verify ok")
    wk = run(exe, ["go", "work", "init", "."], cwd=w, env=env)
    expect_eq(wk.returncode, 0, f"stage1 x go work init exit ({wk.stderr[:200]!r})")
    expect((w / "go.work").is_file(), "stage1 x go work init missing go.work")
    wu = run(exe, ["go", "work", "use", "--json"], cwd=w, env=env)
    expect_eq(wu.returncode, 0, "stage1 x go work use exit")
    expect_eq(json.loads(wu.stdout)["use"], ["."], "stage1 x go work use list")
    cl = run(exe, ["go", "clean", "-n", "--json"], cwd=w, env=env)
    expect_eq(cl.returncode, 0, "stage1 x go clean -n exit")
    expect(json.loads(cl.stdout)["dry_run"] is True, "stage1 x go clean dry_run")
    bad = run(exe, ["go", "frobnicate"], cwd=w, env=env)
    expect_eq(bad.returncode, 2, "stage1 x go unknown command exit")
    if shutil.which("go") is None:
        return "SKIP"
    ver = run(exe, ["go", "version"], cwd=w, env=env)
    expect_eq(ver.returncode, 0, f"stage1 x go version exit ({ver.stderr[:200]!r})")
    expect("go version" in ver.stdout, f"stage1 x go version output: {ver.stdout[:120]!r}")
    bld = run(exe, ["go", "build", "-o", "demo.exe", "."], cwd=w, env=env)
    expect_eq(bld.returncode, 0, f"stage1 x go build exit ({bld.stderr[:200]!r})")
    runp = subprocess.run([str(w / "demo.exe")], cwd=str(w), stdout=subprocess.PIPE,
                          stderr=subprocess.PIPE, text=True, timeout=60)
    expect_eq(runp.stdout, "hi\n", "stage1 x go built program output")
    return "PASS"


def check_zig(exe, work, env):
    w = work / "zig_proj"
    w.mkdir()
    r = run(exe, ["zig", "init", "--name", "demo"], cwd=w, env=env)
    expect_eq(r.returncode, 0, f"stage1 x zig init exit ({r.stderr[:200]!r})")
    for f in ("build.zig", "build.zig.zon", "src/main.zig"):
        expect((w / f).is_file(), f"stage1 x zig init missing {f}")
    zon = (w / "build.zig.zon").read_text(encoding="utf-8")
    expect(".name = .demo" in zon and ".fingerprint = 0x" in zon, f"stage1 x zig zon content: {zon[:200]!r}")
    again = run(exe, ["zig", "init"], cwd=w, env=env)
    expect_eq(again.returncode, 1, "stage1 x zig init existing exit")
    minw = work / "zig_min"
    minw.mkdir()
    mini = run(exe, ["zig", "init", "-m", "--name", "mini", "--json"], cwd=minw, env=env)
    expect_eq(mini.returncode, 0, f"stage1 x zig init -m exit ({mini.stderr[:200]!r})")
    expect((minw / "src" / "main.zig").is_file(), "stage1 x zig init -m missing src/main.zig")
    expect(not (minw / "build.zig").exists() and not (minw / "build.zig.zon").exists(),
           "stage1 x zig init -m must not write build.zig/build.zig.zon")
    expect(json.loads(mini.stdout)["files"] == ["src/main.zig"], "stage1 x zig init -m json files")
    tg = run(exe, ["zig", "targets", "--json"], cwd=w, env=env)
    expect_eq(tg.returncode, 0, "stage1 x zig targets exit")
    tdoc = json.loads(tg.stdout)
    expect("x86_64" in tdoc["archs"] and "windows" in tdoc["os"] and tdoc["count"] > 0, "stage1 x zig targets json")
    zen = run(exe, ["zig", "zen"], cwd=w, env=env)
    expect_eq(zen.returncode, 0, "stage1 x zig zen exit")
    expect(zen.stdout.strip() != "", "stage1 x zig zen empty")
    zenl = run(exe, ["zig", "zen", "--list"], cwd=w, env=env)
    expect_eq(zenl.returncode, 0, "stage1 x zig zen --list exit")
    expect(len(zenl.stdout.splitlines()) >= 10, "stage1 x zig zen --list lines")
    ver = run(exe, ["zig", "version"], cwd=w, env=env)
    expect_eq(ver.returncode, 0, "stage1 x zig version exit")
    expect(ver.stdout.strip() != "", "stage1 x zig version empty")
    envr = run(exe, ["zig", "env"], cwd=w, env=env)
    expect_eq(envr.returncode, 0, "stage1 x zig env exit")
    expect(".version" in envr.stdout, "stage1 x zig env content")
    to_help = run(exe, ["zig", "test-obj", "--help"], cwd=w, env=env)
    expect_eq(to_help.returncode, 0, "stage1 x zig test-obj --help exit")
    expect("x zig test-obj" in to_help.stdout, "stage1 x zig test-obj --help content")
    bad = run(exe, ["zig", "frobnicate"], cwd=w, env=env)
    expect_eq(bad.returncode, 2, "stage1 x zig unknown command exit")
    if shutil.which("zig") is None:
        return "SKIP"
    bld = run(exe, ["zig", "build"], cwd=w, env=env)
    expect_eq(bld.returncode, 0, f"stage1 x zig build exit ({bld.stderr[:200]!r})")
    exe_path = w / "zig-out" / "bin" / ("demo.exe" if os.name == "nt" else "demo")
    expect(exe_path.is_file(), f"stage1 x zig build output missing: {exe_path}")
    tst = run(exe, ["zig", "build", "test"], cwd=w, env=env)
    expect_eq(tst.returncode, 0, f"stage1 x zig build test exit ({tst.stderr[:200]!r})")
    fmt = run(exe, ["zig", "fmt", "--check", "src/main.zig"], cwd=w, env=env)
    expect_eq(fmt.returncode, 0, f"stage1 x zig fmt --check exit ({fmt.stderr[:200]!r})")
    empty = work / "zig_empty"
    empty.mkdir()
    nob = run(exe, ["zig", "build"], cwd=empty, env=env)
    expect_eq(nob.returncode, 1, "stage1 x zig build without build.zig exit")
    expect("no build.zig" in nob.stderr, f"stage1 x zig build no build.zig stderr: {nob.stderr[:200]!r}")
    return "PASS"


def check_rust(exe, work, env):
    w = work / "rust_proj"
    w.mkdir()
    r = run(exe, ["cargo", "new", "demo", "--json"], cwd=w, env=env)
    expect_eq(r.returncode, 0, f"stage1 x cargo new exit ({r.stderr[:200]!r})")
    expect(json.loads(r.stdout)["ok"] is True, "stage1 x cargo new json ok")
    pkg = w / "demo"
    for f in ("Cargo.toml", "src/main.rs", ".gitignore"):
        expect((pkg / f).is_file(), f"stage1 x cargo new missing {f}")
    again = run(exe, ["cargo", "new", "demo"], cwd=w, env=env)
    expect_eq(again.returncode, 1, "stage1 x cargo new existing exit")
    reg = run(exe, ["cargo", "new", "regdemo", "--registry", "my-reg", "--json"], cwd=w, env=env)
    expect_eq(reg.returncode, 0, f"stage1 x cargo new --registry exit ({reg.stderr[:200]!r})")
    expect('publish = ["my-reg"]' in (w / "regdemo" / "Cargo.toml").read_text(encoding="utf-8"),
           "stage1 x cargo new --registry toml")
    add = run(exe, ["cargo", "pkg", "add", "serde@1.0.200", "--features", "derive,std", "--json"],
              cwd=pkg, env=env)
    expect_eq(add.returncode, 0, f"stage1 x cargo pkg add exit ({add.stderr[:200]!r})")
    toml = (pkg / "Cargo.toml").read_text(encoding="utf-8")
    expect('serde = { version = "1.0.200", features = ["derive", "std"] }' in toml,
           f"stage1 Cargo.toml after add: {toml!r}")
    lock = (pkg / "Cargo.lock").read_text(encoding="utf-8")
    expect('name = "serde"' in lock and 'version = "1.0.200"' in lock, "stage1 Cargo.lock after add")
    tree = run(exe, ["cargo", "tree"], cwd=pkg, env=env)
    expect_eq(tree.returncode, 0, "stage1 x cargo tree exit")
    expect("demo v0.1.0" in tree.stdout and "serde v1.0.200" in tree.stdout, f"stage1 cargo tree: {tree.stdout[:200]!r}")
    meta = run(exe, ["cargo", "metadata"], cwd=pkg, env=env)
    expect_eq(meta.returncode, 0, "stage1 x cargo metadata exit")
    mdoc = json.loads(meta.stdout)
    expect_eq(mdoc["packages"][0]["name"], "demo", "stage1 x cargo metadata root name")
    expect(any(d["name"] == "serde" for d in mdoc["packages"][0]["dependencies"]),
           "stage1 x cargo metadata missing serde dependency")
    search = run(exe, ["cargo", "pkg", "search", "ser", "--json"], cwd=pkg, env=env)
    expect_eq(search.returncode, 0, "stage1 x cargo pkg search exit")
    expect(json.loads(search.stdout)["results"][0]["name"] == "serde", "stage1 x cargo pkg search result")
    upd = run(exe, ["cargo", "pkg", "update", "--json"], cwd=pkg, env=env)
    expect_eq(upd.returncode, 0, "stage1 x cargo pkg update exit")
    rem = run(exe, ["cargo", "pkg", "remove", "serde", "--json"], cwd=pkg, env=env)
    expect_eq(rem.returncode, 0, "stage1 x cargo pkg remove exit")
    expect("serde" not in (pkg / "Cargo.toml").read_text(encoding="utf-8"), "stage1 Cargo.toml still lists serde")
    pub_bad = run(exe, ["cargo", "pkg", "publish", "--dry-run", "--json"], cwd=pkg, env=env)
    expect_eq(pub_bad.returncode, 1, "stage1 x cargo pkg publish missing metadata exit")
    (pkg / "Cargo.toml").write_text(
        '[package]\nname = "demo"\nversion = "0.1.0"\nedition = "2024"\n'
        'description = "demo package"\nlicense = "MIT"\n\n[dependencies]\n',
        encoding="utf-8",
        newline="\n",
    )
    pub = run(exe, ["cargo", "pkg", "publish", "--json"], cwd=pkg, env=env)
    expect_eq(pub.returncode, 0, f"stage1 x cargo pkg publish exit ({pub.stderr[:200]!r})")
    pdoc = json.loads(pub.stdout)
    expect((pkg / pdoc["crate"]).is_file(), f"stage1 crate archive missing: {pkg / pdoc['crate']}")
    expect((pkg / "target" / "package" / "demo-0.1.0.crate.sha256").is_file(), "stage1 crate sha256 missing")
    (pkg / "target" / "x86_64-unknown-linux-gnu" / "debug").mkdir(parents=True, exist_ok=True)
    cl = run(exe, ["cargo", "clean", "-n", "--target", "x86_64-unknown-linux-gnu", "--json"], cwd=pkg, env=env)
    expect_eq(cl.returncode, 0, "stage1 x cargo clean -n --target exit")
    cdoc = json.loads(cl.stdout)
    expect(cdoc["dry_run"] is True and any("x86_64-unknown-linux-gnu" in r for r in cdoc["removed"]),
           "stage1 x cargo clean --target removed")
    bad = run(exe, ["cargo", "frobnicate"], cwd=pkg, env=env)
    expect_eq(bad.returncode, 2, "stage1 x cargo unknown command exit")
    no_in = run(exe, ["rustc"], cwd=pkg, env=env)
    expect_eq(no_in.returncode, 2, "stage1 x rustc no input exit")
    host_ok = all(shutil.which(t) is not None for t in ("cargo", "rustc", "rustfmt", "rustdoc"))
    if not host_ok:
        return "SKIP"
    bld = run(exe, ["cargo", "build"], cwd=pkg, env=env)
    expect_eq(bld.returncode, 0, f"stage1 x cargo build exit ({bld.stderr[:300]!r})")
    runp = run(exe, ["cargo", "run"], cwd=pkg, env=env)
    expect_eq(runp.returncode, 0, f"stage1 x cargo run exit ({runp.stderr[:300]!r})")
    expect("Hello, world!" in runp.stdout, f"stage1 x cargo run output: {runp.stdout[:200]!r}")
    fmt = run(exe, ["cargo", "fmt", "--check"], cwd=pkg, env=env)
    expect_eq(fmt.returncode, 0, f"stage1 x cargo fmt --check exit ({fmt.stderr[:200]!r})")
    for args, needle in (
        (["rustc", "--version"], "rustc"),
        (["rustfmt", "--version"], "rustfmt"),
        (["rustdoc", "--version"], "rustdoc"),
    ):
        rr = run(exe, args, cwd=pkg, env=env)
        expect_eq(rr.returncode, 0, f"stage1 x {' '.join(args)} exit ({rr.stderr[:200]!r})")
        expect(needle in rr.stdout, f"stage1 x {' '.join(args)} output: {rr.stdout[:120]!r}")
    return "PASS"


def check_diff_opt(exe, work, env):
    r = run(exe, ["diff-opt", str(HELLO)], cwd=work, env=env)
    expect_eq(r.returncode, 0, f"stage1 diff-opt exit ({r.stderr[:200]!r})")
    expect("MATCH" in r.stdout and "diff-opt" in r.stdout, f"stage1 diff-opt output: {r.stdout[:200]!r}")
    j = run(exe, ["diff-opt", str(HELLO), "--json"], cwd=work, env=env)
    expect_eq(j.returncode, 0, f"stage1 diff-opt --json exit ({j.stderr[:200]!r})")
    doc = json.loads(j.stdout)
    expect(doc.get("ok") is True, "stage1 diff-opt json ok")
    args_r = run(exe, ["diff-opt", str(ARGS_FIXTURE), "--", "one", "two"], cwd=work, env=env)
    expect_eq(args_r.returncode, 0, f"stage1 diff-opt args exit ({args_r.stderr[:200]!r})")
    expect("MATCH" in args_r.stdout, "stage1 diff-opt args MATCH")
    missing = run(exe, ["diff-opt"], cwd=work, env=env)
    expect_eq(missing.returncode, 2, "stage1 diff-opt missing input exit")


def check_native_hooks(exe, work, env):
    # LLVM IR emission hook (--emit-llvm <file.ll>): writes IR text through
    # stage1_backend_api.compile_xir_to_llvm.
    ll = work / "out.ll"
    rl = run(exe, ["build", str(HELLO), "--emit-llvm", str(ll)], cwd=work, env=env)
    expect_eq(rl.returncode, 0, f"stage1 build --emit-llvm exit ({rl.stderr[:200]!r})")
    expect(ll.is_file(), "stage1 --emit-llvm output missing")
    ll_text = ll.read_text(encoding="utf-8", errors="replace")
    expect("define " in ll_text and "@" in ll_text, f"stage1 --emit-llvm IR content: {ll_text[:120]!r}")
    rl_opt = run(exe, ["build", str(HELLO), "--emit-llvm", str(work / "out_opt.ll"), "--release"],
                 cwd=work, env=env)
    expect_eq(rl_opt.returncode, 0, f"stage1 build --emit-llvm --release exit ({rl_opt.stderr[:200]!r})")
    # Native backend hook (--native): builds a standalone host executable.
    native_exe = work / "hello_native"
    rn = run(exe, ["build", str(HELLO), "--native", "-o", str(native_exe)], cwd=work, env=env)
    expect_eq(rn.returncode, 0, f"stage1 build --native exit ({rn.stderr[:200]!r})")
    real_native = native_exe.with_suffix(".exe") if os.name == "nt" else native_exe
    expect(real_native.is_file(), "stage1 --native output executable missing")
    pn = subprocess.run([str(real_native)], cwd=str(work), stdout=subprocess.PIPE,
                        stderr=subprocess.PIPE, text=True, encoding="utf-8", errors="replace", timeout=120)
    expect_eq(pn.returncode, 0, f"stage1 native exe exit ({pn.stderr[:200]!r})")
    expect_eq(pn.stdout, "hello, X!\n", "stage1 native exe output")
    rn_run = run(exe, ["run", str(HELLO), "--native"], cwd=work, env=env)
    expect_eq(rn_run.returncode, 0, f"stage1 run --native exit ({rn_run.stderr[:200]!r})")
    expect_eq(rn_run.stdout, "hello, X!\n", "stage1 run --native output")
    # JIT hook (--jit): executes the scalar subset and returns its exit code.
    scalar = work / "scalar.x"
    scalar.write_text("function main() -> integer { return 40 + 2 }\n", encoding="utf-8", newline="\n")
    rj = run(exe, ["run", str(scalar), "--jit"], cwd=work, env=env)
    expect_eq(rj.returncode, 42, f"stage1 run --jit exit ({rj.stderr[:200]!r})")
    rj_build = run(exe, ["build", str(scalar), "--jit"], cwd=work, env=env)
    expect_eq(rj_build.returncode, 42, f"stage1 build --jit exit ({rj_build.stderr[:200]!r})")
    # Interpreter hook stays reserved for Round 4 phase 2.
    ri = run(exe, ["build", str(HELLO), "--interp"], cwd=work, env=env)
    expect_eq(ri.returncode, 1, f"stage1 build --interp exit ({ri.stderr[:200]!r})")
    expect("not wired" in ri.stderr, f"stage1 build --interp stderr: {ri.stderr[:200]!r}")
    ri_run = run(exe, ["run", str(HELLO), "--interp"], cwd=work, env=env)
    expect_eq(ri_run.returncode, 1, "stage1 run --interp exit")
    expect("not wired" in ri_run.stderr, f"stage1 run --interp stderr: {ri_run.stderr[:200]!r}")
    # --gc is threaded to the backend (valid names accepted, bogus exits 2).
    rg = run(exe, ["build", str(HELLO), "--native", "--gc=zgc", "-o", str(work / "hello_native_zgc")],
             cwd=work, env=env)
    expect_eq(rg.returncode, 0, f"stage1 build --native --gc=zgc exit ({rg.stderr[:200]!r})")


def check_hooks(exe, work, env):
    # default backend: build and run
    r = run(exe, ["build", str(HELLO), "-o", str(work / "hello_out")], cwd=work, env=env)
    expect_eq(r.returncode, 0, f"stage1 default build exit ({r.stderr[:200]!r})")
    rr = run(exe, ["run", str(HELLO)], cwd=work, env=env)
    expect_eq(rr.returncode, 0, f"stage1 run exit ({rr.stderr[:200]!r})")
    expect_eq(rr.stdout, "hello, X!\n", "stage1 run output")
    # legacy-c explicit
    rl = run(exe, ["run", str(HELLO), "--legacy-c"], cwd=work, env=env)
    expect_eq(rl.returncode, 0, "stage1 run --legacy-c exit")
    expect_eq(rl.stdout, "hello, X!\n", "stage1 run --legacy-c output")
    # wired Round 4 phase 1 backend hooks (--emit-llvm / --native / --jit;
    # --interp reserved for phase 2).
    check_native_hooks(exe, work, env)
    # GC selection: all four names accepted, bogus exits 2.
    for gc_name in ("lxr", "zgc", "greentea", "datas"):
        rg = run(exe, ["build", str(HELLO), f"--gc={gc_name}", "-o", str(work / f"gc_{gc_name}")], cwd=work, env=env)
        expect_eq(rg.returncode, 0, f"stage1 build --gc={gc_name} exit ({rg.stderr[:200]!r})")
    bad_gc = run(exe, ["build", str(HELLO), "--gc=bogus"], cwd=work, env=env)
    expect_eq(bad_gc.returncode, 2, "stage1 build --gc=bogus exit")
    expect("invalid --gc value `bogus`" in bad_gc.stderr, f"stage1 bad gc stderr: {bad_gc.stderr[:200]!r}")
    # pipeline validation + facts (x-stage1-facts-v1 from stage1_driver_facts_json)
    bad_pipe = run(exe, ["build", str(HELLO), "--pipeline", "bogus"], cwd=work, env=env)
    expect_eq(bad_pipe.returncode, 2, "stage1 build --pipeline bogus exit")
    facts = work / "facts.json"
    rf = run(exe, ["build", str(HELLO), "--pipeline", "xir-opt", "--facts", str(facts),
                   "--cache", "--no-cache", "-o", str(work / "facts_out")], cwd=work, env=env)
    expect_eq(rf.returncode, 0, f"stage1 build --pipeline/--facts exit ({rf.stderr[:200]!r})")
    expect(facts.is_file(), "stage1 --facts output missing")
    fdoc = json.loads(facts.read_text(encoding="utf-8"))
    expect_eq(fdoc.get("schema"), "x-stage1-facts-v1", f"stage1 facts schema: {fdoc.get('schema')!r}")
    pipeline_doc = fdoc.get("pipeline") or {}
    expect_eq(pipeline_doc.get("name"), "release", f"stage1 facts pipeline name: {pipeline_doc!r}")
    expect(isinstance(pipeline_doc.get("passes"), list) and len(pipeline_doc.get("passes", [])) > 0,
           f"stage1 facts pipeline passes: {pipeline_doc!r}")
    expect(any(fn.get("name") == "main" for fn in fdoc.get("functions", [])), "stage1 facts missing main")
    # xir --pipeline legacy is byte-identical to plain xir; xir-opt optimizes.
    plain_xir = run(exe, ["xir", str(HELLO)], cwd=work, env=env)
    expect_eq(plain_xir.returncode, 0, f"stage1 xir exit ({plain_xir.stderr[:200]!r})")
    legacy_xir = run(exe, ["xir", str(HELLO), "--pipeline", "legacy"], cwd=work, env=env)
    expect_eq(legacy_xir.returncode, 0, "stage1 xir --pipeline legacy exit")
    expect_eq(legacy_xir.stdout, plain_xir.stdout, "stage1 xir --pipeline legacy output")
    opt_xir = run(exe, ["xir", str(HELLO), "--pipeline", "xir-opt"], cwd=work, env=env)
    expect_eq(opt_xir.returncode, 0, f"stage1 xir --pipeline xir-opt exit ({opt_xir.stderr[:200]!r})")
    expect("function" in opt_xir.stdout, "stage1 xir --pipeline xir-opt output")
    # emit-c with --facts writes facts and emits C
    ec_facts = work / "emit_facts.json"
    ec_out = work / "emit_out.c"
    rec = run(exe, ["emit-c", str(HELLO), "-o", str(ec_out), "--facts", str(ec_facts),
                    "--pipeline", "xir-opt"], cwd=work, env=env)
    expect_eq(rec.returncode, 0, f"stage1 emit-c --facts exit ({rec.stderr[:200]!r})")
    expect(ec_out.is_file() and ec_facts.is_file(), "stage1 emit-c --facts outputs missing")
    expect(json.loads(ec_facts.read_text(encoding="utf-8")).get("schema") == "x-stage1-facts-v1",
           "stage1 emit-c facts schema")
    # cache hook: isolated X_CACHE reports miss/store then hit.
    cache_env = dict(env)
    cache_env["X_CACHE"] = str(work / "xcache")
    cexe = work / "cached_out"
    rc1 = run(exe, ["build", str(HELLO), "--cache", "-v", "-o", str(cexe)], cwd=work, env=cache_env)
    expect_eq(rc1.returncode, 0, f"stage1 build --cache first exit ({rc1.stderr[:200]!r})")
    expect("cache: miss" in rc1.stdout, f"stage1 build --cache first output: {rc1.stdout[:200]!r}")
    rc2 = run(exe, ["build", str(HELLO), "--cache", "-v", "-o", str(cexe)], cwd=work, env=cache_env)
    expect_eq(rc2.returncode, 0, f"stage1 build --cache second exit ({rc2.stderr[:200]!r})")
    expect("cache: hit" in rc2.stdout, f"stage1 build --cache second output: {rc2.stdout[:200]!r}")
    rc_run = run(exe, ["run", str(HELLO), "--cache", "-v"], cwd=work, env=cache_env)
    expect_eq(rc_run.returncode, 0, f"stage1 run --cache exit ({rc_run.stderr[:200]!r})")
    expect(rc_run.stdout.startswith("hello"), f"stage1 run --cache stdout: {rc_run.stdout[:120]!r}")
    # help mentions the hooks (build, run and diff-opt help topics)
    h = run(exe, ["build", "--help"], cwd=work, env=env)
    for needle in ("--emit-llvm", "--jit", "--interp", "--gc", "--pipeline",
                   "--facts", "--cache", "--native", "--legacy-c"):
        expect(needle in h.stdout, f"stage1 build --help missing {needle!r}")
    rh = run(exe, ["run", "--help"], cwd=work, env=env)
    for needle in ("--native", "--jit", "--interp", "--gc", "--pipeline", "--facts", "--cache"):
        expect(needle in rh.stdout, f"stage1 run --help missing {needle!r}")
    dh = run(exe, ["help", "diff-opt"], cwd=work, env=env)
    expect_eq(dh.returncode, 0, "stage1 help diff-opt exit")
    expect("diff-opt" in dh.stdout and "Usage:" in dh.stdout, "stage1 help diff-opt text")
    # diff-opt uses the pure-X driver paths via stage1 driver
    dr = run(exe, ["diff-opt", str(HELLO)], cwd=work, env=env)
    expect_eq(dr.returncode, 0, f"stage1 diff-opt in hooks exit ({dr.stderr[:200]!r})")
    expect("MATCH" in dr.stdout, "stage1 diff-opt in hooks MATCH")


def check_c_cli(exe, work, env):
    check_cc(exe, work, env)
    check_ar(exe, work, env)
    check_nm(exe, work, env)
    check_objdump(exe, work, env)
    check_strip(exe, work, env)
    return "PASS"


def check_hooks_wrap(exe, work, env):
    check_hooks(exe, work, env)
    return "PASS"


def check_backend_hooks_wrap(exe, work, env):
    check_native_hooks(exe, work, env)
    return "PASS"


def check_diff_opt_wrap(exe, work, env):
    check_diff_opt(exe, work, env)
    return "PASS"


CHECKS = [
    ("hooks/backend_gc_pipeline", check_hooks_wrap),
    ("hooks/backend_llvm_native_jit", check_backend_hooks_wrap),
    ("toolchain/c_cc_ar_nm_objdump_strip", check_c_cli),
    ("toolchain/go", check_go),
    ("toolchain/zig", check_zig),
    ("toolchain/rust_cargo", check_rust),
    ("diff_opt/compare", check_diff_opt_wrap),
]


def build_stage1(stage0, out_path, env):
    build_env = dict(env)
    build_env["X_STDLIB"] = str(STAGE1_SRC)
    r = subprocess.run(
        [str(stage0), "build", "--legacy-c", str(MAIN_SRC), "-o", str(out_path)],
        cwd=str(ROOT),
        env=build_env,
        stdout=subprocess.PIPE,
        stderr=subprocess.PIPE,
        text=True,
        encoding="utf-8",
        errors="replace",
        timeout=1800,
    )
    if r.returncode != 0 or not out_path.is_file():
        raise SystemExit(f"failed to build stage1_main.x (rc={r.returncode}):\n{r.stderr[-2000:]}")


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--exe", help="use an existing stage1 binary instead of building")
    parser.add_argument("--build-only", action="store_true", help="build stage1 and exit")
    args = parser.parse_args()

    env = clean_env()
    with tempfile.TemporaryDirectory(prefix="x_stage1_tc_") as td:
        tmp = pathlib.Path(td)
        if args.exe:
            exe = pathlib.Path(args.exe)
        elif os.environ.get("X_STAGE1_BIN"):
            exe = pathlib.Path(os.environ["X_STAGE1_BIN"])
        else:
            exe = tmp / ("stage1.exe" if os.name == "nt" else "stage1")
            print(f"building stage1_main.x with stage0 -> {exe} ...", flush=True)
            build_stage1(find_stage0(), exe, env)
            print("stage1 build OK", flush=True)
        if args.build_only:
            return 0
        passed = failed = skipped = 0
        failures = []
        for name, func in CHECKS:
            work = tmp / name.replace("/", "_")
            work.mkdir()
            try:
                status = func(exe, work, env)
            except Failure as exc:
                failed += 1
                failures.append(name)
                print(f"FAIL {name}: {exc}")
            except Exception as exc:  # one ASCII line, like run.py
                failed += 1
                failures.append(name)
                print(f"FAIL {name}: {type(exc).__name__}: {exc}")
            else:
                if status == "SKIP":
                    skipped += 1
                    print(f"SKIP {name}: host tool not found on PATH")
                else:
                    passed += 1
                    print(f"PASS {name}")
        total = passed + failed
        print(f"{passed}/{total} stage1 toolchain checks passed" + (f" ({skipped} skipped)" if skipped else ""))
        if failures:
            print("failed: " + ", ".join(failures))
        return 1 if failed else 0


if __name__ == "__main__":
    sys.exit(main())
