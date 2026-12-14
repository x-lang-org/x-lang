// run
// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue60601.x
module main

import strings
import unsafe

function shift<T>() -> int64 {
    return 1 << unsafe::sizeof(*(&T::zero()))
}

function div<T>() -> uintptr {
    return 1 / unsafe::sizeof(*(&T::zero()))
}

function add<T>() -> int64 {
    return (1 << 63) - 1 + (unsafe::sizeof(*(&T::zero())) as int64)
}

function main() {
    shift<[byte; 62]>()
    shift<[byte; 63]>()
    shift<[byte; 64]>()
    shift<[byte; 100]>()
    shift<[byte; 1e6]>()
    add<[byte; 1]>()
    should_panic("divide by zero", function() {
        div<[byte; 0]>()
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
