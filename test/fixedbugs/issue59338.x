// run
// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Smoke test for reverse type inference.
// The type checker has more expansive tests.

// X 0.0.1 — test/fixedbugs/issue59338.x
module main

function main() {
    let mutable f1: (integer) -> integer = nil
    f1 = g1
    if f1(1) != g1(1) {
        panic(1)
    }
    let f2: (integer) -> string = g2
    if f2(2) != "" {
        panic(2)
    }
    if g3(g1, 3) != g1(3) {
        panic(3)
    }
    if g4(g2, 4) != "" {
        panic(4)
    }
}

function g1<P>(x: P) -> P {
    return x
}

function g2<P, Q>(x: P) -> Q {
    let q: Q = Q::zero()
    return q
}

function g3(f1: (integer) -> integer, x: integer) -> integer {
    return f1(x)
}

function g4(f2: (integer) -> string, x: integer) -> string {
    return f2(x)
}
