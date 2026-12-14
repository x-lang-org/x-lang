// run
// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Test types of constant expressions, using reflect.

// X 0.0.1 — test/convert.x
module main

import reflect

function typeof(x: any) -> string {
    return reflect::type_of(x).string()
}

function f() -> integer {
    return 0
}

function g() -> integer {
    return 0
}

export type T = () -> integer

let m = { "f": f }

export type A = integer

export type B = integer

let a: A = 1

let b: B = 2

let mutable x: integer

function main() {
    let mutable want = typeof(g)
    {
        let t = typeof(f)
        if t != want {
            println("type of f is", t, "want", want)
            panic("fail")
        }
    }
    want = typeof(a)
    {
        let t = typeof(+a)
        if t != want {
            println("type of +a is", t, "want", want)
            panic("fail")
        }
    }
    {
        let t = typeof(a + 0)
        if t != want {
            println("type of a+0 is", t, "want", want)
            panic("fail")
        }
    }
}
