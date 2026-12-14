// run -gcflags=-d=checkptr
// Copyright 2020 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue40917.x
module main

import unsafe

function main() {
    let mutable x: [uint64; 2] = ([uint64; 2])::zero()
    let a = (&x[1]) as unsafe::Pointer
    let mutable b = a
    b = ((b as uintptr) + 2) as unsafe::Pointer
    b = ((b as uintptr) - 1) as unsafe::Pointer
    b = ((b as uintptr) & ~(1 as uintptr)) as unsafe::Pointer
    if a != b {
        panic("pointer arithmetic failed")
    }
}
