// compile
// Copyright 2020 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Gccgo mishandles a couple of alias cases.

// X 0.0.1 — test/fixedbugs/bug509.x
module p

export struct S {}

export function (&S).m() {
}

export interface I {
    function m()
}

export alias A = &S

export let mutable v1: I

export function f() {
    let mutable v: I = nil
    v = nil as &S
    v = nil as A
    _ = v
}
