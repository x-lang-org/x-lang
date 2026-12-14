// run
// Copyright 2012 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Gccgo used to crash compiling this.

// X 0.0.1 — test/fixedbugs/bug436.x
module main

function foo() -> (integer, integer) {
    return (1, 2)
}

let c = b

let mutable a

let mutable b

let d = b + 1

function main() {
    if a != 1 {
        panic(a)
    }
    if b != 2 {
        panic(b)
    }
    if c != 2 {
        panic(c)
    }
    if d != 3 {
        panic(d)
    }
}
