// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/compile/internal/ssa/debug_lines_test.go
module ssa_test

import bufio
import bytes
import cmp
import flag
import fmt
import internal.testenv
import os
import path.filepath
import reflect
import regexp
import runtime
import slices
import strconv
import strings
import testing
import unsafe as _

//go:linkname asm_line cmd/compile/internal/ssa.asmLine
// Matches lines in genssa output that are marked "isstmt", and the parenthesized plus-prefixed line number is a submatch
let mutable asm_line: &regexp::Regexp = regexp::must_compile("^\\s[vb]\\d+\\s+\\d+\\s\\(\\+(\\d+)\\)")

//go:linkname sep_re cmd/compile/internal/ssa.sepRE
// Matches lines in genssa output that describe an inlined file.
// Note it expects an unadventurous choice of basename.
let sep_re = regexp::quote_meta(filepath::SEPARATOR as string)

//go:linkname inline_line cmd/compile/internal/ssa.inlineLine
let mutable inline_line: &regexp::Regexp = regexp::must_compile("^#\\s.*" + sep_re + "[-\\w]+\\.go:(\\d+)")

//go:linkname test_go_arch_flag cmd/compile/internal/ssa.testGoArchFlag
let test_go_arch_flag = flag::string_val("arch", "", "run test for specified architecture")

//go:linkname test_go_arch cmd/compile/internal/ssa.testGoArch
function test_go_arch() -> string {
    if *test_go_arch_flag == "" {
        return runtime::GOARCH
    }
    return *test_go_arch_flag
}

//go:linkname has_register_abi cmd/compile/internal/ssa.hasRegisterABI
function has_register_abi() -> boolean {
    when test_go_arch() is {
        "amd64" | "arm64" | "loong64" | "ppc64" | "ppc64le" | "riscv" | "s390x" => {
            return true
        }
    }
    return false
}

//go:linkname unix_only cmd/compile/internal/ssa.unixOnly
function unix_only(mutable t: &testing::T) {
    if runtime::GOOS != "linux" and runtime::GOOS != "darwin" {
        t.skip("this test depends on creating a file with a wonky name, only works for sure on Linux and Darwin")
    }
}

//go:linkname test_debug_lines_default cmd/compile/internal/ssa.testDebugLinesDefault
// test_debug_lines_default removes the first wanted statement on architectures that are not (yet) register ABI.
function test_debug_lines_default(t: &testing::T, gcflags: string, file: string, func_val: string, mutable want_stmts: [integer], ignore_repeats: boolean) {
    unix_only(t)
    if not has_register_abi() {
        want_stmts = want_stmts[1..]
    }
    test_debug_lines(t, gcflags, file, func_val, want_stmts, ignore_repeats)
}

//go:linkname test_debug_lines_say_hi cmd/compile/internal/ssa.TestDebugLinesSayHi
export function test_debug_lines_say_hi(t: &testing::T) {
    test_debug_lines_default(t, "-N -l", "sayhi.go", "sayhi", [8, 9, 10, 11], false)
}

//go:linkname test_debug_lines_pushback cmd/compile/internal/ssa.TestDebugLinesPushback
export function test_debug_lines_pushback(mutable t: &testing::T) {
    unix_only(t)
    when test_go_arch() is {
        "arm64" | "amd64" | "loong64" => {
            let fn = "(*List[go.shape.int]).PushBack"
            test_debug_lines(t, "-N -l", "pushback.go", fn, [17, 18, 19, 20, 21, 22, 24], true)
        }
        _ => {
            t.skip("skipped for many architectures")
        }
    }
}

//go:linkname test_debug_lines_convert cmd/compile/internal/ssa.TestDebugLinesConvert
export function test_debug_lines_convert(mutable t: &testing::T) {
    unix_only(t)
    when test_go_arch() is {
        "arm64" | "amd64" | "loong64" => {
            let fn = "G[go.shape.int]"
            test_debug_lines(t, "-N -l", "convertline.go", fn, [9, 10, 11], true)
        }
        _ => {
            t.skip("skipped for many architectures")
        }
    }
}

//go:linkname test_inline_lines cmd/compile/internal/ssa.TestInlineLines
export function test_inline_lines(mutable t: &testing::T) {
    if runtime::GOARCH != "amd64" and *test_go_arch_flag == "" {
        t.skip("only runs for amd64 unless -arch explicitly supplied")
    }
    let want: [[integer]] = [
        [3], [4, 10], [4, 10, 16], [4, 10], [4, 11, 16], [4, 11], [4], [5, 10], [5, 10, 16],
        [5, 10], [5, 11, 16], [5, 11], [5]
    ]
    test_inline_stack(t, "inline-dump.go", "f", want)
}

//go:linkname test_debug_lines_53456 cmd/compile/internal/ssa.TestDebugLines_53456
export function test_debug_lines_53456(t: &testing::T) {
    test_debug_lines_default(t, "-N -l", "b53456.go", "(*T).Inc", [15, 16, 17, 18], true)
}

//go:linkname test_debug_lines_74576 cmd/compile/internal/ssa.TestDebugLines_74576
export function test_debug_lines_74576(mutable t: &testing::T) {
    unix_only(t)
    when test_go_arch() is {
        "arm64" | "amd64" | "loong64" => {
            let tests: [struct { file: string, want_stmts: [integer] }] = [struct { file: string, want_stmts: [integer] } { file: "i74576a.go", want_stmts: [12, 13, 13, 14] }, struct { file: string, want_stmts: [integer] } { file: "i74576b.go", want_stmts: [12, 13, 13, 14] }, struct { file: string, want_stmts: [integer] } { file: "i74576c.go", want_stmts: [12, 13, 13, 14] }]
            t.parallel()
            for test in tests {
                t.run(test.file, function(mutable t: &testing::T) {
                    t.parallel()
                    test_debug_lines(t, "-N -l", test.file, "main", test.want_stmts, false)
                })
            }
        }
        _ => {
            t.skip("skipped for many architectures")
        }
    }
}

//go:linkname compile_and_dump cmd/compile/internal/ssa.compileAndDump
function compile_and_dump(mutable t: &testing::T, file: string, func_val: string, more_gc_flags: string) -> [byte] {
    testenv::must_have_go_build(t)
    let (tmpdir, mutable err) = os::mkdir_temp("", "debug_lines_test")
    if err != nil {
        panic(fmt::sprintf("Problem creating TempDir, error %v", err))
    }
    if testing::verbose() {
        fmt::printf("Preserving temporary directory %s\n", tmpdir)
    } else {
        defer os::remove_all(tmpdir)
    }
    let mutable source: string = ""
    (source, err) = filepath::abs(filepath::join("testdata", file))
    if err != nil {
        panic(fmt::sprintf("Could not get abspath of testdata directory and file, %v", err))
    }
    let mutable cmd = testenv::command(t, testenv::go_tool_path(t), "build", "-o", "foo.o", "-gcflags=-d=ssa/genssa/dump=" + func_val + " " + more_gc_flags, source)
    cmd.dir = tmpdir
    cmd.env = replace_env(cmd.env, "GOSSADIR", tmpdir)
    let mutable test_goos = "linux"
    if test_go_arch() == "wasm" {
        test_goos = "js"
    }
    cmd.env = replace_env(cmd.env, "GOOS", test_goos)
    cmd.env = replace_env(cmd.env, "GOARCH", test_go_arch())
    if testing::verbose() {
        fmt::printf("About to run %s\n", as_command_line("", cmd))
    }
    let mutable stdout = strings::Builder {}
    let mutable stderr = strings::Builder {}
    cmd.stdout = &stdout
    cmd.stderr = &stderr
    {
        let err = cmd.run()
        if err != nil {
            t.fatalf("error running cmd %s: %v\nstdout:\n%sstderr:\n%s\n", as_command_line("", cmd), err, stdout.string(), stderr.string())
        }
    }
    {
        let s = stderr.string()
        if s != "" {
            t.fatalf("Wanted empty stderr, instead got:\n%s\n", s)
        }
    }
    let dump_file = filepath::join(tmpdir, func_val + "_01__genssa.dump")
    let mutable dump_bytes: [byte] = nil
    (dump_bytes, err) = os::read_file(dump_file)
    if err != nil {
        t.fatalf("Could not read dump file %s, err=%v", dump_file, err)
    }
    return dump_bytes
}

//go:linkname sort_inline_stacks cmd/compile/internal/ssa.sortInlineStacks
function sort_inline_stacks(x: [[integer]]) {
    slices::sort_func(x, function(a: [integer], b: [integer]) -> integer {
        if a.length() != b.length() {
            return cmp::compare(a.length(), b.length())
        }
        for k in 0..<a.length() {
            if a[k] != b[k] {
                return cmp::compare(a[k], b[k])
            }
        }
        return 0
    })
}

//go:linkname test_inline_stack cmd/compile/internal/ssa.testInlineStack
// test_inline_stack ensures that inlining is described properly in the comments in the dump file
function test_inline_stack(mutable t: &testing::T, file: string, func_val: string, want_stacks: [[integer]]) {
    let dump_bytes = compile_and_dump(t, file, func_val, "-N")
    let mutable dump = bufio::new_scanner(bytes::new_reader(dump_bytes))
    let mutable dump_line_num = 0
    let mutable got_stmts: [integer] = nil
    let mutable got_stacks: [[integer]] = nil
    while dump.scan() {
        let line = dump.text()
        dump_line_num += 1
        let matches = inline_line.find_string_submatch(line)
        if matches.length() == 2 {
            let (stmt, err) = strconv::parse_int(matches[1], 10, 32)
            if err != nil {
                t.fatalf("Expected to parse a line number but saw %s instead on dump line #%d, error %v", matches[1], dump_line_num, err)
            }
            if testing::verbose() {
                fmt::printf("Saw stmt# %d for submatch '%s' on dump line #%d = '%s'\n", stmt, matches[1], dump_line_num, line)
            }
            got_stmts = got_stmts.appending(stmt as integer)
        } else if got_stmts.length() > 0 {
            got_stacks = got_stacks.appending(got_stmts)
            got_stmts = nil
        }
    }
    if got_stmts.length() > 0 {
        got_stacks = got_stacks.appending(got_stmts)
        got_stmts = nil
    }
    sort_inline_stacks(got_stacks)
    sort_inline_stacks(want_stacks)
    if not reflect::deep_equal(want_stacks, got_stacks) {
        t.errorf("wanted inlines %+v but got %+v\n%s", want_stacks, got_stacks, dump_bytes)
    }
}

//go:linkname test_debug_lines cmd/compile/internal/ssa.testDebugLines
// test_debug_lines compiles testdata/<file> with flags -N -l and -d=ssa/genssa/dump=<function>
// then verifies that the statement-marked lines in that file are the same as those in wantStmts
// These files must all be short because this is super-fragile.
// "go build" is run in a temporary directory that is normally deleted, unless -test.v
// TODO: the tests calling this are somewhat expensive; perhaps more tests can be marked t.Parallel,
// or perhaps the mechanism here can be made more efficient.
function test_debug_lines(mutable t: &testing::T, gcflags: string, file: string, func_val: string, want_stmts: [integer], ignore_repeats: boolean) {
    let dump_bytes = compile_and_dump(t, file, func_val, gcflags)
    let mutable dump = bufio::new_scanner(bytes::new_reader(dump_bytes))
    let mutable got_stmts: [integer] = nil
    let mutable dump_line_num = 0
    while dump.scan() {
        let line = dump.text()
        dump_line_num += 1
        let matches = asm_line.find_string_submatch(line)
        if matches.length() == 2 {
            let (stmt, err) = strconv::parse_int(matches[1], 10, 32)
            if err != nil {
                t.fatalf("Expected to parse a line number but saw %s instead on dump line #%d, error %v", matches[1], dump_line_num, err)
            }
            if testing::verbose() {
                fmt::printf("Saw stmt# %d for submatch '%s' on dump line #%d = '%s'\n", stmt, matches[1], dump_line_num, line)
            }
            got_stmts = got_stmts.appending(stmt as integer)
        }
    }
    if ignore_repeats {
        let mutable new_got_stmts = [got_stmts[0]]
        for x in got_stmts {
            if x != new_got_stmts[new_got_stmts.length() - 1] {
                new_got_stmts = new_got_stmts.appending(x)
            }
        }
        if not reflect::deep_equal(want_stmts, new_got_stmts) {
            t.errorf("wanted stmts %v but got %v (with repeats still in: %v)", want_stmts, new_got_stmts, got_stmts)
        }
    } else {
        if not reflect::deep_equal(want_stmts, got_stmts) {
            t.errorf("wanted stmts %v but got %v", want_stmts, got_stmts)
        }
    }
}
