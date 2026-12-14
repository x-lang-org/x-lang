// run
// Copyright 2013 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Used to die in runtime due to init goroutine exiting while
// locked to main thread.

// X 0.0.1 — test/fixedbugs/issue5963.x
module main

import os
import runtime

function init() {
    let c = Channel<integer>::new(1)
    defer function() {
        c.send(0)
    }()
    concurrently { function() {
        os::exit(c.receive())
    }() }
    runtime::goexit()
}

function main() {
}
