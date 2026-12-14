// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/runtime/runtime-gdb_test.go
module runtime_test

import bytes
import flag
import fmt
import internal.testenv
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

//go:linkname check_gdb_environment runtime.checkGdbEnvironment
function check_gdb_environment(mutable t: &testing::T) {
    testenv::must_have_go_build(t)
    when runtime::GOOS is {
        "darwin" => {
            t.skip("gdb does not work on darwin")
        }
        "netbsd" => {
            t.skip("gdb does not work with threads on NetBSD; see https://golang.org/issue/22893 and https://gnats.netbsd.org/52548")
        }
        "linux" => {
            if runtime::GOARCH == "ppc64" {
                t.skip("skipping gdb tests on linux/ppc64; see https://golang.org/issue/17366")
            }
            if runtime::GOARCH == "mips" {
                t.skip("skipping gdb tests on linux/mips; see https://golang.org/issue/25939")
            }
            if strings::has_suffix(testenv::builder(), "-alpine") {
                t.skip("skipping gdb tests on alpine; see https://golang.org/issue/54352")
            }
        }
        "freebsd" => {
            t.skip("skipping gdb tests on FreeBSD; see https://golang.org/issue/29508")
        }
        "aix" => {
            if testing::short() {
                t.skip("skipping gdb tests on AIX; see https://golang.org/issue/35710")
            }
        }
        "plan9" => {
            t.skip("there is no gdb on Plan 9")
        }
    }
}

//go:linkname check_gdb_version runtime.checkGdbVersion
function check_gdb_version(mutable t: &testing::T) {
    let (out, err) = exec::command("gdb", "--version").combined_output()
    if err != nil {
        t.skipf("skipping: error executing gdb: %v", err)
    }
    let mutable re = regexp::must_compile("([0-9]+)\\.([0-9]+)")
    let matches = re.find_submatch(out)
    if matches.length() < 3 {
        t.skipf("skipping: can't determine gdb version from\n%s\n", out)
    }
    let (major, err1) = strconv::atoi(matches[1] as string)
    let (minor, err2) = strconv::atoi(matches[2] as string)
    if err1 != nil or err2 != nil {
        t.skipf("skipping: can't determine gdb version: %v, %v", err1, err2)
    }
    if major < 10 {
        t.skipf("skipping: gdb version %d.%d too old", major, minor)
    }
    if major < 12 or (major == 12 and minor < 1) {
        t.logf("gdb version <12.1 is known to crash due to a SIGWINCH received in non-interactive mode; if you see a crash, some test may be sending SIGWINCH to the whole process group. See go.dev/issue/58932.")
    }
    t.logf("gdb version %d.%d", major, minor)
}

//go:linkname check_gdb_python runtime.checkGdbPython
function check_gdb_python(mutable t: &testing::T) {
    if runtime::GOOS == "solaris" or runtime::GOOS == "illumos" {
        t.skip("skipping gdb python tests on illumos and solaris; see golang.org/issue/20821")
    }
    let args = ["-nx", "-q", "--batch", "-iex", "python import sys; print('go gdb python support')"]
    gdb_args_fixup(args)
    let mutable cmd = exec::command("gdb", args...)
    let (out, err) = cmd.combined_output()
    if err != nil {
        t.skipf("skipping due to issue running gdb: %v", err)
    }
    if strings::trim_space(out as string) != "go gdb python support" {
        t.skipf("skipping due to lack of python gdb support: %s", out)
    }
}

//go:linkname check_clean_backtrace runtime.checkCleanBacktrace
// check_clean_backtrace checks that the given backtrace is well formed and does
// not contain any error messages from GDB.
function check_clean_backtrace(mutable t: &testing::T, mutable backtrace: string) {
    backtrace = strings::trim_space(backtrace)
    let lines = strings::split(backtrace, "\n")
    if lines.length() == 0 {
        t.fatalf("empty backtrace")
    }
    for (i, l) in lines {
        if not strings::has_prefix(l, fmt::sprintf("#%v  ", i)) {
            t.fatalf("malformed backtrace at line %v: %v", i, l)
        }
    }
}

//go:linkname check_ptrace_scope runtime.checkPtraceScope
// check_ptrace_scope checks the value of the kernel parameter ptrace_scope,
// skips the test when gdb cannot attach to the target process via ptrace.
// See issue 69932
// 0 - Default attach security permissions.
// 1 - Restricted attach. Only child processes plus normal permissions.
// 2 - Admin-only attach. Only executables with CAP_SYS_PTRACE.
// 3 - No attach. No process may call ptrace at all. Irrevocable.
function check_ptrace_scope(mutable t: &testing::T) {
    if runtime::GOOS != "linux" {
        return
    }
    let path = "/proc/sys/kernel/yama/ptrace_scope"
    {
        let (_, err) = os::stat(path)
        if os::is_not_exist(err) {
            return
        }
    }
    let (data, mutable err) = os::read_file(path)
    if err != nil {
        t.fatalf("failed to read file: %v", err)
    }
    let mutable value: integer = 0
    (value, err) = strconv::atoi(strings::trim_space(data as string))
    if err != nil {
        t.fatalf("failed converting value to int: %v", err)
    }
    when value is {
        3 => {
            t.skip("skipping ptrace: Operation not permitted")
        }
        2 => {
            if os::geteuid() != 0 {
                t.skip("skipping ptrace: Operation not permitted with non-root user")
            }
        }
    }
}

//go:linkname hello_source runtime.helloSource
let hello_source = "\nimport \"fmt\"\nimport \"runtime\"\nvar gslice []string\n// TODO(prattmic): Stack allocated maps initialized inline appear \"optimized out\" in GDB.\nvar smallmapvar map[string]string\nfunc main() {\n\tsmallmapvar = make(map[string]string)\n\t// NOTE: the maps below are allocated large to ensure that they are not\n\t// \"optimized out\".\n\tmapvar := make(map[string]string, 10)\n\tslicemap := make(map[string][]string, 10)\n\tchanint := make(chan int, 10)\n\tchanstr := make(chan string, 10)\n\tchanint <- 99\n\tchanint <- 11\n\tchanstr <- \"spongepants\"\n\tchanstr <- \"squarebob\"\n\tsmallmapvar[\"abc\"] = \"def\"\n\tmapvar[\"abc\"] = \"def\"\n\tmapvar[\"ghi\"] = \"jkl\"\n\tslicemap[\"a\"] = []string{\"b\",\"c\",\"d\"}\n\tslicemap[\"e\"] = []string{\"f\",\"g\",\"h\"}\n\tstrvar := \"abc\"\n\tptrvar := &strvar\n\tslicevar := make([]string, 0, 16)\n\tslicevar = append(slicevar, mapvar[\"abc\"])\n\tfmt.Println(\"hi\")\n\truntime.KeepAlive(ptrvar)\n\t_ = ptrvar // set breakpoint here\n\tgslice = slicevar\n\tfmt.Printf(\"%v, %v, %v\\n\", slicemap, <-chanint, <-chanstr)\n\truntime.KeepAlive(smallmapvar)\n\truntime.KeepAlive(mapvar)\n}  // END_OF_PROGRAM\n"

//go:linkname last_line runtime.lastLine
function last_line(src: [byte]) -> integer {
    let eop = "END_OF_PROGRAM" as [byte]
    for (i, l) in bytes::split(src, "\n" as [byte]) {
        if bytes::contains(l, eop) {
            return i
        }
    }
    return 0
}

//go:linkname gdb_args_fixup runtime.gdbArgsFixup
function gdb_args_fixup(mutable args: [string]) {
    if runtime::GOOS != "windows" {
        return
    }
    let mutable quote: boolean = false
    for (i, arg) in args {
        if arg == "-iex" or arg == "-ex" {
            quote = true
        } else if quote {
            if strings::contains_rune(arg, ' ') {
                args[i] = "\"" + arg + "\""
            }
            quote = false
        }
    }
}

//go:linkname test_gdb_python runtime.TestGdbPython
export function test_gdb_python(t: &testing::T) {
    test_gdb_python_inner(t, false)
}

//go:linkname test_gdb_python_cgo runtime.TestGdbPythonCgo
export function test_gdb_python_cgo(t: &testing::T) {
    if strings::has_prefix(runtime::GOARCH, "mips") {
        testenv::skip_flaky(t, 37794)
    }
    test_gdb_python_inner(t, true)
}

//go:linkname test_gdb_python_inner runtime.testGdbPython
function test_gdb_python_inner(mutable t: &testing::T, cgo: boolean) {
    if cgo {
        testenv::must_have_cgo(t)
    }
    check_gdb_environment(t)
    t.parallel()
    check_gdb_version(t)
    check_gdb_python(t)
    check_ptrace_scope(t)
    let dir = t.temp_dir()
    let mutable buf = bytes::Buffer {}
    buf.write_string("package main\n")
    if cgo {
        buf.write_string("import \"C\"" + "\n")
    }
    buf.write_string(hello_source)
    let src = buf.bytes()
    let mutable bp: integer = 0
    let lines = bytes::split(src, "\n" as [byte])
    for (i, line) in lines {
        if bytes::contains(line, "breakpoint" as [byte]) {
            bp = i
            break
        }
    }
    let mutable err = os::write_file(filepath::join(dir, "main.go"), src, 0o644)
    if err != nil {
        t.fatalf("failed to create file: %v", err)
    }
    let n_lines = last_line(src)
    let mutable cmd = exec::command(testenv::go_tool_path(t), "build", "-o", "a.exe", "main.go")
    cmd.dir = dir
    let mutable out: [byte] = nil
    (out, err) = testenv::clean_cmd_env(cmd).combined_output()
    if err != nil {
        t.fatalf("building source %v\n%s", err, out)
    }
    let mutable args = [
        "-nx", "-q", "--batch", "-iex",
        "add-auto-load-safe-path " + filepath::join(testenv::goroot(t), "src", "runtime"), "-ex",
        "set startup-with-shell off", "-ex", "set print thread-events off"
    ]
    if cgo {
        args = args.appending_all(["-ex", "source " + filepath::join(testenv::goroot(t), "src", "runtime", "runtime-gdb.py")])
    } else {
        args = args.appending_all(["-ex", "info auto-load python-scripts"])
    }
    args = args.appending_all([
        "-ex", "set python print-stack full", "-ex", fmt::sprintf("br main.go:%d", bp), "-ex",
        "run", "-ex", "echo BEGIN info goroutines\n", "-ex", "info goroutines", "-ex",
        "echo END\n", "-ex", "echo BEGIN print smallmapvar\n", "-ex", "print smallmapvar", "-ex",
        "echo END\n", "-ex", "echo BEGIN print mapvar\n", "-ex", "print mapvar", "-ex",
        "echo END\n", "-ex", "echo BEGIN print slicemap\n", "-ex", "print slicemap", "-ex",
        "echo END\n", "-ex", "echo BEGIN print strvar\n", "-ex", "print strvar", "-ex",
        "echo END\n", "-ex", "echo BEGIN print chanint\n", "-ex", "print chanint", "-ex",
        "echo END\n", "-ex", "echo BEGIN print chanstr\n", "-ex", "print chanstr", "-ex",
        "echo END\n", "-ex", "echo BEGIN info locals\n", "-ex", "info locals", "-ex", "echo END\n",
        "-ex", "echo BEGIN goroutine 1 bt\n", "-ex", "goroutine 1 bt", "-ex", "echo END\n", "-ex",
        "echo BEGIN goroutine all bt\n", "-ex", "goroutine all bt", "-ex", "echo END\n", "-ex",
        "clear main.go:15", "-ex", fmt::sprintf("br main.go:%d", n_lines), "-ex", "c", "-ex",
        "echo BEGIN goroutine 1 bt at the end\n", "-ex", "goroutine 1 bt", "-ex", "echo END\n",
        filepath::join(dir, "a.exe")
    ])
    gdb_args_fixup(args)
    let mutable got: [byte] = nil
    (got, err) = exec::command("gdb", args...).combined_output()
    t.logf("gdb output:\n%s", got)
    if err != nil {
        t.fatalf("gdb exited with error: %v", err)
    }
    got = bytes::replace_all(got, "\r\n" as [byte], "\n" as [byte])
    let mutable part_re = regexp::must_compile("(?ms)^BEGIN ([^\\n]*)\\n(.*?)\\nEND")
    let mutable blocks = ({string: string})::new()
    for subs in part_re.find_all_submatch(got, -1) {
        blocks[subs[1] as string] = subs[2] as string
    }
    let mutable info_goroutines_re = regexp::must_compile("\\*\\s+\\d+\\s+running\\s+")
    {
        let bl = blocks["info goroutines"]
        if not info_goroutines_re.match_string(bl) {
            t.fatalf("info goroutines failed: %s", bl)
        }
    }
    let mutable print_small_mapvar_re = regexp::must_compile("^\\$[0-9]+ = map\\[string\\]string = {\\[(0x[0-9a-f]+\\s+)?\"abc\"\\] = (0x[0-9a-f]+\\s+)?\"def\"}$")
    {
        let bl = blocks["print smallmapvar"]
        if not print_small_mapvar_re.match_string(bl) {
            t.fatalf("print smallmapvar failed: %s", bl)
        }
    }
    let mutable print_mapvar_re1 = regexp::must_compile("^\\$[0-9]+ = map\\[string\\]string = {\\[(0x[0-9a-f]+\\s+)?\"abc\"\\] = (0x[0-9a-f]+\\s+)?\"def\", \\[(0x[0-9a-f]+\\s+)?\"ghi\"\\] = (0x[0-9a-f]+\\s+)?\"jkl\"}$")
    let mutable print_mapvar_re2 = regexp::must_compile("^\\$[0-9]+ = map\\[string\\]string = {\\[(0x[0-9a-f]+\\s+)?\"ghi\"\\] = (0x[0-9a-f]+\\s+)?\"jkl\", \\[(0x[0-9a-f]+\\s+)?\"abc\"\\] = (0x[0-9a-f]+\\s+)?\"def\"}$")
    {
        let bl = blocks["print mapvar"]
        if not print_mapvar_re1.match_string(bl) and not print_mapvar_re2.match_string(bl) {
            t.fatalf("print mapvar failed: %s", bl)
        }
    }
    let slice_map_sfx1 = "map[string][]string = {[\"e\"] = []string = {\"f\", \"g\", \"h\"}, [\"a\"] = []string = {\"b\", \"c\", \"d\"}}"
    let slice_map_sfx2 = "map[string][]string = {[\"a\"] = []string = {\"b\", \"c\", \"d\"}, [\"e\"] = []string = {\"f\", \"g\", \"h\"}}"
    {
        let bl = strings::replace_all(blocks["print slicemap"], "  ", " ")
        if not strings::has_suffix(bl, slice_map_sfx1) and not strings::has_suffix(bl, slice_map_sfx2) {
            t.fatalf("print slicemap failed: %s", bl)
        }
    }
    let chan_int_sfx = "chan int = {99, 11}"
    {
        let bl = strings::replace_all(blocks["print chanint"], "  ", " ")
        if not strings::has_suffix(bl, chan_int_sfx) {
            t.fatalf("print chanint failed: %s", bl)
        }
    }
    let chan_str_sfx = "chan string = {\"spongepants\", \"squarebob\"}"
    {
        let bl = strings::replace_all(blocks["print chanstr"], "  ", " ")
        if not strings::has_suffix(bl, chan_str_sfx) {
            t.fatalf("print chanstr failed: %s", bl)
        }
    }
    let mutable str_var_re = regexp::must_compile("^\\$[0-9]+ = (0x[0-9a-f]+\\s+)?\"abc\"$")
    {
        let bl = blocks["print strvar"]
        if not str_var_re.match_string(bl) {
            t.fatalf("print strvar failed: %s", bl)
        }
    }
    {
        let bl = blocks["info locals"]
        if not strings::contains(bl, "slicevar") or not strings::contains(bl, "mapvar") or not strings::contains(bl, "strvar") {
            t.fatalf("info locals failed: %s", bl)
        }
    }
    check_clean_backtrace(t, blocks["goroutine 1 bt"])
    check_clean_backtrace(t, blocks["goroutine 1 bt at the end"])
    let mutable bt_goroutine1_re = regexp::must_compile("(?m)^#0\\s+(0x[0-9a-f]+\\s+in\\s+)?main\\.main.+at")
    {
        let bl = blocks["goroutine 1 bt"]
        if not bt_goroutine1_re.match_string(bl) {
            t.fatalf("goroutine 1 bt failed: %s", bl)
        }
    }
    {
        let bl = blocks["goroutine all bt"]
        if not bt_goroutine1_re.match_string(bl) {
            t.fatalf("goroutine all bt failed: %s", bl)
        }
    }
    let mutable bt_goroutine1_at_the_end_re = regexp::must_compile("(?m)^#0\\s+(0x[0-9a-f]+\\s+in\\s+)?main\\.main.+at")
    {
        let bl = blocks["goroutine 1 bt at the end"]
        if not bt_goroutine1_at_the_end_re.match_string(bl) {
            t.fatalf("goroutine 1 bt at the end failed: %s", bl)
        }
    }
}

const BACKTRACE_SOURCE = "\npackage main\n\n//go:noinline\nfunc aaa() bool { return bbb() }\n\n//go:noinline\nfunc bbb() bool { return ccc() }\n\n//go:noinline\nfunc ccc() bool { return ddd() }\n\n//go:noinline\nfunc ddd() bool { return f() }\n\n//go:noinline\nfunc eee() bool { return true }\n\nvar f = eee\n\nfunc main() {\n\t_ = aaa()\n}\n"

//go:linkname test_gdb_backtrace runtime.TestGdbBacktrace
// test_gdb_backtrace tests that gdb can unwind the stack correctly
// using only the DWARF debug info.
export function test_gdb_backtrace(mutable t: &testing::T) {
    if runtime::GOOS == "netbsd" {
        testenv::skip_flaky(t, 15603)
    }
    if assert_as<integer>((assert_as<flag::Getter>(flag::lookup("test.parallel").value)).get()) < 2 {
        testenv::skip_flaky(t, 37405)
    }
    check_gdb_environment(t)
    t.parallel()
    check_gdb_version(t)
    check_ptrace_scope(t)
    let dir = t.temp_dir()
    let src = filepath::join(dir, "main.go")
    let mutable err = os::write_file(src, BACKTRACE_SOURCE as [byte], 0o644)
    if err != nil {
        t.fatalf("failed to create file: %v", err)
    }
    let mutable cmd = exec::command(testenv::go_tool_path(t), "build", "-o", "a.exe", "main.go")
    cmd.dir = dir
    let mutable out: [byte] = nil
    (out, err) = testenv::clean_cmd_env(cmd).combined_output()
    if err != nil {
        t.fatalf("building source %v\n%s", err, out)
    }
    let start = time::now()
    let args = [
        "-nx", "-batch", "-iex",
        "add-auto-load-safe-path " + filepath::join(testenv::goroot(t), "src", "runtime"), "-ex",
        "set startup-with-shell off", "-ex", "break main.eee", "-ex", "run", "-ex", "backtrace",
        "-ex", "continue", filepath::join(dir, "a.exe")
    ]
    gdb_args_fixup(args)
    cmd = testenv::command(t, "gdb", args...)
    cmd.cancel = function() -> Error {
        t.logf("GDB command timed out after %v: %v", time::since(start), cmd)
        return cmd.process.kill()
    }
    let mutable got: [byte] = nil
    (got, err) = cmd.combined_output()
    t.logf("gdb output:\n%s", got)
    if err != nil {
        let mutable no_process_re = regexp::must_compile("Couldn't get [a-zA-Z_ -]* ?registers: No such process\\.")
        when {
            bytes::contains(got, "internal-error: wait returned unexpected status 0x0" as [byte]) => {
                testenv::skip_flaky(t, 43068)
            }
            no_process_re.match(got) | bytes::contains(got, "Unable to fetch general registers.: No such process." as [byte]) | bytes::contains(got, "reading register pc (#64): No such process." as [byte]) => {
                testenv::skip_flaky(t, 50838)
            }
            bytes::contains(got, "waiting for new child: No child processes." as [byte]) => {
                testenv::skip_flaky(t, 60553)
            }
            bytes::contains(got, " exited normally]\n" as [byte]) => {
                testenv::skip_flaky(t, 37405)
            }
        }
        t.fatalf("gdb exited with error: %v", err)
    }
    let bt = ["eee", "ddd", "ccc", "bbb", "aaa", "main"]
    for (i, name) in bt {
        let s = fmt::sprintf("#%v.*main\\.%v", i, name)
        let mutable re = regexp::must_compile(s)
        {
            let found = re.find(got) != nil
            if not found {
                t.fatalf("could not find '%v' in backtrace", s)
            }
        }
    }
}

const AUTOTMP_TYPE_SOURCE = "\npackage main\n\ntype astruct struct {\n\ta, b int\n}\n\nfunc main() {\n\tvar iface interface{} = map[string]astruct{}\n\tvar iface2 interface{} = []astruct{}\n\tprintln(iface, iface2)\n}\n"

//go:linkname test_gdb_autotmp_types runtime.TestGdbAutotmpTypes
// test_gdb_autotmp_types ensures that types of autotmp variables appear in .debug_info
// See bug #17830.
export function test_gdb_autotmp_types(mutable t: &testing::T) {
    check_gdb_environment(t)
    t.parallel()
    check_gdb_version(t)
    check_ptrace_scope(t)
    if runtime::GOOS == "aix" and testing::short() {
        t.skip("TestGdbAutotmpTypes is too slow on aix/ppc64")
    }
    let dir = t.temp_dir()
    let src = filepath::join(dir, "main.go")
    let mutable err = os::write_file(src, AUTOTMP_TYPE_SOURCE as [byte], 0o644)
    if err != nil {
        t.fatalf("failed to create file: %v", err)
    }
    let mutable cmd = exec::command(testenv::go_tool_path(t), "build", "-gcflags=all=-N -l", "-o", "a.exe", "main.go")
    cmd.dir = dir
    let mutable out: [byte] = nil
    (out, err) = testenv::clean_cmd_env(cmd).combined_output()
    if err != nil {
        t.fatalf("building source %v\n%s", err, out)
    }
    let args = [
        "-nx", "-batch", "-iex",
        "add-auto-load-safe-path " + filepath::join(testenv::goroot(t), "src", "runtime"), "-ex",
        "set startup-with-shell off", "-ex", "set scheduler-locking off", "-ex", "break main.main",
        "-ex", "run", "-ex", "step", "-ex", "info types astruct", filepath::join(dir, "a.exe")
    ]
    gdb_args_fixup(args)
    let mutable got: [byte] = nil
    (got, err) = exec::command("gdb", args...).combined_output()
    t.logf("gdb output:\n%s", got)
    if err != nil {
        t.fatalf("gdb exited with error: %v", err)
    }
    let sgot = got as string
    let types = [
        "[]main.astruct", "main.astruct", "groupReference<string,main.astruct>",
        "table<string,main.astruct>", "map<string,main.astruct>",
        "map<string,main.astruct> * map[string]main.astruct"
    ]
    for name in types {
        if not strings::contains(sgot, name) {
            t.fatalf("could not find %q in 'info typrs astruct' output", name)
        }
    }
}

const CONSTS_SOURCE = "\npackage main\n\nconst aConstant int = 42\nconst largeConstant uint64 = ^uint64(0)\nconst minusOne int64 = -1\n\nfunc main() {\n\tprintln(\"hello world\")\n}\n"

//go:linkname test_gdb_const runtime.TestGdbConst
export function test_gdb_const(mutable t: &testing::T) {
    check_gdb_environment(t)
    t.parallel()
    check_gdb_version(t)
    check_ptrace_scope(t)
    let dir = t.temp_dir()
    let src = filepath::join(dir, "main.go")
    let mutable err = os::write_file(src, CONSTS_SOURCE as [byte], 0o644)
    if err != nil {
        t.fatalf("failed to create file: %v", err)
    }
    let mutable cmd = exec::command(testenv::go_tool_path(t), "build", "-gcflags=all=-N -l", "-o", "a.exe", "main.go")
    cmd.dir = dir
    let mutable out: [byte] = nil
    (out, err) = testenv::clean_cmd_env(cmd).combined_output()
    if err != nil {
        t.fatalf("building source %v\n%s", err, out)
    }
    let args = [
        "-nx", "-batch", "-iex",
        "add-auto-load-safe-path " + filepath::join(testenv::goroot(t), "src", "runtime"), "-ex",
        "set startup-with-shell off", "-ex", "break main.main", "-ex", "run", "-ex",
        "print main.aConstant", "-ex", "print main.largeConstant", "-ex", "print main.minusOne",
        "-ex", "print 'runtime.mSpanInUse'", "-ex", "print 'runtime._PageSize'",
        filepath::join(dir, "a.exe")
    ]
    gdb_args_fixup(args)
    let mutable got: [byte] = nil
    (got, err) = exec::command("gdb", args...).combined_output()
    t.logf("gdb output:\n%s", got)
    if err != nil {
        t.fatalf("gdb exited with error: %v", err)
    }
    let sgot = strings::replace_all(got as string, "\r\n", "\n")
    if not strings::contains(sgot, "\n$1 = 42\n$2 = 18446744073709551615\n$3 = -1\n$4 = 1 '\\001'\n$5 = 8192") {
        t.fatalf("output mismatch")
    }
}

const PANIC_SOURCE = "\npackage main\n\nimport \"runtime/debug\"\n\nfunc main() {\n\tdebug.SetTraceback(\"crash\")\n\tcrash()\n}\n\nfunc crash() {\n\tpanic(\"panic!\")\n}\n"

//go:linkname test_gdb_panic runtime.TestGdbPanic
// test_gdb_panic tests that gdb can unwind the stack correctly
// from SIGABRTs from Go panics.
export function test_gdb_panic(mutable t: &testing::T) {
    check_gdb_environment(t)
    t.parallel()
    check_gdb_version(t)
    check_ptrace_scope(t)
    if runtime::GOOS == "windows" {
        t.skip("no signals on windows")
    }
    let dir = t.temp_dir()
    let src = filepath::join(dir, "main.go")
    let mutable err = os::write_file(src, PANIC_SOURCE as [byte], 0o644)
    if err != nil {
        t.fatalf("failed to create file: %v", err)
    }
    let mutable cmd = exec::command(testenv::go_tool_path(t), "build", "-o", "a.exe", "main.go")
    cmd.dir = dir
    let mutable out: [byte] = nil
    (out, err) = testenv::clean_cmd_env(cmd).combined_output()
    if err != nil {
        t.fatalf("building source %v\n%s", err, out)
    }
    let args = [
        "-nx", "-batch", "-iex",
        "add-auto-load-safe-path " + filepath::join(testenv::goroot(t), "src", "runtime"), "-ex",
        "set startup-with-shell off", "-ex", "run", "-ex", "backtrace", filepath::join(dir, "a.exe")
    ]
    gdb_args_fixup(args)
    let mutable got: [byte] = nil
    (got, err) = exec::command("gdb", args...).combined_output()
    t.logf("gdb output:\n%s", got)
    if err != nil {
        t.fatalf("gdb exited with error: %v", err)
    }
    let bt = ["crash", "main"]
    for name in bt {
        let s = fmt::sprintf("(#.* .* in )?main\\.%v", name)
        let mutable re = regexp::must_compile(s)
        {
            let found = re.find(got) != nil
            if not found {
                t.fatalf("could not find '%v' in backtrace", s)
            }
        }
    }
}

export const INF_CALLSTACK_SOURCE = "\npackage main\nimport \"C\"\nimport \"time\"\n\nfunc loop() {\n        for i := 0; i < 1000; i++ {\n                time.Sleep(time.Millisecond*5)\n        }\n}\n\nfunc main() {\n        go loop()\n        time.Sleep(time.Second * 1)\n}\n"

//go:linkname test_gdb_inf_callstack runtime.TestGdbInfCallstack
// test_gdb_inf_callstack tests that gdb can unwind the callstack of cgo programs
// on arm64 platforms without endless frames of function 'crossfunc1'.
// https://golang.org/issue/37238
export function test_gdb_inf_callstack(mutable t: &testing::T) {
    check_gdb_environment(t)
    testenv::must_have_cgo(t)
    if runtime::GOARCH != "arm64" {
        t.skip("skipping infinite callstack test on non-arm64 arches")
    }
    t.parallel()
    check_gdb_version(t)
    check_ptrace_scope(t)
    let dir = t.temp_dir()
    let src = filepath::join(dir, "main.go")
    let mutable err = os::write_file(src, INF_CALLSTACK_SOURCE as [byte], 0o644)
    if err != nil {
        t.fatalf("failed to create file: %v", err)
    }
    let mutable cmd = exec::command(testenv::go_tool_path(t), "build", "-o", "a.exe", "main.go")
    cmd.dir = dir
    let mutable out: [byte] = nil
    (out, err) = testenv::clean_cmd_env(cmd).combined_output()
    if err != nil {
        t.fatalf("building source %v\n%s", err, out)
    }
    let args = [
        "-nx", "-batch", "-iex",
        "add-auto-load-safe-path " + filepath::join(testenv::goroot(t), "src", "runtime"), "-ex",
        "set startup-with-shell off", "-ex", "break setg_gcc", "-ex", "run", "-ex", "backtrace 3",
        "-ex", "disable 1", "-ex", "continue", filepath::join(dir, "a.exe")
    ]
    gdb_args_fixup(args)
    let mutable got: [byte] = nil
    (got, err) = exec::command("gdb", args...).combined_output()
    t.logf("gdb output:\n%s", got)
    if err != nil {
        t.fatalf("gdb exited with error: %v", err)
    }
    let bt = ["setg_gcc", "crosscall1", "threadentry"]
    for (i, name) in bt {
        let s = fmt::sprintf("#%v.*%v", i, name)
        let mutable re = regexp::must_compile(s)
        {
            let found = re.find(got) != nil
            if not found {
                t.fatalf("could not find '%v' in backtrace", s)
            }
        }
    }
}
