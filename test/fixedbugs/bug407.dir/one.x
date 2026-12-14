// Copyright 2012 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/bug407.dir/one.x
module one

// Issue 2877
export struct T {
    f_field: (&T, integer) -> unit,
    g_field: (T, integer) -> unit,
}

function (t: &T).foo(arg: integer) {
}

function (t: T).goo(arg: integer) {
}

export function (mutable t: &T).f() {
    t.f_field = (&T)::foo
}

export function (mutable t: &T).g() {
    t.g_field = T::goo
}
