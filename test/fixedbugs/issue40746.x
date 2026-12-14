// compile
// Copyright 2020 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue40746.x
module p

function f(mutable x: byte, b: boolean) -> byte {
    let mutable c: byte = 0
    if b {
        c = 1
    }
    if c as int8 < 0 {
        x += 1
    }
    return x
}
