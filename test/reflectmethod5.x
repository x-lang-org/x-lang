// run
// Copyright 2020 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Issue 38515: failed to mark the method wrapper
// reflect.Type.Method itself as REFLECTMETHOD.

// X 0.0.1 — test/reflectmethod5.x
module main

import reflect

let mutable called: boolean

struct Foo {}

export function (Foo).x() {
    called = true
}

let h = reflect::Type::method

function main() {
    let v = reflect::value_of(Foo {})
    let m = h(v.type(), 0)
    let f = assert_as<(Foo) -> unit>(m.func.interface())
    f(Foo {})
    if not called {
        panic("FAIL")
    }
}
