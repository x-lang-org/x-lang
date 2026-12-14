// compile
// Copyright 2017 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Gccgo crashed compiling this code due to failing to finalize
// interfaces in the right order.

// X 0.0.1 — test/fixedbugs/issue21253.x
module p

struct S1 {
    f: M,
    export i: I,
}

export function (self_recv: S1).mi() {
    self_recv.i.mi()
}

interface M {
    function mm(_: &S2)
}

struct S2 {
    export s1: &S1,
}

export function (self_recv: S2).mi() {
    self_recv.s1.i.mi()
}

export interface I {
    function mi()
}
