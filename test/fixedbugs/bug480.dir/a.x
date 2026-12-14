// Copyright 2013 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/bug480.dir/a.x
module a

export interface S {
    function f() -> T
}

export struct T {
    export s: S,
}

export function (self_recv: T).f() -> T {
    return self_recv.s.f()
}

export struct U {
    error_field: Error,
}

export function (self_recv: U).error() -> string {
    return self_recv.error_field.error()
}
