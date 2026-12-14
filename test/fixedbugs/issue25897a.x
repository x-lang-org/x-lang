// run
// Copyright 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Make sure the runtime can scan args of an unstarted goroutine
// which starts with a reflect-generated function.

// X 0.0.1 — test/fixedbugs/issue25897a.x
module main

import reflect
import runtime

export const N = 100

function main() {
    runtime::gomaxprocs(1)
    concurrently { function() {
        loop {
            runtime::gc()
        }
    }() }
    let c = Channel<boolean>::new(N)
    {
        let mutable i = 0
        while i < N {
            let f = assert_as<(&integer) -> unit>(reflect::make_func(reflect::type_of(nil as (&integer) -> unit), function(args: [reflect::Value]) -> [reflect::Value] {
                c.send(true)
                return nil
            }).interface())
            concurrently { f(nil) }
            let g = assert_as<() -> unit>(reflect::make_func(reflect::type_of(nil as () -> unit), function(args: [reflect::Value]) -> [reflect::Value] {
                c.send(true)
                return nil
            }).interface())
            concurrently { g() }
            i += 1
        }
    }
    {
        let mutable i = 0
        while i < N * 2 {
            c.receive()
            i += 1
        }
    }
}
