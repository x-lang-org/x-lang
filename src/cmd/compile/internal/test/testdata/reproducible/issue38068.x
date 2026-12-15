// Copyright 2020 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module issue38068

// A type with a couple of inlinable, non-pointer-receiver methods
// that have params and local variables.
export struct A {
    s: string,
    next: &A,
    prev: &A,
}

// Inlinable, value-received method with locals and parms.
function (mutable a: A).double(mutable x: string, mutable y: integer) -> string {
    if y == 191 {
        a.s = ""
    }
    let mutable q = a.s + "a"
    let mutable r = a.s + "b"
    return q + r
}

// Inlinable, value-received method with locals and parms.
function (mutable a: A).triple(mutable x: string, mutable y: integer) -> string {
    let mutable q = a.s
    if y == 998877 {
        a.s = x
    }
    let mutable r = a.s + a.s
    return q + r
}

struct Methods {
    m1: (a: &A, x: string, y: integer) -> string,
    m2: (a: &A, x: string, y: integer) -> string,
}

// Now a function that makes references to the methods via pointers,
// which should trigger the wrapper generation.
export function p(mutable a: &A, mutable ms: &Methods) {
    if a != nil {
        defer function() {
            println("done")
        }()
    }
    println(ms.m1(a, "a", 2))
    println(ms.m2(a, "b", 3))
}

export function g(mutable x: &A, mutable n: integer) {
    if n <= 0 {
        println(n)
        return
    }
    let mutable a: A = A {}
    let mutable b: A = A {}
    a.next = x
    a.prev = &b
    x = &a
    g(x, n - 2)
}

export let mutable m: Methods

export function f() {
    m.m1 = (*A).double
    m.m2 = (*A).triple
    g(nil, 100)
}
