// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Test compound objects

module main

import testing

function string_ssa(mutable a_1: string, mutable b_1: string, mutable x: boolean) -> string {
    let mutable s_1 = ""
    if x {
        s_1 = a_1
    } else {
        s_1 = b_1
    }
    return s_1
}

function test_string_1(mutable t: &testing::T) {
    let mutable a_1 = "foo"
    let mutable b_1 = "barz"
    {
        let (mutable want, mutable got) = (a_1, string_ssa(a_1, b_1, true))
        if got != want {
            t.errorf("string_ssa(%v, %v, true) = %v, want %v\n", a_1, b_1, got, want)
        }
    }
    {
        let (mutable want_1, mutable got_1) = (b_1, string_ssa(a_1, b_1, false))
        if got_1 != want_1 {
            t.errorf("string_ssa(%v, %v, false) = %v, want %v\n", a_1, b_1, got_1, want_1)
        }
    }
}

//x:noinline
function complex64_ssa(mutable a_1: complex32, mutable b_1: complex32, mutable x: boolean) -> complex32 {
    let mutable c: complex32 = 0.0
    if x {
        c = a_1
    } else {
        c = b_1
    }
    return c
}

//x:noinline
function complex128_ssa(mutable a_1: complex64, mutable b_1: complex64, mutable x: boolean) -> complex64 {
    let mutable c: complex64 = nil
    if x {
        c = a_1
    } else {
        c = b_1
    }
    return c
}

function test_complex64(mutable t: &testing::T) {
    let mutable a_1: complex32 = 1 + 2i
    let mutable b_1: complex32 = 3 + 4i
    {
        let (mutable want, mutable got) = (a_1, complex64_ssa(a_1, b_1, true))
        if got != want {
            t.errorf("complex64_ssa(%v, %v, true) = %v, want %v\n", a_1, b_1, got, want)
        }
    }
    {
        let (mutable want_1, mutable got_1) = (b_1, complex64_ssa(a_1, b_1, false))
        if got_1 != want_1 {
            t.errorf("complex64_ssa(%v, %v, true) = %v, want %v\n", a_1, b_1, got_1, want_1)
        }
    }
}

function test_complex128(mutable t: &testing::T) {
    let mutable a_1: complex64 = 1 + 2i
    let mutable b_1: complex64 = 3 + 4i
    {
        let (mutable want, mutable got) = (a_1, complex128_ssa(a_1, b_1, true))
        if got != want {
            t.errorf("complex128_ssa(%v, %v, true) = %v, want %v\n", a_1, b_1, got, want)
        }
    }
    {
        let (mutable want_1, mutable got_1) = (b_1, complex128_ssa(a_1, b_1, false))
        if got_1 != want_1 {
            t.errorf("complex128_ssa(%v, %v, true) = %v, want %v\n", a_1, b_1, got_1, want_1)
        }
    }
}

function slice_ssa(mutable a_1: [byte], mutable b_1: [byte], mutable x: boolean) -> [byte] {
    let mutable s_1: [byte] = nil
    if x {
        s_1 = a_1
    } else {
        s_1 = b_1
    }
    return s_1
}

function test_slice_1(mutable t: &testing::T) {
    let mutable a_1 = ([byte]) { 3, 4, 5 }
    let mutable b_1 = ([byte]) { 7, 8, 9 }
    {
        let (mutable want, mutable got) = ((3 as byte), slice_ssa(a_1, b_1, true)[0])
        if got != want {
            t.errorf("slice_ssa(%v, %v, true) = %v, want %v\n", a_1, b_1, got, want)
        }
    }
    {
        let (mutable want_1, mutable got_1) = ((7 as byte), slice_ssa(a_1, b_1, false)[0])
        if got_1 != want_1 {
            t.errorf("slice_ssa(%v, %v, false) = %v, want %v\n", a_1, b_1, got_1, want_1)
        }
    }
}

function interface_ssa(mutable a_1: any, mutable b_1: any, mutable x: boolean) -> any {
    let mutable s_1: any = nil
    if x {
        s_1 = a_1
    } else {
        s_1 = b_1
    }
    return s_1
}

function test_interface(mutable t: &testing::T) {
    let mutable a_1 = (3 as any)
    let mutable b_1 = (4 as any)
    {
        let (mutable want, mutable got) = (3, assert_as<integer>(interface_ssa(a_1, b_1, true)))
        if got != want {
            t.errorf("interface_ssa(%v, %v, true) = %v, want %v\n", a_1, b_1, got, want)
        }
    }
    {
        let (mutable want_1, mutable got_1) = (4, assert_as<integer>(interface_ssa(a_1, b_1, false)))
        if got_1 != want_1 {
            t.errorf("interface_ssa(%v, %v, false) = %v, want %v\n", a_1, b_1, got_1, want_1)
        }
    }
}

export function test_compound(mutable t: &testing::T) {
    test_string_1(t)
    test_slice_1(t)
    test_interface(t)
    test_complex64(t)
    test_complex128(t)
}
