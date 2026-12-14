// run
// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue8613.x
module main

let mutable out: integer

let mutable zero: integer

function main() {
    want_panic("test1", function() {
        out = 1 / zero
    })
    want_panic("test2", function() {
        _ = 1 / zero
    })
    want_panic("test3", function() {
        let v = 0
        _ = 1 / v
    })
    want_panic("test4", function() {
        divby(0)
    })
}

function want_panic(test: string, fn: () -> unit) {
    defer function() {
        {
            let e = recover()
            if e == nil {
                panic(test + ": expected panic")
            }
        }
    }()
    fn()
}

//x:noinline
function divby(v: integer) {
    _ = 1 / v
}
