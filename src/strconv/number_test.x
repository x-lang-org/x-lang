// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Note: These tests are focused mainly on generating the right errors.
// The extensive numerical tests are in ../internal/strconv.
// Add new tests there instead of here whenever possible.

// Translated from go1.27.5 src/strconv/number_test.go
module strconv_test

import bytes
import errors
import math
import math.cmplx
import reflect
import strconv as .
import testing

struct AtobTest {
    in: string,
    out: boolean,
    err: Error,
}

let atobtests: [AtobTest] = [
    AtobTest { in: "", out: false, err: err_syntax },
    AtobTest { in: "asdf", out: false, err: err_syntax },
    AtobTest { in: "0", out: false, err: nil }, AtobTest { in: "false", out: false, err: nil },
    AtobTest { in: "true", out: true, err: nil }
]

export function test_parse_bool(mutable t: &testing::T) {
    for test in atobtests {
        let (b, e) = parse_bool(test.in)
        if test.err != nil {
            if e == nil {
                t.common.errorf("ParseBool(%s) = nil; want %s", test.in, test.err)
            } else {
                if (assert_as<&NumError>(e)).err != test.err {
                    t.common.errorf("ParseBool(%s) = %s; want %s", test.in, e, test.err)
                }
            }
        } else {
            if e != nil {
                t.common.errorf("ParseBool(%s) = %s; want nil", test.in, e)
            }
            if b != test.out {
                t.common.errorf("ParseBool(%s) = %t; want %t", test.in, b, test.out)
            }
        }
    }
}

let bool_string = { true: "true", false: "false" }

export function test_format_bool(mutable t: &testing::T) {
    for (b, s) in bool_string {
        {
            let f = format_bool(b)
            if f != s {
                t.common.errorf("FormatBool(%v) = %q; want %q", b, f, s)
            }
        }
    }
}

struct AppendBoolTest {
    b: boolean,
    in: [byte],
    out: [byte],
}

let append_bool_tests: [AppendBoolTest] = [AppendBoolTest { b: true, in: "foo " as [byte], out: "foo true" as [byte] }, AppendBoolTest { b: false, in: "foo " as [byte], out: "foo false" as [byte] }]

export function test_append_bool(mutable t: &testing::T) {
    for test in append_bool_tests {
        let b = append_bool(test.in, test.b)
        if not bytes::equal(b, test.out) {
            t.common.errorf("AppendBool(%q, %v) = %q; want %q", test.in, test.b, b, test.out)
        }
    }
}

let infp0 = complex(math::inf(+1), 0)

let infm0 = complex(math::inf(-1), 0)

let inf0p = complex(0, math::inf(+1))

let inf0m = complex(0, math::inf(-1))

let infpp = complex(math::inf(+1), math::inf(+1))

let infpm = complex(math::inf(+1), math::inf(-1))

let infmp = complex(math::inf(-1), math::inf(+1))

let infmm = complex(math::inf(-1), math::inf(-1))

struct AtocTest {
    in: string,
    out: complex64,
    err: Error,
}

export function test_parse_complex(mutable t: &testing::T) {
    let mutable tests: [AtocTest] = [
        AtocTest { in: "", out: 0, err: err_syntax },
        AtocTest { in: " ", out: 0, err: err_syntax },
        AtocTest { in: "(", out: 0, err: err_syntax },
        AtocTest { in: ")", out: 0, err: err_syntax },
        AtocTest { in: "i", out: 0, err: err_syntax },
        AtocTest { in: "+i", out: 0, err: err_syntax },
        AtocTest { in: "-i", out: 0, err: err_syntax },
        AtocTest { in: "1I", out: 0, err: err_syntax },
        AtocTest { in: "10  + 5i", out: 0, err: err_syntax },
        AtocTest { in: "3+", out: 0, err: err_syntax },
        AtocTest { in: "3+5", out: 0, err: err_syntax },
        AtocTest { in: "3+5+5i", out: 0, err: err_syntax },
        AtocTest { in: "()", out: 0, err: err_syntax },
        AtocTest { in: "(i)", out: 0, err: err_syntax }, AtocTest { in: "(0)", out: 0, err: nil },
        AtocTest { in: "(1i)", out: 1i, err: nil },
        AtocTest { in: "(3.0+5.5i)", out: 3.0 + 5.5i, err: nil },
        AtocTest { in: "(1)+1i", out: 0, err: err_syntax },
        AtocTest { in: "(3.0+5.5i", out: 0, err: err_syntax },
        AtocTest { in: "3.0+5.5i)", out: 0, err: err_syntax },
        AtocTest { in: "NaN", out: complex(math::nan(), 0), err: nil },
        AtocTest { in: "NANi", out: complex(0, math::nan()), err: nil },
        AtocTest { in: "nan+nAni", out: complex(math::nan(), math::nan()), err: nil },
        AtocTest { in: "+NaN", out: 0, err: err_syntax },
        AtocTest { in: "-NaN", out: 0, err: err_syntax },
        AtocTest { in: "NaN-NaNi", out: 0, err: err_syntax },
        AtocTest { in: "Inf", out: infp0, err: nil },
        AtocTest { in: "+inf", out: infp0, err: nil },
        AtocTest { in: "-inf", out: infm0, err: nil },
        AtocTest { in: "Infinity", out: infp0, err: nil },
        AtocTest { in: "+INFINITY", out: infp0, err: nil },
        AtocTest { in: "-infinity", out: infm0, err: nil },
        AtocTest { in: "+infi", out: inf0p, err: nil },
        AtocTest { in: "0-infinityi", out: inf0m, err: nil },
        AtocTest { in: "Inf+Infi", out: infpp, err: nil },
        AtocTest { in: "+Inf-Infi", out: infpm, err: nil },
        AtocTest { in: "-Infinity+Infi", out: infmp, err: nil },
        AtocTest { in: "inf-inf", out: 0, err: err_syntax },
        AtocTest { in: "0", out: 0, err: nil }, AtocTest { in: "0i", out: 0, err: nil },
        AtocTest { in: "-0.0i", out: 0, err: nil }, AtocTest { in: "0+0.0i", out: 0, err: nil },
        AtocTest { in: "0e+0i", out: 0, err: nil }, AtocTest { in: "0e-0+0i", out: 0, err: nil },
        AtocTest { in: "-0.0-0.0i", out: 0, err: nil },
        AtocTest { in: "0e+012345", out: 0, err: nil },
        AtocTest { in: "0x0p+012345i", out: 0, err: nil },
        AtocTest { in: "0x0.00p-012345i", out: 0, err: nil },
        AtocTest { in: "+0e-0+0e-0i", out: 0, err: nil },
        AtocTest { in: "0e+0+0e+0i", out: 0, err: nil },
        AtocTest { in: "-0e+0-0e+0i", out: 0, err: nil },
        AtocTest { in: "0.1", out: 0.1, err: nil },
        AtocTest { in: "0.1i", out: 0 + 0.1i, err: nil },
        AtocTest { in: "0.123", out: 0.123, err: nil },
        AtocTest { in: "0.123i", out: 0 + 0.123i, err: nil },
        AtocTest { in: "0.123+0.123i", out: 0.123 + 0.123i, err: nil },
        AtocTest { in: "99", out: 99, err: nil }, AtocTest { in: "+99", out: 99, err: nil },
        AtocTest { in: "-99", out: -99, err: nil }, AtocTest { in: "+1i", out: 1i, err: nil },
        AtocTest { in: "-1i", out: -1i, err: nil },
        AtocTest { in: "+3+1i", out: 3 + 1i, err: nil },
        AtocTest { in: "30+3i", out: 30 + 3i, err: nil },
        AtocTest { in: "+3e+3-3e+3i", out: 3e+3 - 3e+3i, err: nil },
        AtocTest { in: "+3e+3+3e+3i", out: 3e+3 + 3e+3i, err: nil },
        AtocTest { in: "+3e+3+3e+3i+", out: 0, err: err_syntax },
        AtocTest { in: "0.1", out: 0.1, err: nil },
        AtocTest { in: "0.1i", out: 0 + 0.1i, err: nil },
        AtocTest { in: "0.1_2_3", out: 0.123, err: nil },
        AtocTest { in: "+0x_3p3i", out: 0x3p3i, err: nil },
        AtocTest { in: "0_0+0x_0p0i", out: 0, err: nil },
        AtocTest { in: "0x_10.3p-8+0x3p3i", out: 0x10.3p-8 + 0x3p3i, err: nil },
        AtocTest { in: "+0x_1_0.3p-8+0x_3_0p3i", out: 0x10.3p-8 + 0x30p3i, err: nil },
        AtocTest { in: "0x1_0.3p+8-0x_3p3i", out: 0x10.3p+8 - 0x3p3i, err: nil },
        AtocTest { in: "0x10.3p-8+0x3p3i", out: 0x10.3p-8 + 0x3p3i, err: nil },
        AtocTest { in: "+0x10.3p-8+0x3p3i", out: 0x10.3p-8 + 0x3p3i, err: nil },
        AtocTest { in: "0x10.3p+8-0x3p3i", out: 0x10.3p+8 - 0x3p3i, err: nil },
        AtocTest { in: "0x1p0", out: 1, err: nil }, AtocTest { in: "0x1p1", out: 2, err: nil },
        AtocTest { in: "0x1p-1", out: 0.5, err: nil },
        AtocTest { in: "0x1ep-1", out: 15, err: nil },
        AtocTest { in: "-0x1ep-1", out: -15, err: nil },
        AtocTest { in: "-0x2p3", out: -16, err: nil },
        AtocTest { in: "0x1e2", out: 0, err: err_syntax },
        AtocTest { in: "1p2", out: 0, err: err_syntax },
        AtocTest { in: "0x1e2i", out: 0, err: err_syntax },
        AtocTest { in: "+0x1p1024", out: infp0, err: err_range },
        AtocTest { in: "-0x1p1024", out: infm0, err: err_range },
        AtocTest { in: "+0x1p1024i", out: inf0p, err: err_range },
        AtocTest { in: "-0x1p1024i", out: inf0m, err: err_range },
        AtocTest { in: "+0x1p1024+0x1p1024i", out: infpp, err: err_range },
        AtocTest { in: "+0x1p1024-0x1p1024i", out: infpm, err: err_range },
        AtocTest { in: "-0x1p1024+0x1p1024i", out: infmp, err: err_range },
        AtocTest { in: "-0x1p1024-0x1p1024i", out: infmm, err: err_range },
        AtocTest { in: "+0x1.fffffffffffff7fffp1023+0x1.fffffffffffff7fffp1023i", out: 1.7976931348623157e+308 + 1.7976931348623157e+308i, err: nil },
        AtocTest { in: "+0x1.fffffffffffff7fffp1023-0x1.fffffffffffff7fffp1023i", out: 1.7976931348623157e+308 - 1.7976931348623157e+308i, err: nil },
        AtocTest { in: "-0x1.fffffffffffff7fffp1023+0x1.fffffffffffff7fffp1023i", out: -1.7976931348623157e+308 + 1.7976931348623157e+308i, err: nil },
        AtocTest { in: "-0x1.fffffffffffff7fffp1023-0x1.fffffffffffff7fffp1023i", out: -1.7976931348623157e+308 - 1.7976931348623157e+308i, err: nil },
        AtocTest { in: "+0x1.fffffffffffff8p1023", out: infp0, err: err_range },
        AtocTest { in: "-0x1fffffffffffff.8p+971", out: infm0, err: err_range },
        AtocTest { in: "+0x1.fffffffffffff8p1023i", out: inf0p, err: err_range },
        AtocTest { in: "-0x1fffffffffffff.8p+971i", out: inf0m, err: err_range },
        AtocTest { in: "+0x1.fffffffffffff8p1023+0x1.fffffffffffff8p1023i", out: infpp, err: err_range },
        AtocTest { in: "+0x1.fffffffffffff8p1023-0x1.fffffffffffff8p1023i", out: infpm, err: err_range },
        AtocTest { in: "-0x1fffffffffffff.8p+971+0x1fffffffffffff.8p+971i", out: infmp, err: err_range },
        AtocTest { in: "-0x1fffffffffffff8p+967-0x1fffffffffffff8p+967i", out: infmm, err: err_range },
        AtocTest { in: "1e308+1e308i", out: 1e+308 + 1e+308i, err: nil },
        AtocTest { in: "2e308+2e308i", out: infpp, err: err_range },
        AtocTest { in: "1e309+1e309i", out: infpp, err: err_range },
        AtocTest { in: "0x1p1025+0x1p1025i", out: infpp, err: err_range },
        AtocTest { in: "2e308", out: infp0, err: err_range },
        AtocTest { in: "1e309", out: infp0, err: err_range },
        AtocTest { in: "0x1p1025", out: infp0, err: err_range },
        AtocTest { in: "2e308i", out: inf0p, err: err_range },
        AtocTest { in: "1e309i", out: inf0p, err: err_range },
        AtocTest { in: "0x1p1025i", out: inf0p, err: err_range },
        AtocTest { in: "+1e310+1e310i", out: infpp, err: err_range },
        AtocTest { in: "+1e310-1e310i", out: infpm, err: err_range },
        AtocTest { in: "-1e310+1e310i", out: infmp, err: err_range },
        AtocTest { in: "-1e310-1e310i", out: infmm, err: err_range },
        AtocTest { in: "1e-4294967296", out: 0, err: nil },
        AtocTest { in: "1e-4294967296i", out: 0, err: nil },
        AtocTest { in: "1e-4294967296+1i", out: 1i, err: nil },
        AtocTest { in: "1+1e-4294967296i", out: 1, err: nil },
        AtocTest { in: "1e-4294967296+1e-4294967296i", out: 0, err: nil },
        AtocTest { in: "1e+4294967296", out: infp0, err: err_range },
        AtocTest { in: "1e+4294967296i", out: inf0p, err: err_range },
        AtocTest { in: "1e+4294967296+1e+4294967296i", out: infpp, err: err_range },
        AtocTest { in: "1e+4294967296-1e+4294967296i", out: infpm, err: err_range }
    ]
    for i in 0..<tests.length() {
        let mutable test = &tests[i]
        if test.err != nil {
            test.err = &NumError { func: "ParseComplex", num: test.in, err: test.err }
        }
        let (got, err) = parse_complex(test.in, 128)
        if not reflect::deep_equal(err, test.err) {
            t.common.fatalf("ParseComplex(%q, 128) = %v, %v; want %v, %v", test.in, got, err, test.out, test.err)
        }
        if not (cmplx::is_nan(test.out) and cmplx::is_nan(got)) and got != test.out {
            t.common.fatalf("ParseComplex(%q, 128) = %v, %v; want %v, %v", test.in, got, err, test.out, test.err)
        }
        if test.out as complex32 as complex64 == test.out {
            let (got, err) = parse_complex(test.in, 64)
            if not reflect::deep_equal(err, test.err) {
                t.common.fatalf("ParseComplex(%q, 64) = %v, %v; want %v, %v", test.in, got, err, test.out, test.err)
            }
            let got64 = got as complex32
            if got64 as complex64 != test.out {
                t.common.fatalf("ParseComplex(%q, 64) = %v, %v; want %v, %v", test.in, got, err, test.out, test.err)
            }
        }
    }
}

// Issue 42297: allow ParseComplex(s, not_32_or_64) for legacy reasons
export function test_parse_complex_incorrect_bit_size(mutable t: &testing::T) {
    const S = "1.5e308+1.0e307i"
    const WANT = 1.5e308 + 1.0e307i
    for bit_size in [0, 10, 100, 256] {
        let (c, err) = parse_complex(S, bit_size)
        if err != nil {
            t.common.fatalf("ParseComplex(%q, %d) gave error %s", S, bit_size, err)
        }
        if c != WANT {
            t.common.fatalf("ParseComplex(%q, %d) = %g (expected %g)", S, bit_size, c, WANT)
        }
    }
}

struct AtofTest {
    in: string,
    out: string,
    err: Error,
}

let mutable atoftests: [AtofTest] = [
    AtofTest { in: "", out: "0", err: err_syntax },
    AtofTest { in: "1.25", out: "1.25", err: nil }, AtofTest { in: "+1", out: "1", err: nil },
    AtofTest { in: "1x", out: "0", err: err_syntax },
    AtofTest { in: "1.1.", out: "0", err: err_syntax },
    AtofTest { in: "1e23", out: "1e+23", err: nil },
    AtofTest { in: "1E23", out: "1e+23", err: nil },
    AtofTest { in: "0x1fFe2.p0", out: "131042", err: nil },
    AtofTest { in: "0x1fFe2.P0", out: "131042", err: nil },
    AtofTest { in: "-0x2p3", out: "-16", err: nil },
    AtofTest { in: "0x0.fp4", out: "15", err: nil },
    AtofTest { in: "0x0.fp0", out: "0.9375", err: nil },
    AtofTest { in: "0x1e2", out: "0", err: err_syntax },
    AtofTest { in: "1p2", out: "0", err: err_syntax },
    AtofTest { in: "0x1p1024", out: "+Inf", err: err_range },
    AtofTest { in: "-0x1p1024", out: "-Inf", err: err_range },
    AtofTest { in: "0x1.fffffffffffff7fffp1023", out: "1.7976931348623157e+308", err: nil },
    AtofTest { in: "-0x1.fffffffffffff7fffp1023", out: "-1.7976931348623157e+308", err: nil },
    AtofTest { in: "1.797693134862315808e308", out: "+Inf", err: err_range },
    AtofTest { in: "-1.797693134862315808e308", out: "-Inf", err: err_range }
]

function init() {
    for i in 0..<atoftests.length() {
        let mutable test = &atoftests[i]
        if test.err != nil {
            test.err = &NumError { func: "ParseFloat", num: test.in, err: test.err }
        }
    }
}

export function test_atof(mutable t: &testing::T) {
    {
        let mutable i = 0
        while i < atoftests.length() {
            let test = &atoftests[i]
            let (out, err) = parse_float(test.in, 64)
            let outs = format_float(out, 'g', -1, 64)
            if outs != test.out or not reflect::deep_equal(err, test.err) {
                t.common.errorf("ParseFloat(%v, 64) = %v, %v want %v, %v", test.in, out, err, test.out, test.err)
            }
            if out as float32 as float == out {
                let (out, err) = parse_float(test.in, 32)
                let out32 = out as float32
                if out32 as float != out {
                    t.common.errorf("ParseFloat(%v, 32) = %v, not a float32 (closest is %v)", test.in, out, out32 as float)
                    i += 1
                    continue
                }
                let outs = format_float(out32 as float, 'g', -1, 32)
                if outs != test.out or not reflect::deep_equal(err, test.err) {
                    t.common.errorf("ParseFloat(%v, 32) = %v, %v want %v, %v  # %v", test.in, out32, err, test.out, test.err, out)
                }
            }
            i += 1
        }
    }
}

struct ParseUint64Test {
    in: string,
    out: uint64,
    err: Error,
}

let mutable parse_uint64_tests: [ParseUint64Test] = [
    ParseUint64Test { in: "", out: 0, err: err_syntax },
    ParseUint64Test { in: "0", out: 0, err: nil },
    ParseUint64Test { in: "1", out: 1, err: nil },
    ParseUint64Test { in: "12345", out: 12345, err: nil },
    ParseUint64Test { in: "012345", out: 12345, err: nil },
    ParseUint64Test { in: "18446744073709551616", out: (1 << 64) - 1, err: err_range },
    ParseUint64Test { in: "-1", out: 0, err: err_syntax }
]

struct ParseUint64BaseTest {
    in: string,
    base: integer,
    out: uint64,
    err: Error,
}

let mutable parse_uint64_base_tests: [ParseUint64BaseTest] = [
    ParseUint64BaseTest { in: "", base: 0, out: 0, err: err_syntax },
    ParseUint64BaseTest { in: "0", base: 0, out: 0, err: nil },
    ParseUint64BaseTest { in: "1", base: 0, out: 1, err: nil },
    ParseUint64BaseTest { in: "-1", base: 0, out: 0, err: err_syntax },
    ParseUint64BaseTest { in: "12345", base: 0, out: 12345, err: nil },
    ParseUint64BaseTest { in: "012345", base: 0, out: 0o12345, err: nil },
    ParseUint64BaseTest { in: "18446744073709551616", base: 0, out: (1 << 64) - 1, err: err_range },
    ParseUint64BaseTest { in: "0b", base: 0, out: 0, err: err_syntax },
    ParseUint64BaseTest { in: "101", base: 2, out: 5, err: nil },
    ParseUint64BaseTest { in: "101_", base: 2, out: 0, err: err_syntax }
]

struct ParseInt64Test {
    in: string,
    out: int64,
    err: Error,
}

let mutable parse_int64_tests: [ParseInt64Test] = [
    ParseInt64Test { in: "", out: 0, err: err_syntax },
    ParseInt64Test { in: "0", out: 0, err: nil }, ParseInt64Test { in: "1", out: 1, err: nil },
    ParseInt64Test { in: "-1", out: -1, err: nil },
    ParseInt64Test { in: "12345", out: 12345, err: nil },
    ParseInt64Test { in: "9223372036854775808", out: (1 << 63) - 1, err: err_range },
    ParseInt64Test { in: "123%45", out: 0, err: err_syntax }
]

struct ParseInt64BaseTest {
    in: string,
    base: integer,
    out: int64,
    err: Error,
}

let mutable parse_int64_base_tests: [ParseInt64BaseTest] = [
    ParseInt64BaseTest { in: "", base: 0, out: 0, err: err_syntax },
    ParseInt64BaseTest { in: "0", base: 0, out: 0, err: nil },
    ParseInt64BaseTest { in: "1", base: 0, out: 1, err: nil },
    ParseInt64BaseTest { in: "-1", base: 0, out: -1, err: nil },
    ParseInt64BaseTest { in: "12345", base: 0, out: 12345, err: nil },
    ParseInt64BaseTest { in: "12345", base: 9, out: 8303, err: nil },
    ParseInt64BaseTest { in: "012345", base: 0, out: 0o12345, err: nil },
    ParseInt64BaseTest { in: "9223372036854775808", base: 10, out: (1 << 63) - 1, err: err_range },
    ParseInt64BaseTest { in: "0b", base: 0, out: 0, err: err_syntax },
    ParseInt64BaseTest { in: "101", base: 2, out: 5, err: nil },
    ParseInt64BaseTest { in: "101_", base: 2, out: 0, err: err_syntax }
]

struct ParseUint32Test {
    in: string,
    out: uint32,
    err: Error,
}

let mutable parse_uint32_tests: [ParseUint32Test] = [
    ParseUint32Test { in: "", out: 0, err: err_syntax },
    ParseUint32Test { in: "0", out: 0, err: nil },
    ParseUint32Test { in: "1", out: 1, err: nil },
    ParseUint32Test { in: "12345", out: 12345, err: nil },
    ParseUint32Test { in: "12345x", out: 0, err: err_syntax },
    ParseUint32Test { in: "987654321", out: 987654321, err: nil },
    ParseUint32Test { in: "4294967296", out: (1 << 32) - 1, err: err_range },
    ParseUint32Test { in: "1_2_3_4_5", out: 0, err: err_syntax },
    ParseUint32Test { in: "12345_", out: 0, err: err_syntax }
]

struct ParseInt32Test {
    in: string,
    out: int32,
    err: Error,
}

let mutable parse_int32_tests: [ParseInt32Test] = [
    ParseInt32Test { in: "", out: 0, err: err_syntax },
    ParseInt32Test { in: "0", out: 0, err: nil },
    ParseInt32Test { in: "-0", out: 0, err: nil },
    ParseInt32Test { in: "1", out: 1, err: nil },
    ParseInt32Test { in: "-1", out: -1, err: nil },
    ParseInt32Test { in: "12345", out: 12345, err: nil },
    ParseInt32Test { in: "-12345", out: -12345, err: nil },
    ParseInt32Test { in: "2147483648", out: (1 << 31) - 1, err: err_range },
    ParseInt32Test { in: "12345_", out: 0, err: err_syntax }
]

struct NumErrorTest {
    num: string,
    want: string,
}

let num_error_tests: [NumErrorTest] = [NumErrorTest { num: "0", want: "strconv.ParseFloat: parsing \"0\": failed" }, NumErrorTest { num: "`", want: "strconv.ParseFloat: parsing \"`\": failed" }, NumErrorTest { num: "1\x00.2", want: "strconv.ParseFloat: parsing \"1\\x00.2\": failed" }]

function init() {
    for i in 0..<parse_uint64_tests.length() {
        let mutable test = &parse_uint64_tests[i]
        if test.err != nil {
            test.err = &NumError { func: "ParseUint", num: test.in, err: test.err }
        }
    }
    for i in 0..<parse_uint64_base_tests.length() {
        let mutable test = &parse_uint64_base_tests[i]
        if test.err != nil {
            test.err = &NumError { func: "ParseUint", num: test.in, err: test.err }
        }
    }
    for i in 0..<parse_int64_tests.length() {
        let mutable test = &parse_int64_tests[i]
        if test.err != nil {
            test.err = &NumError { func: "ParseInt", num: test.in, err: test.err }
        }
    }
    for i in 0..<parse_int64_base_tests.length() {
        let mutable test = &parse_int64_base_tests[i]
        if test.err != nil {
            test.err = &NumError { func: "ParseInt", num: test.in, err: test.err }
        }
    }
    for i in 0..<parse_uint32_tests.length() {
        let mutable test = &parse_uint32_tests[i]
        if test.err != nil {
            test.err = &NumError { func: "ParseUint", num: test.in, err: test.err }
        }
    }
    for i in 0..<parse_int32_tests.length() {
        let mutable test = &parse_int32_tests[i]
        if test.err != nil {
            test.err = &NumError { func: "ParseInt", num: test.in, err: test.err }
        }
    }
}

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
                let mutable test_err: Error = nil
                if test.err != nil {
                    test_err = &NumError { func: "Atoi", num: test.in, err: (assert_as<&NumError>(test.err)).err }
                }
                if test.out as integer != out or not reflect::deep_equal(test_err, err) {
                    t.common.errorf("Atoi(%q) = %v, %v want %v, %v", test.in, out, err, test.out, test_err)
                }
            }
        }
        64 => {
            for i in 0..<parse_int64_tests.length() {
                let test = &parse_int64_tests[i]
                let (out, err) = atoi(test.in)
                let mutable test_err: Error = nil
                if test.err != nil {
                    test_err = &NumError { func: "Atoi", num: test.in, err: (assert_as<&NumError>(test.err)).err }
                }
                if test.out != out as int64 or not reflect::deep_equal(test_err, err) {
                    t.common.errorf("Atoi(%q) = %v, %v want %v, %v", test.in, out, err, test.out, test_err)
                }
            }
        }
    }
}

function bit_size_err_stub(name: string, bit_size: integer) -> Error {
    return bit_size_error(name, "0", bit_size)
}

function base_err_stub(name: string, base: integer) -> Error {
    return base_error(name, "0", base)
}

function no_err_stub(name: string, arg: integer) -> Error {
    return nil
}

struct ParseErrorTest {
    arg: integer,
    err_stub: (string, integer) -> Error,
}

let mutable parse_bit_size_tests: [ParseErrorTest] = [ParseErrorTest { arg: -1, err_stub: bit_size_err_stub }, ParseErrorTest { arg: 0, err_stub: no_err_stub }, ParseErrorTest { arg: 64, err_stub: no_err_stub }, ParseErrorTest { arg: 65, err_stub: bit_size_err_stub }]

let mutable parse_base_tests: [ParseErrorTest] = [
    ParseErrorTest { arg: -1, err_stub: base_err_stub },
    ParseErrorTest { arg: 0, err_stub: no_err_stub },
    ParseErrorTest { arg: 1, err_stub: base_err_stub },
    ParseErrorTest { arg: 2, err_stub: no_err_stub },
    ParseErrorTest { arg: 36, err_stub: no_err_stub },
    ParseErrorTest { arg: 37, err_stub: base_err_stub }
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
        let test_err = test.err_stub("ParseInt", test.arg)
        let (_, err) = parse_int("0", 0, test.arg)
        if not equal_error(test_err, err) {
            t.common.errorf("ParseInt(\"0\", 0, %v) = 0, %v want 0, %v", test.arg, err, test_err)
        }
    }
}

export function test_parse_uint_bit_size(mutable t: &testing::T) {
    for i in 0..<parse_bit_size_tests.length() {
        let test = &parse_bit_size_tests[i]
        let test_err = test.err_stub("ParseUint", test.arg)
        let (_, err) = parse_uint("0", 0, test.arg)
        if not equal_error(test_err, err) {
            t.common.errorf("ParseUint(\"0\", 0, %v) = 0, %v want 0, %v", test.arg, err, test_err)
        }
    }
}

export function test_parse_int_base(mutable t: &testing::T) {
    for i in 0..<parse_base_tests.length() {
        let test = &parse_base_tests[i]
        let test_err = test.err_stub("ParseInt", test.arg)
        let (_, err) = parse_int("0", test.arg, 0)
        if not equal_error(test_err, err) {
            t.common.errorf("ParseInt(\"0\", %v, 0) = 0, %v want 0, %v", test.arg, err, test_err)
        }
    }
}

export function test_parse_uint_base(mutable t: &testing::T) {
    for i in 0..<parse_base_tests.length() {
        let test = &parse_base_tests[i]
        let test_err = test.err_stub("ParseUint", test.arg)
        let (_, err) = parse_uint("0", test.arg, 0)
        if not equal_error(test_err, err) {
            t.common.errorf("ParseUint(\"0\", %v, 0) = 0, %v want 0, %v", test.arg, err, test_err)
        }
    }
}

export function test_num_error(mutable t: &testing::T) {
    for test in num_error_tests {
        let mutable err = &NumError { func: "ParseFloat", num: test.num, err: errors::new("failed") }
        {
            let got = err.error()
            if got != test.want {
                t.common.errorf("(&NumError{\"ParseFloat\", %q, \"failed\"}).Error() = %v, want %v", test.num, got, test.want)
            }
        }
    }
}

export function test_num_error_unwrap(mutable t: &testing::T) {
    let err = &NumError { err: err_syntax }
    if not errors::is(err, err_syntax) {
        t.common.error("errors.Is failed, wanted success")
    }
}

export function test_format_complex(mutable t: &testing::T) {
    let tests: [struct { c: complex64, fmt: byte, prec: integer, bit_size: integer, out: string }] = [struct { c: complex64, fmt: byte, prec: integer, bit_size: integer, out: string } {
        c: 1 + 2i,
        fmt: 'g',
        prec: -1,
        bit_size: 128,
        out: "(1+2i)",
    }, struct { c: complex64, fmt: byte, prec: integer, bit_size: integer, out: string } {
        c: 3 - 4i,
        fmt: 'g',
        prec: -1,
        bit_size: 128,
        out: "(3-4i)",
    }, struct { c: complex64, fmt: byte, prec: integer, bit_size: integer, out: string } {
        c: -5 + 6i,
        fmt: 'g',
        prec: -1,
        bit_size: 128,
        out: "(-5+6i)",
    }, struct { c: complex64, fmt: byte, prec: integer, bit_size: integer, out: string } {
        c: -7 - 8i,
        fmt: 'g',
        prec: -1,
        bit_size: 128,
        out: "(-7-8i)",
    }, struct { c: complex64, fmt: byte, prec: integer, bit_size: integer, out: string } {
        c: 3.14159 + 0.00123i,
        fmt: 'e',
        prec: 3,
        bit_size: 128,
        out: "(3.142e+00+1.230e-03i)",
    }, struct { c: complex64, fmt: byte, prec: integer, bit_size: integer, out: string } {
        c: 3.14159 + 0.00123i,
        fmt: 'f',
        prec: 3,
        bit_size: 128,
        out: "(3.142+0.001i)",
    }, struct { c: complex64, fmt: byte, prec: integer, bit_size: integer, out: string } {
        c: 3.14159 + 0.00123i,
        fmt: 'g',
        prec: 3,
        bit_size: 128,
        out: "(3.14+0.00123i)",
    }, struct { c: complex64, fmt: byte, prec: integer, bit_size: integer, out: string } {
        c: 1.2345678901234567 + 9.876543210987654i,
        fmt: 'f',
        prec: -1,
        bit_size: 128,
        out: "(1.2345678901234567+9.876543210987654i)",
    }, struct { c: complex64, fmt: byte, prec: integer, bit_size: integer, out: string } {
        c: 1.2345678901234567 + 9.876543210987654i,
        fmt: 'f',
        prec: -1,
        bit_size: 64,
        out: "(1.2345679+9.876543i)",
    }]
    for test in tests {
        let out = format_complex(test.c, test.fmt, test.prec, test.bit_size)
        if out != test.out {
            t.common.fatalf("FormatComplex(%v, %q, %d, %d) = %q; want %q", test.c, test.fmt, test.prec, test.bit_size, out, test.out)
        }
    }
}

export function test_format_complex_invalid_bit_size(mutable t: &testing::T) {
    defer function() {
        {
            let r = recover()
            if r == nil {
                t.common.fatalf("expected panic due to invalid bitSize")
            }
        }
    }()
    _ = format_complex(1 + 2i, 'g', -1, 100)
}

struct Itob64Test {
    in: int64,
    base: integer,
    out: string,
}

let itob64tests: [Itob64Test] = [
    Itob64Test { in: 0, base: 10, out: "0" }, Itob64Test { in: 1, base: 10, out: "1" },
    Itob64Test { in: -1, base: 10, out: "-1" },
    Itob64Test { in: 12345678, base: 10, out: "12345678" },
    Itob64Test { in: -1 << 63, base: 10, out: "-9223372036854775808" },
    Itob64Test { in: 16, base: 17, out: "g" }, Itob64Test { in: 25, base: 25, out: "10" },
    Itob64Test { in: (((((17 * 36 + 24) * 36 + 21) * 36 + 34) * 36 + 12) * 36 + 24) * 36 + 32, base: 36, out: "holycow" }
]

export function test_itoa(mutable t: &testing::T) {
    for test in itob64tests {
        let s = format_int(test.in, test.base)
        if s != test.out {
            t.common.errorf("FormatInt(%v, %v) = %v want %v", test.in, test.base, s, test.out)
        }
        let x = append_int("abc" as [byte], test.in, test.base)
        if x as string != "abc" + test.out {
            t.common.errorf("AppendInt(%q, %v, %v) = %q want %v", "abc", test.in, test.base, x, test.out)
        }
        if test.in >= 0 {
            let s = format_uint(test.in as uint64, test.base)
            if s != test.out {
                t.common.errorf("FormatUint(%v, %v) = %v want %v", test.in, test.base, s, test.out)
            }
            let x = append_uint(nil, test.in as uint64, test.base)
            if x as string != test.out {
                t.common.errorf("AppendUint(%q, %v, %v) = %q want %v", "abc", test.in as uint64, test.base, x, test.out)
            }
        }
        if test.base == 10 and test.in as integer as int64 == test.in {
            let s = itoa(test.in as integer)
            if s != test.out {
                t.common.errorf("Itoa(%v) = %v want %v", test.in, s, test.out)
            }
        }
    }
    defer function() {
        {
            let r = recover()
            if r == nil {
                t.common.fatalf("expected panic due to illegal base")
            }
        }
    }()
    format_uint(12345678, 1)
}

struct Uitob64Test {
    in: uint64,
    base: integer,
    out: string,
}

let uitob64tests: [Uitob64Test] = [
    Uitob64Test { in: (1 << 63) - 1, base: 10, out: "9223372036854775807" },
    Uitob64Test { in: 1 << 63, base: 10, out: "9223372036854775808" },
    Uitob64Test { in: (1 << 63) + 1, base: 10, out: "9223372036854775809" },
    Uitob64Test { in: (1 << 64) - 2, base: 10, out: "18446744073709551614" },
    Uitob64Test { in: (1 << 64) - 1, base: 10, out: "18446744073709551615" },
    Uitob64Test { in: (1 << 64) - 1, base: 2, out: "1111111111111111111111111111111111111111111111111111111111111111" }
]

export function test_uitoa(mutable t: &testing::T) {
    for test in uitob64tests {
        let s = format_uint(test.in, test.base)
        if s != test.out {
            t.common.errorf("FormatUint(%v, %v) = %v want %v", test.in, test.base, s, test.out)
        }
        let x = append_uint("abc" as [byte], test.in, test.base)
        if x as string != "abc" + test.out {
            t.common.errorf("AppendUint(%q, %v, %v) = %q want %v", "abc", test.in, test.base, x, test.out)
        }
    }
}

let varlen_uints: [struct { in: uint64, out: string }] = [
    struct { in: uint64, out: string } { in: 1, out: "1" },
    struct { in: uint64, out: string } { in: 12, out: "12" },
    struct { in: uint64, out: string } { in: 123, out: "123" },
    struct { in: uint64, out: string } { in: 1234, out: "1234" },
    struct { in: uint64, out: string } { in: 12345, out: "12345" },
    struct { in: uint64, out: string } { in: 123456, out: "123456" },
    struct { in: uint64, out: string } { in: 1234567, out: "1234567" },
    struct { in: uint64, out: string } { in: 12345678, out: "12345678" },
    struct { in: uint64, out: string } { in: 123456789, out: "123456789" },
    struct { in: uint64, out: string } { in: 1234567890, out: "1234567890" },
    struct { in: uint64, out: string } { in: 12345678901, out: "12345678901" },
    struct { in: uint64, out: string } { in: 123456789012, out: "123456789012" },
    struct { in: uint64, out: string } { in: 1234567890123, out: "1234567890123" },
    struct { in: uint64, out: string } { in: 12345678901234, out: "12345678901234" },
    struct { in: uint64, out: string } { in: 123456789012345, out: "123456789012345" },
    struct { in: uint64, out: string } { in: 1234567890123456, out: "1234567890123456" },
    struct { in: uint64, out: string } { in: 12345678901234567, out: "12345678901234567" },
    struct { in: uint64, out: string } { in: 123456789012345678, out: "123456789012345678" },
    struct { in: uint64, out: string } { in: 1234567890123456789, out: "1234567890123456789" },
    struct { in: uint64, out: string } { in: 12345678901234567890, out: "12345678901234567890" }
]

export function test_format_uint_varlen(mutable t: &testing::T) {
    for test in varlen_uints {
        let s = format_uint(test.in, 10)
        if s != test.out {
            t.common.errorf("FormatUint(%v, 10) = %v want %v", test.in, s, test.out)
        }
    }
}
