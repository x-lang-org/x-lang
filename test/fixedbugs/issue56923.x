// compile
// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue56923.x
module p

export interface Eq<T> {
    function eqv(a: T, b: T) -> boolean
}

export type EqFunc<T> = (T, T) -> boolean

export function (r: EqFunc<T>).eqv(a: T, b: T) -> boolean {
    return r(a, b)
}

export function new<T>(f: (T, T) -> boolean) -> Eq<T> {
    return f as EqFunc<T>
}

export function equal(a: [byte], b: [byte]) -> boolean {
    return a as string == b as string
}

export let bytes: Eq<[byte]> = new(equal)
