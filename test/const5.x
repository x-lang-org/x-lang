// errorcheck
// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Test that len non-constants are not constants, https://golang.org/issue/3244.

// X 0.0.1 — test/const5.x
module p

let mutable b: struct { a: [integer; 10] }

let mutable m: {string: [integer; 20]}

let mutable s: [[integer; 30]]

extern function f() -> &[integer; 40]

let mutable c: Channel<&[integer; 50]>

let mutable z: complex64

const N1 = b.a.length()

const N2 = m[""].length()

const N3 = s[10].length()

const N4 = f().length()

const N5 = (c.receive()).length()

const N6 = f().capacity()

const N7 = (c.receive()).capacity()

const N8 = z.real()

const N9 = ([float; 4]) { z.real() }.length()
