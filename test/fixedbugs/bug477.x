// compile
// Copyright 2013 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Test multiple identical unnamed structs with methods.  This caused
// a compilation error with gccgo.

// X 0.0.1 — test/fixedbugs/bug477.x
module p

export struct S1 {}

export function (s: S1).m() {
}

export struct S2 {
    export f1: struct { export s1: S1 },
    export f2: struct { export s1: S1 },
}

export interface I {
    function m()
}

export function f() {
    let s2 = S2 {}
    let i1: I = s2.f1
    let i2: I = s2.f2
    (_, _) = (i1, i2)
}
