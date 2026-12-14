// Copyright 2017 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/runtime/trace/example_test.go
module trace_test

import fmt
import log
import os
import runtime.trace
import unsafe as _

//go:linkname example runtime/trace.Example
// example demonstrates the use of the trace package to trace
// the execution of a Go program. The trace output will be
// written to the file trace.out
export function example() {
    let (mutable f, err) = os::create("trace.out")
    if err != nil {
        log::fatalf("failed to create trace output file: %v", err)
    }
    defer function() {
        {
            let err = f.close()
            if err != nil {
                log::fatalf("failed to close trace file: %v", err)
            }
        }
    }()
    {
        let err = trace::start(f)
        if err != nil {
            log::fatalf("failed to start trace: %v", err)
        }
    }
    defer trace::stop()
    run_my_program()
}

//go:linkname run_my_program runtime/trace.RunMyProgram
export function run_my_program() {
    fmt::printf("this function will be traced")
}
