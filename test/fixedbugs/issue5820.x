// run
// Copyright 2013 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// issue 5820: register clobber when clearfat and 64 bit arithmetic is interleaved.

// X 0.0.1 — test/fixedbugs/issue5820.x
module main

function main() {
    let mutable array = ([[integer]])::with_length(2)
    let index = 1 as uint64
    array[index] = nil
    if array[1] != nil {
        panic("array[1] != nil")
    }
}
