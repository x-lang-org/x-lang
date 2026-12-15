// Copyright 2026 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

//x:build goexperiment.simd

module iface

import simd

// A SIMD-dependent type alias
export type MyInt8s = simd::Int8s

export function generic<T: Haslen>(mutable x: integer) -> integer {
    let mutable v: T = nil
    return x + v.len()
}

// VL = Generic[MyInt8s](1) doesn't currently work.
// TODO: automatically transform those initializers into what is done here instead.
export let mutable vl: integer

function init() {
    vl = generic<MyInt8s>(1)
}

// A struct dependent on SIMD
export struct VectorC {
    export field: simd::Float32s,
}

export type Ftype = (x: any) -> any

export let mutable fvar: Ftype

// A dependent function with a dependent signature
export function (mutable v: &VectorC).method_of_simd() -> boolean {
    return false
}

export function (mutable v: VectorC).data() -> simd::Float32s {
    return v.field
}

export function (mutable v: VectorC).foo(mutable x: VectorC) -> VectorC {
    return VectorC { field: v.field.add(x.field) }
}

export function (mutable v: VectorC).bar(mutable x: VectorC) -> VectorC {
    return VectorC { field: v.field.add(x.field) }
}

export interface Vint {
    function method_of_simd() -> boolean
}

interface Haslen {
    function len() -> integer
}

export interface HasFoo<T> {
    function foo(x: T) -> T
}

export interface HasBar {
    function bar(x: VectorC) -> VectorC
}

//x:noinline
export function make_has_foo<T: HasFoo<T>>(mutable v: T) -> HasFoo<T> {
    return v
}

export function make_has_bar(mutable v: VectorC) -> HasBar {
    return v
}

export function vc(mutable x: simd::Float32s) -> VectorC {
    return VectorC { field: x }
}

export struct EmbedBar {
    export HasBar,
}

export struct EmbedFoo<T: HasFoo<T>> {
    export HasFoo<T>,
}

export function make_has_embed_foo<T: HasFoo<T>>(mutable v: T) -> EmbedFoo<T> {
    return EmbedFoo<T> { HasFoo: make_has_foo<T>(v) }
}

//x:noinline
export function make_has_embed_bar(mutable v: VectorC) -> EmbedBar {
    return EmbedBar { HasBar: make_has_bar(v) }
}

export interface HasQux<T> {
    function qux(x: T) -> HasFoo<T>
}

export struct Q {
    q: &Q,
}

export function (mutable q: &Q).qux(mutable v: VectorC) -> HasFoo<VectorC> {
    return v
}
