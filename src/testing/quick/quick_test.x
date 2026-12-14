// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/testing/quick/quick_test.go
module quick

import math.rand
import reflect
import testing

function f_array(a: [byte; 4]) -> [byte; 4] {
    return a
}

export type TestArrayAlias = [byte; 4]

function f_array_alias(a: TestArrayAlias) -> TestArrayAlias {
    return a
}

function f_bool(a: boolean) -> boolean {
    return a
}

export type TestBoolAlias = boolean

function f_bool_alias(a: TestBoolAlias) -> TestBoolAlias {
    return a
}

function f_float32(a: float32) -> float32 {
    return a
}

export type TestFloat32Alias = float32

function f_float32_alias(a: TestFloat32Alias) -> TestFloat32Alias {
    return a
}

function f_float64(a: float) -> float {
    return a
}

export type TestFloat64Alias = float

function f_float64_alias(a: TestFloat64Alias) -> TestFloat64Alias {
    return a
}

function f_complex64(a: complex32) -> complex32 {
    return a
}

export type TestComplex64Alias = complex32

function f_complex64_alias(a: TestComplex64Alias) -> TestComplex64Alias {
    return a
}

function f_complex128(a: complex64) -> complex64 {
    return a
}

export type TestComplex128Alias = complex64

function f_complex128_alias(a: TestComplex128Alias) -> TestComplex128Alias {
    return a
}

function f_int16(a: int16) -> int16 {
    return a
}

export type TestInt16Alias = int16

function f_int16_alias(a: TestInt16Alias) -> TestInt16Alias {
    return a
}

function f_int32(a: int32) -> int32 {
    return a
}

export type TestInt32Alias = int32

function f_int32_alias(a: TestInt32Alias) -> TestInt32Alias {
    return a
}

function f_int64(a: int64) -> int64 {
    return a
}

export type TestInt64Alias = int64

function f_int64_alias(a: TestInt64Alias) -> TestInt64Alias {
    return a
}

function f_int8(a: int8) -> int8 {
    return a
}

export type TestInt8Alias = int8

function f_int8_alias(a: TestInt8Alias) -> TestInt8Alias {
    return a
}

function f_int(a: integer) -> integer {
    return a
}

export type TestIntAlias = integer

function f_int_alias(a: TestIntAlias) -> TestIntAlias {
    return a
}

function f_map(a: {integer: integer}) -> {integer: integer} {
    return a
}

export type TestMapAlias = {integer: integer}

function f_map_alias(a: TestMapAlias) -> TestMapAlias {
    return a
}

function f_ptr(a: &integer) -> &integer {
    if a == nil {
        return nil
    }
    let mutable b = *a
    return &b
}

export type TestPtrAlias = &integer

function f_ptr_alias(a: TestPtrAlias) -> TestPtrAlias {
    return a
}

function f_slice(a: [byte]) -> [byte] {
    return a
}

export type TestSliceAlias = [byte]

function f_slice_alias(a: TestSliceAlias) -> TestSliceAlias {
    return a
}

function f_string(a: string) -> string {
    return a
}

export type TestStringAlias = string

function f_string_alias(a: TestStringAlias) -> TestStringAlias {
    return a
}

export struct TestStruct {
    export a: integer,
    export b: string,
}

function f_struct(a: TestStruct) -> TestStruct {
    return a
}

export type TestStructAlias = TestStruct

function f_struct_alias(a: TestStructAlias) -> TestStructAlias {
    return a
}

function f_uint16(a: uint16) -> uint16 {
    return a
}

export type TestUint16Alias = uint16

function f_uint16_alias(a: TestUint16Alias) -> TestUint16Alias {
    return a
}

function f_uint32(a: uint32) -> uint32 {
    return a
}

export type TestUint32Alias = uint32

function f_uint32_alias(a: TestUint32Alias) -> TestUint32Alias {
    return a
}

function f_uint64(a: uint64) -> uint64 {
    return a
}

export type TestUint64Alias = uint64

function f_uint64_alias(a: TestUint64Alias) -> TestUint64Alias {
    return a
}

function f_uint8(a: uint8) -> uint8 {
    return a
}

export type TestUint8Alias = uint8

function f_uint8_alias(a: TestUint8Alias) -> TestUint8Alias {
    return a
}

function f_uint(a: uint) -> uint {
    return a
}

export type TestUintAlias = uint

function f_uint_alias(a: TestUintAlias) -> TestUintAlias {
    return a
}

function f_uintptr(a: uintptr) -> uintptr {
    return a
}

export type TestUintptrAlias = uintptr

function f_uintptr_alias(a: TestUintptrAlias) -> TestUintptrAlias {
    return a
}

function report_error(property: string, err: Error, mutable t: &testing::T) {
    if err != nil {
        t.common.errorf("%s: %s", property, err)
    }
}

export function test_check_equal(t: &testing::T) {
    report_error("fArray", check_equal(f_array, f_array, nil), t)
    report_error("fArrayAlias", check_equal(f_array_alias, f_array_alias, nil), t)
    report_error("fBool", check_equal(f_bool, f_bool, nil), t)
    report_error("fBoolAlias", check_equal(f_bool_alias, f_bool_alias, nil), t)
    report_error("fFloat32", check_equal(f_float32, f_float32, nil), t)
    report_error("fFloat32Alias", check_equal(f_float32_alias, f_float32_alias, nil), t)
    report_error("fFloat64", check_equal(f_float64, f_float64, nil), t)
    report_error("fFloat64Alias", check_equal(f_float64_alias, f_float64_alias, nil), t)
    report_error("fComplex64", check_equal(f_complex64, f_complex64, nil), t)
    report_error("fComplex64Alias", check_equal(f_complex64_alias, f_complex64_alias, nil), t)
    report_error("fComplex128", check_equal(f_complex128, f_complex128, nil), t)
    report_error("fComplex128Alias", check_equal(f_complex128_alias, f_complex128_alias, nil), t)
    report_error("fInt16", check_equal(f_int16, f_int16, nil), t)
    report_error("fInt16Alias", check_equal(f_int16_alias, f_int16_alias, nil), t)
    report_error("fInt32", check_equal(f_int32, f_int32, nil), t)
    report_error("fInt32Alias", check_equal(f_int32_alias, f_int32_alias, nil), t)
    report_error("fInt64", check_equal(f_int64, f_int64, nil), t)
    report_error("fInt64Alias", check_equal(f_int64_alias, f_int64_alias, nil), t)
    report_error("fInt8", check_equal(f_int8, f_int8, nil), t)
    report_error("fInt8Alias", check_equal(f_int8_alias, f_int8_alias, nil), t)
    report_error("fInt", check_equal(f_int, f_int, nil), t)
    report_error("fIntAlias", check_equal(f_int_alias, f_int_alias, nil), t)
    report_error("fInt32", check_equal(f_int32, f_int32, nil), t)
    report_error("fInt32Alias", check_equal(f_int32_alias, f_int32_alias, nil), t)
    report_error("fMap", check_equal(f_map, f_map, nil), t)
    report_error("fMapAlias", check_equal(f_map_alias, f_map_alias, nil), t)
    report_error("fPtr", check_equal(f_ptr, f_ptr, nil), t)
    report_error("fPtrAlias", check_equal(f_ptr_alias, f_ptr_alias, nil), t)
    report_error("fSlice", check_equal(f_slice, f_slice, nil), t)
    report_error("fSliceAlias", check_equal(f_slice_alias, f_slice_alias, nil), t)
    report_error("fString", check_equal(f_string, f_string, nil), t)
    report_error("fStringAlias", check_equal(f_string_alias, f_string_alias, nil), t)
    report_error("fStruct", check_equal(f_struct, f_struct, nil), t)
    report_error("fStructAlias", check_equal(f_struct_alias, f_struct_alias, nil), t)
    report_error("fUint16", check_equal(f_uint16, f_uint16, nil), t)
    report_error("fUint16Alias", check_equal(f_uint16_alias, f_uint16_alias, nil), t)
    report_error("fUint32", check_equal(f_uint32, f_uint32, nil), t)
    report_error("fUint32Alias", check_equal(f_uint32_alias, f_uint32_alias, nil), t)
    report_error("fUint64", check_equal(f_uint64, f_uint64, nil), t)
    report_error("fUint64Alias", check_equal(f_uint64_alias, f_uint64_alias, nil), t)
    report_error("fUint8", check_equal(f_uint8, f_uint8, nil), t)
    report_error("fUint8Alias", check_equal(f_uint8_alias, f_uint8_alias, nil), t)
    report_error("fUint", check_equal(f_uint, f_uint, nil), t)
    report_error("fUintAlias", check_equal(f_uint_alias, f_uint_alias, nil), t)
    report_error("fUintptr", check_equal(f_uintptr, f_uintptr, nil), t)
    report_error("fUintptrAlias", check_equal(f_uintptr_alias, f_uintptr_alias, nil), t)
}

// This tests that ArbitraryValue is working by checking that all the arbitrary
// values of type MyStruct have x = 42.
struct MyStruct {
    x: integer,
}

export function (m: MyStruct).generate(r: &rand::Rand, _: integer) -> reflect::Value {
    return reflect::value_of(MyStruct { x: 42 })
}

function my_struct_property(in: MyStruct) -> boolean {
    return in.x == 42
}

export function test_check_property(t: &testing::T) {
    report_error("myStructProperty", check(my_struct_property, nil), t)
}

export function test_failure(mutable t: &testing::T) {
    let f = function(x: integer) -> boolean {
        return false
    }
    let mutable err = check(f, nil)
    if err == nil {
        t.common.errorf("Check didn't return an error")
    }
    {
        let (_, ok) = try_as<&CheckError>(err)
        if not ok {
            t.common.errorf("Error was not a CheckError: %s", err)
        }
    }
    err = check_equal(f_uint, f_uint32, nil)
    if err == nil {
        t.common.errorf("#1 CheckEqual didn't return an error")
    }
    {
        let (_, ok) = try_as<SetupError>(err)
        if not ok {
            t.common.errorf("#1 Error was not a SetupError: %s", err)
        }
    }
    err = check_equal(function(x: integer, y: integer) {
    }, function(x: integer) {
    }, nil)
    if err == nil {
        t.common.errorf("#2 CheckEqual didn't return an error")
    }
    {
        let (_, ok) = try_as<SetupError>(err)
        if not ok {
            t.common.errorf("#2 Error was not a SetupError: %s", err)
        }
    }
    err = check_equal(function(x: integer) -> integer {
        return 0
    }, function(x: integer) -> int32 {
        return 0
    }, nil)
    if err == nil {
        t.common.errorf("#3 CheckEqual didn't return an error")
    }
    {
        let (_, ok) = try_as<SetupError>(err)
        if not ok {
            t.common.errorf("#3 Error was not a SetupError: %s", err)
        }
    }
}

// Recursive data structures didn't terminate.
// Issues 8818 and 11148.
export function test_recursive(t: &testing::T) {
    struct R {
        export ptr: &R,
        export slice_p: [&R],
        export slice: [R],
        export map: {integer: R},
        export map_p: {integer: &R},
        export map_r: {&R: &R},
        export slice_map: [{integer: R}],
    }
    let f = function(r: R) -> boolean {
        return true
    }
    check(f, nil)
}

export function test_empty_struct(t: &testing::T) {
    let f = function(_: struct {}) -> boolean {
        return true
    }
    check(f, nil)
}

export struct A {
    export b: &B,
}

export struct B {
    export a: &A,
}

export function test_mutually_recursive(t: &testing::T) {
    let f = function(a: A) -> boolean {
        return true
    }
    check(f, nil)
}

// Some serialization formats (e.g. encoding/pem) cannot distinguish
// between a nil and an empty map or slice, so avoid generating the
// zero value for these.
export function test_non_zero_slice_and_map(mutable t: &testing::T) {
    struct Q {
        export m: {integer: integer},
        export s: [integer],
    }
    let f = function(q: Q) -> boolean {
        return q.m != nil and q.s != nil
    }
    let err = check(f, nil)
    if err != nil {
        t.common.fatal(err)
    }
}

export function test_int64(mutable t: &testing::T) {
    let mutable lo: int64 = 0
    let mutable hi: int64 = 0
    let f = function(x: int64) -> boolean {
        if x < lo {
            lo = x
        }
        if x > hi {
            hi = x
        }
        return true
    }
    let cfg = &Config { max_count: 10000 }
    check(f, cfg)
    if (lo as uint64) >> 62 == 0 or (hi as uint64) >> 62 == 0 {
        t.common.errorf("int64 returned range %#016x,%#016x; does not look like full range", lo, hi)
    }
}
