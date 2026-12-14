// run
// Copyright 2014 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Test finalizers work for tiny (combined) allocations.

// X 0.0.1 — test/tinyfin.x
module main

import runtime
import time

function main() {
    if runtime::COMPILER == "gccgo" {
        return
    }
    const N = 100
    let finalized = Channel<int32>::new(N)
    {
        let mutable i = 0
        while i < N {
            let mutable x = &int32::zero()
            *x = i as int32
            runtime::set_finalizer(x, function(p: &int32) {
                finalized.send(*p)
            })
            i += 1
        }
    }
    runtime::gc()
    let mutable count = 0
    let mutable done = ([boolean])::with_length(N)
    let timeout = time::after(5 * time::SECOND)
    loop {
        wait race {
            timeout.receive() => {
                println("timeout,", count, "finalized so far")
                panic("not all finalizers are called")
            }
            let x = finalized.receive() => {
                if x < 0 or x >= N {
                    println("got", x)
                    panic("corrupted")
                }
                if done[x] {
                    println("got", x)
                    panic("already finalized")
                }
                done[x] = true
                count += 1
                if count > N / 10 * 9 {
                    return
                }
            }
        }
    }
}
