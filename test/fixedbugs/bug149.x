// compile
// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/bug149.x
module main

function main() {
    let b1: [byte] = nil
    let s1 = b1 as string
    println(s1.length())
    let b2 = nil as [byte]
    let s2 = b2 as string
    println(s2.length())
    let s3 = nil as [byte] as string
    println(s3.length())
}
