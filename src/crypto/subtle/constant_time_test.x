// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/crypto/subtle/constant_time_test.go
module subtle

import testing
import testing.quick

export struct TestConstantTimeCompareStruct {
    a: [byte],
    b: [byte],
    out: integer,
}

let test_constant_time_compare_data: [TestConstantTimeCompareStruct] = [
    TestConstantTimeCompareStruct { a: [], b: [], out: 1 },
    TestConstantTimeCompareStruct { a: [0x11], b: [0x11], out: 1 },
    TestConstantTimeCompareStruct { a: [0x12], b: [0x11], out: 0 },
    TestConstantTimeCompareStruct { a: [0x11], b: [0x11, 0x12], out: 0 },
    TestConstantTimeCompareStruct { a: [0x11, 0x12], b: [0x11], out: 0 }
]

export function test_constant_time_compare(mutable t: &testing::T) {
    for (i, test) in test_constant_time_compare_data {
        {
            let r = constant_time_compare(test.a, test.b)
            if r != test.out {
                t.common.errorf("#%d bad result (got %x, want %x)", i, r, test.out)
            }
        }
    }
}

export struct TestConstantTimeByteEqStruct {
    a: uint8,
    b: uint8,
    out: integer,
}

let test_constand_time_byte_eq_data: [TestConstantTimeByteEqStruct] = [
    TestConstantTimeByteEqStruct { a: 0, b: 0, out: 1 },
    TestConstantTimeByteEqStruct { a: 0, b: 1, out: 0 },
    TestConstantTimeByteEqStruct { a: 1, b: 0, out: 0 },
    TestConstantTimeByteEqStruct { a: 0xff, b: 0xff, out: 1 },
    TestConstantTimeByteEqStruct { a: 0xff, b: 0xfe, out: 0 }
]

function byte_eq(a: uint8, b: uint8) -> integer {
    if a == b {
        return 1
    }
    return 0
}

export function test_constant_time_byte_eq(mutable t: &testing::T) {
    for (i, test) in test_constand_time_byte_eq_data {
        {
            let r = constant_time_byte_eq(test.a, test.b)
            if r != test.out {
                t.common.errorf("#%d bad result (got %x, want %x)", i, r, test.out)
            }
        }
    }
    let err = quick::check_equal(constant_time_byte_eq, byte_eq, nil)
    if err != nil {
        t.common.error(err)
    }
}

function eq(a: int32, b: int32) -> integer {
    if a == b {
        return 1
    }
    return 0
}

export function test_constant_time_eq(mutable t: &testing::T) {
    let err = quick::check_equal(constant_time_eq, eq, nil)
    if err != nil {
        t.common.error(err)
    }
}

function make_copy(v: integer, mutable x: [byte], mutable y: [byte]) -> [byte] {
    if x.length() > y.length() {
        x = x[..<y.length()]
    } else {
        y = y[..<x.length()]
    }
    if v == 1 {
        x.copy_from(y)
    }
    return x
}

function constant_time_copy_wrapper(mutable v: integer, mutable x: [byte], mutable y: [byte]) -> [byte] {
    if x.length() > y.length() {
        x = x[..<y.length()]
    } else {
        y = y[..<x.length()]
    }
    v &= 1
    constant_time_copy(v, x, y)
    return x
}

export function test_constant_time_copy(mutable t: &testing::T) {
    let err = quick::check_equal(constant_time_copy_wrapper, make_copy, nil)
    if err != nil {
        t.common.error(err)
    }
}

let less_or_eq_tests: [struct { x: integer, y: integer, result: integer }] = [
    struct { x: integer, y: integer, result: integer } { x: 0, y: 0, result: 1 },
    struct { x: integer, y: integer, result: integer } { x: 1, y: 0, result: 0 },
    struct { x: integer, y: integer, result: integer } { x: 0, y: 1, result: 1 },
    struct { x: integer, y: integer, result: integer } { x: 10, y: 20, result: 1 },
    struct { x: integer, y: integer, result: integer } { x: 20, y: 10, result: 0 },
    struct { x: integer, y: integer, result: integer } { x: 10, y: 10, result: 1 }
]

export function test_constant_time_less_or_eq(mutable t: &testing::T) {
    for (i, test) in less_or_eq_tests {
        let result = constant_time_less_or_eq(test.x, test.y)
        if result != test.result {
            t.common.errorf("#%d: %d <= %d gave %d, expected %d", i, test.x, test.y, result, test.result)
        }
    }
}

let mutable benchmark_global: uint8 = 0

export function benchmark_constant_time_select(b: &testing::B) {
    let mutable x = benchmark_global as integer
    let mutable y: integer = 0
    let mutable z: integer = 0
    for _ in 0..<b.n {
        (y, z, x) = (constant_time_select(x, y, z), y, z)
    }
    benchmark_global = x as uint8
}

export function benchmark_constant_time_byte_eq(b: &testing::B) {
    let mutable x: uint8 = 0
    let mutable y: uint8 = 0
    {
        let mutable i = 0
        while i < b.n {
            (x, y) = (constant_time_byte_eq(x, y) as uint8, x)
            i += 1
        }
    }
    benchmark_global = x
}

export function benchmark_constant_time_eq(b: &testing::B) {
    let mutable x: integer = 0
    let mutable y: integer = 0
    {
        let mutable i = 0
        while i < b.n {
            (x, y) = (constant_time_eq(x as int32, y as int32), x)
            i += 1
        }
    }
    benchmark_global = x as uint8
}

export function benchmark_constant_time_less_or_eq(b: &testing::B) {
    let mutable x: integer = 0
    let mutable y: integer = 0
    {
        let mutable i = 0
        while i < b.n {
            (x, y) = (constant_time_less_or_eq(x, y), x)
            i += 1
        }
    }
    benchmark_global = x as uint8
}
