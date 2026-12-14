// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/pprof/pprof_test.go
module main

import internal.testenv
import os
import path.filepath
import runtime
import strings
import testing

// test_main executes the test binary as the pprof command if
// GO_PPROFTEST_IS_PPROF is set, and runs the tests otherwise.
export function test_main(mutable m: &testing::M) {
    if os::getenv("GO_PPROFTEST_IS_PPROF") != "" {
        main()
        os::exit(0)
    }
    os::setenv("GO_PPROFTEST_IS_PPROF", "1")
    os::exit(m.run())
}

// pprof_path returns the path to the "pprof" binary to run.
function pprof_path(t: testing::TB) -> string {
    return testenv::executable(t)
}

// See also runtime/pprof.cpuProfilingBroken.
function must_have_cpu_profiling(mutable t: &testing::T) {
    when runtime::GOOS is {
        "plan9" => {
            t.common.skipf("skipping on %s, unimplemented", runtime::GOOS)
        }
        "aix" => {
            t.common.skipf("skipping on %s, issue 45170", runtime::GOOS)
        }
        "ios" | "dragonfly" | "netbsd" | "illumos" | "solaris" => {
            t.common.skipf("skipping on %s, issue 13841", runtime::GOOS)
        }
        "openbsd" => {
            if runtime::GOARCH == "arm" or runtime::GOARCH == "arm64" {
                t.common.skipf("skipping on %s/%s, issue 13841", runtime::GOOS, runtime::GOARCH)
            }
        }
    }
}

function must_have_disasm(mutable t: &testing::T) {
    when runtime::GOARCH is {
        "loong64" => {
            t.common.skipf("skipping on %s.", runtime::GOARCH)
        }
        "mips" | "mipsle" | "mips64" | "mips64le" => {
            t.common.skipf("skipping on %s, issue 12559", runtime::GOARCH)
        }
        "riscv64" => {
            t.common.skipf("skipping on %s, issue 36738", runtime::GOARCH)
        }
        "s390x" => {
            t.common.skipf("skipping on %s, issue 15255", runtime::GOARCH)
        }
    }
    if runtime::GOOS == "android" and runtime::GOARCH == "arm" {
        t.common.skipf("skipping on %s/%s, issue 46639", runtime::GOOS, runtime::GOARCH)
    }
}

// test_disasm verifies that cmd/pprof can successfully disassemble functions.
// This is a regression test for issue 46636.
export function test_disasm(mutable t: &testing::T) {
    must_have_cpu_profiling(t)
    must_have_disasm(t)
    testenv::must_have_go_build(t)
    let tmpdir = t.common.temp_dir()
    let cpu_exe = filepath::join(tmpdir, "cpu.exe")
    let mutable cmd = testenv::command(t, testenv::go_tool_path(t), "build", "-o", cpu_exe, "cpu.go")
    cmd.dir = "testdata/"
    let (mutable out, mutable err) = cmd.combined_output()
    if err != nil {
        t.common.fatalf("build failed: %v\n%s", err, out)
    }
    let profile = filepath::join(tmpdir, "cpu.pprof")
    cmd = testenv::command(t, cpu_exe, "-output", profile)
    (out, err) = cmd.combined_output()
    if err != nil {
        t.common.fatalf("cpu failed: %v\n%s", err, out)
    }
    cmd = testenv::command(t, pprof_path(t), "-disasm", "main.main", cpu_exe, profile)
    (out, err) = cmd.combined_output()
    if err != nil {
        t.common.errorf("pprof -disasm failed: %v\n%s", err, out)
        cmd = testenv::command(t, pprof_path(t), "-raw", cpu_exe, profile)
        (out, err) = cmd.combined_output()
        if err != nil {
            t.common.logf("pprof -raw failed: %v\n%s", err, out)
        } else {
            t.common.logf("profile content:\n%s", out)
        }
        return
    }
    let sout = out as string
    let want = "ROUTINE ======================== main.main"
    if not strings::contains(sout, want) {
        t.common.errorf("pprof -disasm got %s want contains %q", sout, want)
    }
}
