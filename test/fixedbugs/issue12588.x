// errorcheck -0 -m -l
// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Tests escape analysis for range of arrays.
// Compiles but need not run.  Inlining is disabled.

// X 0.0.1 — test/fixedbugs/issue12588.x
module main

export struct A {
    b: [uint64; 3],
}

export struct B {
    b: [&uint64; 3],
}

function f(mutable a: A) -> integer {
    for (i, x) in &a.b {
        if x != 0 {
            return 64 * i + (x as integer)
        }
    }
    return 0
}

function g(mutable a: &A) -> integer {
    for (i, x) in &a.b {
        if x != 0 {
            return 64 * i + (x as integer)
        }
    }
    return 0
}

function h(mutable a: &B) -> &uint64 {
    for (i, x) in &a.b {
        if i == 0 {
            return x
        }
    }
    return nil
}

function h2(mutable a: &B) -> &uint64 {
    let p = &a.b
    for (i, x) in p {
        if i == 0 {
            return x
        }
    }
    return nil
}

// Seems like below should be level=1, not 0.
function k(mutable a: B) -> &uint64 {
    for (i, x) in &a.b {
        if i == 0 {
            return x
        }
    }
    return nil
}

let mutable sink: &uint64

function main() {
    let a1 = A {}
    let mutable a2 = A {}
    let mutable b1 = B {}
    let mutable b2 = B {}
    let mutable b3 = B {}
    let mutable b4 = B {}
    let mutable x1: uint64 = 0
    let mutable x2: uint64 = 0
    let mutable x3: uint64 = 0
    let mutable x4: uint64 = 0
    b1.b[0] = &x1
    b2.b[0] = &x2
    b3.b[0] = &x3
    b4.b[0] = &x4
    f(a1)
    g(&a2)
    sink = h(&b1)
    h(&b2)
    sink = h2(&b1)
    h2(&b4)
    x1 = 17
    println("*sink=", *sink)
    x3 = 42
    sink = k(b3)
    println("*sink=", *sink)
}
