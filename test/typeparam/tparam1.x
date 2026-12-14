// errorcheck
// Copyright 2020 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Basic type parameter list type-checking (not syntax) errors.

// X 0.0.1 — test/typeparam/tparam1.x
module tparam1

extern function _(_: any)

struct _<_> {}

export const N = 10

type _ = [struct {}]

type _ = [struct {}; N]

struct _<T> {}

struct _<T, T> {}

struct _<T1, T2, T3> {}

function _<T>() {
}

function _<T, T>() {
}

function _<T1, T2>(x: T1) -> T2 {
    panic(0)
}

// Type parameters are visible from opening [ to end of function.
export interface C {}

function _<T>() {
}

function _<T: C>() {
}

function _<T: struct {}>() {
}

function _<T: interface { private function m() -> T }>() {
}

function _<T1: interface { private function m() -> T2 }, T2: interface { private function m() -> T1 }>() {
}
