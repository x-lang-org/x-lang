// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/compile/internal/loopvar/loopvar_test.go
module loopvar_test

import internal.testenv
import os
import os.exec
import path.filepath
import regexp
import runtime
import strings
import testing

struct Testcase {
    lv_flag: string,
    build_expect: string,
    expect_rc: integer,
    files: [string],
}

let for_files = [
    "for_esc_address.go", "for_esc_closure.go", "for_esc_minimal_closure.go",
    "for_esc_method.go", "for_complicated_esc_address.go"
]

let range_files = ["range_esc_address.go", "range_esc_closure.go", "range_esc_minimal_closure.go", "range_esc_method.go"]

let cases: [Testcase] = [
    Testcase { lv_flag: "-1", build_expect: "", expect_rc: 11, files: for_files[..<1] },
    Testcase { lv_flag: "0", build_expect: "", expect_rc: 0, files: for_files[..<1] },
    Testcase { lv_flag: "1", build_expect: "", expect_rc: 0, files: for_files[..<1] },
    Testcase { lv_flag: "2", build_expect: "loop variable i now per-iteration,", expect_rc: 0, files: for_files },
    Testcase { lv_flag: "-1", build_expect: "", expect_rc: 11, files: range_files[..<1] },
    Testcase { lv_flag: "0", build_expect: "", expect_rc: 0, files: range_files[..<1] },
    Testcase { lv_flag: "1", build_expect: "", expect_rc: 0, files: range_files[..<1] },
    Testcase { lv_flag: "2", build_expect: "loop variable i now per-iteration,", expect_rc: 0, files: range_files },
    Testcase { lv_flag: "1", build_expect: "", expect_rc: 0, files: ["for_nested.go"] }
]

// test_loop_var_go1_21 checks that the GOEXPERIMENT and debug flags behave as expected.
export function test_loop_var_go1_21(mutable t: &testing::T) {
    when runtime::GOOS is {
        "linux" | "darwin" => {
        }
        _ => {
            t.common.skipf("Slow test, usually avoid it, os=%s not linux or darwin", runtime::GOOS)
        }
    }
    when runtime::GOARCH is {
        "amd64" | "arm64" => {
        }
        _ => {
            t.common.skipf("Slow test, usually avoid it, arch=%s not amd64 or arm64", runtime::GOARCH)
        }
    }
    testenv::must_have_go_build(t)
    let gocmd = testenv::go_tool_path(t)
    let tmpdir = t.common.temp_dir()
    let output = filepath::join(tmpdir, "foo.exe")
    for (i, tc) in cases {
        for f in tc.files {
            let source = f
            let mutable cmd = testenv::command(t, gocmd, "build", "-o", output, "-gcflags=-lang=go1.21 -d=loopvar=" + tc.lv_flag, source)
            cmd.env = cmd.env.appending_all(["GOEXPERIMENT=loopvar", "HOME=" + tmpdir])
            cmd.dir = "testdata"
            t.common.logf("File %s loopvar=%s expect '%s' exit code %d", f, tc.lv_flag, tc.build_expect, tc.expect_rc)
            let (mutable b, mutable e) = cmd.combined_output()
            if e != nil {
                t.common.error(e)
            }
            if tc.build_expect != "" {
                let s = b as string
                if not strings::contains(s, tc.build_expect) {
                    t.common.errorf("File %s test %d expected to match '%s' with \n-----\n%s\n-----", f, i, tc.build_expect, s)
                }
            }
            cmd = testenv::command(t, output)
            (b, e) = cmd.combined_output()
            if tc.expect_rc != 0 {
                if e == nil {
                    t.common.errorf("Missing expected error, file %s, case %d", f, i)
                } else {
                    {
                        let (mutable ee, ok) = try_as<&exec::ExitError>(e)
                        if not ok or ee.process_state.exit_code() != tc.expect_rc {
                            t.common.error(e)
                        }
                    }
                }
            } else if e != nil {
                t.common.error(e)
            }
        }
    }
}

export function test_loop_var_inlines_go1_21(mutable t: &testing::T) {
    when runtime::GOOS is {
        "linux" | "darwin" => {
        }
        _ => {
            t.common.skipf("Slow test, usually avoid it, os=%s not linux or darwin", runtime::GOOS)
        }
    }
    when runtime::GOARCH is {
        "amd64" | "arm64" => {
        }
        _ => {
            t.common.skipf("Slow test, usually avoid it, arch=%s not amd64 or arm64", runtime::GOARCH)
        }
    }
    testenv::must_have_go_build(t)
    let gocmd = testenv::go_tool_path(t)
    let tmpdir = t.common.temp_dir()
    let root = "cmd/compile/internal/loopvar/testdata/inlines"
    let f = function(pkg: string) -> string {
        let mutable cmd = testenv::command(t, gocmd, "run", "-gcflags=" + root + "/...=-lang=go1.21", "-gcflags=" + pkg + "=-d=loopvar=1", root)
        cmd.env = cmd.env.appending_all(["GOEXPERIMENT=noloopvar", "HOME=" + tmpdir])
        cmd.dir = filepath::join("testdata", "inlines")
        let (b, e) = cmd.combined_output()
        if e != nil {
            t.common.error(e)
        }
        return b as string
    }
    let a = f(root + "/a")
    let b = f(root + "/b")
    let c = f(root + "/c")
    let m = f(root)
    t.common.log(a)
    t.common.log(b)
    t.common.log(c)
    t.common.log(m)
    if not strings::contains(a, "f, af, bf, abf, cf sums = 100, 45, 100, 100, 100") {
        t.common.errorf("Did not see expected value of a")
    }
    if not strings::contains(b, "f, af, bf, abf, cf sums = 100, 100, 45, 45, 100") {
        t.common.errorf("Did not see expected value of b")
    }
    if not strings::contains(c, "f, af, bf, abf, cf sums = 100, 100, 100, 100, 45") {
        t.common.errorf("Did not see expected value of c")
    }
    if not strings::contains(m, "f, af, bf, abf, cf sums = 45, 100, 100, 100, 100") {
        t.common.errorf("Did not see expected value of m")
    }
}

function count_matches(s: string, re: string) -> integer {
    let slice = regexp::must_compile(re).find_all_string(s, -1)
    return slice.length()
}

export function test_loop_var_hashes(mutable t: &testing::T) {
    when runtime::GOOS is {
        "linux" | "darwin" => {
        }
        _ => {
            t.common.skipf("Slow test, usually avoid it, os=%s not linux or darwin", runtime::GOOS)
        }
    }
    when runtime::GOARCH is {
        "amd64" | "arm64" => {
        }
        _ => {
            t.common.skipf("Slow test, usually avoid it, arch=%s not amd64 or arm64", runtime::GOARCH)
        }
    }
    testenv::must_have_go_build(t)
    let gocmd = testenv::go_tool_path(t)
    let tmpdir = t.common.temp_dir()
    let root = "cmd/compile/internal/loopvar/testdata/inlines"
    let f = function(hash: string) -> string {
        let mutable cmd = testenv::command(t, gocmd, "run", "-trimpath", root)
        cmd.env = cmd.env.appending_all(["GOCOMPILEDEBUG=loopvarhash=" + hash, "HOME=" + tmpdir])
        cmd.dir = filepath::join("testdata", "inlines")
        let (b, _) = cmd.combined_output()
        return b as string
    }
    for arg in ["v001100110110110010100100", "vx336ca4"] {
        let m = f(arg)
        t.common.log(m)
        let mutable m_count = count_matches(m, "loopvarhash triggered cmd/compile/internal/loopvar/testdata/inlines/main.go:27:6: .* 001100110110110010100100")
        let mutable other_count = strings::count(m, "loopvarhash")
        if m_count < 1 {
            t.common.errorf("%s: did not see triggered main.go:27:6", arg)
        }
        if m_count != other_count {
            t.common.errorf("%s: too many matches", arg)
        }
        m_count = count_matches(m, "cmd/compile/internal/loopvar/testdata/inlines/main.go:27:6: .* \\[bisect-match 0x7802e115b9336ca4\\]")
        other_count = strings::count(m, "[bisect-match ")
        if m_count < 1 {
            t.common.errorf("%s: did not see bisect-match for main.go:27:6", arg)
        }
        if m_count != other_count {
            t.common.errorf("%s: too many matches", arg)
        }
        if not strings::contains(m, ", 100, 100, 100, 100") {
            t.common.errorf("%s: did not see expected value of m run", arg)
        }
    }
}

// test_loop_var_version_enable_flag checks for loopvar transformation enabled by command line flag (1.22).
export function test_loop_var_version_enable_flag(mutable t: &testing::T) {
    when runtime::GOOS is {
        "linux" | "darwin" => {
        }
        _ => {
            t.common.skipf("Slow test, usually avoid it, os=%s not linux or darwin", runtime::GOOS)
        }
    }
    when runtime::GOARCH is {
        "amd64" | "arm64" => {
        }
        _ => {
            t.common.skipf("Slow test, usually avoid it, arch=%s not amd64 or arm64", runtime::GOARCH)
        }
    }
    testenv::must_have_go_build(t)
    let gocmd = testenv::go_tool_path(t)
    let mutable cmd = testenv::command(t, gocmd, "run", "-gcflags=-lang=go1.22 -d=loopvar=3", "opt.go")
    cmd.dir = filepath::join("testdata")
    let (b, err) = cmd.combined_output()
    let m = b as string
    t.common.log(m)
    let y_count = strings::count(m, "opt.go:16:6: loop variable private now per-iteration, heap-allocated (loop inlined into ./opt.go:29)")
    let n_count = strings::count(m, "shared")
    if y_count != 1 {
        t.common.errorf("yCount=%d != 1", y_count)
    }
    if n_count > 0 {
        t.common.errorf("nCount=%d > 0", n_count)
    }
    if err != nil {
        t.common.errorf("err=%v != nil", err)
    }
}

// test_loop_var_version_enable_go_build checks for loopvar transformation enabled by go:build version (1.22).
export function test_loop_var_version_enable_go_build(mutable t: &testing::T) {
    when runtime::GOOS is {
        "linux" | "darwin" => {
        }
        _ => {
            t.common.skipf("Slow test, usually avoid it, os=%s not linux or darwin", runtime::GOOS)
        }
    }
    when runtime::GOARCH is {
        "amd64" | "arm64" => {
        }
        _ => {
            t.common.skipf("Slow test, usually avoid it, arch=%s not amd64 or arm64", runtime::GOARCH)
        }
    }
    testenv::must_have_go_build(t)
    let gocmd = testenv::go_tool_path(t)
    let mutable cmd = testenv::command(t, gocmd, "run", "-gcflags=-lang=go1.21 -d=loopvar=3", "opt-122.go")
    cmd.dir = filepath::join("testdata")
    let (b, err) = cmd.combined_output()
    let m = b as string
    t.common.log(m)
    let y_count = strings::count(m, "opt-122.go:18:6: loop variable private now per-iteration, heap-allocated (loop inlined into ./opt-122.go:31)")
    let n_count = strings::count(m, "shared")
    if y_count != 1 {
        t.common.errorf("yCount=%d != 1", y_count)
    }
    if n_count > 0 {
        t.common.errorf("nCount=%d > 0", n_count)
    }
    if err != nil {
        t.common.errorf("err=%v != nil", err)
    }
}

// test_loop_var_version_disable_flag checks for loopvar transformation DISABLED by command line version (1.21).
export function test_loop_var_version_disable_flag(mutable t: &testing::T) {
    when runtime::GOOS is {
        "linux" | "darwin" => {
        }
        _ => {
            t.common.skipf("Slow test, usually avoid it, os=%s not linux or darwin", runtime::GOOS)
        }
    }
    when runtime::GOARCH is {
        "amd64" | "arm64" => {
        }
        _ => {
            t.common.skipf("Slow test, usually avoid it, arch=%s not amd64 or arm64", runtime::GOARCH)
        }
    }
    testenv::must_have_go_build(t)
    let gocmd = testenv::go_tool_path(t)
    let mutable cmd = testenv::command(t, gocmd, "run", "-gcflags=-lang=go1.21 -d=loopvar=3", "opt.go")
    cmd.dir = filepath::join("testdata")
    let (b, err) = cmd.combined_output()
    let m = b as string
    t.common.log(m)
    let y_count = strings::count(m, "opt.go:16:6: loop variable private now per-iteration, heap-allocated (loop inlined into ./opt.go:29)")
    let n_count = strings::count(m, "shared")
    if y_count != 0 {
        t.common.errorf("yCount=%d != 0", y_count)
    }
    if n_count > 0 {
        t.common.errorf("nCount=%d > 0", n_count)
    }
    if err == nil {
        t.common.errorf("err=%v == nil", err)
    }
}

// test_loop_var_version_disable_go_build checks for loopvar transformation DISABLED by go:build version (1.21).
export function test_loop_var_version_disable_go_build(mutable t: &testing::T) {
    when runtime::GOOS is {
        "linux" | "darwin" => {
        }
        _ => {
            t.common.skipf("Slow test, usually avoid it, os=%s not linux or darwin", runtime::GOOS)
        }
    }
    when runtime::GOARCH is {
        "amd64" | "arm64" => {
        }
        _ => {
            t.common.skipf("Slow test, usually avoid it, arch=%s not amd64 or arm64", runtime::GOARCH)
        }
    }
    testenv::must_have_go_build(t)
    let gocmd = testenv::go_tool_path(t)
    let mutable cmd = testenv::command(t, gocmd, "run", "-gcflags=-lang=go1.22 -d=loopvar=3", "opt-121.go")
    cmd.dir = filepath::join("testdata")
    let (b, err) = cmd.combined_output()
    let m = b as string
    t.common.log(m)
    let y_count = strings::count(m, "opt-121.go:18:6: loop variable private now per-iteration, heap-allocated (loop inlined into ./opt-121.go:31)")
    let n_count = strings::count(m, "shared")
    if y_count != 0 {
        t.common.errorf("yCount=%d != 0", y_count)
    }
    if n_count > 0 {
        t.common.errorf("nCount=%d > 0", n_count)
    }
    if err == nil {
        t.common.errorf("err=%v == nil", err)
    }
}

// test_loop_var_line_directive tests that loopvar version detection works correctly
// with line directives. This is a regression test for a bug where FileBase() was
// used instead of Base(), causing incorrect version lookup when line directives
// were present.
export function test_loop_var_line_directive(mutable t: &testing::T) {
    when runtime::GOOS is {
        "linux" | "darwin" => {
        }
        _ => {
            t.common.skipf("Slow test, usually avoid it, os=%s not linux or darwin", runtime::GOOS)
        }
    }
    when runtime::GOARCH is {
        "amd64" | "arm64" => {
        }
        _ => {
            t.common.skipf("Slow test, usually avoid it, arch=%s not amd64 or arm64", runtime::GOARCH)
        }
    }
    testenv::must_have_go_build(t)
    let gocmd = testenv::go_tool_path(t)
    let tmpdir = t.common.temp_dir()
    let output = filepath::join(tmpdir, "foo.exe")
    let gomod_path = filepath::join(tmpdir, "go.mod")
    {
        let err = os::write_file(gomod_path, "module test\n\ngo 1.21\n" as [byte], 0o644)
        if err != nil {
            t.common.fatal(err)
        }
    }
    let test_file = "range_esc_closure_linedir.go"
    let src_path = filepath::join("testdata", test_file)
    let dst_path = filepath::join(tmpdir, test_file)
    let (src, mutable err) = os::read_file(src_path)
    if err != nil {
        t.common.fatal(err)
    }
    {
        let err = os::write_file(dst_path, src, 0o644)
        if err != nil {
            t.common.fatal(err)
        }
    }
    let mutable cmd = testenv::command(t, gocmd, "build", "-o", output, ".")
    cmd.dir = tmpdir
    let mutable b: [byte] = nil
    (b, err) = cmd.combined_output()
    if err != nil {
        t.common.logf("build output: %s", b)
        t.common.fatal(err)
    }
    t.common.logf("build output: %s", b)
    cmd = testenv::command(t, output)
    (b, err) = cmd.combined_output()
    t.common.logf("run output: %s", b)
    if err != nil {
        t.common.errorf("expected success (exit code 0), got: %v", err)
    }
}
