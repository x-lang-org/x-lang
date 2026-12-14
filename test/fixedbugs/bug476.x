// compile
// Copyright 2013 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Logical operation on named boolean type returns the same type,
// supporting an implicit conversion to an interface type.  This used
// to crash gccgo.

// X 0.0.1 — test/fixedbugs/bug476.x
module p

export type B = boolean

export function (b: B).m() {
}

export interface I {
    function m()
}

export function f(a: B, b: B) -> I {
    return a and b
}
