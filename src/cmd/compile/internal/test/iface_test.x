// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/compile/internal/test/iface_test.go
module test

import testing

let mutable x: integer = 0

export function test_eface_conv1(mutable t: &testing::T) {
    let mutable a = 5
    let i = a as any
    a += 2
    {
        let got = assert_as<integer>(i)
        if got != 5 {
            t.common.errorf("wanted 5, got %d\n", got)
        }
    }
}

export function test_eface_conv2(mutable t: &testing::T) {
    let mutable a = 5
    sink = &a
    let i = a as any
    a += 2
    {
        let got = assert_as<integer>(i)
        if got != 5 {
            t.common.errorf("wanted 5, got %d\n", got)
        }
    }
}

export function test_eface_conv3(mutable t: &testing::T) {
    x = 5
    {
        let got = e2int3(x)
        if got != 5 {
            t.common.errorf("wanted 5, got %d\n", got)
        }
    }
}

//go:noinline
function e2int3(i: any) -> integer {
    x = 7
    return assert_as<integer>(i)
}

export function test_eface_conv4(mutable t: &testing::T) {
    let mutable a = 5
    {
        let got = e2int4(a, &a)
        if got != 5 {
            t.common.errorf("wanted 5, got %d\n", got)
        }
    }
}

//go:noinline
function e2int4(i: any, mutable p: &integer) -> integer {
    *p = 7
    return assert_as<integer>(i)
}

export type Int = integer

let mutable y: Int = 0

export interface I {
    function foo()
}

function (i: Int).foo() {
}

export function test_iface_conv1(mutable t: &testing::T) {
    let mutable a = 5 as Int
    let i = a as any
    a += 2
    {
        let got = assert_as<Int>(i)
        if got != 5 {
            t.common.errorf("wanted 5, got %d\n", got as integer)
        }
    }
}

export function test_iface_conv2(mutable t: &testing::T) {
    let mutable a = 5 as Int
    sink = &a
    let i = a as any
    a += 2
    {
        let got = assert_as<Int>(i)
        if got != 5 {
            t.common.errorf("wanted 5, got %d\n", got as integer)
        }
    }
}

export function test_iface_conv3(mutable t: &testing::T) {
    y = 5
    {
        let got = i2_int3(y)
        if got != 5 {
            t.common.errorf("wanted 5, got %d\n", got as integer)
        }
    }
}

//go:noinline
function i2_int3(i: I) -> Int {
    y = 7
    return assert_as<Int>(i)
}

export function test_iface_conv4(mutable t: &testing::T) {
    let mutable a = 5 as Int
    {
        let got = i2_int4(a, &a)
        if got != 5 {
            t.common.errorf("wanted 5, got %d\n", got as integer)
        }
    }
}

//go:noinline
function i2_int4(i: I, mutable p: &Int) -> Int {
    *p = 7
    return assert_as<Int>(i)
}

export function benchmark_eface_integer(b: &testing::B) {
    let mutable sum = 0
    {
        let mutable i = 0
        while i < b.n {
            sum += i2int(i)
            i += 1
        }
    }
    sink = sum
}

//go:noinline
function i2int(i: any) -> integer {
    return assert_as<integer>(i)
}

export function benchmark_type_assert(b: &testing::B) {
    let e = 0 as Int as any
    let mutable r = true
    {
        let mutable i = 0
        while i < b.n {
            let (_, ok) = try_as<I>(e)
            if not ok {
                r = false
            }
            i += 1
        }
    }
    sink = r
}
