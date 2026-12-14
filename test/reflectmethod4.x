// run
// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// The linker can prune methods that are not directly called or
// assigned to interfaces, but only if reflect.Value.Method is
// never used. Test it here.

// X 0.0.1 — test/reflectmethod4.x
module main

import reflect

let called = false

export type M = integer

export function (m: M).unique_method_name() {
    called = true
}

let mutable v: M

function main() {
    (assert_as<() -> unit>(reflect::value_of(v).method(0).interface()))()
    if not called {
        panic("UniqueMethodName not called")
    }
}
