// run
// Copyright 2017 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue20530.x
module main

let mutable a: uint8

//x:noinline
function f() {
    let b = function() -> int32 {
        return -1
    }() as int8
    a = b as uint8
    if a as int32 != 255 {
        println("got", a, "expected 255")
    }
}

//x:noinline
function g() {
    let b = function() -> uint32 {
        return 0xffffffff
    }() as int8
    a = b as uint8
    if a as int32 != 255 {
        println("got", a, "expected 255")
    }
}

function main() {
    f()
    g()
}
