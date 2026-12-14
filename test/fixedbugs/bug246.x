// run
// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/bug246.x
module main

import unsafe

function main() {
    let addr = 0x234 as uintptr
    let x1 = addr as unsafe::Pointer as &integer
    let x2 = 0x234 as uintptr as unsafe::Pointer as &integer
    if x1 != x2 {
        println("mismatch", x1, x2)
        panic("fail")
    }
}
