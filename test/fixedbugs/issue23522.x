// run
// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue23522.x
module main

import math

export struct S {
    u: int64,
    n: int32,
}

export function f1(f: float) -> &S {
    let s = f
    let pf = math::copysign(f, 1)
    let u = math::floor(pf)
    return &S { u: math::copysign(u, s) as int64, n: math::copysign((pf - u) * 1e9, s) as int32 }
}

export function f2(mutable f: float) -> &S {
    let s = f
    f = math::copysign(f, 1)
    let u = math::floor(f)
    return &S { u: math::copysign(u, s) as int64, n: math::copysign((f - u) * 1e9, s) as int32 }
}

function main() {
    let s1 = f1(-1)
    let s2 = f2(-1)
    if *s1 != *s2 {
        println("F1:", s1.u, s1.n)
        println("F2:", s2.u, s2.n)
        panic("different")
    }
}
