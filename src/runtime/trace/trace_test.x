// Copyright 2014 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/runtime/trace/trace_test.go
module trace_test

import bytes
import flag
import runtime.trace as .
import testing
import time
import unsafe as _

//go:linkname dump_traces runtime/trace.dumpTraces
let dump_traces = flag::bool_val("dump-traces", false, "dump traces to a file, even on success")

//go:linkname test_trace_start_stop runtime/trace.TestTraceStartStop
export function test_trace_start_stop(mutable t: &testing::T) {
    if is_enabled() {
        t.skip("skipping because -test.trace is set")
    }
    let mutable buf = &bytes::Buffer {}
    {
        let err = start(buf)
        if err != nil {
            t.fatalf("failed to start tracing: %v", err)
        }
    }
    stop()
    let size = buf.len()
    if size == 0 {
        t.fatalf("trace is empty")
    }
    time::sleep(100 * time::MILLISECOND)
    if size != buf.len() {
        t.fatalf("trace writes after stop: %v -> %v", size, buf.len())
    }
}

//go:linkname test_trace_double_start runtime/trace.TestTraceDoubleStart
export function test_trace_double_start(mutable t: &testing::T) {
    if is_enabled() {
        t.skip("skipping because -test.trace is set")
    }
    stop()
    let buf = &bytes::Buffer {}
    {
        let err = start(buf)
        if err != nil {
            t.fatalf("failed to start tracing: %v", err)
        }
    }
    {
        let err = start(buf)
        if err == nil {
            t.fatalf("succeed to start tracing second time")
        }
    }
    stop()
    stop()
}
