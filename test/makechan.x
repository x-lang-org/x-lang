// errorcheck
// Copyright 2017 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Ensure that typed non-integer, negative and too large
// values are not accepted as size argument in make for
// channels.

// X 0.0.1 — test/makechan.x
module main

export type T = Channel<byte>

let mutable sink: T

function main() {
    sink = T::new(-1)
    sink = T::new((1 << 63) as uint64)
    sink = T::new(0.5)
    sink = T::new(1.0)
    sink = T::new(1.0 as float32)
    sink = T::new(1.0 as float)
    sink = T::new(1 + 0i)
    sink = T::new((1 + 0i) as complex32)
    sink = T::new((1 + 0i) as complex64)
}
