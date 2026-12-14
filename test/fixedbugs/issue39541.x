// run
// Copyright 2020 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue39541.x
module main

import reflect

function sub(args: [reflect::Value]) -> [reflect::Value] {
    struct A {
        s: integer,
        t: integer,
    }
    return [reflect::value_of(A { s: 1, t: 2 })]
}

function main() {
    let f = assert_as<() -> any>(reflect::make_func(reflect::type_of(nil as () -> any), sub).interface())
    let c = Channel<boolean>::new(100)
    {
        let mutable i = 0
        while i < 100 {
            concurrently { function() {
                {
                    let mutable j = 0
                    while j < 10000 {
                        f()
                        j += 1
                    }
                }
                c.send(true)
            }() }
            i += 1
        }
    }
    {
        let mutable i = 0
        while i < 100 {
            c.receive()
            i += 1
        }
    }
}
