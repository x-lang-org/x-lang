// run
// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue74379b.x
module main

import errors
import fmt
import os

function crash_on_err(err: Error) -> integer {
    if err != nil {
        panic(err)
    }
    return 10
}

function main() {
    defer function() {
        if recover() == nil {
            fmt::println("failed to have expected panic")
            os::exit(1)
        }
    }()
    let s = ([integer])::with_length(crash_on_err(errors::new("test error")))
    println("unreachable: len(s) =", s.length())
}
