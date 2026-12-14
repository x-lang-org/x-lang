// run
// Copyright 2013 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Test that defers do not prevent garbage collection.

// X 0.0.1 — test/deferfin.x
module main

import runtime
import sync
import sync.atomic
import time

let mutable sink: () -> unit

function main() {
    if runtime::COMPILER == "gccgo" {
        return
    }
    let n = 10
    let mutable count = n as int32
    let mutable wg = sync::WaitGroup {}
    wg.add(n)
    {
        let mutable i = 0
        while i < n {
            concurrently { function() {
                defer wg.done()
                let v = &string::zero()
                let f = function() {
                    if *v != "" {
                        panic("oops")
                    }
                }
                if *v != "" {
                    sink = f
                }
                runtime::set_finalizer(v, function(p: &string) {
                    atomic::add_int32(&count, -1)
                })
                defer f()
            }() }
            i += 1
        }
    }
    wg.wait()
    {
        let mutable i = 0
        while i < 3 {
            time::sleep(10 * time::MILLISECOND)
            runtime::gc()
            i += 1
        }
    }
    if count != 0 {
        println(count, "out of", n, "finalizer are not called")
        panic("not all finalizers are called")
    }
}
