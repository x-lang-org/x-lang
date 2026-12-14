// compile
// Copyright 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Issue 32347: gccgo compiler crashes with int-to-string conversion
// with large integer constant operand.

// X 0.0.1 — test/fixedbugs/issue32347.x
module p

export const X1 = 128049 as string

export const X2 = (-1) as string

export const X3 = (1 << 48) as string

export let s1 = X1

export let s2 = X2

export let s3 = X3
