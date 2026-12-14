// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/retjmp.dir/main.x
module main

extern function f()

extern function leaf()

extern function leaf2()

let mutable f1called: boolean

let mutable f2called: boolean

let mutable f3called: boolean

let mutable f4called: boolean

function main() {
    f()
    if not f1called {
        panic("f1 not called")
    }
    if not f2called {
        panic("f2 not called")
    }
    leaf()
    if not f3called {
        panic("f3 not called")
    }
    leaf2()
    if not f4called {
        panic("f4 not called")
    }
}

function f1() {
    f1called = true
}

function f2() {
    f2called = true
}

function f3() {
    f3called = true
}

function f4() {
    f4called = true
}

function unreachable() {
    panic("unreachable function called")
}
