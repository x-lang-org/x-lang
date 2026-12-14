// run
// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/bug168.x
module main

let g: byte = 123

let f: &byte = &g

let b = ([byte])::with_length(5)

function main() {
    b[0..<1][0] = *f
    if b[0] != 123 {
        println("want 123 got", b[0])
        panic("fail")
    }
}
