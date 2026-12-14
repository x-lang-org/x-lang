// run
// Copyright 2020 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build cgo

// X 0.0.1 — test/fixedbugs/issue40954.x
module main

import runtime.cgo
import unsafe

export struct S {
    _incomplete: cgo::Incomplete,
    x: integer,
}

function main() {
    let mutable i: integer = 0
    let p = (&i) as unsafe::Pointer as uintptr as unsafe::Pointer as &S
    let v = p as unsafe::Pointer as uintptr
    recurse(100, p, v)
}

//x:noinline
function recurse(n: integer, p: &S, v: uintptr) {
    if n > 0 {
        recurse(n - 1, p, v)
    }
    if p as unsafe::Pointer as uintptr != v {
        panic("adjusted notinheap pointer")
    }
}
