// compile
// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue45258.x
module main

export interface Fooer {
    function foo() -> Barer
}

export interface Barer {
    function bar()
}

struct Impl {}

export function (r: &Impl).foo() -> Barer {
    return r
}

export function (r: &Impl).bar() {
}

function f1() {
    let r: Fooer = &Impl {}
    r.foo().bar()
}
