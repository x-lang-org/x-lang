// run
// Copyright 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Check that deferring a nil function causes a proper
// panic when the deferred function is invoked (not
// when the function is deferred).
// See Issue #8047 and #34926.

// X 0.0.1 — test/defernil.x
module main

let x = 0

function main() {
    defer function() {
        let err = recover()
        if err == nil {
            panic("did not panic")
        }
        if x != 1 {
            panic("FAIL")
        }
    }()
    f()
}

function f() {
    let nilf: () -> unit = nil
    defer nilf()
    x = 1
}
