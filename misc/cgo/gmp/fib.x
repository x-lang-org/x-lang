// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build ignore
// Compute Fibonacci numbers with two goroutines
// that pass integers back and forth.  No actual
// concurrency, just threads and synchronization
// and foreign code on multiple pthreads.

// Translated from go1.27.5 misc/cgo/gmp/fib.go
module main

import "." as big
import runtime

function fibber(c: Channel<&big::Int>, out: Channel<string>, n: int64) {
    runtime::lock_os_thread()
    let i = big::new_int(n)
    if n == 0 {
        c.send(i)
    }
    loop {
        let j = c.receive()
        out.send(j.string())
        i.add(i, j)
        c.send(i)
    }
}

function main() {
    let c = Channel<&big::Int>::new()
    let out = Channel<string>::new()
    concurrently { fibber(c, out, 0) }
    concurrently { fibber(c, out, 1) }
    {
        let mutable i = 0
        while i < 200 {
            println(out.receive())
            i += 1
        }
    }
}
