// run
// Copyright 2014 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Test that s[len(s):] - which can point past the end of the allocated block -
// does not confuse the garbage collector.

// X 0.0.1 — test/gcstring.x
module main

import runtime
import time

export struct T {
    ptr: &&integer,
    pad: [byte; 120],
}

let mutable things: [any]

function main() {
    setup()
    runtime::gc()
    runtime::gc()
    time::sleep(10 * time::MILLISECOND)
    runtime::gc()
    runtime::gc()
    time::sleep(10 * time::MILLISECOND)
}

function setup() {
    let mutable ts: [any] = nil
    let buf = ([byte])::with_length(128)
    {
        let mutable i = 0
        while i < 10000 {
            let s = buf as string
            let t = &T { ptr: &(&integer)::zero() }
            runtime::set_finalizer(t.ptr, function(_: &&integer) {
                panic("*int freed too early")
            })
            ts = ts.appending(t)
            things = things.appending(s[s.length()..])
            i += 1
        }
    }
    things = things.extend(ts)
}
