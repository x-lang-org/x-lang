// run
// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Test that println can be the target of a go statement.

// X 0.0.1 — test/goprint.x
module main

import log
import runtime
import time

function main() {
    let numg0 = runtime::num_goroutine()
    let deadline = time::now().add(10 * time::SECOND)
    concurrently { println(42, true, false, true, 1.5, "world", nil as Channel<integer>, nil as [integer], nil as {string: integer}, nil as () -> unit, 255 as byte) }
    loop {
        let numg = runtime::num_goroutine()
        if numg > numg0 {
            if time::now().after(deadline) {
                log::fatalf("%d goroutines > initial %d after deadline", numg, numg0)
            }
            runtime::gosched()
            continue
        }
        break
    }
}
