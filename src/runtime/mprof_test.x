// Copyright 2026 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/runtime/mprof_test.go
module runtime_test

import runtime as .
import testing
import unsafe as _

//go:linkname benchmark_blocksampled runtime.BenchmarkBlocksampled
export function benchmark_blocksampled(mutable b: &testing::B) {
    while b.loop() {
        blocksampled(42, 1337)
    }
}
