// run
// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue73916.x
module main

function call_recover() {
    if recover() != nil {
        println("recovered")
    }
}

export function f(_: integer) {
    call_recover()
}

function main() {
    must_panic(function() {
        defer f(1)
        panic("XXX")
    })
}

function must_panic(f: () -> unit) {
    defer function() {
        let r = recover()
        if r == nil {
            panic("didn't panic")
        }
    }()
    f()
}
