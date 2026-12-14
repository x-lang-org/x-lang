// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/math/big/ratconv_test.go
module big

import bytes
import fmt
import io
import math
import reflect
import strconv
import strings
import testing
import unsafe as _

//go:linkname exponent_tests math/big.exponentTests
let exponent_tests: [struct { s: string, base2ok: boolean, sep_ok: boolean, x: int64, b: integer, err: Error, next: character }] = [struct { s: string, base2ok: boolean, sep_ok: boolean, x: int64, b: integer, err: Error, next: int32 } {
    s: "",
    base2ok: false,
    sep_ok: false,
    x: 0,
    b: 10,
    err: nil,
    next: 0,
}, struct { s: string, base2ok: boolean, sep_ok: boolean, x: int64, b: integer, err: Error, next: int32 } {
    s: "1",
    base2ok: false,
    sep_ok: false,
    x: 0,
    b: 10,
    err: nil,
    next: '1',
}, struct { s: string, base2ok: boolean, sep_ok: boolean, x: int64, b: integer, err: Error, next: int32 } {
    s: "e0",
    base2ok: false,
    sep_ok: false,
    x: 0,
    b: 10,
    err: nil,
    next: 0,
}, struct { s: string, base2ok: boolean, sep_ok: boolean, x: int64, b: integer, err: Error, next: int32 } {
    s: "E1",
    base2ok: false,
    sep_ok: false,
    x: 1,
    b: 10,
    err: nil,
    next: 0,
}, struct { s: string, base2ok: boolean, sep_ok: boolean, x: int64, b: integer, err: Error, next: int32 } {
    s: "e+10",
    base2ok: false,
    sep_ok: false,
    x: 10,
    b: 10,
    err: nil,
    next: 0,
}, struct { s: string, base2ok: boolean, sep_ok: boolean, x: int64, b: integer, err: Error, next: int32 } {
    s: "e-10",
    base2ok: false,
    sep_ok: false,
    x: -10,
    b: 10,
    err: nil,
    next: 0,
}, struct { s: string, base2ok: boolean, sep_ok: boolean, x: int64, b: integer, err: Error, next: int32 } {
    s: "e123456789a",
    base2ok: false,
    sep_ok: false,
    x: 123456789,
    b: 10,
    err: nil,
    next: 'a',
}, struct { s: string, base2ok: boolean, sep_ok: boolean, x: int64, b: integer, err: Error, next: int32 } {
    s: "p",
    base2ok: false,
    sep_ok: false,
    x: 0,
    b: 10,
    err: nil,
    next: 'p',
}, struct { s: string, base2ok: boolean, sep_ok: boolean, x: int64, b: integer, err: Error, next: int32 } {
    s: "P+100",
    base2ok: false,
    sep_ok: false,
    x: 0,
    b: 10,
    err: nil,
    next: 'P',
}, struct { s: string, base2ok: boolean, sep_ok: boolean, x: int64, b: integer, err: Error, next: int32 } {
    s: "p0",
    base2ok: true,
    sep_ok: false,
    x: 0,
    b: 2,
    err: nil,
    next: 0,
}, struct { s: string, base2ok: boolean, sep_ok: boolean, x: int64, b: integer, err: Error, next: int32 } {
    s: "P-123",
    base2ok: true,
    sep_ok: false,
    x: -123,
    b: 2,
    err: nil,
    next: 0,
}, struct { s: string, base2ok: boolean, sep_ok: boolean, x: int64, b: integer, err: Error, next: int32 } {
    s: "p+0a",
    base2ok: true,
    sep_ok: false,
    x: 0,
    b: 2,
    err: nil,
    next: 'a',
}, struct { s: string, base2ok: boolean, sep_ok: boolean, x: int64, b: integer, err: Error, next: int32 } {
    s: "p+123__",
    base2ok: true,
    sep_ok: false,
    x: 123,
    b: 2,
    err: nil,
    next: '_',
}, struct { s: string, base2ok: boolean, sep_ok: boolean, x: int64, b: integer, err: Error, next: int32 } {
    s: "e+1_0",
    base2ok: false,
    sep_ok: true,
    x: 10,
    b: 10,
    err: nil,
    next: 0,
}, struct { s: string, base2ok: boolean, sep_ok: boolean, x: int64, b: integer, err: Error, next: int32 } {
    s: "e-1_0",
    base2ok: false,
    sep_ok: true,
    x: -10,
    b: 10,
    err: nil,
    next: 0,
}, struct { s: string, base2ok: boolean, sep_ok: boolean, x: int64, b: integer, err: Error, next: int32 } {
    s: "e123_456_789a",
    base2ok: false,
    sep_ok: true,
    x: 123456789,
    b: 10,
    err: nil,
    next: 'a',
}, struct { s: string, base2ok: boolean, sep_ok: boolean, x: int64, b: integer, err: Error, next: int32 } {
    s: "P+1_00",
    base2ok: false,
    sep_ok: true,
    x: 0,
    b: 10,
    err: nil,
    next: 'P',
}, struct { s: string, base2ok: boolean, sep_ok: boolean, x: int64, b: integer, err: Error, next: int32 } {
    s: "p-1_2_3",
    base2ok: true,
    sep_ok: true,
    x: -123,
    b: 2,
    err: nil,
    next: 0,
}, struct { s: string, base2ok: boolean, sep_ok: boolean, x: int64, b: integer, err: Error, next: int32 } {
    s: "e",
    base2ok: false,
    sep_ok: false,
    x: 0,
    b: 10,
    err: err_no_digits,
    next: 0,
}, struct { s: string, base2ok: boolean, sep_ok: boolean, x: int64, b: integer, err: Error, next: int32 } {
    s: "ef",
    base2ok: false,
    sep_ok: false,
    x: 0,
    b: 10,
    err: err_no_digits,
    next: 'f',
}, struct { s: string, base2ok: boolean, sep_ok: boolean, x: int64, b: integer, err: Error, next: int32 } {
    s: "e+",
    base2ok: false,
    sep_ok: false,
    x: 0,
    b: 10,
    err: err_no_digits,
    next: 0,
}, struct { s: string, base2ok: boolean, sep_ok: boolean, x: int64, b: integer, err: Error, next: int32 } {
    s: "E-x",
    base2ok: false,
    sep_ok: false,
    x: 0,
    b: 10,
    err: err_no_digits,
    next: 'x',
}, struct { s: string, base2ok: boolean, sep_ok: boolean, x: int64, b: integer, err: Error, next: int32 } {
    s: "p",
    base2ok: true,
    sep_ok: false,
    x: 0,
    b: 2,
    err: err_no_digits,
    next: 0,
}, struct { s: string, base2ok: boolean, sep_ok: boolean, x: int64, b: integer, err: Error, next: int32 } {
    s: "P-",
    base2ok: true,
    sep_ok: false,
    x: 0,
    b: 2,
    err: err_no_digits,
    next: 0,
}, struct { s: string, base2ok: boolean, sep_ok: boolean, x: int64, b: integer, err: Error, next: int32 } {
    s: "p+e",
    base2ok: true,
    sep_ok: false,
    x: 0,
    b: 2,
    err: err_no_digits,
    next: 'e',
}, struct { s: string, base2ok: boolean, sep_ok: boolean, x: int64, b: integer, err: Error, next: int32 } {
    s: "e+_x",
    base2ok: false,
    sep_ok: true,
    x: 0,
    b: 10,
    err: err_no_digits,
    next: 'x',
}, struct { s: string, base2ok: boolean, sep_ok: boolean, x: int64, b: integer, err: Error, next: int32 } {
    s: "e0_",
    base2ok: false,
    sep_ok: true,
    x: 0,
    b: 10,
    err: err_inval_sep,
    next: 0,
}, struct { s: string, base2ok: boolean, sep_ok: boolean, x: int64, b: integer, err: Error, next: int32 } {
    s: "e_0",
    base2ok: false,
    sep_ok: true,
    x: 0,
    b: 10,
    err: err_inval_sep,
    next: 0,
}, struct { s: string, base2ok: boolean, sep_ok: boolean, x: int64, b: integer, err: Error, next: int32 } {
    s: "e-1_2__3",
    base2ok: false,
    sep_ok: true,
    x: -123,
    b: 10,
    err: err_inval_sep,
    next: 0,
}]

//go:linkname test_scan_exponent math/big.TestScanExponent
export function test_scan_exponent(mutable t: &testing::T) {
    for a in exponent_tests {
        let mutable r = strings::new_reader(a.s)
        let (x, b, mutable err) = scan_exponent(r, a.base2ok, a.sep_ok)
        if err != a.err {
            t.errorf("scanExponent%+v\n\tgot error = %v; want %v", a, err, a.err)
        }
        if x != a.x {
            t.errorf("scanExponent%+v\n\tgot z = %v; want %v", a, x, a.x)
        }
        if b != a.b {
            t.errorf("scanExponent%+v\n\tgot b = %d; want %d", a, b, a.b)
        }
        let mutable next: int32 = '\0'
        (next, _, err) = r.read_rune()
        if err == io::eof {
            next = 0
            err = nil
        }
        if err == nil and next != a.next {
            t.errorf("scanExponent%+v\n\tgot next = %q; want %q", a, next, a.next)
        }
    }
}

export struct StringTest {
    in: string,
    out: string,
    ok: boolean,
}

//go:linkname set_string_tests math/big.setStringTests
let set_string_tests: [StringTest] = [
    StringTest { in: "1e" }, StringTest { in: "1.e" }, StringTest { in: "1e+14e-5" },
    StringTest { in: "1e4.5" }, StringTest { in: "r" }, StringTest { in: "a/b" },
    StringTest { in: "a.b" }, StringTest { in: "1/0" }, StringTest { in: "4/3/2" },
    StringTest { in: "4/3/" }, StringTest { in: "4/3." }, StringTest { in: "4/" },
    StringTest { in: "13e-9223372036854775808" }, StringTest { in: "0", out: "0", ok: true },
    StringTest { in: "-0", out: "0", ok: true }, StringTest { in: "1", out: "1", ok: true },
    StringTest { in: "-1", out: "-1", ok: true }, StringTest { in: "1.", out: "1", ok: true },
    StringTest { in: "1e0", out: "1", ok: true },
    StringTest { in: "1.e1", out: "10", ok: true },
    StringTest { in: "-0.1", out: "-1/10", ok: true },
    StringTest { in: "-.1", out: "-1/10", ok: true },
    StringTest { in: "2/4", out: "1/2", ok: true },
    StringTest { in: ".25", out: "1/4", ok: true },
    StringTest { in: "-1/5", out: "-1/5", ok: true },
    StringTest { in: "8129567.7690E14", out: "812956776900000000000", ok: true },
    StringTest { in: "78189e+4", out: "781890000", ok: true },
    StringTest { in: "553019.8935e+8", out: "55301989350000", ok: true },
    StringTest { in: "98765432109876543210987654321e-10", out: "98765432109876543210987654321/10000000000", ok: true },
    StringTest { in: "9877861857500000E-7", out: "3951144743/4", ok: true },
    StringTest { in: "2169378.417e-3", out: "2169378417/1000000", ok: true },
    StringTest { in: "884243222337379604041632732738665534", out: "884243222337379604041632732738665534", ok: true },
    StringTest { in: "53/70893980658822810696", out: "53/70893980658822810696", ok: true },
    StringTest { in: "106/141787961317645621392", out: "53/70893980658822810696", ok: true },
    StringTest { in: "204211327800791583.81095", out: "4084226556015831676219/20000", ok: true },
    StringTest { in: "0e9999999999", out: "0", ok: true }
]

//go:linkname set_string_tests2 math/big.setStringTests2
// These are not supported by fmt.Fscanf.
let set_string_tests2: [StringTest] = [
    StringTest { in: "4/3x" }, StringTest { in: "0/-1" }, StringTest { in: "-1/-1" },
    StringTest { in: "10_/1" }, StringTest { in: "_10/1" }, StringTest { in: "1/1__0" },
    StringTest { in: "0b1000/3", out: "8/3", ok: true },
    StringTest { in: "0B1000/0x8", out: "1", ok: true },
    StringTest { in: "-010/1", out: "-8", ok: true },
    StringTest { in: "-010.0", out: "-10", ok: true },
    StringTest { in: "-0o10/1", out: "-8", ok: true },
    StringTest { in: "0x10/1", out: "16", ok: true },
    StringTest { in: "0x10/0x20", out: "1/2", ok: true },
    StringTest { in: "0010", out: "10", ok: true },
    StringTest { in: "0x10.0", out: "16", ok: true },
    StringTest { in: "0x1.8", out: "3/2", ok: true },
    StringTest { in: "0X1.8p4", out: "24", ok: true },
    StringTest { in: "0x1.1E2", out: "2289/2048", ok: true },
    StringTest { in: "0b1.1E2", out: "150", ok: true },
    StringTest { in: "0B1.1P3", out: "12", ok: true },
    StringTest { in: "0o10e-2", out: "2/25", ok: true },
    StringTest { in: "0O10p-3", out: "1", ok: true },
    StringTest { in: "0b_1000/3", out: "8/3", ok: true },
    StringTest { in: "0B_10_00/0x8", out: "1", ok: true },
    StringTest { in: "0xdead/0B1101_1110_1010_1101", out: "1", ok: true },
    StringTest { in: "0B1101_1110_1010_1101/0XD_E_A_D", out: "1", ok: true },
    StringTest { in: "1_000.0", out: "1000", ok: true },
    StringTest { in: "0x_10.0", out: "16", ok: true },
    StringTest { in: "0x1_0.0", out: "16", ok: true },
    StringTest { in: "0x1.8_0", out: "3/2", ok: true },
    StringTest { in: "0X1.8p0_4", out: "24", ok: true },
    StringTest { in: "0b1.1_0E2", out: "150", ok: true },
    StringTest { in: "0o1_0e-2", out: "2/25", ok: true },
    StringTest { in: "0O_10p-3", out: "1", ok: true }
]

//go:linkname test_rat_set_string math/big.TestRatSetString
export function test_rat_set_string(mutable t: &testing::T) {
    let mutable tests: [StringTest] = nil
    tests = tests.extend(set_string_tests)
    tests = tests.extend(set_string_tests2)
    for (i, test) in tests {
        let (mutable x, ok) = (&Rat {}).set_string(test.in)
        if ok {
            if not test.ok {
                t.errorf("#%d SetString(%q) expected failure", i, test.in)
            } else if x.rat_string() != test.out {
                t.errorf("#%d SetString(%q) got %s want %s", i, test.in, x.rat_string(), test.out)
            }
        } else {
            if test.ok {
                t.errorf("#%d SetString(%q) expected success", i, test.in)
            } else if x != nil {
                t.errorf("#%d SetString(%q) got %p want nil", i, test.in, x)
            }
        }
    }
}

//go:linkname test_rat_set_string_zero math/big.TestRatSetStringZero
export function test_rat_set_string_zero(mutable t: &testing::T) {
    let (got, _) = (&Rat {}).set_string("0")
    let want = (&Rat {}).set_int64(0)
    if not reflect::deep_equal(got, want) {
        t.errorf("got %#+v, want %#+v", got, want)
    }
}

//go:linkname test_rat_scan math/big.TestRatScan
export function test_rat_scan(mutable t: &testing::T) {
    let mutable buf = bytes::Buffer {}
    for (i, test) in set_string_tests {
        let mutable x = &Rat {}
        buf.reset()
        buf.write_string(test.in)
        let (_, err) = fmt::fscanf(&buf, "%v", x)
        if (err == nil) != test.ok {
            if test.ok {
                t.errorf("#%d (%s) error: %s", i, test.in, err)
            } else {
                t.errorf("#%d (%s) expected error", i, test.in)
            }
            continue
        }
        if err == nil and x.rat_string() != test.out {
            t.errorf("#%d got %s want %s", i, x.rat_string(), test.out)
        }
    }
}

//go:linkname float_string_tests math/big.floatStringTests
let float_string_tests: [struct { in: string, prec: integer, out: string }] = [
    struct { in: string, prec: integer, out: string } { in: "0", prec: 0, out: "0" },
    struct { in: string, prec: integer, out: string } { in: "0", prec: 4, out: "0.0000" },
    struct { in: string, prec: integer, out: string } { in: "1", prec: 0, out: "1" },
    struct { in: string, prec: integer, out: string } { in: "1", prec: 2, out: "1.00" },
    struct { in: string, prec: integer, out: string } { in: "-1", prec: 0, out: "-1" },
    struct { in: string, prec: integer, out: string } { in: "0.05", prec: 1, out: "0.1" },
    struct { in: string, prec: integer, out: string } { in: "-0.05", prec: 1, out: "-0.1" },
    struct { in: string, prec: integer, out: string } { in: ".25", prec: 2, out: "0.25" },
    struct { in: string, prec: integer, out: string } { in: ".25", prec: 1, out: "0.3" },
    struct { in: string, prec: integer, out: string } { in: ".25", prec: 3, out: "0.250" },
    struct { in: string, prec: integer, out: string } { in: "-1/3", prec: 3, out: "-0.333" },
    struct { in: string, prec: integer, out: string } { in: "-2/3", prec: 4, out: "-0.6667" },
    struct { in: string, prec: integer, out: string } { in: "0.96", prec: 1, out: "1.0" },
    struct { in: string, prec: integer, out: string } { in: "0.999", prec: 2, out: "1.00" },
    struct { in: string, prec: integer, out: string } { in: "0.9", prec: 0, out: "1" },
    struct { in: string, prec: integer, out: string } { in: ".25", prec: -1, out: "0" },
    struct { in: string, prec: integer, out: string } { in: ".55", prec: -1, out: "1" }
]

//go:linkname test_float_string math/big.TestFloatString
export function test_float_string(mutable t: &testing::T) {
    for (i, test) in float_string_tests {
        let (mutable x, _) = (&Rat {}).set_string(test.in)
        if x.float_string(test.prec) != test.out {
            t.errorf("#%d got %s want %s", i, x.float_string(test.prec), test.out)
        }
    }
}

// Test inputs to Rat.SetString. The prefix "long:" causes the test
// to be skipped except in -long mode.  (The threshold is about 500us.)
let float64inputs = [
    "5e+125", "69e+267", "999e-026", "7861e-034", "75569e-254", "928609e-261", "9210917e+080",
    "84863171e+114", "653777767e+273", "5232604057e-298", "27235667517e-109",
    "653532977297e-123", "3142213164987e-294", "46202199371337e-072", "231010996856685e-073",
    "9324754620109615e+212", "78459735791271921e+049", "272104041512242479e+200",
    "6802601037806061975e+198", "20505426358836677347e-221", "836168422905420598437e-234",
    "4891559871276714924261e+222", "9e-265", "85e-037", "623e+100", "3571e+263", "81661e+153",
    "920657e-023", "4603285e-024", "87575437e-309", "245540327e+122", "6138508175e+120",
    "83356057653e+193", "619534293513e+124", "2335141086879e+218", "36167929443327e-159",
    "609610927149051e-255", "3743626360493413e-165", "94080055902682397e-242",
    "899810892172646163e+283", "7120190517612959703e+120", "25188282901709339043e-252",
    "308984926168550152811e-052", "6372891218502368041059e+064", "5e-20", "67e+14", "985e+15",
    "7693e-42", "55895e-16", "996622e-44", "7038531e-32", "60419369e-46", "702990899e-20",
    "6930161142e-48", "25933168707e+13", "596428896559e+20", "3e-23", "57e+18", "789e-35",
    "2539e-18", "76173e+28", "887745e-11", "5382571e-37", "82381273e-35", "750486563e-38",
    "3752432815e-39", "75224575729e-45", "459926601011e+15", "0", "1", "+1", "1e23", "1E23",
    "100000000000000000000000", "1e-100", "123456700", "99999999999999974834176",
    "100000000000000000000001", "100000000000000008388608", "100000000000000016777215",
    "100000000000000016777216", "-1", "-0.1", "-0", "1e-20", "625e-3",
    "1.7976931348623157e308", "-1.7976931348623157e308", "1.7976931348623159e308",
    "-1.7976931348623159e308", "1.7976931348623158e308", "-1.7976931348623158e308",
    "1.797693134862315808e308", "-1.797693134862315808e308", "1e308", "2e308", "1e309",
    "1e310", "-1e310", "1e400", "-1e400", "long:1e400000", "long:-1e400000", "1e-305",
    "1e-306", "1e-307", "1e-308", "1e-309", "1e-310", "1e-322", "5e-324", "4e-324", "3e-324",
    "2e-324", "1e-350", "long:1e-400000", "-1e-350", "long:-1e-400000",
    "2.2250738585072012e-308", "2.2250738585072011e-308", "4.630813248087435e+307",
    "22.222222222222222", "long:2." + strings::repeat("2", 4000) + "e+1",
    "1.00000000000000011102230246251565404236316680908203125",
    "1.00000000000000011102230246251565404236316680908203124",
    "1.00000000000000011102230246251565404236316680908203126",
    "long:1.00000000000000011102230246251565404236316680908203125" + strings::repeat("0", 10000) + "1",
    "4.940656458412465441765687928682213723651e-324",
    "2.470328229206232720882843964341106861825e-324",
    "2.470328302827751011111470718709768633275e-324",
    "2.225073858507201136057409796709131975935e-308", "1152921504606846975",
    "-1152921504606846975", "1152921504606846977", "-1152921504606846977", "1/3"
]

//go:linkname is_finite math/big.isFinite
// is_finite reports whether f represents a finite rational value.
// It is equivalent to !math.IsNan(f) && !math.IsInf(f, 0).
function is_finite(f: float) -> boolean {
    return math::abs(f) <= math::MAX_FLOAT64
}

//go:linkname test_float32_special_cases math/big.TestFloat32SpecialCases
export function test_float32_special_cases(mutable t: &testing::T) {
    for input in float64inputs {
        if strings::has_prefix(input, "long:") {
            if not (*long) {
                continue
            }
            input = input["long:".length()..]
        }
        let (mutable r, ok) = (&Rat {}).set_string(input)
        if not ok {
            t.errorf("Rat.SetString(%q) failed", input)
            continue
        }
        let (f, exact) = r.float32()
        if not strings::contains(input, "/") {
            let (e64, _) = strconv::parse_float(input, 32)
            let e = e64 as float32
            when {
                math::float32bits(e) == math::float32bits(f) => {
                }
                f == 0 and r.num().bit_len() == 0 => {
                }
                _ => {
                    t.errorf("strconv.ParseFloat(%q) = %g (%b), want %g (%b); delta = %g", input, e, e, f, f, f - e)
                }
            }
        }
        if not is_finite(f as float) {
            continue
        }
        if not check_is_best_approx32(t, f, r) {
            t.errorf("(input was %q)", input)
        }
        check_non_lossy_roundtrip32(t, f)
        {
            let was_exact = (&Rat {}).set_float64(f as float).cmp(r) == 0
            if was_exact != exact {
                t.errorf("Rat.SetString(%q).Float32().exact = %t, want %t", input, exact, was_exact)
            }
        }
    }
}

//go:linkname test_float64_special_cases math/big.TestFloat64SpecialCases
export function test_float64_special_cases(mutable t: &testing::T) {
    for input in float64inputs {
        if strings::has_prefix(input, "long:") {
            if not (*long) {
                continue
            }
            input = input["long:".length()..]
        }
        let (mutable r, ok) = (&Rat {}).set_string(input)
        if not ok {
            t.errorf("Rat.SetString(%q) failed", input)
            continue
        }
        let (f, exact) = r.float64()
        if not strings::contains(input, "/") {
            let (e, _) = strconv::parse_float(input, 64)
            when {
                math::float64bits(e) == math::float64bits(f) => {
                }
                f == 0 and r.num().bit_len() == 0 => {
                }
                _ => {
                    t.errorf("strconv.ParseFloat(%q) = %g (%b), want %g (%b); delta = %g", input, e, e, f, f, f - e)
                }
            }
        }
        if not is_finite(f) {
            continue
        }
        if not check_is_best_approx64(t, f, r) {
            t.errorf("(input was %q)", input)
        }
        check_non_lossy_roundtrip64(t, f)
        {
            let was_exact = (&Rat {}).set_float64(f).cmp(r) == 0
            if was_exact != exact {
                t.errorf("Rat.SetString(%q).Float64().exact = %t, want %t", input, exact, was_exact)
            }
        }
    }
}

//go:linkname test_issue31184 math/big.TestIssue31184
export function test_issue31184(mutable t: &testing::T) {
    let mutable x = Rat {}
    for want in ["-213.090", "8.192", "16.000"] {
        x.set_string(want)
        let got = x.float_string(3)
        if got != want {
            t.errorf("got %s, want %s", got, want)
        }
    }
}

//go:linkname test_issue45910 math/big.TestIssue45910
export function test_issue45910(mutable t: &testing::T) {
    let mutable x = Rat {}
    for test in [
        struct { input: string, want: boolean } { input: "1e-1000001", want: false },
        struct { input: string, want: boolean } { input: "1e-1000000", want: true },
        struct { input: string, want: boolean } { input: "1e+1000000", want: true },
        struct { input: string, want: boolean } { input: "1e+1000001", want: false },
        struct { input: string, want: boolean } { input: "0p1000000000000", want: true },
        struct { input: string, want: boolean } { input: "1p-10000001", want: false },
        struct { input: string, want: boolean } { input: "1p-10000000", want: true },
        struct { input: string, want: boolean } { input: "1p+10000000", want: true },
        struct { input: string, want: boolean } { input: "1p+10000001", want: false },
        struct { input: string, want: boolean } { input: "1.770p02041010010011001001", want: false }
    ] {
        let (_, got) = x.set_string(test.input)
        if got != test.want {
            t.errorf("SetString(%s) got ok = %v; want %v", test.input, got, test.want)
        }
    }
}

//go:linkname test_float_prec math/big.TestFloatPrec
export function test_float_prec(mutable t: &testing::T) {
    let tests: [struct { f: string, prec: integer, ok: boolean, fdec: string }] = [struct { f: string, prec: integer, ok: boolean, fdec: string } { f: "10/100", prec: 1, ok: true, fdec: "0.1" }, struct { f: string, prec: integer, ok: boolean, fdec: string } { f: "3/100", prec: 2, ok: true, fdec: "0.03" }, struct { f: string, prec: integer, ok: boolean, fdec: string } { f: "10", prec: 0, ok: true, fdec: "10" }, struct { f: string, prec: integer, ok: boolean, fdec: string } { f: "zero", prec: 0, ok: true, fdec: "0" }, struct { f: string, prec: integer, ok: boolean, fdec: string } { f: "0", prec: 0, ok: true, fdec: "0" }, struct { f: string, prec: integer, ok: boolean, fdec: string } { f: "1", prec: 0, ok: true, fdec: "1" }, struct { f: string, prec: integer, ok: boolean, fdec: string } { f: "1/2", prec: 1, ok: true, fdec: "0.5" }, struct { f: string, prec: integer, ok: boolean, fdec: string } { f: "1/3", prec: 0, ok: false, fdec: "0" }, struct { f: string, prec: integer, ok: boolean, fdec: string } { f: "1/4", prec: 2, ok: true, fdec: "0.25" }, struct { f: string, prec: integer, ok: boolean, fdec: string } { f: "1/5", prec: 1, ok: true, fdec: "0.2" }, struct { f: string, prec: integer, ok: boolean, fdec: string } { f: "1/6", prec: 1, ok: false, fdec: "0.2" }, struct { f: string, prec: integer, ok: boolean, fdec: string } { f: "1/7", prec: 0, ok: false, fdec: "0" }, struct { f: string, prec: integer, ok: boolean, fdec: string } { f: "1/8", prec: 3, ok: true, fdec: "0.125" }, struct { f: string, prec: integer, ok: boolean, fdec: string } { f: "1/9", prec: 0, ok: false, fdec: "0" }, struct { f: string, prec: integer, ok: boolean, fdec: string } { f: "1/10", prec: 1, ok: true, fdec: "0.1" }, struct { f: string, prec: integer, ok: boolean, fdec: string } { f: "1/11", prec: 0, ok: false, fdec: "0" }, struct { f: string, prec: integer, ok: boolean, fdec: string } { f: "1/12", prec: 2, ok: false, fdec: "0.08" }, struct { f: string, prec: integer, ok: boolean, fdec: string } { f: "1/13", prec: 0, ok: false, fdec: "0" }, struct { f: string, prec: integer, ok: boolean, fdec: string } { f: "1/14", prec: 1, ok: false, fdec: "0.1" }, struct { f: string, prec: integer, ok: boolean, fdec: string } { f: "1/15", prec: 1, ok: false, fdec: "0.1" }, struct { f: string, prec: integer, ok: boolean, fdec: string } { f: "1/16", prec: 4, ok: true, fdec: "0.0625" }, struct { f: string, prec: integer, ok: boolean, fdec: string } { f: "10/2", prec: 0, ok: true, fdec: "5" }, struct { f: string, prec: integer, ok: boolean, fdec: string } { f: "10/3", prec: 0, ok: false, fdec: "3" }, struct { f: string, prec: integer, ok: boolean, fdec: string } { f: "10/6", prec: 0, ok: false, fdec: "2" }, struct { f: string, prec: integer, ok: boolean, fdec: string } { f: "1/10000000", prec: 7, ok: true, fdec: "0.0000001" }, struct { f: string, prec: integer, ok: boolean, fdec: string } { f: "1/3125", prec: 5, ok: true, fdec: "0.00032" }, struct { f: string, prec: integer, ok: boolean, fdec: string } { f: "1/1024", prec: 10, ok: true, fdec: "0.0009765625" }, struct { f: string, prec: integer, ok: boolean, fdec: string } { f: "1/304000", prec: 7, ok: false, fdec: "0.0000033" }, struct { f: string, prec: integer, ok: boolean, fdec: string } {
        f: "1/48828125",
        prec: 11,
        ok: true,
        fdec: "0.00000002048",
    }]
    for test in tests {
        let mutable f = Rat {}
        if test.f != "zero" {
            let (_, ok) = f.set_string(test.f)
            if not ok {
                t.fatalf("invalid test case: f = %s", test.f)
            }
        }
        let mutable fdec = test.fdec
        {
            let mutable i = 0
            while i < 2 {
                let (prec, ok) = f.float_prec()
                if prec != test.prec or ok != test.ok {
                    t.errorf("%s: FloatPrec(%s): got prec, ok = %d, %v; want %d, %v", test.f, &f, prec, ok, test.prec, test.ok)
                }
                let s = f.float_string(test.prec)
                if s != fdec {
                    t.errorf("%s: FloatString(%s, %d): got %s; want %s", test.f, &f, prec, s, fdec)
                }
                if f.sign() > 0 {
                    f.neg(&f)
                    fdec = "-" + fdec
                }
                i += 1
            }
        }
    }
}

//go:linkname benchmark_float_prec_exact math/big.BenchmarkFloatPrecExact
export function benchmark_float_prec_exact(mutable b: &testing::B) {
    for n in [1e0, 1e1, 1e2, 1e3, 1e4, 1e5, 1e6] {
        let mutable d = new_int(5)
        let p = new_int(n as int64)
        d.exp(d, p, nil)
        let mutable r = Rat {}
        r.set_frac(new_int(1), d)
        b.run(fmt::sprint(n), function(mutable b: &testing::B) {
            {
                let mutable i = 0
                while i < b.n {
                    let (prec, ok) = r.float_prec()
                    if prec != n or not ok {
                        b.fatalf("got exact, ok = %d, %v; want %d, %v", prec, ok, n as uint64, true)
                    }
                    i += 1
                }
            }
        })
    }
}

//go:linkname benchmark_float_prec_mixed math/big.BenchmarkFloatPrecMixed
export function benchmark_float_prec_mixed(mutable b: &testing::B) {
    for n in [1e0, 1e1, 1e2, 1e3, 1e4, 1e5, 1e6] {
        let mutable d = new_int(3 * 5 * 7 * 11)
        let p = new_int(n as int64)
        d.exp(d, p, nil)
        let mutable r = Rat {}
        r.set_frac(new_int(1), d)
        b.run(fmt::sprint(n), function(mutable b: &testing::B) {
            {
                let mutable i = 0
                while i < b.n {
                    let (prec, ok) = r.float_prec()
                    if prec != n or ok {
                        b.fatalf("got exact, ok = %d, %v; want %d, %v", prec, ok, n as uint64, false)
                    }
                    i += 1
                }
            }
        })
    }
}

//go:linkname benchmark_float_prec_inexact math/big.BenchmarkFloatPrecInexact
export function benchmark_float_prec_inexact(mutable b: &testing::B) {
    for n in [1e0, 1e1, 1e2, 1e3, 1e4, 1e5, 1e6] {
        let mutable d = new_int(5)
        let p = new_int(n as int64)
        d.exp(d, p, nil)
        d.add(d, new_int(1))
        let mutable r = Rat {}
        r.set_frac(new_int(1), d)
        b.run(fmt::sprint(n), function(mutable b: &testing::B) {
            {
                let mutable i = 0
                while i < b.n {
                    let (_, ok) = r.float_prec()
                    if ok {
                        b.fatalf("got unexpected ok")
                    }
                    i += 1
                }
            }
        })
    }
}
