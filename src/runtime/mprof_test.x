// Copyright 2026 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — src/runtime/mprof_test.x
module runtime_test

import runtime as .
import testing
import unsafe as _

//x:linkname benchmark_blocksampled runtime.BenchmarkBlocksampled
export function benchmark_blocksampled(mutable b: &testing::B) {
    while b.loop() {
        blocksampled(42, 1337)
    }
}
