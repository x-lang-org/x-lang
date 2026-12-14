// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/math/big/floatconv_test.go
module big

import bytes
import fmt
import math
import math.bits
import strconv
import testing
import unsafe as _

let mutable zero_: float

//go:linkname test_float_set_float64_string math/big.TestFloatSetFloat64String
export function test_float_set_float64_string(mutable t: &testing::T) {
    let inf = math::inf(0)
    let nan = math::nan()
    for test in [
        struct { s: string, x: float } { s: "0", x: 0 },
        struct { s: string, x: float } { s: "-0", x: -zero_ },
        struct { s: string, x: float } { s: "+0", x: 0 },
        struct { s: string, x: float } { s: "1", x: 1 },
        struct { s: string, x: float } { s: "-1", x: -1 },
        struct { s: string, x: float } { s: "+1", x: 1 },
        struct { s: string, x: float } { s: "1.234", x: 1.234 },
        struct { s: string, x: float } { s: "-1.234", x: -1.234 },
        struct { s: string, x: float } { s: "+1.234", x: 1.234 },
        struct { s: string, x: float } { s: ".1", x: 0.1 },
        struct { s: string, x: float } { s: "1.", x: 1 },
        struct { s: string, x: float } { s: "+1.", x: 1 },
        struct { s: string, x: float } { s: "0e100", x: 0 },
        struct { s: string, x: float } { s: "-0e+100", x: -zero_ },
        struct { s: string, x: float } { s: "+0e-100", x: 0 },
        struct { s: string, x: float } { s: "0E100", x: 0 },
        struct { s: string, x: float } { s: "-0E+100", x: -zero_ },
        struct { s: string, x: float } { s: "+0E-100", x: 0 },
        struct { s: string, x: float } { s: "1.e10", x: 1e10 },
        struct { s: string, x: float } { s: "1e+10", x: 1e10 },
        struct { s: string, x: float } { s: "+1e-10", x: 1e-10 },
        struct { s: string, x: float } { s: "1E10", x: 1e10 },
        struct { s: string, x: float } { s: "1.E+10", x: 1e10 },
        struct { s: string, x: float } { s: "+1E-10", x: 1e-10 },
        struct { s: string, x: float } { s: "Inf", x: inf },
        struct { s: string, x: float } { s: "+Inf", x: inf },
        struct { s: string, x: float } { s: "-Inf", x: -inf },
        struct { s: string, x: float } { s: "inf", x: inf },
        struct { s: string, x: float } { s: "+inf", x: inf },
        struct { s: string, x: float } { s: "-inf", x: -inf },
        struct { s: string, x: float } { s: "", x: nan },
        struct { s: string, x: float } { s: "-", x: nan },
        struct { s: string, x: float } { s: "0x", x: nan },
        struct { s: string, x: float } { s: "0e", x: nan },
        struct { s: string, x: float } { s: "1.2ef", x: nan },
        struct { s: string, x: float } { s: "2..3", x: nan },
        struct { s: string, x: float } { s: "123..", x: nan },
        struct { s: string, x: float } { s: "infinity", x: nan },
        struct { s: string, x: float } { s: "foobar", x: nan },
        struct { s: string, x: float } { s: "_", x: nan },
        struct { s: string, x: float } { s: "0_", x: nan },
        struct { s: string, x: float } { s: "1__0", x: nan },
        struct { s: string, x: float } { s: "123_.", x: nan },
        struct { s: string, x: float } { s: "123._", x: nan },
        struct { s: string, x: float } { s: "123._4", x: nan },
        struct { s: string, x: float } { s: "1_2.3_4_", x: nan },
        struct { s: string, x: float } { s: "_.123", x: nan },
        struct { s: string, x: float } { s: "_123.456", x: nan },
        struct { s: string, x: float } { s: "10._0", x: nan },
        struct { s: string, x: float } { s: "10.0e_0", x: nan },
        struct { s: string, x: float } { s: "10.0e0_", x: nan },
        struct { s: string, x: float } { s: "0P-0__0", x: nan },
        struct { s: string, x: float } { s: "3.14159265", x: 3.14159265 },
        struct { s: string, x: float } { s: "-687436.79457e-245", x: -687436.79457e-245 },
        struct { s: string, x: float } { s: "-687436.79457E245", x: -687436.79457e245 },
        struct { s: string, x: float } { s: ".0000000000000000000000000000000000000001", x: 1e-40 },
        struct { s: string, x: float } { s: "+10000000000000000000000000000000000000000e-0", x: 1e40 },
        struct { s: string, x: float } { s: "0p0", x: 0 },
        struct { s: string, x: float } { s: "-0p0", x: -zero_ },
        struct { s: string, x: float } { s: "1p10", x: 1 << 10 },
        struct { s: string, x: float } { s: "1p+10", x: 1 << 10 },
        struct { s: string, x: float } { s: "+1p-10", x: 1.0 / (1 << 10) },
        struct { s: string, x: float } { s: "1024p-12", x: 0.25 },
        struct { s: string, x: float } { s: "-1p10", x: -1024 },
        struct { s: string, x: float } { s: "1.5p1", x: 3 },
        struct { s: string, x: float } { s: "0b0", x: 0 },
        struct { s: string, x: float } { s: "-0b0", x: -zero_ },
        struct { s: string, x: float } { s: "0b0e+10", x: 0 },
        struct { s: string, x: float } { s: "-0b0e-10", x: -zero_ },
        struct { s: string, x: float } { s: "0b1010", x: 10 },
        struct { s: string, x: float } { s: "0B1010E2", x: 1000 },
        struct { s: string, x: float } { s: "0b.1", x: 0.5 },
        struct { s: string, x: float } { s: "0b.001", x: 0.125 },
        struct { s: string, x: float } { s: "0b.001e3", x: 125 },
        struct { s: string, x: float } { s: "0b0p+10", x: 0 },
        struct { s: string, x: float } { s: "-0b0p-10", x: -zero_ },
        struct { s: string, x: float } { s: "0b.1010p4", x: 10 },
        struct { s: string, x: float } { s: "0b1p-1", x: 0.5 },
        struct { s: string, x: float } { s: "0b001p-3", x: 0.125 },
        struct { s: string, x: float } { s: "0b.001p3", x: 1 },
        struct { s: string, x: float } { s: "0b0.01p2", x: 1 },
        struct { s: string, x: float } { s: "0b0.01P+2", x: 1 },
        struct { s: string, x: float } { s: "0o0", x: 0 },
        struct { s: string, x: float } { s: "-0o0", x: -zero_ },
        struct { s: string, x: float } { s: "0o0e+10", x: 0 },
        struct { s: string, x: float } { s: "-0o0e-10", x: -zero_ },
        struct { s: string, x: float } { s: "0o12", x: 10 },
        struct { s: string, x: float } { s: "0O12E2", x: 1000 },
        struct { s: string, x: float } { s: "0o.4", x: 0.5 },
        struct { s: string, x: float } { s: "0o.01", x: 0.015625 },
        struct { s: string, x: float } { s: "0o.01e3", x: 15.625 },
        struct { s: string, x: float } { s: "0o0p+10", x: 0 },
        struct { s: string, x: float } { s: "-0o0p-10", x: -zero_ },
        struct { s: string, x: float } { s: "0o.12p6", x: 10 },
        struct { s: string, x: float } { s: "0o4p-3", x: 0.5 },
        struct { s: string, x: float } { s: "0o0014p-6", x: 0.1875 },
        struct { s: string, x: float } { s: "0o.001p9", x: 1 },
        struct { s: string, x: float } { s: "0o0.01p7", x: 2 },
        struct { s: string, x: float } { s: "0O0.01P+2", x: 0.0625 },
        struct { s: string, x: float } { s: "0x0", x: 0 },
        struct { s: string, x: float } { s: "-0x0", x: -zero_ },
        struct { s: string, x: float } { s: "0x0p+10", x: 0 },
        struct { s: string, x: float } { s: "-0x0p-10", x: -zero_ },
        struct { s: string, x: float } { s: "0xff", x: 255 },
        struct { s: string, x: float } { s: "0X.8p1", x: 1 },
        struct { s: string, x: float } { s: "-0X0.00008p16", x: -0.5 },
        struct { s: string, x: float } { s: "-0X0.00008P+16", x: -0.5 },
        struct { s: string, x: float } { s: "0x0.0000000000001p-1022", x: math::SMALLEST_NONZERO_FLOAT64 },
        struct { s: string, x: float } { s: "0x1.fffffffffffffp1023", x: math::MAX_FLOAT64 },
        struct { s: string, x: float } { s: "0_0", x: 0 },
        struct { s: string, x: float } { s: "1_000.", x: 1000 },
        struct { s: string, x: float } { s: "1_2_3.4_5_6", x: 123.456 },
        struct { s: string, x: float } { s: "1.0e0_0", x: 1 },
        struct { s: string, x: float } { s: "1p+1_0", x: 1024 },
        struct { s: string, x: float } { s: "0b_1000", x: 0x8 },
        struct { s: string, x: float } { s: "0b_1011_1101", x: 0xbd },
        struct { s: string, x: float } { s: "0x_f0_0d_1eP+0_8", x: 0xf00d1e00 }
    ] {
        let mutable x = FloatValue {}
        x.set_prec(53)
        let (_, ok) = x.set_string(test.s)
        if math::is_nan(test.x) {
            if ok {
                t.errorf("%s: want parse error", test.s)
            }
            continue
        }
        if not ok {
            t.errorf("%s: got parse error", test.s)
            continue
        }
        let (f, _) = x.float64()
        let mutable want = (&FloatValue {}).set_float64(test.x)
        if x.cmp(want) != 0 or x.signbit() != want.signbit() {
            t.errorf("%s: got %v (%v); want %v", test.s, &x, f, test.x)
        }
    }
}

function fdiv(a: float, b: float) -> float {
    return a / b
}

const BELOW1E23 = 99999999999999974834176

const ABOVE1E23 = 100000000000000008388608

//go:linkname test_float64_text math/big.TestFloat64Text
export function test_float64_text(mutable t: &testing::T) {
    for test in [struct { x: float, format: byte, prec: integer, want: string } { x: 0, format: 'f', prec: 0, want: "0" }, struct { x: float, format: byte, prec: integer, want: string } {
        x: math::copysign(0, -1),
        format: 'f',
        prec: 0,
        want: "-0",
    }, struct { x: float, format: byte, prec: integer, want: string } { x: 1, format: 'f', prec: 0, want: "1" }, struct { x: float, format: byte, prec: integer, want: string } { x: -1, format: 'f', prec: 0, want: "-1" }, struct { x: float, format: byte, prec: integer, want: string } { x: 0.001, format: 'e', prec: 0, want: "1e-03" }, struct { x: float, format: byte, prec: integer, want: string } { x: 0.459, format: 'e', prec: 0, want: "5e-01" }, struct { x: float, format: byte, prec: integer, want: string } { x: 1.459, format: 'e', prec: 0, want: "1e+00" }, struct { x: float, format: byte, prec: integer, want: string } { x: 2.459, format: 'e', prec: 1, want: "2.5e+00" }, struct { x: float, format: byte, prec: integer, want: string } { x: 3.459, format: 'e', prec: 2, want: "3.46e+00" }, struct { x: float, format: byte, prec: integer, want: string } { x: 4.459, format: 'e', prec: 3, want: "4.459e+00" }, struct { x: float, format: byte, prec: integer, want: string } { x: 5.459, format: 'e', prec: 4, want: "5.4590e+00" }, struct { x: float, format: byte, prec: integer, want: string } { x: 0.001, format: 'f', prec: 0, want: "0" }, struct { x: float, format: byte, prec: integer, want: string } { x: 0.459, format: 'f', prec: 0, want: "0" }, struct { x: float, format: byte, prec: integer, want: string } { x: 1.459, format: 'f', prec: 0, want: "1" }, struct { x: float, format: byte, prec: integer, want: string } { x: 2.459, format: 'f', prec: 1, want: "2.5" }, struct { x: float, format: byte, prec: integer, want: string } { x: 3.459, format: 'f', prec: 2, want: "3.46" }, struct { x: float, format: byte, prec: integer, want: string } { x: 4.459, format: 'f', prec: 3, want: "4.459" }, struct { x: float, format: byte, prec: integer, want: string } { x: 5.459, format: 'f', prec: 4, want: "5.4590" }, struct { x: float, format: byte, prec: integer, want: string } { x: 0, format: 'b', prec: 0, want: "0" }, struct { x: float, format: byte, prec: integer, want: string } {
        x: math::copysign(0, -1),
        format: 'b',
        prec: 0,
        want: "-0",
    }, struct { x: float, format: byte, prec: integer, want: string } {
        x: 1.0,
        format: 'b',
        prec: 0,
        want: "4503599627370496p-52",
    }, struct { x: float, format: byte, prec: integer, want: string } {
        x: -1.0,
        format: 'b',
        prec: 0,
        want: "-4503599627370496p-52",
    }, struct { x: float, format: byte, prec: integer, want: string } {
        x: 4503599627370496,
        format: 'b',
        prec: 0,
        want: "4503599627370496p+0",
    }, struct { x: float, format: byte, prec: integer, want: string } { x: 0, format: 'p', prec: 0, want: "0" }, struct { x: float, format: byte, prec: integer, want: string } {
        x: math::copysign(0, -1),
        format: 'p',
        prec: 0,
        want: "-0",
    }, struct { x: float, format: byte, prec: integer, want: string } { x: 1024.0, format: 'p', prec: 0, want: "0x.8p+11" }, struct { x: float, format: byte, prec: integer, want: string } { x: -1024.0, format: 'p', prec: 0, want: "-0x.8p+11" }, struct { x: float, format: byte, prec: integer, want: string } { x: 1, format: 'e', prec: 5, want: "1.00000e+00" }, struct { x: float, format: byte, prec: integer, want: string } { x: 1, format: 'f', prec: 5, want: "1.00000" }, struct { x: float, format: byte, prec: integer, want: string } { x: 1, format: 'g', prec: 5, want: "1" }, struct { x: float, format: byte, prec: integer, want: string } { x: 1, format: 'g', prec: -1, want: "1" }, struct { x: float, format: byte, prec: integer, want: string } { x: 20, format: 'g', prec: -1, want: "20" }, struct { x: float, format: byte, prec: integer, want: string } {
        x: 1234567.8,
        format: 'g',
        prec: -1,
        want: "1.2345678e+06",
    }, struct { x: float, format: byte, prec: integer, want: string } { x: 200000, format: 'g', prec: -1, want: "200000" }, struct { x: float, format: byte, prec: integer, want: string } { x: 2000000, format: 'g', prec: -1, want: "2e+06" }, struct { x: float, format: byte, prec: integer, want: string } { x: 400, format: 'g', prec: 2, want: "4e+02" }, struct { x: float, format: byte, prec: integer, want: string } { x: 40, format: 'g', prec: 2, want: "40" }, struct { x: float, format: byte, prec: integer, want: string } { x: 4, format: 'g', prec: 2, want: "4" }, struct { x: float, format: byte, prec: integer, want: string } { x: .4, format: 'g', prec: 2, want: "0.4" }, struct { x: float, format: byte, prec: integer, want: string } { x: .04, format: 'g', prec: 2, want: "0.04" }, struct { x: float, format: byte, prec: integer, want: string } { x: .004, format: 'g', prec: 2, want: "0.004" }, struct { x: float, format: byte, prec: integer, want: string } { x: .0004, format: 'g', prec: 2, want: "0.0004" }, struct { x: float, format: byte, prec: integer, want: string } { x: .00004, format: 'g', prec: 2, want: "4e-05" }, struct { x: float, format: byte, prec: integer, want: string } { x: .000004, format: 'g', prec: 2, want: "4e-06" }, struct { x: float, format: byte, prec: integer, want: string } { x: 0, format: 'e', prec: 5, want: "0.00000e+00" }, struct { x: float, format: byte, prec: integer, want: string } { x: 0, format: 'f', prec: 5, want: "0.00000" }, struct { x: float, format: byte, prec: integer, want: string } { x: 0, format: 'g', prec: 5, want: "0" }, struct { x: float, format: byte, prec: integer, want: string } { x: 0, format: 'g', prec: -1, want: "0" }, struct { x: float, format: byte, prec: integer, want: string } { x: -1, format: 'e', prec: 5, want: "-1.00000e+00" }, struct { x: float, format: byte, prec: integer, want: string } { x: -1, format: 'f', prec: 5, want: "-1.00000" }, struct { x: float, format: byte, prec: integer, want: string } { x: -1, format: 'g', prec: 5, want: "-1" }, struct { x: float, format: byte, prec: integer, want: string } { x: -1, format: 'g', prec: -1, want: "-1" }, struct { x: float, format: byte, prec: integer, want: string } { x: 12, format: 'e', prec: 5, want: "1.20000e+01" }, struct { x: float, format: byte, prec: integer, want: string } { x: 12, format: 'f', prec: 5, want: "12.00000" }, struct { x: float, format: byte, prec: integer, want: string } { x: 12, format: 'g', prec: 5, want: "12" }, struct { x: float, format: byte, prec: integer, want: string } { x: 12, format: 'g', prec: -1, want: "12" }, struct { x: float, format: byte, prec: integer, want: string } {
        x: 123456700,
        format: 'e',
        prec: 5,
        want: "1.23457e+08",
    }, struct { x: float, format: byte, prec: integer, want: string } {
        x: 123456700,
        format: 'f',
        prec: 5,
        want: "123456700.00000",
    }, struct { x: float, format: byte, prec: integer, want: string } {
        x: 123456700,
        format: 'g',
        prec: 5,
        want: "1.2346e+08",
    }, struct { x: float, format: byte, prec: integer, want: string } {
        x: 123456700,
        format: 'g',
        prec: -1,
        want: "1.234567e+08",
    }, struct { x: float, format: byte, prec: integer, want: string } {
        x: 1.2345e6,
        format: 'e',
        prec: 5,
        want: "1.23450e+06",
    }, struct { x: float, format: byte, prec: integer, want: string } {
        x: 1.2345e6,
        format: 'f',
        prec: 5,
        want: "1234500.00000",
    }, struct { x: float, format: byte, prec: integer, want: string } { x: 1.2345e6, format: 'g', prec: 5, want: "1.2345e+06" }, struct { x: float, format: byte, prec: integer, want: string } {
        x: 1e23,
        format: 'e',
        prec: 17,
        want: "9.99999999999999916e+22",
    }, struct { x: float, format: byte, prec: integer, want: string } {
        x: 1e23,
        format: 'f',
        prec: 17,
        want: "99999999999999991611392.00000000000000000",
    }, struct { x: float, format: byte, prec: integer, want: string } {
        x: 1e23,
        format: 'g',
        prec: 17,
        want: "9.9999999999999992e+22",
    }, struct { x: float, format: byte, prec: integer, want: string } { x: 1e23, format: 'e', prec: -1, want: "1e+23" }, struct { x: float, format: byte, prec: integer, want: string } {
        x: 1e23,
        format: 'f',
        prec: -1,
        want: "100000000000000000000000",
    }, struct { x: float, format: byte, prec: integer, want: string } { x: 1e23, format: 'g', prec: -1, want: "1e+23" }, struct { x: float, format: byte, prec: integer, want: string } {
        x: BELOW1E23,
        format: 'e',
        prec: 17,
        want: "9.99999999999999748e+22",
    }, struct { x: float, format: byte, prec: integer, want: string } {
        x: BELOW1E23,
        format: 'f',
        prec: 17,
        want: "99999999999999974834176.00000000000000000",
    }, struct { x: float, format: byte, prec: integer, want: string } {
        x: BELOW1E23,
        format: 'g',
        prec: 17,
        want: "9.9999999999999975e+22",
    }, struct { x: float, format: byte, prec: integer, want: string } {
        x: BELOW1E23,
        format: 'e',
        prec: -1,
        want: "9.999999999999997e+22",
    }, struct { x: float, format: byte, prec: integer, want: string } {
        x: BELOW1E23,
        format: 'f',
        prec: -1,
        want: "99999999999999970000000",
    }, struct { x: float, format: byte, prec: integer, want: string } {
        x: BELOW1E23,
        format: 'g',
        prec: -1,
        want: "9.999999999999997e+22",
    }, struct { x: float, format: byte, prec: integer, want: string } {
        x: ABOVE1E23,
        format: 'e',
        prec: 17,
        want: "1.00000000000000008e+23",
    }, struct { x: float, format: byte, prec: integer, want: string } {
        x: ABOVE1E23,
        format: 'f',
        prec: 17,
        want: "100000000000000008388608.00000000000000000",
    }, struct { x: float, format: byte, prec: integer, want: string } {
        x: ABOVE1E23,
        format: 'g',
        prec: 17,
        want: "1.0000000000000001e+23",
    }, struct { x: float, format: byte, prec: integer, want: string } {
        x: ABOVE1E23,
        format: 'e',
        prec: -1,
        want: "1.0000000000000001e+23",
    }, struct { x: float, format: byte, prec: integer, want: string } {
        x: ABOVE1E23,
        format: 'f',
        prec: -1,
        want: "100000000000000010000000",
    }, struct { x: float, format: byte, prec: integer, want: string } {
        x: ABOVE1E23,
        format: 'g',
        prec: -1,
        want: "1.0000000000000001e+23",
    }, struct { x: float, format: byte, prec: integer, want: string } {
        x: 5e-304 / 1e20,
        format: 'g',
        prec: -1,
        want: "5e-324",
    }, struct { x: float, format: byte, prec: integer, want: string } {
        x: -5e-304 / 1e20,
        format: 'g',
        prec: -1,
        want: "-5e-324",
    }, struct { x: float, format: byte, prec: integer, want: string } {
        x: fdiv(5e-304, 1e20),
        format: 'g',
        prec: -1,
        want: "5e-324",
    }, struct { x: float, format: byte, prec: integer, want: string } {
        x: fdiv(-5e-304, 1e20),
        format: 'g',
        prec: -1,
        want: "-5e-324",
    }, struct { x: float, format: byte, prec: integer, want: string } { x: 32, format: 'g', prec: -1, want: "32" }, struct { x: float, format: byte, prec: integer, want: string } { x: 32, format: 'g', prec: 0, want: "3e+01" }, struct { x: float, format: byte, prec: integer, want: string } { x: 100, format: 'x', prec: -1, want: "0x1.9p+06" }, struct { x: float, format: byte, prec: integer, want: string } { x: math::inf(0), format: 'g', prec: -1, want: "+Inf" }, struct { x: float, format: byte, prec: integer, want: string } { x: math::inf(-1), format: 'g', prec: -1, want: "-Inf" }, struct { x: float, format: byte, prec: integer, want: string } { x: -math::inf(0), format: 'g', prec: -1, want: "-Inf" }, struct { x: float, format: byte, prec: integer, want: string } {
        x: -1,
        format: 'b',
        prec: -1,
        want: "-4503599627370496p-52",
    }, struct { x: float, format: byte, prec: integer, want: string } { x: 0.9, format: 'f', prec: 1, want: "0.9" }, struct { x: float, format: byte, prec: integer, want: string } { x: 0.09, format: 'f', prec: 1, want: "0.1" }, struct { x: float, format: byte, prec: integer, want: string } { x: 0.0999, format: 'f', prec: 1, want: "0.1" }, struct { x: float, format: byte, prec: integer, want: string } { x: 0.05, format: 'f', prec: 1, want: "0.1" }, struct { x: float, format: byte, prec: integer, want: string } { x: 0.05, format: 'f', prec: 0, want: "0" }, struct { x: float, format: byte, prec: integer, want: string } { x: 0.5, format: 'f', prec: 1, want: "0.5" }, struct { x: float, format: byte, prec: integer, want: string } { x: 0.5, format: 'f', prec: 0, want: "0" }, struct { x: float, format: byte, prec: integer, want: string } { x: 1.5, format: 'f', prec: 0, want: "2" }, struct { x: float, format: byte, prec: integer, want: string } {
        x: 2.2250738585072012e-308,
        format: 'g',
        prec: -1,
        want: "2.2250738585072014e-308",
    }, struct { x: float, format: byte, prec: integer, want: string } {
        x: 2.2250738585072011e-308,
        format: 'g',
        prec: -1,
        want: "2.225073858507201e-308",
    }, struct { x: float, format: byte, prec: integer, want: string } {
        x: 383260575764816448,
        format: 'f',
        prec: 0,
        want: "383260575764816448",
    }, struct { x: float, format: byte, prec: integer, want: string } {
        x: 383260575764816448,
        format: 'g',
        prec: -1,
        want: "3.8326057576481645e+17",
    }, struct { x: float, format: byte, prec: integer, want: string } { x: 1, format: 'f', prec: -10, want: "1" }, struct { x: float, format: byte, prec: integer, want: string } { x: 1, format: 'f', prec: -11, want: "1" }, struct { x: float, format: byte, prec: integer, want: string } { x: 1, format: 'f', prec: -12, want: "1" }] {
        let mutable f = (&FloatValue {}).set_prec(actual_prec(test.x)).set_float64(test.x)
        let got = f.text(test.format, test.prec)
        if got != test.want {
            t.errorf("%v: got %s; want %s", test, got, test.want)
            continue
        }
        if test.format == 'b' and test.x == 0 {
            continue
        }
        if test.format == 'p' {
            continue
        }
        let want = strconv::format_float(test.x, test.format, test.prec, 64)
        if got != want {
            t.errorf("%v: got %s; want %s (strconv)", test, got, want)
        }
    }
}

//go:linkname actual_prec math/big.actualPrec
// actual_prec returns the number of actually used mantissa bits.
function actual_prec(x: float) -> uint {
    {
        let mant = math::float64bits(x)
        if x != 0 and mant & (0x7ff << 52) == 0 {
            return 64 - (bits::leading_zeros64(mant & ((1 << 52) - 1)) as uint)
        }
    }
    return 53
}

//go:linkname test_round_shortest_normal math/big.TestRoundShortestNormal
export function test_round_shortest_normal(mutable t: &testing::T) {
    let text = function(x: float) -> string {
        return (&FloatValue {}).set_prec(53).set_float64(x).text('g', -1)
    }
    for x in [
        4.3749999999999917e+17, 4.9999999999999917e+17, 4.7619047619047597e+17,
        3.7499999999999917e+17, 1.9047619047619039e+18, 1.1138394197049199e+18
    ] {
        {
            let got = text(x)
            let want = strconv::format_float(x, 'g', -1, 64)
            if got != want {
                t.errorf("got %s, want %s", got, want)
            }
        }
    }
}

//go:linkname test_float_text math/big.TestFloatText
export function test_float_text(mutable t: &testing::T) {
    const DEFAULT_ROUND = ~(0 as RoundingMode)
    for test in [struct { x: string, round: RoundingMode, prec: uint, format: byte, digits: integer, want: string } {
        x: "0",
        round: DEFAULT_ROUND,
        prec: 10,
        format: 'f',
        digits: 0,
        want: "0",
    }, struct { x: string, round: RoundingMode, prec: uint, format: byte, digits: integer, want: string } {
        x: "-0",
        round: DEFAULT_ROUND,
        prec: 10,
        format: 'f',
        digits: 0,
        want: "-0",
    }, struct { x: string, round: RoundingMode, prec: uint, format: byte, digits: integer, want: string } {
        x: "1",
        round: DEFAULT_ROUND,
        prec: 10,
        format: 'f',
        digits: 0,
        want: "1",
    }, struct { x: string, round: RoundingMode, prec: uint, format: byte, digits: integer, want: string } {
        x: "-1",
        round: DEFAULT_ROUND,
        prec: 10,
        format: 'f',
        digits: 0,
        want: "-1",
    }, struct { x: string, round: RoundingMode, prec: uint, format: byte, digits: integer, want: string } {
        x: "1.459",
        round: DEFAULT_ROUND,
        prec: 100,
        format: 'e',
        digits: 0,
        want: "1e+00",
    }, struct { x: string, round: RoundingMode, prec: uint, format: byte, digits: integer, want: string } {
        x: "2.459",
        round: DEFAULT_ROUND,
        prec: 100,
        format: 'e',
        digits: 1,
        want: "2.5e+00",
    }, struct { x: string, round: RoundingMode, prec: uint, format: byte, digits: integer, want: string } {
        x: "3.459",
        round: DEFAULT_ROUND,
        prec: 100,
        format: 'e',
        digits: 2,
        want: "3.46e+00",
    }, struct { x: string, round: RoundingMode, prec: uint, format: byte, digits: integer, want: string } {
        x: "4.459",
        round: DEFAULT_ROUND,
        prec: 100,
        format: 'e',
        digits: 3,
        want: "4.459e+00",
    }, struct { x: string, round: RoundingMode, prec: uint, format: byte, digits: integer, want: string } {
        x: "5.459",
        round: DEFAULT_ROUND,
        prec: 100,
        format: 'e',
        digits: 4,
        want: "5.4590e+00",
    }, struct { x: string, round: RoundingMode, prec: uint, format: byte, digits: integer, want: string } {
        x: "1.459",
        round: DEFAULT_ROUND,
        prec: 100,
        format: 'E',
        digits: 0,
        want: "1E+00",
    }, struct { x: string, round: RoundingMode, prec: uint, format: byte, digits: integer, want: string } {
        x: "2.459",
        round: DEFAULT_ROUND,
        prec: 100,
        format: 'E',
        digits: 1,
        want: "2.5E+00",
    }, struct { x: string, round: RoundingMode, prec: uint, format: byte, digits: integer, want: string } {
        x: "3.459",
        round: DEFAULT_ROUND,
        prec: 100,
        format: 'E',
        digits: 2,
        want: "3.46E+00",
    }, struct { x: string, round: RoundingMode, prec: uint, format: byte, digits: integer, want: string } {
        x: "4.459",
        round: DEFAULT_ROUND,
        prec: 100,
        format: 'E',
        digits: 3,
        want: "4.459E+00",
    }, struct { x: string, round: RoundingMode, prec: uint, format: byte, digits: integer, want: string } {
        x: "5.459",
        round: DEFAULT_ROUND,
        prec: 100,
        format: 'E',
        digits: 4,
        want: "5.4590E+00",
    }, struct { x: string, round: RoundingMode, prec: uint, format: byte, digits: integer, want: string } {
        x: "1.459",
        round: DEFAULT_ROUND,
        prec: 100,
        format: 'f',
        digits: 0,
        want: "1",
    }, struct { x: string, round: RoundingMode, prec: uint, format: byte, digits: integer, want: string } {
        x: "2.459",
        round: DEFAULT_ROUND,
        prec: 100,
        format: 'f',
        digits: 1,
        want: "2.5",
    }, struct { x: string, round: RoundingMode, prec: uint, format: byte, digits: integer, want: string } {
        x: "3.459",
        round: DEFAULT_ROUND,
        prec: 100,
        format: 'f',
        digits: 2,
        want: "3.46",
    }, struct { x: string, round: RoundingMode, prec: uint, format: byte, digits: integer, want: string } {
        x: "4.459",
        round: DEFAULT_ROUND,
        prec: 100,
        format: 'f',
        digits: 3,
        want: "4.459",
    }, struct { x: string, round: RoundingMode, prec: uint, format: byte, digits: integer, want: string } {
        x: "5.459",
        round: DEFAULT_ROUND,
        prec: 100,
        format: 'f',
        digits: 4,
        want: "5.4590",
    }, struct { x: string, round: RoundingMode, prec: uint, format: byte, digits: integer, want: string } {
        x: "1.459",
        round: DEFAULT_ROUND,
        prec: 100,
        format: 'g',
        digits: 0,
        want: "1",
    }, struct { x: string, round: RoundingMode, prec: uint, format: byte, digits: integer, want: string } {
        x: "2.459",
        round: DEFAULT_ROUND,
        prec: 100,
        format: 'g',
        digits: 1,
        want: "2",
    }, struct { x: string, round: RoundingMode, prec: uint, format: byte, digits: integer, want: string } {
        x: "3.459",
        round: DEFAULT_ROUND,
        prec: 100,
        format: 'g',
        digits: 2,
        want: "3.5",
    }, struct { x: string, round: RoundingMode, prec: uint, format: byte, digits: integer, want: string } {
        x: "4.459",
        round: DEFAULT_ROUND,
        prec: 100,
        format: 'g',
        digits: 3,
        want: "4.46",
    }, struct { x: string, round: RoundingMode, prec: uint, format: byte, digits: integer, want: string } {
        x: "5.459",
        round: DEFAULT_ROUND,
        prec: 100,
        format: 'g',
        digits: 4,
        want: "5.459",
    }, struct { x: string, round: RoundingMode, prec: uint, format: byte, digits: integer, want: string } {
        x: "1459",
        round: DEFAULT_ROUND,
        prec: 53,
        format: 'g',
        digits: 0,
        want: "1e+03",
    }, struct { x: string, round: RoundingMode, prec: uint, format: byte, digits: integer, want: string } {
        x: "2459",
        round: DEFAULT_ROUND,
        prec: 53,
        format: 'g',
        digits: 1,
        want: "2e+03",
    }, struct { x: string, round: RoundingMode, prec: uint, format: byte, digits: integer, want: string } {
        x: "3459",
        round: DEFAULT_ROUND,
        prec: 53,
        format: 'g',
        digits: 2,
        want: "3.5e+03",
    }, struct { x: string, round: RoundingMode, prec: uint, format: byte, digits: integer, want: string } {
        x: "4459",
        round: DEFAULT_ROUND,
        prec: 53,
        format: 'g',
        digits: 3,
        want: "4.46e+03",
    }, struct { x: string, round: RoundingMode, prec: uint, format: byte, digits: integer, want: string } {
        x: "5459",
        round: DEFAULT_ROUND,
        prec: 53,
        format: 'g',
        digits: 4,
        want: "5459",
    }, struct { x: string, round: RoundingMode, prec: uint, format: byte, digits: integer, want: string } {
        x: "1459",
        round: DEFAULT_ROUND,
        prec: 53,
        format: 'G',
        digits: 0,
        want: "1E+03",
    }, struct { x: string, round: RoundingMode, prec: uint, format: byte, digits: integer, want: string } {
        x: "2459",
        round: DEFAULT_ROUND,
        prec: 53,
        format: 'G',
        digits: 1,
        want: "2E+03",
    }, struct { x: string, round: RoundingMode, prec: uint, format: byte, digits: integer, want: string } {
        x: "3459",
        round: DEFAULT_ROUND,
        prec: 53,
        format: 'G',
        digits: 2,
        want: "3.5E+03",
    }, struct { x: string, round: RoundingMode, prec: uint, format: byte, digits: integer, want: string } {
        x: "4459",
        round: DEFAULT_ROUND,
        prec: 53,
        format: 'G',
        digits: 3,
        want: "4.46E+03",
    }, struct { x: string, round: RoundingMode, prec: uint, format: byte, digits: integer, want: string } {
        x: "5459",
        round: DEFAULT_ROUND,
        prec: 53,
        format: 'G',
        digits: 4,
        want: "5459",
    }, struct { x: string, round: RoundingMode, prec: uint, format: byte, digits: integer, want: string } {
        x: "3",
        round: DEFAULT_ROUND,
        prec: 10,
        format: 'e',
        digits: 40,
        want: "3.0000000000000000000000000000000000000000e+00",
    }, struct { x: string, round: RoundingMode, prec: uint, format: byte, digits: integer, want: string } {
        x: "3",
        round: DEFAULT_ROUND,
        prec: 10,
        format: 'f',
        digits: 40,
        want: "3.0000000000000000000000000000000000000000",
    }, struct { x: string, round: RoundingMode, prec: uint, format: byte, digits: integer, want: string } {
        x: "3",
        round: DEFAULT_ROUND,
        prec: 10,
        format: 'g',
        digits: 40,
        want: "3",
    }, struct { x: string, round: RoundingMode, prec: uint, format: byte, digits: integer, want: string } {
        x: "3e40",
        round: DEFAULT_ROUND,
        prec: 100,
        format: 'e',
        digits: 40,
        want: "3.0000000000000000000000000000000000000000e+40",
    }, struct { x: string, round: RoundingMode, prec: uint, format: byte, digits: integer, want: string } {
        x: "3e40",
        round: DEFAULT_ROUND,
        prec: 100,
        format: 'f',
        digits: 4,
        want: "30000000000000000000000000000000000000000.0000",
    }, struct { x: string, round: RoundingMode, prec: uint, format: byte, digits: integer, want: string } {
        x: "3e40",
        round: DEFAULT_ROUND,
        prec: 100,
        format: 'g',
        digits: 40,
        want: "3e+40",
    }, struct { x: string, round: RoundingMode, prec: uint, format: byte, digits: integer, want: string } {
        x: "1e1000000",
        round: DEFAULT_ROUND,
        prec: 64,
        format: 'p',
        digits: 0,
        want: "0x.88b3a28a05eade3ap+3321929",
    }, struct { x: string, round: RoundingMode, prec: uint, format: byte, digits: integer, want: string } {
        x: "1e646456992",
        round: DEFAULT_ROUND,
        prec: 64,
        format: 'p',
        digits: 0,
        want: "0x.e883a0c5c8c7c42ap+2147483644",
    }, struct { x: string, round: RoundingMode, prec: uint, format: byte, digits: integer, want: string } {
        x: "1e646456993",
        round: DEFAULT_ROUND,
        prec: 64,
        format: 'p',
        digits: 0,
        want: "+Inf",
    }, struct { x: string, round: RoundingMode, prec: uint, format: byte, digits: integer, want: string } {
        x: "1e1000000000",
        round: DEFAULT_ROUND,
        prec: 64,
        format: 'p',
        digits: 0,
        want: "+Inf",
    }, struct { x: string, round: RoundingMode, prec: uint, format: byte, digits: integer, want: string } {
        x: "1e-1000000",
        round: DEFAULT_ROUND,
        prec: 64,
        format: 'p',
        digits: 0,
        want: "0x.efb4542cc8ca418ap-3321928",
    }, struct { x: string, round: RoundingMode, prec: uint, format: byte, digits: integer, want: string } {
        x: "1e-646456993",
        round: DEFAULT_ROUND,
        prec: 64,
        format: 'p',
        digits: 0,
        want: "0x.e17c8956983d9d59p-2147483647",
    }, struct { x: string, round: RoundingMode, prec: uint, format: byte, digits: integer, want: string } {
        x: "1e-646456994",
        round: DEFAULT_ROUND,
        prec: 64,
        format: 'p',
        digits: 0,
        want: "0",
    }, struct { x: string, round: RoundingMode, prec: uint, format: byte, digits: integer, want: string } {
        x: "1e-1000000000",
        round: DEFAULT_ROUND,
        prec: 64,
        format: 'p',
        digits: 0,
        want: "0",
    }, struct { x: string, round: RoundingMode, prec: uint, format: byte, digits: integer, want: string } {
        x: "1p2147483646",
        round: DEFAULT_ROUND,
        prec: 64,
        format: 'p',
        digits: 0,
        want: "0x.8p+2147483647",
    }, struct { x: string, round: RoundingMode, prec: uint, format: byte, digits: integer, want: string } {
        x: "0x.8p2147483647",
        round: DEFAULT_ROUND,
        prec: 64,
        format: 'p',
        digits: 0,
        want: "0x.8p+2147483647",
    }, struct { x: string, round: RoundingMode, prec: uint, format: byte, digits: integer, want: string } {
        x: "0x.8p-2147483647",
        round: DEFAULT_ROUND,
        prec: 64,
        format: 'p',
        digits: 0,
        want: "0x.8p-2147483647",
    }, struct { x: string, round: RoundingMode, prec: uint, format: byte, digits: integer, want: string } {
        x: "1p-2147483649",
        round: DEFAULT_ROUND,
        prec: 64,
        format: 'p',
        digits: 0,
        want: "0x.8p-2147483648",
    }, struct { x: string, round: RoundingMode, prec: uint, format: byte, digits: integer, want: string } {
        x: "0",
        round: DEFAULT_ROUND,
        prec: 53,
        format: 'b',
        digits: 0,
        want: "0",
    }, struct { x: string, round: RoundingMode, prec: uint, format: byte, digits: integer, want: string } {
        x: "-0",
        round: DEFAULT_ROUND,
        prec: 53,
        format: 'b',
        digits: 0,
        want: "-0",
    }, struct { x: string, round: RoundingMode, prec: uint, format: byte, digits: integer, want: string } {
        x: "1.0",
        round: DEFAULT_ROUND,
        prec: 53,
        format: 'b',
        digits: 0,
        want: "4503599627370496p-52",
    }, struct { x: string, round: RoundingMode, prec: uint, format: byte, digits: integer, want: string } {
        x: "-1.0",
        round: DEFAULT_ROUND,
        prec: 53,
        format: 'b',
        digits: 0,
        want: "-4503599627370496p-52",
    }, struct { x: string, round: RoundingMode, prec: uint, format: byte, digits: integer, want: string } {
        x: "4503599627370496",
        round: DEFAULT_ROUND,
        prec: 53,
        format: 'b',
        digits: 0,
        want: "4503599627370496p+0",
    }, struct { x: string, round: RoundingMode, prec: uint, format: byte, digits: integer, want: string } {
        x: "3",
        round: DEFAULT_ROUND,
        prec: 350,
        format: 'b',
        digits: 0,
        want: "1720123961992553633708115671476565205597423741876210842803191629540192157066363606052513914832594264915968p-348",
    }, struct { x: string, round: RoundingMode, prec: uint, format: byte, digits: integer, want: string } {
        x: "03",
        round: DEFAULT_ROUND,
        prec: 350,
        format: 'b',
        digits: 0,
        want: "1720123961992553633708115671476565205597423741876210842803191629540192157066363606052513914832594264915968p-348",
    }, struct { x: string, round: RoundingMode, prec: uint, format: byte, digits: integer, want: string } {
        x: "3.",
        round: DEFAULT_ROUND,
        prec: 350,
        format: 'b',
        digits: 0,
        want: "1720123961992553633708115671476565205597423741876210842803191629540192157066363606052513914832594264915968p-348",
    }, struct { x: string, round: RoundingMode, prec: uint, format: byte, digits: integer, want: string } {
        x: "3.0",
        round: DEFAULT_ROUND,
        prec: 350,
        format: 'b',
        digits: 0,
        want: "1720123961992553633708115671476565205597423741876210842803191629540192157066363606052513914832594264915968p-348",
    }, struct { x: string, round: RoundingMode, prec: uint, format: byte, digits: integer, want: string } {
        x: "3.00",
        round: DEFAULT_ROUND,
        prec: 350,
        format: 'b',
        digits: 0,
        want: "1720123961992553633708115671476565205597423741876210842803191629540192157066363606052513914832594264915968p-348",
    }, struct { x: string, round: RoundingMode, prec: uint, format: byte, digits: integer, want: string } {
        x: "3.000",
        round: DEFAULT_ROUND,
        prec: 350,
        format: 'b',
        digits: 0,
        want: "1720123961992553633708115671476565205597423741876210842803191629540192157066363606052513914832594264915968p-348",
    }, struct { x: string, round: RoundingMode, prec: uint, format: byte, digits: integer, want: string } {
        x: "3",
        round: DEFAULT_ROUND,
        prec: 350,
        format: 'p',
        digits: 0,
        want: "0x.cp+2",
    }, struct { x: string, round: RoundingMode, prec: uint, format: byte, digits: integer, want: string } {
        x: "03",
        round: DEFAULT_ROUND,
        prec: 350,
        format: 'p',
        digits: 0,
        want: "0x.cp+2",
    }, struct { x: string, round: RoundingMode, prec: uint, format: byte, digits: integer, want: string } {
        x: "3.",
        round: DEFAULT_ROUND,
        prec: 350,
        format: 'p',
        digits: 0,
        want: "0x.cp+2",
    }, struct { x: string, round: RoundingMode, prec: uint, format: byte, digits: integer, want: string } {
        x: "3.0",
        round: DEFAULT_ROUND,
        prec: 350,
        format: 'p',
        digits: 0,
        want: "0x.cp+2",
    }, struct { x: string, round: RoundingMode, prec: uint, format: byte, digits: integer, want: string } {
        x: "3.00",
        round: DEFAULT_ROUND,
        prec: 350,
        format: 'p',
        digits: 0,
        want: "0x.cp+2",
    }, struct { x: string, round: RoundingMode, prec: uint, format: byte, digits: integer, want: string } {
        x: "3.000",
        round: DEFAULT_ROUND,
        prec: 350,
        format: 'p',
        digits: 0,
        want: "0x.cp+2",
    }, struct { x: string, round: RoundingMode, prec: uint, format: byte, digits: integer, want: string } {
        x: "0",
        round: DEFAULT_ROUND,
        prec: 64,
        format: 'p',
        digits: 0,
        want: "0",
    }, struct { x: string, round: RoundingMode, prec: uint, format: byte, digits: integer, want: string } {
        x: "-0",
        round: DEFAULT_ROUND,
        prec: 64,
        format: 'p',
        digits: 0,
        want: "-0",
    }, struct { x: string, round: RoundingMode, prec: uint, format: byte, digits: integer, want: string } {
        x: "1024.0",
        round: DEFAULT_ROUND,
        prec: 64,
        format: 'p',
        digits: 0,
        want: "0x.8p+11",
    }, struct { x: string, round: RoundingMode, prec: uint, format: byte, digits: integer, want: string } {
        x: "-1024.0",
        round: DEFAULT_ROUND,
        prec: 64,
        format: 'p',
        digits: 0,
        want: "-0x.8p+11",
    }, struct { x: string, round: RoundingMode, prec: uint, format: byte, digits: integer, want: string } {
        x: "0",
        round: DEFAULT_ROUND,
        prec: 64,
        format: 'x',
        digits: -1,
        want: "0x0p+00",
    }, struct { x: string, round: RoundingMode, prec: uint, format: byte, digits: integer, want: string } {
        x: "0",
        round: DEFAULT_ROUND,
        prec: 64,
        format: 'x',
        digits: 0,
        want: "0x0p+00",
    }, struct { x: string, round: RoundingMode, prec: uint, format: byte, digits: integer, want: string } {
        x: "0",
        round: DEFAULT_ROUND,
        prec: 64,
        format: 'x',
        digits: 1,
        want: "0x0.0p+00",
    }, struct { x: string, round: RoundingMode, prec: uint, format: byte, digits: integer, want: string } {
        x: "0",
        round: DEFAULT_ROUND,
        prec: 64,
        format: 'x',
        digits: 5,
        want: "0x0.00000p+00",
    }, struct { x: string, round: RoundingMode, prec: uint, format: byte, digits: integer, want: string } {
        x: "3.25",
        round: DEFAULT_ROUND,
        prec: 64,
        format: 'x',
        digits: 0,
        want: "0x1p+02",
    }, struct { x: string, round: RoundingMode, prec: uint, format: byte, digits: integer, want: string } {
        x: "-3.25",
        round: DEFAULT_ROUND,
        prec: 64,
        format: 'x',
        digits: 0,
        want: "-0x1p+02",
    }, struct { x: string, round: RoundingMode, prec: uint, format: byte, digits: integer, want: string } {
        x: "3.25",
        round: DEFAULT_ROUND,
        prec: 64,
        format: 'x',
        digits: 1,
        want: "0x1.ap+01",
    }, struct { x: string, round: RoundingMode, prec: uint, format: byte, digits: integer, want: string } {
        x: "-3.25",
        round: DEFAULT_ROUND,
        prec: 64,
        format: 'x',
        digits: 1,
        want: "-0x1.ap+01",
    }, struct { x: string, round: RoundingMode, prec: uint, format: byte, digits: integer, want: string } {
        x: "3.25",
        round: DEFAULT_ROUND,
        prec: 64,
        format: 'x',
        digits: -1,
        want: "0x1.ap+01",
    }, struct { x: string, round: RoundingMode, prec: uint, format: byte, digits: integer, want: string } {
        x: "-3.25",
        round: DEFAULT_ROUND,
        prec: 64,
        format: 'x',
        digits: -1,
        want: "-0x1.ap+01",
    }, struct { x: string, round: RoundingMode, prec: uint, format: byte, digits: integer, want: string } {
        x: "1024.0",
        round: DEFAULT_ROUND,
        prec: 64,
        format: 'x',
        digits: 0,
        want: "0x1p+10",
    }, struct { x: string, round: RoundingMode, prec: uint, format: byte, digits: integer, want: string } {
        x: "-1024.0",
        round: DEFAULT_ROUND,
        prec: 64,
        format: 'x',
        digits: 0,
        want: "-0x1p+10",
    }, struct { x: string, round: RoundingMode, prec: uint, format: byte, digits: integer, want: string } {
        x: "1024.0",
        round: DEFAULT_ROUND,
        prec: 64,
        format: 'x',
        digits: 5,
        want: "0x1.00000p+10",
    }, struct { x: string, round: RoundingMode, prec: uint, format: byte, digits: integer, want: string } {
        x: "8191.0",
        round: DEFAULT_ROUND,
        prec: 53,
        format: 'x',
        digits: -1,
        want: "0x1.fffp+12",
    }, struct { x: string, round: RoundingMode, prec: uint, format: byte, digits: integer, want: string } {
        x: "8191.5",
        round: DEFAULT_ROUND,
        prec: 53,
        format: 'x',
        digits: -1,
        want: "0x1.fff8p+12",
    }, struct { x: string, round: RoundingMode, prec: uint, format: byte, digits: integer, want: string } {
        x: "8191.53125",
        round: DEFAULT_ROUND,
        prec: 53,
        format: 'x',
        digits: -1,
        want: "0x1.fff88p+12",
    }, struct { x: string, round: RoundingMode, prec: uint, format: byte, digits: integer, want: string } {
        x: "8191.53125",
        round: DEFAULT_ROUND,
        prec: 53,
        format: 'x',
        digits: 4,
        want: "0x1.fff8p+12",
    }, struct { x: string, round: RoundingMode, prec: uint, format: byte, digits: integer, want: string } {
        x: "8191.53125",
        round: DEFAULT_ROUND,
        prec: 53,
        format: 'x',
        digits: 3,
        want: "0x1.000p+13",
    }, struct { x: string, round: RoundingMode, prec: uint, format: byte, digits: integer, want: string } {
        x: "8191.53125",
        round: DEFAULT_ROUND,
        prec: 53,
        format: 'x',
        digits: 0,
        want: "0x1p+13",
    }, struct { x: string, round: RoundingMode, prec: uint, format: byte, digits: integer, want: string } {
        x: "8191.533203125",
        round: DEFAULT_ROUND,
        prec: 53,
        format: 'x',
        digits: -1,
        want: "0x1.fff888p+12",
    }, struct { x: string, round: RoundingMode, prec: uint, format: byte, digits: integer, want: string } {
        x: "8191.533203125",
        round: DEFAULT_ROUND,
        prec: 53,
        format: 'x',
        digits: 5,
        want: "0x1.fff88p+12",
    }, struct { x: string, round: RoundingMode, prec: uint, format: byte, digits: integer, want: string } {
        x: "8191.533203125",
        round: DEFAULT_ROUND,
        prec: 53,
        format: 'x',
        digits: 4,
        want: "0x1.fff9p+12",
    }, struct { x: string, round: RoundingMode, prec: uint, format: byte, digits: integer, want: string } {
        x: "8191.53125",
        round: DEFAULT_ROUND,
        prec: 53,
        format: 'x',
        digits: -1,
        want: "0x1.fff88p+12",
    }, struct { x: string, round: RoundingMode, prec: uint, format: byte, digits: integer, want: string } {
        x: "8191.53125",
        round: TO_NEAREST_EVEN,
        prec: 53,
        format: 'x',
        digits: 5,
        want: "0x1.fff88p+12",
    }, struct { x: string, round: RoundingMode, prec: uint, format: byte, digits: integer, want: string } {
        x: "8191.53125",
        round: TO_NEAREST_AWAY,
        prec: 53,
        format: 'x',
        digits: 5,
        want: "0x1.fff88p+12",
    }, struct { x: string, round: RoundingMode, prec: uint, format: byte, digits: integer, want: string } {
        x: "8191.53125",
        round: TO_ZERO,
        prec: 53,
        format: 'x',
        digits: 5,
        want: "0x1.fff88p+12",
    }, struct { x: string, round: RoundingMode, prec: uint, format: byte, digits: integer, want: string } {
        x: "8191.53125",
        round: AWAY_FROM_ZERO,
        prec: 53,
        format: 'x',
        digits: 5,
        want: "0x1.fff88p+12",
    }, struct { x: string, round: RoundingMode, prec: uint, format: byte, digits: integer, want: string } {
        x: "8191.53125",
        round: TO_NEGATIVE_INF,
        prec: 53,
        format: 'x',
        digits: 5,
        want: "0x1.fff88p+12",
    }, struct { x: string, round: RoundingMode, prec: uint, format: byte, digits: integer, want: string } {
        x: "8191.53125",
        round: TO_POSITIVE_INF,
        prec: 53,
        format: 'x',
        digits: 5,
        want: "0x1.fff88p+12",
    }, struct { x: string, round: RoundingMode, prec: uint, format: byte, digits: integer, want: string } {
        x: "8191.53125",
        round: DEFAULT_ROUND,
        prec: 53,
        format: 'x',
        digits: 4,
        want: "0x1.fff8p+12",
    }, struct { x: string, round: RoundingMode, prec: uint, format: byte, digits: integer, want: string } {
        x: "8191.53125",
        round: DEFAULT_ROUND,
        prec: 53,
        format: 'x',
        digits: 3,
        want: "0x1.000p+13",
    }, struct { x: string, round: RoundingMode, prec: uint, format: byte, digits: integer, want: string } {
        x: "8191.53125",
        round: DEFAULT_ROUND,
        prec: 53,
        format: 'x',
        digits: 0,
        want: "0x1p+13",
    }, struct { x: string, round: RoundingMode, prec: uint, format: byte, digits: integer, want: string } {
        x: "8191.533203125",
        round: DEFAULT_ROUND,
        prec: 53,
        format: 'x',
        digits: -1,
        want: "0x1.fff888p+12",
    }, struct { x: string, round: RoundingMode, prec: uint, format: byte, digits: integer, want: string } {
        x: "8191.533203125",
        round: DEFAULT_ROUND,
        prec: 53,
        format: 'x',
        digits: 6,
        want: "0x1.fff888p+12",
    }, struct { x: string, round: RoundingMode, prec: uint, format: byte, digits: integer, want: string } {
        x: "8191.533203125",
        round: DEFAULT_ROUND,
        prec: 53,
        format: 'x',
        digits: 5,
        want: "0x1.fff88p+12",
    }, struct { x: string, round: RoundingMode, prec: uint, format: byte, digits: integer, want: string } {
        x: "8191.533203125",
        round: DEFAULT_ROUND,
        prec: 53,
        format: 'x',
        digits: 4,
        want: "0x1.fff9p+12",
    }, struct { x: string, round: RoundingMode, prec: uint, format: byte, digits: integer, want: string } {
        x: "8191.53125",
        round: TO_NEAREST_EVEN,
        prec: 53,
        format: 'x',
        digits: 4,
        want: "0x1.fff8p+12",
    }, struct { x: string, round: RoundingMode, prec: uint, format: byte, digits: integer, want: string } {
        x: "8191.53125",
        round: TO_NEAREST_AWAY,
        prec: 53,
        format: 'x',
        digits: 4,
        want: "0x1.fff9p+12",
    }, struct { x: string, round: RoundingMode, prec: uint, format: byte, digits: integer, want: string } {
        x: "8191.53125",
        round: TO_ZERO,
        prec: 53,
        format: 'x',
        digits: 4,
        want: "0x1.fff8p+12",
    }, struct { x: string, round: RoundingMode, prec: uint, format: byte, digits: integer, want: string } {
        x: "8191.53125",
        round: TO_ZERO,
        prec: 53,
        format: 'x',
        digits: 2,
        want: "0x1.ffp+12",
    }, struct { x: string, round: RoundingMode, prec: uint, format: byte, digits: integer, want: string } {
        x: "8191.53125",
        round: AWAY_FROM_ZERO,
        prec: 53,
        format: 'x',
        digits: 4,
        want: "0x1.fff9p+12",
    }, struct { x: string, round: RoundingMode, prec: uint, format: byte, digits: integer, want: string } {
        x: "8191.53125",
        round: TO_NEGATIVE_INF,
        prec: 53,
        format: 'x',
        digits: 4,
        want: "0x1.fff8p+12",
    }, struct { x: string, round: RoundingMode, prec: uint, format: byte, digits: integer, want: string } {
        x: "-8191.53125",
        round: TO_NEGATIVE_INF,
        prec: 53,
        format: 'x',
        digits: 4,
        want: "-0x1.fff9p+12",
    }, struct { x: string, round: RoundingMode, prec: uint, format: byte, digits: integer, want: string } {
        x: "8191.53125",
        round: TO_POSITIVE_INF,
        prec: 53,
        format: 'x',
        digits: 4,
        want: "0x1.fff9p+12",
    }, struct { x: string, round: RoundingMode, prec: uint, format: byte, digits: integer, want: string } {
        x: "-8191.53125",
        round: TO_POSITIVE_INF,
        prec: 53,
        format: 'x',
        digits: 4,
        want: "-0x1.fff8p+12",
    }, struct { x: string, round: RoundingMode, prec: uint, format: byte, digits: integer, want: string } {
        x: "0x.8p-2147483648",
        round: TO_NEAREST_EVEN,
        prec: 4,
        format: 'p',
        digits: -1,
        want: "0x.8p-2147483648",
    }, struct { x: string, round: RoundingMode, prec: uint, format: byte, digits: integer, want: string } {
        x: "0x.8p-2147483648",
        round: TO_NEAREST_EVEN,
        prec: 4,
        format: 'x',
        digits: -1,
        want: "0x1p-2147483649",
    }] {
        let (mutable f, _, err) = parse_float(test.x, 0, test.prec, TO_NEAREST_EVEN)
        if err != nil {
            t.errorf("%v: %s", test, err)
            continue
        }
        if test.round != DEFAULT_ROUND {
            f.set_mode(test.round)
        }
        let got = f.text(test.format, test.digits)
        if got != test.want {
            t.errorf("%v: got %s; want %s", test, got, test.want)
        }
        if test.prec == 53 and test.format != 'p' and f.sign() != 0 and (test.round == TO_NEAREST_EVEN or test.round == DEFAULT_ROUND) {
            let (f64, acc) = f.float64()
            if acc != EXACT {
                t.errorf("%v: expected exact conversion to float64", test)
                continue
            }
            let got = strconv::format_float(f64, test.format, test.digits, 64)
            if got != test.want {
                t.errorf("%v: got %s; want %s", test, got, test.want)
            }
        }
    }
}

//go:linkname test_float_format math/big.TestFloatFormat
export function test_float_format(mutable t: &testing::T) {
    for test in [
        struct { format: string, value: any, want: string } { format: "%+.3e", value: 0.0, want: "+0.000e+00" },
        struct { format: string, value: any, want: string } { format: "%+.3e", value: 1.0, want: "+1.000e+00" },
        struct { format: string, value: any, want: string } { format: "%+.3f", value: -1.0, want: "-1.000" },
        struct { format: string, value: any, want: string } { format: "%+.3F", value: -1.0, want: "-1.000" },
        struct { format: string, value: any, want: string } { format: "%+.3F", value: (-1.0) as float32, want: "-1.000" },
        struct { format: string, value: any, want: string } { format: "%+07.2f", value: 1.0, want: "+001.00" },
        struct { format: string, value: any, want: string } { format: "%+07.2f", value: -1.0, want: "-001.00" },
        struct { format: string, value: any, want: string } { format: "%+10.2f", value: +1.0, want: "     +1.00" },
        struct { format: string, value: any, want: string } { format: "%+10.2f", value: -1.0, want: "     -1.00" },
        struct { format: string, value: any, want: string } { format: "% .3E", value: -1.0, want: "-1.000E+00" },
        struct { format: string, value: any, want: string } { format: "% .3e", value: 1.0, want: " 1.000e+00" },
        struct { format: string, value: any, want: string } { format: "%+.3g", value: 0.0, want: "+0" },
        struct { format: string, value: any, want: string } { format: "%+.3g", value: 1.0, want: "+1" },
        struct { format: string, value: any, want: string } { format: "%+.3g", value: -1.0, want: "-1" },
        struct { format: string, value: any, want: string } { format: "% .3g", value: -1.0, want: "-1" },
        struct { format: string, value: any, want: string } { format: "% .3g", value: 1.0, want: " 1" },
        struct { format: string, value: any, want: string } { format: "%b", value: 1.0 as float32, want: "8388608p-23" },
        struct { format: string, value: any, want: string } { format: "%b", value: 1.0, want: "4503599627370496p-52" },
        struct { format: string, value: any, want: string } { format: "%e", value: 1.0, want: "1.000000e+00" },
        struct { format: string, value: any, want: string } { format: "%e", value: 1234.5678e3, want: "1.234568e+06" },
        struct { format: string, value: any, want: string } { format: "%e", value: 1234.5678e-8, want: "1.234568e-05" },
        struct { format: string, value: any, want: string } { format: "%e", value: -7.0, want: "-7.000000e+00" },
        struct { format: string, value: any, want: string } { format: "%e", value: -1e-9, want: "-1.000000e-09" },
        struct { format: string, value: any, want: string } { format: "%f", value: 1234.5678e3, want: "1234567.800000" },
        struct { format: string, value: any, want: string } { format: "%f", value: 1234.5678e-8, want: "0.000012" },
        struct { format: string, value: any, want: string } { format: "%f", value: -7.0, want: "-7.000000" },
        struct { format: string, value: any, want: string } { format: "%f", value: -1e-9, want: "-0.000000" },
        struct { format: string, value: any, want: string } { format: "%g", value: 1234.5678e3, want: "1.2345678e+06" },
        struct { format: string, value: any, want: string } { format: "%g", value: 1234.5678e3 as float32, want: "1.2345678e+06" },
        struct { format: string, value: any, want: string } { format: "%g", value: 1234.5678e-8, want: "1.2345678e-05" },
        struct { format: string, value: any, want: string } { format: "%g", value: -7.0, want: "-7" },
        struct { format: string, value: any, want: string } { format: "%g", value: -1e-9, want: "-1e-09" },
        struct { format: string, value: any, want: string } { format: "%g", value: (-1e-9) as float32, want: "-1e-09" },
        struct { format: string, value: any, want: string } { format: "%E", value: 1.0, want: "1.000000E+00" },
        struct { format: string, value: any, want: string } { format: "%E", value: 1234.5678e3, want: "1.234568E+06" },
        struct { format: string, value: any, want: string } { format: "%E", value: 1234.5678e-8, want: "1.234568E-05" },
        struct { format: string, value: any, want: string } { format: "%E", value: -7.0, want: "-7.000000E+00" },
        struct { format: string, value: any, want: string } { format: "%E", value: -1e-9, want: "-1.000000E-09" },
        struct { format: string, value: any, want: string } { format: "%G", value: 1234.5678e3, want: "1.2345678E+06" },
        struct { format: string, value: any, want: string } { format: "%G", value: 1234.5678e3 as float32, want: "1.2345678E+06" },
        struct { format: string, value: any, want: string } { format: "%G", value: 1234.5678e-8, want: "1.2345678E-05" },
        struct { format: string, value: any, want: string } { format: "%G", value: -7.0, want: "-7" },
        struct { format: string, value: any, want: string } { format: "%G", value: -1e-9, want: "-1E-09" },
        struct { format: string, value: any, want: string } { format: "%G", value: (-1e-9) as float32, want: "-1E-09" },
        struct { format: string, value: any, want: string } { format: "%20.6e", value: 1.2345e3, want: "        1.234500e+03" },
        struct { format: string, value: any, want: string } { format: "%20.6e", value: 1.2345e-3, want: "        1.234500e-03" },
        struct { format: string, value: any, want: string } { format: "%20e", value: 1.2345e3, want: "        1.234500e+03" },
        struct { format: string, value: any, want: string } { format: "%20e", value: 1.2345e-3, want: "        1.234500e-03" },
        struct { format: string, value: any, want: string } { format: "%20.8e", value: 1.2345e3, want: "      1.23450000e+03" },
        struct { format: string, value: any, want: string } { format: "%20f", value: 1.23456789e3, want: "         1234.567890" },
        struct { format: string, value: any, want: string } { format: "%20f", value: 1.23456789e-3, want: "            0.001235" },
        struct { format: string, value: any, want: string } { format: "%20f", value: 12345678901.23456789, want: "  12345678901.234568" },
        struct { format: string, value: any, want: string } { format: "%-20f", value: 1.23456789e3, want: "1234.567890         " },
        struct { format: string, value: any, want: string } { format: "%20.8f", value: 1.23456789e3, want: "       1234.56789000" },
        struct { format: string, value: any, want: string } { format: "%20.8f", value: 1.23456789e-3, want: "          0.00123457" },
        struct { format: string, value: any, want: string } { format: "%g", value: 1.23456789e3, want: "1234.56789" },
        struct { format: string, value: any, want: string } { format: "%g", value: 1.23456789e-3, want: "0.00123456789" },
        struct { format: string, value: any, want: string } { format: "%g", value: 1.23456789e20, want: "1.23456789e+20" },
        struct { format: string, value: any, want: string } { format: "%20e", value: math::inf(1), want: "                +Inf" },
        struct { format: string, value: any, want: string } { format: "%-20f", value: math::inf(-1), want: "-Inf                " },
        struct { format: string, value: any, want: string } { format: "%.2f", value: 1.0, want: "1.00" },
        struct { format: string, value: any, want: string } { format: "%.2f", value: -1.0, want: "-1.00" },
        struct { format: string, value: any, want: string } { format: "% .2f", value: 1.0, want: " 1.00" },
        struct { format: string, value: any, want: string } { format: "% .2f", value: -1.0, want: "-1.00" },
        struct { format: string, value: any, want: string } { format: "%+.2f", value: 1.0, want: "+1.00" },
        struct { format: string, value: any, want: string } { format: "%+.2f", value: -1.0, want: "-1.00" },
        struct { format: string, value: any, want: string } { format: "%7.2f", value: 1.0, want: "   1.00" },
        struct { format: string, value: any, want: string } { format: "%7.2f", value: -1.0, want: "  -1.00" },
        struct { format: string, value: any, want: string } { format: "% 7.2f", value: 1.0, want: "   1.00" },
        struct { format: string, value: any, want: string } { format: "% 7.2f", value: -1.0, want: "  -1.00" },
        struct { format: string, value: any, want: string } { format: "%+7.2f", value: 1.0, want: "  +1.00" },
        struct { format: string, value: any, want: string } { format: "%+7.2f", value: -1.0, want: "  -1.00" },
        struct { format: string, value: any, want: string } { format: "%07.2f", value: 1.0, want: "0001.00" },
        struct { format: string, value: any, want: string } { format: "%07.2f", value: -1.0, want: "-001.00" },
        struct { format: string, value: any, want: string } { format: "% 07.2f", value: 1.0, want: " 001.00" },
        struct { format: string, value: any, want: string } { format: "% 07.2f", value: -1.0, want: "-001.00" },
        struct { format: string, value: any, want: string } { format: "%+07.2f", value: 1.0, want: "+001.00" },
        struct { format: string, value: any, want: string } { format: "%+07.2f", value: -1.0, want: "-001.00" },
        struct { format: string, value: any, want: string } { format: "%020f", value: math::inf(-1), want: "                -Inf" },
        struct { format: string, value: any, want: string } { format: "%020f", value: math::inf(+1), want: "                +Inf" },
        struct { format: string, value: any, want: string } { format: "% 020f", value: math::inf(-1), want: "                -Inf" },
        struct { format: string, value: any, want: string } { format: "% 020f", value: math::inf(+1), want: "                 Inf" },
        struct { format: string, value: any, want: string } { format: "%+020f", value: math::inf(-1), want: "                -Inf" },
        struct { format: string, value: any, want: string } { format: "%+020f", value: math::inf(+1), want: "                +Inf" },
        struct { format: string, value: any, want: string } { format: "%20f", value: -1.0, want: "           -1.000000" },
        struct { format: string, value: any, want: string } { format: "%v", value: 0.0, want: "0" },
        struct { format: string, value: any, want: string } { format: "%v", value: -7.0, want: "-7" },
        struct { format: string, value: any, want: string } { format: "%v", value: -1e-9, want: "-1e-09" },
        struct { format: string, value: any, want: string } { format: "%v", value: (-1e-9) as float32, want: "-1e-09" },
        struct { format: string, value: any, want: string } { format: "%010v", value: 0.0, want: "0000000000" },
        struct { format: string, value: any, want: string } { format: "%.20f", value: "1e-20", want: "0.00000000000000000001" },
        struct { format: string, value: any, want: string } { format: "%.20f", value: "-1e-20", want: "-0.00000000000000000001" },
        struct { format: string, value: any, want: string } { format: "%30.20f", value: "-1e-20", want: "       -0.00000000000000000001" },
        struct { format: string, value: any, want: string } { format: "%030.20f", value: "-1e-20", want: "-00000000.00000000000000000001" },
        struct { format: string, value: any, want: string } { format: "%030.20f", value: "+1e-20", want: "000000000.00000000000000000001" },
        struct { format: string, value: any, want: string } { format: "% 030.20f", value: "+1e-20", want: " 00000000.00000000000000000001" },
        struct { format: string, value: any, want: string } { format: "%s", value: 1.0, want: "%!s(*big.Float=1)" }
    ] {
        let mutable value = &FloatValue {}
        {
            let v = test.value
            when v is {
                float32 as v => {
                    value.set_prec(24).set_float64(v as float)
                }
                float as v => {
                    value.set_prec(53).set_float64(v)
                }
                string as v => {
                    value.set_prec(512).parse(v, 0)
                }
                _ => {
                    t.fatalf("unsupported test value: %v (%T)", v, v)
                }
            }
        }
        {
            let got = fmt::sprintf(test.format, value)
            if got != test.want {
                t.errorf("%v: got %q; want %q", test, got, test.want)
            }
        }
    }
}

//go:linkname benchmark_parse_float_small_exp math/big.BenchmarkParseFloatSmallExp
export function benchmark_parse_float_small_exp(mutable b: &testing::B) {
    while b.loop() {
        for s in [
            "1e0", "1e-1", "1e-2", "1e-3", "1e-4", "1e-5", "1e-10", "1e-20", "1e-50", "1e1", "1e2",
            "1e3", "1e4", "1e5", "1e10", "1e20", "1e50"
        ] {
            let mutable x = FloatValue {}
            let (_, _, err) = x.parse(s, 0)
            if err != nil {
                b.fatalf("%s: %v", s, err)
            }
        }
    }
}

//go:linkname benchmark_parse_float_large_exp math/big.BenchmarkParseFloatLargeExp
export function benchmark_parse_float_large_exp(mutable b: &testing::B) {
    while b.loop() {
        for s in [
            "1e0", "1e-10", "1e-20", "1e-30", "1e-40", "1e-50", "1e-100", "1e-500", "1e-1000",
            "1e-5000", "1e-10000", "1e10", "1e20", "1e30", "1e40", "1e50", "1e100", "1e500", "1e1000",
            "1e5000", "1e10000"
        ] {
            let mutable x = FloatValue {}
            let (_, _, err) = x.parse(s, 0)
            if err != nil {
                b.fatalf("%s: %v", s, err)
            }
        }
    }
}

//go:linkname test_float_scan math/big.TestFloatScan
export function test_float_scan(mutable t: &testing::T) {
    let float_scan_tests: [struct { input: string, format: string, output: string, remaining: integer, want_err: boolean }] = [struct { input: string, format: string, output: string, remaining: integer, want_err: boolean } {
        input: "10.0",
        format: "%f",
        output: "10",
        remaining: 0,
        want_err: false,
    }, struct { input: string, format: string, output: string, remaining: integer, want_err: boolean } {
        input: "23.98+2.0",
        format: "%v",
        output: "23.98",
        remaining: 4,
        want_err: false,
    }, struct { input: string, format: string, output: string, remaining: integer, want_err: boolean } {
        input: "-1+1",
        format: "%v",
        output: "-1",
        remaining: 2,
        want_err: false,
    }, struct { input: string, format: string, output: string, remaining: integer, want_err: boolean } {
        input: " 00000",
        format: "%v",
        output: "0",
        remaining: 0,
        want_err: false,
    }, struct { input: string, format: string, output: string, remaining: integer, want_err: boolean } {
        input: "-123456p-78",
        format: "%b",
        output: "-4.084816388e-19",
        remaining: 0,
        want_err: false,
    }, struct { input: string, format: string, output: string, remaining: integer, want_err: boolean } {
        input: "+123",
        format: "%b",
        output: "123",
        remaining: 0,
        want_err: false,
    }, struct { input: string, format: string, output: string, remaining: integer, want_err: boolean } {
        input: "-1.234e+56",
        format: "%e",
        output: "-1.234e+56",
        remaining: 0,
        want_err: false,
    }, struct { input: string, format: string, output: string, remaining: integer, want_err: boolean } {
        input: "-1.234E-56",
        format: "%E",
        output: "-1.234e-56",
        remaining: 0,
        want_err: false,
    }, struct { input: string, format: string, output: string, remaining: integer, want_err: boolean } {
        input: "-1.234e+567",
        format: "%g",
        output: "-1.234e+567",
        remaining: 0,
        want_err: false,
    }, struct { input: string, format: string, output: string, remaining: integer, want_err: boolean } {
        input: "+1234567891011.234",
        format: "%G",
        output: "1.234567891e+12",
        remaining: 0,
        want_err: false,
    }, struct { input: string, format: string, output: string, remaining: integer, want_err: boolean } {
        input: "Inf",
        format: "%v",
        output: "",
        remaining: 3,
        want_err: true,
    }, struct { input: string, format: string, output: string, remaining: integer, want_err: boolean } {
        input: "-Inf",
        format: "%v",
        output: "",
        remaining: 3,
        want_err: true,
    }, struct { input: string, format: string, output: string, remaining: integer, want_err: boolean } {
        input: "-Inf",
        format: "%v",
        output: "",
        remaining: 3,
        want_err: true,
    }]
    let mutable buf = bytes::Buffer {}
    for (i, test) in float_scan_tests {
        let mutable x = &FloatValue {}
        buf.reset()
        buf.write_string(test.input)
        let (_, err) = fmt::fscanf(&buf, test.format, x)
        if test.want_err {
            if err == nil {
                t.errorf("#%d want non-nil err", i)
            }
            continue
        }
        if err != nil {
            t.errorf("#%d error: %s", i, err)
        }
        if x.string() != test.output {
            t.errorf("#%d got %s; want %s", i, x.string(), test.output)
        }
        if buf.len() != test.remaining {
            t.errorf("#%d got %d bytes remaining; want %d", i, buf.len(), test.remaining)
        }
    }
}
