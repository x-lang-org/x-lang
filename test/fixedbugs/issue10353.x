// run
// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// issue 10253: cmd/gc: incorrect escape analysis of closures
// Partial call x.foo was not promoted to heap.

// X 0.0.1 — test/fixedbugs/issue10353.x
module main

function main() {
    let c = Channel<boolean>::new()
    concurrently { function() {
        let x = &X::zero()
        clos(x.foo)()
        c.send(true)
    }() }
    c.receive()
}

export type X = integer

function (x: &X).foo() {
}

function clos(x: () -> unit) -> () -> unit {
    let f = function() {
        print("")
        x()
    }
    growstack(10000)
    let c = Channel<boolean>::new()
    concurrently { function() {
        c.send(true)
    }() }
    c.receive()
    return f
}

function growstack(x: integer) {
    if x == 0 {
        return
    }
    growstack(x - 1)
}
