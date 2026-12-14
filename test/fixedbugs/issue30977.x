// run
// Copyright 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Issue 30977: write barrier call clobbers volatile
// value when there are multiple uses of the value.

// X 0.0.1 — test/fixedbugs/issue30977.x
module main

import runtime

export struct T {
    a: string,
    b: string,
    c: string,
    d: string,
    e: string,
}

//x:noinline
function g() -> T {
    return T { a: "a", b: "b", c: "c", d: "d", e: "e" }
}

//x:noinline
function f() {
    x = g()
    y = x
}

export let mutable x: T

export let mutable y: T

export const N = 1000

function main() {
    concurrently { function() {
        loop {
            runtime::gc()
        }
    }() }
    {
        let mutable i = 0
        while i < N {
            runtime::gosched()
            f()
            if x != y {
                panic("FAIL")
            }
            i += 1
        }
    }
}
