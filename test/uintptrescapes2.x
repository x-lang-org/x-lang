// errorcheck -0 -l -m -live
// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Test escape analysis and liveness inferred for uintptrescapes functions.

// X 0.0.1 — test/uintptrescapes2.x
module p

import unsafe

//x:uintptrescapes
export function f1(a: uintptr) {
}

//x:uintptrescapes
export function f2(a: [uintptr]...) {
}

//x:uintptrescapes
export function f3(_: uintptr) {
}

//x:uintptrescapes
export function f4(_: [uintptr]...) {
}

export struct T {}

//x:uintptrescapes
export function (T).m1(a: uintptr) {
}

//x:uintptrescapes
export function (T).m2(a: [uintptr]...) {
}

export function test_f1() {
    let mutable t: integer = 0
    f1((&t) as unsafe::Pointer as uintptr)
}

export function test_f3() {
    let mutable t2: integer = 0
    f3((&t2) as unsafe::Pointer as uintptr)
}

export function test_m1() {
    let t = T {}
    let mutable v: integer = 0
    t.m1((&v) as unsafe::Pointer as uintptr)
}

export function test_f2() {
    let mutable v: integer = 0
    f2(0, 1, (&v) as unsafe::Pointer as uintptr, 2)
}

export function test_f4() {
    let mutable v2: integer = 0
    f4(0, 1, (&v2) as unsafe::Pointer as uintptr, 2)
}

export function test_m2() {
    let t = T {}
    let mutable v: integer = 0
    t.m2(0, 1, (&v) as unsafe::Pointer as uintptr, 2)
}
