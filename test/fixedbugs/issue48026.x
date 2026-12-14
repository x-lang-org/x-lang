// compile -d=ssa/check/on
// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue48026.x
module p

let mutable i: integer

struct T {
    a: integer,
    b: integer,
    c: integer,
    d: integer,
    e: integer,
}

function f(p: T, q: integer) -> integer {
    let a: integer = 0
    let b: integer = 0
    let c: integer = 0
    let d: integer = 0
    let e: integer = 0
    let f: integer = 0
    let g: integer = 0
    let h: integer = 0
    let i: integer = 0
    let j: integer = 0
    let k: integer = 0
    let l: integer = 0
    let m: integer = 0
    (_, _, _, _, _, _, _) = (a, b, c, d, e, f, g)
    (_, _, _, _, _, _) = (h, i, j, k, l, m)
    return 0
}

function g() -> integer {
    let v = T {}
    return f(v, 1 << i)
}
