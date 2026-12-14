// compile
// Copyright 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue33438.x
module p

struct HasPtrs {
    x: [&integer; 2],
}

function main() {
    let mutable x: &HasPtrs = nil
    let y: &HasPtrs = nil
    *x = *y
}
