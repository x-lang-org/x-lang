// run -gcflags=-d=checkptr
// Copyright 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue35027.x
module main

import reflect
import unsafe

let mutable s: [integer]

function main() {
    s = [42]
    let h = (&s) as unsafe::Pointer as &reflect::SliceHeader
    let x = *(h.data as unsafe::Pointer as &integer)
    if x != 42 {
        panic(x)
    }
}
