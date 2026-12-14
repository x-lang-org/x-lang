// Copyright 2012 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Test method expressions with arguments.

// X 0.0.1 — test/method4.dir/prog.x
module main

import "./method4a"

export type T1 = integer

export struct T2 {
    f: integer,
}

export interface I1 {
    function sum(_: [integer], _: integer) -> integer
}

export interface I2 {
    function sum(a: [integer], b: integer) -> integer
}

export function (i: T1).sum(a: [integer], b: integer) -> integer {
    let mutable r = (i as integer) + b
    for v in a {
        r += v
    }
    return r
}

export function (p: &T2).sum(a: [integer], b: integer) -> integer {
    let mutable r = p.f + b
    for v in a {
        r += v
    }
    return r
}

function eq(v1: integer, v2: integer) {
    if v1 != v2 {
        panic(0)
    }
}

function main() {
    let a = [1, 2, 3]
    let t1 = 4 as T1
    let mutable t2 = &T2 { f: 4 }
    eq(t1.sum(a, 5), 15)
    eq(t2.sum(a, 6), 16)
    eq(T1::sum(t1, a, 7), 17)
    eq((&T2)::sum(t2, a, 8), 18)
    let f1 = T1::sum
    eq(f1(t1, a, 9), 19)
    let f2 = (&T2)::sum
    eq(f2(t2, a, 10), 20)
    eq(I1::sum(t1, a, 11), 21)
    eq(I1::sum(t2, a, 12), 22)
    let f3 = I1::sum
    eq(f3(t1, a, 13), 23)
    eq(f3(t2, a, 14), 24)
    eq(I2::sum(t1, a, 15), 25)
    eq(I2::sum(t2, a, 16), 26)
    let f4 = I2::sum
    eq(f4(t1, a, 17), 27)
    eq(f4(t2, a, 18), 28)
    let f5 = (interface { I2 })::sum
    eq(f5(t1, a, 19), 29)
    eq(f5(t2, a, 20), 30)
    let mt1 = method4a::t1(4)
    let mt2 = &method4a::T2 { 4 }
    eq(mt1.sum(a, 30), 40)
    eq(mt2.sum(a, 31), 41)
    eq(method4a::t1.sum(mt1, a, 32), 42)
    eq((*method4a::t2).sum(mt2, a, 33), 43)
    let g1 = method4a::t1.sum
    eq(g1(mt1, a, 34), 44)
    let g2 = (*method4a::t2).sum
    eq(g2(mt2, a, 35), 45)
    eq(method4a::i1.sum(mt1, a, 36), 46)
    eq(method4a::i1.sum(mt2, a, 37), 47)
    let g3 = method4a::i1.sum
    eq(g3(mt1, a, 38), 48)
    eq(g3(mt2, a, 39), 49)
    eq(method4a::i2.sum(mt1, a, 40), 50)
    eq(method4a::i2.sum(mt2, a, 41), 51)
    let g4 = method4a::i2.sum
    eq(g4(mt1, a, 42), 52)
    eq(g4(mt2, a, 43), 53)
}
