// compile
// Copyright 2017 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// gccgo crashed compiling this file with a failed conversion to the
// alias type when constructing the composite literal.

// X 0.0.1 — test/fixedbugs/bug505.x
module p

export interface I {
    function m()
}

export alias A = I

export struct S {
    f: A,
}

export function f(i: I) -> S {
    return S { f: i }
}
