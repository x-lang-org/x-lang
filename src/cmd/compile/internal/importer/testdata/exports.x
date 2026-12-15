// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// This file is used to generate an object file which
// serves as test file for gcimporter_test.go.

module exports

import x.ast

// Issue 3682: Correctly read dotted identifiers from export data.
const INIT1 = 0

function init() {
}

export const C0: integer = 0
export const C1 = 3.14159265
export const C2 = 2.718281828i
export const C3 = -123.456e-789
export const C4 = +123.456e+789
export const C5 = 1234i
export const C6 = "foo\n"
export const C7 = "bar\\n"
export const C8 = 42
export const C9: integer = 42
export const C10: float = 42
export const C11 = "\n$$\n"

export type T1 = integer
export type T2 = [integer; 10]
export type T3 = [integer]
export type T4 = &integer
export type T5 = Channel<integer>
export type T6a = Channel<integer>
export type T6b = Channel<(Channel<integer>)>
export type T6c = Channel<(Channel<integer>)>
export type T7 = Channel<&ast::File>
export struct T8 {
}
export struct T9 {
    a: integer,
    b: float32,
    c: float32,
    d: [string] `go:"tag"`,
}
export struct T10 {
    export T8,
    export T9,
    _: &T10,
}
export type T11 = {integer: string}
export interface T12 {}
export interface T13 {
    private function m1()
    private function m2(integer) -> float32
}
export interface T14 extends T12, T13 {
    private function m3(x: [struct {}]...) -> [T9]
}
export type T15 = () -> unit
export type T16 = (integer) -> unit
export type T17 = (x: integer) -> unit
export type T18 = () -> float32
export type T19 = () -> float32
export type T20 = ([any]...) -> unit
export struct T21 {
    next: &T21,
}
export struct T22 {
    link: &T23,
}
export struct T23 {
    link: &T22,
}
export type T24 = &T24
export type T25 = &T26
export type T26 = &T27
export type T27 = &T25
export type T28 = (T28) -> T28

export let mutable v0: integer
export let v1 = -991.0
export let v2: float32 = 1.2

export function f1() {
}

export function f2(mutable x: integer) {
}

export function f3() -> integer {
    return 0
}

export function f4() -> float32 {
    return 0
}

extern export function f5(mutable a: integer, mutable b: integer, mutable c: integer, mutable u: struct { x: T1, y: T1 }, mutable v: struct { x: T1, y: T1 }, mutable w: struct { x: T1, y: T1 }, mutable more: [any]...) -> (Channel<T10>, Channel<T10>, Channel<T10>)

extern export function (mutable p: &T1).m1()
