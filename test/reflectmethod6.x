// run
// Copyright 2020 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Similar to reflectmethod5.go, but for reflect.Type.MethodByName.

// X 0.0.1 — test/reflectmethod6.x
module main

import reflect

let mutable called: boolean

struct Foo {}

export function (Foo).x() {
    called = true
}

let h = reflect::Type::method_by_name

function main() {
    let v = reflect::value_of(Foo {})
    let (m, ok) = h(v.type(), "X")
    if not ok {
        panic("FAIL")
    }
    let f = assert_as<(Foo) -> unit>(m.func.interface())
    f(Foo {})
    if not called {
        panic("FAIL")
    }
}
