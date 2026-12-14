// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/crypto/internal/fips140/mldsa/field_test.go
module mldsa

import crypto.internal.fips140.sha3
import encoding.hex
import fmt
import math.big
import testing

struct InterestingValue {
    v: uint32,
    m: FieldElement,
}

// q is large enough that we can't exhaustively test all q × q inputs, so when
// we have two inputs  we test [0, q) on one side and a set of interesting
// values on the other side.
function interesting_values() -> [InterestingValue] {
    if testing::short() {
        return [InterestingValue { v: Q - 1, m: MINUS_ONE }]
    }
    let mutable values: [InterestingValue] = nil
    for v in [0, 1, 2, 3, Q - 3, Q - 2, Q - 1, Q / 2, (Q + 1) / 2] {
        let (m, _) = field_to_montgomery(v)
        values = values.appending(InterestingValue { v: v, m: m })
        values = values.appending(InterestingValue { v: field_from_montgomery(v as FieldElement), m: v as FieldElement })
    }
    return values
}

export function test_to_from_montgomery(mutable t: &testing::T) {
    {
        let mutable a: uint32 = 0
        while a < Q as uint32 {
            let (m, err) = field_to_montgomery(a)
            if err != nil {
                t.common.fatalf("fieldToMontgomery(%d) returned error: %v", a, err)
            }
            let exp = ((a as uint64) * R % Q) as FieldElement
            if m != exp {
                t.common.fatalf("fieldToMontgomery(%d) = %d, expected %d", a, m, exp)
            }
            let got = field_from_montgomery(m)
            if got != a {
                t.common.fatalf("fieldFromMontgomery(fieldToMontgomery(%d)) = %d, expected %d", a, got, a)
            }
            a += 1
        }
    }
}

export function test_field_add(mutable t: &testing::T) {
    t.parallel()
    for a in interesting_values() {
        {
            let mutable b: FieldElement = 0
            while b < Q as FieldElement {
                let got = field_add(a.m, b)
                let exp = (a.m + b) % Q
                if got != exp {
                    t.common.fatalf("%d + %d = %d, expected %d", a, b, got, exp)
                }
                b += 1
            }
        }
    }
}

export function test_field_sub(mutable t: &testing::T) {
    t.parallel()
    for a in interesting_values() {
        {
            let mutable b: FieldElement = 0
            while b < Q as FieldElement {
                let got = field_sub(a.m, b)
                let exp = (a.m + Q - b) % Q
                if got != exp {
                    t.common.fatalf("%d - %d = %d, expected %d", a, b, got, exp)
                }
                b += 1
            }
        }
    }
}

export function test_field_sub_to_montgomery(mutable t: &testing::T) {
    t.parallel()
    for a in interesting_values() {
        {
            let mutable b: uint32 = 0
            while b < Q as uint32 {
                let got = field_sub_to_montgomery(a.v, b)
                let diff = (a.v + Q - b) % Q
                let exp = ((diff as uint64) * R % Q) as FieldElement
                if got != exp {
                    t.common.fatalf("fieldSubToMontgomery(%d, %d) = %d, expected %d", a.v, b, got, exp)
                }
                b += 1
            }
        }
    }
}

export function test_field_reduce_once(mutable t: &testing::T) {
    t.parallel()
    {
        let mutable a: uint32 = 0
        while a < (2 * Q) as uint32 {
            let got = field_reduce_once(a)
            let mutable exp: uint32 = 0
            if a < Q {
                exp = a
            } else {
                exp = a - Q
            }
            if got as uint32 != exp {
                t.common.fatalf("fieldReduceOnce(%d) = %d, expected %d", a, got, exp)
            }
            a += 1
        }
    }
}

export function test_field_mul(mutable t: &testing::T) {
    t.parallel()
    for a in interesting_values() {
        {
            let mutable b: FieldElement = 0
            while b < Q as FieldElement {
                let got = field_from_montgomery(field_montgomery_mul(a.m, b))
                let exp = ((a.v as uint64) * (field_from_montgomery(b) as uint64) % Q) as uint32
                if got != exp {
                    t.common.fatalf("%d * %d = %d, expected %d", a, b, got, exp)
                }
                b += 1
            }
        }
    }
}

export function test_field_to_montgomery_overflow(mutable t: &testing::T) {
    let inputs: [uint32] = [Q, Q + 1, Q + 2, (1 << 23) - 1, 1 << 23, Q + (1 << 23), Q + (1 << 31), ~(0 as uint32)]
    for in in inputs {
        {
            let (_, err) = field_to_montgomery(in)
            if err == nil {
                t.common.fatalf("fieldToMontgomery(%d) did not return an error", in)
            }
        }
    }
}

export function test_field_mul_sub(mutable t: &testing::T) {
    for a in interesting_values() {
        for b in interesting_values() {
            for c in interesting_values() {
                let got = field_from_montgomery(field_montgomery_mul_sub(a.m, b.m, c.m))
                let exp = ((a.v as uint64) * ((b.v as uint64) + Q - (c.v as uint64)) % Q) as uint32
                if got != exp {
                    t.common.fatalf("%d * (%d - %d) = %d, expected %d", a.v, b.v, c.v, got, exp)
                }
            }
        }
    }
}

export function test_field_add_mul(mutable t: &testing::T) {
    for a in interesting_values() {
        for b in interesting_values() {
            for c in interesting_values() {
                for d in interesting_values() {
                    let got = field_from_montgomery(field_montgomery_add_mul(a.m, b.m, c.m, d.m))
                    let exp = (((a.v as uint64) * (b.v as uint64) + (c.v as uint64) * (d.v as uint64)) % Q) as uint32
                    if got != exp {
                        t.common.fatalf("%d + %d * %d = %d, expected %d", a.v, b.v, c.v, got, exp)
                    }
                }
            }
        }
    }
}

export function bit_rev8(n: uint8) -> uint8 {
    let mutable r: uint8 = 0
    r |= (n >> 7) & 0b0000_0001
    r |= (n >> 5) & 0b0000_0010
    r |= (n >> 3) & 0b0000_0100
    r |= (n >> 1) & 0b0000_1000
    r |= (n << 1) & 0b0001_0000
    r |= (n << 3) & 0b0010_0000
    r |= (n << 5) & 0b0100_0000
    r |= (n << 7) & 0b1000_0000
    return r
}

export function centered_mod(mutable x: uint32, m: uint32) -> int32 {
    x = x % m
    if x > m / 2 {
        return (x as int32) - (m as int32)
    }
    return x as int32
}

function reduce_mod_q(mutable x: int32) -> uint32 {
    x %= Q
    if x < 0 {
        return (x + Q) as uint32
    }
    return x as uint32
}

export function test_centered_mod(mutable t: &testing::T) {
    {
        let mutable x: uint32 = 0
        while x < (Q * 2) as uint32 {
            let got = centered_mod(x as uint32, Q)
            if reduce_mod_q(got) != x % Q {
                t.common.fatalf("CenteredMod(%d) = %d, which is not congruent to %d mod %d", x, got, x, Q)
            }
            x += 1
        }
    }
    {
        let mutable x: uint32 = 0
        while x < Q as uint32 {
            let (r, _) = field_to_montgomery(x)
            let got = field_centered_mod(r)
            let exp = centered_mod(x, Q)
            if got != exp {
                t.common.fatalf("fieldCenteredMod(%d) = %d, expected %d", x, got, exp)
            }
            x += 1
        }
    }
}

export function test_infinity_norm(mutable t: &testing::T) {
    {
        let mutable x: uint32 = 0
        while x < Q as uint32 {
            let (r, _) = field_to_montgomery(x)
            let got = field_infinity_norm(r)
            let mutable exp = centered_mod(x, Q)
            if exp < 0 {
                exp = -exp
            }
            if got != exp as uint32 {
                t.common.fatalf("fieldInfinityNorm(%d) = %d, expected %d", x, got, exp)
            }
            x += 1
        }
    }
}

export function test_constants(mutable t: &testing::T) {
    if field_from_montgomery(ONE) != 1 {
        t.common.errorf("one constant incorrect")
    }
    if field_from_montgomery(MINUS_ONE) != Q - 1 {
        t.common.errorf("minusOne constant incorrect")
    }
    if field_infinity_norm(ONE) != 1 {
        t.common.errorf("one infinity norm incorrect")
    }
    if field_infinity_norm(MINUS_ONE) != 1 {
        t.common.errorf("minusOne infinity norm incorrect")
    }
    if PUBLIC_KEY_SIZE44 != pub_key_size(params44) {
        t.common.errorf("PublicKeySize44 constant incorrect")
    }
    if PUBLIC_KEY_SIZE65 != pub_key_size(params65) {
        t.common.errorf("PublicKeySize65 constant incorrect")
    }
    if PUBLIC_KEY_SIZE87 != pub_key_size(params87) {
        t.common.errorf("PublicKeySize87 constant incorrect")
    }
    if SIGNATURE_SIZE44 != sig_size(params44) {
        t.common.errorf("SignatureSize44 constant incorrect")
    }
    if SIGNATURE_SIZE65 != sig_size(params65) {
        t.common.errorf("SignatureSize65 constant incorrect")
    }
    if SIGNATURE_SIZE87 != sig_size(params87) {
        t.common.errorf("SignatureSize87 constant incorrect")
    }
}

export function test_power2_round(mutable t: &testing::T) {
    t.parallel()
    {
        let mutable x: uint32 = 0
        while x < Q as uint32 {
            let (rr, _) = field_to_montgomery(x)
            let (t1, t0) = power2_round(rr)
            let (hi, err) = field_to_montgomery((t1 as uint32) << 13)
            if err != nil {
                t.common.fatalf("power2Round(%d): failed to convert high part to Montgomery: %v", x, err)
            }
            {
                let r = field_from_montgomery(field_add(hi, t0))
                if r != x {
                    t.common.fatalf("power2Round(%d) = (%d, %d), which reconstructs to %d, expected %d", x, t1, t0, r, x)
                }
            }
            x += 1
        }
    }
}

export function spec_decompose(rr: FieldElement, p: Parameters) -> (uint32, int32) {
    let r = field_from_montgomery(rr)
    if (Q - 1) % p.γ2 != 0 {
        panic("mldsa: internal error: unsupported denγ2")
    }
    let γ2 = (Q - 1) / (p.γ2 as uint32)
    let mutable r0 = centered_mod(r, 2 * γ2)
    let diff = (r as int32) - r0
    if diff == Q - 1 {
        r0 = r0 - 1
        return (0, r0)
    } else {
        if diff < 0 or (diff as uint32) % γ2 != 0 {
            panic("mldsa: internal error: invalid decomposition")
        }
        let r1 = (diff as uint32) / (2 * γ2)
        return (r1, r0)
    }
}

export function test_decompose(mutable t: &testing::T) {
    t.run("ML-DSA-44", function(t: &testing::T) {
        test_decompose_inner(t, params44)
    })
    t.run("ML-DSA-65,87", function(t: &testing::T) {
        test_decompose_inner(t, params65)
    })
}

function test_decompose_inner(mutable t: &testing::T, p: Parameters) {
    t.parallel()
    {
        let mutable x: uint32 = 0
        while x < Q as uint32 {
            let (rr, _) = field_to_montgomery(x)
            let (r1, r0) = spec_decompose(rr, p)
            let γ2 = (Q - 1) / (p.γ2 as uint32)
            let reconstructed = reduce_mod_q(((r1 * 2 * γ2) as int32) + r0)
            if reconstructed != x {
                t.common.fatalf("SpecDecompose(%d) = (%d, %d), which reconstructs to %d, expected %d", x, r1, r0, reconstructed, x)
            }
            let mutable got_r1: byte = 0
            let mutable got_r0: int32 = 0
            when p.γ2 is {
                88 => {
                    (got_r1, got_r0) = decompose88(rr)
                    if got_r1 > 43 {
                        t.common.fatalf("decompose88(%d) returned r1 = %d, which is out of range", x, got_r1)
                    }
                }
                32 => {
                    (got_r1, got_r0) = decompose32(rr)
                    if got_r1 > 15 {
                        t.common.fatalf("decompose32(%d) returned r1 = %d, which is out of range", x, got_r1)
                    }
                }
                _ => {
                    t.common.fatalf("unsupported denγ2: %d", p.γ2)
                }
            }
            if got_r1 as uint32 != r1 {
                t.common.fatalf("highBits(%d) = %d, expected %d", x, got_r1, r1)
            }
            if got_r0 != r0 {
                t.common.fatalf("lowBits(%d) = %d, expected %d", x, got_r0, r0)
            }
            x += 1
        }
    }
}

export function test_zetas(mutable t: &testing::T) {
    let ζ = big::new_int(1753)
    let q = big::new_int(Q)
    for (k, zeta) in zetas {
        let exp = (&big::Int {}).exp(ζ, big::new_int(bit_rev8(k as uint8) as int64), q)
        let got = field_from_montgomery(zeta)
        if big::new_int(got as int64).cmp(exp) != 0 {
            t.common.errorf("zetas[%d] = %v, expected %v", k, got, exp)
        }
    }
}

// test_accumulated computes the hash of the following 12 values, as ASCII
// decimals with an optional leading - sign and separated by newlines, for all
// elements r in ℤq from 0 to q-1:
// - r mod± q
// - ‖r‖∞ = |r mod± q|
// - r1, r0 = Power2Round(r)
// For ML-DSA-44 (γ₂ = (q - 1) / 88):
// - HighBits(r) = UseHint(0, r)
// - UseHint(1, r)
// - LowBits(r)
// - ‖LowBits(r)‖∞ = |LowBits(r)|
// For ML-DSA-65 and ML-DSA-87 (γ₂ = (q - 1) / 32):
// - HighBits(r) = UseHint(0, r)
// - UseHint(1, r)
// - LowBits(r)
// - ‖LowBits(r)‖∞ = |LowBits(r)|
// Note that HighBits(r), LowBits(r) = Decompose(r).
export function test_accumulated(mutable t: &testing::T) {
    if testing::short() {
        t.common.skip("skipping accumulated test in short mode")
    }
    let mutable o = sha3::new_shake128()
    {
        let mutable x: uint32 = 0
        while x < Q as uint32 {
            let (r, _) = field_to_montgomery(x)
            fmt::fprintf(o, "%d\n", field_centered_mod(r))
            fmt::fprintf(o, "%d\n", field_infinity_norm(r))
            let (hi, lo) = power2_round(r)
            fmt::fprintf(o, "%d\n", hi)
            fmt::fprintf(o, "%d\n", field_from_montgomery(lo))
            let (mutable r1, mutable r0) = decompose88(r)
            {
                let r1x = high_bits88(field_from_montgomery(r))
                if r1x != r1 {
                    t.common.fatalf("highBits88(%d) = %d, expected %d", x, r1x, r1)
                }
            }
            {
                let r1h0 = use_hint88(r, 0)
                if r1h0 != r1 {
                    t.common.fatalf("useHint88(%d, 0) = %d, expected %d", x, r1h0, r1)
                }
            }
            fmt::fprintf(o, "%d\n", r1)
            fmt::fprintf(o, "%d\n", use_hint88(r, 1))
            fmt::fprintf(o, "%d\n", r0)
            fmt::fprintf(o, "%d\n", constant_time_abs(r0))
            (r1, r0) = decompose32(r)
            {
                let r1x = high_bits32(field_from_montgomery(r))
                if r1x != r1 {
                    t.common.fatalf("highBits32(%d) = %d, expected %d", x, r1x, r1)
                }
            }
            {
                let r1h0 = use_hint32(r, 0)
                if r1h0 != r1 {
                    t.common.fatalf("useHint32(%d, 0) = %d, expected %d", x, r1h0, r1)
                }
            }
            fmt::fprintf(o, "%d\n", r1)
            fmt::fprintf(o, "%d\n", use_hint32(r, 1))
            fmt::fprintf(o, "%d\n", r0)
            fmt::fprintf(o, "%d\n", constant_time_abs(r0))
            x += 1
        }
    }
    let expected = "f930663417278156ab05d940294a77210a809c924d8ab63ec72f4526247602c7"
    {
        let got = hex::encode_to_string(o.sum(nil))
        if got != expected {
            t.common.errorf("got %s, expected %s", got, expected)
        }
    }
}
