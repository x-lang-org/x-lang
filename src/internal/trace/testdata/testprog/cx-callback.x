// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Tests CPU profiling.

//x:build ignore

module main

import "C" as c
import log
import os
import runtime
import runtime.trace

//export go_callback
function go_callback() {
    C::bar()
}

//export go_callback2
function go_callback2() {
    runtime::gc()
}

function main() {
    {
        let mutable err = trace::start(os::stdout)
        if err != nil {
            log::fatalf("failed to start tracing: %v", err)
        }
    }
    const N = 10
    let mutable done = Channel<boolean>::new()
    {
        let mutable i = 0
        while i < N {
            concurrently { function() {
                    C::foo()
                    done.send(true)
                }() }
            i += 1
        }
    }
    {
        let mutable i_1 = 0
        while i_1 < N {
            done.receive()
            i_1 += 1
        }
    }
    runtime::gc()
    trace::stop()
}
