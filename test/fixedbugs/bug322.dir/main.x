// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/bug322.dir/main.x
module main

import "./lib"

export interface I {
    function m()
}

export interface PI {
    function pm()
}

function main() {
    let mutable t: lib::T = any::zero()
    t.m()
    t.pm()
    let pt = &t
    pt.m()
    pt.pm()
    let i2: I = pt
    i2.m()
    let pi2: PI = pt
    pi2.pm()
}
