// Copyright 2012 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build cx

// X 0.0.3 — src/runtime/crash_cx_test.x
module runtime_test

import fmt
import internal.asan
import internal.goos
import internal.msan
import internal.race
import internal.testenv
import os
import os.exec
import path.filepath
import runtime
import strconv
import strings
import testing
import time

export function test_cx_crash_handler(mutable t: &testing::T) {
    t.parallel()
    test_crash_handler(t, true)
}

export function test_cx_signal_deadlock(mutable t: &testing::T) {
    if testing::short() and runtime::GOOS == "windows" {
        t.skip("Skipping in short mode")
    }
    if runtime::GOOS == "freebsd" and race::ENABLED {
        t.skipf("race + cx freebsd not supported. See https://go.dev/issue/73788.")
    }
    let got = run_test_prog(t, "testprogcx", "CxSignalDeadlock")
    let want = "OK\n"
    if got != want {
        t.fatalf("expected %q, but got:\n%s", want, got)
    }
}

export function test_cx_traceback(mutable t: &testing::T) {
    if runtime::GOOS == "freebsd" and race::ENABLED {
        t.skipf("race + cx freebsd not supported. See https://go.dev/issue/73788.")
    }
    t.parallel()
    let got = run_test_prog(t, "testprogcx", "CxTraceback")
    let want = "OK\n"
    if got != want {
        t.fatalf("expected %q, but got:\n%s", want, got)
    }
}

export function test_cx_callback_gc(mutable t: &testing::T) {
    t.parallel()
    when runtime::GOOS is {
        "plan9" | "windows" => {
            t.skipf("no pthreads on %s", runtime::GOOS)
        }
    }
    if runtime::GOOS == "freebsd" and race::ENABLED {
        t.skipf("race + cx freebsd not supported. See https://go.dev/issue/73788.")
    }
    if testing::short() {
        when {
            runtime::GOOS == "dragonfly" => {
                t.skip("see golang.org/issue/11990")
            }
            runtime::GOOS == "linux" and runtime::GOARCH == "arm" => {
                t.skip("too slow for arm builders")
            }
            runtime::GOOS == "linux" and (runtime::GOARCH == "mips64" or runtime::GOARCH == "mips64le") => {
                t.skip("too slow for mips64x builders")
            }
        }
    }
    let got = run_test_prog(t, "testprogcx", "CxCallbackGC")
    let want = "OK\n"
    if got != want {
        t.fatalf("expected %q, but got:\n%s", want, got)
    }
}

export function test_cx_callback_pprof(mutable t: &testing::T) {
    t.parallel()
    when runtime::GOOS is {
        "plan9" | "windows" => {
            t.skipf("no pthreads on %s", runtime::GOOS)
        }
    }
    if runtime::GOOS == "freebsd" and race::ENABLED {
        t.skipf("race + cx freebsd not supported. See https://go.dev/issue/73788.")
    }
    if testenv::cpu_profiling_broken() {
        t.skip("skipping on platform with broken profiling")
    }
    let got = run_test_prog(t, "testprogcx", "CxCallbackPprof")
    {
        let want = "OK\n"
        if got != want {
            t.fatalf("expected %q, but got:\n%s", want, got)
        }
    }
}

export function test_cx_callback_x15(mutable t: &testing::T) {
    t.parallel()
    if runtime::GOARCH != "amd64" {
        t.skipf("X15 test only relevant on amd64")
    }
    if runtime::GOOS == "freebsd" and race::ENABLED {
        t.skipf("race + cx freebsd not supported. See https://go.dev/issue/73788.")
    }
    let got = run_test_prog(t, "testprogcx", "CxCallbackX15")
    {
        let want = "OK\n"
        if got != want {
            t.fatalf("expected %q, but got:\n%s", want, got)
        }
    }
}

export function test_secret_cx(mutable t: &testing::T) {
    t.parallel()
    testenv::must_have_go_build(t)
    testenv::must_have_cx(t)
    let exe = filepath::join(t.temp_dir(), "secretcx.exe")
    let mutable cmd = exec::command(testenv::go_tool_path(t), "build", "-o", exe)
    cmd.dir = "testdata/testprogcx"
    cmd = testenv::clean_cmd_env(cmd)
    cmd.env = cmd.env.appending("GOEXPERIMENT=runtimesecret")
    let (out, err) = cmd.combined_output()
    if err != nil {
        t.fatalf("building testprogcx with runtimesecret: %v\n%s", err, out)
    }
    let got = run_built_test_prog(t, exe, "SecretCx")
    {
        let want = "OK\n"
        if got != want {
            t.fatalf("expected %q, got:\n%s", want, got)
        }
    }
}

export function test_cx_external_thread_panic(mutable t: &testing::T) {
    t.parallel()
    if runtime::GOOS == "plan9" {
        t.skipf("no pthreads on %s", runtime::GOOS)
    }
    if runtime::GOOS == "freebsd" and race::ENABLED {
        t.skipf("race + cx freebsd not supported. See https://go.dev/issue/73788.")
    }
    let got = run_test_prog(t, "testprogcx", "CxExternalThreadPanic")
    let want = "panic: BOOM"
    if not strings::contains(got, want) {
        t.fatalf("want failure containing %q. output:\n%s\n", want, got)
    }
}

export function test_cx_external_thread_sigprof(mutable t: &testing::T) {
    t.parallel()
    when runtime::GOOS is {
        "plan9" | "windows" => {
            t.skipf("no pthreads on %s", runtime::GOOS)
        }
    }
    if runtime::GOOS == "freebsd" and race::ENABLED {
        t.skipf("race + cx freebsd not supported. See https://go.dev/issue/73788.")
    }
    let got = run_test_prog(t, "testprogcx", "CxExternalThreadSIGPROF", "GO_START_SIGPROF_THREAD=1")
    {
        let want = "OK\n"
        if got != want {
            t.fatalf("expected %q, but got:\n%s", want, got)
        }
    }
}

export function test_cx_external_thread_signal(mutable t: &testing::T) {
    t.parallel()
    when runtime::GOOS is {
        "plan9" | "windows" => {
            t.skipf("no pthreads on %s", runtime::GOOS)
        }
    }
    if runtime::GOOS == "freebsd" and race::ENABLED {
        t.skipf("race + cx freebsd not supported. See https://go.dev/issue/73788.")
    }
    let got = run_test_prog(t, "testprogcx", "CxExternalThreadSignal")
    {
        let want = "OK\n"
        if got != want {
            if runtime::GOOS == "ios" and strings::contains(got, "C signal did not crash as expected") {
                testenv::skip_flaky(t, 59913)
            }
            t.fatalf("expected %q, but got:\n%s", want, got)
        }
    }
}

export function test_cx_dll_imports(mutable t: &testing::T) {
    if runtime::GOOS != "windows" {
        t.skip("skipping windows specific test")
    }
    if runtime::GOOS == "freebsd" and race::ENABLED {
        t.skipf("race + cx freebsd not supported. See https://go.dev/issue/73788.")
    }
    let got = run_test_prog(t, "testprogcx", "CxDLLImportsMain")
    let want = "OK\n"
    if got != want {
        t.fatalf("expected %q, but got %v", want, got)
    }
}

export function test_cx_exec_signal_mask(mutable t: &testing::T) {
    t.parallel()
    when runtime::GOOS is {
        "windows" | "plan9" => {
            t.skipf("skipping signal mask test on %s", runtime::GOOS)
        }
    }
    if runtime::GOOS == "freebsd" and race::ENABLED {
        t.skipf("race + cx freebsd not supported. See https://go.dev/issue/73788.")
    }
    let got = run_test_prog(t, "testprogcx", "CxExecSignalMask", "GOTRACEBACK=system")
    let want = "OK\n"
    if got != want {
        t.errorf("expected %q, got %v", want, got)
    }
}

export function test_ensure_drop_m(mutable t: &testing::T) {
    t.parallel()
    when runtime::GOOS is {
        "windows" | "plan9" => {
            t.skipf("skipping dropm test on %s", runtime::GOOS)
        }
    }
    if runtime::GOOS == "freebsd" and race::ENABLED {
        t.skipf("race + cx freebsd not supported. See https://go.dev/issue/73788.")
    }
    let got = run_test_prog(t, "testprogcx", "EnsureDropM")
    let want = "OK\n"
    if got != want {
        t.errorf("expected %q, got %v", want, got)
    }
}

// Test for issue 14387.
// Test that the program that doesn't need any cx pointer checking
// takes about the same amount of time with it as without it.
export function test_cx_check_bytes(mutable t: &testing::T) {
    t.parallel()
    testenv::must_have_go_build(t)
    if runtime::GOOS == "freebsd" and race::ENABLED {
        t.skipf("race + cx freebsd not supported. See https://go.dev/issue/73788.")
    }
    let (exe, err) = build_test_prog(t, "testprogcx")
    if err != nil {
        t.fatal(err)
    }
    // Try it 10 times to avoid flakiness.
    const TRIES = 10
    let mutable tot1: time::Duration = 0
    let mutable tot2: time::Duration = 0
    {
        let mutable i = 0
        while i < TRIES {
            let mutable cmd = testenv::clean_cmd_env(exec::command(exe, "CxCheckBytes"))
            cmd.env = cmd.env.appending_all(["GODEBUG=cxcheck=0", fmt::sprintf("GO_CXCHECKBYTES_TRY=%d", i)])
            let mutable start = time::now()
            cmd.run()
            let d1 = time::since(start)
            cmd = testenv::clean_cmd_env(exec::command(exe, "CxCheckBytes"))
            cmd.env = cmd.env.appending(fmt::sprintf("GO_CXCHECKBYTES_TRY=%d", i))
            start = time::now()
            cmd.run()
            let d2 = time::since(start)
            if d1 * 20 > d2 {
                return
            }
            tot1 += d1
            tot2 += d2
            i += 1
        }
    }
    t.errorf("cx check too slow: got %v, expected at most %v", tot2 / TRIES, tot1 / TRIES * 20)
}

export function test_cx_panic_deadlock(mutable t: &testing::T) {
    t.parallel()
    if runtime::GOOS == "freebsd" and race::ENABLED {
        t.skipf("race + cx freebsd not supported. See https://go.dev/issue/73788.")
    }
    let got = run_test_prog(t, "testprogcx", "CxPanicDeadlock")
    let want = "panic: cx error\n\n"
    if not strings::has_prefix(got, want) {
        t.fatalf("output does not start with %q:\n%s", want, got)
    }
}

export function test_cx_c_code_sigprof(mutable t: &testing::T) {
    t.parallel()
    if runtime::GOOS == "freebsd" and race::ENABLED {
        t.skipf("race + cx freebsd not supported. See https://go.dev/issue/73788.")
    }
    let got = run_test_prog(t, "testprogcx", "CxCCodeSIGPROF")
    let want = "OK\n"
    if got != want {
        t.errorf("expected %q got %v", want, got)
    }
}

export function test_cx_pprof_callback(mutable t: &testing::T) {
    if testing::short() {
        t.skip("skipping in short mode")
    }
    when runtime::GOOS is {
        "windows" | "plan9" => {
            t.skipf("skipping cx pprof callback test on %s", runtime::GOOS)
        }
    }
    if runtime::GOOS == "freebsd" and race::ENABLED {
        t.skipf("race + cx freebsd not supported. See https://go.dev/issue/73788.")
    }
    let got = run_test_prog(t, "testprogcx", "CxPprofCallback")
    let want = "OK\n"
    if got != want {
        t.errorf("expected %q got %v", want, got)
    }
}

export function test_cx_crash_traceback(mutable t: &testing::T) {
    t.parallel()
    {
        let platform = runtime::GOOS + "/" + runtime::GOARCH
        when platform is {
            "darwin/amd64" => {
            }
            "linux/amd64" => {
            }
            "linux/arm64" => {
            }
            "linux/loong64" => {
            }
            "linux/ppc64" => {
            }
            "linux/ppc64le" => {
            }
            _ => {
                t.skipf("not yet supported on %s", platform)
            }
        }
    }
    if asan::ENABLED or msan::ENABLED {
        t.skip("skipping test on ASAN/MSAN: triggers SIGSEGV in sanitizer runtime")
    }
    if runtime::GOOS == "freebsd" and race::ENABLED {
        t.skipf("race + cx freebsd not supported. See https://go.dev/issue/73788.")
    }
    let got = run_test_prog(t, "testprogcx", "CrashTraceback")
    {
        let mutable i = 1
        while i <= 3 {
            if not strings::contains(got, fmt::sprintf("cx symbolizer:%d", i)) {
                t.errorf("missing cx symbolizer:%d in %s", i, got)
            }
            i += 1
        }
    }
}

export function test_cx_crash_traceback_go(mutable t: &testing::T) {
    t.parallel()
    {
        let platform = runtime::GOOS + "/" + runtime::GOARCH
        when platform is {
            "darwin/amd64" => {
            }
            "linux/amd64" => {
            }
            "linux/arm64" => {
            }
            "linux/loong64" => {
            }
            "linux/ppc64" => {
            }
            "linux/ppc64le" => {
            }
            _ => {
                t.skipf("not yet supported on %s", platform)
            }
        }
    }
    if runtime::GOOS == "freebsd" and race::ENABLED {
        t.skipf("race + cx freebsd not supported. See https://go.dev/issue/73788.")
    }
    let got = run_test_prog(t, "testprogcx", "CrashTracebackGo")
    {
        let mutable i = 1
        while i <= 3 {
            let want = fmt::sprintf("main.h%d", i)
            if not strings::contains(got, want) {
                t.errorf("missing %s", want)
            }
            i += 1
        }
    }
}

export function test_cx_traceback_context(mutable t: &testing::T) {
    t.parallel()
    if runtime::GOOS == "freebsd" and race::ENABLED {
        t.skipf("race + cx freebsd not supported. See https://go.dev/issue/73788.")
    }
    let got = run_test_prog(t, "testprogcx", "TracebackContext")
    let want = "OK\n"
    if got != want {
        t.errorf("expected %q got %v", want, got)
    }
}

export function test_cx_traceback_context_preemption(mutable t: &testing::T) {
    t.parallel()
    if runtime::GOOS == "freebsd" and race::ENABLED {
        t.skipf("race + cx freebsd not supported. See https://go.dev/issue/73788.")
    }
    let got = run_test_prog(t, "testprogcx", "TracebackContextPreemption")
    let want = "OK\n"
    if got != want {
        t.errorf("expected %q got %v", want, got)
    }
}

export function test_cx_traceback_context_profile(mutable t: &testing::T) {
    t.parallel()
    if runtime::GOOS == "freebsd" and race::ENABLED {
        t.skipf("race + cx freebsd not supported. See https://go.dev/issue/73788.")
    }
    let got = run_test_prog(t, "testprogcx", "TracebackContextProfile")
    let want = "OK\n"
    if got != want {
        t.errorf("expected %q got %v", want, got)
    }
}

function test_cx_pprof_inner(mutable t: &testing::T, build_arg: string, run_arg: string, top: string, bottom: string) {
    t.parallel()
    if runtime::GOOS != "linux" or (runtime::GOARCH != "amd64" and runtime::GOARCH != "ppc64" and runtime::GOARCH != "ppc64le" and runtime::GOARCH != "arm64" and runtime::GOARCH != "loong64") {
        t.skipf("not yet supported on %s/%s", runtime::GOOS, runtime::GOARCH)
    }
    if runtime::GOOS == "freebsd" and race::ENABLED {
        t.skipf("race + cx freebsd not supported. See https://go.dev/issue/73788.")
    }
    testenv::must_have_go_run(t)
    let mutable args: [string] = nil
    if build_arg != "" {
        args = args.appending(build_arg)
    }
    let (exe, mutable err) = build_test_prog(t, "testprogcx", args...)
    if err != nil {
        t.fatal(err)
    }
    let mutable cmd = testenv::clean_cmd_env(exec::command(exe, run_arg))
    let (got, _re_0_1) = cmd.combined_output()
    err = _re_0_1
    if err != nil {
        if testenv::builder() == "linux-amd64-alpine" {
            t.skipf("Skipping failing test on Alpine (golang.org/issue/18243). Ignoring error: %v", err)
        }
        t.fatalf("%s\n\n%v", got, err)
    }
    let fn = strings::trim_space(got as string)
    defer os::remove(fn)
    {
        let mutable try = 0
        while try < 2 {
            let mutable cmd = testenv::clean_cmd_env(exec::command(testenv::go_tool_path(t), "tool", "pprof", "-tagignore=ignore", "-traces"))
            if try == 0 {
                cmd.args = cmd.args.appending_all([exe, fn])
            } else {
                cmd.args = cmd.args.appending(fn)
            }
            let mutable found = false
            for (i, e) in cmd.env {
                if strings::has_prefix(e, "PPROF_TMPDIR=") {
                    cmd.env[i] = "PPROF_TMPDIR=" + os::temp_dir()
                    found = true
                    break
                }
            }
            if not found {
                cmd.env = cmd.env.appending("PPROF_TMPDIR=" + os::temp_dir())
            }
            let (out, err) = cmd.combined_output()
            t.logf("%s:\n%s", cmd.args, out)
            if err != nil {
                t.error(err)
                try += 1
                continue
            }
            let trace = find_trace(out as string, top)
            if trace.length() == 0 {
                t.errorf("%s traceback missing.", top)
                try += 1
                continue
            }
            if trace[trace.length() - 1] != bottom {
                t.errorf("invalid traceback origin: got=%v; want=[%s ... %s]", trace, top, bottom)
            }
            try += 1
        }
    }
}

export function test_cx_pprof(t: &testing::T) {
    test_cx_pprof_inner(t, "", "CxPprof", "cpuHog", "runtime.main")
}

export function test_cx_pprof_pie(mutable t: &testing::T) {
    if race::ENABLED {
        t.skip("skipping test: -race + PIE not supported")
    }
    test_cx_pprof_inner(t, "-buildmode=pie", "CxPprof", "cpuHog", "runtime.main")
}

export function test_cx_pprof_thread(t: &testing::T) {
    test_cx_pprof_inner(t, "", "CxPprofThread", "cpuHogThread", "cpuHogThread2")
}

export function test_cx_pprof_thread_no_traceback(t: &testing::T) {
    test_cx_pprof_inner(t, "", "CxPprofThreadNoTraceback", "cpuHogThread", "runtime._ExternalCode")
}

export function test_race_prof(mutable t: &testing::T) {
    if not race::ENABLED {
        t.skip("skipping: race detector not enabled")
    }
    if runtime::GOOS == "windows" {
        t.skipf("skipping: test requires pthread support")
    }
    if runtime::GOOS == "freebsd" and race::ENABLED {
        t.skipf("race + cx freebsd not supported. See https://go.dev/issue/73788.")
    }
    testenv::must_have_go_run(t)
    let (exe, mutable err) = build_test_prog(t, "testprogcx")
    if err != nil {
        t.fatal(err)
    }
    let (got, _re_1_1) = testenv::clean_cmd_env(exec::command(exe, "CxRaceprof")).combined_output()
    err = _re_1_1
    if err != nil {
        t.fatal(err)
    }
    let want = "OK\n"
    if got as string != want {
        t.errorf("expected %q got %s", want, got)
    }
}

export function test_race_signal(mutable t: &testing::T) {
    if not race::ENABLED {
        t.skip("skipping: race detector not enabled")
    }
    if runtime::GOOS == "windows" {
        t.skipf("skipping: test requires pthread support")
    }
    if runtime::GOOS == "darwin" or runtime::GOOS == "ios" {
        testenv::skip_flaky(t, 60316)
    }
    if runtime::GOOS == "freebsd" and race::ENABLED {
        t.skipf("race + cx freebsd not supported. See https://go.dev/issue/73788.")
    }
    t.parallel()
    testenv::must_have_go_run(t)
    let (exe, mutable err) = build_test_prog(t, "testprogcx")
    if err != nil {
        t.fatal(err)
    }
    let (got, _re_2_1) = testenv::clean_cmd_env(testenv::command(t, exe, "CxRaceSignal")).combined_output()
    err = _re_2_1
    if err != nil {
        t.logf("%s\n", got)
        t.fatal(err)
    }
    let want = "OK\n"
    if got as string != want {
        t.errorf("expected %q got %s", want, got)
    }
}

export function test_cx_num_goroutine(mutable t: &testing::T) {
    when runtime::GOOS is {
        "windows" | "plan9" => {
            t.skipf("skipping numgoroutine test on %s", runtime::GOOS)
        }
    }
    if runtime::GOOS == "freebsd" and race::ENABLED {
        t.skipf("race + cx freebsd not supported. See https://go.dev/issue/73788.")
    }
    t.parallel()
    let got = run_test_prog(t, "testprogcx", "NumGoroutine")
    let want = "OK\n"
    if got != want {
        t.errorf("expected %q got %v", want, got)
    }
}

export function test_catch_panic(mutable t: &testing::T) {
    t.parallel()
    when runtime::GOOS is {
        "plan9" | "windows" => {
            t.skipf("no signals on %s", runtime::GOOS)
        }
        "darwin" => {
            if runtime::GOARCH == "amd64" {
                t.skipf("crash() on darwin/amd64 doesn't raise SIGABRT")
            }
        }
    }
    if runtime::GOOS == "freebsd" and race::ENABLED {
        t.skipf("race + cx freebsd not supported. See https://go.dev/issue/73788.")
    }
    testenv::must_have_go_run(t)
    let (exe, err) = build_test_prog(t, "testprogcx")
    if err != nil {
        t.fatal(err)
    }
    for early in (([boolean]) { true, false }) {
        let mutable cmd = testenv::clean_cmd_env(exec::command(exe, "CxCatchPanic"))
        cmd.env = cmd.env.appending("GOTRACEBACK=crash")
        if early {
            cmd.env = cmd.env.appending("CXCATCHPANIC_EARLY_HANDLER=1")
        }
        {
            let (out, err) = cmd.combined_output()
            if err != nil {
                t.errorf("testprogcx CxCatchPanic failed: %v\n%s", err, out)
            }
        }
    }
}

export function test_cx_lock_os_thread_exit(mutable t: &testing::T) {
    when runtime::GOOS is {
        "plan9" | "windows" => {
            t.skipf("no pthreads on %s", runtime::GOOS)
        }
    }
    if runtime::GOOS == "freebsd" and race::ENABLED {
        t.skipf("race + cx freebsd not supported. See https://go.dev/issue/73788.")
    }
    t.parallel()
    test_lock_os_thread_exit(t, "testprogcx")
}

export function test_windows_stack_memory_cx(mutable t: &testing::T) {
    if runtime::GOOS != "windows" {
        t.skip("skipping windows specific test")
    }
    if race::ENABLED {
        t.skip("skipping test: race mode uses more stack memory")
    }
    testenv::skip_flaky(t, 22575)
    let o = run_test_prog(t, "testprogcx", "StackMemory")
    let (stack_usage, err) = strconv::atoi(o)
    if err != nil {
        t.fatalf("Failed to read stack usage: %v", err)
    }
    {
        let expected = 100 << 10
        let got = stack_usage
        if got > expected {
            t.fatalf("expected < %d bytes of memory per thread, got %d", expected, got)
        }
    }
}

export function test_sig_stack_swapping(mutable t: &testing::T) {
    when runtime::GOOS is {
        "plan9" | "windows" => {
            t.skipf("no sigaltstack on %s", runtime::GOOS)
        }
    }
    if runtime::GOOS == "freebsd" and race::ENABLED {
        t.skipf("race + cx freebsd not supported. See https://go.dev/issue/73788.")
    }
    t.parallel()
    let got = run_test_prog(t, "testprogcx", "SigStack")
    let want = "OK\n"
    if got != want {
        t.errorf("expected %q got %v", want, got)
    }
}

export function test_cx_traceback_sigpanic(mutable t: &testing::T) {
    if runtime::GOOS == "windows" {
        t.skip("no sigpanic in C on windows")
    }
    if asan::ENABLED or msan::ENABLED {
        t.skip("skipping test on ASAN/MSAN: triggers SIGSEGV in sanitizer runtime")
    }
    if runtime::GOOS == "freebsd" and race::ENABLED {
        t.skipf("race + cx freebsd not supported. See https://go.dev/issue/73788.")
    }
    if runtime::GOOS == "ios" {
        testenv::skip_flaky(t, 59912)
    }
    t.parallel()
    let got = run_test_prog(t, "testprogcx", "TracebackSigpanic")
    t.log(got)
    let want = "main.TracebackSigpanic"
    if not strings::contains(got, want) {
        if runtime::GOOS == "android" and (runtime::GOARCH == "arm" or runtime::GOARCH == "arm64") {
            testenv::skip_flaky(t, 58794)
        }
        t.errorf("did not see %q in output", want)
    }
    let mutable nowant = "runtime.sigpanic"
    if strings::contains(got, nowant) {
        t.errorf("unexpectedly saw %q in output", nowant)
    }
    nowant = "runtime: "
    if strings::contains(got, nowant) {
        t.errorf("unexpectedly saw %q in output", nowant)
    }
}

export function test_cx_panic_callback(mutable t: &testing::T) {
    if runtime::GOOS == "freebsd" and race::ENABLED {
        t.skipf("race + cx freebsd not supported. See https://go.dev/issue/73788.")
    }
    t.parallel()
    let got = run_test_prog(t, "testprogcx", "PanicCallback")
    t.log(got)
    let mutable want = "panic: runtime error: invalid memory address or nil pointer dereference"
    if not strings::contains(got, want) {
        t.errorf("did not see %q in output", want)
    }
    want = "panic_callback"
    if not strings::contains(got, want) {
        t.errorf("did not see %q in output", want)
    }
    want = "PanicCallback"
    if not strings::contains(got, want) {
        t.errorf("did not see %q in output", want)
    }
    let nowant = "runtime: "
    if strings::contains(got, nowant) {
        t.errorf("did not see %q in output", want)
    }
}

// Test that C code called via cx can use large Windows thread stacks
// and call back in to Go without crashing. See issue #20975.
// See also TestBigStackCallbackSyscall.
export function test_big_stack_callback_cx(mutable t: &testing::T) {
    if runtime::GOOS != "windows" {
        t.skip("skipping windows specific test")
    }
    t.parallel()
    let got = run_test_prog(t, "testprogcx", "BigStack")
    let want = "OK\n"
    if got != want {
        t.errorf("expected %q got %v", want, got)
    }
}

function next_trace(lines: [string]) -> ([string], [string]) {
    let mutable trace: [string] = nil
    for (n, line) in lines {
        if strings::has_prefix(line, "---") {
            return (trace, lines[n + 1..])
        }
        let fields = strings::fields(strings::trim_space(line))
        if fields.length() == 0 {
            continue
        }
        trace = trace.appending(fields[fields.length() - 1])
    }
    return (nil, nil)
}

function find_trace(text: string, top: string) -> [string] {
    let mutable lines = strings::split(text, "\n")
    (_, lines) = next_trace(lines)
    while lines.length() > 0 {
        let mutable t: [string] = nil
        (t, lines) = next_trace(lines)
        if t.length() == 0 {
            continue
        }
        if t[0] == top {
            return t
        }
    }
    return nil
}

export function test_segv(mutable t: &testing::T) {
    when runtime::GOOS is {
        "plan9" | "windows" => {
            t.skipf("no signals on %s", runtime::GOOS)
        }
    }
    if race::ENABLED or asan::ENABLED or msan::ENABLED {
        t.skip("skipping test on race/ASAN/MSAN: triggers SIGSEGV in sanitizer runtime")
    }
    for test in (([string]) { "Segv", "SegvInCx", "TgkillSegv", "TgkillSegvInCx" }) {
        if runtime::GOOS != "linux" and strings::has_prefix(test, "Tgkill") {
            continue
        }
        t.run(test, function(mutable t: &testing::T) {
            if test == "SegvInCx" and runtime::GOOS == "ios" {
                testenv::skip_flaky(t, 59947)
            }
            if strings::has_suffix(test, "InCx") and runtime::GOOS == "freebsd" and race::ENABLED {
                t.skipf("race + cx freebsd not supported. See https://go.dev/issue/73788.")
            }
            t.parallel()
            let mutable prog = "testprog"
            if strings::has_suffix(test, "InCx") {
                prog = "testprogcx"
            }
            let got = run_test_prog(t, prog, test)
            t.log(got)
            let want = "SIGSEGV"
            if not strings::contains(got, want) {
                if runtime::GOOS == "darwin" and runtime::GOARCH == "amd64" and strings::contains(got, "fatal: morestack on g0") {
                    testenv::skip_flaky(t, 39457)
                }
                t.errorf("did not see %q in output", want)
            }
            when runtime::GOOS is {
                "darwin" | "ios" | "illumos" | "solaris" => {
                    testenv::skip_flaky(t, 49182)
                }
                "linux" => {
                    if runtime::GOARCH == "386" {
                        testenv::skip_flaky(t, 50504)
                    }
                }
            }
            if test == "SegvInCx" and strings::contains(got, "unknown pc") {
                testenv::skip_flaky(t, 50979)
            }
            for nowant in (([string]) { "fatal error: ", "runtime: " }) {
                if strings::contains(got, nowant) {
                    if runtime::GOOS == "darwin" and strings::contains(got, "0xb01dfacedebac1e") {
                        t.skip("skipping due to Darwin handling of malformed addresses")
                    }
                    t.errorf("unexpectedly saw %q in output", nowant)
                }
            }
        })
    }
}

export function test_abort_in_cx(mutable t: &testing::T) {
    when runtime::GOOS is {
        "plan9" | "windows" => {
            t.skipf("no signals on %s", runtime::GOOS)
        }
    }
    if runtime::GOOS == "freebsd" and race::ENABLED {
        t.skipf("race + cx freebsd not supported. See https://go.dev/issue/73788.")
    }
    t.parallel()
    let got = run_test_prog(t, "testprogcx", "Abort")
    t.log(got)
    let want = "SIGABRT"
    if not strings::contains(got, want) {
        t.errorf("did not see %q in output", want)
    }
    let nowant = "runtime: "
    if strings::contains(got, nowant) {
        t.errorf("did not see %q in output", want)
    }
}

// test_eintr tests that we handle EINTR correctly.
// See issue #20400 and friends.
export function test_eintr(mutable t: &testing::T) {
    when runtime::GOOS is {
        "plan9" | "windows" => {
            t.skipf("no EINTR on %s", runtime::GOOS)
        }
    }
    if runtime::GOOS == "freebsd" and race::ENABLED {
        t.skipf("race + cx freebsd not supported. See https://go.dev/issue/73788.")
    }
    t.parallel()
    let output = run_test_prog(t, "testprogcx", "EINTR")
    let want = "OK\n"
    if output != want {
        t.fatalf("want %s, got %s\n", want, output)
    }
}

// Issue #42207.
export function test_needm_deadlock(mutable t: &testing::T) {
    when runtime::GOOS is {
        "plan9" | "windows" => {
            t.skipf("no signals on %s", runtime::GOOS)
        }
    }
    if runtime::GOOS == "freebsd" and race::ENABLED {
        t.skipf("race + cx freebsd not supported. See https://go.dev/issue/73788.")
    }
    let output = run_test_prog(t, "testprogcx", "NeedmDeadlock")
    let want = "OK\n"
    if output != want {
        t.fatalf("want %s, got %s\n", want, output)
    }
}

export function test_cx_no_callback(mutable t: &testing::T) {
    if runtime::GOOS == "freebsd" and race::ENABLED {
        t.skipf("race + cx freebsd not supported. See https://go.dev/issue/73788.")
    }
    let got = run_test_prog(t, "testprogcx", "CxNoCallback")
    let want = "function marked with #cx nocallback called back into Go"
    if not strings::contains(got, want) {
        t.fatalf("did not see %q in output:\n%s", want, got)
    }
}

export function test_cx_no_escape(mutable t: &testing::T) {
    if asan::ENABLED {
        t.skip("skipping test: ASAN forces extra heap allocations")
    }
    if runtime::GOOS == "freebsd" and race::ENABLED {
        t.skipf("race + cx freebsd not supported. See https://go.dev/issue/73788.")
    }
    let got = run_test_prog(t, "testprogcx", "CxNoEscape")
    let want = "OK\n"
    if got != want {
        t.fatalf("want %s, got %s\n", want, got)
    }
}

// Issue #63739.
export function test_cx_escape_with_multiple_pointers(mutable t: &testing::T) {
    if runtime::GOOS == "freebsd" and race::ENABLED {
        t.skipf("race + cx freebsd not supported. See https://go.dev/issue/73788.")
    }
    let got = run_test_prog(t, "testprogcx", "CxEscapeWithMultiplePointers")
    let want = "OK\n"
    if got != want {
        t.fatalf("output is %s; want %s", got, want)
    }
}

export function test_cx_traceback_goroutine_profile(mutable t: &testing::T) {
    if runtime::GOOS == "freebsd" and race::ENABLED {
        t.skipf("race + cx freebsd not supported. See https://go.dev/issue/73788.")
    }
    let output = run_test_prog(t, "testprogcx", "GoroutineProfile")
    let want = "OK\n"
    if output != want {
        t.fatalf("want %s, got %s\n", want, output)
    }
}

export function test_cx_sigfwd(mutable t: &testing::T) {
    t.parallel()
    if not goos::IS_UNIX {
        t.skipf("no signals on %s", runtime::GOOS)
    }
    if runtime::GOOS == "freebsd" and race::ENABLED {
        t.skipf("race + cx freebsd not supported. See https://go.dev/issue/73788.")
    }
    let got = run_test_prog(t, "testprogcx", "CxSigfwd", "GO_TEST_CXSIGFWD=1")
    {
        let want = "OK\n"
        if got != want {
            t.fatalf("expected %q, but got:\n%s", want, got)
        }
    }
}

export function test_destructor_callback(mutable t: &testing::T) {
    if runtime::GOOS == "freebsd" and race::ENABLED {
        t.skipf("race + cx freebsd not supported. See https://go.dev/issue/73788.")
    }
    t.parallel()
    let got = run_test_prog(t, "testprogcx", "DestructorCallback")
    {
        let want = "OK\n"
        if got != want {
            t.errorf("expected %q, but got:\n%s", want, got)
        }
    }
}

export function test_ensure_bind_m(mutable t: &testing::T) {
    t.parallel()
    when runtime::GOOS is {
        "windows" | "plan9" => {
            t.skipf("skipping bindm test on %s", runtime::GOOS)
        }
    }
    if runtime::GOOS == "freebsd" and race::ENABLED {
        t.skipf("race + cx freebsd not supported. See https://go.dev/issue/73788.")
    }
    let got = run_test_prog(t, "testprogcx", "EnsureBindM")
    let want = "OK\n"
    if got != want {
        t.errorf("expected %q, got %v", want, got)
    }
}

export function test_stack_switch_callback(mutable t: &testing::T) {
    t.parallel()
    when runtime::GOOS is {
        "windows" | "plan9" | "android" | "ios" | "openbsd" => {
            t.skipf("skipping test on %s", runtime::GOOS)
        }
    }
    if asan::ENABLED {
        t.skip("skipping test on ASAN because ASAN doesn't fully support makecontext/swapcontext functions")
    }
    if runtime::GOOS == "freebsd" and race::ENABLED {
        t.skipf("race + cx freebsd not supported. See https://go.dev/issue/73788.")
    }
    let got = run_test_prog(t, "testprogcx", "StackSwitchCallback")
    let skip = "SKIP\n"
    if got == skip {
        t.skip("skipping on musl/bionic libc")
    }
    let want = "OK\n"
    if got != want {
        t.errorf("expected %q, got %v", want, got)
    }
}

export function test_cx_to_go_call_goexit(mutable t: &testing::T) {
    if runtime::GOOS == "plan9" or runtime::GOOS == "windows" {
        t.skipf("no pthreads on %s", runtime::GOOS)
    }
    if runtime::GOOS == "freebsd" and race::ENABLED {
        t.skipf("race + cx freebsd not supported. See https://go.dev/issue/73788.")
    }
    let output = run_test_prog(t, "testprogcx", "CxToGoCallGoexit")
    if not strings::contains(output, "runtime.Goexit called in a thread that was not created by the Go runtime") {
        t.fatalf("output should contain %s, got %s", "runtime.Goexit called in a thread that was not created by the Go runtime", output)
    }
}
