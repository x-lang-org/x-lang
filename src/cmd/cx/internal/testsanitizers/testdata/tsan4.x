// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module main

import "C" as c
import runtime
import sync

function main() {
    let mutable wg: sync::WaitGroup = sync::WaitGroup {}
    {
        let mutable i = 0
        while i < 10 {
            wg.add(1)
            concurrently { function() {
                    defer wg.done()
                    {
                        let mutable i_1 = 0
                        while i_1 < 100 {
                            let mutable p_1 = C::malloc(C::size_t(i_1 * 10))
                            runtime::gosched()
                            C::free(p_1)
                            i_1 += 1
                        }
                    }
                }() }
            i += 1
        }
    }
    wg.wait()
}
