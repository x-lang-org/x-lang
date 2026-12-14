// run
// Copyright 2026 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue81863.x
module main

//x:noinline
function f(c: boolean) -> integer {
    let mutable x: integer = 0
    let mutable y: integer = 0
    let mutable p = &x
    if c {
        p = &y
    }
    *p = 1
    return x
}

//x:noinline
function g(c: boolean) -> integer {
    let mutable x: integer = 0
    let mutable y: integer = 0
    let mutable p = &y
    if c {
        p = &x
    }
    *p = 1
    return x
}

function main() {
    {
        let got = f(false)
        if got != 1 {
            panic(got)
        }
    }
    {
        let got = f(true)
        if got != 0 {
            panic(got)
        }
    }
    {
        let got = g(false)
        if got != 0 {
            panic(got)
        }
    }
    {
        let got = g(true)
        if got != 1 {
            panic(got)
        }
    }
}
