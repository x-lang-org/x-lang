// run
// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/bug234.x
module main

function main() {
    let c = Channel<integer>::new(1)
    c.send(100)
    let (mutable x, mutable ok) = c.receive()
    if x != 100 or not ok {
        println("x=", x, " ok=", ok, " want 100, true")
        panic("fail")
    }
    c.close()
    (x, ok) = c.receive()
    if x != 0 or ok {
        println("x=", x, " ok=", ok, " want 0, false")
        panic("fail")
    }
}
