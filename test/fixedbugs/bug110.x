// build
// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/bug110.x
module main

const A = 0

function f() {
    const A = 5
}

function main() {
    if A != 0 {
        println("a=", A)
        panic("fail")
    }
}
