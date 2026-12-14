// errorcheck
// Copyright 2012 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Issue 3757: unhelpful typechecking loop message
// for constants that refer to themselves.

// X 0.0.1 — test/fixedbugs/bug463.x
module main

const A_inner = A_inner

export const X = A

export const A = B

export const B = D

export const C = 1

export const D = A

function main() {
}
