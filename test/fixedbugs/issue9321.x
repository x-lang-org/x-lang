// run
// Copyright 2014 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue9321.x
module main

import bytes
import runtime
import runtime.pprof
import sync

function test() {
    let mutable wg = sync::WaitGroup {}
    wg.add(2)
    let test = function() {
        {
            let mutable i = 0
            while i < 10 {
                let buf = &bytes::Buffer {}
                pprof::lookup("goroutine").write_to(buf, 2)
                i += 1
            }
        }
        wg.done()
    }
    concurrently { test() }
    concurrently { test() }
    wg.wait()
}

function main() {
    runtime::gomaxprocs(4)
    {
        let mutable i = 0
        while i < 10 {
            test()
            i += 1
        }
    }
}
