// errorcheck -0 -live
// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/abi/result_live.x
module p

export struct T {
    a: string,
    b: string,
    c: string,
    d: string,
}

//x:registerparams
export function f() -> T {
    let mutable r = T {}
    r.a = g(1)
    r.b = g(2)
    r.c = g(3)
    r.d = g(4)
    return r
}

extern function g(_: integer) -> string
