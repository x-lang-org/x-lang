// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/math/big/int_test.go
module big

import bytes
import encoding.hex
import fmt
import internal.testenv
import math
import math.rand
import strconv
import strings
import testing
import testing.quick
import unsafe as _

//go:linkname is_normalized math/big.isNormalized
function is_normalized(x: &Int) -> boolean {
    if x.abs_field.length() == 0 {
        return not x.neg_field
    }
    return x.abs_field[x.abs_field.length() - 1] != 0
}

type FunZZ = (&Int, &Int, &Int) -> &Int

struct ArgZZ {
    z: &Int,
    x: &Int,
    y: &Int,
}

//go:linkname sum_zz math/big.sumZZ
let sum_zz: [ArgZZ] = [
    ArgZZ { z: new_int(0), x: new_int(0), y: new_int(0) },
    ArgZZ { z: new_int(1), x: new_int(1), y: new_int(0) },
    ArgZZ { z: new_int(1111111110), x: new_int(123456789), y: new_int(987654321) },
    ArgZZ { z: new_int(-1), x: new_int(-1), y: new_int(0) },
    ArgZZ { z: new_int(864197532), x: new_int(-123456789), y: new_int(987654321) },
    ArgZZ { z: new_int(-1111111110), x: new_int(-123456789), y: new_int(-987654321) }
]

//go:linkname prod_zz math/big.prodZZ
let prod_zz: [ArgZZ] = [ArgZZ { z: new_int(0), x: new_int(0), y: new_int(0) }, ArgZZ { z: new_int(0), x: new_int(1), y: new_int(0) }, ArgZZ { z: new_int(1), x: new_int(1), y: new_int(1) }, ArgZZ { z: new_int(-991 * 991), x: new_int(991), y: new_int(-991) }]

//go:linkname test_sign_z math/big.TestSignZ
export function test_sign_z(mutable t: &testing::T) {
    let mutable zero = Int {}
    for a in sum_zz {
        let s = a.z.sign()
        let e = a.z.cmp(&zero)
        if s != e {
            t.errorf("got %d; want %d for z = %v", s, e, a.z)
        }
    }
}

//go:linkname test_set_z math/big.TestSetZ
export function test_set_z(mutable t: &testing::T) {
    for a in sum_zz {
        let mutable z = Int {}
        z.set(a.z)
        if not is_normalized(&z) {
            t.errorf("%v is not normalized", z)
        }
        if (&z).cmp(a.z) != 0 {
            t.errorf("got z = %v; want %v", z, a.z)
        }
    }
}

//go:linkname test_abs_z math/big.TestAbsZ
export function test_abs_z(mutable t: &testing::T) {
    let mutable zero = Int {}
    for a in sum_zz {
        let mutable z = Int {}
        z.abs(a.z)
        let mutable e = Int {}
        e.set(a.z)
        if e.cmp(&zero) < 0 {
            e.sub(&zero, &e)
        }
        if z.cmp(&e) != 0 {
            t.errorf("got z = %v; want %v", z, e)
        }
    }
}

//go:linkname test_fun_zz math/big.testFunZZ
function test_fun_zz(mutable t: &testing::T, msg: string, f: FunZZ, a: ArgZZ) {
    let mutable z = Int {}
    f(&z, a.x, a.y)
    if not is_normalized(&z) {
        t.errorf("%s%v is not normalized", msg, z)
    }
    if (&z).cmp(a.z) != 0 {
        t.errorf("%v %s %v\n\tgot z = %v; want %v", a.x, msg, a.y, &z, a.z)
    }
}

//go:linkname test_sum_zz math/big.TestSumZZ
export function test_sum_zz(t: &testing::T) {
    let add_zz = function(mutable z: &Int, x: &Int, y: &Int) -> &Int {
        return z.add(x, y)
    }
    let sub_zz = function(mutable z: &Int, x: &Int, y: &Int) -> &Int {
        return z.sub(x, y)
    }
    for a in sum_zz {
        let mutable arg = a
        test_fun_zz(t, "AddZZ", add_zz, arg)
        arg = ArgZZ { z: a.z, x: a.y, y: a.x }
        test_fun_zz(t, "AddZZ symmetric", add_zz, arg)
        arg = ArgZZ { z: a.x, x: a.z, y: a.y }
        test_fun_zz(t, "SubZZ", sub_zz, arg)
        arg = ArgZZ { z: a.y, x: a.z, y: a.x }
        test_fun_zz(t, "SubZZ symmetric", sub_zz, arg)
    }
}

//go:linkname test_prod_zz math/big.TestProdZZ
export function test_prod_zz(t: &testing::T) {
    let mul_zz = function(mutable z: &Int, x: &Int, y: &Int) -> &Int {
        return z.mul(x, y)
    }
    for a in prod_zz {
        let mutable arg = a
        test_fun_zz(t, "MulZZ", mul_zz, arg)
        arg = ArgZZ { z: a.z, x: a.y, y: a.x }
        test_fun_zz(t, "MulZZ symmetric", mul_zz, arg)
    }
}

//go:linkname mul_bytes math/big.mulBytes
// mul_bytes returns x*y via grade school multiplication. Both inputs
// and the result are assumed to be in big-endian representation (to
// match the semantics of Int.Bytes and Int.SetBytes).
function mul_bytes(x: [byte], y: [byte]) -> [byte] {
    let mutable z = ([byte])::with_length(x.length() + y.length())
    let mutable k0 = z.length() - 1
    {
        let mutable j = y.length() - 1
        while j >= 0 {
            let d = y[j] as integer
            if d != 0 {
                let mutable k = k0
                let mutable carry = 0
                {
                    let mutable i = x.length() - 1
                    while i >= 0 {
                        let t = (z[k] as integer) + (x[i] as integer) * d + carry
                        (z[k], carry) = (t as byte, t >> 8)
                        k -= 1
                        i -= 1
                    }
                }
                z[k] = carry as byte
            }
            k0 -= 1
            j -= 1
        }
    }
    let mutable i = 0
    while i < z.length() and z[i] == 0 {
        i += 1
    }
    return z[i..]
}

//go:linkname check_mul math/big.checkMul
function check_mul(a: [byte], b: [byte]) -> boolean {
    let mutable x = Int {}
    let mutable y = Int {}
    let mutable z1 = Int {}
    x.set_bytes(a)
    y.set_bytes(b)
    z1.mul(&x, &y)
    let mutable z2 = Int {}
    z2.set_bytes(mul_bytes(a, b))
    return z1.cmp(&z2) == 0
}

//go:linkname test_mul math/big.TestMul
export function test_mul(mutable t: &testing::T) {
    {
        let err = quick::check(check_mul, nil)
        if err != nil {
            t.error(err)
        }
    }
}

//go:linkname mul_ranges_z math/big.mulRangesZ
let mul_ranges_z: [struct { a: int64, b: int64, prod: string }] = [
    struct { a: int64, b: int64, prod: string } { a: -1, b: 1, prod: "0" },
    struct { a: int64, b: int64, prod: string } { a: -2, b: -1, prod: "2" },
    struct { a: int64, b: int64, prod: string } { a: -3, b: -2, prod: "6" },
    struct { a: int64, b: int64, prod: string } { a: -3, b: -1, prod: "-6" },
    struct { a: int64, b: int64, prod: string } { a: 1, b: 3, prod: "6" },
    struct { a: int64, b: int64, prod: string } { a: -10, b: -10, prod: "-10" },
    struct { a: int64, b: int64, prod: string } { a: 0, b: -1, prod: "1" },
    struct { a: int64, b: int64, prod: string } { a: -1, b: -100, prod: "1" },
    struct { a: int64, b: int64, prod: string } { a: -1, b: 1, prod: "0" },
    struct { a: int64, b: int64, prod: string } { a: -1e9, b: 0, prod: "0" },
    struct { a: int64, b: int64, prod: string } { a: -1e9, b: 1e9, prod: "0" },
    struct { a: int64, b: int64, prod: string } { a: -10, b: -1, prod: "3628800" },
    struct { a: int64, b: int64, prod: string } { a: -20, b: -2, prod: "-2432902008176640000" },
    struct { a: int64, b: int64, prod: string } { a: -99, b: -1, prod: "-933262154439441526816992388562667004907159682643816214685929" + "638952175999932299156089414639761565182862536979208272237582" + "511852109168640000000000000000000000" },
    struct { a: int64, b: int64, prod: string } { a: math::MAX_INT64 - 0, b: math::MAX_INT64, prod: "9223372036854775807" },
    struct { a: int64, b: int64, prod: string } { a: math::MAX_INT64 - 1, b: math::MAX_INT64, prod: "85070591730234615838173535747377725442" },
    struct { a: int64, b: int64, prod: string } { a: math::MAX_INT64 - 2, b: math::MAX_INT64, prod: "784637716923335094969050127519550606919189611815754530810" },
    struct { a: int64, b: int64, prod: string } { a: math::MAX_INT64 - 3, b: math::MAX_INT64, prod: "7237005577332262206126809393809643289012107973151163787181513908099760521240" }
]

//go:linkname test_mul_range_z math/big.TestMulRangeZ
export function test_mul_range_z(mutable t: &testing::T) {
    let mutable tmp = Int {}
    for (i, r) in mul_ranges_n {
        if r.a as int64 < 0 or r.b as int64 < 0 {
            continue
        }
        let prod = tmp.mul_range(r.a as int64, r.b as int64).string()
        if prod != r.prod {
            t.errorf("#%da: got %s; want %s", i, prod, r.prod)
        }
    }
    for (i, r) in mul_ranges_z {
        let prod = tmp.mul_range(r.a, r.b).string()
        if prod != r.prod {
            t.errorf("#%db: got %s; want %s", i, prod, r.prod)
        }
    }
}

//go:linkname test_binomial math/big.TestBinomial
export function test_binomial(mutable t: &testing::T) {
    let mutable z = Int {}
    for test in [
        struct { n: int64, k: int64, want: string } { n: 0, k: 0, want: "1" },
        struct { n: int64, k: int64, want: string } { n: 0, k: 1, want: "0" },
        struct { n: int64, k: int64, want: string } { n: 1, k: 0, want: "1" },
        struct { n: int64, k: int64, want: string } { n: 1, k: 1, want: "1" },
        struct { n: int64, k: int64, want: string } { n: 1, k: 10, want: "0" },
        struct { n: int64, k: int64, want: string } { n: 4, k: 0, want: "1" },
        struct { n: int64, k: int64, want: string } { n: 4, k: 1, want: "4" },
        struct { n: int64, k: int64, want: string } { n: 4, k: 2, want: "6" },
        struct { n: int64, k: int64, want: string } { n: 4, k: 3, want: "4" },
        struct { n: int64, k: int64, want: string } { n: 4, k: 4, want: "1" },
        struct { n: int64, k: int64, want: string } { n: 10, k: 1, want: "10" },
        struct { n: int64, k: int64, want: string } { n: 10, k: 9, want: "10" },
        struct { n: int64, k: int64, want: string } { n: 10, k: 5, want: "252" },
        struct { n: int64, k: int64, want: string } { n: 11, k: 5, want: "462" },
        struct { n: int64, k: int64, want: string } { n: 11, k: 6, want: "462" },
        struct { n: int64, k: int64, want: string } { n: 100, k: 10, want: "17310309456440" },
        struct { n: int64, k: int64, want: string } { n: 100, k: 90, want: "17310309456440" },
        struct { n: int64, k: int64, want: string } { n: 1000, k: 10, want: "263409560461970212832400" },
        struct { n: int64, k: int64, want: string } { n: 1000, k: 990, want: "263409560461970212832400" },
        struct { n: int64, k: int64, want: string } { n: 5, k: -1, want: "0" }
    ] {
        {
            let got = z.binomial(test.n, test.k).string()
            if got != test.want {
                t.errorf("Binomial(%d, %d) = %s; want %s", test.n, test.k, got, test.want)
            }
        }
    }
}

//go:linkname benchmark_binomial math/big.BenchmarkBinomial
export function benchmark_binomial(b: &testing::B) {
    let mutable z = Int {}
    {
        let mutable i = 0
        while i < b.n {
            z.binomial(1000, 990)
            i += 1
        }
    }
}

//go:linkname division_signs_tests math/big.divisionSignsTests
// Examples from the Go Language Spec, section "Arithmetic operators"
let division_signs_tests: [struct { x: int64, y: int64, q: int64, r: int64, d: int64, m: int64 }] = [
    struct { x: int64, y: int64, q: int64, r: int64, d: int64, m: int64 } { x: 5, y: 3, q: 1, r: 2, d: 1, m: 2 },
    struct { x: int64, y: int64, q: int64, r: int64, d: int64, m: int64 } { x: -5, y: 3, q: -1, r: -2, d: -2, m: 1 },
    struct { x: int64, y: int64, q: int64, r: int64, d: int64, m: int64 } { x: 5, y: -3, q: -1, r: 2, d: -1, m: 2 },
    struct { x: int64, y: int64, q: int64, r: int64, d: int64, m: int64 } { x: -5, y: -3, q: 1, r: -2, d: 2, m: 1 },
    struct { x: int64, y: int64, q: int64, r: int64, d: int64, m: int64 } { x: 1, y: 2, q: 0, r: 1, d: 0, m: 1 },
    struct { x: int64, y: int64, q: int64, r: int64, d: int64, m: int64 } { x: 8, y: 4, q: 2, r: 0, d: 2, m: 0 }
]

//go:linkname test_division_signs math/big.TestDivisionSigns
export function test_division_signs(mutable t: &testing::T) {
    for (i, test) in division_signs_tests {
        let x = new_int(test.x)
        let y = new_int(test.y)
        let q = new_int(test.q)
        let r = new_int(test.r)
        let d = new_int(test.d)
        let m = new_int(test.m)
        let mutable q1 = (&Int {}).quo(x, y)
        let mutable r1 = (&Int {}).rem(x, y)
        if not is_normalized(q1) {
            t.errorf("#%d Quo: %v is not normalized", i, *q1)
        }
        if not is_normalized(r1) {
            t.errorf("#%d Rem: %v is not normalized", i, *r1)
        }
        if q1.cmp(q) != 0 or r1.cmp(r) != 0 {
            t.errorf("#%d QuoRem: got (%s, %s), want (%s, %s)", i, q1, r1, q, r)
        }
        let (mutable q2, mutable r2) = (&Int {}).quo_rem(x, y, &Int {})
        if not is_normalized(q2) {
            t.errorf("#%d Quo: %v is not normalized", i, *q2)
        }
        if not is_normalized(r2) {
            t.errorf("#%d Rem: %v is not normalized", i, *r2)
        }
        if q2.cmp(q) != 0 or r2.cmp(r) != 0 {
            t.errorf("#%d QuoRem: got (%s, %s), want (%s, %s)", i, q2, r2, q, r)
        }
        let mutable d1 = (&Int {}).div(x, y)
        let mutable m1 = (&Int {}).mod(x, y)
        if not is_normalized(d1) {
            t.errorf("#%d Div: %v is not normalized", i, *d1)
        }
        if not is_normalized(m1) {
            t.errorf("#%d Mod: %v is not normalized", i, *m1)
        }
        if d1.cmp(d) != 0 or m1.cmp(m) != 0 {
            t.errorf("#%d DivMod: got (%s, %s), want (%s, %s)", i, d1, m1, d, m)
        }
        let (mutable d2, mutable m2) = (&Int {}).div_mod(x, y, &Int {})
        if not is_normalized(d2) {
            t.errorf("#%d Div: %v is not normalized", i, *d2)
        }
        if not is_normalized(m2) {
            t.errorf("#%d Mod: %v is not normalized", i, *m2)
        }
        if d2.cmp(d) != 0 or m2.cmp(m) != 0 {
            t.errorf("#%d DivMod: got (%s, %s), want (%s, %s)", i, d2, m2, d, m)
        }
    }
}

function norm(x: Nat) -> Nat {
    let mutable i = x.length()
    while i > 0 and x[i - 1] == 0 {
        i -= 1
    }
    return x[..<i]
}

//go:linkname test_bits math/big.TestBits
export function test_bits(mutable t: &testing::T) {
    for test in [nil, [0], [1], [0, 1, 2, 3, 4], [4, 3, 2, 1, 0], [4, 3, 2, 1, 0, 0, 0, 0]] {
        let mutable z = Int {}
        z.neg_field = true
        let got = z.set_bits(test)
        let want = norm(test)
        if got.abs_field.cmp(want) != 0 {
            t.errorf("SetBits(%v) = %v; want %v", test, got.abs_field, want)
        }
        if got.neg_field {
            t.errorf("SetBits(%v): got negative result", test)
        }
        let bits = z.bits() as Nat
        if bits.cmp(want) != 0 {
            t.errorf("%v.Bits() = %v; want %v", z.abs_field, bits, want)
        }
    }
}

//go:linkname check_set_bytes math/big.checkSetBytes
function check_set_bytes(b: [byte]) -> boolean {
    let mutable hex1 = hex::encode_to_string((&Int {}).set_bytes(b).bytes())
    let mutable hex2 = hex::encode_to_string(b)
    while hex1.length() < hex2.length() {
        hex1 = "0" + hex1
    }
    while hex1.length() > hex2.length() {
        hex2 = "0" + hex2
    }
    return hex1 == hex2
}

//go:linkname test_set_bytes math/big.TestSetBytes
export function test_set_bytes(mutable t: &testing::T) {
    {
        let err = quick::check(check_set_bytes, nil)
        if err != nil {
            t.error(err)
        }
    }
}

//go:linkname check_bytes math/big.checkBytes
function check_bytes(mutable b: [byte]) -> boolean {
    while b.length() > 0 and b[0] == 0 {
        b = b[1..]
    }
    let b2 = (&Int {}).set_bytes(b).bytes()
    return bytes::equal(b, b2)
}

//go:linkname test_bytes math/big.TestBytes
export function test_bytes(mutable t: &testing::T) {
    {
        let err = quick::check(check_bytes, nil)
        if err != nil {
            t.error(err)
        }
    }
}

//go:linkname check_quo math/big.checkQuo
function check_quo(x: [byte], y: [byte]) -> boolean {
    let u = (&Int {}).set_bytes(x)
    let v = (&Int {}).set_bytes(y)
    if v.abs_field.length() == 0 {
        return true
    }
    let mutable r = &Int {}
    let mutable q: &Int = nil
    (q, r) = (&Int {}).quo_rem(u, v, r)
    if r.cmp(v) >= 0 {
        return false
    }
    let mutable uprime = (&Int {}).set(q)
    uprime.mul(uprime, v)
    uprime.add(uprime, r)
    return uprime.cmp(u) == 0
}

//go:linkname quo_tests math/big.quoTests
let quo_tests: [struct { x: string, y: string, q: string, r: string }] = [struct { x: string, y: string, q: string, r: string } {
    x: "476217953993950760840509444250624797097991362735329973741718102894495832294430498335824897858659711275234906400899559094370964723884706254265559534144986498357",
    y: "9353930466774385905609975137998169297361893554149986716853295022578535724979483772383667534691121982974895531435241089241440253066816724367338287092081996",
    q: "50911",
    r: "1",
}, struct { x: string, y: string, q: string, r: string } {
    x: "11510768301994997771168",
    y: "1328165573307167369775",
    q: "8",
    r: "885443715537658812968",
}]

//go:linkname test_quo math/big.TestQuo
export function test_quo(mutable t: &testing::T) {
    {
        let err = quick::check(check_quo, nil)
        if err != nil {
            t.error(err)
        }
    }
    for (i, test) in quo_tests {
        let (x, _) = (&Int {}).set_string(test.x, 10)
        let (y, _) = (&Int {}).set_string(test.y, 10)
        let (expected_q, _) = (&Int {}).set_string(test.q, 10)
        let (expected_r, _) = (&Int {}).set_string(test.r, 10)
        let mutable r = &Int {}
        let mutable q: &Int = nil
        (q, r) = (&Int {}).quo_rem(x, y, r)
        if q.cmp(expected_q) != 0 or r.cmp(expected_r) != 0 {
            t.errorf("#%d got (%s, %s) want (%s, %s)", i, q, r, expected_q, expected_r)
        }
    }
}

//go:linkname test_quo_step_d6 math/big.TestQuoStepD6
export function test_quo_step_d6(mutable t: &testing::T) {
    let u = &Int { neg_field: false, abs_field: [0, 0, 1 + (1 << (W - 1)), M ^ (1 << (W - 1))] }
    let v = &Int { neg_field: false, abs_field: [5, 2 + (1 << (W - 1)), 1 << (W - 1)] }
    let mutable r = &Int {}
    let mutable q: &Int = nil
    (q, r) = (&Int {}).quo_rem(u, v, r)
    const EXPECTED_Q64 = "18446744073709551613"
    const EXPECTED_R64 = "3138550867693340382088035895064302439801311770021610913807"
    const EXPECTED_Q32 = "4294967293"
    const EXPECTED_R32 = "39614081266355540837921718287"
    if (q.string() != EXPECTED_Q64 and q.string() != EXPECTED_Q32) or (r.string() != EXPECTED_R64 and r.string() != EXPECTED_R32) {
        t.errorf("got (%s, %s) want (%s, %s) or (%s, %s)", q, r, EXPECTED_Q64, EXPECTED_R64, EXPECTED_Q32, EXPECTED_R32)
    }
}

//go:linkname benchmark_quo_rem math/big.BenchmarkQuoRem
export function benchmark_quo_rem(mutable b: &testing::B) {
    let (x, _) = (&Int {}).set_string("153980389784927331788354528594524332344709972855165340650588877572729725338415474372475094155672066328274535240275856844648695200875763869073572078279316458648124537905600131008790701752441155668003033945258023841165089852359980273279085783159654751552359397986180318708491098942831252291841441726305535546071", 0)
    let (y, _) = (&Int {}).set_string("7746362281539803897849273317883545285945243323447099728551653406505888775727297253384154743724750941556720663282745352402758568446486952008757638690735720782793164586481245379056001310087907017524411556680030339452580238411650898523599802732790857831596547515523593979861803187084910989428312522918414417263055355460715745539358014631136245887418412633787074173796862711588221766398229333338511838891484974940633857861775630560092874987828057333663969469797013996401149696897591265769095952887917296740109742927689053276850469671231961384715398038978492733178835452859452433234470997285516534065058887757272972533841547437247509415567206632827453524027585684464869520087576386907357207827931645864812453790560013100879070175244115566800303394525802384116508985235998027327908578315965475155235939798618031870849109894283125229184144172630553554607112725169432413343763989564437170644270643461665184965150423819594083121075825", 0)
    let mutable q = &Int {}
    let r = &Int {}
    b.reset_timer()
    {
        let mutable i = 0
        while i < b.n {
            q.quo_rem(y, x, r)
            i += 1
        }
    }
}

//go:linkname test_int_divide math/big.TestIntDivide
export function test_int_divide(mutable t: &testing::T) {
    let mutable x = &Int {}
    let mutable y = &Int {}
    let mutable q = &Int {}
    let mutable r = &Int {}
    let mutable f = &Int {}
    let mutable q_got = &Int {}
    let mutable r_got = &Int {}
    let check = function(i: int64, j: int64, q_: int64, mode: RoundingMode, mode_name: string) {
        x.set_int64(i)
        y.set_int64(j)
        q.set_int64(q_)
        r.set_int64(i - j * q_)
        x.mul(x, f)
        y.mul(y, f)
        r.mul(r, f)
        (q_got, r_got) = q_got.divide(x, y, r_got, mode)
        if q_got.cmp(q) != 0 or r_got.cmp(r) != 0 {
            t.errorf("%v(%v/%v): got q = %v, r = %v; want q = %v, r = %v", mode_name, x, y, q_got, r_got, q, r)
        }
        (q_got, _) = q_got.divide(x, y, nil, mode)
        if q_got.cmp(q) != 0 {
            t.errorf("%v(%v/%v): got q = %v; want q = %v", mode_name, x, y, q_got, q)
        }
        (_, r_got) = (nil as &Int).divide(x, y, r_got, mode)
        if r_got.cmp(r) != 0 {
            t.errorf("%v(%v/%v): got r = %v; want r = %v", mode_name, x, y, r_got, r)
        }
        (nil as &Int).divide(x, y, nil, mode)
    }
    for s in ["1", "1234", "99991", "1234567890", "12345678901234567890"] {
        f.set_string(s, 10)
        const N: int64 = 10
        {
            let mutable i = -N
            while i <= N {
                {
                    let mutable j = -N
                    while j <= N {
                        if j == 0 {
                            j += 1
                            continue
                        }
                        let z = (i as float) / (j as float)
                        check(i, j, i / j, TRUNC, "trunc")
                        check(i, j, math::trunc(z) as int64, TRUNC, "trunc")
                        check(i, j, math::floor(z) as int64, FLOOR, "floor")
                        check(i, j, math::ceil(z) as int64, CEIL, "ceil")
                        check(i, j, math::round_to_even(z) as int64, ROUND, "round")
                        j += 1
                    }
                }
                i += 1
            }
        }
    }
}

//go:linkname bit_len_tests math/big.bitLenTests
let bit_len_tests: [struct { in: string, out: integer }] = [
    struct { in: string, out: integer } { in: "-1", out: 1 },
    struct { in: string, out: integer } { in: "0", out: 0 },
    struct { in: string, out: integer } { in: "1", out: 1 },
    struct { in: string, out: integer } { in: "2", out: 2 },
    struct { in: string, out: integer } { in: "4", out: 3 },
    struct { in: string, out: integer } { in: "0xabc", out: 12 },
    struct { in: string, out: integer } { in: "0x8000", out: 16 },
    struct { in: string, out: integer } { in: "0x80000000", out: 32 },
    struct { in: string, out: integer } { in: "0x800000000000", out: 48 },
    struct { in: string, out: integer } { in: "0x8000000000000000", out: 64 },
    struct { in: string, out: integer } { in: "0x80000000000000000000", out: 80 },
    struct { in: string, out: integer } { in: "-0x4000000000000000000000", out: 87 }
]

//go:linkname test_bit_len math/big.TestBitLen
export function test_bit_len(mutable t: &testing::T) {
    for (i, test) in bit_len_tests {
        let (mutable x, ok) = (&Int {}).set_string(test.in, 0)
        if not ok {
            t.errorf("#%d test input invalid: %s", i, test.in)
            continue
        }
        {
            let n = x.bit_len()
            if n != test.out {
                t.errorf("#%d got %d want %d", i, n, test.out)
            }
        }
    }
}

//go:linkname exp_tests math/big.expTests
let exp_tests: [struct { x: string, y: string, m: string, out: string }] = [struct { x: string, y: string, m: string, out: string } { x: "0", y: "0", m: "", out: "1" }, struct { x: string, y: string, m: string, out: string } { x: "1", y: "0", m: "", out: "1" }, struct { x: string, y: string, m: string, out: string } { x: "-10", y: "0", m: "", out: "1" }, struct { x: string, y: string, m: string, out: string } { x: "1234", y: "-1", m: "", out: "1" }, struct { x: string, y: string, m: string, out: string } { x: "1234", y: "-1", m: "0", out: "1" }, struct { x: string, y: string, m: string, out: string } { x: "17", y: "-100", m: "1234", out: "865" }, struct { x: string, y: string, m: string, out: string } { x: "2", y: "-100", m: "1234", out: "" }, struct { x: string, y: string, m: string, out: string } { x: "0", y: "0", m: "1", out: "0" }, struct { x: string, y: string, m: string, out: string } { x: "1", y: "0", m: "1", out: "0" }, struct { x: string, y: string, m: string, out: string } { x: "-10", y: "0", m: "1", out: "0" }, struct { x: string, y: string, m: string, out: string } { x: "1234", y: "-1", m: "1", out: "0" }, struct { x: string, y: string, m: string, out: string } { x: "5", y: "1", m: "3", out: "2" }, struct { x: string, y: string, m: string, out: string } { x: "5", y: "-7", m: "", out: "1" }, struct { x: string, y: string, m: string, out: string } { x: "-5", y: "-7", m: "", out: "1" }, struct { x: string, y: string, m: string, out: string } { x: "5", y: "0", m: "", out: "1" }, struct { x: string, y: string, m: string, out: string } { x: "-5", y: "0", m: "", out: "1" }, struct { x: string, y: string, m: string, out: string } { x: "5", y: "1", m: "", out: "5" }, struct { x: string, y: string, m: string, out: string } { x: "-5", y: "1", m: "", out: "-5" }, struct { x: string, y: string, m: string, out: string } { x: "-5", y: "1", m: "7", out: "2" }, struct { x: string, y: string, m: string, out: string } { x: "-2", y: "3", m: "2", out: "0" }, struct { x: string, y: string, m: string, out: string } { x: "5", y: "2", m: "", out: "25" }, struct { x: string, y: string, m: string, out: string } { x: "1", y: "65537", m: "2", out: "1" }, struct { x: string, y: string, m: string, out: string } {
    x: "0x8000000000000000",
    y: "2",
    m: "",
    out: "0x40000000000000000000000000000000",
}, struct { x: string, y: string, m: string, out: string } { x: "0x8000000000000000", y: "2", m: "6719", out: "4944" }, struct { x: string, y: string, m: string, out: string } { x: "0x8000000000000000", y: "3", m: "6719", out: "5447" }, struct { x: string, y: string, m: string, out: string } { x: "0x8000000000000000", y: "1000", m: "6719", out: "1603" }, struct { x: string, y: string, m: string, out: string } {
    x: "0x8000000000000000",
    y: "1000000",
    m: "6719",
    out: "3199",
}, struct { x: string, y: string, m: string, out: string } {
    x: "0x8000000000000000",
    y: "-1000000",
    m: "6719",
    out: "3663",
}, struct { x: string, y: string, m: string, out: string } {
    x: "0xffffffffffffffffffffffffffffffff",
    y: "0x12345678123456781234567812345678123456789",
    m: "0x01112222333344445555666677778889",
    out: "0x36168FA1DB3AAE6C8CE647E137F97A",
}, struct { x: string, y: string, m: string, out: string } {
    x: "2938462938472983472983659726349017249287491026512746239764525612965293865296239471239874193284792387498274256129746192347",
    y: "298472983472983471903246121093472394872319615612417471234712061",
    m: "29834729834729834729347290846729561262544958723956495615629569234729836259263598127342374289365912465901365498236492183464",
    out: "23537740700184054162508175125554701713153216681790245129157191391322321508055833908509185839069455749219131480588829346291",
}, struct { x: string, y: string, m: string, out: string } {
    x: "11001289118363089646017359372117963499250546375269047542777928006103246876688756735760905680604646624353196869572752623285140408755420374049317646428185270079555372763503115646054602867593662923894140940837479507194934267532831694565516466765025434902348314525627418515646588160955862839022051353653052947073136084780742729727874803457643848197499548297570026926927502505634297079527299004267769780768565695459945235586892627059178884998772989397505061206395455591503771677500931269477503508150175717121828518985901959919560700853226255420793148986854391552859459511723547532575574664944815966793196961286234040892865",
    y: "0xB08FFB20760FFED58FADA86DFEF71AD72AA0FA763219618FE022C197E54708BB1191C66470250FCE8879487507CEE41381CA4D932F81C2B3F1AB20B539D50DCD",
    m: "0xAC6BDB41324A9A9BF166DE5E1389582FAF72B6651987EE07FC3192943DB56050A37329CBB4A099ED8193E0757767A13DD52312AB4B03310DCD7F48A9DA04FD50E8083969EDB767B0CF6095179A163AB3661A05FBD5FAAAE82918A9962F0B93B855F97993EC975EEAA80D740ADBF4FF747359D041D5C33EA71D281E446B14773BCA97B43A23FB801676BD207A436C6481F1D2B9078717461A5B9D32E688F87748544523B524B0D57D5EA77A2775D2ECFA032CFBDBF52FB3786160279004E57AE6AF874E7303CE53299CCC041C7BC308D82A5698F3A8D0C38271AE35F8E9DBFBB694B5C803D89F7AE435DE236D525F54759B65E372FCD68EF20FA7111F9E4AFF73",
    out: "21484252197776302499639938883777710321993113097987201050501182909581359357618579566746556372589385361683610524730509041328855066514963385522570894839035884713051640171474186548713546686476761306436434146475140156284389181808675016576845833340494848283681088886584219750554408060556769486628029028720727393293111678826356480455433909233520504112074401376133077150471237549474149190242010469539006449596611576612573955754349042329130631128234637924786466585703488460540228477440853493392086251021228087076124706778899179648655221663765993962724699135217212118535057766739392069738618682722216712319320435674779146070442",
}, struct { x: string, y: string, m: string, out: string } {
    x: "-0x1BCE04427D8032319A89E5C4136456671AC620883F2C4139E57F91307C485AD2D6204F4F87A58262652DB5DBBAC72B0613E51B835E7153BEC6068F5C8D696B74DBD18FEC316AEF73985CF0475663208EB46B4F17DD9DA55367B03323E5491A70997B90C059FB34809E6EE55BCFBD5F2F52233BFE62E6AA9E4E26A1D4C2439883D14F2633D55D8AA66A1ACD5595E778AC3A280517F1157989E70C1A437B849F1877B779CC3CDDEDE2DAA6594A6C66D181A00A5F777EE60596D8773998F6E988DEAE4CCA60E4DDCF9590543C89F74F603259FCAD71660D30294FBBE6490300F78A9D63FA660DC9417B8B9DDA28BEB3977B621B988E23D4D954F322C3540541BC649ABD504C50FADFD9F0987D58A2BF689313A285E773FF02899A6EF887D1D4A0D2",
    y: "0xB08FFB20760FFED58FADA86DFEF71AD72AA0FA763219618FE022C197E54708BB1191C66470250FCE8879487507CEE41381CA4D932F81C2B3F1AB20B539D50DCD",
    m: "0xAC6BDB41324A9A9BF166DE5E1389582FAF72B6651987EE07FC3192943DB56050A37329CBB4A099ED8193E0757767A13DD52312AB4B03310DCD7F48A9DA04FD50E8083969EDB767B0CF6095179A163AB3661A05FBD5FAAAE82918A9962F0B93B855F97993EC975EEAA80D740ADBF4FF747359D041D5C33EA71D281E446B14773BCA97B43A23FB801676BD207A436C6481F1D2B9078717461A5B9D32E688F87748544523B524B0D57D5EA77A2775D2ECFA032CFBDBF52FB3786160279004E57AE6AF874E7303CE53299CCC041C7BC308D82A5698F3A8D0C38271AE35F8E9DBFBB694B5C803D89F7AE435DE236D525F54759B65E372FCD68EF20FA7111F9E4AFF73",
    out: "21484252197776302499639938883777710321993113097987201050501182909581359357618579566746556372589385361683610524730509041328855066514963385522570894839035884713051640171474186548713546686476761306436434146475140156284389181808675016576845833340494848283681088886584219750554408060556769486628029028720727393293111678826356480455433909233520504112074401376133077150471237549474149190242010469539006449596611576612573955754349042329130631128234637924786466585703488460540228477440853493392086251021228087076124706778899179648655221663765993962724699135217212118535057766739392069738618682722216712319320435674779146070442",
}, struct { x: string, y: string, m: string, out: string } {
    x: "0xffffffff00000001",
    y: "0xffffffff00000001",
    m: "0xffffffff00000001",
    out: "0",
}, struct { x: string, y: string, m: string, out: string } {
    x: "0xffffffffffffffff00000001",
    y: "0xffffffffffffffff00000001",
    m: "0xffffffffffffffff00000001",
    out: "0",
}, struct { x: string, y: string, m: string, out: string } {
    x: "0xffffffffffffffffffffffff00000001",
    y: "0xffffffffffffffffffffffff00000001",
    m: "0xffffffffffffffffffffffff00000001",
    out: "0",
}, struct { x: string, y: string, m: string, out: string } {
    x: "0xffffffffffffffffffffffffffffffff00000001",
    y: "0xffffffffffffffffffffffffffffffff00000001",
    m: "0xffffffffffffffffffffffffffffffff00000001",
    out: "0",
}, struct { x: string, y: string, m: string, out: string } {
    x: "2",
    y: "0xB08FFB20760FFED58FADA86DFEF71AD72AA0FA763219618FE022C197E54708BB1191C66470250FCE8879487507CEE41381CA4D932F81C2B3F1AB20B539D50DCD",
    m: "0xAC6BDB41324A9A9BF166DE5E1389582FAF72B6651987EE07FC3192943DB56050A37329CBB4A099ED8193E0757767A13DD52312AB4B03310DCD7F48A9DA04FD50E8083969EDB767B0CF6095179A163AB3661A05FBD5FAAAE82918A9962F0B93B855F97993EC975EEAA80D740ADBF4FF747359D041D5C33EA71D281E446B14773BCA97B43A23FB801676BD207A436C6481F1D2B9078717461A5B9D32E688F87748544523B524B0D57D5EA77A2775D2ECFA032CFBDBF52FB3786160279004E57AE6AF874E7303CE53299CCC041C7BC308D82A5698F3A8D0C38271AE35F8E9DBFBB694B5C803D89F7AE435DE236D525F54759B65E372FCD68EF20FA7111F9E4AFF73",
    out: "0x6AADD3E3E424D5B713FCAA8D8945B1E055166132038C57BBD2D51C833F0C5EA2007A2324CE514F8E8C2F008A2F36F44005A4039CB55830986F734C93DAF0EB4BAB54A6A8C7081864F44346E9BC6F0A3EB9F2C0146A00C6A05187D0C101E1F2D038CDB70CB5E9E05A2D188AB6CBB46286624D4415E7D4DBFAD3BCC6009D915C406EED38F468B940F41E6BEDC0430DD78E6F19A7DA3A27498A4181E24D738B0072D8F6ADB8C9809A5B033A09785814FD9919F6EF9F83EEA519BEC593855C4C10CBEEC582D4AE0792158823B0275E6AEC35242740468FAF3D5C60FD1E376362B6322F78B7ED0CA1C5BBCD2B49734A56C0967A1D01A100932C837B91D592CE08ABFF",
}, struct { x: string, y: string, m: string, out: string } {
    x: "2",
    y: "0xB08FFB20760FFED58FADA86DFEF71AD72AA0FA763219618FE022C197E54708BB1191C66470250FCE8879487507CEE41381CA4D932F81C2B3F1AB20B539D50DCD",
    m: "0xAC6BDB41324A9A9BF166DE5E1389582FAF72B6651987EE07FC3192943DB56050A37329CBB4A099ED8193E0757767A13DD52312AB4B03310DCD7F48A9DA04FD50E8083969EDB767B0CF6095179A163AB3661A05FBD5FAAAE82918A9962F0B93B855F97993EC975EEAA80D740ADBF4FF747359D041D5C33EA71D281E446B14773BCA97B43A23FB801676BD207A436C6481F1D2B9078717461A5B9D32E688F87748544523B524B0D57D5EA77A2775D2ECFA032CFBDBF52FB3786160279004E57AE6AF874E7303CE53299CCC041C7BC308D82A5698F3A8D0C38271AE35F8E9DBFBB694B5C803D89F7AE435DE236D525F54759B65E372FCD68EF20FA7111F9E4AFF72",
    out: "0x7858794B5897C29F4ED0B40913416AB6C48588484E6A45F2ED3E26C941D878E923575AAC434EE2750E6439A6976F9BB4D64CEDB2A53CE8D04DD48CADCDF8E46F22747C6B81C6CEA86C0D873FBF7CEF262BAAC43A522BD7F32F3CDAC52B9337C77B3DCFB3DB3EDD80476331E82F4B1DF8EFDC1220C92656DFC9197BDC1877804E28D928A2A284B8DED506CBA304435C9D0133C246C98A7D890D1DE60CBC53A024361DA83A9B8775019083D22AC6820ED7C3C68F8E801DD4EC779EE0A05C6EB682EF9840D285B838369BA7E148FA27691D524FAEAF7C6ECE2A4B99A294B9F2C241857B5B90CC8BFFCFCF18DFA7D676131D5CD3855A5A3E8EBFA0CDFADB4D198B4A",
}]

//go:linkname test_exp math/big.TestExp
export function test_exp(mutable t: &testing::T) {
    for (i, test) in exp_tests {
        let (x, ok1) = (&Int {}).set_string(test.x, 0)
        let (y, ok2) = (&Int {}).set_string(test.y, 0)
        let mutable ok3: boolean = false
        let mutable ok4: boolean = false
        let mutable out: &Int = nil
        let mutable m: &Int = nil
        if test.out.length() == 0 {
            (out, ok3) = (nil, true)
        } else {
            (out, ok3) = (&Int {}).set_string(test.out, 0)
        }
        if test.m.length() == 0 {
            (m, ok4) = (nil, true)
        } else {
            (m, ok4) = (&Int {}).set_string(test.m, 0)
        }
        if not ok1 or not ok2 or not ok3 or not ok4 {
            t.errorf("#%d: error in input", i)
            continue
        }
        let mutable z1 = (&Int {}).exp(x, y, m)
        if z1 != nil and not is_normalized(z1) {
            t.errorf("#%d: %v is not normalized", i, *z1)
        }
        if not ((z1 == nil and out == nil) or z1.cmp(out) == 0) {
            t.errorf("#%d: got %x want %x", i, z1, out)
        }
        if m == nil {
            m = &Int { abs_field: [] }
            let mutable z2 = (&Int {}).exp(x, y, m)
            if z2.cmp(z1) != 0 {
                t.errorf("#%d: got %x want %x", i, z2, z1)
            }
        }
    }
}

//go:linkname benchmark_exp math/big.BenchmarkExp
export function benchmark_exp(b: &testing::B) {
    let (x, _) = (&Int {}).set_string("11001289118363089646017359372117963499250546375269047542777928006103246876688756735760905680604646624353196869572752623285140408755420374049317646428185270079555372763503115646054602867593662923894140940837479507194934267532831694565516466765025434902348314525627418515646588160955862839022051353653052947073136084780742729727874803457643848197499548297570026926927502505634297079527299004267769780768565695459945235586892627059178884998772989397505061206395455591503771677500931269477503508150175717121828518985901959919560700853226255420793148986854391552859459511723547532575574664944815966793196961286234040892865", 0)
    let (y, _) = (&Int {}).set_string("0xAC6BDB41324A9A9BF166DE5E1389582FAF72B6651987EE07FC3192943DB56050A37329CBB4A099ED8193E0757767A13DD52312AB4B03310DCD7F48A9DA04FD50E8083969EDB767B0CF6095179A163AB3661A05FBD5FAAAE82918A9962F0B93B855F97993EC975EEAA80D740ADBF4FF747359D041D5C33EA71D281E446B14773BCA97B43A23FB801676BD207A436C6481F1D2B9078717461A5B9D32E688F87748544523B524B0D57D5EA77A2775D2ECFA032CFBDBF52FB3786160279004E57AE6AF874E7303CE53299CCC041C7BC308D82A5698F3A8D0C38271AE35F8E9DBFBB694B5C803D89F7AE435DE236D525F54759B65E372FCD68EF20FA7111F9E4AFF72", 0)
    let (n, _) = (&Int {}).set_string("0xAC6BDB41324A9A9BF166DE5E1389582FAF72B6651987EE07FC3192943DB56050A37329CBB4A099ED8193E0757767A13DD52312AB4B03310DCD7F48A9DA04FD50E8083969EDB767B0CF6095179A163AB3661A05FBD5FAAAE82918A9962F0B93B855F97993EC975EEAA80D740ADBF4FF747359D041D5C33EA71D281E446B14773BCA97B43A23FB801676BD207A436C6481F1D2B9078717461A5B9D32E688F87748544523B524B0D57D5EA77A2775D2ECFA032CFBDBF52FB3786160279004E57AE6AF874E7303CE53299CCC041C7BC308D82A5698F3A8D0C38271AE35F8E9DBFBB694B5C803D89F7AE435DE236D525F54759B65E372FCD68EF20FA7111F9E4AFF73", 0)
    let mutable out = &Int {}
    {
        let mutable i = 0
        while i < b.n {
            out.exp(x, y, n)
            i += 1
        }
    }
}

//go:linkname benchmark_exp_mont math/big.BenchmarkExpMont
export function benchmark_exp_mont(mutable b: &testing::B) {
    let (x, _) = (&Int {}).set_string("297778224889315382157302278696111964193", 0)
    let (y, _) = (&Int {}).set_string("2548977943381019743024248146923164919440527843026415174732254534318292492375775985739511369575861449426580651447974311336267954477239437734832604782764979371984246675241012538135715981292390886872929238062252506842498360562303324154310849745753254532852868768268023732398278338025070694508489163836616810661033068070127919590264734220833816416141878688318329193389865030063416339367925710474801991305827284114894677717927892032165200876093838921477120036402410731159852999623461591709308405270748511350289172153076023215", 0)
    let mods: [struct { name: string, val: string }] = [
        struct { name: string, val: string } { name: "Odd", val: "0x82828282828200FFFF28FF2B218281FF82828282828200FFFF28FF2B218281FF82828282828200FFFF28FF2B218281FF" },
        struct { name: string, val: string } { name: "Even1", val: "0x82828282828200FFFF28FF2B218281FF82828282828200FFFF28FF2B218281FF82828282828200FFFF28FF2B218281FE" },
        struct { name: string, val: string } { name: "Even2", val: "0x82828282828200FFFF28FF2B218281FF82828282828200FFFF28FF2B218281FF82828282828200FFFF28FF2B218281FC" },
        struct { name: string, val: string } { name: "Even3", val: "0x82828282828200FFFF28FF2B218281FF82828282828200FFFF28FF2B218281FF82828282828200FFFF28FF2B218281F8" },
        struct { name: string, val: string } { name: "Even4", val: "0x82828282828200FFFF28FF2B218281FF82828282828200FFFF28FF2B218281FF82828282828200FFFF28FF2B218281F0" },
        struct { name: string, val: string } { name: "Even8", val: "0x82828282828200FFFF28FF2B218281FF82828282828200FFFF28FF2B218281FF82828282828200FFFF28FF2B21828100" },
        struct { name: string, val: string } { name: "Even32", val: "0x82828282828200FFFF28FF2B218281FF82828282828200FFFF28FF2B218281FF82828282828200FFFF28FF2B00000000" },
        struct { name: string, val: string } { name: "Even64", val: "0x82828282828200FFFF28FF2B218281FF82828282828200FFFF28FF2B218281FF82828282828200FF0000000000000000" },
        struct { name: string, val: string } { name: "Even96", val: "0x82828282828200FFFF28FF2B218281FF82828282828200FFFF28FF2B218281FF82828283000000000000000000000000" },
        struct { name: string, val: string } { name: "Even128", val: "0x82828282828200FFFF28FF2B218281FF82828282828200FFFF28FF2B218281FF00000000000000000000000000000000" },
        struct { name: string, val: string } { name: "Even255", val: "0x82828282828200FFFF28FF2B218281FF8000000000000000000000000000000000000000000000000000000000000000" },
        struct { name: string, val: string } { name: "SmallEven1", val: "0x7E" },
        struct { name: string, val: string } { name: "SmallEven2", val: "0x7C" },
        struct { name: string, val: string } { name: "SmallEven3", val: "0x78" },
        struct { name: string, val: string } { name: "SmallEven4", val: "0x70" }
    ]
    for mod in mods {
        let (n, _) = (&Int {}).set_string(mod.val, 0)
        let mutable out = &Int {}
        b.run(mod.name, function(mutable b: &testing::B) {
            b.report_allocs()
            {
                let mutable i = 0
                while i < b.n {
                    out.exp(x, y, n)
                    i += 1
                }
            }
        })
    }
}

//go:linkname benchmark_exp2 math/big.BenchmarkExp2
export function benchmark_exp2(b: &testing::B) {
    let (x, _) = (&Int {}).set_string("2", 0)
    let (y, _) = (&Int {}).set_string("0xAC6BDB41324A9A9BF166DE5E1389582FAF72B6651987EE07FC3192943DB56050A37329CBB4A099ED8193E0757767A13DD52312AB4B03310DCD7F48A9DA04FD50E8083969EDB767B0CF6095179A163AB3661A05FBD5FAAAE82918A9962F0B93B855F97993EC975EEAA80D740ADBF4FF747359D041D5C33EA71D281E446B14773BCA97B43A23FB801676BD207A436C6481F1D2B9078717461A5B9D32E688F87748544523B524B0D57D5EA77A2775D2ECFA032CFBDBF52FB3786160279004E57AE6AF874E7303CE53299CCC041C7BC308D82A5698F3A8D0C38271AE35F8E9DBFBB694B5C803D89F7AE435DE236D525F54759B65E372FCD68EF20FA7111F9E4AFF72", 0)
    let (n, _) = (&Int {}).set_string("0xAC6BDB41324A9A9BF166DE5E1389582FAF72B6651987EE07FC3192943DB56050A37329CBB4A099ED8193E0757767A13DD52312AB4B03310DCD7F48A9DA04FD50E8083969EDB767B0CF6095179A163AB3661A05FBD5FAAAE82918A9962F0B93B855F97993EC975EEAA80D740ADBF4FF747359D041D5C33EA71D281E446B14773BCA97B43A23FB801676BD207A436C6481F1D2B9078717461A5B9D32E688F87748544523B524B0D57D5EA77A2775D2ECFA032CFBDBF52FB3786160279004E57AE6AF874E7303CE53299CCC041C7BC308D82A5698F3A8D0C38271AE35F8E9DBFBB694B5C803D89F7AE435DE236D525F54759B65E372FCD68EF20FA7111F9E4AFF73", 0)
    let mutable out = &Int {}
    {
        let mutable i = 0
        while i < b.n {
            out.exp(x, y, n)
            i += 1
        }
    }
}

//go:linkname check_gcd math/big.checkGcd
function check_gcd(a_bytes: [byte], b_bytes: [byte]) -> boolean {
    let mutable x = &Int {}
    let mutable y = &Int {}
    let a = (&Int {}).set_bytes(a_bytes)
    let b = (&Int {}).set_bytes(b_bytes)
    let d = (&Int {}).gcd(x, y, a, b)
    x.mul(x, a)
    y.mul(y, b)
    x.add(x, y)
    return x.cmp(d) == 0
}

//go:linkname euclid_ext_gcd math/big.euclidExtGCD
// euclid_ext_gcd is a reference implementation of Euclid's
// extended GCD algorithm for testing against optimized algorithms.
// Requirements: a, b > 0
function euclid_ext_gcd(a: &Int, b: &Int) -> (&Int, &Int, &Int) {
    let mutable a_1 = (&Int {}).set(a)
    let mutable b_1 = (&Int {}).set(b)
    let mutable ua = (&Int {}).set_int64(1)
    let mutable va = &Int {}
    let mutable ub = &Int {}
    let mutable vb = (&Int {}).set_int64(1)
    let mutable q = &Int {}
    let mutable temp = &Int {}
    let mutable r = &Int {}
    while b_1.abs_field.length() > 0 {
        (q, r) = q.quo_rem(a_1, b_1, r)
        (a_1, b_1, r) = (b_1, r, a_1)
        temp.set(ub)
        ub.mul(ub, q)
        ub.sub(ua, ub)
        ua.set(temp)
        temp.set(vb)
        vb.mul(vb, q)
        vb.sub(va, vb)
        va.set(temp)
    }
    return (a_1, ua, va)
}

//go:linkname check_lehmer_gcd math/big.checkLehmerGcd
function check_lehmer_gcd(a_bytes: [byte], b_bytes: [byte]) -> boolean {
    let mutable a = (&Int {}).set_bytes(a_bytes)
    let mutable b = (&Int {}).set_bytes(b_bytes)
    if a.sign() <= 0 or b.sign() <= 0 {
        return true
    }
    let mutable d = (&Int {}).lehmer_gcd(nil, nil, a, b)
    let (d0, _, _) = euclid_ext_gcd(a, b)
    return d.cmp(d0) == 0
}

//go:linkname check_lehmer_ext_gcd math/big.checkLehmerExtGcd
function check_lehmer_ext_gcd(a_bytes: [byte], b_bytes: [byte]) -> boolean {
    let mutable a = (&Int {}).set_bytes(a_bytes)
    let mutable b = (&Int {}).set_bytes(b_bytes)
    let mutable x = &Int {}
    let mutable y = &Int {}
    if a.sign() <= 0 or b.sign() <= 0 {
        return true
    }
    let mutable d = (&Int {}).lehmer_gcd(x, y, a, b)
    let (d0, x0, y0) = euclid_ext_gcd(a, b)
    return d.cmp(d0) == 0 and x.cmp(x0) == 0 and y.cmp(y0) == 0
}

//go:linkname gcd_tests math/big.gcdTests
let gcd_tests: [struct { d: string, x: string, y: string, a: string, b: string }] = [struct { d: string, x: string, y: string, a: string, b: string } { d: "0", x: "0", y: "0", a: "0", b: "0" }, struct { d: string, x: string, y: string, a: string, b: string } { d: "7", x: "0", y: "1", a: "0", b: "7" }, struct { d: string, x: string, y: string, a: string, b: string } { d: "7", x: "0", y: "-1", a: "0", b: "-7" }, struct { d: string, x: string, y: string, a: string, b: string } { d: "11", x: "1", y: "0", a: "11", b: "0" }, struct { d: string, x: string, y: string, a: string, b: string } { d: "7", x: "-1", y: "-2", a: "-77", b: "35" }, struct { d: string, x: string, y: string, a: string, b: string } { d: "935", x: "-3", y: "8", a: "64515", b: "24310" }, struct { d: string, x: string, y: string, a: string, b: string } { d: "935", x: "-3", y: "-8", a: "64515", b: "-24310" }, struct { d: string, x: string, y: string, a: string, b: string } { d: "935", x: "3", y: "-8", a: "-64515", b: "-24310" }, struct { d: string, x: string, y: string, a: string, b: string } { d: "1", x: "-9", y: "47", a: "120", b: "23" }, struct { d: string, x: string, y: string, a: string, b: string } { d: "7", x: "1", y: "-2", a: "77", b: "35" }, struct { d: string, x: string, y: string, a: string, b: string } { d: "935", x: "-3", y: "8", a: "64515", b: "24310" }, struct { d: string, x: string, y: string, a: string, b: string } {
    d: "935000000000000000",
    x: "-3",
    y: "8",
    a: "64515000000000000000",
    b: "24310000000000000000",
}, struct { d: string, x: string, y: string, a: string, b: string } {
    d: "1",
    x: "-221",
    y: "22059940471369027483332068679400581064239780177629666810348940098015901108344",
    a: "98920366548084643601728869055592650835572950932266967461790948584315647051443",
    b: "991",
}]

//go:linkname test_gcd_inner math/big.testGcd
function test_gcd_inner(mutable t: &testing::T, d: &Int, x: &Int, y: &Int, a: &Int, b: &Int) {
    let mutable x_1: &Int = nil
    if x != nil {
        x_1 = &Int {}
    }
    let mutable y_1: &Int = nil
    if y != nil {
        y_1 = &Int {}
    }
    let mutable d_1 = (&Int {}).gcd(x_1, y_1, a, b)
    if d_1.cmp(d) != 0 {
        t.errorf("GCD(%s, %s, %s, %s): got d = %s, want %s", x, y, a, b, d_1, d)
    }
    if x != nil and x_1.cmp(x) != 0 {
        t.errorf("GCD(%s, %s, %s, %s): got x = %s, want %s", x, y, a, b, x_1, x)
    }
    if y != nil and y_1.cmp(y) != 0 {
        t.errorf("GCD(%s, %s, %s, %s): got y = %s, want %s", x, y, a, b, y_1, y)
    }
    let mutable a2 = (&Int {}).set(a)
    let mutable b2 = (&Int {}).set(b)
    a2.gcd(x_1, y_1, a2, b2)
    if a2.cmp(d) != 0 {
        t.errorf("aliased z = a GCD(%s, %s, %s, %s): got d = %s, want %s", x, y, a, b, a2, d)
    }
    if x != nil and x_1.cmp(x) != 0 {
        t.errorf("aliased z = a GCD(%s, %s, %s, %s): got x = %s, want %s", x, y, a, b, x_1, x)
    }
    if y != nil and y_1.cmp(y) != 0 {
        t.errorf("aliased z = a GCD(%s, %s, %s, %s): got y = %s, want %s", x, y, a, b, y_1, y)
    }
    a2 = (&Int {}).set(a)
    b2 = (&Int {}).set(b)
    b2.gcd(x_1, y_1, a2, b2)
    if b2.cmp(d) != 0 {
        t.errorf("aliased z = b GCD(%s, %s, %s, %s): got d = %s, want %s", x, y, a, b, b2, d)
    }
    if x != nil and x_1.cmp(x) != 0 {
        t.errorf("aliased z = b GCD(%s, %s, %s, %s): got x = %s, want %s", x, y, a, b, x_1, x)
    }
    if y != nil and y_1.cmp(y) != 0 {
        t.errorf("aliased z = b GCD(%s, %s, %s, %s): got y = %s, want %s", x, y, a, b, y_1, y)
    }
    a2 = (&Int {}).set(a)
    b2 = (&Int {}).set(b)
    d_1 = (&Int {}).gcd(a2, b2, a2, b2)
    if d_1.cmp(d) != 0 {
        t.errorf("aliased x = a, y = b GCD(%s, %s, %s, %s): got d = %s, want %s", x, y, a, b, d_1, d)
    }
    if x != nil and a2.cmp(x) != 0 {
        t.errorf("aliased x = a, y = b GCD(%s, %s, %s, %s): got x = %s, want %s", x, y, a, b, a2, x)
    }
    if y != nil and b2.cmp(y) != 0 {
        t.errorf("aliased x = a, y = b GCD(%s, %s, %s, %s): got y = %s, want %s", x, y, a, b, b2, y)
    }
    a2 = (&Int {}).set(a)
    b2 = (&Int {}).set(b)
    d_1 = (&Int {}).gcd(b2, a2, a2, b2)
    if d_1.cmp(d) != 0 {
        t.errorf("aliased x = b, y = a GCD(%s, %s, %s, %s): got d = %s, want %s", x, y, a, b, d_1, d)
    }
    if x != nil and b2.cmp(x) != 0 {
        t.errorf("aliased x = b, y = a GCD(%s, %s, %s, %s): got x = %s, want %s", x, y, a, b, b2, x)
    }
    if y != nil and a2.cmp(y) != 0 {
        t.errorf("aliased x = b, y = a GCD(%s, %s, %s, %s): got y = %s, want %s", x, y, a, b, a2, y)
    }
}

//go:linkname test_gcd math/big.TestGcd
export function test_gcd(mutable t: &testing::T) {
    for test in gcd_tests {
        let (d, _) = (&Int {}).set_string(test.d, 0)
        let (x, _) = (&Int {}).set_string(test.x, 0)
        let (y, _) = (&Int {}).set_string(test.y, 0)
        let (a, _) = (&Int {}).set_string(test.a, 0)
        let (b, _) = (&Int {}).set_string(test.b, 0)
        test_gcd_inner(t, d, nil, nil, a, b)
        test_gcd_inner(t, d, x, nil, a, b)
        test_gcd_inner(t, d, nil, y, a, b)
        test_gcd_inner(t, d, x, y, a, b)
    }
    {
        let err = quick::check(check_gcd, nil)
        if err != nil {
            t.error(err)
        }
    }
    {
        let err = quick::check(check_lehmer_gcd, nil)
        if err != nil {
            t.error(err)
        }
    }
    {
        let err = quick::check(check_lehmer_ext_gcd, nil)
        if err != nil {
            t.error(err)
        }
    }
}

struct IntShiftTest {
    in: string,
    shift: uint,
    out: string,
}

//go:linkname rsh_tests math/big.rshTests
let rsh_tests: [IntShiftTest] = [
    IntShiftTest { in: "0", shift: 0, out: "0" },
    IntShiftTest { in: "-0", shift: 0, out: "0" },
    IntShiftTest { in: "0", shift: 1, out: "0" }, IntShiftTest { in: "0", shift: 2, out: "0" },
    IntShiftTest { in: "1", shift: 0, out: "1" }, IntShiftTest { in: "1", shift: 1, out: "0" },
    IntShiftTest { in: "1", shift: 2, out: "0" }, IntShiftTest { in: "2", shift: 0, out: "2" },
    IntShiftTest { in: "2", shift: 1, out: "1" },
    IntShiftTest { in: "-1", shift: 0, out: "-1" },
    IntShiftTest { in: "-1", shift: 1, out: "-1" },
    IntShiftTest { in: "-1", shift: 10, out: "-1" },
    IntShiftTest { in: "-100", shift: 2, out: "-25" },
    IntShiftTest { in: "-100", shift: 3, out: "-13" },
    IntShiftTest { in: "-100", shift: 100, out: "-1" },
    IntShiftTest { in: "4294967296", shift: 0, out: "4294967296" },
    IntShiftTest { in: "4294967296", shift: 1, out: "2147483648" },
    IntShiftTest { in: "4294967296", shift: 2, out: "1073741824" },
    IntShiftTest { in: "18446744073709551616", shift: 0, out: "18446744073709551616" },
    IntShiftTest { in: "18446744073709551616", shift: 1, out: "9223372036854775808" },
    IntShiftTest { in: "18446744073709551616", shift: 2, out: "4611686018427387904" },
    IntShiftTest { in: "18446744073709551616", shift: 64, out: "1" },
    IntShiftTest { in: "340282366920938463463374607431768211456", shift: 64, out: "18446744073709551616" },
    IntShiftTest { in: "340282366920938463463374607431768211456", shift: 128, out: "1" }
]

//go:linkname test_rsh math/big.TestRsh
export function test_rsh(mutable t: &testing::T) {
    for (i, test) in rsh_tests {
        let (in, _) = (&Int {}).set_string(test.in, 10)
        let (expected, _) = (&Int {}).set_string(test.out, 10)
        let mutable out = (&Int {}).rsh(in, test.shift)
        if not is_normalized(out) {
            t.errorf("#%d: %v is not normalized", i, *out)
        }
        if out.cmp(expected) != 0 {
            t.errorf("#%d: got %s want %s", i, out, expected)
        }
    }
}

//go:linkname test_rsh_self math/big.TestRshSelf
export function test_rsh_self(mutable t: &testing::T) {
    for (i, test) in rsh_tests {
        let (mutable z, _) = (&Int {}).set_string(test.in, 10)
        let (expected, _) = (&Int {}).set_string(test.out, 10)
        z.rsh(z, test.shift)
        if not is_normalized(z) {
            t.errorf("#%d: %v is not normalized", i, *z)
        }
        if z.cmp(expected) != 0 {
            t.errorf("#%d: got %s want %s", i, z, expected)
        }
    }
}

//go:linkname lsh_tests math/big.lshTests
let lsh_tests: [IntShiftTest] = [
    IntShiftTest { in: "0", shift: 0, out: "0" }, IntShiftTest { in: "0", shift: 1, out: "0" },
    IntShiftTest { in: "0", shift: 2, out: "0" }, IntShiftTest { in: "1", shift: 0, out: "1" },
    IntShiftTest { in: "1", shift: 1, out: "2" }, IntShiftTest { in: "1", shift: 2, out: "4" },
    IntShiftTest { in: "2", shift: 0, out: "2" }, IntShiftTest { in: "2", shift: 1, out: "4" },
    IntShiftTest { in: "2", shift: 2, out: "8" },
    IntShiftTest { in: "-87", shift: 1, out: "-174" },
    IntShiftTest { in: "4294967296", shift: 0, out: "4294967296" },
    IntShiftTest { in: "4294967296", shift: 1, out: "8589934592" },
    IntShiftTest { in: "4294967296", shift: 2, out: "17179869184" },
    IntShiftTest { in: "18446744073709551616", shift: 0, out: "18446744073709551616" },
    IntShiftTest { in: "9223372036854775808", shift: 1, out: "18446744073709551616" },
    IntShiftTest { in: "4611686018427387904", shift: 2, out: "18446744073709551616" },
    IntShiftTest { in: "1", shift: 64, out: "18446744073709551616" },
    IntShiftTest { in: "18446744073709551616", shift: 64, out: "340282366920938463463374607431768211456" },
    IntShiftTest { in: "1", shift: 128, out: "340282366920938463463374607431768211456" }
]

//go:linkname test_lsh math/big.TestLsh
export function test_lsh(mutable t: &testing::T) {
    for (i, test) in lsh_tests {
        let (in, _) = (&Int {}).set_string(test.in, 10)
        let (expected, _) = (&Int {}).set_string(test.out, 10)
        let mutable out = (&Int {}).lsh(in, test.shift)
        if not is_normalized(out) {
            t.errorf("#%d: %v is not normalized", i, *out)
        }
        if out.cmp(expected) != 0 {
            t.errorf("#%d: got %s want %s", i, out, expected)
        }
    }
}

//go:linkname test_lsh_self math/big.TestLshSelf
export function test_lsh_self(mutable t: &testing::T) {
    for (i, test) in lsh_tests {
        let (mutable z, _) = (&Int {}).set_string(test.in, 10)
        let (expected, _) = (&Int {}).set_string(test.out, 10)
        z.lsh(z, test.shift)
        if not is_normalized(z) {
            t.errorf("#%d: %v is not normalized", i, *z)
        }
        if z.cmp(expected) != 0 {
            t.errorf("#%d: got %s want %s", i, z, expected)
        }
    }
}

//go:linkname test_lsh_rsh math/big.TestLshRsh
export function test_lsh_rsh(mutable t: &testing::T) {
    for (i, test) in rsh_tests {
        let (mutable in, _) = (&Int {}).set_string(test.in, 10)
        let mutable out = (&Int {}).lsh(in, test.shift)
        out = out.rsh(out, test.shift)
        if not is_normalized(out) {
            t.errorf("#%d: %v is not normalized", i, *out)
        }
        if in.cmp(out) != 0 {
            t.errorf("#%d: got %s want %s", i, out, in)
        }
    }
    for (i, test) in lsh_tests {
        let (mutable in, _) = (&Int {}).set_string(test.in, 10)
        let mutable out = (&Int {}).lsh(in, test.shift)
        out.rsh(out, test.shift)
        if not is_normalized(out) {
            t.errorf("#%d: %v is not normalized", i, *out)
        }
        if in.cmp(out) != 0 {
            t.errorf("#%d: got %s want %s", i, out, in)
        }
    }
}

//go:linkname cmp_abs_tests math/big.cmpAbsTests
// Entries must be sorted by value in ascending order.
let cmp_abs_tests = [
    "0", "1", "2", "10", "10000000", "2783678367462374683678456387645876387564783686583485",
    "2783678367462374683678456387645876387564783686583486",
    "32957394867987420967976567076075976570670947609750670956097509670576075067076027578341538"
]

//go:linkname test_cmp_abs math/big.TestCmpAbs
export function test_cmp_abs(mutable t: &testing::T) {
    let mutable values = ([&Int])::with_length(cmp_abs_tests.length())
    let mutable prev: &Int = nil
    for (i, s) in cmp_abs_tests {
        let (x, ok) = (&Int {}).set_string(s, 0)
        if not ok {
            t.fatalf("SetString(%s, 0) failed", s)
        }
        if prev != nil and prev.cmp(x) >= 0 {
            t.fatal("cmpAbsTests entries not sorted in ascending order")
        }
        values[i] = x
        prev = x
    }
    for (i, x) in values {
        for (j, y) in values {
            {
                let mutable k = 0
                while k < 4 {
                    let mutable a = Int {}
                    let mutable b = Int {}
                    a.set(x)
                    b.set(y)
                    if k & 1 != 0 {
                        a.neg(&a)
                    }
                    if k & 2 != 0 {
                        b.neg(&b)
                    }
                    let got = a.cmp_abs(&b)
                    let mutable want = 0
                    when {
                        i > j => {
                            want = 1
                        }
                        i < j => {
                            want = -1
                        }
                    }
                    if got != want {
                        t.errorf("absCmp |%s|, |%s|: got %d; want %d", &a, &b, got, want)
                    }
                    k += 1
                }
            }
        }
    }
}

//go:linkname test_int_cmp_self math/big.TestIntCmpSelf
export function test_int_cmp_self(mutable t: &testing::T) {
    for s in cmp_abs_tests {
        let (mutable x, ok) = (&Int {}).set_string(s, 0)
        if not ok {
            t.fatalf("SetString(%s, 0) failed", s)
        }
        let got = x.cmp(x)
        let want = 0
        if got != want {
            t.errorf("x = %s: x.Cmp(x): got %d; want %d", x, got, want)
        }
    }
}

//go:linkname int64_tests math/big.int64Tests
let int64_tests = [
    "0", "1", "-1", "4294967295", "-4294967295", "4294967296", "-4294967296",
    "9223372036854775807", "-9223372036854775807", "-9223372036854775808",
    "0x8000000000000000", "-0x8000000000000001", "38579843757496759476987459679745",
    "-38579843757496759476987459679745"
]

//go:linkname test_int64 math/big.TestInt64
export function test_int64(mutable t: &testing::T) {
    for s in int64_tests {
        let mutable x = Int {}
        let (_, ok) = x.set_string(s, 0)
        if not ok {
            t.errorf("SetString(%s, 0) failed", s)
            continue
        }
        let (want, err) = strconv::parse_int(s, 0, 64)
        if err != nil {
            if (assert_as<&strconv::NumError>(err)).err == strconv::err_range {
                if x.is_int64() {
                    t.errorf("IsInt64(%s) succeeded unexpectedly", s)
                }
            } else {
                t.errorf("ParseInt(%s) failed", s)
            }
            continue
        }
        if not x.is_int64() {
            t.errorf("IsInt64(%s) failed unexpectedly", s)
        }
        let got = x.int64()
        if got != want {
            t.errorf("Int64(%s) = %d; want %d", s, got, want)
        }
    }
}

//go:linkname uint64_tests math/big.uint64Tests
let uint64_tests = [
    "0", "1", "4294967295", "4294967296", "8589934591", "8589934592", "9223372036854775807",
    "9223372036854775808", "0x08000000000000000", "0x10000000000000000",
    "-0x08000000000000000", "-1"
]

//go:linkname test_uint64 math/big.TestUint64
export function test_uint64(mutable t: &testing::T) {
    for s in uint64_tests {
        let mutable x = Int {}
        let (_, ok) = x.set_string(s, 0)
        if not ok {
            t.errorf("SetString(%s, 0) failed", s)
            continue
        }
        let (want, err) = strconv::parse_uint(s, 0, 64)
        if err != nil {
            if s[0] == '-' or (assert_as<&strconv::NumError>(err)).err == strconv::err_range {
                if x.is_uint64() {
                    t.errorf("IsUint64(%s) succeeded unexpectedly", s)
                }
            } else {
                t.errorf("ParseUint(%s) failed", s)
            }
            continue
        }
        if not x.is_uint64() {
            t.errorf("IsUint64(%s) failed unexpectedly", s)
        }
        let got = x.uint64()
        if got != want {
            t.errorf("Uint64(%s) = %d; want %d", s, got, want)
        }
    }
}

//go:linkname bitwise_tests math/big.bitwiseTests
let bitwise_tests: [struct { x: string, y: string, and: string, or: string, xor: string, and_not: string }] = [struct { x: string, y: string, and: string, or: string, xor: string, and_not: string } {
    x: "0x00",
    y: "0x00",
    and: "0x00",
    or: "0x00",
    xor: "0x00",
    and_not: "0x00",
}, struct { x: string, y: string, and: string, or: string, xor: string, and_not: string } {
    x: "0x00",
    y: "0x01",
    and: "0x00",
    or: "0x01",
    xor: "0x01",
    and_not: "0x00",
}, struct { x: string, y: string, and: string, or: string, xor: string, and_not: string } {
    x: "0x01",
    y: "0x00",
    and: "0x00",
    or: "0x01",
    xor: "0x01",
    and_not: "0x01",
}, struct { x: string, y: string, and: string, or: string, xor: string, and_not: string } {
    x: "-0x01",
    y: "0x00",
    and: "0x00",
    or: "-0x01",
    xor: "-0x01",
    and_not: "-0x01",
}, struct { x: string, y: string, and: string, or: string, xor: string, and_not: string } {
    x: "-0xaf",
    y: "-0x50",
    and: "-0xf0",
    or: "-0x0f",
    xor: "0xe1",
    and_not: "0x41",
}, struct { x: string, y: string, and: string, or: string, xor: string, and_not: string } {
    x: "0x00",
    y: "-0x01",
    and: "0x00",
    or: "-0x01",
    xor: "-0x01",
    and_not: "0x00",
}, struct { x: string, y: string, and: string, or: string, xor: string, and_not: string } {
    x: "0x01",
    y: "0x01",
    and: "0x01",
    or: "0x01",
    xor: "0x00",
    and_not: "0x00",
}, struct { x: string, y: string, and: string, or: string, xor: string, and_not: string } {
    x: "-0x01",
    y: "-0x01",
    and: "-0x01",
    or: "-0x01",
    xor: "0x00",
    and_not: "0x00",
}, struct { x: string, y: string, and: string, or: string, xor: string, and_not: string } {
    x: "0x07",
    y: "0x08",
    and: "0x00",
    or: "0x0f",
    xor: "0x0f",
    and_not: "0x07",
}, struct { x: string, y: string, and: string, or: string, xor: string, and_not: string } {
    x: "0x05",
    y: "0x0f",
    and: "0x05",
    or: "0x0f",
    xor: "0x0a",
    and_not: "0x00",
}, struct { x: string, y: string, and: string, or: string, xor: string, and_not: string } {
    x: "0xff",
    y: "-0x0a",
    and: "0xf6",
    or: "-0x01",
    xor: "-0xf7",
    and_not: "0x09",
}, struct { x: string, y: string, and: string, or: string, xor: string, and_not: string } {
    x: "0x013ff6",
    y: "0x9a4e",
    and: "0x1a46",
    or: "0x01bffe",
    xor: "0x01a5b8",
    and_not: "0x0125b0",
}, struct { x: string, y: string, and: string, or: string, xor: string, and_not: string } {
    x: "-0x013ff6",
    y: "0x9a4e",
    and: "0x800a",
    or: "-0x0125b2",
    xor: "-0x01a5bc",
    and_not: "-0x01c000",
}, struct { x: string, y: string, and: string, or: string, xor: string, and_not: string } {
    x: "-0x013ff6",
    y: "-0x9a4e",
    and: "-0x01bffe",
    or: "-0x1a46",
    xor: "0x01a5b8",
    and_not: "0x8008",
}, struct { x: string, y: string, and: string, or: string, xor: string, and_not: string } {
    x: "0x1000009dc6e3d9822cba04129bcbe3401",
    y: "0xb9bd7d543685789d57cb918e833af352559021483cdb05cc21fd",
    and: "0x1000001186210100001000009048c2001",
    or: "0xb9bd7d543685789d57cb918e8bfeff7fddb2ebe87dfbbdfe35fd",
    xor: "0xb9bd7d543685789d57ca918e8ae69d6fcdb2eae87df2b97215fc",
    and_not: "0x8c40c2d8822caa04120b8321400",
}, struct { x: string, y: string, and: string, or: string, xor: string, and_not: string } {
    x: "0x1000009dc6e3d9822cba04129bcbe3401",
    y: "-0xb9bd7d543685789d57cb918e833af352559021483cdb05cc21fd",
    and: "0x8c40c2d8822caa04120b8321401",
    or: "-0xb9bd7d543685789d57ca918e82229142459020483cd2014001fd",
    xor: "-0xb9bd7d543685789d57ca918e8ae69d6fcdb2eae87df2b97215fe",
    and_not: "0x1000001186210100001000009048c2000",
}, struct { x: string, y: string, and: string, or: string, xor: string, and_not: string } {
    x: "-0x1000009dc6e3d9822cba04129bcbe3401",
    y: "-0xb9bd7d543685789d57cb918e833af352559021483cdb05cc21fd",
    and: "-0xb9bd7d543685789d57cb918e8bfeff7fddb2ebe87dfbbdfe35fd",
    or: "-0x1000001186210100001000009048c2001",
    xor: "0xb9bd7d543685789d57ca918e8ae69d6fcdb2eae87df2b97215fc",
    and_not: "0xb9bd7d543685789d57ca918e82229142459020483cd2014001fc",
}]

type BitFun = (&Int, &Int, &Int) -> &Int

//go:linkname test_bit_fun math/big.testBitFun
function test_bit_fun(mutable t: &testing::T, msg: string, f: BitFun, x: &Int, y: &Int, exp: string) {
    let mutable expected = &Int {}
    expected.set_string(exp, 0)
    let mutable out = f(&Int {}, x, y)
    if out.cmp(expected) != 0 {
        t.errorf("%s: got %s want %s", msg, out, expected)
    }
}

//go:linkname test_bit_fun_self math/big.testBitFunSelf
function test_bit_fun_self(mutable t: &testing::T, msg: string, f: BitFun, x: &Int, y: &Int, exp: string) {
    let mutable self = &Int {}
    self.set(x)
    let mutable expected = &Int {}
    expected.set_string(exp, 0)
    self = f(self, self, y)
    if self.cmp(expected) != 0 {
        t.errorf("%s: got %s want %s", msg, self, expected)
    }
}

//go:linkname alt_bit math/big.altBit
function alt_bit(x: &Int, i: integer) -> uint {
    let mutable z = (&Int {}).rsh(x, i as uint)
    z = z.and(z, new_int(1))
    if z.cmp(&Int {}) != 0 {
        return 1
    }
    return 0
}

//go:linkname alt_set_bit math/big.altSetBit
function alt_set_bit(mutable z: &Int, x: &Int, i: integer, b: uint) -> &Int {
    let mutable one = new_int(1)
    let m = one.lsh(one, i as uint)
    when b is {
        1 => {
            return z.or(x, m)
        }
        0 => {
            return z.and_not(x, m)
        }
    }
    panic("set bit is not 0 or 1")
}

//go:linkname test_bitset math/big.testBitset
function test_bitset(mutable t: &testing::T, mutable x: &Int) {
    let n = x.bit_len()
    let mutable z = (&Int {}).set(x)
    let z1 = (&Int {}).set(x)
    {
        let mutable i = 0
        while i < n + 10 {
            let old = z.bit(i)
            let old1 = alt_bit(z1, i)
            if old != old1 {
                t.errorf("bitset: inconsistent value for Bit(%s, %d), got %v want %v", z1, i, old, old1)
            }
            let mutable z = (&Int {}).set_bit(z, i, 1)
            let z1 = alt_set_bit(&Int {}, z1, i, 1)
            if z.bit(i) == 0 {
                t.errorf("bitset: bit %d of %s got 0 want 1", i, x)
            }
            if z.cmp(z1) != 0 {
                t.errorf("bitset: inconsistent value after SetBit 1, got %s want %s", z, z1)
            }
            z.set_bit(z, i, 0)
            alt_set_bit(z1, z1, i, 0)
            if z.bit(i) != 0 {
                t.errorf("bitset: bit %d of %s got 1 want 0", i, x)
            }
            if z.cmp(z1) != 0 {
                t.errorf("bitset: inconsistent value after SetBit 0, got %s want %s", z, z1)
            }
            alt_set_bit(z1, z1, i, old)
            z.set_bit(z, i, old)
            if z.cmp(z1) != 0 {
                t.errorf("bitset: inconsistent value after SetBit old, got %s want %s", z, z1)
            }
            i += 1
        }
    }
    if z.cmp(x) != 0 {
        t.errorf("bitset: got %s want %s", z, x)
    }
}

//go:linkname bitset_tests math/big.bitsetTests
let bitset_tests: [struct { x: string, i: integer, b: uint }] = [
    struct { x: string, i: integer, b: uint } { x: "0", i: 0, b: 0 },
    struct { x: string, i: integer, b: uint } { x: "0", i: 200, b: 0 },
    struct { x: string, i: integer, b: uint } { x: "1", i: 0, b: 1 },
    struct { x: string, i: integer, b: uint } { x: "1", i: 1, b: 0 },
    struct { x: string, i: integer, b: uint } { x: "-1", i: 0, b: 1 },
    struct { x: string, i: integer, b: uint } { x: "-1", i: 200, b: 1 },
    struct { x: string, i: integer, b: uint } { x: "0x2000000000000000000000000000", i: 108, b: 0 },
    struct { x: string, i: integer, b: uint } { x: "0x2000000000000000000000000000", i: 109, b: 1 },
    struct { x: string, i: integer, b: uint } { x: "0x2000000000000000000000000000", i: 110, b: 0 },
    struct { x: string, i: integer, b: uint } { x: "-0x2000000000000000000000000001", i: 108, b: 1 },
    struct { x: string, i: integer, b: uint } { x: "-0x2000000000000000000000000001", i: 109, b: 0 },
    struct { x: string, i: integer, b: uint } { x: "-0x2000000000000000000000000001", i: 110, b: 1 }
]

//go:linkname test_bit_set math/big.TestBitSet
export function test_bit_set(mutable t: &testing::T) {
    for test in bitwise_tests {
        let mutable x = &Int {}
        x.set_string(test.x, 0)
        test_bitset(t, x)
        x = &Int {}
        x.set_string(test.y, 0)
        test_bitset(t, x)
    }
    for (i, test) in bitset_tests {
        let mutable x = &Int {}
        x.set_string(test.x, 0)
        let b = x.bit(test.i)
        if b != test.b {
            t.errorf("#%d got %v want %v", i, b, test.b)
        }
    }
    let mutable z = new_int(1)
    z.set_bit(new_int(0), 2, 1)
    if z.cmp(new_int(4)) != 0 {
        t.errorf("destination leaked into result; got %s want 4", z)
    }
}

//go:linkname tzb_tests math/big.tzbTests
let tzb_tests: [struct { in: string, out: uint }] = [
    struct { in: string, out: uint } { in: "0", out: 0 },
    struct { in: string, out: uint } { in: "1", out: 0 },
    struct { in: string, out: uint } { in: "-1", out: 0 },
    struct { in: string, out: uint } { in: "4", out: 2 },
    struct { in: string, out: uint } { in: "-8", out: 3 },
    struct { in: string, out: uint } { in: "0x4000000000000000000", out: 74 },
    struct { in: string, out: uint } { in: "-0x8000000000000000000", out: 75 }
]

//go:linkname test_trailing_zero_bits math/big.TestTrailingZeroBits
export function test_trailing_zero_bits(mutable t: &testing::T) {
    for (i, test) in tzb_tests {
        let (mutable in, _) = (&Int {}).set_string(test.in, 0)
        let want = test.out
        let got = in.trailing_zero_bits()
        if got != want {
            t.errorf("#%d: got %v want %v", i, got, want)
        }
    }
}

//go:linkname benchmark_bitset math/big.BenchmarkBitset
export function benchmark_bitset(mutable b: &testing::B) {
    let mutable z = &Int {}
    z.set_bit(z, 512, 1)
    b.reset_timer()
    {
        let mutable i = b.n - 1
        while i >= 0 {
            z.set_bit(z, i & 512, 1)
            i -= 1
        }
    }
}

//go:linkname benchmark_bitset_neg math/big.BenchmarkBitsetNeg
export function benchmark_bitset_neg(mutable b: &testing::B) {
    let mutable z = new_int(-1)
    z.set_bit(z, 512, 0)
    b.reset_timer()
    {
        let mutable i = b.n - 1
        while i >= 0 {
            z.set_bit(z, i & 512, 0)
            i -= 1
        }
    }
}

//go:linkname benchmark_bitset_orig math/big.BenchmarkBitsetOrig
export function benchmark_bitset_orig(mutable b: &testing::B) {
    let z = &Int {}
    alt_set_bit(z, z, 512, 1)
    b.reset_timer()
    {
        let mutable i = b.n - 1
        while i >= 0 {
            alt_set_bit(z, z, i & 512, 1)
            i -= 1
        }
    }
}

//go:linkname benchmark_bitset_neg_orig math/big.BenchmarkBitsetNegOrig
export function benchmark_bitset_neg_orig(mutable b: &testing::B) {
    let z = new_int(-1)
    alt_set_bit(z, z, 512, 0)
    b.reset_timer()
    {
        let mutable i = b.n - 1
        while i >= 0 {
            alt_set_bit(z, z, i & 512, 0)
            i -= 1
        }
    }
}

// tri generates the trinomial 2**(n*2) - 2**n - 1, which is always 3 mod 4 and
// 7 mod 8, so that 2 is always a quadratic residue.
function tri(n: uint) -> &Int {
    let mutable x = new_int(1)
    x.lsh(x, n)
    let mutable x2 = (&Int {}).lsh(x, n)
    x2.sub(x2, x)
    x2.sub(x2, int_one)
    return x2
}

//go:linkname benchmark_mod_sqrt225_tonelli math/big.BenchmarkModSqrt225_Tonelli
export function benchmark_mod_sqrt225_tonelli(b: &testing::B) {
    let p = tri(225)
    let mutable x = new_int(2)
    {
        let mutable i = 0
        while i < b.n {
            x.set_uint64(2)
            x.mod_sqrt_tonelli_shanks(x, p)
            i += 1
        }
    }
}

//go:linkname benchmark_mod_sqrt225_3_mod4 math/big.BenchmarkModSqrt225_3Mod4
export function benchmark_mod_sqrt225_3_mod4(b: &testing::B) {
    let p = tri(225)
    let mutable x = (&Int {}).set_uint64(2)
    {
        let mutable i = 0
        while i < b.n {
            x.set_uint64(2)
            x.mod_sqrt3_mod4_prime(x, p)
            i += 1
        }
    }
}

//go:linkname benchmark_mod_sqrt231_tonelli math/big.BenchmarkModSqrt231_Tonelli
export function benchmark_mod_sqrt231_tonelli(b: &testing::B) {
    let mutable p = tri(231)
    p.sub(p, int_one)
    p.sub(p, int_one)
    let mutable x = (&Int {}).set_uint64(7)
    {
        let mutable i = 0
        while i < b.n {
            x.set_uint64(7)
            x.mod_sqrt_tonelli_shanks(x, p)
            i += 1
        }
    }
}

//go:linkname benchmark_mod_sqrt231_5_mod8 math/big.BenchmarkModSqrt231_5Mod8
export function benchmark_mod_sqrt231_5_mod8(b: &testing::B) {
    let mutable p = tri(231)
    p.sub(p, int_one)
    p.sub(p, int_one)
    let mutable x = (&Int {}).set_uint64(7)
    {
        let mutable i = 0
        while i < b.n {
            x.set_uint64(7)
            x.mod_sqrt5_mod8_prime(x, p)
            i += 1
        }
    }
}

//go:linkname test_bitwise math/big.TestBitwise
export function test_bitwise(t: &testing::T) {
    let mutable x = &Int {}
    let mutable y = &Int {}
    for test in bitwise_tests {
        x.set_string(test.x, 0)
        y.set_string(test.y, 0)
        test_bit_fun(t, "and", (&Int)::and, x, y, test.and)
        test_bit_fun_self(t, "and", (&Int)::and, x, y, test.and)
        test_bit_fun(t, "andNot", (&Int)::and_not, x, y, test.and_not)
        test_bit_fun_self(t, "andNot", (&Int)::and_not, x, y, test.and_not)
        test_bit_fun(t, "or", (&Int)::or, x, y, test.or)
        test_bit_fun_self(t, "or", (&Int)::or, x, y, test.or)
        test_bit_fun(t, "xor", (&Int)::xor, x, y, test.xor)
        test_bit_fun_self(t, "xor", (&Int)::xor, x, y, test.xor)
    }
}

//go:linkname not_tests math/big.notTests
let not_tests: [struct { in: string, out: string }] = [
    struct { in: string, out: string } { in: "0", out: "-1" },
    struct { in: string, out: string } { in: "1", out: "-2" },
    struct { in: string, out: string } { in: "7", out: "-8" },
    struct { in: string, out: string } { in: "0", out: "-1" },
    struct { in: string, out: string } { in: "-81910", out: "81909" },
    struct { in: string, out: string } { in: "298472983472983471903246121093472394872319615612417471234712061", out: "-298472983472983471903246121093472394872319615612417471234712062" }
]

//go:linkname test_not math/big.TestNot
export function test_not(mutable t: &testing::T) {
    let mutable in = &Int {}
    let mutable out = &Int {}
    let mutable expected = &Int {}
    for (i, test) in not_tests {
        in.set_string(test.in, 10)
        expected.set_string(test.out, 10)
        out = out.not(in)
        if out.cmp(expected) != 0 {
            t.errorf("#%d: got %s want %s", i, out, expected)
        }
        out = out.not(out)
        if out.cmp(in) != 0 {
            t.errorf("#%d: got %s want %s", i, out, in)
        }
    }
}

//go:linkname mod_inverse_tests math/big.modInverseTests
let mod_inverse_tests: [struct { element: string, modulus: string }] = [
    struct { element: string, modulus: string } { element: "1234567", modulus: "458948883992" },
    struct { element: string, modulus: string } { element: "239487239847", modulus: "2410312426921032588552076022197566074856950548502459942654116941958108831682612228890093858261341614673227141477904012196503648957050582631942730706805009223062734745341073406696246014589361659774041027169249453200378729434170325843778659198143763193776859869524088940195577346119843545301547043747207749969763750084308926339295559968882457872412993810129130294592999947926365264059284647209730384947211681434464714438488520940127459844288859336526896320919633919" },
    struct { element: string, modulus: string } { element: "-10", modulus: "13" },
    struct { element: string, modulus: string } { element: "10", modulus: "-13" },
    struct { element: string, modulus: string } { element: "-17", modulus: "-13" }
]

//go:linkname test_mod_inverse math/big.TestModInverse
export function test_mod_inverse(mutable t: &testing::T) {
    let mutable element = Int {}
    let mutable modulus = Int {}
    let mutable gcd = Int {}
    let mutable inverse = Int {}
    let one = new_int(1)
    for test in mod_inverse_tests {
        (&element).set_string(test.element, 10)
        (&modulus).set_string(test.modulus, 10)
        (&inverse).mod_inverse(&element, &modulus)
        (&inverse).mul(&inverse, &element)
        (&inverse).mod(&inverse, &modulus)
        if (&inverse).cmp(one) != 0 {
            t.errorf("ModInverse(%d,%d)*%d%%%d=%d, not 1", &element, &modulus, &element, &modulus, &inverse)
        }
    }
    {
        let mutable n = 2
        while n < 100 {
            (&modulus).set_int64(n as int64)
            {
                let mutable x = 1
                while x < n {
                    (&element).set_int64(x as int64)
                    (&gcd).gcd(nil, nil, &element, &modulus)
                    if (&gcd).cmp(one) != 0 {
                        x += 1
                        continue
                    }
                    (&inverse).mod_inverse(&element, &modulus)
                    (&inverse).mul(&inverse, &element)
                    (&inverse).mod(&inverse, &modulus)
                    if (&inverse).cmp(one) != 0 {
                        t.errorf("ModInverse(%d,%d)*%d%%%d=%d, not 1", &element, &modulus, &element, &modulus, &inverse)
                    }
                    x += 1
                }
            }
            n += 1
        }
    }
}

//go:linkname benchmark_mod_inverse math/big.BenchmarkModInverse
export function benchmark_mod_inverse(b: &testing::B) {
    let mutable p = (&Int {}).set_int64(1)
    p.abs_field = p.abs_field.lsh(p.abs_field, 1279)
    p.sub(p, int_one)
    let x = (&Int {}).sub(p, int_one)
    let mutable z = &Int {}
    {
        let mutable i = 0
        while i < b.n {
            z.mod_inverse(x, p)
            i += 1
        }
    }
}

//go:linkname test_mod_sqrt_inner math/big.testModSqrt
// test_mod_sqrt_inner is a helper for TestModSqrt,
// which checks that ModSqrt can compute a square-root of elt^2.
function test_mod_sqrt_inner(mutable t: &testing::T, elt: &Int, mod: &Int, mutable sq: &Int, mutable sqrt: &Int) -> boolean {
    let mutable sq_chk = Int {}
    let mutable sqrt_chk = Int {}
    let mutable sqrtsq = Int {}
    sq.mul(elt, elt)
    sq.mod(sq, mod)
    let mutable z = sqrt.mod_sqrt(sq, mod)
    if z != sqrt {
        t.errorf("ModSqrt returned wrong value %s", z)
    }
    sq_chk.add(sq, mod)
    z = sqrt_chk.mod_sqrt(&sq_chk, mod)
    if z != &sqrt_chk or z.cmp(sqrt) != 0 {
        t.errorf("ModSqrt returned inconsistent value %s", z)
    }
    sq_chk.sub(sq, mod)
    z = sqrt_chk.mod_sqrt(&sq_chk, mod)
    if z != &sqrt_chk or z.cmp(sqrt) != 0 {
        t.errorf("ModSqrt returned inconsistent value %s", z)
    }
    z = sqrt_chk.mod_sqrt(sqrt_chk.set(sq), mod)
    if z != &sqrt_chk or z.cmp(sqrt) != 0 {
        t.errorf("ModSqrt returned inconsistent value %s", z)
    }
    if sqrt.cmp(elt) == 0 {
        return true
    }
    sqrtsq.mul(sqrt, sqrt)
    sqrtsq.mod(&sqrtsq, mod)
    return sq.cmp(&sqrtsq) == 0
}

//go:linkname test_mod_sqrt math/big.TestModSqrt
export function test_mod_sqrt(mutable t: &testing::T) {
    let mutable elt = Int {}
    let mutable mod = Int {}
    let mutable modx4 = Int {}
    let mutable sq = Int {}
    let mutable sqrt = Int {}
    let r = rand::new(rand::new_source(9))
    for (i, s) in primes[1..] {
        mod.set_string(s, 10)
        modx4.lsh(&mod, 2)
        {
            let mutable x = 1
            while x < 5 {
                elt.rand(r, &modx4)
                elt.sub(&elt, &mod)
                if not test_mod_sqrt_inner(t, &elt, &mod, &sq, &sqrt) {
                    t.errorf("#%d: failed (sqrt(e) = %s)", i, &sqrt)
                }
                x += 1
            }
        }
        if testing::short() and i > 2 {
            break
        }
    }
    if testing::short() {
        return
    }
    {
        let mutable n = 3
        while n < 100 {
            mod.set_int64(n as int64)
            if not mod.probably_prime(10) {
                n += 1
                continue
            }
            let mutable is_square = ([boolean])::with_length(n)
            {
                let mutable x = 1
                while x < n {
                    elt.set_int64(x as int64)
                    if not test_mod_sqrt_inner(t, &elt, &mod, &sq, &sqrt) {
                        t.errorf("#%d: failed (sqrt(%d,%d) = %s)", x, &elt, &mod, &sqrt)
                    }
                    is_square[sq.uint64()] = true
                    x += 1
                }
            }
            {
                let mutable x = 1
                while x < n {
                    sq.set_int64(x as int64)
                    let z = sqrt.mod_sqrt(&sq, &mod)
                    if not is_square[x] and z != nil {
                        t.errorf("#%d: failed (sqrt(%d,%d) = nil)", x, &sqrt, &mod)
                    }
                    x += 1
                }
            }
            n += 1
        }
    }
}

//go:linkname test_jacobi math/big.TestJacobi
export function test_jacobi(mutable t: &testing::T) {
    let test_cases: [struct { x: int64, y: int64, result: integer }] = [
        struct { x: int64, y: int64, result: integer } { x: 0, y: 1, result: 1 },
        struct { x: int64, y: int64, result: integer } { x: 0, y: -1, result: 1 },
        struct { x: int64, y: int64, result: integer } { x: 1, y: 1, result: 1 },
        struct { x: int64, y: int64, result: integer } { x: 1, y: -1, result: 1 },
        struct { x: int64, y: int64, result: integer } { x: 0, y: 5, result: 0 },
        struct { x: int64, y: int64, result: integer } { x: 1, y: 5, result: 1 },
        struct { x: int64, y: int64, result: integer } { x: 2, y: 5, result: -1 },
        struct { x: int64, y: int64, result: integer } { x: -2, y: 5, result: -1 },
        struct { x: int64, y: int64, result: integer } { x: 2, y: -5, result: -1 },
        struct { x: int64, y: int64, result: integer } { x: -2, y: -5, result: 1 },
        struct { x: int64, y: int64, result: integer } { x: 3, y: 5, result: -1 },
        struct { x: int64, y: int64, result: integer } { x: 5, y: 5, result: 0 },
        struct { x: int64, y: int64, result: integer } { x: -5, y: 5, result: 0 },
        struct { x: int64, y: int64, result: integer } { x: 6, y: 5, result: 1 },
        struct { x: int64, y: int64, result: integer } { x: 6, y: -5, result: 1 },
        struct { x: int64, y: int64, result: integer } { x: -6, y: 5, result: 1 },
        struct { x: int64, y: int64, result: integer } { x: -6, y: -5, result: -1 }
    ]
    let mutable x = Int {}
    let mutable y = Int {}
    for (i, test) in test_cases {
        x.set_int64(test.x)
        y.set_int64(test.y)
        let expected = test.result
        let actual = jacobi(&x, &y)
        if actual != expected {
            t.errorf("#%d: Jacobi(%d, %d) = %d, but expected %d", i, test.x, test.y, actual, expected)
        }
    }
}

//go:linkname test_jacobi_panic math/big.TestJacobiPanic
export function test_jacobi_panic(mutable t: &testing::T) {
    const FAILURE_MSG = "test failure"
    defer function() {
        let msg = recover()
        if msg == nil or msg == FAILURE_MSG {
            panic(msg)
        }
        t.log(msg)
    }()
    let x = new_int(1)
    let y = new_int(2)
    jacobi(x, y)
    panic(FAILURE_MSG)
}

//go:linkname test_issue2607 math/big.TestIssue2607
export function test_issue2607(t: &testing::T) {
    let mutable n = new_int(10)
    n.rand(rand::new(rand::new_source(9)), n)
}

//go:linkname test_sqrt math/big.TestSqrt
export function test_sqrt(mutable t: &testing::T) {
    let mutable root = 0
    let mutable r = &Int {}
    {
        let mutable i = 0
        while i < 10000 {
            if (root + 1) * (root + 1) <= i {
                root += 1
            }
            let n = new_int(i as int64)
            r.set_int64(-2)
            r.sqrt(n)
            if r.cmp(new_int(root as int64)) != 0 {
                t.errorf("Sqrt(%v) = %v, want %v", n, r, root)
            }
            i += 1
        }
    }
    {
        let mutable i = 0
        while i < 1000 {
            let (n, _) = (&Int {}).set_string("1" + strings::repeat("0", i), 10)
            let mutable r = (&Int {}).sqrt(n)
            let (root, _) = (&Int {}).set_string("1" + strings::repeat("0", i / 2), 10)
            if r.cmp(root) != 0 {
                t.errorf("Sqrt(1e%d) = %v, want 1e%d", i, r, i / 2)
            }
            i += 10
        }
    }
    r.set_int64(100)
    r.sqrt(r)
    if r.int64() != 10 {
        t.errorf("Sqrt(100) = %v, want 10 (aliased output)", r.int64())
    }
}

//go:linkname test_issue22830 math/big.TestIssue22830
// We can't test this together with the other Exp tests above because
// it requires a different receiver setup.
export function test_issue22830(mutable t: &testing::T) {
    let one = (&Int {}).set_int64(1)
    let (base, _) = (&Int {}).set_string("84555555300000000000", 10)
    let (mod, _) = (&Int {}).set_string("66666670001111111111", 10)
    let (want, _) = (&Int {}).set_string("17888885298888888889", 10)
    let tests: [int64] = [0, 1, -1]
    for n in tests {
        let mutable m = new_int(n)
        {
            let mutable got = m.exp(base, one, mod)
            if got.cmp(want) != 0 {
                t.errorf("(%v).Exp(%s, 1, %s) = %s, want %s", n, base, mod, got, want)
            }
        }
    }
}

//go:linkname benchmark_sqrt math/big.BenchmarkSqrt
export function benchmark_sqrt(mutable b: &testing::B) {
    let (n, _) = (&Int {}).set_string("1" + strings::repeat("0", 1001), 10)
    b.reset_timer()
    let mutable t = &Int {}
    {
        let mutable i = 0
        while i < b.n {
            t.sqrt(n)
            i += 1
        }
    }
}

//go:linkname benchmark_int_sqr_inner math/big.benchmarkIntSqr
function benchmark_int_sqr_inner(mutable b: &testing::B, nwords: integer) {
    let mutable x = &Int {}
    x.abs_field = rnd_nat(nwords)
    let mutable t = &Int {}
    b.reset_timer()
    {
        let mutable i = 0
        while i < b.n {
            t.mul(x, x)
            i += 1
        }
    }
}

//go:linkname benchmark_int_sqr math/big.BenchmarkIntSqr
export function benchmark_int_sqr(mutable b: &testing::B) {
    for n in sqr_bench_sizes {
        if is_race_builder and n > 1e3 {
            continue
        }
        b.run(fmt::sprintf("%d", n), function(b: &testing::B) {
            benchmark_int_sqr_inner(b, n)
        })
    }
}

//go:linkname benchmark_div_inner math/big.benchmarkDiv
function benchmark_div_inner(mutable b: &testing::B, a_size: integer, b_size: integer) {
    let r = rand::new(rand::new_source(1234))
    let mutable aa = rand_int(r, a_size as uint)
    let mutable bb = rand_int(r, b_size as uint)
    if aa.cmp(bb) < 0 {
        (aa, bb) = (bb, aa)
    }
    let mutable x = &Int {}
    let y = &Int {}
    b.reset_timer()
    {
        let mutable i = 0
        while i < b.n {
            x.div_mod(aa, bb, y)
            i += 1
        }
    }
}

//go:linkname benchmark_div math/big.BenchmarkDiv
export function benchmark_div(mutable b: &testing::B) {
    let sizes = [10, 20, 50, 100, 200, 500, 1000, 1e4, 1e5, 1e6, 1e7]
    for i in sizes {
        let j = 2 * i
        b.run(fmt::sprintf("%d/%d", j, i), function(b: &testing::B) {
            benchmark_div_inner(b, j, i)
        })
    }
}

//go:linkname test_fill_bytes math/big.TestFillBytes
export function test_fill_bytes(mutable t: &testing::T) {
    let check_result = function(mutable t: &testing::T, buf: [byte], want: &Int) {
        t.helper()
        let mutable got = (&Int {}).set_bytes(buf)
        if got.cmp_abs(want) != 0 {
            t.errorf("got 0x%x, want 0x%x: %x", got, want, buf)
        }
    }
    let panics = function(f: () -> unit) -> boolean {
        let mutable panic: boolean = false
        defer function() {
            panic = recover() != nil
        }()
        f()
        return panic
    }
    for n in [
        "0", "1000", "0xffffffff", "-0xffffffff", "0xffffffffffffffff", "0x10000000000000000",
        "0xabababababababababababababababababababababababababa",
        "0xffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffff"
    ] {
        t.run(n, function(mutable t: &testing::T) {
            t.log(n)
            let (mutable x, ok) = (&Int {}).set_string(n, 0)
            if not ok {
                panic("invalid test entry")
            }
            let byte_len = (x.bit_len() + 7) / 8
            let mutable buf = ([byte])::with_length(byte_len)
            check_result(t, x.fill_bytes(buf), x)
            buf = ([byte])::with_length(100)
            for i in 0..<buf.length() {
                buf[i] = 0xff
            }
            check_result(t, x.fill_bytes(buf), x)
            if byte_len > 0 {
                buf = ([byte])::with_length(byte_len - 1)
                if not panics(function() {
                    x.fill_bytes(buf)
                }) {
                    t.errorf("expected panic for small buffer and value %x", x)
                }
            }
        })
    }
}

//go:linkname test_new_int_min_int64 math/big.TestNewIntMinInt64
export function test_new_int_min_int64(mutable t: &testing::T) {
    let want = math::MIN_INT64 as int64
    {
        let got = new_int(want).int64()
        if got != want {
            t.fatalf("wanted %d, got %d", want, got)
        }
    }
}

//go:linkname test_new_int_allocs math/big.TestNewIntAllocs
export function test_new_int_allocs(mutable t: &testing::T) {
    testenv::skip_if_optimization_off(t)
    for n in [0, 7, -7, 1 << 30, -1 << 30, 1 << 50, -1 << 50] {
        let mutable x = new_int(3)
        let got = testing::allocs_per_run(100, function() {
            x.add(x, new_int(n))
        })
        if got != 0 {
            t.errorf("x.Add(x, NewInt(%d)), wanted 0 allocations, got %f", n, got)
        }
    }
}

//go:linkname test_float64 math/big.TestFloat64
export function test_float64(mutable t: &testing::T) {
    for test in [
        struct { istr: string, f: float, acc: Accuracy } { istr: "-1000000000000000000000000000000000000000000000000000000", f: -1000000000000000078291540404596243842305360299886116864.000000, acc: BELOW },
        struct { istr: string, f: float, acc: Accuracy } { istr: "-9223372036854775809", f: math::MIN_INT64, acc: ABOVE },
        struct { istr: string, f: float, acc: Accuracy } { istr: "-9223372036854775808", f: -9223372036854775808, acc: EXACT },
        struct { istr: string, f: float, acc: Accuracy } { istr: "-9223372036854775807", f: -9223372036854775807, acc: BELOW },
        struct { istr: string, f: float, acc: Accuracy } { istr: "-18014398509481985", f: -18014398509481984.000000, acc: ABOVE },
        struct { istr: string, f: float, acc: Accuracy } { istr: "-18014398509481984", f: -18014398509481984.000000, acc: EXACT },
        struct { istr: string, f: float, acc: Accuracy } { istr: "-18014398509481983", f: -18014398509481984.000000, acc: BELOW },
        struct { istr: string, f: float, acc: Accuracy } { istr: "-9007199254740993", f: -9007199254740992.000000, acc: ABOVE },
        struct { istr: string, f: float, acc: Accuracy } { istr: "-9007199254740992", f: -9007199254740992.000000, acc: EXACT },
        struct { istr: string, f: float, acc: Accuracy } { istr: "-9007199254740991", f: -9007199254740991.000000, acc: EXACT },
        struct { istr: string, f: float, acc: Accuracy } { istr: "-4503599627370497", f: -4503599627370497.000000, acc: EXACT },
        struct { istr: string, f: float, acc: Accuracy } { istr: "-4503599627370496", f: -4503599627370496.000000, acc: EXACT },
        struct { istr: string, f: float, acc: Accuracy } { istr: "-4503599627370495", f: -4503599627370495.000000, acc: EXACT },
        struct { istr: string, f: float, acc: Accuracy } { istr: "-12345", f: -12345, acc: EXACT },
        struct { istr: string, f: float, acc: Accuracy } { istr: "-1", f: -1, acc: EXACT },
        struct { istr: string, f: float, acc: Accuracy } { istr: "0", f: 0, acc: EXACT },
        struct { istr: string, f: float, acc: Accuracy } { istr: "1", f: 1, acc: EXACT },
        struct { istr: string, f: float, acc: Accuracy } { istr: "12345", f: 12345, acc: EXACT },
        struct { istr: string, f: float, acc: Accuracy } { istr: "0x1010000000000000", f: 0x1010000000000000, acc: EXACT },
        struct { istr: string, f: float, acc: Accuracy } { istr: "9223372036854775807", f: 9223372036854775808, acc: ABOVE },
        struct { istr: string, f: float, acc: Accuracy } { istr: "9223372036854775808", f: 9223372036854775808, acc: EXACT },
        struct { istr: string, f: float, acc: Accuracy } { istr: "1000000000000000000000000000000000000000000000000000000", f: 1000000000000000078291540404596243842305360299886116864.000000, acc: ABOVE }
    ] {
        let (mutable i, ok) = (&Int {}).set_string(test.istr, 0)
        if not ok {
            t.errorf("SetString(%s) failed", test.istr)
            continue
        }
        let (f, acc) = i.float64()
        if f != test.f or acc != test.acc {
            t.errorf("%s: got %f (%s); want %f (%s)", test.istr, f, acc, test.f, test.acc)
        }
        let (f2, acc2) = (&FloatValue {}).set_int(i).float64()
        if f != f2 or acc != acc2 {
            t.errorf("%s: got %f (%s); Float.Float64 gives %f (%s)", test.istr, f, acc, f2, acc2)
        }
    }
}
