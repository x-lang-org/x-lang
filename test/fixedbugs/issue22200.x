// errorcheck
// Copyright 2017 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue22200.x
module p

function f1(x: &[byte; 1 << 30 - 1e6]) -> byte {
    let mutable sum = 0 as byte
    for b in *x {
        sum += b
    }
    return sum
}

function f2(x: &[byte; 1 << 30 + 1e6]) -> byte {
    let mutable sum = 0 as byte
    for b in *x {
        sum += b
    }
    return sum
}
