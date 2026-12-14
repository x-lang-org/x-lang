// run
// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue46725.x
module main

import runtime

export type T = [integer; 4]

//x:noinline
function g(x: [&T]) -> ([&T], [&T]) {
    return (x, x)
}

function main() {
    const JENNY = 8675309
    let s = ([&T; 10]) { (&T) { JENNY } }
    let done = Channel<struct {}>::new()
    runtime::set_finalizer(s[0], function(p: &T) {
        done.close()
    })
    let (h, _) = g(s[..])
    if wait(done) {
        panic("GC'd early")
    }
    if assert_as<[&T]>(h)[0][0] != JENNY {
        panic("lost Jenny's number")
    }
    if not wait(done) {
        panic("never GC'd")
    }
}

function wait(done: Channel<struct {}>) -> boolean {
    {
        let mutable i = 0
        while i < 10 {
            runtime::gc()
            wait race {
                done.receive() => {
                    return true
                }
                _ => {
                }
            }
            i += 1
        }
    }
    return false
}
