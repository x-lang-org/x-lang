// run
// Copyright 2017 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Test to make sure RHS is evaluated before map insert is started.
// The RHS panics in all of these cases.

// X 0.0.1 — test/fixedbugs/issue22881.x
module main

import fmt

function main() {
    for (i, f) in [f0, f1, f2, f3, f4, f5, f6, f7, f8] {
        let m = ({integer: integer})::new()
        function() {
            defer function() {
                recover()
            }()
            f(m)
            fmt::printf("RHS didn't panic, case f%d\n", i)
        }()
        if m.length() != 0 {
            fmt::printf("map insert happened, case f%d\n", i)
        }
    }
    for (i, f) in [fa0, fa1, fa2, fa3] {
        let m = ({integer: [integer]})::new()
        function() {
            defer function() {
                recover()
            }()
            f(m)
            fmt::printf("RHS didn't panic, case fa%d\n", i)
        }()
        if m.length() != 0 {
            fmt::printf("map insert happened, case fa%d\n", i)
        }
    }
}

function f0(mutable m: {integer: integer}) {
    let p: &integer = nil
    m[0] = *p
}

function f1(mutable m: {integer: integer}) {
    let p: &integer = nil
    m[0] += *p
}

function f2(mutable m: {integer: integer}) {
    let p: &integer = nil
    (sink, m[0]) = (sink, *p)
}

function f3(mutable m: {integer: integer}) {
    let p: &Channel<integer> = nil
    (m[0], sink) = (*p).receive()
}

function f4(mutable m: {integer: integer}) {
    let p: &any = nil
    (m[0], sink) = try_as<integer>(*p)
}

function f5(mutable m: {integer: integer}) {
    let p: &{integer: integer} = nil
    (m[0], sink) = (*p)[0]
}

function f6(mutable m: {integer: integer}) {
    let z: integer = 0
    m[0] /= z
}

function f7(mutable m: {integer: integer}) {
    let a: [integer] = nil
    m[0] = a[0]
}

function f8(mutable m: {integer: integer}) {
    let z: integer = 0
    m[0] %= z
}

function fa0(mutable m: {integer: [integer]}) {
    let p: &integer = nil
    m[0] = m[0].appending(*p)
}

function fa1(mutable m: {integer: [integer]}) {
    let p: &integer = nil
    (sink, m[0]) = (not sink, m[0].appending(*p))
}

function fa2(mutable m: {integer: [integer]}) {
    let p: &integer = nil
    (m[0], _) = (m[0].appending(0), *p)
}

function fa3(mutable m: {integer: [integer]}) {
    m[0] = m[0][..<1]
}

let mutable sink: boolean
