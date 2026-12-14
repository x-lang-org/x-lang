// asmcheck
// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/codegen/ifaces.x
module codegen

export interface I {
    function m()
}

export function nop_convert_iface(x: I) -> I {
    return x as I
}

export function nop_convert_generic<T>(x: T) -> T {
    return x as T
}

export let nop_convert_generic_iface = nop_convert_generic<I>

export function conv_to_m(x: any) -> I {
    return assert_as<I>(x)
}

function e1(x: any, y: &integer) -> boolean {
    return x == y
}

function e2(x: any, y: &integer) -> boolean {
    return y == x
}

export type E = &integer

function e3(x: any, y: E) -> boolean {
    return x == y
}

export type T = integer

export function (t: &T).m() {
}

function i1(x: I, y: &T) -> boolean {
    return x == y
}

function i2(x: I, y: &T) -> boolean {
    return y == x
}
