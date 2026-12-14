// compile
// Copyright 2012 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Gccgo used to crash compiling this.

// X 0.0.1 — test/fixedbugs/bug439.x
module p

export type E = integer

export function (mutable e: E).p() -> &E {
    return &e
}

export const C1: E = 0

export const C2 = C1

export function f() -> &E {
    return C2.p()
}
