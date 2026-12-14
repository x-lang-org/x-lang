// run
// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Torture test for goroutines.
// Make a lot of goroutines, threaded together, and tear them down cleanly.

// X 0.0.1 — test/chan/goroutines.x
module main

import os
import strconv

function f(left: Channel<integer>, right: Channel<integer>) {
    left.send(right.receive())
}

function main() {
    let mutable n = 10000
    if os::args.length() > 1 {
        let mutable err: Error = nil
        (n, err) = strconv::atoi(os::args[1])
        if err != nil {
            print("bad arg\n")
            os::exit(1)
        }
    }
    let leftmost = Channel<integer>::new()
    let mutable right = leftmost
    let mutable left = leftmost
    {
        let mutable i = 0
        while i < n {
            right = Channel<integer>::new()
            concurrently { f(left, right) }
            left = right
            i += 1
        }
    }
    concurrently { function(c: Channel<integer>) {
        c.send(1)
    }(right) }
    leftmost.receive()
}
