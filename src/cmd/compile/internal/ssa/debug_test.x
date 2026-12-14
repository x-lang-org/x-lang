// Copyright 2017 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/compile/internal/ssa/debug_test.go
module ssa_test

import flag
import fmt
import internal.testenv
import io
import os
import os.exec
import path.filepath
import regexp
import runtime
import strconv
import strings
import testing
import time
import unsafe as _

let update = flag::bool_val("u", false, "update test reference files")

let verbose = flag::bool_val("v", false, "print debugger interactions (very verbose)")

let dryrun = flag::bool_val("n", false, "just print the command line and first debugging bits")

//go:linkname use_gdb cmd/compile/internal/ssa.useGdb
let use_gdb = flag::bool_val("g", false, "use Gdb instead of Delve (dlv), use gdb reference files")

let force = flag::bool_val("f", false, "force run under not linux-amd64; also do not use tempdir")

let repeats = flag::bool_val("r", false, "detect repeats in debug steps and don't ignore them")

let inlines = flag::bool_val("i", false, "do inlining for gdb (makes testing flaky till inlining info is correct)")

//go:linkname hex_re cmd/compile/internal/ssa.hexRe
let mutable hex_re = regexp::must_compile("0x[a-zA-Z0-9]+")

//go:linkname num_re cmd/compile/internal/ssa.numRe
let mutable num_re = regexp::must_compile("-?\\d+")

//go:linkname string_re cmd/compile/internal/ssa.stringRe
let mutable string_re = regexp::must_compile("([^\\\"]|(\\.))*")

//go:linkname leading_dollar_number_re cmd/compile/internal/ssa.leadingDollarNumberRe
let mutable leading_dollar_number_re = regexp::must_compile("^[$]\\d+")

//go:linkname opt_out_gdb_re cmd/compile/internal/ssa.optOutGdbRe
let mutable opt_out_gdb_re = regexp::must_compile("[<]optimized out[>]")

//go:linkname number_colon_re cmd/compile/internal/ssa.numberColonRe
let mutable number_colon_re = regexp::must_compile("^ *\\d+:")

let mutable gdb = "gdb"

let mutable debugger = "dlv"

let gogcflags = os::getenv("GO_GCFLAGS")

//go:linkname optimized_libs cmd/compile/internal/ssa.optimizedLibs
// optimized_libs usually means "not running in a noopt test builder".
let optimized_libs = not strings::contains(gogcflags, "-N") and not strings::contains(gogcflags, "-l")

//go:linkname test_nexting cmd/compile/internal/ssa.TestNexting
// test_nexting go-builds a file, then uses a debugger (default delve, optionally gdb)
// to next through the generated executable, recording each line landed at, and
// then compares those lines with reference file(s).
// Flag -u updates the reference file(s).
// Flag -g changes the debugger to gdb (and uses gdb-specific reference files)
// Flag -v is ever-so-slightly verbose.
// Flag -n is for dry-run, and prints the shell and first debug commands.
// Because this test (combined with existing compiler deficiencies) is flaky,
// for gdb-based testing by default inlining is disabled
// (otherwise output depends on library internals)
// and for both gdb and dlv by default repeated lines in the next stream are ignored
// (because this appears to be timing-dependent in gdb, and the cleanest fix is in code common to gdb and dlv).
// Also by default, any source code outside of .../testdata/ is not mentioned
// in the debugging histories.  This deals both with inlined library code once
// the compiler is generating clean inline records, and also deals with
// runtime code between return from main and process exit.  This is hidden
// so that those files (in the runtime/library) can change without affecting
// this test.
// These choices can be reversed with -i (inlining on) and -r (repeats detected) which
// will also cause their own failures against the expected outputs.  Note that if the compiler
// and debugger were behaving properly, the inlined code and repeated lines would not appear,
// so the expected output is closer to what we hope to see, though it also encodes all our
// current bugs.
// The file being tested may contain comments of the form
// //DBG-TAG=(v1,v2,v3)
// where DBG = {gdb,dlv} and TAG={dbg,opt}
// each variable may optionally be followed by a / and one or more of S,A,N,O
// to indicate normalization of Strings, (hex) addresses, and numbers.
// "O" is an explicit indication that we expect it to be optimized out.
// For example:
// if os.Args.length() > 1 { //gdb-dbg=(hist/A,cannedInput/A) //dlv-dbg=(hist/A,cannedInput/A)
// TODO: not implemented for Delve yet, but this is the plan
// After a compiler change that causes a difference in the debug behavior, check
// to see if it is sensible or not, and if it is, update the reference files with
// go test debug_test.go -args -u
// (for Delve)
// go test debug_test.go -args -u -d
export function test_nexting(mutable t: &testing::T) {
    testenv::skip_flaky(t, 37404)
    let mutable skip_reasons = ""
    if testing::short() {
        skip_reasons = "not run in short mode; "
    }
    testenv::must_have_go_build(t)
    if *use_gdb and not (*force) and not (runtime::GOOS == "linux" and runtime::GOARCH == "amd64") {
        skip_reasons += "not run when testing gdb (-g) unless forced (-f) or linux-amd64; "
    }
    if not (*use_gdb) and not (*force) and testenv::builder() == "linux-386-longtest" {
        skip_reasons += "not run when testing delve on linux-386-longtest builder unless forced (-f); "
    }
    if *use_gdb {
        debugger = "gdb"
        let (_, mutable err) = exec::look_path(gdb)
        if err != nil {
            if runtime::GOOS != "darwin" {
                skip_reasons += "not run because gdb not on path; "
            } else {
                (_, err) = exec::look_path("ggdb")
                if err != nil {
                    skip_reasons += "not run because gdb (and also ggdb) request by -g option not on path; "
                } else {
                    gdb = "ggdb"
                }
            }
        }
    } else {
        debugger = "dlv"
        let (_, err) = exec::look_path("dlv")
        if err != nil {
            skip_reasons += "not run because dlv not on path; "
        }
    }
    if skip_reasons != "" {
        t.skip(skip_reasons[..<skip_reasons.length() - 2])
    }
    let mutable opt_flags = ""
    let dbg_flags = "-N -l"
    if *use_gdb and not (*inlines) {
        opt_flags += " -l"
    }
    let mutable moreargs: [string] = []
    if *use_gdb and (runtime::GOOS == "darwin" or runtime::GOOS == "windows") {
        moreargs = moreargs.appending("-ldflags=-compressdwarf=false")
    }
    sub_test(t, debugger + "-dbg", "hist", dbg_flags, moreargs...)
    sub_test(t, debugger + "-dbg", "scopes", dbg_flags, moreargs...)
    sub_test(t, debugger + "-dbg", "i22558", dbg_flags, moreargs...)
    sub_test(t, debugger + "-dbg-race", "i22600", dbg_flags, moreargs.appending("-race")...)
    opt_sub_test(t, debugger + "-opt", "hist", opt_flags, 1000, moreargs...)
    opt_sub_test(t, debugger + "-opt", "scopes", opt_flags, 1000, moreargs...)
    skip_sub_test(t, debugger + "-opt", "infloop", opt_flags, 10, moreargs...)
}

//go:linkname sub_test cmd/compile/internal/ssa.subTest
// sub_test creates a subtest that compiles basename.go with the specified gcflags and additional compiler arguments,
// then runs the debugger on the resulting binary, with any comment-specified actions matching tag triggered.
function sub_test(mutable t: &testing::T, tag: string, basename: string, gcflags: string, moreargs: [string]...) {
    t.run(tag + "-" + basename, function(mutable t: &testing::T) {
        if t.name() == "TestNexting/gdb-dbg-i22558" {
            testenv::skip_flaky(t, 31263)
        }
        test_nexting_inner(t, basename, tag, gcflags, 1000, moreargs...)
    })
}

//go:linkname skip_sub_test cmd/compile/internal/ssa.skipSubTest
// skip_sub_test is the same as subTest except that it skips the test if execution is not forced (-f)
function skip_sub_test(mutable t: &testing::T, tag: string, basename: string, gcflags: string, count: integer, moreargs: [string]...) {
    t.run(tag + "-" + basename, function(mutable t: &testing::T) {
        if *force {
            test_nexting_inner(t, basename, tag, gcflags, count, moreargs...)
        } else {
            t.skip("skipping flaky test because not forced (-f)")
        }
    })
}

//go:linkname opt_sub_test cmd/compile/internal/ssa.optSubTest
// opt_sub_test is the same as subTest except that it skips the test if the runtime and libraries
// were not compiled with optimization turned on.  (The skip may not be necessary with Go 1.10 and later)
function opt_sub_test(mutable t: &testing::T, tag: string, basename: string, gcflags: string, count: integer, moreargs: [string]...) {
    t.run(tag + "-" + basename, function(mutable t: &testing::T) {
        if *force or optimized_libs {
            test_nexting_inner(t, basename, tag, gcflags, count, moreargs...)
        } else {
            t.skip("skipping for unoptimized stdlib/runtime")
        }
    })
}

//go:linkname test_nexting_inner cmd/compile/internal/ssa.testNexting
function test_nexting_inner(mutable t: &testing::T, base: string, tag: string, gcflags: string, count: integer, more_args: [string]...) {
    let testbase = filepath::join("testdata", base) + "." + tag
    let mutable tmpbase = filepath::join("testdata", "test-" + base + "." + tag)
    if not (*force) {
        let tmpdir = t.temp_dir()
        tmpbase = filepath::join(tmpdir, "test-" + base + "." + tag)
        if *verbose {
            fmt::printf("Tempdir is %s\n", tmpdir)
        }
    }
    let exe = tmpbase
    let mutable run_go_args = ["build", "-o", exe, "-gcflags=all=" + gcflags]
    run_go_args = run_go_args.extend(more_args)
    run_go_args = run_go_args.appending(filepath::join("testdata", base + ".go"))
    run_go(t, "", run_go_args...)
    let nextlog = testbase + ".nexts"
    let tmplog = tmpbase + ".nexts"
    let mutable dbg: Dbgr = nil
    if *use_gdb {
        dbg = new_gdb(t, tag, exe)
    } else {
        dbg = new_delve(t, tag, exe)
    }
    let mutable h1 = run_dbgr(dbg, count)
    if *dryrun {
        fmt::printf("# Tag for above is %s\n", dbg.tag())
        return
    }
    if *update {
        h1.write(nextlog)
    } else {
        let mutable h0 = &NextHist {}
        h0.read(nextlog)
        if not h0.equals(h1) {
            h1.write(tmplog)
            let mutable cmd = testenv::command(t, "diff", "-u", nextlog, tmplog)
            let line = as_command_line("", cmd)
            let (bytes, err) = cmd.combined_output()
            if err != nil and bytes.length() == 0 {
                t.fatalf("step/next histories differ, diff command %s failed with error=%v", line, err)
            }
            t.fatalf("step/next histories differ, diff=\n%s", bytes as string)
        }
    }
}

interface Dbgr {
    private function start()
    private function stepnext(s: string) -> boolean
    private function quit()
    private function hist() -> &NextHist
    private function tag() -> string
}

//go:linkname run_dbgr cmd/compile/internal/ssa.runDbgr
function run_dbgr(dbg: Dbgr, max_next: integer) -> &NextHist {
    dbg.start()
    if *dryrun {
        return nil
    }
    {
        let mutable i = 0
        while i < max_next {
            if not dbg.stepnext("n") {
                break
            }
            i += 1
        }
    }
    dbg.quit()
    let h = dbg.hist()
    return h
}

//go:linkname run_go cmd/compile/internal/ssa.runGo
function run_go(mutable t: &testing::T, dir: string, args: [string]...) -> string {
    let mutable stdout = strings::Builder {}
    let mutable stderr = strings::Builder {}
    let mutable cmd = testenv::command(t, testenv::go_tool_path(t), args...)
    cmd.dir = dir
    if *dryrun {
        fmt::printf("%s\n", as_command_line("", cmd))
        return ""
    }
    cmd.stdout = &stdout
    cmd.stderr = &stderr
    {
        let err = cmd.run()
        if err != nil {
            t.fatalf("error running cmd (%s): %v\nstdout:\n%sstderr:\n%s\n", as_command_line("", cmd), err, stdout.string(), stderr.string())
        }
    }
    {
        let s = stderr.string()
        if s != "" {
            t.fatalf("Stderr = %s\nWant empty", s)
        }
    }
    return stdout.string()
}

// Tstring provides two strings, o (stdout) and e (stderr)
struct Tstring {
    o: string,
    e: string,
}

export function (t: Tstring).string() -> string {
    return t.o + t.e
}

struct Pos {
    line: uint32,
    file: uint8,
}

struct NextHist {
    f2i: {string: uint8},
    fs: [string],
    ps: [Pos],
    texts: [string],
    vars: [[string]],
}

function (h: &NextHist).write(filename: string) {
    let (mutable file, err) = os::create(filename)
    if err != nil {
        panic(fmt::sprintf("Problem opening %s, error %v\n", filename, err))
    }
    defer file.close()
    let mutable lastfile: uint8 = 0
    for (i, x) in h.texts {
        let p = h.ps[i]
        if lastfile != p.file {
            fmt::fprintf(file, "  %s\n", h.fs[p.file - 1])
            lastfile = p.file
        }
        fmt::fprintf(file, "%d:%s\n", p.line, x)
        for y in h.vars[i] {
            y = strings::trim_space(y)
            fmt::fprintf(file, "%s\n", y)
        }
    }
    file.close()
}

function (mutable h: &NextHist).read(filename: string) {
    h.f2i = ({string: uint8})::new()
    let (bytes, err) = os::read_file(filename)
    if err != nil {
        panic(fmt::sprintf("Problem reading %s, error %v\n", filename, err))
    }
    let mutable lastfile: string = ""
    let lines = strings::split(bytes as string, "\n")
    for (i, l) in lines {
        if l.length() > 0 and l[0] != '#' {
            if l[0] == ' ' {
                lastfile = strings::trim_space(l)
            } else if number_colon_re.match_string(l) {
                let colon_pos = strings::index(l, ":")
                if colon_pos == -1 {
                    panic(fmt::sprintf("Line %d (%s) in file %s expected to contain '<number>:' but does not.\n", i + 1, l, filename))
                }
                h.add(lastfile, l[0..<colon_pos], l[colon_pos + 1..])
            } else {
                h.add_var(l)
            }
        }
    }
}

// NextHist.add appends file (name), line (number) and text (string) to the history,
// provided that the file+line combo does not repeat the previous position,
// and provided that the file is within the testdata directory.  The return
// value indicates whether the append occurred.
function (mutable h: &NextHist).add(file: string, mutable line: string, text: string) -> boolean {
    if not (*inlines) and not strings::contains(file, "/testdata/") {
        return false
    }
    let mutable fi = h.f2i[file]
    if fi == 0 {
        h.fs = h.fs.appending(file)
        fi = h.fs.length() as uint8
        h.f2i[file] = fi
    }
    line = strings::trim_space(line)
    let mutable li: integer = 0
    let mutable err: Error = nil
    if line != "" {
        (li, err) = strconv::atoi(line)
        if err != nil {
            panic(fmt::sprintf("Non-numeric line: %s, error %v\n", line, err))
        }
    }
    let l = h.ps.length()
    let p = Pos { line: li as uint32, file: fi }
    if l == 0 or *repeats or h.ps[l - 1] != p {
        h.ps = h.ps.appending(p)
        h.texts = h.texts.appending(text)
        h.vars = h.vars.appending([])
        return true
    }
    return false
}

function (mutable h: &NextHist).add_var(text: string) {
    let l = h.texts.length()
    h.vars[l - 1] = h.vars[l - 1].appending(text)
}

//go:linkname invert_map_su8 cmd/compile/internal/ssa.invertMapSU8
function invert_map_su8(hf2i: {string: uint8}) -> {uint8: string} {
    let mutable hi2f = ({uint8: string})::new()
    for (hs, i) in hf2i {
        hi2f[i] = hs
    }
    return hi2f
}

function (h: &NextHist).equals(k: &NextHist) -> boolean {
    if h.f2i.length() != k.f2i.length() {
        return false
    }
    if h.ps.length() != k.ps.length() {
        return false
    }
    let hi2f = invert_map_su8(h.f2i)
    let ki2f = invert_map_su8(k.f2i)
    for (i, hs) in hi2f {
        if hs != ki2f[i] {
            return false
        }
    }
    for (i, x) in h.ps {
        if k.ps[i] != x {
            return false
        }
    }
    for (i, hv) in h.vars {
        let kv = k.vars[i]
        if hv.length() != kv.length() {
            return false
        }
        for (j, hvt) in hv {
            if hvt != kv[j] {
                return false
            }
        }
    }
    return true
}

//go:linkname canon_file_name cmd/compile/internal/ssa.canonFileName
// canon_file_name strips everything before "/src/" from a filename.
// This makes file names portable across different machines,
// home directories, and temporary directories.
function canon_file_name(mutable f: string) -> string {
    let i = strings::index(f, "/src/")
    if i != -1 {
        f = f[i + 1..]
    }
    return f
}

struct DelveState {
    cmd: &exec::Cmd,
    tagg: string,
    io_state: &IoState,
    at_line_re: &regexp::Regexp,
    func_file_line_p_cre: &regexp::Regexp,
    line: string,
    file: string,
    function: string,
}

function (self_recv: DelveState).hist() -> &NextHist {
    return self_recv.io_state.hist()
}

function (self_recv: DelveState).read_expecting(millis: integer, interline_timeout: integer, expected_re: string) -> Tstring {
    return self_recv.io_state.read_expecting(millis, interline_timeout, expected_re)
}

function (self_recv: DelveState).read_simple_expecting(expected_re: string) -> Tstring {
    return self_recv.io_state.read_simple_expecting(expected_re)
}

function (self_recv: DelveState).write_read(ss: string) -> Tstring {
    return self_recv.io_state.write_read(ss)
}

function (self_recv: DelveState).write_read_expect(ss: string, expect_re: string) -> Tstring {
    return self_recv.io_state.write_read_expect(ss, expect_re)
}

//go:linkname new_delve cmd/compile/internal/ssa.newDelve
function new_delve(t: testing::TB, tag: string, executable: string, args: [string]...) -> Dbgr {
    let mutable cmd = testenv::command(t, "dlv", "exec", executable)
    cmd.env = replace_env(cmd.env, "TERM", "dumb")
    if args.length() > 0 {
        cmd.args = cmd.args.appending("--")
        cmd.args = cmd.args.extend(args)
    }
    let mutable s = &DelveState { tagg: tag, cmd: cmd }
    s.at_line_re = regexp::must_compile("\n=>[[:space:]]+[0-9]+:(.*)")
    s.func_file_line_p_cre = regexp::must_compile("> ([^ ]+) ([^:]+):([0-9]+) .*[(]PC: (0x[a-z0-9]+)[)]\n")
    s.io_state = new_io_state(s.cmd)
    return s
}

function (s: &DelveState).tag() -> string {
    return s.tagg
}

function (mutable s: &DelveState).stepnext(ss: string) -> boolean {
    let x = s.io_state.write_read_expect(ss + "\n", "[(]dlv[)] ")
    let excerpts = s.at_line_re.find_string_submatch(x.o)
    let locations = s.func_file_line_p_cre.find_string_submatch(x.o)
    let mutable excerpt = ""
    if excerpts.length() > 1 {
        excerpt = excerpts[1]
    }
    if locations.length() > 0 {
        let fn = canon_file_name(locations[2])
        if *verbose {
            if s.file != fn {
                fmt::printf("%s\n", locations[2])
            }
            fmt::printf("  %s\n", locations[3])
        }
        s.line = locations[3]
        s.file = fn
        s.function = locations[1]
        s.io_state.history.add(s.file, s.line, excerpt)
        return true
    }
    if *verbose {
        fmt::printf("DID NOT MATCH EXPECTED NEXT OUTPUT\nO='%s'\nE='%s'\n", x.o, x.e)
    }
    return false
}

function (mutable s: &DelveState).start() {
    if *dryrun {
        fmt::printf("%s\n", as_command_line("", s.cmd))
        fmt::printf("b main.test\n")
        fmt::printf("c\n")
        return
    }
    let err = s.cmd.start()
    if err != nil {
        let line = as_command_line("", s.cmd)
        panic(fmt::sprintf("There was an error [start] running '%s', %v\n", line, err))
    }
    s.io_state.read_expecting(-1, 5000, "Type 'help' for list of commands.")
    s.io_state.write_read_expect("b main.test\n", "[(]dlv[)] ")
    s.stepnext("c")
}

function (mutable s: &DelveState).quit() {
    expect("", s.io_state.write_read("q\n"))
}

struct GdbState {
    cmd: &exec::Cmd,
    tagg: string,
    args: [string],
    io_state: &IoState,
    at_line_re: &regexp::Regexp,
    func_file_line_p_cre: &regexp::Regexp,
    line: string,
    file: string,
    function: string,
}

function (self_recv: GdbState).hist() -> &NextHist {
    return self_recv.io_state.hist()
}

function (self_recv: GdbState).read_expecting(millis: integer, interline_timeout: integer, expected_re: string) -> Tstring {
    return self_recv.io_state.read_expecting(millis, interline_timeout, expected_re)
}

function (self_recv: GdbState).read_simple_expecting(expected_re: string) -> Tstring {
    return self_recv.io_state.read_simple_expecting(expected_re)
}

function (self_recv: GdbState).write_read(ss: string) -> Tstring {
    return self_recv.io_state.write_read(ss)
}

function (self_recv: GdbState).write_read_expect(ss: string, expect_re: string) -> Tstring {
    return self_recv.io_state.write_read_expect(ss, expect_re)
}

//go:linkname new_gdb cmd/compile/internal/ssa.newGdb
function new_gdb(t: testing::TB, tag: string, executable: string, args: [string]...) -> Dbgr {
    let mutable cmd = testenv::command(t, gdb, "-nx", "-iex", fmt::sprintf("add-auto-load-safe-path %s/src/runtime", runtime::goroot()), "-ex", "set startup-with-shell off", executable)
    cmd.env = replace_env(cmd.env, "TERM", "dumb")
    let mutable s = &GdbState { tagg: tag, cmd: cmd, args: args }
    s.at_line_re = regexp::must_compile("(^|\n)([0-9]+)(.*)")
    s.func_file_line_p_cre = regexp::must_compile("([^ ]+) [(][^)]*[)][ \\t\\n]+at ([^:]+):([0-9]+)")
    s.io_state = new_io_state(s.cmd)
    return s
}

function (s: &GdbState).tag() -> string {
    return s.tagg
}

function (mutable s: &GdbState).start() {
    let mutable run = "run"
    for a in s.args {
        run += " " + a
    }
    if *dryrun {
        fmt::printf("%s\n", as_command_line("", s.cmd))
        fmt::printf("tbreak main.test\n")
        fmt::printf("%s\n", run)
        return
    }
    let err = s.cmd.start()
    if err != nil {
        let line = as_command_line("", s.cmd)
        panic(fmt::sprintf("There was an error [start] running '%s', %v\n", line, err))
    }
    s.io_state.read_simple_expecting("[(]gdb[)] ")
    let x = s.io_state.write_read_expect("b main.test\n", "[(]gdb[)] ")
    expect("Breakpoint [0-9]+ at", x)
    s.stepnext(run)
}

function (mutable s: &GdbState).stepnext(ss: string) -> boolean {
    let x = s.io_state.write_read_expect(ss + "\n", "[(]gdb[)] ")
    let excerpts = s.at_line_re.find_string_submatch(x.o)
    let locations = s.func_file_line_p_cre.find_string_submatch(x.o)
    let mutable excerpt = ""
    let mutable added_line = false
    if excerpts.length() == 0 and locations.length() == 0 {
        if *verbose {
            fmt::printf("DID NOT MATCH %s", x.o)
        }
        return false
    }
    if excerpts.length() > 0 {
        excerpt = excerpts[3]
    }
    if locations.length() > 0 {
        let fn = canon_file_name(locations[2])
        if *verbose {
            if s.file != fn {
                fmt::printf("%s\n", locations[2])
            }
            fmt::printf("  %s\n", locations[3])
        }
        s.line = locations[3]
        s.file = fn
        s.function = locations[1]
        added_line = s.io_state.history.add(s.file, s.line, excerpt)
    }
    if excerpts.length() > 0 {
        if *verbose {
            fmt::printf("  %s\n", excerpts[2])
        }
        s.line = excerpts[2]
        added_line = s.io_state.history.add(s.file, s.line, excerpt)
    }
    if not added_line {
        return true
    }
    let vars = vars_to_print(excerpt, "//" + s.tag() + "=(")
    for v in vars {
        let response = print_variable_and_normalize(v, function(v: string) -> string {
            return s.io_state.write_read_expect("p " + v + "\n", "[(]gdb[)] ").string()
        })
        s.io_state.history.add_var(response)
    }
    return true
}

//go:linkname print_variable_and_normalize cmd/compile/internal/ssa.printVariableAndNormalize
// print_variable_and_normalize extracts any slash-indicated normalizing requests from the variable
// name, then uses printer to get the value of the variable from the debugger, and then
// normalizes and returns the response.
function print_variable_and_normalize(mutable v: string, printer: (string) -> string) -> string {
    let slash_index = strings::index(v, "/")
    let mutable substitutions = ""
    if slash_index != -1 {
        substitutions = v[slash_index..]
        v = v[..<slash_index]
    }
    let mutable response = printer(v)
    let dollar = strings::index(response, "$")
    let mutable cr = strings::index(response, "\n")
    if dollar == -1 {
        if cr == -1 {
            response = strings::trim_space(response)
            response = strings::replace_all(response, "\n", "<BR>")
            return "$ Malformed response " + response
        }
        response = strings::trim_space(response[..<cr])
        return "$ " + response
    }
    if cr == -1 {
        cr = response.length()
    }
    response = strings::trim_space(response[dollar..<cr])
    response = leading_dollar_number_re.replace_all_string(response, v)
    if strings::contains(substitutions, "A") {
        response = hex_re.replace_all_string(response, "<A>")
    }
    if strings::contains(substitutions, "N") {
        response = num_re.replace_all_string(response, "<N>")
    }
    if strings::contains(substitutions, "S") {
        response = string_re.replace_all_string(response, "<S>")
    }
    if strings::contains(substitutions, "O") {
        response = opt_out_gdb_re.replace_all_string(response, "<Optimized out, as expected>")
    }
    return response
}

//go:linkname vars_to_print cmd/compile/internal/ssa.varsToPrint
// vars_to_print takes a source code line, and extracts the comma-separated variable names
// found between lookfor and the next ")".
// For example, if line includes "... //gdb-foo=(v1,v2,v3)" and
// lookfor="//gdb-foo=(", then varsToPrint returns ["v1", "v2", "v3"]
function vars_to_print(line: string, lookfor: string) -> [string] {
    let mutable vars: [string] = nil
    if strings::contains(line, lookfor) {
        let x = line[strings::index(line, lookfor) + lookfor.length()..]
        let end = strings::index(x, ")")
        if end == -1 {
            panic(fmt::sprintf("Saw variable list begin %s in %s but no closing ')'", lookfor, line))
        }
        vars = strings::split(x[..<end], ",")
        for (i, y) in vars {
            vars[i] = strings::trim_space(y)
        }
    }
    return vars
}

function (mutable s: &GdbState).quit() {
    let response = s.io_state.write_read("q\n")
    if strings::contains(response.o, "Quit anyway? (y or n)") {
        defer function() {
            {
                let r = recover()
                if r != nil {
                    {
                        let (s, ok) = try_as<string>(r)
                        if not (ok and strings::contains(s, "'Y\n'")) {
                            fmt::printf("Expected a broken pipe panic, but saw the following panic instead")
                            panic(r)
                        }
                    }
                }
            }
        }()
        s.io_state.write_read("Y\n")
    }
}

struct IoState {
    stdout: io::ReadCloser,
    stderr: io::ReadCloser,
    stdin: io::WriteCloser,
    out_chan: Channel<string>,
    err_chan: Channel<string>,
    last: Tstring,
    history: &NextHist,
}

//go:linkname new_io_state cmd/compile/internal/ssa.newIoState
function new_io_state(mutable cmd: &exec::Cmd) -> &IoState {
    let mutable err: Error = nil
    let mutable s = &IoState {}
    s.history = &NextHist {}
    s.history.f2i = ({string: uint8})::new()
    (s.stdout, err) = cmd.stdout_pipe()
    let line = as_command_line("", cmd)
    if err != nil {
        panic(fmt::sprintf("There was an error [stdoutpipe] running '%s', %v\n", line, err))
    }
    (s.stderr, err) = cmd.stderr_pipe()
    if err != nil {
        panic(fmt::sprintf("There was an error [stdouterr] running '%s', %v\n", line, err))
    }
    (s.stdin, err) = cmd.stdin_pipe()
    if err != nil {
        panic(fmt::sprintf("There was an error [stdinpipe] running '%s', %v\n", line, err))
    }
    s.out_chan = Channel<string>::new(1)
    s.err_chan = Channel<string>::new(1)
    concurrently { function() {
        let buffer = ([byte])::with_length(4096)
        loop {
            let (n, err) = s.stdout.read(buffer)
            if n > 0 {
                s.out_chan.send(buffer[0..<n] as string)
            }
            if err == io::eof or n == 0 {
                break
            }
            if err != nil {
                fmt::printf("Saw an error forwarding stdout")
                break
            }
        }
        s.out_chan.close()
        s.stdout.close()
    }() }
    concurrently { function() {
        let buffer = ([byte])::with_length(4096)
        loop {
            let (n, err) = s.stderr.read(buffer)
            if n > 0 {
                s.err_chan.send(buffer[0..<n] as string)
            }
            if err == io::eof or n == 0 {
                break
            }
            if err != nil {
                fmt::printf("Saw an error forwarding stderr")
                break
            }
        }
        s.err_chan.close()
        s.stderr.close()
    }() }
    return s
}

function (s: &IoState).hist() -> &NextHist {
    return s.history
}

// IoState.write_read writes ss, then reads stdout and stderr, waiting 500ms to
// be sure all the output has appeared.
function (mutable s: &IoState).write_read(ss: string) -> Tstring {
    if *verbose {
        fmt::printf("=> %s", ss)
    }
    let (_, err) = io::write_string(s.stdin, ss)
    if err != nil {
        panic(fmt::sprintf("There was an error writing '%s', %v\n", ss, err))
    }
    return s.read_expecting(-1, 500, "")
}

// IoState.write_read_expect writes ss, then reads stdout and stderr until something
// that matches expectRE appears.  expectRE should not be ""
function (mutable s: &IoState).write_read_expect(ss: string, expect_re: string) -> Tstring {
    if *verbose {
        fmt::printf("=> %s", ss)
    }
    if expect_re == "" {
        panic("expectRE should not be empty; use .* instead")
    }
    let (_, err) = io::write_string(s.stdin, ss)
    if err != nil {
        panic(fmt::sprintf("There was an error writing '%s', %v\n", ss, err))
    }
    return s.read_simple_expecting(expect_re)
}

function (mutable s: &IoState).read_expecting(millis: integer, interline_timeout: integer, expected_re: string) -> Tstring {
    let mutable timeout = time::MILLISECOND * (millis as time::Duration)
    let interline = time::MILLISECOND * (interline_timeout as time::Duration)
    s.last = Tstring {}
    let mutable re: &regexp::Regexp = nil
    if expected_re != "" {
        re = regexp::must_compile(expected_re)
    }
    label 'loop:
    loop {
        let mutable timer: Channel<time::Time> = nil
        if timeout > 0 {
            timer = time::after(timeout)
        }
        wait race {
            let (x, ok) = s.out_chan.receive() => {
                if not ok {
                    s.out_chan = nil
                }
                s.last.o += x
            }
            let (x, ok) = s.err_chan.receive() => {
                if not ok {
                    s.err_chan = nil
                }
                s.last.e += x
            }
            timer.receive() => {
                break 'loop
            }
        }
        if re != nil {
            if re.match_string(s.last.o) {
                break
            }
            if re.match_string(s.last.e) {
                break
            }
        }
        timeout = interline
    }
    if *verbose {
        fmt::printf("<= %s%s", s.last.o, s.last.e)
    }
    return s.last
}

function (mutable s: &IoState).read_simple_expecting(expected_re: string) -> Tstring {
    s.last = Tstring {}
    let mutable re: &regexp::Regexp = nil
    if expected_re != "" {
        re = regexp::must_compile(expected_re)
    }
    loop {
        wait race {
            let (x, ok) = s.out_chan.receive() => {
                if not ok {
                    s.out_chan = nil
                }
                s.last.o += x
            }
            let (x, ok) = s.err_chan.receive() => {
                if not ok {
                    s.err_chan = nil
                }
                s.last.e += x
            }
        }
        if re != nil {
            if re.match_string(s.last.o) {
                break
            }
            if re.match_string(s.last.e) {
                break
            }
        }
    }
    if *verbose {
        fmt::printf("<= %s%s", s.last.o, s.last.e)
    }
    return s.last
}

//go:linkname replace_env cmd/compile/internal/ssa.replaceEnv
// replace_env returns a new environment derived from env
// by removing any existing definition of ev and adding ev=evv.
function replace_env(mutable env: [string], ev: string, evv: string) -> [string] {
    if env == nil {
        env = os::environ()
    }
    let evplus = ev + "="
    let mutable found: boolean = false
    for (i, v) in env {
        if strings::has_prefix(v, evplus) {
            found = true
            env[i] = evplus + evv
        }
    }
    if not found {
        env = env.appending(evplus + evv)
    }
    return env
}

//go:linkname as_command_line cmd/compile/internal/ssa.asCommandLine
// as_command_line renders cmd as something that could be copy-and-pasted into a command line
// If cwd is not empty and different from the command's directory, prepend an appropriate "cd"
function as_command_line(cwd: string, cmd: &exec::Cmd) -> string {
    let mutable s = "("
    if cmd.dir != "" and cmd.dir != cwd {
        s += "cd" + escape(cmd.dir) + ";"
    }
    for e in cmd.env {
        if not strings::has_prefix(e, "PATH=") and not strings::has_prefix(e, "HOME=") and not strings::has_prefix(e, "USER=") and not strings::has_prefix(e, "SHELL=") {
            s += escape(e)
        }
    }
    for a in cmd.args {
        s += escape(a)
    }
    s += " )"
    return s
}

// escape inserts escapes appropriate for use in a shell command line
function escape(mutable s: string) -> string {
    s = strings::replace_all(s, "\\", "\\\\")
    s = strings::replace_all(s, "'", "\\'")
    if strings::contains_any(s, "\\ ;#*&$~?!|[]()<>{}`") {
        s = " '" + s + "'"
    } else {
        s = " " + s
    }
    return s
}

function expect(want: string, got: Tstring) {
    if want != "" {
        let (mutable match, err) = regexp::match_string(want, got.o)
        if err != nil {
            panic(fmt::sprintf("Error for regexp %s, %v\n", want, err))
        }
        if match {
            return
        }
        (match, _) = regexp::match_string(want, got.e)
        if match {
            return
        }
        fmt::printf("EXPECTED '%s'\n GOT O='%s'\nAND E='%s'\n", want, got.o, got.e)
    }
}
