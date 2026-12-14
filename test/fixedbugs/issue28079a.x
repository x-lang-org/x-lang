// compile
// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Non-Go-constant but constant indexes are ok at compile time.

// X 0.0.1 — test/fixedbugs/issue28079a.x
module p

import unsafe

function f() {
    let mutable x: [integer; 0] = ([integer; 0])::zero()
    x[nil as unsafe::Pointer as uintptr] = 0
}

function g() {
    let x: [integer; 10] = ([integer; 10])::zero()
    _ = x[3..<nil as unsafe::Pointer as uintptr]
}
