// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue9537.dir/a.x
module a

export struct X {
    export t: [byte; 32],
}

export function (x: &X).get() -> [byte] {
    let t = x.t
    return t[..]
}

export function (x: &X).ret_ptr(mutable i: integer) -> &integer {
    i += 1
    return &i
}

export function (x: &X).ret_r_ptr(i: integer) -> (integer, &integer) {
    let mutable r1: integer = 0
    let mutable r2: &integer = nil
    r1 = i + 1
    r2 = &r1
    return (r1, r2)
}
