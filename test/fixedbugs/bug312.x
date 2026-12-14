// run
// Copyright 2010 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// issue 1172

// X 0.0.1 — test/fixedbugs/bug312.x
module main

function main() {
    let mutable i: any = nil
    let c = Channel<integer>::new(1)
    c.send(1)
    wait race {
        i = c.receive() => {
        }
    }
    if i != 1 {
        println("bad i", i)
        panic("BUG")
    }
}
