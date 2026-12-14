// compile
// Copyright 2014 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Issue 8028. Used to fail in -race mode with "non-orig name" error.

// X 0.0.1 — test/fixedbugs/issue8028.x
module p

let t2 = T { f: f, s: "s1" }

let t1 = T { f: f, s: "s2" }

let tt = ([T; 2]) { t1, t2 }

export interface I {}

export struct T {
    export f: () -> I,
    export s: string,
}

export struct E {}

export function f() -> I {
    return &E {}
}
