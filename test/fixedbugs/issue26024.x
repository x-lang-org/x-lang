// compile
// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue26024.x
module r

// f compiles into code where no stores remain in the two successors
// of a write barrier block; i.e., they are empty. Pre-fix, this
// results in an unexpected input to markUnsafePoints, that expects to
// see a pair of non-empty plain blocks.
function f() {
    let mutable i: integer = 0
    let mutable s: string = ""
    while s.length() < s.length() {
        i += 1
        s = "a"
    }
    let mutable b: boolean = false
    let mutable sa: [string] = nil
    loop {
        sa = [""]
        while b or i == 0 {
        }
        b = not b
        _ = sa
    }
}
