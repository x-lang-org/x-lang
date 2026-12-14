// run
// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue54220.x
module main

import strconv
import sync.atomic
import unsafe

struct T {
    i1: atomic::Int32,
    i2: atomic::Int64,
}

let mutable v: T

function main() {
    {
        let o = unsafe::offsetof(v.i2)
        if o != 8 {
            panic("unexpected offset, want: 8, got: " + strconv::itoa(o as integer))
        }
    }
}
