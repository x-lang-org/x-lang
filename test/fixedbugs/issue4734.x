// compile
// Copyright 2013 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Caused gccgo to emit multiple definitions of the same symbol.

// X 0.0.1 — test/fixedbugs/issue4734.x
module p

export struct S1 {}

export function (s: &S1).m() {
}

export struct S2 {
    export f: struct { export s1: &S1 },
}

export function f() {
    _ = Anon_issue4734_0 {}
}

struct Anon_issue4734_0 {
    export s1: &S1,
}

export function (self_recv: Anon_issue4734_0).m() {
    self_recv.s1.m()
}
