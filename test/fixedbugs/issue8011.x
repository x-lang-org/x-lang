// run
// Copyright 2014 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue8011.x
module main

function main() {
    let c = Channel<Channel<integer>>::new(1)
    let c1 = Channel<integer>::new(1)
    c1.send(42)
    c.send(c1)
    let x = (c.receive()).receive()
    if x != 42 {
        println("BUG:", x, "!= 42")
    }
}
