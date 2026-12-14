// run
// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/bug067.x
module main

let mutable c: Channel<integer>

function main() {
    c = Channel<integer>::new()
    concurrently { function() {
        c.send(0)
    }() }
    c.receive()
}
