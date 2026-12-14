// compile
// Copyright 2012 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Crashed gccgo.

// X 0.0.1 — test/fixedbugs/bug403.x
module p

export struct S {
    f: any,
}

export function f(p: &S) -> boolean {
    let v = p.f
    when v is {
        nil as a => {
            _ = a
            return true
        }
    }
    return true
}
