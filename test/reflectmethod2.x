// run
// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// The linker can prune methods that are not directly called or
// assigned to interfaces, but only if reflect.Type.MethodByName is
// never used. Test it here.

// X 0.0.1 — test/reflectmethod2.x
module main

import reflect as reflect1

let called = false

export type M = integer

export function (m: M).unique_method_name() {
    called = true
}

let mutable v: M

export interface MyType {
    function method_by_name(_: string) -> (reflect1::Method, boolean)
}

function main() {
    let t: MyType = reflect1::type_of(v)
    let (m, _) = t.method_by_name("UniqueMethodName")
    (assert_as<(M) -> unit>(m.func.interface()))(v)
    if not called {
        panic("UniqueMethodName not called")
    }
}
