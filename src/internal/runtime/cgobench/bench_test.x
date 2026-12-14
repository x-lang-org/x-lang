// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build cgo

// X 0.0.1 — src/internal/runtime/cgobench/bench_test.x
module cgobench_test

import internal.runtime.cgobench
import testing
import unsafe as _

//x:linkname benchmark_call internal/runtime/cgobench.BenchmarkCall
export function benchmark_call(mutable b: &testing::B) {
    while b.loop() {
        cgobench::empty()
    }
}

//x:linkname benchmark_call_parallel internal/runtime/cgobench.BenchmarkCallParallel
export function benchmark_call_parallel(mutable b: &testing::B) {
    b.run_parallel(function(mutable pb: &testing::PB) {
        while pb.next() {
            cgobench::empty()
        }
    })
}

//x:linkname benchmark_cgo_call internal/runtime/cgobench.BenchmarkCgoCall
export function benchmark_cgo_call(mutable b: &testing::B) {
    while b.loop() {
        cgobench::empty_c()
    }
}

//x:linkname benchmark_cgo_call_parallel internal/runtime/cgobench.BenchmarkCgoCallParallel
export function benchmark_cgo_call_parallel(mutable b: &testing::B) {
    b.run_parallel(function(mutable pb: &testing::PB) {
        while pb.next() {
            cgobench::empty_c()
        }
    })
}

//x:linkname benchmark_cgo_call_with_callback internal/runtime/cgobench.BenchmarkCgoCallWithCallback
export function benchmark_cgo_call_with_callback(mutable b: &testing::B) {
    while b.loop() {
        cgobench::callback_c()
    }
}

//x:linkname benchmark_cgo_call_parallel_with_callback internal/runtime/cgobench.BenchmarkCgoCallParallelWithCallback
export function benchmark_cgo_call_parallel_with_callback(mutable b: &testing::B) {
    b.run_parallel(function(mutable pb: &testing::PB) {
        while pb.next() {
            cgobench::callback_c()
        }
    })
}
