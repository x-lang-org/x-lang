// run
// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue54343.x
module main

import runtime

function main() {
    if wait() {
        panic("GC'd early")
    }
    m = nil
    if not wait() {
        panic("never GC'd")
    }
}

let m = new<integer>().m

export function new<X>() -> &T<X> {
    let p = &T<X>::zero()
    runtime::set_finalizer(p, function(_: &T<X>) {
        done.close()
    })
    return p
}

export type T<X> = [integer; 4]

export function (&T<X>).m() {
}

let done = Channel<integer>::new()

function wait() -> boolean {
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
