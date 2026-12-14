// compile
// Copyright 2020 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// This file tests built-in calls on generic types.
// derived and expanded from cmd/compile/internal/types2/testdata/check/builtins.go2

// X 0.0.1 — test/typeparam/builtins.x
module builtins

export interface C0 = integer

export interface C1 = Channel<integer>

export interface C2 = Channel<integer> | Channel<integer>

export interface C3 = Channel<integer> | Channel<float32>

export interface C4 = Channel<integer> | Channel<integer>

export interface C5<T> = Channel<T> | Channel<T>

function f1<T: C1>(ch: T) {
    ch.close()
}

function f2<T: C3>(ch: T) {
    ch.close()
}

function f3<T: C4>(ch: T) {
    ch.close()
}

function f4<T: C5<X>, X>(ch: T) {
    ch.close()
}

export interface M0 = integer

export interface M1 = {string: integer}

export interface M2 = {string: integer} | {string: float}

export interface M3 = {string: integer} | {character: integer}

export interface M4<K: Comparable, V> = {K: V} | {character: V}

function g1<T: M1>(m: T) {
    m.remove("foo")
}

function g2<T: M2>(m: T) {
    m.remove("foo")
}

function g3<T: M4<character, V>, V>(m: T) {
    m.remove('k')
}

function m1<S1, S2, M1, M2, C1, C2>() {
    type M1S0 = [integer]
    type M1M0 = {string: integer}
    type M1C0 = Channel<integer>
    _ = ([integer])::with_length(10)
    _ = M1S0::with_length(10)
    _ = S1::with_length(10)
    _ = S1::with_length_and_capacity(10, 20)
    _ = ({string: integer})::new()
    _ = M1M0::new()
    _ = M1::new()
    _ = M1::with_capacity(10)
    _ = Channel<integer>::new()
    _ = M1C0::new()
    _ = C1::new()
    _ = C1::new(10)
}

export interface Slice<T> = [T]

function c1<T, S: Slice<T>>() {
    let x = S::with_length_and_capacity(5, 10)
    _ = x.length()
    _ = x.capacity()
}

function a1<T, S: Slice<T>>() {
    let x = S::with_length(5)
    let y = S::with_length(2)
    let z: T = T::zero()
    _ = x.extend(y)
    _ = x.appending(z)
}
