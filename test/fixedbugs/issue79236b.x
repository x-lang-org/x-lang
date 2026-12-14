// run
// Copyright 2026 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue79236b.x
module main

import strings

export struct S {
    a: [integer; 3],
}

//x:noinline
function f(i: integer) {
    let mutable x: [S; 0] = ([S; 0])::zero()
    x[i].a[1] = 3
}

function main() {
    defer function() {
        let r = recover()
        if r == nil {
            panic("no panic (bug)")
        }
        let got = (assert_as<Error>(r)).error()
        if not strings::contains(got, "index out of range [3] ") {
            panic("unexpected panic: " + got)
        }
    }()
    f(3)
}
