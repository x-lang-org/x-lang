// Copyright (c) 2017 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/crypto/internal/fips140/edwards25519/field/fe_test.go
module field

import bytes
import crypto.rand
import encoding.hex
import io
import math.big
import math.bits
import math.rand as mathrand
import reflect
import testing
import testing.quick
import unsafe as _

export function (mutable v: Element).string() -> string {
    return hex::encode_to_string(v.bytes())
}

//go:linkname quick_check_config crypto/internal/fips140/edwards25519/field.quickCheckConfig
// quick_check_config returns a quick.Config that scales the max count by the
// given factor if the -short flag is not set.
function quick_check_config(slow_scale: integer) -> &quick::Config {
    let mutable cfg = &quick::Config {}
    if not testing::short() {
        cfg.max_count_scale = slow_scale as float
    }
    return cfg
}

//go:linkname generate_field_element crypto/internal/fips140/edwards25519/field.generateFieldElement
function generate_field_element(mutable rand: &mathrand::Rand) -> Element {
    const MASK_LOW52_BITS = (1 << 52) - 1
    return Element {
        l0: rand.uint64() & MASK_LOW52_BITS,
        l1: rand.uint64() & MASK_LOW52_BITS,
        l2: rand.uint64() & MASK_LOW52_BITS,
        l3: rand.uint64() & MASK_LOW52_BITS,
        l4: rand.uint64() & MASK_LOW52_BITS,
    }
}

//go:linkname weird_limbs51 crypto/internal/fips140/edwards25519/field.weirdLimbs51
let weird_limbs51: [uint64] = [
    0, 0, 0, 0, 1, 19 - 1, 19, 0x2aaaaaaaaaaaa, 0x5555555555555, (1 << 51) - 20,
    (1 << 51) - 19, (1 << 51) - 1, (1 << 51) - 1, (1 << 51) - 1, (1 << 51) - 1
]

//go:linkname weird_limbs52 crypto/internal/fips140/edwards25519/field.weirdLimbs52
let weird_limbs52: [uint64] = [
    0, 0, 0, 0, 0, 0, 1, 19 - 1, 19, 0x2aaaaaaaaaaaa, 0x5555555555555, (1 << 51) - 20,
    (1 << 51) - 19, (1 << 51) - 1, (1 << 51) - 1, (1 << 51) - 1, (1 << 51) - 1, (1 << 51) - 1,
    (1 << 51) - 1, 1 << 51, (1 << 51) + 1, (1 << 52) - 19, (1 << 52) - 1
]

//go:linkname generate_weird_field_element crypto/internal/fips140/edwards25519/field.generateWeirdFieldElement
function generate_weird_field_element(mutable rand: &mathrand::Rand) -> Element {
    return Element {
        l0: weird_limbs52[rand.intn(weird_limbs52.length())],
        l1: weird_limbs51[rand.intn(weird_limbs51.length())],
        l2: weird_limbs51[rand.intn(weird_limbs51.length())],
        l3: weird_limbs51[rand.intn(weird_limbs51.length())],
        l4: weird_limbs51[rand.intn(weird_limbs51.length())],
    }
}

export function (Element).generate(mutable rand: &mathrand::Rand, size: integer) -> reflect::Value {
    if rand.intn(2) == 0 {
        return reflect::value_of(generate_weird_field_element(rand))
    }
    return reflect::value_of(generate_field_element(rand))
}

//go:linkname is_in_bounds crypto/internal/fips140/edwards25519/field.isInBounds
// is_in_bounds returns whether the element is within the expected bit size bounds
// after a light reduction.
function is_in_bounds(x: &Element) -> boolean {
    return bits::len64(x.l0) <= 52 and bits::len64(x.l1) <= 52 and bits::len64(x.l2) <= 52 and bits::len64(x.l3) <= 52 and bits::len64(x.l4) <= 52
}

//go:linkname test_multiply_distributes_over_add crypto/internal/fips140/edwards25519/field.TestMultiplyDistributesOverAdd
export function test_multiply_distributes_over_add(mutable t: &testing::T) {
    let multiply_distributes_over_add = function(mutable x: Element, mutable y: Element, mutable z: Element) -> boolean {
        let mutable t1 = &Element {}
        t1.add(&x, &y)
        t1.multiply(t1, &z)
        let mutable t2 = &Element {}
        let mutable t3 = &Element {}
        t2.multiply(&x, &z)
        t3.multiply(&y, &z)
        t2.add(t2, t3)
        return t1.equal(t2) == 1 and is_in_bounds(t1) and is_in_bounds(t2)
    }
    {
        let err = quick::check(multiply_distributes_over_add, quick_check_config(1024))
        if err != nil {
            t.error(err)
        }
    }
}

//go:linkname test_mul64to128 crypto/internal/fips140/edwards25519/field.TestMul64to128
export function test_mul64to128(mutable t: &testing::T) {
    let mutable a = 5 as uint64
    let mutable b = 5 as uint64
    let mutable r = mul(a, b)
    if r.lo != 0x19 or r.hi != 0 {
        t.errorf("lo-range wide mult failed, got %d + %d*(2**64)", r.lo, r.hi)
    }
    a = 18014398509481983 as uint64
    b = 18014398509481983 as uint64
    r = mul(a, b)
    if r.lo != 0xff80000000000001 or r.hi != 0xfffffffffff {
        t.errorf("hi-range wide mult failed, got %d + %d*(2**64)", r.lo, r.hi)
    }
    a = 1125899906842661 as uint64
    b = 2097155 as uint64
    r = mul(a, b)
    r = add_mul(r, a, b)
    r = add_mul(r, a, b)
    r = add_mul(r, a, b)
    r = add_mul(r, a, b)
    if r.lo != 16888498990613035 or r.hi != 640 {
        t.errorf("wrong answer: %d + %d*(2**64)", r.lo, r.hi)
    }
}

//go:linkname test_set_bytes_round_trip crypto/internal/fips140/edwards25519/field.TestSetBytesRoundTrip
export function test_set_bytes_round_trip(mutable t: &testing::T) {
    let f1 = function(mutable in: [byte; 32], mutable fe: Element) -> boolean {
        fe.set_bytes(in[..])
        in[in.length() - 1] &= (1 << 7) - 1
        return bytes::equal(in[..], fe.bytes()) and is_in_bounds(&fe)
    }
    {
        let err = quick::check(f1, nil)
        if err != nil {
            t.errorf("failed bytes->FE->bytes round-trip: %v", err)
        }
    }
    let f2 = function(mutable fe: Element, mutable r: Element) -> boolean {
        r.set_bytes(fe.bytes())
        fe.reduce()
        r.reduce()
        return fe == r
    }
    {
        let err = quick::check(f2, nil)
        if err != nil {
            t.errorf("failed FE->bytes->FE round-trip: %v", err)
        }
    }
    // Check some fixed vectors from dalek
    struct FeRTTest {
        fe: Element,
        b: [byte],
    }
    let tests: [FeRTTest] = [FeRTTest { fe: Element { l0: 358744748052810, l1: 1691584618240980, l2: 977650209285361, l3: 1429865912637724, l4: 560044844278676 }, b: [
        74, 209, 69, 197, 70, 70, 161, 222, 56, 226, 229, 19, 112, 60, 25, 92, 187, 74, 222, 56,
        50, 153, 51, 233, 40, 74, 57, 6, 160, 185, 213, 31
    ] }, FeRTTest { fe: Element { l0: 84926274344903, l1: 473620666599931, l2: 365590438845504, l3: 1028470286882429, l4: 2146499180330972 }, b: [
        199, 23, 106, 112, 61, 77, 216, 79, 186, 60, 11, 118, 13, 16, 103, 15, 42, 32, 83, 250, 44,
        57, 204, 198, 78, 199, 253, 119, 146, 172, 3, 122
    ] }]
    for tt in tests {
        let b = tt.fe.bytes()
        let (mutable fe, _) = (&Element {}).set_bytes(tt.b)
        if not bytes::equal(b, tt.b) or fe.equal(&tt.fe) != 1 {
            t.errorf("Failed fixed roundtrip: %v", tt)
        }
    }
}

//go:linkname swap_endianness crypto/internal/fips140/edwards25519/field.swapEndianness
function swap_endianness(mutable buf: [byte]) -> [byte] {
    {
        let mutable i = 0
        while i < buf.length() / 2 {
            (buf[i], buf[buf.length() - i - 1]) = (buf[buf.length() - i - 1], buf[i])
            i += 1
        }
    }
    return buf
}

//go:linkname test_bytes_big_equivalence crypto/internal/fips140/edwards25519/field.TestBytesBigEquivalence
export function test_bytes_big_equivalence(mutable t: &testing::T) {
    let f1 = function(mutable in: [byte; 32], mutable fe: Element, mutable fe1: Element) -> boolean {
        fe.set_bytes(in[..])
        in[in.length() - 1] &= (1 << 7) - 1
        let b = (&big::Int {}).set_bytes(swap_endianness(in[..]))
        fe1.from_big(b)
        if fe != fe1 {
            return false
        }
        let mutable buf = ([byte])::with_length(32)
        buf = swap_endianness(fe1.to_big().fill_bytes(buf))
        return bytes::equal(fe.bytes(), buf) and is_in_bounds(&fe) and is_in_bounds(&fe1)
    }
    {
        let err = quick::check(f1, nil)
        if err != nil {
            t.error(err)
        }
    }
}

// Element.from_big sets v = n, and returns v. The bit length of n must not exceed 256.
function (mutable v: &Element).from_big(mutable n: &big::Int) -> &Element {
    if n.bit_len() > 32 * 8 {
        panic("edwards25519: invalid field element input size")
    }
    let mutable buf = ([byte])::with_capacity(32)
    for word in n.bits() {
        {
            let mutable i = 0
            while i < bits::UINT_SIZE {
                if buf.length() >= buf.capacity() {
                    break
                }
                buf = buf.appending(word as byte)
                word >>= 8
                i += 8
            }
        }
    }
    v.set_bytes(buf[..<32])
    return v
}

function (mutable v: &Element).from_decimal(s: string) -> &Element {
    let (n, ok) = (&big::Int {}).set_string(s, 10)
    if not ok {
        panic("not a valid decimal: " + s)
    }
    return v.from_big(n)
}

// Element.to_big returns v as a big.Int.
function (mutable v: &Element).to_big() -> &big::Int {
    let mutable buf = v.bytes()
    let mutable words = ([big::Word])::with_length(32 * 8 / bits::UINT_SIZE)
    for n in 0..<words.length() {
        {
            let mutable i = 0
            while i < bits::UINT_SIZE {
                if buf.length() == 0 {
                    break
                }
                words[n] |= (buf[0] as big::Word) << (i as big::Word)
                buf = buf[1..]
                i += 8
            }
        }
    }
    return (&big::Int {}).set_bits(words)
}

//go:linkname test_decimal_constants crypto/internal/fips140/edwards25519/field.TestDecimalConstants
export function test_decimal_constants(mutable t: &testing::T) {
    let sqrt_m1_string = "19681161376707505956807079304988542015446066515923890162744021073123829784752"
    {
        let exp = (&Element {}).from_decimal(sqrt_m1_string)
        if sqrt_m1.equal(exp) != 1 {
            t.errorf("sqrtM1 is %v, expected %v", sqrt_m1, exp)
        }
    }
}

//go:linkname test_set_bytes_round_trip_edge_cases crypto/internal/fips140/edwards25519/field.TestSetBytesRoundTripEdgeCases
export function test_set_bytes_round_trip_edge_cases(t: &testing::T) {
}

//go:linkname test_consistency crypto/internal/fips140/edwards25519/field.TestConsistency
// Tests self-consistency between Multiply and Square.
export function test_consistency(mutable t: &testing::T) {
    let mutable x = Element {}
    let mutable x2 = Element {}
    let mutable x2sq = Element {}
    x = Element { l0: 1, l1: 1, l2: 1, l3: 1, l4: 1 }
    x2.multiply(&x, &x)
    x2sq.square(&x)
    if x2 != x2sq {
        t.fatalf("all ones failed\nmul: %x\nsqr: %x\n", x2, x2sq)
    }
    let bytes: [byte; 32] = ([byte; 32])::zero()
    let (_, err) = io::read_full(rand::reader, bytes[..])
    if err != nil {
        t.fatal(err)
    }
    x.set_bytes(bytes[..])
    x2.multiply(&x, &x)
    x2sq.square(&x)
    if x2 != x2sq {
        t.fatalf("all ones failed\nmul: %x\nsqr: %x\n", x2, x2sq)
    }
}

//go:linkname test_equal crypto/internal/fips140/edwards25519/field.TestEqual
export function test_equal(mutable t: &testing::T) {
    let mutable x = Element { l0: 1, l1: 1, l2: 1, l3: 1, l4: 1 }
    let mutable y = Element { l0: 5, l1: 4, l2: 3, l3: 2, l4: 1 }
    let mutable eq = x.equal(&x)
    if eq != 1 {
        t.errorf("wrong about equality")
    }
    eq = x.equal(&y)
    if eq != 0 {
        t.errorf("wrong about inequality")
    }
}

//go:linkname test_invert crypto/internal/fips140/edwards25519/field.TestInvert
export function test_invert(mutable t: &testing::T) {
    let mutable x = Element { l0: 1, l1: 1, l2: 1, l3: 1, l4: 1 }
    let one = Element { l0: 1, l1: 0, l2: 0, l3: 0, l4: 0 }
    let mutable xinv = Element {}
    let mutable r = Element {}
    xinv.invert(&x)
    r.multiply(&x, &xinv)
    r.reduce()
    if one != r {
        t.errorf("inversion identity failed, got: %x", r)
    }
    let bytes: [byte; 32] = ([byte; 32])::zero()
    let (_, err) = io::read_full(rand::reader, bytes[..])
    if err != nil {
        t.fatal(err)
    }
    x.set_bytes(bytes[..])
    xinv.invert(&x)
    r.multiply(&x, &xinv)
    r.reduce()
    if one != r {
        t.errorf("random inversion identity failed, got: %x for field element %x", r, x)
    }
    let mutable zero = Element {}
    x.set(&zero)
    {
        let xx = xinv.invert(&x)
        if xx != &xinv {
            t.errorf("inverting zero did not return the receiver")
        } else if xinv.equal(&zero) != 1 {
            t.errorf("inverting zero did not return zero")
        }
    }
}

//go:linkname test_select_swap crypto/internal/fips140/edwards25519/field.TestSelectSwap
export function test_select_swap(mutable t: &testing::T) {
    let mutable a = Element { l0: 358744748052810, l1: 1691584618240980, l2: 977650209285361, l3: 1429865912637724, l4: 560044844278676 }
    let mutable b = Element { l0: 84926274344903, l1: 473620666599931, l2: 365590438845504, l3: 1028470286882429, l4: 2146499180330972 }
    let mutable c = Element {}
    let mutable d = Element {}
    c.select(&a, &b, 1)
    d.select(&a, &b, 0)
    if c.equal(&a) != 1 or d.equal(&b) != 1 {
        t.errorf("Select failed")
    }
    c.swap(&d, 0)
    if c.equal(&a) != 1 or d.equal(&b) != 1 {
        t.errorf("Swap failed")
    }
    c.swap(&d, 1)
    if c.equal(&b) != 1 or d.equal(&a) != 1 {
        t.errorf("Swap failed")
    }
}

//go:linkname test_mult32 crypto/internal/fips140/edwards25519/field.TestMult32
export function test_mult32(mutable t: &testing::T) {
    let mult32_equivalent_to_mul = function(mutable x: Element, y: uint32) -> boolean {
        let mutable t1 = &Element {}
        {
            let mutable i = 0
            while i < 100 {
                t1.mult32(&x, y)
                i += 1
            }
        }
        let mutable ty = &Element {}
        ty.l0 = y as uint64
        let mutable t2 = &Element {}
        {
            let mutable i = 0
            while i < 100 {
                t2.multiply(&x, ty)
                i += 1
            }
        }
        return t1.equal(t2) == 1 and is_in_bounds(t1) and is_in_bounds(t2)
    }
    {
        let err = quick::check(mult32_equivalent_to_mul, quick_check_config(1024))
        if err != nil {
            t.error(err)
        }
    }
}

//go:linkname test_sqrt_ratio crypto/internal/fips140/edwards25519/field.TestSqrtRatio
export function test_sqrt_ratio(mutable t: &testing::T) {
    // From draft-irtf-cfrg-ristretto255-decaf448-00, Appendix A.4.
    struct Test {
        u: [byte],
        v: [byte],
        was_square: integer,
        r: [byte],
    }
    let tests: [Test] = [Test {
        u: decode_hex("0000000000000000000000000000000000000000000000000000000000000000"),
        v: decode_hex("0000000000000000000000000000000000000000000000000000000000000000"),
        was_square: 1,
        r: decode_hex("0000000000000000000000000000000000000000000000000000000000000000"),
    }, Test {
        u: decode_hex("0000000000000000000000000000000000000000000000000000000000000000"),
        v: decode_hex("0100000000000000000000000000000000000000000000000000000000000000"),
        was_square: 1,
        r: decode_hex("0000000000000000000000000000000000000000000000000000000000000000"),
    }, Test {
        u: decode_hex("0100000000000000000000000000000000000000000000000000000000000000"),
        v: decode_hex("0000000000000000000000000000000000000000000000000000000000000000"),
        was_square: 0,
        r: decode_hex("0000000000000000000000000000000000000000000000000000000000000000"),
    }, Test {
        u: decode_hex("0200000000000000000000000000000000000000000000000000000000000000"),
        v: decode_hex("0100000000000000000000000000000000000000000000000000000000000000"),
        was_square: 0,
        r: decode_hex("3c5ff1b5d8e4113b871bd052f9e7bcd0582804c266ffb2d4f4203eb07fdb7c54"),
    }, Test {
        u: decode_hex("0400000000000000000000000000000000000000000000000000000000000000"),
        v: decode_hex("0100000000000000000000000000000000000000000000000000000000000000"),
        was_square: 1,
        r: decode_hex("0200000000000000000000000000000000000000000000000000000000000000"),
    }, Test {
        u: decode_hex("0100000000000000000000000000000000000000000000000000000000000000"),
        v: decode_hex("0400000000000000000000000000000000000000000000000000000000000000"),
        was_square: 1,
        r: decode_hex("f6ffffffffffffffffffffffffffffffffffffffffffffffffffffffffffff3f"),
    }]
    for (i, tt) in tests {
        let (u, _) = (&Element {}).set_bytes(tt.u)
        let (v, _) = (&Element {}).set_bytes(tt.v)
        let (want, _) = (&Element {}).set_bytes(tt.r)
        let (mutable got, was_square) = (&Element {}).sqrt_ratio(u, v)
        if got.equal(want) == 0 or was_square != tt.was_square {
            t.errorf("%d: got (%v, %v), want (%v, %v)", i, got, was_square, want, tt.was_square)
        }
    }
}

//go:linkname test_square_n crypto/internal/fips140/edwards25519/field.TestSquareN
export function test_square_n(mutable t: &testing::T) {
    let square_n_matches_repeat_square = function(mutable x: Element) -> boolean {
        for n in [1, 2, 5, 10, 15, 50, 120] {
            let mutable got = (&Element {}).square_n(&x, n)
            let mutable want = (&Element {}).set(&x)
            for _ in 0..<n {
                want.square(want)
            }
            if got.equal(want) != 1 {
                t.logf("SquareN(%d) mismatch", n)
                return false
            }
            if not is_in_bounds(got) {
                t.logf("SquareN(%d) out of bounds", n)
                return false
            }
        }
        return true
    }
    {
        let err = quick::check(square_n_matches_repeat_square, quick_check_config(1024))
        if err != nil {
            t.error(err)
        }
    }
}

//go:linkname test_fe_mul crypto/internal/fips140/edwards25519/field.TestFeMul
export function test_fe_mul(mutable t: &testing::T) {
    let asm_like_generic = function(a: Element, b: Element) -> boolean {
        let mutable a1 = a
        let mutable a2 = a
        let mutable b1 = b
        let mutable b2 = b
        fe_mul_generic(&a1, &a1, &b1)
        fe_mul(&a2, &a2, &b2)
        if a1 != a2 or b1 != b2 {
            t.logf("got: %#v,\nexpected: %#v", a1, a2)
            t.logf("got: %#v,\nexpected: %#v", b1, b2)
        }
        return a1 == a2 and is_in_bounds(&a2) and b1 == b2 and is_in_bounds(&b2)
    }
    {
        let err = quick::check(asm_like_generic, quick_check_config(1024))
        if err != nil {
            t.error(err)
        }
    }
}

//go:linkname decode_hex crypto/internal/fips140/edwards25519/field.decodeHex
function decode_hex(s: string) -> [byte] {
    let (b, err) = hex::decode_string(s)
    if err != nil {
        panic(err)
    }
    return b
}
