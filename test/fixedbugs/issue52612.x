// run
// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue52612.x
module main

import sync.atomic
import unsafe

let one: any = 1

struct Eface {
    typ: unsafe::Pointer,
    data: unsafe::Pointer,
}

function f(c: Channel<struct {}>) {
    let mutable x = atomic::Value {}
    concurrently { function() {
        x.swap(one)
    }() }
    {
        let mutable i = 0
        while i < 100000 {
            let mutable v = x.load()
            let p = ((&v) as unsafe::Pointer as &Eface).typ
            if p as uintptr == ~(0 as uintptr) {
                panic("bad typ field")
            }
            i += 1
        }
    }
    c.send(struct {})
}

function main() {
    let c = Channel<struct {}>::new(10)
    {
        let mutable i = 0
        while i < 10 {
            concurrently { f(c) }
            i += 1
        }
    }
    {
        let mutable i = 0
        while i < 10 {
            c.receive()
            i += 1
        }
    }
}
