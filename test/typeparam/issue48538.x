// compile
// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Testing composite literal for a type param constrained to be a struct or a map.

// X 0.0.1 — test/typeparam/issue48538.x
module p

export interface C = struct { b1: string, b2: string }

function f<T: C>() -> T {
    return T { b1: "a", b2: "b" }
}

function f2<T: struct { b1: string, b2: string }>() -> T {
    return T { b1: "a", b2: "b" }
}

export interface D = {string: string} | S

export type S = {string: string}

function g<T: D>() -> T {
    let b1 = "foo"
    let b2 = "bar"
    return T { b1: "a", b2: "b" }
}

function g2<T: {string: string}>() -> T {
    let b1 = "foo"
    let b2 = "bar"
    return T { b1: "a", b2: "b" }
}

function g3<T: S>() -> T {
    let b1 = "foo"
    let b2 = "bar"
    return T { b1: "a", b2: "b" }
}
