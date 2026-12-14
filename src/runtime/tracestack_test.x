// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/runtime/tracestack_test.go
module runtime_test

import runtime
import strconv
import testing
import unsafe as _

//go:linkname benchmark_trace_stack runtime.BenchmarkTraceStack
export function benchmark_trace_stack(mutable b: &testing::B) {
    for stack_depth in [1, 10, 100] {
        b.run("stackDepth=" + strconv::itoa(stack_depth), function(b: &testing::B) {
            benchmark_trace_stack_inner(b, stack_depth)
        })
    }
}

//go:linkname benchmark_trace_stack_inner runtime.benchmarkTraceStack
function benchmark_trace_stack_inner(mutable b: &testing::B, stack_depth: integer) {
    let mutable tab: runtime::TraceStackTable = any::zero()
    defer tab.reset()
    let wait = Channel<struct {}>::new()
    let ready = Channel<struct {}>::new()
    let done = Channel<struct {}>::new()
    let mutable gp: &runtime::G = any::zero()
    concurrently { function() {
        gp = runtime::getg()
        use_stack_and_call(stack_depth, function() {
            ready.send(struct {})
            wait.receive()
        })
        done.send(struct {})
    }() }
    ready.receive()
    while b.loop() {
        runtime::trace_stack(gp, &tab)
    }
    wait.send(struct {})
    done.receive()
}
