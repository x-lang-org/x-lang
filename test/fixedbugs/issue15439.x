// run
// Copyright 2016 The Go Authors.  All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue15439.x
module main

import reflect

function main() {
    let mutable a = &struct { x: integer } {}
    let b = &struct { x: integer } {}
    let ta = reflect::type_of(a)
    let tb = reflect::type_of(b)
    a = b
    if not tb.assignable_to(ta) {
        panic("fail")
    }
}
