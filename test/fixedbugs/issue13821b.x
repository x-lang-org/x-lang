// errorcheck
// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Issue 13821.  Additional regress tests.

// X 0.0.1 — test/fixedbugs/issue13821b.x
module p

export type B = boolean

export type B2 = boolean

let mutable b: B

let mutable b2: B2

let x1 = b and 1 < 2

let x2 = 1 < 2 and b

let x3 = b and b2

let x4 = x1 and b2

let x5 = x2 and b2

let x6 = b2 and x1

let x7 = b2 and x2

let x8 = b and not (true as B2)
