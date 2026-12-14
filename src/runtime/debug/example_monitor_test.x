// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/runtime/debug/example_monitor_test.go
module debug_test

import io
import log
import os
import os.exec
import runtime.debug
import unsafe as _

//go:linkname example_set_crash_output_monitor runtime/debug.ExampleSetCrashOutput_monitor
// example_set_crash_output_monitor shows an example of using
// `debug::set_crash_output` to direct crashes to a "monitor" process,
// for automated crash reporting. The monitor is the same executable,
// invoked in a special mode indicated by an environment variable.
export function example_set_crash_output_monitor() {
    appmain()
}

// appmain represents the 'main' function of your application.
function appmain() {
    monitor()
    println("hello")
    panic("oops")
}

// monitor starts the monitor process, which performs automated
// crash reporting. Call this function immediately within main.
// This function re-executes the same executable as a child process,
// in a special mode. In that mode, the call to monitor will never
// return.
function monitor() {
    const MONITOR_VAR = "RUNTIME_DEBUG_MONITOR"
    if os::getenv(MONITOR_VAR) != "" {
        log::set_flags(0)
        log::set_prefix("monitor: ")
        let (crash, mutable err) = io::read_all(os::stdin)
        if err != nil {
            log::fatalf("failed to read from input pipe: %v", err)
        }
        if crash.length() == 0 {
            os::exit(0)
        }
        let mutable f: &os::File = nil
        (f, err) = os::create_temp("", "*.crash")
        if err != nil {
            log::fatal(err)
        }
        {
            let (_, err) = f.write(crash)
            if err != nil {
                log::fatal(err)
            }
        }
        {
            let err = f.close()
            if err != nil {
                log::fatal(err)
            }
        }
        log::fatalf("saved crash report at %s", f.name())
    }
    let (exe, mutable err) = os::executable()
    if err != nil {
        log::fatal(err)
    }
    let mutable cmd = exec::command(exe, "-test.run=^ExampleSetCrashOutput_monitor$")
    cmd.env = [MONITOR_VAR + "=1"]
    cmd.stderr = os::stderr
    cmd.stdout = os::stderr
    let mutable pipe: io::WriteCloser = nil
    (pipe, err) = cmd.stdin_pipe()
    if err != nil {
        log::fatalf("StdinPipe: %v", err)
    }
    debug::set_crash_output(assert_as<&os::File>(pipe), debug::CrashOptions {})
    {
        let err = cmd.start()
        if err != nil {
            log::fatalf("can't start monitor: %v", err)
        }
    }
}
