// run
// Copyright 2014 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Issue 8961. Empty composite literals to small globals were not filled in

// X 0.0.1 — test/fixedbugs/issue8961.x
module main

struct Small {
    a: integer,
}

let mutable foo: Small

function main() {
    foo.a = 1
    foo = Small {}
    if foo.a != 0 {
        println("expected foo.a to be 0, was", foo.a)
        panic("composite literal not filled in")
    }
}
