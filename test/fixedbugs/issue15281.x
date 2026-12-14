// run
// Copyright 2016 The Go Authors.  All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue15281.x
module main

import runtime

function main() {
    {
        let x = inuse()
        let c = Channel<[byte]>::new(10)
        c.send(([byte])::with_length(10 << 20))
        c.close()
        f1(c, x)
    }
    {
        let x = inuse()
        let c = Channel<[byte]>::new(10)
        c.send(([byte])::with_length(10 << 20))
        c.close()
        f2(c, x)
    }
}

function f1(c: Channel<[byte]>, start: int64) {
    for x in c {
        {
            let delta = inuse() - start
            if delta < 9 << 20 {
                println("BUG: f1: after alloc: expected delta at least 9MB, got: ", delta)
                println(x)
            }
        }
        x = nil
        {
            let delta = inuse() - start
            if delta > 1 << 20 {
                println("BUG: f1: after alloc: expected delta below 1MB, got: ", delta)
                println(x)
            }
        }
    }
}

function f2(c: Channel<[byte]>, start: int64) {
    loop {
        let (mutable x, ok) = c.receive()
        if not ok {
            break
        }
        {
            let delta = inuse() - start
            if delta < 9 << 20 {
                println("BUG: f2: after alloc: expected delta at least 9MB, got: ", delta)
                println(x)
            }
        }
        x = nil
        {
            let delta = inuse() - start
            if delta > 1 << 20 {
                println("BUG: f2: after alloc: expected delta below 1MB, got: ", delta)
                println(x)
            }
        }
    }
}

function inuse() -> int64 {
    runtime::gc()
    let mutable st = runtime::MemStats {}
    runtime::read_mem_stats(&st)
    return st.alloc as int64
}
