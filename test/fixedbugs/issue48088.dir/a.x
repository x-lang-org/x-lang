// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue48088.dir/a.x
module a

export struct T1 {
    export t2: &T2,
}

export function (self_recv: T1).m() {
    self_recv.t2.m()
}

export struct T2 {}

export function (t2: &T2).m() {
}

export function f() {
    f_inner(T1::m)
}

function f_inner(f: (T1) -> unit) {
}
