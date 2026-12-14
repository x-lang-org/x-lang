// compile
// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/bug098.x
module main

export type A = [integer]

export type M = {integer: integer}

function main() {
    let a: &A = &A { 0 }
    let m: &M = &{ 0: 0 }
    (_, _) = (a, m)
}
