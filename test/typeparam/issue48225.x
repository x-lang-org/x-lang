// run
// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/typeparam/issue48225.x
module main

import reflect

export struct Foo<T> {
    val: integer,
}

export function (foo: Foo<T>).get() -> &T {
    if foo.val != 1 {
        panic("bad val field in Foo receiver")
    }
    return &T::zero()
}

let new_int = Foo<integer> { val: 1 }.get

let new_string = Foo<string> { val: 1 }.get

function main() {
    let i = new_int()
    let s = new_string()
    {
        let t = reflect::type_of(i).string()
        if t != "*int" {
            panic(t)
        }
    }
    {
        let t = reflect::type_of(s).string()
        if t != "*string" {
            panic(t)
        }
    }
}
