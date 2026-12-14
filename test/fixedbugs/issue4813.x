// errorcheck
// Copyright 2013 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Issue 4813: use of constant floats as indices.

// X 0.0.1 — test/fixedbugs/issue4813.x
module main

export let mutable a: [integer; 3]

export let mutable s: [integer]

export let mutable t: string

const I = 1

const F = 2.0

const F2 = 2.1

const C = complex(2, 0)

const C2 = complex(2, 1)

let vf = F

let vc = C

let a1 = a[I]

let a2 = a[F]

let a3 = a[F2]

let a4 = a[C]

let a5 = a[C2]

let a6 = a[vf]

let a7 = a[vc]

let s1 = s[I]

let s2 = s[F]

let s3 = s[F2]

let s4 = s[C]

let s5 = s[C2]

let s6 = s[vf]

let s7 = s[vc]

let t1 = t[I]

let t2 = t[F]

let t3 = t[F2]

let t4 = t[C]

let t5 = t[C2]

let t6 = t[vf]

let t7 = t[vc]
