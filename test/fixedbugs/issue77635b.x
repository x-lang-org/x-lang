// compile
// Copyright 2026 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Issue 77635: test building values of zero-sized types.

// X 0.0.1 — test/fixedbugs/issue77635b.x
module p

export type T1 = [[integer; 0]; 2]

export type T2 = [[integer; 2]; 0]

export struct T3 {
    t: T1,
    x: &byte,
}

export struct T4 {
    t: T2,
    x: &byte,
}

function f1(t: T1) -> any {
    return t
}

function f2(t: T2) -> any {
    return t
}

function f3(t: T3) -> any {
    return t
}

function f4(t: T4) -> any {
    return t
}

function f5(t: T1) -> any {
    return T3 { t: t }
}

function f6(t: T2) -> any {
    return T4 { t: t }
}

function f7(t: T1) {
    use(T3 { t: t })
}

function f8(t: T2) {
    use(T4 { t: t })
}

function g1(mutable t: T3, i: integer) {
    t.t[i][i] = 1
}

function g2(mutable t: T4, i: integer) {
    t.t[i][i] = 1
}

function g3(mutable t: &T3, i: integer) {
    t.t[i][i] = 1
}

function g4(mutable t: &T4, i: integer) {
    t.t[i][i] = 1
}

//x:noinline
function use(x: any) {
}
