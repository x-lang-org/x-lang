// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

//x:build test_run

// Compute Fibonacci numbers with two goroutines
// that pass integers back and forth. No actual
// concurrency, just threads and synchronization
// and foreign code on multiple pthreads.

module main

import runtime
import strconv
import cxstdio.stdio

function fibber(mutable c: Channel<int64>, mutable out: Channel<int64>, mutable i: int64) {
    runtime::lock_os_thread()
    if i == 0 {
        c.send(i)
    }
    loop {
        let mutable j = c.receive()
        stdio::stdout.write_string(strconv::format_int(j, 10) + "\n")
        out.send(j)
        out.receive()
        i += j
        c.send(i)
    }
}

function main() {
    let mutable c = Channel<int64>::new()
    let mutable out = Channel<int64>::new()
    concurrently { fibber(c, out, 0) }
    concurrently { fibber(c, out, 1) }
    out.receive()
    {
        let mutable i = 0
        while i < 90 {
            out.send(1)
            out.receive()
            i += 1
        }
    }
}
