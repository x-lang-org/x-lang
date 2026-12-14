// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/internal/strconv/atoi_test.go
module strconv_test

import fmt
import internal.strconv as .
import reflect
import testing

struct ParseUint64Test {
    in: string,
    out: uint64,
    err: Error,
}

let mutable parse_uint64_tests: [ParseUint64Test] = [
    ParseUint64Test { in: "", out: 0, err: ERR_SYNTAX },
    ParseUint64Test { in: "0", out: 0, err: nil },
    ParseUint64Test { in: "1", out: 1, err: nil },
    ParseUint64Test { in: "12345", out: 12345, err: nil },
    ParseUint64Test { in: "012345", out: 12345, err: nil },
    ParseUint64Test { in: "12345x", out: 0, err: ERR_SYNTAX },
    ParseUint64Test { in: "98765432100", out: 98765432100, err: nil },
    ParseUint64Test { in: "18446744073709551615", out: (1 << 64) - 1, err: nil },
    ParseUint64Test { in: "18446744073709551616", out: (1 << 64) - 1, err: ERR_RANGE },
    ParseUint64Test { in: "18446744073709551620", out: (1 << 64) - 1, err: ERR_RANGE },
    ParseUint64Test { in: "1_2_3_4_5", out: 0, err: ERR_SYNTAX },
    ParseUint64Test { in: "_12345", out: 0, err: ERR_SYNTAX },
    ParseUint64Test { in: "1__2345", out: 0, err: ERR_SYNTAX },
    ParseUint64Test { in: "12345_", out: 0, err: ERR_SYNTAX },
    ParseUint64Test { in: "-0", out: 0, err: ERR_SYNTAX },
    ParseUint64Test { in: "-1", out: 0, err: ERR_SYNTAX },
    ParseUint64Test { in: "+1", out: 0, err: ERR_SYNTAX }
]

struct ParseUint64BaseTest {
    in: string,
    base: integer,
    out: uint64,
    err: Error,
}

let mutable parse_uint64_base_tests: [ParseUint64BaseTest] = [
    ParseUint64BaseTest { in: "", base: 0, out: 0, err: ERR_SYNTAX },
    ParseUint64BaseTest { in: "0", base: 0, out: 0, err: nil },
    ParseUint64BaseTest { in: "0x", base: 0, out: 0, err: ERR_SYNTAX },
    ParseUint64BaseTest { in: "0X", base: 0, out: 0, err: ERR_SYNTAX },
    ParseUint64BaseTest { in: "1", base: 0, out: 1, err: nil },
    ParseUint64BaseTest { in: "12345", base: 0, out: 12345, err: nil },
    ParseUint64BaseTest { in: "012345", base: 0, out: 0o12345, err: nil },
    ParseUint64BaseTest { in: "0x12345", base: 0, out: 0x12345, err: nil },
    ParseUint64BaseTest { in: "0X12345", base: 0, out: 0x12345, err: nil },
    ParseUint64BaseTest { in: "12345x", base: 0, out: 0, err: ERR_SYNTAX },
    ParseUint64BaseTest { in: "0xabcdefg123", base: 0, out: 0, err: ERR_SYNTAX },
    ParseUint64BaseTest { in: "123456789abc", base: 0, out: 0, err: ERR_SYNTAX },
    ParseUint64BaseTest { in: "98765432100", base: 0, out: 98765432100, err: nil },
    ParseUint64BaseTest { in: "18446744073709551615", base: 0, out: (1 << 64) - 1, err: nil },
    ParseUint64BaseTest { in: "18446744073709551616", base: 0, out: (1 << 64) - 1, err: ERR_RANGE },
    ParseUint64BaseTest { in: "18446744073709551620", base: 0, out: (1 << 64) - 1, err: ERR_RANGE },
    ParseUint64BaseTest { in: "0xFFFFFFFFFFFFFFFF", base: 0, out: (1 << 64) - 1, err: nil },
    ParseUint64BaseTest { in: "0x10000000000000000", base: 0, out: (1 << 64) - 1, err: ERR_RANGE },
    ParseUint64BaseTest { in: "01777777777777777777777", base: 0, out: (1 << 64) - 1, err: nil },
    ParseUint64BaseTest { in: "01777777777777777777778", base: 0, out: 0, err: ERR_SYNTAX },
    ParseUint64BaseTest { in: "02000000000000000000000", base: 0, out: (1 << 64) - 1, err: ERR_RANGE },
    ParseUint64BaseTest { in: "0200000000000000000000", base: 0, out: 1 << 61, err: nil },
    ParseUint64BaseTest { in: "0b", base: 0, out: 0, err: ERR_SYNTAX },
    ParseUint64BaseTest { in: "0B", base: 0, out: 0, err: ERR_SYNTAX },
    ParseUint64BaseTest { in: "0b101", base: 0, out: 5, err: nil },
    ParseUint64BaseTest { in: "0B101", base: 0, out: 5, err: nil },
    ParseUint64BaseTest { in: "0o", base: 0, out: 0, err: ERR_SYNTAX },
    ParseUint64BaseTest { in: "0O", base: 0, out: 0, err: ERR_SYNTAX },
    ParseUint64BaseTest { in: "0o377", base: 0, out: 255, err: nil },
    ParseUint64BaseTest { in: "0O377", base: 0, out: 255, err: nil },
    ParseUint64BaseTest { in: "1_2_3_4_5", base: 0, out: 12345, err: nil },
    ParseUint64BaseTest { in: "_12345", base: 0, out: 0, err: ERR_SYNTAX },
    ParseUint64BaseTest { in: "1__2345", base: 0, out: 0, err: ERR_SYNTAX },
    ParseUint64BaseTest { in: "12345_", base: 0, out: 0, err: ERR_SYNTAX },
    ParseUint64BaseTest { in: "1_2_3_4_5", base: 10, out: 0, err: ERR_SYNTAX },
    ParseUint64BaseTest { in: "_12345", base: 10, out: 0, err: ERR_SYNTAX },
    ParseUint64BaseTest { in: "1__2345", base: 10, out: 0, err: ERR_SYNTAX },
    ParseUint64BaseTest { in: "12345_", base: 10, out: 0, err: ERR_SYNTAX },
    ParseUint64BaseTest { in: "0x_1_2_3_4_5", base: 0, out: 0x12345, err: nil },
    ParseUint64BaseTest { in: "_0x12345", base: 0, out: 0, err: ERR_SYNTAX },
    ParseUint64BaseTest { in: "0x__12345", base: 0, out: 0, err: ERR_SYNTAX },
    ParseUint64BaseTest { in: "0x1__2345", base: 0, out: 0, err: ERR_SYNTAX },
    ParseUint64BaseTest { in: "0x1234__5", base: 0, out: 0, err: ERR_SYNTAX },
    ParseUint64BaseTest { in: "0x12345_", base: 0, out: 0, err: ERR_SYNTAX },
    ParseUint64BaseTest { in: "1_2_3_4_5", base: 16, out: 0, err: ERR_SYNTAX },
    ParseUint64BaseTest { in: "_12345", base: 16, out: 0, err: ERR_SYNTAX },
    ParseUint64BaseTest { in: "1__2345", base: 16, out: 0, err: ERR_SYNTAX },
    ParseUint64BaseTest { in: "1234__5", base: 16, out: 0, err: ERR_SYNTAX },
    ParseUint64BaseTest { in: "12345_", base: 16, out: 0, err: ERR_SYNTAX },
    ParseUint64BaseTest { in: "0_1_2_3_4_5", base: 0, out: 0o12345, err: nil },
    ParseUint64BaseTest { in: "_012345", base: 0, out: 0, err: ERR_SYNTAX },
    ParseUint64BaseTest { in: "0__12345", base: 0, out: 0, err: ERR_SYNTAX },
    ParseUint64BaseTest { in: "01234__5", base: 0, out: 0, err: ERR_SYNTAX },
    ParseUint64BaseTest { in: "012345_", base: 0, out: 0, err: ERR_SYNTAX },
    ParseUint64BaseTest { in: "0o_1_2_3_4_5", base: 0, out: 0o12345, err: nil },
    ParseUint64BaseTest { in: "_0o12345", base: 0, out: 0, err: ERR_SYNTAX },
    ParseUint64BaseTest { in: "0o__12345", base: 0, out: 0, err: ERR_SYNTAX },
    ParseUint64BaseTest { in: "0o1234__5", base: 0, out: 0, err: ERR_SYNTAX },
    ParseUint64BaseTest { in: "0o12345_", base: 0, out: 0, err: ERR_SYNTAX },
    ParseUint64BaseTest { in: "0_1_2_3_4_5", base: 8, out: 0, err: ERR_SYNTAX },
    ParseUint64BaseTest { in: "_012345", base: 8, out: 0, err: ERR_SYNTAX },
    ParseUint64BaseTest { in: "0__12345", base: 8, out: 0, err: ERR_SYNTAX },
    ParseUint64BaseTest { in: "01234__5", base: 8, out: 0, err: ERR_SYNTAX },
    ParseUint64BaseTest { in: "012345_", base: 8, out: 0, err: ERR_SYNTAX },
    ParseUint64BaseTest { in: "0b_1_0_1", base: 0, out: 5, err: nil },
    ParseUint64BaseTest { in: "_0b101", base: 0, out: 0, err: ERR_SYNTAX },
    ParseUint64BaseTest { in: "0b__101", base: 0, out: 0, err: ERR_SYNTAX },
    ParseUint64BaseTest { in: "0b1__01", base: 0, out: 0, err: ERR_SYNTAX },
    ParseUint64BaseTest { in: "0b10__1", base: 0, out: 0, err: ERR_SYNTAX },
    ParseUint64BaseTest { in: "0b101_", base: 0, out: 0, err: ERR_SYNTAX },
    ParseUint64BaseTest { in: "1_0_1", base: 2, out: 0, err: ERR_SYNTAX },
    ParseUint64BaseTest { in: "_101", base: 2, out: 0, err: ERR_SYNTAX },
    ParseUint64BaseTest { in: "1_01", base: 2, out: 0, err: ERR_SYNTAX },
    ParseUint64BaseTest { in: "10_1", base: 2, out: 0, err: ERR_SYNTAX },
    ParseUint64BaseTest { in: "101_", base: 2, out: 0, err: ERR_SYNTAX }
]

struct ParseInt64Test {
    in: string,
    out: int64,
    err: Error,
}

let mutable parse_int64_tests: [ParseInt64Test] = [
    ParseInt64Test { in: "", out: 0, err: ERR_SYNTAX },
    ParseInt64Test { in: "0", out: 0, err: nil },
    ParseInt64Test { in: "-0", out: 0, err: nil },
    ParseInt64Test { in: "+0", out: 0, err: nil },
    ParseInt64Test { in: "1", out: 1, err: nil },
    ParseInt64Test { in: "-1", out: -1, err: nil },
    ParseInt64Test { in: "+1", out: 1, err: nil },
    ParseInt64Test { in: "12345", out: 12345, err: nil },
    ParseInt64Test { in: "-12345", out: -12345, err: nil },
    ParseInt64Test { in: "012345", out: 12345, err: nil },
    ParseInt64Test { in: "-012345", out: -12345, err: nil },
    ParseInt64Test { in: "98765432100", out: 98765432100, err: nil },
    ParseInt64Test { in: "-98765432100", out: -98765432100, err: nil },
    ParseInt64Test { in: "9223372036854775807", out: (1 << 63) - 1, err: nil },
    ParseInt64Test { in: "-9223372036854775807", out: -((1 << 63) - 1), err: nil },
    ParseInt64Test { in: "9223372036854775808", out: (1 << 63) - 1, err: ERR_RANGE },
    ParseInt64Test { in: "-9223372036854775808", out: -1 << 63, err: nil },
    ParseInt64Test { in: "9223372036854775809", out: (1 << 63) - 1, err: ERR_RANGE },
    ParseInt64Test { in: "-9223372036854775809", out: -1 << 63, err: ERR_RANGE },
    ParseInt64Test { in: "-1_2_3_4_5", out: 0, err: ERR_SYNTAX },
    ParseInt64Test { in: "-_12345", out: 0, err: ERR_SYNTAX },
    ParseInt64Test { in: "_12345", out: 0, err: ERR_SYNTAX },
    ParseInt64Test { in: "1__2345", out: 0, err: ERR_SYNTAX },
    ParseInt64Test { in: "12345_", out: 0, err: ERR_SYNTAX },
    ParseInt64Test { in: "123%45", out: 0, err: ERR_SYNTAX }
]

struct ParseInt64BaseTest {
    in: string,
    base: integer,
    out: int64,
    err: Error,
}

let mutable parse_int64_base_tests: [ParseInt64BaseTest] = [ParseInt64BaseTest { in: "", base: 0, out: 0, err: ERR_SYNTAX }, ParseInt64BaseTest { in: "0", base: 0, out: 0, err: nil }, ParseInt64BaseTest { in: "-0", base: 0, out: 0, err: nil }, ParseInt64BaseTest { in: "1", base: 0, out: 1, err: nil }, ParseInt64BaseTest { in: "-1", base: 0, out: -1, err: nil }, ParseInt64BaseTest { in: "12345", base: 0, out: 12345, err: nil }, ParseInt64BaseTest { in: "-12345", base: 0, out: -12345, err: nil }, ParseInt64BaseTest { in: "012345", base: 0, out: 0o12345, err: nil }, ParseInt64BaseTest { in: "-012345", base: 0, out: -0o12345, err: nil }, ParseInt64BaseTest { in: "0x12345", base: 0, out: 0x12345, err: nil }, ParseInt64BaseTest { in: "-0X12345", base: 0, out: -0x12345, err: nil }, ParseInt64BaseTest { in: "12345x", base: 0, out: 0, err: ERR_SYNTAX }, ParseInt64BaseTest { in: "-12345x", base: 0, out: 0, err: ERR_SYNTAX }, ParseInt64BaseTest { in: "98765432100", base: 0, out: 98765432100, err: nil }, ParseInt64BaseTest { in: "-98765432100", base: 0, out: -98765432100, err: nil }, ParseInt64BaseTest { in: "9223372036854775807", base: 0, out: (1 << 63) - 1, err: nil }, ParseInt64BaseTest { in: "-9223372036854775807", base: 0, out: -((1 << 63) - 1), err: nil }, ParseInt64BaseTest { in: "9223372036854775808", base: 0, out: (1 << 63) - 1, err: ERR_RANGE }, ParseInt64BaseTest { in: "-9223372036854775808", base: 0, out: -1 << 63, err: nil }, ParseInt64BaseTest { in: "9223372036854775809", base: 0, out: (1 << 63) - 1, err: ERR_RANGE }, ParseInt64BaseTest { in: "-9223372036854775809", base: 0, out: -1 << 63, err: ERR_RANGE }, ParseInt64BaseTest { in: "g", base: 17, out: 16, err: nil }, ParseInt64BaseTest { in: "10", base: 25, out: 25, err: nil }, ParseInt64BaseTest {
    in: "holycow",
    base: 35,
    out: (((((17 * 35 + 24) * 35 + 21) * 35 + 34) * 35 + 12) * 35 + 24) * 35 + 32,
    err: nil,
}, ParseInt64BaseTest {
    in: "holycow",
    base: 36,
    out: (((((17 * 36 + 24) * 36 + 21) * 36 + 34) * 36 + 12) * 36 + 24) * 36 + 32,
    err: nil,
}, ParseInt64BaseTest { in: "0", base: 2, out: 0, err: nil }, ParseInt64BaseTest { in: "-1", base: 2, out: -1, err: nil }, ParseInt64BaseTest { in: "1010", base: 2, out: 10, err: nil }, ParseInt64BaseTest { in: "1000000000000000", base: 2, out: 1 << 15, err: nil }, ParseInt64BaseTest {
    in: "111111111111111111111111111111111111111111111111111111111111111",
    base: 2,
    out: (1 << 63) - 1,
    err: nil,
}, ParseInt64BaseTest {
    in: "1000000000000000000000000000000000000000000000000000000000000000",
    base: 2,
    out: (1 << 63) - 1,
    err: ERR_RANGE,
}, ParseInt64BaseTest {
    in: "-1000000000000000000000000000000000000000000000000000000000000000",
    base: 2,
    out: -1 << 63,
    err: nil,
}, ParseInt64BaseTest {
    in: "-1000000000000000000000000000000000000000000000000000000000000001",
    base: 2,
    out: -1 << 63,
    err: ERR_RANGE,
}, ParseInt64BaseTest { in: "-10", base: 8, out: -8, err: nil }, ParseInt64BaseTest { in: "57635436545", base: 8, out: 0o57635436545, err: nil }, ParseInt64BaseTest { in: "100000000", base: 8, out: 1 << 24, err: nil }, ParseInt64BaseTest { in: "10", base: 16, out: 16, err: nil }, ParseInt64BaseTest { in: "-123456789abcdef", base: 16, out: -0x123456789abcdef, err: nil }, ParseInt64BaseTest { in: "7fffffffffffffff", base: 16, out: (1 << 63) - 1, err: nil }, ParseInt64BaseTest { in: "-0x_1_2_3_4_5", base: 0, out: -0x12345, err: nil }, ParseInt64BaseTest { in: "0x_1_2_3_4_5", base: 0, out: 0x12345, err: nil }, ParseInt64BaseTest { in: "-_0x12345", base: 0, out: 0, err: ERR_SYNTAX }, ParseInt64BaseTest { in: "_-0x12345", base: 0, out: 0, err: ERR_SYNTAX }, ParseInt64BaseTest { in: "_0x12345", base: 0, out: 0, err: ERR_SYNTAX }, ParseInt64BaseTest { in: "0x__12345", base: 0, out: 0, err: ERR_SYNTAX }, ParseInt64BaseTest { in: "0x1__2345", base: 0, out: 0, err: ERR_SYNTAX }, ParseInt64BaseTest { in: "0x1234__5", base: 0, out: 0, err: ERR_SYNTAX }, ParseInt64BaseTest { in: "0x12345_", base: 0, out: 0, err: ERR_SYNTAX }, ParseInt64BaseTest { in: "-0_1_2_3_4_5", base: 0, out: -0o12345, err: nil }, ParseInt64BaseTest { in: "0_1_2_3_4_5", base: 0, out: 0o12345, err: nil }, ParseInt64BaseTest { in: "-_012345", base: 0, out: 0, err: ERR_SYNTAX }, ParseInt64BaseTest { in: "_-012345", base: 0, out: 0, err: ERR_SYNTAX }, ParseInt64BaseTest { in: "_012345", base: 0, out: 0, err: ERR_SYNTAX }, ParseInt64BaseTest { in: "0__12345", base: 0, out: 0, err: ERR_SYNTAX }, ParseInt64BaseTest { in: "01234__5", base: 0, out: 0, err: ERR_SYNTAX }, ParseInt64BaseTest { in: "012345_", base: 0, out: 0, err: ERR_SYNTAX }, ParseInt64BaseTest { in: "+0xf", base: 0, out: 0xf, err: nil }, ParseInt64BaseTest { in: "-0xf", base: 0, out: -0xf, err: nil }, ParseInt64BaseTest { in: "0x+f", base: 0, out: 0, err: ERR_SYNTAX }, ParseInt64BaseTest { in: "0x-f", base: 0, out: 0, err: ERR_SYNTAX }]

struct ParseUint32Test {
    in: string,
    out: uint32,
    err: Error,
}

let mutable parse_uint32_tests: [ParseUint32Test] = [
    ParseUint32Test { in: "", out: 0, err: ERR_SYNTAX },
    ParseUint32Test { in: "0", out: 0, err: nil },
    ParseUint32Test { in: "1", out: 1, err: nil },
    ParseUint32Test { in: "12345", out: 12345, err: nil },
    ParseUint32Test { in: "012345", out: 12345, err: nil },
    ParseUint32Test { in: "12345x", out: 0, err: ERR_SYNTAX },
    ParseUint32Test { in: "987654321", out: 987654321, err: nil },
    ParseUint32Test { in: "4294967295", out: (1 << 32) - 1, err: nil },
    ParseUint32Test { in: "4294967296", out: (1 << 32) - 1, err: ERR_RANGE },
    ParseUint32Test { in: "1_2_3_4_5", out: 0, err: ERR_SYNTAX },
    ParseUint32Test { in: "_12345", out: 0, err: ERR_SYNTAX },
    ParseUint32Test { in: "_12345", out: 0, err: ERR_SYNTAX },
    ParseUint32Test { in: "1__2345", out: 0, err: ERR_SYNTAX },
    ParseUint32Test { in: "12345_", out: 0, err: ERR_SYNTAX }
]

struct ParseInt32Test {
    in: string,
    out: int32,
    err: Error,
}

let mutable parse_int32_tests: [ParseInt32Test] = [
    ParseInt32Test { in: "", out: 0, err: ERR_SYNTAX },
    ParseInt32Test { in: "0", out: 0, err: nil },
    ParseInt32Test { in: "-0", out: 0, err: nil },
    ParseInt32Test { in: "1", out: 1, err: nil },
    ParseInt32Test { in: "-1", out: -1, err: nil },
    ParseInt32Test { in: "12345", out: 12345, err: nil },
    ParseInt32Test { in: "-12345", out: -12345, err: nil },
    ParseInt32Test { in: "012345", out: 12345, err: nil },
    ParseInt32Test { in: "-012345", out: -12345, err: nil },
    ParseInt32Test { in: "12345x", out: 0, err: ERR_SYNTAX },
    ParseInt32Test { in: "-12345x", out: 0, err: ERR_SYNTAX },
    ParseInt32Test { in: "987654321", out: 987654321, err: nil },
    ParseInt32Test { in: "-987654321", out: -987654321, err: nil },
    ParseInt32Test { in: "2147483647", out: (1 << 31) - 1, err: nil },
    ParseInt32Test { in: "-2147483647", out: -((1 << 31) - 1), err: nil },
    ParseInt32Test { in: "2147483648", out: (1 << 31) - 1, err: ERR_RANGE },
    ParseInt32Test { in: "-2147483648", out: -1 << 31, err: nil },
    ParseInt32Test { in: "2147483649", out: (1 << 31) - 1, err: ERR_RANGE },
    ParseInt32Test { in: "-2147483649", out: -1 << 31, err: ERR_RANGE },
    ParseInt32Test { in: "-1_2_3_4_5", out: 0, err: ERR_SYNTAX },
    ParseInt32Test { in: "-_12345", out: 0, err: ERR_SYNTAX },
    ParseInt32Test { in: "_12345", out: 0, err: ERR_SYNTAX },
    ParseInt32Test { in: "1__2345", out: 0, err: ERR_SYNTAX },
    ParseInt32Test { in: "12345_", out: 0, err: ERR_SYNTAX },
    ParseInt32Test { in: "123%45", out: 0, err: ERR_SYNTAX }
]

struct NumErrorTest {
    num: string,
    want: string,
}

let num_error_tests: [NumErrorTest] = [NumErrorTest { num: "0", want: "strconv.ParseFloat: parsing \"0\": failed" }, NumErrorTest { num: "`", want: "strconv.ParseFloat: parsing \"`\": failed" }, NumErrorTest { num: "1\x00.2", want: "strconv.ParseFloat: parsing \"1\\x00.2\": failed" }]

export function test_parse_uint32(mutable t: &testing::T) {
    for i in 0..<parse_uint32_tests.length() {
        let test = &parse_uint32_tests[i]
        let (out, err) = parse_uint(test.in, 10, 32)
        if test.out as uint64 != out or not reflect::deep_equal(test.err, err) {
            t.common.errorf("ParseUint(%q, 10, 32) = %v, %v want %v, %v", test.in, out, err, test.out, test.err)
        }
    }
}

export function test_parse_uint64(mutable t: &testing::T) {
    for i in 0..<parse_uint64_tests.length() {
        let test = &parse_uint64_tests[i]
        let (out, err) = parse_uint(test.in, 10, 64)
        if test.out != out or not reflect::deep_equal(test.err, err) {
            t.common.errorf("ParseUint(%q, 10, 64) = %v, %v want %v, %v", test.in, out, err, test.out, test.err)
        }
    }
}

export function test_parse_uint64_base(mutable t: &testing::T) {
    for i in 0..<parse_uint64_base_tests.length() {
        let test = &parse_uint64_base_tests[i]
        let (out, err) = parse_uint(test.in, test.base, 64)
        if test.out != out or not reflect::deep_equal(test.err, err) {
            t.common.errorf("ParseUint(%q, %v, 64) = %v, %v want %v, %v", test.in, test.base, out, err, test.out, test.err)
        }
    }
}

export function test_parse_int32(mutable t: &testing::T) {
    for i in 0..<parse_int32_tests.length() {
        let test = &parse_int32_tests[i]
        let (out, err) = parse_int(test.in, 10, 32)
        if test.out as int64 != out or not reflect::deep_equal(test.err, err) {
            t.common.errorf("ParseInt(%q, 10 ,32) = %v, %v want %v, %v", test.in, out, err, test.out, test.err)
        }
    }
}

export function test_parse_int64(mutable t: &testing::T) {
    for i in 0..<parse_int64_tests.length() {
        let test = &parse_int64_tests[i]
        let (out, err) = parse_int(test.in, 10, 64)
        if test.out != out or not reflect::deep_equal(test.err, err) {
            t.common.errorf("ParseInt(%q, 10, 64) = %v, %v want %v, %v", test.in, out, err, test.out, test.err)
        }
    }
}

export function test_parse_int64_base(mutable t: &testing::T) {
    for i in 0..<parse_int64_base_tests.length() {
        let test = &parse_int64_base_tests[i]
        let (out, err) = parse_int(test.in, test.base, 64)
        if test.out != out or not reflect::deep_equal(test.err, err) {
            t.common.errorf("ParseInt(%q, %v, 64) = %v, %v want %v, %v", test.in, test.base, out, err, test.out, test.err)
        }
    }
}

export function test_parse_uint(mutable t: &testing::T) {
    when INT_SIZE is {
        32 => {
            for i in 0..<parse_uint32_tests.length() {
                let test = &parse_uint32_tests[i]
                let (out, err) = parse_uint(test.in, 10, 0)
                if test.out as uint64 != out or not reflect::deep_equal(test.err, err) {
                    t.common.errorf("ParseUint(%q, 10, 0) = %v, %v want %v, %v", test.in, out, err, test.out, test.err)
                }
            }
        }
        64 => {
            for i in 0..<parse_uint64_tests.length() {
                let test = &parse_uint64_tests[i]
                let (out, err) = parse_uint(test.in, 10, 0)
                if test.out != out or not reflect::deep_equal(test.err, err) {
                    t.common.errorf("ParseUint(%q, 10, 0) = %v, %v want %v, %v", test.in, out, err, test.out, test.err)
                }
            }
        }
    }
}

export function test_parse_int(mutable t: &testing::T) {
    when INT_SIZE is {
        32 => {
            for i in 0..<parse_int32_tests.length() {
                let test = &parse_int32_tests[i]
                let (out, err) = parse_int(test.in, 10, 0)
                if test.out as int64 != out or not reflect::deep_equal(test.err, err) {
                    t.common.errorf("ParseInt(%q, 10, 0) = %v, %v want %v, %v", test.in, out, err, test.out, test.err)
                }
            }
        }
        64 => {
            for i in 0..<parse_int64_tests.length() {
                let test = &parse_int64_tests[i]
                let (out, err) = parse_int(test.in, 10, 0)
                if test.out != out or not reflect::deep_equal(test.err, err) {
                    t.common.errorf("ParseInt(%q, 10, 0) = %v, %v want %v, %v", test.in, out, err, test.out, test.err)
                }
            }
        }
    }
}

export function test_atoi(mutable t: &testing::T) {
    when INT_SIZE is {
        32 => {
            for i in 0..<parse_int32_tests.length() {
                let test = &parse_int32_tests[i]
                let (out, err) = atoi(test.in)
                if out != test.out as integer or err != test.err {
                    t.common.errorf("Atoi(%q) = %v, %v, want %v, %v", test.in, out, err, test.out, test.err)
                }
            }
        }
        64 => {
            for i in 0..<parse_int64_tests.length() {
                let test = &parse_int64_tests[i]
                let (out, err) = atoi(test.in)
                if out as int64 != test.out or err != test.err {
                    t.common.errorf("Atoi(%q) = %v, %v, want %v, %v", test.in, out, err, test.out, test.err)
                }
            }
        }
    }
}

struct ParseErrorTest {
    arg: integer,
    err: Error,
}

let mutable parse_bit_size_tests: [ParseErrorTest] = [ParseErrorTest { arg: -1, err: ERR_BIT_SIZE }, ParseErrorTest { arg: 0, err: nil }, ParseErrorTest { arg: 64, err: nil }, ParseErrorTest { arg: 65, err: ERR_BIT_SIZE }]

let mutable parse_base_tests: [ParseErrorTest] = [
    ParseErrorTest { arg: -1, err: ERR_BASE }, ParseErrorTest { arg: 0, err: nil },
    ParseErrorTest { arg: 1, err: ERR_BASE }, ParseErrorTest { arg: 2, err: nil },
    ParseErrorTest { arg: 36, err: nil }, ParseErrorTest { arg: 37, err: ERR_BASE }
]

function equal_error(a: Error, b: Error) -> boolean {
    if a == nil {
        return b == nil
    }
    if b == nil {
        return a == nil
    }
    return a.error() == b.error()
}

export function test_parse_int_bit_size(mutable t: &testing::T) {
    for i in 0..<parse_bit_size_tests.length() {
        let test = &parse_bit_size_tests[i]
        let (_, err) = parse_int("0", 0, test.arg)
        if err != test.err {
            t.common.errorf("ParseInt(\"0\", 0, %v) = 0, %v want 0, %v", test.arg, err, test.err)
        }
    }
}

export function test_parse_uint_bit_size(mutable t: &testing::T) {
    for i in 0..<parse_bit_size_tests.length() {
        let test = &parse_bit_size_tests[i]
        let (_, err) = parse_uint("0", 0, test.arg)
        if err != test.err {
            t.common.errorf("ParseUint(\"0\", 0, %v) = 0, %v want 0, %v", test.arg, err, test.err)
        }
    }
}

export function test_parse_int_base(mutable t: &testing::T) {
    for i in 0..<parse_base_tests.length() {
        let test = &parse_base_tests[i]
        let (_, err) = parse_int("0", test.arg, 0)
        if err != test.err {
            t.common.errorf("ParseInt(\"0\", %v, 0) = 0, %v want 0, %v", test.arg, err, test.err)
        }
    }
}

export function test_parse_uint_base(mutable t: &testing::T) {
    for i in 0..<parse_base_tests.length() {
        let test = &parse_base_tests[i]
        let (_, err) = parse_uint("0", test.arg, 0)
        if err != test.err {
            t.common.errorf("ParseUint(\"0\", %v, 0) = 0, %v want 0, %v", test.arg, err, test.err)
        }
    }
}

export function benchmark_parse_int(mutable b: &testing::B) {
    b.run("Pos", function(b: &testing::B) {
        benchmark_parse_int_inner(b, 1)
    })
    b.run("Neg", function(b: &testing::B) {
        benchmark_parse_int_inner(b, -1)
    })
}

struct BenchCase {
    name: string,
    num: int64,
}

function benchmark_parse_int_inner(mutable b: &testing::B, neg: integer) {
    let cases: [BenchCase] = [
        BenchCase { name: "7bit", num: (1 << 7) - 1 },
        BenchCase { name: "26bit", num: (1 << 26) - 1 },
        BenchCase { name: "31bit", num: (1 << 31) - 1 },
        BenchCase { name: "56bit", num: (1 << 56) - 1 },
        BenchCase { name: "63bit", num: (1 << 63) - 1 }
    ]
    for cs in cases {
        b.run(cs.name, function(b: &testing::B) {
            let s = fmt::sprintf("%d", cs.num * (neg as int64))
            {
                let mutable i = 0
                while i < b.n {
                    let (out, _) = parse_int(s, 10, 64)
                    bench_sink += out as integer
                    i += 1
                }
            }
        })
    }
}

export function benchmark_atoi(mutable b: &testing::B) {
    b.run("Pos", function(b: &testing::B) {
        benchmark_atoi_inner(b, 1)
    })
    b.run("Neg", function(b: &testing::B) {
        benchmark_atoi_inner(b, -1)
    })
}

function benchmark_atoi_inner(mutable b: &testing::B, neg: integer) {
    let mutable cases: [BenchCase] = [BenchCase { name: "7bit", num: (1 << 7) - 1 }, BenchCase { name: "26bit", num: (1 << 26) - 1 }, BenchCase { name: "31bit", num: (1 << 31) - 1 }]
    if INT_SIZE == 64 {
        cases = cases.extend([BenchCase { name: "56bit", num: (1 << 56) - 1 }, BenchCase { name: "63bit", num: (1 << 63) - 1 }])
    }
    for cs in cases {
        b.run(cs.name, function(b: &testing::B) {
            let s = fmt::sprintf("%d", cs.num * (neg as int64))
            {
                let mutable i = 0
                while i < b.n {
                    let (out, _) = atoi(s)
                    bench_sink += out
                    i += 1
                }
            }
        })
    }
}
