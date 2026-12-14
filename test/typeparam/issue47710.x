// compile
// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/typeparam/issue47710.x
module p

export interface FooType<T> {
    function foo(_: BarType<T>)
}

export interface BarType<T> {
    function int(_: IntType<T>) -> FooType<integer>
}

export type IntType<T> = integer

export function (n: IntType<T>).foo(_: BarType<T>) {
}

export function (n: IntType<_>).string() {
}
