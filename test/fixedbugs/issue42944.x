// errorcheck -0 -live
// Copyright 2020 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Issue 42944: address of callee args area should only be short-lived
// and never across a call.

// X 0.0.1 — test/fixedbugs/issue42944.x
module p

import unsafe as _

export type T = [integer; 10]

export function f() {
    let mutable x: T = T::zero()
    let i: integer = 0
    loop {
        x = g(i)
        h(i, x)
    }
}

//x:linkname g main.G
export extern function g(_: integer) -> T

//x:linkname h main.H
export extern function h(_: integer, _: T)
