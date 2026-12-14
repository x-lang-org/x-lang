// errorcheck
// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Verify that illegal uses of indirection are caught by the compiler.
// Does not compile.

// X 0.0.1 — test/indirect1.x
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

function f() {
    let x = m0.length() + m1.length() + m2.length() + m3.length() + m4.length() + s0.length() + s1.length() + s2.length() + s3.length() + s4.length() + a0.length() + a1.length() + a2.length() + a0.capacity() + a1.capacity() + a2.capacity() + b0.length() + b1.length() + b2.length() + b3.length() + b4.length() + b0.capacity() + b1.capacity() + b2.capacity() + b3.capacity() + b4.capacity()
    _ = x
}
