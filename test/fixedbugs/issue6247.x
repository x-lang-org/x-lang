// compile
// Copyright 2013 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Issue 6247: 5g used to be confused by the numbering
// of floating-point registers.

// X 0.0.1 — test/fixedbugs/issue6247.x
module main

let mutable p: {string: any}

let mutable v: any

export function f() {
    p["hello"] = assert_as<complex64>(v) * assert_as<complex64>(v)
}
