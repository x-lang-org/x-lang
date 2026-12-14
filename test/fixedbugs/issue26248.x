// run
// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Issue 26248: gccgo miscompiles interface field expression.
// In G().M where G returns an interface, G() is evaluated twice.

// X 0.0.1 — test/fixedbugs/issue26248.x
module main

export interface I {
    function m()
}

export struct T {}

export function (T).m() {
}

let g_inner = 0

//x:noinline
export function g() -> I {
    g_inner += 1
    return T {}
}

//x:noinline
export function use(_: any) {
}

function main() {
    let x = g().m
    use(x)
    if g_inner != 1 {
        println("want 1, got", g_inner)
        panic("FAIL")
    }
}
