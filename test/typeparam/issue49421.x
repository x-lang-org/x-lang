// run
// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/typeparam/issue49421.x
module main

function main() {
    let a: Foo = 0
    let b: Foo = 0
    bar(a, b)
}

type Foo = integer

function (a: Foo).less(b: Foo) -> boolean {
    return a < b
}

interface Lesser<T> extends Comparable {
    private function less(_: T) -> boolean
}

function bar<T: Lesser<T>>(a: T, b: T) {
    a.less(b)
}
