// run
// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Test that type assertion panics mention the real interface type,
// not their shape type.

// X 0.0.1 — test/typeparam/mdempsky/16.x
module main

import fmt
import runtime
import strings

function main() {
    {
        let have = f<T>()
        if not strings::contains(have, "interface { T() main.T }") {
            fmt::printf("FAIL: unexpected panic message: %q\n", have)
        }
    }
}

export type T = integer

export function f<T>() -> string {
    let mutable res: string = ""
    defer function() {
        res = (assert_as<runtime::ErrorValue>(recover())).error()
    }()
    _ = assert_as<T>(nil as interface { function t() -> T })
    return res
}
