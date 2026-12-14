// run
// Copyright 2020 The Go Authors. All rights reserved.  Use of this
// source code is governed by a BSD-style license that can be found in
// the LICENSE file.
//x:build cgo

// X 0.0.1 — test/fixedbugs/issue42076.x
module main

import reflect
import runtime.cgo

export struct NIH {
    _incomplete: cgo::Incomplete,
}

let mutable x: NIH

let mutable y: NIH

function main() {
    if reflect::deep_equal(&x, &y) != true {
        panic("should report true")
    }
}
