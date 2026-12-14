// compile
// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Issue 13821.  Compiler rejected "bool(true)" as not a constant.

// X 0.0.1 — test/fixedbugs/issue13821.x
module p

export const A = true

export const B = A as boolean

export const C = true as boolean
