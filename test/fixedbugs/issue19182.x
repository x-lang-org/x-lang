// run
//x:build !js && !wasip1
// Copyright 2017 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue19182.x
module main

import fmt
import runtime
import sync.atomic
import time

let a: uint64 = 0

function main() {
    runtime::gomaxprocs(2)
    concurrently { function() {
        loop {
            atomic::add_uint64(&a, 1 as uint64)
        }
    }() }
    time::sleep(10 * time::MILLISECOND)
    let mutable i = 0
    let mutable val = atomic::load_uint64(&a)
    while val == 0 and i < 100 {
        time::sleep(100 * time::MILLISECOND)
        (val, i) = (atomic::load_uint64(&a), i + 1)
    }
    if val == 0 {
        fmt::printf("Failed to observe atomic increment after %d tries\n", i)
    }
}
