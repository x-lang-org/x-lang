// errorcheck
// Copyright 2017 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue21273.x
module main

export type T0 = T0

type _ = {T0: integer}

export struct T1 {
    export t1: T1,
}

type _ = {T1: integer}

function f() {
    type T2 = T2
    type _ = {T2: integer}
}

function g() {
    struct T3 {
        export t3: T3,
    }
    type _ = {T3: integer}
}

function h() {
    struct T4 {
        m: {T4: integer},
    }
    type _ = {T4: integer}
}
