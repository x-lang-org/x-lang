// compile
// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue54991.x
module p

import sync.atomic

export interface I {
    function m()
}

export struct S {}

export function (&S).m() {
}

export struct T {
    export i: I,
    x: atomic::Int64,
}

export function (self_recv: T).m() {
    self_recv.i.m()
}

export function f() {
    let t = &T { i: &S {} }
    t.i.m()
}
