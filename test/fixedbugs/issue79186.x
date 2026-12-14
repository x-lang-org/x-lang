// run
// Copyright 2026 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Issue 79186: on ppc64le (POWER8/9), atomic add operations lacked a
// post-barrier (acquire ordering), allowing loads after an RWMutex.RLock
// to be speculatively reordered before the lock acquisition, causing
// concurrent map read and map write.

// X 0.0.1 — test/fixedbugs/issue79186.x
module main

import runtime
import sync

export struct M {
    mu: sync::RWMutex,
    m: {integer: integer},
}

export function new_m() -> &M {
    return &M { m: ({integer: integer})::new() }
}

export function (mutable x: &M).get(k: integer) -> (integer, boolean) {
    x.mu.r_lock()
    let (v, ok) = x.m[k]
    x.mu.r_unlock()
    return (v, ok)
}

export function (mutable x: &M).set(k: integer, v: integer) {
    x.mu.lock()
    x.m[k] = v
    x.mu.unlock()
}

function main() {
    runtime::gomaxprocs(2)
    let mutable x = new_m()
    const GOROUTINES = 256
    const ITERS = 200000
    let mutable wg = sync::WaitGroup {}
    wg.add(GOROUTINES)
    {
        let mutable g = 0
        while g < GOROUTINES {
            concurrently { function(id: integer) {
                defer wg.done()
                {
                    let mutable i = 0
                    while i < ITERS {
                        let k = (id + i) & 15
                        {
                            let (_, ok) = x.get(k)
                            if not ok {
                                x.set(k, i)
                            } else if i & 7 == 0 {
                                x.set(k, i)
                            }
                        }
                        i += 1
                    }
                }
            }(g) }
            g += 1
        }
    }
    wg.wait()
}
