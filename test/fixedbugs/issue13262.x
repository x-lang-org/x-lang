// compile
// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Issue 13262: cmd/compile: bogus "fallthrough
// statement out of place" error

// X 0.0.1 — test/fixedbugs/issue13262.x
module p

function f() -> integer {
    let a: integer = 0
    when a is {
        0 => {
            return function() -> integer {
                return 1
            }()
        }
        _ => {
        }
    }
    return 0
}
