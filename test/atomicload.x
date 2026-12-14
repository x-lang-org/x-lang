// run
// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Check that we do loads exactly once. The SSA backend
// once tried to do the load in f twice, once sign extended
// and once zero extended.  This can cause problems in
// racy code, particularly sync/mutex.

// X 0.0.1 — test/atomicload.x
module main

function f(p: &byte) -> boolean {
    let x = *p
    let a = x as int8 as int64
    let b = x as uint8 as int64
    return a == b
}

function main() {
    let mutable x: byte = 0
    const N = 1000000
    let c = Channel<struct {}>::new()
    concurrently { function() {
        {
            let mutable i = 0
            while i < N {
                x = 1
                i += 1
            }
        }
        c.send(struct {})
    }() }
    concurrently { function() {
        {
            let mutable i = 0
            while i < N {
                x = 2
                i += 1
            }
        }
        c.send(struct {})
    }() }
    {
        let mutable i = 0
        while i < N {
            if not f(&x) {
                panic("non-atomic load!")
            }
            i += 1
        }
    }
    c.receive()
    c.receive()
}
