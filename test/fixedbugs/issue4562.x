// run
// Copyright 2012 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue4562.x
module main

import fmt
import runtime
import strings

export struct T {
    val: integer,
}

function main() {
    defer expect_error(22)
    let p_t: &T = nil
    when p_t.val is {
        0 => {
            fmt::println("0")
        }
        1 => {
            fmt::println("1")
        }
        2 => {
            fmt::println("2")
        }
    }
    fmt::println("finished")
}

function expect_error(expect_line: integer) {
    if recover() == nil {
        panic("did not crash")
    }
    {
        let mutable i = 1
        loop {
            let (_, file, line, ok) = runtime::caller(i)
            if not ok {
                panic("cannot find issue4562.go on stack")
            }
            if strings::has_suffix(file, "issue4562.go") {
                if line != expect_line {
                    panic(fmt::sprintf("crashed at line %d, wanted line %d", line, expect_line))
                }
                break
            }
            i += 1
        }
    }
}
