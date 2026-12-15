// Copyright 2020 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Like ifacemethod2.go, this tests that a method *is* live
// if the type is "indirectly" converted to an interface
// using reflection with a method descriptor as intermediate.

module main

import reflect

export type S = integer

export function (mutable s: S).m_3() {
    println("S.M")
}

export interface I {
    function m()
}

export type T = float

export function (mutable t_1: T).f_3(mutable s: S) {
}

function main() {
    let mutable t_1: T = ([string; 10])::zero()
    let mutable ft = reflect::type_of(t_1).method(0).type
    let mutable at = ft.in(1)
    let mutable v = reflect::new(at).elem()
    assert_as<I>(v.interface()).m()
}
