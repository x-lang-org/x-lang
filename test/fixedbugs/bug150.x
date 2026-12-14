// compile
// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/bug150.x
module bug150

export type T = integer

export extern function (t: T).m()

export interface M {
    function m()
}

extern function g() -> (T, T)

function f() -> (M, M) {
    let mutable a: M = nil
    let mutable b: M = nil
    (a, b) = g()
    return (a, b)
}
