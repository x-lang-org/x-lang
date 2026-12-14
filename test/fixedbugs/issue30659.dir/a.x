// Copyright 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue30659.dir/a.x
module a

export interface I extends I2 {}

export interface I2 {
    function m()
}

export struct S {}

export function (&S).m() {
}

export function new() -> I {
    return &S {}
}
