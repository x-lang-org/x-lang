// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Test to make sure that equality functions (and hash
// functions) don't do unaligned reads on architectures
// that can't do unaligned reads. See issue 46283.

// Translated from go1.27.5 src/cmd/compile/internal/test/align_test.go
module test

import testing

export struct T1 {
    x: float32,
    a: int16,
    b: int16,
    c: int16,
    d: int16,
}

export struct T2 {
    x: float32,
    a: int32,
    b: int32,
    c: int32,
    d: int32,
}

export type A2 = [byte; 2]

export type A4 = [byte; 4]

export type A8 = [byte; 8]

//go:noinline
function cmp_t1(p: &T1, q: &T1) {
    if *p != *q {
        panic("comparison test wrong")
    }
}

//go:noinline
function cmp_t2(p: &T2, q: &T2) {
    if *p != *q {
        panic("comparison test wrong")
    }
}

//go:noinline
function cmp_a2(p: &A2, q: &A2) {
    if *p != *q {
        panic("comparison test wrong")
    }
}

//go:noinline
function cmp_a4(p: &A4, q: &A4) {
    if *p != *q {
        panic("comparison test wrong")
    }
}

//go:noinline
function cmp_a8(p: &A8, q: &A8) {
    if *p != *q {
        panic("comparison test wrong")
    }
}

export function test_align_equal(mutable t: &testing::T) {
    cmp_t1(&T1 {}, &T1 {})
    cmp_t2(&T2 {}, &T2 {})
    let mutable m1 = ({T1: boolean})::new()
    m1[T1 {}] = true
    m1[T1 {}] = false
    if m1.length() != 1 {
        t.common.fatalf("len(m1)=%d, want 1", m1.length())
    }
    let mutable m2 = ({T2: boolean})::new()
    m2[T2 {}] = true
    m2[T2 {}] = false
    if m2.length() != 1 {
        t.common.fatalf("len(m2)=%d, want 1", m2.length())
    }
    struct X2 {
        y: byte,
        z: A2,
    }
    let mutable x2 = X2 {}
    cmp_a2(&x2.z, &A2::zero())
    struct X4 {
        y: byte,
        z: A4,
    }
    let mutable x4 = X4 {}
    cmp_a4(&x4.z, &A4::zero())
    struct X8 {
        y: byte,
        z: A8,
    }
    let mutable x8 = X8 {}
    cmp_a8(&x8.z, &A8::zero())
}
