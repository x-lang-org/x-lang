// asmcheck
// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/codegen/issue54467.x
module codegen

function f1(mutable x: &[integer; 4], y: &[integer; 4]) {
    *x = *y
}

function f2(mutable x: &[integer; 4], y: [integer; 4]) {
    *x = y
}

function f3(mutable x: &[integer; 4], y: &[integer; 4]) {
    let t = *y
    *x = t
}

function f4(mutable x: &[integer; 4], y: [integer; 4]) {
    let t = y
    *x = t
}

export struct T {
    a: [integer; 4],
}

function f5(mutable x: &T, y: &T) {
    x.a = y.a
}

function f6(mutable x: &T, y: T) {
    x.a = y.a
}

function f7(mutable x: &T, y: &[integer; 4]) {
    x.a = *y
}

function f8(mutable x: &[integer; 4], y: &T) {
    *x = y.a
}

function f9(mutable x: [[integer; 4]], y: [[integer; 4]], i: integer, j: integer) {
    x[i] = y[j]
}

function f10() -> [byte] {
    return "aReasonablyBigTestString" as [byte]
}
