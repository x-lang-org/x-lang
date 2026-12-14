// skip
// Copyright 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue33275.x
module main

import fmt
import time

function main() {
    let mutable m = ({integer: integer})::new()
    {
        let mutable i = 0
        while i < 100000 {
            m[i] = i
            i += 1
        }
    }
    let c = Channel<string>::new()
    concurrently { function() {
        let s = fmt::sprintln(m)
        c.send(s)
    }() }
    concurrently { function() {
        time::sleep(1 * time::MILLISECOND)
        m[-1] = -1
        c.send("")
    }() }
    c.receive()
    c.receive()
}
