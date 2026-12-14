// errorcheck
// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Verify that large integer constant expressions cause overflow.
// Does not compile.

// X 0.0.1 — test/const2.x
module main

export const A: integer = 1

export const B: byte = 1

export const LARGE_A = 1000000000000000000

export const LARGE_B = LARGE_A * LARGE_A * LARGE_A

export const LARGE_C = LARGE_B * LARGE_B * LARGE_B

export const ALSO_LARGE_A = (LARGE_A << 400 << 400) >> 400 >> 400

const A_inner = 1e+500000000

const B_inner = A_inner * A_inner

const C = B_inner * B_inner

export const MAX_INT512 = ((1 << 256) - 1) * ((1 << 256) + 1)
