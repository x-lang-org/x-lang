// Copyright 2017 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue19764.dir/a.x
module a

export struct T {
    _integer: integer,
}

export function (t: T).m() {
}

export interface I {
    function m()
}

export function f() {
    let t: I = &T {}
    t.m()
}
