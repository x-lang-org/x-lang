// run
// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Test that type parameter methods are handled correctly, even when
// the instantiating type argument has additional methods.

// X 0.0.1 — test/typeparam/mdempsky/19.x
module main

function main() {
    f(0 as X)
}

export interface I {
    function b()
}

export function f<T: I>(t: T) {
    call_method(t)
    method_expr<T>()(t)
    method_val(t)()
}

export function call_method<T: I>(t: T) {
    t.b()
}

export function method_expr<T: I>() -> (T) -> unit {
    return T::b
}

export function method_val<T: I>(t: T) -> () -> unit {
    return t.b
}

export type X = integer

export function (X).a() {
    panic("FAIL")
}

export function (X).b() {
}

export function (X).c() {
    panic("FAIL")
}
