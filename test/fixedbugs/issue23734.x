// run
// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue23734.x
module main

function main() {
    let m = ({any: integer})::new()
    let k: [integer] = []
    must_panic(function() {
        _ = m[k]
    })
    must_panic(function() {
        (_, _) = m[k]
    })
    must_panic(function() {
        m.remove(k)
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
