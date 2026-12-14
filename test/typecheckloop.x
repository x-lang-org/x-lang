// errorcheck
// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Verify that constant definition loops are caught during
// typechecking and that the errors print correctly.

// X 0.0.1 — test/typecheckloop.x
module main

export const A = 1 + B

export const B = C - 1

export const C = A + B + 1
