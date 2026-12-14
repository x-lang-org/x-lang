// run
// Copyright 2010 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/bug254.x
module main

let mutable a: [integer; 10]

let mutable b: [integer; 1e1]

function main() {
    if a.length() != 10 or b.length() != 10 {
        println("len", a.length(), b.length())
        panic("fail")
    }
}
