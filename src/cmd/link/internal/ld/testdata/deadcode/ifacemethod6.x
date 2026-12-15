// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// This test only uses MethodByName() with constant names
// of methods to look up. These methods need to be kept,
// but other methods must be eliminated.

module main

import reflect

export type S = integer

export function (mutable s: S).m_3() {
    println("S.M")
}

export function (mutable s: S).n_1() {
    println("S.N")
}

export type T = float

export function (mutable t_1: T).f_3(mutable s: S) {
}

function main() {
    let mutable t_1: T = ([string; 10])::zero()
    let (mutable meth, _) = reflect::type_of(t_1).method_by_name("F")
    let mutable ft = meth.type
    let mutable at = ft.in(1)
    let mutable v = reflect::new(at).elem()
    let mutable methv = v.method_by_name("M")
    methv.call(([reflect::Value]) { v })
}
