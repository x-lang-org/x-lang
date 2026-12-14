// run
// Copyright 2010 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// https://golang.org/issue/589

// X 0.0.1 — test/fixedbugs/bug272.x
module main

function main() {
    let mutable n = 100 as int64
    let mutable x = ([integer])::with_length(n)
    x[99] = 234
    let mutable z = x[n - 1]
    if z != 234 {
        println("BUG")
    }
    n |= 1 << 32
    defer function() {
        recover()
    }()
    z = x[n - 1]
    println("BUG2")
}
