// run
// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue13160.x
module main

import fmt
import runtime

export const N = 100000

function main() {
    let p = runtime::num_cpu()
    runtime::gomaxprocs(2 * p)
    let mutable ptrs = ([&integer])::with_length(p)
    {
        let mutable i = 0
        while i < p {
            ptrs[i] = &integer::zero()
            i += 1
        }
    }
    let collider = ([&integer])::with_length(p)
    let done = Channel<struct {}>::new(2 * p)
    {
        let mutable i = 0
        while i < p {
            let i = i
            concurrently { function() {
                {
                    let mutable j = 0
                    while j < N {
                        collider[i..<i + 1].copy_from(ptrs[i..<i + 1])
                        let mutable r = collider[i..<i + 1]
                        for k in 0..<r.length() {
                            r[k] = nil
                        }
                        j += 1
                    }
                }
                done.send(struct {})
            }() }
            i += 1
        }
    }
    {
        let mutable i = 0
        while i < p {
            let i = i
            concurrently { function() {
                {
                    let mutable j = 0
                    while j < N {
                        let ptr: [&integer; 1] = ([&integer; 1])::zero()
                        ptr[..].copy_from(collider[i..<i + 1])
                        if ptr[0] != nil and ptr[0] != ptrs[i] {
                            panic(fmt::sprintf("bad pointer read %p!", ptr[0]))
                        }
                        j += 1
                    }
                }
                done.send(struct {})
            }() }
            i += 1
        }
    }
    {
        let mutable i = 0
        while i < 2 * p {
            done.receive()
            i += 1
        }
    }
}
