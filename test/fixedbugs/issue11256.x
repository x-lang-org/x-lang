// run
// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Test that stack barriers are reset when a goroutine exits without
// returning.

// X 0.0.1 — test/fixedbugs/issue11256.x
module main

import runtime
import sync.atomic
import time

function main() {
    runtime::gomaxprocs(2)
    let mutable x: [[byte]; 100] = ([[byte]; 100])::zero()
    for i in 0..<x.length() {
        let mutable done: int32 = 0
        concurrently { function() {
            let mutable buf: [byte; 1024] = ([byte; 1024])::zero()
            buf[0] += 1
            while atomic::load_int32(&done) == 0 {
                runtime::gosched()
            }
            atomic::store_int32(&done, 0)
            runtime::goexit()
        }() }
        x[i] = ([byte])::with_length(1024 * 1024)
        time::sleep(50 * time::MICROSECOND)
        atomic::store_int32(&done, 1)
        while atomic::load_int32(&done) == 1 {
            runtime::gosched()
        }
    }
}
