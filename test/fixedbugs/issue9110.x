// run
// Copyright 2014 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Scenario that used to leak arbitrarily many SudoG structs.
// See golang.org/issue/9110.

// X 0.0.1 — test/fixedbugs/issue9110.x
module main

import runtime
import runtime.debug
import sync
import time

function main() {
    runtime::gomaxprocs(1)
    debug::set_gc_percent(1000000)
    let stats = runtime::MemStats {}
    let mutable stats1 = runtime::MemStats {}
    let mutable stats2 = runtime::MemStats {}
    let mutable release = function() {
    }
    {
        let mutable i = 0
        while i < 20 {
            if i == 10 {
                runtime::read_mem_stats(&stats1)
            }
            let c = Channel<integer>::new()
            {
                let mutable i = 0
                while i < 10 {
                    concurrently { function() {
                        wait race {
                            c.receive() => {
                            }
                            c.receive() => {
                            }
                            c.receive() => {
                            }
                        }
                    }() }
                    i += 1
                }
            }
            time::sleep(1 * time::MILLISECOND)
            release()
            c.close()
            time::sleep(1 * time::MILLISECOND)
            let mutable cond1 = sync::Cond {}
            let mutable mu1 = sync::Mutex {}
            cond1.l = &mu1
            concurrently { function() {
                mu1.lock()
                cond1.wait()
                mu1.unlock()
            }() }
            time::sleep(1 * time::MILLISECOND)
            let mutable cond2 = sync::Cond {}
            let mutable mu2 = sync::Mutex {}
            cond2.l = &mu2
            concurrently { function() {
                mu2.lock()
                cond2.wait()
                mu2.unlock()
            }() }
            time::sleep(1 * time::MILLISECOND)
            cond1.broadcast()
            time::sleep(1 * time::MILLISECOND)
            runtime::gc()
            release = function() {
                cond2.broadcast()
                time::sleep(1 * time::MILLISECOND)
            }
            i += 1
        }
    }
    runtime::gc()
    runtime::read_mem_stats(&stats2)
    if (stats2.heap_objects as integer) - (stats1.heap_objects as integer) > 20 {
        print("BUG: object leak: ", stats.heap_objects, " -> ", stats1.heap_objects, " -> ", stats2.heap_objects, "\n")
    }
}
