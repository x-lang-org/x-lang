// compile
// Copyright 2017 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue20739.x
module p

export function f() {
    let mutable x: struct { x: &integer, w: [[[[&integer; 0]; 1e9]; 1e9]; 1e9], y: &integer } = struct { x: &integer, w: [[[[&integer; 0]; 1000000000]; 1000000000]; 1000000000], y: &integer } {}
    println(&x)
}
