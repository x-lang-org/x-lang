// compile
// Copyright 2012 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Gccgo used to incorrectly give an error when compiling this.

// X 0.0.1 — test/fixedbugs/bug438.x
module p

export function f() -> integer {
    let mutable i: integer = 0
    {
        let mutable first = true
        while first {
            i += 1
            first = false
        }
    }
    return i
}
