// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/typeparam/gencrawler.dir/a.x
module a

export let mutable v: Val<integer>

struct Val<T> {
    valx: T,
}

export function (mutable v: &Val<T>).print() {
    v.print1()
}

function (v: &Val<T>).print1() {
    println(v.valx)
}

function (v: &Val<T>).fnprint1() {
    println(v.valx)
}

export function fn_print<T>(mutable v: &Val<T>) {
    v.fnprint1()
}
