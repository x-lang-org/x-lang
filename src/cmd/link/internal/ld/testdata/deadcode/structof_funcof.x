// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Methods of reflect.rtype use StructOf and FuncOf which in turn depend on
// reflect.Value.Method. StructOf and FuncOf must not disable the DCE.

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

function use_struct_of() {
    let mutable t_1 = reflect::struct_of(([reflect::StructField]) { reflect::StructField { name: "X", type_: reflect::type_of((0 as integer)) } })
    println(t_1.name())
}

function use_func_of() {
    let mutable t_1 = reflect::func_of(([reflect::Type]) { reflect::type_of((0 as integer)) }, ([reflect::Type]) { reflect::type_of((0 as integer)) }, false)
    println(t_1.name())
}

function main() {
    use_struct_of()
    use_func_of()
    let mutable t_1: T = ([string; 10])::zero()
    let (mutable meth, _) = reflect::type_of(t_1).method_by_name("F")
    let mutable ft = meth.type
    let mutable at = ft.in(1)
    let mutable v = reflect::new(at).elem()
    let mutable methv = v.method_by_name("M")
    methv.call(([reflect::Value]) { v })
}
