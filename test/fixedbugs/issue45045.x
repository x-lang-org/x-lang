// run
// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue45045.x
module main

import reflect
import runtime
import unsafe

function k(c: Channel<string>, val: string) -> string {
    let mutable b = ([byte])::with_length(1000)
    runtime::set_finalizer(&b[0], function(_: &byte) {
        c.send(val)
    })
    let mutable s: string = ""
    let mutable h = (&s) as unsafe::Pointer as &reflect::StringHeader
    h.data = (&b[0]) as unsafe::Pointer as uintptr
    h.len = b.length()
    return s
}

function main() {
    {
        let c = Channel<string>::new(2)
        let mutable m = ({string: integer})::new()
        m[k(c, "first")] = 0
        m[k(c, "second")] = 0
        runtime::gc()
        {
            let s = c.receive()
            if s != "first" {
                panic("map[string], second key did not retain.")
            }
        }
        runtime::keep_alive(m)
    }
    {
        let c = Channel<string>::new(2)
        let mutable m = ({[string; 2]: integer})::new()
        m[([string; 2]) { k(c, "first") }] = 0
        m[([string; 2]) { k(c, "second") }] = 0
        runtime::gc()
        {
            let s = c.receive()
            if s != "first" {
                panic("map[[2]string], second key did not retain.")
            }
        }
        runtime::keep_alive(m)
    }
}
