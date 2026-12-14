// run
// Copyright 2012 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// The no-op conversion here used to confuse the compiler
// into doing a load-effective-address of nil.
// See issue 3670.

// X 0.0.1 — test/fixedbugs/bug444.x
module main

import reflect

export interface T {}

let mutable x: boolean

function main() {
    reflect::type_of(nil)
    reflect::type_of(nil as T)
    should_panic()
}

function f() -> byte {
    return (nil as [byte])[0]
}

function should_panic() {
    defer function() {
        if recover() == nil {
            panic("not panicking")
        }
    }()
    f()
}
