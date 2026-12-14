// errorcheck
// Copyright 2014 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue7223.x
module main

let bits1: uint = 10

const BITS2: uint = 10

function main() {
    _ = ([byte])::with_length(1 << bits1)
    _ = ([byte])::with_length(1 << BITS2)
    _ = ([byte])::with_length(nil)
    _ = ([byte])::with_length_and_capacity(nil, 2)
    _ = ([byte])::with_length_and_capacity(1, nil)
    _ = ([byte])::with_length(true)
    _ = ([byte])::with_length("abc")
}
