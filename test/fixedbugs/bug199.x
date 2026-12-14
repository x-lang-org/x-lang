// run
// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/bug199.x
module main

export struct S {
    a: [integer],
}

let s = &S { a: ([integer])::with_length(10) }

function main() {
    s.a[f()] = 1
}

let mutable n: integer

function f() -> integer {
    {
        n += 1
        if n > 1 {
            println("f twice")
            panic("fail")
        }
    }
    return 0
}
