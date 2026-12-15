// Copyright 2010 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.3 — src/math/big/rat_test.x
module big

import math
import testing
import unsafe as _

//x:linkname test_zero_rat math/big.TestZeroRat
export function test_zero_rat(mutable t: &testing::T) {
    let mutable x = Rat {}
    let mutable y = Rat {}
    let mutable z = Rat {}
    y.set_frac64(0, 42)
    if x.cmp(&y) != 0 {
        t.errorf("x and y should be both equal and zero")
    }
    {
        let s = x.string()
        if s != "0/1" {
            t.errorf("got x = %s, want 0/1", s)
        }
    }
    {
        let s = x.rat_string()
        if s != "0" {
            t.errorf("got x = %s, want 0", s)
        }
    }
    z.add(&x, &y)
    {
        let s = z.rat_string()
        if s != "0" {
            t.errorf("got x+y = %s, want 0", s)
        }
    }
    z.sub(&x, &y)
    {
        let s = z.rat_string()
        if s != "0" {
            t.errorf("got x-y = %s, want 0", s)
        }
    }
    z.mul(&x, &y)
    {
        let s = z.rat_string()
        if s != "0" {
            t.errorf("got x*y = %s, want 0", s)
        }
    }
    defer function() {
        {
            let s = recover()
            if s == nil or assert_as<string>(s) != "division by zero" {
                panic(s)
            }
        }
    }()
    z.quo(&x, &y)
}

//x:linkname test_rat_sign math/big.TestRatSign
export function test_rat_sign(mutable t: &testing::T) {
    let zero = new_rat(0, 1)
    for a in set_string_tests {
        let (mutable x, ok) = (&Rat {}).set_string(a.in)
        if not ok {
            continue
        }
        let s = x.sign()
        let e = x.cmp(zero)
        if s != e {
            t.errorf("got %d; want %d for z = %v", s, e, &x)
        }
    }
}

//x:linkname rat_cmp_tests math/big.ratCmpTests
let rat_cmp_tests: [struct { rat1: string, rat2: string, out: integer }] = [
    struct { rat1: string, rat2: string, out: integer } { rat1: "0", rat2: "0/1", out: 0 },
    struct { rat1: string, rat2: string, out: integer } { rat1: "1/1", rat2: "1", out: 0 },
    struct { rat1: string, rat2: string, out: integer } { rat1: "-1", rat2: "-2/2", out: 0 },
    struct { rat1: string, rat2: string, out: integer } { rat1: "1", rat2: "0", out: 1 },
    struct { rat1: string, rat2: string, out: integer } { rat1: "0/1", rat2: "1/1", out: -1 },
    struct { rat1: string, rat2: string, out: integer } { rat1: "-5/1434770811533343057144", rat2: "-5/1434770811533343057145", out: -1 },
    struct { rat1: string, rat2: string, out: integer } { rat1: "49832350382626108453/8964749413", rat2: "49832350382626108454/8964749413", out: -1 },
    struct { rat1: string, rat2: string, out: integer } { rat1: "-37414950961700930/7204075375675961", rat2: "37414950961700930/7204075375675961", out: -1 },
    struct { rat1: string, rat2: string, out: integer } { rat1: "37414950961700930/7204075375675961", rat2: "74829901923401860/14408150751351922", out: 0 }
]

//x:linkname test_rat_cmp math/big.TestRatCmp
export function test_rat_cmp(mutable t: &testing::T) {
    for (i, test) in rat_cmp_tests {
        let (mutable x, _) = (&Rat {}).set_string(test.rat1)
        let (y, _) = (&Rat {}).set_string(test.rat2)
        let out = x.cmp(y)
        if out != test.out {
            t.errorf("#%d got out = %v; want %v", i, out, test.out)
        }
    }
}

//x:linkname test_is_int math/big.TestIsInt
export function test_is_int(mutable t: &testing::T) {
    let one = new_int(1)
    for a in set_string_tests {
        let (mutable x, ok) = (&Rat {}).set_string(a.in)
        if not ok {
            continue
        }
        let i = x.is_int()
        let e = x.denom().cmp(one) == 0
        if i != e {
            t.errorf("got IsInt(%v) == %v; want %v", x, i, e)
        }
    }
}

//x:linkname test_rat_abs math/big.TestRatAbs
export function test_rat_abs(mutable t: &testing::T) {
    let zero = &Rat {}
    for a in set_string_tests {
        let (x, ok) = (&Rat {}).set_string(a.in)
        if not ok {
            continue
        }
        let mutable e = (&Rat {}).set(x)
        if e.cmp(zero) < 0 {
            e.sub(zero, e)
        }
        let mutable z = (&Rat {}).abs(x)
        if z.cmp(e) != 0 {
            t.errorf("got Abs(%v) = %v; want %v", x, z, e)
        }
    }
}

//x:linkname test_rat_neg math/big.TestRatNeg
export function test_rat_neg(mutable t: &testing::T) {
    let zero = &Rat {}
    for a in set_string_tests {
        let (x, ok) = (&Rat {}).set_string(a.in)
        if not ok {
            continue
        }
        let e = (&Rat {}).sub(zero, x)
        let mutable z = (&Rat {}).neg(x)
        if z.cmp(e) != 0 {
            t.errorf("got Neg(%v) = %v; want %v", x, z, e)
        }
    }
}

//x:linkname test_rat_inv math/big.TestRatInv
export function test_rat_inv(mutable t: &testing::T) {
    let zero = &Rat {}
    for a in set_string_tests {
        let (mutable x, ok) = (&Rat {}).set_string(a.in)
        if not ok {
            continue
        }
        if x.cmp(zero) == 0 {
            continue
        }
        let e = (&Rat {}).set_frac(x.denom(), x.num())
        let mutable z = (&Rat {}).inv(x)
        if z.cmp(e) != 0 {
            t.errorf("got Inv(%v) = %v; want %v", x, z, e)
        }
    }
}

type RatBinFun = (&Rat, &Rat, &Rat) -> &Rat

struct RatBinArg {
    x: string,
    y: string,
    z: string,
}

//x:linkname test_rat_bin_inner math/big.testRatBin
function test_rat_bin_inner(mutable t: &testing::T, i: integer, name: string, f: RatBinFun, a: RatBinArg) {
    let (x, _) = (&Rat {}).set_string(a.x)
    let (y, _) = (&Rat {}).set_string(a.y)
    let (z, _) = (&Rat {}).set_string(a.z)
    let mutable out = f(&Rat {}, x, y)
    if out.cmp(z) != 0 {
        t.errorf("%s #%d got %s want %s", name, i, out, z)
    }
}

//x:linkname rat_bin_tests math/big.ratBinTests
let rat_bin_tests: [struct { x: string, y: string, sum: string, prod: string }] = [struct { x: string, y: string, sum: string, prod: string } { x: "0", y: "0", sum: "0", prod: "0" }, struct { x: string, y: string, sum: string, prod: string } { x: "0", y: "1", sum: "1", prod: "0" }, struct { x: string, y: string, sum: string, prod: string } { x: "-1", y: "0", sum: "-1", prod: "0" }, struct { x: string, y: string, sum: string, prod: string } { x: "-1", y: "1", sum: "0", prod: "-1" }, struct { x: string, y: string, sum: string, prod: string } { x: "1", y: "1", sum: "2", prod: "1" }, struct { x: string, y: string, sum: string, prod: string } { x: "1/2", y: "1/2", sum: "1", prod: "1/4" }, struct { x: string, y: string, sum: string, prod: string } { x: "1/4", y: "1/3", sum: "7/12", prod: "1/12" }, struct { x: string, y: string, sum: string, prod: string } { x: "2/5", y: "-14/3", sum: "-64/15", prod: "-28/15" }, struct { x: string, y: string, sum: string, prod: string } {
    x: "4707/49292519774798173060",
    y: "-3367/70976135186689855734",
    sum: "84058377121001851123459/1749296273614329067191168098769082663020",
    prod: "-1760941/388732505247628681598037355282018369560",
}, struct { x: string, y: string, sum: string, prod: string } {
    x: "-61204110018146728334/3",
    y: "-31052192278051565633/2",
    sum: "-215564796870448153567/6",
    prod: "950260896245257153059642991192710872711/3",
}, struct { x: string, y: string, sum: string, prod: string } {
    x: "-854857841473707320655/4237645934602118692642972629634714039",
    y: "-18/31750379913563777419",
    sum: "-27/133467566250814981",
    prod: "15387441146526731771790/134546868362786310073779084329032722548987800600710485341",
}, struct { x: string, y: string, sum: string, prod: string } {
    x: "618575745270541348005638912139/19198433543745179392300736",
    y: "-19948846211000086/637313996471",
    sum: "27674141753240653/30123979153216",
    prod: "-6169936206128396568797607742807090270137721977/6117715203873571641674006593837351328",
}, struct { x: string, y: string, sum: string, prod: string } {
    x: "-3/26206484091896184128",
    y: "5/2848423294177090248",
    sum: "15310893822118706237/9330894968229805033368778458685147968",
    prod: "-5/24882386581946146755650075889827061248",
}, struct { x: string, y: string, sum: string, prod: string } {
    x: "26946729/330400702820",
    y: "41563965/225583428284",
    sum: "1238218672302860271/4658307703098666660055",
    prod: "224002580204097/14906584649915733312176",
}, struct { x: string, y: string, sum: string, prod: string } {
    x: "-8259900599013409474/7",
    y: "-84829337473700364773/56707961321161574960",
    sum: "-468402123685491748914621885145127724451/396955729248131024720",
    prod: "350340947706464153265156004876107029701/198477864624065512360",
}, struct { x: string, y: string, sum: string, prod: string } {
    x: "575775209696864/1320203974639986246357",
    y: "29/712593081308",
    sum: "410331716733912717985762465/940768218243776489278275419794956",
    prod: "808/45524274987585732633",
}, struct { x: string, y: string, sum: string, prod: string } {
    x: "1786597389946320496771/2066653520653241",
    y: "6269770/1992362624741777",
    sum: "3559549865190272133656109052308126637/4117523232840525481453983149257",
    prod: "8967230/3296219033",
}, struct { x: string, y: string, sum: string, prod: string } {
    x: "-36459180403360509753/32150500941194292113930",
    y: "9381566963714/9633539",
    sum: "301622077145533298008420642898530153/309723104686531919656937098270",
    prod: "-3784609207827/3426986245",
}]

//x:linkname test_rat_bin math/big.TestRatBin
export function test_rat_bin(t: &testing::T) {
    for (i, test) in rat_bin_tests {
        let mutable arg = RatBinArg { x: test.x, y: test.y, z: test.sum }
        test_rat_bin_inner(t, i, "Add", (&Rat)::add, arg)
        arg = RatBinArg { x: test.y, y: test.x, z: test.sum }
        test_rat_bin_inner(t, i, "Add symmetric", (&Rat)::add, arg)
        arg = RatBinArg { x: test.sum, y: test.x, z: test.y }
        test_rat_bin_inner(t, i, "Sub", (&Rat)::sub, arg)
        arg = RatBinArg { x: test.sum, y: test.y, z: test.x }
        test_rat_bin_inner(t, i, "Sub symmetric", (&Rat)::sub, arg)
        arg = RatBinArg { x: test.x, y: test.y, z: test.prod }
        test_rat_bin_inner(t, i, "Mul", (&Rat)::mul, arg)
        arg = RatBinArg { x: test.y, y: test.x, z: test.prod }
        test_rat_bin_inner(t, i, "Mul symmetric", (&Rat)::mul, arg)
        if test.x != "0" {
            arg = RatBinArg { x: test.prod, y: test.x, z: test.y }
            test_rat_bin_inner(t, i, "Quo", (&Rat)::quo, arg)
        }
        if test.y != "0" {
            arg = RatBinArg { x: test.prod, y: test.y, z: test.x }
            test_rat_bin_inner(t, i, "Quo symmetric", (&Rat)::quo, arg)
        }
    }
}

//x:linkname test_issue820 math/big.TestIssue820
export function test_issue820(mutable t: &testing::T) {
    let mutable x = new_rat(3, 1)
    let mutable y = new_rat(2, 1)
    let mutable z = y.quo(x, y)
    let mutable q = new_rat(3, 2)
    if z.cmp(q) != 0 {
        t.errorf("got %s want %s", z, q)
    }
    y = new_rat(3, 1)
    x = new_rat(2, 1)
    z = y.quo(x, y)
    q = new_rat(2, 3)
    if z.cmp(q) != 0 {
        t.errorf("got %s want %s", z, q)
    }
    x = new_rat(3, 1)
    z = x.quo(x, x)
    q = new_rat(3, 3)
    if z.cmp(q) != 0 {
        t.errorf("got %s want %s", z, q)
    }
}

//x:linkname set_frac64_tests math/big.setFrac64Tests
let set_frac64_tests: [struct { a: int64, b: int64, out: string }] = [
    struct { a: int64, b: int64, out: string } { a: 0, b: 1, out: "0" },
    struct { a: int64, b: int64, out: string } { a: 0, b: -1, out: "0" },
    struct { a: int64, b: int64, out: string } { a: 1, b: 1, out: "1" },
    struct { a: int64, b: int64, out: string } { a: -1, b: 1, out: "-1" },
    struct { a: int64, b: int64, out: string } { a: 1, b: -1, out: "-1" },
    struct { a: int64, b: int64, out: string } { a: -1, b: -1, out: "1" },
    struct { a: int64, b: int64, out: string } { a: -9223372036854775808, b: -9223372036854775808, out: "1" }
]

//x:linkname test_rat_set_frac64_rat math/big.TestRatSetFrac64Rat
export function test_rat_set_frac64_rat(mutable t: &testing::T) {
    for (i, test) in set_frac64_tests {
        let mutable x = (&Rat {}).set_frac64(test.a, test.b)
        if x.rat_string() != test.out {
            t.errorf("#%d got %s want %s", i, x.rat_string(), test.out)
        }
    }
}

//x:linkname test_issue2379 math/big.TestIssue2379
export function test_issue2379(mutable t: &testing::T) {
    let mutable q = new_rat(3, 2)
    let mutable x = &Rat {}
    x.set_frac(new_int(3), new_int(2))
    if x.cmp(q) != 0 {
        t.errorf("1) got %s want %s", x, q)
    }
    x = new_rat(2, 3)
    x.set_frac(new_int(3), x.num())
    if x.cmp(q) != 0 {
        t.errorf("2) got %s want %s", x, q)
    }
    x = new_rat(2, 3)
    x.set_frac(x.denom(), new_int(2))
    if x.cmp(q) != 0 {
        t.errorf("3) got %s want %s", x, q)
    }
    x = new_rat(2, 3)
    x.set_frac(x.denom(), x.num())
    if x.cmp(q) != 0 {
        t.errorf("4) got %s want %s", x, q)
    }
    q = new_rat(1, 1)
    x = &Rat {}
    let n = new_int(7)
    x.set_frac(n, n)
    if x.cmp(q) != 0 {
        t.errorf("5) got %s want %s", x, q)
    }
}

//x:linkname test_issue3521 math/big.TestIssue3521
export function test_issue3521(mutable t: &testing::T) {
    let mutable a = &Int {}
    let mutable b = &Int {}
    a.set_string("64375784358435883458348587", 0)
    b.set_string("4789759874531", 0)
    let mutable zero = &Rat {}
    let one = new_int(1)
    if zero.denom().cmp(one) != 0 {
        t.errorf("0) got %s want %s", zero.denom(), one)
    }
    let mutable s = &zero.b
    let mutable d = zero.denom()
    if d == s {
        t.errorf("1a) got %s (%p) == %s (%p) want different *Int values", d, d, s, s)
    }
    let d1 = zero.denom()
    let d2 = zero.denom()
    if d1 == d2 {
        t.errorf("1b) got %s (%p) == %s (%p) want different *Int values", d1, d1, d2, d2)
    }
    let mutable x = &Rat {}
    x.set(x)
    s = &x.b
    d = x.denom()
    if d != s {
        t.errorf("1c) got %s (%p) != %s (%p) want identical *Int values", d, d, s, s)
    }
    x.denom().set((&Int {}).neg(b))
    if x.cmp(zero) != 0 {
        t.errorf("1d) got %s want %s", x, zero)
    }
    x.num().set(a)
    let qab = (&Rat {}).set_frac(a, b)
    if x.cmp(qab) != 0 {
        t.errorf("1e) got %s want %s", x, qab)
    }
    x.set_frac64(10, 2)
    x.denom().set_int64(3)
    let q53 = new_rat(5, 3)
    if x.cmp(q53) != 0 {
        t.errorf("2a) got %s want %s", x, q53)
    }
    x = new_rat(10, 2)
    x.denom().set_int64(3)
    if x.cmp(q53) != 0 {
        t.errorf("2b) got %s want %s", x, q53)
    }
    x.set_frac(a, b)
    a = x.num()
    b = x.denom()
    a.set_int64(5)
    b.set_int64(3)
    if x.cmp(q53) != 0 {
        t.errorf("3) got %s want %s", x, q53)
    }
}

//x:linkname test_float32_distribution math/big.TestFloat32Distribution
export function test_float32_distribution(mutable t: &testing::T) {
    let add: [int64] = [0, 1, 3, 5, 7, 9, 11]
    let mutable winc = 5 as uint64
    let mutable einc = 15
    if *long {
        (winc, einc) = (1 as uint64, 1)
    }
    for sign in "+-" {
        for a in add {
            {
                let mutable wid = 0 as uint64
                while wid < 30 {
                    let mutable b = (1 << wid) + a
                    if sign == '-' {
                        b = -b
                    }
                    {
                        let mutable exp = -150
                        while exp < 150 {
                            let mutable num = new_int(b)
                            let mutable den = new_int(1)
                            if exp > 0 {
                                num.lsh(num, exp as uint)
                            } else {
                                den.lsh(den, (-exp) as uint)
                            }
                            let mutable r = (&Rat {}).set_frac(num, den)
                            let (f, _) = r.float32()
                            if not check_is_best_approx32(t, f, r) {
                                t.errorf("(input was mantissa %#x, exp %d; f = %g (%b); f ~ %g; r = %v)", b, exp, f, f, math::ldexp(b as float, exp), r)
                            }
                            check_non_lossy_roundtrip32(t, f)
                            exp += einc
                        }
                    }
                    wid += winc
                }
            }
        }
    }
}

//x:linkname test_float64_distribution math/big.TestFloat64Distribution
export function test_float64_distribution(mutable t: &testing::T) {
    let add: [int64] = [0, 1, 3, 5, 7, 9, 11]
    let mutable winc = 10 as uint64
    let mutable einc = 500
    if *long {
        (winc, einc) = (1 as uint64, 1)
    }
    for sign in "+-" {
        for a in add {
            {
                let mutable wid = 0 as uint64
                while wid < 60 {
                    let mutable b = (1 << wid) + a
                    if sign == '-' {
                        b = -b
                    }
                    {
                        let mutable exp = -1100
                        while exp < 1100 {
                            let mutable num = new_int(b)
                            let mutable den = new_int(1)
                            if exp > 0 {
                                num.lsh(num, exp as uint)
                            } else {
                                den.lsh(den, (-exp) as uint)
                            }
                            let mutable r = (&Rat {}).set_frac(num, den)
                            let (f, _) = r.float64()
                            if not check_is_best_approx64(t, f, r) {
                                t.errorf("(input was mantissa %#x, exp %d; f = %g (%b); f ~ %g; r = %v)", b, exp, f, f, math::ldexp(b as float, exp), r)
                            }
                            check_non_lossy_roundtrip64(t, f)
                            exp += einc
                        }
                    }
                    wid += winc
                }
            }
        }
    }
}

//x:linkname test_set_float64_non_finite math/big.TestSetFloat64NonFinite
// test_set_float64_non_finite checks that SetFloat64 of a non-finite value
// returns nil.
export function test_set_float64_non_finite(mutable t: &testing::T) {
    for f in (([float]) { math::nan(), math::inf(+1), math::inf(-1) }) {
        let mutable r = Rat {}
        {
            let r2 = r.set_float64(f)
            if r2 != nil {
                t.errorf("SetFloat64(%g) was %v, want nil", f, r2)
            }
        }
    }
}

//x:linkname check_non_lossy_roundtrip32 math/big.checkNonLossyRoundtrip32
// check_non_lossy_roundtrip32 checks that a float->Rat->float roundtrip is
// non-lossy for finite f.
function check_non_lossy_roundtrip32(mutable t: &testing::T, f: float32) {
    if not is_finite(f as float) {
        return
    }
    let mutable r = (&Rat {}).set_float64(f as float)
    if r == nil {
        t.errorf("Rat.SetFloat64(float64(%g) (%b)) == nil", f, f)
        return
    }
    let (f2, exact) = r.float32()
    if f != f2 or not exact {
        t.errorf("Rat.SetFloat64(float64(%g)).Float32() = %g (%b), %v, want %g (%b), %v; delta = %b", f, f2, f2, exact, f, f, true, f2 - f)
    }
}

//x:linkname check_non_lossy_roundtrip64 math/big.checkNonLossyRoundtrip64
// check_non_lossy_roundtrip64 checks that a float->Rat->float roundtrip is
// non-lossy for finite f.
function check_non_lossy_roundtrip64(mutable t: &testing::T, f: float) {
    if not is_finite(f) {
        return
    }
    let mutable r = (&Rat {}).set_float64(f)
    if r == nil {
        t.errorf("Rat.SetFloat64(%g (%b)) == nil", f, f)
        return
    }
    let (f2, exact) = r.float64()
    if f != f2 or not exact {
        t.errorf("Rat.SetFloat64(%g).Float64() = %g (%b), %v, want %g (%b), %v; delta = %b", f, f2, f2, exact, f, f, true, f2 - f)
    }
}

// delta returns the absolute difference between r and f.
function delta(r: &Rat, f: float) -> &Rat {
    let mutable d = (&Rat {}).sub(r, (&Rat {}).set_float64(f))
    return d.abs(d)
}

//x:linkname check_is_best_approx32 math/big.checkIsBestApprox32
// check_is_best_approx32 checks that f is the best possible float32
// approximation of r.
// Returns true on success.
function check_is_best_approx32(mutable t: &testing::T, f: float32, r: &Rat) -> boolean {
    if math::abs(f as float) >= math::MAX_FLOAT32 {
        return true
    }
    let f0 = math::nextafter32(f, math::inf(-1) as float32)
    let f1 = math::nextafter32(f, math::inf(+1) as float32)
    let mutable df = delta(r, f as float)
    let df0 = delta(r, f0 as float)
    let df1 = delta(r, f1 as float)
    if df.cmp(df0) > 0 {
        t.errorf("Rat(%v).Float32() = %g (%b), but previous float32 %g (%b) is closer", r, f, f, f0, f0)
        return false
    }
    if df.cmp(df1) > 0 {
        t.errorf("Rat(%v).Float32() = %g (%b), but next float32 %g (%b) is closer", r, f, f, f1, f1)
        return false
    }
    if df.cmp(df0) == 0 and not is_even32(f) {
        t.errorf("Rat(%v).Float32() = %g (%b); halfway should have rounded to %g (%b) instead", r, f, f, f0, f0)
        return false
    }
    if df.cmp(df1) == 0 and not is_even32(f) {
        t.errorf("Rat(%v).Float32() = %g (%b); halfway should have rounded to %g (%b) instead", r, f, f, f1, f1)
        return false
    }
    return true
}

//x:linkname check_is_best_approx64 math/big.checkIsBestApprox64
// check_is_best_approx64 checks that f is the best possible float64
// approximation of r.
// Returns true on success.
function check_is_best_approx64(mutable t: &testing::T, f: float, r: &Rat) -> boolean {
    if math::abs(f) >= math::MAX_FLOAT64 {
        return true
    }
    let f0 = math::nextafter(f, math::inf(-1))
    let f1 = math::nextafter(f, math::inf(+1))
    let mutable df = delta(r, f)
    let df0 = delta(r, f0)
    let df1 = delta(r, f1)
    if df.cmp(df0) > 0 {
        t.errorf("Rat(%v).Float64() = %g (%b), but previous float64 %g (%b) is closer", r, f, f, f0, f0)
        return false
    }
    if df.cmp(df1) > 0 {
        t.errorf("Rat(%v).Float64() = %g (%b), but next float64 %g (%b) is closer", r, f, f, f1, f1)
        return false
    }
    if df.cmp(df0) == 0 and not is_even64(f) {
        t.errorf("Rat(%v).Float64() = %g (%b); halfway should have rounded to %g (%b) instead", r, f, f, f0, f0)
        return false
    }
    if df.cmp(df1) == 0 and not is_even64(f) {
        t.errorf("Rat(%v).Float64() = %g (%b); halfway should have rounded to %g (%b) instead", r, f, f, f1, f1)
        return false
    }
    return true
}

//x:linkname is_even32 math/big.isEven32
function is_even32(f: float32) -> boolean {
    return math::float32bits(f) & 1 == 0
}

//x:linkname is_even64 math/big.isEven64
function is_even64(f: float) -> boolean {
    return math::float64bits(f) & 1 == 0
}

//x:linkname test_is_finite math/big.TestIsFinite
export function test_is_finite(mutable t: &testing::T) {
    let finites = ([float]) { 1.0 / 3, 4891559871276714924261e+222, math::MAX_FLOAT64, math::SMALLEST_NONZERO_FLOAT64, -math::MAX_FLOAT64, -math::SMALLEST_NONZERO_FLOAT64 }
    for f in finites {
        if not is_finite(f) {
            t.errorf("!IsFinite(%g (%b))", f, f)
        }
    }
    let nonfinites = ([float]) { math::nan(), math::inf(-1), math::inf(+1) }
    for f in nonfinites {
        if is_finite(f) {
            t.errorf("IsFinite(%g, (%b))", f, f)
        }
    }
}

//x:linkname test_rat_set_int64 math/big.TestRatSetInt64
export function test_rat_set_int64(mutable t: &testing::T) {
    let test_cases: [int64] = [0, 1, -1, 12345, -98765, math::MAX_INT64, math::MIN_INT64]
    let mutable r = &Rat {}
    for (i, want) in test_cases {
        r.set_int64(want)
        if not r.is_int() {
            t.errorf("#%d: Rat.SetInt64(%d) is not an integer", i, want)
        }
        let mutable num = r.num()
        if not num.is_int64() {
            t.errorf("#%d: Rat.SetInt64(%d) numerator is not an int64", i, want)
        }
        let got = num.int64()
        if got != want {
            t.errorf("#%d: Rat.SetInt64(%d) = %d, but expected %d", i, want, got, want)
        }
    }
}

//x:linkname test_rat_set_uint64 math/big.TestRatSetUint64
export function test_rat_set_uint64(mutable t: &testing::T) {
    let test_cases: [uint64] = [0, 1, 12345, ~(0 as uint64)]
    let mutable r = &Rat {}
    for (i, want) in test_cases {
        r.set_uint64(want)
        if not r.is_int() {
            t.errorf("#%d: Rat.SetUint64(%d) is not an integer", i, want)
        }
        let mutable num = r.num()
        if not num.is_uint64() {
            t.errorf("#%d: Rat.SetUint64(%d) numerator is not a uint64", i, want)
        }
        let got = num.uint64()
        if got != want {
            t.errorf("#%d: Rat.SetUint64(%d) = %d, but expected %d", i, want, got, want)
        }
    }
}

//x:linkname benchmark_rat_cmp math/big.BenchmarkRatCmp
export function benchmark_rat_cmp(b: &testing::B) {
    let mutable x = new_rat(4, 1)
    let y = new_rat(7, 2)
    {
        let mutable i = 0
        while i < b.n {
            x.cmp(y)
            i += 1
        }
    }
}

//x:linkname test_issue34919 math/big.TestIssue34919
// test_issue34919 verifies that a Rat's denominator is not modified
// when simply accessing the Rat value.
export function test_issue34919(mutable t: &testing::T) {
    for acc in (([struct { name: string, f: (&Rat) -> unit }]) { struct { name: string, f: (&Rat) -> unit } { name: "Float32", f: function(mutable x: &Rat) {
        x.float32()
    } }, struct { name: string, f: (&Rat) -> unit } { name: "Float64", f: function(mutable x: &Rat) {
        x.float64()
    } }, struct { name: string, f: (&Rat) -> unit } { name: "Inv", f: function(x: &Rat) {
        (&Rat {}).inv(x)
    } }, struct { name: string, f: (&Rat) -> unit } { name: "Sign", f: function(mutable x: &Rat) {
        x.sign()
    } }, struct { name: string, f: (&Rat) -> unit } { name: "IsInt", f: function(mutable x: &Rat) {
        x.is_int()
    } }, struct { name: string, f: (&Rat) -> unit } { name: "Num", f: function(mutable x: &Rat) {
        x.num()
    } } }) {
        let r = &Rat { a: Int { abs_field: Nat { 991 } }, b: Int { abs_field: Nat::with_capacity(1) } }
        acc.f(r)
        {
            let d = r.b.abs_field[..<1][0]
            if d != 0 {
                t.errorf("%s modified denominator: got %d, want 0", acc.name, d)
            }
        }
    }
}

//x:linkname test_denom_race math/big.TestDenomRace
export function test_denom_race(t: &testing::T) {
    let mutable x = new_rat(1, 2)
    const N = 3
    let c = Channel<boolean>::new(N)
    {
        let mutable i = 0
        while i < N {
            concurrently { function() {
                x.denom()
                (&FloatValue {}).set_rat(x)
                c.send(true)
            }() }
            i += 1
        }
    }
    {
        let mutable i = 0
        while i < N {
            c.receive()
            i += 1
        }
    }
}
