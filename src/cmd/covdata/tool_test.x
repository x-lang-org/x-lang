// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/covdata/tool_test.go
module main_test

import cmd.covdata as cmdcovdata
import flag
import fmt
import internal.coverage.pods
import internal.testenv
import log
import os
import path.filepath
import regexp
import strconv
import strings
import sync
import testing

// Top level tempdir for test.
let mutable test_temp_dir: string = ""

// If set, this will preserve all the tmpdir files from the test run.
let preserve_tmp = flag::bool("preservetmp", false, "keep tmpdir files for debugging")

// test_main used here so that we can leverage the test executable
// itself as a cmd/covdata executable; compare to similar usage in
// the cmd/go tests.
export function test_main(mutable m: &testing::M) {
    if os::getenv("CMDCOVDATA_TEST_RUN_MAIN") != "" {
        cmdcovdata::main()
        os::exit(0)
    }
    flag::parse()
    let (top_tmpdir, err) = os::mkdir_temp("", "cmd-covdata-test-")
    if err != nil {
        log::fatal(err)
    }
    test_temp_dir = top_tmpdir
    if not (*preserve_tmp) {
        defer os::remove_all(top_tmpdir)
    } else {
        fmt::fprintf(os::stderr, "debug: preserving tmpdir %s\n", top_tmpdir)
    }
    os::setenv("CMDCOVDATA_TEST_RUN_MAIN", "true")
    m.run()
}

let mutable tdmu = sync::Mutex {}

let mutable tdcount: integer = 0

function temp_dir(mutable t: &testing::T) -> string {
    tdmu.lock()
    let dir = filepath::join(test_temp_dir, fmt::sprintf("%03d", tdcount))
    tdcount += 1
    {
        let err = os::mkdir(dir, 0o777)
        if err != nil {
            t.common.fatal(err)
        }
    }
    defer tdmu.unlock()
    return dir
}

const DEBUGTRACE = false

function gobuild(mutable t: &testing::T, indir: string, bargs: [string]) {
    t.common.helper()
    if DEBUGTRACE {
        if indir != "" {
            t.common.logf("in dir %s: ", indir)
        }
        t.common.logf("cmd: %s %+v\n", testenv::go_tool_path(t), bargs)
    }
    let mutable cmd = testenv::command(t, testenv::go_tool_path(t), bargs...)
    cmd.dir = indir
    let (b, err) = cmd.combined_output()
    if b.length() != 0 {
        t.common.logf("## build output:\n%s", b)
    }
    if err != nil {
        t.common.fatalf("build error: %v", err)
    }
}

function emit_file(mutable t: &testing::T, dst: string, src: string) {
    let (payload, err) = os::read_file(src)
    if err != nil {
        t.common.fatalf("error reading %q: %v", src, err)
    }
    {
        let err = os::write_file(dst, payload, 0o666)
        if err != nil {
            t.common.fatalf("writing %q: %v", dst, err)
        }
    }
}

const MAIN_PKG_PATH = "prog"

function build_prog(mutable t: &testing::T, prog: string, dir: string, tag: string, flags: [string]) -> (string, string) {
    let subdir = filepath::join(dir, prog + "dir" + tag)
    {
        let err = os::mkdir(subdir, 0o777)
        if err != nil {
            t.common.fatalf("can't create outdir %s: %v", subdir, err)
        }
    }
    let depdir = filepath::join(subdir, "dep")
    {
        let err = os::mkdir(depdir, 0o777)
        if err != nil {
            t.common.fatalf("can't create outdir %s: %v", depdir, err)
        }
    }
    let insrc = filepath::join("testdata", prog + ".go")
    let src = filepath::join(subdir, prog + ".go")
    emit_file(t, src, insrc)
    let indep = filepath::join("testdata", "dep.go")
    let dep = filepath::join(depdir, "dep.go")
    emit_file(t, dep, indep)
    let mod = filepath::join(subdir, "go.mod")
    let modsrc = "\nmodule " + MAIN_PKG_PATH + "\n\ngo 1.19\n"
    {
        let err = os::write_file(mod, modsrc as [byte], 0o666)
        if err != nil {
            t.common.fatal(err)
        }
    }
    let exepath = filepath::join(subdir, prog + ".exe")
    let mutable bargs = ["build", "-cover", "-o", exepath]
    bargs = bargs.extend(flags)
    gobuild(t, subdir, bargs)
    return (exepath, subdir)
}

struct State {
    dir: string,
    exedir1: string,
    exedir2: string,
    exedir3: string,
    exepath1: string,
    exepath2: string,
    exepath3: string,
    tool: string,
    outdirs: [string; 4],
}

const DEBUG_WORK_DIR = false

export function test_cov_tool(mutable t: &testing::T) {
    testenv::must_have_go_build(t)
    let mutable dir = temp_dir(t)
    if testing::short() {
        t.common.skip()
    }
    if DEBUG_WORK_DIR {
        dir = "/tmp/qqq"
        os::remove_all(dir)
        os::mkdir(dir, 0o777)
    }
    let mutable s = State { dir: dir }
    (s.exepath1, s.exedir1) = build_prog(t, "prog1", dir, "", nil)
    (s.exepath2, s.exedir2) = build_prog(t, "prog2", dir, "", nil)
    let flags = ["-covermode=atomic"]
    (s.exepath3, s.exedir3) = build_prog(t, "prog1", dir, "atomic", flags)
    s.tool = testenv::executable(t)
    {
        let mutable i = 0
        while i < 4 {
            let d = filepath::join(dir, fmt::sprintf("covdata%d", i))
            s.outdirs[i] = d
            {
                let err = os::mkdir(d, 0o777)
                if err != nil {
                    t.common.fatalf("can't create outdir %s: %v", d, err)
                }
            }
            i += 1
        }
    }
    {
        let mutable m = 0
        while m < 2 {
            {
                let mutable k = 0
                while k < 2 {
                    let mutable args = []
                    if k != 0 {
                        args = args.appending_all(["foo", "bar"])
                    }
                    {
                        let mutable i = 0
                        while i <= k {
                            let mutable exepath = s.exepath1
                            if m != 0 {
                                exepath = s.exepath3
                            }
                            let mutable cmd = testenv::command(t, exepath, args...)
                            cmd.env = cmd.env.appending("GOCOVERDIR=" + s.outdirs[m * 2 + k])
                            let (b, err) = cmd.combined_output()
                            if b.length() != 0 {
                                t.common.logf("## instrumented run output:\n%s", b)
                            }
                            if err != nil {
                                t.common.fatalf("instrumented run error: %v", err)
                            }
                            i += 1
                        }
                    }
                    k += 1
                }
            }
            m += 1
        }
    }
    t.run("MergeSimple", function(mutable t: &testing::T) {
        t.parallel()
        test_merge_simple(t, s, s.outdirs[0], s.outdirs[1], "set")
        test_merge_simple(t, s, s.outdirs[2], s.outdirs[3], "atomic")
    })
    t.run("MergeSelect", function(mutable t: &testing::T) {
        t.parallel()
        test_merge_select(t, s, s.outdirs[0], s.outdirs[1], "set")
        test_merge_select(t, s, s.outdirs[2], s.outdirs[3], "atomic")
    })
    t.run("MergePcombine", function(mutable t: &testing::T) {
        t.parallel()
        test_merge_combine_programs(t, s)
    })
    t.run("Dump", function(mutable t: &testing::T) {
        t.parallel()
        test_dump(t, s)
    })
    t.run("Percent", function(mutable t: &testing::T) {
        t.parallel()
        test_percent(t, s)
    })
    t.run("PkgList", function(mutable t: &testing::T) {
        t.parallel()
        test_pkg_list(t, s)
    })
    t.run("Textfmt", function(mutable t: &testing::T) {
        t.parallel()
        test_textfmt(t, s)
    })
    t.run("Subtract", function(mutable t: &testing::T) {
        t.parallel()
        test_subtract(t, s)
    })
    t.run("Intersect", function(mutable t: &testing::T) {
        t.parallel()
        test_intersect(t, s, s.outdirs[0], s.outdirs[1], "set")
        test_intersect(t, s, s.outdirs[2], s.outdirs[3], "atomic")
    })
    t.run("CounterClash", function(mutable t: &testing::T) {
        t.parallel()
        test_counter_clash(t, s)
    })
    t.run("TestEmpty", function(mutable t: &testing::T) {
        t.parallel()
        test_empty(t, s)
    })
    t.run("TestCommandLineErrors", function(mutable t: &testing::T) {
        t.parallel()
        test_command_line_errors(t, s, s.outdirs[0])
    })
}

const SHOW_TOOL_INVOCATIONS = true

function run_tool_op(mutable t: &testing::T, s: State, op: string, mutable args: [string]) -> [string] {
    t.common.helper()
    args = [op].extend(args)
    if SHOW_TOOL_INVOCATIONS {
        t.common.logf("%s cmd is: %s %+v", op, s.tool, args)
    }
    let mutable cmd = testenv::command(t, s.tool, args...)
    let (b, err) = cmd.combined_output()
    if err != nil {
        fmt::fprintf(os::stderr, "## %s output: %s\n", op, b)
        t.common.fatalf("%q run error: %v", op, err)
    }
    let output = strings::trim_space(b as string)
    let mutable lines = strings::split(output, "\n")
    if lines.length() == 1 and lines[0] == "" {
        lines = nil
    }
    return lines
}

function test_dump(mutable t: &testing::T, s: State) {
    let dargs = ["-pkg=" + MAIN_PKG_PATH, "-live", "-i=" + s.outdirs[0] + "," + s.outdirs[1]]
    let lines = run_tool_op(t, s, "debugdump", dargs)
    let testpoints: [struct { tag: string, re: &regexp::Regexp }] = [struct { tag: string, re: &regexp::Regexp } { tag: "args", re: regexp::must_compile("^data file .+ GOOS=.+ GOARCH=.+ program args: .+$") }, struct { tag: string, re: &regexp::Regexp } { tag: "main package", re: regexp::must_compile("^Package path: " + MAIN_PKG_PATH + "\\s*$") }, struct { tag: string, re: &regexp::Regexp } { tag: "main function", re: regexp::must_compile("^Func: main\\s*$") }]
    let mutable bad = false
    for testpoint in testpoints {
        let mutable found = false
        for line in lines {
            {
                let m = testpoint.re.find_string_submatch(line)
                if m != nil {
                    found = true
                    break
                }
            }
        }
        if not found {
            t.common.errorf("dump output regexp match failed for %q", testpoint.tag)
            bad = true
        }
    }
    if bad {
        dumplines(lines)
    }
}

function test_percent(mutable t: &testing::T, s: State) {
    let dargs = ["-pkg=" + MAIN_PKG_PATH, "-i=" + s.outdirs[0] + "," + s.outdirs[1]]
    let lines = run_tool_op(t, s, "percent", dargs)
    let testpoints: [struct { tag: string, re: &regexp::Regexp }] = [struct { tag: string, re: &regexp::Regexp } { tag: "statement coverage percent", re: regexp::must_compile("coverage: \\d+\\.\\d% of statements\\s*$") }]
    let mutable bad = false
    for testpoint in testpoints {
        let mutable found = false
        for line in lines {
            {
                let m = testpoint.re.find_string_submatch(line)
                if m != nil {
                    found = true
                    break
                }
            }
        }
        if not found {
            t.common.errorf("percent output regexp match failed for %s", testpoint.tag)
            bad = true
        }
    }
    if bad {
        dumplines(lines)
    }
}

function test_pkg_list(mutable t: &testing::T, s: State) {
    let dargs = ["-i=" + s.outdirs[0] + "," + s.outdirs[1]]
    let mutable lines = run_tool_op(t, s, "pkglist", dargs)
    let want = [MAIN_PKG_PATH, MAIN_PKG_PATH + "/dep"]
    let mutable bad = false
    if lines.length() != 2 {
        t.common.errorf("expect pkglist to return two lines")
        bad = true
    } else {
        {
            let mutable i = 0
            while i < 2 {
                lines[i] = strings::trim_space(lines[i])
                if want[i] != lines[i] {
                    t.common.errorf("line %d want %s got %s", i, want[i], lines[i])
                    bad = true
                }
                i += 1
            }
        }
    }
    if bad {
        dumplines(lines)
    }
}

function test_textfmt(mutable t: &testing::T, s: State) {
    let outf = s.dir + "/" + "t.txt"
    let dargs = ["-pkg=" + MAIN_PKG_PATH, "-i=" + s.outdirs[0] + "," + s.outdirs[1], "-o", outf]
    let mutable lines = run_tool_op(t, s, "textfmt", dargs)
    if lines.length() != 0 {
        dumplines(lines)
        t.common.errorf("unexpected output from go tool covdata textfmt")
    }
    let (payload, err) = os::read_file(outf)
    if err != nil {
        t.common.errorf("opening %s: %v\n", outf, err)
    }
    lines = strings::split(payload as string, "\n")
    let want0 = "mode: set"
    if lines[0] != want0 {
        dumplines(lines[0..<10])
        t.common.errorf("textfmt: want %s got %s", want0, lines[0])
    }
    let want1 = MAIN_PKG_PATH + "/prog1.go:14.2,15.1 1 1"
    if lines[1] != want1 {
        dumplines(lines[0..<10])
        t.common.errorf("textfmt: want %s got %s", want1, lines[1])
    }
}

function dumplines(lines: [string]) {
    for i in 0..<lines.length() {
        fmt::fprintf(os::stderr, "%s\n", lines[i])
    }
}

struct DumpCheck {
    tag: string,
    re: &regexp::Regexp,
    negate: boolean,
    nonzero: boolean,
    zero: boolean,
}

// run_dump_checks examines the output of "go tool covdata debugdump"
// for a given output directory, looking for the presence or absence
// of specific markers.
function run_dump_checks(mutable t: &testing::T, s: State, dir: string, flags: [string], checks: [DumpCheck]) {
    let mutable dargs = ["-i", dir]
    dargs = dargs.extend(flags)
    let lines = run_tool_op(t, s, "debugdump", dargs)
    if lines.length() == 0 {
        t.common.fatalf("dump run produced no output")
    }
    let mutable bad = false
    for check in checks {
        let mutable found = false
        for line in lines {
            {
                let m = check.re.find_string_submatch(line)
                if m != nil {
                    found = true
                    if check.negate {
                        t.common.errorf("tag %q: unexpected match", check.tag)
                        bad = true
                    }
                    if check.nonzero or check.zero {
                        if m.length() < 2 {
                            t.common.errorf("tag %s: submatch failed (short m)", check.tag)
                            bad = true
                            continue
                        }
                        if m[1] == "" {
                            t.common.errorf("tag %s: submatch failed", check.tag)
                            bad = true
                            continue
                        }
                        let (i, err) = strconv::atoi(m[1])
                        if err != nil {
                            t.common.errorf("tag %s: match Atoi failed on %s", check.tag, m[1])
                            continue
                        }
                        if check.zero and i != 0 {
                            t.common.errorf("tag %s: match zero failed on %s", check.tag, m[1])
                        } else if check.nonzero and i == 0 {
                            t.common.errorf("tag %s: match nonzero failed on %s", check.tag, m[1])
                        }
                    }
                    break
                }
            }
        }
        if not found and not check.negate {
            t.common.errorf("dump output regexp match failed for %s", check.tag)
            bad = true
        }
    }
    if bad {
        fmt::printf("output from 'dump' run:\n")
        dumplines(lines)
    }
}

function test_merge_simple(mutable t: &testing::T, s: State, indir1: string, indir2: string, tag: string) {
    let outdir = filepath::join(s.dir, "simpleMergeOut" + tag)
    {
        let err = os::mkdir(outdir, 0o777)
        if err != nil {
            t.common.fatalf("can't create outdir %s: %v", outdir, err)
        }
    }
    let ins = fmt::sprintf("-i=%s,%s", indir1, indir2)
    let out = fmt::sprintf("-o=%s", outdir)
    let margs = [ins, out]
    let lines = run_tool_op(t, s, "merge", margs)
    if lines.length() != 0 {
        t.common.errorf("merge run produced %d lines of unexpected output", lines.length())
        dumplines(lines)
    }
    let (podlist, err) = pods::collect_pods([outdir], true)
    if err != nil {
        t.common.fatal(err)
    }
    if podlist.length() != 1 {
        t.common.fatalf("expected 1 pod, got %d pods", podlist.length())
    }
    let ncdfs = podlist[0].counter_data_files.length()
    if ncdfs != 1 {
        t.common.fatalf("expected 1 counter data file, got %d", ncdfs)
    }
    let testpoints: [DumpCheck] = [
        DumpCheck { tag: "first function", re: regexp::must_compile("^Func: first\\s*$") },
        DumpCheck { tag: "second function", re: regexp::must_compile("^Func: second\\s*$") },
        DumpCheck { tag: "third function", re: regexp::must_compile("^Func: third\\s*$") },
        DumpCheck { tag: "third function unit 0", re: regexp::must_compile("^0: L24:C2 -- L24:C12 NS=1 = (\\d+)$"), nonzero: true },
        DumpCheck { tag: "third function unit 1", re: regexp::must_compile("^1: L27:C2 -- L28:C10 NS=2 = (\\d+)$"), nonzero: true },
        DumpCheck { tag: "third function unit 2", re: regexp::must_compile("^2: L25:C3 -- L26:C1 NS=1 = (\\d+)$"), nonzero: true }
    ]
    let flags = ["-live", "-pkg=" + MAIN_PKG_PATH]
    run_dump_checks(t, s, outdir, flags, testpoints)
}

function test_merge_select(mutable t: &testing::T, s: State, indir1: string, indir2: string, tag: string) {
    let outdir = filepath::join(s.dir, "selectMergeOut" + tag)
    {
        let err = os::mkdir(outdir, 0o777)
        if err != nil {
            t.common.fatalf("can't create outdir %s: %v", outdir, err)
        }
    }
    let ins = fmt::sprintf("-i=%s,%s", indir1, indir2)
    let out = fmt::sprintf("-o=%s", outdir)
    let margs = ["-pkg=" + MAIN_PKG_PATH + "/dep", ins, out]
    let mutable lines = run_tool_op(t, s, "merge", margs)
    if lines.length() != 0 {
        t.common.errorf("merge run produced %d lines of unexpected output", lines.length())
        dumplines(lines)
    }
    let dargs = ["-i=" + outdir]
    lines = run_tool_op(t, s, "debugdump", dargs)
    if lines.length() == 0 {
        t.common.fatalf("dump run produced no output")
    }
    let mutable want = { "Package path: " + MAIN_PKG_PATH + "/dep": 0, "Func: Dep1": 0, "Func: PDep": 0 }
    let mutable bad = false
    for line in lines {
        {
            let (v, ok) = want[line]
            if ok {
                if v != 0 {
                    t.common.errorf("duplicate line %s", line)
                    bad = true
                    break
                }
                want[line] = 1
                continue
            }
        }
        if strings::has_prefix(line, "Func:") or strings::has_prefix(line, "Package path:") {
            t.common.errorf("unexpected line: %s", line)
            bad = true
            break
        }
    }
    if bad {
        dumplines(lines)
    }
}

function test_merge_combine_programs(mutable t: &testing::T, s: State) {
    let mutable runout = ([string; 2])::zero()
    {
        let mutable k = 0
        while k < 2 {
            runout[k] = filepath::join(s.dir, fmt::sprintf("newcovdata%d", k))
            {
                let err = os::mkdir(runout[k], 0o777)
                if err != nil {
                    t.common.fatalf("can't create outdir %s: %v", runout[k], err)
                }
            }
            let mutable args = []
            if k != 0 {
                args = args.appending_all(["foo", "bar"])
            }
            let mutable cmd = testenv::command(t, s.exepath2, args...)
            cmd.env = cmd.env.appending("GOCOVERDIR=" + runout[k])
            let (b, err) = cmd.combined_output()
            if b.length() != 0 {
                t.common.logf("## instrumented run output:\n%s", b)
            }
            if err != nil {
                t.common.fatalf("instrumented run error: %v", err)
            }
            k += 1
        }
    }
    let moutdir = filepath::join(s.dir, "mergeCombineOut")
    {
        let err = os::mkdir(moutdir, 0o777)
        if err != nil {
            t.common.fatalf("can't create outdir %s: %v", moutdir, err)
        }
    }
    let ins = fmt::sprintf("-i=%s,%s,%s,%s", s.outdirs[0], s.outdirs[1], runout[0], runout[1])
    let out = fmt::sprintf("-o=%s", moutdir)
    let margs = ["-pcombine", ins, out]
    let lines = run_tool_op(t, s, "merge", margs)
    if lines.length() != 0 {
        t.common.errorf("merge run produced unexpected output: %v", lines)
    }
    let (podlist, err) = pods::collect_pods([moutdir], true)
    if err != nil {
        t.common.fatal(err)
    }
    if podlist.length() != 1 {
        t.common.fatalf("expected 1 pod, got %d pods", podlist.length())
    }
    let ncdfs = podlist[0].counter_data_files.length()
    if ncdfs != 1 {
        t.common.fatalf("expected 1 counter data file, got %d", ncdfs)
    }
    let testpoints: [DumpCheck] = [DumpCheck { tag: "first function", re: regexp::must_compile("^Func: first\\s*$") }, DumpCheck { tag: "sixth function", re: regexp::must_compile("^Func: sixth\\s*$") }]
    let flags = ["-live", "-pkg=" + MAIN_PKG_PATH]
    run_dump_checks(t, s, moutdir, flags, testpoints)
}

function test_subtract(mutable t: &testing::T, s: State) {
    let soutdir = filepath::join(s.dir, "subtractOut")
    {
        let err = os::mkdir(soutdir, 0o777)
        if err != nil {
            t.common.fatalf("can't create outdir %s: %v", soutdir, err)
        }
    }
    let ins = fmt::sprintf("-i=%s,%s", s.outdirs[0], s.outdirs[1])
    let out = fmt::sprintf("-o=%s", soutdir)
    let sargs = [ins, out]
    let mutable lines = run_tool_op(t, s, "subtract", sargs)
    if lines.length() != 0 {
        t.common.errorf("subtract run produced unexpected output: %+v", lines)
    }
    let dargs = ["-pkg=" + MAIN_PKG_PATH, "-live", "-i=" + soutdir]
    lines = run_tool_op(t, s, "debugdump", dargs)
    if lines.length() == 0 {
        t.common.errorf("dump run produced no output")
    }
    let testpoints: [DumpCheck] = [
        DumpCheck { tag: "first function", re: regexp::must_compile("^Func: first\\s*$") },
        DumpCheck { tag: "dep function", re: regexp::must_compile("^Func: Dep1\\s*$") },
        DumpCheck { tag: "third function", re: regexp::must_compile("^Func: third\\s*$") },
        DumpCheck { tag: "third function unit 0", re: regexp::must_compile("^0: L24:C2 -- L24:C12 NS=1 = (\\d+)$"), zero: true },
        DumpCheck { tag: "third function unit 1", re: regexp::must_compile("^1: L27:C2 -- L28:C10 NS=2 = (\\d+)$"), nonzero: true },
        DumpCheck { tag: "third function unit 2", re: regexp::must_compile("^2: L25:C3 -- L26:C1 NS=1 = (\\d+)$"), zero: true }
    ]
    let flags = []
    run_dump_checks(t, s, soutdir, flags, testpoints)
}

function test_intersect(mutable t: &testing::T, s: State, indir1: string, indir2: string, tag: string) {
    let ioutdir = filepath::join(s.dir, "intersectOut" + tag)
    {
        let err = os::mkdir(ioutdir, 0o777)
        if err != nil {
            t.common.fatalf("can't create outdir %s: %v", ioutdir, err)
        }
    }
    let ins = fmt::sprintf("-i=%s,%s", indir1, indir2)
    let out = fmt::sprintf("-o=%s", ioutdir)
    let sargs = [ins, out]
    let mutable lines = run_tool_op(t, s, "intersect", sargs)
    if lines.length() != 0 {
        t.common.errorf("intersect run produced unexpected output: %+v", lines)
    }
    let dargs = ["-pkg=" + MAIN_PKG_PATH, "-live", "-i=" + ioutdir]
    lines = run_tool_op(t, s, "debugdump", dargs)
    if lines.length() == 0 {
        t.common.errorf("dump run produced no output")
    }
    let testpoints: [DumpCheck] = [DumpCheck { tag: "first function", re: regexp::must_compile("^Func: first\\s*$"), negate: true }, DumpCheck { tag: "third function", re: regexp::must_compile("^Func: third\\s*$") }]
    let flags = ["-live"]
    run_dump_checks(t, s, ioutdir, flags, testpoints)
}

function test_counter_clash(mutable t: &testing::T, s: State) {
    let ccoutdir = filepath::join(s.dir, "ccOut")
    {
        let err = os::mkdir(ccoutdir, 0o777)
        if err != nil {
            t.common.fatalf("can't create outdir %s: %v", ccoutdir, err)
        }
    }
    let ins = fmt::sprintf("-i=%s,%s", s.outdirs[0], s.outdirs[3])
    let mutable out = fmt::sprintf("-o=%s", ccoutdir)
    let mutable args = ([string])::with_length(0).appending_all(["merge", ins, out, "-pcombine"])
    if DEBUGTRACE {
        t.common.logf("cc merge command is %s %v\n", s.tool, args)
    }
    let mutable cmd = testenv::command(t, s.tool, args...)
    let (mutable b, mutable err) = cmd.combined_output()
    t.common.logf("%% output: %s\n", b as string)
    if err != nil {
        t.common.fatalf("clash merge failed: %v", err)
    }
    out = "-o=" + filepath::join(ccoutdir, "file.txt")
    args = ([string])::with_length(0).appending_all(["textfmt", ins, out])
    if DEBUGTRACE {
        t.common.logf("clash textfmt command is %s %v\n", s.tool, args)
    }
    cmd = testenv::command(t, s.tool, args...)
    (b, err) = cmd.combined_output()
    t.common.logf("%% output: %s\n", b as string)
    if err == nil {
        t.common.fatalf("expected mode clash")
    }
    let got = b as string
    let want = "counter mode clash while reading meta-data"
    if not strings::contains(got, want) {
        t.common.errorf("counter clash textfmt: wanted %s got %s", want, got)
    }
}

function test_empty(mutable t: &testing::T, s: State) {
    let empty = filepath::join(s.dir, "empty")
    {
        let err = os::mkdir(empty, 0o777)
        if err != nil {
            t.common.fatalf("can't create dir %s: %v", empty, err)
        }
    }
    let eoutdir = filepath::join(s.dir, "emptyOut")
    {
        let err = os::mkdir(eoutdir, 0o777)
        if err != nil {
            t.common.fatalf("can't create outdir %s: %v", eoutdir, err)
        }
    }
    let scenarios: [struct { tag: string, args: [string] }] = [
        struct { tag: string, args: [string] } { tag: "merge", args: ["merge", "-o", eoutdir] },
        struct { tag: string, args: [string] } { tag: "textfmt", args: ["textfmt", "-o", filepath::join(eoutdir, "foo.txt")] },
        struct { tag: string, args: [string] } { tag: "func", args: ["func"] },
        struct { tag: string, args: [string] } { tag: "pkglist", args: ["pkglist"] },
        struct { tag: string, args: [string] } { tag: "debugdump", args: ["debugdump"] },
        struct { tag: string, args: [string] } { tag: "percent", args: ["percent"] }
    ]
    for x in scenarios {
        let ins = fmt::sprintf("-i=%s", empty)
        let mutable args = ([string])::with_length(0).extend(x.args)
        args = args.appending(ins)
        if false {
            t.common.logf("cmd is %s %v\n", s.tool, args)
        }
        let mutable cmd = testenv::command(t, s.tool, args...)
        let (b, err) = cmd.combined_output()
        t.common.logf("%% output: %s\n", b as string)
        if err != nil {
            t.common.fatalf("command %s %+v failed with %v", s.tool, x.args, err)
        }
    }
}

function test_command_line_errors(mutable t: &testing::T, s: State, outdir: string) {
    let eoutdir = filepath::join(s.dir, "errorsOut")
    {
        let err = os::mkdir(eoutdir, 0o777)
        if err != nil {
            t.common.fatalf("can't create outdir %s: %v", eoutdir, err)
        }
    }
    let scenarios: [struct { tag: string, args: [string], exp: string }] = [struct { tag: string, args: [string], exp: string } { tag: "input missing", args: ["merge", "-o", eoutdir, "-i", "not there"], exp: "error: reading inputs: " }, struct { tag: string, args: [string], exp: string } { tag: "badv", args: ["textfmt", "-i", outdir, "-v=abc"] }]
    for x in scenarios {
        let args = ([string])::with_length(0).extend(x.args)
        if false {
            t.common.logf("cmd is %s %v\n", s.tool, args)
        }
        let mutable cmd = testenv::command(t, s.tool, args...)
        let (b, err) = cmd.combined_output()
        if err == nil {
            t.common.logf("%% output: %s\n", b as string)
            t.common.fatalf("command %s %+v unexpectedly succeeded", s.tool, x.args)
        } else {
            if not strings::contains(b as string, x.exp) {
                t.common.fatalf("command %s %+v:\ngot:\n%s\nwanted to see: %v\n", s.tool, x.args, b as string, x.exp)
            }
        }
    }
}
