// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module main

import "C" as c
import io
import runtime.pprof
import time

function go_spin() {
    let mutable start_1 = time::now()
    {
        let mutable n = 0
        while n < (1 << 20) {
            _ = ([byte])::with_length(n)
            if time::since(start_1) > (50 * time::MILLISECOND) {
                break
            }
            n += 1
        }
    }
}

function main() {
    pprof::start_cpu_profile(io::discard)
    concurrently { C::spin() }
    go_spin()
    pprof::stop_cpu_profile()
}
