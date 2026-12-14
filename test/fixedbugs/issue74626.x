// errorcheck -goexperiment fieldtrack
// Copyright 2026 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue74626.x
module main

export interface Fooer {
    function foo() -> string
}

export struct FooImpl {}

//x:nointerface
export function (FooImpl).foo() -> string {
    return "foo"
}

function to_interface<T: Fooer>(fooer: T) -> Fooer {
    return fooer
}

function main() {
    let iface: Fooer = to_interface(FooImpl {})
    iface.foo()
}
