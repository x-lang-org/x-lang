// compile
// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/bug096.x
module main

export type A = [integer]

function main() {
    let a = &A { 0 }
    let b = &A { 0, 1 }
    (_, _) = (a, b)
}
