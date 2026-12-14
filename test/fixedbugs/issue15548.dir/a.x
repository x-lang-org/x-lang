// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue15548.dir/a.x
module a

export interface I0 extends I1 {}

export struct T {
    export i1: I1,
}

export function (self_recv: T).m(p_0: &T) {
    self_recv.i1.m(p_0)
}

export interface I1 {
    function m(_: &T)
}
