// run
// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue24763.x
module main

function main() {
    let s: uint = 0
    let x = ((1 << s) + (1 << s)) as any
    if assert_as<integer>(x) != 2 {
        panic("x not int or not 2")
    }
    let mutable y: any = nil
    y = (1 << s) + 1
    if assert_as<integer>(y) != 2 {
        panic("y not int or not 2")
    }
}
