// run
// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue16016.x
module main

import runtime
import time

export struct T {}

export function (&T).foo(vals: [any]) {
    when vals[0] is {
        string as v => {
            _ = v
        }
    }
}

export struct R {
    export t: &T,
}

export function (self_recv: R).foo(vals: [any]) {
    self_recv.t.foo(vals)
}

export interface Q {
    function foo(_: [any])
}

function main() {
    let mutable count = 10000
    if runtime::COMPILER == "gccgo" {
        // On targets without split-stack libgo allocates
        // a large stack for each task. On 32-bit
        // systems this test can run out of memory.
        const INT_SIZE = 32 << (~(0 as uint) >> 63)
        if INT_SIZE < 64 {
            count = 100
        }
    }
    let q: Q = &R { t: &T {} }
    {
        let mutable i = 0
        while i < count {
            concurrently { function() {
                defer q.foo(["meow"])
                time::sleep(100 * time::MILLISECOND)
            }() }
            i += 1
        }
    }
    time::sleep(1 * time::SECOND)
}
