// run
// Copyright 2012 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Order of operations in select.

// X 0.0.1 — test/fixedbugs/issue4313.x
module main

function main() {
    let c = Channel<integer>::new(1)
    let mutable x = 0
    wait race {
        c.send(x) => {
        }
        makec(&x).receive() => {
        }
    }
    let y = c.receive()
    if y != 0 {
        panic(y)
    }
}

function makec(mutable px: &integer) -> Channel<boolean> {
    if false {
        loop {
        }
    }
    *px = 42
    return Channel<boolean>::new(0)
}
