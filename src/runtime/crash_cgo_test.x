// Copyright 2012 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build cgo

// Translated from go1.27.5 src/runtime/crash_cgo_test.go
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
import unsafe as _

//go:linkname test_cgo_crash_handler runtime.TestCgoCrashHandler
export function test_cgo_crash_handler(mutable t: &testing::T) {
    t.parallel()
    test_crash_handler(t, true)
}

//go:linkname test_cgo_signal_deadlock runtime.TestCgoSignalDeadlock
export function test_cgo_signal_deadlock(mutable t: &testing::T) {
    if testing::short() and runtime::GOOS == "windows" {
        t.skip("Skipping in short mode")
    }
    if runtime::GOOS == "freebsd" and race::ENABLED {
        t.skipf("race + cgo freebsd not supported. See https://go.dev/issue/73788.")
    }
    let got = run_test_prog(t, "testprogcgo", "CgoSignalDeadlock")
    let want = "OK\n"
    if got != want {
        t.fatalf("expected %q, but got:\n%s", want, got)
    }
}

//go:linkname test_cgo_traceback runtime.TestCgoTraceback
export function test_cgo_traceback(mutable t: &testing::T) {
    if runtime::GOOS == "freebsd" and race::ENABLED {
        t.skipf("race + cgo freebsd not supported. See https://go.dev/issue/73788.")
    }
    t.parallel()
    let got = run_test_prog(t, "testprogcgo", "CgoTraceback")
    let want = "OK\n"
    if got != want {
        t.fatalf("expected %q, but got:\n%s", want, got)
    }
}

//go:linkname test_cgo_callback_gc runtime.TestCgoCallbackGC
export function test_cgo_callback_gc(mutable t: &testing::T) {
    t.parallel()
    when runtime::GOOS is {
        "plan9" | "windows" => {
            t.skipf("no pthreads on %s", runtime::GOOS)
        }
    }
    if runtime::GOOS == "freebsd" and race::ENABLED {
        t.skipf("race + cgo freebsd not supported. See https://go.dev/issue/73788.")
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
    let got = run_test_prog(t, "testprogcgo", "CgoCallbackGC")
    let want = "OK\n"
    if got != want {
        t.fatalf("expected %q, but got:\n%s", want, got)
    }
}

//go:linkname test_cgo_callback_pprof runtime.TestCgoCallbackPprof
export function test_cgo_callback_pprof(mutable t: &testing::T) {
    t.parallel()
    when runtime::GOOS is {
        "plan9" | "windows" => {
            t.skipf("no pthreads on %s", runtime::GOOS)
        }
    }
    if runtime::GOOS == "freebsd" and race::ENABLED {
        t.skipf("race + cgo freebsd not supported. See https://go.dev/issue/73788.")
    }
    if testenv::cpu_profiling_broken() {
        t.skip("skipping on platform with broken profiling")
    }
    let got = run_test_prog(t, "testprogcgo", "CgoCallbackPprof")
    {
        let want = "OK\n"
        if got != want {
            t.fatalf("expected %q, but got:\n%s", want, got)
        }
    }
}

//go:linkname test_cgo_callback_x15 runtime.TestCgoCallbackX15
export function test_cgo_callback_x15(mutable t: &testing::T) {
    t.parallel()
    if runtime::GOARCH != "amd64" {
        t.skipf("X15 test only relevant on amd64")
    }
    if runtime::GOOS == "freebsd" and race::ENABLED {
        t.skipf("race + cgo freebsd not supported. See https://go.dev/issue/73788.")
    }
    let got = run_test_prog(t, "testprogcgo", "CgoCallbackX15")
    {
        let want = "OK\n"
        if got != want {
            t.fatalf("expected %q, but got:\n%s", want, got)
        }
    }
}

//go:linkname test_secret_cgo runtime.TestSecretCgo
export function test_secret_cgo(mutable t: &testing::T) {
    t.parallel()
    testenv::must_have_go_build(t)
    testenv::must_have_cgo(t)
    let exe = filepath::join(t.temp_dir(), "secretcgo.exe")
    let mutable cmd = exec::command(testenv::go_tool_path(t), "build", "-o", exe)
    cmd.dir = "testdata/testprogcgo"
    cmd = testenv::clean_cmd_env(cmd)
    cmd.env = cmd.env.appending("GOEXPERIMENT=runtimesecret")
    let (out, err) = cmd.combined_output()
    if err != nil {
        t.fatalf("building testprogcgo with runtimesecret: %v\n%s", err, out)
    }
    let got = run_built_test_prog(t, exe, "SecretCgo")
    {
        let want = "OK\n"
        if got != want {
            t.fatalf("expected %q, got:\n%s", want, got)
        }
    }
}

//go:linkname test_cgo_external_thread_panic runtime.TestCgoExternalThreadPanic
export function test_cgo_external_thread_panic(mutable t: &testing::T) {
    t.parallel()
    if runtime::GOOS == "plan9" {
        t.skipf("no pthreads on %s", runtime::GOOS)
    }
    if runtime::GOOS == "freebsd" and race::ENABLED {
        t.skipf("race + cgo freebsd not supported. See https://go.dev/issue/73788.")
    }
    let got = run_test_prog(t, "testprogcgo", "CgoExternalThreadPanic")
    let want = "panic: BOOM"
    if not strings::contains(got, want) {
        t.fatalf("want failure containing %q. output:\n%s\n", want, got)
    }
}

//go:linkname test_cgo_external_thread_sigprof runtime.TestCgoExternalThreadSIGPROF
export function test_cgo_external_thread_sigprof(mutable t: &testing::T) {
    t.parallel()
    when runtime::GOOS is {
        "plan9" | "windows" => {
            t.skipf("no pthreads on %s", runtime::GOOS)
        }
    }
    if runtime::GOOS == "freebsd" and race::ENABLED {
        t.skipf("race + cgo freebsd not supported. See https://go.dev/issue/73788.")
    }
    let got = run_test_prog(t, "testprogcgo", "CgoExternalThreadSIGPROF", "GO_START_SIGPROF_THREAD=1")
    {
        let want = "OK\n"
        if got != want {
            t.fatalf("expected %q, but got:\n%s", want, got)
        }
    }
}

//go:linkname test_cgo_external_thread_signal runtime.TestCgoExternalThreadSignal
export function test_cgo_external_thread_signal(mutable t: &testing::T) {
    t.parallel()
    when runtime::GOOS is {
        "plan9" | "windows" => {
            t.skipf("no pthreads on %s", runtime::GOOS)
        }
    }
    if runtime::GOOS == "freebsd" and race::ENABLED {
        t.skipf("race + cgo freebsd not supported. See https://go.dev/issue/73788.")
    }
    let got = run_test_prog(t, "testprogcgo", "CgoExternalThreadSignal")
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

//go:linkname test_cgo_dll_imports runtime.TestCgoDLLImports
export function test_cgo_dll_imports(mutable t: &testing::T) {
    if runtime::GOOS != "windows" {
        t.skip("skipping windows specific test")
    }
    if runtime::GOOS == "freebsd" and race::ENABLED {
        t.skipf("race + cgo freebsd not supported. See https://go.dev/issue/73788.")
    }
    let got = run_test_prog(t, "testprogcgo", "CgoDLLImportsMain")
    let want = "OK\n"
    if got != want {
        t.fatalf("expected %q, but got %v", want, got)
    }
}

//go:linkname test_cgo_exec_signal_mask runtime.TestCgoExecSignalMask
export function test_cgo_exec_signal_mask(mutable t: &testing::T) {
    t.parallel()
    when runtime::GOOS is {
        "windows" | "plan9" => {
            t.skipf("skipping signal mask test on %s", runtime::GOOS)
        }
    }
    if runtime::GOOS == "freebsd" and race::ENABLED {
        t.skipf("race + cgo freebsd not supported. See https://go.dev/issue/73788.")
    }
    let got = run_test_prog(t, "testprogcgo", "CgoExecSignalMask", "GOTRACEBACK=system")
    let want = "OK\n"
    if got != want {
        t.errorf("expected %q, got %v", want, got)
    }
}

//go:linkname test_ensure_drop_m runtime.TestEnsureDropM
export function test_ensure_drop_m(mutable t: &testing::T) {
    t.parallel()
    when runtime::GOOS is {
        "windows" | "plan9" => {
            t.skipf("skipping dropm test on %s", runtime::GOOS)
        }
    }
    if runtime::GOOS == "freebsd" and race::ENABLED {
        t.skipf("race + cgo freebsd not supported. See https://go.dev/issue/73788.")
    }
    let got = run_test_prog(t, "testprogcgo", "EnsureDropM")
    let want = "OK\n"
    if got != want {
        t.errorf("expected %q, got %v", want, got)
    }
}

//go:linkname test_cgo_check_bytes runtime.TestCgoCheckBytes
// Test for issue 14387.
// Test that the program that doesn't need any cgo pointer checking
// takes about the same amount of time with it as without it.
export function test_cgo_check_bytes(mutable t: &testing::T) {
    t.parallel()
    testenv::must_have_go_build(t)
    if runtime::GOOS == "freebsd" and race::ENABLED {
        t.skipf("race + cgo freebsd not supported. See https://go.dev/issue/73788.")
    }
    let (exe, err) = build_test_prog(t, "testprogcgo")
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
            let mutable cmd = testenv::clean_cmd_env(exec::command(exe, "CgoCheckBytes"))
            cmd.env = cmd.env.appending_all(["GODEBUG=cgocheck=0", fmt::sprintf("GO_CGOCHECKBYTES_TRY=%d", i)])
            let mutable start = time::now()
            cmd.run()
            let d1 = time::since(start)
            cmd = testenv::clean_cmd_env(exec::command(exe, "CgoCheckBytes"))
            cmd.env = cmd.env.appending(fmt::sprintf("GO_CGOCHECKBYTES_TRY=%d", i))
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
    t.errorf("cgo check too slow: got %v, expected at most %v", tot2 / TRIES, tot1 / TRIES * 20)
}

//go:linkname test_cgo_panic_deadlock runtime.TestCgoPanicDeadlock
export function test_cgo_panic_deadlock(mutable t: &testing::T) {
    t.parallel()
    if runtime::GOOS == "freebsd" and race::ENABLED {
        t.skipf("race + cgo freebsd not supported. See https://go.dev/issue/73788.")
    }
    let got = run_test_prog(t, "testprogcgo", "CgoPanicDeadlock")
    let want = "panic: cgo error\n\n"
    if not strings::has_prefix(got, want) {
        t.fatalf("output does not start with %q:\n%s", want, got)
    }
}

//go:linkname test_cgo_c_code_sigprof runtime.TestCgoCCodeSIGPROF
export function test_cgo_c_code_sigprof(mutable t: &testing::T) {
    t.parallel()
    if runtime::GOOS == "freebsd" and race::ENABLED {
        t.skipf("race + cgo freebsd not supported. See https://go.dev/issue/73788.")
    }
    let got = run_test_prog(t, "testprogcgo", "CgoCCodeSIGPROF")
    let want = "OK\n"
    if got != want {
        t.errorf("expected %q got %v", want, got)
    }
}

//go:linkname test_cgo_pprof_callback runtime.TestCgoPprofCallback
export function test_cgo_pprof_callback(mutable t: &testing::T) {
    if testing::short() {
        t.skip("skipping in short mode")
    }
    when runtime::GOOS is {
        "windows" | "plan9" => {
            t.skipf("skipping cgo pprof callback test on %s", runtime::GOOS)
        }
    }
    if runtime::GOOS == "freebsd" and race::ENABLED {
        t.skipf("race + cgo freebsd not supported. See https://go.dev/issue/73788.")
    }
    let got = run_test_prog(t, "testprogcgo", "CgoPprofCallback")
    let want = "OK\n"
    if got != want {
        t.errorf("expected %q got %v", want, got)
    }
}

//go:linkname test_cgo_crash_traceback runtime.TestCgoCrashTraceback
export function test_cgo_crash_traceback(mutable t: &testing::T) {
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
        t.skipf("race + cgo freebsd not supported. See https://go.dev/issue/73788.")
    }
    let got = run_test_prog(t, "testprogcgo", "CrashTraceback")
    {
        let mutable i = 1
        while i <= 3 {
            if not strings::contains(got, fmt::sprintf("cgo symbolizer:%d", i)) {
                t.errorf("missing cgo symbolizer:%d in %s", i, got)
            }
            i += 1
        }
    }
}

//go:linkname test_cgo_crash_traceback_go runtime.TestCgoCrashTracebackGo
export function test_cgo_crash_traceback_go(mutable t: &testing::T) {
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
        t.skipf("race + cgo freebsd not supported. See https://go.dev/issue/73788.")
    }
    let got = run_test_prog(t, "testprogcgo", "CrashTracebackGo")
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

//go:linkname test_cgo_traceback_context runtime.TestCgoTracebackContext
export function test_cgo_traceback_context(mutable t: &testing::T) {
    t.parallel()
    if runtime::GOOS == "freebsd" and race::ENABLED {
        t.skipf("race + cgo freebsd not supported. See https://go.dev/issue/73788.")
    }
    let got = run_test_prog(t, "testprogcgo", "TracebackContext")
    let want = "OK\n"
    if got != want {
        t.errorf("expected %q got %v", want, got)
    }
}

//go:linkname test_cgo_traceback_context_preemption runtime.TestCgoTracebackContextPreemption
export function test_cgo_traceback_context_preemption(mutable t: &testing::T) {
    t.parallel()
    if runtime::GOOS == "freebsd" and race::ENABLED {
        t.skipf("race + cgo freebsd not supported. See https://go.dev/issue/73788.")
    }
    let got = run_test_prog(t, "testprogcgo", "TracebackContextPreemption")
    let want = "OK\n"
    if got != want {
        t.errorf("expected %q got %v", want, got)
    }
}

//go:linkname test_cgo_traceback_context_profile runtime.TestCgoTracebackContextProfile
export function test_cgo_traceback_context_profile(mutable t: &testing::T) {
    t.parallel()
    if runtime::GOOS == "freebsd" and race::ENABLED {
        t.skipf("race + cgo freebsd not supported. See https://go.dev/issue/73788.")
    }
    let got = run_test_prog(t, "testprogcgo", "TracebackContextProfile")
    let want = "OK\n"
    if got != want {
        t.errorf("expected %q got %v", want, got)
    }
}

//go:linkname test_cgo_pprof_inner runtime.testCgoPprof
function test_cgo_pprof_inner(mutable t: &testing::T, build_arg: string, run_arg: string, top: string, bottom: string) {
    t.parallel()
    if runtime::GOOS != "linux" or (runtime::GOARCH != "amd64" and runtime::GOARCH != "ppc64" and runtime::GOARCH != "ppc64le" and runtime::GOARCH != "arm64" and runtime::GOARCH != "loong64") {
        t.skipf("not yet supported on %s/%s", runtime::GOOS, runtime::GOARCH)
    }
    if runtime::GOOS == "freebsd" and race::ENABLED {
        t.skipf("race + cgo freebsd not supported. See https://go.dev/issue/73788.")
    }
    testenv::must_have_go_run(t)
    let mutable args: [string] = nil
    if build_arg != "" {
        args = args.appending(build_arg)
    }
    let (exe, mutable err) = build_test_prog(t, "testprogcgo", args...)
    if err != nil {
        t.fatal(err)
    }
    let mutable cmd = testenv::clean_cmd_env(exec::command(exe, run_arg))
    let mutable got: [byte] = nil
    (got, err) = cmd.combined_output()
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

//go:linkname test_cgo_pprof runtime.TestCgoPprof
export function test_cgo_pprof(t: &testing::T) {
    test_cgo_pprof_inner(t, "", "CgoPprof", "cpuHog", "runtime.main")
}

//go:linkname test_cgo_pprof_pie runtime.TestCgoPprofPIE
export function test_cgo_pprof_pie(mutable t: &testing::T) {
    if race::ENABLED {
        t.skip("skipping test: -race + PIE not supported")
    }
    test_cgo_pprof_inner(t, "-buildmode=pie", "CgoPprof", "cpuHog", "runtime.main")
}

//go:linkname test_cgo_pprof_thread runtime.TestCgoPprofThread
export function test_cgo_pprof_thread(t: &testing::T) {
    test_cgo_pprof_inner(t, "", "CgoPprofThread", "cpuHogThread", "cpuHogThread2")
}

//go:linkname test_cgo_pprof_thread_no_traceback runtime.TestCgoPprofThreadNoTraceback
export function test_cgo_pprof_thread_no_traceback(t: &testing::T) {
    test_cgo_pprof_inner(t, "", "CgoPprofThreadNoTraceback", "cpuHogThread", "runtime._ExternalCode")
}

//go:linkname test_race_prof runtime.TestRaceProf
export function test_race_prof(mutable t: &testing::T) {
    if not race::ENABLED {
        t.skip("skipping: race detector not enabled")
    }
    if runtime::GOOS == "windows" {
        t.skipf("skipping: test requires pthread support")
    }
    if runtime::GOOS == "freebsd" and race::ENABLED {
        t.skipf("race + cgo freebsd not supported. See https://go.dev/issue/73788.")
    }
    testenv::must_have_go_run(t)
    let (exe, mutable err) = build_test_prog(t, "testprogcgo")
    if err != nil {
        t.fatal(err)
    }
    let mutable got: [byte] = nil
    (got, err) = testenv::clean_cmd_env(exec::command(exe, "CgoRaceprof")).combined_output()
    if err != nil {
        t.fatal(err)
    }
    let want = "OK\n"
    if got as string != want {
        t.errorf("expected %q got %s", want, got)
    }
}

//go:linkname test_race_signal runtime.TestRaceSignal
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
        t.skipf("race + cgo freebsd not supported. See https://go.dev/issue/73788.")
    }
    t.parallel()
    testenv::must_have_go_run(t)
    let (exe, mutable err) = build_test_prog(t, "testprogcgo")
    if err != nil {
        t.fatal(err)
    }
    let mutable got: [byte] = nil
    (got, err) = testenv::clean_cmd_env(testenv::command(t, exe, "CgoRaceSignal")).combined_output()
    if err != nil {
        t.logf("%s\n", got)
        t.fatal(err)
    }
    let want = "OK\n"
    if got as string != want {
        t.errorf("expected %q got %s", want, got)
    }
}

//go:linkname test_cgo_num_goroutine runtime.TestCgoNumGoroutine
export function test_cgo_num_goroutine(mutable t: &testing::T) {
    when runtime::GOOS is {
        "windows" | "plan9" => {
            t.skipf("skipping numgoroutine test on %s", runtime::GOOS)
        }
    }
    if runtime::GOOS == "freebsd" and race::ENABLED {
        t.skipf("race + cgo freebsd not supported. See https://go.dev/issue/73788.")
    }
    t.parallel()
    let got = run_test_prog(t, "testprogcgo", "NumGoroutine")
    let want = "OK\n"
    if got != want {
        t.errorf("expected %q got %v", want, got)
    }
}

//go:linkname test_catch_panic runtime.TestCatchPanic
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
        t.skipf("race + cgo freebsd not supported. See https://go.dev/issue/73788.")
    }
    testenv::must_have_go_run(t)
    let (exe, err) = build_test_prog(t, "testprogcgo")
    if err != nil {
        t.fatal(err)
    }
    for early in [true, false] {
        let mutable cmd = testenv::clean_cmd_env(exec::command(exe, "CgoCatchPanic"))
        cmd.env = cmd.env.appending("GOTRACEBACK=crash")
        if early {
            cmd.env = cmd.env.appending("CGOCATCHPANIC_EARLY_HANDLER=1")
        }
        {
            let (out, err) = cmd.combined_output()
            if err != nil {
                t.errorf("testprogcgo CgoCatchPanic failed: %v\n%s", err, out)
            }
        }
    }
}

//go:linkname test_cgo_lock_os_thread_exit runtime.TestCgoLockOSThreadExit
export function test_cgo_lock_os_thread_exit(mutable t: &testing::T) {
    when runtime::GOOS is {
        "plan9" | "windows" => {
            t.skipf("no pthreads on %s", runtime::GOOS)
        }
    }
    if runtime::GOOS == "freebsd" and race::ENABLED {
        t.skipf("race + cgo freebsd not supported. See https://go.dev/issue/73788.")
    }
    t.parallel()
    test_lock_os_thread_exit(t, "testprogcgo")
}

//go:linkname test_windows_stack_memory_cgo runtime.TestWindowsStackMemoryCgo
export function test_windows_stack_memory_cgo(mutable t: &testing::T) {
    if runtime::GOOS != "windows" {
        t.skip("skipping windows specific test")
    }
    if race::ENABLED {
        t.skip("skipping test: race mode uses more stack memory")
    }
    testenv::skip_flaky(t, 22575)
    let o = run_test_prog(t, "testprogcgo", "StackMemory")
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

//go:linkname test_sig_stack_swapping runtime.TestSigStackSwapping
export function test_sig_stack_swapping(mutable t: &testing::T) {
    when runtime::GOOS is {
        "plan9" | "windows" => {
            t.skipf("no sigaltstack on %s", runtime::GOOS)
        }
    }
    if runtime::GOOS == "freebsd" and race::ENABLED {
        t.skipf("race + cgo freebsd not supported. See https://go.dev/issue/73788.")
    }
    t.parallel()
    let got = run_test_prog(t, "testprogcgo", "SigStack")
    let want = "OK\n"
    if got != want {
        t.errorf("expected %q got %v", want, got)
    }
}

//go:linkname test_cgo_traceback_sigpanic runtime.TestCgoTracebackSigpanic
export function test_cgo_traceback_sigpanic(mutable t: &testing::T) {
    if runtime::GOOS == "windows" {
        t.skip("no sigpanic in C on windows")
    }
    if asan::ENABLED or msan::ENABLED {
        t.skip("skipping test on ASAN/MSAN: triggers SIGSEGV in sanitizer runtime")
    }
    if runtime::GOOS == "freebsd" and race::ENABLED {
        t.skipf("race + cgo freebsd not supported. See https://go.dev/issue/73788.")
    }
    if runtime::GOOS == "ios" {
        testenv::skip_flaky(t, 59912)
    }
    t.parallel()
    let got = run_test_prog(t, "testprogcgo", "TracebackSigpanic")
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

//go:linkname test_cgo_panic_callback runtime.TestCgoPanicCallback
export function test_cgo_panic_callback(mutable t: &testing::T) {
    if runtime::GOOS == "freebsd" and race::ENABLED {
        t.skipf("race + cgo freebsd not supported. See https://go.dev/issue/73788.")
    }
    t.parallel()
    let got = run_test_prog(t, "testprogcgo", "PanicCallback")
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

//go:linkname test_big_stack_callback_cgo runtime.TestBigStackCallbackCgo
// Test that C code called via cgo can use large Windows thread stacks
// and call back in to Go without crashing. See issue #20975.
// See also TestBigStackCallbackSyscall.
export function test_big_stack_callback_cgo(mutable t: &testing::T) {
    if runtime::GOOS != "windows" {
        t.skip("skipping windows specific test")
    }
    t.parallel()
    let got = run_test_prog(t, "testprogcgo", "BigStack")
    let want = "OK\n"
    if got != want {
        t.errorf("expected %q got %v", want, got)
    }
}

//go:linkname next_trace runtime.nextTrace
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

//go:linkname find_trace runtime.findTrace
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

//go:linkname test_segv runtime.TestSegv
export function test_segv(mutable t: &testing::T) {
    when runtime::GOOS is {
        "plan9" | "windows" => {
            t.skipf("no signals on %s", runtime::GOOS)
        }
    }
    if race::ENABLED or asan::ENABLED or msan::ENABLED {
        t.skip("skipping test on race/ASAN/MSAN: triggers SIGSEGV in sanitizer runtime")
    }
    for test in ["Segv", "SegvInCgo", "TgkillSegv", "TgkillSegvInCgo"] {
        if runtime::GOOS != "linux" and strings::has_prefix(test, "Tgkill") {
            continue
        }
        t.run(test, function(mutable t: &testing::T) {
            if test == "SegvInCgo" and runtime::GOOS == "ios" {
                testenv::skip_flaky(t, 59947)
            }
            if strings::has_suffix(test, "InCgo") and runtime::GOOS == "freebsd" and race::ENABLED {
                t.skipf("race + cgo freebsd not supported. See https://go.dev/issue/73788.")
            }
            t.parallel()
            let mutable prog = "testprog"
            if strings::has_suffix(test, "InCgo") {
                prog = "testprogcgo"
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
            if test == "SegvInCgo" and strings::contains(got, "unknown pc") {
                testenv::skip_flaky(t, 50979)
            }
            for nowant in ["fatal error: ", "runtime: "] {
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

//go:linkname test_abort_in_cgo runtime.TestAbortInCgo
export function test_abort_in_cgo(mutable t: &testing::T) {
    when runtime::GOOS is {
        "plan9" | "windows" => {
            t.skipf("no signals on %s", runtime::GOOS)
        }
    }
    if runtime::GOOS == "freebsd" and race::ENABLED {
        t.skipf("race + cgo freebsd not supported. See https://go.dev/issue/73788.")
    }
    t.parallel()
    let got = run_test_prog(t, "testprogcgo", "Abort")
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

//go:linkname test_eintr runtime.TestEINTR
// test_eintr tests that we handle EINTR correctly.
// See issue #20400 and friends.
export function test_eintr(mutable t: &testing::T) {
    when runtime::GOOS is {
        "plan9" | "windows" => {
            t.skipf("no EINTR on %s", runtime::GOOS)
        }
    }
    if runtime::GOOS == "freebsd" and race::ENABLED {
        t.skipf("race + cgo freebsd not supported. See https://go.dev/issue/73788.")
    }
    t.parallel()
    let output = run_test_prog(t, "testprogcgo", "EINTR")
    let want = "OK\n"
    if output != want {
        t.fatalf("want %s, got %s\n", want, output)
    }
}

//go:linkname test_needm_deadlock runtime.TestNeedmDeadlock
// Issue #42207.
export function test_needm_deadlock(mutable t: &testing::T) {
    when runtime::GOOS is {
        "plan9" | "windows" => {
            t.skipf("no signals on %s", runtime::GOOS)
        }
    }
    if runtime::GOOS == "freebsd" and race::ENABLED {
        t.skipf("race + cgo freebsd not supported. See https://go.dev/issue/73788.")
    }
    let output = run_test_prog(t, "testprogcgo", "NeedmDeadlock")
    let want = "OK\n"
    if output != want {
        t.fatalf("want %s, got %s\n", want, output)
    }
}

//go:linkname test_cgo_no_callback runtime.TestCgoNoCallback
export function test_cgo_no_callback(mutable t: &testing::T) {
    if runtime::GOOS == "freebsd" and race::ENABLED {
        t.skipf("race + cgo freebsd not supported. See https://go.dev/issue/73788.")
    }
    let got = run_test_prog(t, "testprogcgo", "CgoNoCallback")
    let want = "function marked with #cgo nocallback called back into Go"
    if not strings::contains(got, want) {
        t.fatalf("did not see %q in output:\n%s", want, got)
    }
}

//go:linkname test_cgo_no_escape runtime.TestCgoNoEscape
export function test_cgo_no_escape(mutable t: &testing::T) {
    if asan::ENABLED {
        t.skip("skipping test: ASAN forces extra heap allocations")
    }
    if runtime::GOOS == "freebsd" and race::ENABLED {
        t.skipf("race + cgo freebsd not supported. See https://go.dev/issue/73788.")
    }
    let got = run_test_prog(t, "testprogcgo", "CgoNoEscape")
    let want = "OK\n"
    if got != want {
        t.fatalf("want %s, got %s\n", want, got)
    }
}

//go:linkname test_cgo_escape_with_multiple_pointers runtime.TestCgoEscapeWithMultiplePointers
// Issue #63739.
export function test_cgo_escape_with_multiple_pointers(mutable t: &testing::T) {
    if runtime::GOOS == "freebsd" and race::ENABLED {
        t.skipf("race + cgo freebsd not supported. See https://go.dev/issue/73788.")
    }
    let got = run_test_prog(t, "testprogcgo", "CgoEscapeWithMultiplePointers")
    let want = "OK\n"
    if got != want {
        t.fatalf("output is %s; want %s", got, want)
    }
}

//go:linkname test_cgo_traceback_goroutine_profile runtime.TestCgoTracebackGoroutineProfile
export function test_cgo_traceback_goroutine_profile(mutable t: &testing::T) {
    if runtime::GOOS == "freebsd" and race::ENABLED {
        t.skipf("race + cgo freebsd not supported. See https://go.dev/issue/73788.")
    }
    let output = run_test_prog(t, "testprogcgo", "GoroutineProfile")
    let want = "OK\n"
    if output != want {
        t.fatalf("want %s, got %s\n", want, output)
    }
}

//go:linkname test_cgo_sigfwd runtime.TestCgoSigfwd
export function test_cgo_sigfwd(mutable t: &testing::T) {
    t.parallel()
    if not goos::IS_UNIX {
        t.skipf("no signals on %s", runtime::GOOS)
    }
    if runtime::GOOS == "freebsd" and race::ENABLED {
        t.skipf("race + cgo freebsd not supported. See https://go.dev/issue/73788.")
    }
    let got = run_test_prog(t, "testprogcgo", "CgoSigfwd", "GO_TEST_CGOSIGFWD=1")
    {
        let want = "OK\n"
        if got != want {
            t.fatalf("expected %q, but got:\n%s", want, got)
        }
    }
}

//go:linkname test_destructor_callback runtime.TestDestructorCallback
export function test_destructor_callback(mutable t: &testing::T) {
    if runtime::GOOS == "freebsd" and race::ENABLED {
        t.skipf("race + cgo freebsd not supported. See https://go.dev/issue/73788.")
    }
    t.parallel()
    let got = run_test_prog(t, "testprogcgo", "DestructorCallback")
    {
        let want = "OK\n"
        if got != want {
            t.errorf("expected %q, but got:\n%s", want, got)
        }
    }
}

//go:linkname test_ensure_bind_m runtime.TestEnsureBindM
export function test_ensure_bind_m(mutable t: &testing::T) {
    t.parallel()
    when runtime::GOOS is {
        "windows" | "plan9" => {
            t.skipf("skipping bindm test on %s", runtime::GOOS)
        }
    }
    if runtime::GOOS == "freebsd" and race::ENABLED {
        t.skipf("race + cgo freebsd not supported. See https://go.dev/issue/73788.")
    }
    let got = run_test_prog(t, "testprogcgo", "EnsureBindM")
    let want = "OK\n"
    if got != want {
        t.errorf("expected %q, got %v", want, got)
    }
}

//go:linkname test_stack_switch_callback runtime.TestStackSwitchCallback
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
        t.skipf("race + cgo freebsd not supported. See https://go.dev/issue/73788.")
    }
    let got = run_test_prog(t, "testprogcgo", "StackSwitchCallback")
    let skip = "SKIP\n"
    if got == skip {
        t.skip("skipping on musl/bionic libc")
    }
    let want = "OK\n"
    if got != want {
        t.errorf("expected %q, got %v", want, got)
    }
}

//go:linkname test_cgo_to_go_call_goexit runtime.TestCgoToGoCallGoexit
export function test_cgo_to_go_call_goexit(mutable t: &testing::T) {
    if runtime::GOOS == "plan9" or runtime::GOOS == "windows" {
        t.skipf("no pthreads on %s", runtime::GOOS)
    }
    if runtime::GOOS == "freebsd" and race::ENABLED {
        t.skipf("race + cgo freebsd not supported. See https://go.dev/issue/73788.")
    }
    let output = run_test_prog(t, "testprogcgo", "CgoToGoCallGoexit")
    if not strings::contains(output, "runtime.Goexit called in a thread that was not created by the Go runtime") {
        t.fatalf("output should contain %s, got %s", "runtime.Goexit called in a thread that was not created by the Go runtime", output)
    }
}
