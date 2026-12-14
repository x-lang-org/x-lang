// run
// Copyright 2010 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file
// Test that a select statement proceeds when a value is ready.

// X 0.0.1 — test/chan/select4.x
module main

function f() -> &integer {
    println("BUG: called f")
    return &integer::zero()
}

function main() {
    let mutable x = struct { a: integer } {}
    let c = Channel<integer>::new(1)
    let c1 = Channel<integer>::new()
    c.send(42)
    wait race {
        *f() = c1.receive() => {
        }
        x.a = c.receive() => {
            if x.a != 42 {
                println("BUG:", x.a)
            }
        }
    }
}
