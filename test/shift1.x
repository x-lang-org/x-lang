// errorcheck
// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Test illegal shifts.
// Issue 1708, illegal cases.
// Does not compile.

// X 0.0.1 — test/shift1.x
module p

function f(x: integer) -> integer {
    return 0
}

function g(x: any) -> integer {
    return 0
}

function h(x: float) -> integer {
    return 0
}

let s: uint = 33

let u = 1.0 << s

let v: float32 = 1 << s

let e1 = g(2.0 << s)

let f1 = h(2 << s)

let g1: int64 = 1.1 << s

// constant shift expressions
const C: uint = 65

let a2: integer = 1.0 << C

let b2 = 1.0 << C

let d2 = f(1.0 << C)

// issues 4882, 4936.
let a3 = (1.0 << s) + 0

// issue 4937
let b3 = (1 << s) + 1 + 1.0

// issue 5014
let c3 = complex(1 << s, 0)

let d3: integer = complex(1 << s, 3)

let e3 = (1 << s).real()

let f3 = (1 << s).imag()

// from the spec
function _() {
    let s: uint = 33
    let i = 1 << s
    let j: int32 = 1 << s
    let k = (1 << s) as uint64
    let m: integer = 1.0 << s
    let n = 1.0 << s != i
    let o = 1 << s == 2 << s
    let u = 1.0 << s
    let u1 = 1.0 << s != 0
    let u2 = 1 << s != 1.0
    let v: float32 = 1 << s
    let w: int64 = 1.0 << 33
    j
    k
    m
    n
    o
    u
    u1
    u2
    v
    w
    let f2 = 1.2
    let s2 = "hi"
    _ = f2 << 2
    _ = s2 << 2
}

let mutable x: integer

// shifts as operands in non-arithmetic operations and as arguments
function _() {
    let s: uint = 0
    let a: [integer] = nil
    _ = a[1 << s]
    _ = a[1.]
    _ = a[1. << s]
    _ = a[1.1 << s]
    _ = ([integer])::with_length(1)
    _ = ([integer])::with_length(1.)
    _ = ([integer])::with_length(1. << s)
    _ = ([integer])::with_length(1.1 << s)
    _ = 1 as float32
    _ = (1 << s) as float32
    _ = 1. as float32
    _ = (1. << s) as float32
    _ = (1.1 << s) as float32
    _ = a.appending(1 << s)
    _ = a.appending(1. << s)
    _ = a.appending(1.1 << s)
    let b: [float32] = nil
    _ = b.appending(1 << s)
    _ = b.appending(1. << s)
    _ = b.appending(1.1 << s)
    _ = complex(1. << s, 0)
    _ = complex(1.1 << s, 0)
    _ = complex(0, 1. << s)
    _ = complex(0, 1.1 << s)
    let a4: float = 0.0
    let b4: integer = 0
    _ = complex(1 << s, a4)
    _ = complex(1 << s, b4)
    let m1: {integer: string} = nil
    m1.remove(1 << s)
    m1.remove(1. << s)
    m1.remove(1.1 << s)
    let m2: {float32: string} = nil
    m2.remove(1 << s)
    m2.remove(1. << s)
    m2.remove(1.1 << s)
}

// shifts of shifts
function _() {
    let s: uint = 0
    _ = 1 << (1 << s)
    _ = 1 << (1. << s)
    _ = 1 << (1.1 << s)
    _ = 1. << (1 << s)
    _ = 1. << (1. << s)
    _ = 1.1 << (1.1 << s)
    _ = 1 << s << (1 << s)
    _ = 1 << s << (1. << s)
    _ = 1 << s << (1.1 << s)
    _ = 1. << s << (1 << s)
    _ = 1. << s << (1. << s)
    _ = 1.1 << s << (1.1 << s)
    let mutable x: integer = 0
    x = 1 << (1 << s)
    x = 1 << (1. << s)
    x = 1 << (1.1 << s)
    x = 1. << (1 << s)
    x = 1. << (1. << s)
    x = 1.1 << (1.1 << s)
    x = 1 << s << (1 << s)
    x = 1 << s << (1. << s)
    x = 1 << s << (1.1 << s)
    x = 1. << s << (1 << s)
    x = 1. << s << (1. << s)
    x = 1.1 << s << (1.1 << s)
    let mutable y: float32 = 0.0
    y = 1 << (1 << s)
    y = 1 << (1. << s)
    y = 1 << (1.1 << s)
    y = 1. << (1 << s)
    y = 1. << (1. << s)
    y = 1.1 << (1.1 << s)
    let mutable z: complex64 = 0.0
    z = 1 << s << (1 << s)
    z = 1 << s << (1. << s)
    z = 1 << s << (1.1 << s)
    z = 1. << s << (1 << s)
    z = 1. << s << (1. << s)
    z = 1.1 << s << (1.1 << s)
    (_, _, _) = (x, y, z)
}
