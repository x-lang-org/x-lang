// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/internal/strconv/ftoa_test.go
module strconv_test

import internal.strconv as .
import math
import math.rand
import testing

struct FtoaTest {
    f: float,
    fmt: byte,
    prec: integer,
    s: string,
}

function fdiv(a: float, b: float) -> float {
    return a / b
}

const BELOW1E23 = 99999999999999974834176

const ABOVE1E23 = 100000000000000008388608

let mutable ftoatests: [FtoaTest] = [FtoaTest { f: 1, fmt: 'e', prec: 5, s: "1.00000e+00" }, FtoaTest { f: 1, fmt: 'f', prec: 5, s: "1.00000" }, FtoaTest { f: 1, fmt: 'g', prec: 5, s: "1" }, FtoaTest { f: 1, fmt: 'g', prec: -1, s: "1" }, FtoaTest { f: 1, fmt: 'x', prec: -1, s: "0x1p+00" }, FtoaTest { f: 1, fmt: 'x', prec: 5, s: "0x1.00000p+00" }, FtoaTest { f: 20, fmt: 'g', prec: -1, s: "20" }, FtoaTest { f: 20, fmt: 'x', prec: -1, s: "0x1.4p+04" }, FtoaTest { f: 1234567.8, fmt: 'g', prec: -1, s: "1.2345678e+06" }, FtoaTest { f: 1234567.8, fmt: 'x', prec: -1, s: "0x1.2d687cccccccdp+20" }, FtoaTest { f: 200000, fmt: 'g', prec: -1, s: "200000" }, FtoaTest { f: 200000, fmt: 'x', prec: -1, s: "0x1.86ap+17" }, FtoaTest { f: 200000, fmt: 'X', prec: -1, s: "0X1.86AP+17" }, FtoaTest { f: 2000000, fmt: 'g', prec: -1, s: "2e+06" }, FtoaTest { f: 1e10, fmt: 'g', prec: -1, s: "1e+10" }, FtoaTest { f: 12345, fmt: 'f', prec: 2, s: "12345.00" }, FtoaTest { f: 1234.5, fmt: 'f', prec: 2, s: "1234.50" }, FtoaTest { f: 123.45, fmt: 'f', prec: 2, s: "123.45" }, FtoaTest { f: 12.345, fmt: 'f', prec: 2, s: "12.35" }, FtoaTest { f: 1.2345, fmt: 'f', prec: 2, s: "1.23" }, FtoaTest { f: 0.12345, fmt: 'f', prec: 2, s: "0.12" }, FtoaTest { f: 0.12945, fmt: 'f', prec: 2, s: "0.13" }, FtoaTest { f: 0.012345, fmt: 'f', prec: 2, s: "0.01" }, FtoaTest { f: 0.015, fmt: 'f', prec: 2, s: "0.01" }, FtoaTest { f: 0.016, fmt: 'f', prec: 2, s: "0.02" }, FtoaTest { f: 0.0052345, fmt: 'f', prec: 2, s: "0.01" }, FtoaTest { f: 0.0012345, fmt: 'f', prec: 2, s: "0.00" }, FtoaTest { f: 0.00012345, fmt: 'f', prec: 2, s: "0.00" }, FtoaTest { f: 0.000012345, fmt: 'f', prec: 2, s: "0.00" }, FtoaTest { f: 0.996644984, fmt: 'f', prec: 6, s: "0.996645" }, FtoaTest { f: 0.996644984, fmt: 'f', prec: 5, s: "0.99664" }, FtoaTest { f: 0.996644984, fmt: 'f', prec: 4, s: "0.9966" }, FtoaTest { f: 0.996644984, fmt: 'f', prec: 3, s: "0.997" }, FtoaTest { f: 0.996644984, fmt: 'f', prec: 2, s: "1.00" }, FtoaTest { f: 0.996644984, fmt: 'f', prec: 1, s: "1.0" }, FtoaTest { f: 400, fmt: 'g', prec: 2, s: "4e+02" }, FtoaTest { f: 40, fmt: 'g', prec: 2, s: "40" }, FtoaTest { f: 4, fmt: 'g', prec: 2, s: "4" }, FtoaTest { f: .4, fmt: 'g', prec: 2, s: "0.4" }, FtoaTest { f: .04, fmt: 'g', prec: 2, s: "0.04" }, FtoaTest { f: .004, fmt: 'g', prec: 2, s: "0.004" }, FtoaTest { f: .0004, fmt: 'g', prec: 2, s: "0.0004" }, FtoaTest { f: .00004, fmt: 'g', prec: 2, s: "4e-05" }, FtoaTest { f: .000004, fmt: 'g', prec: 2, s: "4e-06" }, FtoaTest { f: 0, fmt: 'e', prec: 5, s: "0.00000e+00" }, FtoaTest { f: 0, fmt: 'f', prec: 5, s: "0.00000" }, FtoaTest { f: 0, fmt: 'g', prec: 5, s: "0" }, FtoaTest { f: 0, fmt: 'g', prec: -1, s: "0" }, FtoaTest { f: 0, fmt: 'x', prec: 5, s: "0x0.00000p+00" }, FtoaTest { f: -1, fmt: 'e', prec: 5, s: "-1.00000e+00" }, FtoaTest { f: -1, fmt: 'f', prec: 5, s: "-1.00000" }, FtoaTest { f: -1, fmt: 'g', prec: 5, s: "-1" }, FtoaTest { f: -1, fmt: 'g', prec: -1, s: "-1" }, FtoaTest { f: 12, fmt: 'e', prec: 5, s: "1.20000e+01" }, FtoaTest { f: 12, fmt: 'f', prec: 5, s: "12.00000" }, FtoaTest { f: 12, fmt: 'g', prec: 5, s: "12" }, FtoaTest { f: 12, fmt: 'g', prec: -1, s: "12" }, FtoaTest { f: 123456700, fmt: 'e', prec: 5, s: "1.23457e+08" }, FtoaTest { f: 123456700, fmt: 'f', prec: 5, s: "123456700.00000" }, FtoaTest { f: 123456700, fmt: 'g', prec: 5, s: "1.2346e+08" }, FtoaTest { f: 123456700, fmt: 'g', prec: -1, s: "1.234567e+08" }, FtoaTest { f: 1.2345e6, fmt: 'e', prec: 5, s: "1.23450e+06" }, FtoaTest { f: 1.2345e6, fmt: 'f', prec: 5, s: "1234500.00000" }, FtoaTest { f: 1.2345e6, fmt: 'g', prec: 5, s: "1.2345e+06" }, FtoaTest { f: 1.2345e6, fmt: 'e', prec: 3, s: "1.234e+06" }, FtoaTest { f: 1.2355e6, fmt: 'e', prec: 3, s: "1.236e+06" }, FtoaTest { f: 1.2345, fmt: 'f', prec: 3, s: "1.234" }, FtoaTest { f: 1.2355, fmt: 'f', prec: 3, s: "1.236" }, FtoaTest { f: 1234567890123456.5, fmt: 'e', prec: 15, s: "1.234567890123456e+15" }, FtoaTest { f: 1234567890123457.5, fmt: 'e', prec: 15, s: "1.234567890123458e+15" }, FtoaTest { f: 108678236358137.625, fmt: 'g', prec: -1, s: "1.0867823635813762e+14" }, FtoaTest { f: 1e23, fmt: 'e', prec: 17, s: "9.99999999999999916e+22" }, FtoaTest { f: 1e23, fmt: 'f', prec: 17, s: "99999999999999991611392.00000000000000000" }, FtoaTest { f: 1e23, fmt: 'g', prec: 17, s: "9.9999999999999992e+22" }, FtoaTest { f: 1e23, fmt: 'e', prec: -1, s: "1e+23" }, FtoaTest { f: 1e23, fmt: 'f', prec: -1, s: "100000000000000000000000" }, FtoaTest { f: 1e23, fmt: 'g', prec: -1, s: "1e+23" }, FtoaTest { f: BELOW1E23, fmt: 'e', prec: 17, s: "9.99999999999999748e+22" }, FtoaTest { f: BELOW1E23, fmt: 'f', prec: 17, s: "99999999999999974834176.00000000000000000" }, FtoaTest { f: BELOW1E23, fmt: 'g', prec: 17, s: "9.9999999999999975e+22" }, FtoaTest { f: BELOW1E23, fmt: 'e', prec: -1, s: "9.999999999999997e+22" }, FtoaTest { f: BELOW1E23, fmt: 'f', prec: -1, s: "99999999999999970000000" }, FtoaTest { f: BELOW1E23, fmt: 'g', prec: -1, s: "9.999999999999997e+22" }, FtoaTest { f: ABOVE1E23, fmt: 'e', prec: 17, s: "1.00000000000000008e+23" }, FtoaTest { f: ABOVE1E23, fmt: 'f', prec: 17, s: "100000000000000008388608.00000000000000000" }, FtoaTest { f: ABOVE1E23, fmt: 'g', prec: 17, s: "1.0000000000000001e+23" }, FtoaTest { f: ABOVE1E23, fmt: 'e', prec: -1, s: "1.0000000000000001e+23" }, FtoaTest { f: ABOVE1E23, fmt: 'f', prec: -1, s: "100000000000000010000000" }, FtoaTest { f: ABOVE1E23, fmt: 'g', prec: -1, s: "1.0000000000000001e+23" }, FtoaTest { f: fdiv(5e-304, 1e20), fmt: 'g', prec: -1, s: "5e-324" }, FtoaTest { f: fdiv(-5e-304, 1e20), fmt: 'g', prec: -1, s: "-5e-324" }, FtoaTest { f: fdiv(5e-304, 1e20), fmt: 'e', prec: -1, s: "5e-324" }, FtoaTest { f: 32, fmt: 'g', prec: -1, s: "32" }, FtoaTest { f: 32, fmt: 'g', prec: 0, s: "3e+01" }, FtoaTest { f: 100, fmt: 'x', prec: -1, s: "0x1.9p+06" }, FtoaTest { f: 100, fmt: 'y', prec: -1, s: "%y" }, FtoaTest { f: math::nan(), fmt: 'g', prec: -1, s: "NaN" }, FtoaTest { f: -math::nan(), fmt: 'g', prec: -1, s: "NaN" }, FtoaTest { f: math::inf(0), fmt: 'g', prec: -1, s: "+Inf" }, FtoaTest { f: math::inf(-1), fmt: 'g', prec: -1, s: "-Inf" }, FtoaTest { f: -math::inf(0), fmt: 'g', prec: -1, s: "-Inf" }, FtoaTest { f: -1, fmt: 'b', prec: -1, s: "-4503599627370496p-52" }, FtoaTest { f: 0.9, fmt: 'f', prec: 1, s: "0.9" }, FtoaTest { f: 0.09, fmt: 'f', prec: 1, s: "0.1" }, FtoaTest { f: 0.0999, fmt: 'f', prec: 1, s: "0.1" }, FtoaTest { f: 0.05, fmt: 'f', prec: 1, s: "0.1" }, FtoaTest { f: 0.05, fmt: 'f', prec: 0, s: "0" }, FtoaTest { f: 0.5, fmt: 'f', prec: 1, s: "0.5" }, FtoaTest { f: 0.5, fmt: 'f', prec: 0, s: "0" }, FtoaTest { f: 1.5, fmt: 'f', prec: 0, s: "2" }, FtoaTest { f: 2.2250738585072012e-308, fmt: 'g', prec: -1, s: "2.2250738585072014e-308" }, FtoaTest { f: 2.2250738585072011e-308, fmt: 'g', prec: -1, s: "2.225073858507201e-308" }, FtoaTest { f: 383260575764816448, fmt: 'f', prec: 0, s: "383260575764816448" }, FtoaTest { f: 383260575764816448, fmt: 'g', prec: -1, s: "3.8326057576481645e+17" }, FtoaTest { f: 498484681984085570, fmt: 'f', prec: -1, s: "498484681984085570" }, FtoaTest { f: -5.8339553793802237e+23, fmt: 'g', prec: -1, s: "-5.8339553793802237e+23" }, FtoaTest { f: 123.45, fmt: '?', prec: 0, s: "%?" }, FtoaTest { f: 123.45, fmt: '?', prec: 1, s: "%?" }, FtoaTest { f: 123.45, fmt: '?', prec: -1, s: "%?" }, FtoaTest { f: 2.275555555555555, fmt: 'x', prec: -1, s: "0x1.23456789abcdep+01" }, FtoaTest { f: 2.275555555555555, fmt: 'x', prec: 0, s: "0x1p+01" }, FtoaTest { f: 2.275555555555555, fmt: 'x', prec: 2, s: "0x1.23p+01" }, FtoaTest { f: 2.275555555555555, fmt: 'x', prec: 16, s: "0x1.23456789abcde000p+01" }, FtoaTest { f: 2.275555555555555, fmt: 'x', prec: 21, s: "0x1.23456789abcde00000000p+01" }, FtoaTest { f: 2.2755555510520935, fmt: 'x', prec: -1, s: "0x1.2345678p+01" }, FtoaTest { f: 2.2755555510520935, fmt: 'x', prec: 6, s: "0x1.234568p+01" }, FtoaTest { f: 2.275555431842804, fmt: 'x', prec: -1, s: "0x1.2345668p+01" }, FtoaTest { f: 2.275555431842804, fmt: 'x', prec: 6, s: "0x1.234566p+01" }, FtoaTest { f: 3.999969482421875, fmt: 'x', prec: -1, s: "0x1.ffffp+01" }, FtoaTest { f: 3.999969482421875, fmt: 'x', prec: 4, s: "0x1.ffffp+01" }, FtoaTest { f: 3.999969482421875, fmt: 'x', prec: 3, s: "0x1.000p+02" }, FtoaTest { f: 3.999969482421875, fmt: 'x', prec: 2, s: "0x1.00p+02" }, FtoaTest { f: 3.999969482421875, fmt: 'x', prec: 1, s: "0x1.0p+02" }, FtoaTest { f: 3.999969482421875, fmt: 'x', prec: 0, s: "0x1p+02" }, FtoaTest { f: 1.801439850948199e+16, fmt: 'g', prec: -1, s: "1.801439850948199e+16" }, FtoaTest { f: 5.960464477539063e-08, fmt: 'g', prec: -1, s: "5.960464477539063e-08" }, FtoaTest { f: 1.012e-320, fmt: 'g', prec: -1, s: "1.012e-320" }, FtoaTest { f: 8177880169308380. * (1 << 1), fmt: 'e', prec: 14, s: "1.63557603386168e+16" }, FtoaTest { f: 8393378656576888. * (1 << 1), fmt: 'e', prec: 15, s: "1.678675731315378e+16" }, FtoaTest { f: 8738676561280626. * (1 << 4), fmt: 'e', prec: 16, s: "1.3981882498049002e+17" }, FtoaTest { f: 8291032395191335. / (1 << 30), fmt: 'e', prec: 5, s: "7.72163e+06" }, FtoaTest { f: 8880392441509914. / (1 << 80), fmt: 'e', prec: 16, s: "7.3456884594794477e-09" }, FtoaTest { f: 2384185791015625. * (1 << 12), fmt: 'e', prec: 5, s: "9.76562e+18" }, FtoaTest { f: 2384185791015625. * (1 << 13), fmt: 'e', prec: 5, s: "1.95312e+19" }, FtoaTest { f: 0x1.000000000005p+71, fmt: 'e', prec: 16, s: "2.3611832414348645e+21" }, FtoaTest { f: 0x1.0000p-27, fmt: 'e', prec: 17, s: "7.45058059692382812e-09" }, FtoaTest { f: 0x1.0000p-41, fmt: 'e', prec: 17, s: "4.54747350886464119e-13" }, FtoaTest {
    f: 0.00000000000000000093564868367555,
    fmt: 'f',
    prec: 150,
    s: "0.000000000000000000935648683675550014820074270847655141588693848715273682775661612254225474316626787185668945312500000000000000000000000000000000000000",
}]

export function test_ftoa(mutable t: &testing::T) {
    {
        let mutable i = 0
        while i < ftoatests.length() {
            let test = &ftoatests[i]
            let s = format_float(test.f, test.fmt, test.prec, 64)
            if s != test.s {
                t.common.error("testN=64", test.f, test.fmt as string, test.prec, "want", test.s, "got", s)
            }
            let x = append_float("abc" as [byte], test.f, test.fmt, test.prec, 64)
            if x as string != "abc" + test.s {
                t.common.error("AppendFloat testN=64", test.f, test.fmt as string, test.prec, "want", "abc" + test.s, "got", x as string)
            }
            if test.f as float32 as float == test.f and test.fmt != 'b' {
                let mutable test_s = test.s
                if test.f == 5.960464477539063e-08 {
                    test_s = "5.9604645e-08"
                    i += 1
                    continue
                }
                let s = format_float(test.f, test.fmt, test.prec, 32)
                if s != test.s {
                    t.common.error("testN=32", test.f, test.fmt as string, test.prec, "want", test_s, "got", s)
                }
                let x = append_float("abc" as [byte], test.f, test.fmt, test.prec, 32)
                if x as string != "abc" + test_s {
                    t.common.error("AppendFloat testN=32", test.f, test.fmt as string, test.prec, "want", "abc" + test_s, "got", x as string)
                }
            }
            i += 1
        }
    }
}

export function test_ftoa_powers_of_two(mutable t: &testing::T) {
    {
        let mutable exp = -2048
        while exp <= 2048 {
            let f = math::ldexp(1, exp)
            if not math::is_inf(f, 0) {
                let s = format_float(f, 'e', -1, 64)
                {
                    let (x, _) = parse_float(s, 64)
                    if x != f {
                        t.common.errorf("failed roundtrip %v => %s => %v", f, s, x)
                    }
                }
            }
            let f32 = f as float32
            if not math::is_inf(f32 as float, 0) {
                let s = format_float(f32 as float, 'e', -1, 32)
                {
                    let (x, _) = parse_float(s, 32)
                    if x as float32 != f32 {
                        t.common.errorf("failed roundtrip %v => %s => %v", f32, s, x as float32)
                    }
                }
            }
            exp += 1
        }
    }
}

export function test_ftoa_random(mutable t: &testing::T) {
    let mutable n = 1e4 as integer
    if testing::short() {
        n = 100
    }
    t.common.logf("testing %d random numbers with fast and slow FormatFloat", n)
    {
        let mutable i = 0
        while i < n {
            let bits = ((rand::uint32() as uint64) << 32) | (rand::uint32() as uint64)
            let x = math::float64frombits(bits)
            let mutable short_fast = format_float(x, 'g', -1, 64)
            set_optimize(false)
            let mutable short_slow = format_float(x, 'g', -1, 64)
            set_optimize(true)
            if short_slow != short_fast {
                t.common.errorf("%b printed as %s, want %s", x, short_fast, short_slow)
            }
            let prec = rand::intn(12) + 5
            short_fast = format_float(x, 'e', prec, 64)
            set_optimize(false)
            short_slow = format_float(x, 'e', prec, 64)
            set_optimize(true)
            if short_slow != short_fast {
                t.common.errorf("%b printed with %%.%de as %s, want %s", x, prec, short_fast, short_slow)
            }
            i += 1
        }
    }
}

export function test_format_float_invalid_bit_size(mutable t: &testing::T) {
    defer function() {
        {
            let r = recover()
            if r == nil {
                t.common.fatalf("expected panic due to invalid bitSize")
            }
        }
    }()
    _ = format_float(3.14, 'g', -1, 100)
}

let ftoa_benches: [struct { name: string, float: float, fmt: byte, prec: integer, bit_size: integer }] = [struct { name: string, float: float, fmt: byte, prec: integer, bit_size: integer } {
    name: "Decimal",
    float: 33909,
    fmt: 'g',
    prec: -1,
    bit_size: 64,
}, struct { name: string, float: float, fmt: byte, prec: integer, bit_size: integer } {
    name: "Float",
    float: 339.7784,
    fmt: 'g',
    prec: -1,
    bit_size: 64,
}, struct { name: string, float: float, fmt: byte, prec: integer, bit_size: integer } {
    name: "Exp",
    float: -5.09e75,
    fmt: 'g',
    prec: -1,
    bit_size: 64,
}, struct { name: string, float: float, fmt: byte, prec: integer, bit_size: integer } {
    name: "NegExp",
    float: -5.11e-95,
    fmt: 'g',
    prec: -1,
    bit_size: 64,
}, struct { name: string, float: float, fmt: byte, prec: integer, bit_size: integer } {
    name: "LongExp",
    float: 1.234567890123456e-78,
    fmt: 'g',
    prec: -1,
    bit_size: 64,
}, struct { name: string, float: float, fmt: byte, prec: integer, bit_size: integer } {
    name: "Big",
    float: 123456789123456789123456789,
    fmt: 'g',
    prec: -1,
    bit_size: 64,
}, struct { name: string, float: float, fmt: byte, prec: integer, bit_size: integer } {
    name: "BinaryExp",
    float: -1,
    fmt: 'b',
    prec: -1,
    bit_size: 64,
}, struct { name: string, float: float, fmt: byte, prec: integer, bit_size: integer } {
    name: "32Integer",
    float: 33909,
    fmt: 'g',
    prec: -1,
    bit_size: 32,
}, struct { name: string, float: float, fmt: byte, prec: integer, bit_size: integer } {
    name: "32ExactFraction",
    float: 3.375,
    fmt: 'g',
    prec: -1,
    bit_size: 32,
}, struct { name: string, float: float, fmt: byte, prec: integer, bit_size: integer } {
    name: "32Point",
    float: 339.7784,
    fmt: 'g',
    prec: -1,
    bit_size: 32,
}, struct { name: string, float: float, fmt: byte, prec: integer, bit_size: integer } {
    name: "32Exp",
    float: -5.09e25,
    fmt: 'g',
    prec: -1,
    bit_size: 32,
}, struct { name: string, float: float, fmt: byte, prec: integer, bit_size: integer } {
    name: "32NegExp",
    float: -5.11e-25,
    fmt: 'g',
    prec: -1,
    bit_size: 32,
}, struct { name: string, float: float, fmt: byte, prec: integer, bit_size: integer } {
    name: "32Shortest",
    float: 1.234567e-8,
    fmt: 'g',
    prec: -1,
    bit_size: 32,
}, struct { name: string, float: float, fmt: byte, prec: integer, bit_size: integer } {
    name: "32Fixed8Hard",
    float: math::ldexp(15961084, -125),
    fmt: 'e',
    prec: 8,
    bit_size: 32,
}, struct { name: string, float: float, fmt: byte, prec: integer, bit_size: integer } {
    name: "32Fixed9Hard",
    float: math::ldexp(14855922, -83),
    fmt: 'e',
    prec: 9,
    bit_size: 32,
}, struct { name: string, float: float, fmt: byte, prec: integer, bit_size: integer } {
    name: "64Fixed1",
    float: 123456,
    fmt: 'e',
    prec: 3,
    bit_size: 64,
}, struct { name: string, float: float, fmt: byte, prec: integer, bit_size: integer } {
    name: "64Fixed2",
    float: 123.456,
    fmt: 'e',
    prec: 3,
    bit_size: 64,
}, struct { name: string, float: float, fmt: byte, prec: integer, bit_size: integer } {
    name: "64Fixed2.5",
    float: 1.2345e+06,
    fmt: 'e',
    prec: 3,
    bit_size: 64,
}, struct { name: string, float: float, fmt: byte, prec: integer, bit_size: integer } {
    name: "64Fixed3",
    float: 1.23456e+78,
    fmt: 'e',
    prec: 3,
    bit_size: 64,
}, struct { name: string, float: float, fmt: byte, prec: integer, bit_size: integer } {
    name: "64Fixed4",
    float: 1.23456e-78,
    fmt: 'e',
    prec: 3,
    bit_size: 64,
}, struct { name: string, float: float, fmt: byte, prec: integer, bit_size: integer } {
    name: "64Fixed5Hard",
    float: 4.096e+25,
    fmt: 'e',
    prec: 5,
    bit_size: 64,
}, struct { name: string, float: float, fmt: byte, prec: integer, bit_size: integer } {
    name: "64Fixed12",
    float: 1.23456e-78,
    fmt: 'e',
    prec: 12,
    bit_size: 64,
}, struct { name: string, float: float, fmt: byte, prec: integer, bit_size: integer } {
    name: "64Fixed16",
    float: 1.23456e-78,
    fmt: 'e',
    prec: 16,
    bit_size: 64,
}, struct { name: string, float: float, fmt: byte, prec: integer, bit_size: integer } {
    name: "64Fixed12Hard",
    float: math::ldexp(6965949469487146, -249),
    fmt: 'e',
    prec: 12,
    bit_size: 64,
}, struct { name: string, float: float, fmt: byte, prec: integer, bit_size: integer } {
    name: "64Fixed17Hard",
    float: math::ldexp(8887055249355788, 665),
    fmt: 'e',
    prec: 17,
    bit_size: 64,
}, struct { name: string, float: float, fmt: byte, prec: integer, bit_size: integer } {
    name: "64Fixed18Hard",
    float: math::ldexp(6994187472632449, 690),
    fmt: 'e',
    prec: 18,
    bit_size: 64,
}, struct { name: string, float: float, fmt: byte, prec: integer, bit_size: integer } {
    name: "64FixedF1",
    float: 123.456,
    fmt: 'f',
    prec: 6,
    bit_size: 64,
}, struct { name: string, float: float, fmt: byte, prec: integer, bit_size: integer } {
    name: "64FixedF2",
    float: 0.0123,
    fmt: 'f',
    prec: 6,
    bit_size: 64,
}, struct { name: string, float: float, fmt: byte, prec: integer, bit_size: integer } {
    name: "64FixedF3",
    float: 12.3456,
    fmt: 'f',
    prec: 2,
    bit_size: 64,
}, struct { name: string, float: float, fmt: byte, prec: integer, bit_size: integer } {
    name: "Slowpath64",
    float: 8.03413753080882349e+43,
    fmt: 'e',
    prec: -1,
    bit_size: 64,
}, struct { name: string, float: float, fmt: byte, prec: integer, bit_size: integer } {
    name: "SlowpathDenormal64",
    float: 622666234635.3213e-320,
    fmt: 'e',
    prec: -1,
    bit_size: 64,
}, struct { name: string, float: float, fmt: byte, prec: integer, bit_size: integer } {
    name: "ShorterIntervalCase32",
    float: 3.90625e-3,
    fmt: 'e',
    prec: -1,
    bit_size: 32,
}, struct { name: string, float: float, fmt: byte, prec: integer, bit_size: integer } {
    name: "ShorterIntervalCase64",
    float: 3.90625e-3,
    fmt: 'e',
    prec: -1,
    bit_size: 64,
}]

export function benchmark_format_float(mutable b: &testing::B) {
    for c in ftoa_benches {
        b.run(c.name, function(b: &testing::B) {
            {
                let mutable i = 0
                while i < b.n {
                    format_float(c.float, c.fmt, c.prec, c.bit_size)
                    i += 1
                }
            }
        })
    }
}

export function benchmark_append_float(mutable b: &testing::B) {
    let dst = ([byte])::with_length(30)
    for c in ftoa_benches {
        b.run(c.name, function(b: &testing::B) {
            {
                let mutable i = 0
                while i < b.n {
                    append_float(dst[..<0], c.float, c.fmt, c.prec, c.bit_size)
                    i += 1
                }
            }
        })
    }
}
