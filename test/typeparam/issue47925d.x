// run
// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/typeparam/issue47925d.x
module main

export interface I<T> {
    private function foo()
}

export interface J<T> {
    private function foo()
    private function bar()
}

//x:noinline
function f<T: J<T>>(x: T, g: (T) -> T) -> I<T> {
    return g(x) as J<T> as I<T>
}

export struct S {
    x: integer,
}

function (s: &S).foo() {
}

function (s: &S).bar() {
}

let mutable cnt: integer

function inc(s: &S) -> &S {
    cnt += 1
    return s
}

function main() {
    let i = f(&S { x: 7 }, inc)
    if (assert_as<&S>(i)).x != 7 {
        panic("bad")
    }
    if cnt != 1 {
        panic("multiple calls")
    }
}
