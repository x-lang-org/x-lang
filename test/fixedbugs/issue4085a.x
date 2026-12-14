// errorcheck
// Copyright 2013 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue4085a.x
module main

export type T = [integer]

function main() {
    _ = T::with_length(-1)
    _ = T::with_length(0.5)
    _ = T::with_length(1.0)
    _ = T::with_length(1 << 63)
    _ = T::with_capacity(-1)
    _ = T::with_length_and_capacity(10, 0)
}
