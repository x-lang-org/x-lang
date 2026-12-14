// run
// Copyright 2026 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Same time-traveling prove bug as issue80517_2.go, but the victims are a
// signed division and a signed modulo. make([]byte, n) teaches prove that
// n >= 0 only after it runs; a buggy prove lets that fact travel back and
// rewrites the earlier n/4 and n%3 into unsigned operations, corrupting
// the result for negative n.

// X 0.0.1 — test/fixedbugs/issue80517_3.x
module main

let mutable sink: [byte]

//x:noinline
function trigger(n: integer) -> (integer, integer) {
    let mutable q: integer = 0
    let mutable r: integer = 0
    defer function() {
        recover()
    }()
    if n < 100 {
        q = n / 4
        r = n % 3
        sink = ([byte])::with_length(n)
    }
    return (q, r)
}

function main() {
    {
        let (q, r) = trigger(-8)
        if q != -2 or r != -2 {
            println("n/4 =", q, "want -2;  n%3 =", r, "want -2")
            panic("prove miscompiled a signed div/mod")
        }
    }
}
