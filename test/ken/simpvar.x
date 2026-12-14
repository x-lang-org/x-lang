// run
// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Test scoping of variables.

// X 0.0.1 — test/ken/simpvar.x
module main

let mutable x: integer

let mutable y: integer

function main() {
    x = 15
    y = 20
    {
        let mutable x_1: integer = 0
        x_1 = 25
        y = 25
        _ = x_1
    }
    x = x + y
    if x != 40 {
        panic(x)
    }
}
