// compile
// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Make sure CSE of multi-output opcodes works correctly
// with select0/1 operations.

// X 0.0.1 — test/fixedbugs/issue16741.x
module main

function div(d: int64, r: int64) -> int64 {
    {
        let m = d % r
        if m > 0 {
            return d / r + 1
        }
    }
    return d / r
}
