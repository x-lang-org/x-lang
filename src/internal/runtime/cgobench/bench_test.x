// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build cgo

// Translated from go1.27.5 src/internal/runtime/cgobench/bench_test.go
module cgobench_test

import internal.runtime.cgobench
import testing

export function benchmark_call(mutable b: &testing::B) {
    while b.loop() {
        cgobench::empty()
    }
}

export function benchmark_call_parallel(mutable b: &testing::B) {
    b.run_parallel(function(mutable pb: &testing::PB) {
        while pb.next() {
            cgobench::empty()
        }
    })
}

export function benchmark_cgo_call(mutable b: &testing::B) {
    while b.loop() {
        cgobench::empty_c()
    }
}

export function benchmark_cgo_call_parallel(mutable b: &testing::B) {
    b.run_parallel(function(mutable pb: &testing::PB) {
        while pb.next() {
            cgobench::empty_c()
        }
    })
}

export function benchmark_cgo_call_with_callback(mutable b: &testing::B) {
    while b.loop() {
        cgobench::callback_c()
    }
}

export function benchmark_cgo_call_parallel_with_callback(mutable b: &testing::B) {
    b.run_parallel(function(mutable pb: &testing::PB) {
        while pb.next() {
            cgobench::callback_c()
        }
    })
}
