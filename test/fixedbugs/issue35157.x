// compile
// Copyright 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue35157.x
module p

function f() {
    let mutable i: integer = 0
    let b: &boolean = nil
    let s0: string = ""
    let mutable s1: string = ""
    let mutable s2: string = ""
    if *b {
        s2 = s2[..<1]
        i = 1
    }
    s1 = s1[i..<-i + i] + s1[-i + i..<i + 2]
    s1 = s0[i..<-i]
}
