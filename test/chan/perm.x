// errorcheck
// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Test various correct and incorrect permutations of send-only,
// receive-only, and bidirectional channels.
// Does not compile.

// X 0.0.1 — test/chan/perm.x
module main

let mutable cr: Channel<integer>

let mutable cs: Channel<integer>

let mutable c: Channel<integer>

function main() {
    cr = c
    cs = c
    c = cr
    c = cs
    cr = cs
    cs = cr
    let n: integer = 0
    n.receive()
    n.send(2)
    c.send(0)
    c.receive()
    let (mutable x, mutable ok) = c.receive()
    (_, _) = (x, ok)
    cr.send(0)
    cr.receive()
    (x, ok) = cr.receive()
    (_, _) = (x, ok)
    cs.send(0)
    cs.receive()
    (x, ok) = cs.receive()
    (_, _) = (x, ok)
    wait race {
        c.send(0) => {
        }
        let x = c.receive() => {
            _ = x
        }
        cr.send(0) => {
        }
        let x = cr.receive() => {
            _ = x
        }
        cs.send(0) => {
        }
        let x = cs.receive() => {
            _ = x
        }
    }
    for _ in cs {
    }
    for _ in cs {
    }
    c.close()
    cs.close()
    cr.close()
    n.close()
}
