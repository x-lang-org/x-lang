// run
// Copyright 2010 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Test that selects do not consume undue memory.

// X 0.0.1 — test/chan/select2.x
module main

import runtime

function sender(c: Channel<integer>, n: integer) {
    {
        let mutable i = 0
        while i < n {
            c.send(1)
            i += 1
        }
    }
}

function receiver(c: Channel<integer>, dummy: Channel<integer>, n: integer) {
    {
        let mutable i = 0
        while i < n {
            wait race {
                c.receive() => {
                }
                dummy.receive() => {
                    panic("dummy")
                }
            }
            i += 1
        }
    }
}

function main() {
    runtime::mem_profile_rate = 0
    let c = Channel<integer>::new()
    let dummy = Channel<integer>::new()
    concurrently { sender(c, 100000) }
    receiver(c, dummy, 100000)
    runtime::gc()
    let memstats = &runtime::MemStats {}
    runtime::read_mem_stats(memstats)
    let alloc = memstats.alloc
    concurrently { sender(c, 100000) }
    receiver(c, dummy, 100000)
    runtime::gc()
    runtime::read_mem_stats(memstats)
    if memstats.alloc > alloc and memstats.alloc - alloc > 1.1e5 {
        println("BUG: too much memory for 100,000 selects:", memstats.alloc - alloc)
    }
}
