// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/bug369.dir/main.x
module main

import flag
import os
import runtime
import testing
import "./fast" as fast
import "./slow" as slow

let buf = ([byte])::with_length(1048576)

export function benchmark_fast_non_ascii(b: &testing::B) {
    {
        let mutable i = 0
        while i < b.n {
            fast::non_ascii(buf, 0)
            i += 1
        }
    }
}

export function benchmark_slow_non_ascii(b: &testing::B) {
    {
        let mutable i = 0
        while i < b.n {
            slow::non_ascii(buf, 0)
            i += 1
        }
    }
}

function main() {
    testing::init()
    os::args = [os::args[0], "-test.benchtime=100ms"]
    flag::parse()
    let rslow = testing::benchmark(benchmark_slow_non_ascii)
    let rfast = testing::benchmark(benchmark_fast_non_ascii)
    let tslow = rslow.ns_per_op()
    let tfast = rfast.ns_per_op()
    let speedup = (tslow as float) / (tfast as float)
    let mutable want = 1.8
    if runtime::GOARCH == "arm" {
        want = 1.3
    }
    if speedup < want {
    }
}
