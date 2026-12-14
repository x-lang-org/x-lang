// run
// Copyright 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Make sure the runtime can scan args of an unstarted goroutine
// which starts with a reflect-generated function.

// X 0.0.1 — test/fixedbugs/issue25897b.x
module main

import reflect
import runtime

export const N = 100

export struct T {}

export function (t: &T).foo(c: Channel<boolean>) {
    c.send(true)
}

function main() {
    let t = &T {}
    runtime::gomaxprocs(1)
    let c = Channel<boolean>::new(N)
    {
        let mutable i = 0
        while i < N {
            let f = assert_as<(Channel<boolean>) -> unit>(reflect::value_of(t).method_by_name("Foo").interface())
            concurrently { f(c) }
            i += 1
        }
    }
    runtime::gc()
    {
        let mutable i = 0
        while i < N {
            c.receive()
            i += 1
        }
    }
}
