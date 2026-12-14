// run
// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Make sure address calculations don't float up before
// the corresponding nil check.

// X 0.0.1 — test/fixedbugs/issue63657.x
module main

export struct T {
    a: integer,
    b: integer,
}

//x:noinline
function f(mutable x: &T, mutable p: &boolean, n: integer) {
    *p = n != 0
    use_stack(1000)
    g(&x.b)
}

//x:noinline
function g(p: &integer) {
}

function use_stack(n: integer) {
    if n == 0 {
        return
    }
    use_stack(n - 1)
}

function main() {
    must_panic(function() {
        let mutable b: boolean = false
        f(nil, &b, 3)
    })
}

function must_panic(f: () -> unit) {
    defer function() {
        if recover() == nil {
            panic("expected panic, got nil")
        }
    }()
    f()
}
