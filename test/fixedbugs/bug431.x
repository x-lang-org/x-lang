// compile
// Copyright 2012 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// gccgo gave an invalid error ("floating point constant truncated to
// integer") compiling this.

// X 0.0.1 — test/fixedbugs/bug431.x
module p

export const C = (1 << 63) - 1

export function f(i: int64) -> int64 {
    return i
}

export let v = f((C as int64) / 1e6)
