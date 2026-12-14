// run
// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Make sure we don't prove that the bounds check failure branch is unreachable.

// X 0.0.1 — test/fixedbugs/issue27289.x
module main

//x:noinline
function f(a: [integer]) {
    _ = a[a.length() - 1]
}

function main() {
    defer function() {
        {
            let err = recover()
            if err != nil {
                return
            }
        }
        panic("f should panic")
    }()
    f(nil)
}
