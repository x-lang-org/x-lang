// run
// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/typeparam/issue48047.x
module main

export struct A<T> {
    field: B<T>,
}

export interface B<T> {
    function work(_: T)
}

export function (a: &A<T>).work(t: T) {
    a.field.work(t)
}

export struct BImpl {}

export function (b: BImpl).work(s: string) {
}

function main() {
    let mutable a = &A<string> { field: BImpl {} }
    a.work("")
}
