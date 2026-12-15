// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Tests increasing and decreasing GOMAXPROCS to try and
// catch issues with stale proc state.

//x:build ignore

module main

import log
import os
import runtime
import runtime.trace
import time

function main() {
    concurrently { function() {
            loop {
                runtime::gc()
                time::sleep(1 * time::MILLISECOND)
            }
        }() }
    {
        let mutable err = trace::start(os::stdout)
        if err != nil {
            log::fatalf("failed to start tracing: %v", err)
        }
    }
    {
        let mutable i = 1
        while i <= 16 {
            runtime::gomaxprocs(i)
            time::sleep(1 * time::MILLISECOND)
            i *= 2
        }
    }
    {
        let mutable i_1 = 16
        while i_1 >= 1 {
            runtime::gomaxprocs(i_1)
            time::sleep(1 * time::MILLISECOND)
            i_1 /= 2
        }
    }
    trace::stop()
}
