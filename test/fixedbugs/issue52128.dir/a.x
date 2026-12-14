// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue52128.dir/a.x
module a

export interface I {}

export type F = () -> unit

struct S {
    f: F,
}

export function new_with_f(f: F) -> &S {
    return &S { f: f }
}

export function new_with_func_i(_: () -> I) -> &S {
    return &S {}
}
