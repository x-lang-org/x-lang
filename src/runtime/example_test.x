// Copyright 2017 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/runtime/example_test.go
module runtime_test

import fmt
import os
import runtime
import strings
import unsafe as _

//go:linkname example_frames runtime.ExampleFrames
export function example_frames() {
    let c = function() {
        let mutable pc = ([uintptr])::with_length(10)
        let n = runtime::callers(0, pc)
        if n == 0 {
            return
        }
        pc = pc[..<n]
        let mutable frames = runtime::callers_frames(pc)
        loop {
            let (frame, more) = frames.next()
            let func_val = strings::replace_all(frame.function, "main.main", "runtime_test.ExampleFrames")
            fmt::printf("- more:%v | %s\n", more, func_val)
            if func_val == "runtime_test.ExampleFrames" {
                break
            }
            if not more {
                break
            }
        }
    }
    let b = function() {
        c()
    }
    let a = function() {
        b()
    }
    a()
}

//go:linkname example_add_cleanup runtime.ExampleAddCleanup
export function example_add_cleanup() {
    let (mutable temp_file, err) = os::create_temp(os::temp_dir(), "file.*")
    if err != nil {
        fmt::println("failed to create temp file:", err)
        return
    }
    let ch = Channel<struct {}>::new()
    runtime::add_cleanup(&temp_file, function(file_name: string) {
        {
            let err = os::remove(file_name)
            if err == nil {
                fmt::println("temp file has been removed")
            }
        }
        ch.send(struct {})
    }, temp_file.name())
    {
        let err = temp_file.close()
        if err != nil {
            fmt::println("failed to close temp file:", err)
            return
        }
    }
    runtime::gc()
    ch.receive()
}
