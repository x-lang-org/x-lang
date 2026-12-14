// run fake-arg-to-force-use-of-go-run
// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build cgo

// X 0.0.1 — test/fixedbugs/issue47227.x
module main

import "C" as c

function main() {
    let mutable x: c::Int = any::zero()
    function() {
        defer c::f(&x)
    }()
    if x != 0x12345678 {
        panic("FAIL")
    }
}
