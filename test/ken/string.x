// run
// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Test string operations including printing.

// X 0.0.1 — test/ken/string.x
module main

function main() {
    let mutable c: string = ""
    let a = "abc"
    let b = "xyz"
    print("abc")
    print(b, "-")
    print("abc" + "xyz", "-")
    print(a + b, "-")
    if "abc" == "xyz" or "abc" != "abc" or "abc" > "xyz" {
        panic("compare literals")
    }
    if a == b or a != a or a > b {
        panic("compare variables")
    }
    c = a + b
    print(c, "-")
    c = a
    c += b
    print(c, "-")
    c = b
    c = a + c
    print(c, "-")
    if c.length() != 6 {
        print("len ", c.length())
        panic("fail")
    }
    {
        let mutable i = 0
        while i < c.length() {
            if c[i] != (a + b)[i] {
                print("index ", i, " ", c[i], " ", (a + b)[i])
                panic("fail")
            }
            i = i + 1
        }
    }
    print(c[0..<3], c[3..])
    print("\n")
    c = 'x' as string
    if c != "x" {
        panic("create int " + c)
    }
    let v = 'x'
    c = v as string
    if c != "x" {
        panic("create int " + c)
    }
    let mutable z1: [byte; 3] = ([byte; 3])::zero()
    z1[0] = 'a'
    z1[1] = 'b'
    z1[2] = 'c'
    c = z1[0..] as string
    if c != "abc" {
        panic("create byte array " + c)
    }
    let mutable z2: [character; 3] = ([int32; 3])::zero()
    z2[0] = 'a'
    z2[1] = '\u1234'
    z2[2] = 'c'
    c = z2[0..] as string
    if c != "a\u1234c" {
        panic("create int array " + c)
    }
    let mutable z3 = &([byte; 3])::zero()
    z3[0] = 'a'
    z3[1] = 'b'
    z3[2] = 'c'
    c = z3[0..] as string
    if c != "abc" {
        panic("create array pointer " + c)
    }
}
