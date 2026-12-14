// errorcheck -0 -m -l
// Copyright 2012 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Test, using compiler diagnostic flags, that the escape analysis is working.
// Compiles but does not run.  Inlining is disabled.

// X 0.0.1 — test/escape5.x
module foo

import runtime
import unsafe

function noleak(p: &integer) -> integer {
    return *p
}

function leaktoret(p: &integer) -> &integer {
    return p
}

function leaktoret2(p: &integer) -> (&integer, &integer) {
    return (p, p)
}

function leaktoret22(p: &integer, q: &integer) -> (&integer, &integer) {
    return (p, q)
}

function leaktoret22b(p: &integer, q: &integer) -> (&integer, &integer) {
    return leaktoret22(q, p)
}

function leaktoret22c(p: &integer, q: &integer) -> (&integer, &integer) {
    let (r, s) = leaktoret22(q, p)
    return (r, s)
}

function leaktoret22d(p: &integer, q: &integer) -> (&integer, &integer) {
    let mutable r: &integer = nil
    let mutable s: &integer = nil
    (r, s) = leaktoret22(q, p)
    return (r, s)
}

function leaktoret22e(p: &integer, q: &integer) -> (&integer, &integer) {
    let mutable r: &integer = nil
    let mutable s: &integer = nil
    (r, s) = leaktoret22(q, p)
    return (r, s)
}

function leaktoret22f(p: &integer, q: &integer) -> (&integer, &integer) {
    let (rr, ss) = leaktoret22(q, p)
    return (rr, ss)
}

let mutable gp: &integer

function leaktosink(p: &integer) -> &integer {
    gp = p
    return p
}

function f1() {
    let mutable x: integer = 0
    let p = noleak(&x)
    _ = p
}

function f2() {
    let mutable x: integer = 0
    let p = leaktoret(&x)
    _ = p
}

function f3() {
    let mutable x: integer = 0
    let p = leaktoret(&x)
    gp = p
}

function f4() {
    let mutable x: integer = 0
    let (p, q) = leaktoret2(&x)
    gp = p
    gp = q
}

function f5() {
    let mutable x: integer = 0
    leaktoret22(leaktoret2(&x))
}

function f6() {
    let mutable x: integer = 0
    let (px1, px2) = leaktoret22(leaktoret2(&x))
    gp = px1
    _ = px2
}

export struct T {
    x: integer,
}

export function (mutable t: &T).foo(u: integer) -> (&T, boolean) {
    t.x += u
    return (t, true)
}

function f7() -> &T {
    let (r, _) = (&T {}).foo(42)
    return r
}

function leakrecursive1(p: &integer, q: &integer) -> (&integer, &integer) {
    return leakrecursive2(q, p)
}

function leakrecursive2(p: &integer, q: &integer) -> (&integer, &integer) {
    if *p > *q {
        return leakrecursive1(q, p)
    }
    return (p, q)
}

let mutable global: any

export struct T1 {
    export x: &integer,
}

export struct T2 {
    export y: &T1,
}

function f8(p: &T1) -> T2 {
    let mutable k = T2 {}
    if p == nil {
        k = T2 {}
        return k
    }
    global = p
    return T2 { y: p }
}

function f9() {
    let mutable j = T1 {}
    f8(&j)
}

function f10() {
    let x: [byte; 1 << 30] = ([byte; 1073741824])::zero()
    let y = ([byte])::with_length(1 << 30)
    _ = x[0] + y[0]
}

// Test for issue 19687 (passing to unnamed parameters does not escape).
function f11(_: &&integer) {
}

function f12(_: &&integer) {
}

function f13() {
    let mutable x: &integer = nil
    f11(&x)
    f12(&x)
    runtime::keep_alive(&x)
}

// Test for issue 24305 (passing to unnamed receivers does not escape).
export type U = integer

export function (&U).m() {
}

export function (&U).n() {
}

function fbad24305a() {
    let mutable u: U = 0
    u.m()
    u.n()
}

function fbad24305b() {
    let mutable u: U = 0
    (&U)::m(&u)
    (&U)::n(&u)
}

// Issue 24730: taking address in a loop causes unnecessary escape
export struct T24730 {
    x: [byte; 64],
}

function (mutable t: &T24730).g() {
    let mutable y = t.x[..]
    for i in 0..<t.x[..].length() {
        y = t.x[..]
        y[i] = 1
    }
    let mutable z: &byte = nil
    for i in 0..<t.x[..].length() {
        z = &t.x[i]
        *z = 2
    }
}

let mutable sink: [byte]

let mutable sink2: [integer]

let mutable sink3: [&integer]

function f15730a(args: [any]...) {
    for arg in args {
        when arg is {
            string as a => {
                sink.copy_from(a)
            }
        }
    }
}

function f15730b(args: [any]...) {
    for arg in args {
        when arg is {
            [integer] as a => {
                sink2.copy_from(a)
            }
        }
    }
}

function f15730c(args: [any]...) {
    for arg in args {
        when arg is {
            [&integer] as a => {
                sink3.copy_from(a)
            }
        }
    }
}

let mutable sink4: any

let always_false = false

function f29000(_: integer, x: any) {
    sink4 = x
    if always_false {
        g29000()
    }
}

function g29000() {
    let x = 1
    f29000(2, x)
}

let mutable sink28369: uintptr

function f28369(mutable n: integer) -> integer {
    if n == 0 {
        sink28369 = (&n) as unsafe::Pointer as uintptr
        return n
    }
    return 1 + f28369(n - 1)
}

// N.B., must match "leaking param: p",
// but *not* "leaking param: p to result r level=0".
function f(p: &integer) -> &integer {
    let mutable r: &integer = nil
    sink4 = &r
    return p
}
