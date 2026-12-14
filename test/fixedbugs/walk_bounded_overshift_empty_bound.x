// run
// Copyright 2026 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/walk_bounded_overshift_empty_bound.x
module main

import strings

//x:noinline
function f(i: uint8) -> byte {
    return ""[i >> 9]
}

function main() {
    defer function() {
        let r = recover()
        if r == nil {
            panic("missing bounds panic")
        }
        {
            let got = (assert_as<Error>(r)).error()
            if not strings::contains(got, "index out of range") {
                panic(got)
            }
        }
    }()
    _ = f(7)
}
