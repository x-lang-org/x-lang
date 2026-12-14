// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/unique/handle_bench_test.go
module unique

import fmt
import runtime
import testing

export function benchmark_make(b: &testing::B) {
    benchmark_make_inner(b, ["foo"])
}

export function benchmark_make_many(b: &testing::B) {
    benchmark_make_inner(b, test_data[..])
}

export function benchmark_make_many_many(b: &testing::B) {
    benchmark_make_inner(b, test_data_large[..])
}

function benchmark_make_inner(mutable b: &testing::B, test_data: [string]) {
    let mutable handles = ([Handle<string>])::with_capacity(test_data.length())
    for i in 0..<test_data.length() {
        handles = handles.appending(make(test_data[i]))
    }
    b.report_allocs()
    b.reset_timer()
    b.run_parallel(function(mutable pb: &testing::PB) {
        let mutable i = 0
        while pb.next() {
            _ = make(test_data[i])
            i += 1
            if i >= test_data.length() {
                i = 0
            }
        }
    })
    b.stop_timer()
    runtime::gc()
    runtime::gc()
}

let mutable test_data: [string; 128] = ([string; 128])::zero()

let mutable test_data_large: [string; 131072] = ([string; 131072])::zero()

function init() {
    for i in 0..<test_data.length() {
        test_data[i] = fmt::sprintf("%b", i)
    }
    for i in 0..<test_data_large.length() {
        test_data_large[i] = fmt::sprintf("%b", i)
    }
}
