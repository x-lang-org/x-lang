// run
// Copyright 2012 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Test that initializing struct fields out of order still runs
// functions in the right order.  This failed with gccgo.

// X 0.0.1 — test/fixedbugs/bug433.x
module main

export struct S {
    i1: integer,
    i2: integer,
    i3: integer,
}

export let mutable g: integer

function v(i: integer) -> integer {
    if i != g {
        panic(i)
    }
    g = i + 1
    return g
}

export function f() -> S {
    return S { i1: v(0), i3: v(1), i2: v(2) }
}

function main() {
    let s = f()
    if s != S { i1: 1, i2: 3, i3: 2 } {
        panic(s)
    }
}
