// run
// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue74379c.x
module main

import errors
import fmt
import os

export struct S {
    a: integer,
    b: integer,
}

function crash_on_err1(err: Error) -> S {
    if err != nil {
        panic(err)
    }
    return S {}
}

function f1() {
    defer function() {
        if recover() == nil {
            fmt::println("failed to have expected panic")
            os::exit(1)
        }
    }()
    fmt::println(crash_on_err1(errors::new("test error")))
}

function crash_on_err2(err: Error) -> S {
    if err != nil {
        panic(err)
    }
    return S { a: 1, b: 2 }
}

function f2() {
    defer function() {
        if recover() == nil {
            fmt::println("failed to have expected panic")
            os::exit(1)
        }
    }()
    fmt::println(crash_on_err2(errors::new("test error")))
}

function main() {
    f1()
    f2()
}
