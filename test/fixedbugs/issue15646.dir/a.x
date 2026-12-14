// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue15646.dir/a.x
module a

export struct T {}

function (T).m() -> string {
    return "m"
}

function (&T).mp() -> string {
    return "mp"
}

export function f() -> (T) -> string {
    return T::m
}

export function fp() -> (&T) -> string {
    return (&T)::mp
}
