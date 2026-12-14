// run
// Copyright 2026 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Verify that composite literals using selectors for
// embedded fields are assembled correctly.

// X 0.0.1 — test/complit2.x
module main

import fmt

export struct A {
    a: integer,
    export b: B,
}

export struct B {
    b: string,
    export c: C,
}

export struct C {
    c: any,
}

function main() {
    eq(A { a: 1, b: B { b: "foo" } }, A { a: 1, b: "foo" })
    eq(A { b: B { c: C { c: "foo" } } }, A { c: "foo" })
    eq(x, A { b: B { b: "foo" } })
}

function eq(x: any, y: any) {
    if x != y {
        panic(fmt::sprintf("%v != %v", x, y))
    }
}

// test global initializer
let x = A { b: "foo" }
