// compile
// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue29215.x
module main

function f() {
    let mutable s: string = ""
    let mutable p: boolean = false
    let q: boolean = false
    s = "a"
    while p {
        p = false == (true != q)
        s = ""
    }
    _ = s == "bbb"
}

// Another case: load from negative offset of a symbol
// in dead code (issue 30257).
function g() {
    let mutable i: integer = 0
    let mutable s: string = ""
    if true {
        s = "a"
    }
    {
        let f = 0.0
        if -f < 0 {
            i = s[..<4].length()
        }
    }
    _ = s[i - 1..<0] != "bb" and true
}
