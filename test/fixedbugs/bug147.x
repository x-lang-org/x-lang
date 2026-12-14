// run
// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/bug147.x
module main

import time

function main() {
    let mutable count: integer = 0
    let c = Channel<byte>::new()
    concurrently { function(c: Channel<byte>) {
        c.receive()
        count += 1
        time::sleep(1000000)
        count += 1
        c.receive()
    }(c) }
    c.send(1)
    c.send(2)
    if count != 2 {
        panic("synchronous send did not wait")
    }
}
