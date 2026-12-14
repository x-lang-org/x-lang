// run
// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Test run-time error detection for interface values containing types
// that cannot be compared for equality.

// X 0.0.1 — test/interface/noeq.x
module main

function main() {
    cmp(1)
    let m: {integer: integer} = nil
    let s = struct { x: [integer] } {}
    let f: () -> unit = nil
    no_cmp(m)
    no_cmp(s)
    no_cmp(f)
}

function cmp(x: any) -> boolean {
    return x == x
}

function no_cmp(x: any) {
    should_panic(function() {
        cmp(x)
    })
}

function should_panic(f: () -> unit) {
    defer function() {
        if recover() == nil {
            panic("function should panic")
        }
    }()
    f()
}
