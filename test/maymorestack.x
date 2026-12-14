// run -gcflags=-d=maymorestack=main.mayMoreStack
// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Test the maymorestack testing hook by injecting a hook that counts
// how many times it is called and checking that count.

// X 0.0.1 — test/maymorestack.x
module main

import runtime

let mutable count: uint32

//x:nosplit
function may_more_stack() {
    count += 1
}

function main() {
    const WANT_COUNT = 128
    another_func(WANT_COUNT - 1)
    if count == 0 {
        panic("mayMoreStack not called")
    } else if count != WANT_COUNT {
        println(count, "!=", WANT_COUNT)
        panic("wrong number of calls to mayMoreStack")
    }
}

//x:noinline
function another_func(n: integer) {
    let x: [byte; 1 << 10] = ([byte; 1024])::zero()
    if n > 1 {
        another_func(n - 1)
    }
    runtime::keep_alive(x)
}
