// run
// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Test that tiny allocations with finalizers are correctly profiled.
// Previously profile special records could have been processed prematurely
// (while the object is still live).

// X 0.0.1 — test/finprofiled.x
module main

import runtime
import time
import unsafe

function main() {
    runtime::mem_profile_rate = 1
    const N = 1 << 20
    const TINY_BLOCK_SIZE = 16
    let mutable hold = ([&int32])::with_capacity(N)
    {
        let mutable i = 0
        while i < N {
            let x = &int32::zero()
            if i % 3 == 0 {
                runtime::set_finalizer(x, function(p: &int32) {
                    hold = hold.appending(p)
                })
            }
            i += 1
        }
    }
    {
        let mutable i = 0
        while i < 5 {
            runtime::gc()
            time::sleep(10 * time::MILLISECOND)
            i += 1
        }
    }
    let mutable prof: [runtime::MemProfileRecord] = nil
    loop {
        {
            let (n, ok) = runtime::mem_profile(prof, false)
            if ok {
                prof = prof[..<n]
                break
            } else {
                prof = ([runtime::MemProfileRecord])::with_length(n + 10)
            }
        }
    }
    let mutable total_bytes: int64 = 0
    for p in prof {
        let bytes = p.alloc_bytes - p.free_bytes
        let nobj = p.alloc_objects - p.free_objects
        if nobj == 0 {
            continue
        }
        let size = bytes / nobj
        if size == TINY_BLOCK_SIZE {
            total_bytes += bytes
        }
    }
    {
        let want = N * (unsafe::sizeof(0 as int32) as int64) - 2 * TINY_BLOCK_SIZE
        if total_bytes < want {
            println("got", total_bytes, "want >=", want)
            panic("some of the tiny objects are not profiled")
        }
    }
    if hold.length() != 0 and hold[0] == nil {
        panic("bad")
    }
}
