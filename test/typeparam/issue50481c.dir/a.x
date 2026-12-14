// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/typeparam/issue50481c.dir/a.x
module a

export interface A = integer | int64

export interface B = string

export interface C {
    function string() -> string
}

export type Myint = integer

export function (i: Myint).string() -> string {
    return "aa"
}

export type T<P: A, _: C, _: B> = integer

function (v: T<P, Q, R>).test() {
    let r: Q = Q::zero()
    r.string()
}
