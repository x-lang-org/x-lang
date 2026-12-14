// run
// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue74379.x
module main

import errors
import fmt
import os

function crash_on_err(err: Error) -> boolean {
    if err != nil {
        panic(err)
    }
    return false
}

function main() {
    defer function() {
        if recover() == nil {
            fmt::println("failed to have expected panic")
            os::exit(1)
        }
    }()
    fmt::println(crash_on_err(errors::new("test error")))
}
