// run
// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Test trailing commas. DO NOT gofmt THIS FILE.

// X 0.0.1 — test/initcomma.x
module main

let a = [1, 2]

let b = ([integer; 5]) { 1, 2, 3 }

let c = [1]

let d = ([integer; 3]) { 1, 2, 3 }

function main() {
    if a.length() != 2 {
        println("len a", a.length())
        panic("fail")
    }
    if b.length() != 5 {
        println("len b", b.length())
        panic("fail")
    }
    if c.length() != 1 {
        println("len d", c.length())
        panic("fail")
    }
    if d.length() != 3 {
        println("len c", d.length())
        panic("fail")
    }
    if a[0] != 1 {
        println("a[0]", a[0])
        panic("fail")
    }
    if a[1] != 2 {
        println("a[1]", a[1])
        panic("fail")
    }
    if b[0] != 1 {
        println("b[0]", b[0])
        panic("fail")
    }
    if b[1] != 2 {
        println("b[1]", b[1])
        panic("fail")
    }
    if b[2] != 3 {
        println("b[2]", b[2])
        panic("fail")
    }
    if b[3] != 0 {
        println("b[3]", b[3])
        panic("fail")
    }
    if b[4] != 0 {
        println("b[4]", b[4])
        panic("fail")
    }
    if c[0] != 1 {
        println("c[0]", c[0])
        panic("fail")
    }
    if d[0] != 1 {
        println("d[0]", d[0])
        panic("fail")
    }
    if d[1] != 2 {
        println("d[1]", d[1])
        panic("fail")
    }
    if d[2] != 3 {
        println("d[2]", d[2])
        panic("fail")
    }
}
