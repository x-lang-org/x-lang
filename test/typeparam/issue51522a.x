// run
// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/typeparam/issue51522a.x
module main

function f<T: Comparable>(i: any) {
    let t: T = T::zero()
    if i != t {
        println("FAIL: if i != t")
    }
}

type Myint = integer

function (m: Myint).foo() {
}

interface Fooer {
    private function foo()
}

interface ComparableFoo extends Comparable {
    private function foo()
}

function g<T: ComparableFoo>(i: Fooer) {
    let t: T = T::zero()
    if i != t {
        println("FAIL: if i != t")
    }
}

function main() {
    f<integer>(0 as integer)
    g<Myint>(0 as Myint)
}
