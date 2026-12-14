// run
// Copyright 2013 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue5493.x
module main

import runtime
import sync
import sync.atomic
import time

export const N = 10

let mutable count: int64

function run() -> Error {
    let mutable f1 = function() {
    }
    let f2 = function() {
        function() {
            f1()
        }()
    }
    runtime::set_finalizer(&f1, function(f: &() -> unit) {
        atomic::add_int64(&count, -1)
    })
    concurrently { f2() }
    return nil
}

function main() {
    if runtime::COMPILER == "gccgo" {
        return
    }
    count = N
    let mutable wg = sync::WaitGroup {}
    wg.add(N)
    {
        let mutable i = 0
        while i < N {
            concurrently { function() {
                run()
                wg.done()
            }() }
            i += 1
        }
    }
    wg.wait()
    {
        let mutable i = 0
        while i < 2 * N {
            time::sleep(10 * time::MILLISECOND)
            runtime::gc()
            i += 1
        }
    }
    if count != 0 {
        println(count, "out of", N, "finalizer are not called")
        panic("not all finalizers are called")
    }
}
