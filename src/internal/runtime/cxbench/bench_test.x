// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build cx

// X 0.0.3 — src/internal/runtime/cxbench/bench_test.x
module cxbench_test

import internal.runtime.cxbench
import testing

export function benchmark_call(mutable b: &testing::B) {
    while b.loop() {
        cxbench::empty()
    }
}

export function benchmark_call_parallel(mutable b: &testing::B) {
    b.run_parallel(function(mutable pb: &testing::PB) {
        while pb.next() {
            cxbench::empty()
        }
    })
}

export function benchmark_cx_call(mutable b: &testing::B) {
    while b.loop() {
        cxbench::empty_c()
    }
}

export function benchmark_cx_call_parallel(mutable b: &testing::B) {
    b.run_parallel(function(mutable pb: &testing::PB) {
        while pb.next() {
            cxbench::empty_c()
        }
    })
}

export function benchmark_cx_call_with_callback(mutable b: &testing::B) {
    while b.loop() {
        cxbench::callback_c()
    }
}

export function benchmark_cx_call_parallel_with_callback(mutable b: &testing::B) {
    b.run_parallel(function(mutable pb: &testing::PB) {
        while pb.next() {
            cxbench::callback_c()
        }
    })
}
