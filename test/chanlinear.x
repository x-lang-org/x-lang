// run
//x:build darwin || linux
// Copyright 2014 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Test that dequeuing from a pending channel doesn't
// take linear time.

// X 0.0.1 — test/chanlinear.x
module main

import fmt
import runtime
import time

// check_linear asserts that the running time of f(n) is in O(n).
// tries is the initial number of iterations.
function check_linear(typ: string, tries: integer, f: (integer) -> unit) {
    let time_f = function(n: integer) -> time::Duration {
        let t1 = time::now()
        f(n)
        return time::since(t1)
    }
    let t0 = time::now()
    let mutable n = tries
    let mutable fails = 0
    loop {
        runtime::gc()
        let t1 = time_f(n)
        runtime::gc()
        let t2 = time_f(2 * n)
        if t2 < 3 * t1 {
            if false {
                fmt::println(typ, "\t", time::since(t0))
            }
            return
        }
        if t1 < 1 * time::SECOND {
            n *= 2
            continue
        }
        {
            fails += 1
            if fails >= 5 {
                panic(fmt::sprintf("%s: too slow: %d channels: %v; %d channels: %v\n", typ, n, t1, 2 * n, t2))
            }
        }
    }
}

function main() {
    check_linear("chanSelect", 1000, function(n: integer) {
        const MESSAGES = 10
        let c = Channel<boolean>::new()
        let mutable a: [Channel<boolean>] = nil
        {
            let mutable i = 0
            while i < n {
                let d = Channel<boolean>::new()
                a = a.appending(d)
                concurrently { function() {
                    {
                        let mutable j = 0
                        while j < MESSAGES {
                            wait race {
                                c.receive() => {
                                }
                                d.receive() => {
                                }
                            }
                            j += 1
                        }
                    }
                }() }
                i += 1
            }
        }
        {
            let mutable i = 0
            while i < MESSAGES {
                for d in a {
                    d.send(true)
                }
                i += 1
            }
        }
    })
}
