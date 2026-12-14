// run
// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/typeparam/issue50264.x
module main

struct Hello {}

function main() {
    _ = some(Hello {})
    let res = applicative2(function(a: integer, b: integer) -> integer {
        return 0
    })
    _ = res
}

export struct NoneType<T> {}

export function (r: NoneType<T>).recover() -> any {
    return nil
}

export type Func2<A1, A2, R> = (A1, A2) -> R

export function some<T>(v: T) -> any {
    _ = some2<T>(v)
    return NoneType<T> {}.recover()
}

//x:noinline
export function some2<T>(v: T) -> any {
    return v
}

export struct Nil {}

export struct ApplicativeFunctor2<H, HT, A1, A2, R> {
    h: any,
}

export function applicative2<A1, A2, R>(fn: Func2<A1, A2, R>) -> ApplicativeFunctor2<Nil, Nil, A1, A2, R> {
    return ApplicativeFunctor2<Nil, Nil, A1, A2, R> { h: some(Nil {}) }
}
