// run
// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue72860.x
module main

//x:noinline
function f(p: &integer, b: boolean) -> integer {
    let valid = *p >= 0
    if not b or not valid {
        return 5
    }
    return 6
}

function main() {
    defer function() {
        {
            let e = recover()
            if e == nil {
                println("should have panicked")
            }
        }
    }()
    f(nil, false)
}
