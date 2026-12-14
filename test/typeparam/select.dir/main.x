// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/typeparam/select.dir/main.x
module main

import sort
import "./a"

function main() {
    let c = Channel<integer>::new(1)
    let d = Channel<integer>::new(1)
    c.send(5)
    d.send(6)
    let mutable r: [integer; 2] = ([integer; 2])::zero()
    r[0] = a::f(c, d)
    r[1] = a::f(c, d)
    sort::ints(r[..])
    if r != ([integer; 2]) { 5, 6 } {
        panic("incorrect results")
    }
}
