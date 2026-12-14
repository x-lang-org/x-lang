// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Stress test setgid and thread creation. A thread
// can get a SIGSETXID signal early on at thread
// initialization, causing crash. See issue 53374.

// Translated from go1.27.5 src/cmd/cgo/internal/test/setgid2_linux.go
module cgotest

import "C" as c
import runtime
import testing

function test_setgid_stress(t: &testing::T) {
    const N = 50
    let ch = Channel<integer>::new(N)
    {
        let mutable i = 0
        while i < N {
            concurrently { function() {
                c::setgid(0)
                ch.send(1)
                runtime::lock_os_thread()
            }() }
            i += 1
        }
    }
    {
        let mutable i = 0
        while i < N {
            ch.receive()
            i += 1
        }
    }
}
