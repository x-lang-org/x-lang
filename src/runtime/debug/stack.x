// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Package debug contains facilities for programs to debug themselves while
// they are running.

// Translated from go1.27.5 src/runtime/debug/stack.go
module debug

import internal.poll
import os
import runtime
import unsafe as _

//go:linkname print_stack runtime/debug.PrintStack
// print_stack prints to standard error the stack trace returned by `runtime::stack`.
export function print_stack() {
    os::stderr.write(stack())
}

//go:linkname stack runtime/debug.Stack
// stack returns a formatted stack trace of the task that calls it.
// It calls `runtime::stack` with a large enough buffer to capture the entire trace.
export function stack() -> [byte] {
    let mutable buf = ([byte])::with_length(1024)
    loop {
        let n = runtime::stack(buf, false)
        if n < buf.length() {
            return buf[..<n]
        }
        buf = ([byte])::with_length(2 * buf.length())
    }
}

// CrashOptions provides options that control the formatting of the
// fatal crash message.
export struct CrashOptions {}

//go:linkname set_crash_output runtime/debug.SetCrashOutput
// set_crash_output configures a single additional file where unhandled
// panics and other fatal errors are printed, in addition to standard error.
// There is only one additional file: calling SetCrashOutput again overrides
// any earlier call.
// SetCrashOutput duplicates f's file descriptor, so the caller may safely
// close f as soon as SetCrashOutput returns.
// To disable this additional crash output, call SetCrashOutput(nil).
// If called concurrently with a crash, some in-progress output may be written
// to the old file even after an overriding SetCrashOutput returns.
export function set_crash_output(mutable f: &os::File, opts: CrashOptions) -> Error {
    let mutable fd = ~(0 as uintptr)
    if f != nil {
        let (fd2, _, err) = poll::dup_close_on_exec(f.fd() as integer)
        if err != nil {
            return err
        }
        runtime::keep_alive(f)
        fd = fd2 as uintptr
    }
    {
        let prev = runtime_set_crash_fd(fd)
        if prev != ~(0 as uintptr) {
            os::new_file(prev, "").close()
        }
    }
    return nil
}

//go:linkname runtime_set_crash_fd runtime.setCrashFD
extern function runtime_set_crash_fd(_: uintptr) -> uintptr
