// run
// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue57823.x
module main

import runtime
import unsafe

//x:noinline
function g(x: &byte) -> &byte {
    return x
}

function main() {
    slice()
    str("AAAAAAAA", "BBBBBBBBB")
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

function slice() {
    let mutable s = ([byte])::with_length(100)
    s[0] = 1
    let one = unsafe::slice_data(s)
    let done = Channel<struct {}>::new()
    runtime::set_finalizer(one, function(_: &byte) {
        done.close()
    })
    let h = g(one)
    if wait(done) {
        panic("GC'd early")
    }
    if *h != 1 {
        panic("lost one")
    }
    if not wait(done) {
        panic("never GC'd")
    }
}

let str_done = Channel<struct {}>::new()

//x:noinline
function str(x: string, y: string) {
    let s = x + y
    let p = unsafe::string_data(s)
    runtime::set_finalizer(p, function(_: &byte) {
        str_done.close()
    })
    if wait(str_done) {
        panic("GC'd early")
    }
    if *p != 'A' {
        panic("lost p")
    }
    if not wait(str_done) {
        panic("never GC'd")
    }
}
