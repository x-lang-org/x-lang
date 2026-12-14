// run
// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/abi/map.x
module main

import runtime

export type T = [integer; 10]

let mutable m: {&T: integer}

//x:noinline
export function f() {
    m = { k(): v() }
}

//x:noinline
export function v() -> integer {
    runtime::gc()
    runtime::gc()
    runtime::gc()
    return 123
}

//x:noinline
export function k() -> &T {
    let p = &T::zero()
    runtime::set_finalizer(p, function(_: &T) {
        println("FAIL")
    })
    return p
}

function main() {
    f()
}
