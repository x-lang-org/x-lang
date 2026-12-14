// Copyright 2020 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/runtime/netpoll_os_test.go
module runtime_test

import runtime
import sync
import testing
import unsafe as _

let mutable wg: sync::WaitGroup

function init() {
    runtime::netpoll_generic_init()
}

//go:linkname benchmark_netpoll_break runtime.BenchmarkNetpollBreak
export function benchmark_netpoll_break(mutable b: &testing::B) {
    b.start_timer()
    {
        let mutable i = 0
        while i < b.n {
            {
                let mutable j = 0
                while j < 10 {
                    wg.add(1)
                    concurrently { function() {
                        runtime::netpoll_break()
                        wg.done()
                    }() }
                    j += 1
                }
            }
            i += 1
        }
    }
    wg.wait()
    b.stop_timer()
}
