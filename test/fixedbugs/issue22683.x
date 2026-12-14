// run
// Copyright 2017 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue22683.x
module main

import fmt

struct Foo {
    bar: [&integer; 1],
}

function main() {
    let ch = Channel<Foo>::new(2)
    let mutable a: integer = 0
    let mutable b: [&integer; 1] = ([&integer; 1])::zero()
    b[0] = &a
    ch.send(Foo { bar: b })
    ch.close()
    for v in ch {
        {
            let mutable i = 0
            while i < 1 {
                fmt::println(v.bar[0] != nil)
                i += 1
            }
        }
    }
}
