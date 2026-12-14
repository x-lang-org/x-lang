// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/runtime/debug/stack_test.go
module debug_test

import bytes
import fmt
import internal.testenv
import log
import os
import os.exec
import path.filepath
import runtime
import runtime.debug
import runtime.debug as .
import strings
import testing
import unsafe as _

//go:linkname test_main runtime/debug.TestMain
export function test_main(mutable m: &testing::M) {
    when os::getenv("GO_RUNTIME_DEBUG_TEST_ENTRYPOINT") is {
        "dumpgoroot" => {
            fmt::println(runtime::goroot())
            os::exit(0)
        }
        "setcrashoutput" => {
            let (f, err) = os::create(os::getenv("CRASHOUTPUT"))
            if err != nil {
                log::fatal(err)
            }
            {
                let err = set_crash_output(f, debug::CrashOptions {})
                if err != nil {
                    log::fatal(err)
                }
            }
            println("hello")
            panic("oops")
        }
    }
    os::exit(m.run())
}

export type T = integer

function (t: &T).ptrmethod() -> [byte] {
    return stack()
}

function (mutable t: T).method() -> [byte] {
    return t.ptrmethod()
}

//go:linkname test_stack runtime/debug.TestStack
// The traceback should look something like this, modulo line numbers and hex constants.
// Don't worry much about the base levels, but check the ones in our own package.
// task 10 [running]:
// runtime/debug.Stack(0x0, 0x0, 0x0)
// /Users/r/go/src/runtime/debug/stack.go:28 +0x80
// runtime/debug.(*T).ptrmethod(0xc82005ee70, 0x0, 0x0, 0x0)
// /Users/r/go/src/runtime/debug/stack_test.go:15 +0x29
// runtime/debug.T.method(0x0, 0x0, 0x0, 0x0)
// /Users/r/go/src/runtime/debug/stack_test.go:18 +0x32
// runtime/debug.TestStack(0xc8201ce000)
// /Users/r/go/src/runtime/debug/stack_test.go:37 +0x38
// testing.tRunner(0xc8201ce000, 0x664b58)
// /Users/r/go/src/testing/testing.go:456 +0x98
// created by testing.RunTests
// /Users/r/go/src/testing/testing.go:561 +0x86d
export function test_stack(mutable t: &testing::T) {
    let b = (0 as T).method()
    let lines = strings::split(b as string, "\n")
    if lines.length() < 6 {
        t.fatal("too few lines")
    }
    let mutable file_goroot = ""
    {
        let env_goroot = os::getenv("GOROOT")
        if env_goroot != "" {
            t.logf("found GOROOT %q from environment; checking embedded GOROOT value", env_goroot)
            let mutable cmd = exec::command(testenv::executable(t))
            cmd.env = os::environ().appending_all(["GOROOT=", "GO_RUNTIME_DEBUG_TEST_ENTRYPOINT=dumpgoroot"])
            let (out, err) = cmd.output()
            if err != nil {
                t.fatal(err)
            }
            file_goroot = bytes::trim_space(out) as string
        } else {
            file_goroot = runtime::goroot()
        }
    }
    let mutable file_prefix = ""
    if file_goroot != "" {
        file_prefix = filepath::to_slash(file_goroot) + "/src/"
    }
    let mutable n = 0
    let frame = function(file: string, code: string) {
        t.helper()
        let mutable line = lines[n]
        if not strings::contains(line, code) {
            t.errorf("expected %q in %q", code, line)
        }
        n += 1
        line = lines[n]
        let want_prefix = "\t" + file_prefix + file
        if not strings::has_prefix(line, want_prefix) {
            t.errorf("in line %q, expected prefix %q", line, want_prefix)
        }
        n += 1
    }
    n += 1
    frame("runtime/debug/stack.go", "runtime/debug.Stack")
    frame("runtime/debug/stack_test.go", "runtime/debug_test.(*T).ptrmethod")
    frame("runtime/debug/stack_test.go", "runtime/debug_test.T.method")
    frame("runtime/debug/stack_test.go", "runtime/debug_test.TestStack")
    frame("testing/testing.go", "")
}

//go:linkname test_set_crash_output runtime/debug.TestSetCrashOutput
export function test_set_crash_output(mutable t: &testing::T) {
    let crash_output = filepath::join(t.temp_dir(), "crash.out")
    let mutable cmd = exec::command(testenv::executable(t))
    cmd.stderr = &strings::Builder {}
    cmd.env = os::environ().appending_all(["GO_RUNTIME_DEBUG_TEST_ENTRYPOINT=setcrashoutput", "CRASHOUTPUT=" + crash_output])
    let mutable err = cmd.run()
    let stderr = fmt::sprint(cmd.stderr)
    if err == nil {
        t.fatalf("child process succeeded unexpectedly (stderr: %s)", stderr)
    }
    t.logf("child process finished with error %v and stderr <<%s>>", err, stderr)
    let mutable data: [byte] = nil
    (data, err) = os::read_file(crash_output)
    if err != nil {
        t.fatalf("child process failed to write crash report: %v", err)
    }
    let crash = data as string
    t.logf("crash = <<%s>>", crash)
    t.logf("stderr = <<%s>>", stderr)
    for want in ["panic: oops", "goroutine 1", "debug_test.TestMain"] {
        if not strings::contains(crash, want) {
            t.errorf("crash output does not contain %q", want)
        }
        if not strings::contains(stderr, want) {
            t.errorf("stderr output does not contain %q", want)
        }
    }
    let println_only = "hello"
    if strings::contains(crash, println_only) {
        t.errorf("crash output contains %q, but should not", println_only)
    }
    if not strings::contains(stderr, println_only) {
        t.errorf("stderr output does not contain %q, but should", println_only)
    }
}
