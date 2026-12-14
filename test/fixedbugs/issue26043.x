// compile
// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// This program results in a loop inferred to increment
// j by 0, causing bounds check elimination to attempt
// something%0, which panics (in the bug).

// X 0.0.1 — test/fixedbugs/issue26043.x
module q

function f() {
    let mutable s1: string = ""
    let mutable b: boolean = false
    if b {
        b = not b
        s1 += "a"
    }
    let s2: string = ""
    let mutable i: integer = 0
    let mutable j: integer = 0
    if s1 <= "" or s2 >= "" {
        j = s1[..<6].length()
    } else {
        i = "b".length()
    }
    while j < 0 {
        j += i
    }
}
