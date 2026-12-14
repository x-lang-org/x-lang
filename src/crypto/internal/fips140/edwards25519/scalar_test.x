// Copyright (c) 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/crypto/internal/fips140/edwards25519/scalar_test.go
module edwards25519

import bytes
import encoding.hex
import math.big
import math.rand as mathrand
import reflect
import testing
import testing.quick

// quick_check_config returns a quick.Config that scales the max count by the
// given factor if the -short flag is not set.
function quick_check_config(slow_scale: integer) -> &quick::Config {
    let mutable cfg = &quick::Config {}
    if not testing::short() {
        cfg.max_count_scale = slow_scale as float
    }
    return cfg
}

let sc_one_bytes: [byte; 32] = [1]

let mutable sc_one

let mutable sc_minus_one = (&Scalar {}).subtract(&Scalar {}, sc_one)

// Scalar.generate returns a valid (reduced modulo l) Scalar with a distribution
// weighted towards high, low, and edge values.
export function (Scalar).generate(mutable rand: &mathrand::Rand, size: integer) -> reflect::Value {
    let mutable s: [byte; 32] = ([byte; 32])::zero()
    let dice_roll = rand.intn(100)
    when {
        dice_roll == 0 => {
        }
        dice_roll == 1 => {
            s = sc_one_bytes
        }
        dice_roll == 2 => {
            s = sc_minus_one.bytes() as [byte; 32]
        }
        dice_roll < 5 => {
            rand.read(s[..<16])
            s[15] &= (1 << 5) - 1
        }
        dice_roll < 10 => {
            s[31] = 1 << 4
            rand.read(s[..<16])
            s[15] &= (1 << 4) - 1
        }
        _ => {
            rand.read(s[..])
            s[31] &= (1 << 4) - 1
        }
    }
    let mutable val = Scalar {}
    fiat_scalar_from_bytes((&val.s) as &[uint64; 4], &s)
    fiat_scalar_to_montgomery(&val.s, (&val.s) as &FiatScalarNonMontgomeryDomainFieldElement)
    return reflect::value_of(val)
}

export function test_scalar_generate(mutable t: &testing::T) {
    let f = function(mutable sc: Scalar) -> boolean {
        return is_reduced(sc.bytes())
    }
    {
        let err = quick::check(f, quick_check_config(1024))
        if err != nil {
            t.common.errorf("generated unreduced scalar: %v", err)
        }
    }
}

export function test_scalar_set_canonical_bytes(mutable t: &testing::T) {
    let f1 = function(mutable in: [byte; 32], mutable sc: Scalar) -> boolean {
        in[in.length() - 1] &= (1 << 4) - 1
        {
            let (_, err) = sc.set_canonical_bytes(in[..])
            if err != nil {
                return false
            }
        }
        let repr = sc.bytes()
        return bytes::equal(in[..], repr) and is_reduced(repr)
    }
    {
        let err = quick::check(f1, quick_check_config(1024))
        if err != nil {
            t.common.errorf("failed bytes->scalar->bytes round-trip: %v", err)
        }
    }
    let f2 = function(mutable sc1: Scalar, mutable sc2: Scalar) -> boolean {
        {
            let (_, err) = sc2.set_canonical_bytes(sc1.bytes())
            if err != nil {
                return false
            }
        }
        return sc1 == sc2
    }
    {
        let err = quick::check(f2, quick_check_config(1024))
        if err != nil {
            t.common.errorf("failed scalar->bytes->scalar round-trip: %v", err)
        }
    }
    let expect_reject = function(b: [byte]) {
        t.common.helper()
        let mutable s = sc_one
        {
            let (out, err) = s.set_canonical_bytes(b[..])
            if err == nil {
                t.common.errorf("SetCanonicalBytes worked on a non-canonical value")
            } else if s != sc_one {
                t.common.errorf("SetCanonicalBytes modified its receiver")
            } else if out != nil {
                t.common.errorf("SetCanonicalBytes did not return nil with an error")
            }
        }
    }
    let mutable b = sc_minus_one.bytes()
    b[0] += 1
    expect_reject(b)
    b = sc_minus_one.bytes()
    b[31] += 1
    expect_reject(b)
    b = sc_minus_one.bytes()
    b[31] |= 0b1000_0000
    expect_reject(b)
}

export function test_scalar_set_uniform_bytes(mutable t: &testing::T) {
    let (mutable mod, _) = (&big::Int {}).set_string("27742317777372353535851937790883648493", 10)
    mod.add(mod, (&big::Int {}).lsh(big::new_int(1), 252))
    let f = function(in: [byte; 64], mutable sc: Scalar) -> boolean {
        sc.set_uniform_bytes(in[..])
        let repr = sc.bytes()
        if not is_reduced(repr) {
            return false
        }
        let sc_big = big_int_from_little_endian_bytes(repr[..])
        let mutable in_big = big_int_from_little_endian_bytes(in[..])
        return in_big.mod(in_big, mod).cmp(sc_big) == 0
    }
    {
        let err = quick::check(f, quick_check_config(1024))
        if err != nil {
            t.common.error(err)
        }
    }
}

export function test_scalar_set_bytes_with_clamping(mutable t: &testing::T) {
    let random = "633d368491364dc9cd4c1bf891b1d59460face1644813240a313e61f2c88216e"
    let (mutable s, _) = (&Scalar {}).set_bytes_with_clamping(decode_hex(random))
    let mutable p = (&Point {}).scalar_base_mult(s)
    let mutable want = "1d87a9026fd0126a5736fe1628c95dd419172b5b618457e041c9c861b2494a94"
    {
        let got = hex::encode_to_string(p.bytes())
        if got != want {
            t.common.errorf("random: got %q, want %q", got, want)
        }
    }
    let zero = "0000000000000000000000000000000000000000000000000000000000000000"
    (s, _) = (&Scalar {}).set_bytes_with_clamping(decode_hex(zero))
    p = (&Point {}).scalar_base_mult(s)
    want = "693e47972caf527c7883ad1b39822f026f47db2ab0e1919955b8993aa04411d1"
    {
        let got = hex::encode_to_string(p.bytes())
        if got != want {
            t.common.errorf("zero: got %q, want %q", got, want)
        }
    }
    let one = "ffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffff"
    (s, _) = (&Scalar {}).set_bytes_with_clamping(decode_hex(one))
    p = (&Point {}).scalar_base_mult(s)
    want = "12e9a68b73fd5aacdbcaf3e88c46fea6ebedb1aa84eed1842f07f8edab65e3a7"
    {
        let got = hex::encode_to_string(p.bytes())
        if got != want {
            t.common.errorf("one: got %q, want %q", got, want)
        }
    }
}

function big_int_from_little_endian_bytes(b: [byte]) -> &big::Int {
    let mutable bb = ([byte])::with_length(b.length())
    for i in 0..<b.length() {
        bb[i] = b[b.length() - i - 1]
    }
    return (&big::Int {}).set_bytes(bb)
}

export function test_scalar_multiply_distributes_over_add(mutable t: &testing::T) {
    let multiply_distributes_over_add = function(mutable x: Scalar, mutable y: Scalar, mutable z: Scalar) -> boolean {
        let mutable t1 = Scalar {}
        t1.add(&x, &y)
        t1.multiply(&t1, &z)
        let mutable t2 = Scalar {}
        let mutable t3 = Scalar {}
        t2.multiply(&x, &z)
        t3.multiply(&y, &z)
        t2.add(&t2, &t3)
        let repr_t1 = t1.bytes()
        let repr_t2 = t2.bytes()
        return t1 == t2 and is_reduced(repr_t1) and is_reduced(repr_t2)
    }
    {
        let err = quick::check(multiply_distributes_over_add, quick_check_config(1024))
        if err != nil {
            t.common.error(err)
        }
    }
}

export function test_scalar_add_like_sub_neg(mutable t: &testing::T) {
    let add_like_sub_neg = function(mutable x: Scalar, mutable y: Scalar) -> boolean {
        let mutable t1 = Scalar {}
        t1.subtract(&x, &y)
        let mutable t2 = Scalar {}
        t2.negate(&y)
        t2.add(&t2, &x)
        return t1 == t2 and is_reduced(t1.bytes())
    }
    {
        let err = quick::check(add_like_sub_neg, quick_check_config(1024))
        if err != nil {
            t.common.error(err)
        }
    }
}

export function test_scalar_non_adjacent_form(mutable t: &testing::T) {
    let (mutable s, _) = (&Scalar {}).set_canonical_bytes([
        0x1a, 0x0e, 0x97, 0x8a, 0x90, 0xf6, 0x62, 0x2d, 0x37, 0x47, 0x02, 0x3f, 0x8a, 0xd8, 0x26,
        0x4d, 0xa7, 0x58, 0xaa, 0x1b, 0x88, 0xe0, 0x40, 0xd1, 0x58, 0x9e, 0x7b, 0x7f, 0x23, 0x76,
        0xef, 0x09
    ])
    let expected_naf: [int8; 256] = [
        0, 13, 0, 0, 0, 0, 0, 0, 0, 7, 0, 0, 0, 0, 0, 0, -9, 0, 0, 0, 0, -11, 0, 0, 0, 0, 3, 0, 0,
        0, 0, 1, 0, 0, 0, 0, 9, 0, 0, 0, 0, -5, 0, 0, 0, 0, 0, 0, 3, 0, 0, 0, 0, 11, 0, 0, 0, 0,
        11, 0, 0, 0, 0, 0, -9, 0, 0, 0, 0, 0, -3, 0, 0, 0, 0, 9, 0, 0, 0, 0, 0, 1, 0, 0, 0, 0, 0,
        0, -1, 0, 0, 0, 0, 0, 9, 0, 0, 0, 0, -15, 0, 0, 0, 0, -7, 0, 0, 0, 0, -9, 0, 0, 0, 0, 0, 5,
        0, 0, 0, 0, 13, 0, 0, 0, 0, 0, -3, 0, 0, 0, 0, -11, 0, 0, 0, 0, -7, 0, 0, 0, 0, -13, 0, 0,
        0, 0, 11, 0, 0, 0, 0, -9, 0, 0, 0, 0, 0, 1, 0, 0, 0, 0, 0, -15, 0, 0, 0, 0, 1, 0, 0, 0, 0,
        7, 0, 0, 0, 0, 0, 0, 0, 0, 5, 0, 0, 0, 0, 0, 13, 0, 0, 0, 0, 0, 0, 11, 0, 0, 0, 0, 0, 15,
        0, 0, 0, 0, 0, -9, 0, 0, 0, 0, 0, 0, 0, -1, 0, 0, 0, 0, 0, 0, 0, 7, 0, 0, 0, 0, 0, -15, 0,
        0, 0, 0, 0, 15, 0, 0, 0, 0, 15, 0, 0, 0, 0, 15, 0, 0, 0, 0, 0, 1, 0, 0, 0, 0
    ]
    let s_naf = s.non_adjacent_form(5)
    {
        let mutable i = 0
        while i < 256 {
            if expected_naf[i] != s_naf[i] {
                t.common.errorf("Wrong digit at position %d, got %d, expected %d", i, s_naf[i], expected_naf[i])
            }
            i += 1
        }
    }
}

type NotZeroScalar = Scalar

export function (NotZeroScalar).generate(rand: &mathrand::Rand, size: integer) -> reflect::Value {
    let mutable s = Scalar {}
    let mutable is_non_zero: uint64 = 0
    while is_non_zero == 0 {
        s = assert_as<Scalar>(Scalar {}.generate(rand, size).interface())
        fiat_scalar_nonzero(&is_non_zero, (&s.s) as &[uint64; 4])
    }
    return reflect::value_of(s as NotZeroScalar)
}

export function test_scalar_equal(mutable t: &testing::T) {
    if sc_one.equal(sc_minus_one) == 1 {
        t.common.errorf("scOne.Equal(&scMinusOne) is true")
    }
    if sc_minus_one.equal(sc_minus_one) == 0 {
        t.common.errorf("scMinusOne.Equal(&scMinusOne) is false")
    }
}
