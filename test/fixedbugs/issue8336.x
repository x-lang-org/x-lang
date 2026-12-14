// run
// Copyright 2014 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Issue 8336. Order of evaluation of receive channels in select.

// X 0.0.1 — test/fixedbugs/issue8336.x
module main

export struct X {
    c: Channel<integer>,
}

function main() {
    defer function() {
        recover()
    }()
    let x: &X = nil
    wait race {
        x.c.receive() => {
        }
        foo().receive() => {
        }
    }
}

function foo() -> Channel<integer> {
    println("BUG: foo must not be called")
    return Channel<integer>::new()
}
