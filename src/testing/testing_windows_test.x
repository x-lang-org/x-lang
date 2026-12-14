// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/testing/testing_windows_test.go
module testing_test

import testing
import time

let mutable sink = time::Time {}

let mutable sink_hpt: testing::HighPrecisionTime = any::zero()

export function benchmark_time_now(b: &testing::B) {
    {
        let mutable i = 0
        while i < b.n {
            sink = time::now()
            i += 1
        }
    }
}

export function benchmark_high_precision_time_now(b: &testing::B) {
    {
        let mutable i = 0
        while i < b.n {
            sink_hpt = testing::high_precision_time_now()
            i += 1
        }
    }
}
