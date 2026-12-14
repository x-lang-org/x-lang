// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue45503.dir/a.x
module a

export struct S {}

export function (mutable s: &S).m() {
    s.m_inner((&S)::n)
}

export function (s: &S).n() {
}

function (s: &S).m_inner(_: (&S) -> unit) {
}
