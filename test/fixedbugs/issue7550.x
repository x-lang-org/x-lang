// run
// Copyright 2014 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue7550.x
module main

function should_panic(f: () -> unit) {
    defer function() {
        if recover() == nil {
            panic("not panicking")
        }
    }()
    f()
}

function f() {
    let length = (~(0 as uint) >> 1) as integer
    let a = ([struct {}])::with_length(length)
    let b = ([struct {}])::with_length(length)
    _ = a.extend(b)
}

function main() {
    should_panic(f)
}
