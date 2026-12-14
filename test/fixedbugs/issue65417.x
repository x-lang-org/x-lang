// run
// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue65417.x
module main

import strings
import unsafe

function main() {
    should_panic("runtime error: index out of range", function() {
        f(0)
    })
    should_panic("runtime error: index out of range", function() {
        g(0)
    })
}

function f<T: byte>(t: T) {
    const STR = "a"
    _ = STR[unsafe::sizeof(t)]
}

function g<T: byte>(t: T) {
    const STR = "a"
    _ = STR[unsafe::sizeof(t) + 0]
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
