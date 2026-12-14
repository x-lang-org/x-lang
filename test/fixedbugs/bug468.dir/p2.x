// Copyright 2012 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/bug468.dir/p2.x
module main

import reflect
import "./p1"

function main() {
    let mutable v1 = p1::S { 1, 2 }
    let v2 = struct { export x: integer, export y: integer } { x: 1, y: 2 }
    v1 = v2
    let t1 = reflect::type_of(v1)
    let t2 = reflect::type_of(v2)
    if not t1.assignable_to(t2) {
        panic(0)
    }
    if not t2.assignable_to(t1) {
        panic(1)
    }
}
