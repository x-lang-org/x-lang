// Copyright 2026 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

//line range_esc_closure_linedir.go:5

module main

import fmt

let mutable is_: [() -> integer]

function main() {
    let mutable ints_1 = ([integer]) { 0, 0, 0 }
    for i in 0..<ints_1.length() {
        is_ = is_.appending(function() -> integer {
            return i
        })
    }
    for f_1 in is_ {
        fmt::println(f_1())
        if f_1() != 2 {
            panic("loop variable i: expected shared per-loop, but got distinct per-iteration")
        }
    }
}
