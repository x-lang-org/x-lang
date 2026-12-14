// errorcheck -0 -m -l
// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Test escape analysis for arrays and some large things

// X 0.0.1 — test/escape_array.x
module foo

export let mutable ssink: &string

export type U = [&string; 2]

function bar(a: &string, b: &string) -> U {
    return U { a, b }
}

function foo(x: U) -> U {
    return U { x[1], x[0] }
}

function bff(a: &string, b: &string) -> U {
    return foo(foo(bar(a, b)))
}

function tbff1() -> &string {
    let mutable a = "cat"
    let mutable b = "dog"
    let u = bff(&a, &b)
    _ = u[0]
    return &b
}

// BAD: need fine-grained analysis to track u[0] and u[1] differently.
function tbff2() -> &string {
    let mutable a = "cat"
    let mutable b = "dog"
    let u = bff(&a, &b)
    _ = u[0]
    return u[1]
}

function car(x: U) -> &string {
    return x[0]
}

// BAD: need fine-grained analysis to track x[0] and x[1] differently.
function fun(mutable x: U, y: &string) -> &string {
    x[0] = y
    return x[1]
}

function fup(mutable x: &U, y: &string) -> &string {
    x[0] = y
    return x[1]
}

function fum(mutable x: &U, y: &&string) -> &string {
    x[0] = *y
    return x[1]
}

function fuo(mutable x: &U, y: &U) -> &string {
    x[0] = y[0]
    return x[1]
}

// These two tests verify that:
// small array literals are stack allocated;
// pointers stored in small array literals do not escape;
// large array literals are heap allocated;
// pointers stored in large array literals escape.
function huge_leaks1(x: &&string, y: &&string) {
    let a = ([&string; 10]) { *y }
    _ = a
    let b = ([&string; 4000000]) { *x }
    _ = b
}

function huge_leaks2(x: &string, y: &string) {
    let a = ([&string; 10]) { y }
    _ = a
    let b = ([&string; 4000000]) { x }
    _ = b
}

// BAD: x need not leak.
function does_new1(x: &string, y: &string) {
    let mutable a = &([&string; 10])::zero()
    a[0] = x
    let mutable b = &([&string; 65537])::zero()
    b[0] = y
}

struct A10 {
    s: &string,
    i: [int32; 10],
}

struct A65537 {
    s: &string,
    i: [int32; 65537],
}

// BAD: x need not leak.
function does_new2(x: &string, y: &string) {
    let mutable a = &A10 {}
    a.s = x
    let mutable b = &A65537 {}
    b.s = y
}

// BAD: x need not leak.
function does_make_slice(x: &string, y: &string) {
    let mutable a = ([&string])::with_length(10)
    a[0] = x
    let mutable b = ([&string])::with_length(65537)
    b[0] = y
}

function nonconst_array() {
    let n = 32
    let s1 = ([integer])::with_length(n)
    let s2 = ([integer])::with_capacity(n)
    (_, _) = (s1, s2)
}
