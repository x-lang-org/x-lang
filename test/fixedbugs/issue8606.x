// run
// Copyright 2020 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Check to make sure that we compare fields in order. See issue 8606.

// X 0.0.1 — test/fixedbugs/issue8606.x
module main

import fmt

function main() {
    type A = [any; 2]
    type A2 = [any; 6]
    struct S {
        x: any,
        y: any,
    }
    struct S2 {
        x: any,
        y: any,
        z: any,
        a: any,
        b: any,
        c: any,
    }
    struct T1 {
        i: any,
        a: int64,
        j: any,
    }
    struct T2 {
        i: any,
        a: int64,
        b: int64,
        c: int64,
        j: any,
    }
    struct T3 {
        i: any,
        s: string,
        j: any,
    }
    struct S3 {
        f: any,
        i: integer,
    }
    struct S4 {
        a: [byte; 1000],
        b: any,
    }
    let b: [byte] = [1]
    let s1 = S3 { f: function() {
    }, i: 0 }
    let s2 = S3 { f: function() {
    }, i: 1 }
    for test in [struct { panic: boolean, a: any, b: any } { panic: false, a: A { 1, b }, b: A { 2, b } }, struct { panic: boolean, a: any, b: any } { panic: true, a: A { b, 1 }, b: A { b, 2 } }, struct { panic: boolean, a: any, b: any } { panic: false, a: A { 1, b }, b: A { "2", b } }, struct { panic: boolean, a: any, b: any } { panic: true, a: A { b, 1 }, b: A { b, "2" } }, struct { panic: boolean, a: any, b: any } { panic: false, a: A2 { 1, b }, b: A2 { 2, b } }, struct { panic: boolean, a: any, b: any } { panic: true, a: A2 { b, 1 }, b: A2 { b, 2 } }, struct { panic: boolean, a: any, b: any } { panic: false, a: A2 { 1, b }, b: A2 { "2", b } }, struct { panic: boolean, a: any, b: any } { panic: true, a: A2 { b, 1 }, b: A2 { b, "2" } }, struct { panic: boolean, a: any, b: any } { panic: false, a: S { x: 1, y: b }, b: S { x: 2, y: b } }, struct { panic: boolean, a: any, b: any } { panic: true, a: S { x: b, y: 1 }, b: S { x: b, y: 2 } }, struct { panic: boolean, a: any, b: any } { panic: false, a: S { x: 1, y: b }, b: S { x: "2", y: b } }, struct { panic: boolean, a: any, b: any } { panic: true, a: S { x: b, y: 1 }, b: S { x: b, y: "2" } }, struct { panic: boolean, a: any, b: any } { panic: false, a: S2 { x: 1, y: b }, b: S2 { x: 2, y: b } }, struct { panic: boolean, a: any, b: any } { panic: true, a: S2 { x: b, y: 1 }, b: S2 { x: b, y: 2 } }, struct { panic: boolean, a: any, b: any } { panic: false, a: S2 { x: 1, y: b }, b: S2 { x: "2", y: b } }, struct { panic: boolean, a: any, b: any } { panic: true, a: S2 { x: b, y: 1 }, b: S2 { x: b, y: "2" } }, struct { panic: boolean, a: any, b: any } { panic: true, a: T1 { i: b, a: 1 }, b: T1 { i: b, a: 2 } }, struct { panic: boolean, a: any, b: any } { panic: false, a: T1 { a: 1, j: b }, b: T1 { a: 2, j: b } }, struct { panic: boolean, a: any, b: any } { panic: true, a: T2 { i: b, a: 1 }, b: T2 { i: b, a: 2 } }, struct { panic: boolean, a: any, b: any } { panic: false, a: T2 { a: 1, j: b }, b: T2 { a: 2, j: b } }, struct { panic: boolean, a: any, b: any } { panic: true, a: T3 { i: b, s: "foo" }, b: T3 { i: b, s: "bar" } }, struct { panic: boolean, a: any, b: any } { panic: false, a: T3 { s: "foo", j: b }, b: T3 { s: "bar", j: b } }, struct { panic: boolean, a: any, b: any } { panic: true, a: T3 { i: b, s: "fooz" }, b: T3 { i: b, s: "bar" } }, struct { panic: boolean, a: any, b: any } { panic: false, a: T3 { s: "fooz", j: b }, b: T3 { s: "bar", j: b } }, struct { panic: boolean, a: any, b: any } { panic: true, a: A { s1, s2 }, b: A { s2, s1 } }, struct { panic: boolean, a: any, b: any } { panic: true, a: s1, b: s2 }, struct { panic: boolean, a: any, b: any } { panic: false, a: S4 { a: ([byte; 1000]) { 0 }, b: function() {
    } }, b: S4 { a: ([byte; 1000]) { 1 }, b: function() {
    } } }] {
        let f = function() {
            defer function() {
                if recover() != nil {
                    panic(fmt::sprintf("comparing %#v and %#v panicked", test.a, test.b))
                }
            }()
            if test.a == test.b {
                panic(fmt::sprintf("values %#v and %#v should not be equal", test.a, test.b))
            }
        }
        if test.panic {
            should_panic(fmt::sprintf("comparing %#v and %#v did not panic", test.a, test.b), f)
        } else {
            f()
        }
    }
}

function should_panic(name: string, f: () -> unit) {
    defer function() {
        if recover() == nil {
            panic(name)
        }
    }()
    f()
}
