// Copyright 2014 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/math/big/float_test.go
module big

import flag
import fmt
import math
import strconv
import strings
import testing
import unsafe as _

function (mutable x: &FloatValue).uint64_inner() -> uint64 {
    let (u, acc) = x.uint64()
    if acc != EXACT {
        panic(fmt::sprintf("%s is not a uint64", x.text('g', 10)))
    }
    return u
}

function (mutable x: &FloatValue).int64_inner() -> int64 {
    let (i, acc) = x.int64()
    if acc != EXACT {
        panic(fmt::sprintf("%s is not an int64", x.text('g', 10)))
    }
    return i
}

//go:linkname test_float_zero_value math/big.TestFloatZeroValue
export function test_float_zero_value(mutable t: &testing::T) {
    let mutable x = FloatValue {}
    {
        let s = x.text('f', 1)
        if s != "0.0" {
            t.errorf("zero value = %s; want 0.0", s)
        }
    }
    {
        let prec = x.prec()
        if prec != 0 {
            t.errorf("prec = %d; want 0", prec)
        }
    }
    let make = function(x: integer) -> &FloatValue {
        let mutable f = FloatValue {}
        if x != 0 {
            f.set_int64(x as int64)
        }
        return &f
    }
    for test in [struct { z: integer, x: integer, y: integer, want: integer, opname: int32, op: (&FloatValue, &FloatValue, &FloatValue) -> &FloatValue } {
        z: 0,
        x: 0,
        y: 0,
        want: 0,
        opname: '+',
        op: (&FloatValue)::add,
    }, struct { z: integer, x: integer, y: integer, want: integer, opname: int32, op: (&FloatValue, &FloatValue, &FloatValue) -> &FloatValue } {
        z: 0,
        x: 1,
        y: 2,
        want: 3,
        opname: '+',
        op: (&FloatValue)::add,
    }, struct { z: integer, x: integer, y: integer, want: integer, opname: int32, op: (&FloatValue, &FloatValue, &FloatValue) -> &FloatValue } {
        z: 1,
        x: 2,
        y: 0,
        want: 2,
        opname: '+',
        op: (&FloatValue)::add,
    }, struct { z: integer, x: integer, y: integer, want: integer, opname: int32, op: (&FloatValue, &FloatValue, &FloatValue) -> &FloatValue } {
        z: 2,
        x: 0,
        y: 1,
        want: 1,
        opname: '+',
        op: (&FloatValue)::add,
    }, struct { z: integer, x: integer, y: integer, want: integer, opname: int32, op: (&FloatValue, &FloatValue, &FloatValue) -> &FloatValue } {
        z: 0,
        x: 0,
        y: 0,
        want: 0,
        opname: '-',
        op: (&FloatValue)::sub,
    }, struct { z: integer, x: integer, y: integer, want: integer, opname: int32, op: (&FloatValue, &FloatValue, &FloatValue) -> &FloatValue } {
        z: 0,
        x: 1,
        y: 2,
        want: -1,
        opname: '-',
        op: (&FloatValue)::sub,
    }, struct { z: integer, x: integer, y: integer, want: integer, opname: int32, op: (&FloatValue, &FloatValue, &FloatValue) -> &FloatValue } {
        z: 1,
        x: 2,
        y: 0,
        want: 2,
        opname: '-',
        op: (&FloatValue)::sub,
    }, struct { z: integer, x: integer, y: integer, want: integer, opname: int32, op: (&FloatValue, &FloatValue, &FloatValue) -> &FloatValue } {
        z: 2,
        x: 0,
        y: 1,
        want: -1,
        opname: '-',
        op: (&FloatValue)::sub,
    }, struct { z: integer, x: integer, y: integer, want: integer, opname: int32, op: (&FloatValue, &FloatValue, &FloatValue) -> &FloatValue } {
        z: 0,
        x: 0,
        y: 0,
        want: 0,
        opname: '*',
        op: (&FloatValue)::mul,
    }, struct { z: integer, x: integer, y: integer, want: integer, opname: int32, op: (&FloatValue, &FloatValue, &FloatValue) -> &FloatValue } {
        z: 0,
        x: 1,
        y: 2,
        want: 2,
        opname: '*',
        op: (&FloatValue)::mul,
    }, struct { z: integer, x: integer, y: integer, want: integer, opname: int32, op: (&FloatValue, &FloatValue, &FloatValue) -> &FloatValue } {
        z: 1,
        x: 2,
        y: 0,
        want: 0,
        opname: '*',
        op: (&FloatValue)::mul,
    }, struct { z: integer, x: integer, y: integer, want: integer, opname: int32, op: (&FloatValue, &FloatValue, &FloatValue) -> &FloatValue } {
        z: 2,
        x: 0,
        y: 1,
        want: 0,
        opname: '*',
        op: (&FloatValue)::mul,
    }, struct { z: integer, x: integer, y: integer, want: integer, opname: int32, op: (&FloatValue, &FloatValue, &FloatValue) -> &FloatValue } {
        z: 0,
        x: 2,
        y: 1,
        want: 2,
        opname: '/',
        op: (&FloatValue)::quo,
    }, struct { z: integer, x: integer, y: integer, want: integer, opname: int32, op: (&FloatValue, &FloatValue, &FloatValue) -> &FloatValue } {
        z: 1,
        x: 2,
        y: 0,
        want: 0,
        opname: '/',
        op: (&FloatValue)::quo,
    }, struct { z: integer, x: integer, y: integer, want: integer, opname: int32, op: (&FloatValue, &FloatValue, &FloatValue) -> &FloatValue } {
        z: 2,
        x: 0,
        y: 1,
        want: 0,
        opname: '/',
        op: (&FloatValue)::quo,
    }] {
        let mutable z = make(test.z)
        test.op(z, make(test.x), make(test.y))
        let mutable got = 0
        if not z.is_inf() {
            got = z.int64_inner() as integer
        }
        if got != test.want {
            t.errorf("%d %c %d = %d; want %d", test.x, test.opname, test.y, got, test.want)
        }
    }
}

//go:linkname make_float math/big.makeFloat
function make_float(s: string) -> &FloatValue {
    let (x, _, err) = parse_float(s, 0, 1000, TO_NEAREST_EVEN)
    if err != nil {
        panic(err)
    }
    return x
}

//go:linkname test_float_set_prec math/big.TestFloatSetPrec
export function test_float_set_prec(mutable t: &testing::T) {
    for test in [
        struct { x: string, prec: uint, want: string, acc: Accuracy } { x: "0", prec: 0, want: "0", acc: EXACT },
        struct { x: string, prec: uint, want: string, acc: Accuracy } { x: "-0", prec: 0, want: "-0", acc: EXACT },
        struct { x: string, prec: uint, want: string, acc: Accuracy } { x: "-Inf", prec: 0, want: "-Inf", acc: EXACT },
        struct { x: string, prec: uint, want: string, acc: Accuracy } { x: "+Inf", prec: 0, want: "+Inf", acc: EXACT },
        struct { x: string, prec: uint, want: string, acc: Accuracy } { x: "123", prec: 0, want: "0", acc: BELOW },
        struct { x: string, prec: uint, want: string, acc: Accuracy } { x: "-123", prec: 0, want: "-0", acc: ABOVE },
        struct { x: string, prec: uint, want: string, acc: Accuracy } { x: "0", prec: MAX_PREC, want: "0", acc: EXACT },
        struct { x: string, prec: uint, want: string, acc: Accuracy } { x: "-0", prec: MAX_PREC, want: "-0", acc: EXACT },
        struct { x: string, prec: uint, want: string, acc: Accuracy } { x: "-Inf", prec: MAX_PREC, want: "-Inf", acc: EXACT },
        struct { x: string, prec: uint, want: string, acc: Accuracy } { x: "+Inf", prec: MAX_PREC, want: "+Inf", acc: EXACT },
        struct { x: string, prec: uint, want: string, acc: Accuracy } { x: "1.5", prec: 1, want: "2", acc: ABOVE },
        struct { x: string, prec: uint, want: string, acc: Accuracy } { x: "-1.5", prec: 1, want: "-2", acc: BELOW },
        struct { x: string, prec: uint, want: string, acc: Accuracy } { x: "123", prec: 1e6, want: "123", acc: EXACT },
        struct { x: string, prec: uint, want: string, acc: Accuracy } { x: "-123", prec: 1e6, want: "-123", acc: EXACT }
    ] {
        let mutable x = make_float(test.x).set_prec(test.prec)
        let mutable prec = test.prec
        if prec > MAX_PREC {
            prec = MAX_PREC
        }
        {
            let got = x.prec()
            if got != prec {
                t.errorf("%s.SetPrec(%d).Prec() == %d; want %d", test.x, test.prec, got, prec)
            }
        }
        {
            let got = x.string()
            let acc = x.acc()
            if got != test.want or acc != test.acc {
                t.errorf("%s.SetPrec(%d) = %s (%s); want %s (%s)", test.x, test.prec, got, acc, test.want, test.acc)
            }
        }
    }
}

//go:linkname test_float_min_prec math/big.TestFloatMinPrec
export function test_float_min_prec(mutable t: &testing::T) {
    const MAX = 100
    for test in [
        struct { x: string, want: uint } { x: "0", want: 0 },
        struct { x: string, want: uint } { x: "-0", want: 0 },
        struct { x: string, want: uint } { x: "+Inf", want: 0 },
        struct { x: string, want: uint } { x: "-Inf", want: 0 },
        struct { x: string, want: uint } { x: "1", want: 1 },
        struct { x: string, want: uint } { x: "2", want: 1 },
        struct { x: string, want: uint } { x: "3", want: 2 },
        struct { x: string, want: uint } { x: "0x8001", want: 16 },
        struct { x: string, want: uint } { x: "0x8001p-1000", want: 16 },
        struct { x: string, want: uint } { x: "0x8001p+1000", want: 16 },
        struct { x: string, want: uint } { x: "0.1", want: MAX }
    ] {
        let mutable x = make_float(test.x).set_prec(MAX)
        {
            let got = x.min_prec()
            if got != test.want {
                t.errorf("%s.MinPrec() = %d; want %d", test.x, got, test.want)
            }
        }
    }
}

//go:linkname test_float_sign math/big.TestFloatSign
export function test_float_sign(mutable t: &testing::T) {
    for test in [
        struct { x: string, s: integer } { x: "-Inf", s: -1 },
        struct { x: string, s: integer } { x: "-1", s: -1 },
        struct { x: string, s: integer } { x: "-0", s: 0 },
        struct { x: string, s: integer } { x: "+0", s: 0 },
        struct { x: string, s: integer } { x: "+1", s: +1 },
        struct { x: string, s: integer } { x: "+Inf", s: +1 }
    ] {
        let mutable x = make_float(test.x)
        let s = x.sign()
        if s != test.s {
            t.errorf("%s.Sign() = %d; want %d", test.x, s, test.s)
        }
    }
}

// alike(x, y) is like x.Cmp(y) == 0 but also considers the sign of 0 (0 != -0).
function alike(mutable x: &FloatValue, mutable y: &FloatValue) -> boolean {
    return x.cmp(y) == 0 and x.signbit() == y.signbit()
}

function alike32(x: float32, y: float32) -> boolean {
    return x == y and math::signbit(x as float) == math::signbit(y as float)
}

function alike64(x: float, y: float) -> boolean {
    return x == y and math::signbit(x) == math::signbit(y)
}

//go:linkname test_float_mant_exp math/big.TestFloatMantExp
export function test_float_mant_exp(mutable t: &testing::T) {
    for test in [
        struct { x: string, mant: string, exp: integer } { x: "0", mant: "0", exp: 0 },
        struct { x: string, mant: string, exp: integer } { x: "+0", mant: "0", exp: 0 },
        struct { x: string, mant: string, exp: integer } { x: "-0", mant: "-0", exp: 0 },
        struct { x: string, mant: string, exp: integer } { x: "Inf", mant: "+Inf", exp: 0 },
        struct { x: string, mant: string, exp: integer } { x: "+Inf", mant: "+Inf", exp: 0 },
        struct { x: string, mant: string, exp: integer } { x: "-Inf", mant: "-Inf", exp: 0 },
        struct { x: string, mant: string, exp: integer } { x: "1.5", mant: "0.75", exp: 1 },
        struct { x: string, mant: string, exp: integer } { x: "1.024e3", mant: "0.5", exp: 11 },
        struct { x: string, mant: string, exp: integer } { x: "-0.125", mant: "-0.5", exp: -2 }
    ] {
        let mutable x = make_float(test.x)
        let mant = make_float(test.mant)
        let mutable m = &FloatValue {}
        let e = x.mant_exp(m)
        if not alike(m, mant) or e != test.exp {
            t.errorf("%s.MantExp() = %s, %d; want %s, %d", test.x, m.text('g', 10), e, test.mant, test.exp)
        }
    }
}

//go:linkname test_float_mant_exp_aliasing math/big.TestFloatMantExpAliasing
export function test_float_mant_exp_aliasing(mutable t: &testing::T) {
    let mutable x = make_float("0.5p10")
    {
        let e = x.mant_exp(x)
        if e != 10 {
            t.fatalf("Float.MantExp aliasing error: got %d; want 10", e)
        }
    }
    {
        let mutable want = make_float("0.5")
        if not alike(x, want) {
            t.fatalf("Float.MantExp aliasing error: got %s; want %s", x.text('g', 10), want.text('g', 10))
        }
    }
}

//go:linkname test_float_set_mant_exp math/big.TestFloatSetMantExp
export function test_float_set_mant_exp(mutable t: &testing::T) {
    for test in [
        struct { frac: string, exp: integer, z: string } { frac: "0", exp: 0, z: "0" },
        struct { frac: string, exp: integer, z: string } { frac: "+0", exp: 0, z: "0" },
        struct { frac: string, exp: integer, z: string } { frac: "-0", exp: 0, z: "-0" },
        struct { frac: string, exp: integer, z: string } { frac: "Inf", exp: 1234, z: "+Inf" },
        struct { frac: string, exp: integer, z: string } { frac: "+Inf", exp: -1234, z: "+Inf" },
        struct { frac: string, exp: integer, z: string } { frac: "-Inf", exp: -1234, z: "-Inf" },
        struct { frac: string, exp: integer, z: string } { frac: "0", exp: MIN_EXP, z: "0" },
        struct { frac: string, exp: integer, z: string } { frac: "0.25", exp: MIN_EXP, z: "+0" },
        struct { frac: string, exp: integer, z: string } { frac: "-0.25", exp: MIN_EXP, z: "-0" },
        struct { frac: string, exp: integer, z: string } { frac: "1", exp: MAX_EXP, z: "+Inf" },
        struct { frac: string, exp: integer, z: string } { frac: "2", exp: MAX_EXP - 1, z: "+Inf" },
        struct { frac: string, exp: integer, z: string } { frac: "0.75", exp: 1, z: "1.5" },
        struct { frac: string, exp: integer, z: string } { frac: "0.5", exp: 11, z: "1024" },
        struct { frac: string, exp: integer, z: string } { frac: "-0.5", exp: -2, z: "-0.125" },
        struct { frac: string, exp: integer, z: string } { frac: "32", exp: 5, z: "1024" },
        struct { frac: string, exp: integer, z: string } { frac: "1024", exp: -10, z: "1" }
    ] {
        let frac = make_float(test.frac)
        let mutable want = make_float(test.z)
        let mutable z = FloatValue {}
        z.set_mant_exp(frac, test.exp)
        if not alike(&z, want) {
            t.errorf("SetMantExp(%s, %d) = %s; want %s", test.frac, test.exp, z.text('g', 10), test.z)
        }
        let mant = &FloatValue {}
        if z.set_mant_exp(mant, want.mant_exp(mant)).cmp(want) != 0 {
            t.errorf("Inverse property not satisfied: got %s; want %s", z.text('g', 10), test.z)
        }
    }
}

//go:linkname test_float_predicates math/big.TestFloatPredicates
export function test_float_predicates(mutable t: &testing::T) {
    for test in [
        struct { x: string, sign: integer, signbit: boolean, inf: boolean } { x: "-Inf", sign: -1, signbit: true, inf: true },
        struct { x: string, sign: integer, signbit: boolean, inf: boolean } { x: "-1", sign: -1, signbit: true },
        struct { x: string, sign: integer, signbit: boolean, inf: boolean } { x: "-0", signbit: true },
        struct { x: string, sign: integer, signbit: boolean, inf: boolean } { x: "0" },
        struct { x: string, sign: integer, signbit: boolean, inf: boolean } { x: "1", sign: 1 },
        struct { x: string, sign: integer, signbit: boolean, inf: boolean } { x: "+Inf", sign: 1, inf: true }
    ] {
        let mutable x = make_float(test.x)
        {
            let got = x.signbit()
            if got != test.signbit {
                t.errorf("(%s).Signbit() = %v; want %v", test.x, got, test.signbit)
            }
        }
        {
            let got = x.sign()
            if got != test.sign {
                t.errorf("(%s).Sign() = %d; want %d", test.x, got, test.sign)
            }
        }
        {
            let got = x.is_inf()
            if got != test.inf {
                t.errorf("(%s).IsInf() = %v; want %v", test.x, got, test.inf)
            }
        }
    }
}

//go:linkname test_float_is_int math/big.TestFloatIsInt
export function test_float_is_int(mutable t: &testing::T) {
    for test in [
        "0 int", "-0 int", "1 int", "-1 int", "0.5", "1.23", "1.23e1", "1.23e2 int",
        "0.000000001e+8", "0.000000001e+9 int", "1.2345e200 int", "Inf", "+Inf", "-Inf"
    ] {
        let s = strings::trim_suffix(test, " int")
        let want = s != test
        {
            let got = make_float(s).is_int()
            if got != want {
                t.errorf("%s.IsInt() == %t", s, got)
            }
        }
    }
}

//go:linkname from_binary math/big.fromBinary
function from_binary(s: string) -> int64 {
    let (x, err) = strconv::parse_int(s, 2, 64)
    if err != nil {
        panic(err)
    }
    return x
}

//go:linkname to_binary math/big.toBinary
function to_binary(x: int64) -> string {
    return strconv::format_int(x, 2)
}

//go:linkname test_float_round_inner math/big.testFloatRound
function test_float_round_inner(mutable t: &testing::T, x: int64, r: int64, prec: uint, mode: RoundingMode) {
    let mutable ok: boolean = false
    when mode is {
        TO_NEAREST_EVEN | TO_NEAREST_AWAY => {
            ok = true
        }
        TO_ZERO => {
            if x < 0 {
                ok = r >= x
            } else {
                ok = r <= x
            }
        }
        AWAY_FROM_ZERO => {
            if x < 0 {
                ok = r <= x
            } else {
                ok = r >= x
            }
        }
        TO_NEGATIVE_INF => {
            ok = r <= x
        }
        TO_POSITIVE_INF => {
            ok = r >= x
        }
        _ => {
            panic("unreachable")
        }
    }
    if not ok {
        t.fatalf("incorrect test data for prec = %d, %s: x = %s, r = %s", prec, mode, to_binary(x), to_binary(r))
    }
    let mutable a = EXACT
    when {
        r < x => {
            a = BELOW
        }
        r > x => {
            a = ABOVE
        }
    }
    let mutable f = (&FloatValue {}).set_mode(mode).set_int64(x).set_prec(prec)
    let r1 = f.int64_inner()
    let p1 = f.prec()
    let a1 = f.acc()
    if r1 != r or p1 != prec or a1 != a {
        t.errorf("round %s (%d bits, %s) incorrect: got %s (%d bits, %s); want %s (%d bits, %s)", to_binary(x), prec, mode, to_binary(r1), p1, a1, to_binary(r), prec, a)
        return
    }
    let mutable g = (&FloatValue {}).set_mode(mode).set_prec(prec).set_int64(x)
    if not alike(g, f) {
        t.errorf("round %s (%d bits, %s) not symmetric: got %s and %s; want %s", to_binary(x), prec, mode, to_binary(g.int64_inner()), to_binary(r1), to_binary(r))
        return
    }
    let mutable h = (&FloatValue {}).set_mode(mode).set_prec(prec).set(f)
    if not alike(h, f) {
        t.errorf("round %s (%d bits, %s) not idempotent: got %s and %s; want %s", to_binary(x), prec, mode, to_binary(h.int64_inner()), to_binary(r1), to_binary(r))
        return
    }
}

//go:linkname test_float_round math/big.TestFloatRound
// test_float_round tests basic rounding.
export function test_float_round(t: &testing::T) {
    for test in [struct { prec: uint, x: string, zero: string, neven: string, naway: string, away: string } {
        prec: 5,
        x: "1000",
        zero: "1000",
        neven: "1000",
        naway: "1000",
        away: "1000",
    }, struct { prec: uint, x: string, zero: string, neven: string, naway: string, away: string } {
        prec: 5,
        x: "1001",
        zero: "1001",
        neven: "1001",
        naway: "1001",
        away: "1001",
    }, struct { prec: uint, x: string, zero: string, neven: string, naway: string, away: string } {
        prec: 5,
        x: "1010",
        zero: "1010",
        neven: "1010",
        naway: "1010",
        away: "1010",
    }, struct { prec: uint, x: string, zero: string, neven: string, naway: string, away: string } {
        prec: 5,
        x: "1011",
        zero: "1011",
        neven: "1011",
        naway: "1011",
        away: "1011",
    }, struct { prec: uint, x: string, zero: string, neven: string, naway: string, away: string } {
        prec: 5,
        x: "1100",
        zero: "1100",
        neven: "1100",
        naway: "1100",
        away: "1100",
    }, struct { prec: uint, x: string, zero: string, neven: string, naway: string, away: string } {
        prec: 5,
        x: "1101",
        zero: "1101",
        neven: "1101",
        naway: "1101",
        away: "1101",
    }, struct { prec: uint, x: string, zero: string, neven: string, naway: string, away: string } {
        prec: 5,
        x: "1110",
        zero: "1110",
        neven: "1110",
        naway: "1110",
        away: "1110",
    }, struct { prec: uint, x: string, zero: string, neven: string, naway: string, away: string } {
        prec: 5,
        x: "1111",
        zero: "1111",
        neven: "1111",
        naway: "1111",
        away: "1111",
    }, struct { prec: uint, x: string, zero: string, neven: string, naway: string, away: string } {
        prec: 4,
        x: "1000",
        zero: "1000",
        neven: "1000",
        naway: "1000",
        away: "1000",
    }, struct { prec: uint, x: string, zero: string, neven: string, naway: string, away: string } {
        prec: 4,
        x: "1001",
        zero: "1001",
        neven: "1001",
        naway: "1001",
        away: "1001",
    }, struct { prec: uint, x: string, zero: string, neven: string, naway: string, away: string } {
        prec: 4,
        x: "1010",
        zero: "1010",
        neven: "1010",
        naway: "1010",
        away: "1010",
    }, struct { prec: uint, x: string, zero: string, neven: string, naway: string, away: string } {
        prec: 4,
        x: "1011",
        zero: "1011",
        neven: "1011",
        naway: "1011",
        away: "1011",
    }, struct { prec: uint, x: string, zero: string, neven: string, naway: string, away: string } {
        prec: 4,
        x: "1100",
        zero: "1100",
        neven: "1100",
        naway: "1100",
        away: "1100",
    }, struct { prec: uint, x: string, zero: string, neven: string, naway: string, away: string } {
        prec: 4,
        x: "1101",
        zero: "1101",
        neven: "1101",
        naway: "1101",
        away: "1101",
    }, struct { prec: uint, x: string, zero: string, neven: string, naway: string, away: string } {
        prec: 4,
        x: "1110",
        zero: "1110",
        neven: "1110",
        naway: "1110",
        away: "1110",
    }, struct { prec: uint, x: string, zero: string, neven: string, naway: string, away: string } {
        prec: 4,
        x: "1111",
        zero: "1111",
        neven: "1111",
        naway: "1111",
        away: "1111",
    }, struct { prec: uint, x: string, zero: string, neven: string, naway: string, away: string } {
        prec: 3,
        x: "1000",
        zero: "1000",
        neven: "1000",
        naway: "1000",
        away: "1000",
    }, struct { prec: uint, x: string, zero: string, neven: string, naway: string, away: string } {
        prec: 3,
        x: "1001",
        zero: "1000",
        neven: "1000",
        naway: "1010",
        away: "1010",
    }, struct { prec: uint, x: string, zero: string, neven: string, naway: string, away: string } {
        prec: 3,
        x: "1010",
        zero: "1010",
        neven: "1010",
        naway: "1010",
        away: "1010",
    }, struct { prec: uint, x: string, zero: string, neven: string, naway: string, away: string } {
        prec: 3,
        x: "1011",
        zero: "1010",
        neven: "1100",
        naway: "1100",
        away: "1100",
    }, struct { prec: uint, x: string, zero: string, neven: string, naway: string, away: string } {
        prec: 3,
        x: "1100",
        zero: "1100",
        neven: "1100",
        naway: "1100",
        away: "1100",
    }, struct { prec: uint, x: string, zero: string, neven: string, naway: string, away: string } {
        prec: 3,
        x: "1101",
        zero: "1100",
        neven: "1100",
        naway: "1110",
        away: "1110",
    }, struct { prec: uint, x: string, zero: string, neven: string, naway: string, away: string } {
        prec: 3,
        x: "1110",
        zero: "1110",
        neven: "1110",
        naway: "1110",
        away: "1110",
    }, struct { prec: uint, x: string, zero: string, neven: string, naway: string, away: string } {
        prec: 3,
        x: "1111",
        zero: "1110",
        neven: "10000",
        naway: "10000",
        away: "10000",
    }, struct { prec: uint, x: string, zero: string, neven: string, naway: string, away: string } {
        prec: 3,
        x: "1000001",
        zero: "1000000",
        neven: "1000000",
        naway: "1000000",
        away: "1010000",
    }, struct { prec: uint, x: string, zero: string, neven: string, naway: string, away: string } {
        prec: 3,
        x: "1001001",
        zero: "1000000",
        neven: "1010000",
        naway: "1010000",
        away: "1010000",
    }, struct { prec: uint, x: string, zero: string, neven: string, naway: string, away: string } {
        prec: 3,
        x: "1010001",
        zero: "1010000",
        neven: "1010000",
        naway: "1010000",
        away: "1100000",
    }, struct { prec: uint, x: string, zero: string, neven: string, naway: string, away: string } {
        prec: 3,
        x: "1011001",
        zero: "1010000",
        neven: "1100000",
        naway: "1100000",
        away: "1100000",
    }, struct { prec: uint, x: string, zero: string, neven: string, naway: string, away: string } {
        prec: 3,
        x: "1100001",
        zero: "1100000",
        neven: "1100000",
        naway: "1100000",
        away: "1110000",
    }, struct { prec: uint, x: string, zero: string, neven: string, naway: string, away: string } {
        prec: 3,
        x: "1101001",
        zero: "1100000",
        neven: "1110000",
        naway: "1110000",
        away: "1110000",
    }, struct { prec: uint, x: string, zero: string, neven: string, naway: string, away: string } {
        prec: 3,
        x: "1110001",
        zero: "1110000",
        neven: "1110000",
        naway: "1110000",
        away: "10000000",
    }, struct { prec: uint, x: string, zero: string, neven: string, naway: string, away: string } {
        prec: 3,
        x: "1111001",
        zero: "1110000",
        neven: "10000000",
        naway: "10000000",
        away: "10000000",
    }, struct { prec: uint, x: string, zero: string, neven: string, naway: string, away: string } {
        prec: 2,
        x: "1000",
        zero: "1000",
        neven: "1000",
        naway: "1000",
        away: "1000",
    }, struct { prec: uint, x: string, zero: string, neven: string, naway: string, away: string } {
        prec: 2,
        x: "1001",
        zero: "1000",
        neven: "1000",
        naway: "1000",
        away: "1100",
    }, struct { prec: uint, x: string, zero: string, neven: string, naway: string, away: string } {
        prec: 2,
        x: "1010",
        zero: "1000",
        neven: "1000",
        naway: "1100",
        away: "1100",
    }, struct { prec: uint, x: string, zero: string, neven: string, naway: string, away: string } {
        prec: 2,
        x: "1011",
        zero: "1000",
        neven: "1100",
        naway: "1100",
        away: "1100",
    }, struct { prec: uint, x: string, zero: string, neven: string, naway: string, away: string } {
        prec: 2,
        x: "1100",
        zero: "1100",
        neven: "1100",
        naway: "1100",
        away: "1100",
    }, struct { prec: uint, x: string, zero: string, neven: string, naway: string, away: string } {
        prec: 2,
        x: "1101",
        zero: "1100",
        neven: "1100",
        naway: "1100",
        away: "10000",
    }, struct { prec: uint, x: string, zero: string, neven: string, naway: string, away: string } {
        prec: 2,
        x: "1110",
        zero: "1100",
        neven: "10000",
        naway: "10000",
        away: "10000",
    }, struct { prec: uint, x: string, zero: string, neven: string, naway: string, away: string } {
        prec: 2,
        x: "1111",
        zero: "1100",
        neven: "10000",
        naway: "10000",
        away: "10000",
    }, struct { prec: uint, x: string, zero: string, neven: string, naway: string, away: string } {
        prec: 2,
        x: "1000001",
        zero: "1000000",
        neven: "1000000",
        naway: "1000000",
        away: "1100000",
    }, struct { prec: uint, x: string, zero: string, neven: string, naway: string, away: string } {
        prec: 2,
        x: "1001001",
        zero: "1000000",
        neven: "1000000",
        naway: "1000000",
        away: "1100000",
    }, struct { prec: uint, x: string, zero: string, neven: string, naway: string, away: string } {
        prec: 2,
        x: "1010001",
        zero: "1000000",
        neven: "1100000",
        naway: "1100000",
        away: "1100000",
    }, struct { prec: uint, x: string, zero: string, neven: string, naway: string, away: string } {
        prec: 2,
        x: "1011001",
        zero: "1000000",
        neven: "1100000",
        naway: "1100000",
        away: "1100000",
    }, struct { prec: uint, x: string, zero: string, neven: string, naway: string, away: string } {
        prec: 2,
        x: "1100001",
        zero: "1100000",
        neven: "1100000",
        naway: "1100000",
        away: "10000000",
    }, struct { prec: uint, x: string, zero: string, neven: string, naway: string, away: string } {
        prec: 2,
        x: "1101001",
        zero: "1100000",
        neven: "1100000",
        naway: "1100000",
        away: "10000000",
    }, struct { prec: uint, x: string, zero: string, neven: string, naway: string, away: string } {
        prec: 2,
        x: "1110001",
        zero: "1100000",
        neven: "10000000",
        naway: "10000000",
        away: "10000000",
    }, struct { prec: uint, x: string, zero: string, neven: string, naway: string, away: string } {
        prec: 2,
        x: "1111001",
        zero: "1100000",
        neven: "10000000",
        naway: "10000000",
        away: "10000000",
    }, struct { prec: uint, x: string, zero: string, neven: string, naway: string, away: string } {
        prec: 1,
        x: "1000",
        zero: "1000",
        neven: "1000",
        naway: "1000",
        away: "1000",
    }, struct { prec: uint, x: string, zero: string, neven: string, naway: string, away: string } {
        prec: 1,
        x: "1001",
        zero: "1000",
        neven: "1000",
        naway: "1000",
        away: "10000",
    }, struct { prec: uint, x: string, zero: string, neven: string, naway: string, away: string } {
        prec: 1,
        x: "1010",
        zero: "1000",
        neven: "1000",
        naway: "1000",
        away: "10000",
    }, struct { prec: uint, x: string, zero: string, neven: string, naway: string, away: string } {
        prec: 1,
        x: "1011",
        zero: "1000",
        neven: "1000",
        naway: "1000",
        away: "10000",
    }, struct { prec: uint, x: string, zero: string, neven: string, naway: string, away: string } {
        prec: 1,
        x: "1100",
        zero: "1000",
        neven: "10000",
        naway: "10000",
        away: "10000",
    }, struct { prec: uint, x: string, zero: string, neven: string, naway: string, away: string } {
        prec: 1,
        x: "1101",
        zero: "1000",
        neven: "10000",
        naway: "10000",
        away: "10000",
    }, struct { prec: uint, x: string, zero: string, neven: string, naway: string, away: string } {
        prec: 1,
        x: "1110",
        zero: "1000",
        neven: "10000",
        naway: "10000",
        away: "10000",
    }, struct { prec: uint, x: string, zero: string, neven: string, naway: string, away: string } {
        prec: 1,
        x: "1111",
        zero: "1000",
        neven: "10000",
        naway: "10000",
        away: "10000",
    }, struct { prec: uint, x: string, zero: string, neven: string, naway: string, away: string } {
        prec: 1,
        x: "1000001",
        zero: "1000000",
        neven: "1000000",
        naway: "1000000",
        away: "10000000",
    }, struct { prec: uint, x: string, zero: string, neven: string, naway: string, away: string } {
        prec: 1,
        x: "1001001",
        zero: "1000000",
        neven: "1000000",
        naway: "1000000",
        away: "10000000",
    }, struct { prec: uint, x: string, zero: string, neven: string, naway: string, away: string } {
        prec: 1,
        x: "1010001",
        zero: "1000000",
        neven: "1000000",
        naway: "1000000",
        away: "10000000",
    }, struct { prec: uint, x: string, zero: string, neven: string, naway: string, away: string } {
        prec: 1,
        x: "1011001",
        zero: "1000000",
        neven: "1000000",
        naway: "1000000",
        away: "10000000",
    }, struct { prec: uint, x: string, zero: string, neven: string, naway: string, away: string } {
        prec: 1,
        x: "1100001",
        zero: "1000000",
        neven: "10000000",
        naway: "10000000",
        away: "10000000",
    }, struct { prec: uint, x: string, zero: string, neven: string, naway: string, away: string } {
        prec: 1,
        x: "1101001",
        zero: "1000000",
        neven: "10000000",
        naway: "10000000",
        away: "10000000",
    }, struct { prec: uint, x: string, zero: string, neven: string, naway: string, away: string } {
        prec: 1,
        x: "1110001",
        zero: "1000000",
        neven: "10000000",
        naway: "10000000",
        away: "10000000",
    }, struct { prec: uint, x: string, zero: string, neven: string, naway: string, away: string } {
        prec: 1,
        x: "1111001",
        zero: "1000000",
        neven: "10000000",
        naway: "10000000",
        away: "10000000",
    }] {
        let x = from_binary(test.x)
        let z = from_binary(test.zero)
        let e = from_binary(test.neven)
        let n = from_binary(test.naway)
        let a = from_binary(test.away)
        let prec = test.prec
        test_float_round_inner(t, x, z, prec, TO_ZERO)
        test_float_round_inner(t, x, e, prec, TO_NEAREST_EVEN)
        test_float_round_inner(t, x, n, prec, TO_NEAREST_AWAY)
        test_float_round_inner(t, x, a, prec, AWAY_FROM_ZERO)
        test_float_round_inner(t, x, z, prec, TO_NEGATIVE_INF)
        test_float_round_inner(t, x, a, prec, TO_POSITIVE_INF)
        test_float_round_inner(t, -x, -a, prec, TO_NEGATIVE_INF)
        test_float_round_inner(t, -x, -z, prec, TO_POSITIVE_INF)
    }
}

//go:linkname test_float_round24 math/big.TestFloatRound24
// test_float_round24 tests that rounding a float64 to 24 bits
// matches IEEE 754 rounding to nearest when converting a
// float64 to a float32 (excluding denormal numbers).
export function test_float_round24(mutable t: &testing::T) {
    const X0 = (1 << 26) - 0x10
    {
        let mutable d = 0
        while d <= 0x10 {
            let x = (X0 + d) as float
            let mutable f = (&FloatValue {}).set_prec(24).set_float64(x)
            let (got, _) = f.float32()
            let want = x as float32
            if got != want {
                t.errorf("Round(%g, 24) = %g; want %g", x, got, want)
            }
            d += 1
        }
    }
}

//go:linkname test_float_set_uint64 math/big.TestFloatSetUint64
export function test_float_set_uint64(mutable t: &testing::T) {
    for want in [0, 1, 2, 10, 100, (1 << 32) - 1, 1 << 32, (1 << 64) - 1] {
        let mutable f = FloatValue {}
        f.set_uint64(want)
        {
            let got = f.uint64_inner()
            if got != want {
                t.errorf("got %#x (%s); want %#x", got, f.text('p', 0), want)
            }
        }
    }
    // test basic rounding behavior (exhaustive rounding testing is done elsewhere)
    const X: uint64 = 0x8765432187654321
    {
        let mutable prec = 1 as uint
        while prec <= 64 {
            let mutable f = (&FloatValue {}).set_prec(prec).set_mode(TO_ZERO).set_uint64(X)
            let got = f.uint64_inner()
            let want = X & ~((1 << (64 - prec)) - 1)
            if got != want {
                t.errorf("got %#x (%s); want %#x", got, f.text('p', 0), want)
            }
            prec += 1
        }
    }
}

//go:linkname test_float_set_int64 math/big.TestFloatSetInt64
export function test_float_set_int64(mutable t: &testing::T) {
    for want in [0, 1, 2, 10, 100, (1 << 32) - 1, 1 << 32, (1 << 63) - 1] {
        for i in 0..<([integer; 2])::zero().length() {
            if i & 1 != 0 {
                want = -want
            }
            let mutable f = FloatValue {}
            f.set_int64(want)
            {
                let got = f.int64_inner()
                if got != want {
                    t.errorf("got %#x (%s); want %#x", got, f.text('p', 0), want)
                }
            }
        }
    }
    // test basic rounding behavior (exhaustive rounding testing is done elsewhere)
    const X: int64 = 0x7654321076543210
    {
        let mutable prec = 1 as uint
        while prec <= 63 {
            let mutable f = (&FloatValue {}).set_prec(prec).set_mode(TO_ZERO).set_int64(X)
            let got = f.int64_inner()
            let want = X & ~((1 << (63 - prec)) - 1)
            if got != want {
                t.errorf("got %#x (%s); want %#x", got, f.text('p', 0), want)
            }
            prec += 1
        }
    }
}

//go:linkname test_float_set_float64 math/big.TestFloatSetFloat64
export function test_float_set_float64(mutable t: &testing::T) {
    for want in [
        0, 1, 2, 12345, 1e10, 1e100, 3.14159265e10, 2.718281828e-123, 1.0 / 3, math::MAX_FLOAT32,
        math::MAX_FLOAT64, math::SMALLEST_NONZERO_FLOAT32, math::SMALLEST_NONZERO_FLOAT64,
        math::inf(-1), math::inf(0), -math::inf(1)
    ] {
        for i in 0..<([integer; 2])::zero().length() {
            if i & 1 != 0 {
                want = -want
            }
            let mutable f = FloatValue {}
            f.set_float64(want)
            {
                let (got, acc) = f.float64()
                if got != want or acc != EXACT {
                    t.errorf("got %g (%s, %s); want %g (Exact)", got, f.text('p', 0), acc, want)
                }
            }
        }
    }
    // test basic rounding behavior (exhaustive rounding testing is done elsewhere)
    const X: uint64 = 0x8765432143218
    {
        let mutable prec = 1 as uint
        while prec <= 52 {
            let mutable f = (&FloatValue {}).set_prec(prec).set_mode(TO_ZERO).set_float64(X as float)
            let (got, _) = f.float64()
            let want = (X & ~((1 << (52 - prec)) - 1)) as float
            if got != want {
                t.errorf("got %g (%s); want %g", got, f.text('p', 0), want)
            }
            prec += 1
        }
    }
    defer function() {
        {
            let (p, ok) = try_as<ErrNaN>(recover())
            if not ok {
                t.errorf("got %v; want ErrNaN panic", p)
            }
        }
    }()
    let mutable f = FloatValue {}
    f.set_float64(math::nan())
    t.errorf("got %s; want ErrNaN panic", f.text('p', 0))
}

//go:linkname test_float_set_int math/big.TestFloatSetInt
export function test_float_set_int(mutable t: &testing::T) {
    for want in [
        "0", "1", "-1", "1234567890", "123456789012345678901234567890",
        "123456789012345678901234567890123456789012345678901234567890123456789012345678901234567890"
    ] {
        let mutable x = Int {}
        let (_, ok) = x.set_string(want, 0)
        if not ok {
            t.errorf("invalid integer %s", want)
            continue
        }
        let mutable n = x.bit_len()
        let mutable f = FloatValue {}
        f.set_int(&x)
        if n < 64 {
            n = 64
        }
        {
            let prec = f.prec()
            if prec != n as uint {
                t.errorf("got prec = %d; want %d", prec, n)
            }
        }
        let got = f.text('g', 100)
        if got != want {
            t.errorf("got %s (%s); want %s", got, f.text('p', 0), want)
        }
    }
}

//go:linkname test_float_set_rat math/big.TestFloatSetRat
export function test_float_set_rat(mutable t: &testing::T) {
    for want in [
        "0", "1", "-1", "1234567890", "123456789012345678901234567890",
        "123456789012345678901234567890123456789012345678901234567890123456789012345678901234567890",
        "1.2", "3.14159265"
    ] {
        let mutable x = Rat {}
        let (_, ok) = x.set_string(want)
        if not ok {
            t.errorf("invalid fraction %s", want)
            continue
        }
        let mutable n = max(x.num().bit_len(), x.denom().bit_len())
        let mutable f1 = FloatValue {}
        let mutable f2 = FloatValue {}
        f2.set_prec(1000)
        f1.set_rat(&x)
        f2.set_rat(&x)
        if n < 64 {
            n = 64
        }
        {
            let prec = f1.prec()
            if prec != n as uint {
                t.errorf("got prec = %d; want %d", prec, n)
            }
        }
        let got = f2.text('g', 100)
        if got != want {
            t.errorf("got %s (%s); want %s", got, f2.text('p', 0), want)
        }
    }
}

//go:linkname test_float_set_inf math/big.TestFloatSetInf
export function test_float_set_inf(mutable t: &testing::T) {
    let mutable f = FloatValue {}
    for test in [struct { signbit: boolean, prec: uint, want: string } { signbit: false, prec: 0, want: "+Inf" }, struct { signbit: boolean, prec: uint, want: string } { signbit: true, prec: 0, want: "-Inf" }, struct { signbit: boolean, prec: uint, want: string } { signbit: false, prec: 10, want: "+Inf" }, struct { signbit: boolean, prec: uint, want: string } { signbit: true, prec: 30, want: "-Inf" }] {
        let mutable x = f.set_prec(test.prec).set_inf(test.signbit)
        {
            let got = x.string()
            if got != test.want or x.prec() != test.prec {
                t.errorf("SetInf(%v) = %s (prec = %d); want %s (prec = %d)", test.signbit, got, x.prec(), test.want, test.prec)
            }
        }
    }
}

//go:linkname test_float_uint64 math/big.TestFloatUint64
export function test_float_uint64(mutable t: &testing::T) {
    for test in [
        struct { x: string, out: uint64, acc: Accuracy } { x: "-Inf", out: 0, acc: ABOVE },
        struct { x: string, out: uint64, acc: Accuracy } { x: "-1", out: 0, acc: ABOVE },
        struct { x: string, out: uint64, acc: Accuracy } { x: "-1e-1000", out: 0, acc: ABOVE },
        struct { x: string, out: uint64, acc: Accuracy } { x: "-0", out: 0, acc: EXACT },
        struct { x: string, out: uint64, acc: Accuracy } { x: "0", out: 0, acc: EXACT },
        struct { x: string, out: uint64, acc: Accuracy } { x: "1e-1000", out: 0, acc: BELOW },
        struct { x: string, out: uint64, acc: Accuracy } { x: "1", out: 1, acc: EXACT },
        struct { x: string, out: uint64, acc: Accuracy } { x: "1.000000000000000000001", out: 1, acc: BELOW },
        struct { x: string, out: uint64, acc: Accuracy } { x: "12345.0", out: 12345, acc: EXACT },
        struct { x: string, out: uint64, acc: Accuracy } { x: "12345.000000000000000000001", out: 12345, acc: BELOW },
        struct { x: string, out: uint64, acc: Accuracy } { x: "18446744073709551615", out: 18446744073709551615, acc: EXACT },
        struct { x: string, out: uint64, acc: Accuracy } { x: "18446744073709551615.000000000000000000001", out: math::MAX_UINT64, acc: BELOW },
        struct { x: string, out: uint64, acc: Accuracy } { x: "18446744073709551616", out: math::MAX_UINT64, acc: BELOW },
        struct { x: string, out: uint64, acc: Accuracy } { x: "1e10000", out: math::MAX_UINT64, acc: BELOW },
        struct { x: string, out: uint64, acc: Accuracy } { x: "+Inf", out: math::MAX_UINT64, acc: BELOW }
    ] {
        let mutable x = make_float(test.x)
        let (out, acc) = x.uint64()
        if out != test.out or acc != test.acc {
            t.errorf("%s: got %d (%s); want %d (%s)", test.x, out, acc, test.out, test.acc)
        }
    }
}

//go:linkname test_float_int64 math/big.TestFloatInt64
export function test_float_int64(mutable t: &testing::T) {
    for test in [
        struct { x: string, out: int64, acc: Accuracy } { x: "-Inf", out: math::MIN_INT64, acc: ABOVE },
        struct { x: string, out: int64, acc: Accuracy } { x: "-1e10000", out: math::MIN_INT64, acc: ABOVE },
        struct { x: string, out: int64, acc: Accuracy } { x: "-9223372036854775809", out: math::MIN_INT64, acc: ABOVE },
        struct { x: string, out: int64, acc: Accuracy } { x: "-9223372036854775808.000000000000000000001", out: math::MIN_INT64, acc: ABOVE },
        struct { x: string, out: int64, acc: Accuracy } { x: "-9223372036854775808", out: -9223372036854775808, acc: EXACT },
        struct { x: string, out: int64, acc: Accuracy } { x: "-9223372036854775807.000000000000000000001", out: -9223372036854775807, acc: ABOVE },
        struct { x: string, out: int64, acc: Accuracy } { x: "-9223372036854775807", out: -9223372036854775807, acc: EXACT },
        struct { x: string, out: int64, acc: Accuracy } { x: "-12345.000000000000000000001", out: -12345, acc: ABOVE },
        struct { x: string, out: int64, acc: Accuracy } { x: "-12345.0", out: -12345, acc: EXACT },
        struct { x: string, out: int64, acc: Accuracy } { x: "-1.000000000000000000001", out: -1, acc: ABOVE },
        struct { x: string, out: int64, acc: Accuracy } { x: "-1.5", out: -1, acc: ABOVE },
        struct { x: string, out: int64, acc: Accuracy } { x: "-1", out: -1, acc: EXACT },
        struct { x: string, out: int64, acc: Accuracy } { x: "-1e-1000", out: 0, acc: ABOVE },
        struct { x: string, out: int64, acc: Accuracy } { x: "0", out: 0, acc: EXACT },
        struct { x: string, out: int64, acc: Accuracy } { x: "1e-1000", out: 0, acc: BELOW },
        struct { x: string, out: int64, acc: Accuracy } { x: "1", out: 1, acc: EXACT },
        struct { x: string, out: int64, acc: Accuracy } { x: "1.000000000000000000001", out: 1, acc: BELOW },
        struct { x: string, out: int64, acc: Accuracy } { x: "1.5", out: 1, acc: BELOW },
        struct { x: string, out: int64, acc: Accuracy } { x: "12345.0", out: 12345, acc: EXACT },
        struct { x: string, out: int64, acc: Accuracy } { x: "12345.000000000000000000001", out: 12345, acc: BELOW },
        struct { x: string, out: int64, acc: Accuracy } { x: "9223372036854775807", out: 9223372036854775807, acc: EXACT },
        struct { x: string, out: int64, acc: Accuracy } { x: "9223372036854775807.000000000000000000001", out: math::MAX_INT64, acc: BELOW },
        struct { x: string, out: int64, acc: Accuracy } { x: "9223372036854775808", out: math::MAX_INT64, acc: BELOW },
        struct { x: string, out: int64, acc: Accuracy } { x: "1e10000", out: math::MAX_INT64, acc: BELOW },
        struct { x: string, out: int64, acc: Accuracy } { x: "+Inf", out: math::MAX_INT64, acc: BELOW }
    ] {
        let mutable x = make_float(test.x)
        let (out, acc) = x.int64()
        if out != test.out or acc != test.acc {
            t.errorf("%s: got %d (%s); want %d (%s)", test.x, out, acc, test.out, test.acc)
        }
    }
}

//go:linkname test_float_float32 math/big.TestFloatFloat32
export function test_float_float32(mutable t: &testing::T) {
    for test in [
        struct { x: string, out: float32, acc: Accuracy } { x: "0", out: 0, acc: EXACT },
        struct { x: string, out: float32, acc: Accuracy } { x: "1e-1000", out: 0, acc: BELOW },
        struct { x: string, out: float32, acc: Accuracy } { x: "0x0.000002p-127", out: 0, acc: BELOW },
        struct { x: string, out: float32, acc: Accuracy } { x: "0x.0000010p-126", out: 0, acc: BELOW },
        struct { x: string, out: float32, acc: Accuracy } { x: "1.401298464e-45", out: math::SMALLEST_NONZERO_FLOAT32, acc: ABOVE },
        struct { x: string, out: float32, acc: Accuracy } { x: "0x.ffffff8p-149", out: math::SMALLEST_NONZERO_FLOAT32, acc: ABOVE },
        struct { x: string, out: float32, acc: Accuracy } { x: "0x.0000018p-126", out: math::SMALLEST_NONZERO_FLOAT32, acc: ABOVE },
        struct { x: string, out: float32, acc: Accuracy } { x: "0x.0000020p-126", out: math::SMALLEST_NONZERO_FLOAT32, acc: EXACT },
        struct { x: string, out: float32, acc: Accuracy } { x: "0x.8p-148", out: math::SMALLEST_NONZERO_FLOAT32, acc: EXACT },
        struct { x: string, out: float32, acc: Accuracy } { x: "1p-149", out: math::SMALLEST_NONZERO_FLOAT32, acc: EXACT },
        struct { x: string, out: float32, acc: Accuracy } { x: "0x.fffffep-126", out: math::float32frombits(0x7fffff), acc: EXACT },
        struct { x: string, out: float32, acc: Accuracy } { x: "0x0.0000001p-126", out: math::float32frombits(0x00000000), acc: BELOW },
        struct { x: string, out: float32, acc: Accuracy } { x: "0x0.0000008p-126", out: math::float32frombits(0x00000000), acc: BELOW },
        struct { x: string, out: float32, acc: Accuracy } { x: "0x0.0000010p-126", out: math::float32frombits(0x00000000), acc: BELOW },
        struct { x: string, out: float32, acc: Accuracy } { x: "0x0.0000011p-126", out: math::float32frombits(0x00000001), acc: ABOVE },
        struct { x: string, out: float32, acc: Accuracy } { x: "0x0.0000018p-126", out: math::float32frombits(0x00000001), acc: ABOVE },
        struct { x: string, out: float32, acc: Accuracy } { x: "0x1.0000000p-149", out: math::float32frombits(0x00000001), acc: EXACT },
        struct { x: string, out: float32, acc: Accuracy } { x: "0x0.0000020p-126", out: math::float32frombits(0x00000001), acc: EXACT },
        struct { x: string, out: float32, acc: Accuracy } { x: "0x0.fffffe0p-126", out: math::float32frombits(0x007fffff), acc: EXACT },
        struct { x: string, out: float32, acc: Accuracy } { x: "0x1.0000000p-126", out: math::float32frombits(0x00800000), acc: EXACT },
        struct { x: string, out: float32, acc: Accuracy } { x: "0x0.8p-149", out: math::float32frombits(0x000000000), acc: BELOW },
        struct { x: string, out: float32, acc: Accuracy } { x: "0x0.9p-149", out: math::float32frombits(0x000000001), acc: ABOVE },
        struct { x: string, out: float32, acc: Accuracy } { x: "0x0.ap-149", out: math::float32frombits(0x000000001), acc: ABOVE },
        struct { x: string, out: float32, acc: Accuracy } { x: "0x0.bp-149", out: math::float32frombits(0x000000001), acc: ABOVE },
        struct { x: string, out: float32, acc: Accuracy } { x: "0x0.cp-149", out: math::float32frombits(0x000000001), acc: ABOVE },
        struct { x: string, out: float32, acc: Accuracy } { x: "0x1.0p-149", out: math::float32frombits(0x000000001), acc: EXACT },
        struct { x: string, out: float32, acc: Accuracy } { x: "0x1.7p-149", out: math::float32frombits(0x000000001), acc: BELOW },
        struct { x: string, out: float32, acc: Accuracy } { x: "0x1.8p-149", out: math::float32frombits(0x000000002), acc: ABOVE },
        struct { x: string, out: float32, acc: Accuracy } { x: "0x1.9p-149", out: math::float32frombits(0x000000002), acc: ABOVE },
        struct { x: string, out: float32, acc: Accuracy } { x: "0x2.0p-149", out: math::float32frombits(0x000000002), acc: EXACT },
        struct { x: string, out: float32, acc: Accuracy } { x: "0x2.8p-149", out: math::float32frombits(0x000000002), acc: BELOW },
        struct { x: string, out: float32, acc: Accuracy } { x: "0x2.9p-149", out: math::float32frombits(0x000000003), acc: ABOVE },
        struct { x: string, out: float32, acc: Accuracy } { x: "0x3.0p-149", out: math::float32frombits(0x000000003), acc: EXACT },
        struct { x: string, out: float32, acc: Accuracy } { x: "0x3.7p-149", out: math::float32frombits(0x000000003), acc: BELOW },
        struct { x: string, out: float32, acc: Accuracy } { x: "0x3.8p-149", out: math::float32frombits(0x000000004), acc: ABOVE },
        struct { x: string, out: float32, acc: Accuracy } { x: "0x4.0p-149", out: math::float32frombits(0x000000004), acc: EXACT },
        struct { x: string, out: float32, acc: Accuracy } { x: "0x4.8p-149", out: math::float32frombits(0x000000004), acc: BELOW },
        struct { x: string, out: float32, acc: Accuracy } { x: "0x4.9p-149", out: math::float32frombits(0x000000005), acc: ABOVE },
        struct { x: string, out: float32, acc: Accuracy } { x: "0x7.7p-149", out: math::float32frombits(0x000000007), acc: BELOW },
        struct { x: string, out: float32, acc: Accuracy } { x: "0x7.8p-149", out: math::float32frombits(0x000000008), acc: ABOVE },
        struct { x: string, out: float32, acc: Accuracy } { x: "0x7.9p-149", out: math::float32frombits(0x000000008), acc: ABOVE },
        struct { x: string, out: float32, acc: Accuracy } { x: "0x.ffffffp-126", out: math::float32frombits(0x00800000), acc: ABOVE },
        struct { x: string, out: float32, acc: Accuracy } { x: "1p-126", out: math::float32frombits(0x00800000), acc: EXACT },
        struct { x: string, out: float32, acc: Accuracy } { x: "0x1.fffffep-126", out: math::float32frombits(0x00ffffff), acc: EXACT },
        struct { x: string, out: float32, acc: Accuracy } { x: "0x1.ffffffp-126", out: math::float32frombits(0x01000000), acc: ABOVE },
        struct { x: string, out: float32, acc: Accuracy } { x: "1", out: 1, acc: EXACT },
        struct { x: string, out: float32, acc: Accuracy } { x: "1.000000000000000000001", out: 1, acc: BELOW },
        struct { x: string, out: float32, acc: Accuracy } { x: "12345.0", out: 12345, acc: EXACT },
        struct { x: string, out: float32, acc: Accuracy } { x: "12345.000000000000000000001", out: 12345, acc: BELOW },
        struct { x: string, out: float32, acc: Accuracy } { x: "0x1.fffffe0p127", out: math::MAX_FLOAT32, acc: EXACT },
        struct { x: string, out: float32, acc: Accuracy } { x: "0x1.fffffe8p127", out: math::MAX_FLOAT32, acc: BELOW },
        struct { x: string, out: float32, acc: Accuracy } { x: "0x1.ffffff0p127", out: math::inf(+1) as float32, acc: ABOVE },
        struct { x: string, out: float32, acc: Accuracy } { x: "0x1p128", out: math::inf(+1) as float32, acc: ABOVE },
        struct { x: string, out: float32, acc: Accuracy } { x: "1e10000", out: math::inf(+1) as float32, acc: ABOVE },
        struct { x: string, out: float32, acc: Accuracy } { x: "0x1.ffffff0p2147483646", out: math::inf(+1) as float32, acc: ABOVE },
        struct { x: string, out: float32, acc: Accuracy } { x: "Inf", out: math::inf(+1) as float32, acc: EXACT }
    ] {
        {
            let mutable i = 0
            while i < 2 {
                let mutable tx = test.x
                let mutable tout = test.out
                let mutable tacc = test.acc
                if i != 0 {
                    tx = "-" + tx
                    tout = -tout
                    tacc = -tacc
                }
                {
                    let (f, err) = strconv::parse_float(tx, 32)
                    if err == nil and not alike32(f as float32, tout) {
                        t.errorf("%s: got %g; want %g (incorrect test data)", tx, f, tout)
                    }
                }
                let mutable x = make_float(tx)
                let (out, acc) = x.float32()
                if not alike32(out, tout) or acc != tacc {
                    t.errorf("%s: got %g (%#08x, %s); want %g (%#08x, %s)", tx, out, math::float32bits(out), acc, test.out, math::float32bits(test.out), tacc)
                }
                let mutable x2 = FloatValue {}
                let (out2, acc2) = x2.set_float64(out as float).float32()
                if not alike32(out2, out) or acc2 != EXACT {
                    t.errorf("idempotency test: got %g (%s); want %g (Exact)", out2, acc2, out)
                }
                i += 1
            }
        }
    }
}

//go:linkname test_float_float64 math/big.TestFloatFloat64
export function test_float_float64(mutable t: &testing::T) {
    const SMALLEST_NORMAL_FLOAT64 = 2.2250738585072014e-308
    for test in [
        struct { x: string, out: float, acc: Accuracy } { x: "0", out: 0, acc: EXACT },
        struct { x: string, out: float, acc: Accuracy } { x: "1e-1000", out: 0, acc: BELOW },
        struct { x: string, out: float, acc: Accuracy } { x: "0x0.0000000000001p-1023", out: 0, acc: BELOW },
        struct { x: string, out: float, acc: Accuracy } { x: "0x0.00000000000008p-1022", out: 0, acc: BELOW },
        struct { x: string, out: float, acc: Accuracy } { x: "0x0.0000000000000cp-1022", out: math::SMALLEST_NONZERO_FLOAT64, acc: ABOVE },
        struct { x: string, out: float, acc: Accuracy } { x: "0x0.00000000000010p-1022", out: math::SMALLEST_NONZERO_FLOAT64, acc: EXACT },
        struct { x: string, out: float, acc: Accuracy } { x: "0x.8p-1073", out: math::SMALLEST_NONZERO_FLOAT64, acc: EXACT },
        struct { x: string, out: float, acc: Accuracy } { x: "1p-1074", out: math::SMALLEST_NONZERO_FLOAT64, acc: EXACT },
        struct { x: string, out: float, acc: Accuracy } { x: "0x.fffffffffffffp-1022", out: math::float64frombits(0x000fffffffffffff), acc: EXACT },
        struct { x: string, out: float, acc: Accuracy } { x: "0x0.00000000000001p-1022", out: math::float64frombits(0x00000000000000000), acc: BELOW },
        struct { x: string, out: float, acc: Accuracy } { x: "0x0.00000000000004p-1022", out: math::float64frombits(0x00000000000000000), acc: BELOW },
        struct { x: string, out: float, acc: Accuracy } { x: "0x0.00000000000008p-1022", out: math::float64frombits(0x00000000000000000), acc: BELOW },
        struct { x: string, out: float, acc: Accuracy } { x: "0x0.00000000000009p-1022", out: math::float64frombits(0x00000000000000001), acc: ABOVE },
        struct { x: string, out: float, acc: Accuracy } { x: "0x0.0000000000000ap-1022", out: math::float64frombits(0x00000000000000001), acc: ABOVE },
        struct { x: string, out: float, acc: Accuracy } { x: "0x0.8p-1074", out: math::float64frombits(0x00000000000000000), acc: BELOW },
        struct { x: string, out: float, acc: Accuracy } { x: "0x0.9p-1074", out: math::float64frombits(0x00000000000000001), acc: ABOVE },
        struct { x: string, out: float, acc: Accuracy } { x: "0x0.ap-1074", out: math::float64frombits(0x00000000000000001), acc: ABOVE },
        struct { x: string, out: float, acc: Accuracy } { x: "0x0.bp-1074", out: math::float64frombits(0x00000000000000001), acc: ABOVE },
        struct { x: string, out: float, acc: Accuracy } { x: "0x0.cp-1074", out: math::float64frombits(0x00000000000000001), acc: ABOVE },
        struct { x: string, out: float, acc: Accuracy } { x: "0x1.0p-1074", out: math::float64frombits(0x00000000000000001), acc: EXACT },
        struct { x: string, out: float, acc: Accuracy } { x: "0x1.7p-1074", out: math::float64frombits(0x00000000000000001), acc: BELOW },
        struct { x: string, out: float, acc: Accuracy } { x: "0x1.8p-1074", out: math::float64frombits(0x00000000000000002), acc: ABOVE },
        struct { x: string, out: float, acc: Accuracy } { x: "0x1.9p-1074", out: math::float64frombits(0x00000000000000002), acc: ABOVE },
        struct { x: string, out: float, acc: Accuracy } { x: "0x2.0p-1074", out: math::float64frombits(0x00000000000000002), acc: EXACT },
        struct { x: string, out: float, acc: Accuracy } { x: "0x2.8p-1074", out: math::float64frombits(0x00000000000000002), acc: BELOW },
        struct { x: string, out: float, acc: Accuracy } { x: "0x2.9p-1074", out: math::float64frombits(0x00000000000000003), acc: ABOVE },
        struct { x: string, out: float, acc: Accuracy } { x: "0x3.0p-1074", out: math::float64frombits(0x00000000000000003), acc: EXACT },
        struct { x: string, out: float, acc: Accuracy } { x: "0x3.7p-1074", out: math::float64frombits(0x00000000000000003), acc: BELOW },
        struct { x: string, out: float, acc: Accuracy } { x: "0x3.8p-1074", out: math::float64frombits(0x00000000000000004), acc: ABOVE },
        struct { x: string, out: float, acc: Accuracy } { x: "0x4.0p-1074", out: math::float64frombits(0x00000000000000004), acc: EXACT },
        struct { x: string, out: float, acc: Accuracy } { x: "0x4.8p-1074", out: math::float64frombits(0x00000000000000004), acc: BELOW },
        struct { x: string, out: float, acc: Accuracy } { x: "0x4.9p-1074", out: math::float64frombits(0x00000000000000005), acc: ABOVE },
        struct { x: string, out: float, acc: Accuracy } { x: "0x.fffffffffffff8p-1022", out: math::float64frombits(0x0010000000000000), acc: ABOVE },
        struct { x: string, out: float, acc: Accuracy } { x: "1p-1022", out: math::float64frombits(0x0010000000000000), acc: EXACT },
        struct { x: string, out: float, acc: Accuracy } { x: "1", out: 1, acc: EXACT },
        struct { x: string, out: float, acc: Accuracy } { x: "1.000000000000000000001", out: 1, acc: BELOW },
        struct { x: string, out: float, acc: Accuracy } { x: "12345.0", out: 12345, acc: EXACT },
        struct { x: string, out: float, acc: Accuracy } { x: "12345.000000000000000000001", out: 12345, acc: BELOW },
        struct { x: string, out: float, acc: Accuracy } { x: "0x1.fffffffffffff0p1023", out: math::MAX_FLOAT64, acc: EXACT },
        struct { x: string, out: float, acc: Accuracy } { x: "0x1.fffffffffffff4p1023", out: math::MAX_FLOAT64, acc: BELOW },
        struct { x: string, out: float, acc: Accuracy } { x: "0x1.fffffffffffff8p1023", out: math::inf(+1), acc: ABOVE },
        struct { x: string, out: float, acc: Accuracy } { x: "0x1p1024", out: math::inf(+1), acc: ABOVE },
        struct { x: string, out: float, acc: Accuracy } { x: "1e10000", out: math::inf(+1), acc: ABOVE },
        struct { x: string, out: float, acc: Accuracy } { x: "0x1.fffffffffffff8p2147483646", out: math::inf(+1), acc: ABOVE },
        struct { x: string, out: float, acc: Accuracy } { x: "Inf", out: math::inf(+1), acc: EXACT },
        struct { x: string, out: float, acc: Accuracy } { x: "0x.fffffffffffffp-1022", out: SMALLEST_NORMAL_FLOAT64 - math::SMALLEST_NONZERO_FLOAT64, acc: EXACT },
        struct { x: string, out: float, acc: Accuracy } { x: "4503599627370495p-1074", out: SMALLEST_NORMAL_FLOAT64 - math::SMALLEST_NONZERO_FLOAT64, acc: EXACT },
        struct { x: string, out: float, acc: Accuracy } { x: "2.2250738585072011e-308", out: 2.225073858507201e-308, acc: BELOW },
        struct { x: string, out: float, acc: Accuracy } { x: "2.2250738585072012e-308", out: 2.2250738585072014e-308, acc: ABOVE }
    ] {
        {
            let mutable i = 0
            while i < 2 {
                let mutable tx = test.x
                let mutable tout = test.out
                let mutable tacc = test.acc
                if i != 0 {
                    tx = "-" + tx
                    tout = -tout
                    tacc = -tacc
                }
                {
                    let (f, err) = strconv::parse_float(tx, 64)
                    if err == nil and not alike64(f, tout) {
                        t.errorf("%s: got %g; want %g (incorrect test data)", tx, f, tout)
                    }
                }
                let mutable x = make_float(tx)
                let (out, acc) = x.float64()
                if not alike64(out, tout) or acc != tacc {
                    t.errorf("%s: got %g (%#016x, %s); want %g (%#016x, %s)", tx, out, math::float64bits(out), acc, test.out, math::float64bits(test.out), tacc)
                }
                let mutable x2 = FloatValue {}
                let (out2, acc2) = x2.set_float64(out).float64()
                if not alike64(out2, out) or acc2 != EXACT {
                    t.errorf("idempotency test: got %g (%s); want %g (Exact)", out2, acc2, out)
                }
                i += 1
            }
        }
    }
}

//go:linkname test_float_int math/big.TestFloatInt
export function test_float_int(mutable t: &testing::T) {
    for test in [
        struct { x: string, want: string, acc: Accuracy } { x: "0", want: "0", acc: EXACT },
        struct { x: string, want: string, acc: Accuracy } { x: "+0", want: "0", acc: EXACT },
        struct { x: string, want: string, acc: Accuracy } { x: "-0", want: "0", acc: EXACT },
        struct { x: string, want: string, acc: Accuracy } { x: "Inf", want: "nil", acc: BELOW },
        struct { x: string, want: string, acc: Accuracy } { x: "+Inf", want: "nil", acc: BELOW },
        struct { x: string, want: string, acc: Accuracy } { x: "-Inf", want: "nil", acc: ABOVE },
        struct { x: string, want: string, acc: Accuracy } { x: "1", want: "1", acc: EXACT },
        struct { x: string, want: string, acc: Accuracy } { x: "-1", want: "-1", acc: EXACT },
        struct { x: string, want: string, acc: Accuracy } { x: "1.23", want: "1", acc: BELOW },
        struct { x: string, want: string, acc: Accuracy } { x: "-1.23", want: "-1", acc: ABOVE },
        struct { x: string, want: string, acc: Accuracy } { x: "123e-2", want: "1", acc: BELOW },
        struct { x: string, want: string, acc: Accuracy } { x: "123e-3", want: "0", acc: BELOW },
        struct { x: string, want: string, acc: Accuracy } { x: "123e-4", want: "0", acc: BELOW },
        struct { x: string, want: string, acc: Accuracy } { x: "1e-1000", want: "0", acc: BELOW },
        struct { x: string, want: string, acc: Accuracy } { x: "-1e-1000", want: "0", acc: ABOVE },
        struct { x: string, want: string, acc: Accuracy } { x: "1e+10", want: "10000000000", acc: EXACT },
        struct { x: string, want: string, acc: Accuracy } { x: "1e+100", want: "10000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000", acc: EXACT }
    ] {
        let mutable x = make_float(test.x)
        let (mutable res, acc) = x.int(nil)
        let mutable got = "nil"
        if res != nil {
            got = res.string()
        }
        if got != test.want or acc != test.acc {
            t.errorf("%s: got %s (%s); want %s (%s)", test.x, got, acc, test.want, test.acc)
        }
    }
    for f in ["0", "1", "-1", "1234"] {
        let mutable x = make_float(f)
        let i = &Int {}
        {
            let (res, _) = x.int(i)
            if res != i {
                t.errorf("(%s).Int is not using supplied *Int", f)
            }
        }
    }
}

//go:linkname test_float_rat math/big.TestFloatRat
export function test_float_rat(mutable t: &testing::T) {
    for test in [
        struct { x: string, want: string, acc: Accuracy } { x: "0", want: "0/1", acc: EXACT },
        struct { x: string, want: string, acc: Accuracy } { x: "+0", want: "0/1", acc: EXACT },
        struct { x: string, want: string, acc: Accuracy } { x: "-0", want: "0/1", acc: EXACT },
        struct { x: string, want: string, acc: Accuracy } { x: "Inf", want: "nil", acc: BELOW },
        struct { x: string, want: string, acc: Accuracy } { x: "+Inf", want: "nil", acc: BELOW },
        struct { x: string, want: string, acc: Accuracy } { x: "-Inf", want: "nil", acc: ABOVE },
        struct { x: string, want: string, acc: Accuracy } { x: "1", want: "1/1", acc: EXACT },
        struct { x: string, want: string, acc: Accuracy } { x: "-1", want: "-1/1", acc: EXACT },
        struct { x: string, want: string, acc: Accuracy } { x: "1.25", want: "5/4", acc: EXACT },
        struct { x: string, want: string, acc: Accuracy } { x: "-1.25", want: "-5/4", acc: EXACT },
        struct { x: string, want: string, acc: Accuracy } { x: "1e10", want: "10000000000/1", acc: EXACT },
        struct { x: string, want: string, acc: Accuracy } { x: "1p10", want: "1024/1", acc: EXACT },
        struct { x: string, want: string, acc: Accuracy } { x: "-1p-10", want: "-1/1024", acc: EXACT },
        struct { x: string, want: string, acc: Accuracy } { x: "3.14159265", want: "7244019449799623199/2305843009213693952", acc: EXACT }
    ] {
        let mutable x = make_float(test.x).set_prec(64)
        let (mutable res, acc) = x.rat(nil)
        let mutable got = "nil"
        if res != nil {
            got = res.string()
        }
        if got != test.want {
            t.errorf("%s: got %s; want %s", test.x, got, test.want)
            continue
        }
        if acc != test.acc {
            t.errorf("%s: got %s; want %s", test.x, acc, test.acc)
            continue
        }
        if res != nil {
            let mutable got = (&FloatValue {}).set_prec(64).set_rat(res)
            if got.cmp(x) != 0 {
                t.errorf("%s: got %s; want %s", test.x, got, x)
            }
        }
    }
    for f in ["0", "1", "-1", "1234"] {
        let mutable x = make_float(f)
        let r = &Rat {}
        {
            let (res, _) = x.rat(r)
            if res != r {
                t.errorf("(%s).Rat is not using supplied *Rat", f)
            }
        }
    }
}

//go:linkname test_float_abs math/big.TestFloatAbs
export function test_float_abs(mutable t: &testing::T) {
    for test in ["0", "1", "1234", "1.23e-2", "1e-1000", "1e1000", "Inf"] {
        let p = make_float(test)
        let mutable a = (&FloatValue {}).abs(p)
        if not alike(a, p) {
            t.errorf("%s: got %s; want %s", test, a.text('g', 10), test)
        }
        let n = make_float("-" + test)
        a.abs(n)
        if not alike(a, p) {
            t.errorf("-%s: got %s; want %s", test, a.text('g', 10), test)
        }
    }
}

//go:linkname test_float_neg math/big.TestFloatNeg
export function test_float_neg(mutable t: &testing::T) {
    for test in ["0", "1", "1234", "1.23e-2", "1e-1000", "1e1000", "Inf"] {
        let mutable p1 = make_float(test)
        let mutable n1 = make_float("-" + test)
        let mutable n2 = (&FloatValue {}).neg(p1)
        let mutable p2 = (&FloatValue {}).neg(n2)
        if not alike(n2, n1) {
            t.errorf("%s: got %s; want %s", test, n2.text('g', 10), n1.text('g', 10))
        }
        if not alike(p2, p1) {
            t.errorf("%s: got %s; want %s", test, p2.text('g', 10), p1.text('g', 10))
        }
    }
}

//go:linkname test_float_inc math/big.TestFloatInc
export function test_float_inc(mutable t: &testing::T) {
    const N = 10
    for prec in prec_list {
        if 1 << prec < N {
            continue
        }
        let mutable x = FloatValue {}
        let mutable one = FloatValue {}
        x.set_prec(prec)
        one.set_int64(1)
        {
            let mutable i = 0
            while i < N {
                x.add(&x, &one)
                i += 1
            }
        }
        if x.cmp((&FloatValue {}).set_int64(N)) != 0 {
            t.errorf("prec = %d: got %s; want %d", prec, &x, N)
        }
    }
}

//go:linkname prec_list math/big.precList
// Selected precisions with which to run various tests.
let prec_list = ([uint; 20]) { 1, 2, 5, 8, 10, 16, 23, 24, 32, 50, 53, 64, 100, 128, 500, 511, 512, 513, 1000, 10000 }

//go:linkname bits_list math/big.bitsList
// Selected bits with which to run various tests.
// Each entry is a list of bits representing a floating-point number (see fromBits).
let bits_list = ([Bits; 8]) { [], [0], [1], [-1], [10], [-10], [100, 10, 1], [0, -1, -2, -10] }

//go:linkname test_float_add math/big.TestFloatAdd
// test_float_add tests Float.Add/Sub by comparing the result of a "manual"
// addition/subtraction of arguments represented by Bits values with the
// respective Float addition/subtraction for a variety of precisions
// and rounding modes.
export function test_float_add(mutable t: &testing::T) {
    for xbits in bits_list {
        for ybits in bits_list {
            let x = xbits.float()
            let y = ybits.float()
            let zbits = xbits.add(ybits)
            let z = zbits.float()
            for (i, mode) in ([RoundingMode; 3]) { TO_ZERO, TO_NEAREST_EVEN, AWAY_FROM_ZERO } {
                for prec in prec_list {
                    let mutable got = (&FloatValue {}).set_prec(prec).set_mode(mode)
                    got.add(x, y)
                    let mutable want = zbits.round(prec, mode)
                    if got.cmp(want) != 0 {
                        t.errorf("i = %d, prec = %d, %s:\n\t     %s %v\n\t+    %s %v\n\t=    %s\n\twant %s", i, prec, mode, x, xbits, y, ybits, got, want)
                    }
                    got.sub(z, x)
                    want = ybits.round(prec, mode)
                    if got.cmp(want) != 0 {
                        t.errorf("i = %d, prec = %d, %s:\n\t     %s %v\n\t-    %s %v\n\t=    %s\n\twant %s", i, prec, mode, z, zbits, x, xbits, got, want)
                    }
                }
            }
        }
    }
}

//go:linkname test_float_add_round_zero math/big.TestFloatAddRoundZero
// test_float_add_round_zero tests Float.Add/Sub rounding when the result is exactly zero.
// x + (-x) or x - x for non-zero x should be +0 in all cases except when
// the rounding mode is ToNegativeInf in which case it should be -0.
export function test_float_add_round_zero(mutable t: &testing::T) {
    for mode in ([RoundingMode; 6]) { TO_NEAREST_EVEN, TO_NEAREST_AWAY, TO_ZERO, AWAY_FROM_ZERO, TO_POSITIVE_INF, TO_NEGATIVE_INF } {
        let x = new_float(5.0)
        let y = (&FloatValue {}).neg(x)
        let mutable want = new_float(0.0)
        if mode == TO_NEGATIVE_INF {
            want.neg(want)
        }
        let mutable got = (&FloatValue {}).set_mode(mode)
        got.add(x, y)
        if got.cmp(want) != 0 or got.neg_field != (mode == TO_NEGATIVE_INF) {
            t.errorf("%s:\n\t     %v\n\t+    %v\n\t=    %v\n\twant %v", mode, x, y, got, want)
        }
        got.sub(x, x)
        if got.cmp(want) != 0 or got.neg_field != (mode == TO_NEGATIVE_INF) {
            t.errorf("%v:\n\t     %v\n\t-    %v\n\t=    %v\n\twant %v", mode, x, x, got, want)
        }
    }
}

//go:linkname test_float_add32 math/big.TestFloatAdd32
// test_float_add32 tests that Float.Add/Sub of numbers with
// 24bit mantissa behaves like float32 addition/subtraction
// (excluding denormal numbers).
export function test_float_add32(mutable t: &testing::T) {
    // chose base such that we cross the mantissa precision limit
    const BASE = (1 << 26) - 0x10
    {
        let mutable d = 0
        while d <= 0x10 {
            for i in 0..<([integer; 2])::zero().length() {
                let mutable x0 = BASE as float
                let mutable y0 = d as float
                if i & 1 != 0 {
                    (x0, y0) = (y0, x0)
                }
                let x = new_float(x0)
                let y = new_float(y0)
                let mutable z = (&FloatValue {}).set_prec(24)
                z.add(x, y)
                let (mutable got, mutable acc) = z.float32()
                let mutable want = (y0 as float32) + (x0 as float32)
                if got != want or acc != EXACT {
                    t.errorf("d = %d: %g + %g = %g (%s); want %g (Exact)", d, x0, y0, got, acc, want)
                }
                z.sub(z, y)
                (got, acc) = z.float32()
                want = (want as float32) - (y0 as float32)
                if got != want or acc != EXACT {
                    t.errorf("d = %d: %g - %g = %g (%s); want %g (Exact)", d, x0 + y0, y0, got, acc, want)
                }
            }
            d += 1
        }
    }
}

//go:linkname test_float_add64 math/big.TestFloatAdd64
// test_float_add64 tests that Float.Add/Sub of numbers with
// 53bit mantissa behaves like float64 addition/subtraction.
export function test_float_add64(mutable t: &testing::T) {
    // chose base such that we cross the mantissa precision limit
    const BASE = (1 << 55) - 0x10
    {
        let mutable d = 0
        while d <= 0x10 {
            for i in 0..<([integer; 2])::zero().length() {
                let mutable x0 = BASE as float
                let mutable y0 = d as float
                if i & 1 != 0 {
                    (x0, y0) = (y0, x0)
                }
                let x = new_float(x0)
                let y = new_float(y0)
                let mutable z = (&FloatValue {}).set_prec(53)
                z.add(x, y)
                let (mutable got, mutable acc) = z.float64()
                let mutable want = x0 + y0
                if got != want or acc != EXACT {
                    t.errorf("d = %d: %g + %g = %g (%s); want %g (Exact)", d, x0, y0, got, acc, want)
                }
                z.sub(z, y)
                (got, acc) = z.float64()
                want -= y0
                if got != want or acc != EXACT {
                    t.errorf("d = %d: %g - %g = %g (%s); want %g (Exact)", d, x0 + y0, y0, got, acc, want)
                }
            }
            d += 1
        }
    }
}

//go:linkname test_issue20490 math/big.TestIssue20490
export function test_issue20490(mutable t: &testing::T) {
    let tests: [struct { a: float, b: float }] = [struct { a: float, b: float } { a: 4, b: 1 }, struct { a: float, b: float } { a: -4, b: 1 }, struct { a: float, b: float } { a: 4, b: -1 }, struct { a: float, b: float } { a: -4, b: -1 }]
    for test in tests {
        let a = new_float(test.a)
        let mutable b = new_float(test.b)
        let diff = (&FloatValue {}).sub(a, b)
        b.sub(a, b)
        if b.cmp(diff) != 0 {
            t.errorf("got %g - %g = %g; want %g\n", a, new_float(test.b), b, diff)
        }
        b = new_float(test.b)
        let sum = (&FloatValue {}).add(a, b)
        b.add(a, b)
        if b.cmp(sum) != 0 {
            t.errorf("got %g + %g = %g; want %g\n", a, new_float(test.b), b, sum)
        }
    }
}

//go:linkname test_float_mul math/big.TestFloatMul
// test_float_mul tests Float.Mul/Quo by comparing the result of a "manual"
// multiplication/division of arguments represented by Bits values with the
// respective Float multiplication/division for a variety of precisions
// and rounding modes.
export function test_float_mul(mutable t: &testing::T) {
    for xbits in bits_list {
        for ybits in bits_list {
            let mutable x = xbits.float()
            let y = ybits.float()
            let zbits = xbits.mul(ybits)
            let z = zbits.float()
            for (i, mode) in ([RoundingMode; 3]) { TO_ZERO, TO_NEAREST_EVEN, AWAY_FROM_ZERO } {
                for prec in prec_list {
                    let mutable got = (&FloatValue {}).set_prec(prec).set_mode(mode)
                    got.mul(x, y)
                    let mutable want = zbits.round(prec, mode)
                    if got.cmp(want) != 0 {
                        t.errorf("i = %d, prec = %d, %s:\n\t     %v %v\n\t*    %v %v\n\t=    %v\n\twant %v", i, prec, mode, x, xbits, y, ybits, got, want)
                    }
                    if x.sign() == 0 {
                        continue
                    }
                    got.quo(z, x)
                    want = ybits.round(prec, mode)
                    if got.cmp(want) != 0 {
                        t.errorf("i = %d, prec = %d, %s:\n\t     %v %v\n\t/    %v %v\n\t=    %v\n\twant %v", i, prec, mode, z, zbits, x, xbits, got, want)
                    }
                }
            }
        }
    }
}

//go:linkname test_float_mul64 math/big.TestFloatMul64
// test_float_mul64 tests that Float.Mul/Quo of numbers with
// 53bit mantissa behaves like float64 multiplication/division.
export function test_float_mul64(mutable t: &testing::T) {
    for test in [
        struct { x: float, y: float } { x: 0, y: 0 }, struct { x: float, y: float } { x: 0, y: 1 },
        struct { x: float, y: float } { x: 1, y: 1 },
        struct { x: float, y: float } { x: 1, y: 1.5 },
        struct { x: float, y: float } { x: 1.234, y: 0.5678 },
        struct { x: float, y: float } { x: 2.718281828, y: 3.14159265358979 },
        struct { x: float, y: float } { x: 2.718281828e10, y: 3.14159265358979e-32 },
        struct { x: float, y: float } { x: 1.0 / 3, y: 1e200 }
    ] {
        for i in 0..<([integer; 8])::zero().length() {
            let mutable x0 = test.x
            let mutable y0 = test.y
            if i & 1 != 0 {
                x0 = -x0
            }
            if i & 2 != 0 {
                y0 = -y0
            }
            if i & 4 != 0 {
                (x0, y0) = (y0, x0)
            }
            let x = new_float(x0)
            let y = new_float(y0)
            let mutable z = (&FloatValue {}).set_prec(53)
            z.mul(x, y)
            let (mutable got, _) = z.float64()
            let mutable want = x0 * y0
            if got != want {
                t.errorf("%g * %g = %g; want %g", x0, y0, got, want)
            }
            if y0 == 0 {
                continue
            }
            z.quo(z, y)
            (got, _) = z.float64()
            want /= y0
            if got != want {
                t.errorf("%g / %g = %g; want %g", x0 * y0, y0, got, want)
            }
        }
    }
}

//go:linkname test_issue6866 math/big.TestIssue6866
export function test_issue6866(mutable t: &testing::T) {
    for prec in prec_list {
        let two = (&FloatValue {}).set_prec(prec).set_int64(2)
        let one = (&FloatValue {}).set_prec(prec).set_int64(1)
        let three = (&FloatValue {}).set_prec(prec).set_int64(3)
        let msix = (&FloatValue {}).set_prec(prec).set_int64(-6)
        let psix = (&FloatValue {}).set_prec(prec).set_int64(+6)
        let mutable p = (&FloatValue {}).set_prec(prec)
        let mutable z1 = (&FloatValue {}).set_prec(prec)
        let mutable z2 = (&FloatValue {}).set_prec(prec)
        p.quo(one, three)
        p.mul(p, msix)
        z1.add(two, p)
        p.quo(one, three)
        p.mul(p, psix)
        z2.sub(two, p)
        if z1.cmp(z2) != 0 {
            t.fatalf("prec %d: got z1 = %v != z2 = %v; want z1 == z2\n", prec, z1, z2)
        }
        if z1.sign() != 0 {
            t.errorf("prec %d: got z1 = %v; want 0", prec, z1)
        }
        if z2.sign() != 0 {
            t.errorf("prec %d: got z2 = %v; want 0", prec, z2)
        }
    }
}

//go:linkname test_float_quo math/big.TestFloatQuo
export function test_float_quo(mutable t: &testing::T) {
    let preci = 200
    let precf = 20
    {
        let mutable i = 0
        while i < 8 {
            let mutable bits = [preci - 1]
            if i & 3 != 0 {
                bits = bits.appending(0)
            }
            if i & 2 != 0 {
                bits = bits.appending(-1)
            }
            if i & 1 != 0 {
                bits = bits.appending(-precf)
            }
            let mutable z = bits.float()
            let mutable y = new_float(3.14159265358979323e123)
            let mutable x = (&FloatValue {}).set_prec(z.prec() + y.prec()).set_mode(TO_ZERO)
            x.mul(z, y)
            {
                let got = x.acc()
                if got != EXACT {
                    t.errorf("got acc = %s; want exact", got)
                }
            }
            for mode in ([RoundingMode; 3]) { TO_ZERO, TO_NEAREST_EVEN, AWAY_FROM_ZERO } {
                {
                    let mutable d = -5
                    while d < 5 {
                        let prec = (preci + d) as uint
                        let mutable got = (&FloatValue {}).set_prec(prec).set_mode(mode).quo(x, y)
                        let want = bits.round(prec, mode)
                        if got.cmp(want) != 0 {
                            t.errorf("i = %d, prec = %d, %s:\n\t     %s\n\t/    %s\n\t=    %s\n\twant %s", i, prec, mode, x, y, got, want)
                        }
                        d += 1
                    }
                }
            }
            i += 1
        }
    }
}

let long = flag::bool_val("long", false, "run very long tests")

//go:linkname test_float_quo_smoke math/big.TestFloatQuoSmoke
// test_float_quo_smoke tests all divisions x/y for values x, y in the range [-n, +n];
// it serves as a smoke test for basic correctness of division.
export function test_float_quo_smoke(mutable t: &testing::T) {
    let mutable n = 10
    if *long {
        n = 1000
    }
    const DPREC = 3
    const PREC = 10 + DPREC
    {
        let mutable x = -n
        while x <= n {
            {
                let mutable y = -n
                while y < n {
                    if y == 0 {
                        y += 1
                        continue
                    }
                    let a = x as float
                    let b = y as float
                    let c = a / b
                    {
                        let mutable ad = -DPREC
                        while ad <= DPREC {
                            {
                                let mutable bd = -DPREC
                                while bd <= DPREC {
                                    let a_1 = (&FloatValue {}).set_prec((PREC + ad) as uint).set_float64(a)
                                    let b_1 = (&FloatValue {}).set_prec((PREC + bd) as uint).set_float64(b)
                                    let mutable c_1 = (&FloatValue {}).set_prec(53).quo(a_1, b_1)
                                    let (cc, acc) = c_1.float64()
                                    if cc != c {
                                        t.errorf("%g/%g = %s; want %.5g\n", a, b, c_1.text('g', 5), c)
                                        bd += 1
                                        continue
                                    }
                                    if acc != EXACT {
                                        t.errorf("%g/%g got %s result; want exact result", a, b, acc)
                                    }
                                    bd += 1
                                }
                            }
                            ad += 1
                        }
                    }
                    y += 1
                }
            }
            x += 1
        }
    }
}

//go:linkname test_float_arithmetic_special_values math/big.TestFloatArithmeticSpecialValues
// test_float_arithmetic_special_values tests that Float operations produce the
// correct results for combinations of zero (±0), finite (±1 and ±2.71828),
// and infinite (±Inf) operands.
export function test_float_arithmetic_special_values(mutable t: &testing::T) {
    let zero = 0.0
    let args = [math::inf(-1), -2.71828, -1, -zero, zero, 1, 2.71828, math::inf(1)]
    let mutable xx = &FloatValue {}
    let mutable yy = &FloatValue {}
    let got = &FloatValue {}
    let mutable want = &FloatValue {}
    {
        let mutable i = 0
        while i < 4 {
            for x in args {
                xx.set_float64(x)
                {
                    let (got, acc) = xx.float64()
                    if got != x or acc != EXACT {
                        t.errorf("Float(%g) == %g (%s)", x, got, acc)
                    }
                }
                for y in args {
                    yy.set_float64(y)
                    let mutable op: string = ""
                    let mutable z: float = 0.0
                    let mutable f: (&FloatValue, &FloatValue, &FloatValue) -> &FloatValue = nil
                    when i is {
                        0 => {
                            op = "+"
                            z = x + y
                            f = (&FloatValue)::add
                        }
                        1 => {
                            op = "-"
                            z = x - y
                            f = (&FloatValue)::sub
                        }
                        2 => {
                            op = "*"
                            z = x * y
                            f = (&FloatValue)::mul
                        }
                        3 => {
                            op = "/"
                            z = x / y
                            f = (&FloatValue)::quo
                        }
                        _ => {
                            panic("unreachable")
                        }
                    }
                    let mutable errnan: boolean = false
                    function() {
                        defer function() {
                            {
                                let p = recover()
                                if p != nil {
                                    _ = assert_as<ErrNaN>(p)
                                    errnan = true
                                }
                            }
                        }()
                        f(got, xx, yy)
                    }()
                    if math::is_nan(z) {
                        if not errnan {
                            t.errorf("%5g %s %5g = %5s; want ErrNaN panic", x, op, y, got)
                        }
                        continue
                    }
                    if errnan {
                        t.errorf("%5g %s %5g panicked with ErrNan; want %5s", x, op, y, want)
                        continue
                    }
                    want.set_float64(z)
                    if not alike(got, want) {
                        t.errorf("%5g %s %5g = %5s; want %5s", x, op, y, got, want)
                    }
                }
            }
            i += 1
        }
    }
}

//go:linkname test_float_arithmetic_overflow math/big.TestFloatArithmeticOverflow
export function test_float_arithmetic_overflow(mutable t: &testing::T) {
    for test in [struct { prec: uint, mode: RoundingMode, op: byte, x: string, y: string, want: string, acc: Accuracy } {
        prec: 4,
        mode: TO_NEAREST_EVEN,
        op: '+',
        x: "0",
        y: "0",
        want: "0",
        acc: EXACT,
    }, struct { prec: uint, mode: RoundingMode, op: byte, x: string, y: string, want: string, acc: Accuracy } {
        prec: 4,
        mode: TO_NEAREST_EVEN,
        op: '+',
        x: "0x.8p+0",
        y: "0x.8p+0",
        want: "0x.8p+1",
        acc: EXACT,
    }, struct { prec: uint, mode: RoundingMode, op: byte, x: string, y: string, want: string, acc: Accuracy } {
        prec: 4,
        mode: TO_NEAREST_EVEN,
        op: '+',
        x: "0",
        y: "0x.8p2147483647",
        want: "0x.8p+2147483647",
        acc: EXACT,
    }, struct { prec: uint, mode: RoundingMode, op: byte, x: string, y: string, want: string, acc: Accuracy } {
        prec: 4,
        mode: TO_NEAREST_EVEN,
        op: '+',
        x: "0x.8p2147483500",
        y: "0x.8p2147483647",
        want: "0x.8p+2147483647",
        acc: BELOW,
    }, struct { prec: uint, mode: RoundingMode, op: byte, x: string, y: string, want: string, acc: Accuracy } {
        prec: 4,
        mode: TO_NEAREST_EVEN,
        op: '+',
        x: "0x.8p2147483647",
        y: "0x.8p2147483647",
        want: "+Inf",
        acc: ABOVE,
    }, struct { prec: uint, mode: RoundingMode, op: byte, x: string, y: string, want: string, acc: Accuracy } {
        prec: 4,
        mode: TO_NEAREST_EVEN,
        op: '+',
        x: "-0x.8p2147483647",
        y: "-0x.8p2147483647",
        want: "-Inf",
        acc: BELOW,
    }, struct { prec: uint, mode: RoundingMode, op: byte, x: string, y: string, want: string, acc: Accuracy } {
        prec: 4,
        mode: TO_NEAREST_EVEN,
        op: '-',
        x: "-0x.8p2147483647",
        y: "0x.8p2147483647",
        want: "-Inf",
        acc: BELOW,
    }, struct { prec: uint, mode: RoundingMode, op: byte, x: string, y: string, want: string, acc: Accuracy } {
        prec: 4,
        mode: TO_ZERO,
        op: '+',
        x: "0x.fp2147483647",
        y: "0x.8p2147483643",
        want: "0x.fp+2147483647",
        acc: BELOW,
    }, struct { prec: uint, mode: RoundingMode, op: byte, x: string, y: string, want: string, acc: Accuracy } {
        prec: 4,
        mode: TO_NEAREST_EVEN,
        op: '+',
        x: "0x.fp2147483647",
        y: "0x.8p2147483643",
        want: "+Inf",
        acc: ABOVE,
    }, struct { prec: uint, mode: RoundingMode, op: byte, x: string, y: string, want: string, acc: Accuracy } {
        prec: 4,
        mode: AWAY_FROM_ZERO,
        op: '+',
        x: "0x.fp2147483647",
        y: "0x.8p2147483643",
        want: "+Inf",
        acc: ABOVE,
    }, struct { prec: uint, mode: RoundingMode, op: byte, x: string, y: string, want: string, acc: Accuracy } {
        prec: 4,
        mode: AWAY_FROM_ZERO,
        op: '-',
        x: "-0x.fp2147483647",
        y: "0x.8p2147483644",
        want: "-Inf",
        acc: BELOW,
    }, struct { prec: uint, mode: RoundingMode, op: byte, x: string, y: string, want: string, acc: Accuracy } {
        prec: 4,
        mode: TO_NEAREST_EVEN,
        op: '-',
        x: "-0x.fp2147483647",
        y: "0x.8p2147483643",
        want: "-Inf",
        acc: BELOW,
    }, struct { prec: uint, mode: RoundingMode, op: byte, x: string, y: string, want: string, acc: Accuracy } {
        prec: 4,
        mode: TO_ZERO,
        op: '-',
        x: "-0x.fp2147483647",
        y: "0x.8p2147483643",
        want: "-0x.fp+2147483647",
        acc: ABOVE,
    }, struct { prec: uint, mode: RoundingMode, op: byte, x: string, y: string, want: string, acc: Accuracy } {
        prec: 4,
        mode: TO_NEAREST_EVEN,
        op: '+',
        x: "0",
        y: "0x.8p-2147483648",
        want: "0x.8p-2147483648",
        acc: EXACT,
    }, struct { prec: uint, mode: RoundingMode, op: byte, x: string, y: string, want: string, acc: Accuracy } {
        prec: 4,
        mode: TO_NEAREST_EVEN,
        op: '+',
        x: "0x.8p-2147483648",
        y: "0x.8p-2147483648",
        want: "0x.8p-2147483647",
        acc: EXACT,
    }, struct { prec: uint, mode: RoundingMode, op: byte, x: string, y: string, want: string, acc: Accuracy } {
        prec: 4,
        mode: TO_NEAREST_EVEN,
        op: '*',
        x: "1",
        y: "0x.8p2147483647",
        want: "0x.8p+2147483647",
        acc: EXACT,
    }, struct { prec: uint, mode: RoundingMode, op: byte, x: string, y: string, want: string, acc: Accuracy } {
        prec: 4,
        mode: TO_NEAREST_EVEN,
        op: '*',
        x: "2",
        y: "0x.8p2147483647",
        want: "+Inf",
        acc: ABOVE,
    }, struct { prec: uint, mode: RoundingMode, op: byte, x: string, y: string, want: string, acc: Accuracy } {
        prec: 4,
        mode: TO_NEAREST_EVEN,
        op: '*',
        x: "-2",
        y: "0x.8p2147483647",
        want: "-Inf",
        acc: BELOW,
    }, struct { prec: uint, mode: RoundingMode, op: byte, x: string, y: string, want: string, acc: Accuracy } {
        prec: 4,
        mode: TO_NEAREST_EVEN,
        op: '/',
        x: "0.5",
        y: "0x.8p2147483647",
        want: "0x.8p-2147483646",
        acc: EXACT,
    }, struct { prec: uint, mode: RoundingMode, op: byte, x: string, y: string, want: string, acc: Accuracy } {
        prec: 4,
        mode: TO_NEAREST_EVEN,
        op: '/',
        x: "0x.8p+0",
        y: "0x.8p2147483647",
        want: "0x.8p-2147483646",
        acc: EXACT,
    }, struct { prec: uint, mode: RoundingMode, op: byte, x: string, y: string, want: string, acc: Accuracy } {
        prec: 4,
        mode: TO_NEAREST_EVEN,
        op: '/',
        x: "0x.8p-1",
        y: "0x.8p2147483647",
        want: "0x.8p-2147483647",
        acc: EXACT,
    }, struct { prec: uint, mode: RoundingMode, op: byte, x: string, y: string, want: string, acc: Accuracy } {
        prec: 4,
        mode: TO_NEAREST_EVEN,
        op: '/',
        x: "0x.8p-2",
        y: "0x.8p2147483647",
        want: "0x.8p-2147483648",
        acc: EXACT,
    }, struct { prec: uint, mode: RoundingMode, op: byte, x: string, y: string, want: string, acc: Accuracy } {
        prec: 4,
        mode: TO_NEAREST_EVEN,
        op: '/',
        x: "0x.8p-3",
        y: "0x.8p2147483647",
        want: "0",
        acc: BELOW,
    }] {
        let mutable x = make_float(test.x)
        let mutable y = make_float(test.y)
        let mutable z = (&FloatValue {}).set_prec(test.prec).set_mode(test.mode)
        when test.op is {
            '+' => {
                z.add(x, y)
            }
            '-' => {
                z.sub(x, y)
            }
            '*' => {
                z.mul(x, y)
            }
            '/' => {
                z.quo(x, y)
            }
            _ => {
                panic("unreachable")
            }
        }
        {
            let got = z.text('p', 0)
            if got != test.want or z.acc() != test.acc {
                t.errorf("prec = %d (%s): %s %c %s = %s (%s); want %s (%s)", test.prec, test.mode, x.text('p', 0), test.op, y.text('p', 0), got, z.acc(), test.want, test.acc)
            }
        }
    }
}

//go:linkname test_float_arithmetic_rounding math/big.TestFloatArithmeticRounding
// For rounding modes ToNegativeInf and ToPositiveInf, rounding is affected
// by the sign of the value to be rounded. Test that rounding happens after
// the sign of a result has been set.
// This test uses specific values that are known to fail if rounding is
// "factored" out before setting the result sign.
export function test_float_arithmetic_rounding(mutable t: &testing::T) {
    for test in [struct { mode: RoundingMode, prec: uint, x: int64, y: int64, want: int64, op: byte } {
        mode: TO_ZERO,
        prec: 3,
        x: -0x8,
        y: -0x1,
        want: -0x8,
        op: '+',
    }, struct { mode: RoundingMode, prec: uint, x: int64, y: int64, want: int64, op: byte } {
        mode: AWAY_FROM_ZERO,
        prec: 3,
        x: -0x8,
        y: -0x1,
        want: -0xa,
        op: '+',
    }, struct { mode: RoundingMode, prec: uint, x: int64, y: int64, want: int64, op: byte } {
        mode: TO_NEGATIVE_INF,
        prec: 3,
        x: -0x8,
        y: -0x1,
        want: -0xa,
        op: '+',
    }, struct { mode: RoundingMode, prec: uint, x: int64, y: int64, want: int64, op: byte } {
        mode: TO_ZERO,
        prec: 3,
        x: -0x8,
        y: 0x1,
        want: -0x8,
        op: '-',
    }, struct { mode: RoundingMode, prec: uint, x: int64, y: int64, want: int64, op: byte } {
        mode: AWAY_FROM_ZERO,
        prec: 3,
        x: -0x8,
        y: 0x1,
        want: -0xa,
        op: '-',
    }, struct { mode: RoundingMode, prec: uint, x: int64, y: int64, want: int64, op: byte } {
        mode: TO_NEGATIVE_INF,
        prec: 3,
        x: -0x8,
        y: 0x1,
        want: -0xa,
        op: '-',
    }, struct { mode: RoundingMode, prec: uint, x: int64, y: int64, want: int64, op: byte } {
        mode: TO_ZERO,
        prec: 3,
        x: -0x9,
        y: 0x1,
        want: -0x8,
        op: '*',
    }, struct { mode: RoundingMode, prec: uint, x: int64, y: int64, want: int64, op: byte } {
        mode: AWAY_FROM_ZERO,
        prec: 3,
        x: -0x9,
        y: 0x1,
        want: -0xa,
        op: '*',
    }, struct { mode: RoundingMode, prec: uint, x: int64, y: int64, want: int64, op: byte } {
        mode: TO_NEGATIVE_INF,
        prec: 3,
        x: -0x9,
        y: 0x1,
        want: -0xa,
        op: '*',
    }, struct { mode: RoundingMode, prec: uint, x: int64, y: int64, want: int64, op: byte } {
        mode: TO_ZERO,
        prec: 3,
        x: -0x9,
        y: 0x1,
        want: -0x8,
        op: '/',
    }, struct { mode: RoundingMode, prec: uint, x: int64, y: int64, want: int64, op: byte } {
        mode: AWAY_FROM_ZERO,
        prec: 3,
        x: -0x9,
        y: 0x1,
        want: -0xa,
        op: '/',
    }, struct { mode: RoundingMode, prec: uint, x: int64, y: int64, want: int64, op: byte } {
        mode: TO_NEGATIVE_INF,
        prec: 3,
        x: -0x9,
        y: 0x1,
        want: -0xa,
        op: '/',
    }] {
        let mutable x = FloatValue {}
        let mutable y = FloatValue {}
        let mutable z = FloatValue {}
        x.set_int64(test.x)
        y.set_int64(test.y)
        z.set_prec(test.prec).set_mode(test.mode)
        when test.op is {
            '+' => {
                z.add(&x, &y)
            }
            '-' => {
                z.sub(&x, &y)
            }
            '*' => {
                z.mul(&x, &y)
            }
            '/' => {
                z.quo(&x, &y)
            }
            _ => {
                panic("unreachable")
            }
        }
        {
            let (got, acc) = z.int64()
            if got != test.want or acc != EXACT {
                t.errorf("%s, %d bits: %d %c %d = %d (%s); want %d (Exact)", test.mode, test.prec, test.x, test.op, test.y, got, acc, test.want)
            }
        }
    }
}

//go:linkname test_float_cmp_special_values math/big.TestFloatCmpSpecialValues
// test_float_cmp_special_values tests that Cmp produces the correct results for
// combinations of zero (±0), finite (±1 and ±2.71828), and infinite (±Inf)
// operands.
export function test_float_cmp_special_values(mutable t: &testing::T) {
    let zero = 0.0
    let args = [math::inf(-1), -2.71828, -1, -zero, zero, 1, 2.71828, math::inf(1)]
    let mutable xx = &FloatValue {}
    let mutable yy = &FloatValue {}
    {
        let mutable i = 0
        while i < 4 {
            for x in args {
                xx.set_float64(x)
                {
                    let (got, acc) = xx.float64()
                    if got != x or acc != EXACT {
                        t.errorf("Float(%g) == %g (%s)", x, got, acc)
                    }
                }
                for y in args {
                    yy.set_float64(y)
                    let got = xx.cmp(yy)
                    let mutable want = 0
                    when {
                        x < y => {
                            want = -1
                        }
                        x > y => {
                            want = +1
                        }
                    }
                    if got != want {
                        t.errorf("(%g).Cmp(%g) = %v; want %v", x, y, got, want)
                    }
                }
            }
            i += 1
        }
    }
}

//go:linkname benchmark_float_add math/big.BenchmarkFloatAdd
export function benchmark_float_add(mutable b: &testing::B) {
    let mutable x = &FloatValue {}
    let mutable y = &FloatValue {}
    let mutable z = &FloatValue {}
    for prec in [10, 1e2, 1e3, 1e4, 1e5] {
        x.set_prec(prec).set_rat(new_rat(1, 3))
        y.set_prec(prec).set_rat(new_rat(1, 6))
        z.set_prec(prec)
        b.run(fmt::sprintf("%v", prec), function(mutable b: &testing::B) {
            b.report_allocs()
            {
                let mutable i = 0
                while i < b.n {
                    z.add(x, y)
                    i += 1
                }
            }
        })
    }
}

//go:linkname benchmark_float_sub math/big.BenchmarkFloatSub
export function benchmark_float_sub(mutable b: &testing::B) {
    let mutable x = &FloatValue {}
    let mutable y = &FloatValue {}
    let mutable z = &FloatValue {}
    for prec in [10, 1e2, 1e3, 1e4, 1e5] {
        x.set_prec(prec).set_rat(new_rat(1, 3))
        y.set_prec(prec).set_rat(new_rat(1, 6))
        z.set_prec(prec)
        b.run(fmt::sprintf("%v", prec), function(mutable b: &testing::B) {
            b.report_allocs()
            {
                let mutable i = 0
                while i < b.n {
                    z.sub(x, y)
                    i += 1
                }
            }
        })
    }
}
