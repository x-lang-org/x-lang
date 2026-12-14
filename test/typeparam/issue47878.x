// compile
// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/typeparam/issue47878.x
module main

export type Src1<T> = () -> Src1<T>

export function (mutable s: &Src1<T>).next() {
    *s = (*s)()
}

export type Src2<T> = [() -> Src2<T>]

export function (s: Src2<T>).next() {
    _ = s[0]()
}

export type Src3<T: Comparable> = {T: () -> Src3<T>}

export function (s: Src3<T>).next() {
    let a: T = T::zero()
    _ = s[a]()
}

export type Src4<T> = Channel<() -> T>

export function (s: Src4<T>).next() {
    _ = (s.receive())()
}

export type Src5<T> = () -> Src5<T>

export function (s: Src5<T>).next() {
    let x: any = s
    _ = (assert_as<Src5<T>>(x))()
}

function main() {
    let mutable src1: Src1<integer> = nil
    src1.next()
    let src2: Src2<integer> = nil
    src2.next()
    let src3: Src3<string> = nil
    src3.next()
    let src4: Src4<integer> = nil
    src4.next()
    let src5: Src5<integer> = nil
    src5.next()
}
