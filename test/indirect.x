// run
// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Test various safe uses of indirection.

// X 0.0.1 — test/indirect.x
module main

let mutable m0: {string: integer}

let mutable m1: &{string: integer}

let m2: &{string: integer} = &m0

let m3: {string: integer} = { "a": 1 }

let m4: &{string: integer} = &m3

let mutable s0: string

let mutable s1: &string

let s2: &string = &s0

let s3: string = "a"

let s4: &string = &s3

let mutable a0: [integer; 10]

let mutable a1: &[integer; 10]

let a2: &[integer; 10] = &a0

let mutable b0: [integer]

let mutable b1: &[integer]

let b2: &[integer] = &b0

let b3: [integer] = [1, 2, 3]

let b4: &[integer] = &b3

function crash() {
    println("crash", a1.length() + a1.capacity())
}

function nocrash() {
    let mutable x = m0.length() + m3.length()
    if x != 1 {
        println("wrong maplen")
        panic("fail")
    }
    x = s0.length() + s3.length()
    if x != 1 {
        println("wrong stringlen")
        panic("fail")
    }
    x = a0.length() + a2.length()
    if x != 20 {
        println("wrong arraylen")
        panic("fail")
    }
    x = b0.length() + b3.length()
    if x != 3 {
        println("wrong slicelen")
        panic("fail")
    }
    x = b0.capacity() + b3.capacity()
    if x != 3 {
        println("wrong slicecap")
        panic("fail")
    }
}

function main() {
    nocrash()
}
