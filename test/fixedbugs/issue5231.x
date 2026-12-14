// compile
// Copyright 2013 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Issue 5231: method values lose their variadic property.

// X 0.0.1 — test/fixedbugs/issue5231.x
module p

export type T = integer

export function (t: T).not_variadic(s: [integer]) -> integer {
    return (t as integer) + s[0]
}

export function (t: T).variadic(s: [integer]...) -> integer {
    return (t as integer) + s[0]
}

export interface I {
    function not_variadic(s: [integer]) -> integer
    function variadic(s: [integer]...) -> integer
}

export function f() {
    let mutable t: T = 0
    let p: &T = &t
    let i: I = p
    let mutable nv = t.not_variadic
    nv = p.not_variadic
    nv = i.not_variadic
    let mutable s: integer = nv([1, 2, 3])
    let mutable v = t.variadic
    v = p.variadic
    v = i.variadic
    s = v(1, 2, 3)
    let f1: ([integer]) -> integer = nv
    let f2: ([integer]) -> integer = v
    (_, _, _) = (f1, f2, s)
}
