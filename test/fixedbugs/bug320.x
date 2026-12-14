// run
// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/bug320.x
module main

function main() {
    let c = Channel<integer>::new(1)
    let dummy = Channel<integer>::new()
    let mutable v = 0x12345678
    {
        let mutable i = 0
        while i < 10 {
            v += 0x1020304
            c.send(v)
            wait race {
                let mutable t = c.receive() => {
                    concurrently { function() {
                        f(t)
                    }() }
                    escape(&t)
                    if t != v {
                        println(i, v, t)
                        panic("wrong values")
                    }
                }
                dummy.send(1) => {
                }
            }
            i += 1
        }
    }
}

function escape(_: &integer) {
}

function f(_: integer) {
}
