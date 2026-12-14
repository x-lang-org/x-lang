// run
//x:build !nacl && !js
// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Test that buffered channels are garbage collected properly.
// An interesting case because they have finalizers and used to
// have self loops that kept them from being collected.
// (Cyclic data with finalizers is never finalized, nor collected.)

// X 0.0.1 — test/gc2.x
module main

import fmt
import os
import runtime

function main() {
    const N = 10000
    let st = &runtime::MemStats {}
    let memstats = &runtime::MemStats {}
    runtime::read_mem_stats(st)
    {
        let mutable i = 0
        while i < N {
            let c = Channel<integer>::new(10)
            _ = c
            if i % 100 == 0 {
                {
                    let mutable j = 0
                    while j < 4 {
                        runtime::gc()
                        runtime::gosched()
                        runtime::gc()
                        runtime::gosched()
                        j += 1
                    }
                }
            }
            i += 1
        }
    }
    runtime::read_mem_stats(memstats)
    let obj = (memstats.heap_objects - st.heap_objects) as int64
    if obj > N / 5 {
        fmt::println("too many objects left:", obj)
        os::exit(1)
    }
}
