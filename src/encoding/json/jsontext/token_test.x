// Copyright 2020 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build goexperiment.jsonv2

// Translated from go1.27.5 src/encoding/json/jsontext/token_test.go
module jsontext

import errors
import internal.testenv
import math
import reflect
import strconv
import testing

export function test_token_string_allocations(mutable t: &testing::T) {
    testenv::skip_if_optimization_off(t)
    if testing::cover_mode() != "" {
        t.skip("coverage mode breaks the compiler optimization this depends on")
    }
    let tok = raw_token("\"hello\"")
    let m: {string: boolean} = nil
    let got = testing::allocs_per_run(10, function() {
        if m[tok.string()] {
            panic("never executed")
        }
    }) as integer
    if got > 0 {
        t.errorf("Token.String allocated %d times, want 0", got)
    }
}

export function test_token_accessors(mutable t: &testing::T) {
    struct ValueError<T> {
        export value: T,
        export error: Error,
    }
    struct Token_1 {
        export bool: boolean,
        export string: string,
        export float32: ValueError<float32>,
        export float: ValueError<float>,
        export int: ValueError<int64>,
        export uint: ValueError<uint64>,
        export kind: Kind,
    }
    let neg_zero = math::copysign(0, -1)
    let f32 = function(f32: float32) -> ValueError<float32> {
        return ValueError<float32> { value: f32 }
    }
    let f32er = function(f32: float32) -> ValueError<float32> {
        return ValueError<float32> { value: f32, error: strconv::err_range }
    }
    let f64 = function(f64: float) -> ValueError<float> {
        return ValueError<float> { value: f64 }
    }
    let f64er = function(f64: float) -> ValueError<float> {
        return ValueError<float> { value: f64, error: strconv::err_range }
    }
    let i64 = function(i64: int64) -> ValueError<int64> {
        return ValueError<int64> { value: i64 }
    }
    let i64er = function(i64: int64) -> ValueError<int64> {
        return ValueError<int64> { value: i64, error: strconv::err_range }
    }
    let i64es = function(i64: int64) -> ValueError<int64> {
        return ValueError<int64> { value: i64, error: strconv::err_syntax }
    }
    let u64 = function(u64: uint64) -> ValueError<uint64> {
        return ValueError<uint64> { value: u64 }
    }
    let u64er = function(u64: uint64) -> ValueError<uint64> {
        return ValueError<uint64> { value: u64, error: strconv::err_range }
    }
    let u64es = function(u64: uint64) -> ValueError<uint64> {
        return ValueError<uint64> { value: u64, error: strconv::err_syntax }
    }
    let tests: [struct { in: Token, want: Token_1 }] = [struct { in: Token, want: Token_1 } { in: Token {}, want: Token_1 { string: "<invalid jsontext.Token>" } }, struct { in: Token, want: Token_1 } { in: null, want: Token_1 { string: "null", kind: 'n' } }, struct { in: Token, want: Token_1 } { in: false_val, want: Token_1 { bool: false, string: "false", kind: 'f' } }, struct { in: Token, want: Token_1 } { in: true_val, want: Token_1 { bool: true, string: "true", kind: 't' } }, struct { in: Token, want: Token_1 } { in: bool_val(false), want: Token_1 { bool: false, string: "false", kind: 'f' } }, struct { in: Token, want: Token_1 } { in: bool_val(true), want: Token_1 { bool: true, string: "true", kind: 't' } }, struct { in: Token, want: Token_1 } { in: begin_object, want: Token_1 { string: "{", kind: '{' } }, struct { in: Token, want: Token_1 } { in: end_object, want: Token_1 { string: "}", kind: '}' } }, struct { in: Token, want: Token_1 } { in: begin_array, want: Token_1 { string: "[", kind: '[' } }, struct { in: Token, want: Token_1 } { in: end_array, want: Token_1 { string: "]", kind: ']' } }, struct { in: Token, want: Token_1 } { in: string_val(""), want: Token_1 { string: "", kind: '"' } }, struct { in: Token, want: Token_1 } { in: string_val("hello, world!"), want: Token_1 { string: "hello, world!", kind: '"' } }, struct { in: Token, want: Token_1 } { in: raw_token("\"hello, world!\""), want: Token_1 { string: "hello, world!", kind: '"' } }, struct { in: Token, want: Token_1 } { in: float32_val(0 as float32), want: Token_1 { string: "0", float32: f32(0), float: f64(0), int: i64(0), uint: u64(0), kind: '0' } }, struct { in: Token, want: Token_1 } { in: float32_val(math::copysign(0, -1) as float32), want: Token_1 {
        string: "-0",
        float32: f32(neg_zero as float32),
        float: f64(neg_zero),
        int: i64(0),
        uint: u64es(0),
        kind: '0',
    } }, struct { in: Token, want: Token_1 } { in: float32_val(math::nan() as float32), want: Token_1 { string: "NaN", float32: f32(math::nan() as float32), float: f64(math::nan()), kind: '"' } }, struct { in: Token, want: Token_1 } { in: float32_val(math::inf(+1) as float32), want: Token_1 { string: "Infinity", float32: f32(math::inf(+1) as float32), float: f64(math::inf(+1)), kind: '"' } }, struct { in: Token, want: Token_1 } { in: float32_val(math::inf(-1) as float32), want: Token_1 { string: "-Infinity", float32: f32(math::inf(-1) as float32), float: f64(math::inf(-1)), kind: '"' } }, struct { in: Token, want: Token_1 } { in: float32_val(math::PI as float32), want: Token_1 {
        string: "3.1415927",
        float32: f32(math::PI),
        float: f64(math::PI as float32 as float),
        int: i64es(3),
        uint: u64es(3),
        kind: '0',
    } }, struct { in: Token, want: Token_1 } { in: float32_val((-1 * math::MAX_FLOAT32) as float32), want: Token_1 {
        string: "-3.4028235e+38",
        float32: f32((-1 * math::MAX_FLOAT32) as float32),
        float: f64(-1 * math::MAX_FLOAT32),
        int: i64er(MIN_INT64),
        uint: u64es(MIN_UINT64),
        kind: '0',
    } }, struct { in: Token, want: Token_1 } { in: float32_val((+1 * math::MAX_FLOAT32) as float32), want: Token_1 {
        string: "3.4028235e+38",
        float32: f32((+1 * math::MAX_FLOAT32) as float32),
        float: f64(+1 * math::MAX_FLOAT32),
        int: i64er(MAX_INT64),
        uint: u64er(MAX_UINT64),
        kind: '0',
    } }, struct { in: Token, want: Token_1 } { in: float32_val(123 as float32), want: Token_1 { string: "123", float32: f32(123), float: f64(123), int: i64(123), uint: u64(123), kind: '0' } }, struct { in: Token, want: Token_1 } { in: float_val(0), want: Token_1 { string: "0", float32: f32(0), float: f64(0), int: i64(0), uint: u64(0), kind: '0' } }, struct { in: Token, want: Token_1 } { in: float_val(neg_zero), want: Token_1 {
        string: "-0",
        float32: f32(neg_zero as float32),
        float: f64(neg_zero),
        int: i64(0),
        uint: u64es(0),
        kind: '0',
    } }, struct { in: Token, want: Token_1 } { in: float_val(math::nan()), want: Token_1 {
        string: "NaN",
        float32: f32(math::nan() as float32),
        float: f64(math::nan()),
        int: i64(0),
        uint: u64(0),
        kind: '"',
    } }, struct { in: Token, want: Token_1 } { in: float_val(math::inf(+1)), want: Token_1 { string: "Infinity", float32: f32(math::inf(+1) as float32), float: f64(math::inf(+1)), kind: '"' } }, struct { in: Token, want: Token_1 } { in: float_val(math::inf(-1)), want: Token_1 { string: "-Infinity", float32: f32(math::inf(-1) as float32), float: f64(math::inf(-1)), kind: '"' } }, struct { in: Token, want: Token_1 } { in: float_val(math::PI), want: Token_1 {
        string: "3.141592653589793",
        float32: f32(math::PI),
        float: f64(math::PI),
        int: i64es(3),
        uint: u64es(3),
        kind: '0',
    } }, struct { in: Token, want: Token_1 } { in: float_val(-1 * math::MAX_FLOAT64), want: Token_1 {
        string: "-1.7976931348623157e+308",
        float32: f32er(math::inf(-1) as float32),
        float: f64(-1 * math::MAX_FLOAT64),
        int: i64er(MIN_INT64),
        uint: u64es(MIN_UINT64),
        kind: '0',
    } }, struct { in: Token, want: Token_1 } { in: float_val(+1 * math::MAX_FLOAT64), want: Token_1 {
        string: "1.7976931348623157e+308",
        float32: f32er(math::inf(+1) as float32),
        float: f64(+1 * math::MAX_FLOAT64),
        int: i64er(MAX_INT64),
        uint: u64er(MAX_UINT64),
        kind: '0',
    } }, struct { in: Token, want: Token_1 } { in: float_val(123), want: Token_1 { string: "123", float32: f32(123), float: f64(123), int: i64(123), uint: u64(123), kind: '0' } }, struct { in: Token, want: Token_1 } { in: int_val(MIN_INT64), want: Token_1 {
        string: "-9223372036854775808",
        float32: f32(MIN_INT64),
        float: f64(MIN_INT64),
        int: i64(MIN_INT64),
        uint: u64es(MIN_UINT64),
        kind: '0',
    } }, struct { in: Token, want: Token_1 } { in: int_val(MIN_INT64 + 1), want: Token_1 {
        string: "-9223372036854775807",
        float32: f32(MIN_INT64 + 1),
        float: f64(MIN_INT64 + 1),
        int: i64(MIN_INT64 + 1),
        uint: u64es(MIN_UINT64),
        kind: '0',
    } }, struct { in: Token, want: Token_1 } { in: int_val(-1), want: Token_1 { string: "-1", float32: f32(-1), float: f64(-1), int: i64(-1), uint: u64es(MIN_UINT64), kind: '0' } }, struct { in: Token, want: Token_1 } { in: int_val(0), want: Token_1 { string: "0", float32: f32(0), float: f64(0), int: i64(0), uint: u64(0), kind: '0' } }, struct { in: Token, want: Token_1 } { in: int_val(+1), want: Token_1 { string: "1", float32: f32(+1), float: f64(+1), int: i64(+1), uint: u64(+1), kind: '0' } }, struct { in: Token, want: Token_1 } { in: int_val(MAX_INT64 - 1), want: Token_1 {
        string: "9223372036854775806",
        float32: f32(MAX_INT64 - 1),
        float: f64(MAX_INT64 - 1),
        int: i64(MAX_INT64 - 1),
        uint: u64(MAX_INT64 - 1),
        kind: '0',
    } }, struct { in: Token, want: Token_1 } { in: int_val(MAX_INT64), want: Token_1 {
        string: "9223372036854775807",
        float32: f32(MAX_INT64),
        float: f64(MAX_INT64),
        int: i64(MAX_INT64),
        uint: u64(MAX_INT64),
        kind: '0',
    } }, struct { in: Token, want: Token_1 } { in: uint_val(MIN_UINT64), want: Token_1 { string: "0", kind: '0' } }, struct { in: Token, want: Token_1 } { in: uint_val(MIN_UINT64 + 1), want: Token_1 {
        string: "1",
        float32: f32(MIN_UINT64 + 1),
        float: f64(MIN_UINT64 + 1),
        int: i64(MIN_UINT64 + 1),
        uint: u64(MIN_UINT64 + 1),
        kind: '0',
    } }, struct { in: Token, want: Token_1 } { in: uint_val(MAX_UINT64 - 1), want: Token_1 {
        string: "18446744073709551614",
        float32: f32(MAX_UINT64 - 1),
        float: f64(MAX_UINT64 - 1),
        int: i64er(MAX_INT64),
        uint: u64(MAX_UINT64 - 1),
        kind: '0',
    } }, struct { in: Token, want: Token_1 } { in: uint_val(MAX_UINT64), want: Token_1 {
        string: "18446744073709551615",
        float32: f32(MAX_UINT64 - 1),
        float: f64(MAX_UINT64 - 1),
        int: i64er(MAX_INT64),
        uint: u64(MAX_UINT64),
        kind: '0',
    } }, struct { in: Token, want: Token_1 } { in: raw_token("-0"), want: Token_1 {
        string: "-0",
        float32: f32(neg_zero as float32),
        float: f64(neg_zero),
        int: i64(0),
        uint: u64es(0),
        kind: '0',
    } }, struct { in: Token, want: Token_1 } { in: raw_token("1e1000"), want: Token_1 {
        string: "1e1000",
        float32: f32er(math::inf(+1) as float32),
        float: f64er(math::inf(+1) as float),
        int: i64es(MAX_INT64),
        uint: u64es(MAX_UINT64),
        kind: '0',
    } }, struct { in: Token, want: Token_1 } { in: raw_token("-1e1000"), want: Token_1 {
        string: "-1e1000",
        float32: f32er(math::inf(-1) as float32),
        float: f64er(math::inf(-1) as float),
        int: i64es(MIN_INT64),
        uint: u64es(MIN_UINT64),
        kind: '0',
    } }, struct { in: Token, want: Token_1 } { in: raw_token("0.1"), want: Token_1 { string: "0.1", float32: f32(0.1), float: f64(0.1), int: i64es(0), uint: u64es(0), kind: '0' } }, struct { in: Token, want: Token_1 } { in: raw_token("0.5"), want: Token_1 { string: "0.5", float32: f32(0.5), float: f64(0.5), int: i64es(0), uint: u64es(0), kind: '0' } }, struct { in: Token, want: Token_1 } { in: raw_token("0.9"), want: Token_1 { string: "0.9", float32: f32(0.9), float: f64(0.9), int: i64es(0), uint: u64es(0), kind: '0' } }, struct { in: Token, want: Token_1 } { in: raw_token("1.0"), want: Token_1 { string: "1.0", float32: f32(1.0), float: f64(1.0), int: i64es(1), uint: u64es(1), kind: '0' } }, struct { in: Token, want: Token_1 } { in: raw_token("1.1"), want: Token_1 { string: "1.1", float32: f32(1.1), float: f64(1.1), int: i64es(1), uint: u64es(1), kind: '0' } }, struct { in: Token, want: Token_1 } { in: raw_token("123"), want: Token_1 { string: "123", float32: f32(123), float: f64(123), int: i64(123), uint: u64(123), kind: '0' } }, struct { in: Token, want: Token_1 } { in: raw_token("-0.1"), want: Token_1 { string: "-0.1", float32: f32(-0.1), float: f64(-0.1), int: i64es(0), uint: u64es(0), kind: '0' } }, struct { in: Token, want: Token_1 } { in: raw_token("-0.5"), want: Token_1 { string: "-0.5", float32: f32(-0.5), float: f64(-0.5), int: i64es(0), uint: u64es(0), kind: '0' } }, struct { in: Token, want: Token_1 } { in: raw_token("-0.9"), want: Token_1 { string: "-0.9", float32: f32(-0.9), float: f64(-0.9), int: i64es(0), uint: u64es(0), kind: '0' } }, struct { in: Token, want: Token_1 } { in: raw_token("-1.0"), want: Token_1 { string: "-1.0", float32: f32(-1.0), float: f64(-1.0), int: i64es(-1), uint: u64es(0), kind: '0' } }, struct { in: Token, want: Token_1 } { in: raw_token("-1.1"), want: Token_1 { string: "-1.1", float32: f32(-1.1), float: f64(-1.1), int: i64es(-1), uint: u64es(0), kind: '0' } }, struct { in: Token, want: Token_1 } { in: raw_token("-123"), want: Token_1 { string: "-123", float32: f32(-123), float: f64(-123), int: i64(-123), uint: u64es(0), kind: '0' } }, struct { in: Token, want: Token_1 } { in: raw_token("99999999999999999999"), want: Token_1 {
        string: "99999999999999999999",
        float32: f32(1e20 - 1),
        float: f64(1e20 - 1),
        int: i64er(MAX_INT64),
        uint: u64er(MAX_UINT64),
        kind: '0',
    } }, struct { in: Token, want: Token_1 } { in: raw_token("-99999999999999999999"), want: Token_1 {
        string: "-99999999999999999999",
        float32: f32(-1e20 - 1),
        float: f64(-1e20 - 1),
        int: i64er(MIN_INT64),
        uint: u64es(MIN_UINT64),
        kind: '0',
    } }, struct { in: Token, want: Token_1 } { in: raw_token("3.1415927"), want: Token_1 { string: "3.1415927", float32: f32(math::PI), float: f64(3.1415927), int: i64es(3), uint: u64es(3), kind: '0' } }, struct { in: Token, want: Token_1 } { in: raw_token("3.141592653589793"), want: Token_1 {
        string: "3.141592653589793",
        float32: f32(math::PI),
        float: f64(math::PI),
        int: i64es(3),
        uint: u64es(3),
        kind: '0',
    } }, struct { in: Token, want: Token_1 } { in: raw_token("-9223372036854775807"), want: Token_1 {
        string: "-9223372036854775807",
        float32: f32(-1 << 63),
        float: f64(-1 << 63),
        int: i64(MIN_INT64 + 1),
        uint: u64es(MIN_UINT64),
        kind: '0',
    } }, struct { in: Token, want: Token_1 } { in: raw_token("-9223372036854775808"), want: Token_1 {
        string: "-9223372036854775808",
        float32: f32(-1 << 63),
        float: f64(-1 << 63),
        int: i64(MIN_INT64),
        uint: u64es(MIN_UINT64),
        kind: '0',
    } }, struct { in: Token, want: Token_1 } { in: raw_token("-9223372036854775809"), want: Token_1 {
        string: "-9223372036854775809",
        float32: f32(-1 << 63),
        float: f64(-1 << 63),
        int: i64er(MIN_INT64),
        uint: u64es(MIN_UINT64),
        kind: '0',
    } }, struct { in: Token, want: Token_1 } { in: raw_token("9223372036854775806"), want: Token_1 {
        string: "9223372036854775806",
        float32: f32(1 << 63),
        float: f64(1 << 63),
        int: i64(MAX_INT64 - 1),
        uint: u64(MAX_INT64 - 1),
        kind: '0',
    } }, struct { in: Token, want: Token_1 } { in: raw_token("9223372036854775807"), want: Token_1 {
        string: "9223372036854775807",
        float32: f32(1 << 63),
        float: f64(1 << 63),
        int: i64(MAX_INT64),
        uint: u64(MAX_INT64),
        kind: '0',
    } }, struct { in: Token, want: Token_1 } { in: raw_token("9223372036854775808"), want: Token_1 {
        string: "9223372036854775808",
        float32: f32(1 << 63),
        float: f64(1 << 63),
        int: i64er(MAX_INT64),
        uint: u64(MAX_INT64 + 1),
        kind: '0',
    } }, struct { in: Token, want: Token_1 } { in: raw_token("18446744073709551614"), want: Token_1 {
        string: "18446744073709551614",
        float32: f32(1 << 64),
        float: f64(1 << 64),
        int: i64er(MAX_INT64),
        uint: u64(MAX_UINT64 - 1),
        kind: '0',
    } }, struct { in: Token, want: Token_1 } { in: raw_token("18446744073709551615"), want: Token_1 {
        string: "18446744073709551615",
        float32: f32(1 << 64),
        float: f64(1 << 64),
        int: i64er(MAX_INT64),
        uint: u64(MAX_UINT64),
        kind: '0',
    } }, struct { in: Token, want: Token_1 } { in: raw_token("18446744073709551616"), want: Token_1 {
        string: "18446744073709551616",
        float32: f32(1 << 64),
        float: f64(1 << 64),
        int: i64er(MAX_INT64),
        uint: u64er(MAX_UINT64),
        kind: '0',
    } }, struct { in: Token, want: Token_1 } { in: raw_token("9000000000.0000001"), want: Token_1 {
        string: "9000000000.0000001",
        float32: f32(9000000000.0000001),
        float: f64(9000000000.0000001),
        int: i64es(9e9),
        uint: u64es(9e9),
        kind: '0',
    } }, struct { in: Token, want: Token_1 } { in: raw_token("7.038531e-26"), want: Token_1 {
        string: "7.038531e-26",
        float32: f32(7.038531e-26),
        float: f64(7.038531e-26),
        int: i64es(0),
        uint: u64es(0),
        kind: '0',
    } }, struct { in: Token, want: Token_1 } { in: float32_val(7.038531e-26), want: Token_1 {
        string: "7.038531e-26",
        float32: f32(7.038531e-26),
        float: f64(7.038530691851209e-26),
        int: i64es(0),
        uint: u64es(0),
        kind: '0',
    } }, struct { in: Token, want: Token_1 } { in: float_val(7.038531e-26), want: Token_1 {
        string: "7.038531e-26",
        float32: f32(7.0385313e-26),
        float: f64(7.038531e-26),
        int: i64es(0),
        uint: u64es(0),
        kind: '0',
    } }]
    for tt in tests {
        t.run(tt.in.string(), function(mutable t: &testing::T) {
            let got = Token_1 {
                bool: function() -> boolean {
                    defer function() {
                        recover()
                    }()
                    return tt.in.bool()
                }(),
                string: tt.in.string(),
                float32: function() -> ValueError<float32> {
                    defer function() {
                        recover()
                    }()
                    let (f32, err) = tt.in.float32()
                    return ValueError<float32> { value: f32, error: err }
                }(),
                float: function() -> ValueError<float> {
                    defer function() {
                        recover()
                    }()
                    let (f64, err) = tt.in.float()
                    return ValueError<float> { value: f64, error: err }
                }(),
                int: function() -> ValueError<int64> {
                    defer function() {
                        recover()
                    }()
                    let (i64, err) = tt.in.int()
                    return ValueError<int64> { value: i64, error: err }
                }(),
                uint: function() -> ValueError<uint64> {
                    defer function() {
                        recover()
                    }()
                    let (u64, err) = tt.in.uint()
                    return ValueError<uint64> { value: u64, error: err }
                }(),
                kind: tt.in.kind(),
            }
            if got.bool != tt.want.bool {
                t.errorf("Token(%s).Bool() = %v, want %v", tt.in, got.bool, tt.want.bool)
            }
            if got.string != tt.want.string {
                t.errorf("Token(%s).String() = %v, want %v", tt.in, got.string, tt.want.string)
            }
            if math::float32bits(got.float32.value) != math::float32bits(tt.want.float32.value) or not errors::is(got.float32.error, tt.want.float32.error) {
                t.errorf("Token(%s).Float32() = (%v, %v), want (%v, %v)", tt.in, got.float32.value, got.float32.error, tt.want.float32.value, tt.want.float32.error)
            }
            if math::float64bits(got.float.value) != math::float64bits(tt.want.float.value) or not errors::is(got.float.error, tt.want.float.error) {
                t.errorf("Token(%s).Float() = (%v, %v), want (%v, %v)", tt.in, got.float.value, got.float.error, tt.want.float.value, tt.want.float.error)
            }
            if got.int.value != tt.want.int.value or not errors::is(got.int.error, tt.want.int.error) {
                t.errorf("Token(%s).Int() = (%v, %v), want (%v, %v)", tt.in, got.int.value, got.int.error, tt.want.int.value, tt.want.int.error)
            }
            if got.uint.value != tt.want.uint.value or not errors::is(got.uint.error, tt.want.uint.error) {
                t.errorf("Token(%s).Uint() = (%v, %v), want (%v, %v)", tt.in, got.uint.value, got.uint.error, tt.want.uint.value, tt.want.uint.error)
            }
            if got.kind != tt.want.kind {
                t.errorf("Token(%s).Kind() = %v, want %v", tt.in, got.kind, tt.want.kind)
            }
        })
    }
}

export function test_token_clone(mutable t: &testing::T) {
    let tests: [struct { in: Token, want_exact_raw: boolean }] = [
        struct { in: Token, want_exact_raw: boolean } { in: Token {}, want_exact_raw: true },
        struct { in: Token, want_exact_raw: boolean } { in: null, want_exact_raw: true },
        struct { in: Token, want_exact_raw: boolean } { in: false_val, want_exact_raw: true },
        struct { in: Token, want_exact_raw: boolean } { in: true_val, want_exact_raw: true },
        struct { in: Token, want_exact_raw: boolean } { in: begin_object, want_exact_raw: true },
        struct { in: Token, want_exact_raw: boolean } { in: end_object, want_exact_raw: true },
        struct { in: Token, want_exact_raw: boolean } { in: begin_array, want_exact_raw: true },
        struct { in: Token, want_exact_raw: boolean } { in: end_array, want_exact_raw: true },
        struct { in: Token, want_exact_raw: boolean } { in: string_val("hello, world!"), want_exact_raw: true },
        struct { in: Token, want_exact_raw: boolean } { in: raw_token("\"hello, world!\""), want_exact_raw: false },
        struct { in: Token, want_exact_raw: boolean } { in: float_val(3.14159), want_exact_raw: true },
        struct { in: Token, want_exact_raw: boolean } { in: raw_token("3.14159"), want_exact_raw: false }
    ]
    for tt in tests {
        t.run(tt.in.string(), function(mutable t: &testing::T) {
            let got = tt.in.clone()
            if not reflect::deep_equal(got, tt.in) {
                t.errorf("Token(%s) == Token(%s).Clone() = false, want true", tt.in, tt.in)
            }
            let got_exact_raw = got.raw == tt.in.raw
            if got_exact_raw != tt.want_exact_raw {
                t.errorf("Token(%s).raw == Token(%s).Clone().raw = %v, want %v", tt.in, tt.in, got_exact_raw, tt.want_exact_raw)
            }
        })
    }
}
