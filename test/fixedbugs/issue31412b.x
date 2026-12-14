// errorcheck
// Copyright 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// This code was incorrectly accepted by gccgo.

// X 0.0.1 — test/fixedbugs/issue31412b.x
module main

export type N = string

export type M = string

export const B: N = "B"

export const C: M = "C"

function main() {
    let q = B + C
    println(q)
}
