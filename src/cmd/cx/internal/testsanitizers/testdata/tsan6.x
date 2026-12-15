// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module main

import "C" as c
import runtime
import sync

function main() {
    let mutable wg: sync::WaitGroup = sync::WaitGroup {}
    let mutable mu: sync::Mutex = sync::Mutex {}
    let mutable c = Channel<[C::Char]>::new(100)
    {
        let mutable i = 0
        while i < 10 {
            wg.add(2)
            concurrently { function() {
                    defer wg.done()
                    {
                        let mutable i_1 = 0
                        while i_1 < 100 {
                            c.send(([C::Char])::with_length(4096))
                            runtime::gosched()
                            i_1 += 1
                        }
                    }
                }() }
            concurrently { function() {
                    defer wg.done()
                    {
                        let mutable i_2 = 0
                        while i_2 < 100 {
                            let mutable p_1 = &(c.receive())[0]
                            mu.lock()
                            C::f(p_1)
                            mu.unlock()
                            i_2 += 1
                        }
                    }
                }() }
            i += 1
        }
    }
    wg.wait()
}
