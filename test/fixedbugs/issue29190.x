// run
// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue29190.x
module main

import strings

export struct T {}

const MAX_INT = (~(0 as uint) >> 1) as integer

function main() {
    let mutable s = ([T])::with_length(MAX_INT)
    should_panic("len out of range", function() {
        s = s.appending(T {})
    })
    let one_elem = ([T])::with_length(1)
    should_panic("len out of range", function() {
        s = s.extend(one_elem)
    })
}

function should_panic(str: string, f: () -> unit) {
    defer function() {
        let err = recover()
        if err == nil {
            panic("did not panic")
        }
        let s = (assert_as<Error>(err)).error()
        if not strings::contains(s, str) {
            panic("got panic " + s + ", want " + str)
        }
    }()
    f()
}
