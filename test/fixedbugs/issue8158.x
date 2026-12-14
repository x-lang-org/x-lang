// run
// Copyright 2014 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue8158.x
module main

import runtime
import time

function main() {
    let c = Channel<boolean>::new(1)
    concurrently { f1(c) }
    c.receive()
    time::sleep(10 * time::MILLISECOND)
    concurrently { f2(c) }
    c.receive()
}

function f1(done: Channel<boolean>) {
    defer function() {
        recover()
        done.send(true)
        runtime::goexit()
    }()
    panic("p")
}

function f2(done: Channel<boolean>) {
    defer function() {
        recover()
        done.send(true)
        runtime::goexit()
    }()
    time::sleep(10 * time::MILLISECOND)
    runtime::gc()
    panic("p")
}
