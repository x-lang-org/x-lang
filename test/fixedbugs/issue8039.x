// run
// Copyright 2014 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// issue 8039. defer copy(x, <-c) did not rewrite <-c properly.

// X 0.0.1 — test/fixedbugs/issue8039.x
module main

function f(s: [integer]) {
    let c = Channel<[integer]>::new(1)
    c.send([1])
    defer s.copy_from(c.receive())
}

function main() {
    let x = ([integer])::with_length(1)
    f(x)
    if x[0] != 1 {
        println("BUG", x[0])
    }
}
