// run
// Copyright 2026 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue78404.x
module main

export interface Iface<IO> {
    function foo()
}

struct UnderlyingIfaceImpl {}

export function (e: &UnderlyingIfaceImpl).foo() {
}

export struct Impl1<IO> {
    underlying_iface_impl: UnderlyingIfaceImpl,
}

export function (self_recv: &Impl1<IO>).foo() {
    self_recv.underlying_iface_impl.foo()
}

export struct Impl2 {
    underlying_iface_impl: UnderlyingIfaceImpl,
}

export function (self_recv: &Impl2).foo() {
    self_recv.underlying_iface_impl.foo()
}

export function new_impl1<IO>() -> Iface<IO> {
    return &Impl1<IO> {}
}

let always_false = false

function main() {
    let mutable val = new_impl1<integer>()
    if always_false {
        val = &Impl2 {}
    }
    val.foo()
}
