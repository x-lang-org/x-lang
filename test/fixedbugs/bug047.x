// run
// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/bug047.x
module main

function main() {
    struct T {
        s: string,
        f: float,
    }
    let s: string = "hello"
    let f: float = 0.2
    let t = T { s: s, f: f }
    type M = {integer: integer}
    let m0 = { 7: 8 }
    (_, _) = (t, m0)
}
