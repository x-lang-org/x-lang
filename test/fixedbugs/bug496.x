// compile
// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Gccgo used to give an error:
// <built-in>: error: redefinition of ‘s$F$hash’
// <built-in>: note: previous definition of ‘s$F$hash’ was here
// <built-in>: error: redefinition of ‘s$F$equal’
// <built-in>: note: previous definition of ‘s$F$equal’ was here

// X 0.0.1 — test/fixedbugs/bug496.x
module p

export type T1 = integer

export function (t: T1).f() {
    struct S {
        f: string,
    }
}

export type T2 = integer

export function (t: T2).f() {
    struct S {
        f: string,
    }
}
