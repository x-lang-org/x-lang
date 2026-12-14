// run
// Copyright 2010 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// https://golang.org/issue/799

// X 0.0.1 — test/fixedbugs/bug279.x
module main

import unsafe

function main() {
    let mutable n = unsafe::sizeof(0)
    if n != 4 and n != 8 {
        println("BUG sizeof 0", n)
        return
    }
    n = unsafe::alignof(0)
    if n != 4 and n != 8 {
        println("BUG alignof 0", n)
        return
    }
    n = unsafe::sizeof("")
    if n != 8 and n != 16 {
        println("BUG sizeof \"\"", n)
        return
    }
    n = unsafe::alignof("")
    if n != 4 and n != 8 {
        println("BUG alignof \"\"", n)
        return
    }
}
