// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/runtime/trace/annotation_test.go
module trace_test

import context
import io
import runtime.trace as .
import strings
import testing
import unsafe as _

//go:linkname test_start_region_long_string runtime/trace.TestStartRegionLongString
export function test_start_region_long_string(t: &testing::T) {
    start(io::discard)
    defer stop()
    let big = strings::repeat("x", 70_000)
    start_region(context::background(), big).end()
}

//go:linkname benchmark_start_region runtime/trace.BenchmarkStartRegion
export function benchmark_start_region(mutable b: &testing::B) {
    b.report_allocs()
    let (ctx, mutable task) = new_task(context::background(), "benchmark")
    defer task.end()
    b.run_parallel(function(mutable pb: &testing::PB) {
        while pb.next() {
            start_region(ctx, "region").end()
        }
    })
}

//go:linkname benchmark_new_task runtime/trace.BenchmarkNewTask
export function benchmark_new_task(mutable b: &testing::B) {
    b.report_allocs()
    let (pctx, mutable task) = new_task(context::background(), "benchmark")
    defer task.end()
    b.run_parallel(function(mutable pb: &testing::PB) {
        while pb.next() {
            let (_, mutable task) = new_task(pctx, "task")
            task.end()
        }
    })
}

//go:linkname benchmark_log runtime/trace.BenchmarkLog
export function benchmark_log(mutable b: &testing::B) {
    b.report_allocs()
    start(io::discard)
    defer stop()
    let ctx = context::background()
    while b.loop() {
        log(ctx, "", "")
    }
}
