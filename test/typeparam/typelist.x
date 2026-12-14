// compile
// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// This file tests type lists & constraints with core types.
// Note: This test has been adjusted to use the new
//       type set notation rather than type lists.

// X 0.0.1 — test/typeparam/typelist.x
module p

// Assignability of an unnamed pointer type to a type parameter that
// has a matching underlying type.
function _<T, PT>(mutable x: T) -> PT {
    return &x
}

// Indexing of generic types containing type parameters in their type list:
function at<T, E>(x: T, i: integer) -> E {
    return x[i]
}

// A generic type inside a function acts like a named type. Its underlying
// type is itself, its "operational type" is defined by the type list in
// the tybe bound, if any.
function _<T>(x: T) {
    type Myint = integer
    x as integer
    42
    42 as Myint as T
}

// Indexing a generic type which has an array as core type.
function _<T>(x: T) {
    _ = x[9]
}

// Dereference of a generic type which has a pointer as core type.
function _<T>(p: T) -> integer {
    return *p
}

// Channel send and receive on a generic type which has a channel as core type.
function _<T>(ch: T) -> integer {
    ch.send(0)
    return ch.receive()
}

// Calling of a generic type which has a function as core type.
function _<T>(f: T) {
    f()
    concurrently { f() }
}

// Same, but function has a parameter and return value.
function _<T>(f: T) -> integer {
    return f("hello")
}

// Map access of a generic type which has a map as core type.
function _<V, T>(p: T) -> V {
    return p["test"]
}

function f2<A, B>(_: A, _: B) {
}

function f2x() {
    let f = f2<byte>
    f(0 as byte, [])
    f2(0 as byte, [])
    f(0, [])
}

function f4<A, B, C>(_: A, _: B, c: C) {
}

function f4x() {
    let f = f4<integer>
    let mutable x: integer = 0
    f(x, [], &x)
    f4(x, [], &x)
}

function f5<A, B, C>(x: B) -> A {
    panic(0)
}

function f5x() {
    let x = f5(1.2)
    x.b
    *x.c
}

function f6<A, B>(_: B) -> A {
    panic(0)
}

function f6x() {
    let x = f6(struct { f: [string] } {})
    x
}
