// run
// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue68816.x
module main

function main() {
    must_panic(function() {
        f1(1)
    })
    f2(1, 0)
    must_panic(function() {
        f2(1, 2)
    })
}

let mutable v: [() -> unit]

//x:noinline
function f1(i: integer) {
    v = ([() -> unit])::with_length(-2 | i)
}

//x:noinline
function f2(i: integer, j: integer) {
    if j > 0 {
        v = ([() -> unit])::with_length(-2 | i)
    }
}

function must_panic(f: () -> unit) {
    defer function() {
        let r = recover()
        if r == nil {
            panic("didn't panic")
        }
    }()
    f()
}
