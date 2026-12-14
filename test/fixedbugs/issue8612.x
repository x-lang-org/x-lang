//compile
// Copyright 2014 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Gccgo had a bug comparing a struct or array value with an interface
// values, when the struct or array was not addressable.

// X 0.0.1 — test/fixedbugs/issue8612.x
module p

export type A = [integer; 10]

export struct S {
    i: integer,
}

export function f1() -> S {
    return S { i: 0 }
}

export function f2() -> A {
    return A::zero()
}

export function cmp(v: any) -> boolean {
    if f1() == v {
        return true
    }
    if f2() == v {
        return true
    }
    return false
}
