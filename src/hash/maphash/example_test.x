// Copyright 2020 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/hash/maphash/example_test.go
module maphash_test

import fmt
import hash.maphash

export function example() {
    let mutable h = maphash::Hash {}
    h.write_string("hello, ")
    fmt::printf("%#x\n", h.sum64())
    h.write(['w', 'o', 'r', 'l', 'd'])
    fmt::printf("%#x\n", h.sum64())
    h.reset()
    let mutable h2 = maphash::Hash {}
    h2.set_seed(h.seed())
    h.write_string("same")
    h2.write_string("same")
    fmt::printf("%#x == %#x\n", h.sum64(), h2.sum64())
}
