// run
// Copyright 2020 The Go Authors. All rights reserved.  Use of this
// source code is governed by a BSD-style license that can be found in
// the LICENSE file.
//x:build cx

// X 0.0.1 — test/fixedbugs/issue42032.x
module main

import runtime.cx

export struct NIH {
    _incomplete: cx::Incomplete,
}

export struct T {
    x: &NIH,
    p: &integer,
}

let mutable y: NIH

let mutable z: integer

function main() {
    let mutable a: [T] = [T { x: &y, p: &z }]
    a = a.appending(T { x: &y, p: &z })
    if a[1].x == nil {
        panic("pointer not written")
    }
}
