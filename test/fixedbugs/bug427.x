// compile
// Copyright 2012 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// https://golang.org/issue/3351

// X 0.0.1 — test/fixedbugs/bug427.x
module main

// struct with four fields of basic type
export struct S {
    a: integer,
    b: integer,
    c: integer,
    d: integer,
}

// struct with five fields of basic type
export struct T {
    a: integer,
    b: integer,
    c: integer,
    d: integer,
    e: integer,
}

// array with four elements
export type A = [integer; 4]

// array with five elements
export type B = [integer; 5]

function main() {
    let mutable i: any = nil
    let s1 = S {}
    let s2 = S {}
    i = s1 == s2
    let t1 = T {}
    let t2 = T {}
    i = t1 == t2
    let a1: A = A::zero()
    let a2: A = A::zero()
    i = a1 == a2
    let b1: B = B::zero()
    let b2: B = B::zero()
    i = b1 == b2
    _ = i
}
