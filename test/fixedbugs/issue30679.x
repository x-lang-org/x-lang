// compile
// Copyright 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue30679.x
module main

function main() {
    let mutable f: float = 0.0
    let mutable p: &float = nil
    let q: &float = nil
    p = &f
    if *q > 0 {
        p = q
    }
    _ = *p
}
