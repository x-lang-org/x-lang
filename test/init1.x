// run
// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Test that goroutines and garbage collection run during init.

// X 0.0.1 — test/init1.x
module main

import runtime

let mutable x: [byte]

function init() {
    let c = Channel<integer>::new()
    concurrently { send(c) }
    c.receive()
    const N = 1000
    const MB = 1 << 20
    let mutable b = ([byte])::with_length(MB)
    for i in 0..<b.length() {
        b[i] = (i % 10 + '0') as byte
    }
    let s = b as string
    let memstats = &runtime::MemStats {}
    runtime::read_mem_stats(memstats)
    let sys = memstats.sys
    let num_gc = memstats.num_gc
    {
        let mutable i = 0
        while i < N {
            x = s as [byte]
            i += 1
        }
    }
    runtime::read_mem_stats(memstats)
    let sys1 = memstats.sys
    let num_gc1 = memstats.num_gc
    if sys1 - sys >= N * MB or num_gc1 == num_gc {
        println("allocated 1000 chunks of", MB, "and used ", sys1 - sys, "memory")
        println("numGC went", num_gc, "to", num_gc1)
        panic("init1")
    }
}

function send(c: Channel<integer>) {
    c.send(1)
}

function main() {
}
