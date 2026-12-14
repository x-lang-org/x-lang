// run
// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/typeparam/issue47925b.x
module main

export interface I<T> {
    private function foo()
}

export interface E<T> {}

//x:noinline
function f<T: I<T>>(x: T) -> E<T> {
    return x as I<T> as E<T>
}

export struct S {
    x: integer,
}

function (s: &S).foo() {
}

function main() {
    let i = f(&S { x: 7 })
    if (assert_as<&S>(i)).x != 7 {
        panic("bad")
    }
}
