// errorcheck
// Copyright 2017 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Ensure that typed non-integer, negative and too large
// values are not accepted as size argument in make for
// maps.

// X 0.0.1 — test/makemap.x
module main

export type T = {integer: integer}

let mutable sink: T

function main() {
    sink = T::with_capacity(-1)
    sink = T::with_capacity((1 << 63) as uint64)
    // Test that errors are emitted at call sites, not const declarations
    const X = -1
    sink = T::with_capacity(X)
    const Y = (1 << 63) as uint64
    sink = T::with_capacity(Y)
    sink = T::with_capacity(0.5)
    sink = T::with_capacity(1.0)
    sink = T::with_capacity(1.0 as float32)
    sink = T::with_capacity(1.0 as float)
    sink = T::with_capacity(1 + 0i)
    sink = T::with_capacity((1 + 0i) as complex32)
    sink = T::with_capacity((1 + 0i) as complex64)
}
