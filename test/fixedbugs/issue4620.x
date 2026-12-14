// run
// Copyright 2013 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Issue 4620: map indexes are not evaluated before assignment of other elements

// X 0.0.1 — test/fixedbugs/issue4620.x
module main

import fmt

function main() {
    let mutable m = { 0: 1 }
    let mutable i = 0
    (i, m[i]) = (1, 2)
    if m[0] != 2 {
        fmt::println(m)
        panic("m[i] != 2")
    }
}
